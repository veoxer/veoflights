import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Build settings, passed with --dart-define-from-file=config.json.
class Config {
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'https://flight.veoxer.com');

  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const _androidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const _androidApiKey = String.fromEnvironment('FIREBASE_ANDROID_API_KEY');
  static const _iosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');
  static const _iosApiKey = String.fromEnvironment('FIREBASE_IOS_API_KEY');

  static bool get isIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static bool get isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Null when this build has no Firebase settings; the app then works without notifications.
  static FirebaseOptions? get firebase {
    final appId = isIos ? _iosAppId : isAndroid ? _androidAppId : '';
    final apiKey = isIos ? _iosApiKey : _androidApiKey;
    if (appId.isEmpty || apiKey.isEmpty || _projectId.isEmpty || _senderId.isEmpty) return null;
    return FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: _senderId,
      projectId: _projectId,
      iosBundleId: isIos ? 'com.veoxer.flightscanner' : null,
    );
  }
}
