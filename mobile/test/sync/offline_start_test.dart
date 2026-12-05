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
    if (!v && firestoreLike && !deferFlush) {
      for (final ops in queued) {
        _inner.apply(ops, deviceId: _queuedBy);
        batches.add(ops);
        onLateDone?.call();
      }
      queued.clear();
    }
  }

  bool firestoreLike = false;
  bool deferFlush = false;
  bool failPermission = false;
  void Function()? onQueued;
  void Function()? onLateDone;
  final List<List<RemoteOp>> queued = [];
  String _queuedBy = '';
  final List<List<RemoteOp>> batches = [];

  Future<void> flushQueued() async {
    final pending = [...queued];
    queued.clear();
    for (final ops in pending) {
      await _inner.apply(ops, deviceId: _queuedBy);
      batches.add(ops);
      onLateDone?.call();
    }
  }

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    if (offline && firestoreLike) {
      queued.add(ops);
      _queuedBy = deviceId;
      onQueued?.call();
      return;
    }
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
  }) {
    if (failPermission) {
      return Future.error(const RemotePermissionException());
    }
    if (offline && firestoreLike && !serverOnly) return Future.value({});
    return _inner.fetchAll(path, serverOnly: serverOnly, filter: filter);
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
    remote.onQueued = engine.reportQueued;
    remote.onLateDone = engine.reportLateDone;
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
    expect(a.state.needsOnboarding, isTrue);
    expect(a.state.isCloudBound, isFalse);
    expect(await a.store.readJson(FamilyHubState.storageKey), isNull);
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

  test('lỗi tải không phải mất mạng không bị che thành offline', () async {
    await a.close();
    await a.reopen();
    a.remote.failPermission = true;
    await a.start();
    await _settle();
    expect(a.engine.status.value, SyncStatus.error);

    a.state.addTask(_task('ta'));
    await a.engine.flush();
    await _settle();
    expect(a.engine.status.value, SyncStatus.error);
    expect(a.remote.batches, isEmpty);
    expect(a.remote.queued, isEmpty);
  });

  test(
      'có lô đang xếp hàng chưa lên server: tải lại chờ lô xong, không ghi đè sửa đổi trên máy',
      () async {
    a.state.addTask(const HouseholdTask(
      id: 't1',
      title: 'Tiêu đề cũ',
      assignee: '',
      dueDate: '',
    ));
    await a.engine.flush();
    await _settle();

    await a.close();
    await a.reopen();
    a.remote.firestoreLike = true;
    a.remote.deferFlush = true;
    a.remote.offline = true;
    await a.start();
    await _settle();

    final old = a.state.tasks.firstWhere((t) => t.id == 't1');
    a.state.updateTask(old.copyWith(title: 'Tiêu đề mới'));
    await a.engine.flush();
    await _settle();
    expect(_opIds(a.remote.queued), ['t1']);
    expect(a.engine.status.value, SyncStatus.offline);

    // Mạng mở lại cho fetchAll nhưng lô xếp hàng chưa đẩy lên server:
    // _pull phải hoãn, không lấy 'Tiêu đề cũ' từ server đè lên máy.
    a.remote.offline = false;
    await a.engine.flush();
    await _settle();
    expect(a.state.tasks.firstWhere((t) => t.id == 't1').title, 'Tiêu đề mới');
    expect(a.engine.status.value, SyncStatus.offline);

    // Lô xếp hàng hoàn tất lên server -> engine tự tải và chuyển synced.
    await a.remote.flushQueued();
    await _settle();
    expect(a.state.tasks.firstWhere((t) => t.id == 't1').title, 'Tiêu đề mới');
    expect(b.state.tasks.firstWhere((t) => t.id == 't1').title, 'Tiêu đề mới');
    expect(a.engine.status.value, SyncStatus.synced);
  });
}
