import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/room_listing.dart';
import '../../services/firestore_service.dart';
import '../../services/user_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/paginated_list_view.dart';
import '../../widgets/rating_stars.dart';
import '../../widgets/search_widgets.dart';
import 'add_room_screen.dart';
import 'room_detail_screen.dart';

enum RoomSort { topRated, priceLow, priceHigh, newest }

const Map<RoomSort, String> _sortLabels = {
  RoomSort.topRated: 'Top rated',
  RoomSort.priceLow: 'Price: low to high',
  RoomSort.priceHigh: 'Price: high to low',
  RoomSort.newest: 'Newest',
};

class _AmenityOption {
  final String key;
  final String label;

  const _AmenityOption(this.key, this.label);
}

const List<_AmenityOption> _amenityOptions = [
  _AmenityOption('water', 'Water'),
  _AmenityOption('internet', 'Internet'),
  _AmenityOption('bathroom', 'Attached bathroom'),
  _AmenityOption('kitchen', 'Kitchen'),
  _AmenityOption('parking', 'Parking'),
  _AmenityOption('electricity', 'Electricity included'),
];

bool _hasAmenity(RoomAmenities amenities, String key) {
  switch (key) {
    case 'water':
      return amenities.water;
    case 'internet':
      return amenities.internet;
    case 'bathroom':
      return amenities.attachedBathroom;
    case 'kitchen':
      return amenities.kitchen;
    case 'parking':
      return amenities.parking;
    case 'electricity':
      return amenities.electricityIncluded;
    default:
      return false;
  }
}

class _RoomFilters {
  final double? minPrice;
  final double? maxPrice;
  final Set<String> amenities;
  final RoomSort sort;

  const _RoomFilters({
    this.minPrice,
    this.maxPrice,
    this.amenities = const <String>{},
    this.sort = RoomSort.topRated,
  });

