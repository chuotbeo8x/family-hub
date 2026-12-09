/// Số bản (build) của app, nằm sẵn trong mã đã build.
///
/// Phải bằng số sau dấu `+` ở dòng `version:` trong `pubspec.yaml`
/// (`test/app_build_test.dart` kiểm, lệch là CI đỏ). Tăng cả hai mỗi lần
/// phát hành.
///
/// Không đọc từ `package_info_plus`: trên web thư viện đó đọc `version.json`
/// mới nhất trên mạng chứ không phải bản đang chạy, nên một tab cũ sẽ tưởng
/// mình là bản mới và không bị buộc tải lại (DEC-035).
library;

const int kAppBuildNumber = 1;

/// Mã app trên Google Play, bằng `applicationId` trong
/// `android/app/build.gradle.kts` (test kiểm).
const String kAndroidPackageName = 'com.giaky.familyhub';
