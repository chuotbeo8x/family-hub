import 'dart:async';

import 'package:family_hub/core/cloud/usage_limits.dart';
import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/invite_redeem_client.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/widgets/hub_select.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _ScriptedFamilyInviteClient implements InviteRedeemClient {
  @override
  Future<FamilyInvitePreview> previewFamilyInvite({
    required AuthUser user,
    required String code,
  }) async =>
      const FamilyInvitePreview(
        status: InvitePreviewStatus.ok,
        familyName: 'Nhà Thử',
        adminName: 'Người Mời',
      );

  Future<FamilyInviteRedeemResponse> Function()? onRedeem;

  @override
  Future<FamilyInviteRedeemResponse> redeemFamilyInvite({
    required AuthUser user,
    required String code,
    required String fallbackPersonId,
    required String displayName,
  }) =>
      onRedeem!();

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
      throw UnimplementedError();
}

class _Device {
  _Device(
    this.backend,
    this.id, {
    FakeAuthService? auth,
    InviteRedeemClient? inviteClient,
  })  : auth = auth ?? FakeAuthService(),
        _inviteClient = inviteClient;

  final MemoryBackend backend;
  final String id;
  final FakeAuthService auth;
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

  void withLocalBook({String fullName = 'Chủ hộ', String familyName = 'Nhà A'}) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: fullName,
      familyName: familyName,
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
      inviteClient:
          _inviteClient ?? MemoryInviteRedeemClient(remote: remote, deviceId: id),
    );
  }

  CloudServices get services => CloudServices(
        auth: auth,
        family: family,
        sync: sync,
        usageLimits: UsageLimitsService(
          remote: remote,
          uid: () => auth.currentUser?.uid,
        ),
      );
}

Future<void> _pump(WidgetTester t, _Device d, {double textScale = 1.0}) async {
  await t.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => t.binding.setSurfaceSize(null));
  if (textScale != 1.0) {
    d.state.updateAppSettings(
      d.state.appSettings.copyWith(textScale: textScale),
    );
  }
  await t.pumpWidget(FamilyHubApp(initialState: d.state, cloud: d.services));
  await t.pumpAndSettle();
}

