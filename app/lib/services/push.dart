import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../core/config.dart';
import '../core/store.dart';

String _savedFor = '';

/// Registers this phone for push notifications. Runs only on Android with real Firebase.
/// Every notification is also listed inside the app, so a failure here is harmless.
Future<void> registerPush(String uid) async {
  if (kIsWeb || backendMode != 'firebase' || _savedFor == uid) return;
  _savedFor = uid;
  try {
    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission();
    final token = await messaging.getToken();
    if (token != null) await store.call('savePushToken', {'token': token});
  } catch (e) {
    _savedFor = '';
    debugPrint('Push registration failed: $e');
  }
}
