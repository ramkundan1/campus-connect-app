import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../config/account_policy.dart';
import '../../models/app_user.dart';
import '../../services/firestore_service.dart';
import '../../services/user_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/profile_utils.dart';
import '../../utils/countries.dart';
import '../../widgets/phone_field.dart';
import '../../widgets/profile_fields.dart';

/// Profile details. The name can be changed once every 60 days (with a
/// warning); the date of birth is shown but can never be changed.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstController = TextEditingController();
  final _middleController = TextEditingController();
  final _lastController = TextEditingController();
  final _phoneController = TextEditingController();
  Country _country = nepal;

  late final AppUser _user;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _user = context.read<UserProvider>().user!;
    _firstController.text = _user.firstName;
    _middleController.text = _user.middleName;
    _lastController.text = _user.lastName;

    final parts = parsePhone(_user.phone);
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

  bool get _hasChanges =>
      cleanName(_firstController.text) != _user.firstName ||
      cleanName(_middleController.text) != _user.middleName ||
      cleanName(_lastController.text) != _user.lastName;

  String _date(DateTime value) => DateFormat('MMMM d, yyyy').format(value);

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_hasChanges) return;

    final newName = composeFullName(
      _firstController.text,
      _middleController.text,
      _lastController.text,
    );
    final lockedUntil = DateTime.now().add(
      const Duration(days: AccountPolicy.nameChangeCooldownDays),
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Change your name?'),
        content: Text(
          'Your name will become "$newName".\n\n'
          "You won't be able to change it again until ${_date(lockedUntil)} "
          '(${AccountPolicy.nameChangeCooldownDays} days). Make sure it is correct.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Change name'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final provider = context.read<UserProvider>();
    final firestore = context.read<FirestoreService>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    setState(() => _busy = true);

    try {
      await firestore
          .updateName(
            uid: _user.uid,
            firstName: _firstController.text,
            middleName: _middleController.text,
            lastName: _lastController.text,
          )
          .timeout(const Duration(seconds: 20));

      await provider.refresh();
      messenger.showSnackBar(const SnackBar(content: Text('Name updated.')));
      navigator.pop();
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            "Couldn't change your name. If you changed it recently, you'll need to "
            'wait until the lock ends — otherwise check your connection.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _savePhone() async {
    if (!_formKey.currentState!.validate()) return;

    final phone = composePhone(_country, _phoneController.text);
    if (phone == _user.phone) return;

    final provider = context.read<UserProvider>();
    final firestore = context.read<FirestoreService>();
    final messenger = ScaffoldMessenger.of(context);

    setState(() => _busy = true);

    try {
      await firestore
          .updatePhone(uid: _user.uid, phone: phone)
          .timeout(const Duration(seconds: 20));
      await provider.refresh();
      messenger.showSnackBar(const SnackBar(content: Text('Phone number updated.')));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not update your phone number. Check your connection.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canChange = _user.canChangeName;
    final lockedUntil = _user.nameLockedUntil;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Edit Profile')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (canChange)
                  WarningNote(
                    message:
                        'You can change your name only once every '
                        '${AccountPolicy.nameChangeCooldownDays} days. After you change it, '
                        'it stays locked, so make sure it is correct.',
                  )
                else
                  WarningNote(
                    icon: Icons.lock_rounded,
                    message:
                        'Your name is locked until ${_date(lockedUntil!)}. '
                        'You changed it recently and can change it again after that date.',
                  ),
                const SizedBox(height: 18),
                NameFields(
                  first: _firstController,
                  middle: _middleController,
                  last: _lastController,
                  enabled: canChange && !_busy,
                ),
                const SizedBox(height: 14),
                DobField(value: _user.dob), // read-only: can never be changed
                const SizedBox(height: 6),
                Text(
                  "Your date of birth can't be changed.",
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                ),
                if (_user.email.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  TextFormField(
                    initialValue: _user.email,
                    enabled: false,
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                ],
                const SizedBox(height: 14),
                PhoneField(
                  country: _country,
                  controller: _phoneController,
                  onCountryChanged: (picked) => setState(() => _country = picked),
                  enabled: !_busy,
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: _busy ? null : _savePhone,
                  child: const Text('Save phone number'),
                ),
                const SizedBox(height: 24),
                if (canChange)
                  ElevatedButton(
                    onPressed: _busy ? null : _save,
                    child: _busy
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Save changes'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
