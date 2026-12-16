import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/invite_redeem_client.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/security/vault_file_store_io.dart';
import 'package:family_hub/core/security/vault_key_storage.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_routes.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:flutter_test/flutter_test.dart';

/// Giờ giả dùng chung cho mọi máy trong một test.
class _Clock {
  DateTime now = DateTime.utc(2026, 12, 4, 9);
  DateTime call() => now;
}

/// Random trả lần lượt các số cho trước (hết thì lặp lại số cuối).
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

/// Một máy: dữ liệu thật trống, kho trên máy riêng, nối chung một server.
class _Device {
  _Device(this.id, this.backend, this.clock, {String? uid})
      : user = AuthUser(uid: uid ?? 'uid_$id', displayName: 'Người $id');

  final String id;
  final MemoryBackend backend;
  final _Clock clock;
  final AuthUser user;
  final store = MemoryKeyValueStore();
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine engine;
  late CloudFamilyService cloud;

  void _wire({Random? random, InviteRedeemClient? inviteClient}) {
    remote = MemoryRemoteStore.client(backend, id);
    engine =
        SyncEngine(state: state, remote: remote, local: store, deviceId: id);
    cloud = CloudFamilyService(
      remote: remote,
      state: state,
      sync: engine,
      inviteClient: inviteClient ??
          MemoryInviteRedeemClient(
            remote: remote,
            now: clock.call,
            deviceId: id,
          ),
      now: clock.call,
      random: random,
    );
  }

