import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'theme/app_theme.dart';
import 'services/auth_service.dart';
import 'services/firestore_service.dart';
import 'services/storage_service.dart';
import 'services/notification_service.dart';
import 'services/user_provider.dart';
import 'screens/auth/complete_profile_screen.dart';
import 'screens/auth/under_age_screen.dart';
import 'screens/auth/verify_email_screen.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on FirebaseException catch (e) {
    // Android already starts Firebase itself from google-services.json. If that
    // app is already running (hot restart, or firebase_options.dart is out of
    // date), keep using it instead of crashing before the first screen.
    if (e.code != 'duplicate-app') rethrow;
  }

  runApp(const CampusConnectApp());
}

class CampusConnectApp extends StatelessWidget {
  const CampusConnectApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AuthService>(create: (_) => AuthService()),
        Provider<FirestoreService>(create: (_) => FirestoreService()),
        Provider<StorageService>(create: (_) => StorageService()),
        ChangeNotifierProxyProvider<AuthService, UserProvider>(
          create: (context) => UserProvider(context.read<AuthService>()),
          update: (context, authService, previous) =>
              previous ?? UserProvider(authService),
        ),
      ],
      child: MaterialApp(
        title: 'Campus Connect',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        scaffoldMessengerKey: appMessengerKey,
        builder: _webFrame,
        home: const AuthGate(),
      ),
    );
  }
}

/// Decides which top-level screen to show based on sign-in state.
/// This is the ONLY place that branches on "is someone logged in?"
/// — every other screen assumes a UserProvider.user already exists.
///
/// Three states, not two: no Firebase Auth user (WelcomeScreen);
/// signed in but the Firestore profile hasn't loaded yet, whether
/// still loading or it failed (a dedicated screen with a Retry
/// button — never silently reverts to WelcomeScreen, which is what
/// caused the "successfully logged in but stuck on login" bug);
/// and fully loaded (HomeShell).
/// The app is designed for phones. In a wide browser window it would stretch
/// awkwardly, so on the web it is shown in a centred phone-width column.
Widget _webFrame(BuildContext context, Widget? child) {
  final content = child ?? const SizedBox.shrink();
  if (!kIsWeb) return content;

  return ColoredBox(
    color: const Color(0xFFE9EEF5),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ClipRect(child: content),
      ),
    ),
  );
}

/// Decides which top-level screen to show. This is the ONLY place that
/// branches on "who is signed in and what do we still need from them?":
///
///   not signed in ................. Welcome
///   email not verified yet ........ Verify email
///   signed in, profile loading ..... a spinner (with Retry)
///   signed in, NO profile record ... Complete profile (an interrupted sign-up)
///   under the minimum age .......... blocked
///   no date of birth / split name .. Complete profile
///   all good ....................... the app
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<UserProvider>(
      builder: (context, provider, _) {
        if (!provider.isSignedIn) return const WelcomeScreen();

        if (provider.needsEmailVerification) return const VerifyEmailScreen();

        final user = provider.user;

        if (user == null) {
          if (provider.profileMissing) return const CompleteProfileScreen();
          return _ProfileLoadingScreen(provider: provider);
        }

        if (user.isUnderMinimumAge) return const UnderAgeScreen();

        if (user.needsProfileCompletion) {
          return CompleteProfileScreen(existing: user);
        }

        return const HomeShell();
      },
    );
  }
}

/// Signed in to Firebase, but the profile is still loading (or failed to).
/// Never silently falls back to the login screen.
class _ProfileLoadingScreen extends StatelessWidget {
  final UserProvider provider;

  const _ProfileLoadingScreen({required this.provider});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (provider.profileError == null) ...[
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                const Text('Setting things up...'),
              ] else ...[
                Icon(Icons.wifi_off_rounded, size: 40, color: Colors.grey.shade400),
                const SizedBox(height: 16),
                Text(provider.profileError!, textAlign: TextAlign.center),
              ],
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: () => provider.retryLoadProfile(),
                child: const Text('Retry'),
              ),
              TextButton(
                onPressed: () => provider.signOut(),
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
