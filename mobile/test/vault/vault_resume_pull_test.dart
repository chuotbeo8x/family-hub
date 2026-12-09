import 'package:flutter_test/flutter_test.dart';

import 'package:family_hub/core/cloud/cloud_vault_sync_service.dart';
import 'package:family_hub/core/media/memory_storage_backend.dart';
import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/security/vault_file_store.dart';
import 'package:family_hub/core/security/vault_key_storage.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';

/// Đếm số lần tải hết giấy tờ (mỗi lần là một lượt đọc Firestore cho mỗi
/// giấy tờ).
class _CountingRemote extends MemoryRemoteStore {
  _CountingRemote(MemoryBackend backend, String deviceId)
      : super.client(backend, deviceId);

  int docsFetches = 0;

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) {
    if (collectionPath.endsWith('/vaultDocs')) docsFetches++;
    return super.fetchAll(
      collectionPath,
      serverOnly: serverOnly,
      filter: filter,
    );
  }
}

void main() {
  group('Kho giấy tờ: quay lại app không tải lại hết nếu vừa tải', () {
    late _CountingRemote remote;
    late FamilyHubState state;
    late CloudVaultSyncService service;
    late DateTime now;
    const uid = 'uid_resume';

    setUp(() async {
      remote = _CountingRemote(MemoryBackend(), 'dev_resume');
      final keyStorage = MemoryVaultKeyStorage();
      final crypto = VaultCryptoService(
        keyStorage: keyStorage,
        fileStore: MemoryVaultFileStore(),
      );
      state = FamilyHubState(
        storage: MemoryKeyValueStore(),
        cryptoService: crypto,
      );
      state.completeOnboardingCreateNew(
        fullName: 'Người A',
        familyName: 'Nhà A',
      );
      now = DateTime(2026, 12, 9, 8);
      service = CloudVaultSyncService(
        remote: remote,
        storage: MemoryStorageBackend(),
        state: state,
        local: MemoryKeyValueStore(),
        deviceId: 'dev_resume',
        now: () => now,
        pbkdf2Iterations: 1000,
      );
      await service.enableSync(uid: uid, vaultPassphrase: 'MatKhauHopLe123!');
      await service.pullAll(uid: uid);
    });

    tearDown(() async {
      await service.stop();
      state.dispose();
    });

    test('trong 30 phút sau lần tải hết: không tải lại', () async {
      expect(service.status.value, VaultSyncStatus.synced);
      final before = remote.docsFetches;

      now = now.add(const Duration(minutes: 29));
      await service.syncIfReady(uid: uid);

      expect(remote.docsFetches, before);
      expect(service.status.value, VaultSyncStatus.synced);
    });

    test('quá 30 phút: tải lại hết', () async {
      final before = remote.docsFetches;

      now = now.add(CloudVaultSyncService.resumePullInterval);
      await service.syncIfReady(uid: uid);

      expect(remote.docsFetches, before + 1);
    });

    test('lần tải trước bị mất mạng: quay lại app vẫn tải lại', () async {
      remote.offline = true;
      await service.pullAll(uid: uid);
      expect(service.status.value, VaultSyncStatus.offline);
      remote.offline = false;
      final before = remote.docsFetches;

      now = now.add(const Duration(minutes: 1));
      await service.syncIfReady(uid: uid);

      expect(remote.docsFetches, before + 1);
      expect(service.status.value, VaultSyncStatus.synced);
    });

    test('dừng rồi bật lại: lần đầu luôn tải lại', () async {
      await service.stop();
      final before = remote.docsFetches;

      await service.syncIfReady(uid: uid);

      expect(remote.docsFetches, before + 1);
    });
  });
}
