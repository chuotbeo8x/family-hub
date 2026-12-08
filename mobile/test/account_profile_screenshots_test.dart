import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/hub_select.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/members/presentation/member_profile_screen.dart';
import 'package:family_hub/features/onboarding/presentation/onboarding_screen.dart';
import 'package:family_hub/features/settings/presentation/account_sync_section.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const bool _captureScreenshots = bool.fromEnvironment('CAPTURE_SCREENSHOTS');

String _resolveAssetPath(String relativeFromMobile) {
  if (File(relativeFromMobile).existsSync()) return relativeFromMobile;
  final fromRepoRoot = 'mobile/$relativeFromMobile';
  if (File(fromRepoRoot).existsSync()) return fromRepoRoot;
  return relativeFromMobile;
}

String _resolveOutputDirPath() {
  if (Directory('../docs').existsSync()) {
    return '../docs/ui-audit/2026-12-05-tai-khoan-ho-so';
  }
  if (Directory('docs').existsSync()) {
    return 'docs/ui-audit/2026-12-05-tai-khoan-ho-so';
  }
  return '../docs/ui-audit/2026-12-05-tai-khoan-ho-so';
}

Future<void> _loadFontFamily(String family, List<String> paths) async {
  final loader = FontLoader(family);
  var added = 0;
  for (final path in paths) {
    final file = File(path);
    if (await file.exists()) {
      final bytes = await file.readAsBytes();
      loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      added++;
    }
  }
  if (added > 0) {
    await loader.load();
  }
}

Future<void> _loadFontsForScreenshots() async {
  await _loadFontFamily(AppTheme.fontFamily, [
    _resolveAssetPath('assets/fonts/google_sans_flex/GoogleSansFlex-Regular.ttf'),
    _resolveAssetPath('assets/fonts/google_sans_flex/GoogleSansFlex-Medium.ttf'),
    _resolveAssetPath('assets/fonts/google_sans_flex/GoogleSansFlex-SemiBold.ttf'),
    _resolveAssetPath('assets/fonts/google_sans_flex/GoogleSansFlex-Bold.ttf'),
  ]);

  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  final materialFontsDir = '$flutterRoot/bin/cache/artifacts/material_fonts';
  await _loadFontFamily('MaterialIcons', [
    '$materialFontsDir/MaterialIcons-Regular.otf',
  ]);
  await _loadFontFamily('Roboto', [
    '$materialFontsDir/Roboto-Regular.ttf',
    '$materialFontsDir/Roboto-Medium.ttf',
    '$materialFontsDir/Roboto-Bold.ttf',
  ]);
}

class _Device {
  _Device(this.backend, this.id, {FakeAuthService? auth})
      : auth = auth ?? FakeAuthService();

  final MemoryBackend backend;
  final String id;
  final FakeAuthService auth;
  final store = MemoryKeyValueStore();
  late final FamilyHubState state;
  late final MemoryRemoteStore remote;
  late final SyncEngine sync;
  late final CloudFamilyService family;

  void fresh() {
    state = FamilyHubState(storage: store);
    _wire();
  }

  void withLocalBook({
    String fullName = 'Trần Thuỳ Linh',
    String nickname = 'Linh',
    PersonGender? gender = PersonGender.female,
    String birthDate = '12/04/1992',
    String phone = '0912345678',
    String province = 'Đà Nẵng',
    String familyName = 'Nhà Linh',
  }) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: fullName,
      nickname: nickname,
      gender: gender,
      birthDate: birthDate,
      phone: phone,
      province: province,
      familyName: familyName,
    );
    _wire();
  }

  void _wire() {
    remote = MemoryRemoteStore.client(backend, id);
    sync = SyncEngine(state: state, remote: remote, local: store, deviceId: id);
    family = CloudFamilyService(remote: remote, state: state, sync: sync);
  }

  CloudServices get services =>
      CloudServices(auth: auth, family: family, sync: sync);
}

