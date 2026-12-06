/// Kho tệp Két trên nền tảng Web (không dùng `dart:io`).
library;

import 'vault_file_store.dart';

/// Lưu tạm tệp `.enc` trong RAM trên Web.
class WebVaultFileStore extends MemoryVaultFileStore {}

/// Hàm khởi tạo nền tảng Web dùng qua conditional import của `vault_file_store.dart`.
VaultFileStore createPlatformVaultFileStoreImpl({
  String? directoryPath,
  String subdirectory = 'vault_encrypted',
}) =>
    WebVaultFileStore();

/// Trên Web không dùng sinh trắc học native Android/iOS.
bool get isNativeMobileOsImpl => false;
