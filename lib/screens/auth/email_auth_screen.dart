import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/account_policy.dart';
import '../../models/app_user.dart';
import '../../services/auth_service.dart';
import '../../services/user_provider.dart';
import '../../utils/profile_utils.dart';
import '../../utils/countries.dart';
import '../../widgets/phone_field.dart';
import '../../widgets/profile_fields.dart';

class EmailAuthScreen extends StatefulWidget {
  final UserRole role;

  const EmailAuthScreen({super.key, required this.role});

  @override
  State<EmailAuthScreen> createState() => _EmailAuthScreenState();
}

class _EmailAuthScreenState extends State<EmailAuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstController = TextEditingController();
  final _middleController = TextEditingController();
  final _lastController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();
  Country _country = nepal;

  DateTime? _dob;
  bool _isSignUp = false; // opens on Log In; the link below switches to Sign Up
  bool _busy = false;
  bool _showPassword = false;

  @override
  void dispose() {
    _firstController.dispose();
    _middleController.dispose();
    _lastController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) return 'Enter your password';
    if (_isSignUp && password.length < 8) {
      return 'Use at least 8 characters';
    }
    return null;
  }

  Future<void> _showTooYoung() {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("You can't sign up yet"),
        content: Text(
          'Campus Connect is for people aged ${AccountPolicy.minimumAgeYears} and over.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final dob = _dob;
    if (_isSignUp && dob != null && !meetsMinimumAge(dob)) {
      await _showTooYoung();
      return;
    }

    setState(() => _busy = true);

    final authService = context.read<AuthService>();
    final userProvider = context.read<UserProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final email = _emailController.text.trim().toLowerCase();

    try {
      if (_isSignUp) {
        await authService.signUpWithEmail(
          firstName: _firstController.text,
          middleName: _middleController.text,
          lastName: _lastController.text,
          dob: dob!,
          phone: composePhone(_country, _phoneController.text),
          email: email,
          password: _passwordController.text,
          role: widget.role,
        );
      } else {
        await authService.signInWithEmail(
          email: email,
          password: _passwordController.text,
        );
      }

      // Fire-and-forget nudge: AuthGate already reacts to the sign-in, this
      // just makes the profile load start right away. Then close this
      // pushed screen so AuthGate's screen is actually visible.
      userProvider.refresh();
      if (mounted) navigator.popUntil((route) => route.isFirst);
    } catch (e) {
      if (kDebugMode) debugPrint('[auth] ${_isSignUp ? 'sign-up' : 'log-in'} failed: $e');
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(_friendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();
    final messenger = ScaffoldMessenger.of(context);

    if (validateEmail(email) != null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Enter your email above first, then tap "Forgot password?"'),
        ),
      );
      return;
    }

    final authService = context.read<AuthService>();
    try {
      await authService.sendPasswordReset(email);
    } catch (_) {
      // Same message either way, so this can't be used to discover which
      // email addresses have accounts.
    }

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'If an account exists for $email, a reset link is on its way. '
          'Check your inbox and spam folder.',
        ),
      ),
    );
  }

  String _friendlyError(Object error) {
    if (error is TimeoutException) {
      return 'This is taking too long. Check your connection and try again.';
    }

    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'email-already-in-use':
          return 'An account with this email already exists. Try logging in.';
        case 'invalid-email':
          return 'That email address is not valid.';
        case 'weak-password':
          return 'Choose a stronger password (at least 8 characters).';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'Incorrect email or password.';
        case 'user-disabled':
          return 'This account has been disabled.';
        case 'too-many-requests':
          return 'Too many attempts. Please wait a moment and try again.';
        case 'network-request-failed':
          return 'No internet connection. Check your connection and try again.';
      }
      return 'Something went wrong. Please try again.';
    }

    if (error is FirebaseException) {
      return 'Could not save your account details (${error.code}). Please try again.';
    }

    return 'Something went wrong. Please try again.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isSignUp ? 'Create Account' : 'Log In')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isSignUp) ...[
                  NameFields(
                    first: _firstController,
                    middle: _middleController,
                    last: _lastController,
                  ),
                  const SizedBox(height: 14),
                  DobField(
                    value: _dob,
                    onChanged: (picked) => setState(() => _dob = picked),
                  ),
                  const SizedBox(height: 14),
                  PhoneField(
                    country: _country,
                    controller: _phoneController,
                    onCountryChanged: (picked) => setState(() => _country = picked),
                  ),
                  const SizedBox(height: 10),
                  WarningNote(
                    message:
                        "You must be ${AccountPolicy.minimumAgeYears} or older. Your date of birth "
                        "can't be changed later, and your name can be changed only once every "
                        '${AccountPolicy.nameChangeCooldownDays} days.',
                  ),
                  const SizedBox(height: 14),
                ],
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Email'),
                  validator: validateEmail,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _passwordController,
                  obscureText: !_showPassword,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    suffixIcon: IconButton(
                      icon: Icon(
                        _showPassword
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                        size: 20,
                      ),
                      onPressed: () => setState(() => _showPassword = !_showPassword),
                    ),
                  ),
                  validator: _validatePassword,
                ),
                if (!_isSignUp)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _busy ? null : _forgotPassword,
                      child: const Text('Forgot password?'),
                    ),
                  ),
                if (_isSignUp) ...[
                  const SizedBox(height: 10),
                  Text(
                    "We'll email you a link to verify your address.",
                    style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                  ),
                ],
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : Text(_isSignUp ? 'Create Account' : 'Log In'),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _busy ? null : () => setState(() => _isSignUp = !_isSignUp),
                  child: Text(
                    _isSignUp
                        ? 'Already have an account? Log in'
                        : "Don't have an account? Sign up",
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
