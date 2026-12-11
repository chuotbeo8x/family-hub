import 'dart:ui';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

/// Khoá reCAPTCHA v3 cho App Check trên web. Để trống thì web chưa bật App
/// Check (Android vẫn bật bằng Play Integrity).
const String kAppCheckWebRecaptchaKey =
    String.fromEnvironment('APPCHECK_RECAPTCHA_KEY');

/// Bật hai lớp bảo vệ sau khi Firebase đã khởi động:
/// - App Check: chỉ app thật (cài từ bản build của mình) mới gọi được
///   Firestore, Storage, Functions. Bản debug dùng mã debug để chạy thử.
/// - Crashlytics (chỉ Android): app văng hoặc lỗi chưa bắt thì gửi về
///   Firebase để biết lỗi ở đâu. Bản debug không gửi.
/// Không bao giờ ném lỗi: thiếu cấu hình thì bỏ qua, app vẫn chạy.
class FirebaseGuard {
  FirebaseGuard._();

  static Future<void> init() async {
    await _initAppCheck();
    await _initCrashlytics();
  }

  static Future<void> _initAppCheck() async {
    try {
      if (kIsWeb) {
        if (kAppCheckWebRecaptchaKey.isEmpty) return;
        await FirebaseAppCheck.instance.activate(
          providerWeb: ReCaptchaV3Provider(kAppCheckWebRecaptchaKey),
        );
        return;
      }
      await FirebaseAppCheck.instance.activate(
        providerAndroid: kDebugMode
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
      );
    } catch (e) {
      debugPrint('App Check chưa bật được: $e'); // l10n-ignore: developer message
    }
  }

  static Future<void> _initCrashlytics() async {
    if (kIsWeb) return;
    try {
      final crashlytics = FirebaseCrashlytics.instance;
      await crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode);
      if (kDebugMode) return;
      final previous = FlutterError.onError;
      FlutterError.onError = (details) {
        crashlytics.recordFlutterFatalError(details);
        previous?.call(details);
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        crashlytics.recordError(error, stack, fatal: true);
        return true;
      };
    } catch (e) {
      debugPrint('Crashlytics chưa bật được: $e'); // l10n-ignore: developer message
    }
  }
}
