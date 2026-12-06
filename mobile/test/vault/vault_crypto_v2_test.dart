import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/security/vault_crypto_v2.dart';
import 'package:family_hub/core/security/vault_file_store.dart';
import 'package:family_hub/core/security/vault_key_storage.dart';
import 'package:family_hub/core/security/vault_key_storage_io.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/features/inbox/presentation/inbox_hub_screen.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/features/vault/presentation/vault_screen.dart';

/// VaultFileStore bọc MemoryVaultFileStore cho phép giả lập lỗi ghi hoặc
/// hỏng dữ liệu đọc lại ở giữa quá trình nâng cấp v1 -> v2.
class _FaultingVaultFileStore implements VaultFileStore {
  final MemoryVaultFileStore inner;
  bool failNextWrite = false;
  int? failAtWriteAttempt;
  bool corruptNextV2ReadBack = false;
  int writeAttempts = 0;

  _FaultingVaultFileStore(this.inner);

  @override
  Future<String> writeEncryptedBytes(String fileId, Uint8List bytes) async {
    writeAttempts++;
    if (failNextWrite || failAtWriteAttempt == writeAttempts) {
      failNextWrite = false;
      if (failAtWriteAttempt == writeAttempts) {
        failAtWriteAttempt = null;
      }
      throw StateError('Giả lập lỗi ghi tệp v2 giữa chừng');
    }
    return inner.writeEncryptedBytes(fileId, bytes);
  }

  @override
  Future<Uint8List?> readEncryptedBytes(String fileRef) async {
    final data = await inner.readEncryptedBytes(fileRef);
    if (corruptNextV2ReadBack && data != null && fileRef.contains('v2_')) {
      corruptNextV2ReadBack = false;
      final corrupted = Uint8List.fromList(data);
      corrupted[corrupted.length - 1] ^= 0xFF;
      return corrupted;
    }
    return data;
  }

  @override
  Future<void> deleteEncryptedFile(String? fileRef) =>
      inner.deleteEncryptedFile(fileRef);

  @override
  Future<void> clearAll() => inner.clearAll();
}

/// LocalKeyValueStore giả lập lỗi lưu trạng thái (persist) trước khi xoá v1.
class _FaultingKeyValueStore implements LocalKeyValueStore {
  final MemoryKeyValueStore inner = MemoryKeyValueStore();
  int failWritesRemaining = 0;
  int? failAtWriteCount;
  int writeCount = 0;

  @override
  Future<Map<String, dynamic>?> readJson(String key) => inner.readJson(key);

  @override
  Future<void> writeJson(String key, Map<String, dynamic> value) async {
    writeCount++;
    if (failWritesRemaining > 0) {
      failWritesRemaining--;
      throw StateError('Giả lập lỗi lưu trạng thái Két trước khi xoá v1');
    }
    if (failAtWriteCount == writeCount) {
      failAtWriteCount = null;
      throw StateError('Giả lập lỗi lưu trạng thái Két ở lượt ghi thứ $writeCount');
    }
    await inner.writeJson(key, value);
  }

  @override
  Future<void> deleteKey(String key) => inner.deleteKey(key);
}

class _FaultingVaultKeyStorage implements VaultKeyStorage {
  final MemoryVaultKeyStorage inner = MemoryVaultKeyStorage();
  bool failNextSave = false;

  @override
  Future<void> saveDek(Uint8List dek) async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('Giả lập lỗi lưu DEK vào Keystore');
    }
    await inner.saveDek(dek);
  }

  @override
  Future<Uint8List?> readDek() => inner.readDek();

  @override
  Future<void> clearDek() => inner.clearDek();
}

class _FakeFlutterSecureStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> values = <String, String>{};
  bool throwMissingPluginOnWrite = false;
  bool throwMissingPluginOnRead = false;

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwMissingPluginOnWrite) {
      throw MissingPluginException('No implementation found for write');
    }
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (throwMissingPluginOnRead) {
      throw MissingPluginException('No implementation found for read');
    }
    return values[key];
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    values.remove(key);
  }
}

class _DeniedConfigureBreakGlassState extends FamilyHubState {
  _DeniedConfigureBreakGlassState({super.storage});

  @override
  bool configureEmergencyBreakGlass({
    required String grantedToName,
    required String grantedToRelation,
    required bool active,
    required Duration duration,
  }) {
    return false;
  }
}

