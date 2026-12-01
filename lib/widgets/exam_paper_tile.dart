import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/exam_paper.dart';
import '../services/firestore_service.dart';
import '../services/storage_service.dart';
import '../services/user_provider.dart';
import '../theme/app_theme.dart';
import 'confirm_delete.dart';

/// One exam paper row — used inside a date folder, and in search results
/// (where [showDate] adds the exam date, since results span many dates).
///
/// Admins also get a delete button. Pass [onDeleted] to be told when a paper
/// was removed (so the list can refresh); without it no button is shown.
class ExamPaperTile extends StatelessWidget {
  final ExamPaper paper;
  final bool showDate;
  final VoidCallback? onDeleted;

  const ExamPaperTile({
    super.key,
    required this.paper,
    this.showDate = false,
    this.onDeleted,
  });

  Future<void> _delete(BuildContext context) async {
    final confirmed = await confirmDelete(
      context,
      title: 'Delete this paper?',
      message: '"${paper.subject}" will be removed for everyone, '
          "along with its PDF. This can't be undone.",
    );
    if (!confirmed || !context.mounted) return;

    final firestore = context.read<FirestoreService>();
    final storage = context.read<StorageService>();
    final messenger = ScaffoldMessenger.of(context);

    try {
      // The record is the source of truth: remove it first.
      await firestore.deleteExamPaper(paper.id);

      // Then tidy up the PDF in the background — best effort, never blocks.
      unawaited(storage.deleteFiles([paper.fileUrl]));

      messenger.showSnackBar(const SnackBar(content: Text('Paper deleted.')));
      onDeleted?.call();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not delete the paper: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<UserProvider>().user?.isAdmin ?? false;

    final subtitle = showDate
        ? 'Semester ${paper.semester} • ${DateFormat('MMM d, yyyy').format(paper.examDate)}'
        : 'Semester ${paper.semester}';

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppTheme.secondary.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.picture_as_pdf_rounded,
              color: AppTheme.secondary),
        ),
        title: Text(paper.subject, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(subtitle),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!paper.verified)
              Tooltip(
                message: 'Pending admin verification',
                child: Icon(Icons.hourglass_top_rounded,
                    color: Colors.grey.shade400, size: 18),
              )
            else
              const Icon(Icons.download_rounded, color: AppTheme.primary),
            if (isAdmin && onDeleted != null)
              IconButton(
                tooltip: 'Delete paper',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_outline_rounded,
                    color: AppTheme.danger),
                onPressed: () => _delete(context),
              ),
          ],
        ),
        onTap: () => launchUrl(Uri.parse(paper.fileUrl)),
      ),
    );
  }
}
