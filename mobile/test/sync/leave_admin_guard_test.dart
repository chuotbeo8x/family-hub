import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/space_membership_client.dart';
import 'package:family_hub/core/media/memory_storage_backend.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/onboarding/presentation/sign_in_screen.dart';
import 'package:family_hub/features/settings/presentation/account_sync_section.dart';
import 'package:family_hub/features/settings/presentation/clan_cloud_section.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Clock {
  DateTime now = DateTime.utc(2026, 12, 6, 9);
  DateTime call() => now;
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
  late FamilyHubState state;
  late CloudServices cloud;
  late MemoryRemoteStore remote;

  Future<void> init({
    String? fullName,
    String? familyName,
    String? clanName,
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
      remoteFactory: (deviceId) => MemoryRemoteStore.client(backend, deviceId),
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
      expect(calls[0].$2, {'familyId': 'F1', 'successorUid': 'u_2'});
      expect(calls[1].$1, 'leaveFamily');
      expect(calls[1].$2, {'familyId': 'F1'});
      expect(calls[2].$1, 'deleteFamily');
      expect(calls[2].$2, {'familyId': 'F1', 'confirmName': 'Nhà An'});
      expect(calls[3].$1, 'leaveClan');
      expect(calls[3].$2, {'clanId': 'C1', 'successorUid': 'u_3'});
      expect(calls[4].$1, 'deleteClan');
      expect(calls[4].$2, {'clanId': 'C1', 'confirmName': 'Họ Nguyễn'});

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
          message: 'Hãy chọn người quản lý thay bạn trước khi rời.',
        ),
      );
      expect(fpServer.code, 'failed-precondition');
      expect(
        fpServer.messageVi,
        'Hãy chọn người quản lý thay bạn trước khi rời.',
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
        'Hãy chọn người quản lý thay bạn trước khi rời.',
      );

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
                'Hãy chọn người quản lý thay bạn trước khi rời.',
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
                'Hãy chọn người quản lý thay bạn trước khi rời.',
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

    test('Yêu cầu 2: trao quyền quản lý rồi rời (Nhà & Họ) giữ không gian kia, Cá nhân, Két, phiên',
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
  });

  group('4. Giao diện Rời / Trao quyền / Xoá nhà & Xoá họ', () {
    Future<Widget> hostSection(_Device d, Widget section, {bool senior = false}) async {
      return CloudScope(
        services: d.cloud,
        child: FamilyHubScope(
          state: d.state,
          child: MaterialApp(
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
      await t.pumpWidget(await hostSection(a, const AccountSyncSection()));
      await _pumpSettle(t);

      expect(find.widgetWithText(OutlinedButton, 'Rời nhà'), findsOneWidget);
      await _tapText(t, 'Rời nhà');

      expect(find.text('Chọn người quản lý nhà thay bạn'), findsOneWidget);
      // Ưu tiên member trước senior trong danh sách chọn.
      final yMember = t.getTopLeft(find.text('Bình Thành Viên')).dy;
      final ySenior = t.getTopLeft(find.text('Cụ Cao Tuổi')).dy;
      expect(yMember, lessThan(ySenior));
      expect(find.text('Thành viên'), findsWidgets);
      expect(find.text('Cần chăm sóc / Chỉ xem'), findsOneWidget);

      // Đóng sheet không chọn -> vẫn ở lại nhà.
      Navigator.of(t.element(find.text('Chọn người quản lý nhà thay bạn'))).pop();
      await _pumpSettle(t);
      expect(a.state.isCloudBound, isTrue);
      expect(a.state.cloudFamilyId, fid);

      // Mở lại, chọn Bình Thành Viên -> xác nhận trao quyền -> rời nhà.
      await _tapText(t, 'Rời nhà');
      await _tapText(t, 'Bình Thành Viên');
      expect(
        find.text('Trao quyền quản lý cho Bình Thành Viên và rời nhà?'),
        findsOneWidget,
      );
      await _tapText(t, 'Trao quyền và rời');
      await _pumpSettle(
        t,
        until: () => find
            .text('Đã trao quyền quản lý cho Bình Thành Viên và rời nhà.')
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
      await t.pumpWidget(await hostSection(a, const ClanCloudSection()));
      await _pumpSettle(t);

      expect(find.widgetWithText(OutlinedButton, 'Rời dòng họ'), findsOneWidget);
      await _tapText(t, 'Rời dòng họ');
      expect(find.text('Chọn người quản lý họ thay bạn'), findsOneWidget);

      final yClanMem = t.getTopLeft(find.text('Bình Thành Viên')).dy;
      final yClanViewer = t.getTopLeft(find.text('Cụ Cao Tuổi')).dy;
      expect(yClanMem, lessThan(yClanViewer));
      expect(find.text('Thành viên họ'), findsWidgets);
      expect(find.text('Chỉ xem'), findsWidgets);

      // Đóng không chọn -> giữ nguyên họ.
      Navigator.of(t.element(find.text('Chọn người quản lý họ thay bạn'))).pop();
      await _pumpSettle(t);
      expect(a.state.isClanCloudBound, isTrue);

      // Chọn và trao quyền rời dòng họ.
      await _tapText(t, 'Rời dòng họ');
      await _tapText(t, 'Bình Thành Viên');
      expect(
        find.text('Trao quyền quản lý cho Bình Thành Viên và rời dòng họ?'),
        findsOneWidget,
      );
      await _tapText(t, 'Trao quyền và rời');
      await _pumpSettle(
        t,
        until: () => find
            .text('Đã trao quyền quản lý cho Bình Thành Viên và rời dòng họ.')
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
      await t.pumpWidget(await hostSection(a, const AccountSyncSection()));
      await _pumpSettle(t);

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
      await t.pumpWidget(await hostSection(a, const ClanCloudSection()));
      await _pumpSettle(t);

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

      await t.pumpWidget(await hostSection(a, const AccountSyncSection()));
      await _pumpSettle(t);
      await _tapText(t, 'Rời nhà');
      expect(find.text('Chọn người quản lý nhà thay bạn'), findsNothing);
      expect(find.text('Rời nhà?'), findsOneWidget);
      await t.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Rời nhà'),
      ));
      await _pumpSettle(t, until: () => !a.state.isCloudBound);

      await t.pumpWidget(await hostSection(a, const ClanCloudSection()));
      await _pumpSettle(t);
      await _tapText(t, 'Rời dòng họ');
      expect(find.text('Chọn người quản lý họ thay bạn'), findsNothing);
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

      await t.pumpWidget(
        await hostSection(a, const AccountSyncSection(), senior: true),
      );
      await _pumpSettle(t);
      _expectSingleLineFitted(t, 'Xoá nhà');
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);

      await _tapText(t, 'Xoá nhà');
      expect(find.text('Xoá nhà?'), findsOneWidget);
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

      await t.pumpWidget(
        await hostSection(a, const ClanCloudSection(), senior: true),
      );
      await _pumpSettle(t);
      _expectSingleLineFitted(t, 'Xoá họ');
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);

      await _tapText(t, 'Xoá họ');
      expect(find.text('Xoá họ?'), findsOneWidget);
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

      await t.pumpWidget(
        await hostSection(a, const AccountSyncSection(), senior: true),
      );
      await _pumpSettle(t);
      _expectSingleLineFitted(t, 'Rời nhà');
      expect(t.takeException(), isNull);

      await _tapText(t, 'Rời nhà');
      expect(find.text('Chọn người quản lý nhà thay bạn'), findsOneWidget);
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);
      await _tapText(t, 'Cháu Đích Tôn B');
      expect(find.text('Trao quyền và rời'), findsOneWidget);
      _expectSingleLineFitted(t, 'Trao quyền và rời');
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);
      await _tapText(t, 'Huỷ');

      await t.pumpWidget(
        await hostSection(a, const ClanCloudSection(), senior: true),
      );
      await _pumpSettle(t);
      _expectSingleLineFitted(t, 'Rời dòng họ');
      expect(t.takeException(), isNull);

      await _tapText(t, 'Rời dòng họ');
      expect(find.text('Chọn người quản lý họ thay bạn'), findsOneWidget);
      _expectNoEmojiInTree(t);
      expect(t.takeException(), isNull);
      await _tapText(t, 'Cháu Đích Tôn B');
      expect(find.text('Trao quyền và rời'), findsOneWidget);
      _expectSingleLineFitted(t, 'Trao quyền và rời');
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
      await t.pumpWidget(await hostSection(a, const AccountSyncSection()));
      await _pumpSettle(t);
      expect(find.widgetWithText(OutlinedButton, 'Rời nhà'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Xoá nhà'), findsNothing);

      await _await(t, b.cloud.family.leaveFamily());
      await _pumpSettle(t);
      expect(find.widgetWithText(OutlinedButton, 'Xoá nhà'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Rời nhà'), findsNothing);

      // 2. Khi sync tạm dừng (membersListenable == null) ở ClanCloudSection:
      // nút hiện Rời dòng họ, bấm vẫn tải tươi server và chuyển sang Xoá họ.
      await _await(t, b.cloud.clan!.leaveClan());
      await _await(t, a.cloud.clanSync!.stop());
      expect(a.cloud.clanSync!.cloudMembers, isNull);

      await t.pumpWidget(await hostSection(a, const ClanCloudSection()));
      await _pumpSettle(t);
      expect(find.widgetWithText(OutlinedButton, 'Rời dòng họ'), findsOneWidget);

      await _tapText(t, 'Rời dòng họ');
      expect(find.text('Xoá họ?'), findsOneWidget);
      await _tapText(t, 'Huỷ');

      await _await(t, a.dispose());
      await _await(t, b.dispose());
    });
  });
}
