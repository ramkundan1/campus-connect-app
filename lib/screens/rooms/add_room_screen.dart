import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../models/room_listing.dart';
import '../../services/firestore_service.dart';
import '../../services/storage_service.dart';
import '../../services/user_provider.dart';
import '../../widgets/photo_manager.dart';

/// Creates a new room listing, or — when [existingRoom] is given —
/// edits that listing. One screen for both so the form can't drift
/// out of sync between "add" and "edit".
class AddRoomScreen extends StatefulWidget {
  final RoomListing? existingRoom;

  const AddRoomScreen({super.key, this.existingRoom});

  @override
  State<AddRoomScreen> createState() => _AddRoomScreenState();
}

class _AddRoomScreenState extends State<AddRoomScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _priceController = TextEditingController();
  final _addressController = TextEditingController();
  final _phoneController = TextEditingController();

  bool _water = false;
  bool _internet = false;
  bool _bathroom = false;
  bool _kitchen = false;
  bool _parking = false;
  bool _electricity = false;

  // Photos already saved on the listing (edit mode) — removable —
  // and newly picked local files waiting to be uploaded.
  final List<String> _existingPhotoUrls = [];
  final List<XFile> _photos = [];
  bool _busy = false;

  bool get _isEditing => widget.existingRoom != null;

  @override
  void initState() {
    super.initState();

    final room = widget.existingRoom;
    if (room == null) return;

    _titleController.text = room.title;
    _descriptionController.text = room.description;
    _priceController.text = room.price == room.price.roundToDouble()
        ? room.price.toStringAsFixed(0)
        : room.price.toString();
    _addressController.text = room.address;
    _phoneController.text = room.ownerPhone;

    _water = room.amenities.water;
    _internet = room.amenities.internet;
    _bathroom = room.amenities.attachedBathroom;
    _kitchen = room.amenities.kitchen;
    _parking = room.amenities.parking;
    _electricity = room.amenities.electricityIncluded;

    _existingPhotoUrls.addAll(room.photoUrls);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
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

    setState(() {
      _photos.addAll(picked);
    });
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

      final amenities = RoomAmenities(
        water: _water,
        internet: _internet,
        attachedBathroom: _bathroom,
        kitchen: _kitchen,
        parking: _parking,
        electricityIncluded: _electricity,
      );

      final price = double.tryParse(_priceController.text.trim()) ?? 0;

      final String message;

      if (_isEditing) {
        await _saveEdits(user, firestoreService, storageService, amenities, price);

        message = user.isAdmin
            ? 'Listing updated.'
            : 'Listing updated. An admin will re-verify it before it shows as Verified again.';
      } else {
        await _createListing(user, firestoreService, storageService, amenities, price);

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
            content: Text('Failed to ${_isEditing ? 'save' : 'list'} room: $e'),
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
    RoomAmenities amenities,
    double price,
  ) async {
    // Firestore needs the doc's own ID to organize the photo
    // storage path, so create the doc first with no photos,
    // then upload photos and patch the URLs in.
    final room = RoomListing(
      id: '',
      ownerId: user.uid,
      ownerName: user.name,
      ownerPhone: _phoneController.text.trim(),
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
      price: price,
      address: _addressController.text.trim(),
      photoUrls: const [],
      amenities: amenities,
      availability: RoomAvailability.available,
      // Admin-created listings publish immediately verified —
      // same reasoning as exam papers: the creator IS the
      // verifier. Business-created listings still go through
      // the normal pending-approval queue.
      verified: user.isAdmin,
      avgRating: 0,
      ratingCount: 0,
      createdAt: DateTime.now(),
    );

    final docRef = await firestoreService.createRoomListingAndGetRef(room);

    if (_photos.isNotEmpty) {
      final urls = <String>[];
      for (int i = 0; i < _photos.length; i++) {
        final url = await storageService.uploadRoomPhoto(
          file: _photos[i],
          roomId: docRef.id,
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
    RoomAmenities amenities,
    double price,
  ) async {
    final room = widget.existingRoom!;

    // Kept photos + newly uploaded ones. New files get timestamped
    // names so they can never overwrite a photo already in storage
    // (create mode names its files photo_0, photo_1, ...).
    final urls = List<String>.from(_existingPhotoUrls);
    for (int i = 0; i < _photos.length; i++) {
      final url = await storageService.uploadRoomPhoto(
        file: _photos[i],
        roomId: room.id,
        fileName: 'photo_${DateTime.now().millisecondsSinceEpoch}_$i.jpg',
      );
      urls.add(url);
    }

    // Only the editable fields are sent — never rating, owner, or
    // creation data — so an edit can't clobber them.
    await firestoreService.updateRoomDetails(room.id, {
      'ownerPhone': _phoneController.text.trim(),
      'title': _titleController.text.trim(),
      'description': _descriptionController.text.trim(),
      'price': price,
      'address': _addressController.text.trim(),
      'photoUrls': urls,
      'amenities': amenities.toMap(),
      // A business edit sends the listing back through verification;
      // otherwise a listing could be approved once and then changed
      // into something else. Admin edits keep the current status.
      if (!user.isAdmin) 'verified': false,
    });

    // Photos removed in this edit: delete the files too, in the
    // background (best effort — never blocks the save).
    final removed = room.photoUrls
        .where((url) => !_existingPhotoUrls.contains(url))
        .toList();
    unawaited(storageService.deleteFiles(removed));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit Room' : 'List a Room')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _titleController,
                  decoration: const InputDecoration(labelText: 'Title (e.g. "2BHK near main gate")'),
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
                  controller: _priceController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Monthly rent (Rs.)'),
                  validator: (v) =>
                      (v == null || double.tryParse(v.trim()) == null) ? 'Enter a valid number' : null,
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
                const SizedBox(height: 20),
                Text('Amenities', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                _AmenityCheckbox(
                  label: 'Water supply',
                  value: _water,
                  onChanged: (v) => setState(() => _water = v),
                ),
                _AmenityCheckbox(
                  label: 'Internet',
                  value: _internet,
                  onChanged: (v) => setState(() => _internet = v),
                ),
                _AmenityCheckbox(
                  label: 'Attached bathroom',
                  value: _bathroom,
                  onChanged: (v) => setState(() => _bathroom = v),
                ),
                _AmenityCheckbox(
                  label: 'Kitchen',
                  value: _kitchen,
                  onChanged: (v) => setState(() => _kitchen = v),
                ),
                _AmenityCheckbox(
                  label: 'Parking',
                  value: _parking,
                  onChanged: (v) => setState(() => _parking = v),
                ),
                _AmenityCheckbox(
                  label: 'Electricity included',
                  value: _electricity,
                  onChanged: (v) => setState(() => _electricity = v),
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

class _AmenityCheckbox extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _AmenityCheckbox({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      value: value,
      onChanged: (v) => onChanged(v ?? false),
      title: Text(label),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      dense: true,
    );
  }
}
