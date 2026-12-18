// Mục 1 của docs/plans/ke-hoach-kiem-thu-nang-cao.md: ba máy cùng một nhà,
// sửa ngẫu nhiên, mất mạng xen kẽ (có khi mất ngay giữa lúc gửi), gửi và nhận
// theo thứ tự đảo lộn. Khi mạng thông lại và mọi máy gửi xong:
// 1. Dữ liệu chung của nhà trên ba máy giống hệt nhau.
// 2. Mục đã xoá không quay lại. Ngoại lệ theo cách đồng bộ đang làm (bản
//    đến server sau thắng): có máy sửa mục đó mà chưa biết lần xoá (sửa sau
//    lần xoá, hoặc sửa trước nhưng chưa gửi kịp), hoặc người dùng chọn
//    "giữ lại" ở báo "máy khác vừa xoá mục bạn đang sửa".
// 3. Không còn gửi qua gửi lại mãi (server không nhận thêm thao tác nào).
// 4. Dữ liệu chỉ ở máy (Két, nhật ký SOS) và dữ liệu cá nhân không sang máy khác.
//
// Mỗi lượt có một số hạt giống (seed); lỗi in ra seed và các bước đã chạy để
// chạy lại đúng kịch bản đó.
import 'dart:convert';
import 'dart:math';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_diff.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:flutter_test/flutter_test.dart';

const _family = 'F1';
const _seeds = 12;
const _steps = 70;

class _Device {
  _Device(this.id, this.backend);

  final String id;
  final MemoryBackend backend;
  final LocalKeyValueStore store = MemoryKeyValueStore();
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine engine;

  void _wire({bool offline = false}) {
    remote = MemoryRemoteStore.client(backend, id)..offline = offline;
    engine =
        SyncEngine(state: state, remote: remote, local: store, deviceId: id);
  }

