import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:flutter_test/flutter_test.dart';

const _fid = 'F1';
const _keys = [
  'fundAccount',
  'fundCampaigns',
  'fundEntries',
  'scholarshipRounds',
  'scholarshipSubmissions',
  'scholarshipAwards',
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

  test('sáu khoá dòng họ có phạm vi clan và nằm trong retiredFromFamily', () {
    expect(retiredFromFamily, _keys.toSet());
    for (final k in _keys) {
      expect(syncRoutes[k]!.defaultScope, SyncScope.clan, reason: k);
    }
  });

  test('quỹ họ không còn gửi vào nhà', () async {
    await engine.start(familyId: _fid);
    state.setFundAccount(const FundAccount(
      bankBin: '970415',
      accountNo: '123456',
      accountName: 'QUY HO',
    ));
    final c = state.createFundCampaign(title: 'Giỗ tổ')!;
    state.recordFundContribution(
        campaignId: c.id, personName: 'Bác Cả', amount: 100000);
    await engine.flush();
    await _settle();
    expect(await docs('fundAccount'), isEmpty);
    expect(await docs('fundEntries'), isEmpty);
    expect(await docs('fundCampaigns'), isEmpty);
  });

  test('khuyến học không còn gửi vào nhà', () async {
    await engine.start(familyId: _fid);
    state.openScholarshipRoundForTest();
    state.submitScholarship(studentName: 'Bé An', achievement: 'HSG');
    state.addScholarshipAward(const ScholarshipAward(
      id: 'aw_1',
      studentName: 'Bé An',
      achievement: 'HSG',
      schoolYear: '2025-2026',
      rewardAmount: 500000,
    ));
    await engine.flush();
    await _settle();
    expect(await docs('scholarshipSubmissions'), isEmpty);
    expect(await docs('scholarshipRounds'), isEmpty);
    expect(await docs('scholarshipAwards'), isEmpty);
  });

  test('nâng cấp không xoá quỹ trên máy khác', () async {
    state.setFundAccount(const FundAccount(
      bankBin: '970415',
      accountNo: '123456',
      accountName: 'QUY HO',
    ));
    final c = state.createFundCampaign(title: 'Giỗ tổ')!;
    state.recordFundContribution(
        campaignId: c.id, personName: 'Bác Cả', amount: 100000);
    state.recordFundContribution(
        campaignId: c.id, personName: 'Chú Tuấn', amount: 200000);
    state.addScholarshipAward(const ScholarshipAward(
      id: 'aw_mig',
      studentName: 'Bé An',
      achievement: 'HSG',
      schoolYear: '2025-2026',
      rewardAmount: 500000,
    ));
    await state.flushPersistence();
    final entries = (state.toJson()['fundEntries'] as List)
        .cast<Map<String, dynamic>>()
        .toList();
    final awards = (state.toJson()['scholarshipAwards'] as List)
        .cast<Map<String, dynamic>>()
        .toList();
    final fundAcc = state.toJson()['fundAccount'];
    expect(entries.length, greaterThanOrEqualTo(2));
    // Như phần 1 đã gửi: shadow và server đều có các khoản này, fundAccount và scholarshipAwards.
    await remote.apply([
      UpsertOp('families/$_fid/fundAccount', 'value', {'value': fundAcc}),
      for (final e in entries)
        UpsertOp('families/$_fid/fundEntries', e['id'] as String, e),
      for (final a in awards)
        UpsertOp('families/$_fid/scholarshipAwards', a['id'] as String, a),
    ], deviceId: 'old');
    await store.writeJson('sync_shadow_$_fid', {
      'fundAccount': fundAcc,
      'fundEntries': entries,
      'scholarshipAwards': awards,
    });
    final before = state.toJson()['fundEntries'] as List;

    await engine.start(familyId: _fid);
    await engine.flush();
    await _settle();

    expect((await docs('fundAccount')).length, 1);
    expect((await docs('fundEntries')).length, entries.length);
    expect((await docs('scholarshipAwards')).length, awards.length);
    final shadow = await store.readJson('sync_shadow_$_fid');
    expect(shadow, isNotNull);
    for (final k in _keys) {
      expect(shadow!.containsKey(k), isFalse, reason: k);
    }
    expect((state.toJson()['fundEntries'] as List).length, before.length);
    expect(state.scholarshipAwards.any((x) => x.id == 'aw_mig'), isTrue);
    expect(state.fundAccount.accountNo, '123456');
  });

  test('máy cũ gửi quỹ vào nhà thì máy mới bỏ qua', () async {
    await engine.start(familyId: _fid);
    await _settle();
    final n = (state.toJson()['fundEntries'] as List).length;
    await MemoryRemoteStore.client(backend, 'old').apply([
      const UpsertOp('families/$_fid/fundAccount', 'value', {
        'value': {'bankBin': '999', 'accountNo': '000', 'accountName': 'CU'}
      }),
      const UpsertOp('families/$_fid/fundEntries', 'x',
          {'id': 'x', 'campaignId': 'c', 'kind': 'in', 'amount': 1}),
      const UpsertOp('families/$_fid/scholarshipSubmissions', 'y',
          {'id': 'y', 'studentName': 'Bé', 'achievement': 'a'}),
      const UpsertOp('families/$_fid/scholarshipAwards', 'z', {
        'id': 'z',
        'studentName': 'Bé Z',
        'achievement': 'a',
        'schoolYear': '2025-2026',
        'rewardAmount': 1000,
      }),
    ], deviceId: 'old');
    await _settle();
    await engine.flush();
    await _settle();
    final json = state.toJson();
    expect(state.fundAccount.isSet, isFalse);
    expect((json['fundEntries'] as List).length, n);
    expect((json['fundEntries'] as List).any((e) => e['id'] == 'x'), isFalse);
    expect((json['scholarshipSubmissions'] as List).any((e) => e['id'] == 'y'),
        isFalse);
    expect((json['scholarshipAwards'] as List).any((e) => e['id'] == 'z'),
        isFalse);
  });

  test('clearFamilyData giữ nguyên fundAccount và bản ghi quỹ/khuyến học', () {
    state.setFundAccount(const FundAccount(
      bankBin: '970415',
      accountNo: '654321',
      accountName: 'QUY HO',
    ));
    final c = state.createFundCampaign(title: 'Tu sửa')!;
    state.recordFundContribution(
        campaignId: c.id, personName: 'Chú Hai', amount: 500000);
    state.openScholarshipRoundForTest();
    state.submitScholarship(studentName: 'Bé Bình', achievement: 'HSG');
    state.addScholarshipAward(const ScholarshipAward(
      id: 'aw_keep',
      studentName: 'Bé Bình',
      achievement: 'HSG',
      schoolYear: '2025-2026',
      rewardAmount: 500000,
    ));

    state.clearFamilyData();

    expect(state.fundAccount.isSet, isTrue);
    expect(state.fundAccount.accountNo, '654321');
    expect(state.fundCampaigns.any((x) => x.id == c.id), isTrue);
    expect(state.fundEntriesFor(c.id).isNotEmpty, isTrue);
    expect(state.scholarshipSubmissions.any((x) => x.studentName == 'Bé Bình'),
        isTrue);
    expect(state.scholarshipAwards.any((x) => x.id == 'aw_keep'), isTrue);
  });
}
