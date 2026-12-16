import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_clan_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/invite_redeem_client.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:flutter_test/flutter_test.dart';

class _Clock {
  DateTime now = DateTime.utc(2026, 12, 4, 9);
  DateTime call() => now;
}

class _ScriptedRandom implements Random {
  _ScriptedRandom(this._values);
  final List<int> _values;
  var _i = 0;

  @override
  int nextInt(int max) {
    final v = _values[_i < _values.length ? _i : _values.length - 1];
    _i++;
    return v % max;
  }

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;
}

class _BreakableRemote implements RemoteStore {
  _BreakableRemote(this._inner);
  final MemoryRemoteStore _inner;
  bool failWatch = false;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    await _inner.apply(ops, deviceId: deviceId);
    failWatch = true;
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) {
    if (failWatch) throw StateError('server lỗi');
    return _inner.watch(collectionPath, filter: filter);
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String path, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(path, serverOnly: serverOnly, filter: filter);

  @override
  Future<Map<String, dynamic>?> getDoc(String path, String id) =>
      _inner.getDoc(path, id);
}

class _FailingFetchRemote implements RemoteStore {
  _FailingFetchRemote(this._inner, {required this.failPrefix, this.onlyOnce = false});
  final MemoryRemoteStore _inner;
  final String failPrefix;
  final bool onlyOnce;
  bool _failed = false;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) =>
      _inner.apply(ops, deviceId: deviceId);

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String path, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) {
    if (path.endsWith('/$failPrefix') && (!onlyOnce || !_failed)) {
      _failed = true;
      return Future.error(StateError('fetch lỗi'));
    }
    return _inner.fetchAll(path, serverOnly: serverOnly, filter: filter);
  }

  @override
  Future<Map<String, dynamic>?> getDoc(String path, String id) =>
      _inner.getDoc(path, id);
}

class _JoinRuleCheckingRemote implements RemoteStore {
  _JoinRuleCheckingRemote(this._inner, this.clanId);
  final RemoteStore _inner;
  final String clanId;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) {
    for (final op in ops) {
      if (op is UpsertOp &&
          op.path == 'clans/$clanId/members' &&
          op.data.containsKey('inviteCode')) {
        if ((op.data['branchKey'] ?? '') != '') {
          throw const RemotePermissionException(
            'firestore.rules: branchKey khi vào họ phải rỗng',
          );
        }
      }
    }
    return _inner.apply(ops, deviceId: deviceId);
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String path, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(path, serverOnly: serverOnly, filter: filter);

  @override
  Future<Map<String, dynamic>?> getDoc(String path, String id) =>
      _inner.getDoc(path, id);
}

class _ClanInviteRulesRemote implements RemoteStore {
  _ClanInviteRulesRemote(this._inner);
  final RemoteStore _inner;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    for (final op in ops) {
      if (op is UpsertOp && op.path == 'clanInvites') {
        final existing = await _inner.getDoc('clanInvites', op.id);
        if (existing != null) {
          throw const RemotePermissionException(
            'clanInvites: allow update: if false',
          );
        }
      }
    }
    return _inner.apply(ops, deviceId: deviceId);
  }

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String path, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) =>
      _inner.fetchAll(path, serverOnly: serverOnly, filter: filter);

  @override
  Future<Map<String, dynamic>?> getDoc(String path, String id) {
    if (path == 'clanInvites') {
      return Future.error(
        const RemotePermissionException('clanInvites: allow get: if false'),
      );
    }
    return _inner.getDoc(path, id);
  }
}

class _SpyClanInviteClient implements InviteRedeemClient {
  @override
  Future<FamilyInvitePreview> previewFamilyInvite({
    required AuthUser user,
    required String code,
  }) async =>
      const FamilyInvitePreview(status: InvitePreviewStatus.notFound);

  String? lastCode;
  String? lastDisplayName;

  @override
  Future<FamilyInviteRedeemResponse> redeemFamilyInvite({
    required AuthUser user,
    required String code,
    required String fallbackPersonId,
    required String displayName,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<ClanInviteRedeemResponse> redeemClanInvite({
    required AuthUser user,
    required String code,
    required String fallbackPersonId,
    required String displayName,
  }) async {
    lastCode = code;
    lastDisplayName = displayName;
    return ClanInviteRedeemResponse(
      result: JoinResult.joined,
      clanId: 'c_spy_1',
      clanName: 'Họ Spy',
      personId: fallbackPersonId,
      level: 'viewer',
      duties: const [],
      branchKey: '',
      memberName: displayName,
    );
  }

  @override
  Future<SeniorInviteRedeemResponse> redeemSeniorInvite({
    required String code,
  }) {
    throw UnimplementedError();
  }
}

class _ClanDevice {
  _ClanDevice(this.id, this.backend, this.clock, {String? uid})
      : user = AuthUser(uid: uid ?? 'uid_$id', displayName: 'Người $id');

  final String id;
  final MemoryBackend backend;
  final _Clock clock;
  final AuthUser user;
  final store = MemoryKeyValueStore();
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine familySync;
  late SyncEngine clanSync;
  late CloudFamilyService familyCloud;
  late CloudClanService clanCloud;

  void _wire({Random? random}) {
    remote = MemoryRemoteStore.client(backend, id);
    familySync = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
    );
    clanSync = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: id,
      space: SyncSpaceConfig.clan(
        state,
        clanSide: () => state.spaceSettings(AppSpace.clan).clanSide,
        selfPersonId: () => state.myClanPersonId,
      ),
    );
    final inviteClient = MemoryInviteRedeemClient(
      remote: remote,
      now: clock.call,
      deviceId: id,
    );
    familyCloud = CloudFamilyService(
      remote: remote,
      state: state,
      sync: familySync,
      inviteClient: inviteClient,
      now: clock.call,
      random: random,
    );
    clanCloud = CloudClanService(
      remote: remote,
      state: state,
      clanSync: clanSync,
      inviteClient: inviteClient,
      now: clock.call,
      random: random,
    );
  }

