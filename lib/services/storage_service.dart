import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart' show XFile;

import '../config/supabase_config.dart';

/// A readable upload failure — its message is safe to show to the user.
class StorageException implements Exception {
  final String message;

  const StorageException(this.message);

  @override
  String toString() => message;
}

/// Every upload goes through here, so no screen needs to know where files
/// actually live. Files are sent to the "upload" Edge Function, which
/// checks the caller's Firebase login and role, validates the file, and
/// stores it. The app never holds a storage key.
///
/// Each method returns the file's public URL, which is what gets saved in
/// Firestore. The method signatures are the same as when storage was on
/// Firebase, so swapping backends again only means editing this file.
class StorageService {
  Future<String> uploadExamPaper({
    required XFile file,
    required String examTypeFolder, // "regular" or "back"
    required String fileName,
  }) {
    return _upload(
      kind: 'exam_paper',
      file: file,
      fileName: fileName,
      examType: examTypeFolder,
    );
  }

  Future<String> uploadRoomPhoto({
    required XFile file,
    required String roomId,
    required String fileName,
  }) {
    // The server names photo files itself; fileName is accepted only so
    // callers don't need to change.
    return _upload(kind: 'room_photo', file: file, listingId: roomId);
  }

  Future<String> uploadRestaurantPhoto({
    required XFile file,
    required String restaurantId,
    required String fileName,
  }) {
    return _upload(kind: 'restaurant_photo', file: file, listingId: restaurantId);
  }

  Future<String> uploadNoticeFile({
    required XFile file,
    required String fileName,
  }) {
    return _upload(kind: 'notice_file', file: file, fileName: fileName);
  }

  /// Best-effort cleanup of files nothing points at any more (a deleted
  /// listing, a photo removed during an edit). It NEVER throws: if it
  /// fails the file is simply left behind, and that must not block or fail
  /// the user's real action. The server only deletes files the caller
  /// uploaded themselves (admins: any file).
  Future<void> deleteFiles(List<String> urls) async {
    if (urls.isEmpty || !SupabaseConfig.isConfigured) return;

    try {
      final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (idToken == null) return;

      await http
          .post(
            Uri.parse(SupabaseConfig.uploadFunctionUrl),
            headers: {
              'Authorization': 'Bearer $idToken',
              'Content-Type': 'application/json',
              'x-action': 'remove',
            },
            body: jsonEncode({'urls': urls}),
          )
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      // Leave the files in place; cleanup is best-effort only.
    }
  }

  Future<String> _upload({
    required String kind,
    required XFile file,
    String? fileName,
    String? listingId,
    String? examType,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      throw const StorageException(
        'File uploads are not set up yet (Supabase project URL missing).',
      );
    }

    final user = FirebaseAuth.instance.currentUser;
    final idToken = await user?.getIdToken(); // refreshes it if it expired
    if (idToken == null) {
      throw const StorageException('Please sign in again to upload files.');
    }

    try {
      final bytes = await file.readAsBytes();

      final response = await http
          .post(
            Uri.parse(SupabaseConfig.uploadFunctionUrl),
            headers: {
              'Authorization': 'Bearer $idToken',
              'Content-Type': 'application/octet-stream',
              'x-upload-kind': kind,
              if (listingId != null) 'x-listing-id': listingId,
              if (examType != null) 'x-exam-type': examType,
              if (fileName != null) 'x-file-name': Uri.encodeComponent(fileName),
            },
            body: bytes,
          )
          .timeout(const Duration(seconds: 90));

      Map<String, dynamic> body = {};
      try {
        body = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {
        // Non-JSON error page — fall through to the generic message.
      }

      final url = body['url'];
      if (response.statusCode == 200 && url is String) return url;

      // Our function replies {"error": "..."}; Supabase's own gateway
      // replies {"message": "..."} (e.g. "Invalid JWT" if the function's
      // "Verify JWT" switch is still on).
      final reason = (body['error'] ?? body['message'])?.toString();
      throw StorageException(
        reason ?? 'Upload failed (error ${response.statusCode}).',
      );
    } on TimeoutException {
      throw const StorageException(
        'The upload took too long. Check your connection and try again.',
      );
    } on SocketException {
      throw const StorageException(
        'No internet connection. Check your connection and try again.',
      );
    } on http.ClientException {
      throw const StorageException(
        'Could not reach the server. Check your connection and try again.',
      );
    }
  }
}
