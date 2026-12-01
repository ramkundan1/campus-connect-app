import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/review.dart';
import '../../services/firestore_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/search_widgets.dart';

/// Admin tool: the most recent reviews across all listings, with the option
/// to remove fake or abusive ones. Removing a review also takes it back out
/// of the listing's average rating.
class ReviewModerationScreen extends StatefulWidget {
  const ReviewModerationScreen({super.key});

  @override
  State<ReviewModerationScreen> createState() => _ReviewModerationScreenState();
}

class _LoadedReviews {
  final List<Review> reviews;
  final Map<String, String> titles; // "<type>_<listingId>" -> listing name

  const _LoadedReviews(this.reviews, this.titles);
}

class _ReviewModerationScreenState extends State<ReviewModerationScreen> {
  late Future<_LoadedReviews> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_LoadedReviews> _load() async {
    final firestore = context.read<FirestoreService>();
    final reviews = await firestore.fetchRecentReviews();
    final titles = await firestore.fetchReviewedListingTitles(reviews);
    return _LoadedReviews(reviews, titles);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _confirmDelete(Review review, String listingTitle) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove this review?'),
        content: Text(
          'The ${review.rating.toStringAsFixed(1)}-star review by '
          '${review.userName} on "$listingTitle" will be deleted and the '
          "listing's rating recalculated.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<FirestoreService>().deleteReviewAndAdjust(review);
      messenger.showSnackBar(const SnackBar(content: Text('Review removed.')));
      if (mounted) _reload();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not remove the review: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Moderate Reviews')),
      body: RefreshIndicator(
        onRefresh: () async {
          _reload();
          await _future;
        },
        child: FutureBuilder<_LoadedReviews>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return ListView(
                children: [
                  const SizedBox(height: 120),
                  SearchMessage(
                    icon: Icons.wifi_off_rounded,
                    message: 'Could not load reviews. Check your connection.',
                    actionLabel: 'Retry',
                    onAction: _reload,
                  ),
                ],
              );
            }

            final loaded = snapshot.data!;
            if (loaded.reviews.isEmpty) {
              return ListView(
                children: const [
                  SizedBox(height: 120),
                  SearchMessage(
                    icon: Icons.reviews_rounded,
                    message: 'No reviews yet.',
                  ),
                ],
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: loaded.reviews.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final review = loaded.reviews[index];
                final isRestaurant =
                    review.targetType == ReviewTargetType.restaurant;
                final key =
                    '${isRestaurant ? 'restaurant' : 'room'}_${review.targetId}';
                final title = loaded.titles[key] ?? 'Deleted listing';

                return Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          isRestaurant
                              ? Icons.restaurant_rounded
                              : Icons.home_rounded,
                          color: AppTheme.primary,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '★ ${review.rating.toStringAsFixed(1)}  ·  '
                                '${review.userName}  ·  '
                                '${DateFormat('MMM d, yyyy').format(review.createdAt)}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              if (review.comment.trim().isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(review.comment),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove review',
                          icon: const Icon(Icons.delete_outline_rounded,
                              color: AppTheme.danger),
                          onPressed: () => _confirmDelete(review, title),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
