import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sổ xoá: lệnh xoá ở máy khác không được lọt mất khi máy này rớt mạng lúc
/// nhận, hay tắt app lúc đang hỏi "giữ hay bỏ". Các lỗi này do bộ thử ba máy
/// ngẫu nhiên (`three_devices_chaos_test.dart`) tìm ra.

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
    _wire();
  }

  void _wire() {
    remote = MemoryRemoteStore.client(backend, id);
    engine =
        SyncEngine(state: state, remote: remote, local: store, deviceId: id);
  }

  /// Tắt app rồi mở lại: đọc dữ liệu đã lưu trên máy, chạy đồng bộ lại.
  Future<void> reopen() async {
    await engine.stop();
    await state.flushPersistence();
    state.dispose();
    state = FamilyHubState(storage: store);
    await state.loadFromStorage();
    _wire();
    await engine.start(familyId: _family);
  }

  bool has(String eid) => state.expenses.any((e) => e.id == eid);

  ExpenseRecord expense(String eid) =>
      state.expenses.singleWhere((e) => e.id == eid);
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

ExpenseRecord _bill(String id) => ExpenseRecord(
      id: id,
      title: 'Khoản $id',
      amount: 100000,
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
    a.state.addExpense(_bill('e1'));
    a.state.addExpense(_bill('e2'));
    await a.engine.flush();
    await _settle();
    expect(b.has('e1'), isTrue);
    expect(b.has('e2'), isTrue);
    // Mở lại B một lần: từ đây B chỉ tải phần đổi, lệnh xoá đến qua sổ xoá.
    await b.reopen();
    await _settle();
  });

  tearDown(() async {
    await a.engine.stop();
    await b.engine.stop();
  });

  test('dòng xoá tới lúc rớt mạng: có mạng lại vẫn xoá, dòng sau không lấn mất',
      () async {
    b.remote.offline = true;
    a.state.removeExpense('e1');
    await a.engine.flush();
    await _settle();

    b.remote.offline = false;
    a.state.removeExpense('e2');
    await a.engine.flush();
    await _settle();
    await b.engine.flush();
    await _settle();
    expect(b.has('e2'), isFalse);
    expect(b.has('e1'), isFalse);

    await b.reopen();
    await _settle();
    expect(b.has('e1'), isFalse);
  });

  test('tắt app lúc đang hỏi giữ hay bỏ: mở lại vẫn hỏi, chưa gửi gì',
      () async {
    // B sửa mà chưa gửi (chưa tới lượt gửi), A xoá: B giữ lại và hỏi.
    b.state.updateExpense(b.expense('e1').copyWith(note: 'Tháng 11'));

    a.state.removeExpense('e1');
    await a.engine.flush();
    await _settle();
    expect(b.engine.conflicts.value.single.kind,
        SyncConflictKind.deletedElsewhere);

    for (var round = 0; round < 2; round++) {
      await b.reopen();
      await _settle();
      await b.engine.flush();
      await a.engine.flush();
      await _settle();
      final c = b.engine.conflicts.value.single;
      expect(c.kind, SyncConflictKind.deletedElsewhere);
      expect(c.id, 'e1');
      expect(c.label, 'Khoản e1');
      expect(b.has('e1'), isTrue, reason: 'mục vẫn còn trên B chờ chọn');
      expect(a.has('e1'), isFalse, reason: 'B chưa gửi lại e1');
    }

    b.engine.dropDeleted(b.engine.conflicts.value.single);
    await b.engine.flush();
    await _settle();
    expect(b.has('e1'), isFalse);
    expect(a.has('e1'), isFalse);
    await b.reopen();
    await _settle();
    expect(b.engine.conflicts.value, isEmpty);
    expect(b.has('e1'), isFalse);
  });

  test('tắt app lúc đang hỏi, mở lại rồi chọn giữ: cả nhà có lại mục',
      () async {
    b.state.updateExpense(b.expense('e1').copyWith(note: 'Tháng 11'));
    a.state.removeExpense('e1');
    await a.engine.flush();
    await _settle();

    await b.reopen();
    await _settle();
    b.engine.keepDeleted(b.engine.conflicts.value.single);
    await b.engine.flush();
    await _settle();
    expect(a.has('e1'), isTrue);
    expect(a.expense('e1').note, 'Tháng 11');
    await b.reopen();
    await _settle();
    expect(b.engine.conflicts.value, isEmpty);
  });

  test('người khác tạo lại mục lúc B đang hỏi và đã tắt app: B không hỏi nữa',
      () async {
    b.state.updateExpense(b.expense('e1').copyWith(note: 'Tháng 11'));
    a.state.removeExpense('e1');
    await a.engine.flush();
    await _settle();
    await b.engine.stop();

    a.state.addExpense(_bill('e1'));
    await a.engine.flush();
    await _settle();

    await b.reopen();
    await _settle();
    expect(b.engine.conflicts.value, isEmpty);
    expect(b.has('e1'), isTrue);
  });
}
