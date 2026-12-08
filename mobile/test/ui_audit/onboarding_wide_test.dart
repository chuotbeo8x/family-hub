import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/onboarding/presentation/account_identity_sheets.dart';
import 'package:family_hub/features/onboarding/presentation/onboarding_screen.dart';
import 'package:family_hub/features/onboarding/presentation/sign_in_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

String _resolveAssetPath(String relativeFromMobile) {
  if (File(relativeFromMobile).existsSync()) return relativeFromMobile;
  final fromRepoRoot = 'mobile/$relativeFromMobile';
  if (File(fromRepoRoot).existsSync()) return fromRepoRoot;
  return relativeFromMobile;
}

Finder _filledButton(String label) => find
    .ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((w) => w is FilledButton),
    )
    .first;

Finder _textButton(String label) => find
    .ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((w) => w is TextButton),
    )
    .first;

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

Future<void> _loadAppFonts() async {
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

void main() {
  setUpAll(() async {
    await _loadAppFonts();
  });
  void setViewport(WidgetTester t, Size size) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
  }

  ({
    FamilyHubState state,
    FakeAuthService auth,
    CloudServices cloud,
  }) createCloudHarness(
    WidgetTester t, {
    bool sample = false,
  }) {
    final store = MemoryKeyValueStore();
    final state = sample
        ? FamilyHubState.sample(
            storage: store,
            alarmService: MockLocalAlarmService(),
          )
        : FamilyHubState(
            storage: store,
            alarmService: MockLocalAlarmService(),
          );
    final auth = FakeAuthService();
    final remote = MemoryRemoteStore.client(MemoryBackend(), 'onboarding_test');
    final sync = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: 'onboarding_test',
    );
    final family = CloudFamilyService(
      remote: remote,
      state: state,
      sync: sync,
    );
    final cloud = CloudServices(auth: auth, family: family, sync: sync);
    addTearDown(() {
      sync.stop();
      state.dispose();
    });
    return (state: state, auth: auth, cloud: cloud);
  }

  FamilyHubState createLocalState(WidgetTester t, {bool sample = false}) {
    final store = MemoryKeyValueStore();
    final state = sample
        ? FamilyHubState.sample(
            storage: store,
            alarmService: MockLocalAlarmService(),
          )
        : FamilyHubState(
            storage: store,
            alarmService: MockLocalAlarmService(),
          );
    addTearDown(state.dispose);
    return state;
  }

  void expectCenteredAndCapped(
    WidgetTester t,
    Finder finder,
    double viewportWidth, {
    double maxWidth = HubBreakpoints.maxFormWidth,
    String? reason,
  }) {
    final rect = t.getRect(finder);
    expect(rect.width, lessThanOrEqualTo(maxWidth), reason: reason);
    final leftMargin = rect.left;
    final rightMargin = viewportWidth - rect.right;
    expect(
      (leftMargin - rightMargin).abs(),
      lessThanOrEqualTo(1.0),
      reason: '$reason (left=$leftMargin, right=$rightMargin)',
    );
  }

  Future<void> pumpOnboarding(
    WidgetTester t, {
    required FamilyHubState state,
    CloudServices? cloud,
    Object? appKey,
  }) async {
    await t.pumpWidget(
      CloudScope(
        services: cloud,
        child: FamilyHubScope(
          state: state,
          child: MaterialApp(
            key: appKey != null ? ValueKey(appKey) : null,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            home: const OnboardingScreen(),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  group('OnboardingScreen bo cuc man rong & dien thoai', () {
    testWidgets(
      '1440x900 va 820x1180: buoc 0 hero, nut Bat dau va the May cua ong ba <= 560px va can giua',
      (t) async {
        for (final viewport in [
          const Size(1440, 900),
          const Size(820, 1180),
        ]) {
          setViewport(t, viewport);
          final harness = createCloudHarness(t);

          await pumpOnboarding(
            t,
            state: harness.state,
            cloud: harness.cloud,
            appKey: viewport,
          );
          expect(t.takeException(), isNull, reason: '$viewport');

          final heroFinder = find
              .ancestor(
                of: find.text('Gìn giữ nếp nhà,\nkết nối nhiều thế hệ'),
                matching: find.byType(Container),
              )
              .first;
          expectCenteredAndCapped(
            t,
            heroFinder,
            viewport.width,
            reason: 'Hero at $viewport',
          );

          final cards = find.byType(SoftSurfaceCard);
          expect(cards, findsOneWidget, reason: '$viewport');
          expectCenteredAndCapped(
            t,
            cards,
            viewport.width,
            reason: 'Senior card at $viewport',
          );
          expectCenteredAndCapped(
            t,
            _filledButton('Bắt đầu'),
            viewport.width,
            reason: 'Start button at $viewport',
          );
        }
      },
    );

    testWidgets(
      '1440x900 va 820x1180: man chon, Ban la ai va Nha cua ban co header va than <= 560px, can giua',
      (t) async {
        for (final viewport in [
          const Size(1440, 900),
          const Size(820, 1180),
        ]) {
          setViewport(t, viewport);
          final harness = createCloudHarness(t);
          await harness.auth.signInWithGoogle();

          await pumpOnboarding(
            t,
            state: harness.state,
            cloud: harness.cloud,
            appKey: viewport,
          );

          // Bam Bat dau -> vao man chon vi tai khoan chua co nha.
          await t.tap(find.text('Bắt đầu'));
          await t.pumpAndSettle();
          expect(find.text('Tài khoản này chưa ở nhà nào.'), findsOneWidget,
              reason: '$viewport');

          final step3Header = find
              .ancestor(
                of: find.byTooltip('Quay lại'),
                matching: find.byType(Padding),
              )
              .first;
          expectCenteredAndCapped(
            t,
            step3Header,
            viewport.width,
            reason: 'Step 3 header at $viewport',
          );
          final step3Card = find.widgetWithText(SoftSurfaceCard, 'Tạo nhà mới');
          expectCenteredAndCapped(
            t,
            step3Card,
            viewport.width,
            reason: 'Step 3 body card at $viewport',
          );

          // Bam Tao nha moi -> vao Ban la ai.
          await t.tap(find.text('Tạo nhà mới'));
          await t.pumpAndSettle();
          expect(find.text('Bạn là ai'), findsOneWidget, reason: '$viewport');

          final step1Header = find
              .ancestor(
                of: find.byTooltip('Quay lại'),
                matching: find.byType(Padding),
              )
              .first;
          expectCenteredAndCapped(
            t,
            step1Header,
            viewport.width,
            reason: 'Step 1 header at $viewport',
          );
          expectCenteredAndCapped(
            t,
            find.widgetWithText(TextField, 'Họ và tên'),
            viewport.width,
            reason: 'Step 1 name field at $viewport',
          );
          expectCenteredAndCapped(
            t,
            _filledButton('Tiếp tục'),
            viewport.width,
            reason: 'Step 1 submit button at $viewport',
          );

          // Nhap ho ten -> vao Nha cua ban.
          await t.enterText(
            find.widgetWithText(TextField, 'Họ và tên'),
            'Nguyễn Văn Hùng',
          );
          await t.tap(find.text('Tiếp tục'));
          await t.pumpAndSettle();
          expect(find.text('Nhà của bạn'), findsOneWidget, reason: '$viewport');

          final step2Header = find
              .ancestor(
                of: find.byTooltip('Quay lại'),
                matching: find.byType(Padding),
              )
              .first;
          expectCenteredAndCapped(
            t,
            step2Header,
            viewport.width,
            reason: 'Step 2 header at $viewport',
          );
          expectCenteredAndCapped(
            t,
            find.widgetWithText(TextField, 'Tên nhà'),
            viewport.width,
            reason: 'Step 2 house field at $viewport',
          );
          expectCenteredAndCapped(
            t,
            _filledButton('Tạo nhà'),
            viewport.width,
            reason: 'Step 2 submit button at $viewport',
          );
        }
      },
    );

    testWidgets('390x844: OnboardingScreen hien thi binh thuong, Hero rong 350px', (t) async {
      setViewport(t, const Size(390, 844));
      final harness = createCloudHarness(t);

      await pumpOnboarding(t, state: harness.state, cloud: harness.cloud);
      expect(t.takeException(), isNull);

      final heroFinder = find
          .ancestor(
            of: find.text('Gìn giữ nếp nhà,\nkết nối nhiều thế hệ'),
            matching: find.byType(Container),
          )
          .first;
      expect(t.getSize(heroFinder).width, 350.0);

      expect(t.getSize(find.byType(SoftSurfaceCard)).width, 350.0);
      expect(t.getSize(_filledButton('Bắt đầu')).width, 350.0);
    });

    testWidgets(
      '1440x900: buoc 0, buoc 3 OnboardingScreen va SignInScreen can giua theo chieu doc',
      (t) async {
        const viewport = Size(1440, 900);
        setViewport(t, viewport);
        final harness = createCloudHarness(t);
        await harness.auth.signInWithGoogle();

        await pumpOnboarding(
          t,
          state: harness.state,
          cloud: harness.cloud,
          appKey: 'v-center-onboarding',
        );

        final heroTop = t
            .getRect(
              find
                  .ancestor(
                    of: find.text('Gìn giữ nếp nhà,\nkết nối nhiều thế hệ'),
                    matching: find.byType(Container),
                  )
                  .first,
            )
            .top;
        final tryBottom =
            t.getRect(_textButton('Dùng thử với dữ liệu mẫu')).bottom;
        final step0TopGap = heroTop;
        final step0BottomGap = viewport.height - tryBottom;
        expect(step0TopGap, greaterThan(40));
        expect((step0TopGap - step0BottomGap).abs(), lessThanOrEqualTo(32));

        await t.tap(find.text('Bắt đầu'));
        await t.pumpAndSettle();
        final step3HeaderTop = t
            .getRect(
              find
                  .ancestor(
                    of: find.byTooltip('Quay lại'),
                    matching: find.byType(Padding),
                  )
                  .first,
            )
            .top;
        final step3Bottom = t
            .getRect(_textButton('Đăng xuất'))
            .bottom;
        final step3TopGap = step3HeaderTop;
        final step3BottomGap = viewport.height - step3Bottom;
        expect(step3TopGap, greaterThan(40));
        expect((step3TopGap - step3BottomGap).abs(), lessThanOrEqualTo(32));

        await t.pumpWidget(
          MaterialApp(
            key: const ValueKey('v-center-signin'),
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            home: SignInScreen(auth: FakeAuthService()),
          ),
        );
        await t.pumpAndSettle();

        final bodyTop = t.getRect(find.byType(AppBar)).bottom;
        final introTop = t
            .getRect(
              find.text(
                'Đăng nhập để cả nhà dùng chung một sổ, đổi máy không mất dữ liệu.',
              ),
            )
            .top;
        final emailBottom =
            t.getRect(find.byType(SoftSurfaceCard).first).bottom;
        final signInTopGap = introTop - bodyTop;
        final signInBottomGap = viewport.height - emailBottom;
        expect(signInTopGap, greaterThan(40));
        expect((signInTopGap - signInBottomGap).abs(), lessThanOrEqualTo(32));
      },
    );
  });

  group('SignInScreen & openJoinWithCode bo cuc man rong & dien thoai', () {
    testWidgets(
      '1440x900 va 820x1180: nut Google va the email <= 560px va can giua',
      (t) async {
        for (final viewport in [
          const Size(1440, 900),
          const Size(820, 1180),
        ]) {
          setViewport(t, viewport);
          final auth = FakeAuthService();
          await t.pumpWidget(
            MaterialApp(
              key: ValueKey(viewport),
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              home: SignInScreen(auth: auth),
            ),
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: '$viewport');

          final googleBtn = find.widgetWithText(HubButton, 'Tiếp tục với Google');
          expectCenteredAndCapped(
            t,
            googleBtn,
            viewport.width,
            reason: 'Google button at $viewport',
          );

          final emailCard = find.byType(SoftSurfaceCard).first;
          expectCenteredAndCapped(
            t,
            emailCard,
            viewport.width,
            reason: 'Email card at $viewport',
          );
        }
      },
    );

    testWidgets('390x844: SignInScreen hien thi binh thuong khong tran', (t) async {
      setViewport(t, const Size(390, 844));
      final auth = FakeAuthService();
      await t.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          home: SignInScreen(auth: auth),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);

      expect(
        t.getSize(find.widgetWithText(HubButton, 'Tiếp tục với Google')).width,
        358.0,
      );
      expect(t.getSize(find.byType(SoftSurfaceCard).first).width, 358.0);
    });

    testWidgets('1440x900 va 800x600: openJoinWithCode giu than form <= 560px', (t) async {
      for (final viewport in [
        const Size(1440, 900),
        const Size(800, 600),
      ]) {
        setViewport(t, viewport);
        final harness = createCloudHarness(t);
        const user = AuthUser(uid: 'u1', email: 'u1@example.com');

        await t.pumpWidget(
          MaterialApp(
            key: ValueKey(viewport),
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => openJoinWithCode(
                    context,
                    cloud: harness.cloud,
                    user: user,
                  ),
                  child: const Text('Mo nhap ma'),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('Mo nhap ma'));
        await t.pumpAndSettle();

        expect(t.takeException(), isNull, reason: '$viewport');
        expectCenteredAndCapped(
          t,
          find.byType(HubFormSection).first,
          viewport.width,
          reason: 'openJoinWithCode body at $viewport',
        );
      }
    });
  });

  group('account_identity_sheets thich ung theo nguong 840px', () {
    Future<void> openSheetTrigger(
      WidgetTester t, {
      required Size viewport,
      required FamilyHubState state,
      required void Function(BuildContext ctx) onOpen,
    }) async {
      setViewport(t, viewport);
      await t.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            key: ValueKey('${viewport}_${identityHashCode(onOpen)}'),
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => Align(
                  alignment: Alignment.topLeft,
                  child: ElevatedButton(
                    onPressed: () => onOpen(context),
                    child: const Text('Mo sheet'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Mo sheet'));
      await t.pumpAndSettle();
    }

    testWidgets(
      '390x844 va 800x600: showRedeemInviteSheet va showCreateInviteSheet mo BottomSheet co HubSheetHandle, <= 560px o 800x600',
      (t) async {
        for (final viewport in [
          const Size(390, 844),
          const Size(800, 600),
        ]) {
          final state = createLocalState(t, sample: true);

          await openSheetTrigger(
            t,
            viewport: viewport,
            state: state,
            onOpen: (ctx) => showRedeemInviteSheet(ctx, state),
          );
          expect(t.takeException(), isNull, reason: 'Redeem at $viewport');
          expect(find.byType(BottomSheet), findsOneWidget, reason: '$viewport');
          expect(find.byType(HubSheetHandle), findsOneWidget, reason: '$viewport');
          expect(find.byType(Dialog), findsNothing, reason: '$viewport');
          expect(find.byType(AlertDialog), findsNothing, reason: '$viewport');
          if (viewport.width >= HubBreakpoints.medium) {
            final sheetSurface = find
                .descendant(
                  of: find.byType(BottomSheet),
                  matching: find.byType(Material),
                )
                .first;
            expect(
              t.getSize(sheetSurface).width,
              lessThanOrEqualTo(HubBreakpoints.maxFormWidth),
              reason: 'Redeem medium width at $viewport',
            );
          }

          Navigator.of(t.element(find.byType(BottomSheet))).pop();
          await t.pumpAndSettle();

          await openSheetTrigger(
            t,
            viewport: viewport,
            state: state,
            onOpen: (ctx) => showCreateInviteSheet(
              ctx,
              state,
              space: AppSpace.family,
            ),
          );
          expect(t.takeException(), isNull, reason: 'CreateInvite at $viewport');
          expect(find.byType(BottomSheet), findsOneWidget, reason: '$viewport');
          expect(find.byType(HubSheetHandle), findsOneWidget, reason: '$viewport');
          expect(find.byType(Dialog), findsNothing, reason: '$viewport');
          expect(find.byType(AlertDialog), findsNothing, reason: '$viewport');
          if (viewport.width >= HubBreakpoints.medium) {
            final sheetSurface = find
                .descendant(
                  of: find.byType(BottomSheet),
                  matching: find.byType(Material),
                )
                .first;
            expect(
              t.getSize(sheetSurface).width,
              lessThanOrEqualTo(HubBreakpoints.maxFormWidth),
              reason: 'CreateInvite medium width at $viewport',
            );
          }
          Navigator.of(t.element(find.byType(BottomSheet))).pop();
          await t.pumpAndSettle();
        }
      },
    );

    testWidgets(
      '1180x820 va 1440x900: showRedeemInviteSheet, showCreateInviteSheet va showClaimAndMergeSheet mo Dialog <= 560px, an HubSheetHandle, dong duoc bang nut Dong va Esc',
      (t) async {
        for (final viewport in [
          const Size(1180, 820),
          const Size(1440, 900),
        ]) {
          final state = createLocalState(t, sample: true);

          for (final sheetCase in [
            (
              name: 'showRedeemInviteSheet',
              open: (BuildContext ctx) => showRedeemInviteSheet(ctx, state),
            ),
            (
              name: 'showCreateInviteSheet',
              open: (BuildContext ctx) => showCreateInviteSheet(
                    ctx,
                    state,
                    space: AppSpace.family,
                  ),
            ),
            (
              name: 'showClaimAndMergeSheet',
              open: (BuildContext ctx) => showClaimAndMergeSheet(
                    ctx,
                    state,
                    AppSpace.family,
                  ),
            ),
          ]) {
            await openSheetTrigger(
              t,
              viewport: viewport,
              state: state,
              onOpen: sheetCase.open,
            );
            expect(t.takeException(), isNull, reason: '${sheetCase.name} at $viewport');
            expect(find.byType(Dialog), findsOneWidget, reason: '${sheetCase.name} at $viewport');
            expect(find.byType(AlertDialog), findsNothing, reason: '${sheetCase.name} at $viewport');
            expect(find.byType(BottomSheet), findsNothing, reason: '${sheetCase.name} at $viewport');
            expect(find.byType(HubSheetHandle), findsNothing, reason: '${sheetCase.name} at $viewport');
            final dialogSurface = find
                .descendant(
                  of: find.byType(Dialog),
                  matching: find.byType(Material),
                )
                .first;
            expectCenteredAndCapped(
              t,
              dialogSurface,
              viewport.width,
              reason: '${sheetCase.name} width at $viewport',
            );

            if (sheetCase.name == 'showCreateInviteSheet') {
              await t.tap(find.text('Tạo mã mời'));
              await t.pumpAndSettle();
              expect(t.takeException(), isNull, reason: 'QR dialog overflow check at $viewport');
              expect(find.byType(VisualInviteQrBox), findsOneWidget);
            }

            // Dong bang nut Dong o dau hop thoai.
            final closeBtn = find.byTooltip('Đóng');
            expect(closeBtn, findsOneWidget, reason: '${sheetCase.name} close button at $viewport');
            await t.tap(closeBtn);
            await t.pumpAndSettle();
            expect(find.byType(Dialog), findsNothing, reason: '${sheetCase.name} closed by button at $viewport');

            // Mo lai va dong bang phim Esc.
            await t.tap(find.text('Mo sheet'));
            await t.pumpAndSettle();
            expect(find.byType(Dialog), findsOneWidget);
            await t.sendKeyEvent(LogicalKeyboardKey.escape);
            await t.pumpAndSettle();
            expect(find.byType(Dialog), findsNothing, reason: '${sheetCase.name} closed by Esc at $viewport');
          }
        }
      },
    );
  });

  group('Con tro chuot click cho cac vung bam nang cap', () {
    testWidgets(
      'OnboardingScreen: _OnboardingChoiceCard co con tro SystemMouseCursors.click khi re chuot',
      (t) async {
        setViewport(t, const Size(1440, 900));
        final harness = createCloudHarness(t);

        await pumpOnboarding(t, state: harness.state, cloud: harness.cloud);

        final gesture = await t.createGesture(kind: PointerDeviceKind.mouse);
        await gesture.addPointer(location: Offset.zero);
        addTearDown(gesture.removePointer);
        await gesture.moveTo(t.getCenter(find.text('Máy của ông bà')));
        await t.pump();

        expect(
          RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
          SystemMouseCursors.click,
        );
      },
    );

    testWidgets(
      'account_identity_sheets: nut chon mau trong showCreateSpaceSheet dung HubClickable co SystemMouseCursors.click va Semantics button',
      (t) async {
        setViewport(t, const Size(1180, 820));
        final state = createLocalState(t, sample: true);

        await t.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () => showCreateSpaceSheet(context, state),
                    child: const Text('Tao khong gian'),
                  ),
                ),
              ),
            ),
          ),
        );

        await t.tap(find.text('Tao khong gian'));
        await t.pumpAndSettle();

        final swatches = find.descendant(
          of: find.byType(Wrap),
          matching: find.byType(HubClickable),
        );
        expect(swatches, findsNWidgets(6));

        final mouseRegion = t.widget<MouseRegion>(
          find
              .descendant(
                of: swatches.first,
                matching: find.byType(MouseRegion),
              )
              .first,
        );
        expect(mouseRegion.cursor, SystemMouseCursors.click);

        final buttonSemantics = find.descendant(
          of: swatches.first,
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.button == true,
          ),
        );
        expect(buttonSemantics, findsOneWidget);

        final gesture = await t.createGesture(kind: PointerDeviceKind.mouse);
        await gesture.addPointer(location: Offset.zero);
        addTearDown(gesture.removePointer);
        await gesture.moveTo(t.getCenter(swatches.at(1)));
        await t.pump();

        expect(
          RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
          SystemMouseCursors.click,
        );

        await t.tap(swatches.at(1));
        await t.pump();
        expect(
          find.descendant(
            of: swatches.at(1),
            matching: find.byIcon(Icons.check_rounded),
          ),
          findsOneWidget,
        );
      },
    );
  });
}
