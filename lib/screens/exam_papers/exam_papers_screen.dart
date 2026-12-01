import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/exam_paper.dart';
import '../../services/firestore_service.dart';
import '../../services/user_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/exam_paper_tile.dart';
import '../../widgets/search_widgets.dart';
import 'exam_date_folder_screen.dart';
import 'upload_exam_paper_screen.dart';

class ExamPapersScreen extends StatefulWidget {
  const ExamPapersScreen({super.key});

  @override
  State<ExamPapersScreen> createState() => _ExamPapersScreenState();
}

class _ExamPapersScreenState extends State<ExamPapersScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Exam Papers'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppTheme.primary,
          unselectedLabelColor: AppTheme.textSecondary,
          indicatorColor: AppTheme.primary,
          tabs: const [
            Tab(text: 'Regular'),
            Tab(text: 'Back Exam'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _DateFolderList(examType: ExamType.regular),
          _DateFolderList(examType: ExamType.back),
        ],
      ),
      floatingActionButton: (context.watch<UserProvider>().user?.isAdmin ?? false)
          ? FloatingActionButton.extended(
              // Four tabs stay mounted at once (IndexedStack), so their buttons can't
              // all share Flutter's default hero tag.
              heroTag: null,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => UploadExamPaperScreen(
                    initialExamType: _tabController.index == 0
                        ? ExamType.regular
                        : ExamType.back,
                  ),
                ),
              ),
              icon: const Icon(Icons.upload_file_rounded),
              label: const Text('Upload'),
            )
          : null,
    );
  }
}

class _DateFolderList extends StatefulWidget {
  final ExamType examType;

  const _DateFolderList({required this.examType});

  @override
  State<_DateFolderList> createState() => _DateFolderListState();
}

class _DateFolderListState extends State<_DateFolderList>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  late Future<List<DateTime>> _datesFuture;

  // Every paper of this exam type — loaded the first time the user
  // searches, then filtered on the device as they type.
  Future<List<ExamPaper>>? _allPapers;

  @override
  void initState() {
    super.initState();
    _datesFuture =
        context.read<FirestoreService>().fetchExamDateSections(widget.examType);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _allPapers = null;
      _datesFuture =
          context.read<FirestoreService>().fetchExamDateSections(widget.examType);
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: SearchField(
            controller: _searchController,
            hint: 'Search by subject or semester',
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        Expanded(
          child: _query.trim().isEmpty ? _buildFolders() : _buildSearchResults(),
        ),
      ],
    );
  }

  Widget _buildSearchResults() {
    _allPapers ??=
        context.read<FirestoreService>().fetchExamPapersForType(widget.examType);

    final words = _query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();

    return FutureBuilder<List<ExamPaper>>(
      future: _allPapers,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return SearchMessage(
            icon: Icons.wifi_off_rounded,
            message: 'Could not load papers. Check your connection.',
            actionLabel: 'Retry',
            onAction: () => setState(() => _allPapers = null),
          );
        }

        final results = (snapshot.data ?? <ExamPaper>[]).where((paper) {
          final haystack =
              '${paper.subject} semester ${paper.semester}'.toLowerCase();
          // Every typed word has to appear somewhere.
          return words.every((word) => haystack.contains(word));
        }).toList();

        if (results.isEmpty) {
          return const SearchMessage(
            icon: Icons.search_off_rounded,
            message: 'No papers match your search.',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          itemCount: results.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) =>
              ExamPaperTile(
                paper: results[index],
                showDate: true,
                onDeleted: _refresh,
              ),
        );
      },
    );
  }

  Widget _buildFolders() {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: FutureBuilder<List<DateTime>>(
        future: _datesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final dates = snapshot.data ?? [];

          if (dates.isEmpty) {
            return ListView(
              children: [
                const SizedBox(height: 140),
                Icon(Icons.folder_off_rounded, size: 40, color: Colors.grey.shade400),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    'No papers uploaded yet.',
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                ),
              ],
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: dates.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final date = dates[index];

              return Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.folder_rounded, color: AppTheme.primary),
                  ),
                  title: Text(DateFormat('MMMM d, yyyy').format(date),
                      style: Theme.of(context).textTheme.titleMedium),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ExamDateFolderScreen(
                        examType: widget.examType,
                        date: date,
                        onChanged: _refresh,
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
