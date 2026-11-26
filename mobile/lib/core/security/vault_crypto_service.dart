import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:local_auth/local_auth.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Real AES-256-CBC on-device encryption & native biometric authentication service.
class VaultCryptoService {
  final LocalAuthentication _localAuth = LocalAuthentication();

  /// Derives a 256-bit (32-byte) AES key from the device/family passphrase.
  enc.Key _deriveKey(String secret) {
    final digest = sha256.convert(utf8.encode('family-hub-aes256:$secret'));
    return enc.Key(Uint8List.fromList(digest.bytes));
  }

  /// Encrypts raw bytes using AES-256-CBC with a random 128-bit IV.
  ({Uint8List cipherBytes, String ivBase64}) encryptBytes(
    Uint8List plainBytes, {
    String passphrase = 'family_hub_master_vault_key',
  }) {
    final key = _deriveKey(passphrase);
    final iv = enc.IV.fromSecureRandom(16);
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
    final encrypted = encrypter.encryptBytes(plainBytes, iv: iv);
    return (cipherBytes: encrypted.bytes, ivBase64: iv.base64);
  }

  /// Decrypts AES-256-CBC cipher bytes using the stored IV.
  Uint8List decryptBytes(
    Uint8List cipherBytes,
    String ivBase64, {
    String passphrase = 'family_hub_master_vault_key',
  }) {
    final key = _deriveKey(passphrase);
    final iv = enc.IV.fromBase64(ivBase64);
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
    final plain = encrypter.decryptBytes(enc.Encrypted(cipherBytes), iv: iv);
    return Uint8List.fromList(plain);
  }

  /// Encrypts a file from [sourcePath] and saves the AES-256 `.enc` blob inside app documents.
  Future<({String encryptedFilePath, String ivBase64, int plainSizeBytes})>
      encryptAndStoreFile(String sourcePath, String docId) async {
    final srcFile = File(sourcePath);
    final plainBytes = await srcFile.readAsBytes();
    final encrypted = encryptBytes(plainBytes);

    final appDir = await getApplicationDocumentsDirectory();
    final vaultDir = Directory(p.join(appDir.path, 'vault_encrypted'));
    if (!await vaultDir.exists()) {
      await vaultDir.create(recursive: true);
    }

    final destPath = p.join(vaultDir.path, '$docId.enc');
    await File(destPath).writeAsBytes(encrypted.cipherBytes, flush: true);

    return (
      encryptedFilePath: destPath,
      ivBase64: encrypted.ivBase64,
      plainSizeBytes: plainBytes.length,
    );
  }

  /// Reads and decrypts an `.enc` blob back to raw bytes in memory for secure preview.
  Future<Uint8List?> decryptStoredFile(
    String encryptedFilePath,
    String ivBase64,
  ) async {
    final f = File(encryptedFilePath);
    if (!await f.exists()) return null;
    final cipherBytes = await f.readAsBytes();
    return decryptBytes(cipherBytes, ivBase64);
  }

  Future<void> deleteStoredFile(String? encryptedFilePath) async {
    if (encryptedFilePath == null || encryptedFilePath.isEmpty) return;
    final f = File(encryptedFilePath);
    if (await f.exists()) {
      await f.delete();
    }
  }

  /// Triggers native Android BiometricPrompt / device credential unlock.
  /// Returns `(authenticated, usedNativeBiometric)`.
  Future<({bool authenticated, bool supported})> authenticateBiometric() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return (authenticated: false, supported: false);
    }
    try {
      final isSupported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      if (!isSupported && !canCheck) {
        return (authenticated: false, supported: false);
      }
      final didAuth = await _localAuth.authenticate(
        localizedReason: 'Xác thực vân tay / mã PIN để mở nội dung bảo mật',
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
      return (authenticated: didAuth, supported: true);
    } catch (_) {
      return (authenticated: false, supported: false);
    }
  }
}
