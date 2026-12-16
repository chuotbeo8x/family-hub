import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/security/vault_crypto_v2.dart';
import 'package:family_hub/core/security/vault_file_store.dart';
import 'package:family_hub/core/security/vault_file_store_io.dart';
import 'package:family_hub/core/security/vault_key_storage.dart';
import 'package:family_hub/core/services/platform_file_share.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/storage/local_database_idb_driver.dart';
import 'package:family_hub/core/storage/local_database_web.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_diff.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/features/notebook/presentation/notebook_hub_screen.dart';
import 'package:family_hub/features/vault/presentation/vault_screen.dart';
import 'package:family_hub/main.dart';

class _TransientIdbSession implements IndexedDbSession {
  _TransientIdbSession(this._driver);

  final _TransientIdbDriver _driver;
  bool _closed = false;

  @override
  bool get isClosed => _closed;

  @override
  Future<String?> get(String key) async {
    if (_closed) {
      throw const IndexedDbConnectionException('Session already closed');
    }
    if (_driver.transientReadDropsRemaining > 0) {
      _driver.transientReadDropsRemaining--;
      _closed = true;
      throw const IndexedDbConnectionException('Transient read disconnect');
    }
    return _driver.persisted[key];
  }

  @override
  Future<void> put(String key, String value) async {
    if (_closed) {
      throw const IndexedDbConnectionException('Session already closed');
    }
    if (_driver.transientWriteDropsRemaining > 0) {
      _driver.transientWriteDropsRemaining--;
      _closed = true;
      throw const IndexedDbConnectionException('Transient write disconnect');
    }
    _driver.persisted[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (_closed) {
      throw const IndexedDbConnectionException('Session already closed');
    }
    if (_driver.transientDeleteDropsRemaining > 0) {
      _driver.transientDeleteDropsRemaining--;
      _closed = true;
      throw const IndexedDbConnectionException('Transient delete disconnect');
    }
    _driver.persisted.remove(key);
  }

  @override
  void close() {
    _closed = true;
  }
}

class _TransientIdbDriver implements IndexedDbDriver {
  final Map<String, String> persisted = <String, String>{};
  int openAttempts = 0;
  int transientReadDropsRemaining = 0;
  int transientWriteDropsRemaining = 0;
  int transientDeleteDropsRemaining = 0;

