import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../models/app_user.dart';
import '../utils/profile_utils.dart';

/// Wraps every sign-in method the app supports (Google,
/// phone OTP, email/password) behind one simple API, and makes sure
/// a matching `users/{uid}` Firestore document always exists after
/// sign-in — screens can then rely on AppUser.role being available
/// without re-checking auth-provider-specific fields everywhere.
class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();

  User? get currentFirebaseUser => _auth.currentUser;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // ============================================================
  // EMAIL / PASSWORD
  // ============================================================

  /// Creates the account AND its profile as one unit: if the profile can't be
  /// saved, the just-created account is removed again, so nobody is left with
  /// an account that has no profile (which used to make sign-up spin forever
  /// and then refuse a retry with "email already in use").
  Future<UserCredential> signUpWithEmail({
    required String firstName,
    String middleName = '',
    required String lastName,
    required DateTime dob,
    required String phone,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = credential.user!;

    try {
      await createProfileDocument(
        uid: user.uid,
        email: email,
        role: role,
        firstName: firstName,
        middleName: middleName,
        lastName: lastName,
        dob: dob,
        phone: phone,
      ).timeout(const Duration(seconds: 20));
    } catch (_) {
      try {
        await user.delete();
      } catch (_) {
        await _auth.signOut();
      }
      rethrow;
    }

    // Best effort: the "verify your email" screen has a Resend button.
    try {
      await user.sendEmailVerification();
    } catch (_) {}

    return credential;
  }

  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) {
    return _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  // ============================================================
  // GOOGLE
  // ============================================================

  Future<UserCredential?> signInWithGoogle({required UserRole role}) async {
    if (kIsWeb) {
      // In a browser, Firebase runs the Google pop-up itself.
      try {
        final userCredential = await _auth.signInWithPopup(GoogleAuthProvider());

        await _ensureUserDocument(
          uid: userCredential.user!.uid,
          name: userCredential.user!.displayName ?? '',
          email: userCredential.user!.email ?? '',
          photoUrl: userCredential.user!.photoURL,
          role: role,
        );

        return userCredential;
      } on FirebaseAuthException catch (e) {
        if (e.code == 'popup-closed-by-user' || e.code == 'cancelled-popup-request') {
          return null; // they closed the pop-up
        }
        rethrow;
      }
    }

    final googleUser = await _googleSignIn.signIn();
    if (googleUser == null) return null; // user cancelled

    final googleAuth = await googleUser.authentication;

    final credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );

    final userCredential = await _auth.signInWithCredential(credential);

    await _ensureUserDocument(
      uid: userCredential.user!.uid,
      name: userCredential.user!.displayName ?? googleUser.displayName ?? '',
      email: userCredential.user!.email ?? googleUser.email,
      photoUrl: userCredential.user!.photoURL,
      role: role,
    );

    return userCredential;
  }

  // ============================================================
  // SHARED
  // ============================================================

  Future<void> signOut() async {
    await _auth.signOut();

    // The Google plugin isn't used on the web (Firebase's pop-up is).
    if (!kIsWeb) {
      try {
        await _googleSignIn.signOut();
      } catch (_) {}
    }
  }

  Future<AppUser?> fetchCurrentAppUser() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;

    final doc = await _db.collection('users').doc(uid).get();
    if (!doc.exists) return null;

    return AppUser.fromMap(uid, doc.data()!);
  }

  /// Only writes the user document the FIRST time (idempotent) —
  /// otherwise every re-login would silently reset the user's role
  /// back to whatever was passed in, which would let someone lose
  /// their "business" role just by logging in again.
  ///
  /// Accounts made with Google or phone start without a date of birth; the
  /// app asks for it right after (see CompleteProfileScreen).
  Future<void> _ensureUserDocument({
    required String uid,
    required String name,
    required String email,
    String? phone,
    String? photoUrl,
    required UserRole role,
  }) async {
    final ref = _db.collection('users').doc(uid);

    // Bounded, so a flaky connection shows an error instead of spinning forever.
    final existing = await ref.get().timeout(const Duration(seconds: 20));

    if (existing.exists) return;

    final user = AppUser(
      uid: uid,
      name: name,
      email: email,
      phone: phone,
      photoUrl: photoUrl,
      role: role,
      createdAt: DateTime.now(),
    );

    await ref.set(user.toMap()).timeout(const Duration(seconds: 20));
  }

  /// Writes a complete profile (names + date of birth) for [uid].
  Future<void> createProfileDocument({
    required String uid,
    required String email,
    required UserRole role,
    required String firstName,
    String middleName = '',
    required String lastName,
    required DateTime dob,
    String? phone,
    String? photoUrl,
  }) {
    final user = AppUser(
      uid: uid,
      name: composeFullName(firstName, middleName, lastName),
      email: email,
      phone: phone,
      photoUrl: photoUrl,
      role: role,
      createdAt: DateTime.now(),
      firstName: cleanName(firstName),
      middleName: cleanName(middleName),
      lastName: cleanName(lastName),
      dob: dob,
    );

    return _db.collection('users').doc(uid).set(user.toMap());
  }

  // ============================================================
  // EMAIL VERIFICATION, PASSWORD RESET, ACCOUNT REMOVAL
  // ============================================================

  Future<void> sendVerificationEmail() async {
    await _auth.currentUser?.sendEmailVerification();
  }

  /// Re-reads the account from Firebase so a freshly verified email is noticed.
  Future<void> reloadCurrentUser() async {
    await _auth.currentUser?.reload();
  }

  Future<void> sendPasswordReset(String email) {
    return _auth.sendPasswordResetEmail(email: email.trim());
  }

  /// Removes the signed-in account and its profile (used when someone is
  /// under the minimum age). If Firebase insists on a recent login for the
  /// final step, the account is at least signed out.
  Future<void> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;

    try {
      await _db.collection('users').doc(user.uid).delete();
    } catch (_) {}

    try {
      await user.delete();
    } catch (_) {}

    await signOut();
  }

  /// How the signed-in person signs in: 'password', 'google' or 'other'.
  String get signInMethod {
    final providers = _auth.currentUser?.providerData.map((p) => p.providerId).toList() ??
        const <String>[];
    if (providers.contains('password')) return 'password';
    if (providers.contains('google.com')) return 'google';
    return 'other';
  }

  /// Refreshes the login token so it carries up-to-date flags (such as
  /// "email verified").
  Future<void> refreshLoginToken() async {
    await _auth.currentUser?.getIdToken(true);
  }

  /// Confirms the password of the signed-in email account.
  Future<void> reauthenticateWithPassword(String password) async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) {
      throw FirebaseAuthException(code: 'no-current-user');
    }
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );
  }

  /// Confirms a Google account by asking Google again.
  Future<void> reauthenticateWithGoogle() async {
    final user = _auth.currentUser;
    if (user == null) throw FirebaseAuthException(code: 'no-current-user');

    if (kIsWeb) {
      await user.reauthenticateWithPopup(GoogleAuthProvider());
      return;
    }

    final googleUser = await _googleSignIn.signIn();
    if (googleUser == null) throw FirebaseAuthException(code: 'cancelled');
    final googleAuth = await googleUser.authentication;
    await user.reauthenticateWithCredential(
      GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      ),
    );
  }

  /// Removes the Firebase login itself. Throws a FirebaseAuthException with
  /// code 'requires-recent-login' if the user signed in too long ago.
  Future<void> deleteLoginAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;

    await user.delete();

    try {
      await _googleSignIn.signOut();
    } catch (_) {}
  }
}
