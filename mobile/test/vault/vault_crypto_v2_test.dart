import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/security/vault_crypto_v2.dart';
import 'package:family_hub/core/security/vault_file_store.dart';
import 'package:family_hub/core/security/vault_key_storage.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/features/vault/presentation/vault_screen.dart';

/// VaultFileStore bọc MemoryVaultFileStore cho phép giả lập lỗi ghi hoặc
/// hỏng dữ liệu đọc lại ở giữa quá trình nâng cấp v1 -> v2.
class _FaultingVaultFileStore implements VaultFileStore {
  final MemoryVaultFileStore inner;
  bool failNextWrite = false;
  bool corruptNextV2ReadBack = false;
  int writeAttempts = 0;

  _FaultingVaultFileStore(this.inner);

  @override
  Future<String> writeEncryptedBytes(String fileId, Uint8List bytes) async {
    writeAttempts++;
    if (failNextWrite) {
      failNextWrite = false;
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
    await inner.writeJson(key, value);
  }

  @override
  Future<void> deleteKey(String key) => inner.deleteKey(key);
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
  });
}