  void createFresh() {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
        fullName: 'Người $id', familyName: 'Nhà Thử');
    _wire();
  }

  Future<void> start() => engine.start(familyId: _family);

  /// Tắt hẳn app rồi mở lại (giữ trạng thái mạng): lần mở sau tải phần đổi
  /// từ mốc đã lưu, đọc sổ xoá.
  Future<void> restart() async {
    final offline = remote.offline;
    await engine.stop();
    await state.flushPersistence();
    state.dispose();
    state = FamilyHubState(storage: store);
    await state.loadFromStorage();
    _wire(offline: offline);
    await start();
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Dữ liệu chung của nhà trên một máy: đúng những gì máy đó sẽ có trên
/// server nếu gửi từ đầu (bỏ bản ghi cá nhân, chỉ ở máy).
Map<String, String> _sharedView(FamilyHubState s) {
  final ops = diffForScope(
    before: const {},
    after: s.toJson(),
    scope: SyncScope.family,
    basePath: 'S',
  );
  return {
    for (final op in ops)
      if (op is UpsertOp) '${op.path}|${op.id}': _canonical(op.data),
  };
}

String _canonical(Object? v) => jsonEncode(_sortKeys(v));

Object? _sortKeys(Object? v) {
  if (v is Map) {
    final keys = v.keys.map((k) => k.toString()).toList()..sort();
    return {for (final k in keys) k: _sortKeys(v[k])};
  }
  if (v is List) return v.map(_sortKeys).toList();
  return v;
}

/// Mã của mọi bản ghi (ở mọi khoá) trong dữ liệu máy, để dò mục rò hoặc
/// mục sống lại.
Set<String> _allIds(FamilyHubState s) {
  final out = <String>{};
  void walk(Object? v) {
    if (v is Map) {
      final id = v['id'];
      if (id is String) out.add(id);
      v.values.forEach(walk);
    } else if (v is List) {
      v.forEach(walk);
    } else if (v is String) {
      out.add(v);
    }
  }

  walk(s.toJson());
  return out;
}

class _Chaos {
  _Chaos(this.seed) : rng = Random(20261218 + seed);

  final int seed;
  final Random rng;
  final log = <String>[];
  final backend = MemoryBackend();
  late final List<_Device> devices;

  /// 'tasks|t_A_3' → bước của lần xoá cuối.
  final deletedAt = <String, int>{};

  /// 'tasks|t_A_3' → bước của lần sửa cuối.
  final editedAt = <String, int>{};

  /// Mục mà lúc bị xoá còn bản sửa chưa gửi trên máy khác.
  final concurrentEdit = <String>{};

  /// Theo máy: mục đã sửa mà chưa chắc đã gửi lên server.
  final unsent = <String, Set<String>>{'A': {}, 'B': {}, 'C': {}};

  /// Mục đã xoá mà không có bản sửa nào chưa biết lần xoá: không được quay lại.
  Set<String> get mustStayDeleted => {
        for (final e in deletedAt.entries)
          if ((editedAt[e.key] ?? -1) < e.value &&
              !concurrentEdit.contains(e.key) &&
              !kept.contains(e.key))
            e.key,
      };

  void _edited(_Device d, String key, int i) {
    editedAt[key] = i;
    unsent[d.id]!.add(key);
  }

  void _deleted(_Device d, String key, int i) {
    deletedAt[key] = i;
    for (final other in devices) {
      if (other != d && unsent[other.id]!.contains(key)) {
        concurrentEdit.add(key);
      }
    }
  }

  /// Mục người dùng đã chọn "giữ lại" sau khi máy khác xoá.
  final kept = <String>{};

  /// Mã chỉ được nằm trên máy tạo ra nó (Két, SOS, cá nhân).
  final privateOf = <String, String>{};

  var _n = 0;

  T _pick<T>(List<T> xs) => xs[rng.nextInt(xs.length)];

  Future<void> setUp() async {
    devices = [
      for (final id in ['A', 'B', 'C']) _Device(id, backend)..createFresh(),
    ];
    for (final d in devices) {
      await d.start();
    }
    await _settle();
    // Thuốc dùng chung để thử ô đếm.
    devices[0].state.setMedicineStock(101, 60, 1, at: DateTime(2026, 12, 1, 8));
    await devices[0].engine.flush();
    await _settle();
  }

  Future<void> tearDown() async {
    for (final d in devices) {
      await d.engine.stop();
    }
  }

  String _fresh(String kind, _Device d) => '${kind}_${d.id}_${_n++}';

  Future<void> step(int i) async {
    final d = _pick(devices);
    final s = d.state;
    final roll = rng.nextInt(100);
    String what;
    if (roll < 14) {
      final id = _fresh('t', d);
      s.addTask(
          HouseholdTask(id: id, title: 'Việc $id', assignee: '', dueDate: ''));
      what = 'thêm việc $id';
    } else if (roll < 26 && s.tasks.isNotEmpty) {
      final t = _pick(s.tasks);
      s.updateTask(t.copyWith(title: '${t.title}·${d.id}$i'));
      _edited(d, 'tasks|${t.id}', i);
      what = 'sửa việc ${t.id}';
    } else if (roll < 32 && s.tasks.isNotEmpty) {
      final t = _pick(s.tasks);
      s.toggleTaskCompleted(t.id);
      _edited(d, 'tasks|${t.id}', i);
      what = 'đánh dấu việc ${t.id}';
    } else if (roll < 40 && s.tasks.isNotEmpty) {
      final t = _pick(s.tasks);
      s.removeTask(t.id);
      _deleted(d, 'tasks|${t.id}', i);
      what = 'xoá việc ${t.id}';
    } else if (roll < 46) {
      final id = _fresh('e', d);
      s.addExpense(ExpenseRecord(
        id: id,
        title: 'Khoản $id',
        amount: 1000 + rng.nextInt(9000),
        category: 'Ăn uống',
        isShared: true,
        date: '18/12/2026',
      ));
      what = 'thêm khoản chi $id';
    } else if (roll < 51 && s.expenses.isNotEmpty) {
      final e = _pick(s.expenses);
      s.updateExpense(e.copyWith(amount: e.amount + 1));
      _edited(d, 'expenses|${e.id}', i);
      what = 'sửa khoản chi ${e.id}';
    } else if (roll < 55 && s.expenses.isNotEmpty) {
      final e = _pick(s.expenses);
      s.removeExpense(e.id);
      _deleted(d, 'expenses|${e.id}', i);
      what = 'xoá khoản chi ${e.id}';
    } else if (roll < 59) {
      final pills = s.medicineStockFor(101)?.pillsLeft ?? 60;
      s.setMedicineStock(101, pills - 1, 1, at: DateTime(2026, 12, 1, 8));
      what = 'uống 1 viên (còn ${pills - 1})';
    } else if (roll < 63) {
      final id = _fresh('vault', d);
      s.addVaultDocument(VaultDocument(
        id: id,
        title: 'Giấy $id',
        type: 'Tài sản',
        encryptedSize: '1 KB',
        updatedAt: '18/12/2026',
        spaceOwner: rng.nextBool() ? 'FAMILY' : 'PERSONAL',
      ));
      privateOf[id] = d.id;
      what = 'thêm giấy Két $id';
    } else if (roll < 66) {
      final id = _fresh('read', d);
      s.markNotificationRead(id);
      privateOf[id] = d.id;
      what = 'đọc thông báo $id';
    } else if (roll < 68) {
      final id = _fresh('wheel', d);
      s.setWheelOptions([id]);
      privateOf[id] = d.id;
      what = 'đổi vòng quay $id';
    } else if (roll < 78) {
      d.remote.offline = !d.remote.offline;
      what = d.remote.offline ? 'mất mạng' : 'có mạng';
    } else if (roll < 81) {
      // Mất mạng ngay giữa lúc đang gửi.
      final f = d.engine.flush();
      d.remote.offline = true;
      await f;
      what = 'gửi rồi mất mạng giữa chừng';
    } else if (roll < 84) {
      await d.restart();
      what = 'tắt rồi mở lại app';
    } else if (roll < 95) {
      await d.engine.flush();
      if (!d.remote.offline && d.engine.status.value == SyncStatus.synced) {
        unsent[d.id]!.clear();
      }
      what = 'gửi';
    } else {
      what = await _resolveOne(d) ?? 'chờ';
    }
    log.add('$i ${d.id}: $what');
    if (rng.nextInt(3) == 0) await _settle();
  }

  /// Người dùng trả lời một báo "máy khác vừa xoá mục bạn đang sửa".
  Future<String?> _resolveOne(_Device d) async {
    final held = [
      for (final c in d.engine.conflicts.value)
        if (c.kind == SyncConflictKind.deletedElsewhere) c,
    ];
    if (held.isEmpty) {
      for (final c in d.engine.conflicts.value) {
        d.engine.dismissConflict(c);
      }
      return null;
    }
    final c = _pick(held);
    if (rng.nextBool()) {
      d.engine.keepDeleted(c);
      kept.add('${c.routeKey}|${c.id}');
      return 'giữ lại ${c.routeKey}|${c.id}';
    }
    d.engine.dropDeleted(c);
    return 'xoá theo ${c.routeKey}|${c.id}';
  }

  /// Mạng thông, mọi máy trả lời hết báo xung đột và gửi theo thứ tự ngẫu nhiên
  /// cho tới khi server đứng yên.
  Future<void> heal() async {
    for (final d in devices) {
      d.remote.offline = false;
    }
    log.add('— mạng thông, gửi cho tới khi yên —');
    var lastOps = -1;
    for (var round = 0; round < 12; round++) {
      for (final d in devices) {
        while ((await _resolveOne(d)) != null) {}
      }
      final order = [...devices]..shuffle(rng);
      for (final d in order) {
        await d.engine.flush();
        await _settle();
      }
      final quiet = backend.opsApplied == lastOps &&
          devices.every((d) => d.engine.conflicts.value.isEmpty);
      if (quiet) return;
      lastOps = backend.opsApplied;
    }
  }

  String get trace => 'seed $seed\n${log.join('\n')}';
}

/// Các kịch bản đã từng bắt được lỗi đồng bộ thật (số kịch bản, số bước),
/// giữ lại để lỗi cũ không quay lại:
/// - 3, 120: dòng sổ xoá tới lúc mất mạng, dòng sau dời mốc qua mặt nó.
/// - 108, 120: tắt app lúc đang hỏi "giữ hay bỏ" mục bị xoá ở máy khác.
/// - 175, 150: dòng sổ xoá cũ xoá mất bản máy này vừa tạo lại (gửi chồng).
/// - 437, 150: tải phần đổi bỏ bản tạo lại sau lần xoá khi mốc sổ xoá đi sau.
const _caught = [(3, 120), (108, 120), (175, 150), (437, 150)];

void main() {
  for (var seed = 0; seed < _seeds; seed++) {
    test(
        'ba máy, kịch bản ngẫu nhiên số $seed: hội tụ, không sống lại, không rò',
        () => _runScenario(seed, _steps));
  }
  for (final (seed, steps) in _caught) {
    test('ba máy, kịch bản từng bắt lỗi số $seed ($steps bước)',
        () => _runScenario(seed, steps));
  }
}

Future<void> _runScenario(int seed, int steps) async {
  final chaos = _Chaos(seed);
  await chaos.setUp();
  addTearDown(chaos.tearDown);
  for (var i = 0; i < steps; i++) {
    await chaos.step(i);
  }
  await chaos.heal();
  final devices = chaos.devices;

  // 1. Hội tụ. Bỏ hồ sơ "bản thân" mà mỗi máy tự tạo lúc onboarding: ở
  // đây ba máy cùng tạo nhà mới rồi gắn vào một nhà, không qua mã mời như
  // thật, nên hồ sơ đó không phải dữ liệu chung.
  final selfKeys = {
    for (final d in devices) 'S/persons|${d.state.myPersonId}',
  };
  final views = [
    for (final d in devices)
      _sharedView(d.state)..removeWhere((k, _) => selfKeys.contains(k)),
  ];
  for (var i = 1; i < views.length; i++) {
    final a = views[0];
    final b = views[i];
    final diff = {
      for (final k in {...a.keys, ...b.keys})
        if (a[k] != b[k]) k: 'A=${a[k]}\n${devices[i].id}=${b[k]}',
    };
    expect(diff, isEmpty,
        reason: 'Máy A và ${devices[i].id} lệch nhau.\n${chaos.trace}');
  }
  for (final d in devices) {
    expect(d.engine.status.value, SyncStatus.synced,
        reason: '${d.id}\n${chaos.trace}');
  }

  // 2. Không sống lại.
  final gone = chaos.mustStayDeleted;
  for (final key in gone) {
    for (var i = 0; i < devices.length; i++) {
      expect(views[i].keys, isNot(contains('S/$key')),
          reason: '$key đã xoá mà còn trên máy ${devices[i].id}.\n'
              '${chaos.trace}');
    }
  }
  final server = MemoryRemoteStore.client(chaos.backend, 'probe');
  for (final coll in ['tasks', 'expenses']) {
    final docs = await server.fetchAll('families/$_family/$coll');
    for (final key in gone) {
      final parts = key.split('|');
      if (parts[0] != coll) continue;
      expect(docs.keys, isNot(contains(parts[1])),
          reason: '$key đã xoá mà còn trên server.\n${chaos.trace}');
    }
  }

  // 3. Không gửi qua gửi lại mãi.
  final opsBefore = chaos.backend.opsApplied;
  for (var round = 0; round < 3; round++) {
    for (final d in devices) {
      await d.engine.flush();
    }
    await _settle();
  }
  expect(chaos.backend.opsApplied, opsBefore,
      reason: 'Không sửa gì mà server vẫn nhận thêm.\n${chaos.trace}');

  // 4. Không rò dữ liệu chỉ ở máy và dữ liệu cá nhân.
  for (final d in devices) {
    final ids = _allIds(d.state);
    chaos.privateOf.forEach((id, owner) {
      if (owner == d.id) return;
      expect(ids, isNot(contains(id)),
          reason: '$id của máy $owner rò sang máy ${d.id}.\n${chaos.trace}');
    });
  }
  for (final key in [...vaultPrivateKeys, 'sosLog']) {
    final docs = await server.fetchAll('families/$_family/$key');
    expect(docs, isEmpty, reason: '$key lên server.\n${chaos.trace}');
  }
}
