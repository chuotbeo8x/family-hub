import 'dart:async';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/invite_redeem_client.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/onboarding/presentation/account_identity_sheets.dart';
import 'package:family_hub/features/settings/presentation/account_sync_section.dart';
import 'package:family_hub/features/settings/presentation/family_invite_section.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _SpyAuthService extends FakeAuthService {
  _SpyAuthService();

  int customTokenCalls = 0;

  @override
  Future<AuthUser> signInWithCustomToken(String token) {
    customTokenCalls++;
    return super.signInWithCustomToken(token);
  }
}

class _ScriptedSeniorInviteClient implements InviteRedeemClient {
  @override
  Future<FamilyInvitePreview> previewFamilyInvite({
    required AuthUser user,
    required String code,
  }) async =>
      const FamilyInvitePreview(status: InvitePreviewStatus.notFound);

  Future<SeniorInviteRedeemResponse> Function(String code)? onRedeemSenior;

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
      throw UnimplementedError();

  @override
  Future<SeniorInviteRedeemResponse> redeemSeniorInvite({
    required String code,
  }) =>
      onRedeemSenior!(code);
}

class _Device {
  _Device(
    this.backend,
    this.id, {
    _SpyAuthService? auth,
    InviteRedeemClient? inviteClient,
  })  : auth = auth ?? _SpyAuthService(),
        _inviteClient = inviteClient;

  final MemoryBackend backend;
  final String id;
  final _SpyAuthService auth;
  final InviteRedeemClient? _inviteClient;
  final store = MemoryKeyValueStore();
  late final FamilyHubState state;
  late final MemoryRemoteStore remote;
  late final SyncEngine sync;
  late final CloudFamilyService family;

  void fresh() {
    state = FamilyHubState(storage: store);
    _wire();
  }

  void withFamilyBook({
    String fullName = 'Quản Trị',
    String familyName = 'Nhà Nội',
    List<({String name, String relation, PersonGender gender, String phone})>
        quickRelatives = const [],
  }) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: fullName,
      familyName: familyName,
      quickRelatives: quickRelatives,
    );
    _wire();
  }

  void _wire() {
    remote = MemoryRemoteStore.client(backend, id);
    sync = SyncEngine(state: state, remote: remote, local: store, deviceId: id);
    family = CloudFamilyService(
      remote: remote,
      state: state,
      sync: sync,
      inviteClient: _inviteClient ??
          MemoryInviteRedeemClient(remote: remote, deviceId: id),
    );
  }

  CloudServices get services =>
      CloudServices(auth: auth, family: family, sync: sync);
}

Future<void> _settle(WidgetTester t, {bool Function()? until}) async {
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
  await _settle(t, until: () => done);
  if (!done) fail('Chờ quá lâu');
  if (error != null) throw error!;
  return value;
}

Future<void> _tapText(
  WidgetTester t,
  String text, {
  bool Function()? until,
}) async {
  final f = find.text(text).last;
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await _settle(t, until: until);
}

