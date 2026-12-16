/// Kho tệp `.enc` của Két bảo mật trên nền tảng IO (Android, iOS, Desktop, Dart VM).
///
/// Đây là nơi duy nhất trong lớp bảo mật Két sử dụng `dart:io` và `path_provider`.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'vault_file_store.dart';

/// Lưu các tệp `.enc` của Két trong thư mục ứng dụng (`vault_encrypted`) bằng ghi nguyên tử
/// (tệp tạm + đổi tên) và vẫn đọc/xoá được đường dẫn tuyệt đối của tệp v1 cũ để nâng cấp.
class IoVaultFileStore implements VaultFileStore {
  IoVaultFileStore({
    String? directoryPath,
    String subdirectory = 'vault_encrypted',
  })  : _explicitDirectoryPath = directoryPath,
        _subdirectory = subdirectory;

  final String? _explicitDirectoryPath;
  final String _subdirectory;
  Directory? _cachedDir;
  int _tempCounter = 0;

  Future<Directory> _resolveDirectory({required bool createIfMissing}) async {
    Directory dir;
    if (_cachedDir != null) {
      dir = _cachedDir!;
    } else if (_explicitDirectoryPath != null &&
        _explicitDirectoryPath.isNotEmpty) {
      dir = Directory(_explicitDirectoryPath);
      _cachedDir = dir;
    } else {
      final appDir = await getApplicationDocumentsDirectory();
      dir = Directory(p.join(appDir.path, _subdirectory));
      _cachedDir = dir;
    }
    if (createIfMissing && !await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory?> _tryResolveDirectoryForCleanup() async {
    try {
      return await _resolveDirectory(createIfMissing: false);
    } on MissingPluginException {
      return null;
    } on FlutterError {
      return null;
    }
  }

  File _resolveRelativeFile(Directory dir, String relativeRef) {
    final fullPath = p.normalize(p.join(dir.path, relativeRef));
    if (!p.isWithin(dir.path, fullPath)) {
      throw ArgumentError.value(
        relativeRef,
        'fileRef',
        'Đường dẫn tệp Két không hợp lệ', // l10n-ignore: developer message
      );
    }
    return File(fullPath);
  }

  @override
  Future<String> writeEncryptedBytes(String fileId, Uint8List bytes) async {
    final fileName = encodeVaultFileName(fileId);
    final dir = await _resolveDirectory(createIfMissing: true);
    final targetPath = p.join(dir.path, fileName);
    if (!p.isWithin(dir.path, targetPath)) {
      throw ArgumentError.value(fileId, 'fileId', 'Mã tệp Két không hợp lệ'); // l10n-ignore: developer message
    }
    final tempFile = File(
      p.join(
        dir.path,
        '.tmp_vault_${DateTime.now().microsecondsSinceEpoch}_${_tempCounter++}',
      ),
    );
    try {
      await tempFile.writeAsBytes(bytes, flush: true);
      await tempFile.rename(targetPath);
      return targetPath;
    } catch (_) {
      try {
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      } catch (_) {}
      rethrow;
    }
  }

  File? _resolveValidatedVaultFile(Directory dir, String fileRef) {
    if (fileRef.isEmpty || fileRef.contains('\x00')) return null;
    final dirPath = p.normalize(dir.path);
    if (p.isAbsolute(fileRef)) {
      final norm = p.normalize(fileRef);
      if (!norm.toLowerCase().endsWith('.enc')) return null;
      if (p.isWithin(dirPath, norm)) {
        return File(norm);
      }
      if (p.basename(p.dirname(norm)) == _subdirectory) {
        final candidate = p.normalize(p.join(dirPath, p.basename(norm)));
        if (p.isWithin(dirPath, candidate)) {
          return File(candidate);
        }
      }
      return null;
    }
    final resolved = _resolveRelativeFile(dir, fileRef);
    if (!resolved.path.toLowerCase().endsWith('.enc')) return null;
    return resolved;
  }

  @override
  Future<Uint8List?> readEncryptedBytes(String fileRef) async {
    if (fileRef.isEmpty) return null;
    final dir = await _tryResolveDirectoryForCleanup();
    if (dir == null || !await dir.exists()) return null;
    final file = _resolveValidatedVaultFile(dir, fileRef);
    if (file == null || !await file.exists()) return null;
    try {
      return await file.readAsBytes();
    } on PathNotFoundException {
      return null;
    }
  }

  @override
  Future<void> deleteEncryptedFile(String? fileRef) async {
    if (fileRef == null || fileRef.isEmpty) return;
    final dir = await _tryResolveDirectoryForCleanup();
    if (dir == null || !await dir.exists()) return;
    final file = _resolveValidatedVaultFile(dir, fileRef);
    if (file == null) return;
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on PathNotFoundException {
      // Tệp đã bị xoá trước đó.
    }
  }

  @override
  Future<void> clearAll() async {
    final dir = await _tryResolveDirectoryForCleanup();
    if (dir == null || !await dir.exists()) return;
    try {
      await for (final entity in dir.list(followLinks: false)) {
        try {
          if (await entity.exists()) {
            await entity.delete(recursive: true);
          }
        } on PathNotFoundException {
          // Đã bị xoá song song.
        }
      }
    } on PathNotFoundException {
      // Thư mục đã bị xoá trước đó.
    }
  }
}

/// Hàm khởi tạo nền tảng IO dùng qua conditional import của `vault_file_store.dart`.
VaultFileStore createPlatformVaultFileStoreImpl({
  String? directoryPath,
  String subdirectory = 'vault_encrypted',
}) =>
    IoVaultFileStore(
      directoryPath: directoryPath,
      subdirectory: subdirectory,
    );

/// Xác nhận hệ điều hành thực sự là Android hoặc iOS trên nền tảng IO.
bool get isNativeMobileOsImpl => Platform.isAndroid || Platform.isIOS;
