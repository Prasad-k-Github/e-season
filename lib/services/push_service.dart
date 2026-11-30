import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';

import 'package:e_season/services/ticket_api.dart';

/// Push notifications for when the app is closed or in the background (Firebase Cloud
/// Messaging). While the app is open the live stream shows notifications instead, so
/// nothing extra is drawn here. Every call is best effort: if Firebase or the permission
/// is not available the app works exactly as before.
class PushService {
  PushService._();

  static bool _started = false;
  static String? _token;
  static StreamSubscription<String>? _refresh;

  /// Asks for permission, then tells the server this phone's token (again whenever it changes).
  static Future<void> start(TicketApi api) async {
    if (_started) return;
    _started = true;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      final token = await messaging.getToken();
      if (token != null) {
        _token = token;
        await api.registerDevice(token);
      }
      _refresh = messaging.onTokenRefresh.listen((t) async {
        _token = t;
        try {
          await api.registerDevice(t);
        } catch (_) {}
      });
    } catch (_) {
      _started = false; // try again next time the dashboard opens
    }
  }

  /// Call before the session is cleared: this phone is removed from the passenger's devices.
  static Future<void> stop(TicketApi api) async {
    final token = _token;
    _started = false;
    await _refresh?.cancel();
    _refresh = null;
    _token = null;
    if (token == null) return;
    try {
      await api.unregisterDevice(token).timeout(const Duration(seconds: 4));
    } catch (_) {}
  }
}
