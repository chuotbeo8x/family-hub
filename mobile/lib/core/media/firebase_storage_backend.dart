/// Kho lưu trữ ảnh/tệp thật trên Firebase Cloud Storage (dùng chung Mobile và Web, không `dart:io`).
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';

import '../cloud/firebase_bootstrap.dart';
import 'storage_backend.dart';

/// Quy đổi lỗi từ Firebase Storage sang hệ thống ngoại lệ [StorageBackendException].
StorageBackendException mapFirebaseStorageError(Object error) {
  if (error is StorageBackendException) return error;
  if (error is TimeoutException) {
    return StorageNetworkException(error.message, 'timeout');
  }
  if (error is FirebaseException) {
    switch (error.code) {
      case 'unauthorized':
      case 'unauthenticated':
      case 'permission-denied':
        return StorageUnauthorizedException(error.message, error.code);
      case 'object-not-found':
      case 'not-found':
        return StorageNotFoundException(error.message, error.code);
      case 'retry-limit-exceeded':
      case 'unavailable':
      case 'network-request-failed':
      case 'canceled':
      case 'timeout':
        return StorageNetworkException(error.message, error.code);
      default:
        return StorageBackendException(
          StorageBackendErrorKind.unknown,
          message: error.message,
          code: error.code,
        );
    }
  }
  return StorageBackendException(
    StorageBackendErrorKind.unknown,
    message: error.toString(),
  );
}

/// Cài đặt [StorageBackend] dựa trên `firebase_storage` qua `putData`/`getData`.
class FirebaseStorageBackend implements StorageBackend {
  FirebaseStorageBackend({FirebaseStorage? storage}) : _storage = storage;

  final FirebaseStorage? _storage;

  FirebaseStorage get _instance {
    if (_storage != null) return _storage;
    if (!FirebaseBootstrap.isReady) {
      throw const StorageNetworkException(
        'Firebase chưa sẵn sàng để kết nối Cloud Storage', // l10n-ignore: developer message
        'firebase-not-ready',
      );
    }
    return FirebaseStorage.instance;
  }

  Reference _ref(String path) =>
      _instance.ref(normalizeStorageObjectPath(path));

  @override
  Future<void> putBytes(
    String path,
    Uint8List bytes, {
    required String contentType,
  }) async {
    try {
      await _ref(path).putData(
        bytes,
        SettableMetadata(contentType: contentType),
      );
    } catch (error) {
      throw mapFirebaseStorageError(error);
    }
  }

  @override
  Future<Uint8List?> getBytes(
    String path, {
    int maxBytes = 15 * 1024 * 1024,
  }) async {
    try {
      return await _ref(path).getData(maxBytes);
    } catch (error) {
      throw mapFirebaseStorageError(error);
    }
  }

  @override
  Future<void> delete(String path) async {
    try {
      await _ref(path).delete();
    } on FirebaseException catch (error) {
      if (error.code == 'object-not-found' || error.code == 'not-found') {
        return;
      }
      throw mapFirebaseStorageError(error);
    } catch (error) {
      throw mapFirebaseStorageError(error);
    }
  }

  @override
  Future<void> copy(String fromPath, String toPath) async {
    final cleanFrom = normalizeStorageObjectPath(fromPath);
    final cleanTo = normalizeStorageObjectPath(toPath);
    try {
      final fromRef = _ref(cleanFrom);
      final meta = await fromRef.getMetadata();
      if (cleanFrom == cleanTo) return;
      final data = await fromRef.getData(15 * 1024 * 1024);
      if (data == null) {
        throw StorageNotFoundException(
          'Không tìm thấy tệp nguồn $cleanFrom trên Cloud Storage', // l10n-ignore: developer message
        );
      }
      await _ref(cleanTo).putData(
        data,
        SettableMetadata(contentType: meta.contentType ?? 'image/jpeg'),
      );
    } catch (error) {
      throw mapFirebaseStorageError(error);
    }
  }
}