void main() {
  group('VaultCryptoV2 — PBKDF2 + DEK + AES-256-GCM + Mã dự phòng', () {
    test('PBKDF2 + AES-256-GCM mã hoá và giải mã đúng JSON + ảnh nhị phân', () {
      final crypto = VaultCryptoV2();
      final salt = crypto.generateSalt();
      final kek = crypto.deriveKek(
        'MatKhauKet2026!',
        salt,
        iterations: 1000,
      );
      expect(kek.length, 32);

      final dek = crypto.generateDek();
      expect(dek.length, 32);

      // Wrap & unwrap DEK
      final wrapped = crypto.wrapDek(dek, kek);
      expect(wrapped.nonceBytes.length, 12);
      expect(wrapped.tagBytes.length, 16);
      final unwrapped = crypto.unwrapDek(wrapped, kek);
      expect(unwrapped, equals(dek));

      // JSON document round-trip
      final docJson = <String, dynamic>{
        'id': 'v_cccd_1',
        'title': 'Căn cước công dân Nguyễn Văn A',
        'docNumber': '030088001234',
        'note': 'Bản gốc cất ngăn kéo tủ trên',
        'pages': ['p1', 'p2'],
      };
      const jsonAad = 'vault:v2:doc:v_cccd_1';
      final encJson = crypto.encryptJson(docJson, dek, aad: jsonAad);
      expect(encJson.cipherBase64, isNotEmpty);
      final decJson = crypto.decryptJson(encJson, dek, aad: jsonAad);
      expect(decJson, equals(docJson));

      // Nonce ngẫu nhiên cho mỗi lần mã hoá dù cùng plaintext & DEK
      final encJson2 = crypto.encryptJson(docJson, dek, aad: jsonAad);
      expect(encJson2.nonceBase64, isNot(equals(encJson.nonceBase64)));
      expect(encJson2.cipherBase64, isNot(equals(encJson.cipherBase64)));

      // Ảnh nhị phân giả lập JPEG (không chia hết cho 16 byte) + đóng gói wire
      final fakeJpeg = Uint8List.fromList([
        0xFF, 0xD8, 0xFF, 0xE0,
        for (var i = 0; i < 4099; i++) (i * 31 + 7) & 0xFF,
        0xFF, 0xD9,
      ]);
      const imgAad = 'vault:v2:file:v_cccd_1';
      final encImg = crypto.encryptBytes(fakeJpeg, dek, aad: imgAad);
      final wire = encImg.toWireBytes();
      expect(wire.length, 12 + fakeJpeg.length + 16);
      final parsed = VaultEncryptedBytes.fromWireBytes(wire);
      expect(parsed.nonceBase64, encImg.nonceBase64);
      expect(parsed.cipherBase64, encImg.cipherBase64);
      expect(parsed.tagBase64, encImg.tagBase64);
      expect(crypto.decryptBytes(parsed, dek, aad: imgAad), equals(fakeJpeg));

      // Mảng rỗng (0 byte) vẫn mã hoá & giải mã an toàn
      final emptyEnc = crypto.encryptBytes(Uint8List(0), dek, aad: 'empty');
      final emptyWire = emptyEnc.toWireBytes();
      expect(emptyWire.length, 28);
      expect(
        crypto.decryptBytes(
          VaultEncryptedBytes.fromWireBytes(emptyWire),
          dek,
          aad: 'empty',
        ),
        isEmpty,
      );
    });

    test('PBKDF2 mặc định dùng đúng 210000 vòng lặp', () {
      expect(VaultCryptoV2.defaultPbkdf2Iterations, 210000);
      final crypto = VaultCryptoV2();
      final salt = Uint8List.fromList(List<int>.generate(16, (i) => i + 1));
      final kekDefault = crypto.deriveKek('MatKhauMacDinh8', salt);
      final kekExplicit = crypto.deriveKek(
        'MatKhauMacDinh8',
        salt,
        iterations: 210000,
      );
      expect(kekDefault.length, 32);
      expect(kekDefault, equals(kekExplicit));
    });

    test(
        'sửa 1 byte ciphertext hoặc sai AAD hoặc sai mật khẩu Két ném lỗi xác thực, không giải mã được',
        () {
      final crypto = VaultCryptoV2();
      final created = crypto.createVaultKeyBundle(
        passphrase: 'MatKhauDung123',
        iterations: 1000,
      );
      final dek = created.dek;
      final plain = Uint8List.fromList(utf8.encode('Sổ đỏ nhà đất A12'));
      final encrypted = crypto.encryptBytes(plain, dek, aad: 'doc:so_do_1');

      // 1. Sửa 1 byte trong ciphertext
      final tamperedCipher = Uint8List.fromList(encrypted.cipherBytes);
      tamperedCipher[0] ^= 0x01;
      final tamperedEnc = VaultEncryptedBytes(
        nonceBase64: encrypted.nonceBase64,
        cipherBase64: base64Encode(tamperedCipher),
        tagBase64: encrypted.tagBase64,
      );
      expect(
        () => crypto.decryptBytes(tamperedEnc, dek, aad: 'doc:so_do_1'),
        throwsA(isA<VaultCryptoException>()),
      );

      // 2. Sửa 1 byte trong tag
      final tamperedTag = Uint8List.fromList(encrypted.tagBytes);
      tamperedTag[tamperedTag.length - 1] ^= 0x80;
      final tamperedTagEnc = VaultEncryptedBytes(
        nonceBase64: encrypted.nonceBase64,
        cipherBase64: encrypted.cipherBase64,
        tagBase64: base64Encode(tamperedTag),
      );
      expect(
        () => crypto.decryptBytes(tamperedTagEnc, dek, aad: 'doc:so_do_1'),
        throwsA(isA<VaultCryptoException>()),
      );

      // 3. Sai AAD (hoán đổi ciphertext sang giấy tờ khác)
      expect(
        () => crypto.decryptBytes(encrypted, dek, aad: 'doc:so_do_2'),
        throwsA(isA<VaultCryptoException>()),
      );

      // 4. Sai mật khẩu Két khi mở DEK
      expect(
        () => crypto.unlockWithPassphrase(created.bundle, 'MatKhauSai999'),
        throwsA(isA<VaultCryptoException>()),
      );

      // 5. Wire bytes bị cắt ngắn (< 28 byte)
      expect(
        () => VaultEncryptedBytes.fromWireBytes(Uint8List(20)),
        throwsA(isA<VaultCryptoException>()),
      );
    });

    test(
        'đổi mật khẩu Két chỉ bọc lại DEK (unwrap bằng mã cũ, wrap bằng KEK mới), không phải mã hoá lại từng giấy tờ',
        () {
      final crypto = VaultCryptoV2();
      final created = crypto.createVaultKeyBundle(
        passphrase: 'MatKhauCu2026',
        iterations: 1000,
      );
      final originalDek = created.dek;
      final bundleV1Json = created.bundle.toJson();
      final parsedBundle = VaultWrappedKeyBundle.fromJson(bundleV1Json);
      expect(parsedBundle.version, 2);
      expect(parsedBundle.iterations, 1000);

      // Mã hoá nhiều giấy tờ bằng DEK ban đầu
      final docA = crypto.encryptJson(
        {'id': 'd1', 'title': 'CCCD bố'},
        originalDek,
        aad: 'vault:v2:doc:d1',
      );
      final imgBytes = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8, 9]);
      final docBImg = crypto.encryptBytes(
        imgBytes,
        originalDek,
        aad: 'vault:v2:doc:d2',
      );

      // Đổi mật khẩu Két -> chỉ wrap lại DEK
      final updatedBundle = crypto.changePassphrase(
        currentBundle: parsedBundle,
        oldPassphrase: 'MatKhauCu2026',
        newPassphrase: 'MatKhauMoi2027!',
      );

      // Mật khẩu cũ không mở được nữa
      expect(
        () => crypto.unlockWithPassphrase(updatedBundle, 'MatKhauCu2026'),
        throwsA(isA<VaultCryptoException>()),
      );

      // Mật khẩu mới mở ra đúng DEK cũ
      final dekFromNewPass =
          crypto.unlockWithPassphrase(updatedBundle, 'MatKhauMoi2027!');
      expect(dekFromNewPass, equals(originalDek));

      // Các giấy tờ đã mã hoá trước đó giải mã trực tiếp không cần mã hoá lại
      expect(
        crypto.decryptJson(docA, dekFromNewPass, aad: 'vault:v2:doc:d1'),
        equals({'id': 'd1', 'title': 'CCCD bố'}),
      );
      expect(
        crypto.decryptBytes(docBImg, dekFromNewPass, aad: 'vault:v2:doc:d2'),
        equals(imgBytes),
      );

      // Mã dự phòng cũ vẫn mở được đúng DEK sau khi đổi mật khẩu
      expect(
        crypto.unlockWithRecoveryCode(updatedBundle, created.recoveryCode),
        equals(originalDek),
      );
    });

    test('Mã dự phòng 24 ký tự mở được đúng DEK khi người dùng quên mật khẩu Két',
        () {
      final crypto = VaultCryptoV2();
      final created = crypto.createVaultKeyBundle(
        passphrase: 'MatKhauBiQuen88',
        iterations: 1000,
      );

      final code = created.recoveryCode;
      // Định dạng XXXX-XXXX-XXXX-XXXX-XXXX-XXXX, 24 ký tự không nhầm 0/O/1/I
      expect(
        RegExp(r'^[A-HJ-NP-Z2-9]{4}(-[A-HJ-NP-Z2-9]{4}){5}$').hasMatch(code),
        isTrue,
      );
      final normalized = VaultCryptoV2.normalizeRecoveryCode(code);
      expect(normalized.length, 24);
      expect(normalized.contains('0'), isFalse);
      expect(normalized.contains('O'), isFalse);
      expect(normalized.contains('1'), isFalse);
      expect(normalized.contains('I'), isFalse);

      // Người dùng gõ lại chữ thường, thừa khoảng trắng, bỏ dấu gạch ngang vẫn mở được
      final messyInput =
          '  ${normalized.toLowerCase().substring(0, 12)}   ${normalized.toLowerCase().substring(12)}  ';
      final recoveredDek =
          crypto.unlockWithRecoveryCode(created.bundle, messyInput);
      expect(recoveredDek, equals(created.dek));

      // Sai mã dự phòng phải báo lỗi
      final wrongCode = '${normalized.substring(0, 23)}${normalized[23] == 'A' ? 'B' : 'A'}';
      expect(
        () => crypto.unlockWithRecoveryCode(created.bundle, wrongCode),
        throwsA(isA<VaultCryptoException>()),
      );

      // Đặt lại mật khẩu Két mới bằng Mã dự phòng giữ nguyên DEK
      final resetBundle = crypto.resetPassphraseWithRecoveryCode(
        currentBundle: created.bundle,
        recoveryCode: messyInput,
        newPassphrase: 'MatKhauMoiPhucHoi9',
      );
      expect(
        crypto.unlockWithPassphrase(resetBundle, 'MatKhauMoiPhucHoi9'),
        equals(created.dek),
      );
    });

    test(
        'hỗ trợ truyền AAD tuỳ chỉnh vào createVaultKeyBundle, unlock và đổi/đặt lại mật khẩu',
        () {
      final crypto = VaultCryptoV2();
      const customAad = 'family-hub:vault:v2:dek:uid_123';
      final created = crypto.createVaultKeyBundle(
        passphrase: 'MatKhauRieng123',
        iterations: 1000,
        aad: customAad,
      );

      // AAD mặc định không mở được gói bọc bằng AAD tuỳ chỉnh
      expect(
        () => crypto.unlockWithPassphrase(created.bundle, 'MatKhauRieng123'),
        throwsA(isA<VaultCryptoException>()),
      );
      expect(
        () =>
            crypto.unlockWithRecoveryCode(created.bundle, created.recoveryCode),
        throwsA(isA<VaultCryptoException>()),
      );

      // Mở bằng đúng AAD tuỳ chỉnh
      expect(
        crypto.unlockWithPassphrase(
          created.bundle,
          'MatKhauRieng123',
          aad: customAad,
        ),
        equals(created.dek),
      );
      expect(
        crypto.unlockWithRecoveryCode(
          created.bundle,
          created.recoveryCode,
          aad: customAad,
        ),
        equals(created.dek),
      );

      // Đổi mật khẩu và đặt lại bằng mã dự phòng giữ nguyên AAD tuỳ chỉnh
      final changed = crypto.changePassphrase(
        currentBundle: created.bundle,
        oldPassphrase: 'MatKhauRieng123',
        newPassphrase: 'MatKhauMoiAad456',
        aad: customAad,
      );
      expect(
        crypto.unlockWithPassphrase(changed, 'MatKhauMoiAad456', aad: customAad),
        equals(created.dek),
      );
      final reset = crypto.resetPassphraseWithRecoveryCode(
        currentBundle: changed,
        recoveryCode: created.recoveryCode,
        newPassphrase: 'MatKhauKhoiPhuc789',
        aad: customAad,
      );
      expect(
        crypto.unlockWithPassphrase(
          reset,
          'MatKhauKhoiPhuc789',
          aad: customAad,
        ),
        equals(created.dek),
      );
    });
  });

  group('Nâng cấp Két v1 -> v2 an toàn & VaultFileStore/VaultKeyStorage', () {
    test('nâng cấp Két v1 lên v2 mở được đầy đủ toàn bộ giấy tờ cũ (nội dung và ảnh trang)',
        () async {
      final fileStore = MemoryVaultFileStore();
      final keyStorage = MemoryVaultKeyStorage();
      final cryptoService = VaultCryptoService(
        fileStore: fileStore,
        keyStorage: keyStorage,
      );
      final store = MemoryKeyValueStore();
      final state = FamilyHubState(
        storage: store,
        cryptoService: cryptoService,
      );

      // Tạo giấy tờ v1: 1 giấy tờ nhiều trang (bìa + 2 trang phụ) và 1 giấy tờ chỉ có ghi chú
      final coverPlain = Uint8List.fromList(utf8.encode('ANH_MAT_TRUOC_CCCD_V1'));
      final page1Plain = Uint8List.fromList(utf8.encode('ANH_MAT_SAU_CCCD_V1'));
      final page2Plain = Uint8List.fromList(utf8.encode('ANH_TRANG_3_SO_DO_V1'));

      final coverV1 = cryptoService.encryptBytes(coverPlain);
      final page1V1 = cryptoService.encryptBytes(page1Plain);
      final page2V1 = cryptoService.encryptBytes(page2Plain);

      final coverV1Ref =
          await fileStore.writeEncryptedBytes('v_doc1', coverV1.cipherBytes);
      final page1V1Ref =
          await fileStore.writeEncryptedBytes('v_doc1_p1', page1V1.cipherBytes);
      final page2V1Ref =
          await fileStore.writeEncryptedBytes('v_doc1_p2', page2V1.cipherBytes);

      state.addVaultDocument(VaultDocument(
        id: 'v_doc1',
        title: 'Sổ đỏ & CCCD',
        type: 'Sổ Đỏ',
        encryptedSize: '3 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        spaceOwner: 'FAMILY',
        note: 'Cất trong tủ phòng ngủ chính',
        docNumber: '030088001234',
        ownerName: 'Nguyễn Văn A',
        expiryDate: '15/01/2030',
        encryptedFilePath: coverV1Ref,
        ivBase64: coverV1.ivBase64,
        pagePaths: [page1V1Ref, page2V1Ref],
        pageIvs: [page1V1.ivBase64, page2V1.ivBase64],
      ));
      state.addVaultDocument(const VaultDocument(
        id: 'v_doc_text',
        title: 'Mã két sắt gia đình',
        type: 'Khác',
        encryptedSize: 'Chưa có ảnh · đã khoá',
        updatedAt: '06/12/2026',
        spaceOwner: 'PERSONAL',
        note: 'Tầng 2 phòng làm việc',
      ));

      final dek = cryptoService.cryptoV2.generateDek();
      final report = await state.migrateVaultV1ToV2(dek: dek);

      expect(report.migratedDocuments, 1);
      expect(report.migratedFiles, 3);
      expect(await keyStorage.readDek(), equals(dek));

      // Tệp v1 cũ đã được xoá sau khi v2 xác minh + persist thành công
      expect(await fileStore.readEncryptedBytes(coverV1Ref), isNull);
      expect(await fileStore.readEncryptedBytes(page1V1Ref), isNull);
      expect(await fileStore.readEncryptedBytes(page2V1Ref), isNull);

      // Nội dung giấy tờ & tất cả ảnh trang v2 mở được đầy đủ, khớp từng byte
      final upgradedDoc1 =
          state.vaultDocs.firstWhere((d) => d.id == 'v_doc1');
      expect(upgradedDoc1.title, 'Sổ đỏ & CCCD');
      expect(upgradedDoc1.note, 'Cất trong tủ phòng ngủ chính');
      expect(upgradedDoc1.docNumber, '030088001234');
      expect(upgradedDoc1.ownerName, 'Nguyễn Văn A');
      expect(upgradedDoc1.ivBase64, startsWith(VaultCryptoService.v2IvPrefix));
      expect(upgradedDoc1.encryptedFilePath, isNot(equals(coverV1Ref)));
      expect(upgradedDoc1.pagePaths.length, 2);
      expect(
        upgradedDoc1.pageIvs.every((iv) => iv.startsWith(VaultCryptoService.v2IvPrefix)),
        isTrue,
      );

      expect(
        await cryptoService.decryptStoredFile(
          upgradedDoc1.encryptedFilePath!,
          upgradedDoc1.ivBase64!,
          docId: upgradedDoc1.id,
        ),
        equals(coverPlain),
      );
      expect(
        await cryptoService.decryptStoredFile(
          upgradedDoc1.pagePaths[0],
          upgradedDoc1.pageIvs[0],
          docId: upgradedDoc1.id,
        ),
        equals(page1Plain),
      );
      expect(
        await cryptoService.decryptStoredFile(
          upgradedDoc1.pagePaths[1],
          upgradedDoc1.pageIvs[1],
          docId: upgradedDoc1.id,
        ),
        equals(page2Plain),
      );

      // Giấy tờ chỉ có nội dung chữ vẫn giữ nguyên đầy đủ
      final textDoc = state.vaultDocs.firstWhere((d) => d.id == 'v_doc_text');
      expect(textDoc.title, 'Mã két sắt gia đình');
      expect(textDoc.note, 'Tầng 2 phòng làm việc');

      // Chạy nâng cấp lần 2 là idempotent (không làm hỏng dữ liệu v2)
      final secondReport = await state.migrateVaultV1ToV2(dek: dek);
      expect(secondReport.migratedDocuments, 0);
      expect(secondReport.skippedAlreadyV2, 1);
    });

    test(
        'nâng cấp Két v1 lên v2 bị ngắt giữa chừng trước khi xác minh mở được v2: giữ nguyên tệp v1, không mất giấy tờ, mở lại vẫn đọc được và nâng cấp lại thành công',
        () async {
      // --- Kịch bản A: Lỗi khi đọc lại & xác minh tệp v2 (Bước 3) ---
      final rawStoreA = MemoryVaultFileStore();
      final faultingFilesA = _FaultingVaultFileStore(rawStoreA);
      final cryptoA = VaultCryptoService(
        fileStore: faultingFilesA,
        keyStorage: MemoryVaultKeyStorage(),
      );
      final kvStoreA = MemoryKeyValueStore();
      final stateA = FamilyHubState(storage: kvStoreA, cryptoService: cryptoA);

      final plainA1 = Uint8List.fromList(utf8.encode('GIAY_TO_A_TRANG_1'));
      final plainA2 = Uint8List.fromList(utf8.encode('GIAY_TO_A_TRANG_2'));
      final encA1 = cryptoA.encryptBytes(plainA1);
      final encA2 = cryptoA.encryptBytes(plainA2);
      final refA1 =
          await rawStoreA.writeEncryptedBytes('doc_a', encA1.cipherBytes);
      final refA2 =
          await rawStoreA.writeEncryptedBytes('doc_a_p1', encA2.cipherBytes);

      stateA.addVaultDocument(VaultDocument(
        id: 'doc_a',
        title: 'Giấy tờ A',
        type: 'CCCD',
        encryptedSize: '2 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        spaceOwner: 'FAMILY',
        encryptedFilePath: refA1,
        ivBase64: encA1.ivBase64,
        pagePaths: [refA2],
        pageIvs: [encA2.ivBase64],
      ));
      await stateA.flushPersistence();

      final dekA = cryptoA.cryptoV2.generateDek();
      faultingFilesA.corruptNextV2ReadBack = true;

      await expectLater(
        stateA.migrateVaultV1ToV2(dek: dekA),
        throwsA(isA<VaultCryptoException>()),
      );

      // Tệp v1 gốc còn nguyên vẹn, tệp v2 hỏng đã được dọn sạch
      expect(await rawStoreA.readEncryptedBytes(refA1), equals(encA1.cipherBytes));
      expect(await rawStoreA.readEncryptedBytes(refA2), equals(encA2.cipherBytes));
      expect(rawStoreA.entryCount, 2);

      // Trạng thái vẫn trỏ về v1 và đọc được đầy đủ bản gốc
      final docAfterFailA = stateA.vaultDocs.firstWhere((d) => d.id == 'doc_a');
      expect(docAfterFailA.encryptedFilePath, refA1);
      expect(
        await cryptoA.decryptStoredFile(
          docAfterFailA.encryptedFilePath!,
          docAfterFailA.ivBase64!,
          docId: 'doc_a',
        ),
        equals(plainA1),
      );
      expect(
        await cryptoA.decryptStoredFile(
          docAfterFailA.pagePaths.first,
          docAfterFailA.pageIvs.first,
          docId: 'doc_a',
        ),
        equals(plainA2),
      );

      // Kịch bản A2: Lỗi ngay khi ghi tệp v2 (Bước 2) -> v1 vẫn còn nguyên vẹn
      faultingFilesA.failNextWrite = true;
      await expectLater(
        stateA.migrateVaultV1ToV2(dek: dekA),
        throwsA(isA<StateError>()),
      );
      expect(await rawStoreA.readEncryptedBytes(refA1), equals(encA1.cipherBytes));
      expect(await rawStoreA.readEncryptedBytes(refA2), equals(encA2.cipherBytes));
      expect(rawStoreA.entryCount, 2);

      // Chạy nâng cấp lại lần sau thành công hoàn toàn
      final retryReportA = await stateA.migrateVaultV1ToV2(dek: dekA);
      expect(retryReportA.migratedDocuments, 1);
      expect(await rawStoreA.readEncryptedBytes(refA1), isNull);
      expect(await rawStoreA.readEncryptedBytes(refA2), isNull);
      final docAfterRetryA =
          stateA.vaultDocs.firstWhere((d) => d.id == 'doc_a');
      expect(
        await cryptoA.decryptStoredFile(
          docAfterRetryA.encryptedFilePath!,
          docAfterRetryA.ivBase64!,
          docId: 'doc_a',
        ),
        equals(plainA1),
      );
      expect(
        await cryptoA.decryptStoredFile(
          docAfterRetryA.pagePaths.first,
          docAfterRetryA.pageIvs.first,
          docId: 'doc_a',
        ),
        equals(plainA2),
      );

      // --- Kịch bản B: Lỗi khi lưu trạng thái (Bước 4 - onUpdated/persist) trước khi xoá v1 ---
      final rawStoreB = MemoryVaultFileStore();
      final cryptoB = VaultCryptoService(
        fileStore: rawStoreB,
        keyStorage: MemoryVaultKeyStorage(),
      );
      final faultingKvB = _FaultingKeyValueStore();
      final stateB = FamilyHubState(
        storage: faultingKvB,
        cryptoService: cryptoB,
      );
      stateB.completeOnboardingCreateNew(
        fullName: 'Nguyễn Văn B',
        familyName: 'Gia đình B',
      );

      final plainB = Uint8List.fromList(utf8.encode('SO_DO_QUAN_TRONG_B'));
      final encB = cryptoB.encryptBytes(plainB);
      final refB =
          await rawStoreB.writeEncryptedBytes('doc_b', encB.cipherBytes);

      stateB.addVaultDocument(VaultDocument(
        id: 'doc_b',
        title: 'Sổ đỏ B',
        type: 'Sổ Đỏ',
        encryptedSize: '1 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        spaceOwner: 'FAMILY',
        encryptedFilePath: refB,
        ivBase64: encB.ivBase64,
      ));
      await stateB.flushPersistence();

      final dekB = cryptoB.cryptoV2.generateDek();
      // Giả lập tắt app / lỗi ổ cứng ngay khi lưu trạng thái Bước 4
      faultingKvB.failWritesRemaining = 1;

      await expectLater(
        stateB.migrateVaultV1ToV2(dek: dekB),
        throwsA(isA<StateError>()),
      );

      // Tệp v1 tuyệt đối chưa bị xoá, tệp v2 dở dang đã được dọn
      expect(await rawStoreB.readEncryptedBytes(refB), equals(encB.cipherBytes));
      expect(rawStoreB.entryCount, 1);

      // Mở lại ứng dụng từ storage đã lưu: giấy tờ vẫn mở được bản v1 gốc
      final reopenedB = FamilyHubState(
        storage: faultingKvB,
        cryptoService: cryptoB,
      );
      await reopenedB.loadFromStorage();
      final docReopenedB =
          reopenedB.vaultDocs.firstWhere((d) => d.id == 'doc_b');
      expect(docReopenedB.encryptedFilePath, refB);
      expect(
        await cryptoB.decryptStoredFile(
          docReopenedB.encryptedFilePath!,
          docReopenedB.ivBase64!,
          docId: 'doc_b',
        ),
        equals(plainB),
      );

      // Chạy nâng cấp lại trên instance mở lại -> thành công và xoá v1 cũ
      final retryReportB = await reopenedB.migrateVaultV1ToV2(dek: dekB);
      expect(retryReportB.migratedDocuments, 1);
      expect(await rawStoreB.readEncryptedBytes(refB), isNull);
      final docDoneB = reopenedB.vaultDocs.firstWhere((d) => d.id == 'doc_b');
      expect(
        await cryptoB.decryptStoredFile(
          docDoneB.encryptedFilePath!,
          docDoneB.ivBase64!,
          docId: 'doc_b',
        ),
        equals(plainB),
      );
    });

    test('IoVaultFileStore ghi/đọc/xoá tệp v2 và đọc/xoá được đường dẫn v1 cũ',
        () async {
      final tmpDir = Directory.systemTemp.createTempSync('fh_vault_store_io_');
      addTearDown(() {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      });

      final store = createPlatformVaultFileStore(directoryPath: tmpDir.path);
      final bytes = Uint8List.fromList([11, 22, 33, 44, 55]);
      final savedRef = await store.writeEncryptedBytes('v2_doc_test', bytes);
      expect(File(savedRef).existsSync(), isTrue);
      expect(await store.readEncryptedBytes(savedRef), equals(bytes));

      // Đường dẫn tệp v1 nằm ngoài thư mục mặc định vẫn đọc và xoá được
      final legacyDir = Directory('${tmpDir.path}/legacy_v1')..createSync();
      final legacyFile = File('${legacyDir.path}/old_doc.enc')
        ..writeAsBytesSync([9, 8, 7]);
      expect(
        await store.readEncryptedBytes(legacyFile.path),
        equals(Uint8List.fromList([9, 8, 7])),
      );
      await store.deleteEncryptedFile(legacyFile.path);
      expect(legacyFile.existsSync(), isFalse);

      await store.clearAll();
      expect(await store.readEncryptedBytes(savedRef), isNull);
    });

    test(
        'nâng cấp nhiều giấy tờ v1 -> v2: doc1 xong rồi doc2 lỗi thì VaultKeyStorage đã lưu DEK, doc1 giải mã được v2 và doc2 còn nguyên v1 để nâng cấp lại',
        () async {
      // Phần 1: doc1 xong Bước 5, doc2 lỗi Bước 2 (ghi file v2)
      final rawStore = MemoryVaultFileStore();
      final faultingFiles = _FaultingVaultFileStore(rawStore);
      final keyStorage = MemoryVaultKeyStorage();
      final crypto = VaultCryptoService(
        fileStore: faultingFiles,
        keyStorage: keyStorage,
      );
      final kvStore = _FaultingKeyValueStore();
      final state = FamilyHubState(storage: kvStore, cryptoService: crypto);
      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn Văn C',
        familyName: 'Gia đình C',
      );

      final plain1 = Uint8List.fromList(utf8.encode('GIAY_TO_1_TRANG_BIA'));
      final plain2 = Uint8List.fromList(utf8.encode('GIAY_TO_2_TRANG_BIA'));
      final enc1 = crypto.encryptBytes(plain1);
      final enc2 = crypto.encryptBytes(plain2);
      final ref1 = await rawStore.writeEncryptedBytes('doc_1', enc1.cipherBytes);
      final ref2 = await rawStore.writeEncryptedBytes('doc_2', enc2.cipherBytes);

      state.addVaultDocument(VaultDocument(
        id: 'doc_1',
        title: 'Giấy tờ 1',
        type: 'CCCD',
        encryptedSize: '1 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        spaceOwner: 'FAMILY',
        encryptedFilePath: ref1,
        ivBase64: enc1.ivBase64,
      ));
      state.addVaultDocument(VaultDocument(
        id: 'doc_2',
        title: 'Giấy tờ 2',
        type: 'Sổ Đỏ',
        encryptedSize: '1 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        spaceOwner: 'FAMILY',
        encryptedFilePath: ref2,
        ivBase64: enc2.ivBase64,
      ));
      await state.flushPersistence();

      final dek = crypto.cryptoV2.generateDek();
      // doc_2 là doc đầu tiên trong _vaultDocs (addVaultDocument insert ở index 0),
      // nên doc_2 chạy trước (write 1) và doc_1 chạy sau (write 2).
      // Vì vậy để 1 doc xong trước rồi doc kế tiếp lỗi ở write 2, đặt failAtWriteAttempt = 2.
      faultingFiles.failAtWriteAttempt = 2;

      await expectLater(
        state.migrateVaultV1ToV2(dek: dek),
        throwsA(isA<StateError>()),
      );

      // DEK đã phải được lưu vào VaultKeyStorage trước khi tệp v1 của doc đầu tiên (doc_2) bị xoá!
      expect(await keyStorage.readDek(), equals(dek));

      // Mở lại app từ storage & keyStorage (RAM trống) -> doc_2 đã v2 giải mã được, doc_1 còn nguyên v1
      final reopenedCrypto = VaultCryptoService(
        fileStore: rawStore,
        keyStorage: keyStorage,
      );
      final reopened = FamilyHubState(
        storage: kvStore,
        cryptoService: reopenedCrypto,
      );
      await reopened.loadFromStorage();
      await reopenedCrypto.restoreDekFromStorage();

      final d2 = reopened.vaultDocs.firstWhere((d) => d.id == 'doc_2');
      final d1 = reopened.vaultDocs.firstWhere((d) => d.id == 'doc_1');
      expect(VaultCryptoService.isV2Iv(d2.ivBase64), isTrue);
      expect(await rawStore.readEncryptedBytes(ref2), isNull);
      expect(
        await reopenedCrypto.decryptStoredFile(
          d2.encryptedFilePath!,
          d2.ivBase64!,
          docId: d2.id,
        ),
        equals(plain2),
      );

      expect(VaultCryptoService.isV2Iv(d1.ivBase64), isFalse);
      expect(d1.encryptedFilePath, ref1);
      expect(await rawStore.readEncryptedBytes(ref1), equals(enc1.cipherBytes));
      expect(
        await reopenedCrypto.decryptStoredFile(
          d1.encryptedFilePath!,
          d1.ivBase64!,
          docId: d1.id,
        ),
        equals(plain1),
      );

      // Tiếp theo test thêm trường hợp doc còn lại lỗi ở Bước 4 (lưu storage) khi nâng cấp lại -> vẫn rollback sạch
      kvStore.failWritesRemaining = 1;
      await expectLater(
        reopened.migrateVaultV1ToV2(dek: dek),
        throwsA(isA<StateError>()),
      );
      expect(await rawStore.readEncryptedBytes(ref1), equals(enc1.cipherBytes));

      // Nâng cấp lại lần cuối -> doc_2 được bỏ qua, doc_1 nâng cấp xong hoàn toàn
      final finalReport = await reopened.migrateVaultV1ToV2(dek: dek);
      expect(finalReport.skippedAlreadyV2, 1);
      expect(finalReport.migratedDocuments, 1);
      expect(await rawStore.readEncryptedBytes(ref1), isNull);
      final d1Done = reopened.vaultDocs.firstWhere((d) => d.id == 'doc_1');
      expect(
        await reopenedCrypto.decryptStoredFile(
          d1Done.encryptedFilePath!,
          d1Done.ivBase64!,
          docId: d1Done.id,
        ),
        equals(plain1),
      );

      // Phần 2: Nếu saveDek lỗi ngay ở lần persist đầu tiên thì state & storage phải rollback về v1
      final rawStoreRollback = MemoryVaultFileStore();
      final faultingKeyStorage = _FaultingVaultKeyStorage();
      final cryptoRollback = VaultCryptoService(
        fileStore: rawStoreRollback,
        keyStorage: faultingKeyStorage,
      );
      final kvRollback = MemoryKeyValueStore();
      final stateRollback = FamilyHubState(
        storage: kvRollback,
        cryptoService: cryptoRollback,
      );
      stateRollback.completeOnboardingCreateNew(
        fullName: 'Nguyễn Văn D',
        familyName: 'Gia đình D',
      );
      final plainR = Uint8List.fromList(utf8.encode('GIAY_TO_ROLLBACK'));
      final encR = cryptoRollback.encryptBytes(plainR);
      final refR = await rawStoreRollback.writeEncryptedBytes(
        'doc_r',
        encR.cipherBytes,
      );
      stateRollback.addVaultDocument(VaultDocument(
        id: 'doc_r',
        title: 'Giấy tờ R',
        type: 'CCCD',
        encryptedSize: '1 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        spaceOwner: 'FAMILY',
        encryptedFilePath: refR,
        ivBase64: encR.ivBase64,
      ));
      await stateRollback.flushPersistence();

      faultingKeyStorage.failNextSave = true;
      final dekR = cryptoRollback.cryptoV2.generateDek();
      await expectLater(
        stateRollback.migrateVaultV1ToV2(dek: dekR),
        throwsA(isA<StateError>()),
      );
      expect(await faultingKeyStorage.readDek(), isNull);
      expect(
        await rawStoreRollback.readEncryptedBytes(refR),
        equals(encR.cipherBytes),
      );
      expect(rawStoreRollback.entryCount, 1);

      final reopenedR = FamilyHubState(
        storage: kvRollback,
        cryptoService: cryptoRollback,
      );
      await reopenedR.loadFromStorage();
      final docRAfter = reopenedR.vaultDocs.firstWhere((d) => d.id == 'doc_r');
      expect(docRAfter.encryptedFilePath, refR);
      expect(VaultCryptoService.isV2Iv(docRAfter.ivBase64), isFalse);
      expect(
        await cryptoRollback.decryptStoredFile(
          docRAfter.encryptedFilePath!,
          docRAfter.ivBase64!,
          docId: docRAfter.id,
        ),
        equals(plainR),
      );
    });

    test(
        'encryptBytesAndStore và decryptStoredFile dùng chung fallback AAD khi không truyền docId',
        () async {
      final crypto = VaultCryptoService(
        fileStore: MemoryVaultFileStore(),
        keyStorage: MemoryVaultKeyStorage(),
      );
      final dek = crypto.cryptoV2.generateDek();
      await crypto.setActiveDek(dek);

      final plain = Uint8List.fromList(utf8.encode('ANH_KHONG_TRUYEN_DOC_ID'));
      final stored = await crypto.encryptBytesAndStore(plain, 'file_abc_1');
      expect(stored.ivBase64, startsWith(VaultCryptoService.v2IvPrefix));

      final decrypted = await crypto.decryptStoredFile(
        stored.encryptedFilePath,
        stored.ivBase64,
      );
      expect(decrypted, equals(plain));

      // Truyền sai docId vẫn bị GCM từ chối
      await expectLater(
        () => crypto.decryptStoredFile(
          stored.encryptedFilePath,
          stored.ivBase64,
          docId: 'wrong_doc',
        ),
        throwsA(isA<VaultCryptoException>()),
      );
    });

    test(
        'IoVaultKeyStorage không giữ bản sao DEK trong _ramFallback khi Keystore hoạt động, chỉ fallback RAM khi thiếu plugin',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      final fakeSecure = _FakeFlutterSecureStorage();
      final keyStorage = IoVaultKeyStorage(secureStorage: fakeSecure);
      final crypto = VaultCryptoV2();
      final dek1 = crypto.generateDek();
      final dek2 = crypto.generateDek();

      // 1. Khi thiếu plugin native -> fallback sang RAM tạm thời
      fakeSecure.throwMissingPluginOnWrite = true;
      await keyStorage.saveDek(dek1);
      expect(keyStorage.hasRamFallbackForTest, isTrue);
      fakeSecure.throwMissingPluginOnRead = true;
      expect(await keyStorage.readDek(), equals(dek1));

      // 2. Khi Keystore hoạt động bình thường -> không giữ bản sao DEK trong _ramFallback
      // và dọn sạch mọi bản sao RAM cũ nếu có
      fakeSecure.throwMissingPluginOnWrite = false;
      fakeSecure.throwMissingPluginOnRead = false;
      await keyStorage.saveDek(dek2);
      expect(keyStorage.hasRamFallbackForTest, isFalse);
      expect(await keyStorage.readDek(), equals(dek2));

      // Nếu đọc Keystore gặp MissingPluginException sau đó, không được trả về bản RAM cũ
      fakeSecure.throwMissingPluginOnRead = true;
      expect(await keyStorage.readDek(), isNull);
    });
  });

  group('Vá lỗi bảo mật Két & clearAllAccountData', () {
    testWidgets(
        'nút Mở két khẩn cấp ở màn Két khi đang khoá không tự mở được cho người không có quyền / chưa xác thực PIN',
        (WidgetTester tester) async {
      final state = FamilyHubState.sample();
      state.setSpace(AppSpace.family);
      state.updateAppPin('2468');
      state.lockSecurityNow();

      // Trường hợp 1: Thành viên thường (fm3 = member, không có quyền admin)
      state.setActingMember('fm3');
      expect(state.canAccessSharedVault(AppSpace.family), isFalse);
      expect(state.isSecuritySessionUnlocked, isFalse);

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyHubScope(
            state: state,
            child: const Scaffold(body: VaultScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Nút mở két khẩn cấp không được mở hộp thoại cấu hình hay tự mở Két
      await tester.tap(find.text('Mở két khẩn cấp'));
      await tester.pumpAndSettle();

      expect(
        find.text('Chỉ quản trị viên mới được cài đặt mở két khẩn cấp.'),
        findsOneWidget,
      );
      expect(find.text('Ủy quyền khẩn cấp'), findsNothing);
      expect(state.isSecuritySessionUnlocked, isFalse);
      expect(state.emergencyGrant.active, isFalse);
      expect(state.canAccessSharedVault(AppSpace.family), isFalse);

      // Gọi trực tiếp configureEmergencyBreakGlass khi không phải admin cũng bị chặn
      final configuredByMember = state.configureEmergencyBreakGlass(
        grantedToName: 'Nguyễn Minh Khôi',
        grantedToRelation: 'Con trai',
        active: true,
        duration: const Duration(hours: 24),
      );
      expect(configuredByMember, isFalse);
      expect(state.emergencyGrant.active, isFalse);

      // Đóng SnackBar cũ trước khi kiểm tra Trường hợp 2
      ScaffoldMessenger.of(tester.element(find.byType(VaultScreen)))
          .clearSnackBars();
      await tester.pumpAndSettle();

      // Trường hợp 2: Quản trị viên nhưng Két đang khoá (chưa xác thực PIN)
      state.setActingMember(null);
      state.lockSecurityNow();
      await tester.pumpAndSettle();
      expect(state.canManageVaultBreakGlass(), isTrue);
      expect(find.text('Xác thực'), findsOneWidget);

      await tester.ensureVisible(find.text('Mở két khẩn cấp'));
      await tester.tap(find.text('Mở két khẩn cấp'));
      await tester.pumpAndSettle();

      // Phải yêu cầu xác thực PIN, không mở thẳng form Ủy quyền khẩn cấp
      expect(find.text('Ủy quyền khẩn cấp'), findsNothing);
      expect(find.text('Xác thực mở két khẩn cấp'), findsOneWidget);
      expect(find.text('Mã PIN ứng dụng (4–6 số)'), findsOneWidget);

      // Nhập sai PIN -> vẫn khoá
      await tester.enterText(find.byType(TextField), '9999');
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();
      expect(find.text('Mã PIN ứng dụng chưa chính xác.'), findsOneWidget);
      expect(find.text('Ủy quyền khẩn cấp'), findsNothing);
      expect(state.isSecuritySessionUnlocked, isFalse);

      // Huỷ xác thực -> Két vẫn khoá hoàn toàn
      await tester.tap(find.text('Huỷ'));
      await tester.pumpAndSettle();
      expect(find.text('Ủy quyền khẩn cấp'), findsNothing);
      expect(state.isSecuritySessionUnlocked, isFalse);
      expect(state.emergencyGrant.active, isFalse);

      // Khi quản trị viên bật ủy quyền khẩn cấp cho người A, người B khác không được mở Két
      final enabledByAdmin = state.configureEmergencyBreakGlass(
        grantedToName: 'Trần Thị Mai',
        grantedToRelation: 'Vợ',
        active: true,
        duration: const Duration(hours: 24),
      );
      expect(enabledByAdmin, isTrue);
      state.setActingMember('fm3'); // Thành viên khác, không phải Trần Thị Mai
      expect(state.canAccessSharedVault(AppSpace.family), isFalse);
    });

    test('clearAllAccountData xoá sạch DEK trong VaultKeyStorage và toàn bộ tệp trong VaultFileStore',
        () async {
      final keyStorage = MemoryVaultKeyStorage();
      final fileStore = MemoryVaultFileStore();
      final cryptoService = VaultCryptoService(
        keyStorage: keyStorage,
        fileStore: fileStore,
      );
      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        cryptoService: cryptoService,
      );

      final dek = cryptoService.cryptoV2.generateDek();
      await cryptoService.setActiveDek(dek);
      expect(await keyStorage.readDek(), equals(dek));
      expect(cryptoService.hasActiveDek, isTrue);

      final stored = await cryptoService.encryptBytesAndStore(
        Uint8List.fromList(utf8.encode('Ảnh CCCD v2')),
        'doc_1',
      );
      // Thêm cả tệp mồ côi không gắn với VaultDocument để đảm bảo clearAll dọn sạch
      await fileStore.writeEncryptedBytes(
        'v2_orphan_leftover',
        Uint8List.fromList([1, 2, 3, 4]),
      );
      state.addVaultDocument(VaultDocument(
        id: 'doc_1',
        title: 'CCCD',
        type: 'CCCD',
        encryptedSize: '1 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        spaceOwner: 'PERSONAL',
        encryptedFilePath: stored.encryptedFilePath,
        ivBase64: stored.ivBase64,
      ));
      expect(fileStore.entryCount, 2);

      await state.clearAllAccountData();

      expect(cryptoService.hasActiveDek, isFalse);
      expect(await keyStorage.readDek(), isNull);
      expect(fileStore.entryCount, 0);
      expect(state.vaultDocs, isEmpty);
    });

    test(
        'chặn leo thang đặc quyền Mở két khẩn cấp qua AppSpace.personal, AppSpace.clan (kể cả manager) và khi đang isPreviewingOtherMember',
        () {
      // 1. Thành viên thường (member / viewer / senior) ở Gia đình:
      // dù chuyển sang AppSpace.personal hay làm manager ở AppSpace.clan vẫn bị chặn.
      for (final familyLevel in ['member', 'viewer', 'senior']) {
        final state = FamilyHubState(storage: MemoryKeyValueStore());
        state.bindCloudIdentity(
          uid: 'u_$familyLevel',
          personId: 'p_$familyLevel',
          level: FamilyHubState.accessLevelOfCloud(familyLevel),
          familyId: 'fam_1',
          cloudLevel: familyLevel,
          memberName: 'Thành viên $familyLevel',
        );
        state.bindCloudClan(
          uid: 'u_$familyLevel',
          clanId: 'clan_1',
          personId: 'cp_$familyLevel',
          level: SpaceAccessLevel.manager,
          memberName: 'Thành viên $familyLevel',
        );

        for (final space in [
          AppSpace.family,
          AppSpace.personal,
          AppSpace.clan,
        ]) {
          state.setSpace(space);
          expect(state.canManageVaultBreakGlass(), isFalse);
          expect(state.canManageVaultBreakGlass(space), isFalse);
          expect(state.canManageVaultBreakGlass(AppSpace.family), isFalse);
          expect(
            state.configureEmergencyBreakGlass(
              grantedToName: 'Thành viên $familyLevel',
              grantedToRelation: 'Con',
              active: true,
              duration: const Duration(hours: 24),
            ),
            isFalse,
          );
          expect(state.emergencyGrant.active, isFalse);
          expect(state.canAccessSharedVault(AppSpace.family), isFalse);
        }
      }

      // 2. Ủy quyền khẩn cấp chỉ áp dụng cho AppSpace.family, không dùng chéo sang AppSpace.clan
      final delegatedState = FamilyHubState(storage: MemoryKeyValueStore());
      delegatedState.bindCloudIdentity(
        uid: 'u_admin',
        personId: 'p_admin',
        level: SpaceAccessLevel.admin,
        familyId: 'fam_1',
        cloudLevel: 'admin',
        memberName: 'Nguyễn Hùng',
      );
      expect(
        delegatedState.configureEmergencyBreakGlass(
          grantedToName: 'Nguyễn Minh An',
          grantedToRelation: 'Con trai',
          active: true,
          duration: const Duration(hours: 24),
        ),
        isTrue,
      );

      // Khi quản trị viên Gia đình đang xem ở Personal hoặc Clan vẫn thu hồi được grant Gia đình,
      // nhưng canManageVaultBreakGlass(personal/clan) vẫn trả về false.
      delegatedState.setSpace(AppSpace.personal);
      expect(delegatedState.canManageVaultBreakGlass(), isFalse);
      expect(delegatedState.canManageVaultBreakGlass(AppSpace.clan), isFalse);
      expect(delegatedState.canManageVaultBreakGlass(AppSpace.family), isTrue);
      expect(
        delegatedState.configureEmergencyBreakGlass(
          grantedToName: 'Nguyễn Minh An',
          grantedToRelation: 'Con trai',
          active: false,
          duration: const Duration(hours: 24),
        ),
        isTrue,
      );
      expect(delegatedState.emergencyGrant.active, isFalse);

      // Bật lại grant cho 'Nguyễn Minh An' và mô phỏng máy của 'Nguyễn Minh An' (member ở cả nhà và họ)
      expect(
        delegatedState.configureEmergencyBreakGlass(
          grantedToName: 'Nguyễn Minh An',
          grantedToRelation: 'Con trai',
          active: true,
          duration: const Duration(hours: 24),
        ),
        isTrue,
      );
      final granteeState = FamilyHubState(storage: MemoryKeyValueStore());
      granteeState.bindCloudIdentity(
        uid: 'u_an',
        personId: 'p_an',
        level: SpaceAccessLevel.member,
        familyId: 'fam_1',
        cloudLevel: 'member',
        memberName: 'Nguyễn Minh An',
      );
      granteeState.bindCloudClan(
        uid: 'u_an',
        clanId: 'clan_1',
        personId: 'cp_an',
        level: SpaceAccessLevel.member,
        memberName: 'Nguyễn Minh An',
      );
      granteeState.applyRemoteJson({
        'emergencyGrant': delegatedState.emergencyGrant.toJson(),
      });
      expect(granteeState.canAccessSharedVault(AppSpace.family), isTrue);
      expect(granteeState.canAccessSharedVault(AppSpace.clan), isFalse);
      expect(granteeState.canManageVaultBreakGlass(AppSpace.family), isFalse);

      // 3. Đang ở chế độ Xem như thành viên (isPreviewingOtherMember) luôn bị chặn cấu hình Break-Glass
      final previewState = FamilyHubState.sample();
      // fm2 là admin trong dữ liệu mẫu, nhưng khi đang isPreviewingOtherMember vẫn bị chặn!
      previewState.setActingMember('fm2');
      expect(previewState.isPreviewingOtherMember, isTrue);
      for (final space in [
        AppSpace.family,
        AppSpace.personal,
        AppSpace.clan,
      ]) {
        previewState.setSpace(space);
        expect(previewState.canManageVaultBreakGlass(), isFalse);
        expect(previewState.canManageVaultBreakGlass(AppSpace.family), isFalse);
        expect(
          previewState.configureEmergencyBreakGlass(
            grantedToName: 'Nguyễn Minh An',
            grantedToRelation: 'Con trai',
            active: true,
            duration: const Duration(hours: 24),
          ),
          isFalse,
        );
      }
    });

    testWidgets(
        'VaultScreen chỉ hiện thẻ Mở két khẩn cấp ở AppSpace.family và ẩn mũi tên/vô hiệu khi người được ủy quyền khẩn cấp mở Két',
        (WidgetTester tester) async {
      final state = FamilyHubState.sample();
      state.updateAppPin('2468');
      state.markSecurityUnlocked();

      // 1. Ở Personal và Clan không hiện thẻ "Mở két khẩn cấp" (cả khi mở và khi khoá)
      for (final space in [AppSpace.personal, AppSpace.clan]) {
        state.setSpace(space);
        state.markSecurityUnlocked();
        await tester.pumpWidget(
          MaterialApp(
            home: FamilyHubScope(
              state: state,
              child: const Scaffold(body: VaultScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Mở két khẩn cấp'), findsNothing);

        state.lockSecurityNow();
        await tester.pumpAndSettle();
        expect(find.text('Mở két khẩn cấp'), findsNothing);
      }

      // 2. Người được ủy quyền khẩn cấp mở Két Gia đình (không có quyền quản trị):
      // Không hiện mũi tên cài đặt và bấm vào thẻ không mở hộp thoại Ủy quyền khẩn cấp.
      final granteeState = FamilyHubState(storage: MemoryKeyValueStore());
      granteeState.updateAppPin('1357');
      granteeState.bindCloudIdentity(
        uid: 'u_an',
        personId: 'p_an',
        level: SpaceAccessLevel.member,
        familyId: 'fam_1',
        cloudLevel: 'member',
        memberName: 'Nguyễn Minh An',
      );
      granteeState.applyRemoteJson({
        'emergencyGrant': EmergencyBreakGlassGrant(
          grantedToName: 'Nguyễn Minh An',
          grantedToRelation: 'Con trai',
          active: true,
          expiresAt: DateTime.now().add(const Duration(hours: 24)),
        ).toJson(),
      });
      granteeState.setSpace(AppSpace.family);
      granteeState.markSecurityUnlocked();
      expect(granteeState.canAccessSharedVault(AppSpace.family), isTrue);
      expect(granteeState.canManageVaultBreakGlass(AppSpace.family), isFalse);

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyHubScope(
            state: granteeState,
            child: const Scaffold(body: VaultScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mở két khẩn cấp'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
      await tester.tap(find.text('Mở két khẩn cấp'));
      await tester.pumpAndSettle();
      expect(find.text('Ủy quyền khẩn cấp'), findsNothing);
    });

    test(
        'shareVaultPagesWithTempCleanup xoá sạch tệp tạm giay_to_*.jpg sau finally cả khi chia sẻ thành công và khi hàm share ném lỗi',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('fh_vault_share_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final page1 = Uint8List.fromList([1, 2, 3, 4]);
      final page2 = Uint8List.fromList([5, 6, 7, 8]);
      var audited = 0;

      // Trường hợp 1: Chia sẻ thành công
      List<String> sharedNamesDuringCall = const [];
      await shareVaultPagesWithTempCleanup(
        docId: 'doc_share_ok',
        title: 'CCCD mặt trước',
        pages: [page1, page2],
        onBeforeShare: () => audited++,
        tempDirectoryResolver: () async => tempDir,
        shareFiles: (files, {String? subject}) async {
          expect(files.length, 2);
          expect(subject, 'CCCD mặt trước');
          sharedNamesDuringCall = [
            for (final f in files) f.path,
          ];
          for (final path in sharedNamesDuringCall) {
            expect(File(path).existsSync(), isTrue);
            expect(path, contains('giay_to_doc_share_ok_'));
            expect(path, endsWith('.jpg'));
          }
        },
      );
      expect(audited, 1);
      expect(sharedNamesDuringCall.length, 2);
      expect(tempDir.listSync(), isEmpty);

      // Trường hợp 2: Hàm share ném lỗi -> finally vẫn xoá sạch toàn bộ tệp tạm
      List<String> createdBeforeThrow = const [];
      await expectLater(
        () => shareVaultPagesWithTempCleanup(
          docId: 'doc_share_err',
          title: 'Sổ đỏ',
          pages: [page1, page2],
          onBeforeShare: () => audited++,
          tempDirectoryResolver: () async => tempDir,
          shareFiles: (files, {String? subject}) async {
            createdBeforeThrow = [for (final f in files) f.path];
            for (final path in createdBeforeThrow) {
              expect(File(path).existsSync(), isTrue);
            }
            throw StateError('Chia sẻ hệ thống thất bại');
          },
        ),
        throwsA(isA<StateError>()),
      );
      expect(createdBeforeThrow.length, 2);
      expect(tempDir.listSync(), isEmpty);
    });

    testWidgets(
        'VaultScreen nút Gửi ảnh giấy tờ dọn sạch tệp tạm giay_to_*.jpg qua try/finally',
        (WidgetTester tester) async {
      final tempDir = Directory.systemTemp.createTempSync('fh_vault_ui_share_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final crypto = VaultCryptoService(
        fileStore: MemoryVaultFileStore(),
        keyStorage: MemoryVaultKeyStorage(),
      );
      final dek = crypto.cryptoV2.generateDek();
      await crypto.setActiveDek(dek);

      // 1x1 PNG hợp lệ để Image.memory decode sạch trong widget test
      final png1x1 = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
      );
      final cover = await crypto.encryptBytesAndStore(
        Uint8List.fromList(png1x1),
        'doc_ui_cover',
        docId: 'doc_ui_1',
      );
      final page = await crypto.encryptBytesAndStore(
        Uint8List.fromList(png1x1),
        'doc_ui_p1',
        docId: 'doc_ui_1',
      );

      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        cryptoService: crypto,
      );
      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn Hùng',
        familyName: 'Gia đình UI',
      );
      state.updateAppPin('2468');
      state.setSpace(AppSpace.personal);
      state.markSecurityUnlocked();
      state.addVaultDocument(VaultDocument(
        id: 'doc_ui_1',
        title: 'Giấy tờ chia sẻ',
        type: 'CCCD',
        encryptedSize: '2 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        spaceOwner: 'PERSONAL',
        encryptedFilePath: cover.encryptedFilePath,
        ivBase64: cover.ivBase64,
        pagePaths: [page.encryptedFilePath],
        pageIvs: [page.ivBase64],
      ));

      var shareCalled = false;
      await tester.pumpWidget(
        MaterialApp(
          home: FamilyHubScope(
            state: state,
            child: Scaffold(
              body: VaultScreen(
                tempDirectoryResolver: () async => tempDir,
                shareTempFiles: (files, {String? subject}) async {
                  shareCalled = true;
                  expect(files.length, 2);
                  expect(subject, 'Giấy tờ chia sẻ');
                  for (final f in files) {
                    expect(File(f.path).existsSync(), isTrue);
                    expect(f.path, contains('giay_to_doc_ui_1_'));
                  }
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Giấy tờ chia sẻ'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Gửi ảnh giấy tờ'));
      await tester.tap(find.text('Gửi ảnh giấy tờ'));
      await tester.pumpAndSettle();
      expect(find.text('Gửi ảnh giấy tờ?'), findsOneWidget);
      await tester.tap(find.text('Gửi'));
      await tester.pump();
      for (var i = 0;
          i < 100 && (!shareCalled || tempDir.listSync().isNotEmpty);
          i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(shareCalled, isTrue);
      expect(tempDir.listSync(), isEmpty);
    });

    test(
        'VaultCryptoService.setActiveDek(persist: true) giữ nguyên _activeDek trong RAM nếu keyStorage.saveDek ném lỗi',
        () async {
      final faultingStorage = _FaultingVaultKeyStorage();
      final crypto = VaultCryptoService(
        fileStore: MemoryVaultFileStore(),
        keyStorage: faultingStorage,
      );
      final dek1 = crypto.cryptoV2.generateDek();
      final dek2 = crypto.cryptoV2.generateDek();

      // 1. Khi RAM chưa có DEK (_activeDek == null), saveDek lỗi -> RAM vẫn là null
      faultingStorage.failNextSave = true;
      await expectLater(
        crypto.setActiveDek(dek1, persist: true),
        throwsA(isA<StateError>()),
      );
      expect(crypto.hasActiveDek, isFalse);
      expect(crypto.activeDek, isNull);
      expect(await faultingStorage.readDek(), isNull);

      // 2. Lưu dek1 thành công vào Keystore & RAM
      await crypto.setActiveDek(dek1, persist: true);
      expect(crypto.hasActiveDek, isTrue);
      expect(crypto.activeDek, equals(dek1));
      expect(await faultingStorage.readDek(), equals(dek1));

      // 3. Đổi sang dek2 nhưng saveDek lỗi -> RAM vẫn giữ nguyên dek1 cũ
      faultingStorage.failNextSave = true;
      await expectLater(
        crypto.setActiveDek(dek2, persist: true),
        throwsA(isA<StateError>()),
      );
      expect(crypto.hasActiveDek, isTrue);
      expect(crypto.activeDek, equals(dek1));
      expect(await faultingStorage.readDek(), equals(dek1));
    });

    test(
        'updateUserProfile không bao giờ làm thay đổi _emergencyGrant đang hoạt động (admin, member, isPreviewingOtherMember)',
        () {
      // 1. Quản trị viên Gia đình đang bật grant cho người A
      final state = FamilyHubState(storage: MemoryKeyValueStore());
      state.bindCloudIdentity(
        uid: 'u_admin',
        personId: 'p_admin',
        level: SpaceAccessLevel.admin,
        familyId: 'fam_1',
        cloudLevel: 'admin',
        memberName: 'Nguyễn Hùng',
      );
      expect(
        state.configureEmergencyBreakGlass(
          grantedToName: 'Nguyễn Minh An',
          grantedToRelation: 'Con trai',
          active: true,
          duration: const Duration(hours: 24),
        ),
        isTrue,
      );
      final beforeExpires = state.emergencyGrant.expiresAt;

      // Admin đổi breakGlassDelegateName trong userProfile -> _emergencyGrant vẫn giữ nguyên
      state.updateUserProfile(
        state.userProfile.copyWith(
          breakGlassDelegateName: 'Người Khác Trong Hồ Sơ',
          breakGlassWaitHours: 72,
        ),
      );
      expect(state.emergencyGrant.active, isTrue);
      expect(state.emergencyGrant.grantedToName, 'Nguyễn Minh An');
      expect(state.emergencyGrant.grantedToRelation, 'Con trai');
      expect(state.emergencyGrant.expiresAt, beforeExpires);

      // Khi chưa kích hoạt break-glass, admin lưu breakGlassDelegateName cũng không tự bật/đổi _emergencyGrant
      expect(
        state.configureEmergencyBreakGlass(
          grantedToName: 'Nguyễn Minh An',
          grantedToRelation: 'Con trai',
          active: false,
          duration: const Duration(hours: 24),
        ),
        isTrue,
      );
      state.updateUserProfile(
        state.userProfile.copyWith(
          breakGlassDelegateName: 'Trần Thị Mai',
          breakGlassWaitHours: 48,
        ),
      );
      expect(state.emergencyGrant.active, isFalse);
      expect(state.emergencyGrant.grantedToName, 'Nguyễn Minh An');

      // 2. Thành viên thường (member) gọi updateUserProfile không thể chiếm/đổi _emergencyGrant
      final memberState = FamilyHubState(storage: MemoryKeyValueStore());
      memberState.bindCloudIdentity(
        uid: 'u_member',
        personId: 'p_member',
        level: SpaceAccessLevel.member,
        familyId: 'fam_1',
        cloudLevel: 'member',
        memberName: 'Thành viên Thường',
      );
      memberState.applyRemoteJson({
        'emergencyGrant': EmergencyBreakGlassGrant(
          grantedToName: 'Trần Thị Mai',
          grantedToRelation: 'Vợ',
          active: true,
          expiresAt: DateTime.now().add(const Duration(hours: 24)),
        ).toJson(),
      });
      memberState.updateUserProfile(
        memberState.userProfile.copyWith(
          breakGlassDelegateName: 'Thành viên Thường',
          breakGlassWaitHours: 24,
        ),
      );
      expect(memberState.emergencyGrant.grantedToName, 'Trần Thị Mai');
      expect(memberState.emergencyGrant.active, isTrue);
      expect(memberState.canAccessSharedVault(AppSpace.family), isFalse);

      // 3. Chế độ Xem như thành viên (isPreviewingOtherMember) cũng không làm đổi _emergencyGrant
      final previewState = FamilyHubState.sample();
      expect(
        previewState.configureEmergencyBreakGlass(
          grantedToName: 'Trần Thị Mai',
          grantedToRelation: 'Vợ',
          active: true,
          duration: const Duration(hours: 24),
        ),
        isTrue,
      );
      final previewExpires = previewState.emergencyGrant.expiresAt;
      previewState.setActingMember('fm2');
      expect(previewState.isPreviewingOtherMember, isTrue);
      previewState.updateUserProfile(
        previewState.userProfile.copyWith(
          breakGlassDelegateName: 'Người Giả Mạo',
          breakGlassWaitHours: 24,
        ),
      );
      expect(previewState.emergencyGrant.grantedToName, 'Trần Thị Mai');
      expect(previewState.emergencyGrant.active, isTrue);
      expect(previewState.emergencyGrant.expiresAt, previewExpires);
    });

    testWidgets(
        'SettingsScreen ẩn mục & form ủy quyền mở Két với thành viên thường và isPreviewingOtherMember, vẫn hiện cho quản trị viên Gia đình',
        (WidgetTester tester) async {
      Future<void> scrollToSosAndOpen(FamilyHubState state) async {
        await tester.pumpWidget(
          MaterialApp(
            home: FamilyHubScope(
              state: state,
              child: SettingsScreen(key: ValueKey(state), initialTab: 1),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final personalScrollable = find.ancestor(
          of: find.byTooltip('Sửa hồ sơ'),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text('SOS'),
          250,
          scrollable: personalScrollable,
        );
        await tester.pumpAndSettle();
      }

      // 1. Thành viên thường (member) -> không thấy mục 'Người thân được ủy quyền mở Két giấy tờ'
      final memberState = FamilyHubState(storage: MemoryKeyValueStore());
      memberState.bindCloudIdentity(
        uid: 'u_mem',
        personId: 'p_mem',
        level: SpaceAccessLevel.member,
        familyId: 'fam_1',
        cloudLevel: 'member',
        memberName: 'Nguyễn Minh Khôi',
      );
      memberState.updateUserProfile(
        memberState.userProfile.copyWith(
          breakGlassDelegateName: 'Trần Thị Mai',
          breakGlassWaitHours: 48,
        ),
      );

      await scrollToSosAndOpen(memberState);
      expect(find.text('SOS'), findsOneWidget);
      expect(
        find.text('Người thân được ủy quyền mở Két giấy tờ'),
        findsNothing,
      );

      await tester.tap(find.text('SOS'));
      await tester.pumpAndSettle();
      expect(find.text('Thông tin khẩn cấp'), findsOneWidget);
      expect(find.text('Khẩn cấp & Ủy quyền Két'), findsNothing);
      expect(
        find.text('Ủy quyền mở Két giấy tờ khi khẩn cấp'),
        findsNothing,
      );

      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(memberState.userProfile.breakGlassDelegateName, 'Trần Thị Mai');
      expect(memberState.userProfile.breakGlassWaitHours, 48);
      expect(memberState.emergencyGrant.active, isFalse);

      // 2. isPreviewingOtherMember -> cũng ẩn mục & phần form ủy quyền Két, giữ nguyên delegate cũ
      final previewState = FamilyHubState.sample();
      previewState.setActingMember('fm2');
      expect(previewState.isPreviewingOtherMember, isTrue);

      await scrollToSosAndOpen(previewState);
      expect(
        find.text('Người thân được ủy quyền mở Két giấy tờ'),
        findsNothing,
      );
      await tester.tap(find.text('SOS'));
      await tester.pumpAndSettle();
      expect(find.text('Thông tin khẩn cấp'), findsOneWidget);
      expect(find.text('Khẩn cấp & Ủy quyền Két'), findsNothing);
      expect(
        find.text('Ủy quyền mở Két giấy tờ khi khẩn cấp'),
        findsNothing,
      );
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(
        previewState.userProfile.breakGlassDelegateName,
        'Trần Thị Mai (Vợ)',
      );
      expect(previewState.userProfile.breakGlassWaitHours, 48);

      // 3. Quản trị viên Gia đình đang mở app ở không gian Cá nhân (AppSpace.personal)
      // vẫn thấy mục ủy quyền Két và khi Lưu không làm đổi _emergencyGrant đang bật.
      final adminState = FamilyHubState(storage: MemoryKeyValueStore());
      adminState.bindCloudIdentity(
        uid: 'u_admin',
        personId: 'p_admin',
        level: SpaceAccessLevel.admin,
        familyId: 'fam_1',
        cloudLevel: 'admin',
        memberName: 'Nguyễn Hùng',
      );
      adminState.configureEmergencyBreakGlass(
        grantedToName: 'Nguyễn Minh An',
        grantedToRelation: 'Con trai',
        active: true,
        duration: const Duration(hours: 24),
      );
      final adminGrantExpiresBefore = adminState.emergencyGrant.expiresAt;
      adminState.updateUserProfile(
        adminState.userProfile.copyWith(
          breakGlassDelegateName: 'Trần Thị Mai',
          breakGlassWaitHours: 72,
        ),
      );
      adminState.setSpace(AppSpace.personal);

      await scrollToSosAndOpen(adminState);
      expect(
        find.text('Người thân được ủy quyền mở Két giấy tờ'),
        findsOneWidget,
      );
      await tester.tap(find.text('Người thân được ủy quyền mở Két giấy tờ'));
      await tester.pumpAndSettle();
      expect(find.text('Khẩn cấp & Ủy quyền Két'), findsOneWidget);
      expect(
        find.text('Ủy quyền mở Két giấy tờ khi khẩn cấp'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('24 giờ'));
      await tester.tap(find.text('24 giờ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(adminState.userProfile.breakGlassWaitHours, 24);
      expect(adminState.emergencyGrant.grantedToName, 'Nguyễn Minh An');
      expect(adminState.emergencyGrant.active, isTrue);
      expect(adminState.emergencyGrant.expiresAt, adminGrantExpiresBefore);
    });

    testWidgets(
        'InboxHubScreen & computeInboxNotifications phân quyền đúng hành động thu hồi Break-Glass',
        (WidgetTester tester) async {
      // 1. Quản trị viên Gia đình dù đang ở AppSpace.clan vẫn thấy action cancelBreakGlass & thu hồi được
      final adminState = FamilyHubState(storage: MemoryKeyValueStore());
      adminState.bindCloudIdentity(
        uid: 'u_admin',
        personId: 'p_admin',
        level: SpaceAccessLevel.admin,
        familyId: 'fam_1',
        cloudLevel: 'admin',
        memberName: 'Nguyễn Hùng',
      );
      adminState.bindCloudClan(
        uid: 'u_admin',
        clanId: 'clan_1',
        personId: 'cp_admin',
        level: SpaceAccessLevel.member,
        memberName: 'Nguyễn Hùng',
      );
      adminState.setSpace(AppSpace.clan);
      expect(
        adminState.configureEmergencyBreakGlass(
          grantedToName: 'Nguyễn Minh An',
          grantedToRelation: 'Con trai',
          active: true,
          duration: const Duration(hours: 24),
        ),
        isTrue,
      );

      final adminNotif = adminState
          .computeInboxNotifications()
          .firstWhere((n) => n.id == 'live_break_glass');
      expect(adminNotif.actionType, NotificationActionType.cancelBreakGlass);
      expect(adminNotif.actionTargetId, 'break_glass');
      expect(adminNotif.actionLabel, 'Thu hồi ngay');

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyHubScope(
            state: adminState,
            child: const InboxHubScreen(
              key: ValueKey('inbox_admin'),
              initialTab: 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cần duyệt (1)'), findsOneWidget);
      expect(find.text('Thu hồi'), findsOneWidget);

      // Bấm vào dòng cảnh báo chuyển sang tab Cần duyệt và thấy thẻ thu hồi
      await tester.tap(find.text('Cảnh báo: Ủy quyền mở Két khẩn cấp đang bật'));
      await tester.pumpAndSettle();
      expect(find.text('Đang cho người thân mở Két'), findsOneWidget);
      expect(find.text('Thu hồi quyền mở két ngay'), findsOneWidget);

      // Thu hồi thành công ở tab Cần duyệt
      await tester.tap(find.text('Thu hồi quyền mở két ngay'));
      await tester.pumpAndSettle();
      expect(adminState.emergencyGrant.active, isFalse);
      expect(find.text('Đã thu hồi quyền mở Két.'), findsOneWidget);

      // Thu hồi qua action trên tab Thông báo cũng thành công
      expect(
        adminState.configureEmergencyBreakGlass(
          grantedToName: 'Nguyễn Minh An',
          grantedToRelation: 'Con trai',
          active: true,
          duration: const Duration(hours: 24),
        ),
        isTrue,
      );
      adminState.markNotificationsUnread(['live_break_glass']);
      ScaffoldMessenger.of(tester.element(find.byType(InboxHubScreen)))
          .clearSnackBars();
      await tester.tap(find.textContaining('Thông báo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thu hồi'));
      await tester.pumpAndSettle();
      expect(adminState.emergencyGrant.active, isFalse);
      expect(find.text('Đã thu hồi quyền mở Két.'), findsOneWidget);

      // 2. Thành viên thường chỉ thấy thông báo chỉ-đọc, không cộng pendingApprovals và không hiện thẻ ở Cần duyệt
      final memberState = FamilyHubState(storage: MemoryKeyValueStore());
      memberState.bindCloudIdentity(
        uid: 'u_mem',
        personId: 'p_mem',
        level: SpaceAccessLevel.member,
        familyId: 'fam_1',
        cloudLevel: 'member',
        memberName: 'Thành viên Thường',
      );
      memberState.applyRemoteJson({
        'emergencyGrant': EmergencyBreakGlassGrant(
          grantedToName: 'Nguyễn Minh An',
          grantedToRelation: 'Con trai',
          active: true,
          expiresAt: DateTime.now().add(const Duration(hours: 24)),
        ).toJson(),
      });

      final memberNotif = memberState
          .computeInboxNotifications()
          .firstWhere((n) => n.id == 'live_break_glass');
      expect(memberNotif.actionType, NotificationActionType.none);
      expect(memberNotif.actionTargetId, isNull);
      expect(memberNotif.actionLabel, isNull);

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyHubScope(
            state: memberState,
            child: const InboxHubScreen(
              key: ValueKey('inbox_member'),
              initialTab: 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Cảnh báo: Ủy quyền mở Két khẩn cấp đang bật'),
        findsOneWidget,
      );
      expect(find.text('Thu hồi'), findsNothing);
      expect(find.text('Cần duyệt'), findsOneWidget);
      expect(find.text('Cần duyệt (1)'), findsNothing);

      // Bấm vào dòng cảnh báo ở tab Thông báo không được chuyển sang tab Cần duyệt
      await tester.tap(find.text('Cảnh báo: Ủy quyền mở Két khẩn cấp đang bật'));
      await tester.pumpAndSettle();
      expect(find.text('Đang cho người thân mở Két'), findsNothing);

      // Chuyển thủ công sang tab Cần duyệt cũng không thấy thẻ hay nút thu hồi
      await tester.tap(find.text('Cần duyệt'));
      await tester.pumpAndSettle();
      expect(find.text('Đang cho người thân mở Két'), findsNothing);
      expect(find.text('Thu hồi quyền mở két ngay'), findsNothing);

      // 3. Chế độ isPreviewingOtherMember cũng chỉ thấy thông báo chỉ-đọc và không cộng pendingApprovals
      final previewState = FamilyHubState.sample();
      expect(
        previewState.configureEmergencyBreakGlass(
          grantedToName: 'Nguyễn Minh An',
          grantedToRelation: 'Con trai',
          active: true,
          duration: const Duration(hours: 24),
        ),
        isTrue,
      );
      final adminPendingCount = previewState.reviewableClaimRequests.length +
          1 +
          previewState.reviewableTreeChanges.length +
          (previewState.canManageFund
              ? previewState.pendingFundEntries.length
              : 0) +
          (previewState.canReviewScholarship
              ? previewState.pendingScholarships.length
              : 0);

      previewState.setActingMember('fm2');
      expect(previewState.isPreviewingOtherMember, isTrue);
      final previewNotif = previewState
          .computeInboxNotifications()
          .firstWhere((n) => n.id == 'live_break_glass');
      expect(previewNotif.actionType, NotificationActionType.none);
      expect(previewNotif.actionTargetId, isNull);
      expect(previewNotif.actionLabel, isNull);

      final expectedPreviewApprovals =
          previewState.reviewableClaimRequests.length +
              previewState.reviewableTreeChanges.length +
              (previewState.canManageFund
                  ? previewState.pendingFundEntries.length
                  : 0) +
              (previewState.canReviewScholarship
                  ? previewState.pendingScholarships.length
                  : 0);
      expect(expectedPreviewApprovals, lessThan(adminPendingCount));

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyHubScope(
            state: previewState,
            child: const InboxHubScreen(
              key: ValueKey('inbox_preview'),
              initialTab: 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Thu hồi'), findsNothing);
      expect(
        find.text(
          expectedPreviewApprovals > 0
              ? 'Cần duyệt ($expectedPreviewApprovals)'
              : 'Cần duyệt',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cảnh báo: Ủy quyền mở Két khẩn cấp đang bật'));
      await tester.pumpAndSettle();
      expect(find.text('Đang cho người thân mở Két'), findsNothing);

      await tester.tap(find.textContaining('Cần duyệt'));
      await tester.pumpAndSettle();
      expect(find.text('Đang cho người thân mở Két'), findsNothing);
      expect(find.text('Thu hồi quyền mở két ngay'), findsNothing);

      // 4. Khi action bị gọi trực tiếp mà configureEmergencyBreakGlass trả về false -> không hiện SnackBar thành công giả
      final deniedState = _DeniedConfigureBreakGlassState(
        storage: MemoryKeyValueStore(),
      );
      deniedState.bindCloudIdentity(
        uid: 'u_admin',
        personId: 'p_admin',
        level: SpaceAccessLevel.admin,
        familyId: 'fam_1',
        cloudLevel: 'admin',
        memberName: 'Nguyễn Hùng',
      );
      deniedState.applyRemoteJson({
        'emergencyGrant': EmergencyBreakGlassGrant(
          grantedToName: 'Nguyễn Minh An',
          grantedToRelation: 'Con trai',
          active: true,
          expiresAt: DateTime.now().add(const Duration(hours: 24)),
        ).toJson(),
      });

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyHubScope(
            state: deniedState,
            child: const InboxHubScreen(
              key: ValueKey('inbox_denied'),
              initialTab: 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Thu hồi'));
      await tester.pumpAndSettle();
      expect(
        find.text('Chỉ quản trị viên mới được thu hồi mở két khẩn cấp.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
      expect(find.text('Đã thu hồi quyền mở Két.'), findsNothing);
      expect(deniedState.emergencyGrant.active, isTrue);

      ScaffoldMessenger.of(tester.element(find.byType(InboxHubScreen)))
          .clearSnackBars();
      await tester.tap(find.text('Cần duyệt (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thu hồi quyền mở két ngay'));
      await tester.pumpAndSettle();
      expect(
        find.text('Chỉ quản trị viên mới được thu hồi mở két khẩn cấp.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
      expect(find.text('Đã thu hồi quyền mở Két.'), findsNothing);
      expect(deniedState.emergencyGrant.active, isTrue);
    });

    testWidgets(
        'VaultScreen nút mở Két dùng hubButtonLabel (FittedBox + Text 1 dòng)',
        (WidgetTester tester) async {
      final state = FamilyHubState.sample();
      state.updateAppPin('2468');
      state.lockSecurityNow();
      state.setSpace(AppSpace.family);

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyHubScope(
            state: state,
            child: const Scaffold(body: VaultScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final openText = tester.widget<Text>(find.text('Mở két'));
      expect(openText.maxLines, 1);
      expect(openText.softWrap, isFalse);
      expect(
        find.ancestor(
          of: find.text('Mở két'),
          matching: find.byType(FittedBox),
        ),
        findsOneWidget,
      );

      state.setActingMember('fm3');
      await tester.pumpAndSettle();

      final deniedText =
          tester.widget<Text>(find.text('Cần quyền Quản trị để mở'));
      expect(deniedText.maxLines, 1);
      expect(deniedText.softWrap, isFalse);
      expect(
        find.ancestor(
          of: find.text('Cần quyền Quản trị để mở'),
          matching: find.byType(FittedBox),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
        '[Minor #4] sửa giấy tờ Két mã hoá xong toàn bộ ảnh mới rồi mới xoá ảnh cũ; lỗi giữa chừng dọn tệp mới dở và giữ nguyên ảnh cũ',
        (WidgetTester tester) async {
      final rawStore = MemoryVaultFileStore();
      final faultingStore = _FaultingVaultFileStore(rawStore);
      final crypto = VaultCryptoService(
        fileStore: faultingStore,
        keyStorage: MemoryVaultKeyStorage(),
      );
      final dek = crypto.cryptoV2.generateDek();
      await crypto.setActiveDek(dek);

      final png1x1 = Uint8List.fromList(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
        ),
      );
      final oldCoverBytes = Uint8List.fromList([...png1x1, 1, 2, 3]);
      final oldPageBytes = Uint8List.fromList([...png1x1, 4, 5, 6]);
      final newCoverBytes = Uint8List.fromList([...png1x1, 7, 8, 9]);
      final newPageBytes = Uint8List.fromList([...png1x1, 10, 11, 12]);

      const docId = 'doc_replace_safe';
      final oldCover = await crypto.encryptBytesAndStore(
        oldCoverBytes,
        docId,
        docId: docId,
      );
      final oldPage = await crypto.encryptBytesAndStore(
        oldPageBytes,
        '${docId}_old_p1',
        docId: docId,
      );

      final state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        cryptoService: crypto,
      );
      addTearDown(state.dispose);
      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn An',
        familyName: 'Gia đình An',
      );
      state.setSpace(AppSpace.personal);
      state.markSecurityUnlocked();
      state.addVaultDocument(VaultDocument(
        id: docId,
        title: 'Sổ đỏ gia đình',
        type: 'Sổ Đỏ',
        encryptedSize: '2 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        spaceOwner: 'PERSONAL',
        encryptedFilePath: oldCover.encryptedFilePath,
        ivBase64: oldCover.ivBase64,
        pagePaths: [oldPage.encryptedFilePath],
        pageIvs: [oldPage.ivBase64],
      ));

      final pickedQueue = <XFile>[
        XFile.fromData(newCoverBytes, name: 'new_cover.png'),
        XFile.fromData(newPageBytes, name: 'new_page.png'),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: FamilyHubScope(
            state: state,
            child: Scaffold(
              body: VaultScreen(
                pickImageOverride: (_) async =>
                    pickedQueue.isEmpty ? null : pickedQueue.removeAt(0),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Mở chi tiết -> Sửa / Đính kèm ảnh -> Bỏ các ảnh cũ, chụp lại -> chọn 2 ảnh mới.
      await tester.tap(find.text('Sổ đỏ gia đình'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Sửa / Đính kèm ảnh'));
      await tester.tap(find.text('Sửa / Đính kèm ảnh'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Bỏ các ảnh cũ, chụp lại'));
      await tester.tap(find.text('Bỏ các ảnh cũ, chụp lại'));
      await tester.pumpAndSettle();

      // Ảnh cũ vẫn phải còn nguyên trên đĩa khi chưa bấm Lưu!
      expect(rawStore.entryCount, 2);
      expect(await rawStore.readEncryptedBytes(oldCover.encryptedFilePath), isNotNull);
      expect(await rawStore.readEncryptedBytes(oldPage.encryptedFilePath), isNotNull);

      await tester.ensureVisible(find.text('Chọn từ máy'));
      await tester.tap(find.text('Chọn từ máy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chọn từ máy'));
      await tester.pumpAndSettle();

      // Giả lập lỗi ghi tệp ở ảnh mới thứ 2 (tổng số lần ghi trước đó là 2 -> lần ghi thứ 4 sẽ lỗi).
      faultingStore.failAtWriteAttempt = faultingStore.writeAttempts + 2;

      await tester.tap(find.text('Lưu bảo mật'));
      await tester.pumpAndSettle();

      // Ảnh cũ phải CÒN NGUYÊN VẸN và giải mã được; tệp mới tạo dở (lần ghi thứ 3) phải được dọn sạch!
      expect(rawStore.entryCount, 2);
      expect(
        await crypto.decryptStoredFile(
          oldCover.encryptedFilePath,
          oldCover.ivBase64,
          docId: docId,
        ),
        equals(oldCoverBytes),
      );
      expect(
        await crypto.decryptStoredFile(
          oldPage.encryptedFilePath,
          oldPage.ivBase64,
          docId: docId,
        ),
        equals(oldPageBytes),
      );
      final afterFailDoc = state.vaultDocs.firstWhere((d) => d.id == docId);
      expect(afterFailDoc.encryptedFilePath, oldCover.encryptedFilePath);
      expect(afterFailDoc.pagePaths, [oldPage.encryptedFilePath]);
      expect(find.text('Chỉnh sửa giấy tờ'), findsOneWidget);
      expect(
        find.text('Không thể đọc hoặc mã hoá ảnh mới. Giữ nguyên ảnh cũ.'),
        findsOneWidget,
      );

      // Xoá SnackBar đang che nút Lưu bảo mật ở đáy màn hình rồi lưu lại thành công -> mã hoá đủ 2 ảnh mới rồi mới xoá 2 ảnh cũ.
      ScaffoldMessenger.of(tester.element(find.text('Chỉnh sửa giấy tờ')))
          .clearSnackBars();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu bảo mật'));
      await tester.pumpAndSettle();

      expect(find.text('Chỉnh sửa giấy tờ'), findsNothing);
      expect(rawStore.entryCount, 2);
      expect(await rawStore.readEncryptedBytes(oldCover.encryptedFilePath), isNull);
      expect(await rawStore.readEncryptedBytes(oldPage.encryptedFilePath), isNull);

      final updatedDoc = state.vaultDocs.firstWhere((d) => d.id == docId);
      expect(updatedDoc.encryptedFilePath, isNotNull);
      expect(updatedDoc.encryptedFilePath, isNot(oldCover.encryptedFilePath));
      expect(updatedDoc.pagePaths, hasLength(1));
      expect(
        await crypto.decryptStoredFile(
          updatedDoc.encryptedFilePath!,
          updatedDoc.ivBase64!,
          docId: docId,
        ),
        equals(newCoverBytes),
      );
      expect(
        await crypto.decryptStoredFile(
          updatedDoc.pagePaths.single,
          updatedDoc.pageIvs.single,
          docId: docId,
        ),
        equals(newPageBytes),
      );

      // Trường hợp pickedImages.isEmpty và clearPhotos == true: chỉ xoá ảnh cũ khi bấm Lưu bảo mật.
      await tester.tap(find.text('Sổ đỏ gia đình'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Sửa / Đính kèm ảnh'));
      await tester.tap(find.text('Sửa / Đính kèm ảnh'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Bỏ các ảnh cũ, chụp lại'));
      await tester.tap(find.text('Bỏ các ảnh cũ, chụp lại'));
      await tester.pumpAndSettle();
      expect(rawStore.entryCount, 2);

      await tester.tap(find.text('Lưu bảo mật'));
      await tester.pumpAndSettle();
      expect(rawStore.entryCount, 0);
      final clearedDoc = state.vaultDocs.firstWhere((d) => d.id == docId);
      expect(clearedDoc.encryptedFilePath, isNull);
      expect(clearedDoc.pagePaths, isEmpty);
    });
  });
}
