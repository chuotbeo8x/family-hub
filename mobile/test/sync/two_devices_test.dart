import 'dart:async';
import 'dart:convert';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:flutter_test/flutter_test.dart';

const _family = 'F1';

/// Một máy: dữ liệu thật trống, kho trên máy riêng, nối chung một server.
class _Device {
  _Device(this.id, this.backend, {LocalKeyValueStore? store})
      : store = store ?? MemoryKeyValueStore();

  final String id;
  final MemoryBackend backend;
  final LocalKeyValueStore store;
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine engine;

  void _wire() {
    remote = MemoryRemoteStore.client(backend, id);
    engine =
        SyncEngine(state: state, remote: remote, local: store, deviceId: id);
  }

  /// Máy mới: tạo gia đình trống.
  void createFresh() {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
        fullName: 'Người $id', familyName: 'Nhà Thử');
    _wire();
  }

  /// Mở lại app: đọc dữ liệu đã lưu trong cùng kho.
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

/// Kho trên máy không phải MemoryKeyValueStore: FamilyHubState khi đó
/// chờ 300 ms mới lưu, giống SQLite thật.
class _DebouncedStore implements LocalKeyValueStore {
  final _inner = MemoryKeyValueStore();
  @override
  Future<Map<String, dynamic>?> readJson(String key) => _inner.readJson(key);
  @override
  Future<void> writeJson(String key, Map<String, dynamic> data) =>
      _inner.writeJson(key, data);
  @override
  Future<void> deleteKey(String key) => _inner.deleteKey(key);
}

/// Kho trên máy có thể chặn việc ghi dữ liệu app (không chặn shadow).
class _GatedStore implements LocalKeyValueStore {
  final _inner = MemoryKeyValueStore();
  Completer<void>? gate;
  @override
  Future<Map<String, dynamic>?> readJson(String key) => _inner.readJson(key);
  @override
  Future<void> writeJson(String key, Map<String, dynamic> data) async {
    if (!key.startsWith('sync_shadow_')) await gate?.future;
    await _inner.writeJson(key, data);
  }

  @override
  Future<void> deleteKey(String key) => _inner.deleteKey(key);
}

/// Server có thể làm lỗi fetchAll (lỗi không phải mất mạng).
class _FlakyRemote implements RemoteStore {
  _FlakyRemote(this._inner);
  final MemoryRemoteStore _inner;
  bool failFetch = false;
  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) =>
      _inner.apply(ops, deviceId: deviceId);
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
  }) async {
    if (failFetch) throw StateError('server lỗi');
    return _inner.fetchAll(path, serverOnly: serverOnly, filter: filter);
  }

  @override
  Future<Map<String, dynamic>?> getDoc(String path, String id) =>
      _inner.getDoc(path, id);
}

/// Cho các sự kiện từ server tới hết các máy.
Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

HouseholdTask _task(String id, String title) => HouseholdTask(
      id: id,
      title: title,
      assignee: '',
      dueDate: '',
    );

HouseholdTask _taskOf(FamilyHubState s, String id) =>
    s.tasks.singleWhere((t) => t.id == id);

