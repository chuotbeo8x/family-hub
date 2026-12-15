import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/space_membership_client.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/media/media_upload_queue.dart';
import 'package:family_hub/core/media/memory_storage_backend.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/cloud_member_info.dart';
import 'package:family_hub/core/sync/firestore_remote_store.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/onboarding/presentation/sign_in_screen.dart';
import 'package:family_hub/features/settings/presentation/account_sync_section.dart';
import 'package:family_hub/features/settings/presentation/clan_cloud_section.dart';
import 'package:family_hub/features/settings/presentation/space_leave_dialogs.dart';
import 'package:family_hub/features/settings/presentation/space_leave_page.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Clock {
  DateTime now = DateTime.utc(2026, 12, 6, 9);
  DateTime call() => now;
}

class _PlainRemoteStore implements RemoteStore {
  _PlainRemoteStore(this._inner);
  final RemoteStore _inner;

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

class _GatedRemoteStore
    implements RemoteStore, StrictOnlineRemoteStore, ServerReadableRemoteStore {
  _GatedRemoteStore(this._inner);

  final MemoryRemoteStore _inner;
  bool pauseMembersWatch = false;
  Completer<void>? pendingMembersFetch;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) =>
      _inner.apply(ops, deviceId: deviceId);

  @override
  Future<void> applySingleCreateStrictOnline({
    required String collectionPath,
    required String docId,
    required Map<String, dynamic> data,
    required String deviceId,
  }) =>
      _inner.applySingleCreateStrictOnline(
        collectionPath: collectionPath,
        docId: docId,
        data: data,
        deviceId: deviceId,
      );

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) async {
    if (serverOnly &&
        collectionPath.endsWith('/members') &&
        pendingMembersFetch != null) {
      await pendingMembersFetch!.future;
    }
    return _inner.fetchAll(
      collectionPath,
      serverOnly: serverOnly,
      filter: filter,
    );
  }

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      _inner.getDoc(collectionPath, id);

  @override
  Future<Map<String, dynamic>?> getDocServerOnly(String path, String id) =>
      _inner.getDocServerOnly(path, id);

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) {
    final stream = _inner.watch(collectionPath, filter: filter);
    if (!collectionPath.endsWith('/members')) return stream;
    return stream.where((_) => !pauseMembersWatch);
  }
}

// ignore: subtype_of_sealed_class
class _FailingDocRef extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _FailingDocRef(this._error);
  final Object _error;

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) {
    if (options?.source != Source.server) {
      return Future.error(StateError('Phải dùng Source.server'));
    }
    return Future<DocumentSnapshot<Map<String, dynamic>>>.error(_error);
  }
}

// ignore: subtype_of_sealed_class
class _FailingCollRef extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _FailingCollRef(this._error);
  final Object _error;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _FailingDocRef(_error);
}

class _FailingGetDocFirestore extends Fake implements FirebaseFirestore {
  _FailingGetDocFirestore(this._error);
  final Object _error;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FailingCollRef(_error);
}

class _FakeFunctionsException extends FirebaseFunctionsException {
  _FakeFunctionsException({required super.message, required super.code});
}

class _Device {
  _Device(
    this.id,
    this.backend,
    this.storage,
    this.clock, {
    FakeAuthService? auth,
    String? uid,
    String? email,
    String? displayName,
  })  : auth = auth ??
            FakeAuthService(
              fakeGoogleEmail: email ?? '$id@example.com',
              fakeGoogleName: displayName ?? 'Người $id',
            ),
        uidOverride = uid;

  final String id;
  final MemoryBackend backend;
  final MemoryStorageBackend storage;
  final _Clock clock;
  final FakeAuthService auth;
  final String? uidOverride;
  final store = MemoryKeyValueStore();
  final syncStore = MemoryKeyValueStore();
  final List<MemoryRemoteStore> _cloudRemotes = [];
  final List<_GatedRemoteStore> _gatedRemotes = [];
  late FamilyHubState state;
  late CloudServices cloud;
  late MemoryRemoteStore remote;

  void setOffline(bool value) {
    remote.offline = value;
    for (final r in _cloudRemotes) {
      r.offline = value;
    }
  }

  void setPauseMembersWatch(bool value) {
    for (final g in _gatedRemotes) {
      g.pauseMembersWatch = value;
    }
  }

  void setPendingMembersFetch(Completer<void>? completer) {
    for (final g in _gatedRemotes) {
      g.pendingMembersFetch = completer;
    }
  }

  Future<void> init({
    String? fullName,
    String? familyName,
    String? clanName,
    bool gatedRemote = false,
  }) async {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: fullName ?? 'Người $id',
      familyName: familyName ?? 'Nhà $id',
    );
    if (clanName != null) {
      state.createClan(name: clanName);
    }
    cloud = await buildCloudServicesWith(
      state: state,
      appStore: store,
      syncStore: syncStore,
      auth: auth,
      storageBackend: storage,
      remoteFactory: (deviceId) {
        final r = MemoryRemoteStore.client(backend, deviceId);
        _cloudRemotes.add(r);
        if (gatedRemote) {
          final g = _GatedRemoteStore(r);
          _gatedRemotes.add(g);
          return g;
        }
        return r;
      },
    );
    remote = MemoryRemoteStore.client(backend, 'check_$id');
  }

  Future<void> dispose() async {
    await cloud.clanSync?.stop();
    await cloud.sync.stop();
    state.dispose();
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 25; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> _pumpSettle(WidgetTester t, {bool Function()? until}) async {
  for (var i = 0; i < 40 && !(until?.call() ?? false); i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 80));
  }
  await t.pumpAndSettle();
}

Future<T> _await<T>(WidgetTester t, Future<T> future) async {
  var done = false;
  late T value;
  Object? error;
  future.then((v) {
    value = v;
    done = true;
  }, onError: (Object e) {
    error = e;
    done = true;
  });
  await _pumpSettle(t, until: () => done);
  if (!done) fail('Chờ quá lâu');
  if (error != null) throw error!;
  return value;
}

Future<void> _tapText(WidgetTester t, String text) async {
  final f = find.text(text).last;
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await _pumpSettle(t);
}

Future<AuthUser> _signInUnique(
  FakeAuthService auth,
  int skipCount, {
  String? email,
  String? name,
}) async {
  for (var i = 0; i < skipCount; i++) {
    await auth.registerWithEmail(
      'skip_${skipCount}_$i@example.com',
      'secret1',
      displayName: 'Skip $i',
    );
    await auth.signOut();
  }
  final u = await auth.signInWithGoogle();
  return AuthUser(
    uid: u.uid,
    email: email ?? u.email,
    displayName: name ?? u.displayName,
    providers: u.providers,
  );
}

final _emojiRegex = RegExp(
  r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
  unicode: true,
);

void _expectNoEmojiInTree(WidgetTester t) {
  for (final w in t.widgetList<Text>(find.byType(Text))) {
    final text = w.data ?? w.textSpan?.toPlainText() ?? '';
    expect(_emojiRegex.hasMatch(text), isFalse, reason: 'Emoji trong "$text"');
  }
}

void _expectSingleLineFitted(WidgetTester t, String label) {
  final finder = find.text(label);
  expect(finder, findsWidgets, reason: 'Thiếu nhãn "$label"');
  final textWidget = t.widget<Text>(finder.last);
  expect(textWidget.maxLines, 1, reason: '"$label" maxLines');
  expect(textWidget.softWrap, isFalse, reason: '"$label" softWrap');
  expect(
    find.ancestor(of: finder.last, matching: find.byType(FittedBox)),
    findsOneWidget,
    reason: '"$label" FittedBox',
  );
}

