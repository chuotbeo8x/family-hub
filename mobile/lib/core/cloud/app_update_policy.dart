/// Buộc cập nhật khi bản app quá cũ (DEC-035).
///
/// Số bản (build) tối thiểu cho từng nền tảng nằm ở Firestore
/// `appConfig/version` = `{ minBuild: { android: 5, web: 5 } }`, sửa ở trang
/// quản trị (Cấu hình → Phiên bản app). Số bản là số sau dấu `+` trong
/// `mobile/pubspec.yaml` (1.0.0+5 → 5). Phải khớp
/// `firebase/functions/src/app_version.ts`.
///
/// Thiếu số, số 0, không đọc được số bản đang chạy hoặc không có mạng lần
/// đầu: **không chặn**. Đã đọc được số thì Firestore giữ trong bộ nhớ đệm,
/// nên mất mạng sau đó vẫn chặn.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../platform/page_reload.dart';

/// Nền tảng có số bản tối thiểu riêng. Tên trùng khoá trong `minBuild`.
enum UpdatePlatform { android, web }

const updateConfigDoc = 'appConfig/version';

/// Số bản tối thiểu của [platform] trong tài liệu cấu hình; thiếu, sai kiểu
/// hoặc không dương thì 0 (không chặn), giống máy chủ.
int minBuildFor(Map<String, dynamic>? config, UpdatePlatform platform) {
  final src = config?['minBuild'];
  if (src is! Map) return 0;
  final v = src[platform.name];
  if (v is int && v > 0) return v;
  if (v is double && v.isFinite && v == v.truncateToDouble() && v > 0) {
    return v.toInt();
  }
  return 0;
}

/// Số bản đang chạy từ chuỗi build ("5"); đọc không được thì null.
int? parseBuildNumber(String raw) {
  final n = int.tryParse(raw.trim());
  return n != null && n > 0 ? n : null;
}

/// Mọi thứ màn chặn cần: số bản đang chạy, luồng cấu hình, và cách lấy bản
/// mới (mở Google Play hoặc tải lại trang).
class AppUpdatePolicy {
  const AppUpdatePolicy({
    required this.platform,
    required this.currentBuild,
    required this.config,
    required this.openUpdate,
  });

  final UpdatePlatform platform;
  final int currentBuild;
  final Stream<Map<String, dynamic>?> config;
  final Future<void> Function() openUpdate;

  bool requiresUpdate(Map<String, dynamic>? data) {
    final min = minBuildFor(data, platform);
    return min > 0 && currentBuild < min;
  }

  /// Dựng cho app thật. Null khi không cần kiểm (nền tảng khác, không có
  /// Firebase, không đọc được số bản đang chạy).
  static Future<AppUpdatePolicy?> forRuntime({
    required UpdatePlatform? platform,
    required FirebaseFirestore? db,
  }) async {
    if (platform == null || db == null) return null;
    final PackageInfo info;
    try {
      info = await PackageInfo.fromPlatform()
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Không biết bản đang chạy thì không thể so: để app chạy bình thường.
      return null;
    }
    final build = parseBuildNumber(info.buildNumber);
    if (build == null) return null;
    final storeUri = Uri.https(
      'play.google.com',
      '/store/apps/details',
      {'id': info.packageName},
    );
    return AppUpdatePolicy(
      platform: platform,
      currentBuild: build,
      config: db.doc(updateConfigDoc).snapshots().map((s) => s.data()),
      openUpdate: switch (platform) {
        UpdatePlatform.android => () async {
            await launchUrl(storeUri, mode: LaunchMode.externalApplication);
          },
        UpdatePlatform.web => () async => reloadPage(),
      },
    );
  }
}
