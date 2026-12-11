/// Chia sẻ tệp tạm trên nền tảng IO (`dart:io`, `path_provider`, `share_plus`)
/// và luôn dọn sạch mọi tệp tạm trong khối `finally`.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'platform_file_share.dart';

Future<Directory> _resolveTempDir(PlatformTempDirectoryResolver? resolver) async {
  if (resolver == null) {
    return getTemporaryDirectory();
  }
  final resolved = await resolver();
  if (resolved is Directory) {
    return resolved;
  }
  if (resolved is String && resolved.trim().isNotEmpty) {
    return Directory(resolved);
  }
  throw ArgumentError.value(
    resolved,
    'tempDirectoryResolver',
    'Thư mục tạm không hợp lệ', // l10n-ignore: developer message
  );
}

/// Ghi tệp vào thư mục tạm, mở bảng chia sẻ và luôn xoá sạch tệp tạm trong `finally`.
Future<void> shareGeneratedFilesImpl({
  required List<PlatformShareFile> files,
  String? subject,
  String? text,
  void Function()? onBeforeShare,
  PlatformShareFilesOverride? shareFilesOverride,
  PlatformTempDirectoryResolver? tempDirectoryResolver,
}) async {
  if (files.isEmpty) {
    onBeforeShare?.call();
    return;
  }
  final dir = await _resolveTempDir(tempDirectoryResolver);
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  final normalizedDirPath = p.normalize(dir.path);
  final safeNames = PlatformFileShare.resolveSafeFileNames(files);
  final tempFiles = <File>[];
  final xfiles = <XFile>[];
  try {
    for (var i = 0; i < files.length; i++) {
      final item = files[i];
      final safeName = safeNames[i];
      final targetPath = p.normalize(p.join(normalizedDirPath, safeName));
      if (!p.isWithin(normalizedDirPath, targetPath)) {
        throw ArgumentError.value(
          item.fileName,
          'fileName',
          'Tên tệp chia sẻ không hợp lệ', // l10n-ignore: developer message
        );
      }
      final file = File(targetPath);
      tempFiles.add(file);
      await file.writeAsBytes(item.bytes, flush: true);
      xfiles.add(XFile(file.path, mimeType: item.mimeType));
    }
    onBeforeShare?.call();
    if (shareFilesOverride != null) {
      await shareFilesOverride(xfiles, subject: subject);
    } else {
      await SharePlus.instance.share(
        ShareParams(
          files: xfiles,
          subject: subject,
          text: text,
        ),
      );
    }
  } finally {
    for (final f in tempFiles) {
      try {
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
    }
  }
}
