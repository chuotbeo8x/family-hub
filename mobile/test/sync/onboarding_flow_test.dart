import 'dart:async';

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
      const FamilyInvitePreview(status: InvitePreviewStatus.notFound);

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

  CloudServices get services =>
      CloudServices(auth: auth, family: family, sync: sync);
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
      '1. Màn chào có Firebase hiện đúng 5 lựa chọn ("Đăng nhập", "Tạo gia đình mới", "Vào nhà bằng mã mời", "Máy của ông bà", "Dùng thử")',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);

    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(find.text('Tạo gia đình mới'), findsOneWidget);
    expect(find.text('Vào nhà bằng mã mời'), findsOneWidget);
    expect(find.text('Máy của ông bà'), findsOneWidget);
    expect(find.text('Dùng thử'), findsOneWidget);

    expect(find.text('Tôi có mã mời'), findsNothing);
    expect(find.text('Tạo sổ gia đình mới'), findsNothing);
    expect(find.text('Dùng thử, không cần tài khoản'), findsNothing);
  });

  testWidgets(
      '2. Màn chào không có Firebase chỉ hiện đúng 2 lựa chọn ("Dùng một mình trên máy này", "Dùng thử"), ẩn cả "Máy của ông bà" lẫn "Tôi có mã mời"',
      (t) async {
    final store = MemoryKeyValueStore();
    final state = FamilyHubState(storage: store);
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(FamilyHubApp(initialState: state));
    await t.pumpAndSettle();

    expect(find.text('Dùng một mình trên máy này'), findsOneWidget);
    expect(find.text('Dùng thử'), findsOneWidget);

    expect(find.text('Máy của ông bà'), findsNothing);
    expect(find.text('Tôi có mã mời'), findsNothing);
    expect(find.text('Đăng nhập'), findsNothing);
    expect(find.text('Tạo gia đình mới'), findsNothing);
    expect(find.text('Vào nhà bằng mã mời'), findsNothing);
    expect(find.text('Xem thử trước với dữ liệu mẫu'), findsNothing);

    // Chạm "Dùng một mình trên máy này" sang bước "Hồ sơ của bạn", lùi về thẳng màn chào
    await _tapText(t, 'Dùng một mình trên máy này');
    expect(find.text('Hồ sơ của bạn'), findsOneWidget);
    final genderChips =
        t.widget<HubChoiceChips<PersonGender>>(find.byType(HubChoiceChips<PersonGender>));
    expect(genderChips.value, isNull);
    final provincePicker =
        t.widget<HubProvincePicker>(find.byType(HubProvincePicker));
    expect(provincePicker.value, isEmpty);

    await t.tap(find.byTooltip('Quay lại'));
    await _settle(t);
    expect(find.text('Dùng một mình trên máy này'), findsOneWidget);
    expect(find.text('Thoát và đăng xuất?'), findsNothing);
  });

  testWidgets(
      '3. Bấm "Đăng nhập" với tài khoản đã có nhà trên server: vào nhà luôn và hiện SnackBar "Đã vào lại nhà <tên nhà>"',
      (t) async {
    final backend = MemoryBackend();
    final old = _Device(backend, 'OLD')
      ..withLocalBook(fullName: 'Bác Hùng', familyName: 'Nhà Bác Hùng');
    final u = await _await(t, old.auth.signInWithGoogle());
    await _await(t, old.family.createFamily(u));
    await _await(t, old.sync.stop());

    final d = _Device(backend, 'NEW')..fresh();
    await _pump(t, d);

    await _tapText(t, 'Đăng nhập');
    await _tapText(
      t,
      'Tiếp tục với Google',
      until: () => find.byType(SnackBar).evaluate().isNotEmpty,
    );

    expect(d.state.needsOnboarding, isFalse);
    expect(d.state.cloudFamilyId, old.state.cloudFamilyId);
    expect(find.text('Hôm nay'), findsWidgets);
    expect(find.text('Hồ sơ của bạn'), findsNothing);
    expect(find.text('Đã vào lại nhà Nhà Bác Hùng'), findsOneWidget);
    await _stop(t, d);
  });

  testWidgets(
      '4. Bấm "Đăng nhập" với tài khoản chưa có nhà: hiện bước hỏi "Tạo gia đình mới" hay "Vào nhà bằng mã"',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);

    await _tapText(t, 'Đăng nhập');
    await _tapText(t, 'Tiếp tục với Google');

    expect(d.state.needsOnboarding, isTrue);
    expect(d.state.isCloudBound, isFalse);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);
    expect(find.text('Tạo gia đình mới'), findsOneWidget);
    expect(find.text('Vào nhà bằng mã'), findsOneWidget);
  });

  testWidgets(
      '5. Đăng nhập Google (chưa có nhà): sang bước "Hồ sơ của bạn" điền sẵn tên Google, giới tính để trống (chưa chọn Nam hay Nữ), tỉnh dùng HubProvincePicker để trống',
      (t) async {
    final auth = FakeAuthService(fakeGoogleName: 'Trần Minh Đức');
    final d = _Device(MemoryBackend(), 'A', auth: auth)..fresh();
    await _pump(t, d);

    await _tapText(t, 'Tạo gia đình mới');
    await _tapText(t, 'Tiếp tục với Google');

    expect(find.text('Hồ sơ của bạn'), findsOneWidget);
    final nameField = t.widget<TextField>(
      find.widgetWithText(TextField, 'Họ và tên'),
    );
    expect(nameField.controller?.text, 'Trần Minh Đức');

    final genderChips = t.widget<HubChoiceChips<PersonGender>>(
      find.byType(HubChoiceChips<PersonGender>),
    );
    expect(genderChips.value, isNull);

    final provincePicker = t.widget<HubProvincePicker>(
      find.byType(HubProvincePicker),
    );
    expect(provincePicker.value, isEmpty);
    expect(find.text('Chọn tỉnh, thành phố'), findsOneWidget);

    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);
  });

  testWidgets(
      '6. Tạo tài khoản bằng email đã nhập tên: sang bước "Hồ sơ của bạn" KHÔNG hỏi lại ô "Họ và tên"',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);

    await _tapText(t, 'Tạo gia đình mới');
    // Chuyển sang chế độ đăng ký tài khoản
    await _tapText(t, 'Tạo tài khoản');
    await t.enterText(
      find.widgetWithText(TextField, 'Tên của bạn'),
      'Phạm Thu Hà',
    );
    await t.enterText(
      find.widgetWithText(TextField, 'Email'),
      'ha@example.com',
    );
    await t.enterText(
      find.widgetWithText(TextField, 'Mật khẩu'),
      'secret123',
    );
    await _tapText(t, 'Tạo tài khoản');

    expect(find.text('Hồ sơ của bạn'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Họ và tên'), findsNothing);
    expect(find.text('Họ và tên'), findsNothing);
    expect(find.text('Phạm Thu Hà'), findsWidgets);

    await _tapText(t, 'Tiếp tục');
    expect(find.text('Tổ ấm & người thân'), findsOneWidget);
    // Khi chưa chọn giới tính hiện cả 2 chip + Thêm Vợ và + Thêm Chồng
    expect(find.text('+ Thêm Vợ'), findsOneWidget);
    expect(find.text('+ Thêm Chồng'), findsOneWidget);

    await _tapText(t, 'Hoàn tất');
    expect(d.state.needsOnboarding, isFalse);
    expect(d.state.userProfile.fullName, 'Phạm Thu Hà');
    final fid = d.state.cloudFamilyId!;
    final memberDoc = await _await(
      t,
      d.remote.getDoc('families/$fid/members', d.auth.currentUser!.uid),
    );
    expect(memberDoc?['name'], 'Phạm Thu Hà');
    await _stop(t, d);
  });

  testWidgets(
      '7. Vào nhà bằng mã mời đi qua bước "Hồ sơ của bạn", dùng tên hồ sơ cho families/{fid}/members/{uid}.name, lưu hồ sơ người, và hiện SnackBar "Đã vào nhà <tên nhà>" kèm số thành viên',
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
      fakeGoogleName: 'Google Tên Cũ',
    );
    // Tạo trước 1 uid để tài khoản Google của B (fake-uid-2) khác A (fake-uid-1).
    await _await(
      t,
      bAuth.registerWithEmail('skip@example.com', 'secret1', displayName: 'Skip'),
    );
    await _await(t, bAuth.signOut());
    final b = _Device(backend, 'B', auth: bAuth)..fresh();
    await _pump(t, b);

    await _tapText(t, 'Vào nhà bằng mã mời');
    await _tapText(t, 'Tiếp tục với Google');

    expect(find.text('Hồ sơ của bạn'), findsOneWidget);
    await t.enterText(
      find.widgetWithText(TextField, 'Họ và tên'),
      'Nguyễn Thị Lan',
    );
    await t.enterText(
      find.widgetWithText(TextField, 'Tên gọi ở nhà (tuỳ chọn)'),
      'Cô Lan',
    );
    await _tapText(t, 'Nữ');
    await t.enterText(
      find.widgetWithText(TextField, 'Số điện thoại'),
      '0912345678',
    );
    await _tapText(t, 'Chọn tỉnh, thành phố');
    await t.enterText(find.widgetWithText(TextField, 'Tìm'), 'Đà Nẵng');
    await _settle(t);
    await _tapText(t, 'Đà Nẵng');

    // Chưa vào nhà nên tuyệt đối không ghi sổ ngầm xuống storage
    expect(await b.store.readJson(FamilyHubState.storageKey), isNull);

    await _tapText(t, 'Tiếp tục');
    expect(find.text('Vào nhà bằng mã mời'), findsOneWidget);
    await t.enterText(
      find.widgetWithText(TextField, 'Mã mời'),
      code,
    );
    await _tapText(
      t,
      'Vào nhà',
      until: () => find.byType(SnackBar).evaluate().isNotEmpty,
    );

    expect(b.state.needsOnboarding, isFalse);
    expect(b.state.cloudFamilyId, fid);
    expect(b.state.userProfile.fullName, 'Nguyễn Thị Lan');
    expect(b.state.userProfile.nickname, 'Cô Lan');
    expect(b.state.userProfile.gender, PersonGender.female);
    expect(b.state.userProfile.phone, '0912345678');
    expect(b.state.userProfile.province, 'Đà Nẵng');

    final person = b.state.personForId(b.state.myPersonId);
    expect(person?.fullName, 'Nguyễn Thị Lan');
    expect(person?.province, 'Đà Nẵng');
    expect(person?.phone, '0912345678');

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
      '8. Bấm lùi từ bước "Hồ sơ của bạn" (và từ màn chọn sau đăng nhập) hỏi "Thoát và đăng xuất?"; chọn Huỷ thì ở lại; xác nhận thì đăng xuất Firebase, quay về màn chào, và storage vẫn trống (không tạo sổ ngầm)',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);

    // 8a. Từ bước "Hồ sơ của bạn"
    await _tapText(t, 'Tạo gia đình mới');
    await _tapText(t, 'Tiếp tục với Google');
    expect(find.text('Hồ sơ của bạn'), findsOneWidget);
    await t.enterText(
      find.widgetWithText(TextField, 'Số điện thoại'),
      '0909000111',
    );

    // Bấm nút Back trên header
    await t.tap(find.byTooltip('Quay lại'));
    await _settle(t);
    expect(find.text('Thoát và đăng xuất?'), findsOneWidget);

    // Chọn Huỷ -> ở lại
    await _tapText(t, 'Huỷ');
    expect(find.text('Hồ sơ của bạn'), findsOneWidget);
    expect(d.auth.currentUser, isNotNull);
    final phoneField = t.widget<TextField>(
      find.widgetWithText(TextField, 'Số điện thoại'),
    );
    expect(phoneField.controller?.text, '0909000111');

    // Bấm Back hệ thống qua PopScope
    await t.binding.handlePopRoute();
    await _settle(t);
    expect(find.text('Thoát và đăng xuất?'), findsOneWidget);

    // Xác nhận Thoát và đăng xuất
    await t.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Thoát và đăng xuất'),
    ));
    await _settle(t);

    expect(d.auth.currentUser, isNull);
    expect(d.state.needsOnboarding, isTrue);
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNull);

    // 8b. Từ màn chọn sau đăng nhập (_step == 3)
    await _tapText(t, 'Đăng nhập');
    await _tapText(t, 'Tiếp tục với Google');
    expect(find.text('Vào nhà bằng mã'), findsOneWidget);
    expect(d.auth.currentUser, isNotNull);

    await t.binding.handlePopRoute();
    await _settle(t);
    expect(find.text('Thoát và đăng xuất?'), findsOneWidget);

    await t.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Thoát và đăng xuất'),
    ));
    await _settle(t);

    expect(d.auth.currentUser, isNull);
    expect(d.state.needsOnboarding, isTrue);
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNull);
  });

  testWidgets(
      '9. Cỡ chữ người cao tuổi: các tiêu đề lựa chọn và nút giữ một dòng, không tràn màn hình',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d, textScale: 1.6);

    for (final label in [
      'Đăng nhập',
      'Tạo gia đình mới',
      'Vào nhà bằng mã mời',
      'Máy của ông bà',
      'Dùng thử',
    ]) {
      final textWidget = t.widget<Text>(find.text(label));
      expect(textWidget.maxLines, 1);
      expect(textWidget.softWrap, isFalse);
      expect(
        find.ancestor(of: find.text(label), matching: find.byType(FittedBox)),
        findsOneWidget,
      );
    }

    await _tapText(t, 'Tạo gia đình mới');
    await _tapText(t, 'Tiếp tục với Google');

    final contText = t.widget<Text>(find.text('Tiếp tục'));
    expect(contText.maxLines, 1);
    expect(contText.softWrap, isFalse);
    expect(t.takeException(), isNull);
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

    await _tapText(t, 'Vào nhà bằng mã mời');
    await _tapText(t, 'Tiếp tục với Google');
    await t.enterText(find.widgetWithText(TextField, 'Họ và tên'), 'Cô Lan');
    await _tapText(t, 'Tiếp tục');
    expect(find.text('Vào nhà bằng mã mời'), findsOneWidget);

    await t.enterText(find.widgetWithText(TextField, 'Mã mời'), 'ABC123');

    // 11a. Chưa deploy callable (unimplemented) + kiểm tra trạng thái đang loading rồi tắt ngay.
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
    expect(d.state.needsOnboarding, isTrue);
    expect(d.state.isCloudBound, isFalse);
    expect(d.state.cloudFamilyId, isNull);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);

    // 11b. Mất mạng / quá thời gian (unavailable) -> hết loading, giữ ở form để thử lại.
    scripted.onRedeem = () => Future.error(
          const InviteCallFailureException(
            'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.',
            code: 'unavailable',
          ),
        );
    await _tapText(t, 'Vào nhà');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text('Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.'),
      findsOneWidget,
    );
    expect(d.state.needsOnboarding, isTrue);
    expect(d.state.cloudFamilyId, isNull);

    // 11c. Lỗi nội bộ server (internal) -> hết loading, không tạo nhà ngầm.
    scripted.onRedeem = () => Future.error(
          const InviteCallFailureException(
            'Máy chủ đang gặp sự cố khi kiểm tra mã mời. Thử lại sau.',
            code: 'internal',
          ),
        );
    await _tapText(t, 'Vào nhà');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text('Máy chủ đang gặp sự cố khi kiểm tra mã mời. Thử lại sau.'),
      findsOneWidget,
    );
    expect(d.state.needsOnboarding, isTrue);
    expect(d.state.cloudFamilyId, isNull);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);
  });
}
