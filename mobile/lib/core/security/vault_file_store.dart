/// Kho lưu trữ tệp `.enc` của Két bảo mật tách biệt theo nền tảng.
///
/// Tệp này thuần Dart, không nhập `dart:io` hay `path_provider` để biên dịch an toàn trên Web.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'vault_file_store_web.dart'
    if (dart.library.io) 'vault_file_store_io.dart' as platform;

/// Giao diện lưu/đọc/xoá tệp mã hoá `.enc` của Két.
abstract class VaultFileStore {
  Future<String> writeEncryptedBytes(String fileId, Uint8List bytes);
  Future<Uint8List?> readEncryptedBytes(String fileRef);
  Future<void> deleteEncryptedFile(String? fileRef);
  Future<void> clearAll();
}

/// Kiểm tra mã tệp hợp lệ trước khi thao tác kho tệp Két.
void validateVaultFileId(String fileId) {
  if (fileId.trim().isEmpty) {
    throw ArgumentError.value(fileId, 'fileId', 'Mã tệp Két không được rỗng'); // l10n-ignore: developer message
  }
}

/// Mã hoá mã tệp bất kỳ thành tên tệp phẳng an toàn chỉ gồm `[a-z0-9_-]` kèm `.enc`.
/// Chặn hoàn toàn `/`, `\`, `..` (path traversal).
String encodeVaultFileName(String fileId) {
  validateVaultFileId(fileId);
  final raw = fileId.endsWith('.enc')
      ? fileId.substring(0, fileId.length - 4)
      : fileId;
  final bytes = utf8.encode(raw);
  final buffer = StringBuffer();
  for (final b in bytes) {
    final isSafe = (b >= 0x30 && b <= 0x39) || // 0-9
        (b >= 0x61 && b <= 0x7A) || // a-z
        b == 0x2D; // '-'
    if (isSafe) {
      buffer.writeCharCode(b);
    } else {
      buffer
        ..write('_')
        ..write(b.toRadixString(16).padLeft(2, '0'));
    }
  }
  return '${buffer.toString()}.enc';
}

/// Kho tệp Két trong RAM, dùng cho kiểm thử và môi trường không dùng hệ thống tệp.
class MemoryVaultFileStore implements VaultFileStore {
  final Map<String, Uint8List> _files = <String, Uint8List>{};

  int get entryCount => _files.length;
  Set<String> get storedRefs => Set<String>.unmodifiable(_files.keys);

  @override
  Future<String> writeEncryptedBytes(String fileId, Uint8List bytes) async {
    final ref = 'mem_vault/${encodeVaultFileName(fileId)}';
    _files[ref] = Uint8List.fromList(bytes);
    return ref;
  }

  @override
  Future<Uint8List?> readEncryptedBytes(String fileRef) async {
    if (fileRef.isEmpty) return null;
    final data = _files[fileRef];
    return data == null ? null : Uint8List.fromList(data);
  }

  @override
  Future<void> deleteEncryptedFile(String? fileRef) async {
    if (fileRef == null || fileRef.isEmpty) return;
    _files.remove(fileRef);
  }

  @override
  Future<void> clearAll() async {
    _files.clear();
  }
}

/// Tạo kho tệp Két phù hợp nền tảng hiện tại:
/// - Android/iOS/Desktop (`dart.library.io`): [IoVaultFileStore] lưu trong thư mục ứng dụng.
/// - Web: [WebVaultFileStore] lưu tạm trong RAM.
VaultFileStore createPlatformVaultFileStore({
  String? directoryPath,
  String subdirectory = 'vault_encrypted',
}) =>
    platform.createPlatformVaultFileStoreImpl(
      directoryPath: directoryPath,
      subdirectory: subdirectory,
    );

/// Chỉ trả về true khi ứng dụng thực sự chạy trên hệ điều hành di động Android/iOS
/// (tránh treo kênh `local_auth` khi `flutter test` trên máy tính giả lập `TargetPlatform.android`).
bool get isNativeMobileOs => platform.isNativeMobileOsImpl;