  @override
  Future<IndexedDbSession?> open(
    String dbName, {
    required void Function() onConnectionLost,
  }) async {
    openAttempts++;
    return _TransientIdbSession(this);
  }
}

void main() {
  group('Wave 12A — AppLock, Vault, Backup & Storage Regression', () {
    test(
      '1. mergeUndo bảo vệ khoá cục bộ nhạy cảm và giữ sửa đổi xen kẽ',
      () {
        final before = <String, dynamic>{
          'todos': [
            {'id': 't1', 'title': 'Việc cũ', 'spaceOwner': 'FAMILY'},
          ],
          'sharedNotes': [
            {'id': 'n1', 'title': 'Ghi chú trước', 'spaceOwner': 'FAMILY'},
          ],
          'appSettings': {'autoLockMinutes': 5},
          'emergencyGrant': {'active': false},
          'vaultAuditLogs': [
            {'timestamp': '2026-01-01', 'action': 'old'},
          ],
          'authAccount': {'cloudUid': 'uid_old'},
          'activeSpace': 'family',
          'isSeniorMode': false,
          'actingMemberId': null,
          'directMessages': <String, dynamic>{},
        };
        final after = <String, dynamic>{
          'todos': [
            {'id': 't1', 'title': 'Việc sau sync', 'spaceOwner': 'FAMILY'},
          ],
          'sharedNotes': [
            {'id': 'n1', 'title': 'Ghi chú trước', 'spaceOwner': 'FAMILY'},
            {'id': 'n2', 'title': 'Ghi chú thêm lúc sync', 'spaceOwner': 'FAMILY'},
          ],
          'appSettings': {'autoLockMinutes': 15},
          'emergencyGrant': {'active': false},
          'vaultAuditLogs': const <Map<String, dynamic>>[],
          'authAccount': {'cloudUid': 'uid_after'},
          'activeSpace': 'clan',
          'isSeniorMode': false,
          'actingMemberId': 'm_after',
          'directMessages': const <String, dynamic>{},
        };
        final current = <String, dynamic>{
          'todos': [
            {'id': 't1', 'title': 'Người dùng vừa sửa', 'spaceOwner': 'FAMILY'},
          ],
          'sharedNotes': [
            {'id': 'n1', 'title': 'Ghi chú trước', 'spaceOwner': 'FAMILY'},
            {'id': 'n2', 'title': 'Ghi chú thêm lúc sync', 'spaceOwner': 'FAMILY'},
          ],
          'appSettings': {'autoLockMinutes': 0, 'vaultPin': 'keep-device-pin'},
          'emergencyGrant': {'active': true, 'grantedToName': 'An'},
          'vaultAuditLogs': [
            {'timestamp': '2026-12-16', 'action': 'current-audit'},
          ],
          'authAccount': {'cloudUid': 'uid_current'},
          'activeSpace': 'personal',
          'isSeniorMode': true,
          'actingMemberId': 'm_current',
          'directMessages': {
            'dm1': {'id': 'dm1', 'text': 'Tin riêng'},
          },
        };

        final merged = mergeUndo(before: before, after: after, current: current);

        // Concurrently modified todos keep current.
        expect(
          (merged['todos'] as List).single['title'],
          'Người dùng vừa sửa',
        );
        // Untouched sharedNotes revert to before.
        expect((merged['sharedNotes'] as List).length, 1);
        expect((merged['sharedNotes'] as List).single['id'], 'n1');

        // Protected device/governance/privacy keys stay at current values.
        expect((merged['appSettings'] as Map)['vaultPin'], 'keep-device-pin');
        expect((merged['appSettings'] as Map)['autoLockMinutes'], 0);
        expect((merged['emergencyGrant'] as Map)['active'], isTrue);
        expect((merged['vaultAuditLogs'] as List).single['action'], 'current-audit');
        expect((merged['authAccount'] as Map)['cloudUid'], 'uid_current');
        expect(merged['activeSpace'], 'personal');
        expect(merged['isSeniorMode'], isTrue);
        expect(merged['actingMemberId'], 'm_current');
        expect((merged['directMessages'] as Map).containsKey('dm1'), isTrue);
      },
    );

    test(
      '2. exportBackupJson loại PIN, token, nhật ký két, Break-Glass và mục nhạy cảm khi đang khoá',
      () {
        final state = FamilyHubState(storage: MemoryKeyValueStore());
        state.completeOnboardingCreateNew(
          fullName: 'Trần Bình',
          familyName: 'Nhà Trần',
        );
        expect(state.updateAppPin('2468'), isTrue);
        state.bindCloudIdentity(
          uid: 'u_export',
          personId: 'p_export',
          level: SpaceAccessLevel.admin,
          familyId: 'fam_export',
          cloudLevel: 'admin',
          memberName: 'Trần Bình',
        );
        state.addSharedNote('Công khai', 'Nội dung thường');
        state.addSharedNote(
          'Mật khẩu ngân hàng',
          '99998888',
          isSensitive: true,
        );
        state.addVaultDocument(
          const VaultDocument(
            id: 'v_locked_1',
            title: 'Sổ đỏ bản chính',
            type: 'Sổ đỏ',
            encryptedSize: '120 KB',
            updatedAt: '16/12/2026',
          ),
        );
        state.logVaultAudit('Mở Két thử');
        state.configureEmergencyBreakGlass(
          grantedToPersonId: 'p_sub',
          grantedToName: 'Con trai',
          grantedToRelation: 'Con',
          active: true,
          duration: const Duration(hours: 24),
        );
        state.lockSecurityNow();

        final lockedExport =
            jsonDecode(state.exportBackupJson()) as Map<String, dynamic>;
        final lockedSettings =
            lockedExport['appSettings'] as Map<String, dynamic>;
        expect(lockedSettings.containsKey('vaultPin'), isFalse);
        expect(lockedSettings.containsKey('vaultPinInitialized'), isFalse);
        expect(lockedSettings.containsKey('pinFailedCount'), isFalse);
        expect(lockedSettings.containsKey('pinLockedUntil'), isFalse);
        expect(lockedExport.containsKey('emergencyGrant'), isFalse);
        expect(lockedExport.containsKey('vaultAuditLogs'), isFalse);
        expect(lockedExport.containsKey('vaultDocs'), isFalse);
        final lockedNotes = lockedExport['sharedNotes'] as List<dynamic>;
        expect(lockedNotes.length, 1);
        expect((lockedNotes.single as Map)['title'], 'Công khai');
        final auth = lockedExport['authAccount'] as Map<String, dynamic>;
        expect(auth.containsKey('cloudUid'), isFalse);
        expect(auth.containsKey('cloudFamilyId'), isFalse);
        expect(auth.containsKey('cloudClanId'), isFalse);

        final explicitSensitiveExport = jsonDecode(
          state.exportBackupJson(includeSensitive: true),
        ) as Map<String, dynamic>;
        expect((explicitSensitiveExport['vaultDocs'] as List).length, 1);
        expect((explicitSensitiveExport['sharedNotes'] as List).length, 2);
      },
    );

    test(
      '3. importBackupJson chặn quá cỡ, lọc path traversal, rollback toàn phần khi lỗi, vô hiệu hoá Break-Glass và tăng securityLockEpoch',
      () async {
        final keyStorage = MemoryVaultKeyStorage();
        final crypto = VaultCryptoService(
          keyStorage: keyStorage,
          fileStore: MemoryVaultFileStore(),
        );
        final dek = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));
        await crypto.setActiveDek(dek, persist: false);
        final state = FamilyHubState(
          storage: MemoryKeyValueStore(),
          cryptoService: crypto,
        );
        state.completeOnboardingCreateNew(
          fullName: 'Chủ máy',
          familyName: 'Nhà Chủ',
        );
        expect(state.updateAppPin('1357'), isTrue);
        state.markSecurityUnlocked();

        // 3a. Size cap (> 20 MiB).
        final oversized = '{"v":1,"pad":"${'a' * (20 * 1024 * 1024 + 64)}"}';
        expect(state.importBackupJson(oversized), isFalse);

        // 3b. Rollback state + genealogy when malformed payload fails mid-import.
        final validNoteBefore = state.sharedNotes.length;
        final genealogyBeforeCount = state.genealogy.members.length;
        final badPayload = jsonDecode(state.exportBackupJson(includeSensitive: true))
            as Map<String, dynamic>;
        badPayload['sharedNotes'] = [
          {'id': 12345}, // Invalid type throws during SharedNote.fromJson
        ];
        badPayload['genealogy'] = {
          'egoMemberId': 'corrupt',
          'members': const <Map<String, dynamic>>[],
          'edges': const <Map<String, dynamic>>[],
          'history': const <Map<String, dynamic>>[],
        };
        expect(state.importBackupJson(jsonEncode(badPayload)), isFalse);
        expect(state.sharedNotes.length, validNoteBefore);
        expect(state.genealogy.members.length, genealogyBeforeCount);

        // 3c. Sanitize traversal vault paths, force emergencyGrant inactive,
        // preserve device AppLock, increment securityLockEpoch & clear RAM DEK.
        final cleanBackup = jsonDecode(state.exportBackupJson(includeSensitive: true))
            as Map<String, dynamic>;
        cleanBackup['vaultDocs'] = [
          {
            'id': 'v_trav',
            'title': 'Doc kiểm tra path',
            'type': 'Khác',
            'encryptedSize': '1 KB',
            'updatedAt': '16/12/2026',
            'spaceOwner': 'FAMILY',
            'note': '',
            'encryptedFilePath': '../escape/secret.enc',
            'ivBase64': 'ZmFrZWl2',
            'pagePaths': ['../../etc/passwd', '/ok_folder/page1.enc'],
            'pageIvs': ['iv0', 'iv1'],
          },
        ];
        cleanBackup['emergencyGrant'] = {
          'grantedToPersonId': 'p_attacker',
          'grantedToName': 'Kẻ lạ',
          'grantedToRelation': 'Khách',
          'active': true,
          'expiresAtIso': DateTime.now()
              .add(const Duration(hours: 24))
              .toUtc()
              .toIso8601String(),
        };
        cleanBackup['appSettings'] = {
          'vaultPin': '9999',
          'vaultPinInitialized': true,
          'pinFailedCount': 0,
        };

        final epochBefore = state.securityLockEpoch;
        expect(state.importBackupJson(jsonEncode(cleanBackup)), isTrue);
        expect(state.securityLockEpoch, greaterThan(epochBefore));
        expect(crypto.hasActiveDek, isFalse);
        expect(state.isSecuritySessionUnlocked, isFalse);
        // Device PIN preserved (not overwritten by backup's 9999).
        expect(state.verifyAppPin('1357'), isTrue);
        expect(state.verifyAppPin('9999'), isFalse);
        // Emergency grant forced inactive.
        expect(state.emergencyGrant.active, isFalse);
        // Path traversal stripped while valid .enc path preserved.
        final importedDoc =
            state.vaultDocs.firstWhere((d) => d.id == 'v_trav');
        expect(importedDoc.encryptedFilePath, isNull);
        expect(importedDoc.ivBase64, isNull);
        expect(importedDoc.pagePaths, ['/ok_folder/page1.enc']);
        expect(importedDoc.pageIvs, ['iv1']);
      },
    );

    test(
      '4. verifyAppPin thất bại và updateAppPin flush persistence ngay xuống storage',
      () async {
        final store = MemoryKeyValueStore();
        final state = FamilyHubState(storage: store);
        expect(state.updateAppPin('2468'), isTrue);

        // Immediately persisted without waiting for debounce timer.
        final afterSet = await store.readJson(FamilyHubState.storageKey);
        expect(afterSet, isNotNull);
        final savedPin =
            (afterSet!['appSettings'] as Map<String, dynamic>)['vaultPin']
                as String?;
        expect(savedPin, isNotNull);
        expect(savedPin, isNot('2468')); // Hashed

        expect(state.verifyAppPin('9999'), isFalse);
        final afterFail = await store.readJson(FamilyHubState.storageKey);
        expect(
          (afterFail!['appSettings'] as Map<String, dynamic>)['pinFailedCount'],
          1,
        );
      },
    );

    test(
      '5. VaultWrappedKeyBundle.fromJson và VaultCryptoService.verifyPin kiểm tra version/iterations/hex chặt chẽ',
      () {
        const fakeCipher = {
          'nonceBase64': 'AAAAAAAAAAAA',
          'cipherBase64': 'AAAA',
          'tagBase64': 'AAAAAAAAAAAAAAAAAAAAAA==',
        };
        expect(
          () => VaultWrappedKeyBundle.fromJson({
            'version': 99,
            'saltBase64': 'AQIDBA==',
            'iterations': 1000,
            'wrappedByPassphrase': fakeCipher,
            'wrappedByRecovery': fakeCipher,
          }),
          throwsA(isA<VaultCryptoException>()),
        );
        expect(
          () => VaultWrappedKeyBundle.fromJson({
            'version': VaultCryptoV2.currentVersion,
            'saltBase64': 'AQIDBA==',
            'iterations': 999,
            'wrappedByPassphrase': fakeCipher,
            'wrappedByRecovery': fakeCipher,
          }),
          throwsA(isA<VaultCryptoException>()),
        );
        expect(
          () => VaultWrappedKeyBundle.fromJson({
            'version': VaultCryptoV2.currentVersion,
            'saltBase64': 'AQIDBA==',
            'iterations': 2000001,
            'wrappedByPassphrase': fakeCipher,
            'wrappedByRecovery': fakeCipher,
          }),
          throwsA(isA<VaultCryptoException>()),
        );

        final crypto = VaultCryptoService(
          keyStorage: MemoryVaultKeyStorage(),
          fileStore: MemoryVaultFileStore(),
        );
        expect(crypto.verifyPin('2468', 'pbkdf2_v1:0:AQID:AQID'), isFalse);
        expect(crypto.verifyPin('2468', 'pbkdf2_v1:-5:AQID:AQID'), isFalse);
        expect(
          crypto.verifyPin('2468', 'pbkdf2_v1:2000001:AQID:AQID'),
          isFalse,
        );
        expect(
          crypto.verifyPin('2468', 'pbkdf2_v1:1000:!!!:AQID'),
          isFalse,
        );
        expect(crypto.verifyPin('2468', 'pbkdf2_v1:1000::AQID'), isFalse);
      },
    );

    test(
      '6. IoVaultFileStore chặn path traversal, đường dẫn ngoài thư mục Két và tệp không phải .enc',
      () async {
        final root = Directory.systemTemp.createTempSync('fh_vault_store_');
        final outside = Directory.systemTemp.createTempSync('fh_vault_out_');
        addTearDown(() {
          if (root.existsSync()) root.deleteSync(recursive: true);
          if (outside.existsSync()) outside.deleteSync(recursive: true);
        });

        final vaultDir = Directory(p.join(root.path, 'vault_encrypted'))
          ..createSync(recursive: true);
        final siblingEscapeEnc = File(p.join(root.path, 'escaped.enc'))
          ..writeAsBytesSync([9, 8, 7]);
        final outsideEnc = File(p.join(outside.path, 'secret.enc'))
          ..writeAsBytesSync([1, 2, 3]);
        final nonEnc = File(p.join(vaultDir.path, 'plain.txt'))
          ..writeAsBytesSync([4, 5, 6]);

        final store = IoVaultFileStore(directoryPath: vaultDir.path);
        final traversalRef = p.join(vaultDir.path, '..', 'escaped.enc');

        expect(await store.readEncryptedBytes(traversalRef), isNull);
        await store.deleteEncryptedFile(traversalRef);
        expect(siblingEscapeEnc.existsSync(), isTrue);

        expect(await store.readEncryptedBytes(outsideEnc.path), isNull);
        await store.deleteEncryptedFile(outsideEnc.path);
        expect(outsideEnc.existsSync(), isTrue);

        expect(await store.readEncryptedBytes(nonEnc.path), isNull);
        await store.deleteEncryptedFile(nonEnc.path);
        expect(nonEnc.existsSync(), isTrue);
      },
    );

    test(
      '7. migrateV1DocumentsToV2 với continueOnMissingFile và migrateVaultV1ToV2(onlyDocId) hoạt động chính xác',
      () async {
        final fileStore = MemoryVaultFileStore();
        final crypto = VaultCryptoService(
          keyStorage: MemoryVaultKeyStorage(),
          fileStore: fileStore,
        );
        final v1A = await crypto.encryptBytesAndStore(
          Uint8List.fromList([10, 20, 30]),
          'v1_a',
          autoProvisionDek: false,
        );
        final v1B = await crypto.encryptBytesAndStore(
          Uint8List.fromList([40, 50, 60]),
          'v1_b',
          autoProvisionDek: false,
        );

        final state = FamilyHubState(
          storage: MemoryKeyValueStore(),
          cryptoService: crypto,
        );
        state.addVaultDocument(
          VaultDocument(
            id: 'doc_a',
            title: 'Doc A',
            type: 'Khác',
            encryptedSize: '3 B',
            updatedAt: '16/12/2026',
            encryptedFilePath: v1A.encryptedFilePath,
            ivBase64: v1A.ivBase64,
          ),
        );
        state.addVaultDocument(
          VaultDocument(
            id: 'doc_missing',
            title: 'Doc Missing',
            type: 'Khác',
            encryptedSize: '3 B',
            updatedAt: '16/12/2026',
            encryptedFilePath: 'mem://missing_file.enc',
            ivBase64: v1A.ivBase64,
          ),
        );
        state.addVaultDocument(
          VaultDocument(
            id: 'doc_b',
            title: 'Doc B',
            type: 'Khác',
            encryptedSize: '3 B',
            updatedAt: '16/12/2026',
            encryptedFilePath: v1B.encryptedFilePath,
            ivBase64: v1B.ivBase64,
          ),
        );

        final dek = crypto.cryptoV2.generateDek();
        // Migrate only doc_a first using onlyDocId.
        final singleReport = await state.migrateVaultV1ToV2(
          dek: dek,
          onlyDocId: 'doc_a',
          continueOnMissingFile: false,
        );
        expect(singleReport.migratedDocuments, 1);
        expect(
          VaultCryptoService.isV2Iv(
            state.vaultDocs.firstWhere((d) => d.id == 'doc_a').ivBase64,
          ),
          isTrue,
        );
        expect(
          VaultCryptoService.isV2Iv(
            state.vaultDocs.firstWhere((d) => d.id == 'doc_b').ivBase64,
          ),
          isFalse,
        );

        // Migrating remaining docs with continueOnMissingFile skips doc_missing
        // without failing doc_b.
        final restReport = await state.migrateVaultV1ToV2(
          dek: dek,
          continueOnMissingFile: true,
        );
        expect(restReport.skippedMissingDocIds, ['doc_missing']);
        expect(restReport.migratedDocuments, 1);
        expect(
          VaultCryptoService.isV2Iv(
            state.vaultDocs.firstWhere((d) => d.id == 'doc_b').ivBase64,
          ),
          isTrue,
        );
      },
    );

    test(
      '8. EmergencyBreakGlassGrant so khớp chính xác grantedToPersonId kể cả khi trùng tên hiển thị',
      () {
        final grantJson = EmergencyBreakGlassGrant(
          grantedToPersonId: 'p_real_an',
          grantedToName: 'Nguyễn Minh An',
          grantedToRelation: 'Con trai',
          active: true,
          expiresAt: DateTime.now().add(const Duration(hours: 12)),
        ).toJson();

        // Impostor with exact same display name but different personId is denied.
        final impostor = FamilyHubState(storage: MemoryKeyValueStore());
        impostor.bindCloudIdentity(
          uid: 'u_impostor',
          personId: 'p_impostor',
          level: SpaceAccessLevel.member,
          familyId: 'fam_bg',
          cloudLevel: 'member',
          memberName: 'Nguyễn Minh An',
        );
        impostor.applyRemoteJson({'emergencyGrant': grantJson});
        expect(impostor.canAccessSharedVault(AppSpace.family), isFalse);

        // Authorized grantee with matching grantedToPersonId is allowed.
        final realGrantee = FamilyHubState(storage: MemoryKeyValueStore());
        realGrantee.bindCloudIdentity(
          uid: 'u_real',
          personId: 'p_real_an',
          level: SpaceAccessLevel.member,
          familyId: 'fam_bg',
          cloudLevel: 'member',
          memberName: 'Nguyễn Minh An',
        );
        realGrantee.applyRemoteJson({'emergencyGrant': grantJson});
        expect(realGrantee.canAccessSharedVault(AppSpace.family), isTrue);
      },
    );

    test(
      '9. vaultDocsForSpace và visibleVaultDocs bám sát activeSpace (Personal / Family / Clan)',
      () {
        final state = FamilyHubState(storage: MemoryKeyValueStore());
        state.completeOnboardingCreateNew(
          fullName: 'Trưởng họ',
          familyName: 'Nhà Trưởng',
        );
        state.applyRemoteJson({'clanEnabled': true});
        state.addVaultDocument(
          const VaultDocument(
            id: 'v_fam',
            title: 'Két nhà',
            type: 'Khác',
            encryptedSize: '1 KB',
            updatedAt: '16/12/2026',
            spaceOwner: 'FAMILY',
          ),
        );
        state.addVaultDocument(
          const VaultDocument(
            id: 'v_per',
            title: 'Két riêng',
            type: 'Khác',
            encryptedSize: '1 KB',
            updatedAt: '16/12/2026',
            spaceOwner: 'PERSONAL',
          ),
        );
        state.addVaultDocument(
          const VaultDocument(
            id: 'v_clan',
            title: 'Két họ',
            type: 'Khác',
            encryptedSize: '1 KB',
            updatedAt: '16/12/2026',
            spaceOwner: 'CLAN',
          ),
        );

        state.setSpace(AppSpace.personal);
        expect(state.visibleVaultDocs.map((d) => d.id), ['v_per']);
        expect(state.vaultDocsForSpace().map((d) => d.id), ['v_per']);

        state.setSpace(AppSpace.family);
        expect(state.visibleVaultDocs.map((d) => d.id), ['v_fam']);

        state.setSpace(AppSpace.clan);
        expect(state.visibleVaultDocs.map((d) => d.id), ['v_clan']);
      },
    );

    testWidgets(
      '10. lockSecurityNow tăng securityLockEpoch, xoá DEK RAM và tự đóng sheet VaultScreen / NotesModuleView',
      (WidgetTester tester) async {
        final crypto = VaultCryptoService(
          keyStorage: MemoryVaultKeyStorage(),
          fileStore: MemoryVaultFileStore(),
        );
        await crypto.setActiveDek(
          Uint8List.fromList(List<int>.filled(32, 7)),
          persist: false,
        );
        final state = FamilyHubState(
          storage: MemoryKeyValueStore(),
          cryptoService: crypto,
        );
        state.completeOnboardingCreateNew(
          fullName: 'Chủ Két',
          familyName: 'Nhà Két',
        );
        expect(state.updateAppPin('2468'), isTrue);
        state.updateAppSettings(state.appSettings.copyWith(autoLockMinutes: 5));
        state.markSecurityUnlocked();
        state.addVaultDocument(
          const VaultDocument(
            id: 'v_open_doc',
            title: 'Hợp đồng bí mật',
            type: 'Khác',
            encryptedSize: '1 KB',
            updatedAt: '16/12/2026',
            docNumber: '99887766',
          ),
        );
        state.addSharedNote(
          'Mật mã két sắt',
          'Toạ độ bí mật',
          isSensitive: true,
        );

        // Verify VaultScreen detail sheet closes when lockSecurityNow fires.
        await tester.binding.setSurfaceSize(const Size(412, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: FamilyHubScope(
              state: state,
              child: const Scaffold(body: VaultScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('9988••7766'), findsNothing);
        await tester.tap(find.text('Hợp đồng bí mật'));
        await tester.pumpAndSettle();
        expect(find.textContaining('9988••7766'), findsOneWidget);

        final epochBefore = state.securityLockEpoch;
        state.lockSecurityNow();
        await tester.pumpAndSettle();
        expect(state.securityLockEpoch, greaterThan(epochBefore));
        expect(crypto.hasActiveDek, isFalse);
        expect(find.textContaining('9988••7766'), findsNothing);

        // Verify NotesModuleView detail sheet closes when lockSecurityNow fires.
        await crypto.setActiveDek(
          Uint8List.fromList(List<int>.filled(32, 8)),
          persist: false,
        );
        state.markSecurityUnlocked();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: NotesModuleView(state: state)),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mật mã két sắt'));
        await tester.pumpAndSettle();
        expect(find.text('Toạ độ bí mật'), findsOneWidget);

        state.lockSecurityNow();
        await tester.pumpAndSettle();
        expect(find.text('Toạ độ bí mật'), findsNothing);
      },
    );

    test(
      '11. PlatformFileShare cô lập thư mục tạm đồng thời và cleanupStaleTempFiles dọn sạch tệp tồn đọng',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('fh_share_w12a_');
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        final siblingKeep = File(p.join(tempDir.path, 'sibling_keep.txt'))
          ..writeAsStringSync('keep-me');
        final staleDir =
            Directory(p.join(tempDir.path, 'family_hub_share', 'stale_prev'))
              ..createSync(recursive: true);
        File(p.join(staleDir.path, 'leaked.jpg')).writeAsBytesSync([1, 2, 3]);

        await PlatformFileShare.cleanupStaleTempFiles(
          tempDirectoryResolver: () async => tempDir,
        );
        expect(siblingKeep.existsSync(), isTrue);
        expect(
          Directory(p.join(tempDir.path, 'family_hub_share')).existsSync(),
          isFalse,
        );

        // Run two overlapping shares and confirm isolated invocation dirs.
        final c1Enter = Completer<void>();
        final c1Release = Completer<void>();
        final parents = <String>[];

        final f1 = PlatformFileShare.shareGeneratedFiles(
          files: [
            PlatformShareFile(
              bytes: Uint8List.fromList([1]),
              fileName: 'same.txt',
              mimeType: 'text/plain',
            ),
          ],
          tempDirectoryResolver: () async => tempDir,
          shareFilesOverride: (files, {String? subject}) async {
            parents.add(File(files.single.path).parent.path);
            c1Enter.complete();
            await c1Release.future;
            expect(File(files.single.path).existsSync(), isTrue);
          },
        );
        await c1Enter.future;

        await PlatformFileShare.shareGeneratedFiles(
          files: [
            PlatformShareFile(
              bytes: Uint8List.fromList([2]),
              fileName: 'same.txt',
              mimeType: 'text/plain',
            ),
          ],
          tempDirectoryResolver: () async => tempDir,
          shareFilesOverride: (files, {String? subject}) async {
            parents.add(File(files.single.path).parent.path);
            expect(File(files.single.path).existsSync(), isTrue);
          },
        );

        c1Release.complete();
        await f1;

        expect(parents.length, 2);
        expect(parents[0], isNot(equals(parents[1])));
        expect(siblingKeep.existsSync(), isTrue);
        expect(
          Directory(p.join(tempDir.path, 'family_hub_share')).existsSync(),
          isFalse,
        );
      },
    );

    test(
      '12. IndexedDbKeyValueStore tự nối lại khi rớt kết nối tạm thời và đồng bộ dirty/deleted fallback',
      () async {
        final driver = _TransientIdbDriver();
        final store = IndexedDbKeyValueStore(
          dbName: 'w12a_retry.db',
          driver: driver,
        );

        driver.persisted['k_r'] = jsonEncode({'v': 1});
        // Read fails once with connection error, succeeds on immediate retry.
        driver.transientReadDropsRemaining = 1;
        expect(await store.readJson('k_r'), {'v': 1});
        expect(driver.openAttempts, 2);
        expect(store.hasOpenConnectionForTest, isTrue);

        // Write fails once with connection error, retries & clears dirty flag.
        driver.transientWriteDropsRemaining = 1;
        await store.writeJson('k_w', {'ok': true});
        expect(store.dirtyFallbackKeysForTest, isEmpty);
        expect(jsonDecode(driver.persisted['k_w']!), {'ok': true});

        // Two consecutive write connection drops leave dirty key, which flushes
        // automatically once DB reconnects on a subsequent operation.
        driver.transientWriteDropsRemaining = 2;
        await store.writeJson('k_pending', {'queued': 42});
        expect(store.dirtyFallbackKeysForTest, contains('k_pending'));

        driver.transientDeleteDropsRemaining = 0;
        await store.deleteKey('k_r');
        expect(store.dirtyFallbackKeysForTest, isEmpty);
        expect(store.deletedFallbackKeysForTest, isEmpty);
        expect(jsonDecode(driver.persisted['k_pending']!), {'queued': 42});
        expect(driver.persisted.containsKey('k_r'), isFalse);
      },
    );

    testWidgets(
      '13. Bảo vệ lệch tài khoản cho tài khoản Solo đã onboarding khi UID đổi hoặc đăng xuất',
      (WidgetTester tester) async {
        final backend = MemoryBackend();
        final store = MemoryKeyValueStore();
        final state = FamilyHubState(storage: store);
        state.completeOnboardingCreateNew(
          fullName: 'Solo User',
          familyName: 'Nhà Solo',
        );
        state.syncFromFirebaseUser(
          const AuthUser(
            uid: 'uid_solo_a',
            email: 'soloA@example.com',
            displayName: 'Solo User',
          ),
        );
        expect(state.isAnyCloudBound, isFalse);
        expect(state.needsOnboarding, isFalse);
        expect(state.authAccount.cloudUid, 'uid_solo_a');

        // Direct call with mismatched UID must not overwrite solo account.
        state.syncFromFirebaseUser(
          const AuthUser(
            uid: 'uid_other_b',
            email: 'otherB@example.com',
            displayName: 'Other User',
          ),
        );
        expect(state.authAccount.cloudUid, 'uid_solo_a');
        expect(state.authAccount.email, 'soloA@example.com');

        // AppRoot must mark cloudSessionExpired and lock security on mismatched user.
        final auth = FakeAuthService(
          fakeGoogleEmail: 'otherB@example.com',
          fakeGoogleName: 'Other User',
        );
        await auth.signInWithGoogle(); // currentUser is now fake-uid-1 != uid_solo_a
        final remote = MemoryRemoteStore.client(backend, 'dev_solo');
        final sync = SyncEngine(
          state: state,
          remote: remote,
          local: store,
          deviceId: 'dev_solo',
        );
        final cloud = CloudServices(
          auth: auth,
          family: CloudFamilyService(remote: remote, state: state, sync: sync),
          sync: sync,
        );
        state.updateAppPin('2468');
        state.markSecurityUnlocked();
        expect(state.isSecuritySessionUnlocked, isTrue);

        await tester.binding.setSurfaceSize(const Size(800, 1400));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(FamilyHubApp(initialState: state, cloud: cloud));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(state.authAccount.cloudUid, 'uid_solo_a');
        expect(state.cloudSessionExpired, isTrue);
        expect(state.isSecuritySessionUnlocked, isFalse);

        // When signed out while solo account has a locked UID, keep session
        // locked and flag expired.
        await auth.signOut();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(state.cloudSessionExpired, isTrue);
        expect(state.isSecuritySessionUnlocked, isFalse);
      },
    );
  });
}
