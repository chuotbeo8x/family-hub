import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:local_auth/local_auth.dart';

import '../l10n/app_locale.dart';
import 'vault_crypto_v2.dart';
import 'vault_file_store.dart';
import 'vault_key_storage.dart';

/// Cặp tham chiếu tệp mã hoá và IV/nonce đi kèm của một trang ảnh trong Két.
class VaultFileRefPair {
  final String fileRef;
  final String ivBase64;

  const VaultFileRefPair({
    required this.fileRef,
    required this.ivBase64,
  });
}

/// Dữ liệu tệp đính kèm của một giấy tờ cần kiểm tra/nâng cấp từ Két v1 lên v2.
class VaultMigratableDocument {
  final String docId;
  final VaultFileRefPair? mainAttachment;
  final List<VaultFileRefPair> pageAttachments;

  const VaultMigratableDocument({
    required this.docId,
    this.mainAttachment,
    this.pageAttachments = const [],
  });
}

/// Kết quả thống kê sau một lượt chạy nâng cấp Két v1 lên v2.
class VaultMigrationReport {
  final int migratedDocuments;
  final int migratedFiles;
  final int skippedAlreadyV2;
  final List<String> skippedMissingDocIds;

  const VaultMigrationReport({
    required this.migratedDocuments,
    required this.migratedFiles,
    required this.skippedAlreadyV2,
    this.skippedMissingDocIds = const [],
  });
}

class _MissingV1AttachmentException implements Exception {
  final String message;

  const _MissingV1AttachmentException(this.message);
}

/// Dịch vụ mật mã Két (hỗ trợ Két v2 AES-256-GCM + tương thích giải mã v1 AES-256-CBC)
/// và xác thực sinh trắc học/PIN ứng dụng.
///
/// Toàn bộ thao tác đọc/ghi tệp `.enc` được tách sang [VaultFileStore] (không chứa `dart:io`).
class VaultCryptoService {
  static const String v2IvPrefix = 'v2:';

  final VaultCryptoV2 cryptoV2;
  final VaultKeyStorage keyStorage;
  final VaultFileStore fileStore;
  final LocalAuthentication _localAuth;
  final bool _customLocalAuth;

  Uint8List? _activeDek;
  int _migrationCounter = 0;

  VaultCryptoService({
    VaultCryptoV2? cryptoV2,
    VaultKeyStorage? keyStorage,
    VaultFileStore? fileStore,
    LocalAuthentication? localAuth,
  })  : cryptoV2 = cryptoV2 ?? VaultCryptoV2(),
        keyStorage = keyStorage ?? createPlatformVaultKeyStorage(),
        fileStore = fileStore ?? createPlatformVaultFileStore(),
        _localAuth = localAuth ?? LocalAuthentication(),
        _customLocalAuth = localAuth != null;

  static bool isV2Iv(String? ivBase64) =>
      ivBase64 != null && ivBase64.startsWith(v2IvPrefix);

  /// Ngữ cảnh AAD gắn cố định với từng giấy tờ để chống hoán đổi bản mã giữa các giấy tờ.
  static String vaultFileAad(String docId) => 'vault:v2:doc:$docId';

  bool get hasActiveDek => _activeDek != null;

  Uint8List? get activeDek =>
      _activeDek == null ? null : Uint8List.fromList(_activeDek!);

  /// Nạp DEK vào RAM và tuỳ chọn lưu xuống [keyStorage] (Android Keystore / iOS Keychain / RAM trên Web).
  Future<void> setActiveDek(Uint8List dek, {bool persist = true}) async {
    validateVaultDekLength(dek);
    if (persist) {
      await keyStorage.saveDek(dek);
    }
    _zeroActiveDek();
    _activeDek = Uint8List.fromList(dek);
  }

  /// Đọc lại DEK từ [keyStorage] vào RAM nếu thiết bị đã lưu.
  Future<Uint8List?> restoreDekFromStorage() async {
    final stored = await keyStorage.readDek();
    if (stored == null) return null;
    _zeroActiveDek();
    _activeDek = Uint8List.fromList(stored);
    return Uint8List.fromList(stored);
  }

