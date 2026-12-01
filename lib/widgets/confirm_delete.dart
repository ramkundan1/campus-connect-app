import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The standard "are you sure?" dialog for something that can't be undone.
/// Returns true only if the person taps Delete.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
          child: const Text('Delete'),
        ),
      ],
    ),
  );

  return result ?? false;
}
