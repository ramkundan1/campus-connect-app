import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../config/account_policy.dart';
import '../models/app_user.dart';
import 'auth_service.dart';
import 'firestore_service.dart';
import 'notification_service.dart';
import 'storage_service.dart';

/// Holds the currently signed-in AppUser (including their role) so
/// any screen can check `context.read<UserProvider>().user?.isBusiness`
/// instead of re-fetching Firestore every time role matters.
///
/// Deliberately tracks TWO separate things:
///   - whether Firebase Auth itself has a signed-in user (fast,
///     reliable — this is what "isSignedIn" means)
///   - whether we've loaded their Firestore profile doc (can lag
///     behind auth by a beat right after signup, or fail/hang if
///     the network is briefly unreachable)
///
/// Collapsing those into one boolean was the bug: a slow or failed
/// profile fetch would read as "not signed in" and silently bounce
/// the user back to the login screen even though their account was
/// perfectly valid. Now a signed-in-but-profile-not-loaded-yet state
/// is its own thing that AuthGate can show a proper loading/retry
/// screen for, instead of either hanging forever or reverting.
class UserProvider extends ChangeNotifier {
  final AuthService _authService;
  final NotificationService _notifications = NotificationService();

  User? _firebaseUser;
  AppUser? _user;
  bool _profileLoading = false;
  String? _profileError;

  UserProvider(this._authService) {
    _init();
  }

  AppUser? get user => _user;
  bool get isSignedIn => _firebaseUser != null;
  String? get profileError => _profileError;

  // What Firebase itself knows about the signed-in account (used before a
  // profile record exists, e.g. to pre-fill the "complete your profile" form).
  String? get firebaseEmail => _firebaseUser?.email;
  String? get firebaseDisplayName => _firebaseUser?.displayName;

  /// Signed in, finished loading, and there is NO profile record for the
  /// account (a sign-up that was interrupted). The app lets them create it.
  bool get profileMissing =>
      _firebaseUser != null &&
      !_profileLoading &&
      _user == null &&
      _profileError == null;

  /// Email/password accounts must verify their address. Google and phone
  /// accounts are already verified by their provider; accounts that existed
  /// before verification was introduced are exempt (see AccountPolicy).
  bool get needsEmailVerification {
    final user = _firebaseUser;
    if (user == null) return false;

    final usesPassword = user.providerData.any((p) => p.providerId == 'password');
    return usesPassword && !user.emailVerified;
  }

  /// Re-reads the account from Firebase; true once the email is verified.
  Future<bool> checkEmailVerified() async {
    await _authService.reloadCurrentUser();
    _firebaseUser = _authService.currentFirebaseUser;
    final verified = !needsEmailVerification;

    // The database and the server look for a "verified" flag inside the login
    // token. The token only picks it up when it is refreshed, so do that now.
    if (verified) await _authService.refreshLoginToken();

    notifyListeners();
    return verified;
  }

  Future<void> resendVerificationEmail() => _authService.sendVerificationEmail();

  /// Someone under the minimum age: remove their account and sign out.
  Future<void> rejectUnderAge() async {
    await _notifications.stop();
    await _authService.deleteAccount();
    _firebaseUser = null;
    _user = null;
    notifyListeners();
  }

  void _init() {
    _authService.authStateChanges.listen((firebaseUser) async {
      _firebaseUser = firebaseUser;
      _user = null;
      _profileError = null;

      if (firebaseUser == null) {
        unawaited(_notifications.stop());
        _profileLoading = false;
        notifyListeners();
        return;
      }

      await _loadProfile();
    });
  }

  Future<void> _loadProfile() async {
    _profileLoading = true;
    _profileError = null;
    notifyListeners();

    try {
      _user = await _authService
          .fetchCurrentAppUser()
          .timeout(const Duration(seconds: 12));

      // Profile loaded: turn on push for this user (best effort, never throws).
      final loaded = _user;
      if (loaded != null) unawaited(_notifications.start(loaded.uid));
    } catch (e) {
      if (kDebugMode) debugPrint('[profile] load failed: $e');
      // Covers both a genuine timeout (network unreachable, as
      // happened on the emulator) and any other Firestore error —
      // either way, surface it so AuthGate can show a Retry button
      // rather than spinning forever.
      _profileError =
          'Could not load your profile. Check your connection and try again.';
    }

    _profileLoading = false;
    notifyListeners();
  }

  /// Call after signup specifically — the Firestore profile doc is
  /// written a moment after the Auth account is created, so the
  /// authStateChanges listener above can sometimes fire and find
  /// nothing yet. This is safe to call without awaiting from the
  /// signup screens (fire-and-forget): AuthGate's loading/retry
  /// screen already handles the "still loading" state gracefully,
  /// so the signup button doesn't need to block on it.
  Future<void> refresh() => _loadProfile();

  /// Manual retry, e.g. from a button on AuthGate's loading screen.
  Future<void> retryLoadProfile() => _loadProfile();

  /// How this person signs in: 'password', 'google' or 'other'.
  String get signInMethod => _authService.signInMethod;

  /// Proves it is really the account owner (before deleting the account).
  Future<void> reauthenticate({String? password}) {
    return signInMethod == 'password'
        ? _authService.reauthenticateWithPassword(password ?? '')
        : _authService.reauthenticateWithGoogle();
  }

  /// Permanently removes the signed-in user's data, files and login.
  Future<void> deleteMyAccount({
    required FirestoreService firestore,
    required StorageService storage,
  }) async {
    final user = _authService.currentFirebaseUser;
    if (user == null) return;
    if (_user?.isAdmin ?? false) {
      throw StateError('Admin accounts cannot be deleted from the app.');
    }

    await _notifications.stop();

    final photoUrls = await firestore.deleteUserContent(user.uid);

    // While still signed in: removing files needs the login.
    await storage.deleteFiles(photoUrls);

    await _authService.deleteLoginAccount();

    _firebaseUser = null;
    _user = null;
    notifyListeners();
  }

  Future<void> signOut() async {
    // Stop push first: removing this device's token needs a signed-in user.
    await _notifications.stop();
    await _authService.signOut();
    _firebaseUser = null;
    _user = null;
    notifyListeners();
  }
}
