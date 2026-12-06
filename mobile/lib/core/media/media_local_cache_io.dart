/// Bộ nhớ đệm ảnh trên nền tảng có hệ thống tệp (Android, iOS, Desktop, Dart VM).
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'media_local_cache.dart';

/// Lưu byte ảnh thành các tệp phẳng trong thư mục ứng dụng.
class IoMediaLocalCache implements MediaLocalCache {
  IoMediaLocalCache({
    String? directoryPath,
    String subdirectory = 'media_cache',
  })  : _explicitDirectoryPath = directoryPath,
        _subdirectory = subdirectory;

  static const String _fileExtension = '.bin';

  final String? _explicitDirectoryPath;
  final String _subdirectory;
  Directory? _cachedDir;
  int _tempWriteCounter = 0;

  Future<Directory> _resolveDirectory({required bool createIfMissing}) async {
    Directory dir;
    if (_cachedDir != null) {
      dir = _cachedDir!;
    } else if (_explicitDirectoryPath != null &&
        _explicitDirectoryPath.isNotEmpty) {
      dir = Directory(_explicitDirectoryPath);
      _cachedDir = dir;
    } else {
      final base = await getApplicationSupportDirectory();
      dir = Directory(p.join(base.path, _subdirectory));
      _cachedDir = dir;
    }
    if (createIfMissing && !await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  File _fileForKey(Directory dir, String key) {
    validateMediaCacheKey(key);
    final fileName = '${encodeMediaCacheKey(key)}$_fileExtension';
    final fullPath = p.join(dir.path, fileName);
    if (!p.isWithin(dir.path, fullPath)) {
      throw ArgumentError.value(key, 'key', 'Đường dẫn tệp cache không hợp lệ');
    }
    return File(fullPath);
  }

  @override
  Future<void> writeBytes(String key, Uint8List bytes) async {
    validateMediaCacheKey(key);
    final dir = await _resolveDirectory(createIfMissing: true);
    final target = _fileForKey(dir, key);
    final tempName =
        '${p.basename(target.path)}.tmp.${DateTime.now().microsecondsSinceEpoch}.${_tempWriteCounter++}';
    final tempFile = File(p.join(dir.path, tempName));
    try {
      await tempFile.writeAsBytes(bytes, flush: true);
      await tempFile.rename(target.path);
    } catch (_) {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
      rethrow;
    }
  }

  @override
  Future<Uint8List?> readBytes(String key) async {
    validateMediaCacheKey(key);
    final dir = await _resolveDirectory(createIfMissing: false);
    if (!await dir.exists()) return null;
    final file = _fileForKey(dir, key);
    if (!await file.exists()) return null;
    return await file.readAsBytes();
  }

  @override
  Future<void> deleteBytes(String key) async {
    validateMediaCacheKey(key);
    final dir = await _resolveDirectory(createIfMissing: false);
    if (!await dir.exists()) return;
    final file = _fileForKey(dir, key);
    if (await file.exists()) {
      await file.delete();
    }
  }

  @override
  Future<void> clearByPrefix(String prefix) async {
    final dir = await _resolveDirectory(createIfMissing: false);
    if (!await dir.exists()) return;
    final encodedPrefix = prefix.isEmpty ? '' : encodeMediaCacheKey(prefix);
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (!name.endsWith(_fileExtension)) continue;
      final stem = name.substring(0, name.length - _fileExtension.length);
      if (encodedPrefix.isEmpty || stem.startsWith(encodedPrefix)) {
        if (await entity.exists()) {
          await entity.delete();
        }
      }
    }
  }

  @override
  Future<void> clearAll() async {
    final dir = await _resolveDirectory(createIfMissing: false);
    if (!await dir.exists()) return;
    await for (final entity in dir.list(followLinks: false)) {
      if (await entity.exists()) {
        await entity.delete(recursive: true);
      }
    }
  }
}

/// Hàm khởi tạo nền tảng IO dùng qua conditional import của `media_local_cache.dart`.
MediaLocalCache createPlatformMediaLocalCacheImpl({
  String? directoryPath,
  String subdirectory = 'media_cache',
}) =>
    IoMediaLocalCache(
      directoryPath: directoryPath,
      subdirectory: subdirectory,
    );
