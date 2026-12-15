import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// Gói 7: hai máy cùng sửa một mục.

const _family = 'F1';

class _Device {
  _Device(this.id, this.backend);

  final String id;
  final MemoryBackend backend;
  final store = MemoryKeyValueStore();
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine engine;

  void createFresh() {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
        fullName: 'Người $id', familyName: 'Nhà Thử');
    remote = MemoryRemoteStore.client(backend, id);
    engine =
        SyncEngine(state: state, remote: remote, local: store, deviceId: id);
  }

  ExpenseRecord expense(String eid) =>
      state.expenses.singleWhere((e) => e.id == eid);

  bool hasExpense(String eid) => state.expenses.any((e) => e.id == eid);
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

const _bill = ExpenseRecord(
  id: 'e1',
  title: 'Tiền điện',
  amount: 500000,
  category: 'Hoá đơn',
  isShared: true,
  date: '01/12/2026',
);

void main() {
  late MemoryBackend backend;
  late _Device a;
  late _Device b;

  setUp(() async {
    backend = MemoryBackend();
    a = _Device('A', backend)..createFresh();
    b = _Device('B', backend)..createFresh();
    await a.engine.start(familyId: _family);
    await b.engine.start(familyId: _family);
    await _settle();
    a.state.addExpense(_bill);
    await a.engine.flush();
    await _settle();
    expect(b.hasExpense('e1'), isTrue);
  });

  tearDown(() async {
    await a.engine.stop();
    await b.engine.stop();
  });

  test('Sửa hai ô khác nhau: B mất mạng sửa ghi chú, A sửa số tiền, giữ cả hai',
      () async {
    b.remote.offline = true;
    b.state.updateExpense(b.expense('e1').copyWith(note: 'Tháng 11'));
    await b.engine.flush();
    expect(b.engine.status.value, SyncStatus.offline);

    a.state.updateExpense(a.expense('e1').copyWith(amount: 600000));
    await a.engine.flush();
    await _settle();

    expect(b.expense('e1').amount, 600000);
    expect(b.expense('e1').note, 'Tháng 11');
    expect(b.engine.conflicts.value, isEmpty);

    b.remote.offline = false;
    await b.engine.flush();
    await _settle();
    for (final d in [a, b]) {
      expect(d.expense('e1').amount, 600000, reason: d.id);
      expect(d.expense('e1').note, 'Tháng 11', reason: d.id);
    }
  });

  test('Cùng một ô, A sửa sau: lấy số của A, B được báo', () async {
    b.remote.offline = true;
    b.state.updateExpense(b.expense('e1').copyWith(amount: 700000));
    await b.engine.flush();
    await Future<void>.delayed(const Duration(milliseconds: 5));

    a.state.updateExpense(a.expense('e1').copyWith(amount: 600000));
    await a.engine.flush();
    await _settle();

    expect(b.expense('e1').amount, 600000);
    final c = b.engine.conflicts.value.single;
    expect(c.kind, SyncConflictKind.editedElsewhere);
    expect(c.label, 'Tiền điện');
    b.engine.dismissConflict(c);
    expect(b.engine.conflicts.value, isEmpty);

    b.remote.offline = false;
    await b.engine.flush();
    await _settle();
    expect(a.expense('e1').amount, 600000);
  });

  test('Cùng một ô, B chưa kịp gửi: giữ bản của B rồi gửi lên', () async {
    b.state.updateExpense(b.expense('e1').copyWith(amount: 700000));
    a.state.updateExpense(a.expense('e1').copyWith(amount: 600000));
    await a.engine.flush();
    await _settle();

    expect(b.expense('e1').amount, 700000);
    expect(b.engine.conflicts.value, isEmpty);

    await b.engine.flush();
    await _settle();
    expect(a.expense('e1').amount, 700000);
  });

  test('A xoá mục B đang sửa dở: B giữ lại mục và được hỏi', () async {
    b.remote.offline = true;
    b.state.updateExpense(b.expense('e1').copyWith(note: 'Tháng 11'));
    await b.engine.flush();

    a.state.removeExpense('e1');
    await a.engine.flush();
    await _settle();

    expect(b.hasExpense('e1'), isTrue);
    final c = b.engine.conflicts.value.single;
    expect(c.kind, SyncConflictKind.deletedElsewhere);
    expect(c.label, 'Tiền điện');

    // Có mạng lại: chưa chọn thì chưa gửi mục đó lên.
    b.remote.offline = false;
    await b.engine.flush();
    await _settle();
    expect(a.hasExpense('e1'), isFalse);
    expect(b.hasExpense('e1'), isTrue);

    b.engine.keepDeleted(c);
    await b.engine.flush();
    await _settle();
    expect(b.engine.conflicts.value, isEmpty);
    expect(a.hasExpense('e1'), isTrue);
    expect(a.expense('e1').note, 'Tháng 11');
  });

  test('A xoá mục B đang sửa dở, B chọn xoá theo: hai máy đều không còn',
      () async {
    b.remote.offline = true;
    b.state.updateExpense(b.expense('e1').copyWith(note: 'Tháng 11'));
    await b.engine.flush();

    a.state.removeExpense('e1');
    await a.engine.flush();
    await _settle();

    final c = b.engine.conflicts.value.single;
    b.engine.dropDeleted(c);
    expect(b.hasExpense('e1'), isFalse);
    expect(b.engine.conflicts.value, isEmpty);

    b.remote.offline = false;
    await b.engine.flush();
    await _settle();
    expect(a.hasExpense('e1'), isFalse);
    expect(b.hasExpense('e1'), isFalse);
  });

  test('A xoá mục B không sửa: B xoá luôn, không hỏi', () async {
    a.state.removeExpense('e1');
    await a.engine.flush();
    await _settle();
    expect(b.hasExpense('e1'), isFalse);
    expect(b.engine.conflicts.value, isEmpty);
  });

  test(
      'N-08 (reopen _pull): hai máy sửa hai ô khác nhau lúc B đóng app, mở lại vẫn trộn giữ cả hai',
      () async {
    await b.engine.stop();
    b.state.updateExpense(b.expense('e1').copyWith(note: 'Mở lại sửa ghi chú'));
    await b.state.flushPersistence();

    a.state.updateExpense(a.expense('e1').copyWith(amount: 650000));
    await a.engine.flush();
    await _settle();

    b.state.dispose();
    b.state = FamilyHubState(storage: b.store);
    await b.state.loadFromStorage();
    b.remote = MemoryRemoteStore.client(backend, 'B');
    b.engine =
        SyncEngine(state: b.state, remote: b.remote, local: b.store, deviceId: 'B');
    await b.engine.start(familyId: _family);
    await _settle();

    for (final d in [a, b]) {
      expect(d.expense('e1').amount, 650000, reason: d.id);
      expect(d.expense('e1').note, 'Mở lại sửa ghi chú', reason: d.id);
    }
  });

  test(
      'N-08 (reopen _pull): A xoá mục lúc B đóng app sau khi B sửa dở -> mở lại giữ mục và hỏi deletedElsewhere, không tự tạo lại trên server',
      () async {
    await b.engine.stop();
    b.state.updateExpense(b.expense('e1').copyWith(note: 'Đang sửa lúc đóng app'));
    await b.state.flushPersistence();

    a.state.removeExpense('e1');
    await a.engine.flush();
    await _settle();

    b.state.dispose();
    b.state = FamilyHubState(storage: b.store);
    await b.state.loadFromStorage();
    b.remote = MemoryRemoteStore.client(backend, 'B');
    b.engine =
        SyncEngine(state: b.state, remote: b.remote, local: b.store, deviceId: 'B');
    await b.engine.start(familyId: _family);
    await _settle();

    expect(b.hasExpense('e1'), isTrue);
    expect(a.hasExpense('e1'), isFalse);
    final c = b.engine.conflicts.value.single;
    expect(c.kind, SyncConflictKind.deletedElsewhere);

    b.engine.dropDeleted(c);
    await b.engine.flush();
    await _settle();
    expect(b.hasExpense('e1'), isFalse);
    expect(a.hasExpense('e1'), isFalse);
  });
}
