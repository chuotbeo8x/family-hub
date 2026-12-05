import 'dart:async';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

const _family = 'F1';
const _base = 'families/$_family';

/// Server điều khiển được: mất mạng (kể cả đọc), lô lỗi ở lần thứ n,
/// watch lỗi vài lần đầu.
class _ControlRemote implements RemoteStore {
  _ControlRemote(this._inner);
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

  /// Giống Firestore có lưu tạm offline: mất mạng thì đọc thường trả bộ
  /// nhớ đệm (ở đây: trống), lô ghi được xếp hàng và gửi khi có mạng.
  bool firestoreLike = false;
  final List<List<RemoteOp>> queued = [];
  String _queuedBy = '';

  final List<List<RemoteOp>> batches = [];
  int applyCalls = 0;

  /// Lần gọi apply thứ mấy (đếm từ 1) thì nem lỗi mất mạng.
  int? failOnApplyCall;

  /// Số lần watch còn lỗi, theo collection path.
  final Map<String, int> watchErrors = {};
  final Map<String, int> watchCalls = {};

  final List<bool> fetchServerOnly = [];

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    applyCalls++;
    if (failOnApplyCall == applyCalls) throw const RemoteOfflineException();
    if (offline && firestoreLike) {
      queued.add(ops);
      _queuedBy = deviceId;
      return;
    }
    await _inner.apply(ops, deviceId: deviceId);
    batches.add(ops);
    afterApply?.call();
  }

  /// Gọi sau mỗi lô gửi xong (giả lập Firestore báo lô quá hạn chờ).
  void Function()? afterApply;

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) {
    watchCalls[collectionPath] = (watchCalls[collectionPath] ?? 0) + 1;
    final left = watchErrors[collectionPath] ?? 0;
    if (left > 0) {
      watchErrors[collectionPath] = left - 1;
      return Stream.error(StateError('watch lỗi'));
    }
    final c = StreamController<List<RemoteChange>>();
    final sub = _inner.watch(collectionPath, filter: filter).listen(c.add);
    c.onCancel = sub.cancel;
    live[collectionPath] = c;
    return c.stream;
  }

  /// Lượt nghe đang mở theo collection path: test đẩy lỗi vào được.
  final Map<String, StreamController<List<RemoteChange>>> live = {};

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String path, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) {
    fetchServerOnly.add(serverOnly);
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
  late _ControlRemote remote;
  late SyncEngine engine;

  void _wire({Duration watchRetryBase = const Duration(milliseconds: 10)}) {
    remote = _ControlRemote(MemoryRemoteStore.client(backend, id));
    engine = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
      pullRetryInterval: const Duration(milliseconds: 50),
      watchRetryBase: watchRetryBase,
    );
  }

  void createFresh({Duration? watchRetryBase}) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
        fullName: 'Người $id', familyName: 'Nhà Thử');
    watchRetryBase == null ? _wire() : _wire(watchRetryBase: watchRetryBase);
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

Future<void> _wait(int ms) async {
  await Future<void>.delayed(Duration(milliseconds: ms));
  await _settle();
}

HouseholdTask _task(String id) =>
    HouseholdTask(id: id, title: 'Việc $id', assignee: '', dueDate: '');

Iterable<String> _taskIds(FamilyHubState s) => s.tasks.map((t) => t.id);

