/// Lưu DEK trên nền tảng IO (Android Keystore / iOS Keychain) qua `flutter_secure_storage`.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'vault_crypto_v2.dart';
import 'vault_key_storage.dart';

/// Kho lưu DEK bảo mật bằng Android Keystore / iOS Keychain.
/// Trong môi trường test VM không có kênh plugin thiết bị, tự động suy giảm an toàn
/// sang bộ nhớ RAM mà không làm văng lỗi kênh nền tảng.
class IoVaultKeyStorage implements VaultKeyStorage {
  IoVaultKeyStorage({
    String storageKey = 'family_hub_vault_dek_v2',
    FlutterSecureStorage? secureStorage,
  })  : _storageKey = storageKey,
        _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(resetOnError: true),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.unlocked_this_device,
                synchronizable: false,
              ),
            );

  final String _storageKey;
  final FlutterSecureStorage _secureStorage;
  Uint8List? _ramFallback;

  bool get _supportsNativeKeystore =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @visibleForTesting
  bool get hasRamFallbackForTest => _ramFallback != null;

  @override
  Future<void> saveDek(Uint8List dek) async {
    validateVaultDekLength(dek);
    _zeroRam();
    final copy = Uint8List.fromList(dek);
    if (!_supportsNativeKeystore) {
      _ramFallback = copy;
      return;
    }
    try {
      await _secureStorage.write(key: _storageKey, value: base64Encode(copy));
      _zeroRam();
    } on MissingPluginException {
      // Môi trường test không gắn plugin native: giữ bản RAM tạm thời.
      _ramFallback = copy;
    } on FlutterError {
      // Binding chưa khởi tạo trong unit test thuần Dart VM.
      _ramFallback = copy;
    } finally {
      if (!identical(_ramFallback, copy)) {
        copy.fillRange(0, copy.length, 0);
      }
    }
  }

  @override
  Future<Uint8List?> readDek() async {
    if (_supportsNativeKeystore) {
      try {
        final raw = await _secureStorage.read(key: _storageKey);
        if (raw != null && raw.isNotEmpty) {
          final decoded = Uint8List.fromList(base64Decode(raw));
          if (decoded.length == VaultCryptoV2.dekLengthBytes) {
            return decoded;
          }
        }
        return null;
      } on MissingPluginException {
        // Bỏ qua trong test VM không có plugin native.
      } on FlutterError {
        // Binding chưa khởi tạo trong unit test thuần Dart VM.
      } on PlatformException {
        try {
          await _secureStorage.delete(key: _storageKey);
        } catch (_) {}
        return null;
      } on FormatException {
        return null;
      }
    }
    final fallback = _ramFallback;
    return fallback == null ? null : Uint8List.fromList(fallback);
  }

  @override
  Future<void> clearDek() async {
    _zeroRam();
    if (!_supportsNativeKeystore) return;
    try {
      await _secureStorage.delete(key: _storageKey);
    } on MissingPluginException {
      // Môi trường test không có plugin native.
    } on FlutterError {
      // Binding chưa khởi tạo trong unit test thuần Dart VM.
    } on PlatformException {
      // Bỏ qua lỗi giải mã Keystore khi dọn dẹp khoá cũ.
    }
  }

  void _zeroRam() {
    final current = _ramFallback;
    if (current != null) {
      current.fillRange(0, current.length, 0);
      _ramFallback = null;
    }
  }
}

/// Hàm khởi tạo nền tảng IO dùng qua conditional import của `vault_key_storage.dart`.
VaultKeyStorage createPlatformVaultKeyStorageImpl({
  String storageKey = 'family_hub_vault_dek_v2',
}) =>
    IoVaultKeyStorage(storageKey: storageKey);
