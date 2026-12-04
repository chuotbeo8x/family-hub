import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:flutter_test/flutter_test.dart';

const _fid = 'F1';
const _keys = [
  'fundCampaigns',
  'fundEntries',
  'scholarshipRounds',
  'scholarshipSubmissions',
];

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late MemoryBackend backend;
  late MemoryKeyValueStore store;
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine engine;

  void make() {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(fullName: 'Người A', familyName: 'Nhà');
    remote = MemoryRemoteStore.client(backend, 'A');
    engine =
        SyncEngine(state: state, remote: remote, local: store, deviceId: 'A');
  }

  Future<Map<String, Map<String, dynamic>>> docs(String key) =>
      remote.fetchAll('families/$_fid/$key');

  setUp(() {
    backend = MemoryBackend();
    store = MemoryKeyValueStore();
    make();
  });

  tearDown(() async {
    await engine.stop();
  });

  test('bốn khoá dòng họ có phạm vi clan và nằm trong retiredFromFamily', () {
    expect(retiredFromFamily, _keys.toSet());
    for (final k in _keys) {
      expect(syncRoutes[k]!.defaultScope, SyncScope.clan, reason: k);
    }
  });

  test('quỹ họ không còn gửi vào nhà', () async {
    await engine.start(familyId: _fid);
    final c = state.createFundCampaign(title: 'Giỗ tổ');
    state.recordFundContribution(
        campaignId: c.id, personName: 'Bác Cả', amount: 100000);
    await engine.flush();
    await _settle();
    expect(await docs('fundEntries'), isEmpty);
    expect(await docs('fundCampaigns'), isEmpty);
  });

  test('khuyến học không còn gửi vào nhà', () async {
    await engine.start(familyId: _fid);
    state.submitScholarship(studentName: 'Bé An', achievement: 'HSG');
    await engine.flush();
    await _settle();
    expect(await docs('scholarshipSubmissions'), isEmpty);
    expect(await docs('scholarshipRounds'), isEmpty);
  });

  test('nâng cấp không xoá quỹ trên máy khác', () async {
    final c = state.createFundCampaign(title: 'Giỗ tổ');
    state.recordFundContribution(
        campaignId: c.id, personName: 'Bác Cả', amount: 100000);
    state.recordFundContribution(
        campaignId: c.id, personName: 'Chú Tuấn', amount: 200000);
    await state.flushPersistence();
    final entries = (state.toJson()['fundEntries'] as List)
        .cast<Map<String, dynamic>>()
        .toList();
    expect(entries.length, greaterThanOrEqualTo(2));
    // Như phần 1 đã gửi: shadow và server đều có các khoản này.
    await remote.apply([
      for (final e in entries)
        UpsertOp('families/$_fid/fundEntries', e['id'] as String, e),
    ], deviceId: 'old');
    await store.writeJson('sync_shadow_$_fid', {'fundEntries': entries});
    final before = state.toJson()['fundEntries'] as List;

    await engine.start(familyId: _fid);
    await engine.flush();
    await _settle();

    expect((await docs('fundEntries')).length, entries.length);
    final shadow = await store.readJson('sync_shadow_$_fid');
    expect(shadow, isNotNull);
    for (final k in _keys) {
      expect(shadow!.containsKey(k), isFalse, reason: k);
    }
    expect((state.toJson()['fundEntries'] as List).length, before.length);
  });

  test('máy cũ gửi quỹ vào nhà thì máy mới bỏ qua', () async {
    await engine.start(familyId: _fid);
    await _settle();
    final n = (state.toJson()['fundEntries'] as List).length;
    await MemoryRemoteStore.client(backend, 'old').apply([
      const UpsertOp('families/$_fid/fundEntries', 'x',
          {'id': 'x', 'campaignId': 'c', 'kind': 'in', 'amount': 1}),
      const UpsertOp('families/$_fid/scholarshipSubmissions', 'y',
          {'id': 'y', 'studentName': 'Bé', 'achievement': 'a'}),
    ], deviceId: 'old');
    await _settle();
    await engine.flush();
    await _settle();
    final json = state.toJson();
    expect((json['fundEntries'] as List).length, n);
    expect((json['fundEntries'] as List).any((e) => e['id'] == 'x'), isFalse);
    expect((json['scholarshipSubmissions'] as List).any((e) => e['id'] == 'y'),
        isFalse);
  });
}
