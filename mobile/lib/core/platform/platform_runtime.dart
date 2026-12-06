/// Nhận diện hệ điều hành gốc (Android / iOS / Web) dùng conditional import.
///
/// Tệp này thuần Dart, không nhập `dart:io` và không dựa vào
/// `defaultTargetPlatform` (vì `flutter test` trên Linux đặt mặc định là Android).
library;

import 'platform_runtime_web.dart'
    if (dart.library.io) 'platform_runtime_io.dart' as platform;

/// Trả `true` chỉ khi đang chạy thực tế trên Android native (không phải Web hay Linux test).
bool get isAndroidNative => platform.isAndroidNativeImpl;

/// Trả `true` chỉ khi đang chạy thực tế trên iOS native (không phải Web hay Linux test).
bool get isIosNative => platform.isIosNativeImpl;

/// Trả `true` chỉ khi đang chạy trên Android hoặc iOS native.
bool get isMobileNative => isAndroidNative || isIosNative;

/// Trả `true` khi chạy trong tiến trình `flutter test` trên Dart VM.
bool get isFlutterTestEnvironment => platform.isFlutterTestEnvironmentImpl;
