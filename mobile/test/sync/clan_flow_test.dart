import 'dart:async';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_clan_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/invite_redeem_client.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/hub/presentation/clan_start.dart';
import 'package:family_hub/features/hub/presentation/space_hub_screen.dart';
import 'package:family_hub/features/inbox/presentation/inbox_hub_screen.dart';
import 'package:family_hub/features/onboarding/presentation/account_identity_sheets.dart';
import 'package:family_hub/features/onboarding/presentation/onboarding_screen.dart';
import 'package:family_hub/features/settings/presentation/account_sync_section.dart';
import 'package:family_hub/features/settings/presentation/clan_cloud_section.dart';
import 'package:family_hub/features/settings/presentation/clan_roles.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/features/settings/presentation/space_leave_page.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/tap_back.dart';

class _Clock {
  DateTime now = DateTime.utc(2026, 12, 5, 9);
  DateTime call() => now;
}

class _ScriptedClanInviteClient implements InviteRedeemClient {
  @override
  Future<FamilyInvitePreview> previewFamilyInvite({
    required AuthUser user,
    required String code,
  }) async =>
      const FamilyInvitePreview(status: InvitePreviewStatus.notFound);

  Future<ClanInviteRedeemResponse> Function()? onRedeemClan;

  @override
  Future<FamilyInviteRedeemResponse> redeemFamilyInvite({
    required AuthUser user,
    required String code,
    required String fallbackPersonId,
    required String displayName,
  }) =>
      throw UnimplementedError();

  @override
  Future<ClanInviteRedeemResponse> redeemClanInvite({
    required AuthUser user,
    required String code,
    required String fallbackPersonId,
    required String displayName,
  }) =>
      onRedeemClan!();

  @override
  Future<SeniorInviteRedeemResponse> redeemSeniorInvite({
    required String code,
  }) =>
      throw UnimplementedError();
}

class _Device {
  _Device(
    this.backend,
    this.id,
    this.clock, {
    FakeAuthService? auth,
    InviteRedeemClient? inviteClient,
  })  : auth = auth ?? FakeAuthService(),
        _inviteClient = inviteClient;

  final MemoryBackend backend;
  final String id;
  final _Clock clock;
  final FakeAuthService auth;
  final InviteRedeemClient? _inviteClient;
  final store = MemoryKeyValueStore();
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine sync;
  late SyncEngine clanSync;
  late CloudFamilyService family;
  late CloudClanService clan;

  void fresh() {
    state = FamilyHubState(storage: store);
    _wire();
  }

  void withLocalBook({String? fullName, String? familyName}) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: fullName ?? 'Người $id',
      familyName: familyName ?? 'Nhà $id',
    );
    _wire();
  }

  void _wire() {
    remote = MemoryRemoteStore.client(backend, id);
    sync = SyncEngine(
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
      ),
    );
    final inviteClient = _inviteClient ??
        MemoryInviteRedeemClient(
          remote: remote,
          now: clock.call,
          deviceId: id,
        );
    family = CloudFamilyService(
      remote: remote,
      state: state,
      sync: sync,
      inviteClient: inviteClient,
      now: clock.call,
    );
    clan = CloudClanService(
      remote: remote,
      state: state,
      clanSync: clanSync,
      inviteClient: inviteClient,
      now: clock.call,
    );
  }

  CloudServices get services => CloudServices(
        auth: auth,
        family: family,
        sync: sync,
        clan: clan,
        clanSync: clanSync,
      );
}

Future<void> _settle(WidgetTester t, {bool Function()? until}) async {
  for (var i = 0; i < 40 && !(until?.call() ?? false); i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 50));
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
  await _settle(t, until: () => done);
  if (!done) fail('Chờ quá lâu');
  if (error != null) throw error!;
  return value;
}

Future<void> _stop(WidgetTester t, _Device d) async {
  await _await(t, d.clanSync.stop());
  await _await(t, d.sync.stop());
  d.state.dispose();
}

Future<void> _tapText(WidgetTester t, String text) async {
  final f = find.text(text).last;
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await _settle(t);
}

Future<void> _pumpApp(
  WidgetTester t,
  _Device d, {
  Size size = const Size(800, 1600),
  double textScale = 1.0,
}) async {
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(textScale),
      ),
      child: FamilyHubApp(initialState: d.state, cloud: d.services),
    ),
  );
  await _settle(t);
}

Future<void> _pumpSettingsClanTab(
  WidgetTester t,
  _Device d, {
  Size size = const Size(800, 1600),
  double textScale = 1.0,
  bool senior = false,
}) async {
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(
    CloudScope(
      services: d.services,
      child: FamilyHubScope(
        state: d.state,
        child: MaterialApp(
          theme: senior ? AppTheme.seniorTheme : AppTheme.lightTheme,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            );
          },
          home: const SettingsScreen(
            initialTab: 2,
            initialSpace: AppSpace.clan,
          ),
        ),
      ),
    ),
  );
  await _settle(t);
}

Future<void> _openSettingsClanTabFromApp(WidgetTester t) async {
  await t.tap(find.byTooltip('Cài đặt'));
  await _settle(t);
  await _tapText(t, 'Không gian');
  await _tapText(t, 'Dòng họ');
}

/// Cuộn danh sách Cài đặt đang mở xuống tận cùng (ListView dựng lười).
ScrollPosition _settingsScrollPosition(WidgetTester t) {
  final scrollable = find
      .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
      .first;
  return t.state<ScrollableState>(scrollable).position;
}

Future<void> _scrollSettingsToStart(WidgetTester t) async {
  _settingsScrollPosition(t).jumpTo(0);
  await t.pumpAndSettle();
}

Future<void> _scrollSettingsToEnd(WidgetTester t) async {
  final position = _settingsScrollPosition(t);
  for (var i = 0; i < 20; i++) {
    position.jumpTo(position.maxScrollExtent);
    await t.pumpAndSettle();
    if (position.pixels >= position.maxScrollExtent) break;
  }
}

/// Cuối Không gian > Dòng họ: dòng chữ "Rời hoặc xoá dòng họ" mở trang riêng.
Future<void> _openClanLeavePageFromSettings(WidgetTester t) async {
  await _scrollSettingsToEnd(t);
  final link = find.text('Rời hoặc xoá dòng họ');
  expect(link, findsOneWidget);
  final linkText = t.widget<Text>(link);
  expect(linkText.maxLines, 1);
  expect(linkText.softWrap, isFalse);
  await _tapText(t, 'Rời hoặc xoá dòng họ');
  expect(find.byType(SpaceLeavePage), findsOneWidget);
}

void _expectSingleLineButton(WidgetTester t, String label) {
  final finder = find.text(label);
  expect(finder, findsOneWidget, reason: 'Missing button "$label"');
  final textWidget = t.widget<Text>(finder);
  expect(textWidget.maxLines, 1, reason: '"$label" maxLines');
  expect(textWidget.softWrap, isFalse, reason: '"$label" softWrap');
  expect(
    find.ancestor(of: finder, matching: find.byType(FittedBox)),
    findsOneWidget,
    reason: '"$label" FittedBox',
  );
}