  void createFresh({
    String? fullName,
    String phone = '',
    String birthDate = '',
    String province = '',
    bool withSpouse = false,
    Random? random,
  }) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: fullName ?? 'Người $id',
      phone: phone,
      birthDate: birthDate,
      province: province,
      familyName: 'Nhà $id',
      quickRelatives: [
        if (withSpouse)
          (
            name: 'Vợ $id',
            relation: 'Vợ',
            gender: PersonGender.female,
            phone: '',
          ),
      ],
    );
    _wire(random: random);
  }

  void createEmpty({Random? random}) {
    state = FamilyHubState(storage: store);
    _wire(random: random);
  }

  Future<void> createDemo() async {
    state = FamilyHubState(storage: store);
    await state.enterExploreMode();
    _wire();
  }

  Future<void> reopen() async {
    state = FamilyHubState(storage: store);
    await state.loadFromStorage(enableFirstRunOnboarding: true);
    _wire();
  }

  Future<void> dispose() async {
    await clanSync.stop();
    await familySync.stop();
    state.dispose();
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 25; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

HouseholdTask _task(
  String id,
  String title, {
  AppSpace space = AppSpace.clan,
  String? dueDate,
  String? dueTime,
  int? remindBefore,
}) =>
    HouseholdTask(
      id: id,
      title: title,
      assignee: '',
      dueDate: dueDate ?? '',
      dueTime: dueTime,
      remindBefore: remindBefore,
      spaceOwner: space,
    );

final _codePattern = RegExp(r'^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$');

void main() {
  late MemoryBackend backend;
  late _Clock clock;
  late _ClanDevice a;
  late _ClanDevice b;

  setUp(() {
    clock = _Clock();
    backend = MemoryBackend(clock: clock.call);
    a = _ClanDevice('A', backend, clock)..createFresh();
    b = _ClanDevice('B', backend, clock)..createFresh();
  });

  tearDown(() async {
    await a.dispose();
    await b.dispose();
  });

  group('Tạo họ', () {
    test(
        'tạo họ: dùng myPersonId và fullName cho members/{uidA} level admin, '
        'users/{uidA} có cả familyId lẫn clanId, dữ liệu họ lên server',
        () async {
      final fid = await a.familyCloud.createFamily(a.user);
      await _settle();

      a.state.createClan(name: 'Họ Nguyễn Văn');
      a.state.addTask(_task('t_clan_a', 'Dọn từ đường'));
      a.state.genealogy.addMember(
        const ClanMember(
          id: 'p_to',
          name: 'Cụ Tổ',
          relation: 'Cụ Khởi Tổ',
          branch: 'Đại Tôn',
          generation: 1,
          side: 'PATERNAL',
        ),
      );
      a.state.genealogy.addMember(
        const ClanMember(
          id: 'p_ngoai',
          name: 'Bà Ngoại',
          relation: 'Bà ngoại',
          branch: 'Bên Ngoại',
          generation: 2,
          side: 'MATERNAL',
        ),
      );

      final me = a.state.myPersonId;
      final cid = await a.clanCloud.createClan(
        const AuthUser(
          uid: 'uid_A',
          displayName: 'Tên Google Khác',
          email: 'a@ho.vn',
        ),
      );
      await _settle();

      expect(cid, matches(RegExp(r'^c_[a-z0-9]{20}$')));
      expect(a.state.isClanCloudBound, isTrue);
      expect(a.state.isCloudBound, isTrue);
      expect(a.state.isAnyCloudBound, isTrue);
      expect(a.state.cloudClanId, cid);
      expect(a.state.myClanPersonId, me);
      expect(a.state.hasClan, isTrue);
      expect(a.state.authAccount.cloudClanLevel, 'admin');

      final clanDoc = await a.remote.getDoc('clans', cid);
      expect(clanDoc!['name'], 'Họ Nguyễn Văn');
      expect(clanDoc['createdBy'], 'uid_A');

      final member = await a.remote.getDoc('clans/$cid/members', 'uid_A');
      expect(member!['personId'], me);
      expect(member['name'], 'Người A');
      expect(member['level'], 'admin');
      expect(member['duties'], isEmpty);

      final userDoc = await a.remote.getDoc('users', 'uid_A');
      expect(userDoc!['familyId'], fid);
      expect(userDoc['clanId'], cid);

      final serverTasks = await a.remote.fetchAll('clans/$cid/tasks');
      expect(serverTasks.keys, contains('t_clan_a'));
      final serverPersons = await a.remote.fetchAll('clans/$cid/clanPersons');
      expect(serverPersons.keys, contains('p_to'));
      expect(serverPersons.keys, isNot(contains('p_ngoai')));
      expect(await a.remote.fetchAll('families/$fid/tasks'), isEmpty);
    });

    test('tạo họ lần hai khi đã có họ: ném StateError', () async {
      await a.clanCloud.createClan(a.user);
      await expectLater(a.clanCloud.createClan(a.user), throwsStateError);
    });
  });

  group('Mã mời và vào họ', () {
    test('vào họ bằng mã: B joined, có cây của A, cấp member, nhà B giữ nguyên',
        () async {
      a.state.createClan(name: 'Họ Trần');
      a.state.genealogy.addMember(
        const ClanMember(
          id: 'p_root',
          name: 'Cụ Trần Tổ',
          relation: 'Cụ Khởi Tổ',
          branch: 'Đại Tôn',
          generation: 1,
        ),
      );
      a.state.addTask(_task('t_clan_1', 'Giỗ tổ'));
      final cid = await a.clanCloud.createClan(a.user);
      final code = await a.clanCloud.createClanInvite();
      expect(code, matches(_codePattern));
      expect(a.clanCloud.activeInvite?.code, code);
      expect(a.clanCloud.activeInvite?.presetLevel, 'member');

      final inviteDoc = await a.remote.getDoc('clanInvites', code);
      expect(inviteDoc!['clanId'], cid);
      expect(inviteDoc['maxUses'], 30);
      expect(inviteDoc['uses'], 0);
      expect(inviteDoc['presetLevel'], 'member');
      expect(inviteDoc['expiresAtMs'],
          DateTime.utc(2026, 12, 18, 9).millisecondsSinceEpoch);

      b.state.addShoppingText('Gạo 5kg');
      b.state.addTask(_task('t_b_fam', 'Việc nhà B', space: AppSpace.family));
      b.state.addTask(_task('t_b_old_clan', 'Việc họ cũ', space: AppSpace.clan));
      final bPerson = b.state.myPersonId;

      final res =
          await b.clanCloud.joinClanWithCode(b.user, ' ${code.toLowerCase()} ');
      await _settle();

      expect(res, JoinResult.joined);
      expect(b.state.isClanCloudBound, isTrue);
      expect(b.state.cloudClanId, cid);
      expect(b.state.authAccount.cloudClanLevel, 'member');
      expect(b.state.currentAccessLevel(AppSpace.clan), SpaceAccessLevel.member);
      expect(b.state.myClanPersonId, bPerson);
      expect(b.state.genealogy.findMember('p_root')?.name, 'Cụ Trần Tổ');
      expect(b.state.tasks.map((t) => t.id), containsAll(['t_clan_1', 't_b_fam']));
      expect(b.state.tasks.map((t) => t.id), isNot(contains('t_b_old_clan')));
      expect(b.state.shoppingList.map((s) => s.name).join(' '), contains('Gạo'));

      final member = await a.remote.getDoc('clans/$cid/members', 'uid_B');
      expect(member!['level'], 'member');
      expect(member['personId'], bPerson);
      expect(member['inviteCode'], code);
      expect((await a.remote.getDoc('clanInvites', code))!['uses'], 1);
      expect((await a.remote.getDoc('users', 'uid_B'))!['clanId'], cid);

      // Hai máy đồng bộ việc họ với nhau.
      a.state.addTask(_task('t_clan_2', 'Sửa từ đường'));
      await a.clanSync.flush();
      await _settle();
      expect(b.state.tasks.map((t) => t.id), contains('t_clan_2'));
    });

    test('mã sai / hết hạn / hết lượt / đã là thành viên', () async {
      final cid = await a.clanCloud.createClan(a.user);

      // Mã sai -> notFound
      expect(
        await b.clanCloud.joinClanWithCode(b.user, 'ZZZZZZ'),
        JoinResult.notFound,
      );
      expect(b.state.isClanCloudBound, isFalse);

      // Mã hết hạn -> expired
      final expCode =
          await a.clanCloud.createClanInvite(ttl: const Duration(days: 1));
      clock.now = clock.now.add(const Duration(days: 2));
      expect(
        await b.clanCloud.joinClanWithCode(b.user, expCode),
        JoinResult.expired,
      );
      expect(b.state.isClanCloudBound, isFalse);

      // Mã hết lượt -> used
      final oneUseCode = await a.clanCloud.createClanInvite(maxUses: 1);
      expect(
        await b.clanCloud.joinClanWithCode(b.user, oneUseCode),
        JoinResult.joined,
      );
      final c = _ClanDevice('C', backend, clock)..createFresh();
      expect(
        await c.clanCloud.joinClanWithCode(c.user, oneUseCode),
        JoinResult.used,
      );
      expect(c.state.isClanCloudBound, isFalse);
      await c.dispose();

      // Đã là thành viên -> alreadyMember (kể cả khi mã đã hết lượt và không tăng uses)
      final opsBefore = backend.opsApplied;
      expect(
        await b.clanCloud.joinClanWithCode(b.user, oneUseCode),
        JoinResult.alreadyMember,
      );
      expect(backend.opsApplied, opsBefore);
      expect((await a.remote.getDoc('clanInvites', oneUseCode))!['uses'], 1);
      expect(b.state.cloudClanId, cid);

      // Máy mới chưa gắn của cùng thành viên B -> alreadyMember và tự gắn lại
      final bPhone2 = _ClanDevice('B2', backend, clock, uid: 'uid_B')
        ..createFresh();
      expect(
        await bPhone2.clanCloud.joinClanWithCode(bPhone2.user, oneUseCode),
        JoinResult.alreadyMember,
      );
      expect(bPhone2.state.cloudClanId, cid);
      await bPhone2.dispose();
    });

    test('mã đặt sẵn Chỉ xem: B có cấp viewer', () async {
      await a.clanCloud.createClan(a.user);
      final code = await a.clanCloud.createClanInvite(presetLevel: 'viewer');
      expect(a.clanCloud.activeInvite?.presetLevel, 'viewer');

      final res = await b.clanCloud.joinClanWithCode(b.user, code);
      await _settle();

      expect(res, JoinResult.joined);
      expect(b.state.authAccount.cloudClanLevel, 'viewer');
      expect(
          b.state.currentAccessLevel(AppSpace.clan), SpaceAccessLevel.viewer);
      final member = await a.remote
          .getDoc('clans/${a.state.cloudClanId}/members', 'uid_B');
      expect(member!['level'], 'viewer');
    });

    test('chỉ admin hoặc manager tạo được mã; mã trùng tự đổi mã khác mà không gọi getDoc trên clanInvites',
        () async {
      await expectLater(a.clanCloud.createClanInvite(), throwsStateError);
      final cid = await a.clanCloud.createClan(a.user);
      final guardedRemote = _ClanInviteRulesRemote(a.remote);

      final first = CloudClanService(
        remote: guardedRemote,
        state: a.state,
        clanSync: a.clanSync,
        now: clock.call,
        random: _ScriptedRandom([0]),
      );
      expect(await first.createClanInvite(), 'AAAAAA');
      final second = CloudClanService(
        remote: guardedRemote,
        state: a.state,
        clanSync: a.clanSync,
        now: clock.call,
        random: _ScriptedRandom([0, 0, 0, 0, 0, 0, 1]),
      );
      expect(await second.createClanInvite(), 'BBBBBB');
      expect((await a.remote.getDoc('clanInvites', 'AAAAAA'))!['clanId'], cid);

      await b.clanCloud.joinClanWithCode(b.user, 'AAAAAA');
      await expectLater(b.clanCloud.createClanInvite(), throwsStateError);
    });

    test('joinClanWithCode gọi qua InviteRedeemClient', () async {
      final spy = _SpyClanInviteClient();
      final c = _ClanDevice('SPY_CLAN', backend, clock)..createFresh();
      final spyClan = CloudClanService(
        remote: c.remote,
        state: c.state,
        clanSync: c.clanSync,
        inviteClient: spy,
        now: clock.call,
      );
      final res = await spyClan.joinClanWithCode(
        c.user,
        ' clan99 ',
        displayName: 'Bác Ba',
      );
      expect(res, JoinResult.joined);
      expect(spy.lastCode, 'CLAN99');
      expect(spy.lastDisplayName, 'Bác Ba');
      expect(c.state.cloudClanId, 'c_spy_1');
      expect(c.state.authAccount.cloudClanLevel, 'viewer');
      await c.dispose();
    });

    test(
        'nối đúng hồ sơ chỉ nối id: SĐT trùng pX có tên khác trên cây A, '
        'không có 2 người trùng, giữ nguyên pX và myPersonId của nhà', () async {
      a.state.createClan(name: 'Họ Lê');
      a.state.genealogy.addMember(
        const ClanMember(
          id: 'pX',
          name: 'Lê Văn X (Tên Trên Cây)',
          relation: 'Cháu đích tôn',
          branch: 'Chi 2',
          generation: 3,
          birthYear: 1991,
          phone: '0909123456',
          province: 'Nam Định',
          side: 'PATERNAL',
        ),
      );
      final cid = await a.clanCloud.createClan(a.user);
      final code = await a.clanCloud.createClanInvite();

      b.createFresh(
        fullName: 'Trần Thị Bình',
        phone: '+84 909 123 456',
        birthDate: '01/02/1991',
        province: 'Hà Nội',
      );
      final bFamilyId = await b.familyCloud.createFamily(b.user);
      final bFamilyPersonId = b.state.myPersonId;

      final res = await b.clanCloud.joinClanWithCode(b.user, code);
      await _settle();

      expect(res, JoinResult.joined);
      expect(b.state.cloudFamilyId, bFamilyId);
      expect(b.state.myPersonId, bFamilyPersonId);
      // N-04: Mã chung khớp pX cần quản trị duyệt nên chưa nối trước khi duyệt.
      expect(b.state.genealogy.egoMemberId, isNot('pX'));
      expect(b.state.userProfile.linkedGenealogyMemberId, isNot('pX'));

      final matched = b.state.genealogy.findMember('pX')!;
      expect(matched.name, 'Lê Văn X (Tên Trên Cây)');
      expect(matched.phone, '0909123456');
      expect(matched.province, 'Nam Định');

      // Không có hai người trùng SĐT trên cây của B hay trên server.
      final phoneMatches = b.state.genealogy.members
          .where((m) => normalizePhoneNumber(m.phone) == '0909123456')
          .toList();
      expect(phoneMatches.map((m) => m.id), ['pX']);
      final serverPersons = await a.remote.fetchAll('clans/$cid/clanPersons');
      expect(serverPersons.keys, isNot(contains(bFamilyPersonId)));

      // Mã chung mà matchedId != myPersonId -> sinh ProfileClaimRequest chờ duyệt.
      final clanClaims = b.state.claimRequests
          .where((c) => c.spaceType == AppSpace.clan)
          .toList();
      expect(clanClaims.length, 1);
      expect(clanClaims.single.targetPersonId, 'pX');
      expect(clanClaims.single.requesterAccountId, 'uid_B');
      expect(clanClaims.single.status, ClaimRequestStatus.pending);
      final serverClaims = await a.remote.fetchAll('clans/$cid/claimRequests');
      expect(serverClaims.keys, contains(clanClaims.single.id));

      // Khi quản trị duyệt và gắn personId thì B mới chính thức gắn pX.
      a.state.approveClaimRequest(clanClaims.single.id);
      await a.clanCloud.setMemberPersonId('uid_B', 'pX');
      await _settle();
      expect(b.state.myClanPersonId, 'pX');
      expect(b.state.genealogy.egoMemberId, 'pX');
      expect(b.state.userProfile.linkedGenealogyMemberId, 'pX');
    });

    test('mã đích danh targetPersonId: myClanPersonId == targetPersonId, không tạo claim',
        () async {
      a.state.createClan(name: 'Họ Lê');
      a.state.genealogy.addMember(
        const ClanMember(
          id: 'p_target',
          name: 'Lê Minh Tâm',
          relation: 'Cháu',
          branch: 'Chi 1',
          generation: 3,
        ),
      );
      await a.clanCloud.createClan(a.user);
      final code =
          await a.clanCloud.createClanInvite(targetPersonId: 'p_target');

      final res = await b.clanCloud.joinClanWithCode(b.user, code);
      await _settle();

      expect(res, JoinResult.joined);
      expect(b.state.myClanPersonId, 'p_target');
      expect(b.state.genealogy.egoMemberId, 'p_target');
      expect(b.state.canSelfEditTreePerson('p_target'), isTrue);
      expect(
        b.state.claimRequests.where((c) => c.spaceType == AppSpace.clan),
        isEmpty,
      );
    });

    test(
        'T9-M1: máy người vào có sẵn nút trùng targetPersonId kèm Chi 2 vẫn ghi branchKey rỗng khi join',
        () async {
      a.state.createClan(name: 'Họ Lê');
      a.state.genealogy.addMember(
        const ClanMember(
          id: 'p_target_chi2',
          name: 'Lê Minh Chi 2',
          relation: 'Cháu',
          branch: 'Chi 2',
          generation: 3,
        ),
      );
      final cid = await a.clanCloud.createClan(a.user);
      final code =
          await a.clanCloud.createClanInvite(targetPersonId: 'p_target_chi2');

      b.state.genealogy.addMember(
        const ClanMember(
          id: 'p_target_chi2',
          name: 'Nút Trùng Cục Bộ',
          relation: 'Cháu',
          branch: 'Chi 2',
          generation: 3,
        ),
      );
      final ruleCheckedRemote = _JoinRuleCheckingRemote(b.remote, cid);
      final bClanGuarded = CloudClanService(
        remote: ruleCheckedRemote,
        state: b.state,
        clanSync: b.clanSync,
        now: clock.call,
      );

      final res = await bClanGuarded.joinClanWithCode(b.user, code);
      await _settle();

      expect(res, JoinResult.joined);
      final member = await a.remote.getDoc('clans/$cid/members', 'uid_B');
      expect(member!['branchKey'], '');
      expect(b.state.authAccount.cloudClanBranchKey, '');
    });

    test('mã Chỉ xem trùng hồ sơ: nối egoMemberId nhưng không tạo ProfileClaimRequest',
        () async {
      a.state.createClan(name: 'Họ Phạm');
      a.state.genealogy.addMember(
        const ClanMember(
          id: 'p_name_match',
          name: 'Phạm Văn Bình',
          relation: 'Thành viên',
          branch: 'Chi 1',
          generation: 3,
          birthYear: 1995,
        ),
      );
      await a.clanCloud.createClan(a.user);
      final code = await a.clanCloud.createClanInvite(presetLevel: 'viewer');

      b.createFresh(
        fullName: 'Pham Van Binh',
        birthDate: '12/05/1995',
      );
      final res = await b.clanCloud.joinClanWithCode(b.user, code);
      await _settle();

      expect(res, JoinResult.joined);
      expect(b.state.genealogy.egoMemberId, 'p_name_match');
      expect(
        b.state.claimRequests.where((c) => c.spaceType == AppSpace.clan),
        isEmpty,
      );
    });

    test(
        'clanPersons trên server rỗng: không ghép nhầm người bên ngoại cục bộ; '
        'lỗi fetchAll mới dùng danh sách trên máy', () async {
      final aEmpty = _ClanDevice('A_EMPTY', backend, clock)..createEmpty();
      final cidEmpty = await aEmpty.clanCloud.createClan(aEmpty.user);
      final codeEmpty = await aEmpty.clanCloud.createClanInvite();
      await aEmpty.clanSync.flush();

      b.createEmpty();
      b.state.updateUserProfile(
        const UserProfileSettings(fullName: 'Người B', phone: '0911222333'),
      );
      b.state.genealogy.addMember(
        const ClanMember(
          id: 'p_ngoai_same_phone',
          name: 'Cậu Ngoại',
          relation: 'Cậu',
          branch: 'Bên Ngoại',
          generation: 2,
          phone: '0911222333',
          side: 'MATERNAL',
        ),
      );
      expect(await aEmpty.remote.fetchAll('clans/$cidEmpty/clanPersons'), isEmpty);

      final res = await b.clanCloud.joinClanWithCode(b.user, codeEmpty);
      await _settle();

      expect(res, JoinResult.joined);
      expect(b.state.genealogy.egoMemberId, isNot('p_ngoai_same_phone'));
      expect(
        b.state.claimRequests.where((c) => c.spaceType == AppSpace.clan),
        isEmpty,
      );

      // Khi fetchAll ở beforeStartSync ném lỗi thì mới fallback về _state.genealogy.members.
      a.state.createClan(name: 'Họ Trần');
      a.state.genealogy.addMember(
        const ClanMember(
          id: 'p_clan_match',
          name: 'Trần Văn C',
          relation: 'Cháu',
          branch: 'Chi 1',
          generation: 3,
          phone: '0922333444',
          side: 'PATERNAL',
        ),
      );
      await a.clanCloud.createClan(a.user);
      final codeA = await a.clanCloud.createClanInvite();
      await a.clanSync.flush();

      final c = _ClanDevice('C_FALLBACK', backend, clock)..createEmpty();
      c.state.updateUserProfile(
        const UserProfileSettings(fullName: 'Trần Văn C', phone: '0922333444'),
      );
      final failingRemote = _FailingFetchRemote(
        c.remote,
        failPrefix: 'clanPersons',
        onlyOnce: true,
      );
      final failingEngine = SyncEngine(
        state: c.state,
        remote: failingRemote,
        local: c.store,
        deviceId: 'C_FALLBACK',
        space: SyncSpaceConfig.clan(
          c.state,
          clanSide: () => c.state.spaceSettings(AppSpace.clan).clanSide,
          selfPersonId: () => c.state.myClanPersonId,
        ),
      );
      final failingCloud = CloudClanService(
        remote: failingRemote,
        state: c.state,
        clanSync: failingEngine,
        now: clock.call,
      );
      expect(await failingCloud.joinClanWithCode(c.user, codeA), JoinResult.joined);
      await _settle();
      // N-04: fallback về _state.genealogy.members vẫn nhận ra p_clan_match và tạo claim chờ duyệt.
      expect(c.state.genealogy.egoMemberId, isNot('p_clan_match'));
      final fallbackClaim = c.state.claimRequests
          .singleWhere((r) => r.spaceType == AppSpace.clan);
      expect(fallbackClaim.targetPersonId, 'p_clan_match');
      a.state.approveClaimRequest(fallbackClaim.id);
      await a.clanCloud.setMemberPersonId(c.user.uid, 'p_clan_match');
      await _settle();
      expect(c.state.genealogy.egoMemberId, 'p_clan_match');
      await failingEngine.stop();
      await c.dispose();
      await aEmpty.dispose();
    });

    test(
        'đã gắn họ khác: vào họ thứ hai bằng mã hết hạn hoặc hết lượt '
        'vẫn từ chối với failed-precondition', () async {
      await a.clanCloud.createClan(a.user);
      final expCode =
          await a.clanCloud.createClanInvite(ttl: const Duration(days: 1));
      final oneUseCode = await a.clanCloud.createClanInvite(maxUses: 1);

      final c = _ClanDevice('C_USED', backend, clock)..createFresh();
      expect(
        await c.clanCloud.joinClanWithCode(c.user, oneUseCode),
        JoinResult.joined,
      );
      await c.dispose();

      clock.now = clock.now.add(const Duration(days: 2));

      // B tạo/vào một họ khác rồi thử vào họ của A bằng mã hết hạn/hết lượt.
      await b.clanCloud.createClan(b.user);
      await expectLater(
        b.clanCloud.joinClanWithCode(b.user, expCode),
        throwsA(
          isA<InviteCallFailureException>()
              .having((e) => e.code, 'code', 'failed-precondition'),
        ),
      );
      await expectLater(
        b.clanCloud.joinClanWithCode(b.user, oneUseCode),
        throwsA(
          isA<InviteCallFailureException>()
              .having((e) => e.code, 'code', 'failed-precondition'),
        ),
      );
    });

    test('mất mạng khi vào họ: ném RemoteOfflineException, máy giữ nguyên',
        () async {
      await a.clanCloud.createClan(a.user);
      final code = await a.clanCloud.createClanInvite();
      b.state.addTask(_task('t_b', 'Việc họ máy B'));
      final before = jsonEncode(b.state.toJson());
      b.remote.offline = true;

      await expectLater(
        b.clanCloud.joinClanWithCode(b.user, code),
        throwsA(isA<RemoteOfflineException>()),
      );
      expect(jsonEncode(b.state.toJson()), before);
      expect(b.state.isClanCloudBound, isFalse);
    });

    test('bộ đồng bộ lỗi watch sau khi vào họ: vẫn gắn, status error', () async {
      await a.clanCloud.createClan(a.user);
      final remote = _BreakableRemote(b.remote);
      final engine = SyncEngine(
        state: b.state,
        remote: remote,
        local: b.store,
        deviceId: 'B',
        space: SyncSpaceConfig.clan(
          b.state,
          clanSide: () => b.state.spaceSettings(AppSpace.clan).clanSide,
          selfPersonId: () => b.state.myClanPersonId,
        ),
      );
      final cloud = CloudClanService(
        remote: remote,
        state: b.state,
        clanSync: engine,
        now: clock.call,
      );
      final cid = await cloud.createClan(
        const AuthUser(uid: 'uid_B_break', displayName: 'B Break'),
      );
      expect(b.state.cloudClanId, cid);
      expect(engine.status.value, SyncStatus.error);
      await engine.stop();
    });
  });

  group('Cô lập rời họ và rời nhà', () {
    test(
        'rời họ giữ nhà: xoá members/{uidB} và clanId trên users/{uidB}, '
        'giữ familyId, cloudUid, familySync, dữ liệu nhà, Cá nhân, Két, ngoại và tôi',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('fh_leave_clan_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final encFile = File('${tempDir.path}/vault.enc')
        ..writeAsBytesSync([1, 2, 3]);

      // A và B cùng gắn nhà F1 và họ C1.
      final fid = await a.familyCloud.createFamily(a.user);
      final famCode = await a.familyCloud.createInviteCode();
      await b.familyCloud.joinWithCode(b.user, famCode);

      a.state.createClan(name: 'Họ Hoàng');
      a.state.genealogy.addMember(
        const ClanMember(
          id: 'p_clan_elder',
          name: 'Cụ Hoàng Tổ',
          relation: 'Cụ Khởi Tổ',
          branch: 'Đại Tôn',
          generation: 1,
          side: 'PATERNAL',
        ),
      );
      final camp = a.state.createFundCampaign(title: 'Giỗ Tổ 2026')!;
      a.state.recordFundContribution(
        campaignId: camp.id,
        personName: 'Người A',
        personId: a.state.myClanPersonId,
        amount: 500000,
      );
      a.state.addTask(_task('t_clan_shared', 'Dọn nhà thờ'));
      await a.clanSync.flush();

      final cid = await a.clanCloud.createClan(a.user);
      final clanCode = await a.clanCloud.createClanInvite();
      await b.clanCloud.joinClanWithCode(b.user, clanCode);
      await _settle();
      await a.clanCloud.setMemberLevel('uid_B', 'manager');
      await _settle();

      final bSelfId = b.state.myPersonId;
      b.state.genealogy.addMember(
        const ClanMember(
          id: 'p_b_ngoai',
          name: 'Bà Ngoại B',
          relation: 'Bà ngoại',
          branch: 'Bên Ngoại',
          generation: 2,
          side: 'MATERNAL',
        ),
      );
      b.state.addTask(_task('t_b_fam', 'Rửa bát', space: AppSpace.family));
      b.state.addTask(_task(
        't_b_clan_alarm',
        'Nhắc giỗ họ',
        space: AppSpace.clan,
        dueDate: '20/12/2026',
        dueTime: '08:00',
        remindBefore: 30,
      ));
      b.state.addSharedNote('Bí mật cá nhân', 'Riêng B', spaceOwner: 'PERSONAL');
      b.state.addVaultDocument(VaultDocument(
        id: 'v_b',
        title: 'CCCD B',
        type: 'CCCD',
        encryptedSize: '1 KB',
        updatedAt: '04/12/2026',
        spaceOwner: 'PERSONAL',
        encryptedFilePath: encFile.path,
      ));
      a.state.setCategoryBudget('Lễ tết', 2000000, space: AppSpace.clan);
      a.state.setCategoryBudget('Ăn uống', 3000000, space: AppSpace.family);
      b.state.setSpace(AppSpace.clan);
      await a.clanSync.flush();
      await a.familySync.flush();
      await b.clanSync.flush();
      await b.familySync.flush();
      await _settle();
      expect(b.state.categoryBudgetsFor(AppSpace.clan)['Lễ tết'], 2000000);
      expect(b.state.categoryBudgetsFor(AppSpace.family)['Ăn uống'], 3000000);

      final clanTaskAlarmId = FamilyHubState.taskAlarmId('t_b_clan_alarm');
      expect(
        (await b.state.alarmService.getActiveAlarms()).map((x) => x.id),
        contains(clanTaskAlarmId),
      );

      await b.clanCloud.leaveClan();
      await _settle();

      // Server: B ra khỏi họ, mất clanId, vẫn còn trong nhà và giữ familyId.
      expect(await a.remote.getDoc('clans/$cid/members', 'uid_B'), isNull);
      expect(await a.remote.getDoc('families/$fid/members', 'uid_B'), isNotNull);
      final userDoc = await a.remote.getDoc('users', 'uid_B');
      expect(userDoc, isNotNull);
      expect(userDoc!['familyId'], fid);
      expect(userDoc['clanId'], isNull);

      // State B: mất clan, giữ nhà & authUid.
      expect(b.state.isCloudBound, isTrue);
      expect(b.state.isClanCloudBound, isFalse);
      expect(b.state.isAnyCloudBound, isTrue);
      expect(b.state.cloudFamilyId, fid);
      expect(b.state.cloudClanId, isNull);
      expect(b.state.authAccount.cloudUid, 'uid_B');
      expect(b.state.hasClan, isFalse);
      expect(b.state.activeSpace, AppSpace.family);
      expect(b.clanSync.status.value, SyncStatus.off);
      expect(b.familySync.status.value, SyncStatus.synced);
      expect(await b.store.readJson('sync_shadow_$cid'), isNull);
      expect(await b.store.readJson('sync_shadow_$fid'), isNotNull);

      // Dữ liệu họ mất; nhà, cá nhân, két, ngoại, người tôi còn.
      expect(b.state.tasks.where((t) => t.spaceOwner == AppSpace.clan), isEmpty);
      expect(b.state.tasks.map((t) => t.id), contains('t_b_fam'));
      expect(b.state.fundCampaigns, isEmpty);
      expect(b.state.fundEntriesFor(camp.id), isEmpty);
      expect(b.state.categoryBudgetsFor(AppSpace.clan), isEmpty);
      expect(b.state.categoryBudgetsFor(AppSpace.family)['Ăn uống'], 3000000);
      expect(b.state.sharedNotes.map((n) => n.title), ['Bí mật cá nhân']);
      expect(b.state.vaultDocs.map((v) => v.id), ['v_b']);
      expect(encFile.existsSync(), isTrue);
      expect(b.state.genealogy.findMember('p_clan_elder'), isNull);
      expect(b.state.genealogy.findMember('p_b_ngoai'), isNotNull);
      expect(b.state.genealogy.findMember(bSelfId), isNotNull);
      expect(
        (await b.state.alarmService.getActiveAlarms()).map((x) => x.id),
        isNot(contains(clanTaskAlarmId)),
      );

      // familySync vẫn đồng bộ bình thường sau khi rời họ.
      b.state.addShoppingText('Hành lá sau rời họ');
      await b.familySync.flush();
      await _settle();
      expect(
        a.state.shoppingList.map((s) => s.name).join(' '),
        contains('Hành lá sau rời họ'),
      );
    });

    test(
        'rời nhà giữ họ: xoá members/{uidB} nhà và familyId trên users/{uidB}, '
        'giữ clanId, cloudUid, clanSync và dữ liệu họ', () async {
      final fid = await a.familyCloud.createFamily(a.user);
      final famCode = await a.familyCloud.createInviteCode();
      await b.familyCloud.joinWithCode(b.user, famCode);

      a.state.createClan(name: 'Họ Đỗ');
      a.state.genealogy.addMember(
        const ClanMember(
          id: 'p_do_root',
          name: 'Cụ Đỗ Tổ',
          relation: 'Cụ Khởi Tổ',
          branch: 'Đại Tôn',
          generation: 1,
        ),
      );
      final cid = await a.clanCloud.createClan(a.user);
      final clanCode = await a.clanCloud.createClanInvite();
      await b.clanCloud.joinClanWithCode(b.user, clanCode);
      await _settle();
      await a.clanCloud.setMemberLevel('uid_B', 'manager');
      await _settle();

      b.state.addShoppingText('Thịt bò');
      b.state.addTask(_task('t_b_clan', 'Mua hương', space: AppSpace.clan));
      await b.clanSync.flush();
      await b.familySync.flush();
      await _settle();

      await b.familyCloud.leaveFamily();
      await _settle();

      // Server: B rời nhà, giữ clanId trên users/{uidB}.
      expect(await a.remote.getDoc('families/$fid/members', 'uid_B'), isNull);
      expect(await a.remote.getDoc('clans/$cid/members', 'uid_B'), isNotNull);
      final userDoc = await a.remote.getDoc('users', 'uid_B');
      expect(userDoc, isNotNull);
      expect(userDoc!['familyId'], isNull);
      expect(userDoc['clanId'], cid);
      expect(await b.familyCloud.findFamily(b.user), isNull);

      // State B: mất nhà, giữ họ & cloudUid.
      expect(b.state.isCloudBound, isFalse);
      expect(b.state.isClanCloudBound, isTrue);
      expect(b.state.isAnyCloudBound, isTrue);
      expect(b.state.cloudFamilyId, isNull);
      expect(b.state.cloudClanId, cid);
      expect(b.state.authAccount.cloudUid, 'uid_B');
      expect(b.state.shoppingList, isEmpty);
      expect(b.state.hasClan, isTrue);
      expect(b.state.tasks.map((t) => t.id), contains('t_b_clan'));
      expect(b.state.genealogy.findMember('p_do_root'), isNotNull);
      expect(b.familySync.status.value, SyncStatus.off);
      expect(b.clanSync.status.value, SyncStatus.synced);
      expect(await b.store.readJson('sync_shadow_$fid'), isNull);
      expect(await b.store.readJson('sync_shadow_$cid'), isNotNull);

      // clanSync vẫn đồng bộ bình thường sau khi rời nhà.
      a.state.addTask(_task('t_a_after', 'Chuẩn bị cỗ'));
      await a.clanSync.flush();
      await _settle();
      expect(b.state.tasks.map((t) => t.id), contains('t_a_after'));

      // Rời tiếp họ -> users/{uidB} bị xoá hẳn vì cả hai đều trống.
      await b.clanCloud.leaveClan();
      await _settle();
      expect(await a.remote.getDoc('users', 'uid_B'), isNull);
    });
  });

  group('Máy mới chỉ gắn họ & tách biệt actorPersonIdFor', () {
    test(
        'chỉ gắn họ trên máy mới: myPersonId == cloudClanPersonId, '
        'linkedGenealogyMemberId == cloudClanPersonId, resumeClan và T2-M1 '
        'đặt egoMemberId == myClanPersonId mà không phát localChanges',
        () async {
      a.state.createClan(name: 'Họ Vũ');
      final aClanPid = a.state.myPersonId;
      a.state.genealogy.addMember(
        ClanMember(
          id: aClanPid,
          name: 'Vũ Văn A',
          relation: 'Chủ hộ',
          branch: 'Chi 1',
          generation: 2,
          side: 'SELF',
        ),
      );
      final cid = await a.clanCloud.createClan(a.user);
      await a.clanSync.flush();
      await _settle();

      // Máy mới hoàn toàn trống (!isCloudBound, hồ sơ trống), vào lại họ của A.
      final phone2 = _ClanDevice('A2', backend, clock, uid: 'uid_A')
        ..createEmpty();
      var emitted = 0;
      final sub = phone2.state.localChanges.listen((_) => emitted++);

      expect(await phone2.clanCloud.resumeClan(phone2.user), isTrue);
      await _settle();

      expect(emitted, 0);
      expect(phone2.state.isCloudBound, isFalse);
      expect(phone2.state.isClanCloudBound, isTrue);
      expect(phone2.state.isAnyCloudBound, isTrue);
      expect(phone2.state.hasClan, isTrue);
      expect(phone2.state.cloudClanId, cid);
      expect(phone2.state.authAccount.cloudClanPersonId, aClanPid);
      expect(phone2.state.myClanPersonId, aClanPid);
      expect(phone2.state.myPersonId, aClanPid);
      expect(phone2.state.userProfile.linkedGenealogyMemberId, aClanPid);
      expect(phone2.state.userProfile.fullName, 'Người A');
      expect(phone2.state.genealogy.egoMemberId, aClanPid);

      // Các guard dùng isAnyCloudBound phải hoạt động với máy chỉ gắn họ.
      await expectLater(phone2.state.enterExploreMode(), throwsStateError);
      phone2.state.syncFromFirebaseUser(
        const AuthUser(uid: 'uid_OTHER', displayName: 'Kẻ khác'),
      );
      expect(phone2.state.authAccount.cloudUid, 'uid_A');
      phone2.state.setActingMember('fm_other');
      expect(phone2.state.actingMemberId, isNull);

      // actingMemberForSpace(clan) trả null nếu chưa có cm_<uid> hoặc myClanPersonId,
      // không rơi về admin đầu tiên trong danh sách.
      phone2.state.updateSpaceSettings(
        phone2.state.spaceSettings(AppSpace.clan).copyWith(
          members: const [
            SpaceMember(
              id: 'cm_other_admin',
              personId: 'p_other_admin',
              name: 'Admin Khác',
              relation: 'Trưởng họ',
              role: 'Quản trị',
              accessLevel: SpaceAccessLevel.admin,
            ),
          ],
        ),
      );
      expect(phone2.state.actingMemberForSpace(AppSpace.clan), isNull);
      phone2.state.updateSpaceSettings(
        phone2.state.spaceSettings(AppSpace.clan).copyWith(
          members: [
            const SpaceMember(
              id: 'cm_other_admin',
              personId: 'p_other_admin',
              name: 'Admin Khác',
              relation: 'Trưởng họ',
              role: 'Quản trị',
              accessLevel: SpaceAccessLevel.admin,
            ),
            SpaceMember(
              id: 'cm_uid_A',
              personId: aClanPid,
              name: 'Người A',
              relation: 'Thành viên',
              role: 'Thành viên họ',
              accessLevel: SpaceAccessLevel.member,
            ),
          ],
        ),
      );
      expect(
        phone2.state.actingMemberForSpace(AppSpace.clan)?.id,
        'cm_uid_A',
      );

      // Kiểm trực tiếp T2-M1 trên applyRemoteJson khi egoMemberId đang rỗng.
      final phone3 = _ClanDevice('A3', backend, clock, uid: 'uid_A')
        ..createEmpty();
      phone3.state.bindCloudClan(
        uid: 'uid_A',
        clanId: cid,
        personId: 'p_clan_new',
        level: SpaceAccessLevel.member,
      );
      var emitted3 = 0;
      final sub3 = phone3.state.localChanges.listen((_) => emitted3++);
      phone3.state.applyRemoteJson({
        'clanPersons': [
          {
            'id': 'p_clan_new',
            'name': 'Thành viên mới',
            'relation': 'Thành viên',
            'branch': 'Chi 1',
            'generation': 3,
            'side': 'PATERNAL',
          },
        ],
      });
      expect(emitted3, 0);
      expect(phone3.state.genealogy.egoMemberId, 'p_clan_new');

      // unbindCloudIdentity trên tài khoản có cả nhà & họ vẫn giữ cloudUid và cloudClan*;
      // unbindCloudClanIdentity khi chỉ có họ sẽ xoá cả cloudUid.
      phone3.state.bindCloudIdentity(
        uid: 'uid_A',
        personId: 'p_fam',
        level: SpaceAccessLevel.admin,
        familyId: 'f_1',
      );
      phone3.state.unbindCloudIdentity();
      expect(phone3.state.isCloudBound, isFalse);
      expect(phone3.state.isClanCloudBound, isTrue);
      expect(phone3.state.authAccount.cloudUid, 'uid_A');
      expect(phone3.state.cloudClanId, cid);
      phone3.state.unbindCloudClanIdentity();
      expect(phone3.state.isClanCloudBound, isFalse);
      expect(phone3.state.authAccount.cloudUid, isNull);

      await sub.cancel();
      await sub3.cancel();
      await phone2.dispose();
      await phone3.dispose();
    });

    test(
        'tách biệt actorPersonIdFor theo không gian khi myClanPersonId != myPersonId',
        () async {
      final state = a.state;
      state.bindCloudIdentity(
        uid: 'uid_dual',
        personId: 'pF',
        level: SpaceAccessLevel.admin,
        familyId: 'f_1',
        memberName: 'Người A',
      );
      state.bindCloudClan(
        uid: 'uid_dual',
        clanId: 'c_1',
        personId: 'pC',
        level: SpaceAccessLevel.admin,
        memberName: 'Người A',
      );
      state.genealogy.addMember(
        const ClanMember(
          id: 'pF',
          name: 'Tôi Nhà',
          relation: 'Bản thân',
          branch: 'Chi 1',
          generation: 3,
          side: 'SELF',
        ),
      );
      state.genealogy.addMember(
        const ClanMember(
          id: 'pC',
          name: 'Tôi Họ',
          relation: 'Thành viên',
          branch: 'Chi 2',
          generation: 3,
          side: 'PATERNAL',
        ),
      );
      state.setSpace(AppSpace.family);

      expect(state.myPersonId, 'pF');
      expect(state.myClanPersonId, 'pC');
      expect(state.currentActorPersonId, 'pF');
      expect(state.actorPersonIdFor(AppSpace.family), 'pF');
      expect(state.actorPersonIdFor(AppSpace.clan), 'pC');

      // Tự sửa & đề nghị sửa cây dùng pC dù đang ở tab Gia đình.
      expect(state.canSelfEditTreePerson('pC'), isTrue);
      expect(state.canSelfEditTreePerson('pF'), isFalse);
      final tcr = state.requestTreeChange(personId: 'pC', kind: 'edit')!;
      expect(tcr.requesterId, 'pC');

      // Khuyến học dùng pC.
      state.saveScholarshipRound(
        const ScholarshipRound(
          id: 'sr_1',
          schoolYear: '2026–2027',
          deadline: '31/12/2099',
          awardDate: '15/01/2100',
        ),
      );
      final sub = state.submitScholarship(
        studentName: 'Cháu An',
        personId: 'p_child',
        achievement: 'HSG Toán',
        category: 'hsg_tinh',
      )!;
      expect(sub.submittedById, 'pC');
      expect(state.myScholarshipSubmissions.map((s) => s.id), contains(sub.id));
      expect(state.withdrawScholarship(sub.id), isTrue);

      final sub2 = state.submitScholarship(
        studentName: 'Cháu Bình',
        personId: 'p_child_2',
        achievement: 'HSG Lý',
        category: 'hsg_tinh',
      )!;
      expect(state.reviewScholarship(sub2.id, approve: false, note: 'Thiếu ảnh'),
          isTrue);
      expect(
        state.resubmitScholarship(
          sub2.id,
          achievement: 'HSG Lý cấp tỉnh',
          category: 'hsg_tinh',
        ),
        isTrue,
      );

      // Lễ trao thưởng sắp tới nhận theo pC.
      final now = DateTime.now();
      final awardDay = now.add(const Duration(days: 1));
      final awardDayStr =
          '${awardDay.day.toString().padLeft(2, '0')}/${awardDay.month.toString().padLeft(2, '0')}/${awardDay.year}';
      state.saveScholarshipRound(
        ScholarshipRound(
          id: 'sr_1',
          schoolYear: '2026–2027',
          deadline: '31/12/2099',
          awardDate: awardDayStr,
        ),
      );
      final sub3 = state.submitScholarship(
        studentName: 'Cháu Cúc',
        personId: 'pC',
        achievement: 'HSG Văn',
        category: 'hsg_tinh',
      )!;
      state.reviewScholarship(sub3.id, approve: true, reward: 200000);
      expect(state.scholarshipCeremonyNotes(now), isNotEmpty);

      // Lời mời & RSVP theo không gian.
      final clanInv = state.createInvitation(
        eventKey: 'ev_gio',
        title: 'Giỗ Tổ',
        eventDate: DateTime(2026, 12, 20),
        space: AppSpace.clan,
        inviteeIds: ['p_other'],
      )!;
      expect(clanInv.hostPersonId, 'pC');
      expect(state.isInvitationHost(clanInv), isTrue);

      state.submitEventRsvp(
        eventId: 'ev_ext_clan',
        eventTitle: 'Họp họ',
        space: AppSpace.clan,
        status: RsvpStatus.going,
      );
      final rsvp = state.myRsvpForEvent('ev_ext_clan', space: AppSpace.clan);
      expect(rsvp?.personId, 'pC');
      expect(state.myRsvpForEvent('ev_ext_clan', space: AppSpace.family), isNull);

      final camp = state.createFundCampaign(
        title: 'Quỹ Đền',
        hideAmounts: true,
        deadline: awardDayStr,
      )!;
      // Quỹ họ & quyền xem SĐT dùng pC (thử khi member để không phải treasurer).
      state.bindCloudClan(
        uid: 'uid_dual',
        clanId: 'c_1',
        personId: 'pC',
        level: SpaceAccessLevel.member,
      );
      final entryByPc = FundEntry(
        id: 'fe_pc',
        campaignId: camp.id,
        kind: 'in',
        personName: 'Người A',
        personId: 'pC',
        amount: 300000,
        atIso: now.toIso8601String(),
        confirmed: true,
        confirmedBy: 'Thủ quỹ',
        recordedBy: 'Người A',
      );
      state.applyRemoteJson({
        'fundEntries': [entryByPc.toJson()],
      });
      expect(state.canSeeFundAmount(camp, entryByPc), isTrue);
      expect(
        state.fundNotifications(now).any((n) => n.id == 'live_fund_ok_fe_pc'),
        isTrue,
      );
      expect(state.canSeeContactOf('pC'), isTrue);

      // S0-M3: việc họ & tin clanBroadcast dùng pC dù đang ở tab Gia đình;
      // chuyển sang tab Gia đình / Dòng họ vẫn giữ nguyên tách biệt 2 chiều.
      state.bindCloudClan(
        uid: 'uid_dual',
        clanId: 'c_1',
        personId: 'pC',
        level: SpaceAccessLevel.admin,
      );
      state.addTask(_task('t_s0_clan', 'Việc họ', space: AppSpace.clan));
      final addedTask = state.tasks.firstWhere((t) => t.id == 't_s0_clan');
      expect(addedTask.createdById, 'pC');
      state.toggleTaskCompleted('t_s0_clan');
      final toggledTask = state.tasks.firstWhere((t) => t.id == 't_s0_clan');
      expect(toggledTask.history.first.byId, 'pC');

      final clanMsg = state.sendFamilyMessage(
        channel: MessageChannelType.clanBroadcast,
        content: 'Thông báo họp họ',
      )!;
      expect(clanMsg.senderPersonId, 'pC');
      expect(clanMsg.readByPersonIds, ['pC']);
      expect(state.canDeleteMessage(clanMsg), isTrue);

      // Ngược lại: khi đang ở tab Dòng họ, tạo lời mời Gia đình vẫn dùng pF.
      state.setSpace(AppSpace.clan);
      final famInv = state.createInvitation(
        eventKey: 'ev_nha',
        title: 'Cơm gia đình',
        eventDate: DateTime(2026, 12, 22),
        space: AppSpace.family,
        inviteeIds: ['p_fam_other'],
      )!;
      expect(famInv.hostPersonId, 'pF');
      expect(state.actorPersonIdFor(AppSpace.family), 'pF');
      expect(state.actorPersonIdFor(AppSpace.clan), 'pC');
    });

    test(
        'nhắn riêng (DM) và đếm tin chưa đọc dùng đúng mã theo không gian '
        'dù đang ở tab Dòng họ hay Gia đình', () async {
      final state = a.state;
      state.bindCloudIdentity(
        uid: 'uid_dual_dm',
        personId: 'pF',
        level: SpaceAccessLevel.admin,
        familyId: 'f_1',
        memberName: 'Tôi Nhà',
      );
      state.bindCloudClan(
        uid: 'uid_dual_dm',
        clanId: 'c_1',
        personId: 'pC',
        level: SpaceAccessLevel.admin,
        memberName: 'Tôi Họ',
      );
      state.updateSpaceSettings(
        state.spaceSettings(AppSpace.family).copyWith(
          members: const [
            SpaceMember(
              id: 'fm_self',
              personId: 'pF',
              name: 'Tôi Nhà',
              relation: 'Bản thân',
              role: 'Quản trị',
              accessLevel: SpaceAccessLevel.admin,
            ),
            SpaceMember(
              id: 'fm_peer',
              personId: 'p_fam_peer',
              name: 'Vợ Nhà',
              relation: 'Vợ',
              role: 'Thành viên',
              accessLevel: SpaceAccessLevel.member,
            ),
          ],
        ),
      );
      state.updateSpaceSettings(
        state.spaceSettings(AppSpace.clan).copyWith(
          members: const [
            SpaceMember(
              id: 'cm_uid_dual_dm',
              personId: 'pC',
              name: 'Tôi Họ',
              relation: 'Thành viên',
              role: 'Quản trị',
              accessLevel: SpaceAccessLevel.admin,
            ),
            SpaceMember(
              id: 'cm_peer',
              personId: 'p_clan_peer',
              name: 'Chú Họ',
              relation: 'Chú',
              role: 'Thành viên họ',
              accessLevel: SpaceAccessLevel.member,
            ),
          ],
        ),
      );

      // Đang ở tab Dòng họ (currentActorPersonId == 'pC').
      state.setSpace(AppSpace.clan);
      expect(state.currentActorPersonId, 'pC');

      // 1. DM key, peerOfConversation, sendToConversation, directMessageCandidates.
      final dmKey = state.directKeyWith('p_fam_peer');
      expect(dmKey, directConversationKey('pF', 'p_fam_peer'));
      expect(state.peerOfConversation(dmKey), 'p_fam_peer');

      final sentDm = state.sendToConversation(dmKey, content: 'Chào vợ')!;
      expect(sentDm.channel, MessageChannelType.direct);
      expect(sentDm.senderPersonId, 'pF');
      expect(sentDm.participantIds, ['pF', 'p_fam_peer']);

      final candidateIds =
          state.directMessageCandidates().map((m) => m.effectivePersonId);
      expect(candidateIds, isNot(contains('pF')));
      expect(candidateIds, isNot(contains('pC')));
      expect(candidateIds, containsAll(['p_fam_peer', 'p_clan_peer']));

      // 2. Tin chưa đọc: tin Gia đình (pF), DM (pF), tin Dòng họ (pC)
      // phải tính đúng trên cả 2 tab.
      final tIso = DateTime.utc(2026, 12, 4, 10).toIso8601String();
      state.applyRemoteJson({
        'familyMessages': [
          sentDm.toJson(),
          FamilyMessage(
            id: 'dm_in',
            channel: MessageChannelType.direct,
            participantIds: const ['pF', 'p_fam_peer'],
            senderPersonId: 'p_fam_peer',
            senderName: 'Vợ Nhà',
            recipientName: 'Tôi Nhà',
            content: 'Em nghe đây',
            createdAtIso: tIso,
            timeLabel: 'Hôm nay, 10:00',
            readByPersonIds: const ['p_fam_peer'],
          ).toJson(),
          FamilyMessage(
            id: 'fam_in',
            channel: MessageChannelType.familyChat,
            senderPersonId: 'p_fam_peer',
            senderName: 'Vợ Nhà',
            content: 'Tối ăn phở nhé',
            createdAtIso: tIso,
            timeLabel: 'Hôm nay, 10:01',
            readByPersonIds: const ['p_fam_peer'],
          ).toJson(),
          FamilyMessage(
            id: 'clan_in',
            channel: MessageChannelType.clanBroadcast,
            senderPersonId: 'p_clan_peer',
            senderName: 'Chú Họ',
            content: 'Chủ nhật họp họ',
            createdAtIso: tIso,
            timeLabel: 'Hôm nay, 10:02',
            readByPersonIds: const ['p_clan_peer'],
          ).toJson(),
        ],
      });

      final dmConv = state
          .messageConversations()
          .firstWhere((c) => c.key == dmKey);
      expect(dmConv.peerPersonId, 'p_fam_peer');
      expect(dmConv.unreadCount, 1);

      expect(state.unreadMessagesCount(MessageChannelType.direct), 1);
      expect(state.unreadMessagesCount(MessageChannelType.familyChat), 1);
      expect(state.unreadMessagesCount(MessageChannelType.clanBroadcast), 1);
      expect(state.unreadMessagesCount(), 3);
      expect(state.totalUnreadInboxCount, state.unreadNotificationCount + 3);

      // Chuyển sang tab Gia đình vẫn cho cùng kết quả chính xác.
      state.setSpace(AppSpace.family);
      expect(state.unreadMessagesCount(MessageChannelType.direct), 1);
      expect(state.unreadMessagesCount(MessageChannelType.familyChat), 1);
      expect(state.unreadMessagesCount(MessageChannelType.clanBroadcast), 1);
      expect(state.unreadMessagesCount(), 3);
      expect(state.totalUnreadInboxCount, state.unreadNotificationCount + 3);

      // Đánh dấu đã đọc từ tab đối diện.
      state.markChannelMessagesRead(MessageChannelType.clanBroadcast);
      expect(state.unreadMessagesCount(MessageChannelType.clanBroadcast), 0);
      expect(state.unreadMessagesCount(), 2);

      state.setSpace(AppSpace.clan);
      state.markChannelMessagesRead(MessageChannelType.familyChat);
      state.markConversationRead(dmKey);
      expect(state.unreadMessagesCount(), 0);

      // Khi chỉ gắn họ (!isCloudBound) và fm_self mang id riêng khác myClanPersonId,
      // directMessageCandidates vẫn loại cả id nhà riêng đó.
      final soloClan = _ClanDevice('SOLO', backend, clock)..createFresh();
      soloClan.state.bindCloudClan(
        uid: 'uid_solo',
        clanId: 'c_solo',
        personId: 'pC_solo',
        level: SpaceAccessLevel.member,
      );
      soloClan.state.genealogy.addMember(
        const ClanMember(
          id: 'pC_solo',
          name: 'Tôi Họ Solo',
          relation: 'Thành viên',
          branch: 'Chi 1',
          generation: 3,
        ),
      );
      soloClan.state.linkMyGenealogyMember('pC_solo');
      final fmSelfSoloId = soloClan.state
          .spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.id == 'fm_self')
          .effectivePersonId;
      final soloCandidates = soloClan.state
          .directMessageCandidates()
          .map((m) => m.effectivePersonId);
      expect(soloCandidates, isNot(contains(fmSelfSoloId)));
      expect(soloCandidates, isNot(contains('pC_solo')));
      await soloClan.dispose();
    });

    test(
        'sendLoveMessage, sendSeniorQuickReply, addVital, studyReminders, '
        'canSeeContactOf và removeLocalSoloGenealogyMember hoạt động đúng', () {
      final state = a.state;
      state.bindCloudIdentity(
        uid: 'uid_sym',
        personId: 'pF',
        level: SpaceAccessLevel.admin,
        familyId: 'f_1',
        memberName: 'Tôi Nhà',
      );
      state.bindCloudClan(
        uid: 'uid_sym',
        clanId: 'c_1',
        personId: 'pC',
        level: SpaceAccessLevel.admin,
        memberName: 'Tôi Họ',
      );
      state.updateSpaceSettings(
        state.spaceSettings(AppSpace.family).copyWith(
          members: const [
            SpaceMember(
              id: 'fm_self',
              personId: 'pF',
              name: 'Tôi Nhà',
              relation: 'Bản thân',
              role: 'Quản trị',
              accessLevel: SpaceAccessLevel.admin,
            ),
            SpaceMember(
              id: 'fm_child',
              personId: 'p_child',
              name: 'Bé Bi',
              relation: 'Con trai',
              role: 'Thành viên',
              accessLevel: SpaceAccessLevel.member,
            ),
          ],
        ),
      );
      final today = DateTime.now();
      state.saveClassSchedule(
        ClassSchedule(
          id: 'cls_1',
          personId: 'fm_child',
          personName: 'Bé Bi',
          subject: 'Toán',
          weekdays: [today.weekday],
          time: '17:00',
          driverId: 'fm_self',
        ),
      );

      // Đang ở tab Dòng họ nhưng các thao tác phía Gia đình vẫn dùng pF.
      state.setSpace(AppSpace.clan);

      state.sendLoveMessage(
        sender: 'Tôi Nhà',
        recipient: 'Ông Bà',
        message: 'Chúc ông bà mạnh khoẻ',
      );
      final loveMsg = state
          .messagesForChannel(MessageChannelType.seniorMailbox)
          .first;
      expect(loveMsg.senderPersonId, 'pF');
      expect(loveMsg.readByPersonIds, ['pF']);

      state.sendSeniorQuickReply('Ông bà khoẻ lắm');
      final quickMsg = state
          .messagesForChannel(MessageChannelType.seniorMailbox)
          .first;
      expect(quickMsg.senderPersonId, 'pF');
      expect(quickMsg.readByPersonIds, ['pF']);

      state.addVital(
        personId: 'pF',
        personName: 'Tôi Nhà',
        kind: 'bp',
        value: 170,
        value2: 100,
      );
      final vitalMsg = state
          .messagesForChannel(MessageChannelType.familyChat)
          .first;
      expect(vitalMsg.senderPersonId, 'pF');

      expect(
        state.studyReminders(today).any((r) => r.id.startsWith('pickup_cls_1_')),
        isTrue,
      );

      // canSeeContactOf('pF') đúng ngay cả khi pF là một nút trên cây họ không shareContactWithClan
      // và chưa nằm trong danh sách thành viên Gia đình.
      state.updateSpaceSettings(
        state.spaceSettings(AppSpace.family).copyWith(members: const []),
      );
      state.genealogy.addMember(
        const ClanMember(
          id: 'pF',
          name: 'Tôi Nhà',
          relation: 'Thành viên',
          branch: 'Chi 1',
          generation: 3,
          shareContactWithClan: false,
        ),
      );
      expect(state.canSeeContactOf('pF'), isTrue);

      // removeLocalSoloGenealogyMember không xoá nút khi nút khác trỏ tới nó
      // qua parentId / motherId / spouseId kể cả khi edges và childrenIds rỗng.
      state.genealogy.addMember(
        const ClanMember(
          id: 'p_parent_solo',
          name: 'Bố Liên Kết Lệch',
          relation: 'Bố',
          branch: 'Chi 1',
          generation: 2,
        ),
      );
      state.genealogy.addMember(
        const ClanMember(
          id: 'p_child_ref',
          name: 'Con Trỏ Bố',
          relation: 'Con',
          branch: 'Chi 1',
          generation: 3,
          parentId: 'p_parent_solo',
        ),
      );
      state.removeLocalSoloGenealogyMember('p_parent_solo');
      expect(state.genealogy.findMember('p_parent_solo'), isNotNull);

      state.genealogy.addMember(
        const ClanMember(
          id: 'p_mother_solo',
          name: 'Mẹ Liên Kết Lệch',
          relation: 'Mẹ',
          branch: 'Chi 1',
          generation: 2,
        ),
      );
      state.genealogy.addMember(
        const ClanMember(
          id: 'p_child_m_ref',
          name: 'Con Trỏ Mẹ',
          relation: 'Con',
          branch: 'Chi 1',
          generation: 3,
          motherId: 'p_mother_solo',
        ),
      );
      state.removeLocalSoloGenealogyMember('p_mother_solo');
      expect(state.genealogy.findMember('p_mother_solo'), isNotNull);

      state.genealogy.addMember(
        const ClanMember(
          id: 'p_spouse_solo',
          name: 'Vợ Liên Kết Lệch',
          relation: 'Vợ',
          branch: 'Chi 1',
          generation: 2,
        ),
      );
      state.genealogy.addMember(
        const ClanMember(
          id: 'p_husband_ref',
          name: 'Chồng Trỏ Vợ',
          relation: 'Chồng',
          branch: 'Chi 1',
          generation: 2,
          spouseId: 'p_spouse_solo',
        ),
      );
      state.removeLocalSoloGenealogyMember('p_spouse_solo');
      expect(state.genealogy.findMember('p_spouse_solo'), isNotNull);
    });
  });

  group('Dữ liệu dùng thử & AuthAccount/Backup', () {
    test('createClan và joinClanWithCode ở chế độ dùng thử ném StateError, 0 ops',
        () async {
      final demo = _ClanDevice('D', backend, clock);
      await demo.createDemo();
      await expectLater(demo.clanCloud.createClan(demo.user), throwsStateError);
      await expectLater(
        demo.clanCloud.joinClanWithCode(demo.user, 'ABCDEF'),
        throwsStateError,
      );
      expect(backend.opsApplied, 0);
      expect(demo.state.isClanCloudBound, isFalse);
      await demo.dispose();
    });

    test(
        'AuthAccount clearFamilyCloud/clearClanCloud/clearCloud & importBackupJson '
        'giữ nguyên trường cloud họ', () async {
      const acc = AuthAccount(
        cloudUid: 'u1',
        cloudFamilyId: 'f1',
        cloudPersonId: 'pF',
        cloudLevel: 'admin',
        cloudClanId: 'c1',
        cloudClanPersonId: 'pC',
        cloudClanLevel: 'manager',
        cloudClanDuties: ['treasurer', 'secretary'],
        cloudClanBranchKey: 'chi 2',
      );
      final roundTrip = AuthAccount.fromJson(acc.toJson());
      expect(roundTrip.cloudClanId, 'c1');
      expect(roundTrip.cloudClanPersonId, 'pC');
      expect(roundTrip.cloudClanLevel, 'manager');
      expect(roundTrip.cloudClanDuties, ['treasurer', 'secretary']);
      expect(roundTrip.cloudClanBranchKey, 'chi 2');

      final famCleared = roundTrip.copyWith(clearFamilyCloud: true);
      expect(famCleared.cloudFamilyId, isNull);
      expect(famCleared.cloudUid, 'u1');
      expect(famCleared.cloudClanId, 'c1');

      final clanCleared = roundTrip.copyWith(clearClanCloud: true);
      expect(clanCleared.cloudClanId, isNull);
      expect(clanCleared.cloudClanDuties, isEmpty);
      expect(clanCleared.cloudClanBranchKey, '');
      expect(clanCleared.cloudUid, 'u1');
      expect(clanCleared.cloudFamilyId, 'f1');

      final allCleared = roundTrip.copyWith(clearCloud: true);
      expect(allCleared.cloudUid, isNull);
      expect(allCleared.cloudFamilyId, isNull);
      expect(allCleared.cloudClanId, isNull);

      // Backup restore giữ nguyên cloudClan*.
      final backup = a.state.exportBackupJson();
      a.state.bindCloudClan(
        uid: 'u1',
        clanId: 'c1',
        personId: 'pC',
        level: SpaceAccessLevel.manager,
        duties: const ['treasurer'],
        branchKey: 'chi 2',
      );
      expect(a.state.importBackupJson(backup), isTrue);
      expect(a.state.cloudClanId, 'c1');
      expect(a.state.authAccount.cloudClanPersonId, 'pC');
      expect(a.state.authAccount.cloudClanLevel, 'manager');
      expect(a.state.authAccount.cloudClanDuties, ['treasurer']);
      expect(a.state.authAccount.cloudClanBranchKey, 'chi 2');
    });

    test('signOutAndClearClan xoá shadow và activeInvite', () async {
      final cid = await a.clanCloud.createClan(a.user);
      await a.clanCloud.createClanInvite();
      await a.clanSync.flush();
      expect(a.clanCloud.activeInvite, isNotNull);
      expect(await a.store.readJson('sync_shadow_$cid'), isNotNull);

      await a.clanCloud.signOutAndClearClan();
      expect(a.clanCloud.activeInvite, isNull);
      expect(a.clanSync.status.value, SyncStatus.off);
      expect(await a.store.readJson('sync_shadow_$cid'), isNull);
    });

    test(
        'N-04: rejectClaimRequest dọn claimedByAccountId, linkedGenealogyMemberId và egoMemberId',
        () {
      b.state.createClan(name: 'Họ Phạm');
      b.state.genealogy.addMember(const ClanMember(
        id: 'p_claim_clean',
        name: 'Phạm Hoàng',
        relation: 'Cháu',
        branch: 'Chi 1',
        generation: 3,
      ));
      b.state.syncPersonFields(
        personId: 'p_claim_clean',
        fullName: 'Phạm Hoàng',
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: b.state.authAccount.id,
      );
      b.state.linkMyGenealogyMember('p_claim_clean');
      final req = b.state.submitClanClaimRequest(
        targetPersonId: 'p_claim_clean',
        targetPersonName: 'Phạm Hoàng',
        requesterAccountId: b.state.authAccount.id,
        requesterName: 'Phạm Hoàng',
      );
      b.state.rejectClaimRequest(req.id);

      final person = b.state.personForId('p_claim_clean')!;
      expect(person.lifecycleStatus, PersonLifecycleStatus.managed);
      expect(person.claimedByAccountId, isNull);
      expect(b.state.userProfile.linkedGenealogyMemberId, isEmpty);
      expect(b.state.genealogy.egoMemberId, isEmpty);
    });
  });
}
