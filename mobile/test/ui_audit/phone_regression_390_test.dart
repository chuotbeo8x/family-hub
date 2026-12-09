import 'dart:io';

import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/calendar/presentation/calendar_screen.dart';
import 'package:family_hub/features/finances/presentation/finances_screen.dart';
import 'package:family_hub/features/hub/presentation/space_hub_screen.dart';
import 'package:family_hub/features/inbox/presentation/inbox_hub_screen.dart';
import 'package:family_hub/features/notebook/presentation/notebook_hub_screen.dart';
import 'package:family_hub/features/notebook/presentation/tasks_plans_views.dart';
import 'package:family_hub/features/senior/presentation/senior_dashboard_screen.dart';
import 'package:family_hub/features/today/presentation/today_screen.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/tap_back.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader(AppTheme.fontFamily);
  for (final weight in const ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final local = 'assets/fonts/google_sans_flex/GoogleSansFlex-$weight.ttf';
    final path = File(local).existsSync() ? local : 'mobile/$local';
    if (File(path).existsSync()) {
      final bytes = await File(path).readAsBytes();
      loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    }
  }
  await loader.load();
}

void main() {
  setUpAll(_loadFonts);

  void setViewport(WidgetTester t, Size size) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
  }

  FamilyHubState createState(WidgetTester t, {int tabIndex = 0, bool seniorMode = false}) {
    hubNowOverride = () => DateTime(2026, 12, 7, 7, 30);
    addTearDown(() => hubNowOverride = null);
    final state = FamilyHubState.sample(
      storage: MemoryKeyValueStore(),
      alarmService: MockLocalAlarmService(),
    )
      ..setSpace(AppSpace.family)
      ..setTabIndex(tabIndex);
    if (seniorMode) state.toggleSeniorMode(true);
    addTearDown(state.dispose);
    return state;
  }

  Future<void> pumpScoped(WidgetTester t, FamilyHubState state, Widget home) async {
    await t.pumpWidget(
      FamilyHubScope(state: state, child: MaterialApp(theme: AppTheme.lightTheme, home: home)),
    );
    await t.pumpAndSettle();
  }

  List<Element> bottomDockMatches(String label) {
    return find.byWidgetPredicate((w) => w is Text && w.data == label).evaluate().where((el) {
      final box = el.renderObject;
      return box is RenderBox && box.hasSize && box.localToGlobal(Offset.zero).dy > 740.0;
    }).toList();
  }

  Future<void> tapBottomTab(WidgetTester t, String label) async {
    final hits = bottomDockMatches(label);
    expect(hits, hasLength(1), reason: 'Tab day $label');
    await t.tap(find.byElementPredicate((e) => e == hits.first));
    await t.pumpAndSettle();
  }

  testWidgets('390x844 dieu huong day 4 tab hoat dong sach, khong rail', (t) async {
    setViewport(t, const Size(390, 844));
    final state = createState(t);

    await t.pumpWidget(FamilyHubApp(initialState: state));
    await t.pumpAndSettle();

    expect(t.takeException(), isNull);
    expect(find.byType(NavigationRail), findsNothing);
    final shellScaffold = t.widget<Scaffold>(
      find.descendant(of: find.byType(HubAdaptiveScaffold), matching: find.byType(Scaffold)).first,
    );
    expect(shellScaffold.bottomNavigationBar, isNotNull);
    expect(t.getRect(find.byType(TodayScreen)).left, 0.0);
    expect(HubLayoutScope.maybeWidthOf(t.element(find.byType(TodayScreen))), 390.0);

    final centers = <Offset>[];
    for (final label in const ['Hôm nay', 'Lịch', 'Sổ tay', 'Gia đình']) {
      final hits = bottomDockMatches(label);
      expect(hits, hasLength(1), reason: 'Tab day $label');
      final box = hits.first.renderObject! as RenderBox;
      centers.add(box.localToGlobal(box.size.center(Offset.zero)));
    }
    for (var i = 1; i < centers.length; i++) {
      expect(centers[i].dx, greaterThan(centers[i - 1].dx));
      expect(centers[i].dy, closeTo(centers[0].dy, 2.0));
    }

    await tapBottomTab(t, 'Lịch');
    expect(state.currentTabIndex, 1);
    expect(find.byType(CalendarScreen).hitTestable(), findsOneWidget);

    await tapBottomTab(t, 'Sổ tay');
    expect(state.currentTabIndex, 2);
    expect(find.byType(NotebookHubScreen).hitTestable(), findsOneWidget);

    await tapBottomTab(t, 'Gia đình');
    expect(state.currentTabIndex, 3);
    expect(find.byType(SpaceHubScreen).hitTestable(), findsOneWidget);

    await tapBottomTab(t, 'Hôm nay');
    expect(state.currentTabIndex, 0);
    expect(find.byType(TodayScreen).hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('390x844 So tay day trang moi, khong chia 2 khung, quay lai sach', (t) async {
    setViewport(t, const Size(390, 844));
    final state = createState(t, tabIndex: 2);

    await t.pumpWidget(FamilyHubApp(initialState: state));
    await t.pumpAndSettle();

    expect(find.byType(NotebookHubScreen).hitTestable(), findsOneWidget);
    expect(find.descendant(of: find.byType(NotebookHubScreen), matching: find.byType(VerticalDivider)), findsNothing);

    await t.ensureVisible(find.text('Công việc & kế hoạch'));
    await t.tap(find.text('Công việc & kế hoạch'));
    await t.pumpAndSettle();

    expect(find.byType(TasksModuleView), findsOneWidget);
    expect(Navigator.canPop(t.element(find.byType(TasksModuleView))), isTrue);
    expect(find.byType(BackButton), findsOneWidget);
    expect(find.byType(VerticalDivider), findsNothing);

    await t.tap(find.text('Kế hoạch'));
    await t.pumpAndSettle();
    expect(find.byType(PlansModuleView), findsOneWidget);

    await t.tapBack();
    await t.pumpAndSettle();
    expect(find.byType(TasksModuleView), findsNothing);
    expect(find.byType(PlansModuleView), findsNothing);
    expect(find.byType(NotebookHubScreen).hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('390x844 form day toan man va bottom sheet co tay nam keo', (t) async {
    setViewport(t, const Size(390, 844));
    final state = createState(t);

    await pumpScoped(
      t,
      state,
      Scaffold(appBar: AppBar(title: const Text('Thu chi')), body: const FinancesScreen()),
    );
    await t.tap(find.byTooltip('Thu / chi chi tiết'));
    await t.pumpAndSettle();

    expect(find.text('Thêm thu / chi'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(Navigator.canPop(t.element(find.text('Thêm thu / chi'))), isTrue);
    final saveBtn = find.ancestor(of: find.text('Lưu'), matching: find.byType(FilledButton));
    expect(saveBtn, findsOneWidget);
    expect(t.getSize(saveBtn).width, greaterThanOrEqualTo(350));
    expect(t.getRect(saveBtn).bottom, greaterThan(760));
    expect(t.takeException(), isNull);

    expect(find.byType(CloseButton), findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    expect(find.text('Thêm thu / chi'), findsNothing);

    await pumpScoped(t, state, const InboxHubScreen(initialTab: 0));
    final moreBtn = find.byIcon(Icons.more_vert_rounded).first;
    await t.ensureVisible(moreBtn);
    await t.tap(moreBtn);
    await t.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(HubSheetHandle), findsOneWidget);
    expect(find.text('Nhắc lại sau 30 phút'), findsOneWidget);
    expect(t.takeException(), isNull);

    Navigator.of(t.element(find.byType(BottomSheet))).pop();
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Che do nguoi cao tuoi textScale 1.6 o 390x844 & 1440x900: 1 cot <= 720, nut 1 dong', (t) async {
    for (final vp in const [Size(390, 844), Size(1440, 900)]) {
      setViewport(t, vp);
      final state = createState(t, seniorMode: true);
      state.updateAppSettings(state.appSettings.copyWith(textScale: 1.6));

      await t.pumpWidget(FamilyHubApp(key: ValueKey('senior_$vp'), initialState: state));
      await t.pumpAndSettle();

      expect(t.takeException(), isNull, reason: '$vp');
      expect(find.byType(SeniorDashboardScreen), findsOneWidget, reason: '$vp');
      expect(find.byType(VerticalDivider), findsNothing, reason: '$vp');
      expect(find.byType(NavigationRail), findsNothing, reason: '$vp');

      final todayCard = find.ancestor(of: find.text('HÔM NAY'), matching: find.byType(SoftSurfaceCard));
      expect(t.getSize(todayCard).width, lessThanOrEqualTo(720), reason: '$vp');
      for (final el in find.byType(SoftSurfaceCard).evaluate()) {
        expect(el.size!.width, lessThanOrEqualTo(720), reason: '$vp');
      }

      for (final reply in const [
        'Đã đọc, cảm ơn con nhiều',
        'Đã uống thuốc đầy đủ rồi',
        'Ông/Bà khoẻ, con yên tâm nhé',
        'Lúc nào rảnh gọi cho Ông/Bà nhé',
      ]) {
        final tf = find.text(reply);
        expect(tf, findsOneWidget, reason: '$reply at $vp');
        expect(t.widget<Text>(tf).maxLines, 1, reason: '$reply at $vp');
        expect(t.widget<Text>(tf).softWrap, isFalse, reason: '$reply at $vp');
        final boxes = t.renderObject<RenderParagraph>(tf).getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: reply.length),
        );
        expect(boxes, isNotEmpty, reason: '$reply at $vp');
        expect(boxes.map((b) => b.top.round()).toSet().length, 1, reason: '$reply at $vp');
      }
    }
  });
}