  /// Đảm bảo thiết bị có sẵn DEK ngẫu nhiên 256-bit cho lưu trữ Két v2 cục bộ.
  Future<Uint8List> ensureLocalDek() async {
    final existing = _activeDek ?? await restoreDekFromStorage();
    if (existing != null) return Uint8List.fromList(existing);
    final fresh = cryptoV2.generateDek();
    await setActiveDek(fresh, persist: true);
    return Uint8List.fromList(fresh);
  }

  /// Xoá trắng DEK trong RAM (không xoá Keystore).
  void clearActiveDekFromMemory() {
    _zeroActiveDek();
  }

  /// Xoá sạch DEK trong RAM + [keyStorage] và toàn bộ tệp `.enc` còn sót trong [fileStore].
  Future<void> clearAllVaultKeyAndFiles() async {
    _zeroActiveDek();
    await keyStorage.clearDek();
    await fileStore.clearAll();
  }

  void _zeroActiveDek() {
    final current = _activeDek;
    if (current != null) {
      current.fillRange(0, current.length, 0);
      _activeDek = null;
    }
  }

  // ==================== V1 LEGACY AES-256-CBC (ĐỌC/NÂNG CẤP & TƯƠNG THÍCH) ====================

  enc.Key _deriveKey(String secret) {
    final digest = sha256.convert(utf8.encode('family-hub-aes256:$secret'));
    return enc.Key(Uint8List.fromList(digest.bytes));
  }

  /// Mã hoá v1 AES-256-CBC với IV 128-bit ngẫu nhiên (giữ lại cho tương thích & kiểm thử v1).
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

  /// Giải mã v1 AES-256-CBC từ dữ liệu mã hoá và IV đã lưu.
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

  // ==================== LƯU & ĐỌC TỆP ĐÍNH KÈM QUA VAULTFILESTORE ====================

  /// Mã hoá [plainBytes] và lưu vào [fileStore]:
  /// - Khi Két v2 có DEK đang hoạt động (hoặc truyền [dek]): mã hoá AES-256-GCM,
  ///   đóng gói `[12-byte nonce][ciphertext][16-byte tag]` và gắn dấu `v2:` ở `ivBase64`.
  /// - Khi chưa bật DEK v2: dùng lớp tương thích v1 và vẫn lưu qua [fileStore] (không `dart:io`).
  Future<({String encryptedFilePath, String ivBase64, int plainSizeBytes})>
      encryptBytesAndStore(
    Uint8List plainBytes,
    String fileId, {
    String? docId,
    String? aad,
    Uint8List? dek,
    bool autoProvisionDek = false,
  }) async {
    var effectiveDek = dek ?? _activeDek ?? await restoreDekFromStorage();
    if (effectiveDek == null && autoProvisionDek) {
      effectiveDek = await ensureLocalDek();
    }
    if (effectiveDek != null) {
      final effectiveAad = aad ?? vaultFileAad(docId ?? '');
      final encrypted = cryptoV2.encryptBytes(
        plainBytes,
        effectiveDek,
        aad: effectiveAad,
      );
      final wireBytes = encrypted.toWireBytes();
      final v2Id = fileId.startsWith('v2_') ? fileId : 'v2_$fileId';
      final storedRef = await fileStore.writeEncryptedBytes(v2Id, wireBytes);
      return (
        encryptedFilePath: storedRef,
        ivBase64: '$v2IvPrefix${encrypted.nonceBase64}',
        plainSizeBytes: plainBytes.length,
      );
    }

    final encrypted = encryptBytes(plainBytes);
    final storedRef =
        await fileStore.writeEncryptedBytes(fileId, encrypted.cipherBytes);
    return (
      encryptedFilePath: storedRef,
      ivBase64: encrypted.ivBase64,
      plainSizeBytes: plainBytes.length,
    );
  }

