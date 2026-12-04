import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chuyển mã máy và shadow sang kho riêng', () async {
    final from = MemoryKeyValueStore();
    final to = MemoryKeyValueStore();
    await from.writeJson('sync_device_id', {'id': 'd_old'});
    await from.writeJson('sync_shadow_f1', {'tasks': []});
    await from.writeJson('app_state_v1', {'activeSpace': 'family'});

    await migrateSyncKeys(from, to, shadowIds: ['f1']);

    expect(await to.readJson('sync_device_id'), {'id': 'd_old'});
    expect(await to.readJson('sync_shadow_f1'), {'tasks': []});
    expect(await from.readJson('sync_device_id'), isNull);
    expect(await from.readJson('sync_shadow_f1'), isNull);
    expect(await from.readJson('app_state_v1'), {'activeSpace': 'family'});
  });

  test('kho mới đã có thì không ghi đè', () async {
    final from = MemoryKeyValueStore();
    final to = MemoryKeyValueStore();
    await from.writeJson('sync_device_id', {'id': 'd_old'});
    await from.writeJson('sync_shadow_f1', {'v': 1});
    await to.writeJson('sync_device_id', {'id': 'd_new'});
    await to.writeJson('sync_shadow_f1', {'v': 2});

    await migrateSyncKeys(from, to, shadowIds: ['f1']);

    expect(await to.readJson('sync_device_id'), {'id': 'd_new'});
    expect(await to.readJson('sync_shadow_f1'), {'v': 2});
    expect(await from.readJson('sync_device_id'), isNull);
    expect(await from.readJson('sync_shadow_f1'), isNull);
  });

  test('kho cũ trống hoặc cùng một kho thì không lỗi', () async {
    final empty = MemoryKeyValueStore();
    final target = MemoryKeyValueStore();
    await migrateSyncKeys(empty, target, shadowIds: ['f1']);
    expect(await target.readJson('sync_device_id'), isNull);
    expect(await target.readJson('sync_shadow_f1'), isNull);

    final same = MemoryKeyValueStore();
    await same.writeJson('sync_device_id', {'id': 'd_keep'});
    await same.writeJson('sync_shadow_f1', {'v': 3});
    await migrateSyncKeys(same, same, shadowIds: ['f1']);
    expect(await same.readJson('sync_device_id'), {'id': 'd_keep'});
    expect(await same.readJson('sync_shadow_f1'), {'v': 3});
  });

  test('engine ghi shadow vào kho đồng bộ riêng, không ghi vào kho app',
      () async {
    final appStore = MemoryKeyValueStore();
    final syncStore = MemoryKeyValueStore();
    final state = FamilyHubState(storage: appStore);
    state.completeOnboardingCreateNew(
      fullName: 'Người A',
      familyName: 'Nhà A',
      quickRelatives: const [],
    );
    final deviceId = await loadOrCreateDeviceId(syncStore);
    final backend = MemoryBackend();
    final remote = MemoryRemoteStore.client(backend, deviceId);
    final engine = SyncEngine(
      state: state,
      remote: remote,
      local: syncStore,
      deviceId: deviceId,
    );
    addTearDown(() async {
      await engine.stop();
      state.dispose();
    });

    await engine.start(familyId: 'F1');
    await engine.flush();

    expect(await syncStore.readJson('sync_device_id'), {'id': deviceId});
    expect(await syncStore.readJson('sync_shadow_F1'), isNotNull);
    expect(await appStore.readJson('sync_device_id'), isNull);
    expect(await appStore.readJson('sync_shadow_F1'), isNull);
  });
}