Future<void> _settle(WidgetTester t, {bool Function()? until}) async {
  for (var i = 0; i < 40 && !(until?.call() ?? false); i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.pumpAndSettle();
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

Future<void> _stop(WidgetTester t, _Device d) => _await(t, d.sync.stop());

void main() {
  testWidgets(
      '1. Màn chào có Firebase: một nút "Bắt đầu", thẻ "Máy của ông bà", chữ "Dùng thử với dữ liệu mẫu"',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);

    expect(find.text('Bắt đầu'), findsOneWidget);
    expect(find.text('Máy của ông bà'), findsOneWidget);
    expect(find.text('Dùng thử với dữ liệu mẫu'), findsOneWidget);

    expect(find.text('Đăng nhập'), findsNothing);
    expect(find.text('Tạo gia đình mới'), findsNothing);
    expect(find.text('Vào nhà bằng mã mời'), findsNothing);
  });

  testWidgets(
      '2. Không có Firebase: "Bắt đầu" sang "Bạn là ai" (không có Bước 1/2), lùi về màn chào không hỏi gì; điền tên thì vào app',
      (t) async {
    final store = MemoryKeyValueStore();
    final state = FamilyHubState(storage: store);
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(FamilyHubApp(initialState: state));
    await t.pumpAndSettle();

    expect(find.text('Bắt đầu'), findsOneWidget);
    expect(find.text('Dùng thử với dữ liệu mẫu'), findsOneWidget);
    expect(find.text('Máy của ông bà'), findsNothing);

    await _tapText(t, 'Bắt đầu');
    expect(find.text('Bạn là ai'), findsOneWidget);
    expect(find.text('Bước 1/2'), findsNothing);
    final genderChips = t.widget<HubChoiceChips<PersonGender>>(
        find.byType(HubChoiceChips<PersonGender>));
    expect(genderChips.value, isNull);
    // Không còn ô ngày sinh, quê quán ở bước này.
    expect(find.byType(HubProvincePicker), findsNothing);

    await t.tap(find.byTooltip('Quay lại'));
    await _settle(t);
    expect(find.text('Bắt đầu'), findsOneWidget);
    expect(find.text('Thoát và đăng xuất?'), findsNothing);

    await _tapText(t, 'Bắt đầu');
    await t.enterText(find.widgetWithText(TextField, 'Họ và tên'), 'Lê Văn Tâm');
    await _tapText(t, 'Tiếp tục');
    expect(state.needsOnboarding, isFalse);
    expect(state.userProfile.fullName, 'Lê Văn Tâm');
    expect(state.isCloudBound, isFalse);
  });

  testWidgets(
      '3. "Bắt đầu" với tài khoản đã có nhà trên server: vào nhà luôn, SnackBar "Đã vào lại nhà <tên nhà>", không hỏi gì',
      (t) async {
    final backend = MemoryBackend();
    final old = _Device(backend, 'OLD')
      ..withLocalBook(fullName: 'Bác Hùng', familyName: 'Nhà Bác Hùng');
    final u = await _await(t, old.auth.signInWithGoogle());
    await _await(t, old.family.createFamily(u));
    await _await(t, old.sync.stop());

    final d = _Device(backend, 'NEW')..fresh();
    await _pump(t, d);

    await _tapText(t, 'Bắt đầu');
    await _tapText(
      t,
      'Tiếp tục với Google',
      until: () => find.byType(SnackBar).evaluate().isNotEmpty,
    );

    expect(d.state.needsOnboarding, isFalse);
    expect(d.state.cloudFamilyId, old.state.cloudFamilyId);
    expect(find.text('Hôm nay'), findsWidgets);
    expect(find.text('Bạn muốn làm gì?'), findsNothing);
    expect(find.text('Tài khoản này chưa ở nhà nào.'), findsNothing);
    expect(find.text('Đã vào lại nhà Nhà Bác Hùng'), findsOneWidget);
    await _stop(t, d);
  });

  testWidgets(
      '4. "Bắt đầu" với tài khoản chưa có nhà: hỏi một lần, 3 lựa chọn và Đăng xuất; chưa ghi gì xuống máy',
      (t) async {
    final auth = FakeAuthService(fakeGoogleName: 'Nguyễn Hùng');
    final d = _Device(MemoryBackend(), 'A', auth: auth)..fresh();
    await _pump(t, d);

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');

    expect(d.state.needsOnboarding, isTrue);
    expect(d.state.isCloudBound, isFalse);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);
    expect(find.text('Xin chào, Nguyễn Hùng'), findsOneWidget);
    expect(find.text('Tài khoản này chưa ở nhà nào.'), findsOneWidget);
    expect(find.text('Tạo nhà mới'), findsOneWidget);
    expect(find.text('Tôi có mã mời'), findsOneWidget);
    expect(find.text('Dùng một mình trước'), findsOneWidget);

    await _tapText(t, 'Đăng xuất');
    expect(d.auth.currentUser, isNull);
    expect(find.text('Bắt đầu'), findsOneWidget);
  });

  testWidgets(
      '5. Tạo nhà mới: Bước 1/2 tên Google sẵn, giới tính trống; Bước 2/2 tên nhà trống có gợi ý; Mời người thân; Xong, vào nhà',
      (t) async {
    final auth = FakeAuthService(fakeGoogleName: 'Trần Minh Đức');
    final d = _Device(MemoryBackend(), 'A', auth: auth)..fresh();
    await _pump(t, d);

    final titles = <String>[];
    void seen(String title) {
      expect(find.text(title), findsOneWidget);
      titles.add(title);
    }

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');
    seen('Tài khoản này chưa ở nhà nào.');

    await _tapText(t, 'Tạo nhà mới');
    seen('Bạn là ai');
    expect(find.text('Bước 1/2'), findsOneWidget);
    final nameField =
        t.widget<TextField>(find.widgetWithText(TextField, 'Họ và tên'));
    expect(nameField.controller?.text, 'Trần Minh Đức');
    expect(
      t
          .widget<HubChoiceChips<PersonGender>>(
              find.byType(HubChoiceChips<PersonGender>))
          .value,
      isNull,
    );

    // Họ tên trống: báo ngay dưới ô, không sang bước 2.
    await t.enterText(find.widgetWithText(TextField, 'Họ và tên'), '  ');
    await _tapText(t, 'Tiếp tục');
    expect(find.text('Nhập họ và tên.'), findsOneWidget);
    expect(find.text('Bước 2/2'), findsNothing);
    await t.enterText(
        find.widgetWithText(TextField, 'Họ và tên'), 'Trần Minh Đức');

    await _tapText(t, 'Tiếp tục');
    seen('Nhà của bạn');
    expect(find.text('Bước 2/2'), findsOneWidget);
    final houseField =
        t.widget<TextField>(find.widgetWithText(TextField, 'Tên nhà'));
    expect(houseField.controller?.text, isEmpty);
    expect(houseField.decoration?.hintText, 'Nhà Đức');

    // Lùi từ Bước 2/2 về Bước 1/2, tên vẫn giữ.
    await t.binding.handlePopRoute();
    await _settle(t);
    expect(find.text('Bước 1/2'), findsOneWidget);
    await _tapText(t, 'Tiếp tục');

    await _tapText(t, 'Tạo nhà');
    seen('Mời người thân');
    expect(d.state.isCloudBound, isTrue);
    expect(d.state.needsOnboarding, isTrue);
    expect(find.text('Tạo mã mời'), findsOneWidget);
    expect(find.text('Thêm người chưa dùng app'), findsOneWidget);
    expect(find.text('Mời người vào nhà'), findsNothing);
    // Đúng 4 màn từ "Bạn muốn làm gì?" tới "Mời người thân".
    expect(titles.length, 4);

    // Đã tạo nhà: back không về Bước 2/2.
    await t.binding.handlePopRoute();
    await _settle(t);
    expect(find.text('Mời người thân'), findsOneWidget);

    await _tapText(
      t,
      'Xong, vào nhà',
      until: () => find.byType(SnackBar).evaluate().isNotEmpty,
    );
    expect(d.state.needsOnboarding, isFalse);
    expect(d.state.userProfile.fullName, 'Trần Minh Đức');
    expect(find.text('Đã tạo nhà Nhà Đức'), findsOneWidget);
    final fid = d.state.cloudFamilyId!;
    final fam = await _await(t, d.remote.getDoc('families', fid));
    expect(fam?['name'], 'Nhà Đức');
    final memberDoc = await _await(
      t,
      d.remote.getDoc('families/$fid/members', d.auth.currentUser!.uid),
    );
    expect(memberDoc?['name'], 'Trần Minh Đức');
    expect(
      d.state.allPersons.where((p) => p.fullName == 'Trần Minh Đức').length,
      1,
    );
    await _stop(t, d);
  });

  testWidgets(
      '5b. Tài khoản đã tạo đủ số nhà: "Tạo nhà" hiện bảng báo, không tạo nhà trên máy chủ',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tạo tài khoản');
    await t.enterText(find.widgetWithText(TextField, 'Tên của bạn'), 'Lê Văn Tư');
    await t.enterText(find.widgetWithText(TextField, 'Email'), 'tu@example.com');
    await t.enterText(find.widgetWithText(TextField, 'Mật khẩu'), 'secret123');
    await _tapText(t, 'Tạo tài khoản');
    final uid = d.auth.currentUser!.uid;
    await _await(
      t,
      d.remote.apply([
        UpsertOp('userUsage', uid, {'familiesCreated': 2}),
      ], deviceId: 'server'),
    );

    await _tapText(t, 'Tạo nhà mới');
    await _tapText(t, 'Tiếp tục');
    await t.enterText(find.widgetWithText(TextField, 'Tên nhà'), 'Nhà thứ ba');
    // Nút "Tạo nhà" còn xoay trong lúc bảng báo đang mở: không chờ yên hẳn.
    await t.ensureVisible(find.text('Tạo nhà').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Tạo nhà').last);
    for (var i = 0; i < 20; i++) {
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Bạn đã tạo đủ 2 gia đình'), findsOneWidget);
    expect(find.textContaining('Liên hệ người quản lý app'), findsOneWidget);
    await t.tap(find.text('Đã hiểu'));
    for (var i = 0; i < 10; i++) {
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pump(const Duration(milliseconds: 100));
    }
    // Bảng đã đóng, vẫn ở bước đặt tên nhà, nút hết xoay.
    expect(find.text('Đã hiểu'), findsNothing);
    expect(find.text('Tạo nhà'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(d.state.isCloudBound, isFalse);
    var families = <String, Map<String, dynamic>>{'x': {}};
    await t.runAsync(() async => families = await d.remote.fetchAll('families'));
    expect(families, isEmpty);
  });

  testWidgets(
      '6. Tạo tài khoản email có tên: lời chào và ô họ tên dùng tên đó; "Thêm người chưa dùng app" thêm vào ô Gắn với hồ sơ',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tạo tài khoản');
    await t.enterText(
        find.widgetWithText(TextField, 'Tên của bạn'), 'Phạm Thu Hà');
    await t.enterText(
        find.widgetWithText(TextField, 'Email'), 'ha@example.com');
    await t.enterText(find.widgetWithText(TextField, 'Mật khẩu'), 'secret123');
    await _tapText(t, 'Tạo tài khoản');

    expect(find.text('Xin chào, Phạm Thu Hà'), findsOneWidget);
    await _tapText(t, 'Tạo nhà mới');
    final nameField =
        t.widget<TextField>(find.widgetWithText(TextField, 'Họ và tên'));
    expect(nameField.controller?.text, 'Phạm Thu Hà');
    await _tapText(t, 'Tiếp tục');
    await t.enterText(find.widgetWithText(TextField, 'Tên nhà'), 'Nhà Hà Nội');
    await _tapText(t, 'Tạo nhà');
    expect(find.text('Mời người thân'), findsOneWidget);

    await _tapText(t, 'Thêm người chưa dùng app');
    await t.enterText(find.widgetWithText(TextField, 'Họ và tên'), 'Bé Na');
    await _tapText(t, 'Thêm');
    expect(find.text('Mời người thân'), findsOneWidget);
    expect(
      d.state.spaceSettings(AppSpace.family).members.map((m) => m.name),
      contains('Bé Na'),
    );
    await _tapText(t, 'Người vào tự có hồ sơ mới');
    expect(find.text('Bé Na'), findsWidgets);
    await _tapText(t, 'Bé Na');
    await _tapText(t, 'Tạo mã mời');
    expect(find.textContaining('Cho Bé Na'), findsOneWidget);

    await _tapText(t, 'Xong, vào nhà');
    expect(d.state.needsOnboarding, isFalse);
    expect(d.state.userProfile.fullName, 'Phạm Thu Hà');
    await _stop(t, d);
  });

  testWidgets(
      '7. Tôi có mã mời: mã tự viết hoa, xem trước tên nhà và quản trị, vào nhà không hỏi hồ sơ, SnackBar có số thành viên',
      (t) async {
    final backend = MemoryBackend();
    final aAuth = FakeAuthService(
      fakeGoogleEmail: 'a@example.com',
      fakeGoogleName: 'Ông A',
    );
    final a = _Device(backend, 'A', auth: aAuth)
      ..withLocalBook(fullName: 'Ông A', familyName: 'Nhà Ông Nội');
    final ua = await _await(t, a.auth.signInWithGoogle());
    final fid = await _await(t, a.family.createFamily(ua));
    final code = await _await(t, a.family.createInviteCode());

    final bAuth = FakeAuthService(
      fakeGoogleEmail: 'b@example.com',
      fakeGoogleName: 'Nguyễn Thị Lan',
    );
    // Tạo trước 1 uid để tài khoản Google của B (fake-uid-2) khác A (fake-uid-1).
    await _await(
      t,
      bAuth.registerWithEmail('skip@example.com', 'secret1', displayName: 'Skip'),
    );
    await _await(t, bAuth.signOut());
    final b = _Device(backend, 'B', auth: bAuth)..fresh();
    await _pump(t, b);

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');
    await _tapText(t, 'Tôi có mã mời');
    expect(find.text('Nhập mã mời'), findsOneWidget);

    // Mã sai: báo ngay, ở lại.
    await t.enterText(find.byKey(const ValueKey('onboarding_code_field')), 'zzzzzz');
    await _tapText(t, 'Tiếp tục');
    expect(find.text('Không có mã này. Kiểm tra lại.'), findsOneWidget);
    expect(find.text('Bạn sắp vào'), findsNothing);

    await t.enterText(
        find.byKey(const ValueKey('onboarding_code_field')), code.toLowerCase());
    await t.pump();
    expect(
      t
          .widget<TextField>(find.byKey(const ValueKey('onboarding_code_field')))
          .controller
          ?.text,
      code,
    );
    await _tapText(t, 'Tiếp tục');
    expect(find.text('Bạn sắp vào'), findsOneWidget);
    expect(find.text('Nhà Ông Nội'), findsOneWidget);
    expect(find.text('Quản trị: Ông A'), findsOneWidget);
    expect(find.textContaining('Mã này dành cho'), findsNothing);

    // "Nhập mã khác" về màn nhập mã, ô trống.
    await _tapText(t, 'Không phải nhà này? Nhập mã khác');
    expect(find.text('Nhập mã mời'), findsOneWidget);
    expect(
      t
          .widget<TextField>(find.byKey(const ValueKey('onboarding_code_field')))
          .controller
          ?.text,
      isEmpty,
    );
    await t.enterText(find.byKey(const ValueKey('onboarding_code_field')), code);
    await _tapText(t, 'Tiếp tục');

    // Chưa vào nhà nên không ghi sổ ngầm.
    expect(await b.store.readJson(FamilyHubState.storageKey), isNull);
    expect(find.widgetWithText(TextField, 'Họ và tên'), findsNothing);

    await _tapText(
      t,
      'Vào nhà',
      until: () => find.byType(SnackBar).evaluate().isNotEmpty,
    );

    expect(b.state.needsOnboarding, isFalse);
    expect(b.state.cloudFamilyId, fid);
    final serverMember = await _await(
      t,
      a.remote.getDoc('families/$fid/members', b.auth.currentUser!.uid),
    );
    expect(serverMember?['name'], 'Nguyễn Thị Lan');
    expect(find.text('Đã vào nhà Nhà Ông Nội (2 thành viên)'), findsOneWidget);

    await _await(t, a.sync.stop());
    await _stop(t, b);
  });

  testWidgets(
      '7b. Mã gắn hồ sơ: xem trước ghi "Mã này dành cho", vào nhà nối đúng hồ sơ, không tạo người trùng',
      (t) async {
    final backend = MemoryBackend();
    final aAuth = FakeAuthService(fakeGoogleName: 'Ông A');
    final a = _Device(backend, 'A', auth: aAuth)..fresh();
    a.state.completeOnboardingCreateNew(
      fullName: 'Ông A',
      familyName: 'Nhà Ông Nội',
      quickRelatives: const [
        (name: 'Trần Lan', relation: 'Vợ', gender: PersonGender.female, phone: ''),
      ],
    );
    final ua = await _await(t, a.auth.signInWithGoogle());
    final fid = await _await(t, a.family.createFamily(ua));
    final lan = a.state.allPersons.firstWhere((p) => p.fullName == 'Trần Lan');
    final code = await _await(
      t,
      a.family.createInviteCode(targetPersonId: lan.id, targetName: 'Trần Lan'),
    );

    final bAuth = FakeAuthService(fakeGoogleName: 'Lan Trần');
    await _await(
      t,
      bAuth.registerWithEmail('skip@example.com', 'secret1', displayName: 'Skip'),
    );
    await _await(t, bAuth.signOut());
    final b = _Device(backend, 'B', auth: bAuth)..fresh();
    await _pump(t, b);

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');
    await _tapText(t, 'Tôi có mã mời');
    await t.enterText(find.byKey(const ValueKey('onboarding_code_field')), code);
    await _tapText(t, 'Tiếp tục');
    expect(find.text('Mã này dành cho: Trần Lan'), findsOneWidget);
    await _tapText(t, 'Vào nhà');

    expect(b.state.needsOnboarding, isFalse);
    expect(b.state.myPersonId, lan.id);
    final members = await _await(t, a.remote.fetchAll('families/$fid/members'));
    expect(members[b.auth.currentUser!.uid]?['personId'], lan.id);
    expect(
      b.state.allPersons
          .where((p) => p.fullName == 'Trần Lan' || p.fullName == 'Lan Trần')
          .length,
      1,
    );
    await _await(t, a.sync.stop());
    await _stop(t, b);
  });

  testWidgets(
      '8. Lùi: từ "Bạn muốn làm gì?" hỏi "Thoát và đăng xuất?" (Huỷ ở lại, xác nhận về màn chào, không ghi gì); từ Bạn là ai và Nhập mã về màn chọn',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');
    expect(find.text('Tài khoản này chưa ở nhà nào.'), findsOneWidget);

    // Từ Bạn là ai: back về màn chọn, không hỏi.
    await _tapText(t, 'Tạo nhà mới');
    await t.binding.handlePopRoute();
    await _settle(t);
    expect(find.text('Thoát và đăng xuất?'), findsNothing);
    expect(find.text('Tài khoản này chưa ở nhà nào.'), findsOneWidget);

    // Từ Nhập mã: nút Quay lại về màn chọn.
    await _tapText(t, 'Tôi có mã mời');
    await t.tap(find.byTooltip('Quay lại'));
    await _settle(t);
    expect(find.text('Tài khoản này chưa ở nhà nào.'), findsOneWidget);

    await t.binding.handlePopRoute();
    await _settle(t);
    expect(find.text('Thoát và đăng xuất?'), findsOneWidget);
    await _tapText(t, 'Huỷ');
    expect(find.text('Tài khoản này chưa ở nhà nào.'), findsOneWidget);
    expect(d.auth.currentUser, isNotNull);

    await t.tap(find.byTooltip('Quay lại'));
    await _settle(t);
    await t.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Thoát và đăng xuất'),
    ));
    await _settle(t);

    expect(d.auth.currentUser, isNull);
    expect(d.state.needsOnboarding, isTrue);
    expect(find.text('Bắt đầu'), findsOneWidget);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNull);
  });

  testWidgets(
      '9. Cỡ chữ người cao tuổi: nút và tiêu đề lựa chọn giữ một dòng, không tràn màn hình',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d, textScale: 1.6);

    void oneLine(String label) {
      final textWidget = t.widget<Text>(find.text(label));
      expect(textWidget.maxLines, 1, reason: label);
      expect(textWidget.softWrap, isFalse, reason: label);
      expect(
        find.ancestor(of: find.text(label), matching: find.byType(FittedBox)),
        findsWidgets,
        reason: label,
      );
    }

    for (final label in ['Bắt đầu', 'Máy của ông bà', 'Dùng thử với dữ liệu mẫu']) {
      oneLine(label);
    }

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');
    for (final label in ['Tạo nhà mới', 'Tôi có mã mời', 'Dùng một mình trước']) {
      oneLine(label);
    }
    await _tapText(t, 'Tạo nhà mới');
    oneLine('Tiếp tục');
    expect(t.takeException(), isNull);
  });

  testWidgets(
      '9b. Dùng một mình trước: tài khoản có tên thì vào app ngay, không lên máy chủ',
      (t) async {
    final auth = FakeAuthService(fakeGoogleName: 'Đỗ Minh');
    final d = _Device(MemoryBackend(), 'A', auth: auth)..fresh();
    await _pump(t, d);

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');
    await _tapText(t, 'Dùng một mình trước');

    expect(d.state.needsOnboarding, isFalse);
    expect(d.state.isCloudBound, isFalse);
    expect(d.state.userProfile.fullName, 'Đỗ Minh');
    expect(find.text('Hôm nay'), findsWidgets);
  });

  test('10. findFamily và joinWithCodeDetails đọc tên nhà và số thành viên, có fallback Gia đình',
      () async {
    final backend = MemoryBackend();
    final a = _Device(backend, 'A')
      ..withLocalBook(fullName: 'Ông A', familyName: 'Nhà Họ Lê');
    final ua = await a.auth.signInWithGoogle();
    final fid = await a.family.createFamily(ua);
    final code = await a.family.createInviteCode();

    final bAuth = FakeAuthService();
    await bAuth.registerWithEmail('skip@example.com', 'secret1', displayName: 'S');
    await bAuth.signOut();
    final b = _Device(backend, 'B', auth: bAuth)..fresh();
    final ub = await b.auth.signInWithGoogle();

    final outcome = await b.family.joinWithCodeDetails(ub, code, displayName: 'Cô B');
    expect(outcome.result, JoinResult.joined);
    expect(outcome.familyName, 'Nhà Họ Lê');
    expect(outcome.memberCount, 2);

    final membership = await b.family.findFamily(ub);
    expect(membership?.familyId, fid);
    expect(membership?.familyName, 'Nhà Họ Lê');

    // Khi xoá tên nhà trên server, fallback về 'Gia đình'
    await a.remote.apply([UpsertOp('families', fid, {'name': ''})], deviceId: 'A');
    final fallbackMembership = await b.family.findFamily(ub);
    expect(fallbackMembership?.familyName, 'Gia đình');

    await b.family.signOutAndClear();
    final already = await b.family.joinWithCodeDetails(ub, code);
    expect(already.result, JoinResult.alreadyMember);
    expect(already.familyName, 'Gia đình');
    expect(already.memberCount, 2);

    await a.sync.stop();
    await b.sync.stop();
  });

  testWidgets(
      '11. Lỗi hàm callable khi vào nhà bằng mã mời: hết loading ngay, báo lỗi tiếng Việt, không tạo nhà ngầm',
      (t) async {
    final scripted = _ScriptedFamilyInviteClient();
    final d = _Device(MemoryBackend(), 'A', inviteClient: scripted)..fresh();
    await _pump(t, d);

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');
    await _tapText(t, 'Tôi có mã mời');
    await t.enterText(
        find.byKey(const ValueKey('onboarding_code_field')), 'ABC123');
    await _tapText(t, 'Tiếp tục');
    expect(find.text('Bạn sắp vào'), findsOneWidget);

    // 11a. Chưa deploy callable: đang chờ thì có vòng quay, lỗi thì tắt ngay.
    final pending = Completer<FamilyInviteRedeemResponse>();
    scripted.onRedeem = () => pending.future;
    await t.tap(find.text('Vào nhà').last);
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    pending.completeError(
      const InviteCallFailureException(
        'Máy chủ chưa bật tính năng kiểm tra mã mời. Cập nhật hoặc thử lại sau.',
        code: 'unimplemented',
      ),
    );
    await _settle(t);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text(
        'Máy chủ chưa bật tính năng kiểm tra mã mời. Cập nhật hoặc thử lại sau.',
      ),
      findsOneWidget,
    );
    expect(find.text('Nhập mã mời'), findsOneWidget);
    expect(d.state.needsOnboarding, isTrue);
    expect(d.state.isCloudBound, isFalse);
    expect(d.state.cloudFamilyId, isNull);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);

    // 11b. Mất mạng: về ô mã, báo lỗi, thử lại được.
    scripted.onRedeem = () => Future.error(
          const InviteCallFailureException(
            'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.',
            code: 'unavailable',
          ),
        );
    await _tapText(t, 'Tiếp tục');
    await _tapText(t, 'Vào nhà');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text('Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.'),
      findsOneWidget,
    );
    expect(d.state.needsOnboarding, isTrue);
    expect(d.state.cloudFamilyId, isNull);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);
  });
}