  /// Đọc và giải mã tệp `.enc` (tự nhận diện v2 AES-256-GCM hoặc v1 AES-256-CBC).
  Future<Uint8List?> decryptStoredFile(
    String encryptedFilePath,
    String ivBase64, {
    String? docId,
    String? aad,
    Uint8List? dek,
  }) async {
    final rawBytes = await fileStore.readEncryptedBytes(encryptedFilePath);
    if (rawBytes == null) return null;

    if (isV2Iv(ivBase64)) {
      final effectiveDek = dek ?? _activeDek ?? await restoreDekFromStorage();
      if (effectiveDek == null) {
        throw VaultCryptoException(appL10n.vaultErrNotUnlocked);
      }
      final parsed = VaultEncryptedBytes.fromWireBytes(rawBytes);
      final expectedNonce = ivBase64.substring(v2IvPrefix.length);
      if (parsed.nonceBase64 != expectedNonce) {
        throw VaultCryptoException(
          appL10n.vaultErrNonceMismatch,
        );
      }
      final effectiveAad = aad ?? vaultFileAad(docId ?? '');
      return cryptoV2.decryptBytes(parsed, effectiveDek, aad: effectiveAad);
    }

    return decryptBytes(rawBytes, ivBase64);
  }

  Future<void> deleteStoredFile(String? encryptedFilePath) =>
      fileStore.deleteEncryptedFile(encryptedFilePath);

  // ==================== NÂNG CẤP AN TOÀN KÉT V1 -> V2 ====================

