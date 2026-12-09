import 'dart:async';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tải phần đổi: mở lại app chỉ đọc các bản ghi đã đổi từ lần trước, còn
/// bản ghi bị xoá thì biết qua sổ xoá (`syncDeletes`).

const _family = 'F1';

class _Clock {
  DateTime now = DateTime.utc(2026, 12, 9, 8);
  DateTime call() => now;
}

/// Giữ các dòng sổ xoá lại tới khi [release]: giả cảnh sổ xoá tới chậm hơn
/// lượt nghe của route.
class _SlowLogRemote extends MemoryRemoteStore {
  _SlowLogRemote(super.backend, super.deviceId) : super.client();

  bool hold = false;
  final _held = <List<RemoteChange>>[];
  final _out = StreamController<List<RemoteChange>>.broadcast();

  void release() {
    hold = false;
    for (final c in _held) {
      _out.add(c);
    }
    _held.clear();
  }

  @override
  Stream<List<RemoteChange>> watchChangedSince(
    String collectionPath, {
    required String? since,
    QueryFilter? filter,
  }) {
    final inner =
        super.watchChangedSince(collectionPath, since: since, filter: filter);
    if (!collectionPath.endsWith('/$syncDeletesCollection')) return inner;
    final sub = inner.listen((c) => hold ? _held.add(c) : _out.add(c));
    return _out.stream.transform(StreamTransformer.fromHandlers(
      handleDone: (sink) {
        sub.cancel();
        sink.close();
      },
    ));
  }
}

class _Device {
  _Device(this.id, this.backend, this.clock, {this.slowLog = false});

  final bool slowLog;

  final String id;
  final MemoryBackend backend;
  final _Clock clock;
  final LocalKeyValueStore store = MemoryKeyValueStore();
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine engine;

  void _wire() {
    remote = slowLog
        ? _SlowLogRemote(backend, id)
        : MemoryRemoteStore.client(backend, id);
    engine = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
      clock: clock.call,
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

HouseholdTask _task(String id, String title) =>
    HouseholdTask(id: id, title: title, assignee: '', dueDate: '');

List<String> _taskIds(FamilyHubState s) => [for (final t in s.tasks) t.id];

void main() {
  late MemoryBackend backend;
  late _Clock clock;
  late _Device a;
  late _Device b;

  setUp(() async {
    clock = _Clock();
    backend = MemoryBackend(clock: clock.call);
    a = _Device('A', backend, clock)..createFresh();
    b = _Device('B', backend, clock)..createFresh();
    await a.start();
    await b.start();
    await _settle();
    for (var i = 0; i < 30; i++) {
      a.state.addTask(_task('t$i', 'Việc $i'));
    }
    await a.engine.flush();
    await _settle();
    expect(_taskIds(b.state), containsAll(['t0', 't29']));
  });

  tearDown(() async {
    await a.engine.stop();
    await b.engine.stop();
  });

  test('mở lại app không có gì đổi: gần như không đọc bản ghi nào', () async {
    await b.close();
    clock.now = clock.now.add(const Duration(hours: 3));
    await b.reopen();
    final before = b.remote.docsRead;
    await b.start();
    await _settle();

    // Chỉ còn danh sách thành viên (đọc hết, vài người) và bản ghi có `_at`
    // đúng bằng mốc; không đọc lại 30 việc.
    expect(b.remote.docsRead - before, lessThan(10));
    expect(b.engine.status.value, SyncStatus.synced);
    expect(_taskIds(b.state), containsAll(['t0', 't29']));
  });

  test('máy kia sửa, thêm và xoá lúc máy này tắt: mở lại thấy đủ', () async {
    await b.close();
    clock.now = clock.now.add(const Duration(minutes: 5));
    a.state.updateTask(
        a.state.tasks.singleWhere((t) => t.id == 't3').copyWith(title: 'Mới'));
    a.state.addTask(_task('tNew', 'Việc mới'));
    a.state.removeTask('t7');
    await a.engine.flush();
    await _settle();

    final log = await a.remote.fetchAll('families/$_family/syncDeletes');
    expect(log.keys, contains(syncDeleteLogId('tasks', 't7')));

    clock.now = clock.now.add(const Duration(hours: 1));
    await b.reopen();
    final before = b.remote.docsRead;
    await b.start();
    await _settle();

    expect(b.state.tasks.singleWhere((t) => t.id == 't3').title, 'Mới');
    expect(_taskIds(b.state), contains('tNew'));
    expect(_taskIds(b.state), isNot(contains('t7')));
    expect(b.remote.docsRead - before, lessThan(15));
  });

  test('máy kia xoá bản ghi cũ lúc máy này đang mở: biết qua sổ xoá', () async {
    // Mở lại để B nghe theo mốc (chỉ bản ghi mới đổi).
    await b.close();
    clock.now = clock.now.add(const Duration(minutes: 1));
    await b.reopen();
    await b.start();
    await _settle();

    clock.now = clock.now.add(const Duration(minutes: 1));
    a.state.removeTask('t1');
    await a.engine.flush();
    await _settle();

    expect(_taskIds(b.state), isNot(contains('t1')));
    expect(_taskIds(b.state), contains('t2'));
  });

  test('quá 7 ngày chưa tải hết: tải hết lại', () async {
    await b.close();
    clock.now = clock.now.add(const Duration(days: 8));
    await b.reopen();
    final before = b.remote.docsRead;
    await b.start();
    await _settle();

    expect(b.remote.docsRead - before, greaterThanOrEqualTo(30));
    expect(_taskIds(b.state), containsAll(['t0', 't29']));
  });

  test('máy này xoá lúc mất mạng rồi gửi sau: máy kia vẫn biết', () async {
    b.remote.offline = true;
    b.state.removeTask('t5');
    await b.engine.flush();
    b.remote.offline = false;
    await b.engine.flush();
    await _settle();

    await a.close();
    clock.now = clock.now.add(const Duration(minutes: 10));
    await a.reopen();
    await a.start();
    await _settle();
    expect(_taskIds(a.state), isNot(contains('t5')));
  });

  test('xoá rồi tạo lại cùng mã, sổ xoá tới muộn: không xoá bản mới', () async {
    final c = _Device('C', backend, clock, slowLog: true);
    c.createFresh();
    await c.start();
    await _settle();
    await c.close();
    clock.now = clock.now.add(const Duration(minutes: 1));
    await c.reopen();
    await c.start();
    await _settle();
    final slow = c.remote as _SlowLogRemote;

    slow.hold = true;
    clock.now = clock.now.add(const Duration(minutes: 1));
    a.state.removeTask('t2');
    await a.engine.flush();
    await _settle();
    a.state.addTask(_task('t2', 'Tạo lại'));
    await a.engine.flush();
    await _settle();
    expect(c.state.tasks.singleWhere((t) => t.id == 't2').title, 'Tạo lại');

    slow.release();
    await _settle();
    expect(c.state.tasks.singleWhere((t) => t.id == 't2').title, 'Tạo lại');
    await c.engine.stop();
  });
}
