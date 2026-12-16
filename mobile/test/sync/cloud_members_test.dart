import 'dart:async';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/cloud_member_info.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

class _Clock {
  DateTime now = DateTime.utc(2026, 12, 4, 9);
  DateTime call() => now;
}

/// Một máy: sổ mới trống, kho trên máy riêng, nối chung một server.
class _Device {
  _Device(this.id, this.backend, this.clock)
      : user = AuthUser(uid: 'uid_$id', displayName: 'Người $id') {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: 'Người $id',
      familyName: 'Nhà $id',
      quickRelatives: const [],
    );
    remote = MemoryRemoteStore.client(backend, id);
    engine =
        SyncEngine(state: state, remote: remote, local: store, deviceId: id);
    cloud = CloudFamilyService(
      remote: remote,
      state: state,
      sync: engine,
      now: clock.call,
    );
  }

  final String id;
  final MemoryBackend backend;
  final _Clock clock;
  final AuthUser user;
  final store = MemoryKeyValueStore();
  late final FamilyHubState state;
  late final MemoryRemoteStore remote;
  late final SyncEngine engine;
  late final CloudFamilyService cloud;

  List<SpaceMember> get family =>
      state.spaceSettings(AppSpace.family).members;

  SpaceMember? memberOf(String personId) =>
      family.where((m) => m.effectivePersonId == personId).firstOrNull;
}

