/// Lưu DEK trên Web: chỉ giữ trong RAM (không lưu localStorage/IndexedDB).
library;

import 'vault_key_storage.dart';

/// Kho giữ DEK tạm trong RAM cho bản Web.
class WebVaultKeyStorage extends MemoryVaultKeyStorage {}

/// Hàm khởi tạo nền tảng Web dùng qua conditional import của `vault_key_storage.dart`.
VaultKeyStorage createPlatformVaultKeyStorageImpl({
  String storageKey = 'family_hub_vault_dek_v2',
}) =>
    WebVaultKeyStorage();
