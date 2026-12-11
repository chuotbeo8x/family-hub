import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import '../platform/platform_capabilities.dart';
import '../platform/platform_runtime.dart';

/// Khởi tạo Firebase khi bản build có cấu hình hợp lệ. Không bao giờ ném lỗi:
/// nếu thiếu `google-services.json` (Android), chưa chạy `flutterfire configure`
/// trên Web, hoặc đang chạy `flutter test`, ứng dụng sẽ rơi về chế độ cục bộ an toàn.
class FirebaseBootstrap {
  FirebaseBootstrap._();

  static bool _ready = false;

  static bool get isReady => _ready;

  @visibleForTesting
  static void resetForTest() {
    _ready = false;
  }

  static Future<bool> init({
    @visibleForTesting bool? isWebOverride,
    @visibleForTesting bool? hasRealWebConfigOverride,
    @visibleForTesting bool? bypassTestEnvironmentCheck,
    @visibleForTesting
    Future<void> Function(FirebaseOptions? options)? initializeAppOverride,
  }) async {
    if (_ready) return true;
    if (isFlutterTestEnvironment && bypassTestEnvironmentCheck != true) {
      return false;
    }

    final onWeb = isWebOverride ?? PlatformCapabilities.isWeb;
    if (onWeb) {
      final hasWebConfig =
          hasRealWebConfigOverride ?? DefaultFirebaseOptions.hasRealWebConfig;
      if (!hasWebConfig) {
        // Khi mở Web trước lúc cấu hình `flutterfire configure` hoặc
        // `--dart-define=FIREBASE_WEB_API_KEY=...`, rơi về cục bộ an toàn.
        debugPrint(
          'Firebase Web chưa có cấu hình thật; chạy ở chế độ cục bộ an toàn.', // l10n-ignore: developer message
        );
        _ready = false;
        return false;
      }
      try {
        final options = DefaultFirebaseOptions.web;
        if (initializeAppOverride != null) {
          await initializeAppOverride(options);
        } else {
          await Firebase.initializeApp(options: options);
        }
        _ready = true;
      } catch (e) {
        debugPrint('Firebase Web chưa sẵn sàng: $e'); // l10n-ignore: developer message
        _ready = false;
      }
      return _ready;
    }

    try {
      if (initializeAppOverride != null) {
        await initializeAppOverride(null);
      } else {
        await Firebase.initializeApp();
      }
      _ready = true;
    } catch (e) {
      debugPrint('Firebase not available: $e');
      _ready = false;
    }
    return _ready;
  }
}
