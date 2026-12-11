/// Bộ nhớ đệm ảnh trên nền tảng Web (không sử dụng `dart:io`).
library;

import 'dart:collection';
import 'dart:typed_data';

import 'media_local_cache.dart';

/// Bộ nhớ đệm LRU giới hạn dung lượng trên trình duyệt.
class WebMediaLocalCache implements MediaLocalCache {
  WebMediaLocalCache({
    this.maxEntries = 200,
    this.maxBytes = 64 * 1024 * 1024,
  }) {
    if (maxEntries <= 0) {
      throw ArgumentError.value(maxEntries, 'maxEntries', 'Phải lớn hơn 0'); // l10n-ignore: developer message
    }
    if (maxBytes <= 0) {
      throw ArgumentError.value(maxBytes, 'maxBytes', 'Phải lớn hơn 0'); // l10n-ignore: developer message
    }
  }

  final int maxEntries;
  final int maxBytes;
  final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();
  int _totalBytes = 0;

  @override
  Future<void> writeBytes(String key, Uint8List bytes) async {
    validateMediaCacheKey(key);
    final copy = Uint8List.fromList(bytes);
    final previous = _entries.remove(key);
    if (previous != null) {
      _totalBytes -= previous.length;
    }
    _entries[key] = copy;
    _totalBytes += copy.length;
    _evictIfNeeded(keepKey: key);
  }

  @override
  Future<Uint8List?> readBytes(String key) async {
    validateMediaCacheKey(key);
    final existing = _entries.remove(key);
    if (existing == null) return null;
    // Đẩy mục vừa đọc xuống cuối để giữ thứ tự LRU.
    _entries[key] = existing;
    return Uint8List.fromList(existing);
  }

  @override
  Future<void> deleteBytes(String key) async {
    validateMediaCacheKey(key);
    final removed = _entries.remove(key);
    if (removed != null) {
      _totalBytes -= removed.length;
    }
  }

  @override
  Future<void> clearByPrefix(String prefix) async {
    if (prefix.isEmpty) {
      await clearAll();
      return;
    }
    final keysToRemove = [
      for (final key in _entries.keys)
        if (key.startsWith(prefix)) key,
    ];
    for (final key in keysToRemove) {
      final removed = _entries.remove(key);
      if (removed != null) {
        _totalBytes -= removed.length;
      }
    }
  }

  @override
  Future<void> clearAll() async {
    _entries.clear();
    _totalBytes = 0;
  }

  void _evictIfNeeded({required String keepKey}) {
    while (_entries.length > 1 &&
        (_entries.length > maxEntries || _totalBytes > maxBytes)) {
      final oldestKey = _entries.keys.first;
      if (oldestKey == keepKey) break;
      final removed = _entries.remove(oldestKey);
      if (removed != null) {
        _totalBytes -= removed.length;
      }
    }
  }
}

/// Hàm khởi tạo nền tảng Web dùng qua conditional import của `media_local_cache.dart`.
MediaLocalCache createPlatformMediaLocalCacheImpl({
  String? directoryPath,
  String subdirectory = 'media_cache',
}) =>
    WebMediaLocalCache();
