import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// B-007: bản release không được âm thầm ký bằng khoá dev nằm trong repo.
// Không chạy được Gradle trong test, nên kiểm cấu hình bằng chữ.
void main() {
  final gradle = File('android/app/build.gradle.kts').readAsStringSync();
  final workflow =
      File('../.github/workflows/build-apk.yml').readAsStringSync();

  test('release chỉ ký khoá dev khi bật GIAKY_DEV_SIGNING', () {
    // Kiểu cũ: thiếu key.properties thì tự rơi về khoá dev.
    expect(gradle, isNot(contains('else "dev"')));
    expect(gradle, contains('System.getenv("GIAKY_DEV_SIGNING") == "1"'));
    expect(
      gradle,
      contains('allowDevRelease && hasDevKey -> signingConfigs.getByName("dev")'),
    );
    expect(gradle, contains('else -> null'));
  });

  test('build release thiếu khoá upload thì dừng với lỗi rõ ràng', () {
    expect(gradle, contains('gradle.taskGraph.whenReady'));
    expect(gradle, contains(':app:assembleRelease'));
    expect(gradle, contains(':app:bundleRelease'));
    expect(
      gradle,
      contains('buildsRelease && !hasUploadKey && !allowDevRelease'),
    );
    expect(gradle, contains('throw GradleException('));
  });

  test('workflow build APK cài thử bật khoá dev một cách rõ ràng', () {
    expect(workflow, contains("GIAKY_DEV_SIGNING: '1'"));
  });

  test('khoá ký bản cài thử không nằm trong repo', () {
    // Khoá cũ và mật khẩu của nó đã bỏ; khoá mới lấy từ máy hoặc Secrets.
    expect(File('android/app/familyhub-dev.jks').existsSync(), isFalse);
    expect(gradle, isNot(contains('familyhub-dev')));
    expect(gradle, contains('rootProject.file("dev-key.properties")'));
    expect(gradle, contains('GIAKY_TEST_KEYSTORE_FILE'));
    expect(gradle, contains('allowDevRelease && !hasDevKey'));
    expect(workflow, contains('secrets.GIAKY_TEST_KEYSTORE_BASE64'));
    expect(workflow, contains('secrets.GIAKY_TEST_STORE_PASSWORD'));
    expect(workflow, isNot(contains('familyhub-dev')));
    final gitignore = File('../.gitignore').readAsStringSync();
    expect(gitignore, contains('mobile/android/dev-key.properties'));
    expect(gitignore, contains('mobile/android/*.jks'));
  });
}
