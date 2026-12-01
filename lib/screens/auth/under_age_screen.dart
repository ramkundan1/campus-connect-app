import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/account_policy.dart';
import '../../services/user_provider.dart';
import '../../theme/app_theme.dart';

/// Shown if a signed-in account's date of birth makes them younger than the
/// minimum age. They can't go any further.
class UnderAgeScreen extends StatelessWidget {
  const UnderAgeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.danger.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.block_rounded, size: 44, color: AppTheme.danger),
                ),
                const SizedBox(height: 24),
                Text(
                  'You must be ${AccountPolicy.minimumAgeYears} or older',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                Text(
                  'Campus Connect is for people aged ${AccountPolicy.minimumAgeYears} and over, '
                  "so you can't use this account.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade700, height: 1.4),
                ),
                const SizedBox(height: 28),
                OutlinedButton(
                  onPressed: () => context.read<UserProvider>().signOut(),
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
