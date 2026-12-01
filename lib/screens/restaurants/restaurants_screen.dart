import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/restaurant_listing.dart';
import '../../services/firestore_service.dart';
import '../../services/user_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/paginated_list_view.dart';
import '../../widgets/rating_stars.dart';
import '../../widgets/search_widgets.dart';
import '../../widgets/unverified_pill.dart';
import 'add_restaurant_screen.dart';
import 'restaurant_detail_screen.dart';

enum RestaurantSort { topRated, mostReviewed, newest }

const Map<RestaurantSort, String> _sortLabels = {
  RestaurantSort.topRated: 'Top rated',
  RestaurantSort.mostReviewed: 'Most reviewed',
  RestaurantSort.newest: 'Newest',
};

class _RestaurantFilters {
  /// Lower-cased cuisine tags; a restaurant matches if it has ANY of them.
  final Set<String> cuisines;
  final bool verifiedOnly;
  final RestaurantSort sort;

  const _RestaurantFilters({
    this.cuisines = const <String>{},
    this.verifiedOnly = false,
    this.sort = RestaurantSort.topRated,
  });

  int get activeCount =>
      (cuisines.isNotEmpty ? 1 : 0) +
      (verifiedOnly ? 1 : 0) +
      (sort != RestaurantSort.topRated ? 1 : 0);
}

class RestaurantsScreen extends StatefulWidget {
  const RestaurantsScreen({super.key});

  @override
  State<RestaurantsScreen> createState() => _RestaurantsScreenState();
}

class _RestaurantsScreenState extends State<RestaurantsScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _query = '';
  _RestaurantFilters _filters = const _RestaurantFilters();
  int _listRebuildKey = 0;

  // Loaded once, the first time search/filters are used, then filtered on
  // the device as the user types. Dropped whenever a listing changes.
  Future<List<RestaurantListing>>? _allRestaurants;

  bool get _searching => _query.trim().isNotEmpty || _filters.activeCount > 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Reloads from the first page — called only when a listing was created,
  /// edited, or deleted, so ordinary browsing never resets the scroll.
  void _refreshList() => setState(() {
        _listRebuildKey++;
        _allRestaurants = null;
      });

  void _clearAll() {
    _searchController.clear();
    setState(() {
      _query = '';
      _filters = const _RestaurantFilters();
    });
  }

  Future<List<RestaurantListing>> _loadAll() {
    return _allRestaurants ??= context.read<FirestoreService>().fetchAllRestaurants();
  }

  List<RestaurantListing> _applyFilters(List<RestaurantListing> all) {
    final words = _query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();

    final results = all.where((restaurant) {
      if (_filters.verifiedOnly && !restaurant.verified) return false;

      if (_filters.cuisines.isNotEmpty) {
        final tags = restaurant.cuisineTags.map((t) => t.toLowerCase()).toSet();
        if (!_filters.cuisines.any(tags.contains)) return false;
      }

      if (words.isEmpty) return true;

      final haystack = [
        restaurant.name,
        restaurant.address,
        restaurant.description,
        ...restaurant.cuisineTags,
      ].join(' ').toLowerCase();

      // Every typed word has to appear somewhere in the listing.
      return words.every((word) => haystack.contains(word));
    }).toList();

    switch (_filters.sort) {
      case RestaurantSort.topRated:
        break; // already in the server's order: verified first, then rating
      case RestaurantSort.mostReviewed:
        results.sort((a, b) => b.ratingCount.compareTo(a.ratingCount));
        break;
      case RestaurantSort.newest:
        results.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
    }

    return results;
  }

  Future<void> _openFilterSheet() async {
    // The cuisine choices come from the restaurants that actually exist,
    // so load them first (cached after the first time).
    List<RestaurantListing> all = <RestaurantListing>[];
    try {
      all = await _loadAll();
    } catch (_) {
      _allRestaurants = null;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load filters. Check your connection.')),
      );
      return;
    }
    if (!mounted) return;

    // Most common cuisines first. Lower-cased key -> first spelling seen.
    final counts = <String, int>{};
    final display = <String, String>{};
    for (final restaurant in all) {
      for (final tag in restaurant.cuisineTags) {
        final key = tag.toLowerCase();
        counts[key] = (counts[key] ?? 0) + 1;
        display.putIfAbsent(key, () => tag);
      }
    }
    final keys = counts.keys.toList()
      ..sort((a, b) {
        final byCount = counts[b]!.compareTo(counts[a]!);
        return byCount != 0 ? byCount : a.compareTo(b);
      });

    final result = await showModalBottomSheet<_RestaurantFilters>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _RestaurantFilterSheet(
        initial: _filters,
        cuisineKeys: keys,
        cuisineLabels: display,
      ),
    );

    if (result == null) return;
    setState(() => _filters = result);
  }

  Widget _buildSearchResults() {
    return FutureBuilder<List<RestaurantListing>>(
      future: _loadAll(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return SearchMessage(
            icon: Icons.wifi_off_rounded,
            message: 'Could not load restaurants. Check your connection.',
            actionLabel: 'Retry',
            onAction: () => setState(() => _allRestaurants = null),
          );
        }

        final all = snapshot.data ?? <RestaurantListing>[];
        final results = _applyFilters(all);

        if (results.isEmpty) {
          return SearchMessage(
            icon: Icons.search_off_rounded,
            message: 'No restaurants match your search.',
            actionLabel: 'Clear search & filters',
            onAction: _clearAll,
          );
        }

        final capped = all.length >= FirestoreService.searchLimit;
        final countText =
            '${results.length} restaurant${results.length == 1 ? '' : 's'} found'
            '${capped ? ' (searching the top ${FirestoreService.searchLimit})' : ''}';

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
          itemCount: results.length + 1,
          separatorBuilder: (_, __) => const SizedBox(height: 14),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Text(
                countText,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5),
              );
            }
            return _RestaurantCard(
              restaurant: results[index - 1],
              onChanged: _refreshList,
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final firestoreService = context.read<FirestoreService>();
    final user = context.watch<UserProvider>().user;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Restaurants')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: SearchField(
                    controller: _searchController,
                    hint: 'Search restaurants, areas, cuisines',
                    onChanged: (value) => setState(() => _query = value),
                  ),
                ),
                const SizedBox(width: 10),
                FilterButton(
                  activeCount: _filters.activeCount,
                  onTap: _openFilterSheet,
                ),
              ],
            ),
          ),
          Expanded(
            child: _searching
                ? _buildSearchResults()
                : PaginatedListView<RestaurantListing>(
                    key: ValueKey(_listRebuildKey),
                    emptyMessage: 'No restaurants listed yet.',
                    fetchPage: (startAfter) =>
                        firestoreService.fetchRestaurants(startAfter: startAfter),
                    itemBuilder: (context, restaurant) => _RestaurantCard(
                      restaurant: restaurant,
                      onChanged: _refreshList,
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: ((user?.isBusiness ?? false) || (user?.isAdmin ?? false))
          ? FloatingActionButton.extended(
              // Four tabs stay mounted at once (IndexedStack), so their buttons can't
              // all share Flutter's default hero tag.
              heroTag: null,
              onPressed: () async {
                final created = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => const AddRestaurantScreen(),
                  ),
                );
                if (created == true) _refreshList();
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('List Restaurant'),
            )
          : null,
    );
  }
}