  /// Máy mới: tạo gia đình trống.
  void createFresh({
    Random? random,
    bool withSpouse = false,
    VaultCryptoService? cryptoService,
  }) {
    state = FamilyHubState(storage: store, cryptoService: cryptoService);
    state.completeOnboardingCreateNew(
      fullName: 'Người $id',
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

  /// Máy đang ở chế độ dùng thử (lưu ở kho `family_hub_demo`).
  Future<void> createDemo() async {
    state = FamilyHubState(storage: store);
    await state.enterExploreMode();
    _wire();
  }

  Future<void> reopen() async {
    state = FamilyHubState(storage: store);
    await state.loadFromStorage();
    _wire();
  }
}

/// Server bật được lỗi: watch ném lỗi ngay (bộ đồng bộ không khởi động được).
class _BreakableRemote implements RemoteStore {
  _BreakableRemote(this._inner);
  final MemoryRemoteStore _inner;
  bool failWatch = false;
  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    await _inner.apply(ops, deviceId: deviceId);
    // Ghi nhà xong thì hỏng.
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

/// Giả lập luật Firestore mới trên `invites`: chặn mọi getDoc và chặn ghi đè mã đã tồn tại.
class _InviteRulesRemote implements RemoteStore {
  _InviteRulesRemote(this._inner);
  final RemoteStore _inner;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    for (final op in ops) {
      if (op is UpsertOp && op.path == 'invites') {
        final existing = await _inner.getDoc('invites', op.id);
        if (existing != null) {
          throw const RemotePermissionException(
              'invites: allow update: if false');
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
    if (path == 'invites') {
      return Future.error(
        const RemotePermissionException('invites: allow get: if false'),
      );
    }
    return _inner.getDoc(path, id);
  }
}

class _SpyInviteClient implements InviteRedeemClient {
  @override
  Future<FamilyInvitePreview> previewFamilyInvite({
    required AuthUser user,
    required String code,
  }) async =>
      const FamilyInvitePreview(status: InvitePreviewStatus.notFound);

  String? lastFamilyCode;
  String? lastDisplayName;
  String? lastFallbackPersonId;

  @override
  Future<FamilyInviteRedeemResponse> redeemFamilyInvite({
    required AuthUser user,
    required String code,
    required String fallbackPersonId,
    required String displayName,
  }) async {
    lastFamilyCode = code;
    lastDisplayName = displayName;
    lastFallbackPersonId = fallbackPersonId;
    return const FamilyInviteRedeemResponse(
      result: JoinResult.joined,
      familyId: 'f_spy_1',
      familyName: 'Nhà Spy',
      memberCount: 3,
      personId: 'p_spy',
      level: 'member',
      memberName: 'Tên Từ Server',
    );
  }

  @override
  Future<ClanInviteRedeemResponse> redeemClanInvite({
    required AuthUser user,
    required String code,
    required String fallbackPersonId,
    required String displayName,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<SeniorInviteRedeemResponse> redeemSeniorInvite({
    required String code,
  }) {
    throw UnimplementedError();
  }
}

class _FakeFunctionsException extends FirebaseFunctionsException {
  _FakeFunctionsException({required super.message, required super.code});
}

/// Cho các sự kiện từ server tới hết các máy.
Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

HouseholdTask _task(String id, String title,
        {AppSpace space = AppSpace.family}) =>
    HouseholdTask(
      id: id,
      title: title,
      assignee: '',
      dueDate: '',
      spaceOwner: space,
    );

ExpenseRecord _expense(String id, String title, {required bool family}) =>
    ExpenseRecord(
      id: id,
      title: title,
      amount: 100000,
      category: 'Sinh hoạt',
      isShared: family,
      date: 'Hôm nay',
      spaceOwner: family ? AppSpace.family : AppSpace.personal,
    );

final _codePattern = RegExp(r'^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$');

/// Các khoá phải giữ nguyên từng byte khi xoá dữ liệu Gia đình: route chỉ ở
/// máy (trừ spaceInstances, vốn chứa bản sao cài đặt Gia đình).
final _keptKeys = [
  for (final r in syncRoutes.values)
    if (r.defaultScope == SyncScope.localOnly && r.jsonKey != 'spaceInstances')
      r.jsonKey,
];

void main() {
  late MemoryBackend backend;
  late _Clock clock;
  late _Device a;
  late _Device b;

  setUp(() {
    clock = _Clock();
    backend = MemoryBackend(clock: clock.call);
    a = _Device('A', backend, clock)..createFresh();
    b = _Device('B', backend, clock)..createFresh();
  });

  tearDown(() async {
    await a.engine.stop();
    await b.engine.stop();
  });

  group('Tạo nhà', () {
    test(
        'A tạo nhà: có nhà, có members/{uidA} quyền admin, dữ liệu Gia đình lên server',
        () async {
      a.state.addShoppingText('Cà chua 1kg');
      final me = a.state.currentActorPersonId;
      final fid = await a.cloud.createFamily(a.user);
      await _settle();

      expect(fid, matches(RegExp(r'^f_[a-z0-9]{20}$')));
      final fam = await a.remote.getDoc('families', fid);
      expect(fam!['name'], 'Nhà A');
      expect(fam['createdBy'], 'uid_A');
      expect(fam['createdAt'], '2026-12-04T09:00:00.000Z');

      final member = await a.remote.getDoc('families/$fid/members', 'uid_A');
      expect(member!['level'], 'admin');
      expect(member['personId'], me);
      expect(member['name'], 'Người A');
      expect(member['joinedAt'], '2026-12-04T09:00:00.000Z');

      expect(a.state.isCloudBound, isTrue);
      expect(a.state.cloudFamilyId, fid);
      expect(a.state.authAccount.cloudUid, 'uid_A');
      expect(a.state.authAccount.cloudLevel, 'admin');
      expect(a.state.currentActorPersonId, me);

      final shopping = await a.remote.fetchAll('families/$fid/shoppingList');
      expect(jsonEncode(shopping), contains('Cà chua'));
      expect(a.engine.status.value, SyncStatus.synced);
    });

    test(
        'Không có tên hồ sơ hay tên hiển thị thì dùng email; có tên hồ sơ thì ưu tiên tên hồ sơ',
        () async {
      const u = AuthUser(uid: 'uid_mail', email: 'a@nha.vn');
      final fid = await a.cloud.createFamily(u);
      final member = await a.remote.getDoc('families/$fid/members', 'uid_mail');
      expect(member!['name'], 'Người A');

      final emptyDev = _Device('EMPTY', backend, clock)
        ..state = FamilyHubState();
      emptyDev._wire();
      final fid2 = await emptyDev.cloud.createFamily(u);
      final member2 =
          await emptyDev.remote.getDoc('families/$fid2/members', 'uid_mail');
      expect(member2!['name'], 'a@nha.vn');
      await emptyDev.engine.stop();
    });

    test('Tạo nhà lần hai khi đã có nhà: StateError', () async {
      await a.cloud.createFamily(a.user);
      await expectLater(a.cloud.createFamily(a.user), throwsStateError);
    });
  });

  group('Dữ liệu mẫu', () {
    test('createFamily ở chế độ dùng thử ném StateError, không ghi gì',
        () async {
      final demo = _Device('D', backend, clock);
      await demo.createDemo();
      expect(demo.state.expenses.map((e) => e.id), contains('exp_1'));
      await expectLater(demo.cloud.createFamily(demo.user), throwsStateError);
      expect(backend.opsApplied, 0);
      expect(demo.state.isCloudBound, isFalse);
      expect(
          await demo.store.readJson(FamilyHubState.demoStorageKey), isNotNull);
      expect(await demo.store.readJson(FamilyHubState.storageKey), isNull);
      await demo.engine.stop();
    });

    test('createFamily sau enterExploreMode ném StateError', () async {
      await a.state.enterExploreMode();
      await expectLater(a.cloud.createFamily(a.user), throwsStateError);
      expect(backend.opsApplied, 0);
    });

    test(
        'khoản chi thật mang id "exp_1" không bị chặn khi không ở chế độ dùng thử',
        () async {
      a.state.addExpense(_expense('exp_1', 'Chi tiêu thật', family: true));
      final fid = await a.cloud.createFamily(a.user);
      expect(a.state.isCloudBound, isTrue);
      expect(a.state.cloudFamilyId, fid);
    });
  });

  group('Mã mời và vào nhà', () {
    test('A tạo mã, B vào được (joined) và thấy dữ liệu Gia đình của A',
        () async {
      a.state.addShoppingText('Cà chua 1kg');
      a.state.addTask(_task('t_a', 'Rửa bát'));
      final fid = await a.cloud.createFamily(a.user);
      final code = await a.cloud.createInviteCode();
      expect(code, matches(_codePattern));

      final invite = await a.remote.getDoc('invites', code);
      expect(invite!['familyId'], fid);
      expect(invite['createdBy'], 'uid_A');
      expect(invite['maxUses'], 10);
      expect(invite['uses'], 0);
      expect(invite['expiresAt'], '2026-12-11T09:00:00.000Z');
      // Luật Firestore so hạn bằng số mili giây (không đọc được chuỗi ISO).
      expect(invite['expiresAtMs'],
          DateTime.utc(2026, 12, 11, 9).millisecondsSinceEpoch);

      // Dữ liệu Gia đình riêng của B lúc tạo sổ không được lẫn vào nhà A.
      b.state.addTask(_task('t_b', 'Việc riêng nhà B'));
      final bPerson = b.state.currentActorPersonId;
      final r = await b.cloud.joinWithCode(b.user, ' ${code.toLowerCase()} ');
      await _settle();

      expect(r, JoinResult.joined);
      expect(b.state.shoppingList.map((s) => s.name).join(' '),
          contains('Cà chua'));
      expect(b.state.tasks.map((t) => t.id), ['t_a']);
      expect(jsonEncode(await a.remote.fetchAll('families/$fid/tasks')),
          isNot(contains('t_b')));

      expect((await a.remote.getDoc('invites', code))!['uses'], 1);
      final member = await a.remote.getDoc('families/$fid/members', 'uid_B');
      expect(member!['level'], 'member');
      expect(member['personId'], bPerson);
      expect(member['name'], 'Người B');
      // Luật Firestore kiểm mã mời qua trường này.
      expect(member['inviteCode'], code);

      expect(b.state.cloudFamilyId, fid);
      expect(b.state.authAccount.cloudLevel, 'member');
      expect(b.state.currentActorPersonId, bPerson);

      // Sau khi vào, hai máy đồng bộ với nhau.
      b.state.addShoppingText('Hành lá');
      await b.engine.flush();
      await _settle();
      expect(a.state.shoppingList.map((s) => s.name).join(' '),
          contains('Hành lá'));
    });

    test('Mã sai: notFound', () async {
      await a.cloud.createFamily(a.user);
      expect(await b.cloud.joinWithCode(b.user, 'ZZZZZZ'), JoinResult.notFound);
      expect(b.state.isCloudBound, isFalse);
    });

    test('Mã quá hạn (giờ giả): expired', () async {
      await a.cloud.createFamily(a.user);
      final code = await a.cloud.createInviteCode(ttl: const Duration(days: 1));
      clock.now = clock.now.add(const Duration(days: 2));
      expect(await b.cloud.joinWithCode(b.user, code), JoinResult.expired);
      expect(b.state.isCloudBound, isFalse);
    });

    test(
        'Mã ghép máy ông bà: luôn một lượt, hạn tối đa 24 giờ, mã còn hạn hơn '
        '24 giờ coi là hết hạn (B-002)', () async {
      final fid = await a.cloud.createFamily(a.user);
      final code = await a.cloud.createInviteCode(
        ttl: const Duration(days: 7),
        maxUses: 5,
        presetLevel: 'senior',
        targetName: 'Bà Nội',
      );
      final invite = await a.remote.getDoc('invites', code);
      expect(invite!['maxUses'], 1);
      expect(invite['expiresAtMs'],
          clock.now.add(seniorInviteMaxTtl).millisecondsSinceEpoch);

      final redeem = MemoryInviteRedeemClient(
        remote: b.remote,
        now: clock.call,
        deviceId: 'B',
      );
      final first = await redeem.redeemSeniorInvite(code: code);
      expect(first.status, SeniorInviteStatus.joined);
      final second = await redeem.redeemSeniorInvite(code: code);
      expect(second.status, SeniorInviteStatus.used);

      // Mã cũ ghi hạn 7 ngày (tạo trước khi siết) không dùng được nữa.
      final longExpiry = clock.now.add(const Duration(days: 7)).toUtc();
      await a.remote.apply([
        UpsertOp('invites', 'SENOLD', {
          'familyId': fid,
          'createdBy': 'uid_A',
          'expiresAt': longExpiry.toIso8601String(),
          'expiresAtMs': longExpiry.millisecondsSinceEpoch,
          'maxUses': 1,
          'uses': 0,
          'presetLevel': 'senior',
        }),
      ], deviceId: 'A');
      final old = await redeem.redeemSeniorInvite(code: 'SENOLD');
      expect(old.status, SeniorInviteStatus.expired);
      expect((await a.remote.getDoc('invites', 'SENOLD'))!['uses'], 0);
    });

    test('Mã maxUses 1 dùng lần hai: used', () async {
      await a.cloud.createFamily(a.user);
      final code = await a.cloud.createInviteCode(maxUses: 1);
      expect(await b.cloud.joinWithCode(b.user, code), JoinResult.joined);
      final c = _Device('C', backend, clock)..createFresh();
      expect(await c.cloud.joinWithCode(c.user, code), JoinResult.used);
      expect(c.state.isCloudBound, isFalse);
      await c.engine.stop();
    });

    test('Vào lại khi đã là thành viên: alreadyMember (trước cả used)',
        () async {
      final fid = await a.cloud.createFamily(a.user);
      final code = await a.cloud.createInviteCode(maxUses: 1);
      expect(await b.cloud.joinWithCode(b.user, code), JoinResult.joined);
      final ops = backend.opsApplied;
      expect(
          await b.cloud.joinWithCode(b.user, code), JoinResult.alreadyMember);
      expect(backend.opsApplied, ops);
      expect((await a.remote.getDoc('invites', code))!['uses'], 1);
      expect(b.state.cloudFamilyId, fid);
      // Chủ nhà dùng mã của chính nhà mình cũng là alreadyMember.
      final code2 = await a.cloud.createInviteCode();
      expect(
          await a.cloud.joinWithCode(a.user, code2), JoinResult.alreadyMember);
    });

    test('Mất mạng khi vào nhà: ném RemoteOfflineException, máy giữ nguyên',
        () async {
      await a.cloud.createFamily(a.user);
      final code = await a.cloud.createInviteCode();
      b.state.addTask(_task('t_b', 'Việc nhà B'));
      final before = jsonEncode(b.state.toJson());
      b.remote.offline = true;
      await expectLater(b.cloud.joinWithCode(b.user, code),
          throwsA(isA<RemoteOfflineException>()));
      expect(jsonEncode(b.state.toJson()), before);
      expect(b.state.isCloudBound, isFalse);
    });

    test('Chỉ admin của nhà tạo được mã', () async {
      await expectLater(a.cloud.createInviteCode(), throwsStateError);
      await a.cloud.createFamily(a.user);
      final code = await a.cloud.createInviteCode();
      await b.cloud.joinWithCode(b.user, code);
      await expectLater(b.cloud.createInviteCode(), throwsStateError);
    });

    test(
        'Mã trùng với mã đã có thì tạo mã khác mà không gọi getDoc trên invites',
        () async {
      final fid = await a.cloud.createFamily(a.user);
      final guardedRemote = _InviteRulesRemote(a.remote);
      final first = CloudFamilyService(
        remote: guardedRemote,
        state: a.state,
        sync: a.engine,
        now: clock.call,
        random: _ScriptedRandom([0]),
      );
      expect(await first.createInviteCode(), 'AAAAAA');
      final second = CloudFamilyService(
        remote: guardedRemote,
        state: a.state,
        sync: a.engine,
        now: clock.call,
        random: _ScriptedRandom([0, 0, 0, 0, 0, 0, 1]),
      );
      expect(await second.createInviteCode(), 'BBBBBB');
      expect((await a.remote.getDoc('invites', 'AAAAAA'))!['familyId'], fid);
    });

    test(
        'joinWithCodeDetails gọi qua InviteRedeemClient và CloudFunctionsInviteClient ánh xạ lỗi callable tiếng Việt',
        () async {
      final spy = _SpyInviteClient();
      final clientDev = _Device('SPY', backend, clock)..createFresh();
      final spyCloud = CloudFamilyService(
        remote: clientDev.remote,
        state: clientDev.state,
        sync: clientDev.engine,
        inviteClient: spy,
        now: clock.call,
      );
      final outcome = await spyCloud.joinWithCodeDetails(
        clientDev.user,
        ' abcd23 ',
        displayName: 'Lan',
      );
      expect(spy.lastFamilyCode, 'ABCD23');
      expect(spy.lastDisplayName, 'Lan');
      expect(outcome.result, JoinResult.joined);
      expect(outcome.familyName, 'Nhà Spy');
      expect(outcome.memberCount, 3);
      expect(clientDev.state.cloudFamilyId, 'f_spy_1');
      await clientDev.engine.stop();

      Future<void> expectMappedError(Object thrown, String expectedCode) async {
        final fnClient = CloudFunctionsInviteClient(
          caller: (_, __) => Future.error(thrown),
        );
        await expectLater(
          fnClient.redeemFamilyInvite(
            user: a.user,
            code: 'ABCDEF',
            fallbackPersonId: 'p_1',
            displayName: 'A',
          ),
          throwsA(
            isA<InviteCallFailureException>()
                .having((e) => e.code, 'code', expectedCode)
                .having((e) => e.messageVi, 'messageVi', isNotEmpty),
          ),
        );
      }

      await expectMappedError(
        _FakeFunctionsException(message: 'not found', code: 'unimplemented'),
        'unimplemented',
      );
      await expectMappedError(
        _FakeFunctionsException(message: 'not found', code: 'not-found'),
        'not-found',
      );
      await expectMappedError(
        _FakeFunctionsException(message: 'offline', code: 'unavailable'),
        'unavailable',
      );
      await expectMappedError(
        _FakeFunctionsException(message: 'timeout', code: 'deadline-exceeded'),
        'deadline-exceeded',
      );
      await expectMappedError(
        TimeoutException('timeout'),
        'deadline-exceeded',
      );
      await expectMappedError(
        _FakeFunctionsException(message: 'boom', code: 'internal'),
        'internal',
      );
      await expectMappedError(
        _FakeFunctionsException(
          message: 'Tài khoản đang ở một gia đình khác. Hãy rời nhà đó trước.',
          code: 'failed-precondition',
        ),
        'failed-precondition',
      );

      // Nhập sai mã ghép máy ông bà quá nhiều lần (B-002).
      final limited = CloudFunctionsInviteClient(
        caller: (_, __) => Future.error(
          _FakeFunctionsException(message: 'x', code: 'resource-exhausted'),
        ),
      );
      await expectLater(
        limited.redeemSeniorInvite(code: 'ABCDEF'),
        throwsA(
          isA<InviteCallFailureException>()
              .having((e) => e.code, 'code', 'resource-exhausted')
              .having((e) => e.messageVi, 'messageVi', isNotEmpty),
        ),
      );
    });
  });

  group('Đăng xuất và rời nhà', () {
    test(
        'signOutAndClear xoá sạch dữ liệu tài khoản trên máy (nhà, hồ sơ, cây + history, '
        'Cá nhân, Dòng họ, Két + file trên đĩa, PIN két, nhắc giờ, cả 2 khoá storage), '
        'không phát localChanges và không xoá trên server', () async {
      final tempDir = Directory.systemTemp.createTempSync('fh_signout_vault_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final crypto = VaultCryptoService(
        keyStorage: MemoryVaultKeyStorage(),
        fileStore: IoVaultFileStore(directoryPath: tempDir.path),
      );
      await a.engine.stop();
      a.state.dispose();
      a.createFresh(cryptoService: crypto);
      final enc = crypto.encryptBytes(Uint8List.fromList([10, 20, 30, 40]));
      final encFile = File('${tempDir.path}/doc_main.enc')
        ..writeAsBytesSync(enc.cipherBytes);
      final pageFile = File('${tempDir.path}/doc_page2.enc')
        ..writeAsBytesSync(enc.cipherBytes);

      final fid = await a.cloud.createFamily(a.user);
      a.state.addShoppingText('Cà chua 1kg');
      a.state.addTask(_task('t_fam', 'Rửa bát'));
      a.state.addTask(_task('t_pers', 'Đọc sách', space: AppSpace.personal));
      a.state.createClan(name: 'Họ Nguyễn');
      a.state.addTask(_task('t_clan', 'Giỗ họ', space: AppSpace.clan));
      a.state.addExpense(_expense('e_fam', 'Đi chợ', family: true));
      a.state.addExpense(_expense('e_me', 'Cà phê', family: false));
      a.state.addSharedNote('Mật khẩu riêng', 'chỉ mình tôi',
          spaceOwner: 'PERSONAL');
      a.state.updateUserProfile(
        a.state.userProfile.copyWith(
          fullName: 'Nguyễn Văn A',
          province: 'Hà Nội',
          phone: '0901112223',
        ),
      );
      final selfTreeId = a.state.genealogy.members.first.id;
      a.state.genealogy.addMember(
        ClanMember(
          id: 'gm_child_a',
          name: 'Nguyễn Con A',
          relation: 'Con trai',
          branch: 'Chi chính',
          generation: 3,
          isAlive: true,
          parentId: selfTreeId,
        ),
      );
      a.state.genealogy.updateMember(
        a.state.genealogy.members.first.copyWith(biography: 'Tiểu sử'),
      );
      expect(a.state.genealogy.history, isNotEmpty);

      a.state.addVaultDocument(VaultDocument(
        id: 'v1',
        title: 'CCCD',
        type: 'CCCD',
        encryptedSize: '1 KB',
        updatedAt: '05/12/2026',
        spaceOwner: 'PERSONAL',
        encryptedFilePath: encFile.path,
        pagePaths: [pageFile.path],
        ivBase64: enc.ivBase64,
      ));
      a.state.updateAppPin('5678');
      a.state.markSecurityUnlocked();
      await a.state.addMedicineDose(
        title: 'Thuốc sáng',
        timeLabel: '08:00',
        dosage: '1 viên',
        memberName: 'Nguyễn Văn A',
        spaceOwner: AppSpace.personal,
      );

      await a.engine.flush();
      await _settle();
      await a.state.flushPersistence();
      await a.store.writeJson(FamilyHubState.demoStorageKey, {'demo': true});
      expect(await a.store.readJson('sync_shadow_$fid'), isNotNull);
      expect(await a.store.readJson(FamilyHubState.storageKey), isNotNull);
      expect(await a.store.readJson(FamilyHubState.demoStorageKey), isNotNull);

      final serverTasks = await a.remote.fetchAll('families/$fid/tasks');
      final ops = backend.opsApplied;
      var emitted = 0;
      final sub = a.state.localChanges.listen((_) => emitted++);

      await a.cloud.signOutAndClear();
      await _settle();
      await sub.cancel();

      expect(emitted, 0);
      expect(a.state.needsOnboarding, isTrue);
      expect(a.state.isCloudBound, isFalse);
      expect(a.state.isExploreMode, isFalse);
      expect(a.state.cloudFamilyId, isNull);
      expect(a.state.authAccount.cloudUid, isNull);
      expect(a.state.authAccount.claimedPersonId, isNull);
      expect(a.state.authAccount.email, isEmpty);
      expect(a.state.authAccount.displayName, isEmpty);
      expect(a.state.userProfile.fullName, isEmpty);
      expect(a.state.userProfile.phone, isEmpty);
      expect(a.state.userProfile.province, isEmpty);
      expect(a.state.userProfile.linkedGenealogyMemberId, isEmpty);
      expect(a.state.genealogy.members, isEmpty);
      expect(a.state.genealogy.edges, isEmpty);
      expect(a.state.genealogy.egoMemberId, isEmpty);
      expect(a.state.genealogy.history, isEmpty);
      expect(a.state.allPersons, isEmpty);
      expect(a.state.shoppingList, isEmpty);
      expect(a.state.tasks, isEmpty);
      expect(a.state.expenses, isEmpty);
      expect(a.state.sharedNotes, isEmpty);
      expect(a.state.vaultDocs, isEmpty);
      expect(a.state.vaultAuditLogs, isEmpty);
      expect(a.state.medicineDoses, isEmpty);
      expect(a.state.hasClan, isFalse);
      expect(a.state.appSettings.vaultPin, isEmpty);
      expect(a.state.appSettings.vaultPinInitialized, isFalse);
      expect(a.state.needsInitialPinSetup, isTrue);
      expect(a.state.isSecuritySessionUnlocked, isFalse);
      expect(encFile.existsSync(), isFalse);
      expect(pageFile.existsSync(), isFalse);
      expect((a.state.alarmService as MockLocalAlarmService).cancelAllCalls,
          greaterThanOrEqualTo(1));
      expect(a.engine.status.value, SyncStatus.off);
      expect(await a.store.readJson('sync_shadow_$fid'), isNull);
      expect(await a.store.readJson(FamilyHubState.storageKey), isNull);
      expect(await a.store.readJson(FamilyHubState.demoStorageKey), isNull);

      // Server không bị xoá gì.
      expect(backend.opsApplied, ops);
      expect(await a.remote.fetchAll('families/$fid/tasks'), serverTasks);

      // Mở lại app từ đầu vẫn trống hoàn toàn.
      await a.reopen();
      expect(a.state.needsOnboarding, isTrue);
      expect(a.state.isCloudBound, isFalse);
      expect(a.state.shoppingList, isEmpty);
      expect(a.state.tasks, isEmpty);
      expect(a.state.expenses, isEmpty);
      expect(a.state.vaultDocs, isEmpty);
      expect(a.state.genealogy.members, isEmpty);
      expect(await a.store.readJson(FamilyHubState.storageKey), isNull);
    });

    test(
        'clearAllAccountData xoá sạch trực tiếp, huỷ timer lưu đang chờ và không ghi lại storageKey',
        () async {
      final alarms = MockLocalAlarmService();
      final store = MemoryKeyValueStore();
      final state = FamilyHubState(storage: store, alarmService: alarms);
      state.completeOnboardingCreateNew(
        fullName: 'Người Dùng',
        familyName: 'Nhà Riêng',
      );
      state.addSharedNote('Ghi chú', 'Nội dung', spaceOwner: 'PERSONAL');
      await store.writeJson(FamilyHubState.demoStorageKey, {'demo': true});
      var emitted = 0;
      final sub = state.localChanges.listen((_) => emitted++);

      await state.clearAllAccountData();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();

      expect(emitted, 0);
      expect(state.needsOnboarding, isTrue);
      expect(state.sharedNotes, isEmpty);
      expect(alarms.cancelAllCalls, 1);
      expect(await store.readJson(FamilyHubState.storageKey), isNull);
      expect(await store.readJson(FamilyHubState.demoStorageKey), isNull);
      state.dispose();
    });

    test(
        'clearFamilyData: khoá chỉ ở máy giữ nguyên từng byte, không phát localChanges',
        () async {
      a.state.addShoppingText('Cà chua 1kg');
      a.state.addExpense(_expense('e_me', 'Cà phê', family: false));
      a.state.markCareContacted('p_x');
      a.state.setMealSlots(['sang', 'toi']);
      a.state.setCategoryBudget('Ăn uống', 5000000, space: AppSpace.family);
      a.state.setCategoryBudget('Cà phê', 700000, space: AppSpace.personal);
      final before = a.state.toJson();
      var emitted = 0;
      final sub = a.state.localChanges.listen((_) => emitted++);

      a.state.clearFamilyData();
      await _settle();
      await sub.cancel();

      expect(emitted, 0);
      final after = a.state.toJson();
      for (final k in _keptKeys) {
        expect(jsonEncode(after[k]), jsonEncode(before[k]), reason: k);
      }
      expect(a.state.shoppingList, isEmpty);
      expect(after['careLastContactedIso'], isEmpty);
      expect(after['menu'], isEmpty);
      expect(after['mealSlots'], ['toi']);
      final spaces = after['spaceSettings'] as Map;
      final spacesBefore = before['spaceSettings'] as Map;
      expect(
          jsonEncode(spaces['personal']), jsonEncode(spacesBefore['personal']));
      expect(jsonEncode(spaces['clan']), jsonEncode(spacesBefore['clan']));
      // Sổ người chung giữ nguyên; ngân sách Gia đình về trống, Cá nhân giữ.
      expect(jsonEncode(after['persons']), jsonEncode(before['persons']));
      expect(a.state.categoryBudgetsFor(AppSpace.family), isEmpty);
      expect(a.state.categoryBudgetsFor(AppSpace.personal)['Cà phê'], 700000);
    });

    test(
        'leaveFamily: xoá members/{uid} và users/{uid}, dọn dữ liệu Gia đình trên máy, '
        'giữ nguyên Cá nhân, Két (cả file trên đĩa), hồ sơ và không cần onboarding lại',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('fh_leave_vault_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final encFile = File('${tempDir.path}/b_doc.enc')
        ..writeAsBytesSync([1, 2, 3, 4]);

      final fid = await a.cloud.createFamily(a.user);
      a.state.addShoppingText('Cà chua 1kg');
      await a.engine.flush();
      final code = await a.cloud.createInviteCode();
      await b.cloud.joinWithCode(b.user, code);
      await _settle();
      expect(b.state.shoppingList, isNotEmpty);

      b.state
          .addTask(_task('t_b_pers', 'Việc riêng B', space: AppSpace.personal));
      b.state.addExpense(_expense('e_b_me', 'Ăn sáng', family: false));
      b.state.addSharedNote('Ghi chú B', 'Riêng tư', spaceOwner: 'PERSONAL');
      b.state.addVaultDocument(VaultDocument(
        id: 'vb_1',
        title: 'Bằng lái B',
        type: 'Bằng lái',
        encryptedSize: '1 KB',
        updatedAt: '05/12/2026',
        spaceOwner: 'PERSONAL',
        encryptedFilePath: encFile.path,
      ));
      b.state.updateAppPin('4321');
      await b.state.addMedicineDose(
        title: 'Thuốc gia đình',
        timeLabel: '20:00',
        dosage: '1 viên',
        memberName: 'Người B',
        spaceOwner: AppSpace.family,
      );

      await b.cloud.leaveFamily();
      await _settle();

      expect(await a.remote.getDoc('families/$fid/members', 'uid_B'), isNull);
      expect(await a.remote.getDoc('users', 'uid_B'), isNull);
      expect(
          await a.remote.getDoc('families/$fid/members', 'uid_A'), isNotNull);
      expect(b.state.shoppingList, isEmpty);
      expect(b.state.medicineDoses, isEmpty);
      expect(b.state.isCloudBound, isFalse);
      expect(b.state.needsOnboarding, isFalse);
      expect(b.state.userProfile.fullName, 'Người B');
      expect(b.state.tasks.map((t) => t.id), ['t_b_pers']);
      expect(b.state.expenses.map((e) => e.id), ['e_b_me']);
      expect(b.state.sharedNotes.map((n) => n.title), ['Ghi chú B']);
      expect(b.state.vaultDocs.map((v) => v.id), ['vb_1']);
      expect(encFile.existsSync(), isTrue);
      expect(b.state.verifyAppPin('4321'), isTrue);
      expect(await b.store.readJson('sync_shadow_$fid'), isNull);
      // A vẫn còn dữ liệu.
      expect(a.state.shoppingList, isNotEmpty);
    });

    test(
        'Đăng xuất tài khoản A rồi đăng nhập tài khoản B trên cùng thiết bị: '
        'không còn bất kỳ dữ liệu nào của A kể cả khi mở lại app', () async {
      final fidA = await a.cloud.createFamily(a.user);
      a.state.addTask(_task('t_a_fam', 'Việc nhà A'));
      a.state
          .addTask(_task('t_a_pers', 'Việc riêng A', space: AppSpace.personal));
      a.state.addExpense(_expense('e_a_me', 'Chi riêng A', family: false));
      a.state
          .addSharedNote('Bí mật của A', 'Chỉ A biết', spaceOwner: 'PERSONAL');
      a.state.addVaultDocument(const VaultDocument(
        id: 'va_1',
        title: 'Sổ đỏ của A',
        type: 'Sổ Đỏ',
        encryptedSize: '1 KB',
        updatedAt: '05/12/2026',
        spaceOwner: 'PERSONAL',
      ));
      a.state.updateAppPin('9999');
      await a.engine.flush();
      await _settle();

      await a.cloud.signOutAndClear();
      await _settle();

      // Tài khoản B dùng cùng bộ nhớ store trên thiết bị.
      const userB = AuthUser(uid: 'uid_B_other', displayName: 'Người B');
      final deviceB = _Device('A', backend, clock, uid: 'uid_B_other')
        ..state = a.state;
      a.state.completeOnboardingCreateNew(
        fullName: 'Người B',
        familyName: 'Nhà B',
      );
      deviceB._wire();
      final fidB = await deviceB.cloud.createFamily(userB);
      await deviceB.engine.flush();
      await deviceB.state.flushPersistence();
      await _settle();

      expect(fidB, isNot(fidA));
      expect(deviceB.state.tasks, isEmpty);
      expect(deviceB.state.expenses, isEmpty);
      expect(deviceB.state.sharedNotes, isEmpty);
      expect(deviceB.state.vaultDocs, isEmpty);
      expect(deviceB.state.appSettings.vaultPin, isEmpty);
      expect(deviceB.state.userProfile.fullName, 'Người B');
      expect(deviceB.state.genealogy.members.map((m) => m.name), ['Người B']);

      final reopened = FamilyHubState(storage: a.store);
      await reopened.loadFromStorage(enableFirstRunOnboarding: true);
      expect(reopened.cloudFamilyId, fidB);
      expect(reopened.userProfile.fullName, 'Người B');
      expect(reopened.tasks, isEmpty);
      expect(reopened.expenses, isEmpty);
      expect(reopened.sharedNotes, isEmpty);
      expect(reopened.vaultDocs, isEmpty);
      expect(reopened.appSettings.vaultPin, isEmpty);
      await deviceB.engine.stop();
      reopened.dispose();
    });
  });

  group('Sửa theo review', () {
    test('users/{uid} trỏ tới nhà khi tạo và khi vào; rời nhà thì xoá',
        () async {
      final fid = await a.cloud.createFamily(a.user);
      expect((await a.remote.getDoc('users', 'uid_A'))!['familyId'], fid);
      final code = await a.cloud.createInviteCode();
      await b.cloud.joinWithCode(b.user, code);
      expect((await a.remote.getDoc('users', 'uid_B'))!['familyId'], fid);
      await b.cloud.leaveFamily();
      expect(await a.remote.getDoc('users', 'uid_B'), isNull);
    });

    test('Đăng xuất rồi resumeFamily: dữ liệu nhà về lại, gắn lại tài khoản',
        () async {
      final fid = await a.cloud.createFamily(a.user);
      a.state.addShoppingText('Cà chua 1kg');
      final me = a.state.currentActorPersonId;
      await a.cloud.signOutAndClear();
      expect(a.state.shoppingList, isEmpty);

      expect(await a.cloud.resumeFamily(a.user), isTrue);
      await _settle();
      expect(a.state.cloudFamilyId, fid);
      expect(a.state.authAccount.cloudLevel, 'admin');
      expect(a.state.currentActorPersonId, me);
      expect(a.state.shoppingList.map((s) => s.name).join(' '),
          contains('Cà chua'));
    });

    test('findFamily chỉ tra, không đổi gì; enterFamily mới vào nhà', () async {
      final fid = await a.cloud.createFamily(a.user);
      await a.engine.flush();
      final phone2 = _Device('A2', backend, clock, uid: 'uid_A')..createFresh();
      expect(phone2.cloud.hasLocalFamilyData, isFalse,
          reason: 'sổ mới trống chưa có bản ghi Gia đình');
      phone2.state.setCategoryBudget('Ăn uống', 1000, space: AppSpace.personal);
      expect(phone2.cloud.hasLocalFamilyData, isFalse,
          reason: 'ngân sách Cá nhân không tính');
      phone2.state.setCategoryBudget('Ăn uống', 1000, space: AppSpace.family);
      expect(phone2.cloud.hasLocalFamilyData, isTrue,
          reason: 'ngân sách Gia đình có thì tính');
      phone2.state.setCategoryBudget('Ăn uống', 0, space: AppSpace.family);
      expect(phone2.cloud.hasLocalFamilyData, isFalse);
      phone2.state.addTask(_task('t_mine', 'Việc trên máy'));
      expect(phone2.cloud.hasLocalFamilyData, isTrue);

      final found = await phone2.cloud.findFamily(phone2.user);
      expect(found?.familyId, fid);
      expect(phone2.state.isCloudBound, isFalse);
      expect(phone2.state.tasks.map((t) => t.id), contains('t_mine'));

      await phone2.cloud.enterFamily(phone2.user, found!);
      await _settle();
      expect(phone2.state.cloudFamilyId, fid);
      expect(phone2.state.tasks.map((t) => t.id), isNot(contains('t_mine')));
      await phone2.engine.stop();
    });

    test('findFamily: tài khoản chưa có nhà thì null', () async {
      expect(await b.cloud.findFamily(b.user), isNull);
    });

    test('Tài khoản chưa có nhà: resumeFamily trả false', () async {
      expect(await b.cloud.resumeFamily(b.user), isFalse);
      expect(b.state.isCloudBound, isFalse);
    });

    test('Máy mới cùng tài khoản: resumeFamily vào lại nhà', () async {
      final fid = await a.cloud.createFamily(a.user);
      a.state.addTask(_task('t_a', 'Rửa bát'));
      await a.engine.flush();
      final aPerson = a.state.currentActorPersonId;

      final phone2 = _Device('A2', backend, clock, uid: 'uid_A')..createFresh();
      phone2.state.addTask(_task('t_new', 'Việc máy mới'));
      expect(await phone2.cloud.resumeFamily(phone2.user), isTrue);
      await _settle();
      expect(phone2.state.cloudFamilyId, fid);
      expect(phone2.state.currentActorPersonId, aPerson);
      expect(phone2.state.tasks.map((t) => t.id), ['t_a']);
      expect(phone2.state.currentAccessLevel(AppSpace.family),
          SpaceAccessLevel.admin);
      await phone2.engine.stop();
    });

    test('joinWithCode khi đã là thành viên mà máy chưa gắn: gắn lại',
        () async {
      final fid = await a.cloud.createFamily(a.user);
      a.state.addShoppingText('Cà chua 1kg');
      await a.engine.flush();
      final code = await a.cloud.createInviteCode();
      expect(await b.cloud.joinWithCode(b.user, code), JoinResult.joined);
      final bPerson = b.state.currentActorPersonId;
      await b.cloud.signOutAndClear();
      expect(b.state.isCloudBound, isFalse);

      expect(
          await b.cloud.joinWithCode(b.user, code), JoinResult.alreadyMember);
      await _settle();
      expect(b.state.cloudFamilyId, fid);
      expect(b.state.authAccount.cloudLevel, 'member');
      expect(b.state.currentActorPersonId, bPerson);
      expect(b.state.shoppingList, isNotEmpty);
      expect((await a.remote.getDoc('invites', code))!['uses'], 1);
    });

    test('Người vào nhà là thành viên, không phải quản trị', () async {
      await a.cloud.createFamily(a.user);
      final code = await a.cloud.createInviteCode();
      final bPerson = b.state.currentActorPersonId;
      await b.cloud.joinWithCode(b.user, code);
      await _settle();
      expect(b.state.currentAccessLevel(AppSpace.family),
          isNot(SpaceAccessLevel.admin));
      expect(b.state.canManageSpace(AppSpace.family), isFalse);
      expect(b.state.currentActorPersonId, bPerson);
      expect(
          a.state.currentAccessLevel(AppSpace.family), SpaceAccessLevel.admin);
      // B không ghi cài đặt Gia đình lên server.
      final settings = await a.remote
          .fetchAll('families/${a.state.cloudFamilyId}/spaceSettings');
      expect(settings.values.map((d) => d['_by']), isNot(contains('B')));
    });

    test('Thêm rồi đăng xuất ngay: mục đó vẫn lên server', () async {
      final fid = await a.cloud.createFamily(a.user);
      a.state.addShoppingText('Nước mắm');
      await a.cloud.signOutAndClear();
      final shopping = await a.remote.fetchAll('families/$fid/shoppingList');
      expect(jsonEncode(shopping), contains('Nước mắm'));
    });

    test('Bộ đồng bộ lỗi khi bật sau khi đã ghi nhà: vẫn gắn, báo lỗi',
        () async {
      final remote = _BreakableRemote(a.remote);
      final engine = SyncEngine(
          state: a.state, remote: remote, local: a.store, deviceId: 'A');
      final cloud = CloudFamilyService(
          remote: remote, state: a.state, sync: engine, now: clock.call);
      final fid = await cloud.createFamily(a.user);
      expect(a.state.cloudFamilyId, fid);
      expect(await a.remote.getDoc('families', fid), isNotNull);
      expect(engine.status.value, SyncStatus.error);
      await engine.stop();
    });

    test('Gọi tạo nhà hai lần cùng lúc: lần hai ném StateError', () async {
      final first = a.cloud.createFamily(a.user);
      await expectLater(a.cloud.createFamily(a.user), throwsStateError);
      await expectLater(
          a.cloud.joinWithCode(a.user, 'ABCDEF'), throwsStateError);
      await first;
      final members =
          await a.remote.fetchAll('families/${a.state.cloudFamilyId}/members');
      expect(members.keys, ['uid_A']);
    });

    test('personId là người của chủ tài khoản, không phải người đang xem thử',
        () async {
      final c = _Device('C', backend, clock)..createFresh(withSpouse: true);
      final owner = c.state.authAccount.claimedPersonId!;
      final spouse = c.state
          .spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.relation == 'Vợ');
      c.state.setActingMember(spouse.id);
      expect(c.state.currentActorPersonId, isNot(owner));
      final fid = await c.cloud.createFamily(c.user);
      final member = await c.remote.getDoc('families/$fid/members', 'uid_C');
      expect(member!['personId'], owner);
      expect(c.state.currentActorPersonId, owner);
      await c.engine.stop();
    });

    test('Xoá dữ liệu Gia đình tắt nhắc uống thuốc của Gia đình', () async {
      await a.state.addMedicineDose(
        title: 'Thuốc huyết áp',
        timeLabel: '20:00',
        dosage: '1 viên',
        memberName: 'Người A',
        spaceOwner: AppSpace.family,
      );
      final id = a.state.medicineDoses.single.alarmId;
      final before = await a.state.alarmService.getActiveAlarms();
      expect(before.map((x) => x.id), contains(id));
      a.state.clearFamilyData();
      await _settle();
      final after = await a.state.alarmService.getActiveAlarms();
      expect(after.map((x) => x.id), isNot(contains(id)));
    });
  });

  group('Gắn danh tính', () {
    test(
        'bindCloudIdentity: người đang dùng là personId; setActingMember không tác dụng; mở lại vẫn gắn',
        () async {
      final members = a.state.spaceSettings(AppSpace.family).members;
      a.state.bindCloudIdentity(
        uid: 'uid_A',
        personId: 'p_cloud',
        level: SpaceAccessLevel.admin,
        familyId: 'f_x',
      );
      expect(a.state.currentActorPersonId, 'p_cloud');
      a.state.setActingMember(members.first.id);
      expect(a.state.actingMemberId, isNull);
      expect(a.state.currentActorPersonId, 'p_cloud');

      await a.state.flushPersistence();
      await a.reopen();
      expect(a.state.isCloudBound, isTrue);
      expect(a.state.cloudFamilyId, 'f_x');
      expect(a.state.currentActorPersonId, 'p_cloud');

      a.state.unbindCloudIdentity();
      expect(a.state.isCloudBound, isFalse);
      expect(a.state.authAccount.cloudPersonId, isNull);
      expect(a.state.myPersonId, 'p_cloud');
      a.state.addSpaceMember(
        AppSpace.family,
        const SpaceMember(
          id: 'fm_other',
          personId: 'p_other',
          name: 'Người Khác',
          relation: 'Vợ',
          role: 'Thành viên',
        ),
      );
      a.state.setActingMember('fm_other');
      expect(a.state.actingMemberId, 'fm_other');
      expect(a.state.currentActorPersonId, 'p_other');
    });

    test('AuthAccount: các trường cloud qua toJson/fromJson; clearCloud xoá',
        () {
      const acc =
          AuthAccount(cloudUid: 'u', cloudFamilyId: 'f', cloudLevel: 'member');
      final back = AuthAccount.fromJson(acc.toJson());
      expect(back.cloudUid, 'u');
      expect(back.cloudFamilyId, 'f');
      expect(back.cloudLevel, 'member');
      final cleared = back.copyWith(clearCloud: true);
      expect(cleared.cloudUid, isNull);
      expect(cleared.cloudFamilyId, isNull);
      expect(cleared.cloudLevel, isNull);
      expect(back.copyWith(displayName: 'X').cloudUid, 'u');
      expect(
          AuthAccount.fromJson(const AuthAccount().toJson()).cloudUid, isNull);
    });
  });

  group('Xem trước mã và mã gắn hồ sơ (L-006)', () {
    String spouseOf(_Device d) =>
        d.state.allPersons.firstWhere((p) => p.fullName == 'Vợ ${d.id}').id;

    test('previewInvite: mã đúng trả tên nhà, tên quản trị; mã lạ notFound',
        () async {
      await a.cloud.createFamily(a.user);
      final code = await a.cloud.createInviteCode();
      final p = await b.cloud.previewInvite(b.user, ' ${code.toLowerCase()} ');
      expect(p.status, InvitePreviewStatus.ok);
      expect(p.familyName, 'Nhà A');
      expect(p.adminName, 'Người A');
      expect(p.targetName, isNull);
      // Xem trước không ghi gì.
      expect((await a.remote.getDoc('invites', code))!['uses'], 0);
      expect(b.state.isCloudBound, isFalse);

      expect((await b.cloud.previewInvite(b.user, 'ZZZZZZ')).status,
          InvitePreviewStatus.notFound);
    });

    test('previewInvite: mã có "/" trả notFound mà không gọi máy chủ',
        () async {
      final spy = _PreviewSpyClient();
      b._wire(inviteClient: spy);
      final p = await b.cloud.previewInvite(b.user, 'A/B');
      expect(p.status, InvitePreviewStatus.notFound);
      expect(spy.calls, isEmpty);
      await b.cloud.previewInvite(b.user, ' k7q2md ');
      expect(spy.calls, ['K7Q2MD']);
    });

    test('previewInvite: hết hạn, hết lượt, đã ở nhà', () async {
      await a.cloud.createFamily(a.user);
      final once = await a.cloud.createInviteCode(maxUses: 1);
      final short =
          await a.cloud.createInviteCode(ttl: const Duration(days: 1));
      expect((await a.cloud.previewInvite(a.user, once)).status,
          InvitePreviewStatus.alreadyMember);
      expect(await b.cloud.joinWithCode(b.user, once), JoinResult.joined);
      final c = _Device('C', backend, clock)..createFresh();
      expect((await c.cloud.previewInvite(c.user, once)).status,
          InvitePreviewStatus.used);
      clock.now = clock.now.add(const Duration(days: 2));
      expect((await c.cloud.previewInvite(c.user, short)).status,
          InvitePreviewStatus.expired);
      await c.engine.stop();
    });

    test(
        'Mã Thành viên gắn hồ sơ: dùng 1 lần, người vào nối đúng hồ sơ, không tạo người trùng',
        () async {
      a.createFresh(withSpouse: true);
      await a.cloud.createFamily(a.user);
      final wife = spouseOf(a);
      final code = await a.cloud.createInviteCode(
        targetPersonId: wife,
        targetName: 'Vợ A',
      );
      final invite = await a.remote.getDoc('invites', code);
      expect(invite!['maxUses'], 1);
      expect(invite['targetPersonId'], wife);

      final p = await b.cloud.previewInvite(b.user, code);
      expect(p.targetName, 'Vợ A');

      expect(await b.cloud.joinWithCode(b.user, code), JoinResult.joined);
      await _settle();
      expect(b.state.currentActorPersonId, wife);
      final fid = a.state.cloudFamilyId!;
      final members = await a.remote.fetchAll('families/$fid/members');
      expect(members['uid_B']!['personId'], wife);
      expect(
        b.state.allPersons.where((x) => x.fullName == 'Vợ A').length,
        1,
      );
    });

    test('Mã không gắn hồ sơ vẫn dùng được 10 lần', () async {
      await a.cloud.createFamily(a.user);
      final code = await a.cloud.createInviteCode();
      expect((await a.remote.getDoc('invites', code))!['maxUses'], 10);
    });

    test('Hồ sơ gắn sẵn đã có tài khoản khác nối: người vào sau có hồ sơ mới',
        () async {
      a.createFresh(withSpouse: true);
      await a.cloud.createFamily(a.user);
      final wife = spouseOf(a);
      final fid = a.state.cloudFamilyId!;
      // Có người đã nối vào hồ sơ vợ từ trước (vd. vào bằng mã khác).
      await a.remote.apply([
        UpsertOp('families/$fid/members', 'uid_X', {
          'personId': wife,
          'name': 'Vợ A',
          'level': 'member',
        }),
      ], deviceId: 'test');
      final code = await a.cloud.createInviteCode(
        targetPersonId: wife,
        targetName: 'Vợ A',
      );
      final bPerson = b.state.currentActorPersonId;
      expect(await b.cloud.joinWithCode(b.user, code), JoinResult.joined);
      final members = await a.remote.fetchAll('families/$fid/members');
      expect(members['uid_B']!['personId'], bPerson);
      expect(members['uid_B']!['personId'], isNot(wife));
    });
  });
}

class _PreviewSpyClient extends MemoryInviteRedeemClient {
  _PreviewSpyClient()
      : super(remote: MemoryRemoteStore.client(MemoryBackend(), 'spy'));
  final calls = <String>[];

  @override
  Future<FamilyInvitePreview> previewFamilyInvite({
    required AuthUser user,
    required String code,
  }) async {
    calls.add(code);
    return const FamilyInvitePreview(status: InvitePreviewStatus.notFound);
  }
}
