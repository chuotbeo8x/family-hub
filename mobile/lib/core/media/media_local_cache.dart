/// Bộ nhớ đệm cục bộ cho byte ảnh (cả ảnh chờ tải lên và ảnh tải từ Storage).
///
/// Tệp này thuần Dart, không nhập `dart:io` để biên dịch an toàn trên Web.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'media_local_cache_web.dart'
    if (dart.library.io) 'media_local_cache_io.dart' as platform;

/// Giao diện lưu/đọc/xoá byte ảnh theo khoá (`mediaId` hoặc `storagePath`).
abstract class MediaLocalCache {
  Future<void> writeBytes(String key, Uint8List bytes);
  Future<Uint8List?> readBytes(String key);
  Future<void> deleteBytes(String key);
  Future<void> clearByPrefix(String prefix);
  Future<void> clearAll();
}

/// Kiểm tra khoá hợp lệ trước khi thao tác cache.
void validateMediaCacheKey(String key) {
  if (key.isEmpty) {
    throw ArgumentError.value(key, 'key', 'Khoá cache ảnh không được rỗng'); // l10n-ignore: developer message
  }
}

/// Mã hoá khoá bất kỳ (kể cả `storagePath` có `/` hoặc chuỗi có `..`) thành chuỗi
/// định danh an toàn chỉ gồm `[a-z0-9_-]`, sau đó [IoMediaLocalCache] chia thành
/// các thư mục con theo từng đoạn tối đa 100 ký tự để tránh giới hạn `NAME_MAX`.
///
/// - Không bao giờ chứa `/`, `\`, `.` hay `..` (chặn tuyệt đối path traversal).
/// - Đánh xạ 1-1 không đụng độ (kể cả trên hệ thống tệp không phân biệt hoa thường).
/// - Bảo toàn tiền tố: `a.startsWith(b)` <=> `encode(a).startsWith(encode(b))`.
String encodeMediaCacheKey(String key) {
  final bytes = utf8.encode(key);
  final buffer = StringBuffer();
  for (final b in bytes) {
    final isSafeLowerLiteral = (b >= 0x30 && b <= 0x39) || // 0-9
        (b >= 0x61 && b <= 0x7A) || // a-z
        b == 0x2D; // '-'
    if (isSafeLowerLiteral) {
      buffer.writeCharCode(b);
    } else {
      buffer
        ..write('_')
        ..write(b.toRadixString(16).padLeft(2, '0'));
    }
  }
  return buffer.toString();
}

/// Bộ nhớ đệm trong RAM, dùng cho kiểm thử và môi trường không cần lưu đĩa.
class MemoryMediaLocalCache implements MediaLocalCache {
  final Map<String, Uint8List> _entries = <String, Uint8List>{};

  @override
  Future<void> writeBytes(String key, Uint8List bytes) async {
    validateMediaCacheKey(key);
    _entries[key] = Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List?> readBytes(String key) async {
    validateMediaCacheKey(key);
    final bytes = _entries[key];
    return bytes == null ? null : Uint8List.fromList(bytes);
  }

  @override
  Future<void> deleteBytes(String key) async {
    validateMediaCacheKey(key);
    _entries.remove(key);
  }

  @override
  Future<void> clearByPrefix(String prefix) async {
    if (prefix.isEmpty) {
      _entries.clear();
      return;
    }
    _entries.removeWhere((key, _) => key.startsWith(prefix));
  }

  @override
  Future<void> clearAll() async {
    _entries.clear();
  }
}

/// Tạo bộ nhớ đệm phù hợp nền tảng hiện tại:
/// - Android/iOS/Desktop (`dart.library.io`): [IoMediaLocalCache] chia khoá mã hoá
///   thành các thư mục con theo từng đoạn tối đa 100 ký tự để tránh giới hạn `NAME_MAX`.
/// - Web: [WebMediaLocalCache] lưu trên bộ nhớ trình duyệt.
MediaLocalCache createPlatformMediaLocalCache({
  String? directoryPath,
  String subdirectory = 'media_cache',
}) =>
    platform.createPlatformMediaLocalCacheImpl(
      directoryPath: directoryPath,
      subdirectory: subdirectory,
    );
