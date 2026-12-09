import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/cloud_vault_sync_service.dart';
import 'package:family_hub/core/media/memory_storage_backend.dart';
import 'package:family_hub/core/media/storage_backend.dart';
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

class _TrackingVaultRemote implements RemoteStore {
  _TrackingVaultRemote(this.inner);

  final MemoryRemoteStore inner;
  final List<({String path, bool serverOnly})> fetchAllCalls = [];
  Future<void> Function(List<RemoteOp> ops)? beforeApply;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    if (beforeApply != null) {
      await beforeApply!(ops);
    }
    await inner.apply(ops, deviceId: deviceId);
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      inner.watch(collectionPath, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) {
    fetchAllCalls.add((path: collectionPath, serverOnly: serverOnly));
    return inner.fetchAll(
      collectionPath,
      serverOnly: serverOnly,
      filter: filter,
    );
  }

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      inner.getDoc(collectionPath, id);
}

class _StrictTrackingVaultRemote implements RemoteStore, StrictOnlineRemoteStore {
  _StrictTrackingVaultRemote(this.inner);

  final MemoryRemoteStore inner;
  final List<List<RemoteOp>> applyCalls = [];
  final List<({String collectionPath, String docId})> strictCreateCalls = [];
  Future<void> Function(String collectionPath, String docId)? beforeStrictCreate;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    applyCalls.add(ops);
    await inner.apply(ops, deviceId: deviceId);
  }

  @override
  Future<void> applySingleCreateStrictOnline({
    required String collectionPath,
    required String docId,
    required Map<String, dynamic> data,
    required String deviceId,
  }) async {
    strictCreateCalls.add((collectionPath: collectionPath, docId: docId));
    if (beforeStrictCreate != null) {
      await beforeStrictCreate!(collectionPath, docId);
    }
    await inner.applySingleCreateStrictOnline(
      collectionPath: collectionPath,
      docId: docId,
      data: data,
      deviceId: deviceId,
    );
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      inner.watch(collectionPath, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      inner.fetchAll(
        collectionPath,
        serverOnly: serverOnly,
        filter: filter,
      );

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      inner.getDoc(collectionPath, id);
}

class _FailOnNthWriteVaultFileStore extends MemoryVaultFileStore {
  int? failOnWriteNumber;
  int _writeCount = 0;

  @override
  Future<String> writeEncryptedBytes(String fileId, Uint8List bytes) async {
    _writeCount++;
    if (failOnWriteNumber != null && _writeCount == failOnWriteNumber) {
      throw StateError('Lỗi ghi tệp giả lập ở lần ghi thứ $_writeCount');
    }
    return super.writeEncryptedBytes(fileId, bytes);
  }
}

class _DelayedKeyValueStore extends MemoryKeyValueStore {
  Completer<void>? pauseNextRead;
  String? pauseKeyPrefix;

  @override
  Future<Map<String, dynamic>?> readJson(String key) async {
    final res = await super.readJson(key);
    final gate = pauseNextRead;
    if (gate != null &&
        (pauseKeyPrefix == null || key.startsWith(pauseKeyPrefix!))) {
      pauseNextRead = null;
      await gate.future;
    }
    return res;
  }
}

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
        'enableSync TỪ CHỐI ghi đè khi users/{uid}/vaultMeta/keyBundle đã tồn tại trên mạng',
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

        expect(find.text('Lưu Két lên tài khoản'), findsOneWidget);
        await tester.tap(find.text('Lưu Két lên tài khoản'));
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
        await tester.tap(find.text('Tạo khoá và lưu lên tài khoản'));
        await tester.pumpAndSettle();
        expect(find.text('Mật khẩu Két cần tối thiểu 8 ký tự.'), findsOneWidget);

        // Nhập đúng mật khẩu >= 8 ký tự và khớp nhau -> hiện Mã dự phòng 24 ký tự + QrImageView.
        await tester.enterText(fields.at(0), 'MatKhauKetMoi2026!');
        await tester.enterText(fields.at(1), 'MatKhauKetMoi2026!');
        await tester.tap(find.text('Tạo khoá và lưu lên tài khoản'));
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
        expect(find.text('Két đang lưu trên tài khoản, mã hoá đầu cuối'), findsOneWidget);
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
        expect(find.text('Mở khoá Két trên tài khoản'), findsOneWidget);
        await tester.tap(find.text('Mở khoá Két trên tài khoản'));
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
        await tester.ensureVisible(find.text('Lưu mật khẩu mới'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lưu mật khẩu mới'));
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

        await tester.tap(find.text('Mở khoá Két trên tài khoản'));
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

  group('Vá lỗi Critical, Important và Minor Task 6', () {
    test(
        '[Critical #1] hasRemoteVault dùng serverOnly: true và enableSync báo rõ khi keyBundle đã tồn tại do race PERMISSION_DENIED',
        () async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final rawRemote = MemoryRemoteStore.client(backend, 'dev_TOCTOU');
      final trackingRemote = _TrackingVaultRemote(rawRemote);
      final appStore = MemoryKeyValueStore();
      final syncStore = MemoryKeyValueStore();
      final keyStorage = MemoryVaultKeyStorage();
      final fileStore = MemoryVaultFileStore();
      final crypto = VaultCryptoService(
        keyStorage: keyStorage,
        fileStore: fileStore,
      );
      final state = FamilyHubState(storage: appStore, cryptoService: crypto);
      state.completeOnboardingCreateNew(
        fullName: 'Người A',
        familyName: 'Nhà A',
      );
      final service = CloudVaultSyncService(
        remote: trackingRemote,
        storage: storageBackend,
        state: state,
        local: syncStore,
        deviceId: 'dev_TOCTOU',
        pbkdf2Iterations: 1000,
      );
      addTearDown(() async {
        await service.stop();
        state.dispose();
      });

      // hasRemoteVault phải gọi fetchAll(..., serverOnly: true).
      expect(await service.hasRemoteVault('uid_race'), isFalse);
      expect(
        trackingRemote.fetchAllCalls.any(
          (c) =>
              c.path == CloudVaultSyncService.vaultMetaCollection('uid_race') &&
              c.serverOnly,
        ),
        isTrue,
      );

      // Giả lập TOCTOU: lúc hasRemoteVault trả false, nhưng ngay lúc apply keyBundle
      // thì máy khác đã tạo xong trên server nên server trả PERMISSION_DENIED.
      final otherRemote = MemoryRemoteStore.client(backend, 'dev_OTHER');
      trackingRemote.beforeApply = (ops) async {
        if (ops.any((o) =>
            o.path == CloudVaultSyncService.vaultMetaCollection('uid_race') &&
            o.id == CloudVaultSyncService.keyBundleDocId)) {
          final otherCreated = VaultCryptoV2().createVaultKeyBundle(
            passphrase: 'MatKhauMayKhac123',
            iterations: 1000,
            aad: CloudVaultSyncService.wrapDekAad('uid_race'),
          );
          await otherRemote.apply([
            UpsertOp(
              CloudVaultSyncService.vaultMetaCollection('uid_race'),
              CloudVaultSyncService.keyBundleDocId,
              {
                ...otherCreated.bundle.toJson(),
                'updatedAtIso': DateTime.now().toUtc().toIso8601String(),
              },
            ),
          ], deviceId: 'dev_OTHER');
          throw const RemotePermissionException('update denied');
        }
      };

      await expectLater(
        () => service.enableSync(
          uid: 'uid_race',
          vaultPassphrase: 'MatKhauMayNay123',
        ),
        throwsA(
          isA<VaultCryptoException>().having(
            (e) => e.message,
            'message',
            contains('Tài khoản này đã có Két.'),
          ),
        ),
      );
      // Không được lưu DEK rác xuống Keystore khi bật đồng bộ thất bại.
      expect(await keyStorage.readDek(), isNull);
      expect(service.remoteVaultExists, isTrue);
    });

    test(
        '[Minor #5] enableSync dùng StrictOnlineRemoteStore không ghi hàng đợi offline khi mất mạng tức thì và chặn ghi đè khi keyBundle vừa tồn tại',
        () async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final rawRemote = MemoryRemoteStore.client(backend, 'dev_STRICT');
      final strictRemote = _StrictTrackingVaultRemote(rawRemote);
      final appStore = MemoryKeyValueStore();
      final syncStore = MemoryKeyValueStore();
      final keyStorage = MemoryVaultKeyStorage();
      final fileStore = MemoryVaultFileStore();
      final crypto = VaultCryptoService(
        keyStorage: keyStorage,
        fileStore: fileStore,
      );
      final state = FamilyHubState(storage: appStore, cryptoService: crypto);
      state.completeOnboardingCreateNew(
        fullName: 'Người Strict',
        familyName: 'Nhà Strict',
      );
      final service = CloudVaultSyncService(
        remote: strictRemote,
        storage: storageBackend,
        state: state,
        local: syncStore,
        deviceId: 'dev_STRICT',
        pbkdf2Iterations: 1000,
      );
      addTearDown(() async {
        await service.stop();
        state.dispose();
      });

      // 1. Mất mạng tức thì ngay tại bước ghi transaction strict online -> ném RemoteOfflineException,
      //    không lưu DEK và KHÔNG để lại keyBundle trong remote store.
      strictRemote.beforeStrictCreate = (collectionPath, docId) async {
        rawRemote.offline = true;
      };
      await expectLater(
        () => service.enableSync(
          uid: 'uid_strict_offline',
          vaultPassphrase: 'MatKhauStrict123',
        ),
        throwsA(isA<RemoteOfflineException>()),
      );
      expect(strictRemote.strictCreateCalls, hasLength(1));
      expect(strictRemote.applyCalls, isEmpty);
      expect(service.status.value, VaultSyncStatus.offline);
      expect(service.isSyncEnabled, isFalse);
      expect(await keyStorage.readDek(), isNull);

      rawRemote.offline = false;
      expect(
        await rawRemote.getDoc(
          CloudVaultSyncService.vaultMetaCollection('uid_strict_offline'),
          CloudVaultSyncService.keyBundleDocId,
        ),
        isNull,
      );

      // 2. Máy khác vừa tạo keyBundle ngay trước khi strict create chạy -> báo đã tồn tại,
      //    không ghi đè và không lưu DEK rác.
      final otherRemote = MemoryRemoteStore.client(backend, 'dev_RACE_OTHER');
      late String otherSalt;
      strictRemote.beforeStrictCreate = (collectionPath, docId) async {
        final otherCreated = VaultCryptoV2().createVaultKeyBundle(
          passphrase: 'MatKhauMayKhac88',
          iterations: 1000,
          aad: CloudVaultSyncService.wrapDekAad('uid_strict_race'),
        );
        otherSalt = otherCreated.bundle.saltBase64;
        await otherRemote.apply([
          UpsertOp(
            collectionPath,
            docId,
            {
              ...otherCreated.bundle.toJson(),
              'updatedAtIso': DateTime.now().toUtc().toIso8601String(),
            },
          ),
        ], deviceId: 'dev_RACE_OTHER');
      };

      await expectLater(
        () => service.enableSync(
          uid: 'uid_strict_race',
          vaultPassphrase: 'MatKhauMayNay88',
        ),
        throwsA(
          isA<VaultCryptoException>().having(
            (e) => e.message,
            'message',
            contains('Tài khoản này đã có Két.'),
          ),
        ),
      );
      expect(await keyStorage.readDek(), isNull);
      expect(service.remoteVaultExists, isTrue);
      final keptMeta = await rawRemote.getDoc(
        CloudVaultSyncService.vaultMetaCollection('uid_strict_race'),
        CloudVaultSyncService.keyBundleDocId,
      );
      expect(keptMeta?['saltBase64'], otherSalt);

      // 3. Khi có mạng và chưa có keyBundle -> enableSync tạo qua applySingleCreateStrictOnline thành công.
      strictRemote.beforeStrictCreate = null;
      strictRemote.strictCreateCalls.clear();
      strictRemote.applyCalls.clear();
      final recovery = await service.enableSync(
        uid: 'uid_strict_ok',
        vaultPassphrase: 'MatKhauHopLe123!',
      );
      expect(VaultCryptoV2.isValidRecoveryCode(recovery), isTrue);
      expect(strictRemote.strictCreateCalls, hasLength(1));
      expect(strictRemote.applyCalls, isEmpty);
      expect(
        await rawRemote.getDoc(
          CloudVaultSyncService.vaultMetaCollection('uid_strict_ok'),
          CloudVaultSyncService.keyBundleDocId,
        ),
        isNotNull,
      );
    });

    test(
        '[Critical #2] sửa giấy tờ + ảnh mới khi offline (pendingPushIds) không bị pullAll hoặc watch ghi đè hay xoá tệp .enc mới',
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
        email: 'c2@example.com',
        name: 'Người A',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Người A',
        familyName: 'Nhà A',
      );
      await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauC2AnToan!',
      );

      final imgOld = Uint8List.fromList([..._samplePng, 1, 1, 1]);
      final encOld = await devA.crypto.encryptBytesAndStore(
        imgOld,
        'c2_old',
        docId: 'doc_c2',
      );
      final oldIso = '2026-12-06T08:00:00.000Z';
      final docV1 = VaultDocument(
        id: 'doc_c2',
        title: 'Bản cũ trên server',
        type: 'CCCD',
        encryptedSize: '1 ảnh · đã khoá',
        updatedAt: '06/12/2026',
        encryptedFilePath: encOld.encryptedFilePath,
        ivBase64: encOld.ivBase64,
        updatedAtIso: oldIso,
      );
      devA.state.addVaultDocument(docV1);
      await _settle();

      // Máy A mất mạng Storage (nhưng Firestore vẫn đọc được bản cũ) rồi sửa giấy tờ + chụp ảnh mới.
      storageBackend.offline = true;
      final imgNew = Uint8List.fromList([..._samplePng, 9, 9, 9]);
      final encNew = await devA.crypto.encryptBytesAndStore(
        imgNew,
        'c2_new',
        docId: 'doc_c2',
      );
      final newIso = '2026-12-06T09:00:00.000Z';
      devA.state.updateVaultDocument(docV1.copyWith(
        title: 'Bản mới sửa offline',
        encryptedFilePath: encNew.encryptedFilePath,
        ivBase64: encNew.ivBase64,
        updatedAtIso: newIso,
      ));
      await _settle();

      // pullAll() lúc Storage vẫn offline -> pendingPushIds vẫn chứa doc_c2 -> KHÔNG được ghi đè bản cục bộ hay xoá ảnh mới.
      await devA.vaultSync.pullAll(uid: user.uid);
      final localAfterPull =
          devA.state.vaultDocs.firstWhere((d) => d.id == 'doc_c2');
      expect(localAfterPull.title, 'Bản mới sửa offline');
      expect(localAfterPull.encryptedFilePath, encNew.encryptedFilePath);
      expect(
        await devA.crypto.decryptStoredFile(
          localAfterPull.encryptedFilePath!,
          localAfterPull.ivBase64!,
          docId: 'doc_c2',
        ),
        equals(imgNew),
      );
      expect(devA.vaultSync.status.value, VaultSyncStatus.offline);

      // Watch nhận một bản cũ hơn từ máy khác (updatedAtIso cũ hơn 08:30 < 09:00) -> KHÔNG được ghi đè.
      final otherRemote = MemoryRemoteStore.client(backend, 'dev_OTHER');
      final staleEnvelope = devA.crypto.cryptoV2.encryptJson(
        {
          'id': 'doc_c2',
          'title': 'Bản cũ từ máy khác',
          'type': 'CCCD',
          'encryptedSize': '1 ảnh · đã khoá',
          'updatedAt': '06/12/2026',
          'spaceOwner': 'FAMILY',
          'note': '',
          'expiryDate': '',
          'ownerName': '',
          'docNumber': '',
          'pageIvs': const <String>[],
          'updatedAtIso': '2026-12-06T08:30:00.000Z',
        },
        devA.crypto.activeDek!,
        aad: CloudVaultSyncService.docEnvelopeAad(user.uid, 'doc_c2'),
      );
      await otherRemote.apply([
        UpsertOp(
          CloudVaultSyncService.vaultDocsCollection(user.uid),
          'doc_c2',
          {
            'id': 'doc_c2',
            'version': 2,
            'updatedAtIso': '2026-12-06T08:30:00.000Z',
            'deleted': false,
            'envelopeIvBase64': staleEnvelope.nonceBase64,
            'envelopeCipherBase64': staleEnvelope.cipherBase64,
            'envelopeTagBase64': staleEnvelope.tagBase64,
          },
        ),
      ], deviceId: 'dev_OTHER');
      await _settle();

      final localAfterWatch =
          devA.state.vaultDocs.firstWhere((d) => d.id == 'doc_c2');
      expect(localAfterWatch.title, 'Bản mới sửa offline');
      expect(localAfterWatch.encryptedFilePath, encNew.encryptedFilePath);

      // Khi Storage có mạng lại -> pullAll đẩy bản mới lên server thành công!
      storageBackend.offline = false;
      await devA.vaultSync.pullAll(uid: user.uid);
      expect(devA.vaultSync.status.value, VaultSyncStatus.synced);

      // Kể cả khi không còn trong pendingPushIds, tombstone cũ hơn local updatedAtIso cũng bị bỏ qua.
      await otherRemote.apply([
        UpsertOp(
          CloudVaultSyncService.vaultDocsCollection(user.uid),
          'doc_c2',
          {
            'id': 'doc_c2',
            'version': 2,
            'updatedAtIso': '2026-12-06T08:45:00.000Z',
            'deleted': true,
          },
        ),
      ], deviceId: 'dev_OTHER');
      await _settle();
      expect(
        devA.state.vaultDocs.any((d) => d.id == 'doc_c2'),
        isTrue,
      );
    });

    test(
        '[Critical #3] re-encrypt 2 tài liệu nhiều trang (gồm tiền tố v2_reenc_) an toàn 5 bước và rollback sạch nếu lỗi giữa chừng',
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
        email: 'c3@example.com',
        name: 'Người C3',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Người C3',
        familyName: 'Nhà C3',
      );
      await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauServerC3!',
      );

      // Máy B có 2 tài liệu nhiều trang đã mã hoá sẵn bằng localDek khác (kể cả trùng tiền tố v2_reenc_).
      final failingFileStore = _FailOnNthWriteVaultFileStore();
      final devB = _VaultTestDevice(
        deviceId: 'dev_B',
        backend: backend,
        storageBackend: storageBackend,
        fileStore: failingFileStore,
      );
      await devB.init();
      addTearDown(devB.dispose);
      await devB.signInGoogleAs(email: 'c3@example.com', name: 'Người C3');
      devB.state.completeOnboardingCreateNew(
        fullName: 'Người C3',
        familyName: 'Nhà B',
      );

      final localDek = VaultCryptoV2().generateDek();
      await devB.crypto.setActiveDek(localDek, persist: true);

      final d1CoverBytes = Uint8List.fromList([..._samplePng, 11, 12]);
      final d1Page1Bytes = Uint8List.fromList([..._samplePng, 13, 14]);
      final d2CoverBytes = Uint8List.fromList([..._samplePng, 21, 22]);
      final d2Page1Bytes = Uint8List.fromList([..._samplePng, 23, 24]);

      final d1Cover = await devB.crypto.encryptBytesAndStore(
        d1CoverBytes,
        'v2_reenc_doc1_cover',
        docId: 'doc1',
      );
      final d1Page1 = await devB.crypto.encryptBytesAndStore(
        d1Page1Bytes,
        'v2_reenc_doc1_p0',
        docId: 'doc1',
      );
      final d2Cover = await devB.crypto.encryptBytesAndStore(
        d2CoverBytes,
        'v2_reenc_doc2_cover',
        docId: 'doc2',
      );
      final d2Page1 = await devB.crypto.encryptBytesAndStore(
        d2Page1Bytes,
        'v2_reenc_doc2_p0',
        docId: 'doc2',
      );

      devB.state.addVaultDocument(VaultDocument(
        id: 'doc1',
        title: 'Tài liệu 1',
        type: 'CCCD',
        encryptedSize: '2 ảnh',
        updatedAt: '06/12/2026',
        encryptedFilePath: d1Cover.encryptedFilePath,
        ivBase64: d1Cover.ivBase64,
        pagePaths: [d1Page1.encryptedFilePath],
        pageIvs: [d1Page1.ivBase64],
      ));
      devB.state.addVaultDocument(VaultDocument(
        id: 'doc2',
        title: 'Tài liệu 2',
        type: 'Sổ Đỏ',
        encryptedSize: '2 ảnh',
        updatedAt: '06/12/2026',
        encryptedFilePath: d2Cover.encryptedFilePath,
        ivBase64: d2Cover.ivBase64,
        pagePaths: [d2Page1.encryptedFilePath],
        pageIvs: [d2Page1.ivBase64],
      ));
      await devB.state.flushPersistence();

      final oldRefs = Set<String>.from(failingFileStore.storedRefs);
      expect(oldRefs, hasLength(4));

      // Bước A: Giả lập lỗi ở trang thứ 4 trong khi re-encrypt -> phải rollback sạch,
      // dọn tệp mới dở dang, giữ nguyên 4 tệp cũ và localDek trong Keystore.
      failingFileStore.failOnWriteNumber = 8; // 4 lần ghi ban đầu + 4 lần trong re-encrypt
      await expectLater(
        () => devB.vaultSync.unlockOnSecondDevice(
          uid: user.uid,
          vaultPassphrase: 'MatKhauServerC3!',
        ),
        throwsStateError,
      );
      expect(failingFileStore.storedRefs, equals(oldRefs));
      expect(await devB.keyStorage.readDek(), equals(localDek));
      expect(
        await devB.crypto.decryptStoredFile(
          d1Cover.encryptedFilePath,
          d1Cover.ivBase64,
          docId: 'doc1',
          dek: localDek,
        ),
        equals(d1CoverBytes),
      );
      expect(
        await devB.crypto.decryptStoredFile(
          d2Page1.encryptedFilePath,
          d2Page1.ivBase64,
          docId: 'doc2',
          dek: localDek,
        ),
        equals(d2Page1Bytes),
      );

      // Bước B: Gỡ lỗi và mở khoá lại -> re-encrypt cả 2 tài liệu thành công, ref mới khác ref cũ, tệp cũ đã dọn!
      failingFileStore.failOnWriteNumber = null;
      expect(
        await devB.vaultSync.unlockOnSecondDevice(
          uid: user.uid,
          vaultPassphrase: 'MatKhauServerC3!',
        ),
        isTrue,
      );
      final newDoc1 = devB.state.vaultDocs.firstWhere((d) => d.id == 'doc1');
      final newDoc2 = devB.state.vaultDocs.firstWhere((d) => d.id == 'doc2');
      expect(newDoc1.encryptedFilePath, isNot(d1Cover.encryptedFilePath));
      expect(newDoc1.pagePaths.single, isNot(d1Page1.encryptedFilePath));
      expect(newDoc2.encryptedFilePath, isNot(d2Cover.encryptedFilePath));
      expect(newDoc2.pagePaths.single, isNot(d2Page1.encryptedFilePath));
      for (final oldRef in oldRefs) {
        expect(failingFileStore.storedRefs, isNot(contains(oldRef)));
      }
      expect(
        await devB.crypto.decryptStoredFile(
          newDoc1.encryptedFilePath!,
          newDoc1.ivBase64!,
          docId: 'doc1',
        ),
        equals(d1CoverBytes),
      );
      expect(
        await devB.crypto.decryptStoredFile(
          newDoc1.pagePaths.single,
          newDoc1.pageIvs.single,
          docId: 'doc1',
        ),
        equals(d1Page1Bytes),
      );
      expect(
        await devB.crypto.decryptStoredFile(
          newDoc2.encryptedFilePath!,
          newDoc2.ivBase64!,
          docId: 'doc2',
        ),
        equals(d2CoverBytes),
      );
      expect(
        await devB.crypto.decryptStoredFile(
          newDoc2.pagePaths.single,
          newDoc2.pageIvs.single,
          docId: 'doc2',
        ),
        equals(d2Page1Bytes),
      );
    });

    test(
        '[Critical #4] enableSync vẫn trả về recoveryCode và xếp pendingPushIds khi đẩy 1 giấy tờ gặp StorageUnauthorizedException',
        () async {
      final backend = MemoryBackend();
      var rejectDocBad = true;
      final storageBackend = MemoryStorageBackend(
        shouldRejectUnauthorized: (path, op) =>
            rejectDocBad && op == 'put' && path.contains('/doc_bad/'),
      );
      final devA = _VaultTestDevice(
        deviceId: 'dev_A',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      addTearDown(devA.dispose);

      final user = await devA.signInGoogleAs(
        email: 'c4@example.com',
        name: 'Người C4',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Người C4',
        familyName: 'Nhà C4',
      );

      final encBad = await devA.crypto.encryptBytesAndStore(
        Uint8List.fromList([..._samplePng, 3]),
        'bad_img',
        docId: 'doc_bad',
      );
      final encGood = await devA.crypto.encryptBytesAndStore(
        Uint8List.fromList([..._samplePng, 4]),
        'good_img',
        docId: 'doc_good',
      );
      devA.state.addVaultDocument(VaultDocument(
        id: 'doc_bad',
        title: 'Giấy tờ lỗi Storage',
        type: 'CCCD',
        encryptedSize: '1 ảnh',
        updatedAt: '06/12/2026',
        encryptedFilePath: encBad.encryptedFilePath,
        ivBase64: encBad.ivBase64,
      ));
      devA.state.addVaultDocument(VaultDocument(
        id: 'doc_good',
        title: 'Giấy tờ bình thường',
        type: 'Hộ chiếu',
        encryptedSize: '1 ảnh',
        updatedAt: '06/12/2026',
        encryptedFilePath: encGood.encryptedFilePath,
        ivBase64: encGood.ivBase64,
      ));

      final recoveryCode = await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauC4AnToan!',
      );
      expect(VaultCryptoV2.isValidRecoveryCode(recoveryCode), isTrue);
      expect(devA.vaultSync.status.value, VaultSyncStatus.error);
      expect(devA.vaultSync.lastError, isA<StorageUnauthorizedException>());

      // doc_good đã lên server, doc_bad nằm trong pendingPushIds.
      final serverDocsBefore = await devA.remote.fetchAll(
        CloudVaultSyncService.vaultDocsCollection(user.uid),
      );
      expect(serverDocsBefore.keys, contains('doc_good'));
      expect(serverDocsBefore.keys, isNot(contains('doc_bad')));
      final manifestJson =
          await devA.syncStore.readJson('vault_sync_manifest_${user.uid}');
      expect(manifestJson?['pendingPushIds'], contains('doc_bad'));

      // Gỡ lỗi quyền và pullAll -> doc_bad được đẩy bù thành công.
      rejectDocBad = false;
      await devA.vaultSync.pullAll(uid: user.uid);
      expect(devA.vaultSync.status.value, VaultSyncStatus.synced);
      final serverDocsAfter = await devA.remote.fetchAll(
        CloudVaultSyncService.vaultDocsCollection(user.uid),
      );
      expect(serverDocsAfter.keys, containsAll(['doc_good', 'doc_bad']));
    });

    test(
        '[Critical #5] pullAll vẫn hoàn tất & bật watch khi 1 tệp .enc thiếu (throwOnNotFound: true); xoá giấy tờ khi Firestore offline KHÔNG xoá Storage trước',
        () async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend(throwOnNotFound: true);
      final devA = _VaultTestDevice(
        deviceId: 'dev_A',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      addTearDown(devA.dispose);

      final user = await devA.signInGoogleAs(
        email: 'c5@example.com',
        name: 'Người C5',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Người C5',
        familyName: 'Nhà C5',
      );
      await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauC5AnToan!',
      );

      final img1 = Uint8List.fromList([..._samplePng, 51]);
      final img2 = Uint8List.fromList([..._samplePng, 52]);
      final enc1 =
          await devA.crypto.encryptBytesAndStore(img1, 'f5_1', docId: 'd_miss');
      final enc2 =
          await devA.crypto.encryptBytesAndStore(img2, 'f5_2', docId: 'd_ok');
      devA.state.addVaultDocument(VaultDocument(
        id: 'd_miss',
        title: 'Giấy tờ thiếu tệp Storage',
        type: 'CCCD',
        encryptedSize: '1 ảnh',
        updatedAt: '06/12/2026',
        encryptedFilePath: enc1.encryptedFilePath,
        ivBase64: enc1.ivBase64,
      ));
      devA.state.addVaultDocument(VaultDocument(
        id: 'd_ok',
        title: 'Giấy tờ đủ ảnh',
        type: 'Hộ chiếu',
        encryptedSize: '1 ảnh',
        updatedAt: '06/12/2026',
        encryptedFilePath: enc2.encryptedFilePath,
        ivBase64: enc2.ivBase64,
      ));
      await _settle();

      // Xoá tay tệp .enc của d_miss trên Storage để giả lập tệp thiếu (StorageNotFoundException).
      final missPath = storageBackend.paths
          .firstWhere((p) => p.contains('/d_miss/'));
      await storageBackend.delete(missPath);

      // Máy B mở khoá & kéo về: KHÔNG huỷ pullAll, tải đủ d_ok, và bật watch nhận doc mới!
      final devB = _VaultTestDevice(
        deviceId: 'dev_B',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devB.init();
      addTearDown(devB.dispose);
      await devB.signInGoogleAs(email: 'c5@example.com', name: 'Người C5');
      devB.state.completeOnboardingCreateNew(
        fullName: 'Người C5',
        familyName: 'Nhà B',
      );

      expect(
        await devB.vaultSync.unlockOnSecondDevice(
          uid: user.uid,
          vaultPassphrase: 'MatKhauC5AnToan!',
        ),
        isTrue,
      );
      expect(devB.vaultSync.status.value, VaultSyncStatus.synced);
      expect(devB.state.vaultDocs.map((d) => d.id), containsAll(['d_miss', 'd_ok']));
      final docOkB = devB.state.vaultDocs.firstWhere((d) => d.id == 'd_ok');
      expect(
        await devB.crypto.decryptStoredFile(
          docOkB.encryptedFilePath!,
          docOkB.ivBase64!,
          docId: 'd_ok',
        ),
        equals(img2),
      );

      // Watch đã bật trên máy B: máy A thêm d_watch -> máy B nhận ngay qua watch.
      devA.state.addVaultDocument(const VaultDocument(
        id: 'd_watch',
        title: 'Giấy tờ realtime',
        type: 'Khác',
        encryptedSize: '0 ảnh',
        updatedAt: '06/12/2026',
      ));
      await _settle();
      expect(devB.state.vaultDocs.any((d) => d.id == 'd_watch'), isTrue);

      // Xoá d_ok trên máy A khi Firestore offline (nhưng Storage vẫn online) -> Storage CHƯA bị xoá!
      final okStoragePath = storageBackend.paths
          .firstWhere((p) => p.contains('/d_ok/'));
      devA.remote.offline = true;
      await devA.state.removeVaultDocument('d_ok');
      await _settle();
      expect(storageBackend.contains(okStoragePath), isTrue);

      // Khi Firestore có mạng lại nhưng Storage offline -> tombstone lên Firestore trước,
      // Storage giữ trong pendingDeletes, sau đó Storage có mạng lại -> dọn sạch.
      devA.remote.offline = false;
      storageBackend.offline = true;
      await devA.vaultSync.flushPending(uid: user.uid);
      final tomb = await devA.remote.getDoc(
        CloudVaultSyncService.vaultDocsCollection(user.uid),
        'd_ok',
      );
      expect(tomb?['deleted'], isTrue);
      expect(tomb?.containsKey('envelopeCipherBase64'), isFalse);
      expect(storageBackend.contains(okStoragePath), isTrue);

      storageBackend.offline = false;
      await devA.vaultSync.flushPending(uid: user.uid);
      expect(storageBackend.contains(okStoragePath), isFalse);
    });

    test(
        '[Important #1] trang 0 thiếu tệp cục bộ, trang 1 có tệp -> máy 2 giải mã đúng trang 1 không lệch nonce',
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
        email: 'i1@example.com',
        name: 'Người I1',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Người I1',
        familyName: 'Nhà I1',
      );
      await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauImp1Test!',
      );

      final page0Bytes = Uint8List.fromList([..._samplePng, 60]);
      final page1Bytes = Uint8List.fromList([..._samplePng, 61, 62]);
      final encP0 = await devA.crypto.encryptBytesAndStore(
        page0Bytes,
        'i1_p0',
        docId: 'doc_i1',
      );
      final encP1 = await devA.crypto.encryptBytesAndStore(
        page1Bytes,
        'i1_p1',
        docId: 'doc_i1',
      );
      // Xoá tệp cục bộ của trang 0 để giả lập trang 0 bị thiếu tệp trên đĩa.
      await devA.crypto.deleteStoredFile(encP0.encryptedFilePath);

      devA.state.addVaultDocument(VaultDocument(
        id: 'doc_i1',
        title: 'Giấy tờ lệch trang',
        type: 'Sổ Đỏ',
        encryptedSize: '2 ảnh',
        updatedAt: '06/12/2026',
        pagePaths: [encP0.encryptedFilePath, encP1.encryptedFilePath],
        pageIvs: [encP0.ivBase64, encP1.ivBase64],
      ));
      await _settle();

      final devB = _VaultTestDevice(
        deviceId: 'dev_B',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devB.init();
      addTearDown(devB.dispose);
      await devB.signInGoogleAs(email: 'i1@example.com', name: 'Người I1');
      devB.state.completeOnboardingCreateNew(
        fullName: 'Người I1',
        familyName: 'Nhà B',
      );

      expect(
        await devB.vaultSync.unlockOnSecondDevice(
          uid: user.uid,
          vaultPassphrase: 'MatKhauImp1Test!',
        ),
        isTrue,
      );
      final docB = devB.state.vaultDocs.firstWhere((d) => d.id == 'doc_i1');
      expect(docB.pagePaths, hasLength(1));
      expect(docB.pageIvs, hasLength(1));
      expect(
        await devB.crypto.decryptStoredFile(
          docB.pagePaths.single,
          docB.pageIvs.single,
          docId: 'doc_i1',
        ),
        equals(page1Bytes),
      );
    });

    test(
        '[Important #2] clearLocalOnSignOut giữa chừng khi refreshAndSyncOnLaunch đang chờ không cho bật lại đồng bộ',
        () async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final delayedSyncStore = _DelayedKeyValueStore();
      final devA = _VaultTestDevice(
        deviceId: 'dev_A',
        backend: backend,
        storageBackend: storageBackend,
        syncStore: delayedSyncStore,
      );
      await devA.init();
      addTearDown(devA.dispose);
      final user = await devA.signInGoogleAs(
        email: 'i2@example.com',
        name: 'Người I2',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Người I2',
        familyName: 'Nhà I2',
      );
      await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauImp2Test!',
      );
      await devA.vaultSync.stop();

      // Trường hợp 1: stop() giữa chừng (DEK vẫn còn trong Keystore và manifest.enabled == true)
      // không được để refreshAndSyncOnLaunch tự bật lại _syncEnabled hay chạy pullAll.
      final gate1 = Completer<void>();
      delayedSyncStore.pauseKeyPrefix = 'vault_sync_manifest_';
      delayedSyncStore.pauseNextRead = gate1;

      final launchFuture1 = devA.vaultSync.refreshAndSyncOnLaunch(uid: user.uid);
      await Future<void>.delayed(Duration.zero);
      await devA.vaultSync.stop();
      gate1.complete();
      await launchFuture1;
      await _settle();
      expect(devA.vaultSync.status.value, VaultSyncStatus.off);

      // Trường hợp 2: clearLocalOnSignOut() giữa chừng khi refreshAndSyncOnLaunch đang chờ.
      final gate2 = Completer<void>();
      delayedSyncStore.pauseKeyPrefix = 'vault_sync_manifest_';
      delayedSyncStore.pauseNextRead = gate2;

      final launchFuture2 = devA.vaultSync.refreshAndSyncOnLaunch(uid: user.uid);
      await Future<void>.delayed(Duration.zero);
      await devA.vaultSync.clearLocalOnSignOut();
      gate2.complete();
      await launchFuture2;
      await _settle();

      expect(devA.vaultSync.isSyncEnabled, isFalse);
      expect(devA.vaultSync.activeUid, isNull);
      expect(devA.vaultSync.status.value, VaultSyncStatus.off);
    });

    test(
        '[Important #3] resetPassphraseWithRecoveryCode bật đầy đủ trạng thái đồng bộ; lần mở sau không rơi lại vào needsUnlock dù pullAll offline',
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
        email: 'i3@example.com',
        name: 'Người I3',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Người I3',
        familyName: 'Nhà I3',
      );
      final recoveryCode = await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauGocI3!',
      );
      devA.state.addVaultDocument(const VaultDocument(
        id: 'd_i3',
        title: 'Giấy tờ I3',
        type: 'CCCD',
        encryptedSize: '0 ảnh',
        updatedAt: '06/12/2026',
      ));
      await _settle();

      // Máy B dùng Mã dự phòng đặt lại mật khẩu rồi bị mất mạng ngay trước khi pullAll.
      final syncStoreB = MemoryKeyValueStore();
      final keyStorageB = MemoryVaultKeyStorage();
      final devB1 = _VaultTestDevice(
        deviceId: 'dev_B',
        backend: backend,
        storageBackend: storageBackend,
        syncStore: syncStoreB,
        keyStorage: keyStorageB,
      );
      await devB1.init();
      addTearDown(devB1.dispose);
      await devB1.signInGoogleAs(email: 'i3@example.com', name: 'Người I3');
      devB1.state.completeOnboardingCreateNew(
        fullName: 'Người I3',
        familyName: 'Nhà B',
      );

      await devB1.vaultSync.resetPassphraseWithRecoveryCode(
        uid: user.uid,
        recoveryCode: recoveryCode,
        newPassphrase: 'MatKhauMoiI3!!',
      );
      expect(devB1.vaultSync.isSyncEnabled, isTrue);
      expect(devB1.vaultSync.activeUid, user.uid);
      expect(devB1.vaultSync.remoteVaultExists, isTrue);

      devB1.remote.offline = true;
      await devB1.vaultSync.pullAll(uid: user.uid);
      expect(devB1.vaultSync.status.value, VaultSyncStatus.offline);
      await devB1.vaultSync.stop();

      // Giả lập mở lại app trên máy B (cùng syncStore + keyStorage): KHÔNG được rơi lại needsUnlock!
      final devB2 = _VaultTestDevice(
        deviceId: 'dev_B',
        backend: backend,
        storageBackend: storageBackend,
        syncStore: syncStoreB,
        keyStorage: keyStorageB,
      );
      await devB2.init();
      addTearDown(devB2.dispose);
      await devB2.signInGoogleAs(email: 'i3@example.com', name: 'Người I3');
      devB2.state.completeOnboardingCreateNew(
        fullName: 'Người I3',
        familyName: 'Nhà B',
      );

      devB2.remote.offline = true;
      await devB2.vaultSync.refreshAndSyncOnLaunch(uid: user.uid);
      expect(devB2.vaultSync.status.value, isNot(VaultSyncStatus.needsUnlock));
      expect(devB2.vaultSync.status.value, VaultSyncStatus.offline);
      expect(devB2.vaultSync.isSyncEnabled, isTrue);

      devB2.remote.offline = false;
      await devB2.vaultSync.syncIfReady();
      expect(devB2.vaultSync.status.value, VaultSyncStatus.synced);
      expect(devB2.state.vaultDocs.any((d) => d.id == 'd_i3'), isTrue);
    });

    test(
        '[Important #4] chạy PBKDF2 qua compute(...) isolate thật khi iterations > 2000 cho đủ 5 thao tác khoá',
        () async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final devA = _VaultTestDevice(
        deviceId: 'dev_ISO_A',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init(pbkdf2Iterations: 2500);
      addTearDown(devA.dispose);
      final user = await devA.signInGoogleAs(
        email: 'iso@example.com',
        name: 'Isolate',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Isolate',
        familyName: 'Nhà ISO',
      );

      final recoveryCode = await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauIsolate1!',
      );
      expect(VaultCryptoV2.isValidRecoveryCode(recoveryCode), isTrue);

      final devB = _VaultTestDevice(
        deviceId: 'dev_ISO_B',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devB.init(pbkdf2Iterations: 2500);
      addTearDown(devB.dispose);
      await devB.signInGoogleAs(email: 'iso@example.com', name: 'Isolate');
      devB.state.completeOnboardingCreateNew(
        fullName: 'Isolate',
        familyName: 'Nhà B',
      );

      await expectLater(
        () => devB.vaultSync.unlockOnSecondDevice(
          uid: user.uid,
          vaultPassphrase: 'SaiMatKhauIso!',
        ),
        throwsA(isA<VaultCryptoException>()),
      );
      expect(
        await devB.vaultSync.unlockOnSecondDevice(
          uid: user.uid,
          vaultPassphrase: 'MatKhauIsolate1!',
        ),
        isTrue,
      );

      await devB.vaultSync.changePassphrase(
        uid: user.uid,
        currentPassphraseOrRecovery: 'MatKhauIsolate1!',
        newPassphrase: 'MatKhauIsolate2!',
      );
      await devB.vaultSync.resetPassphraseWithRecoveryCode(
        uid: user.uid,
        recoveryCode: recoveryCode,
        newPassphrase: 'MatKhauIsolate3!',
      );

      final devC = _VaultTestDevice(
        deviceId: 'dev_ISO_C',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devC.init(pbkdf2Iterations: 2500);
      addTearDown(devC.dispose);
      await devC.signInGoogleAs(email: 'iso@example.com', name: 'Isolate');
      devC.state.completeOnboardingCreateNew(
        fullName: 'Isolate',
        familyName: 'Nhà C',
      );
      expect(
        await devC.vaultSync.unlockOnSecondDevice(
          uid: user.uid,
          vaultPassphrase: 'MatKhauIsolate3!',
        ),
        isTrue,
      );
    });

    test(
        '[Minor #2 & #5] parseRecoveryInput hỗ trợ khoảng trắng và pullAll lần 2 không đổi không gọi notifyListeners thừa',
        () async {
      expect(
        CloudVaultSyncService.parseRecoveryInput(
          'giaky://vault-recovery?code=ABCD EFGH JKLM NPQR STUV WXYZ',
        ),
        'ABCD EFGH JKLM NPQR STUV WXYZ',
      );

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
        email: 'm5@example.com',
        name: 'Minor 5',
      );
      devA.state.completeOnboardingCreateNew(
        fullName: 'Minor 5',
        familyName: 'Nhà M5',
      );
      await devA.vaultSync.enableSync(
        uid: user.uid,
        vaultPassphrase: 'MatKhauMinor5!!',
      );
      devA.state.addVaultDocument(const VaultDocument(
        id: 'd_m5',
        title: 'Giấy tờ không đổi',
        type: 'CCCD',
        encryptedSize: '0 ảnh',
        updatedAt: '06/12/2026',
        updatedAtIso: '2026-12-06T10:00:00.000Z',
      ));
      await _settle();

      await devA.vaultSync.pullAll(uid: user.uid);
      var notifyCount = 0;
      void listener() => notifyCount++;
      devA.state.addListener(listener);
      addTearDown(() => devA.state.removeListener(listener));

      await devA.vaultSync.pullAll(uid: user.uid);
      expect(notifyCount, 0);
    });

    testWidgets(
        '[Critical #1 UI, Important #5, Minor #1] chặn bật đồng bộ khi mất mạng, PopScope chặn Back trước khi xác nhận, SnackBar báo đúng trạng thái offline và chỉ dùng uid khi currentUser != null',
        (tester) async {
      final backend = MemoryBackend();
      final storageBackend = MemoryStorageBackend();
      final devA = _VaultTestDevice(
        deviceId: 'dev_UI_FIX',
        backend: backend,
        storageBackend: storageBackend,
      );
      await devA.init();
      try {
        devA.state.completeOnboardingCreateNew(
          fullName: 'Người UI',
          familyName: 'Nhà UI',
        );
        // [Minor #1] Chưa đăng nhập Firebase Auth nhưng authAccount có cloudUid cũ -> không được hiện nút bật đồng bộ.
        devA.state.bindCloudIdentity(
          uid: 'stale_uid',
          personId: 'p1',
          level: SpaceAccessLevel.admin,
          familyId: 'F1',
        );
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
        expect(find.text('Lưu Két lên tài khoản'), findsNothing);
        expect(
          find.textContaining('Đăng nhập tài khoản ở Cài đặt'),
          findsOneWidget,
        );

        // Đăng nhập thật rồi bật offline -> bấm "Bật đồng bộ Két" phải báo cần mạng và KHÔNG mở sheet tạo khoá mới.
        final user = await devA.signInGoogleAs(
          email: 'uifix@example.com',
          name: 'Người UI',
        );
        devA.state.bindCloudIdentity(
          uid: user.uid,
          personId: 'p1',
          level: SpaceAccessLevel.admin,
          familyId: 'F1',
        );
        devA.state.syncFromFirebaseUser(user);
        devA.remote.offline = true;
        await tester.pumpAndSettle();

        expect(find.text('Lưu Két lên tài khoản'), findsOneWidget);
        await tester.tap(find.text('Lưu Két lên tài khoản'));
        await tester.pumpAndSettle();
        expect(find.text('Thiết lập Mật khẩu Két'), findsNothing);
        expect(
          find.textContaining('Cần có mạng để kiểm tra Két trên tài khoản'),
          findsOneWidget,
        );

        // Có mạng lại -> bật đồng bộ -> trên sheet Mã dự phòng, nút Back (maybePop) bị chặn khi chưa xác nhận.
        devA.remote.offline = false;
        await tester.tap(find.text('Lưu Két lên tài khoản'));
        await tester.pumpAndSettle();
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'MatKhauPopScope1!');
        await tester.enterText(fields.at(1), 'MatKhauPopScope1!');
        await tester.tap(find.text('Tạo khoá và lưu lên tài khoản'));
        await tester.pumpAndSettle();

        expect(find.text('Mã dự phòng 24 ký tự'), findsOneWidget);
        final sheetNav = Navigator.of(
          tester.element(find.text('Mã dự phòng 24 ký tự')),
        );
        final poppedBeforeConfirm = await sheetNav.maybePop();
        await tester.pumpAndSettle();
        // PopScope chặn đóng sheet và đánh dấu sự kiện Back đã được xử lý (true).
        expect(poppedBeforeConfirm, isTrue);
        expect(find.text('Mã dự phòng 24 ký tự'), findsOneWidget);
        expect(
          find.text('Hãy xác nhận bạn đã lưu Mã dự phòng trước khi đóng.'),
          findsOneWidget,
        );

        // Xác nhận đã lưu rồi đóng được.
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
        expect(find.text('Mã dự phòng 24 ký tự'), findsNothing);

        // [Important #5] Mất mạng rồi bấm menu ⋮ -> "Đồng bộ ngay" phải hiện thông báo mất mạng, không nói "Đã đồng bộ".
        devA.remote.offline = true;
        await tester.tap(find.byIcon(Icons.more_vert_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cập nhật ngay'));
        await tester.pumpAndSettle();
        expect(
          find.text('Mất mạng, sẽ tự cập nhật khi có mạng lại.'),
          findsOneWidget,
        );
        expect(find.text('Đã cập nhật Két giấy tờ.'), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      } finally {
        await _awaitInWidgetTest(tester, devA.dispose());
      }
    });
  });
}
