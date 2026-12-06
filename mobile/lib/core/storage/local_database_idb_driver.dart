/// Giao diện nội bộ trừu tượng hoá kết nối IndexedDB để tách biệt khỏi
/// `dart:js_interop` và cho phép kiểm thử trực tiếp trên Dart VM.
library;

/// Lỗi mất kết nối, nâng cấp cấu trúc hoặc object store của IndexedDB bị đóng.
class IndexedDbConnectionException implements Exception {
  final String message;
  const IndexedDbConnectionException(this.message);

  @override
  String toString() => 'IndexedDbConnectionException: $message';
}

/// Lỗi thao tác đọc/ghi/xoá trên IndexedDB khi kết nối vẫn còn mở (ví dụ vượt quota).
class IndexedDbOperationException implements Exception {
  final String message;
  const IndexedDbOperationException(this.message);

  @override
  String toString() => 'IndexedDbOperationException: $message';
}

/// Phiên làm việc với một cơ sở dữ liệu IndexedDB đã mở.
abstract class IndexedDbSession {
  bool get isClosed;
  Future<String?> get(String key);
  Future<void> put(String key, String value);
  Future<void> delete(String key);
  void close();
}

/// Trình điều khiển mở kết nối IndexedDB theo nền tảng.
abstract class IndexedDbDriver {
  /// Trả `null` nếu môi trường không hỗ trợ IndexedDB (rơi hẳn về RAM fallback).
  /// Ném [IndexedDbConnectionException] nếu quá trình mở hoặc `onupgradeneeded` gặp lỗi.
  Future<IndexedDbSession?> open(
    String dbName, {
    required void Function() onConnectionLost,
  });
}
