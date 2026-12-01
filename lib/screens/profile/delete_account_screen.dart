import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/firestore_service.dart';
import '../../services/notification_service.dart';
import '../../services/storage_service.dart';
import '../../services/user_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/profile_fields.dart';

/// Permanently deletes the signed-in user's account and everything tied to it.
/// Required by Google Play for any app that lets people create accounts.
///
/// To make sure it is really the account owner (and not someone holding an
/// unlocked phone), email accounts must type their password and Google
/// accounts confirm with Google again.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final _confirmController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  bool get _confirmed => _confirmController.text.trim().toUpperCase() == 'DELETE';

  @override
  void dispose() {
    _confirmController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String _messageFor(FirebaseAuthException e) {
    switch (e.code) {
      case 'wrong-password':
      case 'invalid-credential':
      case 'invalid-login-credentials':
        return 'That password is not correct. Nothing was deleted.';
      case 'cancelled':
      case 'popup-closed-by-user':
      case 'cancelled-popup-request':
        return 'Confirmation was cancelled. Nothing was deleted.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a few minutes and try again.';
      case 'requires-recent-login':
        return 'For your security, sign out, sign back in, and try again.';
      case 'network-request-failed':
        return 'No internet connection. Please try again.';
      default:
        return 'Could not finish deleting your account (${e.code}). Please try again.';
    }
  }

  Future<void> _delete() async {
    final provider = context.read<UserProvider>();
    final firestore = context.read<FirestoreService>();
    final storage = context.read<StorageService>();
    final navigator = Navigator.of(context);

    final usesPassword = provider.signInMethod == 'password';
    if (usesPassword && _passwordController.text.isEmpty) {
      setState(() => _error = 'Enter your password to confirm it is you.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      // 1. Prove it is really the owner. (This also satisfies Firebase's rule
      //    that deleting a login needs a very recent sign-in.)
      await provider.reauthenticate(password: _passwordController.text);

      // 2. Delete everything.
      await provider.deleteMyAccount(firestore: firestore, storage: storage);

      appMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('Your account and data have been deleted.')),
      );
      // The sign-in screen is now showing underneath; close this screen.
      navigator.popUntil((route) => route.isFirst);
    } on FirebaseAuthException catch (e) {
      if (kDebugMode) debugPrint('[account] delete failed: ${e.code}');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _messageFor(e);
      });
    } catch (e) {
      if (kDebugMode) debugPrint('[account] delete failed: $e');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not delete your account. Check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<UserProvider>();
    final isAdmin = provider.user?.isAdmin ?? false;
    final usesPassword = provider.signInMethod == 'password';

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Delete Account')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isAdmin)
                const WarningNote(
                  icon: Icons.admin_panel_settings_rounded,
                  message: "Admin accounts can't be deleted from the app, because the "
                      'notices and papers you posted belong to the campus. Ask the '
                      'developer to remove it.',
                )
              else ...[
                Text('This permanently deletes:', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                for (final item in const [
                  'Your profile: name, date of birth, email address, phone number',
                  'Every review you wrote (their effect on ratings is removed too)',
                  'Feedback you sent and AI answers you reported',
                  'Your notification settings',
                  'Rooms and restaurants you listed, with their photos',
                  'Your sign-in',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(Icons.close_rounded, size: 16, color: AppTheme.danger),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(item)),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                const WarningNote(
                  message: "This can't be undone. You can create a new account "
                      'later, but nothing above can be recovered.',
                ),
                const SizedBox(height: 20),
                if (usesPassword)
                  TextField(
                    controller: _passwordController,
                    enabled: !_busy,
                    obscureText: !_showPassword,
                    decoration: InputDecoration(
                      labelText: 'Your password (to confirm it is you)',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _showPassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                          size: 20,
                        ),
                        onPressed: () => setState(() => _showPassword = !_showPassword),
                      ),
                    ),
                  )
                else
                  const WarningNote(
                    icon: Icons.verified_user_rounded,
                    message: "You'll be asked to confirm with your Google account.",
                  ),
                const SizedBox(height: 14),
                TextField(
                  controller: _confirmController,
                  enabled: !_busy,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Type DELETE to confirm'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: AppTheme.danger)),
                ],
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: (_confirmed && !_busy) ? _delete : null,
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
                  child: _busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Permanently delete my account'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
