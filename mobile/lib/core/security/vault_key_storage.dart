/// Giao diện lưu khoá DEK của Két bảo mật theo từng nền tảng.
///
/// Tệp này thuần Dart, không nhập `dart:io` hay plugin thiết bị để biên dịch an toàn trên Web.
library;

import 'dart:typed_data';

import 'vault_crypto_v2.dart';
import 'vault_key_storage_web.dart'
    if (dart.library.io) 'vault_key_storage_io.dart' as platform;

/// Kho lưu giữ DEK 32 byte đã mở khoá trên thiết bị:
/// - Android/iOS: lưu trong Keystore/Keychain qua `flutter_secure_storage`.
/// - Web: chỉ giữ tạm trong RAM, mất khi tải lại trang hoặc đăng xuất.
abstract class VaultKeyStorage {
  Future<void> saveDek(Uint8List dek);
  Future<Uint8List?> readDek();
  Future<void> clearDek();
}

/// Kiểm tra DEK dài đúng 32 byte trước khi lưu.
void validateVaultDekLength(Uint8List dek) {
  if (dek.length != VaultCryptoV2.dekLengthBytes) {
    throw ArgumentError.value(
      dek.length,
      'dek',
      'Khoá DEK phải dài đúng ${VaultCryptoV2.dekLengthBytes} byte', // l10n-ignore: developer message
    );
  }
}

/// Lưu DEK trong RAM (dùng cho kiểm thử và nền tảng Web).
class MemoryVaultKeyStorage implements VaultKeyStorage {
  Uint8List? _dek;

  @override
  Future<void> saveDek(Uint8List dek) async {
    validateVaultDekLength(dek);
    _zeroCurrent();
    _dek = Uint8List.fromList(dek);
  }

  @override
  Future<Uint8List?> readDek() async {
    final current = _dek;
    return current == null ? null : Uint8List.fromList(current);
  }

  @override
  Future<void> clearDek() async {
    _zeroCurrent();
  }

  void _zeroCurrent() {
    final current = _dek;
    if (current != null) {
      current.fillRange(0, current.length, 0);
      _dek = null;
    }
  }
}

/// Tạo kho lưu DEK phù hợp nền tảng hiện tại.
VaultKeyStorage createPlatformVaultKeyStorage({
  String storageKey = 'family_hub_vault_dek_v2',
}) =>
    platform.createPlatformVaultKeyStorageImpl(storageKey: storageKey);
