import 'dart:async';

import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

const _family = 'F1';
const _base = 'families/$_family';

/// Server mất mạng được. [firestoreLike]: giống Firestore có lưu tạm
/// offline (cùng kiểu với sync_resilience_test): mất mạng thì lô ghi được
/// xếp hàng trên máy, có mạng thì gửi; không thì nem RemoteOfflineException.
class _QueueRemote implements RemoteStore {
  _QueueRemote(this._inner);
  final MemoryRemoteStore _inner;

  bool get offline => _inner.offline;
  set offline(bool v) {
    _inner.offline = v;
    if (!v && firestoreLike) {
      for (final ops in queued) {
        _inner.apply(ops, deviceId: _queuedBy);
        batches.add(ops);
      }
      queued.clear();
    }
  }

  bool firestoreLike = false;
  final List<List<RemoteOp>> queued = [];
  String _queuedBy = '';
  final List<List<RemoteOp>> batches = [];

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    if (offline && firestoreLike) {
      queued.add(ops);
      _queuedBy = deviceId;
      return;
    }
    await _inner.apply(ops, deviceId: deviceId);
    batches.add(ops);
  }

  @override
  Stream<List<RemoteChange>> watch(String collectionPath) =>
      _inner.watch(collectionPath);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(String path,
      {bool serverOnly = false}) {
    if (offline && firestoreLike && !serverOnly) return Future.value({});
    return _inner.fetchAll(path, serverOnly: serverOnly);
  }

  @override
  Future<Map<String, dynamic>?> getDoc(String path, String id) =>
      _inner.getDoc(path, id);
}

class _Device {
  _Device(this.id, this.backend);
  final String id;
  final MemoryBackend backend;
  final LocalKeyValueStore store = MemoryKeyValueStore();
  late FamilyHubState state;
  late _QueueRemote remote;
  late SyncEngine engine;

  void _wire() {
    remote = _QueueRemote(MemoryRemoteStore.client(backend, id));
    engine = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
      pullRetryInterval: const Duration(milliseconds: 50),
    );
  }

  void createFresh() {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
        fullName: 'Người $id', familyName: 'Nhà Thử');
    _wire();
  }

  Future<void> reopen() async {
    state = FamilyHubState(storage: store);
    await state.loadFromStorage();
    _wire();
  }

  Future<void> start() => engine.start(familyId: _family);

  Future<void> close() async {
    await engine.stop();
    await state.flushPersistence();
    state.dispose();
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

HouseholdTask _task(String id) =>
    HouseholdTask(id: id, title: 'Việc $id', assignee: '', dueDate: '');

Iterable<String> _taskIds(FamilyHubState s) => s.tasks.map((t) => t.id);

Iterable<String> _opIds(List<List<RemoteOp>> batches) => [
      for (final b in batches)
        for (final op in b) op.id,
    ];

void main() {
  late MemoryBackend backend;
  late _Device a;
  late _Device b;

  setUp(() async {
    backend = MemoryBackend();
    a = _Device('A', backend)..createFresh();
    await a.start();
    await _settle();
    b = _Device('B', backend)..createFresh();
    await b.start();
    await _settle();
  });

  tearDown(() async {
    await a.engine.stop();
    await b.engine.stop();
  });

  test('mở app lúc mất mạng có shadow cũ: sửa rồi có mạng thì máy kia nhận',
      () async {
    await a.close();
    await a.reopen();
    a.remote.firestoreLike = true;
    a.remote.offline = true;
    await a.start();
    await _settle();
    expect(a.engine.status.value, SyncStatus.offline);

    a.state.addTask(_task('ta'));
    await a.engine.flush();
    await _settle();
    // Gửi ngay (xếp hàng trên máy), không chờ tải được từ server.
    expect(_opIds(a.remote.queued), ['ta']);

    a.remote.offline = false;
    await a.engine.flush();
    await _settle();

    expect(_taskIds(b.state), contains('ta'));
    final server = await b.remote.fetchAll('$_base/tasks');
    expect(server.keys, contains('ta'));
    for (final batch in a.remote.batches) {
      expect(batch.whereType<DeleteOp>(), isEmpty);
    }
  });

  test('mở app lúc mất mạng, sửa, đăng xuất: thao tác thêm việc đã xếp hàng',
      () async {
    await a.close();
    await a.reopen();
    a.remote.firestoreLike = true;
    a.remote.offline = true;
    await a.start();
    await _settle();

    a.state.addTask(_task('ta'));
    final cloud =
        CloudFamilyService(remote: a.remote, state: a.state, sync: a.engine);
    await cloud.signOutAndClear();
    await _settle();
    expect(_taskIds(a.state), isNot(contains('ta')));
    expect(_opIds(a.remote.queued), ['ta']);
    for (final batch in a.remote.queued) {
      expect(batch.whereType<DeleteOp>(), isEmpty);
    }

    final ops = backend.opsApplied;
    a.remote.offline = false;
    await _settle();
    expect(backend.opsApplied, ops + 1);
    expect(_taskIds(b.state), contains('ta'));
  });

  test('route chưa có trong shadow đã lưu: chờ tải đầu rồi mới gửi',
      () async {
    await a.close();
    final saved = await a.store.readJson('sync_shadow_$_family');
    expect(saved, isNotNull);
    expect(saved!.containsKey('tasks'), isTrue);
    saved.remove('tasks');
    await a.store.writeJson('sync_shadow_$_family', saved);
    await a.reopen();
    a.remote.firestoreLike = true;
    a.remote.offline = true;
    await a.start();
    await _settle();

    a.state.addTask(_task('ta'));
    await a.engine.flush();
    await _settle();
    expect(_opIds(a.remote.queued), isNot(contains('ta')));

    a.remote.offline = false;
    await a.engine.flush();
    await _settle();
    expect(_taskIds(b.state), contains('ta'));
  });

  test('chưa từng có shadow (máy mới) thì vẫn chờ tải đầu rồi mới gửi',
      () async {
    final c = _Device('C', backend)..createFresh();
    c.remote.firestoreLike = true;
    c.remote.offline = true;
    final ops = backend.opsApplied;
    await c.start();
    await _settle();
    c.state.addTask(_task('tc'));
    await c.engine.flush();
    await _settle();
    expect(c.remote.queued, isEmpty);
    expect(c.remote.batches, isEmpty);
    expect(backend.opsApplied, ops);

    c.remote.offline = false;
    await c.engine.flush();
    await _settle();
    expect(c.engine.status.value, SyncStatus.synced);
    expect(_taskIds(b.state), contains('tc'));
    await c.engine.stop();
  });
}