/// Đọc `members` lỗi hoặc giữ in-flight, và điều khiển stream watch `members`.
class _FlakyMembers implements RemoteStore {
  _FlakyMembers(this._inner);
  final RemoteStore _inner;
  bool fail = true;
  Completer<void>? membersFetchGate;
  final Map<String, StreamController<List<RemoteChange>>> live = {};

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) =>
      _inner.apply(ops, deviceId: deviceId);

  @override
  Stream<List<RemoteChange>> watch(
    String path, {
    QueryFilter? filter,
  }) {
    final c = StreamController<List<RemoteChange>>();
    final sub = _inner.watch(path, filter: filter).listen(c.add, onError: c.addError);
    c.onCancel = sub.cancel;
    live[path] = c;
    return c.stream;
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String path, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) async {
    if (path.endsWith('/members')) {
      if (membersFetchGate != null) await membersFetchGate!.future;
      if (fail) throw const RemotePermissionException();
    }
    return _inner.fetchAll(path, serverOnly: serverOnly, filter: filter);
  }

  @override
  Future<Map<String, dynamic>?> getDoc(String path, String id) =>
      _inner.getDoc(path, id);
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late MemoryBackend backend;
  late _Clock clock;
  late _Device a;
  late _Device b;
  late _Device c;

  setUp(() {
    clock = _Clock();
    backend = MemoryBackend(clock: clock.call);
    a = _Device('A', backend, clock);
    b = _Device('B', backend, clock);
    c = _Device('C', backend, clock);
  });

  tearDown(() async {
    await a.engine.stop();
    await b.engine.stop();
    await c.engine.stop();
  });

  /// A tạo nhà, B vào bằng mã. Trả mã nhà.
  Future<String> aCreatesBJoins() async {
    final fid = await a.cloud.createFamily(a.user);
    final code = await a.cloud.createInviteCode();
    await b.cloud.joinWithCode(b.user, code);
    await _settle();
    return fid;
  }

  test('máy B vào nhà thì máy A thấy B trong danh sách thành viên',
      () async {
    final bPerson = b.state.currentActorPersonId;
    await aCreatesBJoins();

    final m = a.memberOf(bPerson);
    expect(m, isNotNull);
    expect(m!.id, 'cm_uid_B');
    expect(m.name, 'Người B');
    expect(m.accessLevel, SpaceAccessLevel.member);
    expect(m.role, SpaceAccessLevel.member.shortLabelFor(AppSpace.family));
    // A không bị thêm trùng chính mình.
    final aPerson = a.state.currentActorPersonId;
    expect(a.family.where((x) => x.effectivePersonId == aPerson).length, 1);
  });

  test(
      'máy A là quản trị thì thành viên mới được lưu và gửi lên spaceSettings',
      () async {
    final bPerson = b.state.currentActorPersonId;
    final fid = await aCreatesBJoins();
    await a.engine.flush();
    await _settle();

    final doc =
        await a.remote.getDoc('families/$fid/spaceSettings', 'value');
    expect(doc.toString(), contains(bPerson));
    expect(doc.toString(), contains('cm_uid_B'));

    // Máy thứ ba vào sau thấy B qua spaceSettings (dù chưa nghe members).
    final code = await a.cloud.createInviteCode();
    await c.cloud.joinWithCode(c.user, code);
    await _settle();
    expect(c.memberOf(bPerson), isNotNull);
    // B cũng thấy chính mình trong danh sách nhà.
    expect(b.memberOf(bPerson), isNotNull);
  });

  test('máy không phải quản trị chỉ hiện trên máy, không gửi spaceSettings',
      () async {
    final cPerson = c.state.currentActorPersonId;
    final fid = await aCreatesBJoins();
    await a.engine.flush();
    final code = await a.cloud.createInviteCode();
    // A tắt đồng bộ: không ai quản trị nghe lúc C vào.
    await a.engine.stop();
    final before =
        await b.remote.getDoc('families/$fid/spaceSettings', 'value');

    await c.cloud.joinWithCode(c.user, code);
    await _settle();
    await b.engine.flush();
    await _settle();

    expect(b.memberOf(cPerson), isNotNull);
    expect(b.memberOf(cPerson)!.accessLevel, SpaceAccessLevel.member);
    final after =
        await b.remote.getDoc('families/$fid/spaceSettings', 'value');
    expect(after, before);
    expect(after!['_by'], isNot('B'));
    expect(after.toString(), isNot(contains(cPerson)));
  });

  test(
      'máy không phải quản trị có thành viên chỉ trên máy vẫn nhận cài đặt '
      'của quản trị khi mở lại', () async {
    final cPerson = c.state.currentActorPersonId;
    final fid = await aCreatesBJoins();
    await a.engine.flush();
    final code = await a.cloud.createInviteCode();
    await a.engine.stop();
    await c.cloud.joinWithCode(c.user, code);
    await _settle();
    expect(b.memberOf(cPerson), isNotNull);

    // B tắt app. A có mạng lại, đổi tên nhà.
    await b.engine.stop();
    await a.engine.start(familyId: fid);
    a.state.updateSpaceSettings(
        a.state.spaceSettings(AppSpace.family).copyWith(name: 'Nhà Mới'));
    await a.engine.flush();
    await _settle();

    await b.engine.start(familyId: fid);
    await _settle();
    expect(b.state.spaceSettings(AppSpace.family).name, 'Nhà Mới');
    expect(b.memberOf(cPerson), isNotNull);
    expect(
        b.family.where((m) => m.effectivePersonId == cPerson).length, 1);
  });

  test('tải members lần đầu lỗi thì lần thay đổi sau vẫn tải lại', () async {
    final cPerson = c.state.currentActorPersonId;
    final fid = await aCreatesBJoins();
    await a.engine.flush();
    final code = await a.cloud.createInviteCode();
    await a.engine.stop();
    await b.engine.stop();
    // B mở lại mà server từ chối đọc members.
    final flaky = _FlakyMembers(b.remote);
    final engine = SyncEngine(
        state: b.state, remote: flaky, local: b.store, deviceId: 'B');
    addTearDown(engine.stop);
    await engine.start(familyId: fid);
    flaky.fail = false;

    await c.cloud.joinWithCode(c.user, code);
    await _settle();
    expect(b.memberOf(cPerson), isNotNull);
  });

  test('rời nhà thì biến mất; thành viên tự thêm vẫn giữ', () async {
    final bPerson = b.state.currentActorPersonId;
    await aCreatesBJoins();
    a.state.addSpaceMember(
      AppSpace.family,
      const SpaceMember(
        id: 'mem_ong',
        personId: 'p_ong',
        name: 'Ông',
        relation: 'Ông',
        role: 'Thành viên',
      ),
    );
    expect(a.memberOf(bPerson), isNotNull);

    await b.cloud.leaveFamily();
    await _settle();

    expect(a.memberOf(bPerson), isNull);
    expect(a.memberOf('p_ong'), isNotNull);
    expect(a.memberOf(a.state.currentActorPersonId), isNotNull);
  });

  test('level admin/member/senior thành admin/member/viewer', () async {
    final bPerson = b.state.currentActorPersonId;
    final fid = await aCreatesBJoins();
    Future<void> setLevel(String level) async {
      await a.remote.apply([
        UpsertOp('families/$fid/members', 'uid_B', {'level': level},
            merge: true),
      ], deviceId: 'server');
      await _settle();
    }

    await setLevel('senior');
    expect(a.memberOf(bPerson)!.accessLevel, SpaceAccessLevel.viewer);
    await setLevel('admin');
    expect(a.memberOf(bPerson)!.accessLevel, SpaceAccessLevel.admin);
    await setLevel('member');
    expect(a.memberOf(bPerson)!.accessLevel, SpaceAccessLevel.member);
  });

  test('applyCloudMembers không đổi gì thì không báo thay đổi', () {
    var notified = 0;
    a.state.addListener(() => notified++);
    a.state.applyCloudMembers([
      CloudMemberInfo(
        uid: 'uid_A',
        personId: a.state.currentActorPersonId,
        name: 'Người A',
        level: 'admin',
      ),
    ]);
    expect(notified, 0);
  });

  test('sự kiện members đến lúc đang tải danh sách không bị rơi', () async {
    final bPerson = b.state.currentActorPersonId;
    final cPerson = c.state.currentActorPersonId;
    final fid = await aCreatesBJoins();
    await a.engine.flush();
    final code = await a.cloud.createInviteCode();
    await a.engine.stop();

    final raced = _FlakyMembers(a.remote)..fail = false;
    final gate = Completer<void>();
    raced.membersFetchGate = gate;
    final engine = SyncEngine(
      state: a.state,
      remote: raced,
      local: a.store,
      deviceId: 'A',
    );
    addTearDown(engine.stop);

    final starting = engine.start(familyId: fid);
    await _settle();

    // Trong lúc fetchAll('.../members') đang chờ gate, C vào nhà -> watch báo vào _onMembers.
    await c.cloud.joinWithCode(c.user, code);
    await _settle();

    raced.membersFetchGate = null;
    gate.complete();
    await starting;
    await _settle();

    expect(a.memberOf(bPerson), isNotNull);
    expect(a.memberOf(cPerson), isNotNull);
  });

  test('watch members lỗi rồi nối lại sau khi thành viên rời nhà thì biến mất',
      () async {
    final bPerson = b.state.currentActorPersonId;
    final fid = await aCreatesBJoins();
    await a.engine.stop();

    final flaky = _FlakyMembers(a.remote)..fail = false;
    final engine = SyncEngine(
      state: a.state,
      remote: flaky,
      local: a.store,
      deviceId: 'A',
      watchRetryBase: const Duration(milliseconds: 20),
    );
    addTearDown(engine.stop);
    await engine.start(familyId: fid);
    await _settle();
    expect(a.memberOf(bPerson), isNotNull);

    // Watch members bị ngắt, trong lúc đó B rời nhà.
    flaky.live['families/$fid/members']!.addError(StateError('mất kết nối'));
    await _settle();
    await b.cloud.leaveFamily();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await _settle();

    expect(a.memberOf(bPerson), isNull);
  });

  test('không cho xoá thủ công thành viên đồng bộ cm_* trên máy', () async {
    final bPerson = b.state.currentActorPersonId;
    await aCreatesBJoins();
    final m = a.memberOf(bPerson)!;
    expect(m.id, startsWith('cm_'));

    expect(a.state.canRemoveSpaceMember(AppSpace.family, m.id), isFalse);
    expect(a.state.removeSpaceMember(AppSpace.family, m.id), isFalse);
    expect(a.memberOf(bPerson), isNotNull);
  });

  test(
      'N-06: applyCloudMembers cập nhật cloudLevel/cloudPersonId của mình và quyền cho member không mang prefix cm_',
      () async {
    final bPerson = b.state.currentActorPersonId;
    final fid = await aCreatesBJoins();
    expect(b.state.authAccount.cloudLevel, 'member');
    expect(b.state.canManageSpace(AppSpace.family), isFalse);

    const legacyMember = SpaceMember(
      id: 'mem_legacy_local',
      personId: 'p_legacy',
      name: 'Thành viên Cũ',
      relation: 'Em',
      role: 'Thành viên',
      accessLevel: SpaceAccessLevel.member,
    );
    final famCfg = b.state.spaceSettings(AppSpace.family);
    b.state.updateSpaceSettings(
      famCfg.copyWith(members: [...famCfg.members, legacyMember]),
    );

    await a.remote.apply([
      UpsertOp('families/$fid/members', 'uid_B', const {'level': 'admin'},
          merge: true),
    ], deviceId: 'server');
    await _settle();

    expect(a.memberOf(bPerson)?.accessLevel, SpaceAccessLevel.admin);
    expect(b.state.authAccount.cloudLevel, 'admin');
    expect(b.state.canManageSpace(AppSpace.family), isTrue);

    b.state.applyCloudMembers([
      CloudMemberInfo(
        uid: 'uid_B',
        personId: 'p_rebound_b',
        name: 'Người B',
        level: 'admin',
      ),
      const CloudMemberInfo(
        uid: 'uid_legacy',
        personId: 'p_legacy',
        name: 'Thành viên Cũ',
        level: 'admin',
      ),
    ]);

    expect(b.state.authAccount.cloudPersonId, 'p_rebound_b');
    final legacy = b.family.firstWhere((m) => m.id == 'mem_legacy_local');
    expect(legacy.accessLevel, SpaceAccessLevel.admin);
  });

  test(
      'M-06: CloudFamilyService.setMemberLevel nâng quyền trên server và transferSpaceAdmin khi gắn server không tự hạ mình cục bộ',
      () async {
    final fid = await aCreatesBJoins();
    await expectLater(
      b.cloud.setMemberLevel('uid_A', 'admin'),
      throwsStateError,
    );
    await expectLater(
      a.cloud.setMemberLevel('uid_A', 'member'),
      throwsArgumentError,
    );

    await a.cloud.setMemberLevel('uid_B', 'admin');
    await _settle();

    final serverB = await a.remote.getDoc('families/$fid/members', 'uid_B');
    expect(serverB?['level'], 'admin');
    expect(b.state.authAccount.cloudLevel, 'admin');

    // Trong chế độ cloud: transferSpaceAdmin giữ nguyên quyền admin cục bộ của người chuyển.
    final fromAdmin =
        a.family.firstWhere((m) => m.accessLevel == SpaceAccessLevel.admin);
    final toMember = a.family.firstWhere((m) => m.id != fromAdmin.id);
    final ok = a.state.transferSpaceAdmin(
      space: AppSpace.family,
      fromMemberId: fromAdmin.id,
      toMemberId: toMember.id,
    );
    expect(ok, isTrue);
    expect(
      a.family.firstWhere((m) => m.id == fromAdmin.id).accessLevel,
      SpaceAccessLevel.admin,
    );
    expect(
      a.family.firstWhere((m) => m.id == toMember.id).accessLevel,
      SpaceAccessLevel.admin,
    );
  });
}
