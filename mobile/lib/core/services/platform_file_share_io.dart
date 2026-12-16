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

const String _shareRootFolderName = 'family_hub_share';
int _shareSubdirCounter = 0;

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
  final shareRootPath =
      p.normalize(p.join(normalizedDirPath, _shareRootFolderName));
  final invocationDir = Directory(
    p.normalize(
      p.join(
        shareRootPath,
        's_${DateTime.now().microsecondsSinceEpoch}_${_shareSubdirCounter++}',
      ),
    ),
  );
  final invocationDirPath = p.normalize(invocationDir.path);
  await invocationDir.create(recursive: true);
  final safeNames = PlatformFileShare.resolveSafeFileNames(files);
  final xfiles = <XFile>[];
  try {
    for (var i = 0; i < files.length; i++) {
      final item = files[i];
      final safeName = safeNames[i];
      final targetPath = p.normalize(p.join(invocationDirPath, safeName));
      if (!p.isWithin(invocationDirPath, targetPath)) {
        throw ArgumentError.value(
          item.fileName,
          'fileName',
          'Tên tệp chia sẻ không hợp lệ', // l10n-ignore: developer message
        );
      }
      final file = File(targetPath);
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
    try {
      if (await invocationDir.exists()) {
        await invocationDir.delete(recursive: true);
      }
    } catch (_) {}
    try {
      final shareRoot = Directory(shareRootPath);
      if (await shareRoot.exists() && await shareRoot.list().isEmpty) {
        await shareRoot.delete();
      }
    } catch (_) {}
  }
}

/// Xoá thư mục chia sẻ tạm còn sót lại từ các phiên trước.
Future<void> cleanupStaleShareTempFilesImpl({
  PlatformTempDirectoryResolver? tempDirectoryResolver,
}) async {
  try {
    final dir = await _resolveTempDir(tempDirectoryResolver);
    final shareRoot = Directory(
      p.normalize(p.join(p.normalize(dir.path), _shareRootFolderName)),
    );
    if (await shareRoot.exists()) {
      await shareRoot.delete(recursive: true);
    }
  } catch (_) {}
}