void _expectSingleLineRendered(WidgetTester t, String label) {
  final finder = find.text(label);
  expect(finder, findsWidgets, reason: 'Thiếu nhãn "$label"');
  final element = finder.last.evaluate().single;
  final box = element.renderObject;
  expect(box, isNotNull);
  final painter = TextPainter(
    text: TextSpan(
      text: label,
      style: DefaultTextStyle.of(element).style.merge(
            (element.widget as Text).style,
          ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(element),
  )..layout(maxWidth: box is RenderBox ? box.size.width + 1 : 1000);
  expect(painter.computeLineMetrics().length, 1,
      reason: '"$label" bị xuống dòng ở chế độ Người cao tuổi');
}

HouseholdTask _task(String id, String title, AppSpace space) => HouseholdTask(
      id: id,
      title: title,
      assignee: '',
      dueDate: '',
      spaceOwner: space,
    );

VaultDocument _vaultDoc() => const VaultDocument(
      id: 'v_keep',
      title: 'CCCD cá nhân',
      type: 'CCCD',
      encryptedSize: '1 KB',
      updatedAt: '06/12/2026',
      spaceOwner: 'PERSONAL',
    );

void main() {
  group('1. SyncEngine membersListenable & cloudMembers', () {
    test('cập nhật khi pull, watch, đổi tên cục bộ ở _pushNow, và về null khi stop()',
        () async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      final b = _Device('B', backend, storage, clock);
      await a.init(fullName: 'Quản Trị A', familyName: 'Nhà Chung');
      await b.init(fullName: 'Thành Viên B', familyName: 'Nhà B');

      expect(a.cloud.sync.cloudMembers, isNull);
      expect(a.cloud.sync.membersListenable.value, isNull);

      final ua = await _signInUnique(a.auth, 0);
      final fid = await a.cloud.family.createFamily(ua);
      await _settle();

      expect(a.cloud.sync.cloudMembers?.length, 1);
      expect(a.cloud.sync.cloudMembers!.single.uid, ua.uid);
      expect(a.cloud.sync.cloudMembers!.single.level, 'admin');

      final code = await a.cloud.family.createInviteCode();
      final ub = await _signInUnique(b.auth, 1);
      await b.cloud.family.joinWithCode(ub, code);
      await _settle();

      expect(a.cloud.sync.cloudMembers?.length, 2);
      expect(
        a.cloud.sync.cloudMembers!.map((m) => m.uid),
        containsAll([ua.uid, ub.uid]),
      );

      // Cập nhật local name qua _pushNow cũng cập nhật membersListenable.
      b.state.updateUserProfile(
        b.state.userProfile.copyWith(fullName: 'Thành Viên B Mới'),
      );
      await b.cloud.sync.flush();
      await _settle();
      final selfInB = b.cloud.sync.cloudMembers!
          .firstWhere((m) => m.uid == ub.uid);
      expect(selfInB.name, 'Thành Viên B Mới');
      expect(
        (await a.remote.getDoc('families/$fid/members', ub.uid))?['name'],
        'Thành Viên B Mới',
      );

      await a.cloud.sync.stop();
      expect(a.cloud.sync.cloudMembers, isNull);
      expect(a.cloud.sync.membersListenable.value, isNull);

      await a.dispose();
      await b.dispose();
    });
  });

  group('2. CloudFunctionsMembershipClient & cloudErrorMessage', () {
    test('gọi đúng 4 callable với đúng payload và map các mã lỗi chuẩn tiếng Việt',
        () async {
      final calls = <(String, Map<String, dynamic>)>[];
      final client = CloudFunctionsMembershipClient(
        caller: (name, payload) async {
          calls.add((name, payload));
          return {'status': 'ok'};
        },
      );
      const user = AuthUser(uid: 'u_1', displayName: 'An');

      await client.leaveFamily(user: user, familyId: 'F1', successorUid: 'u_2');
      await client.leaveFamily(user: user, familyId: 'F1');
      await client.deleteFamily(
        user: user,
        familyId: 'F1',
        confirmName: 'Nhà An',
      );
      await client.leaveClan(user: user, clanId: 'C1', successorUid: 'u_3');
      await client.deleteClan(
        user: user,
        clanId: 'C1',
        confirmName: 'Họ Nguyễn',
      );

      expect(calls, hasLength(5));
      expect(calls[0].$1, 'leaveFamily');
      expect(calls[0].$2, {'familyId': 'F1', 'successorUid': 'u_2', 'lang': 'vi'});
      expect(calls[1].$1, 'leaveFamily');
      expect(calls[1].$2, {'familyId': 'F1', 'lang': 'vi'});
      expect(calls[2].$1, 'deleteFamily');
      expect(calls[2].$2, {'familyId': 'F1', 'confirmName': 'Nhà An', 'lang': 'vi'});
      expect(calls[3].$1, 'leaveClan');
      expect(calls[3].$2, {'clanId': 'C1', 'successorUid': 'u_3', 'lang': 'vi'});
      expect(calls[4].$1, 'deleteClan');
      expect(calls[4].$2, {'clanId': 'C1', 'confirmName': 'Họ Nguyễn', 'lang': 'vi'});

      // App đang dùng tiếng Anh thì gửi lang 'en' để máy chủ báo lỗi bằng
      // tiếng Anh (DEC-042).
      appLanguage.value = AppLanguage.en;
      try {
        await client.leaveFamily(user: user, familyId: 'F1');
      } finally {
        appLanguage.value = AppLanguage.vi;
      }
      expect(calls.last.$2, {'familyId': 'F1', 'lang': 'en'});

      Future<MembershipCallFailureException> captureError(Object thrown) async {
        final errClient = CloudFunctionsMembershipClient(
          caller: (_, __) => Future.error(thrown),
        );
        try {
          await errClient.leaveFamily(user: user, familyId: 'F1');
          fail('Phải ném MembershipCallFailureException');
        } on MembershipCallFailureException catch (e) {
          return e;
        }
      }

      final fpServer = await captureError(
        _FakeFunctionsException(
          code: 'failed-precondition',
          message: 'Hãy chọn người quản trị thay bạn trước khi rời.',
        ),
      );
      expect(fpServer.code, 'failed-precondition');
      expect(
        fpServer.messageVi,
        'Hãy chọn người quản trị thay bạn trước khi rời.',
      );
      expect(cloudErrorMessage(fpServer), fpServer.messageVi);

      final fpFallback = await captureError(
        _FakeFunctionsException(
          code: 'failed-precondition',
          message: 'FAILED_PRECONDITION',
        ),
      );
      expect(fpFallback.code, 'failed-precondition');
      expect(
        fpFallback.messageVi,
        'Hãy chọn người quản trị thay bạn trước khi rời.',
      );

      final iaServer = await captureError(
        _FakeFunctionsException(
          code: 'invalid-argument',
          message: 'Tên nhà xác nhận chưa khớp.',
        ),
      );
      expect(iaServer.code, 'invalid-argument');
      expect(iaServer.messageVi, 'Tên nhà xác nhận chưa khớp.');
      expect(cloudErrorMessage(iaServer), 'Tên nhà xác nhận chưa khớp.');

      for (final rawMsg in [
        '',
        'INVALID_ARGUMENT',
        'invalid argument',
        '[firebase_functions/invalid-argument] bad',
      ]) {
        final iaFallback = await captureError(
          _FakeFunctionsException(
            code: 'invalid-argument',
            message: rawMsg,
          ),
        );
        expect(iaFallback.code, 'invalid-argument');
        expect(iaFallback.messageVi, 'Thông tin chưa hợp lệ. Kiểm tra lại.');
      }

      for (final (code, thrown) in [
        (
          'unavailable',
          _FakeFunctionsException(code: 'unavailable', message: 'offline'),
        ),
        (
          'deadline-exceeded',
          TimeoutException('timeout'),
        ),
        (
          'unimplemented',
          _FakeFunctionsException(code: 'unimplemented', message: 'missing'),
        ),
        (
          'permission-denied',
          _FakeFunctionsException(
            code: 'permission-denied',
            message: 'Missing permissions',
          ),
        ),
      ]) {
        final mapped = await captureError(thrown);
        expect(mapped.code, code);
        expect(mapped.messageVi, isNotEmpty);
        expect(_emojiRegex.hasMatch(mapped.messageVi), isFalse);
        expect(cloudErrorMessage(mapped), mapped.messageVi);
      }

      // Minor #4: lỗi fetch trên trình duyệt Web ('TypeError: Failed to fetch')
      for (final rawWebErr in [
        StateError('TypeError: Failed to fetch'),
        Exception('ClientException: Failed to fetch, uri=https://example.com'),
      ]) {
        final mapped = await captureError(rawWebErr);
        expect(mapped.code, 'unavailable');
        expect(mapped.messageVi, 'Chưa có mạng. Kết nối rồi thử lại.');
        expect(cloudErrorMessage(mapped), 'Chưa có mạng. Kết nối rồi thử lại.');
      }
    });
  });

  group('3. Service & MemorySpaceMembershipClient cho cả Nhà lẫn Họ', () {
    test('Yêu cầu 1: quản trị duy nhất không rời được khi còn người khác (Nhà & Họ)',
        () async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      final b = _Device('B', backend, storage, clock);
      await a.init(fullName: 'Admin A', familyName: 'Nhà A', clanName: 'Họ A');
      await b.init(fullName: 'Thành Viên B', familyName: 'Nhà B');

      final ua = await _signInUnique(a.auth, 0);
      final ub = await _signInUnique(b.auth, 1);

      final fid = await a.cloud.family.createFamily(ua);
      final famCode = await a.cloud.family.createInviteCode();
      await b.cloud.family.joinWithCode(ub, famCode);

      final cid = await a.cloud.clan!.createClan(ua);
      final clanCode = await a.cloud.clan!.createClanInvite();
      await b.cloud.clan!.joinClanWithCode(ub, clanCode);
      await _settle();

      await expectLater(
        a.cloud.family.leaveFamily(),
        throwsA(
          isA<MembershipCallFailureException>()
              .having((e) => e.code, 'code', 'failed-precondition')
              .having(
                (e) => e.messageVi,
                'messageVi',
                'Hãy chọn người quản trị thay bạn trước khi rời.',
              ),
        ),
      );
      expect(a.state.isCloudBound, isTrue);
      expect(await a.remote.getDoc('families/$fid/members', ua.uid), isNotNull);

      await expectLater(
        a.cloud.clan!.leaveClan(),
        throwsA(
          isA<MembershipCallFailureException>()
              .having((e) => e.code, 'code', 'failed-precondition')
              .having(
                (e) => e.messageVi,
                'messageVi',
                'Hãy chọn người quản trị thay bạn trước khi rời.',
              ),
        ),
      );
      expect(a.state.isClanCloudBound, isTrue);
      expect(await a.remote.getDoc('clans/$cid/members', ua.uid), isNotNull);

      // Non-admin truyền successorUid bị chặn permission-denied.
      await expectLater(
        b.cloud.family.leaveFamily(successorUid: ua.uid),
        throwsA(
          isA<MembershipCallFailureException>()
              .having((e) => e.code, 'code', 'permission-denied'),
        ),
      );
      await expectLater(
        b.cloud.clan!.leaveClan(successorUid: ua.uid),
        throwsA(
          isA<MembershipCallFailureException>()
              .having((e) => e.code, 'code', 'permission-denied'),
        ),
      );

      // Admin còn admin khác truyền successorUid sai -> invalid-argument.
      await a.remote.apply([
        UpsertOp('families/$fid/members', ub.uid, {'level': 'admin'}, merge: true),
        UpsertOp('clans/$cid/members', ub.uid, {'level': 'admin'}, merge: true),
      ], deviceId: 'srv');
      await expectLater(
        a.cloud.family.leaveFamily(successorUid: 'u_stranger'),
        throwsA(
          isA<MembershipCallFailureException>()
              .having((e) => e.code, 'code', 'invalid-argument'),
        ),
      );
      await expectLater(
        a.cloud.clan!.leaveClan(successorUid: 'u_stranger'),
        throwsA(
          isA<MembershipCallFailureException>()
              .having((e) => e.code, 'code', 'invalid-argument'),
        ),
      );

      // Mất mạng -> ném RemoteOfflineException, máy giữ nguyên.
      a.remote.offline = true;
      await expectLater(
        MemorySpaceMembershipClient(remote: a.remote)
            .leaveFamily(user: ua, familyId: fid),
        throwsA(isA<RemoteOfflineException>()),
      );

      await a.dispose();
      await b.dispose();
    });

    test('Yêu cầu 2: trao quyền quản trị rồi rời (Nhà & Họ) giữ không gian kia, Cá nhân, Két, phiên',
        () async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      final b = _Device('B', backend, storage, clock);
      await a.init(fullName: 'Admin A', familyName: 'Nhà A', clanName: 'Họ A');
      await b.init(fullName: 'Thành Viên B', familyName: 'Nhà B');

      final ua = await _signInUnique(a.auth, 0);
      final ub = await _signInUnique(b.auth, 1);

      final fid = await a.cloud.family.createFamily(ua);
      final famCode = await a.cloud.family.createInviteCode();
      await b.cloud.family.joinWithCode(ub, famCode);

      final cid = await a.cloud.clan!.createClan(ua);
      final clanCode = await a.cloud.clan!.createClanInvite();
      await b.cloud.clan!.joinClanWithCode(ub, clanCode);
      await a.cloud.clan!.setMemberDuties(ub.uid, ['treasurer']);
      await a.cloud.clan!.setMemberBranch(ub.uid, 'Chi 2');
      await _settle();

      a.state.addTask(_task('t_pers', 'Việc cá nhân A', AppSpace.personal));
      a.state.addTask(_task('t_fam', 'Việc nhà A', AppSpace.family));
      a.state.addTask(_task('t_clan', 'Việc họ A', AppSpace.clan));
      a.state.addVaultDocument(_vaultDoc());

      // Trao quyền nhà cho B và rời nhà -> giữ họ, Cá nhân, Két, phiên đăng nhập.
      await a.cloud.family.leaveFamily(successorUid: ub.uid);
      await _settle();

      expect(a.state.isCloudBound, isFalse);
      expect(a.state.isClanCloudBound, isTrue);
      expect(a.state.cloudClanId, cid);
      expect(a.auth.currentUser?.uid, ua.uid);
      expect(a.state.tasks.map((t) => t.id), containsAll(['t_pers', 't_clan']));
      expect(a.state.tasks.map((t) => t.id), isNot(contains('t_fam')));
      expect(a.state.vaultDocs.map((v) => v.id), ['v_keep']);

      expect(await a.remote.getDoc('families/$fid/members', ua.uid), isNull);
      expect(
        (await a.remote.getDoc('families/$fid/members', ub.uid))?['level'],
        'admin',
      );
      final userAfterLeaveFam = await a.remote.getDoc('users', ua.uid);
      expect(userAfterLeaveFam?['familyId'], isNull);
      expect(userAfterLeaveFam?['clanId'], cid);

      // Trao quyền họ cho B và rời họ -> giữ Cá nhân, Két, phiên; xoá users/{uidA}.
      await a.cloud.clan!.leaveClan(successorUid: ub.uid);
      await _settle();

      expect(a.state.isClanCloudBound, isFalse);
      expect(a.auth.currentUser?.uid, ua.uid);
      expect(a.state.tasks.map((t) => t.id), ['t_pers']);
      expect(a.state.vaultDocs.map((v) => v.id), ['v_keep']);
      expect(await a.remote.getDoc('clans/$cid/members', ua.uid), isNull);
      final clanMemB = await a.remote.getDoc('clans/$cid/members', ub.uid);
      expect(clanMemB?['level'], 'admin');
      expect(clanMemB?['duties'], ['treasurer']);
      expect(clanMemB?['branchKey'], 'chi 2');
      expect(await a.remote.getDoc('users', ua.uid), isNull);

      await a.dispose();
      await b.dispose();
    });

    test('Yêu cầu 3: solo admin bị chặn leave, deleteFamily/deleteClan xoá sạch server + invites + Storage',
        () async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      await a.init(
        fullName: 'Chủ Nhà A',
        familyName: 'Nhà Ông Nội',
        clanName: 'Họ Trần Văn',
      );
      final ua = await _signInUnique(a.auth, 0);
      final fid = await a.cloud.family.createFamily(ua);
      await a.cloud.family.createInviteCode();
      final cid = await a.cloud.clan!.createClan(ua);
      await a.cloud.clan!.createClanInvite();
      await _settle();

      a.state.addTask(_task('t_pers', 'Việc cá nhân', AppSpace.personal));
      a.state.addTask(_task('t_fam', 'Việc nhà', AppSpace.family));
      a.state.addTask(_task('t_clan', 'Việc họ', AppSpace.clan));
      a.state.addVaultDocument(_vaultDoc());
      await a.cloud.sync.flush();
      await a.cloud.clanSync!.flush();
      await _settle();

      // Seed Storage cho nhà, họ, không gian khác và Két.
      await storage.putBytes(
        'families/$fid/media/avatars/a.jpg',
        Uint8List.fromList([1, 2, 3]),
        contentType: 'image/jpeg',
      );
      await storage.putBytes(
        'clans/$cid/media/genealogy/p1.jpg',
        Uint8List.fromList([4, 5, 6]),
        contentType: 'image/jpeg',
      );
      await storage.putBytes(
        'families/F_OTHER/media/keep.jpg',
        Uint8List.fromList([7, 8]),
        contentType: 'image/jpeg',
      );
      await storage.putBytes(
        'users/${ua.uid}/vaultFiles/v_keep.enc',
        Uint8List.fromList([9, 10]),
        contentType: 'application/octet-stream',
      );

      // Solo admin gọi leave -> từ chối failed-precondition.
      await expectLater(
        a.cloud.family.leaveFamily(),
        throwsA(
          isA<MembershipCallFailureException>()
              .having((e) => e.code, 'code', 'failed-precondition')
              .having(
                (e) => e.messageVi,
                'messageVi',
                'Chỉ còn mình bạn trong nhà. Hãy dùng chức năng Xoá nhà.',
              ),
        ),
      );
      await expectLater(
        a.cloud.clan!.leaveClan(),
        throwsA(
          isA<MembershipCallFailureException>()
              .having((e) => e.code, 'code', 'failed-precondition')
              .having(
                (e) => e.messageVi,
                'messageVi',
                'Chỉ còn mình bạn trong họ. Hãy dùng chức năng Xoá họ.',
              ),
        ),
      );

      // Sai tên xác nhận -> invalid-argument, chưa xoá gì.
      await expectLater(
        a.cloud.family.deleteFamily(confirmName: 'Sai tên'),
        throwsA(
          isA<MembershipCallFailureException>()
              .having((e) => e.code, 'code', 'invalid-argument'),
        ),
      );
      await expectLater(
        a.cloud.clan!.deleteClan(confirmName: 'Sai tên'),
        throwsA(
          isA<MembershipCallFailureException>()
              .having((e) => e.code, 'code', 'invalid-argument'),
        ),
      );

      // Xoá nhà đúng tên -> xoá sạch families/$fid, subcollections, invites, Storage families/$fid/; giữ họ + Cá nhân + Két.
      await a.cloud.family.deleteFamily(confirmName: '  nhà ông nội  ');
      await _settle();

      expect(a.state.isCloudBound, isFalse);
      expect(a.state.isClanCloudBound, isTrue);
      expect(a.state.tasks.map((t) => t.id), containsAll(['t_pers', 't_clan']));
      expect(a.state.tasks.map((t) => t.id), isNot(contains('t_fam')));
      expect(a.state.vaultDocs.map((v) => v.id), ['v_keep']);
      expect(await a.remote.getDoc('families', fid), isNull);
      expect(await a.remote.fetchAll('families/$fid/members'), isEmpty);
      expect(await a.remote.fetchAll('families/$fid/tasks'), isEmpty);
      expect(await a.remote.fetchAll('families/$fid/spaceSettings'), isEmpty);
      expect(
        (await a.remote.fetchAll('invites'))
            .values
            .where((d) => d['familyId'] == fid),
        isEmpty,
      );
      expect(storage.contains('families/$fid/media/avatars/a.jpg'), isFalse);
      expect(storage.contains('families/F_OTHER/media/keep.jpg'), isTrue);
      expect(storage.contains('clans/$cid/media/genealogy/p1.jpg'), isTrue);
      expect(storage.contains('users/${ua.uid}/vaultFiles/v_keep.enc'), isTrue);
      expect((await a.remote.getDoc('users', ua.uid))?['clanId'], cid);
      expect((await a.remote.getDoc('users', ua.uid))?['familyId'], isNull);

      // Xoá họ đúng tên -> xoá sạch clans/$cid, subcollections, clanInvites, Storage clans/$cid/; giữ Cá nhân + Két.
      await a.cloud.clan!.deleteClan(confirmName: 'HỌ TRẦN VĂN');
      await _settle();

      expect(a.state.isClanCloudBound, isFalse);
      expect(a.auth.currentUser?.uid, ua.uid);
      expect(a.state.tasks.map((t) => t.id), ['t_pers']);
      expect(a.state.vaultDocs.map((v) => v.id), ['v_keep']);
      expect(await a.remote.getDoc('clans', cid), isNull);
      expect(await a.remote.fetchAll('clans/$cid/members'), isEmpty);
      expect(await a.remote.fetchAll('clans/$cid/tasks'), isEmpty);
      expect(await a.remote.fetchAll('clans/$cid/spaceSettings'), isEmpty);
      expect(
        (await a.remote.fetchAll('clanInvites'))
            .values
            .where((d) => d['clanId'] == cid),
        isEmpty,
      );
      expect(storage.contains('clans/$cid/media/genealogy/p1.jpg'), isFalse);
      expect(storage.contains('users/${ua.uid}/vaultFiles/v_keep.enc'), isTrue);
      expect(await a.remote.getDoc('users', ua.uid), isNull);

      await a.dispose();
    });

    test('Yêu cầu 3b & 4: non-admin còn 1 mình vẫn rời được; admin khi còn admin khác rời bình thường',
        () async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      final b = _Device('B', backend, storage, clock);
      await a.init(fullName: 'Admin A', familyName: 'Nhà Chung', clanName: 'Họ Chung');
      await b.init(fullName: 'Thành Viên B', familyName: 'Nhà B');

      final ua = await _signInUnique(a.auth, 0);
      final ub = await _signInUnique(b.auth, 1);

      final fid = await a.cloud.family.createFamily(ua);
      final famCode = await a.cloud.family.createInviteCode();
      await b.cloud.family.joinWithCode(ub, famCode);

      final cid = await a.cloud.clan!.createClan(ua);
      final clanCode = await a.cloud.clan!.createClanInvite();
      await b.cloud.clan!.joinClanWithCode(ub, clanCode);
      await _settle();

      // Nâng B lên admin -> A rời bình thường (vì còn admin B).
      await a.remote.apply([
        UpsertOp('families/$fid/members', ub.uid, {'level': 'admin'}, merge: true),
        UpsertOp('clans/$cid/members', ub.uid, {'level': 'admin'}, merge: true),
      ], deviceId: 'srv');
      await a.cloud.family.leaveFamily();
      await a.cloud.clan!.leaveClan();
      expect(a.state.isCloudBound, isFalse);
      expect(a.state.isClanCloudBound, isFalse);

      // Hạ B xuống member/viewer dù chỉ còn 1 mình -> B vẫn rời bình thường được.
      await a.remote.apply([
        UpsertOp('families/$fid/members', ub.uid, {'level': 'member'}, merge: true),
        UpsertOp('clans/$cid/members', ub.uid, {'level': 'viewer'}, merge: true),
      ], deviceId: 'srv');
      await b.cloud.family.leaveFamily();
      await b.cloud.clan!.leaveClan();
      expect(b.state.isCloudBound, isFalse);
      expect(b.state.isClanCloudBound, isFalse);
      expect(await b.remote.getDoc('users', ub.uid), isNull);

      await a.dispose();
      await b.dispose();
    });

    test(
        'ServerReadableRemoteStore đọc trực tiếp từ server và ném RemoteOfflineException khi mất mạng',
        () async {
      final backend = MemoryBackend();
      final memRemote = MemoryRemoteStore.client(backend, 'm1');
      expect(memRemote, isA<ServerReadableRemoteStore>());
      await memRemote.apply([
        const UpsertOp('families', 'F1', {'name': 'Nhà Thật'}),
      ], deviceId: 'm1');

      final readableMem = memRemote as ServerReadableRemoteStore;
      expect(
        (await readableMem.getDocServerOnly('families', 'F1'))?['name'],
        'Nhà Thật',
      );
      expect(await readableMem.getDocServerOnly('families', 'NOPE'), isNull);
      memRemote.offline = true;
      await expectLater(
        readableMem.getDocServerOnly('families', 'F1'),
        throwsA(isA<RemoteOfflineException>()),
      );

      final fakeDb = FakeFirebaseFirestore();
      final fsStore = FirestoreRemoteStore(fakeDb, deviceId: 'fs1');
      expect(fsStore, isA<ServerReadableRemoteStore>());
      await fakeDb.collection('clans').doc('C1').set({'name': 'Họ Thật'});
      final readableFs = fsStore as ServerReadableRemoteStore;
      expect(
        (await readableFs.getDocServerOnly('clans', 'C1'))?['name'],
        'Họ Thật',
      );
      expect(await readableFs.getDocServerOnly('clans', 'NOPE'), isNull);

      final offlineFs = FirestoreRemoteStore(
        _FailingGetDocFirestore(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'unavailable',
            message: 'Client is offline',
          ),
        ),
        deviceId: 'fs_off',
      );
      await expectLater(
        offlineFs.getDocServerOnly('families', 'F1'),
        throwsA(isA<RemoteOfflineException>()),
      );
    });

    test(
        'Minor #5: MemorySpaceMembershipClient fallback _backend == null xoá cả virtual routes (directMessages, clanPersons, clanEdges, treeEdits)',
        () async {
      final backend = MemoryBackend();
      final memRemote = MemoryRemoteStore.client(backend, 'srv');
      final plainRemote = _PlainRemoteStore(memRemote);
      final client = MemorySpaceMembershipClient(remote: plainRemote);
      const user = AuthUser(uid: 'u_admin', displayName: 'Admin');

      await memRemote.apply([
        const UpsertOp('families', 'F_FALLBACK', {'name': 'Nhà Fallback'}),
        const UpsertOp('families/F_FALLBACK/members', 'u_admin', {
          'personId': 'p1',
          'name': 'Admin',
          'level': 'admin',
        }),
        const UpsertOp('families/F_FALLBACK/directMessages', 'dm_1', {
          'channel': 'direct',
          'text': 'Xin chào',
        }),
        const UpsertOp('families/F_FALLBACK/tasks', 't_1', {'title': 'Việc'}),
        const UpsertOp('clans', 'C_FALLBACK', {'name': 'Họ Fallback'}),
        const UpsertOp('clans/C_FALLBACK/members', 'u_admin', {
          'personId': 'p1',
          'name': 'Admin',
          'level': 'admin',
        }),
        const UpsertOp('clans/C_FALLBACK/clanPersons', 'cp_1', {'name': 'Cụ'}),
        const UpsertOp('clans/C_FALLBACK/clanEdges', 'ce_1', {'from': 'cp_1'}),
        const UpsertOp('clans/C_FALLBACK/treeEdits', 'te_1', {'kind': 'add'}),
        const UpsertOp('clans/C_FALLBACK/tasks', 'ct_1', {'title': 'Việc họ'}),
        const UpsertOp('users', 'u_admin', {
          'familyId': 'F_FALLBACK',
          'clanId': 'C_FALLBACK',
        }),
      ], deviceId: 'srv');

      await client.deleteFamily(
        user: user,
        familyId: 'F_FALLBACK',
        confirmName: 'Nhà Fallback',
      );
      expect(
        await memRemote.fetchAll('families/F_FALLBACK/directMessages'),
        isEmpty,
      );
      expect(await memRemote.fetchAll('families/F_FALLBACK/tasks'), isEmpty);

      await client.deleteClan(
        user: user,
        clanId: 'C_FALLBACK',
        confirmName: 'Họ Fallback',
      );
      expect(await memRemote.fetchAll('clans/C_FALLBACK/clanPersons'), isEmpty);
      expect(await memRemote.fetchAll('clans/C_FALLBACK/clanEdges'), isEmpty);
      expect(await memRemote.fetchAll('clans/C_FALLBACK/treeEdits'), isEmpty);
      expect(await memRemote.fetchAll('clans/C_FALLBACK/tasks'), isEmpty);
    });

    test(
        'Important #2 (service): fetchServerSpaceName(requireOnline: true) flush tên vừa đổi trong cửa sổ 800ms và ném RemoteOfflineException khi mất mạng',
        () async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      await a.init(
        fullName: 'Quản Trị A',
        familyName: 'Nhà Ban Đầu',
        clanName: 'Họ Ban Đầu',
      );
      final ua = await _signInUnique(a.auth, 0);
      final fid = await a.cloud.family.createFamily(ua);
      final cid = await a.cloud.clan!.createClan(ua);
      await _settle();

      // Đổi tên cục bộ (debounce 800ms chưa đẩy) rồi gọi fetchServerSpaceName(requireOnline: true).
      a.state.updateSpaceSettings(
        a.state.spaceSettings(AppSpace.family).copyWith(name: 'Nhà Vừa Đổi'),
      );
      a.state.updateSpaceSettings(
        a.state.spaceSettings(AppSpace.clan).copyWith(name: 'Họ Vừa Đổi'),
      );

      expect(
        await a.cloud.family.fetchServerSpaceName(requireOnline: true),
        'Nhà Vừa Đổi',
      );
      expect(
        await a.cloud.clan!.fetchServerSpaceName(requireOnline: true),
        'Họ Vừa Đổi',
      );
      final famSettingsDoc =
          await a.remote.getDoc('families/$fid/spaceSettings', 'value');
      expect((famSettingsDoc?['value'] as Map?)?['name'], 'Nhà Vừa Đổi');
      final clanSettingsDoc =
          await a.remote.getDoc('clans/$cid/spaceSettings', 'value');
      expect((clanSettingsDoc?['value'] as Map?)?['name'], 'Họ Vừa Đổi');

      // Mất mạng -> requireOnline: true ném RemoteOfflineException, không nuốt lỗi.
      a.setOffline(true);
      await expectLater(
        a.cloud.family.fetchServerSpaceName(requireOnline: true),
        throwsA(isA<RemoteOfflineException>()),
      );
      await expectLater(
        a.cloud.clan!.fetchServerSpaceName(requireOnline: true),
        throwsA(isA<RemoteOfflineException>()),
      );
      expect(await a.cloud.family.fetchServerSpaceName(), isNull);
      expect(await a.cloud.clan!.fetchServerSpaceName(), isNull);

      a.setOffline(false);
      await a.dispose();
    });

    test(
        'Important #3: leaveFamily, deleteFamily, leaveClan, deleteClan await dọn sạch MediaUploadQueue & MediaLocalCache của đúng không gian ngay khi return',
        () async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      final b = _Device('B', backend, storage, clock);
      await a.init(fullName: 'A', familyName: 'Nhà A', clanName: 'Họ A');
      await b.init(fullName: 'B', familyName: 'Nhà B');
      final ua = await _signInUnique(a.auth, 0);
      final ub = await _signInUnique(b.auth, 1);

      // Cặp 1: A là thành viên thường rời nhà (leaveFamily) và solo admin xoá họ (deleteClan).
      final fid1 = await a.cloud.family.createFamily(ua);
      final famCode1 = await a.cloud.family.createInviteCode();
      await b.cloud.family.joinWithCode(ub, famCode1);
      final cid1 = await a.cloud.clan!.createClan(ua);
      await _settle();
      // Hạ A xuống member trong gia đình để A rời nhà trực tiếp.
      await a.remote.apply([
        UpsertOp('families/$fid1/members', ub.uid, {'level': 'admin'}, merge: true),
        UpsertOp('families/$fid1/members', ua.uid, {'level': 'member'}, merge: true),
      ], deviceId: 'srv');
      await _settle();

      Future<void> seedQueuedMedia(
        _Device d,
        String scope,
        String spaceId,
        String mediaId,
        String path,
      ) async {
        final media = d.cloud.media!;
        await media.cache.writeBytes(path, Uint8List.fromList([1, 2, 3]));
        await media.cache.writeBytes(mediaId, Uint8List.fromList([4, 5]));
        await media.queue.enqueue(MediaUploadTask(
          mediaId: mediaId,
          spaceScope: scope,
          spaceId: spaceId,
          storagePath: path,
          recordCollection: 'avatars',
          recordId: 'r1',
          fieldName: 'avatarPath',
          createdAtIso: clock().toUtc().toIso8601String(),
        ));
        await media.resolveBytes('storage:$path');
      }

      final famPath1 = 'families/$fid1/media/avatars/r1/m_f1.jpg';
      final clanPath1 = 'clans/$cid1/media/genealogy/r1/m_c1.jpg';
      await seedQueuedMedia(a, 'family', fid1, 'm_f1', famPath1);
      await seedQueuedMedia(a, 'clan', cid1, 'm_c1', clanPath1);

      await a.cloud.family.leaveFamily();
      // Kiểm tra NGAY SAU KHI return (không _settle()):
      expect(await a.cloud.media!.queue.pendingForScope('family', fid1), isEmpty);
      expect(await a.cloud.media!.cache.readBytes(famPath1), isNull);
      expect(await a.cloud.media!.cache.readBytes('m_f1'), isNull);
      expect(a.cloud.media!.peekMemoryCache('storage:$famPath1'), isNull);
      // Tác vụ & cache dòng họ còn nguyên:
      expect(
        (await a.cloud.media!.queue.pendingForScope('clan', cid1)).map((t) => t.mediaId),
        ['m_c1'],
      );
      expect(await a.cloud.media!.cache.readBytes(clanPath1), isNotNull);

      await a.cloud.clan!.deleteClan(confirmName: 'Họ A');
      expect(await a.cloud.media!.queue.pendingForScope('clan', cid1), isEmpty);
      expect(await a.cloud.media!.cache.readBytes(clanPath1), isNull);
      expect(await a.cloud.media!.cache.readBytes('m_c1'), isNull);
      expect(a.cloud.media!.peekMemoryCache('storage:$clanPath1'), isNull);

      // Cặp 2: solo admin xoá nhà (deleteFamily) và rời họ (leaveClan).
      final c = _Device('C', backend, storage, clock);
      await c.init(fullName: 'C', familyName: 'Nhà C', clanName: 'Họ C');
      final uc = await _signInUnique(c.auth, 2);
      final fid2 = await c.cloud.family.createFamily(uc);
      final cid2 = await c.cloud.clan!.createClan(uc);
      final clanCode2 = await c.cloud.clan!.createClanInvite();
      await b.cloud.clan!.joinClanWithCode(ub, clanCode2);
      await _settle();
      await c.remote.apply([
        UpsertOp('clans/$cid2/members', ub.uid, {'level': 'admin'}, merge: true),
        UpsertOp('clans/$cid2/members', uc.uid, {'level': 'member'}, merge: true),
      ], deviceId: 'srv');
      await _settle();

      final famPath2 = 'families/$fid2/media/avatars/r1/m_f2.jpg';
      final clanPath2 = 'clans/$cid2/media/genealogy/r1/m_c2.jpg';
      await seedQueuedMedia(c, 'family', fid2, 'm_f2', famPath2);
      await seedQueuedMedia(c, 'clan', cid2, 'm_c2', clanPath2);

      await c.cloud.family.deleteFamily(confirmName: 'Nhà C');
      expect(await c.cloud.media!.queue.pendingForScope('family', fid2), isEmpty);
      expect(await c.cloud.media!.cache.readBytes(famPath2), isNull);
      expect(await c.cloud.media!.cache.readBytes('m_f2'), isNull);
      expect(c.cloud.media!.peekMemoryCache('storage:$famPath2'), isNull);
      // Tác vụ & cache dòng họ còn nguyên:
      expect(
        (await c.cloud.media!.queue.pendingForScope('clan', cid2)).map((t) => t.mediaId),
        ['m_c2'],
      );
      expect(await c.cloud.media!.cache.readBytes(clanPath2), isNotNull);

      await c.cloud.clan!.leaveClan();
      expect(await c.cloud.media!.queue.pendingForScope('clan', cid2), isEmpty);
      expect(await c.cloud.media!.cache.readBytes(clanPath2), isNull);
      expect(await c.cloud.media!.cache.readBytes('m_c2'), isNull);
      expect(c.cloud.media!.peekMemoryCache('storage:$clanPath2'), isNull);

      await a.dispose();
      await b.dispose();
      await c.dispose();
    });

    test(
        'Minor #2: MemorySpaceMembershipClient khớp tên xác nhận dạng NFD tiếng Việt và vẫn phân biệt dấu',
        () async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      await a.init(
        fullName: 'Admin A',
        familyName: 'Nhà Ở Chợ Mới',
        clanName: 'Họ Trần Văn Đặng',
      );
      final ua = await _signInUnique(a.auth, 0);
      final fid = await a.cloud.family.createFamily(ua);
      final cid = await a.cloud.clan!.createClan(ua);
      await _settle();

      // Chuỗi không dấu vẫn bị từ chối (không xoá dấu).
      await expectLater(
        a.cloud.family.deleteFamily(confirmName: 'Nha O Cho Moi'),
        throwsA(
          isA<MembershipCallFailureException>()
              .having((e) => e.code, 'code', 'invalid-argument'),
        ),
      );
      await expectLater(
        a.cloud.clan!.deleteClan(confirmName: 'Ho Tran Van Dang'),
        throwsA(
          isA<MembershipCallFailureException>()
              .having((e) => e.code, 'code', 'invalid-argument'),
        ),
      );

      // Chuỗi NFD (từ macOS Web, bao gồm dấu kép ccc 216/220/230) khớp bình thường.
      expect(normalizeVietnameseNfc('a\u0300'), 'à');
      expect(normalizeVietnameseNfc('o\u031B\u0301'), 'ớ');
      expect(normalizeVietnameseNfc('a\u0323\u0302'), 'ậ');
      expect(normalizeVietnameseNfc('A\u0323\u0306'), 'Ặ');
      expect(normalizeVietnameseNfc('o\u031B\u0323'), 'ợ');
      expect(normalizeVietnameseNfc('a\u0300'), isNot('a'));

      await a.cloud.family.deleteFamily(
        confirmName: 'Nha\u0300 O\u031B\u0309 Cho\u031B\u0323 Mo\u031B\u0301i',
      );
      expect(await a.remote.getDoc('families', fid), isNull);

      await a.cloud.clan!.deleteClan(
        confirmName: 'ho\u0323 tra\u0302\u0300n va\u0306n đa\u0323\u0306ng',
      );
      expect(await a.remote.getDoc('clans', cid), isNull);

      await a.dispose();
    });

    test(
        'Minor #5: _clearLocal không gọi onClearSpaceMediaCache thừa lần 2; gọi đơn lẻ clearFamilyData/clearClanData vẫn dọn bình thường',
        () async {
      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      final b = _Device('B', backend, storage, clock);
      await a.init(fullName: 'A', familyName: 'Nhà A', clanName: 'Họ A');
      await b.init(fullName: 'B', familyName: 'Nhà B');
      final ua = await _signInUnique(a.auth, 0);
      final ub = await _signInUnique(b.auth, 1);

      final fid = await a.cloud.family.createFamily(ua);
      final famCode = await a.cloud.family.createInviteCode();
      await b.cloud.family.joinWithCode(ub, famCode);
      await a.cloud.clan!.createClan(ua);
      await _settle();

      await a.remote.apply([
        UpsertOp('families/$fid/members', ub.uid, {'level': 'admin'}, merge: true),
        UpsertOp('families/$fid/members', ua.uid, {'level': 'member'}, merge: true),
      ], deviceId: 'srv');
      await _settle();

      final cbCalls = <(String, String)>[];
      a.state.onClearSpaceMediaCache = (scope, id) {
        cbCalls.add((scope, id));
      };

      await a.cloud.family.leaveFamily();
      expect(cbCalls, isEmpty);

      await a.cloud.clan!.deleteClan(confirmName: 'Họ A');
      expect(cbCalls, isEmpty);

      // Ngược lại: deleteFamily và leaveClan cũng không gọi thừa lần 2.
      final c = _Device('C', backend, storage, clock);
      await c.init(fullName: 'C', familyName: 'Nhà C', clanName: 'Họ C');
      final uc = await _signInUnique(c.auth, 2);
      await c.cloud.family.createFamily(uc);
      final cid2 = await c.cloud.clan!.createClan(uc);
      final clanCode2 = await c.cloud.clan!.createClanInvite();
      await b.cloud.clan!.joinClanWithCode(ub, clanCode2);
      await _settle();
      await c.remote.apply([
        UpsertOp('clans/$cid2/members', ub.uid, {'level': 'admin'}, merge: true),
        UpsertOp('clans/$cid2/members', uc.uid, {'level': 'member'}, merge: true),
      ], deviceId: 'srv');
      await _settle();

      final cbCallsC = <(String, String)>[];
      c.state.onClearSpaceMediaCache = (scope, id) {
        cbCallsC.add((scope, id));
      };
      await c.cloud.family.deleteFamily(confirmName: 'Nhà C');
      await c.cloud.clan!.leaveClan();
      expect(cbCallsC, isEmpty);

      // Gọi đơn lẻ clearFamilyData / clearClanData vẫn kích hoạt onClearSpaceMediaCache.
      final d = _Device('D', backend, storage, clock);
      await d.init(fullName: 'D', familyName: 'Nhà D', clanName: 'Họ D');
      final ud = await _signInUnique(d.auth, 3);
      final fidD = await d.cloud.family.createFamily(ud);
      final cidD = await d.cloud.clan!.createClan(ud);
      await _settle();
      final cbCallsD = <(String, String)>[];
      d.state.onClearSpaceMediaCache = (scope, id) {
        cbCallsD.add((scope, id));
      };
      d.state.clearFamilyData();
      expect(cbCallsD, [('family', fidD)]);
      d.state.clearClanData();
      expect(cbCallsD, [('family', fidD), ('clan', cidD)]);

      await a.dispose();
      await b.dispose();
      await c.dispose();
      await d.dispose();
    });
  });

  group('4. Giao diện Rời / Trao quyền / Xoá nhà & Xoá họ (trang Rời hoặc xoá nhà / dòng họ)', () {
    Future<Widget> hostSection(_Device d, Widget section, {bool senior = false}) async {
      return CloudScope(
        services: d.cloud,
        child: FamilyHubScope(
          state: d.state,
          child: MaterialApp(
            // Mỗi lần dựng là một Navigator mới, không giữ trang cũ.
            key: UniqueKey(),
            theme: senior ? AppTheme.seniorTheme : AppTheme.lightTheme,
            builder: senior
                ? (context, child) {
                    final mq = MediaQuery.of(context);
                    return MediaQuery(
                      data: mq.copyWith(textScaler: const TextScaler.linear(1.6)),
                      child: child!,
                    );
                  }
                : null,
            home: Scaffold(
              body: SingleChildScrollView(child: section),
            ),
          ),
        ),
      );
    }

    /// Rời / xoá nhà & họ giờ nằm ở trang riêng [SpaceLeavePage] (mở từ dòng
    /// chữ cuối Không gian > Gia đình / Dòng họ). Dựng một màn rỗng rồi mở
    /// trang đó bằng đúng hàm mở của app.
    Future<void> pumpLeavePage(
      WidgetTester t,
      _Device d,
      AppSpace space, {
      bool senior = false,
    }) async {
      await t.pumpWidget(await hostSection(
        d,
        Builder(
          builder: (ctx) => TextButton(
            onPressed: () => space == AppSpace.clan
                ? openClanLeavePage(ctx, d.cloud, d.state)
                : openFamilyLeavePage(ctx, d.cloud, d.state),
            child: const Text('mo_trang_roi'),
          ),
        ),
        senior: senior,
      ));
      await _pumpSettle(t);
      await t.tap(find.text('mo_trang_roi'));
      await _pumpSettle(t);
      expect(find.byType(SpaceLeavePage), findsOneWidget);
      expect(
        find.text(space == AppSpace.clan
            ? 'Rời hoặc xoá dòng họ'
            : 'Rời hoặc xoá nhà'),
        findsOneWidget,
      );
      // Chữ to (Người cao tuổi) có thể đẩy nút xuống dưới: cuộn tới nút.
      final position = t
          .state<ScrollableState>(find
              .descendant(
                of: find.byType(SpaceLeavePage),
                matching: find.byType(Scrollable),
              )
              .first)
          .position;
      position.jumpTo(position.maxScrollExtent);
      await t.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SpaceLeavePage),
          matching: find.byType(OutlinedButton),
        ),
        findsOneWidget,
      );
    }

    testWidgets(
        'Quản trị duy nhất Nhà & Họ: huỷ chọn giữ nguyên, chọn trao quyền -> rời thành công & giữ không gian còn lại',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      final b = _Device('B', backend, storage, clock);
      final c = _Device('C', backend, storage, clock);
      await _await(
        t,
        a.init(fullName: 'Quản Trị A', familyName: 'Nhà A', clanName: 'Họ A'),
      );
      await _await(
        t,
        b.init(fullName: 'Bình Thành Viên', familyName: 'Nhà B'),
      );
      await _await(t, c.init(fullName: 'Cụ Cao Tuổi', familyName: 'Nhà C'));

      final ua = await _await(t, _signInUnique(a.auth, 0));
      final ub = await _await(t, _signInUnique(b.auth, 1));
      final uc = await _await(t, _signInUnique(c.auth, 2));

      final fid = await _await(t, a.cloud.family.createFamily(ua));
      final famMemberCode = await _await(t, a.cloud.family.createInviteCode());
      final famSeniorCode = await _await(
        t,
        a.cloud.family.createInviteCode(
          presetLevel: 'senior',
          targetName: 'Cụ Cao Tuổi',
        ),
      );
      await _await(t, b.cloud.family.joinWithCode(ub, famMemberCode));
      await _await(
        t,
        c.cloud.family.joinAsSeniorWithCode(c.auth, famSeniorCode),
      );

      final cid = await _await(t, a.cloud.clan!.createClan(ua));
      final clanMemberCode = await _await(t, a.cloud.clan!.createClanInvite());
      final clanViewerCode = await _await(
        t,
        a.cloud.clan!.createClanInvite(presetLevel: 'viewer'),
      );
      await _await(t, b.cloud.clan!.joinClanWithCode(ub, clanMemberCode));
      await _await(t, c.cloud.clan!.joinClanWithCode(uc, clanViewerCode));
      await _pumpSettle(t);

      a.state.addTask(_task('t_pers_keep', 'Việc riêng A', AppSpace.personal));
      a.state.addVaultDocument(_vaultDoc());

      // --- GIA ĐÌNH ---
      await pumpLeavePage(t, a, AppSpace.family);

      expect(find.widgetWithText(OutlinedButton, 'Rời nhà'), findsOneWidget);
      await _tapText(t, 'Rời nhà');

      expect(find.text('Chọn người quản trị nhà thay bạn'), findsOneWidget);
      // Ưu tiên member trước senior trong danh sách chọn.
      final yMember = t.getTopLeft(find.text('Bình Thành Viên')).dy;
      final ySenior = t.getTopLeft(find.text('Cụ Cao Tuổi')).dy;
      expect(yMember, lessThan(ySenior));
      expect(find.text('Thành viên'), findsWidgets);
      expect(find.text('Cần chăm sóc / Chỉ xem'), findsOneWidget);

      // Đóng sheet không chọn -> vẫn ở lại nhà.
      Navigator.of(t.element(find.text('Chọn người quản trị nhà thay bạn'))).pop();
      await _pumpSettle(t);
      expect(a.state.isCloudBound, isTrue);
      expect(a.state.cloudFamilyId, fid);

      // Mở lại, chọn Bình Thành Viên -> xác nhận trao quyền -> rời nhà.
      await _tapText(t, 'Rời nhà');
      await _tapText(t, 'Bình Thành Viên');
      expect(
        find.text('Trao quyền quản trị cho Bình Thành Viên và rời nhà?'),
        findsOneWidget,
      );
      await _tapText(t, 'Trao quyền và rời');
      await _pumpSettle(
        t,
        until: () => find
            .text('Đã trao quyền quản trị cho Bình Thành Viên và rời nhà.')
            .evaluate()
            .isNotEmpty,
      );

      expect(a.state.isCloudBound, isFalse);
      expect(a.state.isClanCloudBound, isTrue);
      expect(a.state.tasks.map((x) => x.id), ['t_pers_keep']);
      expect(a.state.vaultDocs.map((v) => v.id), ['v_keep']);
      expect(a.auth.currentUser?.uid, ua.uid);
      expect(
        (await _await(t, a.remote.getDoc('families/$fid/members', ub.uid)))?[
            'level'],
        'admin',
      );

      // --- DÒNG HỌ ---
      await pumpLeavePage(t, a, AppSpace.clan);

      expect(find.widgetWithText(OutlinedButton, 'Rời dòng họ'), findsOneWidget);
      await _tapText(t, 'Rời dòng họ');
      expect(find.text('Chọn người quản trị họ thay bạn'), findsOneWidget);

      final yClanMem = t.getTopLeft(find.text('Bình Thành Viên')).dy;
      final yClanViewer = t.getTopLeft(find.text('Cụ Cao Tuổi')).dy;
      expect(yClanMem, lessThan(yClanViewer));
      expect(find.text('Thành viên họ'), findsWidgets);
      expect(find.text('Chỉ xem'), findsWidgets);

      // Đóng không chọn -> giữ nguyên họ.
      Navigator.of(t.element(find.text('Chọn người quản trị họ thay bạn'))).pop();
      await _pumpSettle(t);
      expect(a.state.isClanCloudBound, isTrue);

      // Chọn và trao quyền rời dòng họ.
      await _tapText(t, 'Rời dòng họ');
      await _tapText(t, 'Bình Thành Viên');
      expect(
        find.text('Trao quyền quản trị cho Bình Thành Viên và rời dòng họ?'),
        findsOneWidget,
      );
      await _tapText(t, 'Trao quyền và rời');
      await _pumpSettle(
        t,
        until: () => find
            .text('Đã trao quyền quản trị cho Bình Thành Viên và rời dòng họ.')
            .evaluate()
            .isNotEmpty,
      );

      expect(a.state.isClanCloudBound, isFalse);
      expect(a.state.tasks.map((x) => x.id), ['t_pers_keep']);
      expect(a.state.vaultDocs.map((v) => v.id), ['v_keep']);
      expect(a.auth.currentUser?.uid, ua.uid);
      expect(
        (await _await(t, a.remote.getDoc('clans/$cid/members', ub.uid)))?[
            'level'],
        'admin',
      );

      await _await(t, a.dispose());
      await _await(t, b.dispose());
      await _await(t, c.dispose());
    });

    testWidgets(
        'Solo admin Nhà & Họ: hiện nút Xoá nhà / Xoá họ viền đỏ, 2 bước xác nhận gõ đúng tên mới xoá sạch server + Storage',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      await _await(
        t,
        a.init(
          fullName: 'Quản Trị A',
          familyName: 'Nhà Bình An',
          clanName: 'Họ Phạm Văn',
        ),
      );
      final ua = await _await(t, _signInUnique(a.auth, 0));
      final fid = await _await(t, a.cloud.family.createFamily(ua));
      await _await(t, a.cloud.family.createInviteCode());
      final cid = await _await(t, a.cloud.clan!.createClan(ua));
      await _await(t, a.cloud.clan!.createClanInvite());
      await _pumpSettle(t);

      a.state.addTask(_task('t_pers', 'Việc riêng', AppSpace.personal));
      a.state.addVaultDocument(_vaultDoc());
      await _await(
        t,
        storage.putBytes(
          'families/$fid/media/pic.jpg',
          Uint8List.fromList([1, 2]),
          contentType: 'image/jpeg',
        ),
      );
      await _await(
        t,
        storage.putBytes(
          'clans/$cid/media/tree.jpg',
          Uint8List.fromList([3, 4]),
          contentType: 'image/jpeg',
        ),
      );

      // --- XOÁ NHÀ ---
      await pumpLeavePage(t, a, AppSpace.family);

      final delFamBtn = find.widgetWithText(OutlinedButton, 'Xoá nhà');
      expect(delFamBtn, findsOneWidget);
      expect(
        t.widget<OutlinedButton>(delFamBtn).style?.side?.resolve({})?.color,
        AppTheme.loveRose.withValues(alpha: 0.45),
      );
      await _tapText(t, 'Xoá nhà');

      // Hỏi lần 1
      expect(find.text('Xoá nhà?'), findsOneWidget);
      await _tapText(t, 'Tiếp tục');

      // Hỏi lần 2: chưa nhập hoặc nhập sai -> nút Xoá nhà bị vô hiệu.
      expect(find.text('Xác nhận xoá nhà'), findsOneWidget);
      final confirmFamFinder = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Xoá nhà'),
      );
      expect(t.widget<FilledButton>(confirmFamFinder).onPressed, isNull);

      final fieldFam = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await t.enterText(fieldFam, 'Tên sai');
      await _pumpSettle(t);
      expect(t.widget<FilledButton>(confirmFamFinder).onPressed, isNull);

      await t.enterText(fieldFam, 'Nhà Bình An');
      await _pumpSettle(t);
      expect(t.widget<FilledButton>(confirmFamFinder).onPressed, isNotNull);

      await t.tap(confirmFamFinder);
      await _pumpSettle(
        t,
        until: () => find.text('Đã xoá nhà.').evaluate().isNotEmpty,
      );

      expect(a.state.isCloudBound, isFalse);
      expect(a.state.isClanCloudBound, isTrue);
      expect(a.state.tasks.map((x) => x.id), ['t_pers']);
      expect(a.state.vaultDocs.map((v) => v.id), ['v_keep']);
      expect(await _await(t, a.remote.getDoc('families', fid)), isNull);
      expect(storage.contains('families/$fid/media/pic.jpg'), isFalse);
      expect(storage.contains('clans/$cid/media/tree.jpg'), isTrue);

      // --- XOÁ HỌ ---
      await pumpLeavePage(t, a, AppSpace.clan);

      final delClanBtn = find.widgetWithText(OutlinedButton, 'Xoá họ');
      expect(delClanBtn, findsOneWidget);
      expect(
        t.widget<OutlinedButton>(delClanBtn).style?.side?.resolve({})?.color,
        AppTheme.loveRose.withValues(alpha: 0.45),
      );
      await _tapText(t, 'Xoá họ');

      expect(find.text('Xoá họ?'), findsOneWidget);
      await _tapText(t, 'Tiếp tục');

      expect(find.text('Xác nhận xoá họ'), findsOneWidget);
      final confirmClanFinder = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Xoá họ'),
      );
      expect(t.widget<FilledButton>(confirmClanFinder).onPressed, isNull);

      final fieldClan = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await t.enterText(fieldClan, 'Họ Sai');
      await _pumpSettle(t);
      expect(t.widget<FilledButton>(confirmClanFinder).onPressed, isNull);

      await t.enterText(fieldClan, 'Họ Phạm Văn');
      await _pumpSettle(t);
      expect(t.widget<FilledButton>(confirmClanFinder).onPressed, isNotNull);

      await t.tap(confirmClanFinder);
      await _pumpSettle(
        t,
        until: () => find.text('Đã xoá họ.').evaluate().isNotEmpty,
      );

      expect(a.state.isClanCloudBound, isFalse);
      expect(a.state.tasks.map((x) => x.id), ['t_pers']);
      expect(a.state.vaultDocs.map((v) => v.id), ['v_keep']);
      expect(await _await(t, a.remote.getDoc('clans', cid)), isNull);
      expect(storage.contains('clans/$cid/media/tree.jpg'), isFalse);

      await _await(t, a.dispose());
    });

    testWidgets(
        'Admin khi còn admin khác rời bình thường, không mở sheet chọn người thay thế',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      final b = _Device('B', backend, storage, clock);
      await _await(
        t,
        a.init(fullName: 'Admin A', familyName: 'Nhà A', clanName: 'Họ A'),
      );
      await _await(t, b.init(fullName: 'Admin B', familyName: 'Nhà B'));

      final ua = await _await(t, _signInUnique(a.auth, 0));
      final ub = await _await(t, _signInUnique(b.auth, 1));
      final fid = await _await(t, a.cloud.family.createFamily(ua));
      final famCode = await _await(t, a.cloud.family.createInviteCode());
      await _await(t, b.cloud.family.joinWithCode(ub, famCode));
      final cid = await _await(t, a.cloud.clan!.createClan(ua));
      final clanCode = await _await(t, a.cloud.clan!.createClanInvite());
      await _await(t, b.cloud.clan!.joinClanWithCode(ub, clanCode));
      await _await(
        t,
        a.remote.apply([
          UpsertOp(
            'families/$fid/members',
            ub.uid,
            {'level': 'admin'},
            merge: true,
          ),
          UpsertOp(
            'clans/$cid/members',
            ub.uid,
            {'level': 'admin'},
            merge: true,
          ),
        ], deviceId: 'srv'),
      );
      await _pumpSettle(t);

      await pumpLeavePage(t, a, AppSpace.family);
      await _tapText(t, 'Rời nhà');
      expect(find.text('Chọn người quản trị nhà thay bạn'), findsNothing);
      expect(find.text('Rời nhà?'), findsOneWidget);
      // Hộp thoại đang hỏi người dùng: nút trên trang bị khoá nhưng không
      // quay vòng (chỉ quay khi đang chờ máy chủ).
      final pageLeaveBtn = find.descendant(
        of: find.byType(SpaceLeavePage),
        matching: find.byType(OutlinedButton),
      );
      expect(t.widget<OutlinedButton>(pageLeaveBtn).onPressed, isNull);
      expect(
        find.descendant(
          of: pageLeaveBtn,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsNothing,
      );
      await t.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Rời nhà'),
      ));
      await _pumpSettle(t, until: () => !a.state.isCloudBound);

      await pumpLeavePage(t, a, AppSpace.clan);
      await _tapText(t, 'Rời dòng họ');
      expect(find.text('Chọn người quản trị họ thay bạn'), findsNothing);
      expect(find.text('Rời dòng họ?'), findsOneWidget);
      await t.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Rời dòng họ'),
      ));
      await _pumpSettle(t, until: () => !a.state.isClanCloudBound);

      await _await(t, a.dispose());
      await _await(t, b.dispose());
    });

    testWidgets(
        'Chế độ Người cao tuổi (390x844, textScale 1.6): nút Xoá nhà/Xoá họ, Rời nhà/Rời dòng họ, sheet chọn người thay và 2 hộp thoại xoá 0 tràn, 1 dòng, 0 emoji',
        (t) async {
      const phoneSize = Size(390, 844);
      await t.binding.setSurfaceSize(phoneSize);
      addTearDown(() => t.binding.setSurfaceSize(null));

      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      final b = _Device('B', backend, storage, clock);
      await _await(
        t,
        a.init(
          fullName: 'Ông Nội A',
          familyName: 'Nhà Ông Nội',
          clanName: 'Họ Lê Chi Một',
        ),
      );
      await _await(t, b.init(fullName: 'Cháu Đích Tôn B'));

      final ua = await _await(t, _signInUnique(a.auth, 0));
      final ub = await _await(t, _signInUnique(b.auth, 1));

      // 1. Solo admin Nhà & Họ: nút Xoá nhà / Xoá họ và 2 hộp thoại xoá ở textScale 1.6
      await _await(t, a.cloud.family.createFamily(ua));
      await _await(t, a.cloud.clan!.createClan(ua));
      a.state.toggleSeniorMode(true);
      a.state.updateAppSettings(a.state.appSettings.copyWith(textScale: 1.6));
      await _pumpSettle(t);

      await pumpLeavePage(t, a, AppSpace.family, senior: true);
      _expectSingleLineFitted(t, 'Xoá nhà');
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);

      await _tapText(t, 'Xoá nhà');
      expect(find.text('Xoá nhà?'), findsOneWidget);
      _expectSingleLineFitted(t, 'Huỷ');
      _expectSingleLineFitted(t, 'Tiếp tục');
      _expectSingleLineRendered(t, 'Huỷ');
      _expectSingleLineRendered(t, 'Tiếp tục');
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);

      await _tapText(t, 'Tiếp tục');
      expect(find.text('Xác nhận xoá nhà'), findsOneWidget);
      _expectSingleLineFitted(t, 'Huỷ');
      _expectSingleLineFitted(t, 'Xoá nhà');
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);
      await _tapText(t, 'Huỷ');

      await pumpLeavePage(t, a, AppSpace.clan, senior: true);
      _expectSingleLineFitted(t, 'Xoá họ');
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);

      await _tapText(t, 'Xoá họ');
      expect(find.text('Xoá họ?'), findsOneWidget);
      _expectSingleLineFitted(t, 'Huỷ');
      _expectSingleLineFitted(t, 'Tiếp tục');
      _expectSingleLineRendered(t, 'Huỷ');
      _expectSingleLineRendered(t, 'Tiếp tục');
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);

      await _tapText(t, 'Tiếp tục');
      expect(find.text('Xác nhận xoá họ'), findsOneWidget);
      _expectSingleLineFitted(t, 'Huỷ');
      _expectSingleLineFitted(t, 'Xoá họ');
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);
      await _tapText(t, 'Huỷ');

      // 2. Có thành viên B: nút Rời nhà / Rời dòng họ và sheet chọn người thay thế ở textScale 1.6
      final famCode = await _await(t, a.cloud.family.createInviteCode());
      await _await(t, b.cloud.family.joinWithCode(ub, famCode));
      final clanCode = await _await(t, a.cloud.clan!.createClanInvite());
      await _await(t, b.cloud.clan!.joinClanWithCode(ub, clanCode));
      await _pumpSettle(t);

      await pumpLeavePage(t, a, AppSpace.family, senior: true);
      _expectSingleLineFitted(t, 'Rời nhà');
      expect(t.takeException(), isNull);

      await _tapText(t, 'Rời nhà');
      expect(find.text('Chọn người quản trị nhà thay bạn'), findsOneWidget);
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);
      await _tapText(t, 'Cháu Đích Tôn B');
      expect(find.text('Trao quyền và rời'), findsOneWidget);
      _expectSingleLineFitted(t, 'Trao quyền và rời');
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);
      await _tapText(t, 'Huỷ');

      await pumpLeavePage(t, a, AppSpace.clan, senior: true);
      _expectSingleLineFitted(t, 'Rời dòng họ');
      expect(t.takeException(), isNull);

      await _tapText(t, 'Rời dòng họ');
      expect(find.text('Chọn người quản trị họ thay bạn'), findsOneWidget);
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);
      await _tapText(t, 'Cháu Đích Tôn B');
      expect(find.text('Trao quyền và rời'), findsOneWidget);
      _expectSingleLineFitted(t, 'Trao quyền và rời');
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);
      await _tapText(t, 'Huỷ');

      // 3. Minor #1: dialog 'Rời nhà?' và 'Rời dòng họ?' (khi còn admin khác)
      // dùng hubButtonLabel (FittedBox, maxLines: 1, softWrap: false, 0 overflow).
      await _await(
        t,
        a.remote.apply([
          UpsertOp(
            'families/${a.state.cloudFamilyId}/members',
            ub.uid,
            {'level': 'admin'},
            merge: true,
          ),
          UpsertOp(
            'clans/${a.state.cloudClanId}/members',
            ub.uid,
            {'level': 'admin'},
            merge: true,
          ),
        ], deviceId: 'srv'),
      );
      await _pumpSettle(t);

      await pumpLeavePage(t, a, AppSpace.family, senior: true);
      await _tapText(t, 'Rời nhà');
      expect(find.text('Rời nhà?'), findsOneWidget);
      _expectSingleLineFitted(t, 'Huỷ');
      _expectSingleLineFitted(t, 'Rời nhà');
      _expectSingleLineRendered(t, 'Rời nhà');
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);
      await _tapText(t, 'Huỷ');

      await pumpLeavePage(t, a, AppSpace.clan, senior: true);
      await _tapText(t, 'Rời dòng họ');
      expect(find.text('Rời dòng họ?'), findsOneWidget);
      _expectSingleLineFitted(t, 'Huỷ');
      _expectSingleLineFitted(t, 'Rời dòng họ');
      _expectSingleLineRendered(t, 'Rời dòng họ');
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);
      await _tapText(t, 'Huỷ');

      await _await(t, a.dispose());
      await _await(t, b.dispose());
    });

    testWidgets(
        'Nút tự đổi Rời -> Xoá khi thành viên cuối rời qua watch, và khi membersListenable == null bấm Rời vẫn tra server chuyển sang Xoá',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      final b = _Device('B', backend, storage, clock);
      await _await(
        t,
        a.init(fullName: 'Admin A', familyName: 'Nhà Đổi Nút', clanName: 'Họ Đổi Nút'),
      );
      await _await(t, b.init(fullName: 'Thành Viên B'));

      final ua = await _await(t, _signInUnique(a.auth, 0));
      final ub = await _await(t, _signInUnique(b.auth, 1));

      await _await(t, a.cloud.family.createFamily(ua));
      final famCode = await _await(t, a.cloud.family.createInviteCode());
      await _await(t, b.cloud.family.joinWithCode(ub, famCode));

      await _await(t, a.cloud.clan!.createClan(ua));
      final clanCode = await _await(t, a.cloud.clan!.createClanInvite());
      await _await(t, b.cloud.clan!.joinClanWithCode(ub, clanCode));
      await _pumpSettle(t);

      // 1. Theo dõi chuyển động từ Rời nhà -> Xoá nhà khi B rời qua watch.
      await pumpLeavePage(t, a, AppSpace.family);
      expect(find.widgetWithText(OutlinedButton, 'Rời nhà'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Xoá nhà'), findsNothing);

      await _await(t, b.cloud.family.leaveFamily());
      await _pumpSettle(t);
      expect(find.widgetWithText(OutlinedButton, 'Xoá nhà'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Rời nhà'), findsNothing);

      // 2. Khi sync tạm dừng (membersListenable == null) ở trang Rời hoặc xoá dòng họ:
      // nút hiện Rời dòng họ, bấm vẫn tải tươi server và chuyển sang Xoá họ.
      await _await(t, b.cloud.clan!.leaveClan());
      await _await(t, a.cloud.clanSync!.stop());
      expect(a.cloud.clanSync!.cloudMembers, isNull);

      await pumpLeavePage(t, a, AppSpace.clan);
      expect(find.widgetWithText(OutlinedButton, 'Rời dòng họ'), findsOneWidget);

      await _tapText(t, 'Rời dòng họ');
      expect(find.text('Xoá họ?'), findsOneWidget);
      await _tapText(t, 'Huỷ');

      await _await(t, a.dispose());
      await _await(t, b.dispose());
    });

    testWidgets(
        'Important #1: isSoloAdminMemberList tin server khi cloudLevel cục bộ bị cũ (hạ admin -> Rời nhà, nâng member -> tự đổi Xoá nhà)',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      // Kiểm tra trực tiếp hàm isSoloAdminMemberList
      expect(
        isSoloAdminMemberList(
          const [
            CloudMemberInfo(uid: 'u1', personId: 'p1', name: 'A', level: 'member'),
          ],
          uid: 'u1',
        ),
        isFalse,
      );
      expect(
        isSoloAdminMemberList(
          const [
            CloudMemberInfo(uid: 'u1', personId: 'p1', name: 'A', level: 'admin'),
          ],
          uid: 'u1',
        ),
        isTrue,
      );

      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      final b = _Device('B', backend, storage, clock);
      await _await(t, a.init(fullName: 'A', familyName: 'Nhà Test'));
      await _await(t, b.init(fullName: 'B', familyName: 'Nhà B'));

      final ua = await _await(t, _signInUnique(a.auth, 0));
      final ub = await _await(t, _signInUnique(b.auth, 1));
      final fid = await _await(t, a.cloud.family.createFamily(ua));
      final code = await _await(t, a.cloud.family.createInviteCode());
      await _await(t, b.cloud.family.joinWithCode(ub, code));
      await _pumpSettle(t);

      // (a) A có cloudLevel == 'admin' cũ, trên server bị hạ xuống 'member' và thành người cuối.
      await _await(
        t,
        a.remote.apply([
          UpsertOp('families/$fid/members', ua.uid, {'level': 'member'}, merge: true),
        ], deviceId: 'srv'),
      );
      await _await(t, b.cloud.family.leaveFamily());
      await _pumpSettle(t);

      // Sau N-06: applyCloudMembers đồng bộ ngay cloudLevel của chính mình từ server.
      expect(a.state.authAccount.cloudLevel, 'member');
      await pumpLeavePage(t, a, AppSpace.family);
      expect(find.widgetWithText(OutlinedButton, 'Rời nhà'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Xoá nhà'), findsNothing);

      await _tapText(t, 'Rời nhà');
      expect(find.text('Rời nhà?'), findsOneWidget);
      await t.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Rời nhà'),
      ));
      await _pumpSettle(t, until: () => !a.state.isCloudBound);
      expect(a.state.isCloudBound, isFalse);

      // (b) B có cloudLevel == 'member', được nâng lên 'admin' trên server và thành người cuối.
      final c = _Device('C', backend, storage, clock);
      final d = _Device('D', backend, storage, clock);
      await _await(t, c.init(fullName: 'C', familyName: 'Nhà Nâng Quyền'));
      await _await(t, d.init(fullName: 'D', familyName: 'Nhà D'));
      final uc = await _await(t, _signInUnique(c.auth, 2));
      final ud = await _await(t, _signInUnique(d.auth, 3));
      final fid2 = await _await(t, c.cloud.family.createFamily(uc));
      final code2 = await _await(t, c.cloud.family.createInviteCode());
      await _await(t, d.cloud.family.joinWithCode(ud, code2));
      await _pumpSettle(t);

      expect(d.state.authAccount.cloudLevel, 'member');
      await pumpLeavePage(t, d, AppSpace.family);
      expect(find.widgetWithText(OutlinedButton, 'Rời nhà'), findsOneWidget);

      await _await(
        t,
        c.remote.apply([
          UpsertOp('families/$fid2/members', ud.uid, {'level': 'admin'}, merge: true),
        ], deviceId: 'srv'),
      );
      await _await(t, c.cloud.family.leaveFamily());
      await _pumpSettle(t);

      expect(d.state.authAccount.cloudLevel, 'admin');
      expect(find.widgetWithText(OutlinedButton, 'Xoá nhà'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Rời nhà'), findsNothing);

      await _tapText(t, 'Xoá nhà');
      expect(find.text('Xoá nhà?'), findsOneWidget);
      await _tapText(t, 'Tiếp tục');
      await t.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Nhà Nâng Quyền',
      );
      await _pumpSettle(t);
      await t.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Xoá nhà'),
      ));
      await _pumpSettle(t, until: () => !d.state.isCloudBound);
      expect(d.state.isCloudBound, isFalse);
      expect(await _await(t, d.remote.getDoc('families', fid2)), isNull);

      await _await(t, a.dispose());
      await _await(t, b.dispose());
      await _await(t, c.dispose());
      await _await(t, d.dispose());
    });

    testWidgets(
        'Important #2 (UI): đổi tên trong cửa sổ 800ms rồi bấm Xoá khớp tên mới; mất mạng khi bấm Xoá báo SnackBar lỗi ngay không mở hộp thoại gõ tên',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      await _await(
        t,
        a.init(
          fullName: 'Quản Trị A',
          familyName: 'Nhà Trước 800ms',
          clanName: 'Họ Trước 800ms',
        ),
      );
      final ua = await _await(t, _signInUnique(a.auth, 0));
      final fid = await _await(t, a.cloud.family.createFamily(ua));
      final cid = await _await(t, a.cloud.clan!.createClan(ua));
      await _pumpSettle(t);

      // 1. Mất mạng -> bấm Xoá nhà và Xoá họ đều báo lỗi ngay, không mở hộp thoại nào.
      a.setOffline(true);
      await pumpLeavePage(t, a, AppSpace.family);
      await _tapText(t, 'Xoá nhà');
      expect(find.text('Chưa có mạng. Kết nối rồi thử lại.'), findsOneWidget);
      expect(find.text('Xoá nhà?'), findsNothing);
      expect(find.text('Xác nhận xoá nhà'), findsNothing);

      await pumpLeavePage(t, a, AppSpace.clan);
      await _tapText(t, 'Xoá họ');
      expect(find.text('Chưa có mạng. Kết nối rồi thử lại.'), findsOneWidget);
      expect(find.text('Xoá họ?'), findsNothing);
      expect(find.text('Xác nhận xoá họ'), findsNothing);
      a.setOffline(false);

      // 2. Có mạng: đổi tên nhà cục bộ trong cửa sổ < 800ms rồi bấm Xoá nhà ngay.
      await pumpLeavePage(t, a, AppSpace.family);

      a.state.updateSpaceSettings(
        a.state.spaceSettings(AppSpace.family).copyWith(name: 'Nhà Sau 800ms'),
      );
      // Cho microtask _localSub chạy để Timer 800ms bắt đầu đếm, nhưng chưa tới 800ms.
      await t.pump(const Duration(milliseconds: 10));
      final rawFamBefore = await t.runAsync(
        () => a.remote.getDoc('families/$fid/spaceSettings', 'value'),
      );
      expect((rawFamBefore?['value'] as Map?)?['name'], 'Nhà Trước 800ms');

      // Chỉ pump tối thiểu (< 200ms, nhỏ hơn hẳn 800ms) và bấm Xoá nhà.
      await t.tap(find.widgetWithText(OutlinedButton, 'Xoá nhà'));
      for (var i = 0; i < 4; i++) {
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pump(const Duration(milliseconds: 20));
      }
      expect(find.text('Xoá nhà?'), findsOneWidget);
      await _tapText(t, 'Tiếp tục');
      expect(
        find.text('Nhập chính xác tên "Nhà Sau 800ms" để xác nhận xoá vĩnh viễn.'),
        findsOneWidget,
      );
      await t.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Nhà Sau 800ms',
      );
      await _pumpSettle(t);
      await t.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Xoá nhà'),
      ));
      await _pumpSettle(t, until: () => !a.state.isCloudBound);
      expect(a.state.isCloudBound, isFalse);
      expect(await _await(t, a.remote.getDoc('families', fid)), isNull);

      // 3. Tương tự cho Dòng họ trong cửa sổ < 800ms.
      await pumpLeavePage(t, a, AppSpace.clan);

      a.state.updateSpaceSettings(
        a.state.spaceSettings(AppSpace.clan).copyWith(name: 'Họ Sau 800ms'),
      );
      await t.pump(const Duration(milliseconds: 10));
      final rawClanBefore = await t.runAsync(
        () => a.remote.getDoc('clans/$cid/spaceSettings', 'value'),
      );
      expect((rawClanBefore?['value'] as Map?)?['name'], 'Họ Trước 800ms');

      await t.tap(find.widgetWithText(OutlinedButton, 'Xoá họ'));
      for (var i = 0; i < 4; i++) {
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pump(const Duration(milliseconds: 20));
      }
      expect(find.text('Xoá họ?'), findsOneWidget);
      await _tapText(t, 'Tiếp tục');
      expect(
        find.text('Nhập chính xác tên "Họ Sau 800ms" để xác nhận xoá vĩnh viễn.'),
        findsOneWidget,
      );
      await t.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Họ Sau 800ms',
      );
      await _pumpSettle(t);
      await t.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Xoá họ'),
      ));
      await _pumpSettle(t, until: () => !a.state.isClanCloudBound);
      expect(a.state.isClanCloudBound, isFalse);
      expect(await _await(t, a.remote.getDoc('clans', cid)), isNull);

      await _await(t, a.dispose());
    });

    testWidgets(
        'Minor #2 (UI): dán tên NFD tiếng Việt vào ô xác nhận mở khoá nút Xoá nhà / Xoá họ và xoá thành công',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      await _await(
        t,
        a.init(
          fullName: 'Admin A',
          familyName: 'Nhà Ở Chợ Mới',
          clanName: 'Họ Trần Văn Đặng',
        ),
      );
      final ua = await _await(t, _signInUnique(a.auth, 0));
      final fid = await _await(t, a.cloud.family.createFamily(ua));
      final cid = await _await(t, a.cloud.clan!.createClan(ua));
      await _pumpSettle(t);

      // Gia đình: dán NFD -> mở khoá nút Xoá nhà -> xoá thành công.
      await pumpLeavePage(t, a, AppSpace.family);
      await _tapText(t, 'Xoá nhà');
      await _tapText(t, 'Tiếp tục');
      final confirmFamFinder = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Xoá nhà'),
      );
      await t.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Nha\u0300 O\u031B\u0309 Cho\u031B\u0323 Mo\u031B\u0301i',
      );
      await _pumpSettle(t);
      expect(t.widget<FilledButton>(confirmFamFinder).onPressed, isNotNull);
      await t.tap(confirmFamFinder);
      await _pumpSettle(t, until: () => !a.state.isCloudBound);
      expect(await _await(t, a.remote.getDoc('families', fid)), isNull);

      // Dòng họ: dán NFD -> mở khoá nút Xoá họ -> xoá thành công.
      await pumpLeavePage(t, a, AppSpace.clan);
      await _tapText(t, 'Xoá họ');
      await _tapText(t, 'Tiếp tục');
      final confirmClanFinder = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Xoá họ'),
      );
      await t.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Ho\u0323 Tra\u0302\u0300n Va\u0306n Đa\u0323\u0306ng',
      );
      await _pumpSettle(t);
      expect(t.widget<FilledButton>(confirmClanFinder).onPressed, isNotNull);
      await t.tap(confirmClanFinder);
      await _pumpSettle(t, until: () => !a.state.isClanCloudBound);
      expect(await _await(t, a.remote.getDoc('clans', cid)), isNull);

      await _await(t, a.dispose());
    });

    testWidgets(
        'Minor #3 (UI): nút đang là Xoá nhà / Xoá họ nhưng vừa có B vào trên server -> bấm chuyển thẳng sang Chọn người quản trị thay',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      final b = _Device('B', backend, storage, clock);
      await _await(
        t,
        a.init(
          fullName: 'Quản Trị A',
          familyName: 'Nhà A',
          clanName: 'Họ A',
          gatedRemote: true,
        ),
      );
      await _await(t, b.init(fullName: 'Thành Viên B'));

      final ua = await _await(t, _signInUnique(a.auth, 0));
      final ub = await _await(t, _signInUnique(b.auth, 1));
      final fid = await _await(t, a.cloud.family.createFamily(ua));
      final famCode = await _await(t, a.cloud.family.createInviteCode());
      final cid = await _await(t, a.cloud.clan!.createClan(ua));
      final clanCode = await _await(t, a.cloud.clan!.createClanInvite());
      await _pumpSettle(t);

      // Tạm chặn watch members của A để UI vẫn hiển thị Xoá nhà / Xoá họ,
      // trong khi B vừa vào nhà & họ trên server.
      a.setPauseMembersWatch(true);
      await _await(t, b.cloud.family.joinWithCode(ub, famCode));
      await _await(t, b.cloud.clan!.joinClanWithCode(ub, clanCode));
      await _pumpSettle(t);

      // --- Gia đình ---
      await pumpLeavePage(t, a, AppSpace.family);
      expect(find.widgetWithText(OutlinedButton, 'Xoá nhà'), findsOneWidget);

      await _tapText(t, 'Xoá nhà');
      expect(find.text('Xoá nhà?'), findsNothing);
      expect(find.text('Chọn người quản trị nhà thay bạn'), findsOneWidget);
      await _tapText(t, 'Thành Viên B');
      await _tapText(t, 'Trao quyền và rời');
      await _pumpSettle(t, until: () => !a.state.isCloudBound);
      expect(
        (await _await(t, a.remote.getDoc('families/$fid/members', ub.uid)))?[
            'level'],
        'admin',
      );

      // --- Dòng họ ---
      await pumpLeavePage(t, a, AppSpace.clan);
      expect(find.widgetWithText(OutlinedButton, 'Xoá họ'), findsOneWidget);

      await _tapText(t, 'Xoá họ');
      expect(find.text('Xoá họ?'), findsNothing);
      expect(find.text('Chọn người quản trị họ thay bạn'), findsOneWidget);
      await _tapText(t, 'Thành Viên B');
      await _tapText(t, 'Trao quyền và rời');
      await _pumpSettle(t, until: () => !a.state.isClanCloudBound);
      expect(
        (await _await(t, a.remote.getDoc('clans/$cid/members', ub.uid)))?[
            'level'],
        'admin',
      );

      await _await(t, a.dispose());
      await _await(t, b.dispose());
    });

    testWidgets(
        'Minor #6 (UI): nút Xoá nhà / Rời nhà / Xoá họ / Rời dòng họ trên trang Rời hoặc xoá hiện spinner 18x18 khi đang chờ tra máy chủ',
        (t) async {
      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));

      final clock = _Clock();
      final backend = MemoryBackend(clock: clock.call);
      final storage = MemoryStorageBackend();
      final a = _Device('A', backend, storage, clock);
      final b = _Device('B', backend, storage, clock);
      await _await(
        t,
        a.init(
          fullName: 'Quản Trị A',
          familyName: 'Nhà Spinner',
          clanName: 'Họ Spinner',
          gatedRemote: true,
        ),
      );
      await _await(t, b.init(fullName: 'Thành Viên B'));

      final ua = await _await(t, _signInUnique(a.auth, 0));
      final ub = await _await(t, _signInUnique(b.auth, 1));
      await _await(t, a.cloud.family.createFamily(ua));
      await _await(t, a.cloud.clan!.createClan(ua));
      await _pumpSettle(t);

      Future<void> checkBusySpinner(String label) async {
        final completer = Completer<void>();
        a.setPendingMembersFetch(completer);
        final btnFinder = find.widgetWithText(OutlinedButton, label);
        expect(btnFinder, findsOneWidget);
        await t.ensureVisible(btnFinder);
        await t.pump();
        await t.tap(btnFinder);
        await t.pump();

        expect(
          find.descendant(
            of: btnFinder,
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
          reason: '"$label" phải hiện spinner khi đang chờ máy chủ',
        );
        expect(t.widget<OutlinedButton>(btnFinder).onPressed, isNull);
        final spinnerBox = t.widget<SizedBox>(
          find.ancestor(
            of: find.descendant(
              of: btnFinder,
              matching: find.byType(CircularProgressIndicator),
            ),
            matching: find.byType(SizedBox),
          ).first,
        );
        expect(spinnerBox.width, 18);
        expect(spinnerBox.height, 18);

        completer.completeError(const RemoteOfflineException());
        a.setPendingMembersFetch(null);
        await _pumpSettle(t);
        expect(
          find.descendant(
            of: btnFinder,
            matching: find.byType(CircularProgressIndicator),
          ),
          findsNothing,
        );
        expect(t.widget<OutlinedButton>(btnFinder).onPressed, isNotNull);
      }

      // 1. Solo admin: Xoá nhà & Xoá họ
      await pumpLeavePage(t, a, AppSpace.family);
      await checkBusySpinner('Xoá nhà');

      await pumpLeavePage(t, a, AppSpace.clan);
      await checkBusySpinner('Xoá họ');

      // 2. Có B: Rời nhà & Rời dòng họ
      final famCode = await _await(t, a.cloud.family.createInviteCode());
      await _await(t, b.cloud.family.joinWithCode(ub, famCode));
      final clanCode = await _await(t, a.cloud.clan!.createClanInvite());
      await _await(t, b.cloud.clan!.joinClanWithCode(ub, clanCode));
      await _pumpSettle(t);

      await pumpLeavePage(t, a, AppSpace.family);
      await checkBusySpinner('Rời nhà');

      await pumpLeavePage(t, a, AppSpace.clan);
      await checkBusySpinner('Rời dòng họ');

      await _await(t, a.dispose());
      await _await(t, b.dispose());
    });
  });
}
