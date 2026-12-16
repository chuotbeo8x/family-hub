import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:flutter_test/flutter_test.dart';

const _clanId = 'C1';

class _RecordingRemote implements RemoteStore {
  _RecordingRemote(this._inner);

  final MemoryRemoteStore _inner;
  final List<List<RemoteOp>> batches = [];

  bool get offline => _inner.offline;
  set offline(bool v) => _inner.offline = v;

  List<RemoteOp> get allOps => [for (final b in batches) ...b];

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    await _inner.apply(ops, deviceId: deviceId);
    batches.add(ops);
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(
        collectionPath,
        serverOnly: serverOnly,
        filter: filter,
      );

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      _inner.getDoc(collectionPath, id);
}

class _ClanFundDevice {
  _ClanFundDevice(
    this.id,
    this.backend, {
    LocalKeyValueStore? store,
  }) : store = store ?? MemoryKeyValueStore();

  final String id;
  final MemoryBackend backend;
  final LocalKeyValueStore store;
  late FamilyHubState state;
  late _RecordingRemote remote;
  late SyncEngine engine;

  void createFresh({required String fullName}) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: fullName,
      familyName: 'Nhà $id',
    );
    _wire();
  }

  Future<void> reopen() async {
    state = FamilyHubState(storage: store);
    await state.loadFromStorage();
    _wire();
  }

  void _wire() {
    remote = _RecordingRemote(MemoryRemoteStore.client(backend, id));
    engine = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
      space: SyncSpaceConfig.clan(
        state,
        clanSide: () => state.spaceSettings(AppSpace.clan).clanSide,
      ),
    );
  }

  Future<void> start([String cid = _clanId]) => engine.startSpace(cid);
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late MemoryBackend backend;
  late _ClanFundDevice a;
  late _ClanFundDevice b;

  setUp(() async {
    backend = MemoryBackend();
    a = _ClanFundDevice('A', backend)..createFresh(fullName: 'Thủ quỹ A');
    b = _ClanFundDevice('B', backend)..createFresh(fullName: 'Thủ quỹ B');
    await a.start();
    await b.start();
    await _settle();
  });

  tearDown(() async {
    await a.engine.stop();
    await b.engine.stop();
  });

  test('hai thủ quỹ cùng ghi lúc mất mạng', () async {
    final c = a.state.createFundCampaign(title: 'Giỗ tổ 2027')!;
    await a.engine.flush();
    await _settle();
    expect(b.state.fundCampaignById(c.id), isNotNull);

    a.remote.offline = true;
    b.remote.offline = true;

    a.state.recordFundContribution(
      campaignId: c.id,
      personName: 'Bác Cả',
      amount: 100000,
    );
    a.state.recordFundContribution(
      campaignId: c.id,
      personName: 'Chú Hai',
      amount: 200000,
    );
    a.state.recordFundContribution(
      campaignId: c.id,
      personName: 'Cô Ba',
      amount: 300000,
    );

    b.state.recordFundContribution(
      campaignId: c.id,
      personName: 'Anh Tư',
      amount: 400000,
    );
    b.state.recordFundContribution(
      campaignId: c.id,
      personName: 'Chị Năm',
      amount: 500000,
    );
    b.state.recordFundContribution(
      campaignId: c.id,
      personName: 'Em Sáu',
      amount: 600000,
    );

    await a.engine.flush();
    await b.engine.flush();
    expect(a.engine.status.value, SyncStatus.offline);
    expect(b.engine.status.value, SyncStatus.offline);

    a.remote.offline = false;
    b.remote.offline = false;
    await a.engine.flush();
    await _settle();
    await b.engine.flush();
    await _settle();

    expect(a.state.fundEntriesFor(c.id), hasLength(6));
    expect(b.state.fundEntriesFor(c.id), hasLength(6));
    const expectedTotal = 100000 + 200000 + 300000 + 400000 + 500000 + 600000;
    expect(a.state.fundTotals(c.id).collected, expectedTotal);
    expect(b.state.fundTotals(c.id).collected, expectedTotal);

    final serverEntries = await a.remote.fetchAll('clans/$_clanId/fundEntries');
    expect(serverEntries, hasLength(6));
    expect(
      a.remote.allOps.where((op) => op.path.startsWith('families/')),
      isEmpty,
    );
    expect(
      b.remote.allOps.where((op) => op.path.startsWith('families/')),
      isEmpty,
    );
  });

  test('khoản chờ rồi xác nhận', () async {
    final c = a.state.createFundCampaign(title: 'Tu sửa từ đường')!;
    await a.engine.flush();
    await _settle();

    final e = b.state.recordFundContribution(
      campaignId: c.id,
      personName: 'Chú Bảy',
      personId: 'p_bay',
      amount: 500000,
      units: 1,
      note: 'Tôi đã chuyển khoản',
      byTransfer: true,
    )!;
    expect(e.confirmed, isFalse);

    await b.engine.flush();
    await _settle();

    expect(a.state.fundTotals(c.id).pending, 500000);
    expect(a.state.fundTotals(c.id).collected, 0);
    expect(b.state.fundTotals(c.id).pending, 500000);
    expect(b.state.fundTotals(c.id).collected, 0);

    expect(a.state.confirmFundEntry(e.id), isTrue);
    await a.engine.flush();
    await _settle();

    final onB = b.state.fundEntryById(e.id)!;
    expect(onB.confirmed, isTrue);
    expect(onB.confirmedBy, 'Thủ quỹ A');
    expect(a.state.fundTotals(c.id).pending, 0);
    expect(a.state.fundTotals(c.id).collected, 500000);
    expect(b.state.fundTotals(c.id).pending, 0);
    expect(b.state.fundTotals(c.id).collected, 500000);
  });

  test('hai thủ quỹ cùng huỷ một khoản', () async {
    final c = a.state.createFundCampaign(title: 'Lễ giỗ tổ')!;
    final keep = a.state.recordFundContribution(
      campaignId: c.id,
      personName: 'Bác Cả',
      amount: 200000,
    )!;
    final x = a.state.recordFundContribution(
      campaignId: c.id,
      personName: 'Chú Tám',
      amount: 500000,
    )!;
    await a.engine.flush();
    await _settle();

    expect(b.state.fundEntryById(keep.id), isNotNull);
    expect(b.state.fundEntryById(x.id), isNotNull);
    expect(a.state.fundTotals(c.id).collected, 700000);
    expect(b.state.fundTotals(c.id).collected, 700000);

    a.remote.offline = true;
    b.remote.offline = true;

    final vA = a.state.voidFundEntry(x.id, reason: 'Ghi nhầm từ A');
    final vB = b.state.voidFundEntry(x.id, reason: 'Ghi nhầm từ B');
    expect(vA, isNotNull);
    expect(vB, isNotNull);
    expect(vA!.id, isNot(vB!.id));

    await a.engine.flush();
    await b.engine.flush();

    a.remote.offline = false;
    b.remote.offline = false;
    await a.engine.flush();
    await _settle();
    await b.engine.flush();
    await _settle();

    final aVoids = a.state
        .fundEntriesFor(c.id)
        .where((e) => e.isVoid && e.voidOf == x.id)
        .toList();
    final bVoids = b.state
        .fundEntriesFor(c.id)
        .where((e) => e.isVoid && e.voidOf == x.id)
        .toList();
    expect(aVoids, hasLength(2));
    expect(bVoids, hasLength(2));

    expect(a.state.fundTotals(c.id).collected, 200000);
    expect(b.state.fundTotals(c.id).collected, 200000);
  });

  test('không bao giờ xoá', () async {
    final c1 = a.state.createFundCampaign(title: 'Đợt 1')!;
    final c2 = a.state.createFundCampaign(title: 'Đợt 2')!;
    await a.engine.flush();
    await _settle();
    final e1 = a.state.recordFundContribution(
      campaignId: c1.id,
      personName: 'Bác Cả',
      amount: 500000,
    )!;
    final e2 = b.state.recordFundContribution(
      campaignId: c1.id,
      personName: 'Cô Chín',
      amount: 300000,
      byTransfer: true,
    )!;
    await a.engine.flush();
    await _settle();
    await b.engine.flush();
    await _settle();

    a.state.rejectFundEntry(e2.id, reason: 'Chưa nhận được');
    a.state.voidFundEntry(e1.id, reason: 'Ghi sai');
    a.state.recordFundContribution(
      campaignId: c1.id,
      personName: 'Chú Mười',
      amount: 400000,
    );
    a.state.carryFundBalance(c1.id, c2.id);
    await a.engine.flush();
    await _settle();

    final deleteFundOps = [
      ...a.remote.allOps,
      ...b.remote.allOps,
    ].whereType<DeleteOp>().where((op) => op.path.endsWith('/fundEntries'));
    expect(deleteFundOps, isEmpty);

    // Kể cả khi server phát sự kiện xoá hoặc applyRemoteJson thiếu bản ghi cũ,
    // máy vẫn giữ nguyên các bút toán.
    final countBefore = a.state.fundEntriesFor(c1.id).length;
    await MemoryRemoteStore.client(backend, 'ROGUE').apply([
      DeleteOp('clans/$_clanId/fundEntries', e1.id),
    ], deviceId: 'ROGUE');
    await _settle();
    expect(a.state.fundEntryById(e1.id), isNotNull);
    expect(a.state.fundEntriesFor(c1.id), hasLength(countBefore));

    a.state.applyRemoteJson(const {'fundEntries': <dynamic>[]});
    expect(a.state.fundEntryById(e1.id), isNotNull);
    expect(a.state.fundEntriesFor(c1.id), hasLength(countBefore));
  });

  test('số tiền không đổi từ xa và bảo vệ trường bất biến', () async {
    final c = a.state.createFundCampaign(title: 'Khuyến học')!;
    await a.engine.flush();
    await _settle();
    final x = a.state.recordFundContribution(
      campaignId: c.id,
      personName: 'Bác Cả',
      personId: 'p_ca',
      amount: 500000,
      units: 2,
      note: 'Đóng góp thật',
    )!;
    final pending = b.state.recordFundContribution(
      campaignId: c.id,
      personName: 'Cô Lan',
      personId: 'p_lan',
      amount: 300000,
      units: 1,
      note: 'Chuyển khoản gốc',
      byTransfer: true,
    )!;
    await a.engine.flush();
    await _settle();
    await b.engine.flush();
    await _settle();

    // Ghi thẳng vào backend một bản x với amount bị sửa.
    final rogue = MemoryRemoteStore.client(backend, 'ROGUE');
    await rogue.apply([
      UpsertOp('clans/$_clanId/fundEntries', x.id, {
        ...x.toJson(),
        'amount': 9999999,
        'personName': 'Kẻ gian',
        'note': 'Đã bị sửa',
        'confirmed': false,
        'confirmedBy': '',
      }),
    ], deviceId: 'ROGUE');
    await _settle();

    final xOnA = a.state.fundEntryById(x.id)!;
    expect(xOnA.amount, 500000);
    expect(xOnA.personName, 'Bác Cả');
    expect(xOnA.note, 'Đóng góp thật');
    expect(xOnA.confirmed, isTrue);
    expect(xOnA.confirmedBy, 'Thủ quỹ A');
    expect(a.state.fundTotals(c.id).collected, 500000);

    // Sau đó thêm khoản mới vẫn đồng bộ bình thường, không lỗi và không đổi x.
    final y = a.state.recordFundContribution(
      campaignId: c.id,
      personName: 'Chú Tư',
      amount: 100000,
    )!;
    await a.engine.flush();
    await _settle();
    expect(a.engine.status.value, SyncStatus.synced);
    expect(a.state.fundEntryById(x.id)!.amount, 500000);
    expect(b.state.fundEntryById(y.id)!.amount, 100000);

    // Khi xác nhận từ false -> true qua applyRemoteJson, chỉ cập nhật confirmed và confirmedBy;
    // mọi trường khác (amount, kind, campaignId, personId, personName, units, note, atIso,
    // receiptPath, voidOf, recordedBy) vẫn giữ bản trên máy.
    a.state.applyRemoteJson({
      'fundEntries': [
        {
          ...pending.toJson(),
          'campaignId': 'fund_khac',
          'kind': 'out',
          'personName': 'Tên giả',
          'personId': 'p_gia',
          'amount': 123,
          'units': 99,
          'note': 'Ghi chú giả',
          'atIso': '2000-01-01T00:00:00.000',
          'confirmed': true,
          'confirmedBy': 'Thủ quỹ B',
          'voidOf': x.id,
          'receiptPath': '/tmp/fake.jpg',
          'recordedBy': 'Người giả',
        },
      ],
    });
    final confirmedOnA = a.state.fundEntryById(pending.id)!;
    expect(confirmedOnA.confirmed, isTrue);
    expect(confirmedOnA.confirmedBy, 'Thủ quỹ B');
    expect(confirmedOnA.campaignId, c.id);
    expect(confirmedOnA.kind, 'in');
    expect(confirmedOnA.personName, 'Cô Lan');
    expect(confirmedOnA.personId, 'p_lan');
    expect(confirmedOnA.amount, 300000);
    expect(confirmedOnA.units, 1);
    expect(confirmedOnA.note, 'Chuyển khoản gốc');
    expect(confirmedOnA.atIso, pending.atIso);
    expect(confirmedOnA.voidOf, isNull);
    expect(confirmedOnA.receiptPath, isNull);
    expect(confirmedOnA.recordedBy, pending.recordedBy);

    // Không cho lật ngược confirmed từ true -> false và không đổi confirmedBy sau khi đã xác nhận.
    a.state.applyRemoteJson({
      'fundEntries': [
        {
          ...confirmedOnA.toJson(),
          'confirmed': false,
          'confirmedBy': 'Ai đó',
        },
      ],
    });
    expect(a.state.fundEntryById(pending.id)!.confirmed, isTrue);
    expect(a.state.fundEntryById(pending.id)!.confirmedBy, 'Thủ quỹ B');

    // Lỗi giữa lô ở applyRemoteJson phải hoàn tác sạch cả fundEntries (kể cả khoản mới và xác nhận).
    final pending2 = a.state.recordFundContribution(
      campaignId: c.id,
      personName: 'Cô Mai',
      amount: 150000,
      byTransfer: true,
    )!;
    expect(pending2.confirmed, isFalse);
    final beforeRollback = a.state.fundEntriesFor(c.id).length;
    expect(
      () => a.state.applyRemoteJson({
        'fundEntries': [
          {
            'id': 'fe_rollback_new',
            'campaignId': c.id,
            'kind': 'in',
            'personName': 'Khoản lỗi lô',
            'amount': 999000,
            'atIso': DateTime.now().toIso8601String(),
          },
          {
            ...pending2.toJson(),
            'confirmed': true,
            'confirmedBy': 'Thủ quỹ B',
          },
        ],
        'tasks': 'KHONG_PHAI_DANH_SACH',
      }),
      throwsA(anything),
    );
    expect(a.state.fundEntryById('fe_rollback_new'), isNull);
    expect(a.state.fundEntryById(pending2.id)!.confirmed, isFalse);
    expect(a.state.fundEntryById(pending2.id)!.confirmedBy, '');
    expect(a.state.fundEntriesFor(c.id), hasLength(beforeRollback));
  });

  test('200 khoản liền nhau có id khác nhau và id mẫu cũ giữ nguyên', () async {
    final c = a.state.createFundCampaign(title: 'Đợt lớn')!;
    expect(c.id, matches(RegExp(r'^fund_\d+_[0-9a-z]{6}$')));

    final ids = <String>[];
    for (var i = 0; i < 200; i++) {
      final entry = a.state.recordFundContribution(
        campaignId: c.id,
        personName: 'Thành viên $i',
        amount: 100000 + i,
      )!;
      ids.add(entry.id);
    }

    expect(ids, hasLength(200));
    expect(ids.toSet(), hasLength(200));
    for (final id in ids) {
      expect(id, matches(RegExp(r'^fe_\d+_[0-9a-z]{6}$')));
    }

    final expense = a.state.recordFundExpense(
      campaignId: c.id,
      title: 'Chi thử',
      amount: 50000,
    )!;
    expect(expense.id, matches(RegExp(r'^fe_\d+_[0-9a-z]{6}$')));

    final voided = a.state.voidFundEntry(expense.id, reason: 'Huỷ thử')!;
    expect(voided.id, matches(RegExp(r'^fe_\d+_[0-9a-z]{6}$')));

    final c2 = a.state.createFundCampaign(title: 'Đợt kế tiếp')!;
    expect(a.state.carryFundBalance(c.id, c2.id), isTrue);
    final carryOut = a.state.fundEntriesFor(c.id).where((e) => e.isOut).toList();
    final carryIn = a.state.fundEntriesFor(c2.id);
    expect(carryOut.map((e) => e.id).toSet(), hasLength(2));
    expect(carryIn.single.id, matches(RegExp(r'^fe_\d+_[0-9a-z]{6}$')));

    // Id mẫu cũ vẫn giữ nguyên ở chế độ mẫu.
    final sample = FamilyHubState.sample();
    expect(sample.fundCampaignById('fund_gioto'), isNotNull);
    expect(sample.fundEntryById('fe_1'), isNotNull);
  });

  test('khôi phục bản sao lưu và đọc lại kho vẫn giữ nguyên bản đã lưu', () async {
    final store = MemoryKeyValueStore();
    final s = FamilyHubState(storage: store)
      ..completeOnboardingCreateNew(fullName: 'Thủ quỹ', familyName: 'Nhà');
    final c = s.createFundCampaign(title: 'Quỹ năm nay')!;
    final e1 = s.recordFundContribution(
      campaignId: c.id,
      personName: 'Người 1',
      amount: 250000,
      byTransfer: true,
    )!;
    final backupBeforeConfirm = s.exportBackupJson();

    s.confirmFundEntry(e1.id);
    s.recordFundContribution(
      campaignId: c.id,
      personName: 'Người 2',
      amount: 350000,
    );
    await s.flushPersistence();

    expect(s.importBackupJson(backupBeforeConfirm), isTrue);
    expect(s.fundEntriesFor(c.id), hasLength(1));
    expect(s.fundEntryById(e1.id)!.confirmed, isFalse);

    final reloaded = FamilyHubState(storage: store);
    await reloaded.loadFromStorage();
    expect(reloaded.fundEntriesFor(c.id), hasLength(1));
    expect(reloaded.fundEntryById(e1.id)!.confirmed, isFalse);
  });
}
