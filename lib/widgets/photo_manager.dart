import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show XFile;

/// Photo strip used by the add/edit listing screens: shows photos that
/// are already saved (network) plus any newly picked ones (local files),
/// each with a remove button, followed by an "add photos" button.
///
/// Stateless on purpose — the parent screen owns the lists, so removing
/// a photo is just a setState there.
class PhotoManager extends StatelessWidget {
  final List<String> existingUrls;
  final List<XFile> newPhotos;
  final void Function(int index) onRemoveExisting;
  final void Function(int index) onRemoveNew;
  final VoidCallback onAdd;

  const PhotoManager({
    super.key,
    required this.existingUrls,
    required this.newPhotos,
    required this.onRemoveExisting,
    required this.onRemoveNew,
    required this.onAdd,
  });

  static const double _thumbSize = 84;

  @override
  Widget build(BuildContext context) {
    final total = existingUrls.length + newPhotos.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (total > 0) ...[
          SizedBox(
            height: _thumbSize,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: total,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final isExisting = index < existingUrls.length;

                final Widget image = isExisting
                    ? CachedNetworkImage(
                        imageUrl: existingUrls[index],
                        width: _thumbSize,
                        height: _thumbSize,
                        fit: BoxFit.cover,
                        placeholder: (_, __) =>
                            Container(color: Colors.grey.shade200),
                        errorWidget: (_, __, ___) => Container(
                          color: Colors.grey.shade200,
                          child: const Icon(Icons.broken_image_rounded,
                              color: Colors.grey),
                        ),
                      )
                    : _LocalThumb(
                        file: newPhotos[index - existingUrls.length],
                        size: _thumbSize,
                      );

                return Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: image,
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: GestureDetector(
                        onTap: () => isExisting
                            ? onRemoveExisting(index)
                            : onRemoveNew(index - existingUrls.length),
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close_rounded,
                              size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        OutlinedButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add_photo_alternate_rounded),
          label: Text(total == 0 ? 'Add Photos' : 'Add more photos'),
        ),
      ],
    );
  }
}

/// A just-picked photo. Reads the bytes once (a browser has no file path to
/// open, so this works the same on phones and on the web).
class _LocalThumb extends StatefulWidget {
  final XFile file;
  final double size;

  const _LocalThumb({required this.file, required this.size});

  @override
  State<_LocalThumb> createState() => _LocalThumbState();
}

class _LocalThumbState extends State<_LocalThumb> {
  late final Future<Uint8List> _bytes = widget.file.readAsBytes();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _bytes,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null) {
          return Container(
            width: widget.size,
            height: widget.size,
            color: Colors.grey.shade200,
          );
        }
        return Image.memory(
          data,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.cover,
        );
      },
    );
  }
}