class _RestaurantFilterSheet extends StatefulWidget {
  final _RestaurantFilters initial;
  final List<String> cuisineKeys; // lower-cased, most common first
  final Map<String, String> cuisineLabels; // key -> how to display it

  const _RestaurantFilterSheet({
    required this.initial,
    required this.cuisineKeys,
    required this.cuisineLabels,
  });

  @override
  State<_RestaurantFilterSheet> createState() => _RestaurantFilterSheetState();
}

class _RestaurantFilterSheetState extends State<_RestaurantFilterSheet> {
  late Set<String> _cuisines;
  late bool _verifiedOnly;
  late RestaurantSort _sort;

  @override
  void initState() {
    super.initState();
    _cuisines = Set<String>.from(widget.initial.cuisines);
    _verifiedOnly = widget.initial.verifiedOnly;
    _sort = widget.initial.sort;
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
            Text('Filter restaurants',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 18),
            const Text('Cuisine', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            if (widget.cuisineKeys.isEmpty)
              Text('No cuisine tags added yet.',
                  style: TextStyle(color: Colors.grey.shade600))
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.cuisineKeys
                    .map(
                      (key) => FilterChip(
                        label: Text(widget.cuisineLabels[key] ?? key),
                        selected: _cuisines.contains(key),
                        onSelected: (selected) => setState(() {
                          if (selected) {
                            _cuisines.add(key);
                          } else {
                            _cuisines.remove(key);
                          }
                        }),
                      ),
                    )
                    .toList(),
              ),
            const SizedBox(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Verified only',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              value: _verifiedOnly,
              onChanged: (value) => setState(() => _verifiedOnly = value),
            ),
            const SizedBox(height: 4),
            const Text('Sort by', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _sortLabels.entries
                  .map(
                    (entry) => ChoiceChip(
                      label: Text(entry.value),
                      selected: _sort == entry.key,
                      onSelected: (_) => setState(() => _sort = entry.key),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        Navigator.of(context).pop(const _RestaurantFilters()),
                    child: const Text('Reset'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(
                      _RestaurantFilters(
                        cuisines: _cuisines,
                        verifiedOnly: _verifiedOnly,
                        sort: _sort,
                      ),
                    ),
                    child: const Text('Apply'),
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

class _RestaurantCard extends StatelessWidget {
  final RestaurantListing restaurant;
  final VoidCallback onChanged;

  const _RestaurantCard({required this.restaurant, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEAECF0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          final changed = await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => RestaurantDetailScreen(restaurant: restaurant),
            ),
          );
          if (changed == true) onChanged();
        },
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 104,
                child: restaurant.photoUrls.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: restaurant.photoUrls.first,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(color: Colors.grey.shade200),
                        errorWidget: (_, __, ___) => Container(
                          color: Colors.grey.shade100,
                          child: Icon(Icons.restaurant_rounded,
                              color: Colors.grey.shade300, size: 30),
                        ),
                      )
                    : Container(
                        color: Colors.grey.shade100,
                        child: Icon(Icons.restaurant_rounded,
                            color: Colors.grey.shade300, size: 30),
                      ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(restaurant.name,
                                style: Theme.of(context).textTheme.titleMedium),
                          ),
                          const SizedBox(width: 6),
                          if (restaurant.verified)
                            const Icon(Icons.verified_rounded,
                                color: AppTheme.primary, size: 16)
                          else
                            const UnverifiedPill(),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.place_rounded, size: 12, color: Colors.grey.shade500),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              restaurant.address,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      RatingStars(rating: restaurant.avgRating, count: restaurant.ratingCount),
                      if (restaurant.cuisineTags.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: restaurant.cuisineTags
                              .take(3)
                              .map((tag) => Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppTheme.secondary.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      tag,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.secondary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ))
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