  /// How many filter groups are on — shown as the badge on the button.
  int get activeCount =>
      ((minPrice != null || maxPrice != null) ? 1 : 0) +
      amenities.length +
      (sort != RoomSort.topRated ? 1 : 0);
}

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key});

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _query = '';
  _RoomFilters _filters = const _RoomFilters();
  bool _onlyAvailable = false;
  int _listRebuildKey = 0;

  // Loaded once, the first time search/filters are used, then filtered on
  // the device as the user types. Dropped whenever a listing changes.
  Future<List<RoomListing>>? _allRooms;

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
        _allRooms = null;
      });

  void _clearAll() {
    _searchController.clear();
    setState(() {
      _query = '';
      _filters = const _RoomFilters();
    });
  }

  List<RoomListing> _applyFilters(List<RoomListing> all) {
    final words = _query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();

    final results = all.where((room) {
      if (_onlyAvailable && room.availability != RoomAvailability.available) {
        return false;
      }

      final minPrice = _filters.minPrice;
      final maxPrice = _filters.maxPrice;
      if (minPrice != null && room.price < minPrice) return false;
      if (maxPrice != null && room.price > maxPrice) return false;

      for (final key in _filters.amenities) {
        if (!_hasAmenity(room.amenities, key)) return false;
      }

      if (words.isEmpty) return true;

      final haystack = [
        room.title,
        room.address,
        room.description,
        ...room.amenities.labels,
      ].join(' ').toLowerCase();

      // Every typed word has to appear somewhere in the listing.
      return words.every((word) => haystack.contains(word));
    }).toList();

    switch (_filters.sort) {
      case RoomSort.topRated:
        break; // already in the server's order: verified first, then rating
      case RoomSort.priceLow:
        results.sort((a, b) => a.price.compareTo(b.price));
        break;
      case RoomSort.priceHigh:
        results.sort((a, b) => b.price.compareTo(a.price));
        break;
      case RoomSort.newest:
        results.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
    }

    return results;
  }

  Future<void> _openFilterSheet() async {
    final result = await showModalBottomSheet<_RoomFilters>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _RoomFilterSheet(initial: _filters),
    );

    if (result == null || !mounted) return;
    setState(() => _filters = result);
  }

  Widget _buildSearchResults() {
    _allRooms ??= context.read<FirestoreService>().fetchAllRooms();

    return FutureBuilder<List<RoomListing>>(
      future: _allRooms,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return SearchMessage(
            icon: Icons.wifi_off_rounded,
            message: 'Could not load rooms. Check your connection.',
            actionLabel: 'Retry',
            onAction: () => setState(() => _allRooms = null),
          );
        }

        final all = snapshot.data ?? <RoomListing>[];
        final results = _applyFilters(all);

        if (results.isEmpty) {
          return SearchMessage(
            icon: Icons.search_off_rounded,
            message: 'No rooms match your search.',
            actionLabel: 'Clear search & filters',
            onAction: _clearAll,
          );
        }

        final capped = all.length >= FirestoreService.searchLimit;
        final countText =
            '${results.length} room${results.length == 1 ? '' : 's'} found'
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
            return _RoomCard(room: results[index - 1], onChanged: _refreshList);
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
      appBar: AppBar(
        title: const Text('Rent Rooms'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilterChip(
              label: const Text('Available only'),
              selected: _onlyAvailable,
              onSelected: (value) => setState(() {
                _onlyAvailable = value;
                _listRebuildKey++; // forces PaginatedListView to re-fetch
              }),
              selectedColor: AppTheme.success.withOpacity(0.15),
              checkmarkColor: AppTheme.success,
              labelStyle: TextStyle(
                color: _onlyAvailable ? AppTheme.success : AppTheme.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
              side: BorderSide(
                color: _onlyAvailable
                    ? AppTheme.success.withOpacity(0.4)
                    : const Color(0xFFD0D5DD),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: SearchField(
                    controller: _searchController,
                    hint: 'Search rooms, areas, amenities',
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
                : PaginatedListView<RoomListing>(
                    key: ValueKey(_listRebuildKey),
                    emptyMessage: 'No rooms listed yet.',
                    fetchPage: (startAfter) => firestoreService.fetchRooms(
                      startAfter: startAfter,
                      onlyAvailable: _onlyAvailable,
                    ),
                    itemBuilder: (context, room) => _RoomCard(
                      room: room,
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
                  MaterialPageRoute(builder: (_) => const AddRoomScreen()),
                );
                if (created == true) _refreshList();
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('List a Room'),
            )
          : null,
    );
  }
}

class _RoomFilterSheet extends StatefulWidget {
  final _RoomFilters initial;

  const _RoomFilterSheet({required this.initial});

  @override
  State<_RoomFilterSheet> createState() => _RoomFilterSheetState();
}

class _RoomFilterSheetState extends State<_RoomFilterSheet> {
  late final TextEditingController _minController;
  late final TextEditingController _maxController;
  late Set<String> _amenities;
  late RoomSort _sort;

  @override
  void initState() {
    super.initState();
    final f = widget.initial;
    _minController = TextEditingController(
      text: f.minPrice == null ? '' : f.minPrice!.toStringAsFixed(0),
    );
    _maxController = TextEditingController(
      text: f.maxPrice == null ? '' : f.maxPrice!.toStringAsFixed(0),
    );
    _amenities = Set<String>.from(f.amenities);
    _sort = f.sort;
  }

  @override
  void dispose() {
    _minController.dispose();
    _maxController.dispose();
    super.dispose();
  }

  _RoomFilters _build() {
    double? min = double.tryParse(_minController.text.trim());
    double? max = double.tryParse(_maxController.text.trim());

    // Typed the other way round? Quietly swap rather than show no results.
    if (min != null && max != null && min > max) {
      final swap = min;
      min = max;
      max = swap;
    }

    return _RoomFilters(
      minPrice: min,
      maxPrice: max,
      amenities: _amenities,
      sort: _sort,
    );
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
            Text('Filter rooms', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 18),
            const Text('Monthly rent (Rs.)',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _minController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(hintText: 'Min'),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Text('to'),
                ),
                Expanded(
                  child: TextField(
                    controller: _maxController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(hintText: 'Max'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text('Must have', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _amenityOptions
                  .map(
                    (option) => FilterChip(
                      label: Text(option.label),
                      selected: _amenities.contains(option.key),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _amenities.add(option.key);
                        } else {
                          _amenities.remove(option.key);
                        }
                      }),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 20),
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
                        Navigator.of(context).pop(const _RoomFilters()),
                    child: const Text('Reset'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(_build()),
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

class _RoomCard extends StatelessWidget {
  final RoomListing room;
  final VoidCallback onChanged;

  const _RoomCard({required this.room, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final isAvailable = room.availability == RoomAvailability.available;
    final amenityLabels = room.amenities.labels;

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
            MaterialPageRoute(builder: (_) => RoomDetailScreen(room: room)),
          );
          if (changed == true) onChanged();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: room.photoUrls.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: room.photoUrls.first,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => Container(color: Colors.grey.shade200),
                          errorWidget: (_, __, ___) => Container(
                            color: Colors.grey.shade200,
                            child: const Icon(Icons.home_rounded, color: Colors.grey),
                          ),
                        )
                      : Container(
                          color: Colors.grey.shade100,
                          child: Icon(Icons.home_rounded,
                              color: Colors.grey.shade300, size: 44),
                        ),
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  child: _Badge(
                    text: isAvailable ? 'Available' : 'Occupied',
                    color: isAvailable ? AppTheme.success : AppTheme.danger,
                  ),
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: room.verified
                      ? const _Badge(
                          text: 'Verified',
                          color: AppTheme.primary,
                          icon: Icons.verified_rounded,
                        )
                      : const _Badge(
                          text: 'Unverified',
                          color: Color(0xFFB45309),
                          icon: Icons.hourglass_top_rounded,
                        ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(room.title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.place_rounded, size: 13, color: Colors.grey.shade500),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(room.address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium),
                      ),
                    ],
                  ),
                  if (amenityLabels.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: amenityLabels
                          .take(3)
                          .map((label) => Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppTheme.background,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  label,
                                  style: TextStyle(
                                      fontSize: 11, color: Colors.grey.shade700),
                                ),
                              ))
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        'Rs. ${room.price.toStringAsFixed(0)}/mo',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: AppTheme.primary,
                        ),
                      ),
                      const Spacer(),
                      RatingStars(rating: room.avgRating, count: room.ratingCount),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;

  const _Badge({required this.text, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(9),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.35),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: Colors.white, size: 12),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
