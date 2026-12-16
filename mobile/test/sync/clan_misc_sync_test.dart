import 'dart:convert';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:flutter_test/flutter_test.dart';

const _clanId = 'C1';
const _familyId = 'F1';

class _RecordingRemote implements RemoteStore {
  _RecordingRemote(this._inner);

  final MemoryRemoteStore _inner;
  final List<List<RemoteOp>> batches = [];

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

class _ClanMiscDevice {
  _ClanMiscDevice(
    this.id,
    this.backend, {
    LocalKeyValueStore? store,
  }) : store = store ?? MemoryKeyValueStore();

  final String id;
  final MemoryBackend backend;
  final LocalKeyValueStore store;
  late FamilyHubState state;
  late _RecordingRemote clanRemote;
  late SyncEngine clanEngine;
  _RecordingRemote? familyRemote;
  SyncEngine? familyEngine;

  void createFresh({required String fullName}) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: fullName,
      familyName: 'Nhà $id',
    );
    _wireClan();
  }

  void _wireClan() {
    clanRemote = _RecordingRemote(MemoryRemoteStore.client(backend, id));
    clanEngine = SyncEngine(
      state: state,
      remote: clanRemote,
      local: store,
      deviceId: id,
      space: SyncSpaceConfig.clan(
        state,
        clanSide: () => state.spaceSettings(AppSpace.clan).clanSide,
      ),
    );
  }

  void wireFamily() {
    familyRemote = _RecordingRemote(MemoryRemoteStore.client(backend, id));
    familyEngine = SyncEngine(
      state: state,
      remote: familyRemote!,
      local: store,
      deviceId: id,
    );
  }

  Future<void> startClan([String cid = _clanId]) => clanEngine.startSpace(cid);

  Future<void> startFamily([String fid = _familyId]) =>
      familyEngine!.start(familyId: fid);

  Future<void> stopAll() async {
    await clanEngine.stop();
    await familyEngine?.stop();
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<Map<String, dynamic>> _dumpSpaceDocs(
  RemoteStore remote,
  String root,
  String spaceId,
) async {
  final collections = <String>{
    for (final r in syncRoutes.values) r.collection,
    for (final r in clanVirtualRoutes.values) r.collection,
    'members',
  };
  final out = <String, dynamic>{};
  for (final coll in collections) {
    final docs = await remote.fetchAll('$root/$spaceId/$coll');
    if (docs.isNotEmpty) out[coll] = docs;
  }
  return out;
}

List<TreeChangeRequest> _treeChangesOf(FamilyHubState state) {
  final raw = state.toJson()['treeChanges'] as List<dynamic>;
  return [
    for (final item in raw)
      TreeChangeRequest.fromJson(Map<String, dynamic>.from(item as Map)),
  ];
}

void main() {
  late MemoryBackend backend;
  late _ClanMiscDevice a;
  late _ClanMiscDevice b;

  setUp(() async {
    backend = MemoryBackend();
    a = _ClanMiscDevice('A', backend)..createFresh(fullName: 'Trưởng ban A');
    b = _ClanMiscDevice('B', backend)..createFresh(fullName: 'Thành viên B');
    await a.startClan();
    await b.startClan();
    await _settle();
  });

  tearDown(() async {
    await a.stopAll();
    await b.stopAll();
  });

  Future<void> setupClanBoardAndMember() async {
    a.state.createClan(name: 'Họ Nguyễn Văn');
    a.state.setSpace(AppSpace.family);
    a.state.updateSpaceSettings(
      a.state.spaceSettings(AppSpace.clan).copyWith(
        name: 'Họ Nguyễn Văn',
        members: [
          SpaceMember(
            id: 'cm_a',
            personId: a.state.myPersonId,
            name: 'Trưởng ban A',
            relation: 'Trưởng ban',
            role: 'Quản trị',
            accessLevel: SpaceAccessLevel.admin,
          ),
          SpaceMember(
            id: 'cm_b',
            personId: b.state.myPersonId,
            name: 'Thành viên B',
            relation: 'Thành viên',
            role: 'Thành viên họ',
            accessLevel: SpaceAccessLevel.member,
          ),
        ],
      ),
    );
    await a.clanEngine.flush();
    await _settle();
  }

  test('hồ sơ khuyến học: B gửi, A duyệt, B thấy status mới ở clans/C1',
      () async {
    await setupClanBoardAndMember();
    expect(a.state.canReviewScholarship, isTrue);
    expect(b.state.canReviewScholarship, isFalse);

    expect(
      a.state.saveScholarshipRound(
        const ScholarshipRound(
          id: '',
          schoolYear: '2026–2027',
          deadline: '31/12/2099',
          awardDate: '15/01/2100',
        ),
      ),
      isTrue,
    );
    final round = a.state.openScholarshipRound!;
    expect(round.id, matches(RegExp(r'^sr_\d+_[0-9a-z]{6}$')));

    await a.clanEngine.flush();
    await _settle();
    expect(b.state.openScholarshipRound?.id, round.id);

    final sub = b.state.submitScholarship(
      studentName: 'Cháu Minh',
      personId: 'p_minh',
      achievement: 'Giải Nhất Toán tỉnh',
      category: 'hsg_tinh',
    )!;
    expect(sub.id, matches(RegExp(r'^ss_\d+_[0-9a-z]{6}$')));
    expect(sub.roundId, round.id);

    await b.clanEngine.flush();
    await _settle();

    final serverSubs =
        await a.clanRemote.fetchAll('clans/$_clanId/scholarshipSubmissions');
    expect(serverSubs.keys, contains(sub.id));
    expect(serverSubs[sub.id]!['status'], 'pending');
    expect(await _dumpSpaceDocs(a.clanRemote, 'families', _clanId), isEmpty);
    expect(await _dumpSpaceDocs(a.clanRemote, 'families', _familyId), isEmpty);

    expect(
      a.state.pendingScholarships.any((s) => s.id == sub.id),
      isTrue,
    );
    expect(
      a.state.reviewScholarship(sub.id, approve: true, reward: 500000),
      isTrue,
    );
    await a.clanEngine.flush();
    await _settle();

    final subOnB =
        b.state.scholarshipSubmissions.firstWhere((s) => s.id == sub.id);
    expect(subOnB.status, 'approved');
    final awardOnB =
        b.state.scholarshipAwards.firstWhere((x) => x.id == 'aw_${sub.id}');
    expect(awardOnB.rewardAmount, 500000);
    expect(awardOnB.claimed, isFalse);
    expect(awardOnB.spaceOwner, AppSpace.clan);

    final serverAwards =
        await a.clanRemote.fetchAll('clans/$_clanId/scholarshipAwards');
    expect(serverAwards.keys, contains('aw_${sub.id}'));
    expect(await _dumpSpaceDocs(a.clanRemote, 'families', _clanId), isEmpty);
    expect(await _dumpSpaceDocs(a.clanRemote, 'families', _familyId), isEmpty);

    // Trả lại rồi nộp lại vẫn đồng bộ bình thường.
    final subReject = b.state.submitScholarship(
      studentName: 'Cháu Bảo',
      personId: 'p_bao',
      achievement: 'HSG Toán',
      category: 'hsg_truong',
    )!;
    await b.clanEngine.flush();
    await _settle();
    expect(
      a.state.reviewScholarship(subReject.id, approve: false, note: 'Thiếu ảnh'),
      isTrue,
    );
    await a.clanEngine.flush();
    await _settle();
    expect(
      b.state.scholarshipSubmissions
          .firstWhere((s) => s.id == subReject.id)
          .reviewNote,
      'Thiếu ảnh',
    );
    expect(
      b.state.resubmitScholarship(
        subReject.id,
        achievement: 'HSG Toán (đủ ảnh)',
        category: 'hsg_truong',
        photoPath: '/tmp/cert.jpg',
      ),
      isTrue,
    );
    await b.clanEngine.flush();
    await _settle();
    final resubOnA = a.state.scholarshipSubmissions
        .firstWhere((s) => s.id == subReject.id);
    expect(resubOnA.status, 'pending');
    expect(resubOnA.reviewNote, '');
    expect(resubOnA.photoPath, '/tmp/cert.jpg');
  });

  test('rút hồ sơ: B rút khi còn pending thì A không còn hồ sơ đó', () async {
    await setupClanBoardAndMember();
    b.state.openScholarshipRoundForTest();

    final sub = b.state.submitScholarship(
      studentName: 'Cháu Lan',
      personId: 'p_lan',
      achievement: 'Học sinh giỏi',
      category: 'hsg_truong',
    )!;
    await b.clanEngine.flush();
    await _settle();

    expect(
      a.state.scholarshipSubmissions.any((s) => s.id == sub.id),
      isTrue,
    );

    expect(b.state.withdrawScholarship(sub.id), isTrue);
    await b.clanEngine.flush();
    await _settle();

    expect(
      a.state.scholarshipSubmissions.any((s) => s.id == sub.id),
      isFalse,
    );
    final serverSubs =
        await a.clanRemote.fetchAll('clans/$_clanId/scholarshipSubmissions');
    expect(serverSubs.keys, isNot(contains(sub.id)));
  });

  test('trao thưởng ghi chi vào quỹ: B nhận cả award và khoản out trong fundEntries',
      () async {
    await setupClanBoardAndMember();

    final campaign = a.state.createFundCampaign(title: 'Quỹ Khuyến học 2026')!;
    a.state.recordFundContribution(
      campaignId: campaign.id,
      personName: 'Bác Cả',
      amount: 2000000,
    );
    a.state.saveScholarshipRound(
      ScholarshipRound(
        id: '',
        schoolYear: '2026–2027',
        deadline: '31/12/2099',
        awardDate: '15/01/2100',
        fundCampaignId: campaign.id,
      ),
    );
    final round = a.state.openScholarshipRound!;
    expect(round.id, matches(RegExp(r'^sr_\d+_[0-9a-z]{6}$')));
    await a.clanEngine.flush();
    await _settle();
    expect(b.state.scholarshipRoundById(round.id), isNotNull);

    final sub = b.state.submitScholarship(
      studentName: 'Cháu Hùng',
      personId: 'p_hung',
      achievement: 'Đỗ Đại học Bách khoa',
      category: 'dai_hoc',
    )!;
    await b.clanEngine.flush();
    await _settle();

    expect(
      a.state.reviewScholarship(sub.id, approve: true, reward: 1000000),
      isTrue,
    );
    expect(a.state.markScholarshipAwarded('aw_${sub.id}'), isTrue);
    await a.clanEngine.flush();
    await _settle();

    final awardOnB =
        b.state.scholarshipAwards.firstWhere((x) => x.id == 'aw_${sub.id}');
    expect(awardOnB.claimed, isTrue);
    expect(awardOnB.fundEntryId, matches(RegExp(r'^fe_\d+_[0-9a-z]{6}$')));

    final outEntry = b.state.fundEntryById(awardOnB.fundEntryId);
    expect(outEntry, isNotNull);
    expect(outEntry!.kind, 'out');
    expect(outEntry.amount, 1000000);
    expect(outEntry.campaignId, campaign.id);
    expect(b.state.fundTotals(campaign.id).spent, 1000000);
    expect(b.state.fundTotals(campaign.id).balance, 1000000);

    final serverAwards =
        await a.clanRemote.fetchAll('clans/$_clanId/scholarshipAwards');
    final serverEntries =
        await a.clanRemote.fetchAll('clans/$_clanId/fundEntries');
    expect(serverAwards.keys, contains('aw_${sub.id}'));
    expect(serverEntries.keys, contains(awardOnB.fundEntryId));
    expect(serverEntries[awardOnB.fundEntryId]!['kind'], 'out');
    expect(await _dumpSpaceDocs(a.clanRemote, 'families', _clanId), isEmpty);
    expect(await _dumpSpaceDocs(a.clanRemote, 'families', _familyId), isEmpty);
    expect(
      a.clanRemote.allOps.where((op) => op.path.startsWith('families/')),
      isEmpty,
    );

    // Huỷ trao thưởng ghi bút toán điều chỉnh, B thấy spent về 0.
    expect(a.state.undoScholarshipAwarded('aw_${sub.id}'), isTrue);
    await a.clanEngine.flush();
    await _settle();
    final awardAfterUndo =
        b.state.scholarshipAwards.firstWhere((x) => x.id == 'aw_${sub.id}');
    expect(awardAfterUndo.claimed, isFalse);
    expect(awardAfterUndo.fundEntryId, isEmpty);
    expect(b.state.fundTotals(campaign.id).spent, 0);
    expect(b.state.isFundEntryVoided(outEntry.id), isTrue);
  });

  test('đề nghị sửa cây: B gửi đề nghị, A duyệt, B thấy approved ở clans/C1',
      () async {
    await setupClanBoardAndMember();

    a.state.genealogy.addMember(
      const ClanMember(
        id: 'p_cu',
        name: 'Cụ Tổ',
        relation: 'Tổ tiên',
        branch: 'Chi 1',
        generation: 1,
        isAlive: false,
        side: 'PATERNAL',
      ),
    );
    a.state.genealogy.addMember(
      const ClanMember(
        id: 'p_dup',
        name: 'Ông Trùng',
        relation: 'Bác',
        branch: 'Chi 1',
        generation: 2,
        isAlive: true,
        side: 'PATERNAL',
      ),
    );
    await a.clanEngine.flush();
    await _settle();

    final req = b.state.requestTreeChange(
      personId: 'p_cu',
      kind: 'structure',
      note: 'Đính chính đời thứ nhất',
    )!;
    expect(req.id, matches(RegExp(r'^tcr_\d+_[0-9a-z]{6}$')));
    expect(req.status, 'pending');

    await b.clanEngine.flush();
    await _settle();

    expect(a.state.pendingTreeChanges.any((r) => r.id == req.id), isTrue);
    final serverTreeChanges =
        await a.clanRemote.fetchAll('clans/$_clanId/treeChanges');
    expect(serverTreeChanges.keys, contains(req.id));
    expect(await _dumpSpaceDocs(a.clanRemote, 'families', _clanId), isEmpty);

    // Thành viên thường không tự duyệt được đề nghị sửa cây.
    b.state.resolveTreeChange(req.id, approve: true);
    expect(
      _treeChangesOf(b.state).firstWhere((r) => r.id == req.id).status,
      'pending',
    );

    a.state.resolveTreeChange(req.id, approve: true);
    await a.clanEngine.flush();
    await _settle();

    final reqOnB = _treeChangesOf(b.state).firstWhere((r) => r.id == req.id);
    expect(reqOnB.status, 'approved');
    expect(b.state.pendingTreeChanges.any((r) => r.id == req.id), isFalse);

    // Đề nghị xoá người khi được duyệt cũng đồng bộ xoá người trên B.
    final reqRemove = b.state.requestTreeChange(
      personId: 'p_dup',
      kind: 'remove',
      note: 'Trùng hồ sơ',
    )!;
    await b.clanEngine.flush();
    await _settle();
    a.state.resolveTreeChange(reqRemove.id, approve: true);
    await a.clanEngine.flush();
    await _settle();

    expect(
      _treeChangesOf(b.state).firstWhere((r) => r.id == reqRemove.id).status,
      'approved',
    );
    expect(b.state.genealogy.findMember('p_dup'), isNull);

    // T6-M2: Từ chối đề nghị xoá người -> status thành rejected trên B và server, người vẫn còn.
    final reqReject = b.state.requestTreeChange(
      personId: 'p_cu',
      kind: 'remove',
      note: 'Đề nghị nhầm',
    )!;
    await b.clanEngine.flush();
    await _settle();
    a.state.resolveTreeChange(reqReject.id, approve: false);
    await a.clanEngine.flush();
    await _settle();
    expect(
      _treeChangesOf(b.state).firstWhere((r) => r.id == reqReject.id).status,
      'rejected',
    );
    expect(b.state.genealogy.findMember('p_cu'), isNotNull);
    expect(a.state.genealogy.findMember('p_cu'), isNotNull);
    final serverReject =
        await a.clanRemote.getDoc('clans/$_clanId/treeChanges', reqReject.id);
    expect(serverReject?['status'], 'rejected');
  });

  test('tin của họ: A gửi clanBroadcast sang B ở clans/C1/familyMessages, không sang families/',
      () async {
    await setupClanBoardAndMember();

    // Thành viên thường không tự mở bài mới ở bảng tin họ.
    expect(
      b.state.sendFamilyMessage(
        channel: MessageChannelType.clanBroadcast,
        content: 'Bài không có quyền',
      ),
      isNull,
    );

    final clanMsg = a.state.sendFamilyMessage(
      channel: MessageChannelType.clanBroadcast,
      content: 'Thông báo Giỗ Tổ ngày 10/3 âm lịch',
    )!;
    expect(clanMsg.id, matches(RegExp(r'^fmsg_\d+_[0-9a-z]{6}$')));

    // Tin của nhà không rò sang engine họ.
    final famMsg = a.state.sendFamilyMessage(
      channel: MessageChannelType.familyChat,
      content: 'Tối nay cả nhà ăn cơm lúc 19h',
    )!;

    await a.clanEngine.flush();
    await _settle();

    final bClanMsgs = b.state.messagesForChannel(MessageChannelType.clanBroadcast);
    expect(bClanMsgs.any((m) => m.id == clanMsg.id), isTrue);
    expect(
      b.state.messagesForChannel(MessageChannelType.familyChat)
          .any((m) => m.id == famMsg.id),
      isFalse,
    );

    // Thành viên trả lời trong luồng tin của họ vẫn đi đúng clans/C1.
    final reply = b.state.sendFamilyMessage(
      channel: MessageChannelType.clanBroadcast,
      content: 'Gia đình cháu xin có mặt đầy đủ',
      threadRootId: clanMsg.id,
    )!;
    expect(reply.id, matches(RegExp(r'^fmsg_\d+_[0-9a-z]{6}$')));
    await b.clanEngine.flush();
    await _settle();

    expect(
      a.state.threadReplies(clanMsg.id).any((m) => m.id == reply.id),
      isTrue,
    );

    final serverClanMsgs =
        await a.clanRemote.fetchAll('clans/$_clanId/familyMessages');
    expect(serverClanMsgs.keys, containsAll([clanMsg.id, reply.id]));
    expect(serverClanMsgs.keys, isNot(contains(famMsg.id)));
    expect(await _dumpSpaceDocs(a.clanRemote, 'families', _clanId), isEmpty);
    expect(await _dumpSpaceDocs(a.clanRemote, 'families', _familyId), isEmpty);
  });

  test('lời mời và nhận hồ sơ của nhà vẫn ở nhà, của họ ở họ', () async {
    a.wireFamily();
    b.wireFamily();
    await a.startFamily();
    await b.startFamily();
    await _settle();

    // Tạo hồ sơ chờ nhận ở cả nhà (F1) lẫn họ (C1) trên B để redeemInviteCode
    // sinh ProfileClaimRequest cho đúng từng không gian.
    b.state.addSpaceMember(
      AppSpace.family,
      const SpaceMember(
        id: 'fm_teo',
        personId: 'p_fam_teo',
        name: 'Lê Văn Tèo',
        relation: 'Em trai',
        role: 'Thành viên',
      ),
    );
    b.state.addSpaceMember(
      AppSpace.clan,
      const SpaceMember(
        id: 'cm_ty',
        personId: 'p_clan_ty',
        name: 'Nguyễn Văn Tý',
        relation: 'Cháu',
        role: 'Thành viên họ',
      ),
    );
    await b.familyEngine!.flush();
    await b.clanEngine.flush();
    await _settle();

    final famInv = a.state.createSpaceInvite(space: AppSpace.family)!;
    final clanInv = a.state.createSpaceInvite(space: AppSpace.clan)!;
    expect(famInv.id, matches(RegExp(r'^inv_\d+_[0-9a-z]{6}$')));
    expect(clanInv.id, matches(RegExp(r'^inv_\d+_[0-9a-z]{6}$')));

    await a.familyEngine!.flush();
    await a.clanEngine.flush();
    await _settle();

    final famServerInvites =
        await a.familyRemote!.fetchAll('families/$_familyId/spaceInvites');
    final clanServerInvites =
        await a.clanRemote.fetchAll('clans/$_clanId/spaceInvites');
    expect(famServerInvites.keys, contains(famInv.id));
    expect(famServerInvites.keys, isNot(contains(clanInv.id)));
    expect(clanServerInvites.keys, contains(clanInv.id));
    expect(clanServerInvites.keys, isNot(contains(famInv.id)));

    final famRedeem = b.state.redeemInviteCode(
      code: famInv.code,
      requesterName: 'Lê Văn Tèo',
      selectedTargetPersonId: 'p_fam_teo',
    );
    final clanRedeem = b.state.redeemInviteCode(
      code: clanInv.code,
      requesterName: 'Nguyễn Văn Tý',
      selectedTargetPersonId: 'p_clan_ty',
    );
    expect(famRedeem.pendingApproval, isTrue);
    expect(clanRedeem.pendingApproval, isTrue);
    expect(
      famRedeem.claimRequestId,
      matches(RegExp(r'^claim_\d+_[0-9a-z]{6}$')),
    );
    expect(
      clanRedeem.claimRequestId,
      matches(RegExp(r'^claim_\d+_[0-9a-z]{6}$')),
    );

    await b.familyEngine!.flush();
    await b.clanEngine.flush();
    await _settle();

    final famServerClaims =
        await a.familyRemote!.fetchAll('families/$_familyId/claimRequests');
    final clanServerClaims =
        await a.clanRemote.fetchAll('clans/$_clanId/claimRequests');
    expect(famServerClaims.keys, contains(famRedeem.claimRequestId));
    expect(famServerClaims.keys, isNot(contains(clanRedeem.claimRequestId)));
    expect(clanServerClaims.keys, contains(clanRedeem.claimRequestId));
    expect(clanServerClaims.keys, isNot(contains(famRedeem.claimRequestId)));

    // A duyệt cả hai và đồng bộ lại cho B đúng từng không gian.
    a.state.approveClaimRequest(famRedeem.claimRequestId!);
    a.state.approveClaimRequest(clanRedeem.claimRequestId!);
    await a.familyEngine!.flush();
    await a.clanEngine.flush();
    await _settle();

    expect(
      b.state.claimRequests
          .firstWhere((c) => c.id == famRedeem.claimRequestId)
          .status,
      ClaimRequestStatus.approved,
    );
    expect(
      b.state.claimRequests
          .firstWhere((c) => c.id == clanRedeem.claimRequestId)
          .status,
      ClaimRequestStatus.approved,
    );

    // T6-M2: Từ chối yêu cầu nhận hồ sơ trên họ đồng bộ sang B thành rejected.
    b.state.addSpaceMember(
      AppSpace.clan,
      const SpaceMember(
        id: 'cm_ngo',
        personId: 'p_clan_ngo',
        name: 'Nguyễn Văn Ngọ',
        relation: 'Cháu',
        role: 'Thành viên họ',
      ),
    );
    await b.clanEngine.flush();
    await _settle();
    final clanRejectRedeem = b.state.redeemInviteCode(
      code: clanInv.code,
      requesterName: 'Người Giả Mạo',
      selectedTargetPersonId: 'p_clan_ngo',
    );
    expect(clanRejectRedeem.pendingApproval, isTrue);
    await b.clanEngine.flush();
    await _settle();
    a.state.rejectClaimRequest(clanRejectRedeem.claimRequestId!);
    await a.clanEngine.flush();
    await _settle();
    expect(
      b.state.claimRequests
          .firstWhere((c) => c.id == clanRejectRedeem.claimRequestId)
          .status,
      ClaimRequestStatus.rejected,
    );
    final serverRejectedClaim = await a.clanRemote
        .getDoc('clans/$_clanId/claimRequests', clanRejectRedeem.claimRequestId!);
    expect(serverRejectedClaim?['status'], 'rejected');
  });

  test(
      'các route nhiều không gian phạm vi clan đồng bộ qua clans/C1 và không chạm families/',
      () async {
    await setupClanBoardAndMember();

    a.state.addCustomEvent(
      const CustomCalendarEvent(
        id: '',
        title: 'Lễ giỗ tổ mùa xuân',
        solarDate: SolarDate(day: 10, month: 4, year: 2027),
        lunarLabel: '4/3 âm',
        isClanAnniversary: true,
        spaceOwner: AppSpace.clan,
      ),
    );
    a.state.addHeritageArticle(
      const HeritageArticle(
        id: '',
        title: 'Văn khấn Giỗ Tổ',
        category: 'Văn cúng',
        author: 'Trưởng ban A',
        summary: 'Bài văn khấn chuẩn của họ',
        content: 'Kính cáo liệt tổ liệt tông...',
        updatedAt: '01/03/2027',
        spaceOwner: AppSpace.clan,
      ),
    );
    a.state.addExpense(
      const ExpenseRecord(
        id: '',
        title: 'Mua hương hoa từ đường',
        amount: 350000,
        category: 'Lễ giỗ & cúng tế',
        isShared: false,
        date: '01/03/2027',
        spaceOwner: AppSpace.clan,
      ),
    );
    a.state.addTask(
      const HouseholdTask(
        id: '',
        title: 'Dọn sân nhà thờ họ',
        assignee: 'Thành viên B',
        dueDate: '05/03/2027',
        category: 'Việc họ',
        spaceOwner: AppSpace.clan,
      ),
    );
    a.state.setSpace(AppSpace.clan);
    final tplPlan = a.state.createPlanFromTemplate(planTemplates.first);
    expect(tplPlan.spaceOwner, AppSpace.clan);
    expect(
      tplPlan.id,
      matches(RegExp('^plan_${planTemplates.first.id}_\\d+_[0-9a-z]{6}\$')),
    );
    a.state.addPlan(
      const FamilyPlan(
        id: '',
        title: 'Tu sửa cổng từ đường',
        startDate: '01/04/2027',
        endDate: '30/04/2027',
        leader: 'Trưởng ban A',
        spaceOwner: AppSpace.clan,
      ),
    );
    a.state.addSharedNote(
      'Khoá cổng nhà thờ họ',
      'Gửi chìa khoá ở nhà Bác Cả',
      spaceOwner: spaceToOwnerCode(AppSpace.clan),
    );
    final evInv = a.state.createInvitation(
      eventKey: 'ev_gio_to_2027',
      title: 'Lễ Giỗ Tổ 2027',
      eventDate: DateTime(2027, 4, 10),
      space: AppSpace.clan,
      inviteeIds: [b.state.myPersonId],
    )!;
    expect(evInv.id, matches(RegExp(r'^inv_\d+_[0-9a-z]{6}$')));

    // Bản ghi phạm vi nhà không lọt vào engine họ.
    a.state.addCustomEvent(
      const CustomCalendarEvent(
        id: 'ev_fam_only',
        title: 'Sinh nhật riêng gia đình',
        solarDate: SolarDate(day: 12, month: 4, year: 2027),
        lunarLabel: '6/3 âm',
        spaceOwner: AppSpace.family,
      ),
    );
    a.state.addSharedNote(
      'Wifi nhà',
      'pass-nha-123',
      spaceOwner: spaceToOwnerCode(AppSpace.family),
    );

    await a.clanEngine.flush();
    await _settle();

    expect(
      b.state.customEvents
          .where((e) => e.spaceOwner == AppSpace.clan)
          .map((e) => e.title),
      contains('Lễ giỗ tổ mùa xuân'),
    );
    expect(
      b.state.customEvents.any((e) => e.id == 'ev_fam_only'),
      isFalse,
    );
    expect(
      b.state.heritageArticlesForSpace(AppSpace.clan).map((h) => h.title),
      contains('Văn khấn Giỗ Tổ'),
    );
    expect(
      b.state.expensesForSpace(AppSpace.clan).map((e) => e.title),
      contains('Mua hương hoa từ đường'),
    );
    expect(
      b.state.tasksForSpace(AppSpace.clan).map((t) => t.title),
      contains('Dọn sân nhà thờ họ'),
    );
    expect(
      b.state.plansForSpace(AppSpace.clan).map((p) => p.title),
      containsAll([tplPlan.title, 'Tu sửa cổng từ đường']),
    );
    expect(
      b.state.notesForSpace(AppSpace.clan).map((n) => n.title),
      contains('Khoá cổng nhà thờ họ'),
    );
    expect(
      b.state.notesForSpace(AppSpace.family).any((n) => n.title == 'Wifi nhà'),
      isFalse,
    );
    expect(b.state.invitationById(evInv.id)?.title, 'Lễ Giỗ Tổ 2027');

    // B phản hồi RSVP lời mời họ.
    b.state.submitEventRsvp(
      eventId: evInv.id,
      eventTitle: evInv.title,
      space: AppSpace.clan,
      status: RsvpStatus.going,
      adultsCount: 2,
      childrenCount: 1,
    );
    await b.clanEngine.flush();
    await _settle();

    final rsvp = a.state.rsvpsForEvent(evInv.id).single;
    expect(rsvp.id, matches(RegExp(r'^rsvp_\d+_[0-9a-z]{6}$')));
    expect(rsvp.totalGuests, 3);
    expect(a.state.rsvpSummaryForEvent(evInv.id).totalPeople, 3);

    final clanDocs = await _dumpSpaceDocs(a.clanRemote, 'clans', _clanId);
    for (final coll in const [
      'customEvents',
      'heritageArticles',
      'expenses',
      'tasks',
      'plans',
      'sharedNotes',
      'eventInvitations',
      'eventRsvps',
      'familyMessages',
    ]) {
      expect(clanDocs.containsKey(coll), isTrue, reason: coll);
    }
    expect(jsonEncode(clanDocs), isNot(contains('Sinh nhật riêng gia đình')));
    expect(jsonEncode(clanDocs), isNot(contains('Wifi nhà')));
    expect(await _dumpSpaceDocs(a.clanRemote, 'families', _clanId), isEmpty);
    expect(await _dumpSpaceDocs(a.clanRemote, 'families', _familyId), isEmpty);

    // Huỷ lời mời họ cũng đồng bộ sang B.
    a.state.cancelInvitation(evInv.id, reason: 'Đổi sang tuần sau');
    await a.clanEngine.flush();
    await _settle();
    expect(a.state.invitationById(evInv.id)?.cancelled, isTrue);
    expect(b.state.invitationById(evInv.id)?.cancelled, isTrue);
    expect(
      b.state
          .threadReplies(evInv.messageId!)
          .any((m) => m.content.contains('Huỷ lời mời')),
      isTrue,
    );
  });

  test('200 id tạo liên tiếp ở các luồng đồng bộ họ đều khác nhau và có hậu tố ngẫu nhiên',
      () {
    void expect200(String prefix, String Function(FamilyHubState s, int i) create) {
      final s = FamilyHubState()
        ..completeOnboardingCreateNew(
          fullName: 'Người kiểm tra',
          familyName: 'Nhà test',
        );
      s.createClan(name: 'Họ test');
      s.setSpace(AppSpace.clan);
      try {
        final ids = <String>[];
        final re = RegExp('^${RegExp.escape(prefix)}_\\d+_[0-9a-z]{6}\$');
        for (var i = 0; i < 200; i++) {
          final id = create(s, i);
          expect(id, matches(re), reason: '$prefix #$i: $id');
          ids.add(id);
        }
        expect(ids.toSet(), hasLength(200), reason: prefix);
      } finally {
        s.dispose();
      }
    }

    expect200(
      'ss',
      (s, i) => (s..openScholarshipRoundForTestOnce())
          .submitScholarship(
            studentName: 'Học sinh $i',
            personId: 'p_$i',
            achievement: 'Thành tích $i',
            category: 'hsg_tinh',
          )!
          .id,
    );
    expect200(
      'sr',
      (s, i) {
        s.saveScholarshipRound(
          ScholarshipRound(id: '', schoolYear: '${2100 + i}–${2101 + i}'),
        );
        return s.scholarshipRounds
            .firstWhere((r) => r.schoolYear == '${2100 + i}–${2101 + i}')
            .id;
      },
    );
    expect200(
      'aw',
      (s, i) {
        s.addScholarshipAward(
          ScholarshipAward(
            id: '',
            studentName: 'Bạn $i',
            achievement: 'Giải $i',
            schoolYear: '2026–2027',
            rewardAmount: 100000,
          ),
        );
        return s.scholarshipAwards.first.id;
      },
    );
    expect200(
      'tcr',
      (s, i) => s
          .requestTreeChange(personId: 'p_$i', kind: 'structure', note: 'Sửa $i')!
          .id,
    );
    expect200(
      'inv',
      (s, i) => s.createSpaceInvite(space: AppSpace.clan)!.id,
    );
    expect200(
      'fmsg',
      (s, i) => s
          .sendFamilyMessage(
            channel: MessageChannelType.clanBroadcast,
            content: 'Tin $i',
          )!
          .id,
    );
    expect200(
      'inv',
      (s, i) => s
          .createInvitation(
            eventKey: 'k_$i',
            title: 'Lễ $i',
            eventDate: DateTime(2027, 5, 1),
            space: AppSpace.clan,
            inviteeIds: const [],
          )!
          .id,
    );
    expect200(
      'note',
      (s, i) {
        s.addSharedNote(
          'Ghi chú $i',
          'Nội dung $i',
          spaceOwner: spaceToOwnerCode(AppSpace.clan),
        );
        return s.sharedNotes.first.id;
      },
    );
    expect200(
      'ev',
      (s, i) {
        s.addCustomEvent(
          CustomCalendarEvent(
            id: '',
            title: 'Sự kiện $i',
            solarDate: const SolarDate(day: 1, month: 1, year: 2027),
            lunarLabel: '23/11',
            spaceOwner: AppSpace.clan,
          ),
        );
        return s.customEvents.last.id;
      },
    );
    expect200(
      'her',
      (s, i) {
        s.addHeritageArticle(
          HeritageArticle(
            id: '',
            title: 'Bài $i',
            category: 'Gia phong',
            author: 'A',
            summary: 'Tóm tắt $i',
            content: 'Nội dung $i',
            updatedAt: '01/01/2027',
            spaceOwner: AppSpace.clan,
          ),
        );
        return s.heritageArticles.first.id;
      },
    );
    expect200(
      'exp',
      (s, i) {
        s.addExpense(
          ExpenseRecord(
            id: '',
            title: 'Chi $i',
            amount: 1000,
            category: 'Lễ giỗ',
            isShared: false,
            date: '01/01/2027',
            spaceOwner: AppSpace.clan,
          ),
        );
        return s.expenses.first.id;
      },
    );
    expect200(
      'task',
      (s, i) {
        s.addTask(
          HouseholdTask(
            id: '',
            title: 'Việc $i',
            assignee: 'A',
            dueDate: '01/01/2027',
            spaceOwner: AppSpace.clan,
          ),
        );
        return s.tasks.first.id;
      },
    );
    expect200(
      'plan',
      (s, i) {
        s.addPlan(
          FamilyPlan(
            id: '',
            title: 'Kế hoạch $i',
            startDate: '01/01/2027',
            endDate: '02/01/2027',
            leader: 'A',
            spaceOwner: AppSpace.clan,
          ),
        );
        return s.plans.first.id;
      },
    );
    expect200(
      'rsvp',
      (s, i) {
        s.submitEventRsvp(
          eventId: 'ev_unique_$i',
          eventTitle: 'Sự kiện $i',
          space: AppSpace.clan,
          status: RsvpStatus.going,
        );
        return s.allEventRsvps.first.id;
      },
    );
    expect200(
      'claim',
      (s, i) {
        final pid = 'p_shadow_$i';
        s.addSpaceMember(
          AppSpace.clan,
          SpaceMember(
            id: 'cm_shadow_$i',
            personId: pid,
            name: 'Thành viên $i',
            relation: 'Cháu',
            role: 'Thành viên họ',
          ),
        );
        final inv = s.createSpaceInvite(space: AppSpace.clan)!;
        final res = s.redeemInviteCode(
          code: inv.code,
          requesterName: 'Thành viên $i',
          selectedTargetPersonId: pid,
        );
        return res.claimRequestId!;
      },
    );
    expect200(
      'plan_${planTemplates.first.id}',
      (s, i) => s.createPlanFromTemplate(planTemplates.first).id,
    );
    expect200(
      'exp_msg',
      (s, i) {
        final msg = s.sendFamilyMessage(
          channel: MessageChannelType.familyChat,
          content: 'Mua hương 150k $i',
        )!;
        expect(s.convertMessageToExpense(msg.id), isTrue);
        return s.expenses.first.id;
      },
    );
    expect200(
      'task_msg',
      (s, i) {
        final msg = s.sendFamilyMessage(
          channel: MessageChannelType.clanBroadcast,
          content: 'Dọn dẹp từ đường $i',
        )!;
        expect(s.convertMessageToTask(msg.id), isTrue);
        return s.tasks.first.id;
      },
    );
    expect200(
      'exp',
      (s, i) => s.newUniqueId('exp', s.expenses.map((e) => e.id)),
    );
  });

  test('applyRemoteJson hoàn tác sạch khi lô chứa dữ liệu hỏng', () {
    final s = FamilyHubState()
      ..completeOnboardingCreateNew(
        fullName: 'Người kiểm tra',
        familyName: 'Nhà test',
      )
      ..openScholarshipRoundForTest();
    final sub = s.submitScholarship(
      studentName: 'Cháu A',
      personId: 'p_a',
      achievement: 'HSG',
      category: 'hsg_truong',
    )!;
    final tcr = s.requestTreeChange(
      personId: 'p_a',
      kind: 'structure',
      note: 'Bản gốc',
    )!;
    expect(
      () => s.applyRemoteJson({
        'scholarshipSubmissions': [
          {
            ...sub.toJson(),
            'status': 'approved',
          },
        ],
        'treeChanges': [
          {
            ...tcr.toJson(),
            'status': 'approved',
          },
        ],
        'tasks': 'KHONG_PHAI_DANH_SACH',
      }),
      throwsA(anything),
    );
    expect(
      s.scholarshipSubmissions.firstWhere((x) => x.id == sub.id).status,
      'pending',
    );
    expect(
      _treeChangesOf(s).firstWhere((x) => x.id == tcr.id).status,
      'pending',
    );
  });
}

extension on FamilyHubState {
  /// Mở một đợt nếu chưa có đợt nào đang mở (nộp cần có đợt).
  void openScholarshipRoundForTestOnce() {
    if (openScholarshipRound == null) openScholarshipRoundForTest();
  }
}