void main() {
  late MemoryBackend backend;
  late _Device a;
  late _Device b;

  setUp(() async {
    backend = MemoryBackend();
    a = _Device('A', backend)..createFresh();
    await a.start();
    await _settle();
  });

  tearDown(() async {
    await a.engine.stop();
    try {
      await b.engine.stop();
    } catch (_) {}
  });

  group('Tải về lúc mở máy không tin bộ nhớ đệm', () {
    test('tải về lúc khởi động đòi đọc từ server', () async {
      expect(a.remote.fetchServerOnly, isNotEmpty);
      expect(a.remote.fetchServerOnly.every((s) => s), isTrue);
    });

    test(
        'mất mạng lúc mở lại: lúc mở không gửi gì, dữ liệu trên máy còn '
        'nguyên; sửa thì chỉ xếp hàng đúng phần sửa; có mạng thì tự tải, '
        'khớp nhau, không xoá gì', () async {
      b = _Device('B', backend)..createFresh();
      await b.start();
      await _settle();
      b.state.addTask(_task('tb'));
      await b.engine.flush();
      await _settle();
      await b.close();

      a.state.addTask(_task('ta'));
      await a.engine.flush();
      await _settle();

      await b.reopen();
      b.remote.firestoreLike = true;
      b.remote.offline = true;
      final ops = backend.opsApplied;
      await b.start();
      await _settle();
      expect(b.engine.status.value, SyncStatus.offline);
      expect(backend.opsApplied, ops);
      expect(_taskIds(b.state), contains('tb'));

      // Sửa trên máy lúc mất mạng: có shadow đã lưu nên so với nó, chỉ
      // xếp hàng đúng phần sửa (thêm tc), không xoá gì; chưa tới server.
      b.state.addTask(_task('tc'));
      await b.engine.flush();
      a.state.addTask(_task('ta2'));
      await a.engine.flush();
      final ops2 = backend.opsApplied;
      await _wait(120);
      expect(backend.opsApplied, ops2);
      expect(b.remote.batches, isEmpty);
      expect(b.remote.queued, hasLength(1));
      expect(b.remote.queued.single.map((op) => (op.runtimeType, op.id)),
          [(UpsertOp, 'tc')]);
      expect(b.engine.status.value, SyncStatus.offline);
      expect(_taskIds(b.state), containsAll(['tb', 'tc']));

      // Có mạng: lần thử lại theo giờ tải về rồi mới gửi.
      b.remote.offline = false;
      await _wait(120);
      expect(b.engine.status.value, SyncStatus.synced);
      expect(_taskIds(b.state), containsAll(['ta', 'ta2', 'tb', 'tc']));
      expect(_taskIds(a.state), containsAll(['ta', 'ta2', 'tb', 'tc']));
      final server = await a.remote.fetchAll('$_base/tasks');
      expect(server.keys, containsAll(['ta', 'ta2', 'tb', 'tc']));
      for (final batch in b.remote.batches) {
        expect(batch.whereType<DeleteOp>(), isEmpty);
      }
    });

    test('vào nhà mà mất mạng trước khi tải: không đè spaceSettings/mealSlots',
        () async {
      Future<Map<String, dynamic>?> doc(String coll) =>
          a.remote.getDoc('$_base/$coll', 'value');
      expect((await doc('spaceSettings'))?['_by'], 'A');
      expect((await doc('mealSlots'))?['_by'], 'A');

      b = _Device('B', backend)..createFresh();
      b.remote.firestoreLike = true;
      b.remote.offline = true;
      final ops = backend.opsApplied;
      await b.start();
      await _settle();
      await b.engine.flush();
      expect(b.remote.queued, isEmpty);

      b.remote.offline = false;
      expect(backend.opsApplied, ops);
      // Thử lại khi có sự kiện từ server.
      a.state.addTask(_task('ta'));
      await a.engine.flush();
      await _wait(20);
      expect(b.engine.status.value, SyncStatus.synced);
      expect((await doc('spaceSettings'))?['_by'], 'A');
      expect((await doc('mealSlots'))?['_by'], 'A');
      expect(_taskIds(b.state), contains('ta'));
    });
  });

  test('bản ghi "của máy này" mà máy và shadow đều không có: thêm vào, '
      'không xoá trên server', () async {
    // Ví dụ: cài lại app hoặc vào lại nhà, cùng mã máy.
    final ghost = MemoryRemoteStore.client(backend, 'A');
    await ghost.apply([
      UpsertOp('$_base/tasks', 'tx', _task('tx').toJson()),
    ], deviceId: 'A');
    await _settle();
    expect(_taskIds(a.state), contains('tx'));
    await _wait(900); // quá thời gian gom
    await a.engine.flush();
    await _settle();
    expect((await a.remote.fetchAll('$_base/tasks')).keys, contains('tx'));
  });

  group('watch lỗi', () {
    test('watch lỗi thì nghe lại (chờ tăng dần) và vẫn nhận thay đổi',
        () async {
      b = _Device('B', backend)..createFresh();
      b.remote.watchErrors['$_base/tasks'] = 2;
      await b.start();
      await _wait(100);
      expect(b.remote.watchCalls['$_base/tasks'], 3);
      a.state.addTask(_task('ta'));
      await a.engine.flush();
      await _settle();
      expect(_taskIds(b.state), contains('ta'));
    });

    test('dừng thì không nghe lại', () async {
      b = _Device('B', backend)
        ..createFresh(watchRetryBase: const Duration(milliseconds: 100));
      b.remote.watchErrors['$_base/tasks'] = 5;
      await b.start();
      await _settle();
      await b.engine.stop();
      final calls = b.remote.watchCalls['$_base/tasks'];
      await _wait(400);
      expect(b.remote.watchCalls['$_base/tasks'], calls);
    });

    test('tải về thành công thì nghe lại ngay các watch đã chết', () async {
      b = _Device('B', backend)
        ..createFresh(watchRetryBase: const Duration(hours: 1));
      b.remote.watchErrors['$_base/tasks'] = 1;
      b.remote.offline = true;
      await b.start();
      await _settle();
      b.remote.offline = false;
      await _wait(120); // lần thử lại theo giờ
      expect(b.engine.status.value, SyncStatus.synced);
      expect(b.remote.watchCalls['$_base/tasks'], 2);
      a.state.addTask(_task('ta'));
      await a.engine.flush();
      await _settle();
      expect(_taskIds(b.state), contains('ta'));
    });
  });

  group('trạng thái đồng bộ', () {
    test('lô quá hạn chờ (xếp hàng trên máy): báo chờ mạng, không "đã đồng bộ"',
        () async {
      a.remote.afterApply = a.engine.reportQueued;
      a.state.addTask(_task('tq'));
      await a.engine.flush();
      await _settle();
      expect(a.engine.status.value, SyncStatus.offline);
      // Không còn gì để gửi mà lô vẫn chờ: vẫn báo chờ mạng.
      await a.engine.flush();
      expect(a.engine.status.value, SyncStatus.offline);

      a.remote.afterApply = null;
      a.engine.reportLateDone();
      expect(a.engine.status.value, SyncStatus.synced);
    });

    test('watch lỗi rồi nghe lại được: trạng thái hết báo lỗi', () async {
      b = _Device('B', backend)
        ..createFresh(watchRetryBase: const Duration(milliseconds: 30));
      await b.start();
      await _settle();
      expect(b.engine.status.value, SyncStatus.synced);
      b.remote.live['$_base/tasks']!.addError(StateError('mất kết nối'));
      await _settle();
      expect(b.engine.status.value, SyncStatus.error);
      await _wait(60); // nghe lại
      expect(b.remote.watchCalls['$_base/tasks'], 2);
      expect(b.engine.status.value, SyncStatus.error);
      a.state.addTask(_task('ta'));
      await a.engine.flush();
      await _settle();
      expect(_taskIds(b.state), contains('ta'));
      expect(b.engine.status.value, SyncStatus.synced);
    });
  });

  group('chia lô', () {
    test('mỗi lô tối đa 400 thao tác, gửi đủ', () async {
      for (var i = 0; i < 450; i++) {
        a.state.addTask(_task('k$i'));
      }
      a.remote.batches.clear();
      await a.engine.flush();
      await _settle();
      expect(a.remote.batches.length, greaterThan(1));
      expect(a.remote.batches.every((b) => b.length <= 400), isTrue);
      final server = await a.remote.fetchAll('$_base/tasks');
      expect(server.keys, containsAll([for (var i = 0; i < 450; i++) 'k$i']));
      expect(a.engine.status.value, SyncStatus.synced);
    });

    test('lô giữa chừng lỗi: phần đã gửi không gửi lại', () async {
      a.state.addShoppingText('Cà chua');
      for (var i = 0; i < 450; i++) {
        a.state.addTask(_task('k$i'));
      }
      a.remote.batches.clear();
      a.remote.failOnApplyCall = a.remote.applyCalls + 2;
      await a.engine.flush();
      expect(a.engine.status.value, SyncStatus.offline);
      expect(a.remote.batches.length, 1);
      final first =
          a.remote.batches.single.map((o) => o.path.split('/').last).toSet();
      expect(first, contains('shoppingList'));

      a.remote.batches.clear();
      await a.engine.flush();
      await _settle();
      final resent = {
        for (final b in a.remote.batches)
          for (final o in b) o.path.split('/').last
      };
      expect(resent, isNot(contains('shoppingList')));
      expect(resent, contains('tasks'));
      final server = await a.remote.fetchAll('$_base/tasks');
      expect(server.length, greaterThanOrEqualTo(450));
    });
  });
}
