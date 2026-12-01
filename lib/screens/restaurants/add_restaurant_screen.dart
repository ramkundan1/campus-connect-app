import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../models/restaurant_listing.dart';
import '../../services/firestore_service.dart';
import '../../services/storage_service.dart';
import '../../services/user_provider.dart';
import '../../widgets/photo_manager.dart';

/// Creates a new restaurant listing, or — when [existingRestaurant] is
/// given — edits that listing. One screen for both so the form can't
/// drift out of sync between "add" and "edit".
class AddRestaurantScreen extends StatefulWidget {
  final RestaurantListing? existingRestaurant;

  const AddRestaurantScreen({super.key, this.existingRestaurant});

  @override
  State<AddRestaurantScreen> createState() => _AddRestaurantScreenState();
}

class _AddRestaurantScreenState extends State<AddRestaurantScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _addressController = TextEditingController();
  final _phoneController = TextEditingController();
  final _cuisineController = TextEditingController();

  // Photos already saved on the listing (edit mode) — removable —
  // and newly picked local files waiting to be uploaded.
  final List<String> _existingPhotoUrls = [];
  final List<XFile> _photos = [];
  bool _busy = false;

  bool get _isEditing => widget.existingRestaurant != null;

  @override
  void initState() {
    super.initState();

    final restaurant = widget.existingRestaurant;
    if (restaurant == null) return;

    _nameController.text = restaurant.name;
    _descriptionController.text = restaurant.description;
    _addressController.text = restaurant.address;
    _phoneController.text = restaurant.phone;
    _cuisineController.text = restaurant.cuisineTags.join(', ');

    _existingPhotoUrls.addAll(restaurant.photoUrls);
  }

  List<String> _parseCuisineTags() {
    return _cuisineController.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _cuisineController.dispose();
    super.dispose();
  }

  Future<void> _pickPhotos() async {
    final picker = ImagePicker();
    final picked = await picker.pickMultiImage(
      imageQuality: 80,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (picked.isEmpty || !mounted) return;
    setState(() => _photos.addAll(picked));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _busy = true);

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    try {
      final user = context.read<UserProvider>().user!;
      final firestoreService = context.read<FirestoreService>();
      final storageService = context.read<StorageService>();

      final String message;

      if (_isEditing) {
        await _saveEdits(user, firestoreService, storageService);

        message = user.isAdmin
            ? 'Listing updated.'
            : 'Listing updated. An admin will re-verify it before it shows as Verified again.';
      } else {
        await _createListing(user, firestoreService, storageService);

        message = user.isAdmin
            ? 'Listed and published!'
            : 'Listed! It\'ll show as "Unverified" until an admin approves it.';
      }

      if (mounted) {
        // `true` tells the previous screen something changed, so it
        // can refresh instead of showing stale data.
        navigator.pop(true);
        messenger.showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Failed to ${_isEditing ? 'save' : 'list'} restaurant: $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createListing(
    AppUser user,
    FirestoreService firestoreService,
    StorageService storageService,
  ) async {
    final restaurant = RestaurantListing(
      id: '',
      ownerId: user.uid,
      name: _nameController.text.trim(),
      description: _descriptionController.text.trim(),
      address: _addressController.text.trim(),
      phone: _phoneController.text.trim(),
      photoUrls: const [],
      cuisineTags: _parseCuisineTags(),
      // Admin-created listings publish immediately verified —
      // same reasoning as exam papers: the creator IS the
      // verifier. Business-created listings still go through
      // the normal pending-approval queue.
      verified: user.isAdmin,
      avgRating: 0,
      ratingCount: 0,
      createdAt: DateTime.now(),
    );

    final docRef =
        await firestoreService.createRestaurantListingAndGetRef(restaurant);

    if (_photos.isNotEmpty) {
      final urls = <String>[];
      for (int i = 0; i < _photos.length; i++) {
        final url = await storageService.uploadRestaurantPhoto(
          file: _photos[i],
          restaurantId: docRef.id,
          fileName: 'photo_$i.jpg',
        );
        urls.add(url);
      }
      await docRef.update({'photoUrls': urls});
    }
  }

  Future<void> _saveEdits(
    AppUser user,
    FirestoreService firestoreService,
    StorageService storageService,
  ) async {
    final restaurant = widget.existingRestaurant!;

    // Kept photos + newly uploaded ones. New files get timestamped
    // names so they can never overwrite a photo already in storage
    // (create mode names its files photo_0, photo_1, ...).
    final urls = List<String>.from(_existingPhotoUrls);
    for (int i = 0; i < _photos.length; i++) {
      final url = await storageService.uploadRestaurantPhoto(
        file: _photos[i],
        restaurantId: restaurant.id,
        fileName: 'photo_${DateTime.now().millisecondsSinceEpoch}_$i.jpg',
      );
      urls.add(url);
    }

    // Only the editable fields are sent — never rating, owner, or
    // creation data — so an edit can't clobber them.
    await firestoreService.updateRestaurantDetails(restaurant.id, {
      'name': _nameController.text.trim(),
      'description': _descriptionController.text.trim(),
      'address': _addressController.text.trim(),
      'phone': _phoneController.text.trim(),
      'photoUrls': urls,
      'cuisineTags': _parseCuisineTags(),
      // A business edit sends the listing back through verification;
      // otherwise a listing could be approved once and then changed
      // into something else. Admin edits keep the current status.
      if (!user.isAdmin) 'verified': false,
    });

    // Photos removed in this edit: delete the files too, in the
    // background (best effort — never blocks the save).
    final removed = restaurant.photoUrls
        .where((url) => !_existingPhotoUrls.contains(url))
        .toList();
    unawaited(storageService.deleteFiles(removed));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit Restaurant' : 'List a Restaurant')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(labelText: 'Restaurant name'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _descriptionController,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Description'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _addressController,
                  decoration: const InputDecoration(labelText: 'Address / landmark'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Contact phone'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _cuisineController,
                  decoration: const InputDecoration(
                    labelText: 'Cuisine tags (comma separated)',
                    hintText: 'Newari, Momo, Fast Food',
                  ),
                ),
                const SizedBox(height: 20),
                PhotoManager(
                  existingUrls: _existingPhotoUrls,
                  newPhotos: _photos,
                  onAdd: _pickPhotos,
                  onRemoveExisting: (i) =>
                      setState(() => _existingPhotoUrls.removeAt(i)),
                  onRemoveNew: (i) => setState(() => _photos.removeAt(i)),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : Text(_isEditing ? 'Save Changes' : 'Submit Listing'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
