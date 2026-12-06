import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/cloud_vault_sync_service.dart';
import 'package:family_hub/core/media/memory_storage_backend.dart';
import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/security/vault_crypto_v2.dart';
import 'package:family_hub/core/security/vault_file_store.dart';
import 'package:family_hub/core/security/vault_key_storage.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/qr_scan_screen.dart';
import 'package:family_hub/features/vault/presentation/vault_screen.dart';
import 'package:family_hub/main.dart';

class _VaultTestDevice {
  _VaultTestDevice({
    required this.deviceId,
    required this.backend,
    required this.storageBackend,
    AuthService? auth,
    MemoryKeyValueStore? appStore,
    MemoryKeyValueStore? syncStore,
    MemoryVaultKeyStorage? keyStorage,
    MemoryVaultFileStore? fileStore,
  })  : auth = auth ?? FakeAuthService(),
        appStore = appStore ?? MemoryKeyValueStore(),
        syncStore = syncStore ?? MemoryKeyValueStore(),
        keyStorage = keyStorage ?? MemoryVaultKeyStorage(),
        fileStore = fileStore ?? MemoryVaultFileStore() {
    crypto = VaultCryptoService(
      keyStorage: this.keyStorage,
      fileStore: this.fileStore,
    );
    state = FamilyHubState(
      storage: this.appStore,
      cryptoService: crypto,
    );
    remote = MemoryRemoteStore.client(backend, deviceId);
  }

  final String deviceId;
  final MemoryBackend backend;
  final MemoryStorageBackend storageBackend;
  final AuthService auth;
  final MemoryKeyValueStore appStore;
  final MemoryKeyValueStore syncStore;
  final MemoryVaultKeyStorage keyStorage;
  final MemoryVaultFileStore fileStore;
  late final VaultCryptoService crypto;
  late final FamilyHubState state;
  late final MemoryRemoteStore remote;
  late CloudServices cloud;

  CloudVaultSyncService get vaultSync => cloud.vaultSync!;

  Future<void> init({int pbkdf2Iterations = 1000}) async {
    await syncStore.writeJson('sync_device_id', {'id': deviceId});
    cloud = await buildCloudServicesWith(
      state: state,
      appStore: appStore,
      syncStore: syncStore,
      auth: auth,
      remoteFactory: (_) => remote,
      storageBackend: storageBackend,
      vaultPbkdf2Iterations: pbkdf2Iterations,
    );
  }

  Future<AuthUser> signInGoogleAs({
    required String email,
    required String name,
  }) async {
    if (auth case final FakeAuthService fake) {
      if (fake.currentUser == null) {
        try {
          return await fake.signInWithEmail(email, 'secret123');
        } on AuthFailure {
          return fake.registerWithEmail(email, 'secret123', displayName: name);
        }
      }
    }
    return auth.signInWithGoogle();
  }

  Future<void> dispose() async {
    await cloud.sync.stop();
    await cloud.clanSync?.stop();
    await cloud.vaultSync?.stop();
    state.dispose();
  }
}

Future<void> _settle([int ticks = 20]) async {
  for (var i = 0; i < ticks; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Đợi một Future hoàn tất an toàn bên trong `testWidgets` (FakeAsync),
/// tránh kẹt khi stream subscription từ `MemoryRemoteStore.watch` huỷ khác zone.
Future<void> _awaitInWidgetTest(
  WidgetTester tester,
  Future<void> future,
) async {
  var done = false;
  Object? error;
  future.then(
    (_) => done = true,
    onError: (Object e) {
      error = e;
      done = true;
    },
  );
  for (var i = 0; i < 40 && !done; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 20));
  }
  if (!done) fail('Chờ dừng dịch vụ đồng bộ Két quá lâu.');
  if (error != null) throw error!;
}

final Uint8List _samplePng = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  ),
);

