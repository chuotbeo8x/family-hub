import 'dart:io';

import 'package:family_hub/core/app_build.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('số bản trong code bằng số sau dấu + trong pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final m = RegExp(r'^version:\s*[^+\s]+\+(\d+)\s*$', multiLine: true)
        .firstMatch(pubspec);
    expect(m, isNotNull, reason: 'pubspec.yaml thiếu dòng version: x.y.z+N');
    expect(kAppBuildNumber, int.parse(m!.group(1)!),
        reason: 'Tăng số bản ở pubspec.yaml thì sửa cả lib/core/app_build.dart');
  });

  test('mã app Google Play bằng applicationId của Android', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('applicationId = "$kAndroidPackageName"'));
  });
}
