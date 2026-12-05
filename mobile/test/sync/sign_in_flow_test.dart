import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/onboarding/presentation/sign_in_screen.dart';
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

VaultDocument _myDoc() => const VaultDocument(
      id: 'v_mine',
      title: 'Hộ chiếu của tôi',
      type: 'Hộ chiếu',
      encryptedSize: '1 KB',
      updatedAt: '2026-12-01',
    );

/// Tạo sổ bằng tài khoản Google từ màn chào.
Future<void> _createWithGoogle(WidgetTester t, String name) async {
  await _tapText(t, 'Tạo gia đình mới');
  await _tapText(t, 'Tiếp tục với Google');
  await t.enterText(find.widgetWithText(TextField, 'Họ và tên'), name);
  await _tapText(t, 'Tiếp tục');
  await _tapText(t, 'Hoàn tất');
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
      'Đăng nhập: Tạo gia đình mới, Google, điền tên, lưu: vào Hôm nay, '
      'trên server có nhà', (t) async {
    final backend = MemoryBackend();
    final d = _Device(backend, 'A')..fresh();
    await _pump(t, d);

    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(find.text('Tạo gia đình mới'), findsOneWidget);
    expect(find.text('Vào nhà bằng mã mời'), findsOneWidget);
    expect(find.text('Dùng thử'), findsOneWidget);
    expect(find.text('Máy của ông bà'), findsNothing);

    await _tapText(t, 'Tạo gia đình mới');
    await _tapText(t, 'Tiếp tục với Google');
    await t.enterText(find.widgetWithText(TextField, 'Họ và tên'), 'Lê Văn An');
    await _tapText(t, 'Tiếp tục');
    await _tapText(t, 'Hoàn tất');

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

    await _tapText(t, 'Vào nhà bằng mã mời');
    await _tapText(t, 'Tiếp tục với Google');
    expect(find.text('Hồ sơ của bạn'), findsOneWidget);
    await _tapText(t, 'Tiếp tục');
    await t.enterText(find.byType(TextField).last, 'ZZZZZZ');
    await _tapText(t, 'Vào nhà');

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
    await _tapText(t, 'Vào nhà bằng mã mời');
    await _tapText(t, 'Tiếp tục với Google');
    expect(find.text('Hồ sơ của bạn'), findsOneWidget);
    await _tapText(t, 'Tiếp tục');
    await t.enterText(find.byType(TextField).last, code.toLowerCase());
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
    await _tapText(t, 'Tạo gia đình mới');
    await _tapText(t, 'Tiếp tục với Google');

    expect(d.state.needsOnboarding, isFalse);
    expect(d.state.cloudFamilyId, old.state.cloudFamilyId);
    expect(find.text('Hôm nay'), findsWidgets);
    expect(find.text('Hồ sơ của bạn'), findsNothing);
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
    await _tapText(t, 'Tạo gia đình mới');
    await t.enterText(
        find.widgetWithText(TextField, 'Email'), 'nobody@example.com');
    await t.enterText(find.widgetWithText(TextField, 'Mật khẩu'), 'secret1');
    await _tapText(t, 'Đăng nhập');
    expect(find.text('Chưa có tài khoản với email này.'), findsOneWidget);
    expect(d.auth.currentUser, isNull);
  });

  testWidgets('Bấm hai lần "Tạo gia đình mới": chỉ một màn đăng nhập',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);
    // Hai lần bấm tới trước khi màn đăng nhập kịp hiện.
    final card = t.widget<SoftSurfaceCard>(find.ancestor(
        of: find.text('Tạo gia đình mới'),
        matching: find.byType(SoftSurfaceCard)));
    card.onTap!();
    card.onTap!();
    await t.pumpAndSettle();
    expect(find.byType(SignInScreen, skipOffstage: false), findsOneWidget);
  });

  testWidgets(
      'Máy mới, dùng thử, rồi thoát dùng thử và đăng nhập tạo sổ: không còn dữ liệu mẫu',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);
    await _tapText(t, 'Dùng thử');

    expect(d.state.isExploreMode, isTrue);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNotNull);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);

    await _tapText(t, 'Tạo gia đình thật');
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
    expect(find.text('Tạo gia đình thật'), findsOneWidget);

    await _tapText(t, 'Tạo gia đình thật');
    expect(d.state.isExploreMode, isFalse);
    expect(d.state.needsOnboarding, isFalse);
    expect(d.state.vaultDocs.map((v) => v.id), contains('v_mine'));
    expect(d.state.expenses.any((e) => e.id == 'exp_1'), isFalse);

    await _openSettings(t);
    await _tapText(t, 'Đăng nhập để đồng bộ');
    await _tapText(t, 'Tiếp tục với Google');
    await _tapText(t, 'Đưa sổ này lên máy chủ');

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

  group('Cài đặt, Tài khoản & đồng bộ', () {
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
      expect(find.text('Tài khoản & đồng bộ'), findsOneWidget);
      expect(find.text('an@example.com'), findsWidgets);
      expect(find.textContaining('Đã đồng bộ lúc'), findsOneWidget);
      expect(find.text('Liên kết Google'), findsOneWidget);
      await _tapText(t, 'Liên kết Google');
      expect(find.text('Liên kết Google'), findsNothing);
      expect(d.auth.currentUser!.providers, contains('google.com'));
      await _stop(t, d);
    });

    testWidgets('Tạo mã mời: quản trị thấy mã 6 ký tự', (t) async {
      final d = await boundEmail(t);
      await _tapText(t, 'Tạo mã mời');
      final code = find.byKey(const ValueKey('invite_code'));
      expect(code, findsOneWidget);
      expect((t.widget(code) as Text).data, hasLength(6));
      expect(find.textContaining('Hạn dùng'), findsOneWidget);
      await _stop(t, d);
    });

    testWidgets('Đăng xuất: hỏi lại, xác nhận xong về màn chào', (t) async {
      final d = await boundEmail(t);
      await _tapText(t, 'Đăng xuất');
      expect(
        find.text('Dữ liệu gia đình trên máy này sẽ được xoá. Dữ liệu vẫn '
            'còn trên server, đăng nhập lại để lấy về.'),
        findsOneWidget,
      );
      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Đăng xuất')));
      await _settle(t);

      expect(d.state.isCloudBound, isFalse);
      expect(d.auth.currentUser, isNull);
      expect(d.state.needsOnboarding, isTrue);
      expect(find.text('Tạo gia đình mới'), findsOneWidget);
    });

    testWidgets('Đăng xuất Firebase lỗi: máy đã dọn thì vẫn về màn chào',
        (t) async {
      final d = await boundEmail(t, auth: _SignOutFails());
      await _tapText(t, 'Đăng xuất');
      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Đăng xuất')));
      await _settle(t,
          until: () => find.byType(SnackBar).evaluate().isNotEmpty);
      expect(find.text('Chưa có mạng. Kết nối rồi thử lại.'), findsOneWidget);
      await t.pumpAndSettle();
      expect(d.state.isCloudBound, isFalse);
      expect(d.state.needsOnboarding, isTrue);
      expect(find.text('Tạo gia đình mới'), findsOneWidget);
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
      await _tapText(t, 'Đăng nhập để đồng bộ');
      await _tapText(t, 'Tiếp tục với Google');
      return (old, d);
    }

    testWidgets('Máy có dữ liệu gia đình: hỏi trước; Huỷ thì giữ nguyên',
        (t) async {
      final (_, d) = await setup(t);
      expect(find.text(replaceLocalDataMessage), findsOneWidget);
      await t.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Huỷ')));
      await _settle(t);
      expect(d.state.isCloudBound, isFalse);
      expect(d.state.tasks.map((x) => x.id), contains('t_mine'));
      expect(d.auth.currentUser, isNull);
      expect(find.text('Đăng nhập để đồng bộ'), findsOneWidget);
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
    expect(find.text('Dùng một mình trên máy này'), findsOneWidget);
    expect(find.text('Dùng thử'), findsOneWidget);
    expect(find.text('Máy của ông bà'), findsNothing);
    expect(find.text('Tôi có mã mời'), findsNothing);
    expect(find.text('Tạo sổ gia đình mới'), findsNothing);

    state.completeOnboardingCreateNew(fullName: 'An', familyName: 'Nhà An');
    await t.pumpAndSettle();
    await _openSettings(t);
    expect(find.text('Tài khoản & đồng bộ'), findsNothing);
    expect(find.text('Đăng nhập để đồng bộ'), findsNothing);
  });

  testWidgets(
      'Dùng thử, mở Cài đặt -> "Đăng nhập để đồng bộ" -> "Mở màn chào": xoá family_hub_demo và mở lại app không bật ngược về mẫu',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);
    await _tapText(t, 'Dùng thử');
    expect(d.state.isExploreMode, isTrue);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNotNull);

    await _openSettings(t);
    await _tapText(t, 'Đăng nhập để đồng bộ');
    expect(find.text('Bắt đầu sổ thật?'), findsOneWidget);
    await _tapText(t, 'Mở màn chào');

    expect(d.state.isExploreMode, isFalse);
    expect(d.state.needsOnboarding, isTrue);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNull);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);
    expect(find.text('Tạo gia đình mới'), findsOneWidget);

    final reopened = FamilyHubState(storage: d.store);
    await _await(t, reopened.loadFromStorage(enableFirstRunOnboarding: true));
    expect(reopened.isExploreMode, isFalse);
    expect(reopened.needsOnboarding, isTrue);
    expect(reopened.expenses, isEmpty);
    reopened.dispose();
  });

  testWidgets(
      'Đã có sổ thật có Két, vào dùng thử, mở Cài đặt -> "Đăng nhập để đồng bộ" -> "Mở màn chào": xoá family_hub_demo, giữ Két thật và bỏ cờ isExploreMode',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..withLocalBook();
    await _await(t, d.state.loadFromStorage(enableFirstRunOnboarding: true));
    d.state.addVaultDocument(_myDoc());
    await _await(t, d.state.enterExploreMode());
    await _pump(t, d);

    await _openSettings(t);
    await _tapText(t, 'Đăng nhập để đồng bộ');
    await _tapText(t, 'Mở màn chào');

    expect(d.state.isExploreMode, isFalse);
    expect(d.state.needsOnboarding, isTrue);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNull);
    expect(d.state.vaultDocs.map((v) => v.id), contains('v_mine'));
    expect(d.state.expenses.any((e) => e.id == 'exp_1'), isFalse);
    expect(find.text('Tạo gia đình mới'), findsOneWidget);

    final reopened = FamilyHubState(storage: d.store);
    await _await(t, reopened.loadFromStorage(enableFirstRunOnboarding: true));
    expect(reopened.isExploreMode, isFalse);
    expect(reopened.vaultDocs.map((v) => v.id), contains('v_mine'));
    expect(reopened.expenses.any((e) => e.id == 'exp_1'), isFalse);
    reopened.dispose();
  });

  testWidgets(
      'Dùng thử, mở Cài đặt -> Cá nhân -> "Đăng nhập để đồng bộ" -> "Mở màn chào": không còn nút "Bắt đầu lại", xoá family_hub_demo và mở lại app không bật ngược về mẫu',
      (t) async {
    final d = _Device(MemoryBackend(), 'A')..fresh();
    await _pump(t, d);
    await _tapText(t, 'Dùng thử');
    expect(d.state.isExploreMode, isTrue);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNotNull);

    await _openSettings(t);
    await _tapText(t, 'Cá nhân');
    expect(find.text('Bắt đầu lại'), findsNothing);
    expect(find.text('Tài khoản & đồng bộ'), findsOneWidget);
    await _tapText(t, 'Đăng nhập để đồng bộ');
    await _tapText(t, 'Mở màn chào');

    expect(d.state.isExploreMode, isFalse);
    expect(d.state.needsOnboarding, isTrue);
    expect(await d.store.readJson(FamilyHubState.demoStorageKey), isNull);
    expect(await d.store.readJson(FamilyHubState.storageKey), isNull);
    expect(find.text('Tạo gia đình mới'), findsOneWidget);

    final reopened = FamilyHubState(storage: d.store);
    await _await(t, reopened.loadFromStorage(enableFirstRunOnboarding: true));
    expect(reopened.isExploreMode, isFalse);
    expect(reopened.needsOnboarding, isTrue);
    expect(reopened.expenses, isEmpty);
    reopened.dispose();
  });
}
