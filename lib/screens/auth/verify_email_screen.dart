import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/user_provider.dart';
import '../../theme/app_theme.dart';

/// Shown to email/password accounts until the address is verified. Firebase
/// emails a verification LINK (not a typed code); once it is tapped, this
/// screen notices by itself within a few seconds.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  Timer? _poll;
  Timer? _cooldownTimer;
  int _cooldown = 0;
  bool _checking = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => _check(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  Future<void> _check({bool silent = false}) async {
    if (_checking) return;

    final provider = context.read<UserProvider>();
    final messenger = ScaffoldMessenger.of(context);

    if (silent) {
      _checking = true;
    } else {
      setState(() => _checking = true);
    }

    try {
      final verified = await provider.checkEmailVerified();
      if (!verified && !silent) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Not verified yet. Open the link in the email, then try again.'),
          ),
        );
      }
    } catch (_) {
      if (!silent) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not check right now. Check your connection.')),
        );
      }
    } finally {
      _checking = false;
      if (mounted && !silent) setState(() {});
    }
  }

  Future<void> _resend() async {
    if (_cooldown > 0 || _sending) return;

    final provider = context.read<UserProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);

    try {
      await provider.resendVerificationEmail();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Verification email sent. Check your inbox and spam folder.'),
        ),
      );
      if (mounted) _startCooldown();
    } on FirebaseAuthException catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e.code == 'too-many-requests'
                ? 'Too many requests. Please wait a few minutes and try again.'
                : 'Could not send the email. Please try again.',
          ),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not send the email. Check your connection.')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _startCooldown() {
    setState(() => _cooldown = 60);
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _cooldown--);
      if (_cooldown <= 0) timer.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<UserProvider>();
    final email = provider.firebaseEmail ?? 'your email';

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.mark_email_unread_rounded,
                      size: 44, color: AppTheme.primary),
                ),
                const SizedBox(height: 24),
                Text('Verify your email',
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 12),
                Text(
                  'We sent a verification link to\n$email\n\n'
                  'Open it, then come back here. This screen continues by itself.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade700, height: 1.4),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _checking ? null : () => _check(),
                    child: _checking
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Text("I've verified my email"),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: (_cooldown > 0 || _sending) ? null : _resend,
                  child: Text(
                    _cooldown > 0 ? 'Resend email (${_cooldown}s)' : 'Resend email',
                  ),
                ),
                TextButton(
                  onPressed: () => context.read<UserProvider>().signOut(),
                  child: const Text('Use a different account'),
                ),
                const SizedBox(height: 12),
                Text(
                  "Can't find it? Check your spam folder.",
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade500),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
