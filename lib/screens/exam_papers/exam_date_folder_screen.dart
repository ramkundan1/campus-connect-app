import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/exam_paper.dart';
import '../../services/firestore_service.dart';
import '../../widgets/exam_paper_tile.dart';

class ExamDateFolderScreen extends StatefulWidget {
  final ExamType examType;
  final DateTime date;

  /// Called after a paper in this folder was deleted, so the folder list behind
  /// this screen can refresh too (a folder with no papers left disappears).
  final VoidCallback? onChanged;

  const ExamDateFolderScreen({
    super.key,
    required this.examType,
    required this.date,
    this.onChanged,
  });

  @override
  State<ExamDateFolderScreen> createState() => _ExamDateFolderScreenState();
}

class _ExamDateFolderScreenState extends State<ExamDateFolderScreen> {
  late Future<List<ExamPaper>> _papersFuture;

  @override
  void initState() {
    super.initState();
    _papersFuture = context.read<FirestoreService>().fetchExamPapersForDate(
          examType: widget.examType,
          date: widget.date,
        );
  }

  void _reload() {
    setState(() {
      _papersFuture = context.read<FirestoreService>().fetchExamPapersForDate(
            examType: widget.examType,
            date: widget.date,
          );
    });
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(DateFormat('MMMM d, yyyy').format(widget.date)),
      ),
      body: FutureBuilder<List<ExamPaper>>(
        future: _papersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final papers = snapshot.data ?? [];

          if (papers.isEmpty) {
            return const Center(child: Text('No papers found for this date.'));
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: papers.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final paper = papers[index];

              return ExamPaperTile(paper: paper, onDeleted: _reload);
            },
          );
        },
      ),
    );
  }
}