void main() {
  late MemoryBackend backend;
  late _Device a;
  late _Device b;

  setUp(() async {
    backend = MemoryBackend();
    a = _Device('A', backend)..createFresh();
    b = _Device('B', backend)..createFresh();
    await a.start();
    await b.start();
    await _settle();
  });

  tearDown(() async {
    await a.engine.stop();
    await b.engine.stop();
  });

  test('Thêm: A thêm đồ cần mua thì B thấy', () async {
    a.state.addShoppingText('Cà chua 1kg');
    await a.engine.flush();
    await _settle();
    expect(
        b.state.shoppingList.map((s) => s.name).join(' '), contains('Cà chua'));
    expect(a.engine.status.value, SyncStatus.synced);
    expect(a.engine.lastSyncedAt, isNotNull);
  });

  test('Sửa hai mục khác nhau cùng lúc: cả hai máy có cả hai thay đổi',
      () async {
    a.state.addTask(_task('t1', 'Rửa bát'));
    a.state.addTask(_task('t2', 'Quét nhà'));
    await a.engine.flush();
    await _settle();
    expect(b.state.tasks.map((t) => t.id), containsAll(['t1', 't2']));

    a.state.updateTask(_taskOf(a.state, 't1').copyWith(title: 'Rửa bát (A)'));
    b.state.updateTask(_taskOf(b.state, 't2').copyWith(title: 'Quét nhà (B)'));
    await Future.wait([a.engine.flush(), b.engine.flush()]);
    await _settle();

    for (final d in [a, b]) {
      expect(_taskOf(d.state, 't1').title, 'Rửa bát (A)', reason: d.id);
      expect(_taskOf(d.state, 't2').title, 'Quét nhà (B)', reason: d.id);
    }
  });

  test('Sửa cùng một mục: hai máy cùng một tên, chỉ một bản ghi', () async {
    a.state.addTask(_task('t1', 'Đổ rác'));
    await a.engine.flush();
    await _settle();

    a.state.updateTask(_taskOf(a.state, 't1').copyWith(title: 'Tên của A'));
    b.state.updateTask(_taskOf(b.state, 't1').copyWith(title: 'Tên của B'));
    await a.engine.flush();
    await b.engine.flush();
    await _settle();
    // Vòng gửi tự động sau khi nhận (thay cho chờ 800 ms).
    await a.engine.flush();
    await b.engine.flush();
    await _settle();

    expect(a.state.tasks.where((t) => t.id == 't1'), hasLength(1));
    expect(b.state.tasks.where((t) => t.id == 't1'), hasLength(1));
    expect(_taskOf(a.state, 't1').title, _taskOf(b.state, 't1').title);
  });

  test('Sửa cùng một mục, gửi cùng lúc: vẫn hội tụ', () async {
    a.state.addTask(_task('t1', 'Đổ rác'));
    await a.engine.flush();
    await _settle();

    a.state.updateTask(_taskOf(a.state, 't1').copyWith(title: 'Tên của A'));
    b.state.updateTask(_taskOf(b.state, 't1').copyWith(title: 'Tên của B'));
    await Future.wait([a.engine.flush(), b.engine.flush()]);
    await _settle();
    await Future.wait([a.engine.flush(), b.engine.flush()]);
    await _settle();

    expect(a.state.tasks.where((t) => t.id == 't1'), hasLength(1));
    expect(b.state.tasks.where((t) => t.id == 't1'), hasLength(1));
    expect(_taskOf(a.state, 't1').title, _taskOf(b.state, 't1').title);
  });

  test('Xoá: A xoá một khoản chi thì B không còn khoản đó', () async {
    a.state.addExpense(const ExpenseRecord(
      id: 'e1',
      title: 'Tiền điện',
      amount: 500000,
      category: 'Hoá đơn',
      isShared: true,
      date: '01/12/2026',
    ));
    await a.engine.flush();
    await _settle();
    expect(b.state.expenses.map((e) => e.id), contains('e1'));

    a.state.removeExpense('e1');
    await a.engine.flush();
    await _settle();
    expect(b.state.expenses.map((e) => e.id), isNot(contains('e1')));
  });

  test('Ô đếm: hai máy mỗi máy uống 1 viên khi mất mạng, còn 8', () async {
    final at = DateTime(2026, 12, 1, 8);
    a.state.setMedicineStock(101, 10, 1, at: at);
    await a.engine.flush();
    await _settle();
    expect(b.state.medicineStockFor(101)?.pillsLeft, 10);

    a.remote.offline = true;
    b.remote.offline = true;
    a.state.setMedicineStock(101, 9, 1, at: at);
    b.state.setMedicineStock(101, 9, 1, at: at);
    await a.engine.flush();
    await b.engine.flush();
    expect(a.engine.status.value, SyncStatus.offline);

    a.remote.offline = false;
    b.remote.offline = false;
    await a.engine.flush();
    await _settle();
    await b.engine.flush();
    await _settle();

    expect(a.state.medicineStockFor(101)?.pillsLeft, 8);
    expect(b.state.medicineStockFor(101)?.pillsLeft, 8);
    expect(a.state.toJson()['medicineStocks'], hasLength(1));
    expect(b.state.toJson()['medicineStocks'], hasLength(1));
  });

  test('Không lặp vòng: B nhận thay đổi của A rồi gửi 0 thao tác', () async {
    // Vừa khởi động xong, hai máy không còn gì để gửi.
    final idle = backend.opsApplied;
    await a.engine.flush();
    await b.engine.flush();
    expect(backend.opsApplied, idle);

    a.state.addShoppingText('Hành lá');
    a.state.addTask(_task('t9', 'Tưới cây'));
    a.state.setMedicineStock(202, 20, 2, at: DateTime(2026, 12, 1));
    await a.engine.flush();
    await _settle();
    final afterA = backend.opsApplied;
    expect(afterA, greaterThan(idle));
    expect(b.state.tasks.map((t) => t.id), contains('t9'));

    await b.engine.flush();
    await _settle();
    expect(backend.opsApplied, afterA);
    await a.engine.flush();
    expect(backend.opsApplied, afterA);
  });

  test('Mất mạng rồi tắt app: mở lại, có mạng thì B thấy việc đó', () async {
    a.state.addTask(_task('old', 'Việc cũ'));
    await a.engine.flush();
    await _settle();
    expect(b.state.tasks.map((t) => t.id), contains('old'));

    a.remote.offline = true;
    a.state.addTask(_task('t_off', 'Gọi thợ sửa điện'));
    a.state.removeTask('old');
    await a.engine.flush();
    expect(a.engine.status.value, SyncStatus.offline);
    await a.close();

    expect(await a.store.readJson('sync_shadow_$_family'), isNotNull);

    await a.reopen();
    await a.start();
    await _settle();

    expect(b.state.tasks.map((t) => t.title), contains('Gọi thợ sửa điện'));
    // Nhờ bản đã gửi lưu trên máy, việc đã xoá lúc mất mạng không sống lại.
    expect(b.state.tasks.map((t) => t.id), isNot(contains('old')));
    expect(a.state.tasks.map((t) => t.id), isNot(contains('old')));
    expect(a.engine.status.value, SyncStatus.synced);
  });

  test('Dữ liệu cá nhân: ghi chú Cá nhân không lên server', () async {
    a.state.addSharedNote('Mật khẩu riêng XYZ', 'chỉ mình tôi',
        spaceOwner: 'PERSONAL');
    a.state.addSharedNote('Wifi cả nhà', 'matkhau123', spaceOwner: 'FAMILY');
    await a.engine.flush();
    await _settle();

    final all = <String, dynamic>{};
    for (final r in syncRoutes.values) {
      all[r.collection] =
          await a.remote.fetchAll('families/$_family/${r.collection}');
    }
    final dump = jsonEncode(all);
    expect(dump, isNot(contains('Mật khẩu riêng XYZ')));
    expect(dump, contains('Wifi cả nhà'));
    expect(b.state.sharedNotes.map((n) => n.title), contains('Wifi cả nhà'));
    expect(b.state.sharedNotes.map((n) => n.title),
        isNot(contains('Mật khẩu riêng XYZ')));
  });

  test('Bản ghi mới từ server chèn lên đầu, bản ghi cũ giữ chỗ', () async {
    b.state.addTask(_task('b1', 'Việc B1'));
    b.state.addTask(_task('b2', 'Việc B2'));
    await b.engine.flush();
    await _settle();
    expect(a.state.tasks.map((t) => t.id).take(2), ['b2', 'b1']);

    a.state.addTask(_task('a1', 'Việc A1'));
    await a.engine.flush();
    await _settle();
    expect(b.state.tasks.map((t) => t.id).take(3), ['a1', 'b2', 'b1']);

    a.state.updateTask(_taskOf(a.state, 'b1').copyWith(title: 'Việc B1 sửa'));
    await a.engine.flush();
    await _settle();
    expect(b.state.tasks.map((t) => t.id).take(3), ['a1', 'b2', 'b1']);
    expect(_taskOf(b.state, 'b1').title, 'Việc B1 sửa');
  });

  test('Cài đặt Gia đình từ máy khác còn nguyên sau khi mở lại app', () async {
    final before = b.state
        .spaceSettings(AppSpace.family)
        .enabledModules[OptionalModule.vehicles];
    final next = !(before ?? false);
    a.state.toggleModule(OptionalModule.vehicles, next, AppSpace.family);
    await a.engine.flush();
    await _settle();
    expect(
        b.state
            .spaceSettings(AppSpace.family)
            .enabledModules[OptionalModule.vehicles],
        next);

    // Bản sao cài đặt trong không gian đang dùng cũng khớp ngay.
    final active = b.state.spacesOfType(AppSpace.family).firstWhere(
        (i) => i.id == b.state.activeSpaceInstanceId(AppSpace.family));
    expect(active.settings.enabledModules[OptionalModule.vehicles], next);

    final ops = backend.opsApplied;
    await b.close();
    await b.reopen();
    await b.start();
    await _settle();
    await b.engine.flush();
    await _settle();

    expect(
        b.state
            .spaceSettings(AppSpace.family)
            .enabledModules[OptionalModule.vehicles],
        next);
    expect(
        a.state
            .spaceSettings(AppSpace.family)
            .enabledModules[OptionalModule.vehicles],
        next);
    expect(backend.opsApplied, ops, reason: 'không gửi lại bản cũ');
  });

  test('Bản ghi hỏng từ server: danh sách trên máy còn nguyên, không xoá',
      () async {
    a.state.addTask(_task('t1', 'Việc tốt'));
    await a.engine.flush();
    await _settle();
    expect(b.state.tasks.map((t) => t.id), contains('t1'));

    // Máy C (phiên bản lỗi) ghi một việc thiếu tên đúng kiểu, cùng lô với
    // một việc tốt.
    final c = MemoryRemoteStore.client(backend, 'C');
    await c.apply([
      UpsertOp(
          'families/$_family/tasks', 't2', _task('t2', 'Việc tốt 2').toJson()),
      const UpsertOp(
          'families/$_family/tasks', 'bad', {'id': 'bad', 'title': 123}),
    ], deviceId: 'C');
    await _settle();

    for (final d in [a, b]) {
      expect(d.state.tasks.map((t) => t.id), containsAll(['t1', 't2']),
          reason: d.id);
      expect(d.state.tasks.map((t) => t.id), isNot(contains('bad')));
    }
    final ops = backend.opsApplied;
    await a.engine.flush();
    await b.engine.flush();
    await _settle();
    expect(backend.opsApplied, ops, reason: 'không có lệnh xoá gửi đi');
    expect((await c.fetchAll('families/$_family/tasks')).keys,
        containsAll(['t1', 't2', 'bad']));

    // Máy mới tải lần đầu khi server đang có bản hỏng.
    final d = _Device('D', backend)..createFresh();
    await d.start();
    await _settle();
    expect(d.state.tasks.map((t) => t.id), containsAll(['t1', 't2']));
    expect(d.state.tasks.map((t) => t.id), isNot(contains('bad')));
    expect(backend.opsApplied, ops);
    expect(d.engine.status.value, SyncStatus.synced);
    await d.engine.stop();
  });

  test('Chế độ dùng thử: không gửi gì, không khởi động được', () async {
    await a.state.enterExploreMode();
    final ops = backend.opsApplied;
    a.state.addShoppingText('Dữ liệu mẫu');
    a.state.addTask(_task('demo', 'Việc mẫu'));
    await a.engine.flush();
    await _settle();
    expect(backend.opsApplied, ops);
    expect(b.state.tasks.map((t) => t.id), isNot(contains('demo')));

    await a.engine.stop();
    expect(() => a.engine.start(familyId: _family), throwsStateError);
  });

  test('Đánh dấu uống thuốc ở A thì B thấy; bỏ đánh dấu cũng sang B', () async {
    await a.state.addMedicineDose(
      title: 'Thuốc huyết áp',
      timeLabel: '08:00',
      dosage: '1 viên',
      memberName: 'Người A',
    );
    await a.engine.flush();
    await _settle();
    final alarmId = a.state.medicineDoses.single.alarmId;
    expect(b.state.medicineDoses.map((d) => d.alarmId), contains(alarmId));

    await a.state.toggleMedicineTaken(alarmId);
    await a.engine.flush();
    await _settle();
    expect(a.state.medTakes, hasLength(1));
    expect(b.state.medTakes.map((m) => m.alarmId), [alarmId]);

    await a.state.toggleMedicineTaken(alarmId);
    expect(a.state.medTakes, isEmpty);
    await a.engine.flush();
    await _settle();
    expect(b.state.medTakes, isEmpty);
  });

  test('stop() khi start() đang chạy: không nghe, không gửi', () async {
    final c = _Device('C', backend)..createFresh();
    c.state.addTask(_task('c1', 'Việc của C'));
    final starting = c.start();
    await c.engine.stop();
    await starting;
    final ops = backend.opsApplied;
    c.state.addTask(_task('c2', 'Việc C sau khi dừng'));
    await c.engine.flush();
    await _settle();
    expect(backend.opsApplied, ops);
    expect(c.engine.status.value, SyncStatus.off);

    // Khởi động lại vẫn chạy đúng (bộ đếm giữ thay đổi không bị lệch):
    // ô đếm không bị trừ hai lần khi bản vọng lại về sớm.
    await c.start();
    await _settle();
    expect(b.state.tasks.map((t) => t.id), containsAll(['c1', 'c2']));
    final at = DateTime(2026, 12, 1);
    c.state.setMedicineStock(303, 10, 1, at: at);
    await c.engine.flush();
    await _settle();
    c.state.setMedicineStock(303, 9, 1, at: at);
    await c.engine.flush();
    await _settle();
    expect(c.state.medicineStockFor(303)?.pillsLeft, 9);
    expect(b.state.medicineStockFor(303)?.pillsLeft, 9);
    await c.engine.stop();
  });

  test('Bản ghi không thuộc Gia đình trên server bị bỏ qua', () async {
    final c = MemoryRemoteStore.client(backend, 'C');
    await c.apply([
      UpsertOp(
          'families/$_family/sharedNotes',
          'n_personal',
          const SharedNote(
            id: 'n_personal',
            title: 'Ghi chú riêng lọt lên',
            content: 'x',
            updatedBy: 'C',
            spaceOwner: 'PERSONAL',
          ).toJson()),
    ], deviceId: 'C');
    await _settle();
    expect(a.state.sharedNotes.map((n) => n.id), isNot(contains('n_personal')));

    final d = _Device('D', backend)..createFresh();
    await d.start();
    await _settle();
    expect(d.state.sharedNotes.map((n) => n.id), isNot(contains('n_personal')));
    await d.engine.stop();
  });

  test('Tắt app ngay sau khi nhận: mở lại không ghi đè máy khác', () async {
    final e = _Device('E', backend, store: _DebouncedStore())..createFresh();
    await e.start();
    await _settle();

    b.state.addTask(_task('k1', 'Bản đầu'));
    await b.engine.flush();
    await _settle();
    b.state.updateTask(_taskOf(b.state, 'k1').copyWith(title: 'Bản mới'));
    await b.engine.flush();
    await _settle();
    expect(_taskOf(e.state, 'k1').title, 'Bản mới');

    // App bị tắt ngay: không kịp chờ 300 ms để lưu.
    e.state.dispose();
    await e.engine.stop();
    await e.reopen();
    await e.start();
    await _settle();
    await e.engine.flush();
    await _settle();

    expect(_taskOf(e.state, 'k1').title, 'Bản mới');
    expect(_taskOf(b.state, 'k1').title, 'Bản mới');
    await e.engine.stop();
  });

  test('stop() lúc start đang lưu: lần start sau tải lỗi thì không gửi hết',
      () async {
    final store = _GatedStore();
    final state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(fullName: 'Người G', familyName: 'Nhà');
    await state.flushPersistence();
    final remote = _FlakyRemote(MemoryRemoteStore.client(backend, 'G'));
    final engine =
        SyncEngine(state: state, remote: remote, local: store, deviceId: 'G');

    store.gate = Completer<void>();
    final starting = engine.start(familyId: _family);
    await _settle(); // start đang chờ lưu dữ liệu app
    await engine.stop();
    store.gate!.complete();
    store.gate = null;
    await starting;
    expect(engine.lastSyncedAt, isNull);
    expect(engine.status.value, SyncStatus.off);

    final ops = backend.opsApplied;
    remote.failFetch = true;
    await engine.start(familyId: _family);
    await engine.flush();
    await _settle();
    expect(backend.opsApplied, ops, reason: 'không gửi so với shadow rỗng');
    expect(engine.status.value, SyncStatus.error);
    await engine.stop();
    state.dispose();
  });

  test('Hoàn tác khi đã gắn nhà: trả lại mục đã xoá, giữ việc của máy khác',
      () async {
    a.state.bindCloudIdentity(
      uid: 'uA',
      personId: 'pA',
      level: SpaceAccessLevel.admin,
      familyId: _family,
    );
    a.state.addTask(_task('t1', 'Rửa bát'));
    a.state.addTask(_task('t2', 'Quét nhà'));
    await a.engine.flush();
    await _settle();
    expect(b.state.tasks.map((t) => t.id), containsAll(['t1', 't2']));

    // A xoá t1 (như deleteWithUndo: chụp trước và sau).
    final before = a.state.takeUndoSnapshot();
    a.state.removeTask('t1');
    final after = a.state.takeUndoSnapshot();
    await a.engine.flush();
    await _settle();
    expect(b.state.tasks.map((t) => t.id), isNot(contains('t1')));

    // Trong lúc đó B thêm đồ cần mua và sửa t2.
    b.state.addShoppingText('Rau muống');
    b.state.updateTask(_taskOf(b.state, 't2').copyWith(title: 'Quét nhà (B)'));
    await b.engine.flush();
    await _settle();
    expect(_taskOf(a.state, 't2').title, 'Quét nhà (B)');

    // A bấm Hoàn tác.
    a.state.restoreUndoSnapshot(before, after: after);
    await a.engine.flush();
    await _settle();
    await b.engine.flush();
    await _settle();

    for (final d in [a, b]) {
      expect(d.state.tasks.map((t) => t.id), contains('t1'), reason: d.id);
      expect(_taskOf(d.state, 't2').title, 'Quét nhà (B)', reason: d.id);
      expect(d.state.shoppingList.map((s) => s.name).join(' '),
          contains('Rau muống'),
          reason: d.id);
    }
    final tasks = await a.remote.fetchAll('families/$_family/tasks');
    expect(tasks.keys, containsAll(['t1', 't2']));
    expect(tasks['t2']!['title'], 'Quét nhà (B)');
    final shopping = await a.remote.fetchAll('families/$_family/shoppingList');
    expect(shopping.values.map((s) => s['name']).join(' '),
        contains('Rau muống'));
  });

  test('Hoàn tác khi chưa gắn nhà: trả lại y nguyên bản chụp trước', () async {
    a.state.addTask(_task('t1', 'Rửa bát'));
    final before = a.state.takeUndoSnapshot();
    a.state.removeTask('t1');
    final after = a.state.takeUndoSnapshot();
    a.state.addShoppingText('Rau muống');
    a.state.restoreUndoSnapshot(before, after: after);
    expect(a.state.tasks.map((t) => t.id), contains('t1'));
    expect(a.state.shoppingList.map((s) => s.name).join(' '),
        isNot(contains('Rau muống')));
  });
}
