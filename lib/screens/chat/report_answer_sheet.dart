import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/firestore_service.dart';
import '../../services/user_provider.dart';

/// Lets a person flag an AI answer (harmful, wrong, inappropriate...).
/// Returns true if a report was sent.
Future<bool> showReportAnswerSheet(
  BuildContext context, {
  required String question,
  required String answer,
}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _ReportSheet(question: question, answer: answer),
  );
  return sent ?? false;
}

class _ReportSheet extends StatefulWidget {
  final String question;
  final String answer;

  const _ReportSheet({required this.question, required this.answer});

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  static const List<String> _reasons = [
    'Harmful or offensive',
    'Wrong or misleading',
    'Not appropriate for students',
    'Other',
  ];

  final TextEditingController _note = TextEditingController();
  String? _reason;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reason;
    final user = context.read<UserProvider>().user;
    if (reason == null || user == null) return;

    final firestore = context.read<FirestoreService>();
    final navigator = Navigator.of(context);

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      await firestore
          .submitAiReport(
            userId: user.uid,
            userName: user.name,
            question: widget.question,
            answer: widget.answer,
            reason: reason,
            note: _note.text.trim(),
          )
          .timeout(const Duration(seconds: 20));
      navigator.pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = 'Could not send the report. Check your connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Report this answer', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              'Tell us what is wrong. We review reports to make the assistant better.',
              style: TextStyle(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final reason in _reasons)
                  ChoiceChip(
                    label: Text(reason),
                    selected: _reason == reason,
                    onSelected: _sending ? null : (_) => setState(() => _reason = reason),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _note,
              enabled: !_sending,
              maxLength: 300,
              maxLines: 3,
              minLines: 1,
              decoration: const InputDecoration(
                hintText: 'Anything else we should know? (optional)',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _sending ? null : () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: (_reason == null || _sending) ? null : _submit,
                    child: _sending
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Send report'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
