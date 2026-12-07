import 'dart:io';
import 'dart:math' as math;

import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/today/presentation/today_screen.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

String _resolveAssetPath(String relativeFromMobile) {
  if (File(relativeFromMobile).existsSync()) return relativeFromMobile;
  final fromRepoRoot = 'mobile/$relativeFromMobile';
  if (File(fromRepoRoot).existsSync()) return fromRepoRoot;
  return relativeFromMobile;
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

  FamilyHubState createSampleState(WidgetTester t) {
    hubNowOverride = () => DateTime(2026, 12, 7, 7, 30);
    addTearDown(() => hubNowOverride = null);
    final state = FamilyHubState.sample(
      storage: MemoryKeyValueStore(),
      alarmService: MockLocalAlarmService(),
    );
    addTearDown(state.dispose);
    return state;
  }

  Finder insideRightBody(WidgetTester t, Finder base, double minLeft) {
    final matched = <Element>{};
    for (final el in base.evaluate()) {
      final box = el.renderObject;
      if (box is RenderBox && box.hasSize) {
        final center = box.localToGlobal(box.size.center(Offset.zero));
        if (center.dx >= minLeft) matched.add(el);
      }
    }
    return find.byElementPredicate(matched.contains);
  }

  Finder insideLeftSidebar(WidgetTester t, Finder base, double maxRight) {
    final matched = <Element>{};
    for (final el in base.evaluate()) {
      final box = el.renderObject;
      if (box is RenderBox && box.hasSize) {
        final center = box.localToGlobal(box.size.center(Offset.zero));
        if (center.dx < maxRight) matched.add(el);
      }
    }
    return find.byElementPredicate(matched.contains);
  }

  group('TodayScreen bo cuc man rong & bo loc khong gian', () {
    testWidgets(
      '1180x820 va 1440x900: luoi 2 cot song song, khong OverflowBox, du nut Nhan tin/Goi, can giua max 1160px',
      (t) async {
        for (final scenario in [
          (size: const Size(1180, 820), sidebarWidth: 220.0),
          (size: const Size(1440, 900), sidebarWidth: 240.0),
        ]) {
          setViewport(t, scenario.size);
          final state = createSampleState(t);

          await t.pumpWidget(
            FamilyHubApp(
              key: ValueKey('today-wide-${scenario.size}'),
              initialState: state,
            ),
          );
          await t.pumpAndSettle();

          expect(t.takeException(), isNull, reason: '${scenario.size}');

          final expectedBodyWidth = scenario.size.width - scenario.sidebarWidth;
          final expectedContentWidth = math.min(
            expectedBodyWidth - HubSpacing.md * 2,
            HubBreakpoints.maxWideContentWidth,
          );
          final wideBodyFinder = find.byKey(const Key('today-wide-body'));
          expect(wideBodyFinder, findsOneWidget, reason: '${scenario.size}');
          final wideBodyRect = t.getRect(wideBodyFinder);
          expect(
            wideBodyRect.width,
            expectedContentWidth,
            reason: '${scenario.size}',
          );
          expect(
            (wideBodyRect.left - scenario.sidebarWidth) -
                (scenario.size.width - wideBodyRect.right),
            closeTo(0.0, 0.01),
            reason: '${scenario.size}',
          );

          // Khong con HubSpaceFilterBar kieu mobile va khong dung OverflowBox/PageView.
          expect(find.byType(HubSpaceFilterBar), findsNothing);
          expect(
            find.descendant(
              of: find.byType(TodayScreen),
              matching: find.byType(OverflowBox),
            ),
            findsNothing,
          );
          expect(
            find.descendant(
              of: find.byType(TodayScreen),
              matching: find.byType(PageView),
            ),
            findsNothing,
          );

          // Kiem tra dong thoi nhan "Khong gian dang mo" o sidebar va "Loc hom nay:" o TodayScreen.
          expect(
            insideLeftSidebar(
              t,
              find.text('Không gian đang mở'),
              scenario.sidebarWidth,
            ),
            findsOneWidget,
            reason: '${scenario.size}',
          );
          expect(
            insideRightBody(
              t,
              find.text('Lọc hôm nay:'),
              scenario.sidebarWidth,
            ),
            findsOneWidget,
            reason: '${scenario.size}',
          );
          expect(
            insideRightBody(
              t,
              find.byTooltip('Tất cả hôm nay'),
              scenario.sidebarWidth,
            ),
            findsOneWidget,
            reason: '${scenario.size}',
          );
          expect(
            insideRightBody(
              t,
              find.text('Tất cả'),
              scenario.sidebarWidth,
            ),
            findsOneWidget,
            reason: '${scenario.size}',
          );

          // Nut "+ Them viec" o tieu de Viec hom nay tren man rong.
          expect(find.text('+ Thêm việc'), findsOneWidget);

          // Kiem tra cot trai va cot phai nam song song (cot phai ben phai cot trai).
          final heroRect = t.getRect(find.textContaining('Giờ Hoàng đạo'));
          final tasksHeaderRect =
              t.getRect(find.textContaining('Việc hôm nay ('));
          final medsTileRect = t.getRect(find.text('Uống thuốc'));
          final medsSectionRect =
              t.getRect(find.text('Nhắc uống thuốc hôm nay'));
          final scheduleRect = t.getRect(find.textContaining('Lịch hôm nay ('));

          expect(
            medsTileRect.left,
            greaterThan(heroRect.right),
            reason: 'Uống thuốc phai nam o cot phai (${scenario.size})',
          );
          expect(
            medsSectionRect.left,
            greaterThan(tasksHeaderRect.right),
            reason: 'Nhắc uống thuốc phai nam o cot phai (${scenario.size})',
          );
          expect(
            scheduleRect.left,
            greaterThan(heroRect.right),
            reason: 'Lịch hôm nay phai nam o cot phai (${scenario.size})',
          );

          // Cuon xuong kiem tra Nhip cau yeu thuong & Bep nha.
          final scrollable = find.descendant(
            of: find.byType(TodayScreen),
            matching: find.byType(Scrollable),
          );
          await t.scrollUntilVisible(
            find.text('Nhịp cầu yêu thương'),
            250,
            scrollable: scrollable,
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);

          final careHeaderRect = t.getRect(find.text('Nhịp cầu yêu thương'));
          expect(
            careHeaderRect.right,
            lessThan(medsTileRect.left),
            reason: 'Nhịp cầu yêu thương nam o cot trai (${scenario.size})',
          );

          // Luoi 2 the moi hang: 2 nut "Nhắn tin" dau tien nam canh nhau theo chieu ngang.
          final sendButtons = find.descendant(
            of: find.byType(TodayScreen),
            matching: find.text('Nhắn tin'),
          );
          expect(sendButtons, findsAtLeastNWidgets(2));
          final firstSendRect = t.getRect(sendButtons.at(0));
          final secondSendRect = t.getRect(sendButtons.at(1));
          expect(
            secondSendRect.left,
            greaterThan(firstSendRect.right),
            reason: '2 the Nhip cau yeu thuong phai xep 2 cot (${scenario.size})',
          );
          expect(
            (firstSendRect.top - secondSendRect.top).abs(),
            lessThan(8.0),
            reason: '${scenario.size}',
          );
          expect(find.text('Gọi'), findsAtLeastNWidgets(1));

          await t.scrollUntilVisible(
            find.text('Bếp nhà'),
            250,
            scrollable: scrollable,
          );
          await t.pumpAndSettle();
          final kitchenRect = t.getRect(find.text('Bếp nhà'));
          expect(
            kitchenRect.left,
            greaterThan(careHeaderRect.right),
            reason: 'Bếp nhà nam o cot phai (${scenario.size})',
          );
          expect(t.takeException(), isNull);
        }
      },
    );

    testWidgets(
      '1180x820: bo loc "Loc hom nay:" chi loc cuc bo, khong doi state.activeSpace; thanh ben doi activeSpace',
      (t) async {
        setViewport(t, const Size(1180, 820));
        final state = createSampleState(t);
        expect(state.activeSpace, AppSpace.family);

        await t.pumpWidget(FamilyHubApp(initialState: state));
        await t.pumpAndSettle();

        expect(find.byType(HubSpaceFilterBar), findsNothing);
        expect(find.text('Lọc hôm nay:'), findsOneWidget);

        final wideFilterWrap = find.ancestor(
          of: find.text('Lọc hôm nay:'),
          matching: find.byType(Wrap),
        );
        expect(wideFilterWrap, findsOneWidget);
        final allTodayChip = find.descendant(
          of: wideFilterWrap,
          matching: find.text('Tất cả'),
        );
        expect(allTodayChip, findsOneWidget);

        final personalTodayChip = find.descendant(
          of: wideFilterWrap,
          matching: find.text('Cá nhân'),
        );
        expect(personalTodayChip, findsOneWidget);

        // Bam "Ca nhan" o "Loc hom nay:" -> chi loc man Hom nay, KHONG doi activeSpace.
        await t.tap(personalTodayChip);
        await t.pumpAndSettle();
        expect(state.activeSpace, AppSpace.family);
        expect(state.spaceHubNavLabel, 'Gia đình');
        // Khi loc Ca nhan, the Gio (thuoc Dong ho) khong hien, chi con the Uong thuoc.
        expect(find.textContaining('Giỗ '), findsNothing);

        // Bam lai "Ca nhan" lan nua -> tat loc ve "Tat ca" (null).
        await t.tap(personalTodayChip);
        await t.pumpAndSettle();
        expect(state.activeSpace, AppSpace.family);
        expect(find.textContaining('Giỗ '), findsOneWidget);

        // Chon "Ca nhan" roi bam chip "Tat ca" -> cung reset ve tat ca.
        await t.tap(personalTodayChip);
        await t.pumpAndSettle();
        expect(find.textContaining('Giỗ '), findsNothing);
        await t.tap(allTodayChip);
        await t.pumpAndSettle();
        expect(state.activeSpace, AppSpace.family);
        expect(find.textContaining('Giỗ '), findsOneWidget);

        // Bam "Ca nhan" o "Khong gian dang mo" ben thanh trai -> doi state.activeSpace.
        final personalSidebarBtn = insideLeftSidebar(
          t,
          find.text('Cá nhân'),
          220.0,
        ).first;
        await t.tap(personalSidebarBtn);
        await t.pumpAndSettle();
        expect(state.activeSpace, AppSpace.personal);
        expect(state.spaceHubNavLabel, 'Cá nhân');
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      '1440x900: bam the Uong thuoc va Xem tat ca Nhip cau yeu thuong mo Dialog (khong AlertDialog)',
      (t) async {
        setViewport(t, const Size(1440, 900));
        final state = createSampleState(t);

        await t.pumpWidget(FamilyHubApp(initialState: state));
        await t.pumpAndSettle();

        // Mo hop thoai Uong thuoc.
        await t.tap(find.text('Uống thuốc'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(HubSheetHandle), findsNothing);
        expect(find.text('Lịch uống thuốc hôm nay'), findsOneWidget);
        expect(find.byTooltip('Đóng'), findsOneWidget);

        await t.tap(find.byTooltip('Đóng'));
        await t.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);

        // Cuon den Nhip cau yeu thuong va mo hop thoai Xem tat ca.
        final scrollable = find.descendant(
          of: find.byType(TodayScreen),
          matching: find.byType(Scrollable),
        );
        await t.scrollUntilVisible(
          find.textContaining('Xem tất cả ('),
          250,
          scrollable: scrollable,
        );
        await t.pumpAndSettle();

        await t.tap(find.textContaining('Xem tất cả ('));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(DraggableScrollableSheet), findsNothing);
        expect(find.byType(HubSheetHandle), findsNothing);
        expect(find.byTooltip('Đóng'), findsOneWidget);

        await t.tap(find.byTooltip('Đóng'));
        await t.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);

        // Bam nut "+ Them viec" mo form Them viec.
        await t.scrollUntilVisible(
          find.text('+ Thêm việc'),
          -250,
          scrollable: scrollable,
        );
        await t.pumpAndSettle();
        await t.tap(find.text('+ Thêm việc'));
        await t.pumpAndSettle();
        expect(find.text('Thêm việc'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      '390x844 va 800x600: bam the Uong thuoc va Xem tat ca mo BottomSheet co HubSheetHandle',
      (t) async {
        for (final size in [const Size(390, 844), const Size(800, 600)]) {
          setViewport(t, size);
          final state = createSampleState(t);

          await t.pumpWidget(
            FamilyHubApp(
              key: ValueKey('sheet-$size'),
              initialState: state,
            ),
          );
          await t.pumpAndSettle();

          final scrollable = find.descendant(
            of: find.byType(TodayScreen),
            matching: find.byType(Scrollable),
          );
          await t.scrollUntilVisible(
            find.text('Uống thuốc'),
            250,
            scrollable: scrollable,
          );
          await t.pumpAndSettle();
          await t.tap(find.text('Uống thuốc'));
          await t.pumpAndSettle();

          expect(t.takeException(), isNull, reason: '$size');
          expect(find.byType(BottomSheet), findsOneWidget, reason: '$size');
          expect(find.byType(Dialog), findsNothing, reason: '$size');
          expect(find.byType(HubSheetHandle), findsOneWidget, reason: '$size');

          Navigator.of(t.element(find.text('Lịch uống thuốc hôm nay'))).pop();
          await t.pumpAndSettle();

          if (size == const Size(390, 844)) {
            await t.scrollUntilVisible(
              find.textContaining('Xem tất cả ('),
              300,
              scrollable: scrollable,
            );
            await t.pumpAndSettle();
            await t.tap(find.textContaining('Xem tất cả ('));
            await t.pumpAndSettle();

            expect(t.takeException(), isNull);
            expect(find.byType(BottomSheet), findsOneWidget);
            expect(find.byType(DraggableScrollableSheet), findsOneWidget);
            expect(find.byType(HubSheetHandle), findsOneWidget);
          }
        }
      },
    );

    testWidgets(
      '390x844 va 820x1180: giu 1 cot doc, giu HubSpaceFilterBar, can giua 692px tai 820x1180',
      (t) async {
        for (final scenario in [
          (size: const Size(390, 844), railWidth: 0.0, expectedWidth: 358.0),
          (size: const Size(820, 1180), railWidth: 96.0, expectedWidth: 692.0),
        ]) {
          setViewport(t, scenario.size);
          final state = createSampleState(t);

          await t.pumpWidget(
            FamilyHubApp(
              key: ValueKey('single-col-${scenario.size}'),
              initialState: state,
            ),
          );
          await t.pumpAndSettle();

          expect(t.takeException(), isNull, reason: '${scenario.size}');
          expect(find.byType(HubSpaceFilterBar), findsOneWidget);
          expect(find.text('Lọc hôm nay:'), findsNothing);
          expect(find.text('Không gian đang mở'), findsNothing);

          final filterRect = t.getRect(find.byType(HubSpaceFilterBar));
          expect(
            filterRect.width,
            scenario.expectedWidth,
            reason: '${scenario.size}',
          );
          expect(
            filterRect.left - scenario.railWidth,
            HubSpacing.md,
            reason: '${scenario.size}',
          );
          expect(
            scenario.size.width - filterRect.right,
            HubSpacing.md,
            reason: '${scenario.size}',
          );

          final heroRect = t.getRect(find.textContaining('Giờ Hoàng đạo'));
          expect(
            heroRect.right,
            lessThanOrEqualTo(scenario.size.width - HubSpacing.md),
            reason: '${scenario.size}',
          );

          final scrollable = find.descendant(
            of: find.byType(TodayScreen),
            matching: find.byType(Scrollable),
          );
          await t.scrollUntilVisible(
            find.text('Uống thuốc'),
            250,
            scrollable: scrollable,
          );
          await t.pumpAndSettle();
          final medsTileRect = t.getRect(find.text('Uống thuốc'));
          expect(
            medsTileRect.left,
            lessThan(heroRect.right),
            reason: 'Uống thuốc phai nam trong cung 1 cot (${scenario.size})',
          );

          await t.scrollUntilVisible(
            find.textContaining('Việc hôm nay ('),
            250,
            scrollable: scrollable,
          );
          await t.pumpAndSettle();
          final tasksHeaderRect =
              t.getRect(find.textContaining('Việc hôm nay ('));
          expect(
            tasksHeaderRect.left,
            lessThan(heroRect.right),
            reason: 'Việc hôm nay phai nam trong cung 1 cot (${scenario.size})',
          );
        }
      },
    );

    testWidgets(
      'con tro chuot click tren 3 pill cua TodayScreen va nhan Khong gian dang mo khong overflow o 1180x520',
      (t) async {
        setViewport(t, const Size(1180, 520));
        final state = createSampleState(t);

        await t.pumpWidget(FamilyHubApp(initialState: state));
        await t.pumpAndSettle();

        expect(t.takeException(), isNull);
        expect(find.text('Không gian đang mở'), findsOneWidget);

        // Kiem tra 3 MouseRegion co SystemMouseCursors.click quanh nut thoi tiet, pending count va pill thuoc.
        if (state.currentUserWeather != null ||
            state.currentWeatherPlace.isNotEmpty) {
          final weatherLabel = state.currentUserWeather != null
              ? '${state.currentUserWeather!.tempC.round()}°C'
              : state.currentWeatherPlace;
          final weatherPill = find.textContaining(weatherLabel).first;
          final weatherMouseRegion = find
              .ancestor(
                of: weatherPill,
                matching: find.byType(MouseRegion),
              )
              .first;
          expect(
            t.widget<MouseRegion>(weatherMouseRegion).cursor,
            SystemMouseCursors.click,
          );
        }

        final pendingPill = find.textContaining('việc hôm nay').first;
        final pendingMouseRegion = find
            .ancestor(
              of: pendingPill,
              matching: find.byType(MouseRegion),
            )
            .first;
        expect(
          t.widget<MouseRegion>(pendingMouseRegion).cursor,
          SystemMouseCursors.click,
        );

        final dosePill = find.text('Đã uống').first;
        final doseMouseRegion = find
            .ancestor(
              of: dosePill,
              matching: find.byType(MouseRegion),
            )
            .first;
        expect(
          t.widget<MouseRegion>(doseMouseRegion).cursor,
          SystemMouseCursors.click,
        );
      },
    );

    testWidgets(
      '900x800: thanh ben trai hien Khong gian dang mo, than 1 cot va hien bo loc Loc hom nay (khong HubSpaceFilterBar)',
      (t) async {
        setViewport(t, const Size(900, 800));
        final state = createSampleState(t);

        await t.pumpWidget(FamilyHubApp(initialState: state));
        await t.pumpAndSettle();

        expect(t.takeException(), isNull);
        const sidebarWidth = HubBreakpoints.expandedSidebarWidth;
        expect(
          HubLayoutScope.maybeWidthOf(t.element(find.byType(TodayScreen))),
          900.0 - sidebarWidth,
        );

        expect(
          insideLeftSidebar(
            t,
            find.text('Không gian đang mở'),
            sidebarWidth,
          ),
          findsOneWidget,
        );
        expect(find.byType(HubSpaceFilterBar), findsNothing);
        expect(
          insideRightBody(
            t,
            find.text('Lọc hôm nay:'),
            sidebarWidth,
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('today-wide-body')), findsNothing);

        final heroRect = t.getRect(find.textContaining('Giờ Hoàng đạo'));
        expect(heroRect.left, greaterThanOrEqualTo(sidebarWidth));
        expect(heroRect.right, lessThanOrEqualTo(900.0));

        final scrollable = find.descendant(
          of: find.byType(TodayScreen),
          matching: find.byType(Scrollable),
        );
        await t.scrollUntilVisible(
          find.text('Uống thuốc'),
          250,
          scrollable: scrollable,
        );
        await t.pumpAndSettle();
        final medsTileRect = t.getRect(find.text('Uống thuốc'));
        expect(medsTileRect.left, lessThan(heroRect.right));

        await t.scrollUntilVisible(
          find.textContaining('Việc hôm nay ('),
          250,
          scrollable: scrollable,
        );
        await t.pumpAndSettle();
        final tasksHeaderRect =
            t.getRect(find.textContaining('Việc hôm nay ('));
        expect(tasksHeaderRect.left, lessThan(heroRect.right));
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      '1440x900: nut + Them viec chi hien khi khop activeSpace va du quyen them viec cua activeSpace',
      (t) async {
        setViewport(t, const Size(1440, 900));
        final state = createSampleState(t);
        expect(state.activeSpace, AppSpace.family);
        expect(state.canAddTaskIn(AppSpace.family), isTrue);

        await t.pumpWidget(
          FamilyHubApp(
            key: const ValueKey('today-add-family'),
            initialState: state,
          ),
        );
        await t.pumpAndSettle();

        final wideFilterWrap = find.ancestor(
          of: find.text('Lọc hôm nay:'),
          matching: find.byType(Wrap),
        );
        expect(wideFilterWrap, findsOneWidget);

        // Dang o Gia dinh, loc "Tat ca" -> hien "+ Them viec".
        expect(find.text('+ Thêm việc'), findsOneWidget);

        // Loc "Ca nhan" -> an "+ Them viec" de tranh tao nham sang Gia dinh.
        await t.tap(
          find.descendant(of: wideFilterWrap, matching: find.text('Cá nhân')),
        );
        await t.pumpAndSettle();
        expect(find.textContaining('Việc hôm nay ('), findsOneWidget);
        expect(find.text('+ Thêm việc'), findsNothing);

        // Loc "Gia dinh" -> hien lai "+ Them viec".
        await t.tap(
          find.descendant(of: wideFilterWrap, matching: find.text('Gia đình')),
        );
        await t.pumpAndSettle();
        expect(find.textContaining('Việc hôm nay ('), findsOneWidget);
        expect(find.text('+ Thêm việc'), findsOneWidget);

        // Loc lai "Tat ca" -> van hien "+ Them viec".
        await t.tap(
          find.descendant(of: wideFilterWrap, matching: find.text('Tất cả')),
        );
        await t.pumpAndSettle();
        expect(find.text('+ Thêm việc'), findsOneWidget);

        // Chuyen sang Dong ho voi vai tro khong co quyen them viec dong ho:
        // du co quyen o Gia dinh va loc sang "Gia dinh", van khong hien "+ Them viec".
        final clanState = createSampleState(t);
        clanState.setSpace(AppSpace.clan);
        clanState.setActingMember('fm3');
        expect(clanState.activeSpace, AppSpace.clan);
        expect(clanState.canAddTaskIn(AppSpace.clan), isFalse);
        expect(clanState.canAddTaskIn(AppSpace.family), isTrue);

        await t.pumpWidget(
          FamilyHubApp(
            key: const ValueKey('today-add-clan-no-perm'),
            initialState: clanState,
          ),
        );
        await t.pumpAndSettle();

        final clanFilterWrap = find.ancestor(
          of: find.text('Lọc hôm nay:'),
          matching: find.byType(Wrap),
        );
        expect(find.text('+ Thêm việc'), findsNothing);

        await t.tap(
          find.descendant(of: clanFilterWrap, matching: find.text('Gia đình')),
        );
        await t.pumpAndSettle();
        expect(find.textContaining('Việc hôm nay ('), findsOneWidget);
        expect(find.text('+ Thêm việc'), findsNothing);
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      '1180x820: chip dang chon trong HubWideSpaceFilterBar khong co vien (Colors.transparent)',
      (t) async {
        setViewport(t, const Size(1180, 820));
        final state = createSampleState(t);

        await t.pumpWidget(FamilyHubApp(initialState: state));
        await t.pumpAndSettle();

        final wideFilterWrap = find.ancestor(
          of: find.text('Lọc hôm nay:'),
          matching: find.byType(Wrap),
        );
        final allChipText =
            find.descendant(of: wideFilterWrap, matching: find.text('Tất cả'));
        final personalChipText =
            find.descendant(of: wideFilterWrap, matching: find.text('Cá nhân'));

        BoxDecoration chipDecorationOf(Finder labelFinder) {
          final container = t.widget<AnimatedContainer>(
            find
                .ancestor(
                  of: labelFinder,
                  matching: find.byType(AnimatedContainer),
                )
                .first,
          );
          return container.decoration! as BoxDecoration;
        }

        // Ban dau "Tat ca" dang chon -> vien trong suot; "Ca nhan" chua chon -> co vien border.
        expect(
          chipDecorationOf(allChipText).border,
          Border.all(color: Colors.transparent),
        );
        expect(
          chipDecorationOf(personalChipText).border,
          Border.all(color: AppTheme.border(t.element(personalChipText))),
        );

        // Bam chon "Ca nhan" -> "Ca nhan" co vien trong suot, "Tat ca" co vien border.
        await t.tap(personalChipText);
        await t.pumpAndSettle();

        expect(
          chipDecorationOf(personalChipText).border,
          Border.all(color: Colors.transparent),
        );
        expect(
          chipDecorationOf(allChipText).border,
          Border.all(color: AppTheme.border(t.element(allChipText))),
        );
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      '390x844 va 1440x900: nut Da uong cua _MedicineRow dung mau primaryEmerald chu trang, bam xong doi sang Xong nen tintEmerald',
      (t) async {
        for (final size in [const Size(390, 844), const Size(1440, 900)]) {
          setViewport(t, size);
          final state = createSampleState(t);

          await t.pumpWidget(
            FamilyHubApp(
              key: ValueKey('med-btn-$size'),
              initialState: state,
            ),
          );
          await t.pumpAndSettle();

          final scrollable = find.descendant(
            of: find.byType(TodayScreen),
            matching: find.byType(Scrollable),
          );
          await t.scrollUntilVisible(
            find.text('Nhắc uống thuốc hôm nay'),
            250,
            scrollable: scrollable,
          );
          await t.pumpAndSettle();

          final medCard = find
              .ancestor(
                of: find.text('Đã uống').first,
                matching: find.byType(SoftSurfaceCard),
              )
              .first;
          final medBtn = find
              .descendant(
                of: medCard,
                matching: find.byType(AnimatedContainer),
              )
              .first;
          await t.ensureVisible(medBtn);
          await t.pumpAndSettle();

          final beforeLabel = find.descendant(
            of: medBtn,
            matching: find.byType(Text),
          );
          expect(t.widget<Text>(beforeLabel).data, 'Đã uống', reason: '$size');
          expect(
            t.widget<Text>(beforeLabel).style?.color,
            Colors.white,
            reason: '$size',
          );
          expect(
            (t.widget<AnimatedContainer>(medBtn).decoration! as BoxDecoration)
                .color,
            AppTheme.primaryEmerald,
            reason: '$size',
          );

          await t.tap(medBtn);
          await t.pumpAndSettle();

          final afterLabel = find.descendant(
            of: medBtn,
            matching: find.byType(Text),
          );
          expect(t.widget<Text>(afterLabel).data, 'Xong', reason: '$size');
          expect(
            (t.widget<AnimatedContainer>(medBtn).decoration! as BoxDecoration)
                .color,
            AppTheme.tintEmerald(t.element(medBtn)),
            reason: '$size',
          );
          expect(t.takeException(), isNull, reason: '$size');
        }
      },
    );
  });
}
