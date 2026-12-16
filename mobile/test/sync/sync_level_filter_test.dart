import 'dart:async';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

const _family = 'F1';

/// Server giả ghi lại mọi lô gửi lên; có thể từ chối vì thiếu quyền.
class _RecordingRemote implements RemoteStore {
  _RecordingRemote(this._inner);
  final MemoryRemoteStore _inner;
  final List<List<RemoteOp>> batches = [];
  bool denyAll = false;

  /// Collection (đoạn cuối của path) của mọi op đã gửi thành công.
  Set<String> get sentCollections =>
      {for (final b in batches) for (final op in b) op.path.split('/').last};

  int attempts = 0;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    attempts++;
    if (denyAll) throw const RemotePermissionException('test');
    await _inner.apply(ops, deviceId: deviceId);
    batches.add(ops);
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);
  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String path, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(path, serverOnly: serverOnly, filter: filter);
  @override
  Future<Map<String, dynamic>?> getDoc(String path, String id) =>
      _inner.getDoc(path, id);
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

HouseholdTask _task(String id) =>
    HouseholdTask(id: id, title: 'Việc $id', assignee: '', dueDate: '');

void main() {
  group('cloudLevelCanWrite (giống firestore.rules)', () {
    test('quản trị ghi mọi thứ', () {
      expect(cloudLevelCanWrite('admin', 'spaceSettings'), isTrue);
      expect(cloudLevelCanWrite('admin', 'tasks'), isTrue);
    });
    test('thành viên: không spaceSettings, không members', () {
      expect(cloudLevelCanWrite('member', 'spaceSettings'), isFalse);
      expect(cloudLevelCanWrite('member', 'members'), isFalse);
      expect(cloudLevelCanWrite('member', 'tasks'), isTrue);
      expect(cloudLevelCanWrite('member', 'medTakes'), isTrue);
    });
    test('ông bà: chỉ medTakes, familyMessages, eventRsvps', () {
      for (final c in ['medTakes', 'familyMessages', 'eventRsvps']) {
        expect(cloudLevelCanWrite('senior', c), isTrue, reason: c);
      }
      for (final c in ['tasks', 'shoppingList', 'spaceSettings', 'members']) {
        expect(cloudLevelCanWrite('senior', c), isFalse, reason: c);
      }
    });
    test('chưa biết mức: không chặn', () {
      expect(cloudLevelCanWrite(null, 'spaceSettings'), isTrue);
    });
  });

  group('SyncEngine lọc theo quyền', () {
    late MemoryBackend backend;
    late FamilyHubState state;
    late _RecordingRemote remote;
    late SyncEngine engine;

    Future<void> startAs(
      String level, {
      void Function(FamilyHubState)? beforeBind,
    }) async {
      backend = MemoryBackend();
      final store = MemoryKeyValueStore();
      state = FamilyHubState(storage: store);
      state.completeOnboardingCreateNew(
          fullName: 'Người A', familyName: 'Nhà Thử');
      beforeBind?.call(state);
      state.bindCloudIdentity(
        uid: 'u1',
        personId: 'p1',
        level: SpaceAccessLevel.member,
        familyId: _family,
        cloudLevel: level,
      );
      remote = _RecordingRemote(MemoryRemoteStore.client(backend, 'A'));
      engine = SyncEngine(
          state: state, remote: remote, local: store, deviceId: 'A');
      await engine.start(familyId: _family);
      await _settle();
    }

    tearDown(() async => engine.stop());

    bool? vehiclesOn() => state
        .spaceSettings(AppSpace.family)
        .enabledModules[OptionalModule.vehicles];

    test('thành viên: đổi cài đặt Gia đình không gửi, việc nhà vẫn gửi',
        () async {
      await startAs('member');
      expect(remote.sentCollections, isNot(contains('spaceSettings')));
      final next = !(vehiclesOn() ?? false);
      final cur = state.spaceSettings(AppSpace.family);
      state.updateSpaceSettings(
        cur.copyWith(
          enabledModules: Map<OptionalModule, bool>.from(cur.enabledModules)
            ..[OptionalModule.vehicles] = next,
        ),
      );
      state.addTask(_task('t1'));
      await engine.flush();
      await _settle();
      expect(remote.sentCollections, contains('tasks'));
      expect(remote.sentCollections, isNot(contains('spaceSettings')));
      expect(await remote.fetchAll('families/$_family/spaceSettings'),
          isEmpty);
      // Vẫn còn trên máy.
      expect(vehiclesOn(), next);
      expect(engine.status.value, SyncStatus.synced);

      // Gửi lại không sinh thao tác nào cho phần bị lọc.
      final n = remote.batches.length;
      await engine.flush();
      await _settle();
      expect(remote.batches.length, n);
    });

    test('quản trị: cài đặt Gia đình được gửi', () async {
      await startAs('admin');
      expect(remote.sentCollections, contains('spaceSettings'));
    });

    test('ông bà: chỉ gửi tin nhắn, không gửi việc nhà hay cài đặt',
        () async {
      await startAs('senior', beforeBind: (s) {
        s.addTask(_task('t2'));
      });
      expect(remote.sentCollections,
          everyElement(isIn(seniorWritableCollections)));
      remote.batches.clear();
      state.addTask(_task('t_blocked'));
      final cur = state.spaceSettings(AppSpace.family);
      state.updateSpaceSettings(
        cur.copyWith(
          enabledModules: Map<OptionalModule, bool>.from(cur.enabledModules)
            ..[OptionalModule.vehicles] = !(vehiclesOn() ?? false),
        ),
      );
      state.sendFamilyMessage(
          channel: MessageChannelType.familyChat, content: 'Ông chào cả nhà');
      await engine.flush();
      await _settle();
      expect(remote.sentCollections, {'familyMessages'});
      expect(state.tasks.map((t) => t.id), contains('t2'));
      expect(state.tasks.map((t) => t.id), isNot(contains('t_blocked')));
      expect(await remote.fetchAll('families/$_family/tasks'), isEmpty);
      expect(await remote.fetchAll('families/$_family/spaceSettings'),
          isEmpty);
    });

    test('server từ chối vì thiếu quyền: báo lỗi, không tự thử lại',
        () async {
      await startAs('member');
      remote.denyAll = true;
      final before = remote.attempts;
      state.addTask(_task('t3'));
      await _settle(); // để sự kiện đổi trên máy tới bộ đồng bộ trước
      await engine.flush();
      await _settle();
      expect(engine.status.value, SyncStatus.error);
      expect(remote.attempts, before + 1);
      // Chờ quá thời gian gom (800 ms): không có lần gửi nào nữa.
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      await _settle();
      expect(remote.attempts, before + 1);

      // Lần đổi sau trên máy thì thử lại.
      remote.denyAll = false;
      state.addTask(_task('t4'));
      await engine.flush();
      await _settle();
      expect(engine.status.value, SyncStatus.synced);
      final tasks = await remote.fetchAll('families/$_family/tasks');
      expect(tasks.keys, containsAll(['t3', 't4']));
    });

    test('lỗi đến muộn (sau khi coi là đã gửi): trạng thái lỗi', () async {
      await startAs('member');
      expect(engine.status.value, SyncStatus.synced);
      engine.reportLateError(const RemotePermissionException());
      expect(engine.status.value, SyncStatus.error);
    });
  });
}
