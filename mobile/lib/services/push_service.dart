import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:minepro_app/services/api_client.dart';

/// Manages Firebase Cloud Messaging initialization, permission prompts, and token sync.
class PushService {
  final ApiClient api;
  StreamSubscription<String>? _registeredSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  String? _currentToken;

  PushService(this.api);

  String get _platform {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return 'ios';
      default:
        return 'android';
    }
  }

  Future<void> init({
    void Function(String title, String body, Map<String, dynamic> data)?
        onForegroundMessage,
  }) async {
    // Only mobile & web support FirebaseMessaging cleanly; skip desktop targets.
    if (!kIsWeb &&
        defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      _registeredSub = messaging.onRegistered.listen((fid) async {
        if (fid.isEmpty || !api.isAuthenticated) return;
        _currentToken = fid;
        try {
          await api.registerPushToken(token: fid, platform: _platform);
        } catch (_) {}
      });

      await messaging.register();

      _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
        final notif = message.notification;
        if (notif != null && onForegroundMessage != null) {
          onForegroundMessage(
            notif.title ?? 'Mine Pro',
            notif.body ?? '',
            message.data,
          );
        }
      });
    } catch (_) {
      // Gracefully no-op when google-services.json is not yet present.
    }
  }

  Future<void> unregister() async {
    final token = _currentToken;
    if (token == null || token.isEmpty) return;
    try {
      await api.unregisterPushToken(token);
    } catch (_) {}
    _currentToken = null;
  }

  void dispose() {
    _registeredSub?.cancel();
    _foregroundSub?.cancel();
  }
}
