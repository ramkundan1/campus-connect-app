import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/supabase_config.dart';

/// Asks the server to send a push notification. Only admins are allowed to —
/// the server checks the caller's Firebase login and role, so this app can't
/// be used to spam students even if it's modified.
///
/// Best-effort: it never throws, so a failed push can't fail the action
/// (posting a notice, approving a listing) that triggered it.
class NotifyService {
  /// Tells every student a new notice was posted.
  Future<void> newNotice({required String title, required String body}) {
    return _send({'type': 'notice', 'title': title, 'body': body});
  }

  /// Tells a listing's owner that an admin verified it.
  Future<void> listingApproved({
    required String ownerId,
    required String listingTitle,
  }) {
    return _send({
      'type': 'listing_approved',
      'ownerId': ownerId,
      'title': listingTitle,
    });
  }

  // Printed only in debug runs (flutter run) — silent in release builds.
  void _log(String message) {
    if (kDebugMode) debugPrint('[push] $message');
  }

  Future<void> _send(Map<String, dynamic> payload) async {
    if (!SupabaseConfig.isConfigured) {
      _log('notify skipped: Supabase address not configured');
      return;
    }

    try {
      final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (idToken == null) {
        _log('notify skipped: not signed in');
        return;
      }

      // Same server function that handles uploads; the x-action header picks
      // the job.
      final response = await http
          .post(
            Uri.parse(SupabaseConfig.uploadFunctionUrl),
            headers: {
              'Authorization': 'Bearer $idToken',
              'Content-Type': 'application/json',
              'x-action': 'notify',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 20));

      _log('notify ${payload['type']} -> HTTP ${response.statusCode} ${response.body}');
    } catch (e) {
      // Nobody gets a push this time; the action itself already succeeded.
      _log('notify FAILED: $e');
    }
  }
}