Future<void> _settle(WidgetTester t, {bool Function()? until}) async {
  for (var i = 0; i < 40 && !(until?.call() ?? false); i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle();
}

Future<T> _awaitFuture<T>(WidgetTester t, Future<T> future) async {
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

Future<void> _tapText(WidgetTester t, String text) async {
  final finder = find.text(text).last;
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await _settle(t);
}

Future<void> _precacheWelcomeAssets(WidgetTester t) async {
  if (!_captureScreenshots) return;
  final onboarding = find.byType(OnboardingScreen);
  if (onboarding.evaluate().isEmpty) return;
  final ctx = t.element(onboarding.first);
  await t.runAsync(() async {
    await Future.wait([
      precacheImage(const AssetImage('assets/brand/giaky_mark_white.png'), ctx),
      precacheImage(
          const AssetImage('assets/brand/giaky_wordmark_white.png'), ctx),
    ]);
  });
  await t.pump();
}

Future<void> _preparePhoneViewport(WidgetTester t) async {
  testerResetCleanup(t);
  t.view.physicalSize = const Size(390, 844) * 2;
  t.view.devicePixelRatio = 2.0;
}

void testerResetCleanup(WidgetTester t) {
  addTearDown(t.view.reset);
}

Future<void> _capturePng(
  WidgetTester t,
  GlobalKey boundaryKey,
  String filename,
) async {
  if (!_captureScreenshots) return;
  await t.pump();
  await t.runAsync(() async {
    final boundary =
        boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final bytes = byteData!.buffer.asUint8List();
    final dir = Directory(_resolveOutputDirPath());
    await dir.create(recursive: true);
    await File('${dir.path}/$filename').writeAsBytes(bytes, flush: true);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (_captureScreenshots) {
      await _loadFontsForScreenshots();
    }
  });

  testWidgets('01. Màn chào có Firebase (Bắt đầu, Máy của ông bà)', (t) async {
    await _preparePhoneViewport(t);
    final d = _Device(MemoryBackend(), 'S1')..fresh();
    addTearDown(() async {
      await _awaitFuture(t, d.sync.stop());
      d.state.dispose();
    });
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: FamilyHubApp(initialState: d.state, cloud: d.services),
      ),
    );
    await _settle(t);
    await _precacheWelcomeAssets(t);

    expect(find.text('Bắt đầu'), findsOneWidget);
    expect(find.text('Máy của ông bà'), findsOneWidget);
    expect(find.text('Dùng thử với dữ liệu mẫu'), findsOneWidget);
    expect(t.takeException(), isNull);

    await _capturePng(t, key, '01-welcome-firebase.png');
  });

  testWidgets('02. Màn chào không có Firebase (Bắt đầu, Dùng thử)', (t) async {
    await _preparePhoneViewport(t);
    final state = FamilyHubState(storage: MemoryKeyValueStore());
    addTearDown(state.dispose);
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: FamilyHubApp(initialState: state),
      ),
    );
    await _settle(t);
    await _precacheWelcomeAssets(t);

    expect(find.text('Bắt đầu'), findsOneWidget);
    expect(find.text('Dùng thử với dữ liệu mẫu'), findsOneWidget);
    expect(find.text('Máy của ông bà'), findsNothing);
    expect(find.text('Đăng nhập'), findsNothing);
    expect(find.text('Tôi có mã mời'), findsNothing);
    expect(t.takeException(), isNull);

    await _capturePng(t, key, '02-welcome-no-firebase.png');
  });

  testWidgets('03. Màn chọn sau đăng nhập', (t) async {
    await _preparePhoneViewport(t);
    final d = _Device(MemoryBackend(), 'S3')..fresh();
    addTearDown(() async {
      await _awaitFuture(t, d.sync.stop());
      d.state.dispose();
    });
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: FamilyHubApp(initialState: d.state, cloud: d.services),
      ),
    );
    await _settle(t);

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');

    expect(find.text('Tài khoản này chưa ở nhà nào.'), findsOneWidget);
    expect(find.text('Tạo nhà mới'), findsOneWidget);
    expect(find.text('Tôi có mã mời'), findsOneWidget);
    expect(find.text('Dùng một mình trước'), findsOneWidget);
    expect(t.takeException(), isNull);

    await _capturePng(t, key, '03-post-login-chooser.png');
  });

  testWidgets('04. Bước "Bạn là ai" chế độ thường', (t) async {
    await _preparePhoneViewport(t);
    final auth = FakeAuthService(fakeGoogleName: 'Nguyễn Minh Anh');
    final d = _Device(MemoryBackend(), 'S4', auth: auth)..fresh();
    addTearDown(() async {
      await _awaitFuture(t, d.sync.stop());
      d.state.dispose();
    });
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: FamilyHubApp(initialState: d.state, cloud: d.services),
      ),
    );
    await _settle(t);

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');
    await _tapText(t, 'Tạo nhà mới');

    expect(find.text('Bạn là ai'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Nguyễn Minh Anh'), findsOneWidget);
    final genderChips = t.widget<HubChoiceChips<PersonGender>>(
      find.byType(HubChoiceChips<PersonGender>),
    );
    expect(genderChips.value, isNull);
    // Quê quán, ngày sinh để sau (L-006): màn này chỉ hỏi tên và giới tính.
    expect(find.byType(HubProvincePicker), findsNothing);
    expect(find.text('Ngày sinh, quê quán: thêm sau trong Hồ sơ.'),
        findsOneWidget);
    expect(t.takeException(), isNull);

    await _capturePng(t, key, '04-profile-step-normal.png');
  });

  testWidgets('05. Bước "Bạn là ai" chế độ Người cao tuổi', (t) async {
    await _preparePhoneViewport(t);
    final auth = FakeAuthService(fakeGoogleName: 'Nguyễn Văn Hùng');
    final d = _Device(MemoryBackend(), 'S5', auth: auth)..fresh();
    d.state.toggleSeniorMode(true);
    d.state.updateAppSettings(
      d.state.appSettings.copyWith(textScale: 1.6),
    );
    addTearDown(() async {
      await _awaitFuture(t, d.sync.stop());
      d.state.dispose();
    });
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: FamilyHubApp(initialState: d.state, cloud: d.services),
      ),
    );
    await _settle(t);

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');
    await _tapText(t, 'Tạo nhà mới');

    expect(find.text('Bạn là ai'), findsOneWidget);
    final profileTheme = Theme.of(t.element(find.text('Bạn là ai')));
    expect(
      profileTheme.inputDecorationTheme.floatingLabelBehavior,
      FloatingLabelBehavior.always,
    );
    expect(profileTheme.inputDecorationTheme.filled, isTrue);
    expect(profileTheme.inputDecorationTheme.border, isA<OutlineInputBorder>());
    final contText = t.widget<Text>(find.text('Tiếp tục'));
    expect(contText.maxLines, 1);
    expect(contText.softWrap, isFalse);
    expect(
      find.ancestor(of: find.text('Tiếp tục'), matching: find.byType(FittedBox)),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);

    await _capturePng(t, key, '05-profile-step-senior.png');
  });

  testWidgets('06. Cài đặt -> Tab Cá nhân', (t) async {
    await _preparePhoneViewport(t);
    final backend = MemoryBackend();
    final auth = FakeAuthService(
      fakeGoogleEmail: 'linh.tran@gmail.com',
      fakeGoogleName: 'Trần Thuỳ Linh',
    );
    final d = _Device(backend, 'S6', auth: auth)..withLocalBook();
    final user = await _awaitFuture(t, d.auth.signInWithGoogle());
    await _awaitFuture(t, d.family.createFamily(user));
    await _awaitFuture(t, d.sync.flush());

    addTearDown(() async {
      await _awaitFuture(t, d.sync.stop());
      d.state.dispose();
    });

    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: CloudScope(
          services: d.services,
          child: FamilyHubScope(
            state: d.state,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              home: const SettingsScreen(initialTab: 1),
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    expect(find.text('Trần Thuỳ Linh'), findsWidgets);
    expect(find.text('Tài khoản'), findsOneWidget);
    expect(find.text('Tài khoản & đồng bộ'), findsNothing);
    expect(find.text('linh.tran@gmail.com'), findsOneWidget);
    expect(find.text('Tôi trên cây gia phả'), findsOneWidget);
    expect(t.takeException(), isNull);

    await _capturePng(t, key, '06-settings-personal-tab.png');

    await t.scrollUntilVisible(
      find.text('Chưa chọn · chờ 48 giờ'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Chưa chọn · chờ 48 giờ'), findsOneWidget);
    await t.scrollUntilVisible(
      find.byTooltip('Sửa hồ sơ'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(find.byTooltip('Sửa hồ sơ'));
    await t.pumpAndSettle();

    // Kiểm tra thêm form Sửa hồ sơ có Giới tính + Tỉnh + Email chỉ đọc
    await t.tap(find.byTooltip('Sửa hồ sơ'));
    await _settle(t);
    expect(find.text('Hồ sơ cá nhân'), findsOneWidget);
    expect(find.text('Giới tính'), findsOneWidget);
    expect(find.byType(HubProvincePicker), findsOneWidget);
    final emailField = t.widget<TextField>(
      find.widgetWithText(TextField, 'Email'),
    );
    expect(emailField.readOnly, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('07. Thẻ AccountSyncSection đã kết nối (Đăng xuất nút thường) và trang Rời hoặc xoá nhà', (t) async {
    await _preparePhoneViewport(t);
    final backend = MemoryBackend();
    final auth = FakeAuthService();
    final d = _Device(backend, 'S7', auth: auth)
      ..withLocalBook(
        fullName: 'Lê Văn An',
        nickname: 'An',
        gender: PersonGender.male,
        birthDate: '05/06/1988',
        phone: '0901234567',
        province: 'Hà Nội',
        familyName: 'Nhà An',
      );
    final user = await _awaitFuture(
      t,
      d.auth.registerWithEmail(
        'an.le@gmail.com',
        'secret123',
        displayName: 'Lê Văn An',
      ),
    );
    await _awaitFuture(t, d.family.createFamily(user));
    await _awaitFuture(t, d.sync.flush());

    addTearDown(() async {
      await _awaitFuture(t, d.sync.stop());
      d.state.dispose();
    });

    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: CloudScope(
          services: d.services,
          child: FamilyHubScope(
            state: d.state,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              home: Scaffold(
                appBar: AppBar(title: const Text('Cài đặt')),
                body: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    HubSpacing.md,
                    HubSpacing.xs,
                    HubSpacing.md,
                    HubSpacing.xl,
                  ),
                  child: const AccountSyncSection(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    final signOutFinder = find.widgetWithText(OutlinedButton, 'Đăng xuất');
    expect(signOutFinder, findsOneWidget);
    // L-001: Đăng xuất là nút thường, không đỏ (không phải rời nhà).
    final signOutStyle = t.widget<OutlinedButton>(signOutFinder).style;
    expect(
      signOutStyle?.side?.resolve({})?.color,
      isNot(AppTheme.loveRose.withValues(alpha: 0.45)),
    );
    expect(
      signOutStyle?.foregroundColor?.resolve({}),
      isNot(AppTheme.accentText(
        t.element(signOutFinder),
        AppTheme.loveRose,
      )),
    );
    expect(find.text('Liên kết Google'), findsOneWidget);
    // Mời người và Rời/Xoá nhà đã chuyển khỏi thẻ tài khoản.
    expect(find.text('Tạo mã mời'), findsNothing);
    expect(find.text('Xoá nhà'), findsNothing);
    expect(find.text('Rời nhà'), findsNothing);
    expect(t.takeException(), isNull);

    await _capturePng(t, key, '07-account-connected.png');

    // Trang "Rời hoặc xoá nhà": quản trị duy nhất thấy nút Xoá nhà viền đỏ.
    unawaited(openFamilyLeavePage(
      t.element(find.byType(AccountSyncSection)),
      d.services,
      d.state,
    ));
    await _settle(t);
    expect(find.text('Rời hoặc xoá nhà'), findsOneWidget);
    final leaveFinder = find.widgetWithText(OutlinedButton, 'Xoá nhà');
    expect(leaveFinder, findsOneWidget);
    expect(
      t.widget<OutlinedButton>(leaveFinder).style?.side?.resolve({})?.color,
      AppTheme.loveRose.withValues(alpha: 0.45),
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('08. Thẻ AccountSyncSection trạng thái hết phiên', (t) async {
    await _preparePhoneViewport(t);
    final backend = MemoryBackend();
    final auth = FakeAuthService(
      fakeGoogleEmail: 'an.le@gmail.com',
      fakeGoogleName: 'Lê Văn An',
    );
    final d = _Device(backend, 'S8', auth: auth)
      ..withLocalBook(fullName: 'Lê Văn An', familyName: 'Nhà An');
    final user = await _awaitFuture(t, d.auth.signInWithGoogle());
    await _awaitFuture(t, d.family.createFamily(user));
    await _awaitFuture(t, d.sync.stop());
    d.state.setCloudSessionExpired(true);

    addTearDown(() async {
      await _awaitFuture(t, d.sync.stop());
      d.state.dispose();
    });

    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: CloudScope(
          services: d.services,
          child: FamilyHubScope(
            state: d.state,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              home: Scaffold(
                appBar: AppBar(title: const Text('Cài đặt')),
                body: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    HubSpacing.md,
                    HubSpacing.xs,
                    HubSpacing.md,
                    HubSpacing.xl,
                  ),
                  child: const AccountSyncSection(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    expect(find.text('Phiên đăng nhập đã hết, đăng nhập lại'), findsOneWidget);
    expect(find.text('Đăng nhập lại'), findsOneWidget);
    expect(find.text('Tạo mã mời'), findsNothing);
    expect(find.text('Liên kết Google'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Rời nhà'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Xoá nhà'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Đăng xuất'), findsOneWidget);
    expect(t.takeException(), isNull);

    await _capturePng(t, key, '08-account-session-expired.png');
  });

  testWidgets('09. MemberProfileScreen của thành viên thường tự sửa mình',
      (t) async {
    await _preparePhoneViewport(t);
    final backend = MemoryBackend();
    final adminAuth = FakeAuthService(
      fakeGoogleEmail: 'admin@example.com',
      fakeGoogleName: 'Quản Trị',
    );
    final admin = _Device(backend, 'ADM', auth: adminAuth)
      ..withLocalBook(fullName: 'Quản Trị', familyName: 'Nhà Chung');
    final adminUser = await _awaitFuture(t, admin.auth.signInWithGoogle());
    await _awaitFuture(t, admin.family.createFamily(adminUser));
    final code = await _awaitFuture(t, admin.family.createInviteCode());

    final memberAuth = FakeAuthService();
    // Bỏ qua fake-uid-1 để member khác uid của admin
    await _awaitFuture(
      t,
      memberAuth.registerWithEmail('skip@example.com', 'secret1',
          displayName: 'Skip'),
    );
    await _awaitFuture(t, memberAuth.signOut());
    final member = _Device(backend, 'MEM', auth: memberAuth)
      ..withLocalBook(
        fullName: 'Lê Thị Hoa',
        nickname: 'Cô Hoa',
        gender: PersonGender.female,
        birthDate: '20/08/1994',
        phone: '0933444555',
        province: 'Huế',
        familyName: 'Nhà Hoa',
      );
    final memberUser = await _awaitFuture(
      t,
      member.auth.registerWithEmail(
        'hoa@example.com',
        'secret123',
        displayName: 'Lê Thị Hoa',
      ),
    );
    await _awaitFuture(t, member.family.joinWithCode(memberUser, code));
    final myPid = member.state.myPersonId;
    member.state.genealogy.addMember(ClanMember(
      id: myPid,
      name: 'Lê Thị Hoa',
      relation: 'Thành viên',
      branch: 'Chi chính',
      generation: 2,
      birthDate: '20/08/1994',
      birthYear: 1994,
      phone: '0933444555',
      province: 'Huế',
      gender: 'female',
      isAlive: true,
    ));

    addTearDown(() async {
      await _awaitFuture(t, admin.sync.stop());
      await _awaitFuture(t, member.sync.stop());
      admin.state.dispose();
      member.state.dispose();
    });

    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: CloudScope(
          services: member.services,
          child: FamilyHubScope(
            state: member.state,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              home: MemberProfileScreen(personId: myPid),
            ),
          ),
        ),
      ),
    );
    await _settle(t);

    expect(member.state.canManageMembers(AppSpace.family), isFalse);
    expect(find.text('Hồ sơ của bạn'), findsOneWidget);
    expect(find.text('Sửa'), findsOneWidget);
    expect(find.text('Gọi'), findsNothing);
    expect(find.text('Nhắn'), findsNothing);
    expect(find.text('Nữ'), findsOneWidget);
    expect(find.text('Huế'), findsOneWidget);
    expect(t.takeException(), isNull);

    await _capturePng(t, key, '09-member-profile-self-edit.png');
  });

  testWidgets('10. SettingsScreen chế độ Người cao tuổi textScale 1.6 không tràn',
      (t) async {
    await _preparePhoneViewport(t);
    final state = FamilyHubState(storage: MemoryKeyValueStore());
    state.completeOnboardingCreateNew(
      fullName: 'Ông Nguyễn Văn An',
      familyName: 'Nhà An',
    );
    state.toggleSeniorMode(true);
    state.updateAppSettings(state.appSettings.copyWith(textScale: 1.6));
    addTearDown(state.dispose);

    await t.pumpWidget(
      FamilyHubScope(
        state: state,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.seniorTheme,
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(
              textScaler: const TextScaler.linear(1.6),
            ),
            child: child!,
          ),
          home: const SettingsScreen(initialTab: 0),
        ),
      ),
    );
    await _settle(t);

    expect(find.text('Ứng dụng'), findsOneWidget);
    expect(find.text('Cá nhân'), findsOneWidget);
    expect(find.text('Không gian'), findsOneWidget);
    expect(t.takeException(), isNull);

    await _tapText(t, 'Cá nhân');
    await t.scrollUntilVisible(
      find.text('Chưa chọn · chờ 48 giờ'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Chưa chọn · chờ 48 giờ'), findsOneWidget);
    expect(t.takeException(), isNull);

    await _tapText(t, 'Không gian');
    expect(find.text('Thông tin không gian'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
