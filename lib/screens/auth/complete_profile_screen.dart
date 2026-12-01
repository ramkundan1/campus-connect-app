import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/account_policy.dart';
import '../../models/app_user.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';
import '../../services/user_provider.dart';
import '../../utils/countries.dart';
import '../../utils/profile_utils.dart';
import '../../widgets/phone_field.dart';
import '../../widgets/profile_fields.dart';

/// Asks for the details every account needs: first + last name (middle is
/// optional), a date of birth and a phone number.
///
/// Shown to accounts made with Google, to older accounts, and to an account
/// whose sign-up was interrupted before it got a profile record at all — in
/// that last case [existing] is null and the screen also asks whether they are
/// a student or a business. Accounts that already have a name and date of
/// birth but no phone number are asked for the phone number only.
class CompleteProfileScreen extends StatefulWidget {
  final AppUser? existing;

  const CompleteProfileScreen({super.key, this.existing});

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstController = TextEditingController();
  final _middleController = TextEditingController();
  final _lastController = TextEditingController();
  final _phoneController = TextEditingController();

  DateTime? _dob;
  Country _country = nepal;
  UserRole _role = UserRole.student;
  bool _busy = false;

  /// False when only the phone number is missing.
  bool get _needsIdentity {
    final existing = widget.existing;
    return existing == null ||
        existing.dob == null ||
        existing.firstName.isEmpty ||
        existing.lastName.isEmpty;
  }

  @override
  void initState() {
    super.initState();

    final existing = widget.existing;
    final provider = context.read<UserProvider>();

    if (existing != null && existing.firstName.isNotEmpty) {
      _firstController.text = existing.firstName;
      _middleController.text = existing.middleName;
      _lastController.text = existing.lastName;
    } else {
      // A guess from the single "name" we already have; they confirm or fix it.
      final guess = splitFullName(
        (existing != null && existing.name.isNotEmpty)
            ? existing.name
            : (provider.firebaseDisplayName ?? ''),
      );
      _firstController.text = guess[0];
      _middleController.text = guess[1];
      _lastController.text = guess[2];
    }

    _dob = existing?.dob;

    final parts = parsePhone(existing?.phone);
    _country = parts.country;
    _phoneController.text = parts.national;
  }

  @override
  void dispose() {
    _firstController.dispose();
    _middleController.dispose();
    _lastController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final provider = context.read<UserProvider>();
    final auth = context.read<AuthService>();
    final firestore = context.read<FirestoreService>();
    final messenger = ScaffoldMessenger.of(context);
    final phone = composePhone(_country, _phoneController.text);

    if (_needsIdentity && !meetsMinimumAge(_dob!)) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('You must be ${AccountPolicy.minimumAgeYears} or older'),
          content: Text(
            'Campus Connect is for people aged ${AccountPolicy.minimumAgeYears} and over, '
            "so we can't keep this account. It will be removed now.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      await provider.rejectUnderAge();
      return;
    }

    setState(() => _busy = true);

    try {
      final existing = widget.existing;

      if (!_needsIdentity) {
        await firestore
            .updatePhone(uid: existing!.uid, phone: phone)
            .timeout(const Duration(seconds: 20));
      } else if (existing != null) {
        await firestore
            .completeProfile(
              uid: existing.uid,
              firstName: _firstController.text,
              middleName: _middleController.text,
              lastName: _lastController.text,
              dob: _dob!,
              phone: phone,
            )
            .timeout(const Duration(seconds: 20));
      } else {
        final user = auth.currentFirebaseUser;
        if (user == null) throw StateError('Not signed in');

        await auth
            .createProfileDocument(
              uid: user.uid,
              email: user.email ?? '',
              role: _role,
              firstName: _firstController.text,
              middleName: _middleController.text,
              lastName: _lastController.text,
              dob: _dob!,
              phone: phone,
              photoUrl: user.photoURL,
            )
            .timeout(const Duration(seconds: 20));
      }

      await provider.refresh();
    } catch (e) {
      if (kDebugMode) debugPrint('[profile] save failed: $e');
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not save your profile. Check your connection and try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final needsRole = widget.existing == null;
    final needsIdentity = _needsIdentity;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Complete your profile'),
        automaticallyImplyLeading: false,
        actions: [
          TextButton(
            onPressed: _busy ? null : () => context.read<UserProvider>().signOut(),
            child: const Text('Sign out'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  needsIdentity
                      ? 'Tell us a little about you to continue.'
                      : 'Add your phone number to continue.',
                  style: TextStyle(color: Colors.grey.shade700),
                ),
                const SizedBox(height: 18),
                if (needsIdentity) ...[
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
                ],
                PhoneField(
                  country: _country,
                  controller: _phoneController,
                  onCountryChanged: (picked) => setState(() => _country = picked),
                ),
                if (needsRole) ...[
                  const SizedBox(height: 18),
                  const Text('I am a', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  SegmentedButton<UserRole>(
                    segments: const [
                      ButtonSegment(value: UserRole.student, label: Text('Student')),
                      ButtonSegment(value: UserRole.business, label: Text('Business')),
                    ],
                    selected: {_role},
                    onSelectionChanged: (selection) =>
                        setState(() => _role = selection.first),
                  ),
                ],
                const SizedBox(height: 16),
                WarningNote(
                  message: needsIdentity
                      ? "Please double-check. Your date of birth can't be changed after you "
                          'save it, and your name can be changed only once every '
                          '${AccountPolicy.nameChangeCooldownDays} days. Your phone number is '
                          'private: only you and admins can see it.'
                      : 'Your phone number is private: only you and admins can see it. You '
                          'can change it later in Profile > Edit Profile.',
                ),
                const SizedBox(height: 22),
                ElevatedButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Save and continue'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
