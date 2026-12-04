import 'dart:convert';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

const _family = 'F1';
const _base = 'families/$_family';

/// Một máy: sổ mới có hai người thân, kho trên máy riêng, chung một server.
class _Device {
  _Device(this.id, this.backend) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: 'Người $id',
      familyName: 'Nhà Thử',
      quickRelatives: const [
        (
          name: 'Mẹ',
          relation: 'Mẹ',
          gender: PersonGender.female,
          phone: '0901000001'
        ),
        (
          name: 'Bố',
          relation: 'Bố',
          gender: PersonGender.male,
          phone: '0901000002'
        ),
      ],
    );
    remote = MemoryRemoteStore.client(backend, id);
    engine =
        SyncEngine(state: state, remote: remote, local: store, deviceId: id);
  }

  final String id;
  final MemoryBackend backend;
  final store = MemoryKeyValueStore();
  late final FamilyHubState state;
  late final MemoryRemoteStore remote;
  late final SyncEngine engine;

  List<String> get familyPersonIds => [
        for (final m in state.spaceSettings(AppSpace.family).members)
          m.effectivePersonId,
      ];

  Future<void> start() => engine.start(familyId: _family);
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late MemoryBackend backend;
  late _Device a;
  late _Device b;

  setUp(() async {
    backend = MemoryBackend();
    a = _Device('A', backend);
    b = _Device('B', backend);
    await a.start();
    await b.start();
    await _settle();
  });

  tearDown(() async {
    await a.engine.stop();
    await b.engine.stop();
  });

  test('hồ sơ người trong gia đình sang máy kia', () async {
    final pid = a.familyPersonIds
        .firstWhere((id) => a.state.personForId(id)?.fullName == 'Mẹ');
    a.state.syncPersonFields(personId: pid, phone: '0912345678');
    await a.engine.flush();
    await _settle();

    expect(b.state.personForId(pid)?.phone, '0912345678');
    final doc = await a.remote.getDoc('$_base/persons', pid);
    expect(doc?['phone'], '0912345678');
  });

  test('người chỉ thuộc dòng họ không lên server', () async {
    a.state.syncPersonFields(
        personId: 'p_clan_only', fullName: 'Chú Họ', phone: '0999888777');
    expect(a.familyPersonIds, isNot(contains('p_clan_only')));
    await a.engine.flush();
    await _settle();

    expect(await a.remote.getDoc('$_base/persons', 'p_clan_only'), isNull);
    final all = await a.remote.fetchAll('$_base/persons');
    expect(jsonEncode(all), isNot(contains('0999888777')));
    expect(b.state.personForId('p_clan_only'), isNull);
    // Người trong nhà thì có.
    for (final pid in a.familyPersonIds) {
      expect(all.containsKey(pid), isTrue, reason: pid);
    }
  });

  test('xoá người trên một máy không xoá trên máy kia', () async {
    final ids = a.familyPersonIds;
    final mom = ids
        .firstWhere((id) => a.state.personForId(id)?.fullName == 'Mẹ');
    final dad = ids
        .firstWhere((id) => a.state.personForId(id)?.fullName == 'Bố');
    expect(b.state.personForId(dad), isNotNull);

    // Gộp Bố vào Mẹ: Bố biến mất khỏi máy A.
    expect(
        a.state.mergeDuplicatePersons(
            primaryPersonId: mom, duplicatePersonId: dad),
        isTrue);
    expect(a.state.personForId(dad), isNull);
    await a.engine.flush();
    await _settle();

    expect(await a.remote.getDoc('$_base/persons', dad), isNotNull);
    expect(b.state.personForId(dad), isNotNull);
  });

  test('người đã gộp trên máy A không quay lại khi A tải lại', () async {
    final ids = a.familyPersonIds;
    final mom = ids
        .firstWhere((id) => a.state.personForId(id)?.fullName == 'Mẹ');
    final dad = ids
        .firstWhere((id) => a.state.personForId(id)?.fullName == 'Bố');
    a.state.mergeDuplicatePersons(primaryPersonId: mom, duplicatePersonId: dad);
    await a.engine.flush();
    await _settle();
    expect(await a.remote.getDoc('$_base/persons', dad), isNotNull);

    await a.engine.stop();
    await a.start();
    await _settle();
    expect(a.state.personForId(dad), isNull);

    // Máy khác (còn Bố trong nhà) sửa Bố sau đó: máy A vẫn không thêm lại.
    final old = await a.remote.getDoc('$_base/persons', dad);
    final c = MemoryRemoteStore.client(backend, 'C');
    await c.apply([
      UpsertOp('$_base/persons', dad, {
        for (final e in old!.entries)
          if (!e.key.startsWith('_')) e.key: e.value,
        'phone': '0977000111',
      }),
    ], deviceId: 'C');
    await _settle();
    expect(await a.remote.getDoc('$_base/persons', dad),
        containsPair('phone', '0977000111'));
    expect(a.state.personForId(dad), isNull);

    await a.engine.stop();
    await a.start();
    await _settle();
    expect(a.state.personForId(dad), isNull);
  });

  test('ngân sách gia đình sang máy kia, ngân sách cá nhân không', () async {
    b.state.setCategoryBudget('Sách vở', 300000, space: AppSpace.personal);
    await b.engine.flush();
    await _settle();

    a.state.setCategoryBudget('Ăn uống', 5000000, space: AppSpace.family);
    a.state.setCategoryBudget('Cà phê', 700000, space: AppSpace.personal);
    await a.engine.flush();
    await _settle();

    final doc = await a.remote.getDoc('$_base/categoryBudgets', 'value');
    expect(doc, isNotNull);
    expect(jsonEncode(doc), isNot(contains('Cà phê')));
    expect(jsonEncode(doc), isNot(contains('Sách vở')));
    expect((doc!['value'] as Map)['Ăn uống'], 5000000);

    expect(b.state.categoryBudgetsFor(AppSpace.family)['Ăn uống'], 5000000);
    expect(b.state.categoryBudgetsFor(AppSpace.personal)['Sách vở'], 300000);
    expect(b.state.categoryBudgetsFor(AppSpace.personal),
        isNot(contains('Cà phê')));
    expect(a.state.categoryBudgetsFor(AppSpace.personal)['Cà phê'], 700000);
  });
}