  /// Nâng cấp danh sách giấy tờ Két từ v1 lên v2 theo quy trình 5 bước an toàn:
  /// 1. Đọc & giải mã tệp v1 cũ.
  /// 2. Mã hoá bằng DEK v2 (AES-256-GCM) và ghi ra tệp v2 mới hoàn toàn tách biệt v1.
  /// 3. Đọc lại tệp v2 từ [fileStore] và giải mã xác minh khớp từng byte với bản gốc.
  /// 4. Gọi [onDocumentUpdated] để cập nhật tham chiếu giấy tờ & lưu trạng thái bền vững.
  /// 5. Chỉ sau khi bước 3 và bước 4 thành công mới xoá tệp v1 cũ; nếu lỗi ở bất kỳ
  ///    bước nào trước đó, dọn tệp v2 dở dang và giữ nguyên vẹn toàn bộ tệp v1.
  Future<VaultMigrationReport> migrateV1DocumentsToV2({
    required List<VaultMigratableDocument> documents,
    required Uint8List dek,
    required Future<void> Function(VaultMigratableDocument updated)
        onDocumentUpdated,
    bool continueOnMissingFile = false,
  }) async {
    validateVaultDekLength(dek);

    var migratedDocuments = 0;
    var migratedFiles = 0;
    var skippedAlreadyV2 = 0;
    final skippedMissingDocIds = <String>[];

    for (final doc in documents) {
      final hasMain = doc.mainAttachment != null;
      final needsMain = hasMain && !isV2Iv(doc.mainAttachment!.ivBase64);
      final needsAnyPage = doc.pageAttachments.any((p) => !isV2Iv(p.ivBase64));

      if (!needsMain && !needsAnyPage) {
        if (hasMain || doc.pageAttachments.isNotEmpty) {
          skippedAlreadyV2++;
        }
        continue;
      }

      final createdV2Refs = <String>[];
      final v1RefsToDelete = <String>[];

      try {
        Future<VaultFileRefPair> upgradeAttachment(
          VaultFileRefPair oldPair,
          String slotTag,
        ) async {
          // Bước 1: Đọc & giải mã tệp v1 cũ.
          final oldCipherBytes =
              await fileStore.readEncryptedBytes(oldPair.fileRef);
          if (oldCipherBytes == null) {
            throw _MissingV1AttachmentException(
              appL10n.vaultErrV1Missing('${oldPair.fileRef}'),
            );
          }
          final plainBytes = decryptBytes(oldCipherBytes, oldPair.ivBase64);

          // Bước 2: Mã hoá bằng DEK v2 và ghi ra tên tệp v2 tách biệt hoàn toàn v1.
          final aad = vaultFileAad(doc.docId);
          final encrypted = cryptoV2.encryptBytes(plainBytes, dek, aad: aad);
          final wireBytes = encrypted.toWireBytes();
          final v2FileId =
              'v2_${doc.docId}_${slotTag}_${DateTime.now().microsecondsSinceEpoch}_${_migrationCounter++}';
          final newRef = await fileStore.writeEncryptedBytes(v2FileId, wireBytes);
          if (newRef == oldPair.fileRef) {
            throw VaultCryptoException(
              appL10n.vaultErrKeyClash,
            );
          }
          createdV2Refs.add(newRef);

          // Bước 3: Đọc lại tệp v2 từ VaultFileStore và giải mã xác minh từng byte.
          final readBackWire = await fileStore.readEncryptedBytes(newRef);
          if (readBackWire == null) {
            throw VaultCryptoException(
              appL10n.vaultErrReread,
            );
          }
          final parsedV2 = VaultEncryptedBytes.fromWireBytes(readBackWire);
          if (parsedV2.nonceBase64 != encrypted.nonceBase64) {
            throw VaultCryptoException(
              appL10n.vaultErrRereadNonce,
            );
          }
          final verifiedPlain =
              cryptoV2.decryptBytes(parsedV2, dek, aad: aad);
          if (!vaultBytesEqual(verifiedPlain, plainBytes)) {
            throw VaultCryptoException(
              appL10n.vaultErrRereadContent,
            );
          }

          v1RefsToDelete.add(oldPair.fileRef);
          return VaultFileRefPair(
            fileRef: newRef,
            ivBase64: '$v2IvPrefix${encrypted.nonceBase64}',
          );
        }

        VaultFileRefPair? nextMain = doc.mainAttachment;
        if (needsMain) {
          nextMain = await upgradeAttachment(doc.mainAttachment!, 'main');
        }

        final nextPages = <VaultFileRefPair>[];
        for (var i = 0; i < doc.pageAttachments.length; i++) {
          final page = doc.pageAttachments[i];
          if (isV2Iv(page.ivBase64)) {
            nextPages.add(page);
          } else {
            nextPages.add(await upgradeAttachment(page, 'p$i'));
          }
        }

        final upgradedDoc = VaultMigratableDocument(
          docId: doc.docId,
          mainAttachment: nextMain,
          pageAttachments: nextPages,
        );

        // Bước 4: Cập nhật tham chiếu giấy tờ sang v2 & lưu trạng thái bền vững.
        await onDocumentUpdated(upgradedDoc);
      } catch (e) {
        // Nếu bất kỳ bước nào trước Bước 5 thất bại: dọn tệp v2 mới tạo và giữ nguyên toàn bộ tệp v1.
        for (final v2Ref in createdV2Refs) {
          try {
            await fileStore.deleteEncryptedFile(v2Ref);
          } catch (_) {}
        }
        if (e is _MissingV1AttachmentException) {
          if (continueOnMissingFile) {
            skippedMissingDocIds.add(doc.docId);
            continue;
          }
          throw VaultCryptoException(e.message);
        }
        rethrow;
      }

      // Bước 5: Chỉ sau khi bước 3 (xác minh đọc lại) và bước 4 (lưu trạng thái) thành công mới xoá tệp v1.
      for (final oldRef in v1RefsToDelete) {
        try {
          await fileStore.deleteEncryptedFile(oldRef);
        } catch (_) {}
      }

      migratedDocuments++;
      migratedFiles += v1RefsToDelete.length;
    }

    return VaultMigrationReport(
      migratedDocuments: migratedDocuments,
      migratedFiles: migratedFiles,
      skippedAlreadyV2: skippedAlreadyV2,
      skippedMissingDocIds: skippedMissingDocIds,
    );
  }

  // ==================== APP PIN & BIOMETRICS ====================

  /// Số vòng PBKDF2 cho PIN ứng dụng. PIN chỉ có 4–6 số nên sức chống dò đến
  /// chủ yếu từ khoá nhập sai (xem `pin_guard.dart`); số vòng giữ vừa đủ để
  /// mở khoá vẫn nhanh trên máy yếu.
  static const int appPinPbkdf2Iterations = 20000;

  static const String _legacyPinPrefix = 'sha256:';
  static const String _pbkdf2PinPrefix = 'pbkdf2:';

