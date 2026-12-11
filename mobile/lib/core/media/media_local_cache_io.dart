/// Bộ nhớ đệm ảnh trên nền tảng có hệ thống tệp (Android, iOS, Desktop, Dart VM).
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'media_local_cache.dart';

/// Lưu byte ảnh trong thư mục ứng dụng, chia nhỏ khoá mã hoá thành các đoạn
/// thư mục con ngắn để không vượt giới hạn `NAME_MAX = 255` byte trên hệ thống tệp.
class IoMediaLocalCache implements MediaLocalCache {
  IoMediaLocalCache({
    String? directoryPath,
    String subdirectory = 'media_cache',
  })  : _explicitDirectoryPath = directoryPath,
        _subdirectory = subdirectory;

  static const String _fileExtension = '.bin';
  static const int _maxSegmentLength = 100;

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

  List<String> _segmentsForEncodedKey(String encoded) {
    final segments = <String>[];
    for (var i = 0; i < encoded.length; i += _maxSegmentLength) {
      final end = (i + _maxSegmentLength < encoded.length)
          ? i + _maxSegmentLength
          : encoded.length;
      segments.add(encoded.substring(i, end));
    }
    return segments;
  }

  File _fileForKey(Directory dir, String key) {
    validateMediaCacheKey(key);
    final encoded = encodeMediaCacheKey(key);
    final segments = _segmentsForEncodedKey(encoded);
    segments[segments.length - 1] = '${segments.last}$_fileExtension';
    final fullPath = p.joinAll(<String>[dir.path, ...segments]);
    if (!p.isWithin(dir.path, fullPath)) {
      throw ArgumentError.value(key, 'key', 'Đường dẫn tệp cache không hợp lệ'); // l10n-ignore: developer message
    }
    return File(fullPath);
  }

  Future<void> _deleteEntityIgnoringMissing(
    FileSystemEntity entity, {
    bool recursive = false,
  }) async {
    try {
      if (await entity.exists()) {
        await entity.delete(recursive: recursive);
      }
    } on PathNotFoundException {
      // Bỏ qua nếu tệp hoặc thư mục đã bị xoá bởi thao tác chạy đồng thời.
    }
  }

  Future<void> _pruneEmptyParents(Directory startDir, Directory rootDir) async {
    var current = startDir;
    while (p.isWithin(rootDir.path, current.path)) {
      try {
        if (!await current.exists()) {
          current = current.parent;
          continue;
        }
        final isEmpty = await current.list(followLinks: false).isEmpty;
        if (!isEmpty) break;
        await current.delete();
      } on PathNotFoundException {
        // Thư mục con đã bị luồng khác xoá đồng thời.
      } on FileSystemException {
        // Thư mục có thể vừa có tệp mới ghi song song nên không còn rỗng.
        break;
      }
      current = current.parent;
    }
  }

  @override
  Future<void> writeBytes(String key, Uint8List bytes) async {
    validateMediaCacheKey(key);
    final dir = await _resolveDirectory(createIfMissing: true);
    final target = _fileForKey(dir, key);
    final parentDir = target.parent;
    if (!await parentDir.exists()) {
      await parentDir.create(recursive: true);
    }
    final tempName =
        '.tmp_${DateTime.now().microsecondsSinceEpoch}_${_tempWriteCounter++}';
    final tempFile = File(p.join(parentDir.path, tempName));
    try {
      await tempFile.writeAsBytes(bytes, flush: true);
      await tempFile.rename(target.path);
    } catch (_) {
      await _deleteEntityIgnoringMissing(tempFile);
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
    try {
      return await file.readAsBytes();
    } on PathNotFoundException {
      return null;
    }
  }

  @override
  Future<void> deleteBytes(String key) async {
    validateMediaCacheKey(key);
    final dir = await _resolveDirectory(createIfMissing: false);
    if (!await dir.exists()) return;
    final file = _fileForKey(dir, key);
    await _deleteEntityIgnoringMissing(file);
    await _pruneEmptyParents(file.parent, dir);
  }

  @override
  Future<void> clearByPrefix(String prefix) async {
    final dir = await _resolveDirectory(createIfMissing: false);
    if (!await dir.exists()) return;
    final encodedPrefix = prefix.isEmpty ? '' : encodeMediaCacheKey(prefix);
    final affectedParents = <String>[];
    try {
      await for (final entity
          in dir.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (!name.endsWith(_fileExtension)) continue;
        final relativePath = p.relative(entity.path, from: dir.path);
        final segments = p.split(relativePath);
        if (segments.isEmpty) continue;
        final last = segments.last;
        segments[segments.length - 1] =
            last.substring(0, last.length - _fileExtension.length);
        final encodedKey = segments.join('');
        if (encodedPrefix.isEmpty || encodedKey.startsWith(encodedPrefix)) {
          await _deleteEntityIgnoringMissing(entity);
          final parentPath = entity.parent.path;
          if (p.isWithin(dir.path, parentPath)) {
            affectedParents.add(parentPath);
          }
        }
      }
    } on PathNotFoundException {
      // Thư mục cache hoặc thư mục con đã bị xoá đồng thời khi đang duyệt.
    }
    affectedParents.sort((a, b) => b.length.compareTo(a.length));
    final seen = <String>{};
    for (final parentPath in affectedParents) {
      if (!seen.add(parentPath)) continue;
      await _pruneEmptyParents(Directory(parentPath), dir);
    }
  }

  @override
  Future<void> clearAll() async {
    final dir = await _resolveDirectory(createIfMissing: false);
    if (!await dir.exists()) return;
    try {
      await for (final entity in dir.list(followLinks: false)) {
        await _deleteEntityIgnoringMissing(entity, recursive: true);
      }
    } on PathNotFoundException {
      // Thư mục cache đã bị xoá đồng thời.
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