void main() {
  group('Tách Két khỏi đồng bộ Gia đình và Dòng họ', () {
    test(
        'SyncEngine gia dinh va dong ho bo qua hoan toan vaultDocs, vaultAuditLogs, emergencyGrant ngay ca khi server cu va shadow cu con du lieu',
        () async {
      final backend = MemoryBackend();
      final store = MemoryKeyValueStore();
      final state = FamilyHubState(storage: store);
      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn Hùng',
        familyName: 'Nhà Hùng',
      );
      state.addVaultDocument(const VaultDocument(
        id: 'v_local_only',
        title: 'CCCD bí mật',
        type: 'CCCD',
        encryptedSize: '1 MB',
        updatedAt: '06/12/2026',
        spaceOwner: 'FAMILY',
        docNumber: '001190012345',
        note: 'Không bao giờ lên families/',
      ));
      state.configureEmergencyBreakGlass(
        grantedToName: 'Trần Thị Mai',
        grantedToRelation: 'Vợ',
        active: true,
        duration: const Duration(hours: 24),
      );
      await state.flushPersistence();

      final remote = MemoryRemoteStore.client(backend, 'A');
      // Giả lập dữ liệu cũ trên server ở families/F1/... và clans/C1/...
      final legacyRemote = MemoryRemoteStore.client(backend, 'OLD');
      await legacyRemote.apply([
        const UpsertOp('families/F1/vaultDocs', 'legacy_v', {
          'id': 'legacy_v',
          'title': 'Cũ trên server',
          'type': 'CCCD',
          'encryptedSize': '1 KB',
          'updatedAt': '01/01/2026',
        }),
        const UpsertOp('families/F1/vaultAuditLogs', 'value', {
          'value': [
            {'timestamp': '01/01', 'action': 'Cũ'},
          ],
        }),
        const UpsertOp('families/F1/emergencyGrant', 'value', {
          'value': {
            'grantedToName': 'Kẻ lạ',
            'grantedToRelation': 'Khác',
            'active': true,
            'expiresAtIso': '2030-01-01T00:00:00.000Z',
          },
        }),
      ], deviceId: 'OLD');

      // Giả lập shadow cũ trên đĩa còn dính các khoá Két
      await store.writeJson('sync_shadow_F1', {
        'vaultDocs': [
          {'id': 'legacy_v'}
        ],
        'vaultAuditLogs': [
          {'timestamp': '01/01', 'action': 'Cũ'}
        ],
        'emergencyGrant': {'active': true},
      });

      final famEngine = SyncEngine(
        state: state,
        remote: remote,
        local: store,
        deviceId: 'A',
      );
      final clanEngine = SyncEngine(
        state: state,
        remote: remote,
        local: store,
        deviceId: 'A',
        space: SyncSpaceConfig.clan(state, clanSide: () => 'patrilineal'),
      );

      await famEngine.start(familyId: 'F1');
      await famEngine.flush();
      await clanEngine.startSpace('C1');
      await clanEngine.flush();
      await _settle();

      // Local không đẩy Két lên families/ hay clans/, cũng không bị ghi đè/xoá bản cũ.
      final famVaultDocs = await remote.fetchAll('families/F1/vaultDocs');
      expect(famVaultDocs.keys, ['legacy_v']);
      expect(await remote.fetchAll('clans/C1/vaultDocs'), isEmpty);
      expect(await remote.fetchAll('clans/C1/vaultAuditLogs'), isEmpty);
      expect(await remote.fetchAll('clans/C1/emergencyGrant'), isEmpty);

      // State trên máy vẫn giữ đúng Két cục bộ, không nhận bản legacy_v hay emergencyGrant lạ từ families/.
      expect(state.vaultDocs.map((d) => d.id), ['v_local_only']);
      expect(state.emergencyGrant.grantedToName, 'Trần Thị Mai');

      // Shadow sau đồng bộ không giữ các khoá Két.
      final cleanedShadow = await store.readJson('sync_shadow_F1');
      expect(cleanedShadow, isNotNull);
      for (final k in ['vaultDocs', 'vaultAuditLogs', 'emergencyGrant']) {
        expect(syncRoutes[k]?.defaultScope, SyncScope.localOnly);
        expect(cleanedShadow!.containsKey(k), isFalse, reason: k);
      }

      await famEngine.stop();
      await clanEngine.stop();
      state.dispose();
    });
  });

  group('CloudVaultSyncService — Đồng bộ Két E2EE theo tài khoản', () {
    test(
        'bật đồng bộ Két nâng cấp v1 -> v2, đẩy keyBundle & metadata mã hoá lên users/{uid}/vault* và .enc lên Storage; KHÔNG lộ plaintext và KHÔNG chạm families/ hay clans/',
        () async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final devA = _VaultTestDevice(
        deviceId: 'dev_A',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      addTearDown(devA.dispose);

      final user = await devA.signInGoogleAs(
        email: 'anh@example.com',
        name: 'Nguyễn Anh',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Nguyễn Anh',
        familyName: 'Nhà Anh',
      );
      devA.state.bindCloudIdentity(
        uid: user.uid,
        personId: 'p_anh',
        level: SpaceAccessLevel.admin,
        familyId: 'F_TEST',
      );
      devA.state.bindCloudClan(
        uid: user.uid,
        clanId: 'C_TEST',
        personId: 'cp_anh',
        level: SpaceAccessLevel.admin,
      );

      // Tạo giấy tờ v1 cục bộ trước khi bật đồng bộ (chưa có DEK).
      final page0Bytes = Uint8List.fromList([..._samplePng, 11, 22, 33]);
      final page1Bytes = Uint8List.fromList([..._samplePng, 44, 55, 66]);
      final enc0 = await devA.crypto.encryptBytesAndStore(
        page0Bytes,
        'v1_cover',
        docId: 'doc_cccd',
      );
      final enc1 = await devA.crypto.encryptBytesAndStore(
        page1Bytes,
        'v1_back',
        docId: 'doc_cccd',
      );
      expect(VaultCryptoService.isV2Iv(enc0.ivBase64), isFalse);

      devA.state.addVaultDocument(VaultDocument(
        id: 'doc_cccd',
        title: 'Căn cước công dân Bí mật',
        type: 'CCCD',
        encryptedSize: '2 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        spaceOwner: 'PERSONAL',
        note: 'Cất trong ngăn kéo tủ trên',
        expiryDate: '15/01/2032',
        ownerName: 'Nguyễn Anh',
        docNumber: '030088009876',
        encryptedFilePath: enc0.encryptedFilePath,
        ivBase64: enc0.ivBase64,
        pagePaths: [enc1.encryptedFilePath],
        pageIvs: [enc1.ivBase64],
      ));

      final recoveryCode = await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauKetAnToan2026',
      );
      expect(VaultCryptoV2.isValidRecoveryCode(recoveryCode), isTrue);
      expect(devA.vaultSync.isSyncEnabled, isTrue);
      expect(devA.crypto.hasActiveDek, isTrue);

      // Giấy tờ cũ phải được nâng cấp lên v2.
      final upgradedDoc =
          devA.state.vaultDocs.firstWhere((d) => d.id == 'doc_cccd');
      expect(VaultCryptoService.isV2Iv(upgradedDoc.ivBase64), isTrue);
      expect(
        upgradedDoc.pageIvs.every(VaultCryptoService.isV2Iv),
        isTrue,
      );

      // Kiểm tra Firestore users/{uid}/vaultMeta/keyBundle: KHÔNG chứa DEK trần hay mật khẩu/mã dự phòng.
      final metaDoc = await devA.remote.getDoc(
        CloudVaultSyncService.vaultMetaCollection(user.uid),
        CloudVaultSyncService.keyBundleDocId,
      );
      expect(metaDoc, isNotNull);
      final metaSerialized = jsonEncode(metaDoc);
      expect(metaSerialized, isNot(contains('MatKhauKetAnToan2026')));
      expect(
        metaSerialized,
        isNot(contains(VaultCryptoV2.normalizeRecoveryCode(recoveryCode))),
      );
      expect(metaDoc!.containsKey('dek'), isFalse);
      expect(metaDoc['version'], 2);

      // Kiểm tra Firestore users/{uid}/vaultDocs/doc_cccd: KHÔNG chứa chữ thường nhạy cảm.
      final remoteDocs = await devA.remote.fetchAll(
        CloudVaultSyncService.vaultDocsCollection(user.uid),
      );
      expect(remoteDocs.keys, ['doc_cccd']);
      final remoteDoc = remoteDocs['doc_cccd']!;
      expect(remoteDoc['version'], 2);
      expect(remoteDoc['deleted'], isFalse);
      expect(remoteDoc['envelopeIvBase64'], isA<String>());
      expect(remoteDoc['envelopeCipherBase64'], isA<String>());
      expect(remoteDoc['envelopeTagBase64'], isA<String>());
      final rawServerJson = jsonEncode(remoteDoc);
      expect(rawServerJson, isNot(contains('030088009876')));
      expect(rawServerJson, isNot(contains('Căn cước công dân Bí mật')));
      expect(rawServerJson, isNot(contains('Nguyễn Anh')));
      expect(rawServerJson, isNot(contains('ngăn kéo tủ trên')));
      expect(rawServerJson, isNot(contains('15/01/2032')));

      // Kiểm tra Cloud Storage: tệp .enc nằm đúng dưới users/{uid}/vault/doc_cccd/*.enc với application/octet-stream.
      final vaultStoragePaths = storageBackend.paths
          .where((p) => p.startsWith('users/${user.uid}/vault/doc_cccd/'))
          .toList();
      expect(vaultStoragePaths.length, 2);
      for (final path in vaultStoragePaths) {
        expect(path, endsWith('.enc'));
        expect(
          storageBackend.contentTypeOf(path),
          'application/octet-stream',
        );
        final storedBytes = await storageBackend.getBytes(path);
        expect(storedBytes, isNotNull);
        // Byte tải lên giữ nguyên mã hoá AES-256-GCM, không chứa plaintext.
        expect(storedBytes, isNot(equals(page0Bytes)));
        expect(storedBytes, isNot(equals(page1Bytes)));
      }

      // Tuyệt đối không chạm families/ hay clans/.
      expect(await devA.remote.fetchAll('families/F_TEST/vaultDocs'), isEmpty);
      expect(await devA.remote.fetchAll('clans/C_TEST/vaultDocs'), isEmpty);
    });

    test(
        'enableSync TỪ CHỐI ghi đè khi users/{uid}/vaultMeta/keyBundle đã tồn tại trên máy chủ',
        () async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final devA = _VaultTestDevice(
        deviceId: 'dev_A',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      addTearDown(devA.dispose);

      final user = await devA.signInGoogleAs(
        email: 'owner@example.com',
        name: 'Chủ Két',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Chủ Két',
        familyName: 'Nhà A',
      );
      await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauChinhChu123',
      );
      final originalMeta = await devA.remote.getDoc(
        CloudVaultSyncService.vaultMetaCollection(user.uid),
        CloudVaultSyncService.keyBundleDocId,
      );

      // Máy thứ hai cố gọi enableSync -> phải bị từ chối, keyBundle trên server giữ nguyên.
      final devB = _VaultTestDevice(
        deviceId: 'dev_B',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devB.init();
      addTearDown(devB.dispose);
      await devB.signInGoogleAs(email: 'owner@example.com', name: 'Chủ Két');
      devB.state.completeOnboardingCreateNew(
        fullName: 'Chủ Két',
        familyName: 'Nhà B',
      );

      expect(await devB.vaultSync.hasRemoteVault(user.uid), isTrue);
      await expectLater(
        () => devB.vaultSync.enableSync(
          uid: user.uid,
          vaultPassphrase: 'MatKhauMoiDeLen',
        ),
        throwsA(isA<VaultCryptoException>()),
      );

      final metaAfter = await devB.remote.getDoc(
        CloudVaultSyncService.vaultMetaCollection(user.uid),
        CloudVaultSyncService.keyBundleDocId,
      );
      expect(
        metaAfter?['wrappedByPassphrase'],
        equals(originalMeta?['wrappedByPassphrase']),
      );
      expect(await devB.keyStorage.readDek(), isNull);
    });

    test(
        'máy B mở Két bằng Mật khẩu Két và máy C khôi phục bằng Mã dự phòng 24 ký tự lấy đủ giấy tờ cùng các trang ảnh đã giải mã',
        () async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final devA = _VaultTestDevice(
        deviceId: 'dev_A',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      addTearDown(devA.dispose);

      final user = await devA.signInGoogleAs(
        email: 'multi@example.com',
        name: 'Người Dùng',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Người Dùng',
        familyName: 'Nhà Chung',
      );

      final recoveryCode = await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauKetMay1!',
      );

      final imgCover = Uint8List.fromList([..._samplePng, 1, 2, 3, 4]);
      final imgPage2 = Uint8List.fromList([..._samplePng, 5, 6, 7, 8]);
      final storedCover = await devA.crypto.encryptBytesAndStore(
        imgCover,
        'sodo_cover',
        docId: 'v_sodo',
      );
      final storedPage2 = await devA.crypto.encryptBytesAndStore(
        imgPage2,
        'sodo_p2',
        docId: 'v_sodo',
      );
      devA.state.addVaultDocument(VaultDocument(
        id: 'v_sodo',
        title: 'Sổ Đỏ Căn hộ B12',
        type: 'Sổ Đỏ',
        encryptedSize: '2 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        spaceOwner: 'FAMILY',
        note: 'Bản gốc ở két sắt phòng ngủ',
        expiryDate: '20/10/2030',
        ownerName: 'Nguyễn Minh',
        docNumber: 'SD99887766',
        encryptedFilePath: storedCover.encryptedFilePath,
        ivBase64: storedCover.ivBase64,
        pagePaths: [storedPage2.encryptedFilePath],
        pageIvs: [storedPage2.ivBase64],
      ));
      await _settle();

      // Máy B: mở Két bằng Mật khẩu Két.
      final devB = _VaultTestDevice(
        deviceId: 'dev_B',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devB.init();
      addTearDown(devB.dispose);
      await devB.signInGoogleAs(email: 'multi@example.com', name: 'Người Dùng');
      devB.state.completeOnboardingCreateNew(
        fullName: 'Người Dùng',
        familyName: 'Nhà Chung',
      );

      final unlockedB = await devB.vaultSync.unlockOnSecondDevice(
        uid: user.uid,
        vaultPassphrase: 'MatKhauKetMay1!',
      );
      expect(unlockedB, isTrue);
      expect(await devB.keyStorage.readDek(), isNotNull);
      expect(devB.state.vaultDocs.length, 1);
      final docB = devB.state.vaultDocs.first;
      expect(docB.title, 'Sổ Đỏ Căn hộ B12');
      expect(docB.docNumber, 'SD99887766');
      expect(docB.ownerName, 'Nguyễn Minh');
      expect(docB.note, 'Bản gốc ở két sắt phòng ngủ');
      expect(docB.expiryDate, '20/10/2030');
      expect(docB.pageCount, 2);

      final decCoverB = await devB.crypto.decryptStoredFile(
        docB.encryptedFilePath!,
        docB.ivBase64!,
        docId: docB.id,
      );
      final decPage2B = await devB.crypto.decryptStoredFile(
        docB.pagePaths.first,
        docB.pageIvs.first,
        docId: docB.id,
      );
      expect(decCoverB, equals(imgCover));
      expect(decPage2B, equals(imgPage2));

      // Máy C: quên mật khẩu Két -> mở bằng Mã dự phòng 24 ký tự (dạng thường bỏ gạch ngang hoặc từ QR).
      final devC = _VaultTestDevice(
        deviceId: 'dev_C',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devC.init();
      addTearDown(devC.dispose);
      await devC.signInGoogleAs(email: 'multi@example.com', name: 'Người Dùng');
      devC.state.completeOnboardingCreateNew(
        fullName: 'Người Dùng',
        familyName: 'Nhà Chung',
      );

      final lowerNoDash =
          VaultCryptoV2.normalizeRecoveryCode(recoveryCode).toLowerCase();
      final unlockedC = await devC.vaultSync.unlockOnSecondDevice(
        uid: user.uid,
        recoveryCode: lowerNoDash,
      );
      expect(unlockedC, isTrue);
      expect(devC.state.vaultDocs.length, 1);
      final docC = devC.state.vaultDocs.first;
      expect(
        await devC.crypto.decryptStoredFile(
          docC.encryptedFilePath!,
          docC.ivBase64!,
          docId: docC.id,
        ),
        equals(imgCover),
      );
    });

    test('nhập sai mật khẩu Két hoặc sai Mã dự phòng trên máy B báo lỗi rõ ràng, không mở được Két',
        () async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final devA = _VaultTestDevice(
        deviceId: 'dev_A',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      addTearDown(devA.dispose);
      final user = await devA.signInGoogleAs(
        email: 'err@example.com',
        name: 'Người A',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Người A',
        familyName: 'Nhà A',
      );
      await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauDung123!',
      );

      final devB = _VaultTestDevice(
        deviceId: 'dev_B',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devB.init();
      addTearDown(devB.dispose);
      await devB.signInGoogleAs(email: 'err@example.com', name: 'Người A');
      devB.state.completeOnboardingCreateNew(
        fullName: 'Người A',
        familyName: 'Nhà B',
      );

      await expectLater(
        () => devB.vaultSync.unlockOnSecondDevice(
          uid: user.uid,
          vaultPassphrase: 'SaiMatKhauRoi',
        ),
        throwsA(
          isA<VaultCryptoException>().having(
            (e) => e.message,
            'message',
            contains('Mật khẩu Két chưa đúng'),
          ),
        ),
      );
      expect(devB.crypto.hasActiveDek, isFalse);
      expect(await devB.keyStorage.readDek(), isNull);

      await expectLater(
        () => devB.vaultSync.unlockOnSecondDevice(
          uid: user.uid,
          recoveryCode: 'AAAA-BBBB-CCCC-DDDD-EEEE-FFFF',
        ),
        throwsA(
          isA<VaultCryptoException>().having(
            (e) => e.message,
            'message',
            contains('Mã dự phòng'),
          ),
        ),
      );
      expect(devB.crypto.hasActiveDek, isFalse);
    });

    test(
        'đổi mật khẩu Két & đặt lại bằng Mã dự phòng giữ nguyên DEK và dữ liệu cũ, mật khẩu cũ không còn mở được',
        () async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final devA = _VaultTestDevice(
        deviceId: 'dev_A',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      addTearDown(devA.dispose);
      final user = await devA.signInGoogleAs(
        email: 'rotate@example.com',
        name: 'Đổi Pass',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Đổi Pass',
        familyName: 'Nhà R',
      );
      final recoveryCode = await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'PassCu12345',
      );
      final img = Uint8List.fromList([..._samplePng, 99, 88]);
      final enc = await devA.crypto.encryptBytesAndStore(img, 'f1', docId: 'd1');
      devA.state.addVaultDocument(VaultDocument(
        id: 'd1',
        title: 'Hộ chiếu',
        type: 'Hộ chiếu',
        encryptedSize: '1 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        docNumber: 'C1234567',
        encryptedFilePath: enc.encryptedFilePath,
        ivBase64: enc.ivBase64,
      ));
      await _settle();

      final serverDocBefore = await devA.remote.getDoc(
        CloudVaultSyncService.vaultDocsCollection(user.uid),
        'd1',
      );

      // Đổi mật khẩu bằng mật khẩu cũ.
      await devA.vaultSync.changePassphrase(
        uid: user.uid,
        currentPassphraseOrRecovery: 'PassCu12345',
        newPassphrase: 'PassMoi2026!',
      );
      // Không mã hoá lại giấy tờ trên Firestore.
      final serverDocAfter = await devA.remote.getDoc(
        CloudVaultSyncService.vaultDocsCollection(user.uid),
        'd1',
      );
      expect(
        serverDocAfter?['envelopeCipherBase64'],
        serverDocBefore?['envelopeCipherBase64'],
      );

      // Máy B thử mật khẩu cũ -> lỗi; mật khẩu mới -> thành công!
      final devB = _VaultTestDevice(
        deviceId: 'dev_B',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devB.init();
      addTearDown(devB.dispose);
      await devB.signInGoogleAs(email: 'rotate@example.com', name: 'Đổi Pass');
      devB.state.completeOnboardingCreateNew(
        fullName: 'Đổi Pass',
        familyName: 'Nhà B',
      );

      await expectLater(
        () => devB.vaultSync.unlockOnSecondDevice(
          uid: user.uid,
          vaultPassphrase: 'PassCu12345',
        ),
        throwsA(isA<VaultCryptoException>()),
      );
      expect(
        await devB.vaultSync.unlockOnSecondDevice(
          uid: user.uid,
          vaultPassphrase: 'PassMoi2026!',
        ),
        isTrue,
      );
      expect(devB.state.vaultDocs.first.docNumber, 'C1234567');

      // Đặt lại mật khẩu mới lần 2 bằng Mã dự phòng 24 ký tự.
      await devB.vaultSync.resetPassphraseWithRecoveryCode(
        uid: user.uid,
        recoveryCode: recoveryCode,
        newPassphrase: 'PassKhoiPhuc99!',
      );

      final devC = _VaultTestDevice(
        deviceId: 'dev_C',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devC.init();
      addTearDown(devC.dispose);
      await devC.signInGoogleAs(email: 'rotate@example.com', name: 'Đổi Pass');
      devC.state.completeOnboardingCreateNew(
        fullName: 'Đổi Pass',
        familyName: 'Nhà C',
      );
      expect(
        await devC.vaultSync.unlockOnSecondDevice(
          uid: user.uid,
          vaultPassphrase: 'PassKhoiPhuc99!',
        ),
        isTrue,
      );
      final docC = devC.state.vaultDocs.first;
      expect(
        await devC.crypto.decryptStoredFile(
          docC.encryptedFilePath!,
          docC.ivBase64!,
          docId: docC.id,
        ),
        equals(img),
      );
    });

    test(
        'cập nhật ảnh dọn tệp cũ và deleteDocument xoá tệp Storage + đặt tombstone deleted: true khiến máy B dọn sạch bản ghi và tệp cục bộ',
        () async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final devA = _VaultTestDevice(
        deviceId: 'dev_A',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      addTearDown(devA.dispose);
      final user = await devA.signInGoogleAs(
        email: 'del@example.com',
        name: 'A',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'A',
        familyName: 'Nhà A',
      );
      await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauXoa123!',
      );

      final imgOld = Uint8List.fromList([..._samplePng, 1]);
      final encOld =
          await devA.crypto.encryptBytesAndStore(imgOld, 'old_img', docId: 'd_del');
      final docV1 = VaultDocument(
        id: 'd_del',
        title: 'Bằng lái',
        type: 'Bằng lái',
        encryptedSize: '1 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        encryptedFilePath: encOld.encryptedFilePath,
        ivBase64: encOld.ivBase64,
      );
      devA.state.addVaultDocument(docV1);
      await _settle();

      final pathsAfterAdd = storageBackend.paths
          .where((p) => p.startsWith('users/${user.uid}/vault/d_del/'))
          .toList();
      expect(pathsAfterAdd.length, 1);
      final oldStoragePath = pathsAfterAdd.first;

      // Thay bằng ảnh mới -> tệp Storage cũ phải bị dọn.
      final imgNew = Uint8List.fromList([..._samplePng, 2, 3]);
      final encNew =
          await devA.crypto.encryptBytesAndStore(imgNew, 'new_img', docId: 'd_del');
      devA.state.updateVaultDocument(docV1.copyWith(
        title: 'Bằng lái B2',
        encryptedFilePath: encNew.encryptedFilePath,
        ivBase64: encNew.ivBase64,
      ));
      await _settle();

      expect(storageBackend.contains(oldStoragePath), isFalse);
      final pathsAfterUpdate = storageBackend.paths
          .where((p) => p.startsWith('users/${user.uid}/vault/d_del/'))
          .toList();
      expect(pathsAfterUpdate.length, 1);

      // Máy B tải về bản hiện tại.
      final devB = _VaultTestDevice(
        deviceId: 'dev_B',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devB.init();
      addTearDown(devB.dispose);
      await devB.signInGoogleAs(email: 'del@example.com', name: 'A');
      devB.state.completeOnboardingCreateNew(
        fullName: 'A',
        familyName: 'Nhà B',
      );
      await devB.vaultSync.unlockOnSecondDevice(
        uid: user.uid,
        vaultPassphrase: 'MatKhauXoa123!',
      );
      expect(devB.state.vaultDocs.map((d) => d.id), ['d_del']);
      expect(devB.fileStore.entryCount, 1);

      // Máy A thay tiếp ảnh bìa mới với CÙNG fileId cục bộ (giống màn chỉnh sửa) ->
      // Storage đẩy tệp mới, dọn tệp cũ, máy B tải đúng ảnh mới, giải mã khớp và dọn tệp cục bộ cũ.
      final imgThird = Uint8List.fromList([..._samplePng, 9, 8, 7]);
      final encThird = await devA.crypto.encryptBytesAndStore(
        imgThird,
        'new_img',
        docId: 'd_del',
      );
      expect(encThird.encryptedFilePath, encNew.encryptedFilePath);
      devA.state.updateVaultDocument(docV1.copyWith(
        title: 'Bằng lái B2 mới',
        encryptedFilePath: encThird.encryptedFilePath,
        ivBase64: encThird.ivBase64,
      ));
      await _settle();

      await devB.vaultSync.pullAll(uid: user.uid);
      final docBUpdated = devB.state.vaultDocs.first;
      expect(docBUpdated.title, 'Bằng lái B2 mới');
      expect(devB.fileStore.entryCount, 1);
      expect(
        await devB.crypto.decryptStoredFile(
          docBUpdated.encryptedFilePath!,
          docBUpdated.ivBase64!,
          docId: docBUpdated.id,
        ),
        equals(imgThird),
      );

      // Máy A xoá giấy tờ -> Storage hết sạch, Firestore mang deleted: true, máy B nhận qua watch/pullAll và dọn sạch.
      await devA.state.removeVaultDocument('d_del');
      await _settle();

      expect(
        storageBackend.paths
            .where((p) => p.startsWith('users/${user.uid}/vault/d_del/')),
        isEmpty,
      );
      final tombstone = await devA.remote.getDoc(
        CloudVaultSyncService.vaultDocsCollection(user.uid),
        'd_del',
      );
      expect(tombstone?['deleted'], isTrue);
      expect(tombstone?.containsKey('envelopeCipherBase64'), isFalse);

      // Máy B đã đồng bộ xoá (qua watch hoặc pullAll).
      await devB.vaultSync.pullAll(uid: user.uid);
      expect(devB.state.vaultDocs, isEmpty);
      expect(devB.fileStore.entryCount, 0);
    });

    test(
        'mất mạng khi thêm/xoá giấy tờ Két xếp hàng cục bộ và đẩy bù khi có mạng',
        () async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final devA = _VaultTestDevice(
        deviceId: 'dev_A',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      addTearDown(devA.dispose);
      final user = await devA.signInGoogleAs(
        email: 'offline@example.com',
        name: 'Offline',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Offline',
        familyName: 'Nhà O',
      );
      await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauOffline123',
      );

      // Mất mạng khi thêm d_off.
      devA.remote.offline = true;
      storageBackend.offline = true;
      final enc = await devA.crypto.encryptBytesAndStore(
        Uint8List.fromList([..._samplePng, 7]),
        'off_img',
        docId: 'd_off',
      );
      devA.state.addVaultDocument(VaultDocument(
        id: 'd_off',
        title: 'Giấy tờ lúc mất mạng',
        type: 'CCCD',
        encryptedSize: '1 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        encryptedFilePath: enc.encryptedFilePath,
        ivBase64: enc.ivBase64,
      ));
      await _settle();
      expect(
        await MemoryRemoteStore.client(backend, 'CHK').fetchAll(
          CloudVaultSyncService.vaultDocsCollection(user.uid),
        ),
        isEmpty,
      );

      // Có mạng trở lại -> pullAll / flushPending đẩy bù thành công.
      devA.remote.offline = false;
      storageBackend.offline = false;
      await devA.vaultSync.pullAll(uid: user.uid);

      final serverDocs = await devA.remote.fetchAll(
        CloudVaultSyncService.vaultDocsCollection(user.uid),
      );
      expect(serverDocs.keys, ['d_off']);
      expect(
        storageBackend.paths
            .where((p) => p.startsWith('users/${user.uid}/vault/d_off/')),
        hasLength(1),
      );
    });

    test(
        'đăng xuất xoá sạch Két và DEK khỏi VaultKeyStorage nhưng dữ liệu server còn nguyên; isExploreMode bị chặn đồng bộ Két',
        () async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final devA = _VaultTestDevice(
        deviceId: 'dev_A',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      addTearDown(devA.dispose);
      final user = await devA.signInGoogleAs(
        email: 'signout@example.com',
        name: 'Người A',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Người A',
        familyName: 'Nhà A',
      );
      await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauSignOut123',
      );
      final enc = await devA.crypto.encryptBytesAndStore(
        Uint8List.fromList([..._samplePng, 10]),
        'so_img',
        docId: 'd_keep',
      );
      devA.state.addVaultDocument(VaultDocument(
        id: 'd_keep',
        title: 'Giấy tờ giữ trên server',
        type: 'Sổ Đỏ',
        encryptedSize: '1 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        encryptedFilePath: enc.encryptedFilePath,
        ivBase64: enc.ivBase64,
      ));
      await _settle();

      final opsBeforeSignOut = backend.opsApplied;
      final serverFilesBefore = storageBackend.paths.toSet();

      // Đăng xuất qua CloudServices.signOutAndClear()
      await devA.cloud.signOutAndClear();
      await devA.auth.signOut();
      await _settle();

      // Trên máy sạch hoàn toàn.
      expect(devA.crypto.hasActiveDek, isFalse);
      expect(await devA.keyStorage.readDek(), isNull);
      expect(devA.fileStore.entryCount, 0);
      expect(devA.state.vaultDocs, isEmpty);
      expect(devA.vaultSync.isSyncEnabled, isFalse);
      expect(devA.vaultSync.status.value, VaultSyncStatus.off);

      // Server không bị xoá gì!
      expect(backend.opsApplied, opsBeforeSignOut);
      expect(storageBackend.paths.toSet(), equals(serverFilesBefore));
      final checkRemote = MemoryRemoteStore.client(backend, 'CHK');
      expect(
        await checkRemote.getDoc(
          CloudVaultSyncService.vaultMetaCollection(user.uid),
          CloudVaultSyncService.keyBundleDocId,
        ),
        isNotNull,
      );
      expect(
        await checkRemote
            .fetchAll(CloudVaultSyncService.vaultDocsCollection(user.uid)),
        contains('d_keep'),
      );

      // Chế độ Dùng thử bị chặn tuyệt đối.
      final devDemo = _VaultTestDevice(
        deviceId: 'dev_Demo',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devDemo.init();
      addTearDown(devDemo.dispose);
      await devDemo.state.enterExploreMode();
      await expectLater(
        () => devDemo.vaultSync.enableSync(
          uid: 'demo_uid',
          vaultPassphrase: 'MatKhauDemo123',
        ),
        throwsStateError,
      );
      await expectLater(
        () => devDemo.vaultSync.unlockOnSecondDevice(
          uid: user.uid,
          vaultPassphrase: 'MatKhauSignOut123',
        ),
        throwsStateError,
      );
      expect(backend.opsApplied, opsBeforeSignOut);
    });
  });

  group('Giao diện đồng bộ Két & Mã QR dự phòng', () {
    test('parseVaultRecoveryCode và vaultRecoveryQrPayload nhận diện đúng', () {
      const code = 'ABCD-EFGH-JKLM-NPQR-STUV-WXYZ';
      final payload = vaultRecoveryQrPayload(code);
      expect(payload, contains('ABCD-EFGH-JKLM-NPQR-STUV-WXYZ'));
      expect(parseVaultRecoveryCode(payload), code);
      expect(parseVaultRecoveryCode('ABCD-EFGH-IJKL-MNOP-0123-4567'), isNull);
      expect(parseVaultRecoveryCode('abcd efgh jklm npqr stuv wxyz'), code);
      expect(parseVaultRecoveryCode('khong-hop-le'), isNull);
    });

    testWidgets(
        'Máy 1: thiết lập Mật khẩu Két (>= 8 ký tự), hiện cảnh báo đỏ và Mã dự phòng 24 ký tự kèm QR code',
        (tester) async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final devA = _VaultTestDevice(
        deviceId: 'dev_UI_A',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      try {
        final user = await devA.signInGoogleAs(
          email: 'ui1@example.com',
          name: 'Người Một',
        );
        devA.state.completeOnboardingCreateNew(
          fullName: 'Người Một',
          familyName: 'Nhà Một',
        );
        devA.state.syncFromFirebaseUser(user);
        devA.state.updateAppPin('2468');
        devA.state.setSpace(AppSpace.personal);
        devA.state.markSecurityUnlocked();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: CloudScope(
              services: devA.cloud,
              child: FamilyHubScope(
                state: devA.state,
                child: const Scaffold(body: VaultScreen()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Bật đồng bộ Két'), findsOneWidget);
        await tester.tap(find.text('Bật đồng bộ Két'));
        await tester.pumpAndSettle();

        expect(find.text('Thiết lập Mật khẩu Két'), findsOneWidget);
        expect(
          find.textContaining('Quên mật khẩu Két và làm mất Mã dự phòng'),
          findsOneWidget,
        );

        // Nhập mật khẩu quá ngắn -> báo lỗi rõ.
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), '12345');
        await tester.enterText(fields.at(1), '12345');
        await tester.tap(find.text('Tạo khoá và bật đồng bộ'));
        await tester.pumpAndSettle();
        expect(find.text('Mật khẩu Két cần tối thiểu 8 ký tự.'), findsOneWidget);

        // Nhập đúng mật khẩu >= 8 ký tự và khớp nhau -> hiện Mã dự phòng 24 ký tự + QrImageView.
        await tester.enterText(fields.at(0), 'MatKhauKetMoi2026!');
        await tester.enterText(fields.at(1), 'MatKhauKetMoi2026!');
        await tester.tap(find.text('Tạo khoá và bật đồng bộ'));
        await tester.pumpAndSettle();

        expect(find.text('Mã dự phòng 24 ký tự'), findsOneWidget);
        expect(find.byType(QrImageView), findsOneWidget);
        expect(find.text('Sao chép mã'), findsOneWidget);

        // Phải xác nhận đã lưu mới hoàn tất.
        await tester.ensureVisible(
          find.text('Tôi đã lưu Mã dự phòng ở nơi an toàn'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tôi đã lưu Mã dự phòng ở nơi an toàn'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Hoàn tất'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hoàn tất'));
        await tester.pumpAndSettle();

        expect(devA.vaultSync.isSyncEnabled, isTrue);
        expect(find.text('Đang đồng bộ Két mã hoá đầu cuối'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      } finally {
        await _awaitInWidgetTest(tester, devA.dispose());
      }
    });

    testWidgets(
        'Máy 2: mở Két bằng Mật khẩu Két / Mã dự phòng, sai báo lỗi rõ; đổi mật khẩu và Chế độ Người cao tuổi không vỡ chữ',
        (tester) async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final devA = _VaultTestDevice(
        deviceId: 'dev_UI_1',
        backend: backend,
        storageBackend: storageBackend,
      );
      final devB = _VaultTestDevice(
        deviceId: 'dev_UI_2',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      await devB.init();
      try {
        final user = await devA.signInGoogleAs(
          email: 'ui2@example.com',
          name: 'Người Hai',
        );
        devA.state.completeOnboardingCreateNew(
          fullName: 'Người Hai',
          familyName: 'Nhà Hai',
        );
        await devA.vaultSync.enableSync(
          uid: user.uid,
          vaultPassphrase: 'MatKhauMay2Test!',
        );
        devA.state.addVaultDocument(const VaultDocument(
          id: 'v_sync_ui',
          title: 'Giấy tờ trên mây',
          type: 'CCCD',
          encryptedSize: 'Chưa có ảnh · đã khoá',
          updatedAt: '06/12/2026',
          spaceOwner: 'PERSONAL',
          docNumber: '001122334455',
        ));
        await tester.runAsync(() => _settle());

        await devB.signInGoogleAs(email: 'ui2@example.com', name: 'Người Hai');
        devB.state.completeOnboardingCreateNew(
          fullName: 'Người Hai',
          familyName: 'Nhà Hai',
        );
        devB.state.syncFromFirebaseUser(user);
        devB.state.updateAppPin('2468');
        devB.state.setSpace(AppSpace.personal);
        devB.state.markSecurityUnlocked();

        await devB.vaultSync.refreshAndSyncOnLaunch(uid: user.uid);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.seniorTheme,
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.12)),
              child: CloudScope(
                services: devB.cloud,
                child: FamilyHubScope(
                  state: devB.state,
                  child: const Scaffold(body: VaultScreen()),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Hiện thẻ mời mở khoá Két đồng bộ trên máy mới.
        expect(find.text('Mở khoá Két đồng bộ'), findsOneWidget);
        await tester.tap(find.text('Mở khoá Két đồng bộ'));
        await tester.pumpAndSettle();

        // Có cả 2 lựa chọn: Mật khẩu Két và Dùng Mã dự phòng 24 ký tự.
        expect(find.text('Mật khẩu Két'), findsOneWidget);
        expect(find.text('Dùng Mã dự phòng 24 ký tự'), findsOneWidget);

        // Thử nhập sai mật khẩu -> báo lỗi rõ ràng.
        await tester.enterText(find.byType(TextField).first, 'MatKhauSai999');
        await tester.tap(find.text('Mở khoá và tải Két'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Mật khẩu Két chưa đúng'), findsOneWidget);

        // Nhập đúng mật khẩu -> mở khoá & tải giấy tờ thành công.
        await tester.enterText(
          find.byType(TextField).first,
          'MatKhauMay2Test!',
        );
        await tester.tap(find.text('Mở khoá và tải Két'));
        await tester.pumpAndSettle();

        expect(devB.vaultSync.isSyncEnabled, isTrue);
        expect(find.text('Giấy tờ trên mây'), findsOneWidget);

        // Bật Chế độ Người cao tuổi vẫn render sạch, mở menu ⋮ để đổi mật khẩu Két.
        devB.state.toggleSeniorMode(true);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byIcon(Icons.more_vert_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Đổi mật khẩu Két'), findsOneWidget);
        await tester.tap(find.text('Đổi mật khẩu Két'));
        await tester.pumpAndSettle();

        final passFields = find.byType(TextField);
        await tester.enterText(passFields.at(0), 'MatKhauMay2Test!');
        await tester.enterText(passFields.at(1), 'MatKhauMoi2027!');
        await tester.enterText(passFields.at(2), 'MatKhauMoi2027!');
        await tester.ensureVisible(find.text('Cập nhật mật khẩu Két'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cập nhật mật khẩu Két'));
        await tester.pumpAndSettle();

        expect(find.text('Đã đổi mật khẩu Két.'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      } finally {
        await _awaitInWidgetTest(tester, devB.dispose());
        await _awaitInWidgetTest(tester, devA.dispose());
      }
    });

    testWidgets(
        'Máy 3: mở Két bằng tab Dùng Mã dự phòng 24 ký tự và đặt lại mật khẩu Két qua UI',
        (tester) async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final devA = _VaultTestDevice(
        deviceId: 'dev_UI_R1',
        backend: backend,
        storageBackend: storageBackend,
      );
      final devC = _VaultTestDevice(
        deviceId: 'dev_UI_R3',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      await devC.init();
      try {
        final user = await devA.signInGoogleAs(
          email: 'ui3@example.com',
          name: 'Người Ba',
        );
        devA.state.completeOnboardingCreateNew(
          fullName: 'Người Ba',
          familyName: 'Nhà Ba',
        );
        final recoveryCode = await devA.vaultSync.enableSync(
          uid: user.uid,
          vaultPassphrase: 'MatKhauGoc2026!',
        );
        devA.state.addVaultDocument(const VaultDocument(
          id: 'v_rec_ui',
          title: 'Giấy tờ khôi phục',
          type: 'Sổ Đỏ',
          encryptedSize: 'Chưa có ảnh · đã khoá',
          updatedAt: '06/12/2026',
          spaceOwner: 'PERSONAL',
        ));
        await tester.runAsync(() => _settle());

        await devC.signInGoogleAs(email: 'ui3@example.com', name: 'Người Ba');
        devC.state.completeOnboardingCreateNew(
          fullName: 'Người Ba',
          familyName: 'Nhà Ba',
        );
        devC.state.syncFromFirebaseUser(user);
        devC.state.updateAppPin('2468');
        devC.state.setSpace(AppSpace.personal);
        devC.state.markSecurityUnlocked();

        await devC.vaultSync.refreshAndSyncOnLaunch(uid: user.uid);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: CloudScope(
              services: devC.cloud,
              child: FamilyHubScope(
                state: devC.state,
                child: const Scaffold(body: VaultScreen()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Mở khoá Két đồng bộ'));
        await tester.pumpAndSettle();

        // Chuyển sang tab Dùng Mã dự phòng 24 ký tự
        await tester.tap(find.text('Dùng Mã dự phòng 24 ký tự'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextField).first,
          vaultRecoveryQrPayload(recoveryCode),
        );
        await tester.ensureVisible(find.text('Mở khoá và tải Két'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mở khoá và tải Két'));
        await tester.pumpAndSettle();

        expect(devC.vaultSync.isSyncEnabled, isTrue);
        expect(find.text('Giấy tờ khôi phục'), findsOneWidget);

        // Đặt lại mật khẩu mới bằng Mã dự phòng qua menu ⋮
        await tester.tap(find.byIcon(Icons.more_vert_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Đặt lại mật khẩu bằng Mã dự phòng'));
        await tester.pumpAndSettle();

        final resetFields = find.byType(TextField);
        await tester.enterText(resetFields.at(0), recoveryCode);
        await tester.enterText(resetFields.at(1), 'MatKhauKhoiPhuc2027!');
        await tester.enterText(resetFields.at(2), 'MatKhauKhoiPhuc2027!');
        await tester.ensureVisible(find.text('Đặt lại mật khẩu Két'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Đặt lại mật khẩu Két'));
        await tester.pumpAndSettle();

        expect(find.text('Đã đặt lại mật khẩu Két.'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      } finally {
        await _awaitInWidgetTest(tester, devC.dispose());
        await _awaitInWidgetTest(tester, devA.dispose());
      }
    });
  });
}
