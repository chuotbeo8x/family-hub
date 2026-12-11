import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/web_login_client.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/onboarding/presentation/onboarding_screen.dart';
import 'package:family_hub/features/onboarding/presentation/web_qr_login.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _ExpiringClient extends MemoryWebLoginClient {
  @override
  Future<WebLoginClaim> claim(WebLoginSession session) async =>
      const WebLoginClaim(WebLoginStatus.expired);
}

void main() {
  tearDown(() => debugIsWebBuild = null);

  ({FamilyHubState state, FakeAuthService auth, CloudServices cloud})
      harness(WidgetTester t, WebLoginClient client) {
    final store = MemoryKeyValueStore();
    final state =
        FamilyHubState(storage: store, alarmService: MockLocalAlarmService());
    final auth = FakeAuthService();
    final remote = MemoryRemoteStore.client(MemoryBackend(), 'web_qr_test');
    final sync = SyncEngine(
        state: state, remote: remote, local: store, deviceId: 'web_qr_test');
    final family =
        CloudFamilyService(remote: remote, state: state, sync: sync);
    final cloud =
        CloudServices(auth: auth, family: family, sync: sync, webLogin: client);
    addTearDown(() {
      sync.stop();
      state.dispose();
    });
    return (state: state, auth: auth, cloud: cloud);
  }

  Future<void> pumpWelcome(
    WidgetTester t, {
    required FamilyHubState state,
    required CloudServices cloud,
  }) async {
    t.view.physicalSize = const Size(1280, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(CloudScope(
      services: cloud,
      child: FamilyHubScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const OnboardingScreen(),
        ),
      ),
    ));
    // Đọc công tắc, tạo phiên.
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  test('đọc số hiệu phiên từ QR', () {
    final id = 'abcdefghijklmnop1234';
    expect(webLoginIdFromQr(webLoginQrPayload(id)), id);
    expect(webLoginIdFromQr('giaky://join?code=AB-1234'), isNull);
    expect(webLoginIdFromQr('$webLoginQrPrefix../x'), isNull);
    expect(webLoginIdFromQr('random text'), isNull);
  });

  testWidgets('web bật QR: chỉ có mã QR, quét xong thì vào', (t) async {
    debugIsWebBuild = true;
    final client = MemoryWebLoginClient(qrOnly: true)..approvingUid = 'u_lan';
    final h = harness(t, client);
    await pumpWelcome(t, state: h.state, cloud: h.cloud);

    expect(find.byKey(const ValueKey('web_qr_login_page')), findsOneWidget);
    expect(find.byKey(const ValueKey('web_login_qr')), findsOneWidget);
    expect(find.text('Bản máy tính'), findsOneWidget);
    expect(find.text('Bắt đầu'), findsNothing);
    expect(find.text('Dùng thử với dữ liệu mẫu'), findsNothing);
    expect(find.text('Máy của ông bà'), findsNothing);
    expect(client.startCount, 1);

    // Điện thoại quét và đồng ý.
    expect(await client.approve('memorywebloginid0'), WebLoginStatus.approved);
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(milliseconds: 100));
    await t.pumpAndSettle();

    expect(h.auth.currentUser?.uid, 'u_lan');
    // Tài khoản chưa có nhà: sang bước chọn.
    expect(find.text('Tài khoản này chưa ở nhà nào.'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('WebQrLoginPage hiển thị gọn gàng trên màn hình hẹp không tràn',
      (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final client = MemoryWebLoginClient(qrOnly: true);
    final auth = FakeAuthService();
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: WebQrLoginScreen(client: client, auth: auth),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const ValueKey('web_qr_login_page')), findsOneWidget);
    expect(find.byKey(const ValueKey('web_login_qr')), findsOneWidget);
    expect(find.text('Đăng nhập bằng điện thoại'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  for (final size in const [Size(1920, 1400), Size(1280, 800), Size(390, 844)]) {
    testWidgets(
        'trang QR ${size.width.toInt()}x${size.height.toInt()}: logo nằm trên dải xanh, thẻ đè lên mép dải',
        (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);

      await t.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: WebQrLoginScreen(
          client: MemoryWebLoginClient(qrOnly: true),
          auth: FakeAuthService(),
        ),
      ));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));

      final band = t.getRect(find.byKey(const ValueKey('web_qr_band')));
      final brand = t.getRect(find.byKey(const ValueKey('web_qr_brand')));
      final card = t.getRect(find.byKey(const ValueKey('web_qr_card')));
      expect(band.height, webQrBandHeight);
      expect(brand.top, greaterThanOrEqualTo(band.top));
      expect(brand.bottom, lessThanOrEqualTo(band.bottom));
      expect(card.top, lessThan(band.bottom));
      expect(card.bottom, greaterThan(band.bottom));
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('web tắt QR: có Bắt đầu, thêm lựa chọn đăng nhập bằng điện thoại',
      (t) async {
    debugIsWebBuild = true;
    final client = MemoryWebLoginClient(qrOnly: false);
    final h = harness(t, client);
    await pumpWelcome(t, state: h.state, cloud: h.cloud);

    expect(find.text('Bắt đầu'), findsOneWidget);
    expect(find.text('Đăng nhập bằng điện thoại'), findsOneWidget);
    expect(find.byKey(const ValueKey('web_login_qr')), findsNothing);
    expect(client.startCount, 0);
  });

  testWidgets('app điện thoại: không có QR trên màn chào', (t) async {
    debugIsWebBuild = false;
    final client = MemoryWebLoginClient(qrOnly: true);
    final h = harness(t, client);
    await pumpWelcome(t, state: h.state, cloud: h.cloud);

    expect(find.text('Bắt đầu'), findsOneWidget);
    expect(find.text('Đăng nhập bằng điện thoại'), findsNothing);
    expect(find.byKey(const ValueKey('web_login_qr')), findsNothing);
  });

  testWidgets('mã hết hạn: tự đổi vài lần rồi chờ bấm Tạo mã mới',
      (t) async {
    final client = _ExpiringClient();
    final auth = FakeAuthService();
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: WebQrLoginPanel(
            client: client,
            auth: auth,
            onSignedIn: (_) {},
            maxAutoRenew: 2,
          ),
        ),
      ),
    ));
    await t.pump();
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(seconds: 2));
      await t.pump();
    }
    expect(client.startCount, 3);
    expect(find.text('Tạo mã mới'), findsOneWidget);

    await t.tap(find.text('Tạo mã mới'));
    await t.pump();
    expect(client.startCount, 4);
    expect(find.byKey(const ValueKey('web_login_qr')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('điện thoại: hỏi lại tên máy rồi mới cho vào', (t) async {
    final client = MemoryWebLoginClient();
    final session = await client.start();
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: Builder(
          builder: (ctx) => TextButton(
            onPressed: () => approveWebLoginId(ctx, client, session.id),
            child: const Text('quét'),
          ),
        ),
      ),
    ));

    await t.tap(find.text('quét'));
    await t.pumpAndSettle();
    expect(find.text('Đăng nhập trên Chrome trên Windows?'), findsOneWidget);
    await t.tap(find.text('Đồng ý'));
    await t.pumpAndSettle();
    expect(find.text('Đã cho máy tính đăng nhập.'), findsOneWidget);
    expect(client.approvedUid[session.id], 'u1');

    // Quét lại mã đã dùng: báo không còn dùng được, không hỏi.
    await t.tap(find.text('quét'));
    await t.pumpAndSettle();
    expect(find.textContaining('không còn dùng được'), findsOneWidget);
  });
}
