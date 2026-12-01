import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Lets code outside any widget (push handlers) show an in-app banner.
/// Wired into MaterialApp in main.dart.
final GlobalKey<ScaffoldMessengerState> appMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

/// Push notifications via Firebase Cloud Messaging.
///
/// Signed-in users are subscribed to the "notices" topic (new campus
/// notices) and their device token is saved to `deviceTokens/{uid}` so the
/// server can notify them personally (e.g. "your listing was verified").
///
/// Everything here is best-effort: push is a nice-to-have, so no failure in
/// this class may ever break sign-in or any other screen.
class NotificationService {
  static const String noticesTopic = 'notices';

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Printed only in debug runs (flutter run) — silent in release builds.
  void _log(String message) {
    if (kDebugMode) debugPrint('[push] $message');
  }

  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<String>? _tokenRefreshSub;
  String? _uid;

  /// Starts push for [uid]. Safe to call repeatedly — does nothing if it is
  /// already running for that user.
  Future<void> start(String uid) async {
    if (_uid == uid) return;

    // Push needs extra setup on the web (a service worker), so the web version
    // simply runs without push notifications.
    if (kIsWeb) return;

    _uid = uid;

    try {
      final settings = await _messaging.requestPermission();
      _log('notification permission: ${settings.authorizationStatus.name}');
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        _log('notifications are blocked — turn them on in Android Settings > Apps > Campus Connect > Notifications');
        return;
      }

      await _messaging.subscribeToTopic(noticesTopic);
      _log('subscribed to topic "$noticesTopic"');

      final token = await _messaging.getToken();
      _log(token == null ? 'NO device token received' : 'device token received (${token.length} chars)');
      if (token != null) await _saveToken(uid, token);

      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub =
          _messaging.onTokenRefresh.listen((token) => _saveToken(uid, token));

      await _foregroundSub?.cancel();
      _foregroundSub = FirebaseMessaging.onMessage.listen(_showInApp);
      _log('ready — waiting for messages');
    } catch (e) {
      // Push unavailable (offline, no Play services, ...). Carry on without it.
      _log('start FAILED: $e');
    }
  }

  /// Stops push for the current user. Call this BEFORE signing out — removing
  /// the saved token needs a signed-in user.
  Future<void> stop() async {
    final uid = _uid;
    _uid = null;

    await _foregroundSub?.cancel();
    await _tokenRefreshSub?.cancel();
    _foregroundSub = null;
    _tokenRefreshSub = null;

    if (uid == null) return;

    try {
      await _messaging.unsubscribeFromTopic(noticesTopic);
      await _db.collection('deviceTokens').doc(uid).delete();
      await _messaging.deleteToken();
    } catch (_) {
      // Worst case this device keeps its old token until it expires.
    }
  }

  Future<void> _saveToken(String uid, String token) async {
    try {
      await _db.collection('deviceTokens').doc(uid).set({
        'token': token,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _log('device token saved');
    } catch (e) {
      _log('could not save the device token: $e');
    }
  }

  // While the app is open Android doesn't draw a notification, so show a
  // banner inside the app instead.
  void _showInApp(RemoteMessage message) {
    final notification = message.notification;
    _log('message arrived while the app is open: ${notification?.title}');
    final messenger = appMessengerKey.currentState;
    if (notification == null || messenger == null) return;

    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (notification.title != null)
              Text(
                notification.title!,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            if (notification.body != null) Text(notification.body!),
          ],
        ),
      ),
    );
  }
}
