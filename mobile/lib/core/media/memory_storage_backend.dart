/// Kho lưu trữ giả trong RAM cho kiểm thử tự động (không phụ thuộc `dart:io` hay Firebase).
library;

import 'dart:typed_data';

import 'storage_backend.dart';

class _MemoryStoredObject {
  const _MemoryStoredObject(this.bytes, this.contentType);

  final Uint8List bytes;
  final String contentType;
}

/// Cài đặt [StorageBackend] trong bộ nhớ, hỗ trợ giả lập mất mạng và từ chối quyền.
class MemoryStorageBackend implements StorageBackend {
  MemoryStorageBackend({
    this.offline = false,
    this.throwOnNotFound = false,
    this.shouldRejectUnauthorized,
  });

  /// Bật để giả lập mất mạng (mọi thao tác ném [StorageNetworkException]).
  bool offline;

  /// Bật để `getBytes` ném [StorageNotFoundException] thay vì trả `null` khi thiếu tệp.
  bool throwOnNotFound;

  /// Tập đường dẫn trả về [StorageUnauthorizedException] khi thao tác.
  final Set<String> unauthorizedPaths = <String>{};

  /// Hàm kiểm tra động xem thao tác (`'put' | 'get' | 'delete' | 'copy'`) có bị từ chối quyền không.
  bool Function(String path, String op)? shouldRejectUnauthorized;

  final Map<String, _MemoryStoredObject> _objects =
      <String, _MemoryStoredObject>{};

  int putCalls = 0;
  int getCalls = 0;
  int deleteCalls = 0;
  int copyCalls = 0;

  Iterable<String> get paths => List<String>.unmodifiable(_objects.keys);

  bool contains(String path) =>
      _objects.containsKey(normalizeStorageObjectPath(path));

  String? contentTypeOf(String path) =>
      _objects[normalizeStorageObjectPath(path)]?.contentType;

  void clear() {
    _objects.clear();
  }

  void _checkAccess(String normalizedPath, String op) {
    if (offline) {
      throw const StorageNetworkException('Đang mất kết nối mạng'); // l10n-ignore: developer message
    }
    if (unauthorizedPaths.contains(normalizedPath) ||
        (shouldRejectUnauthorized?.call(normalizedPath, op) ?? false)) {
      throw StorageUnauthorizedException(
        'Không đủ quyền $op tại $normalizedPath', // l10n-ignore: developer message
      );
    }
  }

  @override
  Future<void> putBytes(
    String path,
    Uint8List bytes, {
    required String contentType,
  }) async {
    putCalls++;
    final cleanPath = normalizeStorageObjectPath(path);
    _checkAccess(cleanPath, 'put');
    _objects[cleanPath] = _MemoryStoredObject(
      Uint8List.fromList(bytes),
      contentType,
    );
  }

  @override
  Future<Uint8List?> getBytes(
    String path, {
    int maxBytes = 15 * 1024 * 1024,
  }) async {
    getCalls++;
    final cleanPath = normalizeStorageObjectPath(path);
    _checkAccess(cleanPath, 'get');
    final stored = _objects[cleanPath];
    if (stored == null) {
      if (throwOnNotFound) {
        throw StorageNotFoundException('Không tìm thấy tệp $cleanPath'); // l10n-ignore: developer message
      }
      return null;
    }
    if (stored.bytes.length > maxBytes) {
      throw const StorageBackendException(
        StorageBackendErrorKind.unknown,
        message: 'Tệp vượt quá giới hạn dung lượng cho phép', // l10n-ignore: developer message
        code: 'max-size-exceeded',
      );
    }
    return Uint8List.fromList(stored.bytes);
  }

  @override
  Future<void> delete(String path) async {
    deleteCalls++;
    final cleanPath = normalizeStorageObjectPath(path);
    _checkAccess(cleanPath, 'delete');
    final removed = _objects.remove(cleanPath);
    if (removed == null && throwOnNotFound) {
      throw StorageNotFoundException('Không tìm thấy tệp $cleanPath'); // l10n-ignore: developer message
    }
  }

  @override
  Future<void> copy(String fromPath, String toPath) async {
    copyCalls++;
    final cleanFrom = normalizeStorageObjectPath(fromPath);
    final cleanTo = normalizeStorageObjectPath(toPath);
    _checkAccess(cleanFrom, 'get');
    _checkAccess(cleanTo, 'put');
    final source = _objects[cleanFrom];
    if (source == null) {
      throw StorageNotFoundException('Không tìm thấy tệp nguồn $cleanFrom'); // l10n-ignore: developer message
    }
    if (cleanFrom == cleanTo) return;
    _objects[cleanTo] = _MemoryStoredObject(
      Uint8List.fromList(source.bytes),
      source.contentType,
    );
  }
}
