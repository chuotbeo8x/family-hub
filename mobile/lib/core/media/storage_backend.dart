/// Giao diện kho lưu trữ byte ảnh/tệp từ xa cho Gia Ký (thuần Dart, không nhập `dart:io`).
library;

import 'dart:typed_data';

/// Phân loại lỗi chuẩn khi thao tác với [StorageBackend].
enum StorageBackendErrorKind {
  unauthorized,
  notFound,
  network,
  unknown,
}

/// Ngoại lệ chuẩn của [StorageBackend] để hàng đợi và UI phân biệt nguyên nhân lỗi.
class StorageBackendException implements Exception {
  const StorageBackendException(
    this.kind, {
    this.message,
    this.code,
  });

  final StorageBackendErrorKind kind;
  final String? message;
  final String? code;

  bool get isUnauthorized => kind == StorageBackendErrorKind.unauthorized;
  bool get isNotFound => kind == StorageBackendErrorKind.notFound;
  bool get isNetwork => kind == StorageBackendErrorKind.network;

  @override
  String toString() =>
      'StorageBackendException(${kind.name}'
      '${code == null ? '' : ', code=$code'}'
      '${message == null ? '' : ': $message'})';
}

/// Không có quyền đọc/ghi đường dẫn trên Cloud Storage (vd luật yêu cầu bản ghi Firestore tồn tại trước).
class StorageUnauthorizedException extends StorageBackendException {
  const StorageUnauthorizedException([String? message, String? code])
      : super(
          StorageBackendErrorKind.unauthorized,
          message: message,
          code: code ?? 'unauthorized',
        );
}

/// Đối tượng không tồn tại trên Cloud Storage.
class StorageNotFoundException extends StorageBackendException {
  const StorageNotFoundException([String? message, String? code])
      : super(
          StorageBackendErrorKind.notFound,
          message: message,
          code: code ?? 'object-not-found',
        );
}

/// Lỗi mạng hoặc quá thời gian chờ khi kết nối Cloud Storage.
class StorageNetworkException extends StorageBackendException {
  const StorageNetworkException([String? message, String? code])
      : super(
          StorageBackendErrorKind.network,
          message: message,
          code: code ?? 'network',
        );
}

/// Chuẩn hoá và kiểm tra đường dẫn đối tượng trên Storage (chặn chuỗi rỗng và path traversal).
String normalizeStorageObjectPath(String path) {
  var clean = path.trim();
  while (clean.startsWith('/')) {
    clean = clean.substring(1).trimLeft();
  }
  while (clean.endsWith('/')) {
    clean = clean.substring(0, clean.length - 1).trimRight();
  }
  if (clean.isEmpty || clean.contains('\\')) {
    throw ArgumentError.value(
      path,
      'path',
      'Đường dẫn Storage không hợp lệ', // l10n-ignore: developer message
    );
  }
  final segments = clean.split('/');
  for (final segment in segments) {
    if (segment.isEmpty || segment == '.' || segment == '..') {
      throw ArgumentError.value(
        path,
        'path',
        'Đường dẫn Storage chứa đoạn không hợp lệ', // l10n-ignore: developer message
      );
    }
  }
  return clean;
}

/// Giao diện trừu tượng cho Cloud Storage (thật qua Firebase hoặc giả trong RAM khi kiểm thử).
abstract class StorageBackend {
  Future<void> putBytes(
    String path,
    Uint8List bytes, {
    required String contentType,
  });

  Future<Uint8List?> getBytes(
    String path, {
    int maxBytes = 15 * 1024 * 1024,
  });

  Future<void> delete(String path);

  Future<void> copy(String fromPath, String toPath);
}
