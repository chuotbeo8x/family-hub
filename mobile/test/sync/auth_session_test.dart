import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/onboarding/presentation/sign_in_screen.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/tap_back.dart';

class _Device {
  _Device(this.backend, this.id, {FakeAuthService? auth})
      : auth = auth ?? FakeAuthService();

  final MemoryBackend backend;
  final String id;
  final FakeAuthService auth;
  final store = MemoryKeyValueStore();
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine sync;
  late CloudFamilyService family;

  void fresh() {
    state = FamilyHubState(storage: store);
    _wire();
  }

  void withLocalBook({String name = 'Nguyễn Bình'}) {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
      fullName: name,
      familyName: 'Nhà $name',
    );
    _wire();
  }

  Future<void> reopen() async {
    state = FamilyHubState(storage: store);
    await state.loadFromStorage(enableFirstRunOnboarding: true);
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
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.pumpAndSettle();
}

Future<void> _pumpApp(WidgetTester t, FamilyHubState state,
    {CloudServices? cloud}) async {
  await t.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(FamilyHubApp(initialState: state, cloud: cloud));
  await _settle(t);
}

Future<void> _tapText(WidgetTester t, String text) async {
  final f = find.text(text).last;
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await _settle(t);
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

/// Cài đặt > tab Không gian, chọn [space] ở thanh chọn không gian phía dưới.
Future<void> _openSpaceSettings(WidgetTester t, AppSpace space) async {
  await t.tap(find.descendant(
    of: find.byKey(const ValueKey('settings_tier_tab_bar')),
    matching: find.text('Không gian'),
  ));
  await _settle(t);
  await t.tap(find.descendant(
    of: find.byKey(const ValueKey('settings_space_bottom_bar')),
    matching: find.text(space.shortLabel),
  ));
  await _settle(t);
}

void main() {
  group('1. syncFromFirebaseUser đồng bộ AuthAccount & giữ tên hồ sơ', () {
    test(
        'AuthAccount lấy email, tên và provider (google / email) từ AuthUser, không có giá trị mẫu',
        () async {
      final state = FamilyHubState();
      var localChangesCount = 0;
      final sub = state.localChanges.listen((_) => localChangesCount++);
      var notifyCount = 0;
      state.addListener(() => notifyCount++);

      expect(state.authAccount.email, '');
      expect(state.authAccount.displayName, '');
      expect(state.authAccount.phone, '');
      expect(state.authAccount.provider, AuthProviderType.localGuest);
      expect(state.authAccount.isCloudAuthenticated, isFalse);

      // Google provider
      state.syncFromFirebaseUser(const AuthUser(
        uid: 'uid_google_1',
        email: 'lan.nguyen@gmail.com',
        displayName: 'Nguyễn Thị Lan',
        providers: ['google.com'],
        emailVerified: false,
      ));
      await Future<void>.delayed(Duration.zero);

      expect(state.authAccount.id, 'uid_google_1');
      expect(state.authAccount.cloudUid, 'uid_google_1');
      expect(state.authAccount.provider, AuthProviderType.google);
      expect(state.authAccount.email, 'lan.nguyen@gmail.com');
      expect(state.authAccount.displayName, 'Nguyễn Thị Lan');
      expect(state.authAccount.isVerified, isTrue);
      expect(state.authAccount.isCloudAuthenticated, isTrue);
      expect(state.authAccount.lastLoginAtIso, isNotNull);
      expect(state.userProfile.email, 'lan.nguyen@gmail.com');
      expect(localChangesCount, 0);
      expect(notifyCount, 1);

      // Gọi lại với cùng thông tin: không đổi lastLoginAtIso và không notify thừa
      final prevLoginIso = state.authAccount.lastLoginAtIso;
      state.syncFromFirebaseUser(const AuthUser(
        uid: 'uid_google_1',
        email: 'lan.nguyen@gmail.com',
        displayName: 'Nguyễn Thị Lan',
        providers: ['google.com'],
        emailVerified: false,
      ));
      expect(state.authAccount.lastLoginAtIso, prevLoginIso);
      expect(notifyCount, 1);

      // Email provider
      state.syncFromFirebaseUser(const AuthUser(
        uid: 'uid_email_2',
        email: 'minh@example.com',
        displayName: 'Trần Minh',
        providers: ['password'],
        emailVerified: false,
      ));
      expect(state.authAccount.id, 'uid_email_2');
      expect(state.authAccount.cloudUid, 'uid_email_2');
      expect(state.authAccount.provider, AuthProviderType.email);
      expect(state.authAccount.email, 'minh@example.com');
      expect(state.authAccount.displayName, 'Trần Minh');
      expect(state.authAccount.isVerified, isFalse);
      expect(state.authAccount.isCloudAuthenticated, isTrue);
      expect(state.userProfile.email, 'minh@example.com');
      expect(localChangesCount, 0);

      // syncFromFirebaseUser(null) không xoá cloudUid
      state.syncFromFirebaseUser(null);
      expect(state.authAccount.cloudUid, 'uid_email_2');

      await sub.cancel();
      state.dispose();
    });

    test(
        'khi đã có userProfile.fullName thì giữ tên hồ sơ và cập nhật email/provider theo Firebase',
        () {
      final state = FamilyHubState();
      state.completeOnboardingCreateNew(
        fullName: 'Tên Hồ Sơ Riêng',
        familyName: 'Nhà Riêng',
      );
      state.syncFromFirebaseUser(const AuthUser(
        uid: 'uid_g_profile',
        email: 'firebase@gmail.com',
        displayName: 'Tên Google Khác',
        providers: ['google.com'],
      ));

      expect(state.userProfile.fullName, 'Tên Hồ Sơ Riêng');
      expect(state.authAccount.displayName, 'Tên Hồ Sơ Riêng');
      expect(state.authAccount.email, 'firebase@gmail.com');
      expect(state.userProfile.email, 'firebase@gmail.com');
      expect(state.authAccount.provider, AuthProviderType.google);
      state.dispose();
    });

    test('cloudSessionExpired là cờ tạm (không ghi JSON) và reset khi unbind',
        () {
      final state = FamilyHubState();
      state.bindCloudIdentity(
        uid: 'u1',
        personId: 'p1',
        level: SpaceAccessLevel.admin,
        familyId: 'fam_1',
      );
      state.setCloudSessionExpired(true);
      expect(state.cloudSessionExpired, isTrue);
      expect(state.toJson().containsKey('cloudSessionExpired'), isFalse);

      state.unbindCloudIdentity();
      expect(state.cloudSessionExpired, isFalse);
      state.dispose();
    });
  });

  group('2. Mở app khi isCloudBound nhưng currentUser == null', () {
    testWidgets(
        'hiện "Phiên đăng nhập đã hết, đăng nhập lại", không chạy SyncEngine; đăng nhập nhầm tài khoản khác thì không nối vào nhà cũ; đăng nhập đúng tài khoản thì đồng bộ chạy lại',
        (t) async {
      final backend = MemoryBackend();
      final d = _Device(backend, 'A')..withLocalBook(name: 'Nguyễn An');
      final uAn = await _await(
          t,
          d.auth.registerWithEmail('an@example.com', 'secret1',
              displayName: 'An Firebase'));
      final fid = await _await(t, d.family.createFamily(uAn));
      await _await(t, d.sync.stop());
      await _await(t, d.state.flushPersistence());
      // Giả lập mở lại app khi phiên Firebase trên máy đã mất (currentUser == null)
      await _await(t, d.auth.signOut());
      await d.reopen();

      expect(d.state.isCloudBound, isTrue);
      expect(d.state.cloudFamilyId, fid);
      expect(d.state.authAccount.cloudUid, uAn.uid);
      expect(d.auth.currentUser, isNull);

      await _pumpApp(t, d.state, cloud: d.services);

      expect(d.state.cloudSessionExpired, isTrue);
      expect(d.sync.status.value, SyncStatus.off);
      expect(find.text('Phiên đăng nhập đã hết, đăng nhập lại'), findsOneWidget);
      expect(find.text('Đăng nhập lại'), findsOneWidget);
      // Kiểm nút dùng hubButtonLabel (FittedBox + Text 1 dòng)
      final btnText = t.widget<Text>(find.text('Đăng nhập lại'));
      expect(btnText.maxLines, 1);
      expect(btnText.softWrap, isFalse);
      expect(
        find.ancestor(
          of: find.text('Đăng nhập lại'),
          matching: find.byType(FittedBox),
        ),
        findsOneWidget,
      );

      // 1) Bấm "Đăng nhập lại" nhưng đăng nhập NHẦM tài khoản khác (Google)
      await _tapText(t, 'Đăng nhập lại');
      expect(find.byType(SignInScreen), findsOneWidget);
      await t.tap(find.text('Tiếp tục với Google').last);
      await _settle(t,
          until: () => find.byType(SnackBar).evaluate().isNotEmpty);

      expect(
        find.text(
            'Hãy đăng nhập đúng tài khoản trước đó hoặc đăng xuất trước.'),
        findsOneWidget,
      );
      await _settle(t);
      expect(d.state.cloudFamilyId, fid);
      expect(d.state.authAccount.cloudUid, uAn.uid);
      expect(d.auth.currentUser, isNull);
      expect(d.sync.status.value, SyncStatus.off);
      expect(d.state.cloudSessionExpired, isTrue);
      expect(find.text('Phiên đăng nhập đã hết, đăng nhập lại'), findsOneWidget);

      // 2) Bấm "Đăng nhập lại" và đăng nhập ĐÚNG tài khoản (an@example.com)
      await _tapText(t, 'Đăng nhập lại');
      await t.enterText(
          find.widgetWithText(TextField, 'Email'), 'an@example.com');
      await t.enterText(find.widgetWithText(TextField, 'Mật khẩu'), 'secret1');
      await _tapText(t, 'Đăng nhập');
      await _settle(t, until: () => d.sync.status.value == SyncStatus.synced);

      expect(d.state.cloudSessionExpired, isFalse);
      expect(d.sync.status.value, SyncStatus.synced);
      expect(find.text('Phiên đăng nhập đã hết, đăng nhập lại'), findsNothing);
      await _await(t, d.sync.stop());
    });

    testWidgets(
        'trong Cài đặt -> Cá nhân khi hết phiên vẫn hiện thông báo, nút Đăng nhập lại và giữ nút Đăng xuất',
        (t) async {
      final backend = MemoryBackend();
      final d = _Device(backend, 'A')..withLocalBook(name: 'Nguyễn An');
      final u = await _await(t, d.auth.signInWithGoogle());
      await _await(t, d.family.createFamily(u));
      await _await(t, d.sync.stop());
      await _await(t, d.auth.signOut());

      await _pumpApp(t, d.state, cloud: d.services);
      await t.tap(find.byTooltip('Cài đặt'));
      await _settle(t);
      await _tapText(t, 'Cá nhân');

      expect(find.text('Phiên đăng nhập đã hết, đăng nhập lại'), findsWidgets);
      expect(find.text('Đăng nhập lại'), findsWidgets);
      expect(find.text('Đăng xuất'), findsOneWidget);
      await _await(t, d.sync.stop());
    });
  });

  group('3. Mở app khi verifySession() trả false (token hết hạn/thu hồi)', () {
    testWidgets(
        'dừng SyncEngine và hiện "Phiên đăng nhập đã hết, đăng nhập lại"',
        (t) async {
      final backend = MemoryBackend();
      final d = _Device(backend, 'A')..withLocalBook(name: 'Nguyễn An');
      final u = await _await(t, d.auth.signInWithGoogle());
      await _await(t, d.family.createFamily(u));
      await _await(t, d.sync.stop());

      d.auth.sessionExpired = true;
      await _pumpApp(t, d.state, cloud: d.services);

      expect(d.auth.currentUser, isNull);
      expect(d.state.cloudSessionExpired, isTrue);
      expect(d.sync.status.value, SyncStatus.off);
      expect(find.text('Phiên đăng nhập đã hết, đăng nhập lại'), findsOneWidget);
      expect(find.text('Đăng nhập lại'), findsOneWidget);
      await _await(t, d.sync.stop());
    });
  });

  group('4. Mở app khi offline (verifySession() trả true khi mất mạng)', () {
    testWidgets('không báo nhầm mất phiên', (t) async {
      final backend = MemoryBackend();
      final d = _Device(backend, 'A')..withLocalBook(name: 'Nguyễn An');
      final u = await _await(t, d.auth.signInWithGoogle());
      await _await(t, d.family.createFamily(u));
      await _await(t, d.sync.stop());

      d.auth.offline = true;
      d.auth.sessionExpired = true;
      d.remote.offline = true;
      await _pumpApp(t, d.state, cloud: d.services);

      expect(d.auth.currentUser, isNotNull);
      expect(d.state.cloudSessionExpired, isFalse);
      expect(find.text('Phiên đăng nhập đã hết, đăng nhập lại'), findsNothing);
      await _await(t, d.sync.stop());
    });
  });

  group('5. Tab Cá nhân trong Cài đặt & thẻ Cá nhân trên SpaceHub', () {
    testWidgets(
        'Có CloudScope: Tab Cá nhân hiện AccountSyncSection (không có OTP 686868 / Bắt đầu lại); SpaceHub dẫn sang Cài đặt tài khoản thật và ưu tiên email authAccount',
        (t) async {
      final backend = MemoryBackend();
      final d = _Device(backend, 'A')..withLocalBook(name: 'Nguyễn An');
      d.state.syncFromFirebaseUser(const AuthUser(
        uid: 'u_fb_1',
        email: 'an.firebase@gmail.com',
        displayName: 'An Google',
        providers: ['google.com'],
      ));

      await _pumpApp(t, d.state, cloud: d.services);

      // 1. Tab Cá nhân trong Cài đặt
      await t.tap(find.byTooltip('Cài đặt'));
      await _settle(t);
      await _tapText(t, 'Cá nhân');

      expect(find.text('Tài khoản'), findsOneWidget);
      expect(find.text('Tài khoản & đồng bộ'), findsNothing);
      expect(find.text('Đăng nhập'), findsOneWidget);
      expect(find.text('Đăng nhập để đồng bộ'), findsNothing);
      expect(find.text('Bắt đầu lại'), findsNothing);

      // Bấm mở đăng nhập -> mở SignInScreen thật, không còn OTP 686868 / Số điện thoại
      await _tapText(t, 'Đăng nhập');
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text('Tiếp tục với Google'), findsOneWidget);
      expect(find.text('686868'), findsNothing);
      expect(find.text('Số điện thoại'), findsNothing);
      await t.tapBack();
      await _settle(t);
      await t.tapBack();
      await _settle(t);

      // 2. Thẻ Cá nhân trên SpaceHub
      d.state.setSpace(AppSpace.personal);
      d.state.setTabIndex(3);
      await _settle(t);

      expect(find.text('an.firebase@gmail.com'), findsWidgets);
      expect(find.text('Sửa hồ sơ'), findsOneWidget);
      expect(find.text('Đăng nhập'), findsOneWidget);

      await _tapText(t, 'Đăng nhập');
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Tài khoản'), findsOneWidget);
      expect(find.text('Đăng nhập'), findsOneWidget);

      await t.tapBack();
      await _settle(t);
      d.state.bindCloudIdentity(
        uid: 'u_fb_1',
        personId: d.state.authAccount.claimedPersonId ?? 'p_self',
        level: SpaceAccessLevel.admin,
        familyId: 'fam_hub',
      );
      await _settle(t);
      expect(find.text('Tài khoản'), findsOneWidget);
    });

    testWidgets(
        'Không có CloudScope: Tab Cá nhân chỉ hiện Chỉ trên máy này, SpaceHub ẩn nút đăng nhập giả',
        (t) async {
      final state = FamilyHubState();
      state.completeOnboardingCreateNew(
        fullName: 'Lê Văn Nam',
        familyName: 'Nhà Nam',
      );
      await _pumpApp(t, state);

      // Tab Cá nhân trong Cài đặt
      await t.tap(find.byTooltip('Cài đặt'));
      await _settle(t);
      await _tapText(t, 'Cá nhân');

      expect(find.text('Tài khoản'), findsOneWidget);
      expect(find.text('Chỉ trên máy này'), findsOneWidget);
      expect(find.text('Tài khoản & đồng bộ'), findsNothing);
      expect(find.text('Đăng nhập'), findsNothing);
      expect(find.text('Bắt đầu lại'), findsNothing);

      await t.tapBack();
      await _settle(t);

      // Thẻ Cá nhân trên SpaceHub
      state.setSpace(AppSpace.personal);
      state.setTabIndex(3);
      await _settle(t);

      expect(find.text('Sửa hồ sơ'), findsOneWidget);
      expect(find.text('Đăng nhập'), findsNothing);
      expect(find.text('Tài khoản'), findsNothing);
    });
  });

  group('6. Chế độ Người cao tuổi & chia sẻ mã mời giữa các tab Cài đặt', () {
    testWidgets(
        'T2-M1 (a): banner hết phiên ở chế độ Người cao tuổi (textScale 1.6, màn nhỏ) không tràn, nút 1 dòng',
        (t) async {
      final backend = MemoryBackend();
      final d = _Device(backend, 'SNR')..withLocalBook(name: 'Bà Nội');
      final u = await _await(t, d.auth.signInWithGoogle());
      await _await(t, d.family.createFamily(u));
      await _await(t, d.sync.stop());
      await _await(t, d.auth.signOut());

      d.state.toggleSeniorMode(true);
      await _pumpApp(t, d.state, cloud: d.services);

      expect(d.state.isSeniorMode, isTrue);
      expect(d.state.cloudSessionExpired, isTrue);
      expect(find.byType(SessionExpiredBanner), findsOneWidget);
      expect(find.text('Phiên đăng nhập đã hết, đăng nhập lại'), findsOneWidget);

      // Kiểm trực tiếp SessionExpiredBanner ở khổ điện thoại 390px với textScale 1.6
      t.view.physicalSize = const Size(390, 844) * 2;
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        CloudScope(
          services: d.services,
          child: FamilyHubScope(
            state: d.state,
            child: MaterialApp(
              theme: AppTheme.seniorTheme,
              builder: (ctx, child) => MediaQuery(
                data: MediaQuery.of(ctx).copyWith(
                  textScaler: const TextScaler.linear(1.6),
                ),
                child: child!,
              ),
              home: Scaffold(
                body: Column(
                  children: [
                    SessionExpiredBanner(cloud: d.services, state: d.state),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await _settle(t);

      expect(find.text('Phiên đăng nhập đã hết, đăng nhập lại'), findsOneWidget);
      expect(find.text('Đăng nhập lại'), findsOneWidget);
      final btnText = t.widget<Text>(find.text('Đăng nhập lại'));
      expect(btnText.maxLines, 1);
      expect(btnText.softWrap, isFalse);
      expect(
        find.ancestor(
          of: find.text('Đăng nhập lại'),
          matching: find.byType(FittedBox),
        ),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      await _await(t, d.sync.stop());
    });

    testWidgets(
        'T2-M1 (b): mã mời tạo ở Không gian > Gia đình vẫn hiện sau khi đổi tab; tab Ứng dụng và Cá nhân không còn chỗ tạo mã mời',
        (t) async {
      final backend = MemoryBackend();
      final d = _Device(backend, 'INV')..withLocalBook(name: 'Quản Trị');
      final u = await _await(t, d.auth.signInWithGoogle());
      await _await(t, d.family.createFamily(u));
      await _await(t, d.sync.flush());

      await t.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        CloudScope(
          services: d.services,
          child: FamilyHubScope(
            state: d.state,
            child: const MaterialApp(
              home: SettingsScreen(initialTab: 0),
            ),
          ),
        ),
      );
      await _settle(t);

      // Tab Ứng dụng: không còn thẻ tài khoản, không có mã mời.
      expect(find.text('Tài khoản'), findsNothing);
      expect(find.text('Đăng xuất'), findsNothing);
      expect(find.text('Tạo mã mời'), findsNothing);

      // Không gian > Gia đình: tạo mã mời.
      await _openSpaceSettings(t, AppSpace.family);
      expect(find.text('Mời người vào nhà'), findsOneWidget);
      await _tapText(t, 'Tạo mã mời');
      final spaceCode =
          t.widget<Text>(find.byKey(const ValueKey('invite_code'))).data;
      expect(spaceCode, isNotNull);
      expect(spaceCode, hasLength(6));

      // Tab Cá nhân: thẻ tài khoản không còn mời người.
      await _tapText(t, 'Cá nhân');
      expect(find.text('Tài khoản'), findsOneWidget);
      expect(find.text('Tạo mã mời'), findsNothing);
      expect(find.byKey(const ValueKey('invite_code')), findsNothing);

      // Quay lại Không gian > Gia đình -> cùng mã mời hiện lên.
      await _openSpaceSettings(t, AppSpace.family);
      final againCode =
          t.widget<Text>(find.byKey(const ValueKey('invite_code'))).data;
      expect(againCode, spaceCode);
      await _await(t, d.sync.stop());
    });
  });
}
