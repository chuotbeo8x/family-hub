/// Tải xuống / chia sẻ tệp từ bộ nhớ trên nền tảng Web qua Blob và URL tạm (`package:web`).
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:share_plus/share_plus.dart';
import 'package:web/web.dart' as web;

import 'platform_file_share.dart';

/// Kích hoạt tải xuống tệp trên trình duyệt (không dùng `dart:io` hay `path_provider`).
Future<void> shareGeneratedFilesImpl({
  required List<PlatformShareFile> files,
  String? subject,
  String? text,
  void Function()? onBeforeShare,
  PlatformShareFilesOverride? shareFilesOverride,
  PlatformTempDirectoryResolver? tempDirectoryResolver,
}) async {
  onBeforeShare?.call();
  if (files.isEmpty) return;

  if (shareFilesOverride != null) {
    final xfiles = <XFile>[
      for (final f in files)
        XFile.fromData(
          f.bytes,
          name: f.fileName,
          mimeType: f.mimeType,
        ),
    ];
    await shareFilesOverride(xfiles, subject: subject);
    return;
  }

  for (final item in files) {
    final blob = web.Blob(
      <web.BlobPart>[item.bytes.toJS].toJS,
      web.BlobPropertyBag(type: item.mimeType),
    );
    final url = web.URL.createObjectURL(blob);
    try {
      final anchor = web.document.createElement('a') as web.HTMLAnchorElement
        ..href = url
        ..download = item.fileName
        ..style.display = 'none';
      final parent = web.document.body ?? web.document.documentElement;
      parent?.appendChild(anchor);
      anchor.click();
      anchor.remove();
    } finally {
      unawaited(
        Future<void>.delayed(const Duration(seconds: 2), () {
          try {
            web.URL.revokeObjectURL(url);
          } catch (_) {}
        }),
      );
    }
  }
}
