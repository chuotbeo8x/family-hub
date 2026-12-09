// Đồng bộ dữ liệu dạng "bảng theo khoá" (mapOfDocs), lấy Thực đơn làm mẫu:
// mỗi ngày là một tài liệu trên server. Các test khác chủ yếu dùng danh sách
// (việc, thu chi...), nên phần hợp nhất của dạng này trước đây ít được thử:
// sửa trên hai máy, mở lại app lúc mất mạng rồi có mạng, xoá ở máy kia.
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

const _family = 'F1';
const _menuPath = 'families/$_family/menu';

final _mon = DateTime(2026, 12, 7);
final _tue = DateTime(2026, 12, 8);
final _wed = DateTime(2026, 12, 9);
final _thu = DateTime(2026, 12, 10);

class _Device {
  _Device(this.id, this.backend);
  final String id;
  final MemoryBackend backend;
  final LocalKeyValueStore store = MemoryKeyValueStore();
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine engine;

  void _wire() {
    remote = MemoryRemoteStore.client(backend, id);
    engine = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
      pullRetryInterval: const Duration(milliseconds: 20),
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

/// Chờ tới khi [ok] đúng (tối đa ~1 giây thật), vì có hẹn giờ thử lại.
Future<void> _until(bool Function() ok) async {
  for (var i = 0; i < 100 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Future<Set<String>> _serverDays(MemoryBackend backend) async {
  final check = MemoryRemoteStore.client(backend, 'check');
  return (await check.fetchAll(_menuPath)).keys.toSet();
}

void main() {
  late MemoryBackend backend;
  late _Device a;
  late _Device b;

  setUp(() async {
    backend = MemoryBackend();
    a = _Device('A', backend)..createFresh();
    // Có sẵn thực đơn thứ Năm từ trước, để máy kia xoá.
    a.state.setDishes(_thu, 'toi', ['Cá kho']);
    await a.start();
    await _settle();
    await a.engine.flush();
    b = _Device('B', backend)..createFresh();
    await b.start();
    await _settle();
  });

  tearDown(() async {
    await a.engine.stop();
    await b.engine.stop();
  });

  test('máy mới vào nhà nhận thực đơn đã có, không đẩy thực đơn mẫu lên đè',
      () async {
    expect(b.state.dishesFor(_thu, 'toi'), ['Cá kho']);
    expect(await _serverDays(backend), {menuDayKey(_thu)});
  });

  test('hai máy sửa hai ngày khác nhau cùng lúc: cả hai thấy đủ', () async {
    a.state.setDishes(_mon, 'toi', ['Canh chua']);
    b.state.setDishes(_tue, 'toi', ['Thịt kho']);
    await a.engine.flush();
    await b.engine.flush();
    await _settle();

    for (final d in [a, b]) {
      expect(d.state.dishesFor(_mon, 'toi'), ['Canh chua'], reason: d.id);
      expect(d.state.dishesFor(_tue, 'toi'), ['Thịt kho'], reason: d.id);
      expect(d.state.dishesFor(_thu, 'toi'), ['Cá kho'], reason: d.id);
    }
    expect(await _serverDays(backend),
        {menuDayKey(_mon), menuDayKey(_tue), menuDayKey(_thu)});
  });

  test('xoá thực đơn một ngày ở máy này thì máy kia cũng mất ngày đó',
      () async {
    b.state.setDishes(_thu, 'toi', []);
    await b.engine.flush();
    await _settle();

    expect(a.state.dishesFor(_thu, 'toi'), isEmpty);
    expect(await _serverDays(backend), isNot(contains(menuDayKey(_thu))));
  });

  test(
      'mở lại app lúc mất mạng, sửa; máy kia sửa ngày khác và xoá một ngày; '
      'có mạng lại thì tự hợp nhất đúng, không hồi sinh ngày đã xoá', () async {
    await a.close();
    await a.reopen();
    a.remote.offline = true;
    await a.start();
    await _settle();
    expect(a.engine.status.value, isNot(SyncStatus.synced));

    // A (mất mạng) thêm món thứ Hai.
    a.state.setDishes(_mon, 'toi', ['Canh chua']);
    // B (có mạng) thêm thứ Ba và xoá thứ Năm.
    b.state.setDishes(_tue, 'toi', ['Thịt kho']);
    b.state.setDishes(_thu, 'toi', []);
    await b.engine.flush();
    await _settle();

    // Có mạng lại: không bấm gì, bộ đồng bộ tự thử lại.
    a.remote.offline = false;
    await _until(() =>
        a.engine.status.value == SyncStatus.synced &&
        b.state.dishesFor(_mon, 'toi').isNotEmpty);
    await a.engine.flush();
    await _settle();

    for (final d in [a, b]) {
      expect(d.state.dishesFor(_mon, 'toi'), ['Canh chua'], reason: d.id);
      expect(d.state.dishesFor(_tue, 'toi'), ['Thịt kho'], reason: d.id);
      expect(d.state.dishesFor(_thu, 'toi'), isEmpty, reason: d.id);
    }
    expect(await _serverDays(backend), {menuDayKey(_mon), menuDayKey(_tue)});
  });

  test(
      'hai máy cùng sửa một bữa lúc một máy mất mạng: cuối cùng hai máy '
      'giống nhau và giống server', () async {
    await a.close();
    await a.reopen();
    a.remote.offline = true;
    await a.start();
    await _settle();

    a.state.setDishes(_wed, 'toi', ['Phở']);
    b.state.setDishes(_wed, 'toi', ['Bún chả']);
    await b.engine.flush();
    await _settle();

    a.remote.offline = false;
    await _until(() => a.engine.status.value == SyncStatus.synced);
    await a.engine.flush();
    await b.engine.flush();
    await _settle();

    final onA = a.state.dishesFor(_wed, 'toi');
    final onB = b.state.dishesFor(_wed, 'toi');
    expect(onA, isNotEmpty);
    expect(onB, onA);
    final check = MemoryRemoteStore.client(backend, 'check');
    final server = await check.getDoc(_menuPath, menuDayKey(_wed));
    expect(server, isNotNull);
    expect(server.toString(), contains(onA.first));
  });

  test('chưa từng tải được (máy mới, mất mạng lúc mở): có mạng thì tự tải '
      'rồi mới gửi, không xoá thực đơn của nhà', () async {
    final c = _Device('C', backend)..createFresh();
    c.remote.offline = true;
    await c.start();
    await _settle();
    c.state.setDishes(_wed, 'toi', ['Lẩu']);
    await c.engine.flush();
    await _settle();

    c.remote.offline = false;
    await _until(() => c.state.dishesFor(_thu, 'toi').isNotEmpty);
    await c.engine.flush();
    await _settle();

    expect(c.state.dishesFor(_thu, 'toi'), ['Cá kho']);
    expect(c.state.dishesFor(_wed, 'toi'), ['Lẩu']);
    expect(await _serverDays(backend),
        containsAll([menuDayKey(_thu), menuDayKey(_wed)]));
    expect(a.state.dishesFor(_wed, 'toi'), ['Lẩu']);
    await c.engine.stop();
  });
}
