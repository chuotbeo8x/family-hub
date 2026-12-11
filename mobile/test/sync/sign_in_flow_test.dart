import 'dart:async';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/onboarding/presentation/sign_in_screen.dart';
import 'package:family_hub/features/settings/presentation/account_sync_section.dart';
import 'package:family_hub/features/settings/presentation/space_leave_page.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Một máy có dịch vụ đăng nhập giả và server giả dùng chung.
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

  /// Máy mới cài: dữ liệu trống, đang ở màn chào.
  void fresh() {
    state = FamilyHubState(storage: store);
    _wire();
  }

  /// Máy đã có sổ thật trên máy (chưa lên server).
  void withLocalBook() {
    state = FamilyHubState(storage: store);
    state.completeOnboardingCreateNew(
        fullName: 'Người $id', familyName: 'Nhà $id');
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

/// Đăng xuất Firebase lỗi (ví dụ mất mạng).
class _SignOutFails extends FakeAuthService {
  @override
  Future<void> signOut() async {
    throw const AuthFailure('Chưa có mạng. Kết nối rồi thử lại.');
  }
}

/// Đăng xuất Firebase treo mãi (có máy đăng xuất Google không trả lời).
class _SignOutHangs extends FakeAuthService {
  final hang = Completer<void>();
  @override
  Future<void> signOut() => hang.future;
}

VaultDocument _myDoc() => const VaultDocument(
      id: 'v_mine',
      title: 'Hộ chiếu của tôi',
      type: 'Hộ chiếu',
      encryptedSize: '1 KB',
      updatedAt: '2026-12-01',
    );

/// Tạo sổ bằng tài khoản Google từ màn chào.
Future<void> _createWithGoogle(WidgetTester t, String name) async {
  await _tapText(t, 'Bắt đầu');
  await _tapText(t, 'Tiếp tục với Google');
  await _tapText(t, 'Tạo nhà mới');
  await t.enterText(find.widgetWithText(TextField, 'Họ và tên'), name);
  await _tapText(t, 'Tiếp tục');
  await _tapText(t, 'Tạo nhà');
  await _tapText(t, 'Xong, vào nhà');
}

/// Từ màn chọn (đã đăng nhập): Tôi có mã mời, nhập mã, Tiếp tục.
Future<void> _enterCode(WidgetTester t, String code) async {
  await _tapText(t, 'Tôi có mã mời');
  await t.enterText(find.byKey(const ValueKey('onboarding_code_field')), code);
  await _tapText(t, 'Tiếp tục');
}

Future<void> _pump(WidgetTester t, _Device d) async {
  await t.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(FamilyHubApp(initialState: d.state, cloud: d.services));
  await t.pumpAndSettle();
}

/// Cho cả đồng hồ giả lẫn hàng đợi thật chạy một lúc. Huỷ nghe một luồng
/// broadcast trả Future của zone gốc, nên `await` nó chỉ xong khi hàng đợi
/// thật được chạy; chỉ pump thì bộ đồng bộ dừng mãi không xong.
Future<void> _settle(WidgetTester t, {bool Function()? until}) async {
  for (var i = 0; i < 40 && !(until?.call() ?? false); i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.pumpAndSettle();
}

Future<void> _tapText(WidgetTester t, String text) async {
  final f = find.text(text).last;
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await _settle(t);
}

Future<void> _openSettings(WidgetTester t) async {
  await t.tap(find.byTooltip('Cài đặt'));
  await t.pumpAndSettle();
}

/// Bấm một tab trên thanh tab của Cài đặt: Ứng dụng / Cá nhân / Không gian.
Future<void> _openSettingsTab(WidgetTester t, String label) async {
  await t.tap(find.descendant(
    of: find.byKey(const ValueKey('settings_tier_tab_bar')),
    matching: find.text(label),
  ));
  await _settle(t);
}

/// Cài đặt đang mở -> tab Cá nhân, nơi có thẻ Tài khoản.
Future<void> _openAccountTab(WidgetTester t) => _openSettingsTab(t, 'Cá nhân');

/// Cài đặt đang mở -> Không gian > Gia đình.
Future<void> _openFamilySpaceTab(WidgetTester t) async {
  await _openSettingsTab(t, 'Không gian');
  await t.tap(find.descendant(
    of: find.byKey(const ValueKey('settings_space_bottom_bar')),
    matching: find.text('Gia đình'),
  ));
  await _settle(t);
}

/// Cuộn danh sách Cài đặt đang mở xuống tận cùng (ListView dựng lười).
Future<void> _scrollSettingsToEnd(WidgetTester t) async {
  final scrollable = find
      .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
      .first;
  final position = t.state<ScrollableState>(scrollable).position;
  for (var i = 0; i < 20; i++) {
    position.jumpTo(position.maxScrollExtent);
    await t.pumpAndSettle();
    if (position.pixels >= position.maxScrollExtent) break;
  }
}

/// Không gian > Gia đình -> dòng chữ cuối trang "Rời hoặc xoá nhà" -> trang riêng.
Future<void> _openFamilyLeavePageFromSettings(WidgetTester t) async {
  await _openFamilySpaceTab(t);
  await _scrollSettingsToEnd(t);
  expect(find.text('Rời hoặc xoá nhà'), findsOneWidget);
  await _tapText(t, 'Rời hoặc xoá nhà');
  expect(find.byType(SpaceLeavePage), findsOneWidget);
}

/// Nút Đăng xuất là nút thường, không đỏ (L-001).
void _expectNeutralSignOut(WidgetTester t) {
  final signOutFinder = find.widgetWithText(OutlinedButton, 'Đăng xuất');
  expect(signOutFinder, findsOneWidget);
  final style = t.widget<OutlinedButton>(signOutFinder).style;
  expect(style?.side?.resolve({})?.color,
      isNot(AppTheme.loveRose.withValues(alpha: 0.45)));
  expect(
    style?.foregroundColor?.resolve({}),
    isNot(AppTheme.accentText(t.element(signOutFinder), AppTheme.loveRose)),
  );
}

/// Chờ [future] trong lúc cho đồng hồ giả và hàng đợi thật chạy.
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

/// Dừng bộ đồng bộ để không còn hẹn giờ khi test kết thúc.
Future<void> _stop(WidgetTester t, _Device d) => _await(t, d.sync.stop());

void main() {
  testWidgets(
      'Bắt đầu, Google, Tạo nhà mới, điền tên, Tạo nhà: vào Hôm nay, '
      'trên server có nhà', (t) async {
    final backend = MemoryBackend();
    final d = _Device(backend, 'A')..fresh();
    await _pump(t, d);

    expect(find.text('Bắt đầu'), findsOneWidget);
    expect(find.text('Máy của ông bà'), findsOneWidget);
    expect(find.text('Dùng thử với dữ liệu mẫu'), findsOneWidget);

    await _createWithGoogle(t, 'Lê Văn An');

    expect(d.state.needsOnboarding, isFalse);
    expect(find.text('Hôm nay'), findsWidgets);
    expect(d.state.isCloudBound, isTrue);
    final fid = d.state.cloudFamilyId!;
    final check = MemoryRemoteStore.client(backend, 'check');
    expect(await _await(t, check.getDoc('families', fid)), isNotNull);
    expect(d.state.expenses.any((e) => e.id == 'exp_1'), isFalse);
    await _stop(t, d);
  });

  testWidgets('Mã sai: thấy "Không có mã này. Kiểm tra lại."', (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);

    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');
    await _enterCode(t, 'ZZZZZZ');

    expect(find.text('Không có mã này. Kiểm tra lại.'), findsOneWidget);
    expect(d.state.needsOnboarding, isTrue);
    expect(d.state.isCloudBound, isFalse);
  });

  testWidgets('Mã đúng: vào nhà, tới Hôm nay', (t) async {
    final backend = MemoryBackend();
    final a = _Device(backend, 'A')..withLocalBook();
    // Mỗi FakeAuthService cấp uid từ fake-uid-1: bỏ qua một uid để A khác
    // tài khoản Google của B.
    await _await(t,
        a.auth.registerWithEmail('x@example.com', 'secret1', displayName: 'X'));
    final ua = await a.auth
        .registerWithEmail('a@example.com', 'secret1', displayName: 'An');
    await _await(t, a.family.createFamily(ua));
    final code = await _await(t, a.family.createInviteCode());

    final b = _Device(backend, 'B')..fresh();
    await _pump(t, b);
    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');
    await _enterCode(t, code.toLowerCase());
    expect(find.text('Bạn sắp vào'), findsOneWidget);
    await _tapText(t, 'Vào nhà');

    expect(b.state.needsOnboarding, isFalse);
    expect(b.state.cloudFamilyId, a.state.cloudFamilyId);
    expect(find.text('Hôm nay'), findsWidgets);
    await _await(t, a.sync.stop());
    await _stop(t, b);
  });

  testWidgets('Người cũ: đăng nhập là vào lại nhà, tới thẳng Hôm nay',
      (t) async {
    final backend = MemoryBackend();
    // Máy cũ: cùng tài khoản Google (FakeAuthService cấp cùng uid).
    final old = _Device(backend, 'OLD')..withLocalBook();
    final u = await old.auth.signInWithGoogle();
    await _await(t, old.family.createFamily(u));
    await _await(t, old.sync.stop());

    final d = _Device(backend, 'NEW')..fresh();
    await _pump(t, d);
    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tiếp tục với Google');

    expect(d.state.needsOnboarding, isFalse);
    expect(d.state.cloudFamilyId, old.state.cloudFamilyId);
    expect(find.text('Hôm nay'), findsWidgets);
    expect(find.text('Tạo nhà mới'), findsNothing);
    await _stop(t, d);
  });

  testWidgets('Mở app khi máy đã gắn nhà: bật lại đồng bộ', (t) async {
    final d = _Device(MemoryBackend(), 'A')..withLocalBook();
    final u = await _await(t, d.auth.signInWithGoogle());
    await _await(t, d.family.createFamily(u));
    await _await(t, d.sync.stop());
    expect(d.sync.status.value, SyncStatus.off);
    await _pump(t, d);
    await _settle(t, until: () => d.sync.status.value == SyncStatus.synced);
    expect(d.sync.status.value, SyncStatus.synced);
    await _stop(t, d);
  });

  testWidgets('Đăng nhập email sai: hiện lỗi bằng tiếng Việt', (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);
    await _tapText(t, 'Bắt đầu');
    await t.enterText(
        find.widgetWithText(TextField, 'Email'), 'nobody@example.com');
    await t.enterText(find.widgetWithText(TextField, 'Mật khẩu'), 'secret1');
    await _tapText(t, 'Đăng nhập');
    expect(find.text('Chưa có tài khoản với email này.'), findsOneWidget);
    expect(d.auth.currentUser, isNull);
  });

  testWidgets('Bấm hai lần "Bắt đầu": chỉ một màn đăng nhập', (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);
    // Hai lần bấm tới trước khi màn đăng nhập kịp hiện.
    final button = t.widget<FilledButton>(find.ancestor(
        of: find.text('Bắt đầu'), matching: find.byType(FilledButton)));
    button.onPressed!();
    button.onPressed!();
    await t.pumpAndSettle();
    expect(find.byType(SignInScreen, skipOffstage: false), findsOneWidget);
  });

  testWidgets(
      'Máy mới, dùng thử, rồi thoát dùng thử và đăng nhập tạo sổ: không còn dữ liệu mẫu',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);
    await _tapText(t, 'Dùng thử với dữ liệu mẫu');

    expect(d.state.isExploreMode, isTrue);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNotNull);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);

    await _tapText(t, 'Thoát dùng thử');
    expect(d.state.isExploreMode, isFalse);
    expect(d.state.needsOnboarding, isTrue);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNull);

    await _createWithGoogle(t, 'Lê Văn An');

    expect(d.state.isCloudBound, isTrue);
    expect(d.state.isExploreMode, isFalse);
    expect(d.state.expenses.any((e) => e.id == 'exp_1'), isFalse);
    await _stop(t, d);
  });

  testWidgets(
      'Đã có sổ thật có Két, vào dùng thử rồi thoát dùng thử: Két còn nguyên và tạo nhà được',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..withLocalBook();
    d.state.addVaultDocument(_myDoc());
    await _await(t, d.state.enterExploreMode());
    await _pump(t, d);

    expect(d.state.isExploreMode, isTrue);
    expect(find.text('Thoát dùng thử'), findsOneWidget);
    final exitExploreText = t.widget<Text>(find.text('Thoát dùng thử'));
    expect(exitExploreText.maxLines, 1);
    expect(exitExploreText.softWrap, isFalse);
    expect(
      find.ancestor(
          of: find.text('Thoát dùng thử'), matching: find.byType(FittedBox)),
      findsOneWidget,
    );

    await _tapText(t, 'Thoát dùng thử');
    expect(d.state.isExploreMode, isFalse);
    expect(d.state.needsOnboarding, isFalse);
    expect(d.state.vaultDocs.map((v) => v.id), contains('v_mine'));
    expect(d.state.expenses.any((e) => e.id == 'exp_1'), isFalse);

    await _openSettings(t);
    await _openAccountTab(t);
    await _tapText(t, 'Đăng nhập');
    await _tapText(t, 'Tiếp tục với Google');
    await _tapText(t, 'Đưa sổ này lên mạng');

    expect(d.state.isCloudBound, isTrue);
    expect(d.state.vaultDocs.map((v) => v.id), contains('v_mine'));
    await _stop(t, d);
  });

  test('Khôi phục hay hoàn tác không đổi việc gắn nhà trên server', () async {
    final d = _Device(MemoryBackend(), 'A')..withLocalBook();
    final unbound = d.state.exportBackupJson();
    final u = await d.auth.signInWithGoogle();
    await d.family.createFamily(u);
    final bound = d.state.exportBackupJson();
    final fid = d.state.cloudFamilyId;
    await d.sync.stop();

    expect(d.state.importBackupJson(unbound), isTrue);
    expect(d.state.cloudFamilyId, fid);
    expect(d.state.authAccount.cloudUid, u.uid);
    expect(d.state.authAccount.cloudLevel, 'admin');

    final other = _Device(MemoryBackend(), 'B')..withLocalBook();
    expect(other.state.importBackupJson(bound), isTrue);
    expect(other.state.isCloudBound, isFalse);
    expect(other.state.authAccount.cloudUid, isNull);
  });

  testWidgets('Đóng app thì dừng đồng bộ', (t) async {
    final d = _Device(MemoryBackend(), 'A')..withLocalBook();
    final u = await _await(t, d.auth.signInWithGoogle());
    await _await(t, d.family.createFamily(u));
    await _pump(t, d);
    expect(d.sync.status.value, isNot(SyncStatus.off));
    await t.pumpWidget(const SizedBox());
    await _settle(t, until: () => d.sync.status.value == SyncStatus.off);
    expect(d.sync.status.value, SyncStatus.off);
  });

  group('Cài đặt, thẻ Tài khoản (tab Cá nhân) & Không gian > Gia đình', () {
    Future<_Device> boundEmail(WidgetTester t, {FakeAuthService? auth}) async {
      final d = _Device(MemoryBackend(), 'A', auth: auth)..withLocalBook();
      final u = await d.auth
          .registerWithEmail('an@example.com', 'secret1', displayName: 'An');
      await _await(t, d.family.createFamily(u));
      await _pump(t, d);
      await _openSettings(t);
      return d;
    }

    testWidgets('Liên kết Google: tài khoản email thấy nút, bấm xong thì mất',
        (t) async {
      final d = await boundEmail(t);
      // Tab Ứng dụng không còn thẻ tài khoản.
      expect(find.text('Tài khoản'), findsNothing);
      expect(find.text('Liên kết Google'), findsNothing);
      expect(find.text('Đăng xuất'), findsNothing);
      await _openAccountTab(t);
      expect(find.text('Tài khoản'), findsOneWidget);
      expect(find.text('an@example.com'), findsWidgets);
      expect(find.textContaining('Đã cập nhật lúc'), findsOneWidget);
      expect(find.text('Liên kết Google'), findsOneWidget);
      await _tapText(t, 'Liên kết Google');
      expect(find.text('Liên kết Google'), findsNothing);
      expect(d.auth.currentUser!.providers, contains('google.com'));
      await _stop(t, d);
    });

    testWidgets(
        'Đặt mật khẩu: tài khoản Google đặt được, vào lại bằng email ra đúng tài khoản cũ',
        (t) async {
      final d = _Device(MemoryBackend(), 'A')..withLocalBook();
      final g = await d.auth.signInWithGoogle();
      await _await(t, d.family.createFamily(g));
      await _pump(t, d);
      await _openSettings(t);
      await _openAccountTab(t);

      await t.tap(find.byTooltip('Thêm'));
      await _settle(t);
      expect(find.text('Đặt mật khẩu'), findsOneWidget);
      await _tapText(t, 'Đặt mật khẩu');

      final pass = find.widgetWithText(TextField, 'Mật khẩu');
      final again = find.widgetWithText(TextField, 'Nhập lại mật khẩu');
      final save = find.ancestor(
          of: find.text('Đặt mật khẩu'),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
      await t.enterText(pass, 'matkhau1');
      await t.enterText(again, 'matkhau2');
      await t.tap(save.first);
      await _settle(t);
      expect(find.text('Hai lần nhập chưa giống nhau.'), findsOneWidget);

      await t.enterText(again, 'matkhau1');
      await t.tap(save.first);
      await _settle(t);
      expect(d.auth.currentUser!.providers,
          containsAll(['google.com', 'password']));

      // Đã có mật khẩu: menu không còn mục này.
      await t.tap(find.byTooltip('Thêm'));
      await _settle(t);
      expect(find.text('Đặt mật khẩu'), findsNothing);
      await t.tapAt(const Offset(5, 5));
      await _settle(t);

      await d.auth.signOut();
      final viaEmail =
          await d.auth.signInWithEmail('google@example.com', 'matkhau1');
      expect(viaEmail.uid, g.uid);
      await _stop(t, d);
    });

    testWidgets(
        'Tạo mã mời ở Không gian > Gia đình: quản trị thấy mã 6 ký tự; thẻ tài khoản không còn nút mời, rời hay xoá nhà',
        (t) async {
      final d = await boundEmail(t);
      await _openAccountTab(t);
      expect(find.byType(AccountSyncSection), findsOneWidget);
      expect(find.text('Tạo mã mời'), findsNothing);
      expect(find.text('Loại mã mời'), findsNothing);
      expect(find.text('Rời nhà'), findsNothing);
      expect(find.text('Xoá nhà'), findsNothing);
      await _openFamilySpaceTab(t);
      expect(find.text('Mời người vào nhà'), findsOneWidget);
      await _tapText(t, 'Tạo mã mời');
      final code = find.byKey(const ValueKey('invite_code'));
      expect(code, findsOneWidget);
      expect((t.widget(code) as Text).data, hasLength(6));
      expect(find.textContaining('Hạn dùng'), findsOneWidget);
      await _stop(t, d);
    });

    testWidgets(
        'Đăng xuất (nút thường, không đỏ): cảnh báo dọn dữ liệu máy & gợi ý sao lưu Két, nói rõ không phải rời nhà, xác nhận xoá sạch và về màn chào',
        (t) async {
      final d = await boundEmail(t);
      d.state.addVaultDocument(_myDoc());
      d.state
          .addSharedNote('Ghi chú riêng', 'Nội dung', spaceOwner: 'PERSONAL');
      d.state.updateAppPin('1357');

      await _openAccountTab(t);
      _expectNeutralSignOut(t);
      await _tapText(t, 'Đăng xuất');
      expect(find.text(signOutWarning), findsOneWidget);
      expect(
          find.textContaining('Nên sao lưu Két giấy tờ trước khi đăng xuất.'),
          findsOneWidget);
      expect(find.textContaining('không phải rời nhà'), findsOneWidget);
      // Hộp thoại xác nhận không còn kiểu nguy hiểm (đỏ).
      final confirmBtn = t.widget<HubButton>(find.ancestor(
        of: find.descendant(
            of: find.byType(AlertDialog), matching: find.text('Đăng xuất')),
        matching: find.byType(HubButton),
      ));
      expect(confirmBtn.kind, HubButtonKind.primary);

      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Đăng xuất')));
      await _settle(t);

      expect(d.state.isCloudBound, isFalse);
      expect(d.auth.currentUser, isNull);
      expect(d.state.needsOnboarding, isTrue);
      expect(d.state.vaultDocs, isEmpty);
      expect(d.state.sharedNotes, isEmpty);
      expect(d.state.userProfile.fullName, isEmpty);
      expect(d.state.appSettings.vaultPin, isEmpty);
      expect(await d.store.readJson(FamilyHubState.storageKey), isNull);
      expect(find.text('Bắt đầu'), findsOneWidget);
    });

    testWidgets(
        'Không gian > Gia đình > Rời hoặc xoá nhà: nút Xoá nhà viền đỏ, quản trị duy nhất xác nhận 2 bước gọi deleteFamily giữ Cá nhân/Két/phiên Firebase; sau đó thẻ tài khoản hiện Chưa vào nhà nào và nút Đăng xuất thường',
        (t) async {
      final d = await boundEmail(t);
      d.state.addVaultDocument(_myDoc());
      d.state
          .addSharedNote('Ghi chú riêng', 'Còn nguyên', spaceOwner: 'PERSONAL');
      d.state.addTask(const HouseholdTask(
        id: 't_pers_keep',
        title: 'Việc cá nhân giữ lại',
        assignee: '',
        dueDate: '',
        spaceOwner: AppSpace.personal,
      ));
      d.state.addTask(const HouseholdTask(
        id: 't_fam_drop',
        title: 'Việc gia đình bị xoá',
        assignee: '',
        dueDate: '',
        spaceOwner: AppSpace.family,
      ));
      await _settle(t);

      await _openFamilyLeavePageFromSettings(t);
      final deleteFinder = find.widgetWithText(OutlinedButton, 'Xoá nhà');
      expect(deleteFinder, findsOneWidget);
      final deleteBtn = t.widget<OutlinedButton>(deleteFinder);
      final sideColor = deleteBtn.style?.side?.resolve({})?.color;
      expect(sideColor, AppTheme.loveRose.withValues(alpha: 0.45));
      final deleteText = t.widget<Text>(find.text('Xoá nhà'));
      expect(deleteText.maxLines, 1);
      expect(deleteText.softWrap, isFalse);
      expect(
        find.ancestor(
            of: find.text('Xoá nhà'), matching: find.byType(FittedBox)),
        findsOneWidget,
      );

      await t.tap(deleteFinder);
      await _settle(t);
      expect(find.text('Xoá nhà?'), findsOneWidget);
      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Tiếp tục')));
      await _settle(t);

      expect(find.text('Xác nhận xoá nhà'), findsOneWidget);
      await t.enterText(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField)),
        'Nhà A',
      );
      await _settle(t);
      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Xoá nhà')));
      await _settle(t,
          until: () => find.text('Đã xoá nhà.').evaluate().isNotEmpty);

      expect(find.text('Đã xoá nhà.'), findsOneWidget);
      expect(d.state.isCloudBound, isFalse);
      expect(d.state.needsOnboarding, isFalse);
      expect(d.auth.currentUser, isNotNull);
      expect(d.state.vaultDocs.map((v) => v.id), ['v_mine']);
      expect(d.state.sharedNotes.map((n) => n.title), ['Ghi chú riêng']);
      expect(d.state.tasks.map((x) => x.id), ['t_pers_keep']);
      expect(d.state.userProfile.fullName, 'Người A');

      // Quay lại Không gian > Gia đình: không còn dòng "Rời hoặc xoá nhà".
      // Rời/xoá xong thì trang tự đóng, về lại Không gian.
      expect(find.byType(SpaceLeavePage), findsNothing);
      await _settle(t);
      await _scrollSettingsToEnd(t);
      expect(find.text('Rời hoặc xoá nhà'), findsNothing);

      // Chưa vào nhà nhưng vẫn còn phiên Firebase: hiện "Chưa vào nhà nào" và
      // nút "Đăng xuất" thường (không đỏ).
      await _openAccountTab(t);
      expect(find.text('Chưa vào nhà nào'), findsOneWidget);
      _expectNeutralSignOut(t);

      await _tapText(t, 'Đăng xuất');
      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Đăng xuất')));
      await _settle(t);
      expect(d.auth.currentUser, isNull);
      expect(d.state.needsOnboarding, isTrue);
      expect(find.text('Bắt đầu'), findsOneWidget);
    });

    testWidgets(
        'Thành viên thường bấm Rời nhà (Không gian > Gia đình > Rời hoặc xoá nhà) không hiện lưu ý quản trị duy nhất; hết phiên thì ẩn dòng Rời hoặc xoá nhà',
        (t) async {
      final backend = MemoryBackend();
      final aAuth = FakeAuthService(
          fakeGoogleEmail: 'admin@example.com', fakeGoogleName: 'Quản trị A');
      final a = _Device(backend, 'A', auth: aAuth)..withLocalBook();
      final ua = await _await(t, a.auth.signInWithGoogle());
      await _await(t, a.family.createFamily(ua));
      final code = await _await(t, a.family.createInviteCode());

      final bAuth = FakeAuthService(
          fakeGoogleEmail: 'member@example.com',
          fakeGoogleName: 'Thành viên B');
      await _await(
          t,
          bAuth.registerWithEmail('skip@example.com', 'secret1',
              displayName: 'S'));
      await _await(t, bAuth.signOut());
      final b = _Device(backend, 'B', auth: bAuth)..withLocalBook();
      final ub = await _await(t, b.auth.signInWithGoogle());
      await _await(t, b.family.joinWithCode(ub, code));

      await _pump(t, b);
      await _openSettings(t);

      // Hết phiên -> ẩn dòng Rời hoặc xoá nhà, thẻ tài khoản vẫn có Đăng xuất
      b.state.setCloudSessionExpired(true);
      await t.pumpAndSettle();
      await _openFamilySpaceTab(t);
      await _scrollSettingsToEnd(t);
      expect(find.text('Rời hoặc xoá nhà'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Rời nhà'), findsNothing);
      await _openAccountTab(t);
      expect(find.widgetWithText(OutlinedButton, 'Rời nhà'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Đăng xuất'), findsOneWidget);

      // Có phiên lại -> hiện dòng Rời hoặc xoá nhà; trang riêng có nút Rời nhà
      // viền đỏ, không có lưu ý quản trị duy nhất
      b.state.setCloudSessionExpired(false);
      await t.pumpAndSettle();
      await _openFamilyLeavePageFromSettings(t);
      final leaveFinder = find.widgetWithText(OutlinedButton, 'Rời nhà');
      expect(leaveFinder, findsOneWidget);
      expect(
          t.widget<OutlinedButton>(leaveFinder).style?.side?.resolve({})?.color,
          AppTheme.loveRose.withValues(alpha: 0.45));
      expect(find.text('Xoá nhà'), findsNothing);
      await _tapText(t, 'Rời nhà');
      expect(find.text('Rời nhà?'), findsOneWidget);
      expect(find.textContaining('Bạn đang là quản trị duy nhất của nhà này.'),
          findsNothing);

      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Rời nhà')));
      await _settle(t,
          until: () => find.text('Đã rời nhà.').evaluate().isNotEmpty);
      expect(b.state.isCloudBound, isFalse);
      expect(b.auth.currentUser, isNotNull);
      await _await(t, a.sync.stop());
      await _stop(t, b);
    });

    testWidgets('Đăng xuất Firebase lỗi: máy đã dọn thì vẫn về màn chào',
        (t) async {
      final d = await boundEmail(t, auth: _SignOutFails());
      await _openAccountTab(t);
      await _tapText(t, 'Đăng xuất');
      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Đăng xuất')));
      await _settle(t,
          until: () => find.byType(SnackBar).evaluate().isNotEmpty);
      expect(find.text('Chưa có mạng. Kết nối rồi thử lại.'), findsOneWidget);
      await t.pumpAndSettle();
      expect(d.state.isCloudBound, isFalse);
      expect(d.state.needsOnboarding, isTrue);
      expect(find.text('Bắt đầu'), findsOneWidget);
    });

    testWidgets('Đăng xuất Firebase treo: máy đã dọn thì vẫn về màn chào ngay',
        (t) async {
      final auth = _SignOutHangs();
      final d = await boundEmail(t, auth: auth);
      await _openAccountTab(t);
      await _tapText(t, 'Đăng xuất');
      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Đăng xuất')));
      await _settle(t);
      expect(d.state.isCloudBound, isFalse);
      expect(d.state.needsOnboarding, isTrue);
      expect(find.text('Bắt đầu'), findsOneWidget);
      auth.hang.complete();
      await _settle(t);
    });

    testWidgets('Đang ở nhà trên server: không khôi phục bản sao lưu',
        (t) async {
      final d = await boundEmail(t);
      await t.dragUntilVisible(find.text('Khôi phục'),
          find.byType(ListView).first, const Offset(0, -300));
      await t.ensureVisible(find.text('Khôi phục'));
      await t.pumpAndSettle();
      await t.tap(find.text('Khôi phục'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Đăng xuất trước khi khôi phục bản sao lưu.'),
          findsOneWidget);
      expect(find.text('Khôi phục dữ liệu'), findsNothing);
      await _stop(t, d);
    });

    testWidgets('Cài đặt không còn nút Đặt lại dữ liệu mẫu', (t) async {
      final d = await boundEmail(t);
      await t.dragUntilVisible(find.text('Khôi phục'),
          find.byType(ListView).first, const Offset(0, -300));
      await t.pumpAndSettle();
      expect(find.text('Đặt lại dữ liệu mẫu'), findsNothing);
      await _stop(t, d);
    });
  });

  group('Cài đặt: đăng nhập khi tài khoản đã có nhà', () {
    /// Máy cũ tạo nhà bằng Google; máy này có sổ trên máy với một việc.
    Future<(_Device, _Device)> setup(WidgetTester t) async {
      final backend = MemoryBackend();
      final old = _Device(backend, 'OLD')..withLocalBook();
      final u = await old.auth.signInWithGoogle();
      await _await(t, old.family.createFamily(u));
      await _await(t, old.sync.stop());
      final d = _Device(backend, 'NEW')..withLocalBook();
      d.state.addTask(const HouseholdTask(
          id: 't_mine', title: 'Việc trên máy', assignee: '', dueDate: ''));
      await _pump(t, d);
      await _openSettings(t);
      await _openAccountTab(t);
      await _tapText(t, 'Đăng nhập');
      await _tapText(t, 'Tiếp tục với Google');
      return (old, d);
    }

    testWidgets('Máy có dữ liệu gia đình: hỏi trước; Huỷ thì giữ nguyên',
        (t) async {
      final (_, d) = await setup(t);
      expect(find.text(appL10n.accountReplaceLocalData), findsOneWidget);
      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Huỷ')));
      await _settle(t);
      expect(d.state.isCloudBound, isFalse);
      expect(d.state.tasks.map((x) => x.id), contains('t_mine'));
      expect(d.auth.currentUser, isNull);
      expect(find.text('Đăng nhập'), findsOneWidget);
    });

    testWidgets('Máy có dữ liệu gia đình: đồng ý thì vào nhà', (t) async {
      final (old, d) = await setup(t);
      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Vào nhà')));
      await _settle(t);
      expect(d.state.cloudFamilyId, old.state.cloudFamilyId);
      expect(d.state.tasks.map((x) => x.id), isNot(contains('t_mine')));
      await _stop(t, d);
    });
  });

  testWidgets('Không có máy chủ: màn chào và Cài đặt như cũ', (t) async {
    final state = FamilyHubState();
    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(FamilyHubApp(initialState: state));
    await t.pumpAndSettle();
    expect(find.text('Bắt đầu'), findsOneWidget);
    expect(find.text('Dùng thử với dữ liệu mẫu'), findsOneWidget);
    expect(find.text('Máy của ông bà'), findsNothing);
    expect(find.text('Tôi có mã mời'), findsNothing);
    expect(find.text('Tạo sổ gia đình mới'), findsNothing);

    state.completeOnboardingCreateNew(fullName: 'An', familyName: 'Nhà An');
    await t.pumpAndSettle();
    await _openSettings(t);
    expect(find.text('Đăng nhập'), findsNothing);
    expect(find.text('Đăng xuất'), findsNothing);
    await _openAccountTab(t);
    expect(find.byType(AccountSyncSection), findsNothing);
    expect(find.text('Đăng nhập'), findsNothing);
    expect(find.text('Đăng xuất'), findsNothing);
  });

  testWidgets(
      'Dùng thử, mở Cài đặt -> tab Cá nhân -> "Đăng nhập" -> "Thoát dùng thử": xoá family_hub_demo và mở lại app không bật ngược về mẫu',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);
    await _tapText(t, 'Dùng thử với dữ liệu mẫu');
    expect(d.state.isExploreMode, isTrue);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNotNull);

    await _openSettings(t);
    await _openAccountTab(t);
    await _tapText(t, 'Đăng nhập');
    expect(find.text('Thoát dùng thử?'), findsOneWidget);
    expect(find.text('Quay về sổ của bạn hoặc màn chào.'), findsOneWidget);
    await t.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Thoát dùng thử')));
    await _settle(t);

    expect(d.state.isExploreMode, isFalse);
    expect(d.state.needsOnboarding, isTrue);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNull);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);
    expect(find.text('Bắt đầu'), findsOneWidget);

    final reopened = FamilyHubState(storage: d.store);
    await _await(t, reopened.loadFromStorage(enableFirstRunOnboarding: true));
    expect(reopened.isExploreMode, isFalse);
    expect(reopened.needsOnboarding, isTrue);
    expect(reopened.expenses, isEmpty);
    reopened.dispose();
  });

  testWidgets(
      'Đã có sổ thật có Két, vào dùng thử, mở Cài đặt -> tab Cá nhân -> "Đăng nhập" -> "Thoát dùng thử": xoá family_hub_demo, trả về sổ thật và giữ Két',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..withLocalBook();
    await _await(t, d.state.loadFromStorage(enableFirstRunOnboarding: true));
    d.state.addVaultDocument(_myDoc());
    await _await(t, d.state.enterExploreMode());
    await _pump(t, d);

    await _openSettings(t);
    await _openAccountTab(t);
    await _tapText(t, 'Đăng nhập');
    expect(find.text('Thoát dùng thử?'), findsOneWidget);
    await t.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Thoát dùng thử')));
    await _settle(t);

    expect(d.state.isExploreMode, isFalse);
    expect(d.state.needsOnboarding, isFalse);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNull);
    expect(d.state.vaultDocs.map((v) => v.id), contains('v_mine'));
    expect(d.state.expenses.any((e) => e.id == 'exp_1'), isFalse);

    final reopened = FamilyHubState(storage: d.store);
    await _await(t, reopened.loadFromStorage(enableFirstRunOnboarding: true));
    expect(reopened.isExploreMode, isFalse);
    expect(reopened.needsOnboarding, isFalse);
    expect(reopened.vaultDocs.map((v) => v.id), contains('v_mine'));
    expect(reopened.expenses.any((e) => e.id == 'exp_1'), isFalse);
    reopened.dispose();
  });

  testWidgets(
      'Dùng thử, mở Cài đặt -> Cá nhân -> "Đăng nhập" -> "Thoát dùng thử": không còn nút "Bắt đầu lại", xoá family_hub_demo và mở lại app không bật ngược về mẫu',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);
    await _tapText(t, 'Dùng thử với dữ liệu mẫu');
    expect(d.state.isExploreMode, isTrue);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNotNull);

    await _openSettings(t);
    await _tapText(t, 'Cá nhân');
    expect(find.text('Bắt đầu lại'), findsNothing);
    expect(find.text('Tài khoản'), findsOneWidget);
    await _tapText(t, 'Đăng nhập');
    expect(find.text('Thoát dùng thử?'), findsOneWidget);
    await t.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Thoát dùng thử')));
    await _settle(t);

    expect(d.state.isExploreMode, isFalse);
    expect(d.state.needsOnboarding, isTrue);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNull);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);
    expect(find.text('Bắt đầu'), findsOneWidget);

    final reopened = FamilyHubState(storage: d.store);
    await _await(t, reopened.loadFromStorage(enableFirstRunOnboarding: true));
    expect(reopened.isExploreMode, isFalse);
    expect(reopened.needsOnboarding, isTrue);
    expect(reopened.expenses, isEmpty);
    reopened.dispose();
  });

  testWidgets(
      'Đăng xuất tài khoản A rồi đăng nhập tài khoản B trên cùng thiết bị: '
      'máy không còn bất kỳ dữ liệu nào của A (kể cả khi mở lại app)',
      (t) async {
    final backend = MemoryBackend();
    final d = _Device(backend, 'A')..fresh();
    await _pump(t, d);

    // 1. Đăng ký tài khoản A và tạo nhà A
    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tạo tài khoản');
    await t.enterText(
      find.widgetWithText(TextField, 'Tên của bạn'),
      'Nguyễn Tài Khoản A',
    );
    await t.enterText(
      find.widgetWithText(TextField, 'Email'),
      'taikhoana@example.com',
    );
    await t.enterText(
      find.widgetWithText(TextField, 'Mật khẩu'),
      'secret123',
    );
    await _tapText(t, 'Tạo tài khoản');
    await _tapText(t, 'Tạo nhà mới');
    await _tapText(t, 'Tiếp tục');
    await t.enterText(
      find.widgetWithText(TextField, 'Tên nhà'),
      'Nhà Tài Khoản A',
    );
    await _tapText(t, 'Tạo nhà');
    await _tapText(t, 'Xong, vào nhà');

    expect(d.state.isCloudBound, isTrue);
    final fidA = d.state.cloudFamilyId!;

    // Thêm dữ liệu Cá nhân, Gia đình, Két, PIN két của A
    d.state.addTask(const HouseholdTask(
      id: 't_a_only',
      title: 'Việc riêng của A',
      assignee: '',
      dueDate: '',
      spaceOwner: AppSpace.personal,
    ));
    d.state.addExpense(const ExpenseRecord(
      id: 'e_a_only',
      title: 'Chi tiêu của A',
      amount: 120000,
      category: 'Cá nhân',
      isShared: false,
      date: '05/12/2026',
      spaceOwner: AppSpace.personal,
    ));
    d.state.addSharedNote('Ghi chú bí mật A', 'Nội dung A',
        spaceOwner: 'PERSONAL');
    d.state.addVaultDocument(_myDoc());
    d.state.updateAppPin('2468');
    await _await(t, d.state.flushPersistence());
    await _settle(t);

    // 2. Đăng xuất tài khoản A
    await _openSettings(t);
    await _openAccountTab(t);
    await _tapText(t, 'Đăng xuất');
    expect(find.text(signOutWarning), findsOneWidget);
    await t.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Đăng xuất')));
    await _settle(t);

    expect(d.state.needsOnboarding, isTrue);
    expect(d.state.isCloudBound, isFalse);
    expect(d.auth.currentUser, isNull);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);

    // 3. Đăng nhập tài khoản B trên cùng máy
    await _tapText(t, 'Bắt đầu');
    await _tapText(t, 'Tạo tài khoản');
    await t.enterText(
      find.widgetWithText(TextField, 'Tên của bạn'),
      'Trần Tài Khoản B',
    );
    await t.enterText(
      find.widgetWithText(TextField, 'Email'),
      'taikhoanb@example.com',
    );
    await t.enterText(
      find.widgetWithText(TextField, 'Mật khẩu'),
      'secret123',
    );
    await _tapText(t, 'Tạo tài khoản');
    await _tapText(t, 'Tạo nhà mới');
    await _tapText(t, 'Tiếp tục');
    await t.enterText(
      find.widgetWithText(TextField, 'Tên nhà'),
      'Nhà Tài Khoản B',
    );
    await _tapText(t, 'Tạo nhà');
    await _tapText(t, 'Xong, vào nhà');

    expect(d.state.isCloudBound, isTrue);
    expect(d.state.cloudFamilyId, isNot(fidA));
    expect(d.state.userProfile.fullName, 'Trần Tài Khoản B');
    expect(d.state.spaceSettings(AppSpace.family).name, 'Nhà Tài Khoản B');
    expect(d.state.tasks, isEmpty);
    expect(d.state.expenses, isEmpty);
    expect(d.state.sharedNotes, isEmpty);
    expect(d.state.vaultDocs, isEmpty);
    expect(d.state.appSettings.vaultPin, isEmpty);
    expect(d.state.genealogy.members.map((m) => m.name), ['Trần Tài Khoản B']);
    await _await(t, d.state.flushPersistence());
    await _stop(t, d);

    // 4. Mở lại app từ storage: không còn bất kỳ dữ liệu nào của A
    final reopened = FamilyHubState(storage: d.store);
    await _await(t, reopened.loadFromStorage(enableFirstRunOnboarding: true));
    expect(reopened.needsOnboarding, isFalse);
    expect(reopened.cloudFamilyId, d.state.cloudFamilyId);
    expect(reopened.userProfile.fullName, 'Trần Tài Khoản B');
    expect(reopened.tasks, isEmpty);
    expect(reopened.expenses, isEmpty);
    expect(reopened.sharedNotes, isEmpty);
    expect(reopened.vaultDocs, isEmpty);
    expect(reopened.appSettings.vaultPin, isEmpty);
    reopened.dispose();
  });
}
