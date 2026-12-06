// Cấu hình Firebase cho các nền tảng của Gia Ký (dự án `gia-ky`).
//
// Tham số chung (`projectId`, `storageBucket`, `messagingSenderId`, `authDomain`)
// khớp `mobile/android/app/google-services.json`.
//
// Đối với Web: đã có sẵn cấu hình công khai thật của dự án `gia-ky`, vẫn hỗ trợ
// ghi đè khi build bằng:
// `--dart-define=FIREBASE_WEB_API_KEY=... --dart-define=FIREBASE_WEB_APP_ID=...`
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb, visibleForTesting;

import 'core/platform/platform_capabilities.dart';

class DefaultFirebaseOptions {
  DefaultFirebaseOptions._();

  static const String _webMeasurementId = String.fromEnvironment(
    'FIREBASE_WEB_MEASUREMENT_ID',
    defaultValue: 'G-42V1N6ZTMV',
  );

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: String.fromEnvironment(
      'FIREBASE_WEB_API_KEY',
      defaultValue: 'AIzaSyBi4OrV8s23sYUBDB9-8reJyUY-0lS8IaU',
    ),
    appId: String.fromEnvironment(
      'FIREBASE_WEB_APP_ID',
      defaultValue: '1:1008634321046:web:d0acf96f6175eec42c8ab7',
    ),
    messagingSenderId: String.fromEnvironment(
      'FIREBASE_WEB_MESSAGING_SENDER_ID',
      defaultValue: '1008634321046',
    ),
    projectId: String.fromEnvironment(
      'FIREBASE_WEB_PROJECT_ID',
      defaultValue: 'gia-ky',
    ),
    authDomain: String.fromEnvironment(
      'FIREBASE_WEB_AUTH_DOMAIN',
      defaultValue: 'gia-ky.firebaseapp.com',
    ),
    storageBucket: String.fromEnvironment(
      'FIREBASE_WEB_STORAGE_BUCKET',
      defaultValue: 'gia-ky.firebasestorage.app',
    ),
    measurementId: _webMeasurementId == '' ? null : _webMeasurementId,
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDvAmo-5HRmYAkA4es-WKL932iW-gIu5ug',
    appId: '1:1008634321046:android:8a62e6b588bf2ba82c8ab7',
    messagingSenderId: '1008634321046',
    projectId: 'gia-ky',
    storageBucket: 'gia-ky.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyDvAmo-5HRmYAkA4es-WKL932iW-gIu5ug',
    appId: '1:1008634321046:ios:YOUR_FIREBASE_IOS_APP_ID',
    messagingSenderId: '1008634321046',
    projectId: 'gia-ky',
    storageBucket: 'gia-ky.firebasestorage.app',
    iosBundleId: 'com.giaky.familyhub',
  );

  static bool _isPlaceholder(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return true;
    final upper = trimmed.toUpperCase();
    return upper.contains('YOUR_') ||
        upper.contains('PLACEHOLDER') ||
        upper.contains('REPLACE_') ||
        upper.contains('CHANGE_ME') ||
        upper.contains('TODO');
  }

  /// Kiểm tra bộ tham số Web có phải cấu hình thật (không phải placeholder).
  @visibleForTesting
  static bool isRealWebConfigValues({
    required String apiKey,
    required String appId,
    required String projectId,
    required String messagingSenderId,
  }) {
    if (_isPlaceholder(apiKey) ||
        _isPlaceholder(appId) ||
        _isPlaceholder(projectId) ||
        _isPlaceholder(messagingSenderId)) {
      return false;
    }
    return appId.trim().contains(':web:');
  }

  /// `true` khi bản build Web mang `apiKey` và `appId` Web thật (từ `flutterfire
  /// configure` hoặc `--dart-define=FIREBASE_WEB_API_KEY=...`).
  static bool get hasRealWebConfig => isRealWebConfigValues(
        apiKey: web.apiKey,
        appId: web.appId,
        projectId: web.projectId,
        messagingSenderId: web.messagingSenderId,
      );

  static FirebaseOptions get currentPlatform {
    if (kIsWeb || PlatformCapabilities.isWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
      case TargetPlatform.fuchsia:
        throw UnsupportedError(
          'DefaultFirebaseOptions chưa được cấu hình cho nền tảng này.',
        );
    }
  }
}
