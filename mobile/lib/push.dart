import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'api.dart';
import 'config.dart';

enum PushState { notConfigured, off, denied, on }

/// Registers this phone for price alerts. Does nothing when the build has no Firebase settings.
class Push {
  Push(this._api);

  final Api _api;
  final state = ValueNotifier(PushState.notConfigured);
  String? _token;

  /// Called when a notification is tapped, with the alert it is about, if any.
  void Function(int? alertId)? onOpened;

  /// Called when a notification arrives while the app is on screen on Android, which shows nothing itself.
  void Function(String title, String body, int? alertId)? onForeground;

  static int? _alertId(RemoteMessage message) =>
      message.data['type'] == 'price_alert' ? int.tryParse('${message.data['alertId']}') : null;

  String get _platform => Config.isIos ? 'ios' : 'android';

  Future<void> start() async {
    final options = Config.firebase;
    if (options == null) return;
    try {
      await Firebase.initializeApp(options: options);
      state.value = PushState.off;
      final messaging = FirebaseMessaging.instance;
      await messaging.setForegroundNotificationPresentationOptions(alert: true, sound: true);
      messaging.onTokenRefresh.listen((token) {
        if (state.value == PushState.on) unawaited(_register(token));
      });
      FirebaseMessaging.onMessageOpenedApp.listen((message) => onOpened?.call(_alertId(message)));
      FirebaseMessaging.onMessage.listen((message) {
        final notification = message.notification;
        if (Config.isAndroid && notification != null) {
          onForeground?.call(notification.title ?? '', notification.body ?? '', _alertId(message));
        }
      });
      final initial = await messaging.getInitialMessage();
      if (initial != null) onOpened?.call(_alertId(initial));
    } catch (error) {
      debugPrint('Firebase could not start: $error');
    }
  }

  /// Asks for permission the first time, then links this phone to the signed-in user.
  Future<void> enable() async {
    if (state.value == PushState.notConfigured) return;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        state.value = PushState.denied;
        return;
      }
      // Apple delivers its own token shortly after permission; Firebase needs it first.
      if (Config.isIos) {
        for (var i = 0; i < 10 && await FirebaseMessaging.instance.getAPNSToken() == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _register(token);
    } catch (error) {
      debugPrint('Notifications could not be turned on: $error');
      state.value = PushState.off;
    }
  }

  Future<void> _register(String token) async {
    await _api.registerDevice(token, _platform);
    _token = token;
    state.value = PushState.on;
  }

  /// Unlinks this phone, so the next person to use it does not get these alerts.
  Future<void> disable() async {
    final token = _token;
    _token = null;
    if (state.value == PushState.notConfigured) return;
    state.value = PushState.off;
    try {
      if (token != null) await _api.unregisterDevice(token, _platform);
    } catch (_) {
      // Offline: deleting the token below stops delivery as soon as Firebase hears of it.
    }
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (error) {
      debugPrint('The notification token could not be deleted: $error');
    }
  }
}