void _expectSingleLineFittedText(WidgetTester t, String label) {
  final finder = find.text(label);
  expect(finder, findsOneWidget, reason: 'Thiếu nhãn "$label"');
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
      'màn chào bản có Firebase hiện 5 lựa chọn gồm Máy của ông bà; bản không Firebase vẫn chỉ có 2 lựa chọn',
      (t) async {
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));

    final d = _Device(MemoryBackend(), 'A')..fresh();
    await t.pumpWidget(FamilyHubApp(initialState: d.state, cloud: d.services));
    await _settle(t);

    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(find.text('Tạo gia đình mới'), findsOneWidget);
    expect(find.text('Vào nhà bằng mã mời'), findsOneWidget);
    expect(find.text('Máy của ông bà'), findsOneWidget);
    expect(find.text('Dùng thử'), findsOneWidget);
    expect(find.text('Tôi có mã mời'), findsNothing);

    await _await(t, d.sync.stop());
    d.state.dispose();

    final offlineState = FamilyHubState(storage: MemoryKeyValueStore());
    addTearDown(offlineState.dispose);
    await t.pumpWidget(FamilyHubApp(initialState: offlineState));
    await _settle(t);

    expect(find.text('Dùng một mình trên máy này'), findsOneWidget);
    expect(find.text('Dùng thử'), findsOneWidget);
    expect(find.text('Máy của ông bà'), findsNothing);
    expect(find.text('Tôi có mã mời'), findsNothing);
    expect(find.text('Đăng nhập'), findsNothing);
  });

  testWidgets(
      'admin tạo mã mời Máy của ông bà có gắn targetPersonId -> máy ông bà nhập mã vào thẳng chế độ Người cao tuổi',
      (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));

    final backend = MemoryBackend();
    final a = _Device(backend, 'ADMIN')
      ..withFamilyBook(
        fullName: 'Nguyễn Minh',
        familyName: 'Nhà Nội',
        quickRelatives: const [
          (
            name: 'Ông Nội',
            relation: 'Bố',
            gender: PersonGender.male,
            phone: '0901112233',
          ),
        ],
      );
    final adminUser = await _await(t, a.auth.signInWithGoogle());
    final fid = await _await(t, a.family.createFamily(adminUser));
    final ongPersonId =
        a.state.allPersons.firstWhere((p) => p.fullName == 'Ông Nội').id;

    // 1. Kiểm tra SettingsScreen -> Không gian: nút Ghép máy Ông/Bà chỉ hiện ở Gia đình, ẩn ở Dòng họ; tạo mã cloud không tạo SR-XXXX.
    await t.pumpWidget(
      CloudScope(
        services: a.services,
        child: FamilyHubScope(
          state: a.state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const SettingsScreen(
              initialTab: 2,
              initialSpace: AppSpace.family,
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    expect(find.text('Ghép máy Ông/Bà'), findsOneWidget);

    // Chuyển sang Dòng họ -> ẩn hẳn Ghép máy Ông/Bà.
    await _tapText(t, 'Dòng họ');
    expect(find.text('Ghép máy Ông/Bà'), findsNothing);

    // Quay lại Gia đình -> tạo mã cloud gắn hồ sơ Ông Nội.
    await _tapText(t, 'Gia đình');
    expect(find.text('Ghép máy Ông/Bà'), findsOneWidget);
    await _tapText(t, 'Ghép máy Ông/Bà');
    expect(find.text('Ghép máy cho ông bà'), findsOneWidget);

    // Tạo mã ghép máy không gắn sẵn hồ sơ -> vẫn tạo mã cloud 6 ký tự (không phải SR-XXXX).
    await _tapText(t, 'Tạo mã ghép máy');
    final blankTargetCode = t
        .widget<SelectableText>(find.byKey(const ValueKey('cloud_invite_code')))
        .data!;
    expect(blankTargetCode.length, 6);
    expect(blankTargetCode.startsWith('SR-'), isFalse);
    expect(a.state.spaceInvites, isEmpty);

    await _tapText(t, 'Tạo mới khi ông bà nhập mã (tuỳ chọn)');
    await _tapText(t, 'Ông Nội');
    await _tapText(t, 'Tạo mã ghép máy');

    final sheetCodeText = t.widget<SelectableText>(
      find.byKey(const ValueKey('cloud_invite_code')),
    );
    final codeFromSpace = sheetCodeText.data!;
    expect(codeFromSpace.length, 6);
    expect(codeFromSpace.startsWith('SR-'), isFalse);
    expect(a.state.spaceInvites, isEmpty);
    Navigator.of(t.element(find.text('Ghép máy cho ông bà'))).pop();
    await _settle(t);

    // 2. Kiểm tra FamilyInviteSection (Không gian > Gia đình) chọn "Máy của
    // ông bà" và chọn hồ sơ Ông Nội.
    await t.pumpWidget(
      CloudScope(
        services: a.services,
        child: FamilyHubScope(
          state: a.state,
          child: MaterialApp(
            key: const ValueKey('admin_family_invite'),
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: SingleChildScrollView(child: FamilyInviteSection()),
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    await _tapText(t, 'Máy của ông bà');
    await _tapText(t, 'Tự tạo hồ sơ mới khi ghép');
    await _tapText(t, 'Ông Nội');
    await _tapText(t, 'Tạo mã mời');

    final code =
        t.widget<Text>(find.byKey(const ValueKey('invite_code'))).data!;
    expect(code.length, 6);
    expect(code.startsWith('SR-'), isFalse);
    expect(a.state.spaceInvites, isEmpty);

    // 3. Máy ông bà nhập mã này ở màn chào -> vào thẳng chế độ Người cao tuổi.
    final b = _Device(backend, 'SENIOR')..fresh();
    await t.pumpWidget(
      FamilyHubApp(
        key: const ValueKey('senior_onboarding'),
        initialState: b.state,
        cloud: b.services,
      ),
    );
    await _settle(t);

    await _tapText(t, 'Máy của ông bà');
    expect(find.text('Ghép máy cho ông bà'), findsOneWidget);
    await t.enterText(
      find.widgetWithText(TextField, 'Mã ghép máy'),
      code.toLowerCase(),
    );
    await _tapText(t, 'Ghép máy ngay');

    expect(b.state.needsOnboarding, isFalse);
    expect(b.state.isSeniorMode, isTrue);
    expect(b.state.appSettings.launchInSeniorMode, isTrue);
    expect(b.state.cloudFamilyId, fid);
    expect(b.state.authAccount.cloudLevel, 'senior');
    expect(b.state.authAccount.provider, AuthProviderType.seniorQr);
    expect(b.state.myPersonId, ongPersonId);
    expect(b.state.isExploreMode, isFalse);
    expect(b.state.expenses.any((e) => e.id == 'exp_1'), isFalse);
    expect(b.auth.currentUser?.uid, 'senior_${fid}_$ongPersonId');
    expect(b.auth.customTokenCalls, 1);
    expect(await b.store.readJson(FamilyHubState.demoStorageKey), isNull);
    expect(find.text('CHẾ ĐỘ NGƯỜI CAO TUỔI'), findsOneWidget);

    await _await(t, b.state.flushPersistence());
    final reopened = FamilyHubState(storage: b.store);
    await _await(t, reopened.loadFromStorage(enableFirstRunOnboarding: true));
    expect(reopened.needsOnboarding, isFalse);
    expect(reopened.isSeniorMode, isTrue);
    expect(reopened.appSettings.launchInSeniorMode, isTrue);
    expect(reopened.authAccount.cloudLevel, 'senior');
    expect(reopened.myPersonId, ongPersonId);
    reopened.dispose();

    await _await(t, a.sync.stop());
    await _await(t, b.sync.stop());
    a.state.dispose();
    b.state.dispose();
  });

  testWidgets(
      'máy ông bà đồng bộ được thuốc và tin nhắn về nhưng không ghi được chi tiêu lên families',
      (t) async {
    final backend = MemoryBackend();
    final a = _Device(backend, 'ADMIN')
      ..withFamilyBook(
        fullName: 'Con Cả',
        familyName: 'Nhà Họ Trần',
        quickRelatives: const [
          (
            name: 'Bà Nội',
            relation: 'Mẹ',
            gender: PersonGender.female,
            phone: '0902223344',
          ),
        ],
      );
    final ua = await _await(t, a.auth.signInWithGoogle());
    final fid = await _await(t, a.family.createFamily(ua));
    final baPid =
        a.state.allPersons.firstWhere((p) => p.fullName == 'Bà Nội').id;

    await _await(
      t,
      a.state.addMedicineDose(
        title: 'Thuốc huyết áp',
        timeLabel: '07:00',
        dosage: '1 viên',
        memberName: 'Bà Nội',
      ),
    );
    final dose =
        a.state.medicineDoses.firstWhere((d) => d.title == 'Thuốc huyết áp');
    a.state.sendFamilyMessage(
      channel: MessageChannelType.familyChat,
      content: 'Con chúc bà buổi sáng khoẻ mạnh',
    );
    await _await(t, a.sync.flush());
    await _settle(t);

    final code = await _await(
      t,
      a.family.createInviteCode(
        ttl: const Duration(minutes: 30),
        maxUses: 1,
        presetLevel: 'senior',
        targetPersonId: baPid,
        targetName: 'Bà Nội',
      ),
    );

    final b = _Device(backend, 'SENIOR')..fresh();
    final outcome = await _await(
      t,
      b.family.joinAsSeniorWithCode(b.auth, code),
    );
    expect(outcome.result, JoinResult.joined);
    await _settle(t);

    expect(
      b.state.medicineDoses.any((d) => d.title == 'Thuốc huyết áp'),
      isTrue,
    );
    expect(
      b.state
          .messagesForChannel(MessageChannelType.familyChat)
          .any((m) => m.content == 'Con chúc bà buổi sáng khoẻ mạnh'),
      isTrue,
    );

    // Máy ông bà đánh dấu uống thuốc, gửi tin nhắn, và thử thêm 1 chi tiêu gia đình.
    await _await(t, b.state.toggleMedicineTaken(dose.alarmId));
    b.state.sendSeniorQuickReply('Đã uống thuốc đầy đủ rồi');
    b.state.addExpense(
      const ExpenseRecord(
        id: 'exp_senior_blocked',
        title: 'Chi tiêu không được phép đẩy',
        amount: 50000,
        category: 'Khác',
        isShared: true,
        date: '06/12/2026',
        spaceOwner: AppSpace.family,
      ),
    );
    await _await(t, b.sync.flush());
    await _settle(t);

    expect(
      await _await(t, b.remote.fetchAll('families/$fid/medTakes')),
      isNotEmpty,
    );
    final serverMsgs =
        await _await(t, b.remote.fetchAll('families/$fid/familyMessages'));
    expect(
      serverMsgs.values.any((m) => m['content'] == 'Đã uống thuốc đầy đủ rồi'),
      isTrue,
    );
    expect(
      await _await(t, b.remote.fetchAll('families/$fid/expenses')),
      isEmpty,
    );
    expect(
      a.state.expenses.any((e) => e.id == 'exp_senior_blocked'),
      isFalse,
    );
    expect(a.state.medTakes, isNotEmpty);

    await _await(t, a.sync.stop());
    await _await(t, b.sync.stop());
    a.state.dispose();
    b.state.dispose();
  });

  testWidgets(
      'nhập nhầm mã member thường ở màn Máy của ông bà hoặc lỗi callable báo lỗi rõ ràng, tắt loading, không tạo tài khoản rỗng',
      (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));

    // 1. Nhập nhầm mã thành viên thường
    final backend = MemoryBackend();
    final a = _Device(backend, 'ADMIN')..withFamilyBook();
    final ua = await _await(t, a.auth.signInWithGoogle());
    await _await(t, a.family.createFamily(ua));
    final memberCode = await _await(t, a.family.createInviteCode());

    final b = _Device(backend, 'SENIOR')..fresh();
    await t.pumpWidget(FamilyHubApp(initialState: b.state, cloud: b.services));
    await _settle(t);

    await _tapText(t, 'Máy của ông bà');
    await t.enterText(
        find.widgetWithText(TextField, 'Mã ghép máy'), memberCode);
    await _tapText(t, 'Ghép máy ngay');

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text(
        'Mã này không phải mã ghép máy Ông/Bà. Hãy dùng mục Vào nhà bằng mã mời.',
      ),
      findsOneWidget,
    );
    expect(b.auth.customTokenCalls, 0);
    expect(b.auth.currentUser, isNull);
    expect(b.state.needsOnboarding, isTrue);
    expect(b.state.isSeniorMode, isFalse);
    expect(b.state.isCloudBound, isFalse);
    expect(await b.store.readJson(FamilyHubState.storageKey), isNull);

    await _await(t, a.sync.stop());
    await _await(t, b.sync.stop());
    a.state.dispose();
    b.state.dispose();

    // 2. Lỗi callable khi kiểm tra mã mời: hiện spinner lúc chờ, tắt ngay khi lỗi, báo tiếng Việt, không tạo tài khoản rỗng.
    final scripted = _ScriptedSeniorInviteClient();
    final c = _Device(MemoryBackend(), 'ERR', inviteClient: scripted)..fresh();
    await t.pumpWidget(
      FamilyHubApp(
        key: const ValueKey('err_onboarding'),
        initialState: c.state,
        cloud: c.services,
      ),
    );
    await _settle(t);

    await _tapText(t, 'Máy của ông bà');
    await t.enterText(find.widgetWithText(TextField, 'Mã ghép máy'), 'SEN999');

    final pending = Completer<SeniorInviteRedeemResponse>();
    scripted.onRedeemSenior = (_) => pending.future;

    await t.tap(find.text('Ghép máy ngay').last);
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    pending.completeError(
      const InviteCallFailureException(
        'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.',
        code: 'unavailable',
      ),
    );
    await _settle(t);

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text('Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.'),
      findsOneWidget,
    );
    expect(c.auth.customTokenCalls, 0);
    expect(c.auth.currentUser, isNull);
    expect(c.state.needsOnboarding, isTrue);
    expect(c.state.isSeniorMode, isFalse);
    expect(c.state.isCloudBound, isFalse);
    expect(await c.store.readJson(FamilyHubState.storageKey), isNull);

    // 3. Trạng thái notFound / expired / used: không gọi signInWithCustomToken, không tạo tài khoản rỗng.
    for (final (status, expectedMsg) in const [
      (SeniorInviteStatus.notFound, 'Không có mã này. Kiểm tra lại.'),
      (SeniorInviteStatus.expired, 'Mã đã hết hạn. Xin người mời mã mới.'),
      (SeniorInviteStatus.used, 'Mã đã dùng hết lượt.'),
    ]) {
      scripted.onRedeemSenior =
          (_) async => SeniorInviteRedeemResponse(status: status);
      await _tapText(t, 'Ghép máy ngay');
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text(expectedMsg), findsOneWidget);
      expect(c.auth.customTokenCalls, 0);
      expect(c.auth.currentUser, isNull);
      expect(c.state.needsOnboarding, isTrue);
      expect(c.state.isSeniorMode, isFalse);
    }

    await _await(t, c.sync.stop());
    c.state.dispose();
  });

  testWidgets(
      'chế độ Người cao tuổi giữ mọi nút mới 1 dòng tại textScale 1.6 màn 390x844',
      (t) async {
    const phoneSize = Size(390, 844);
    await t.binding.setSurfaceSize(phoneSize);
    addTearDown(() => t.binding.setSurfaceSize(null));

    // 1. Màn chào & sheet Ghép máy cho ông bà
    final backend = MemoryBackend();
    final fresh = _Device(backend, 'UI_FRESH')..fresh();
    fresh.state.updateAppSettings(
      fresh.state.appSettings.copyWith(textScale: 1.6),
    );
    await t.pumpWidget(
      FamilyHubApp(initialState: fresh.state, cloud: fresh.services),
    );
    await _settle(t);

    _expectSingleLineFittedText(t, 'Máy của ông bà');
    expect(t.takeException(), isNull);

    await _tapText(t, 'Máy của ông bà');
    _expectSingleLineFittedText(t, 'Quét mã QR');
    _expectSingleLineFittedText(t, 'Ghép máy ngay');
    expect(t.takeException(), isNull);

    await _await(t, fresh.sync.stop());
    fresh.state.dispose();

    // 2. FamilyInviteSection, AccountSyncSection & SettingsScreen ở
    // AppTheme.seniorTheme textScale 1.6
    final admin = _Device(backend, 'UI_ADM')
      ..withFamilyBook(
        fullName: 'Quản Trị',
        familyName: 'Nhà A',
        quickRelatives: const [
          (
            name: 'Ông Nội',
            relation: 'Bố',
            gender: PersonGender.male,
            phone: '0901112233',
          ),
        ],
      );
    final ua = await _await(t, admin.auth.signInWithGoogle());
    await _await(t, admin.family.createFamily(ua));
    admin.state.toggleSeniorMode(true);
    admin.state.updateAppSettings(
      admin.state.appSettings.copyWith(textScale: 1.6),
    );

    await t.pumpWidget(
      CloudScope(
        services: admin.services,
        child: FamilyHubScope(
          state: admin.state,
          child: MaterialApp(
            theme: AppTheme.seniorTheme,
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(textScaler: const TextScaler.linear(1.6)),
                child: child!,
              );
            },
            home: const Scaffold(
              body: SingleChildScrollView(child: FamilyInviteSection()),
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    _expectSingleLineFittedText(t, 'Tạo mã mời');
    expect(t.takeException(), isNull);
    await _tapText(t, 'Máy của ông bà');
    _expectSingleLineFittedText(t, 'Tạo mã mời');
    expect(t.takeException(), isNull);

    // Thẻ tài khoản không còn chỗ tạo mã mời; Đăng xuất vẫn 1 dòng.
    await t.pumpWidget(
      CloudScope(
        services: admin.services,
        child: FamilyHubScope(
          state: admin.state,
          child: MaterialApp(
            key: const ValueKey('ui_account_senior'),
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
    expect(find.text('Tạo mã mời'), findsNothing);
    expect(find.text('Loại mã mời'), findsNothing);
    _expectSingleLineFittedText(t, 'Đăng xuất');
    expect(t.takeException(), isNull);

    await t.pumpWidget(
      CloudScope(
        services: admin.services,
        child: FamilyHubScope(
          state: admin.state,
          child: MaterialApp(
            key: const ValueKey('ui_settings_senior'),
            theme: AppTheme.seniorTheme,
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(textScaler: const TextScaler.linear(1.6)),
                child: child!,
              );
            },
            home: const SettingsScreen(
              initialTab: 2,
              initialSpace: AppSpace.family,
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    // Không gian > Gia đình có mục Mời người vào nhà.
    expect(find.text('Mời người vào nhà'), findsOneWidget);
    _expectSingleLineFittedText(t, 'Tạo mã mời');

    await t.scrollUntilVisible(
      find.text('Mời / QR'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await _settle(t);
    _expectSingleLineFittedText(t, 'Mời / QR');
    _expectSingleLineFittedText(t, 'Ghép máy Ông/Bà');
    _expectSingleLineFittedText(t, 'Duyệt & Gộp hồ sơ');
    expect(t.takeException(), isNull);

    // Cuối Không gian > Gia đình: dòng "Rời hoặc xoá nhà" giữ 1 dòng.
    await t.scrollUntilVisible(
      find.text('Rời hoặc xoá nhà'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await _settle(t);
    final leaveLink = t.widget<Text>(find.text('Rời hoặc xoá nhà'));
    expect(leaveLink.maxLines, 1);
    expect(leaveLink.softWrap, isFalse);
    expect(t.takeException(), isNull);
    await t.scrollUntilVisible(
      find.text('Ghép máy Ông/Bà'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await _settle(t);

    await _tapText(t, 'Ghép máy Ông/Bà');
    _expectSingleLineFittedText(t, 'Tạo mã ghép máy');
    expect(t.takeException(), isNull);
    await _tapText(t, 'Tạo mã ghép máy');
    _expectSingleLineFittedText(t, 'Sao chép mã');
    _expectSingleLineFittedText(t, 'Gửi Zalo / SMS');
    expect(t.takeException(), isNull);

    await _await(t, admin.sync.stop());
    admin.state.dispose();
  });

  testWidgets(
      'showCreateInviteSheet mời đích danh tạo maxUses=1, ẩn chọn hồ sơ khi rỗng, và ẩn Ghép máy Ông/Bà ở Dòng họ',
      (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));

    final backend = MemoryBackend();

    // 1. Gia đình chỉ có 1 người (không có inviteablePersons) -> ẩn HubSelectField chọn hồ sơ.
    final solo = _Device(backend, 'SOLO')
      ..withFamilyBook(fullName: 'Quản Trị', familyName: 'Nhà Nhỏ');
    final uSolo = await _await(t, solo.auth.signInWithGoogle());
    await _await(t, solo.family.createFamily(uSolo));
    solo.state.createClan(name: 'Họ Nhỏ');

    await t.pumpWidget(
      CloudScope(
        services: solo.services,
        child: FamilyHubScope(
          state: solo.state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Column(
                children: [
                  Builder(
                    builder: (ctx) => TextButton(
                      onPressed: () => showCreateInviteSheet(
                        ctx,
                        solo.state,
                        space: AppSpace.family,
                      ),
                      child: const Text('open_solo_family'),
                    ),
                  ),
                  Builder(
                    builder: (ctx) => TextButton(
                      onPressed: () => showCreateInviteSheet(
                        ctx,
                        solo.state,
                        space: AppSpace.clan,
                      ),
                      child: const Text('open_clan_invite'),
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

    await _tapText(t, 'open_solo_family');
    expect(find.text('Ghép máy Ông/Bà'), findsOneWidget);
    expect(find.text('Gắn sẵn hồ sơ (tuỳ chọn)'), findsNothing);
    expect(find.text('Chọn hồ sơ của Ông/Bà'), findsNothing);
    await _tapText(t, 'Tạo mã mời');
    final groupCode = t
        .widget<SelectableText>(find.byKey(const ValueKey('cloud_invite_code')))
        .data!;
    final groupDoc = await _await(t, solo.remote.getDoc('invites', groupCode));
    expect(groupDoc?['maxUses'], 10);
    expect(groupDoc?['presetLevel'], 'member');
    Navigator.of(t.element(find.text('Tạo mã mời'))).pop();
    await _settle(t);

    // 2. Không gian Dòng họ -> không hiện lựa chọn Ghép máy Ông/Bà trong showCreateInviteSheet.
    await _tapText(t, 'open_clan_invite');
    expect(find.text('Ghép máy Ông/Bà'), findsNothing);
    expect(find.text('Chế độ mời'), findsNothing);
    Navigator.of(t.element(find.text('Tạo mã mời'))).pop();
    await _settle(t);

    await _await(t, solo.sync.stop());
    solo.state.dispose();

    // 3. Gia đình có thành viên khác -> mời đích danh qua chọn hồ sơ lẫn directMember đều tạo maxUses: 1.
    final adm = _Device(backend, 'ADM_DIRECT')
      ..withFamilyBook(
        fullName: 'Nguyễn Minh',
        familyName: 'Nhà Minh',
        quickRelatives: const [
          (
            name: 'Trần Thị Mai',
            relation: 'Vợ',
            gender: PersonGender.female,
            phone: '0903334455',
          ),
        ],
      );
    final uAdm = await _await(t, adm.auth.signInWithGoogle());
    await _await(t, adm.family.createFamily(uAdm));
    final maiPid =
        adm.state.allPersons.firstWhere((p) => p.fullName == 'Trần Thị Mai').id;
    final maiMember = adm.state
        .spaceSettings(AppSpace.family)
        .members
        .firstWhere((m) => m.effectivePersonId == maiPid);

    await t.pumpWidget(
      CloudScope(
        services: adm.services,
        child: FamilyHubScope(
          state: adm.state,
          child: MaterialApp(
            key: const ValueKey('direct_invite_app'),
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Column(
                children: [
                  Builder(
                    builder: (ctx) => TextButton(
                      onPressed: () => showCreateInviteSheet(
                        ctx,
                        adm.state,
                        space: AppSpace.family,
                      ),
                      child: const Text('open_pick_member'),
                    ),
                  ),
                  Builder(
                    builder: (ctx) => TextButton(
                      onPressed: () => showCreateInviteSheet(
                        ctx,
                        adm.state,
                        space: AppSpace.family,
                        directMember: maiMember,
                      ),
                      child: const Text('open_direct_member'),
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

    // 3a. Chọn hồ sơ trong sheet -> maxUses == 1.
    await _tapText(t, 'open_pick_member');
    expect(find.text('Gắn sẵn hồ sơ (tuỳ chọn)'), findsOneWidget);
    await _tapText(t, 'Mã cho cả nhóm');
    await _tapText(t, 'Trần Thị Mai');
    await _tapText(t, 'Tạo mã mời');
    final pickedCode = t
        .widget<SelectableText>(find.byKey(const ValueKey('cloud_invite_code')))
        .data!;
    final pickedDoc = await _await(t, adm.remote.getDoc('invites', pickedCode));
    expect(pickedDoc?['maxUses'], 1);
    expect(pickedDoc?['presetLevel'], 'member');
    expect(pickedDoc?['targetPersonId'], maiPid);
    expect(
        find.text('Mời đích danh: Trần Thị Mai · Dùng 1 lần'), findsOneWidget);
    Navigator.of(t.element(find.text('Tạo mã mời'))).pop();
    await _settle(t);

    // 3b. Mở từ nút directMember -> maxUses == 1.
    await _tapText(t, 'open_direct_member');
    await _tapText(t, 'Tạo mã mời');
    final directCode = t
        .widget<SelectableText>(find.byKey(const ValueKey('cloud_invite_code')))
        .data!;
    final directDoc = await _await(t, adm.remote.getDoc('invites', directCode));
    expect(directDoc?['maxUses'], 1);
    expect(directDoc?['presetLevel'], 'member');
    expect(directDoc?['targetPersonId'], maiPid);

    await _await(t, adm.sync.stop());
    adm.state.dispose();
  });

  testWidgets(
      'FamilyInviteSection: mã Thành viên gắn được hồ sơ, dùng 1 lần (L-006)',
      (t) async {
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final backend = MemoryBackend();
    final a = _Device(backend, 'ADMIN')
      ..withFamilyBook(
        fullName: 'Nguyễn Hùng',
        familyName: 'Nhà Hùng',
        quickRelatives: const [
          (
            name: 'Trần Lan',
            relation: 'Vợ',
            gender: PersonGender.female,
            phone: '',
          ),
        ],
      );
    final adminUser = await _await(t, a.auth.signInWithGoogle());
    await _await(t, a.family.createFamily(adminUser));
    final lanPid =
        a.state.allPersons.firstWhere((p) => p.fullName == 'Trần Lan').id;

    await t.pumpWidget(
      CloudScope(
        services: a.services,
        child: FamilyHubScope(
          state: a.state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: SingleChildScrollView(
                child: FamilyInviteSection(embedded: true),
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    // embedded: không có tiêu đề riêng.
    expect(find.text('Mời người vào nhà'), findsNothing);
    expect(find.text('Gắn với hồ sơ (tuỳ chọn)'), findsOneWidget);
    await _tapText(t, 'Người vào tự có hồ sơ mới');
    // Chính mình không nằm trong danh sách.
    expect(find.text('Nguyễn Hùng'), findsNothing);
    await _tapText(t, 'Trần Lan');
    await _tapText(t, 'Tạo mã mời');

    final code =
        t.widget<Text>(find.byKey(const ValueKey('invite_code'))).data!;
    final doc = await _await(t, a.remote.getDoc('invites', code));
    expect(doc?['presetLevel'], 'member');
    expect(doc?['targetPersonId'], lanPid);
    expect(doc?['targetName'], 'Trần Lan');
    expect(doc?['maxUses'], 1);
    expect(find.textContaining('Cho Trần Lan'), findsOneWidget);

    await _await(t, a.sync.stop());
    a.state.dispose();
  });
}
