/// Cài đặt nhận diện hệ điều hành trên nền tảng IO (`dart:io`).
library;

import 'dart:io' show Platform;

bool get isAndroidNativeImpl => Platform.isAndroid;

bool get isIosNativeImpl => Platform.isIOS;

bool get isFlutterTestEnvironmentImpl =>
    Platform.environment.containsKey('FLUTTER_TEST');
