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
}
