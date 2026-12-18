import 'dart:async';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// Máy A xoá một mục, rồi một lần sửa của máy B (gửi trên mạng chậm) tới
/// server sau nên mục có lại: A được hỏi xoá lần nữa hay giữ lại, kể cả
/// khi A tắt app trước lúc thấy câu hỏi.

const _family = 'F1';

/// Mạng chậm: lô gửi đi chờ [gate] mở mới tới server.
class _SlowRemote extends MemoryRemoteStore {
  _SlowRemote(MemoryBackend backend, String id) : super.client(backend, id);

  Completer<void>? gate;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    final g = gate;
    if (g != null) await g.future;
    return super.apply(ops, deviceId: deviceId);
  }
}

class _Device {
  _Device(this.id, this.backend);

  final String id;
  final MemoryBackend backend;
  final store = MemoryKeyValueStore();
  late FamilyHubState state;
  late _SlowRemote remote;
  late SyncEngine engine;

  void createFresh() {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
        fullName: 'Người $id', familyName: 'Nhà Thử');
    _wire();
  }

  void _wire() {
    remote = _SlowRemote(backend, id);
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
    await a.engine.flush();
    await _settle();
    expect(b.has('e1'), isTrue);
  });

  tearDown(() async {
    await a.engine.stop();
    await b.engine.stop();
  });

  /// B sửa e1 và gửi đi trên mạng chậm; trong lúc đó A xoá e1. Lệnh sửa của
  /// B tới server sau lệnh xoá của A, nên e1 có lại.
  Future<void> bringBackByLateEdit({bool closeAFirst = false}) async {
    b.remote.gate = Completer<void>();
    b.state.updateExpense(b.expense('e1').copyWith(note: 'Tháng 11'));
    final sending = b.engine.flush();
    await _settle();

    a.state.removeExpense('e1');
    await a.engine.flush();
    await _settle();
    if (closeAFirst) await a.engine.stop();

    b.remote.gate!.complete();
    b.remote.gate = null;
    await sending;
    await _settle();
    if (closeAFirst) {
      await a.reopen();
      await _settle();
    }
    await a.engine.flush();
    await _settle();
  }

  List<SyncConflict> returned(_Device d) => [
        for (final c in d.engine.conflicts.value)
          if (c.kind == SyncConflictKind.returnedAfterDelete) c,
      ];

  test('mục đã xoá có lại do người khác sửa: máy đã xoá được hỏi', () async {
    await bringBackByLateEdit();
    expect(a.has('e1'), isTrue, reason: 'lần sửa của B tới sau, e1 có lại');
    final c = returned(a).single;
    expect(c.id, 'e1');
    expect(c.label, 'Khoản e1');
    expect(returned(b), isEmpty);
  });

  test('chọn xoá lần nữa: cả nhà không còn mục, không hỏi nữa', () async {
    await bringBackByLateEdit();
    a.engine.deleteReturned(returned(a).single);
    await a.engine.flush();
    await _settle();
    await b.engine.flush();
    await _settle();
    expect(a.has('e1'), isFalse);
    expect(b.has('e1'), isFalse);
    expect(a.engine.conflicts.value, isEmpty);

    await a.reopen();
    await b.reopen();
    await _settle();
    expect(a.has('e1'), isFalse);
    expect(b.has('e1'), isFalse);
    expect(a.engine.conflicts.value, isEmpty);
  });

  test('chọn giữ lại: mục giữ nguyên bản B sửa, không hỏi nữa', () async {
    await bringBackByLateEdit();
    a.engine.dismissConflict(returned(a).single);
    await a.engine.flush();
    await _settle();
    expect(a.expense('e1').note, 'Tháng 11');
    await a.reopen();
    await _settle();
    expect(a.engine.conflicts.value, isEmpty);
    expect(a.has('e1'), isTrue);
  });

  test('tắt app trước khi trả lời: mở lại vẫn hỏi', () async {
    await bringBackByLateEdit();
    expect(returned(a), hasLength(1));
    await a.reopen();
    await _settle();
    expect(returned(a).single.id, 'e1');
  });

  test('A đang tắt app lúc mục có lại: mở lên thì được hỏi', () async {
    await bringBackByLateEdit(closeAFirst: true);
    expect(a.has('e1'), isTrue);
    expect(returned(a).single.id, 'e1');
  });

  test('không hỏi nhầm: xoá rồi hoàn tác, hay xoá mà không ai sửa', () async {
    a.state.removeExpense('e1');
    await a.engine.flush();
    await _settle();
    a.state.addExpense(_bill('e1'));
    await a.engine.flush();
    await _settle();
    expect(a.engine.conflicts.value, isEmpty);

    a.state.removeExpense('e1');
    await a.engine.flush();
    await _settle();
    await b.engine.flush();
    await _settle();
    await a.reopen();
    await b.reopen();
    await _settle();
    expect(a.engine.conflicts.value, isEmpty);
    expect(b.engine.conflicts.value, isEmpty);
    expect(a.has('e1'), isFalse);
    expect(b.has('e1'), isFalse);
  });

  test('máy khác tạo lại mục sau khi A xoá cũng được hỏi', () async {
    a.state.removeExpense('e1');
    await a.engine.flush();
    await _settle();
    b.state.addExpense(_bill('e1'));
    await b.engine.flush();
    await _settle();
    expect(returned(a).single.id, 'e1');
  });
}
