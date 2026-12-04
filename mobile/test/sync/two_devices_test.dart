import 'dart:convert';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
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
}