  /// Băm PIN ứng dụng bằng PBKDF2-HMAC-SHA256 với muối ngẫu nhiên riêng cho
  /// từng lần đặt trên máy này. Dạng lưu: `pbkdf2:<vòng>:<muối b64>:<băm b64>`.
  String hashPin(String rawPin, {int iterations = appPinPbkdf2Iterations}) {
    final cleaned = rawPin.trim();
    final salt = cryptoV2.generateSalt();
    final hash = cryptoV2.deriveKek(cleaned, salt, iterations: iterations);
    return '$_pbkdf2PinPrefix$iterations:${base64Encode(salt)}:${base64Encode(hash)}';
  }

  /// Kiểm tra [inputPin] với PIN đã lưu: dạng PBKDF2 mới, dạng `sha256:` cũ
  /// hoặc PIN chữ thô cũ.
  bool verifyPin(String inputPin, String storedPinOrHash) {
    final cleaned = inputPin.trim();
    if (cleaned.isEmpty || storedPinOrHash.isEmpty) return false;
    if (storedPinOrHash.startsWith(_pbkdf2PinPrefix)) {
      final parts = storedPinOrHash.split(':');
      if (parts.length != 4) return false;
      final iterations = int.tryParse(parts[1]);
      if (iterations == null || iterations < 1 || iterations > 2000000) {
        return false;
      }
      try {
        final salt = base64Decode(parts[2]);
        final expected = base64Decode(parts[3]);
        if (salt.isEmpty || expected.isEmpty) return false;
        final actual = cryptoV2.deriveKek(cleaned, salt, iterations: iterations);
        return vaultBytesEqual(actual, expected);
      } on FormatException {
        return false;
      } on VaultCryptoException {
        return false;
      }
    }
    if (storedPinOrHash.startsWith(_legacyPinPrefix)) {
      final legacy =
          '$_legacyPinPrefix${sha256.convert(utf8.encode('family-hub-app-pin-v9:$cleaned'))}';
      return legacy == storedPinOrHash;
    }
    return cleaned == storedPinOrHash;
  }

  /// PIN đã lưu theo kiểu cũ (chữ thô, `sha256:` hoặc ít vòng hơn hiện tại)
  /// cần băm lại sau lần nhập đúng kế tiếp.
  bool pinNeedsRehash(String storedPinOrHash) {
    if (storedPinOrHash.isEmpty) return false;
    if (!storedPinOrHash.startsWith(_pbkdf2PinPrefix)) return true;
    final parts = storedPinOrHash.split(':');
    final iterations = parts.length == 4 ? int.tryParse(parts[1]) : null;
    return iterations == null || iterations < appPinPbkdf2Iterations;
  }

  bool get _isMobileBiometricPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) &&
      (_customLocalAuth || isNativeMobileOs);

  /// Returns true only if the device has real biometric hardware AND enrolled biometrics (fingerprint/FaceID).
  Future<bool> hasEnrolledBiometrics() async {
    if (!_isMobileBiometricPlatform) return false;
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      if (!canCheck) return false;
      final available = await _localAuth.getAvailableBiometrics();
      return available.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Triggers STRICT biometric-only prompt (`biometricOnly: true`) so Android NEVER overlaps
  /// device screen-lock PIN with the Family Hub app PIN (Method A).
  Future<({bool authenticated, bool supported})> authenticateBiometric({
    String? reason,
  }) async {
    if (!_isMobileBiometricPlatform) {
      return (authenticated: false, supported: false);
    }
    try {
      final enrolled = await hasEnrolledBiometrics();
      if (!enrolled) {
        return (authenticated: false, supported: false);
      }
      final didAuth = await _localAuth.authenticate(
        localizedReason: reason ?? appL10n.vaultBiometricReason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
      return (authenticated: didAuth, supported: true);
    } catch (_) {
      return (authenticated: false, supported: false);
    }
  }
}

/// Hai dãy byte giống hệt nhau. So hết cả dãy (không dừng sớm) để thời gian
/// so không lộ vị trí byte khác, dùng chung cho mọi chỗ so khoá và dữ liệu Két.
bool vaultBytesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}