void main() {
  testWidgets(
      '1. Lập họ từ Cài đặt -> Không gian -> Dòng họ: tạo trên máy rồi bấm "Lập dòng họ trên mạng"',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final a = _Device(backend, 'A', clock)..withLocalBook(fullName: 'Lê An');
    await _await(t, a.auth.signInWithGoogle());
    a.state.createClan(name: 'Họ Lê làng Đông', side: 'noi');
    addTearDown(() => _stop(t, a));

    await _pumpSettingsClanTab(t, a);
    expect(find.byType(ClanCloudSection), findsOneWidget);
    expect(find.text('Dòng họ trên mạng'), findsOneWidget);
    expect(find.text('Lập dòng họ trên mạng'), findsOneWidget);

    await _tapText(t, 'Lập dòng họ trên mạng');

    expect(a.state.isClanCloudBound, isTrue);
    final cid = a.state.cloudClanId!;
    final check = MemoryRemoteStore.client(backend, 'check');
    final serverClan = await _await(t, check.getDoc('clans', cid));
    expect(serverClan, isNotNull);
    expect(serverClan!['name'], 'Họ Lê làng Đông');
    expect(find.text('Họ Lê làng Đông'), findsWidgets);
    expect(find.text('Quản trị'), findsWidgets);
    expect(find.textContaining('Đã cập nhật'), findsOneWidget);
    expect(find.text('Tạo mã mời họ'), findsOneWidget);
    // Nút Xoá họ không còn trong ClanCloudSection, chỉ ở trang riêng.
    expect(find.text('Xoá họ'), findsNothing);
    await _openClanLeavePageFromSettings(t);
    expect(find.widgetWithText(OutlinedButton, 'Xoá họ'), findsOneWidget);
  });

  testWidgets(
      '2. ClanStartPanel "Tạo dòng họ mới" khi đã đăng nhập đẩy lên máy chủ luôn',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final a = _Device(backend, 'A', clock)..withLocalBook(fullName: 'Lê An');
    await _await(t, a.auth.signInWithGoogle());
    addTearDown(() => _stop(t, a));

    await _pumpApp(t, a);
    await _openSettingsClanTabFromApp(t);

    expect(find.text('Đăng nhập để dùng dòng họ trên mạng'), findsNothing);
    expect(find.text('Lập dòng họ trên mạng'), findsNothing);
    expect(find.text('Vào họ bằng mã mời'), findsOneWidget);

    await _tapText(t, 'Tạo dòng họ mới');
    await t.enterText(
      find.widgetWithText(TextField, 'Tên dòng họ'),
      'Họ Nguyễn Hữu',
    );
    await _tapText(t, 'Tạo');

    expect(a.state.hasClan, isTrue);
    expect(a.state.isClanCloudBound, isTrue);
    final cid = a.state.cloudClanId!;
    final check = MemoryRemoteStore.client(backend, 'check');
    expect(await _await(t, check.getDoc('clans', cid)), isNotNull);
  });

  testWidgets(
      '3. Vào họ bằng mã: mã sai, hết hạn, hết lượt, mã hợp lệ và đã là thành viên',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final aAuth = FakeAuthService(
      fakeGoogleEmail: 'admin@example.com',
      fakeGoogleName: 'Quản Trị A',
    );
    final a = _Device(backend, 'A', clock, auth: aAuth)
      ..withLocalBook(fullName: 'Quản Trị A');
    final ua = await _await(t, a.auth.signInWithGoogle());
    a.state.createClan(name: 'Họ Trần');
    await _await(t, a.clan.createClan(ua));
    final expiredCode = await _await(
      t,
      a.clan.createClanInvite(ttl: const Duration(hours: 1)),
    );
    final oneUseCode = await _await(
      t,
      a.clan.createClanInvite(maxUses: 1),
    );
    final validCode = await _await(t, a.clan.createClanInvite());
    addTearDown(() => _stop(t, a));

    // Dùng hết 1 lượt của oneUseCode bằng C
    final cAuth = FakeAuthService(
      fakeGoogleEmail: 'c@example.com',
      fakeGoogleName: 'Thành Viên C',
    );
    await _await(t, cAuth.registerWithEmail('c1@example.com', 'secret1', displayName: 'S1'));
    await _await(t, cAuth.signOut());
    final c = _Device(backend, 'C', clock, auth: cAuth)
      ..withLocalBook(fullName: 'Thành Viên C');
    final uc = await _await(t, c.auth.signInWithGoogle());
    await _await(t, c.clan.joinClanWithCode(uc, oneUseCode));
    addTearDown(() => _stop(t, c));

    // Đẩy thời gian lên 2 giờ sau để expiredCode hết hạn (validCode 14 ngày vẫn còn)
    clock.now = clock.now.add(const Duration(hours: 2));

    // B chưa đăng nhập -> hiện nút "Đăng nhập để đồng bộ dòng họ"
    final bAuth = FakeAuthService(
      fakeGoogleEmail: 'b@example.com',
      fakeGoogleName: 'Thành Viên B',
    );
    await _await(t, bAuth.registerWithEmail('b1@example.com', 'secret1', displayName: 'S2'));
    await _await(t, bAuth.registerWithEmail('b2@example.com', 'secret1', displayName: 'S3'));
    await _await(t, bAuth.signOut());
    final b = _Device(backend, 'B', clock, auth: bAuth)
      ..withLocalBook(fullName: 'Thành Viên B');
    addTearDown(() => _stop(t, b));

    await _pumpSettingsClanTab(t, b);
    expect(find.text('Đăng nhập để dùng dòng họ trên mạng'), findsOneWidget);
    await _tapText(t, 'Đăng nhập để dùng dòng họ trên mạng');
    await _tapText(t, 'Tiếp tục với Google');

    expect(find.text('Vào họ bằng mã mời'), findsOneWidget);
    await _tapText(t, 'Vào họ bằng mã mời');

    // Mã sai
    await t.enterText(find.widgetWithText(TextField, 'Mã mời'), 'ZZZZZZ');
    await _tapText(t, 'Vào họ');
    expect(find.text('Không có mã này. Kiểm tra lại.'), findsOneWidget);
    expect(b.state.isClanCloudBound, isFalse);

    // Mã hết hạn
    await t.enterText(find.widgetWithText(TextField, 'Mã mời'), expiredCode);
    await _tapText(t, 'Vào họ');
    expect(find.text('Mã đã hết hạn. Xin người mời mã mới.'), findsOneWidget);

    // Mã hết lượt
    await t.enterText(find.widgetWithText(TextField, 'Mã mời'), oneUseCode);
    await _tapText(t, 'Vào họ');
    expect(find.text('Mã đã dùng hết lượt.'), findsOneWidget);

    // Mã đúng
    await t.enterText(find.widgetWithText(TextField, 'Mã mời'), validCode.toLowerCase());
    await _tapText(t, 'Vào họ');
    expect(b.state.isClanCloudBound, isTrue);
    expect(b.state.cloudClanId, a.state.cloudClanId);
    expect(find.text('Thành viên họ'), findsWidgets);

    // Thành viên không thấy nút tạo mã mời họ
    expect(find.text('Tạo mã mời họ'), findsNothing);
    expect(find.text('Rời dòng họ'), findsNothing);
    await _openClanLeavePageFromSettings(t);
    expect(find.widgetWithText(OutlinedButton, 'Rời dòng họ'), findsOneWidget);
    expect(find.text('Xoá họ'), findsNothing);
    await t.tapBack();
    await _settle(t);

    // Nếu vào lại bằng mã của họ khi chưa gắn máy (alreadyMember)
    await _await(t, b.clanSync.stop());
    b.state.clearClanData();
    b.state.unbindCloudClanIdentity();
    await _settle(t);
    await _tapText(t, 'Vào họ bằng mã mời');
    await t.enterText(find.widgetWithText(TextField, 'Mã mời'), validCode);
    await _tapText(t, 'Vào họ');
    expect(find.text('Bạn đã ở trong họ này.'), findsOneWidget);
    expect(b.state.isClanCloudBound, isTrue);
  });

  testWidgets(
      '4. Tạo mã mời họ (chọn Thành viên họ / Chỉ xem), hiện nhiệm vụ và báo lỗi khi không có quyền',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final a = _Device(backend, 'A', clock)..withLocalBook(fullName: 'Quản Trị A');
    final ua = await _await(t, a.auth.signInWithGoogle());
    a.state.createClan(name: 'Họ Vũ');
    final cid = await _await(t, a.clan.createClan(ua));
    await _await(t, a.clan.setMemberDuties(ua.uid, ['treasurer', 'secretary']));
    addTearDown(() => _stop(t, a));

    await _pumpSettingsClanTab(t, a);
    await _settle(t);
    expect(find.textContaining('Thủ quỹ'), findsWidgets);
    expect(find.textContaining('Thư ký gia phả'), findsWidgets);

    // Chọn "Chỉ xem" rồi tạo mã mời
    await _tapText(t, 'Chỉ xem');
    await _tapText(t, 'Tạo mã mời họ');

    final codeFinder = find.byKey(const ValueKey('clan_invite_code'));
    expect(codeFinder, findsOneWidget);
    final code = (t.widget<Text>(codeFinder).data)!;
    expect(code, hasLength(6));
    expect(find.textContaining('Hạn dùng'), findsOneWidget);
    final inviteDoc = await _await(t, a.remote.getDoc('clanInvites', code));
    expect(inviteDoc?['presetLevel'], 'viewer');

    // Lỗi quyền từ server -> hiện câu báo quyền
    a.clanSync.reportLateError(const RemotePermissionException('denied'));
    await _settle(t);
    expect(
      find.text('Bạn chưa có quyền sửa mục này. Thay đổi chỉ nằm trên máy.'),
      findsOneWidget,
    );
    expect(find.text('Thử lại'), findsOneWidget);

    // Lỗi thường (không phải quyền) -> hiện "Đồng bộ lỗi, thử lại"
    a.clanSync.reportLateError(StateError('boom'));
    await _settle(t);
    expect(find.text('Chưa cập nhật được, thử lại'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);

    // Đang chờ mạng (offline) -> hiện "Chưa có mạng, sẽ gửi khi có mạng" + "Thử lại"
    a.clanSync.reportQueued();
    await _settle(t);
    expect(find.text('Chưa có mạng, sẽ gửi khi có mạng'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
    a.clanSync.reportLateDone();
    await _settle(t);

    // Biên tập viên chi (manager) cũng thấy nút "Tạo mã mời họ" và tạo được mã
    final mgrAuth = FakeAuthService(fakeGoogleEmail: 'mgr@example.com');
    await _await(
        t, mgrAuth.registerWithEmail('m1@example.com', 'secret1', displayName: 'M'));
    await _await(t, mgrAuth.signOut());
    final mgr = _Device(backend, 'MGR', clock, auth: mgrAuth)
      ..withLocalBook(fullName: 'Biên Tập M');
    final uMgr = await _await(t, mgr.auth.signInWithGoogle());
    await _await(t, mgr.clan.joinClanWithCode(uMgr, code));
    await _await(t, a.clan.setMemberLevel(uMgr.uid, 'manager', branchKey: 'Chi 2'));
    addTearDown(() => _stop(t, mgr));
    await _settle(t);

    await _pumpSettingsClanTab(t, mgr);
    expect(find.text('Phụ trách chi'), findsWidgets);
    expect(find.text('Tạo mã mời họ'), findsOneWidget);
    await _tapText(t, 'Tạo mã mời họ');
    expect(find.byKey(const ValueKey('clan_invite_code')), findsOneWidget);
    expect(cid, isNotEmpty);
  });

  testWidgets(
      '5. Rời dòng họ giữ nhà, giữ Cá nhân, hỏi xác nhận và nút viền đỏ',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final aAuth = FakeAuthService(fakeGoogleEmail: 'a@example.com');
    final a = _Device(backend, 'A', clock, auth: aAuth)
      ..withLocalBook(fullName: 'Quản Trị A');
    final ua = await _await(t, a.auth.signInWithGoogle());
    a.state.createClan(name: 'Họ Phạm');
    final cid = await _await(t, a.clan.createClan(ua));
    final code = await _await(t, a.clan.createClanInvite());
    addTearDown(() => _stop(t, a));

    final bAuth = FakeAuthService(fakeGoogleEmail: 'b@example.com');
    await _await(t, bAuth.registerWithEmail('s@example.com', 'secret1', displayName: 'S'));
    await _await(t, bAuth.signOut());
    final b = _Device(backend, 'B', clock, auth: bAuth)
      ..withLocalBook(fullName: 'Bình', familyName: 'Nhà Bình');
    final ub = await _await(t, b.auth.signInWithGoogle());
    final fid = await _await(t, b.family.createFamily(ub));
    await _await(t, b.clan.joinClanWithCode(ub, code));
    b.state.addTask(const HouseholdTask(
      id: 't_fam_keep',
      title: 'Việc nhà giữ nguyên',
      assignee: '',
      dueDate: '',
      spaceOwner: AppSpace.family,
    ));
    b.state.addTask(const HouseholdTask(
      id: 't_clan_drop',
      title: 'Việc họ bị xoá',
      assignee: '',
      dueDate: '',
      spaceOwner: AppSpace.clan,
    ));
    b.state.addSharedNote('Ghi chú cá nhân', 'Nội dung riêng', spaceOwner: 'PERSONAL');
    addTearDown(() => _stop(t, b));

    await _pumpSettingsClanTab(t, b);
    await _openClanLeavePageFromSettings(t);

    final leaveFinder = find.widgetWithText(OutlinedButton, 'Rời dòng họ');
    expect(leaveFinder, findsOneWidget);
    final leaveBtn = t.widget<OutlinedButton>(leaveFinder);
    expect(
      leaveBtn.style?.side?.resolve({})?.color,
      AppTheme.loveRose.withValues(alpha: 0.45),
    );

    await _tapText(t, 'Rời dòng họ');
    expect(find.text('Rời dòng họ?'), findsOneWidget);
    expect(
      find.text(
        'Dữ liệu dòng họ trên máy này sẽ được xoá. Gia đình và mục Cá nhân giữ nguyên.',
      ),
      findsOneWidget,
    );

    await t.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Rời dòng họ'),
    ));
    await _settle(t);

    expect(find.text('Đã rời dòng họ.'), findsOneWidget);
    // Rời/xoá xong thì trang tự đóng, về lại Không gian.
    expect(find.byType(SpaceLeavePage), findsNothing);
    await _settle(t);
    expect(b.state.isClanCloudBound, isFalse);
    expect(b.state.hasClan, isFalse);
    expect(b.state.isCloudBound, isTrue);
    expect(b.state.cloudFamilyId, fid);
    expect(b.state.tasks.map((x) => x.id), ['t_fam_keep']);
    expect(b.state.sharedNotes.map((n) => n.title), ['Ghi chú cá nhân']);
    expect(find.text('Bạn chưa vào dòng họ nào.'), findsOneWidget);
    await _scrollSettingsToEnd(t);
    expect(find.text('Rời hoặc xoá dòng họ'), findsNothing);
    expect(await _await(t, b.remote.getDoc('clans/$cid/members', ub.uid)), isNull);
    final userDoc = await _await(t, b.remote.getDoc('users', ub.uid));
    expect(userDoc?['familyId'], fid);
    expect(userDoc?['clanId'], isNull);
  });

  testWidgets(
      '6. Chỉ gắn họ trên AccountSyncSection (còn phiên & hết phiên), SpaceHubScreen và OnboardingScreen._explore',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final d = _Device(backend, 'A', clock)..withLocalBook(fullName: 'Hùng');
    final u = await _await(t, d.auth.signInWithGoogle());
    d.state.createClan(name: 'Họ Hoàng');
    final cid = await _await(t, d.clan.createClan(u));
    addTearDown(() => _stop(t, d));

    expect(d.state.isCloudBound, isFalse);
    expect(d.state.isClanCloudBound, isTrue);
    expect(d.state.isAnyCloudBound, isTrue);

    // 6a. Còn phiên: AccountSyncSection hiện tên họ, nút "Vào nhà gia đình" và "Đăng xuất"
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      CloudScope(
        services: d.services,
        child: FamilyHubScope(
          state: d.state,
          child: MaterialApp(
            key: const ValueKey('t6a'),
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: SingleChildScrollView(child: AccountSyncSection()),
            ),
          ),
        ),
      ),
    );
    await _settle(t);
    expect(find.textContaining('Họ Hoàng'), findsOneWidget);
    expect(find.text('Vào nhà gia đình'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Đăng xuất'), findsOneWidget);
    expect(find.text('Đăng nhập'), findsNothing);
    // Thẻ tài khoản không còn nút rời / xoá họ hay mời người.
    expect(find.text('Rời dòng họ'), findsNothing);
    expect(find.text('Xoá họ'), findsNothing);
    expect(find.text('Tạo mã mời'), findsNothing);

    // 6b. Hết phiên (user == null, kể cả khi cloudSessionExpired vẫn false):
    // hiện "Đăng nhập lại" & "Đăng xuất", không hiện "Đăng nhập"
    await _await(t, d.auth.signOut());
    await _await(t, d.clanSync.stop());
    await _settle(t);
    expect(find.text('Bạn cần đăng nhập lại'), findsOneWidget);
    expect(find.text('Đăng nhập lại'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Đăng xuất'), findsOneWidget);
    expect(find.text('Đăng nhập'), findsNothing);

    // Khi cloudSessionExpired = true trên Không gian > Dòng họ: ẩn Tạo mã mời
    // họ, dòng Rời hoặc xoá dòng họ, Thử lại
    d.state.setCloudSessionExpired(true);
    await _pumpSettingsClanTab(t, d);
    expect(find.text('Bạn cần đăng nhập lại'), findsOneWidget);
    expect(find.text('Đăng nhập lại'), findsOneWidget);
    expect(find.text('Tạo mã mời họ'), findsNothing);
    expect(find.text('Rời dòng họ'), findsNothing);
    expect(find.text('Xoá họ'), findsNothing);
    expect(find.text('Thử lại'), findsNothing);
    await _scrollSettingsToEnd(t);
    expect(find.text('Rời hoặc xoá dòng họ'), findsNothing);
    await _scrollSettingsToStart(t);

    // Đăng nhập lại -> bật lại clanSync (và cả family sync nếu có nhà)
    await _tapText(t, 'Đăng nhập lại');
    await _tapText(t, 'Tiếp tục với Google');
    expect(d.state.cloudSessionExpired, isFalse);
    expect(d.clanSync.status.value, isNot(SyncStatus.off));

    // Khi có cả nhà lẫn họ và hết phiên -> Đăng nhập lại khởi động lại cả sync và clanSync
    final uNow = d.auth.currentUser!;
    await _await(t, d.family.createFamily(uNow));
    await _await(t, d.auth.signOut());
    await _await(t, d.sync.stop());
    await _await(t, d.clanSync.stop());
    d.state.setCloudSessionExpired(true);
    await _settle(t);
    await _tapText(t, 'Đăng nhập lại');
    await _tapText(t, 'Tiếp tục với Google');
    expect(d.sync.status.value, isNot(SyncStatus.off));
    expect(d.clanSync.status.value, isNot(SyncStatus.off));

    // 6c. SpaceHubScreen Personal tab khi chỉ gắn họ & user == null vẫn hiện "Tài khoản"
    await _await(
      t,
      d.family.deleteFamily(
        confirmName: d.state.spaceSettings(AppSpace.family).name,
      ),
    );
    await _await(t, d.auth.signOut());
    d.state.setSpace(AppSpace.personal);
    await t.pumpWidget(
      CloudScope(
        services: d.services,
        child: FamilyHubScope(
          state: d.state,
          child: MaterialApp(
            key: const ValueKey('t6c'),
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: SpaceHubScreen()),
          ),
        ),
      ),
    );
    await _settle(t);
    expect(find.text('Tài khoản'), findsOneWidget);
    expect(find.text('Đăng nhập'), findsNothing);

    // 6d. OnboardingScreen._explore chặn khi chỉ gắn họ (isAnyCloudBound)
    await t.pumpWidget(
      CloudScope(
        services: d.services,
        child: FamilyHubScope(
          state: d.state,
          child: MaterialApp(
            key: const ValueKey('t6d'),
            theme: AppTheme.lightTheme,
            home: const OnboardingScreen(),
          ),
        ),
      ),
    );
    await _settle(t);
    await _tapText(t, 'Dùng thử với dữ liệu mẫu');
    expect(d.state.isExploreMode, isFalse);
    expect(find.text('Đăng xuất trước khi dùng dữ liệu mẫu.'), findsOneWidget);

    // 6e. CloudServices.signOutAndClear xoá shadow/memberName của họ TRƯỚC khi clearAllAccountData
    await _await(t, d.auth.signInWithGoogle());
    await d.store.writeJson('sync_shadow_$cid', {'dummy': 1});
    await d.store.writeJson('sync_member_name_$cid', {'name': 'Hùng'});
    await _await(t, d.services.signOutAndClear());
    expect(await d.store.readJson('sync_shadow_$cid'), isNull);
    expect(await d.store.readJson('sync_member_name_$cid'), isNull);
    expect(d.state.needsOnboarding, isTrue);
    expect(d.state.isClanCloudBound, isFalse);
  });

  testWidgets(
      '7. Đang Dùng thử bị chặn lập/vào họ ở ClanCloudSection, ClanStartPanel, showRedeemInviteSheet và SettingsScreen._blockSampleWhileCloud',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final d = _Device(backend, 'A', clock)..fresh();
    await _await(t, d.state.enterExploreMode());
    addTearDown(() => _stop(t, d));

    // ClanCloudSection ở Dùng thử: không có nút lập/vào họ server, có nút Thoát dùng thử
    await _pumpSettingsClanTab(t, d);
    expect(find.textContaining('Đang ở bản Dùng thử.'), findsOneWidget);
    expect(find.text('Lập dòng họ trên mạng'), findsNothing);
    expect(find.text('Vào họ bằng mã mời'), findsNothing);
    expect(find.text('Thoát dùng thử'), findsOneWidget);

    // ClanStartPanel ở Dùng thử: chạm nút -> hỏi Thoát dùng thử?
    await t.pumpWidget(
      CloudScope(
        services: d.services,
        child: FamilyHubScope(
          state: d.state,
          child: const MaterialApp(home: Scaffold(body: ClanStartPanel())),
        ),
      ),
    );
    await _settle(t);
    await _tapText(t, 'Vào dòng họ đã có');
    expect(find.text('Thoát dùng thử?'), findsOneWidget);
    await _tapText(t, 'Huỷ');

    await _tapText(t, 'Tạo dòng họ mới');
    expect(find.text('Thoát dùng thử?'), findsOneWidget);
    await _tapText(t, 'Huỷ');

    // Gọi trực tiếp showRedeemInviteSheet ở Dùng thử -> hỏi Thoát dùng thử?
    await t.pumpWidget(
      CloudScope(
        services: d.services,
        child: FamilyHubScope(
          state: d.state,
          child: MaterialApp(
            key: const ValueKey('t7_redeem'),
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (ctx) => FilledButton(
                  onPressed: () => showRedeemInviteSheet(ctx, d.state),
                  child: const Text('Nhập mã khi dùng thử'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(t);
    await _tapText(t, 'Nhập mã khi dùng thử');
    expect(find.text('Thoát dùng thử?'), findsOneWidget);
    await _tapText(t, 'Huỷ');

    // _blockSampleWhileCloud chặn Khôi phục khi chỉ gắn họ
    final d2 = _Device(backend, 'B', clock)..withLocalBook(fullName: 'B');
    final u2 = await _await(t, d2.auth.signInWithGoogle());
    d2.state.createClan(name: 'Họ Đỗ');
    await _await(t, d2.clan.createClan(u2));
    addTearDown(() => _stop(t, d2));

    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      CloudScope(
        services: d2.services,
        child: FamilyHubScope(
          state: d2.state,
          child: const MaterialApp(home: SettingsScreen(initialTab: 0)),
        ),
      ),
    );
    await _settle(t);
    await t.dragUntilVisible(
      find.text('Khôi phục'),
      find.byType(ListView).first,
      const Offset(0, -300),
    );
    await _tapText(t, 'Khôi phục');
    expect(find.text('Đăng xuất trước khi khôi phục bản sao lưu.'), findsOneWidget);
  });

  testWidgets(
      '8. showRedeemInviteSheet xử lý mã cloud họ 6 ký tự lẫn mã cục bộ CL-XXXX',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final aAuth = FakeAuthService(fakeGoogleEmail: 'a@example.com');
    final a = _Device(backend, 'A', clock, auth: aAuth)
      ..withLocalBook(fullName: 'Quản Trị A');
    final ua = await _await(t, a.auth.signInWithGoogle());
    a.state.createClan(name: 'Họ Lý');
    await _await(t, a.clan.createClan(ua));
    final cloudCode = await _await(t, a.clan.createClanInvite());
    addTearDown(() => _stop(t, a));

    // 8a. Mã cloud trên ClanStartPanel
    final bAuth = FakeAuthService(fakeGoogleEmail: 'b@example.com');
    await _await(t, bAuth.registerWithEmail('s@example.com', 'secret1', displayName: 'S'));
    await _await(t, bAuth.signOut());
    final b = _Device(backend, 'B', clock, auth: bAuth)
      ..withLocalBook(fullName: 'Lý Bình');
    addTearDown(() => _stop(t, b));

    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      CloudScope(
        services: b.services,
        child: FamilyHubScope(
          state: b.state,
          child: const MaterialApp(home: Scaffold(body: ClanStartPanel())),
        ),
      ),
    );
    await _settle(t);
    await _tapText(t, 'Vào dòng họ đã có');
    await t.enterText(find.widgetWithText(TextField, 'Mã mời'), cloudCode);
    await _tapText(t, 'Vào nhóm');
    // Tự mở đăng nhập khi chưa đăng nhập
    await _tapText(t, 'Tiếp tục với Google');
    expect(b.state.isClanCloudBound, isTrue);
    expect(b.state.cloudClanId, a.state.cloudClanId);

    // 8b. Mã cục bộ CL-XXXX vẫn dùng state.redeemInviteCode
    final local = _Device(backend, 'L', clock)
      ..withLocalBook(fullName: 'Lê Nam');
    local.state.createClan(name: 'Họ Lê Cục Bộ');
    final localInvite = local.state.createSpaceInvite(space: AppSpace.clan)!;
    final cfg = local.state.spaceSettings(AppSpace.clan);
    local.state.updateSpaceSettings(cfg.copyWith(members: const []));
    addTearDown(() => _stop(t, local));

    await t.pumpWidget(
      FamilyHubScope(
        state: local.state,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => FilledButton(
                onPressed: () => showRedeemInviteSheet(ctx, local.state),
                child: const Text('Mở nhập mã'),
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(t);
    await _tapText(t, 'Mở nhập mã');
    await t.enterText(
      find.widgetWithText(TextField, 'Mã mời'),
      localInvite.code,
    );
    await _tapText(t, 'Vào nhóm');
    expect(local.state.spaceSettings(AppSpace.clan).members, isNotEmpty);
    expect(local.state.isClanCloudBound, isFalse);
  });

  testWidgets(
      '9. showSpaceMemberEditor và showClanDutySheet gửi đổi cấp, chi, nhiệm vụ lên CloudClanService',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final aAuth = FakeAuthService(fakeGoogleEmail: 'a@example.com');
    final a = _Device(backend, 'A', clock, auth: aAuth)
      ..withLocalBook(fullName: 'Quản Trị A');
    final ua = await _await(t, a.auth.signInWithGoogle());
    a.state.createClan(name: 'Họ Bùi');
    final cid = await _await(t, a.clan.createClan(ua));
    final code = await _await(t, a.clan.createClanInvite());
    addTearDown(() => _stop(t, a));

    final bAuth = FakeAuthService(fakeGoogleEmail: 'b@example.com');
    await _await(t, bAuth.registerWithEmail('s@example.com', 'secret1', displayName: 'S'));
    await _await(t, bAuth.signOut());
    final b = _Device(backend, 'B', clock, auth: bAuth)
      ..withLocalBook(fullName: 'Bùi Thành');
    final ub = await _await(t, b.auth.signInWithGoogle());
    await _await(t, b.clan.joinClanWithCode(ub, code));
    addTearDown(() => _stop(t, b));
    await _settle(t);

    final memberB = a.state
        .spaceSettings(AppSpace.clan)
        .members
        .firstWhere((m) => m.id == 'cm_${ub.uid}');

    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      CloudScope(
        services: a.services,
        child: FamilyHubScope(
          state: a.state,
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  Builder(
                    builder: (ctx) => FilledButton(
                      onPressed: () => showSpaceMemberEditor(
                        ctx,
                        a.state,
                        AppSpace.clan,
                        existing: memberB,
                      ),
                      child: const Text('Sửa thành viên họ'),
                    ),
                  ),
                  Builder(
                    builder: (ctx) => FilledButton(
                      onPressed: () => showClanDutySheet(
                        ctx,
                        a.state,
                        ClanDuty.scholarship,
                      ),
                      child: const Text('Giao ban khuyến học'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    // 9a. showSpaceMemberEditor đổi cấp -> manager, chi -> Chi 2, nhiệm vụ -> Thủ quỹ
    await _tapText(t, 'Sửa thành viên họ');
    final levelPicker = find.text('Thành viên họ').first;
    await t.ensureVisible(levelPicker);
    await t.pumpAndSettle();
    await t.tap(levelPicker);
    await _settle(t);
    await _tapText(t, 'Phụ trách chi');
    await t.enterText(
      find.widgetWithText(TextField, 'Chi phụ trách'),
      'Chi 2',
    );
    await _tapText(t, 'Thủ quỹ');
    await _tapText(t, 'Lưu');

    final serverB1 = await _await(t, a.remote.getDoc('clans/$cid/members', ub.uid));
    expect(serverB1?['level'], 'manager');
    expect(serverB1?['branchKey'], 'chi 2');
    expect(serverB1?['duties'], ['treasurer']);
    expect(b.state.currentAccessLevel(AppSpace.clan), SpaceAccessLevel.manager);
    expect(b.state.myClanBranch, 'chi 2');
    expect(b.state.hasClanDuty(ClanDuty.treasurer), isTrue);

    // 9a-bis. Chỉ đổi chi mà không đổi cấp -> gọi setMemberBranch; mất mạng -> báo lỗi và giữ nguyên form
    final memberB2 = a.state
        .spaceSettings(AppSpace.clan)
        .members
        .firstWhere((m) => m.id == 'cm_${ub.uid}');
    await _tapText(t, 'Sửa thành viên họ');
    await t.enterText(
      find.widgetWithText(TextField, 'Chi phụ trách'),
      'Chi 3',
    );
    a.remote.offline = true;
    await _tapText(t, 'Lưu');
    expect(find.text(authNetworkMessage), findsOneWidget);
    ScaffoldMessenger.of(t.element(find.text(authNetworkMessage)))
        .hideCurrentSnackBar();
    await _settle(t);
    a.remote.offline = false;
    await _tapText(t, 'Lưu');
    final serverBBranch =
        await _await(t, a.remote.getDoc('clans/$cid/members', ub.uid));
    expect(serverBBranch?['branchKey'], 'chi 3');
    expect(memberB2.id, 'cm_${ub.uid}');

    // 9b. showClanDutySheet giao thêm Ban khuyến học
    await _tapText(t, 'Giao ban khuyến học');
    await _tapText(t, 'Giao cho người khác');
    await _tapText(t, 'Bùi Thành');

    final serverB2 = await _await(t, a.remote.getDoc('clans/$cid/members', ub.uid));
    expect(serverB2?['duties'], containsAll(['treasurer', 'scholarship']));
    expect(b.state.hasClanDuty(ClanDuty.scholarship), isTrue);
  });

  testWidgets(
      '10. Admin duyệt claim họ ở showClaimAndMergeSheet và InboxHubScreen cập nhật personId trên server',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final aAuth = FakeAuthService(fakeGoogleEmail: 'a@example.com');
    final a = _Device(backend, 'A', clock, auth: aAuth)
      ..withLocalBook(fullName: 'Quản Trị A');
    final ua = await _await(t, a.auth.signInWithGoogle());
    a.state.createClan(name: 'Họ Ngô');
    a.state.genealogy.addMember(const ClanMember(
      id: 'p_ngo_target',
      name: 'Ngô Minh',
      relation: 'Cháu',
      branch: 'Chi 1',
      generation: 3,
      phone: '0909888777',
      side: 'PATERNAL',
    ));
    // Mỗi hồ sơ chỉ gắn được cho một tài khoản, nên C nhận hồ sơ khác.
    a.state.genealogy.addMember(const ClanMember(
      id: 'p_ngo_target_2',
      name: 'Ngô Lan',
      relation: 'Cháu',
      branch: 'Chi 1',
      generation: 3,
      side: 'PATERNAL',
    ));
    final cid = await _await(t, a.clan.createClan(ua));
    final code = await _await(t, a.clan.createClanInvite());
    addTearDown(() => _stop(t, a));

    final bAuth = FakeAuthService(fakeGoogleEmail: 'b@example.com');
    await _await(t, bAuth.registerWithEmail('s@example.com', 'secret1', displayName: 'S'));
    await _await(t, bAuth.signOut());
    final b = _Device(backend, 'B', clock, auth: bAuth)
      ..withLocalBook(fullName: 'Ngô Minh');
    b.state.updateUserProfile(b.state.userProfile.copyWith(phone: '0909888777'));
    final ub = await _await(t, b.auth.signInWithGoogle());
    await _await(t, b.clan.joinClanWithCode(ub, code));
    addTearDown(() => _stop(t, b));
    await _settle(t);

    // Duyệt qua showClaimAndMergeSheet
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      CloudScope(
        services: a.services,
        child: FamilyHubScope(
          state: a.state,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => FilledButton(
                  onPressed: () => showClaimAndMergeSheet(ctx, a.state, AppSpace.clan),
                  child: const Text('Duyệt hồ sơ'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(t);
    await _tapText(t, 'Duyệt hồ sơ');
    await _tapText(t, 'Duyệt');

    final serverB = await _await(t, a.remote.getDoc('clans/$cid/members', ub.uid));
    expect(serverB?['personId'], 'p_ngo_target');
    expect(b.state.myClanPersonId, 'p_ngo_target');

    // Duyệt qua InboxHubScreen (tab Duyệt)
    final cAuth = FakeAuthService(fakeGoogleEmail: 'c@example.com');
    await _await(t, cAuth.registerWithEmail('c1@example.com', 's12345', displayName: 'C1'));
    await _await(t, cAuth.registerWithEmail('c2@example.com', 's12345', displayName: 'C2'));
    await _await(t, cAuth.signOut());
    final c = _Device(backend, 'C', clock, auth: cAuth)
      ..withLocalBook(fullName: 'Thành Viên C');
    final uc = await _await(t, c.auth.signInWithGoogle());
    await _await(t, c.clan.joinClanWithCode(uc, code));
    addTearDown(() => _stop(t, c));
    await _settle(t);

    a.state.submitClanClaimRequest(
      targetPersonId: 'p_ngo_target_2',
      targetPersonName: 'Ngô Lan',
      requesterAccountId: uc.uid,
      requesterName: 'Thành Viên C',
    );
    await t.pumpWidget(
      CloudScope(
        services: a.services,
        child: FamilyHubScope(
          state: a.state,
          child: const MaterialApp(home: InboxHubScreen(initialTab: 2)),
        ),
      ),
    );
    await _settle(t);
    await _tapText(t, 'Duyệt');
    final serverC = await _await(t, a.remote.getDoc('clans/$cid/members', uc.uid));
    expect(serverC?['personId'], 'p_ngo_target_2');
  });

  testWidgets(
      '11. Chế độ Người cao tuổi (textScale 1.6): mọi nút ở ClanCloudSection, trang Rời hoặc xoá dòng họ và AccountSyncSection giữ một dòng và không tràn',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    const phoneSize = Size(390, 844);

    // 11a. Chưa đăng nhập
    final d = _Device(backend, 'A', clock)..withLocalBook(fullName: 'Ông A');
    addTearDown(() => _stop(t, d));
    await _pumpSettingsClanTab(t, d, size: phoneSize, textScale: 1.6, senior: true);
    _expectSingleLineButton(t, 'Đăng nhập để dùng dòng họ trên mạng');
    expect(t.takeException(), isNull);

    // 11b. Đã đăng nhập, có họ cục bộ
    final u = await _await(t, d.auth.signInWithGoogle());
    d.state.createClan(name: 'Họ Đặng');
    await _settle(t);
    _expectSingleLineButton(t, 'Lập dòng họ trên mạng');
    _expectSingleLineButton(t, 'Vào họ bằng mã mời');
    expect(t.takeException(), isNull);

    // 11c. Đã gắn họ trên server (quản trị) + trạng thái lỗi hiện "Thử lại"
    await _await(t, d.clan.createClan(u));
    d.clanSync.reportLateError(const RemotePermissionException('denied'));
    await _settle(t);
    _expectSingleLineButton(t, 'Thử lại');
    _expectSingleLineButton(t, 'Tạo mã mời họ');
    expect(t.takeException(), isNull);
    await _openClanLeavePageFromSettings(t);
    _expectSingleLineButton(t, 'Xoá họ');
    expect(t.takeException(), isNull);
    await t.tapBack();
    await _settle(t);

    // 11d. AccountSyncSection chỉ gắn họ (còn phiên + hết phiên)
    await t.pumpWidget(
      CloudScope(
        services: d.services,
        child: FamilyHubScope(
          state: d.state,
          child: MaterialApp(
            key: const ValueKey('t11d'),
            theme: AppTheme.seniorTheme,
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(textScaler: const TextScaler.linear(1.6)),
                child: child!,
              );
            },
            home: const Scaffold(
              body: SingleChildScrollView(child: AccountSyncSection()),
            ),
          ),
        ),
      ),
    );
    await _settle(t);
    _expectSingleLineButton(t, 'Vào nhà gia đình');
    _expectSingleLineButton(t, 'Đăng xuất');
    expect(t.takeException(), isNull);

    d.state.setCloudSessionExpired(true);
    await _settle(t);
    _expectSingleLineButton(t, 'Đăng nhập lại');
    _expectSingleLineButton(t, 'Đăng xuất');
    expect(t.takeException(), isNull);

    // 11e. Dùng thử ở ClanCloudSection
    d.state.setCloudSessionExpired(false);
    await _await(t, d.clanSync.stop());
    d.state.unbindCloudClanIdentity();
    await _await(t, d.auth.signOut());
    await _await(t, d.state.enterExploreMode());
    await _pumpSettingsClanTab(t, d, size: phoneSize, textScale: 1.6, senior: true);
    _expectSingleLineButton(t, 'Thoát dùng thử');
    expect(t.takeException(), isNull);
  });

  testWidgets(
      '12. T10-M1: showSpaceMemberEditor giữ branchKey của cm_<uid> chưa có nút trên cây khi chỉ đổi cấp',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final aAuth = FakeAuthService(fakeGoogleEmail: 'a@example.com');
    final a = _Device(backend, 'A', clock, auth: aAuth)
      ..withLocalBook(fullName: 'Quản Trị A');
    final ua = await _await(t, a.auth.signInWithGoogle());
    a.state.createClan(name: 'Họ Trịnh');
    final cid = await _await(t, a.clan.createClan(ua));
    final code = await _await(t, a.clan.createClanInvite());
    addTearDown(() => _stop(t, a));

    final bAuth = FakeAuthService(fakeGoogleEmail: 'b@example.com');
    await _await(
        t, bAuth.registerWithEmail('b1@example.com', 'secret1', displayName: 'B1'));
    await _await(t, bAuth.signOut());
    final b = _Device(backend, 'B', clock, auth: bAuth)
      ..withLocalBook(fullName: 'Trịnh Bình');
    final ub = await _await(t, b.auth.signInWithGoogle());
    await _await(t, b.clan.joinClanWithCode(ub, code));
    addTearDown(() => _stop(t, b));
    await _settle(t);

    // Thành viên B mới vào bằng mã chung: personId (p_self_...) chưa có nút trên cây gia phả.
    expect(a.state.genealogy.findMember(b.state.myClanPersonId), isNull);

    // Server gán sẵn branchKey: 'chi 2' cho B.
    await _await(t, a.clan.setMemberBranch(ub.uid, 'Chi 2'));
    await _settle(t);

    final memberB = a.state
        .spaceSettings(AppSpace.clan)
        .members
        .firstWhere((m) => m.id == 'cm_${ub.uid}');

    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      CloudScope(
        services: a.services,
        child: FamilyHubScope(
          state: a.state,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => FilledButton(
                  onPressed: () => showSpaceMemberEditor(
                    ctx,
                    a.state,
                    AppSpace.clan,
                    existing: memberB,
                  ),
                  child: const Text('Mở sửa thành viên'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    await _tapText(t, 'Mở sửa thành viên');
    // Chỉ đổi cấp từ Thành viên họ sang Biên tập viên chi, không đụng ô Chi phụ trách.
    final levelPicker = find.text('Thành viên họ').first;
    await t.ensureVisible(levelPicker);
    await t.pumpAndSettle();
    await t.tap(levelPicker);
    await _settle(t);
    await _tapText(t, 'Phụ trách chi');
    await _tapText(t, 'Lưu');

    final serverB = await _await(t, a.remote.getDoc('clans/$cid/members', ub.uid));
    expect(serverB?['level'], 'manager');
    expect(serverB?['branchKey'], 'chi 2');

    // Tương thích ngược SpaceMember.fromJson khi JSON cũ chưa có branchKey.
    final legacy = SpaceMember.fromJson({
      'id': 'cm_old',
      'name': 'Cũ',
      'relation': '',
      'role': 'Thành viên họ',
    });
    expect(legacy.branchKey, '');
  });

  testWidgets(
      '13. T10-M2: đã gắn gia đình (user == null, cloudSessionExpired == false) '
      'thì ClanCloudSection và showRedeemInviteSheet đều đi qua đăng nhập lại',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);

    // A tạo một dòng họ riêng + mã mời họ.
    final aAuth = FakeAuthService(fakeGoogleEmail: 'a_clan@example.com');
    final a = _Device(backend, 'A', clock, auth: aAuth)
      ..withLocalBook(fullName: 'Admin Họ');
    final ua = await _await(t, a.auth.signInWithGoogle());
    a.state.createClan(name: 'Họ Phạm');
    final clanId = await _await(t, a.clan.createClan(ua));
    final clanCode = await _await(t, a.clan.createClanInvite());
    addTearDown(() => _stop(t, a));

    // B đã gắn gia đình với tài khoản Google b_owner@example.com,
    // sau đó đăng xuất auth nhưng cloudSessionExpired vẫn là false.
    final bAuth = FakeAuthService(
      fakeGoogleEmail: 'b_owner@example.com',
      fakeGoogleName: 'Chủ Nhà B',
    );
    await _await(
      t,
      bAuth.registerWithEmail(
        'other@example.com',
        'secret123',
        displayName: 'Tài Khoản Khác',
      ),
    );
    await _await(t, bAuth.signOut());
    final b = _Device(backend, 'B', clock, auth: bAuth)
      ..withLocalBook(fullName: 'Chủ Nhà B', familyName: 'Nhà B');
    final ub = await _await(t, b.auth.signInWithGoogle());
    await _await(t, b.family.createFamily(ub));
    await _await(t, b.auth.signOut());
    await _await(t, b.sync.stop());
    b.state.setCloudSessionExpired(false);
    expect(b.state.isCloudBound, isTrue);
    expect(b.state.isClanCloudBound, isFalse);
    expect(b.state.isAnyCloudBound, isTrue);
    expect(b.state.cloudSessionExpired, isFalse);
    expect(b.auth.currentUser, isNull);
    addTearDown(() => _stop(t, b));

    // 13a. ClanCloudSection hiện banner "Đăng nhập lại" (không hiện "Đăng nhập để đồng bộ dòng họ").
    await _pumpSettingsClanTab(t, b);
    expect(find.text('Bạn cần đăng nhập lại'), findsOneWidget);
    expect(find.text('Đăng nhập lại'), findsOneWidget);
    expect(find.text('Đăng nhập để dùng dòng họ trên mạng'), findsNothing);

    // Thử đăng nhập nhầm tài khoản khác -> bị chặn ở reSignInExpiredSession.
    await _tapText(t, 'Đăng nhập lại');
    await t.enterText(
      find.widgetWithText(TextField, 'Email'),
      'other@example.com',
    );
    await t.enterText(
      find.widgetWithText(TextField, 'Mật khẩu'),
      'secret123',
    );
    await _tapText(t, 'Đăng nhập');
    expect(
      find.text('Hãy đăng nhập đúng tài khoản trước đó hoặc đăng xuất trước.'),
      findsOneWidget,
    );
    expect(b.auth.currentUser, isNull);

    // 13b. showRedeemInviteSheet cũng đi qua reSignInExpiredSession (chặn tài khoản khác, cho đúng tài khoản cũ).
    await t.pumpWidget(
      CloudScope(
        services: b.services,
        child: FamilyHubScope(
          state: b.state,
          child: MaterialApp(
            key: const ValueKey('t13_redeem'),
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (ctx) => FilledButton(
                  onPressed: () => showRedeemInviteSheet(ctx, b.state),
                  child: const Text('Mở nhập mã'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(t);
    await _tapText(t, 'Mở nhập mã');
    await t.enterText(find.widgetWithText(TextField, 'Mã mời'), clanCode);
    await _tapText(t, 'Vào nhóm');

    // Nhập tài khoản khác -> bị reSignInExpiredSession chặn, không gia nhập họ với uid lạ.
    await t.enterText(
      find.widgetWithText(TextField, 'Email'),
      'other@example.com',
    );
    await t.enterText(
      find.widgetWithText(TextField, 'Mật khẩu'),
      'secret123',
    );
    await _tapText(t, 'Đăng nhập');
    expect(b.state.isClanCloudBound, isFalse);
    expect(b.auth.currentUser, isNull);

    // Bấm Xác nhận gia nhập lần nữa và đăng nhập đúng tài khoản Google ban đầu -> vào họ thành công.
    await _tapText(t, 'Vào nhóm');
    await _tapText(t, 'Tiếp tục với Google');
    expect(b.state.isClanCloudBound, isTrue);
    expect(b.state.cloudClanId, clanId);
    expect(b.state.authAccount.cloudUid, ub.uid);
  });

  testWidgets(
      '14. Lỗi hàm callable khi nhập mã mời họ (showRedeemInviteSheet và ClanCloudSection): '
      'hết loading ngay, báo lỗi tiếng Việt dễ hiểu, không tạo họ ngầm',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final scripted = _ScriptedClanInviteClient();
    final d = _Device(backend, 'ERR_CLAN', clock, inviteClient: scripted)
      ..withLocalBook(fullName: 'Người Dùng');
    await _await(t, d.auth.signInWithGoogle());
    addTearDown(() => _stop(t, d));

    // 14a. showRedeemInviteSheet (từ ClanStartPanel)
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      CloudScope(
        services: d.services,
        child: FamilyHubScope(
          state: d.state,
          child: const MaterialApp(
            key: ValueKey('callable_err_sheet'),
            home: Scaffold(body: ClanStartPanel()),
          ),
        ),
      ),
    );
    await _settle(t);
    await _tapText(t, 'Vào dòng họ đã có');
    await t.enterText(find.widgetWithText(TextField, 'Mã mời'), 'CLAN12');

    final pendingSheet = Completer<ClanInviteRedeemResponse>();
    scripted.onRedeemClan = () => pendingSheet.future;
    await t.tap(find.text('Vào nhóm').last);
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    pendingSheet.completeError(
      const InviteCallFailureException(
        'Tính năng mã mời chưa sẵn sàng. Bạn thử lại sau nhé.',
        code: 'unimplemented',
      ),
    );
    await _settle(t);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text(
        'Tính năng mã mời chưa sẵn sàng. Bạn thử lại sau nhé.',
      ),
      findsOneWidget,
    );
    expect(d.state.isClanCloudBound, isFalse);
    expect(d.state.cloudClanId, isNull);
    expect(d.state.hasClan, isFalse);

    // Đóng sheet để kiểm tra ClanCloudSection (_openJoinClanForm).
    await t.binding.handlePopRoute();
    await _settle(t);

    // 14b. ClanCloudSection ("Vào họ bằng mã mời")
    await _pumpSettingsClanTab(t, d);
    await _tapText(t, 'Vào họ bằng mã mời');
    await t.enterText(find.widgetWithText(TextField, 'Mã mời'), 'CLAN12');

    final pendingForm = Completer<ClanInviteRedeemResponse>();
    scripted.onRedeemClan = () => pendingForm.future;
    await t.tap(find.text('Vào họ').last);
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    pendingForm.completeError(
      const InviteCallFailureException(
        'Chưa kết nối được. Kiểm tra mạng rồi thử lại.',
        code: 'deadline-exceeded',
      ),
    );
    await _settle(t);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text('Chưa kết nối được. Kiểm tra mạng rồi thử lại.'),
      findsOneWidget,
    );
    expect(d.state.isClanCloudBound, isFalse);
    expect(d.state.cloudClanId, isNull);
    expect(d.state.hasClan, isFalse);

    // Thử tiếp lỗi internal ngay trên form đang mở vẫn hoạt động bình thường.
    scripted.onRedeemClan = () => Future.error(
          const InviteCallFailureException(
            'Chưa kiểm tra được mã mời. Bạn thử lại sau ít phút nhé.',
            code: 'internal',
          ),
        );
    await _tapText(t, 'Vào họ');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text('Chưa kiểm tra được mã mời. Bạn thử lại sau ít phút nhé.'),
      findsOneWidget,
    );
    expect(d.state.isClanCloudBound, isFalse);
    expect(d.state.cloudClanId, isNull);
    expect(d.state.hasClan, isFalse);
  });

  testWidgets(
      'N-03: showCreateInviteSheet ở Dòng họ cloud tạo mã 6 ký tự (bỏ Ban quản trị, ẩn bản thân) và showRedeemInviteSheet nhận cả mã Nhà lẫn mã Họ',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final aAuth = FakeAuthService(fakeGoogleEmail: 'a_n03@example.com');
    final a = _Device(backend, 'A_N03', clock, auth: aAuth)
      ..withLocalBook(fullName: 'Quản Trị Họ');
    final ua = await _await(t, a.auth.signInWithGoogle());
    final famId = await _await(t, a.family.createFamily(ua));
    final famCode = await _await(t, a.family.createInviteCode());
    a.state.createClan(name: 'Họ Trần');
    final clanId = await _await(t, a.clan.createClan(ua));
    addTearDown(() => _stop(t, a));

    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));

    await t.pumpWidget(
      CloudScope(
        services: a.services,
        child: FamilyHubScope(
          state: a.state,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => FilledButton(
                  onPressed: () => showCreateInviteSheet(
                    ctx,
                    a.state,
                    space: AppSpace.clan,
                  ),
                  child: const Text('Mở tạo mã họ'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(t);
    await _tapText(t, 'Mở tạo mã họ');

    // Cloud clan chỉ có Thành viên họ và Chỉ xem (không có Ban quản trị).
    expect(find.text('Ban quản trị'), findsNothing);
    expect(find.text('Chỉ xem'), findsOneWidget);
    await _tapText(t, 'Chỉ xem');
    await _tapText(t, 'Tạo mã mời');

    final clanCode = t
        .widget<SelectableText>(find.byKey(const ValueKey('cloud_invite_code')))
        .data!;
    final clanInvDoc =
        await _await(t, a.remote.getDoc('clanInvites', clanCode));
    expect(clanInvDoc?['clanId'], clanId);
    expect(clanInvDoc?['presetLevel'], 'viewer');
    expect(clanInvDoc?['maxUses'], 30);

    // Máy B chưa gắn gì: dùng showRedeemInviteSheet (không clanOnly) nhập cả mã Nhà rồi mã Họ.
    final bAuth = FakeAuthService(fakeGoogleEmail: 'b_n03@example.com');
    await _await(
      t,
      bAuth.registerWithEmail('pad_n03@example.com', 'secret123',
          displayName: 'Pad'),
    );
    await _await(t, bAuth.signOut());
    final ubN03 = await _await(
      t,
      bAuth.registerWithEmail('b_n03@example.com', 'secret123',
          displayName: 'Người B'),
    );
    expect(ubN03.uid, isNot(ua.uid));
    final b = _Device(backend, 'B_N03', clock, auth: bAuth)
      ..withLocalBook(fullName: 'Người B');
    addTearDown(() => _stop(t, b));

    await t.pumpWidget(
      CloudScope(
        services: b.services,
        child: FamilyHubScope(
          state: b.state,
          child: MaterialApp(
            key: const ValueKey('b_redeem_app'),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => FilledButton(
                  onPressed: () => showRedeemInviteSheet(ctx, b.state),
                  child: const Text('Mở nhập mã'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    // 1. Nhập mã Gia đình
    await _tapText(t, 'Mở nhập mã');
    await t.enterText(find.widgetWithText(TextField, 'Mã mời'), famCode);
    await _tapText(t, 'Vào nhóm');
    expect(b.state.isCloudBound, isTrue);
    expect(b.state.cloudFamilyId, famId);

    // 2. Nhập mã Dòng họ trên cùng showRedeemInviteSheet (tự fallback/đọc clan)
    await _tapText(t, 'Mở nhập mã');
    await t.enterText(find.widgetWithText(TextField, 'Mã mời'), clanCode);
    await _tapText(t, 'Vào nhóm');
    expect(b.state.isClanCloudBound, isTrue);
    expect(b.state.cloudClanId, clanId);
    expect(b.state.authAccount.cloudClanLevel, 'viewer');
  });

  testWidgets(
      'M-06: showClaimAndMergeSheet chuyển quyền Quản trị trên cloud lọc cm_* và gọi setMemberLevel(..., admin)',
      (t) async {
    final clock = _Clock();
    final backend = MemoryBackend(clock: clock.call);
    final aAuth = FakeAuthService(fakeGoogleEmail: 'a_m06@example.com');
    final a = _Device(backend, 'A_M06', clock, auth: aAuth)
      ..withLocalBook(fullName: 'Trưởng Họ A');
    final ua = await _await(t, a.auth.signInWithGoogle());
    final famId = await _await(t, a.family.createFamily(ua));
    final famCode = await _await(t, a.family.createInviteCode());
    a.state.createClan(name: 'Họ Ngô');
    final clanId = await _await(t, a.clan.createClan(ua));
    final clanCode = await _await(t, a.clan.createClanInvite());
    addTearDown(() => _stop(t, a));

    final bAuth = FakeAuthService(fakeGoogleEmail: 'b_m06@example.com');
    await _await(
      t,
      bAuth.registerWithEmail('pad_m06@example.com', 'secret123',
          displayName: 'Pad'),
    );
    await _await(t, bAuth.signOut());
    final ub = await _await(
      t,
      bAuth.registerWithEmail('b_m06@example.com', 'secret123',
          displayName: 'Bình Kế Nhiệm'),
    );
    expect(ub.uid, isNot(ua.uid));
    final b = _Device(backend, 'B_M06', clock, auth: bAuth)
      ..withLocalBook(fullName: 'Bình Kế Nhiệm');
    await _await(t, b.family.joinWithCode(ub, famCode));
    await _await(t, b.clan.joinClanWithCode(ub, clanCode));
    addTearDown(() => _stop(t, b));

    // Thêm thành viên cục bộ giả (không có cm_) -> phải bị lọc khỏi danh sách chuyển quyền cloud.
    a.state.addSpaceMember(
      AppSpace.clan,
      const SpaceMember(
        id: 'mem_local_only',
        name: 'Người Cục Bộ',
        relation: 'Cháu',
        role: 'Thành viên họ',
      ),
    );
    await _settle(t);

    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));

    await t.pumpWidget(
      CloudScope(
        services: a.services,
        child: FamilyHubScope(
          state: a.state,
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  Builder(
                    builder: (ctx) => FilledButton(
                      onPressed: () =>
                          showClaimAndMergeSheet(ctx, a.state, AppSpace.clan),
                      child: const Text('Chuyển họ'),
                    ),
                  ),
                  Builder(
                    builder: (ctx) => FilledButton(
                      onPressed: () =>
                          showClaimAndMergeSheet(ctx, a.state, AppSpace.family),
                      child: const Text('Chuyển nhà'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    // 1. Dòng họ cloud
    await _tapText(t, 'Chuyển họ');
    await _tapText(t, 'Chọn thành viên tin cậy');
    expect(find.text('Người Cục Bộ'), findsNothing);
    await _tapText(t, 'Bình Kế Nhiệm');
    await _tapText(t, 'Chuyển quyền trưởng họ');
    await _tapText(t, 'Xác nhận chuyển');
    final serverClanB =
        await _await(t, a.remote.getDoc('clans/$clanId/members', ub.uid));
    expect(serverClanB?['level'], 'admin');
    await t.binding.handlePopRoute();
    await _settle(t);

    // 2. Gia đình cloud
    await _tapText(t, 'Chuyển nhà');
    await _tapText(t, 'Chọn thành viên tin cậy');
    await _tapText(t, 'Bình Kế Nhiệm');
    await _tapText(t, 'Chuyển quyền quản trị');
    await _tapText(t, 'Xác nhận chuyển');
    final serverFamB =
        await _await(t, a.remote.getDoc('families/$famId/members', ub.uid));
    expect(serverFamB?['level'], 'admin');
  });
}
