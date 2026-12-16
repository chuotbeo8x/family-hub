/// Dịch vụ chia sẻ / tải xuống tệp được tạo ra (PDF, CSV, JSON, ảnh) đa nền tảng.
///
/// Tệp này thuần Dart, không nhập `dart:io` hay `path_provider` để biên dịch sạch trên Web.
library;

import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

import 'platform_file_share_web.dart'
    if (dart.library.io) 'platform_file_share_io.dart' as platform;

/// Dữ liệu một tệp sinh trong bộ nhớ sẵn sàng chia sẻ hoặc tải xuống.
class PlatformShareFile {
  final Uint8List bytes;
  final String fileName;
  final String mimeType;

  const PlatformShareFile({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
  });
}

typedef PlatformShareFilesOverride = Future<void> Function(
  List<XFile> files, {
  String? subject,
});

typedef PlatformTempDirectoryResolver = Future<Object?> Function();

/// Điểm gọi thống nhất để chia sẻ (Android/iOS) hoặc tải xuống (Web) tệp sinh từ byte.
class PlatformFileShare {
  PlatformFileShare._();

  static Future<void> shareGeneratedFile({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    String? subject,
    String? text,
    void Function()? onBeforeShare,
    PlatformShareFilesOverride? shareFilesOverride,
    PlatformTempDirectoryResolver? tempDirectoryResolver,
  }) =>
      shareGeneratedFiles(
        files: [
          PlatformShareFile(
            bytes: bytes,
            fileName: fileName,
            mimeType: mimeType,
          ),
        ],
        subject: subject,
        text: text,
        onBeforeShare: onBeforeShare,
        shareFilesOverride: shareFilesOverride,
        tempDirectoryResolver: tempDirectoryResolver,
      );

  /// Chuẩn hoá tên tệp chia sẻ an toàn dùng chung cho cả IO và Web:
  /// - Khử các tiền tố duyệt thư mục (`../`, `..\`, `/`, `\`) và chuỗi `..`.
  /// - Đổi các ký tự bất hợp lệ `[/\\:*?"<>|]` thành `_` để giữ thông tin dạng
  ///   năm học `2025/2026` -> `2025_2026`.
  /// - Loại bỏ khoảng trắng/dấu chấm ở đầu và cuối.
  static String sanitizeFileName(String rawName, int index) {
    var name = rawName.trim().replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '');
    name = name.replaceFirst(RegExp(r'^(?:(?:\.{1,2}|)[/\\])+'), '');
    name = name.replaceAll(RegExp(r'[/\\:*?"<>|]'), '_');
    name = name.replaceAll(RegExp(r'\.{2,}'), '_');
    name = name.replaceAll(RegExp(r'^[\s.]+|[\s.]+$'), '');
    if (name.isEmpty ||
        name == '.' ||
        name == '..' ||
        RegExp(r'^_+$').hasMatch(name)) {
      return 'tep_chia_se_$index';
    }
    return name;
  }

  /// Tạo danh sách tên tệp an toàn và không trùng lặp cho một lượt chia sẻ,
  /// tự gắn hậu tố `_1`, `_2`... trước phần mở rộng khi có nhiều tệp trùng tên.
  static List<String> resolveSafeFileNames(List<PlatformShareFile> files) {
    final usedLower = <String>{};
    final result = <String>[];
    for (var i = 0; i < files.length; i++) {
      final base = sanitizeFileName(files[i].fileName, i);
      var candidate = base;
      if (usedLower.contains(candidate.toLowerCase())) {
        final dotIdx = base.lastIndexOf('.');
        final hasExt = dotIdx > 0 && dotIdx < base.length - 1;
        final stem = hasExt ? base.substring(0, dotIdx) : base;
        final ext = hasExt ? base.substring(dotIdx) : '';
        var suffix = 1;
        do {
          candidate = '${stem}_$suffix$ext';
          suffix++;
        } while (usedLower.contains(candidate.toLowerCase()));
      }
      usedLower.add(candidate.toLowerCase());
      result.add(candidate);
    }
    return result;
  }

  static Future<void> shareGeneratedFiles({
    required List<PlatformShareFile> files,
    String? subject,
    String? text,
    void Function()? onBeforeShare,
    PlatformShareFilesOverride? shareFilesOverride,
    PlatformTempDirectoryResolver? tempDirectoryResolver,
  }) =>
      platform.shareGeneratedFilesImpl(
        files: files,
        subject: subject,
        text: text,
        onBeforeShare: onBeforeShare,
        shareFilesOverride: shareFilesOverride,
        tempDirectoryResolver: tempDirectoryResolver,
      );

  static Future<void> cleanupStaleTempFiles({
    PlatformTempDirectoryResolver? tempDirectoryResolver,
  }) =>
      platform.cleanupStaleShareTempFilesImpl(
        tempDirectoryResolver: tempDirectoryResolver,
      );
}
