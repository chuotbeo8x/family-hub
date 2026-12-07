import 'dart:io';

import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/platform/platform_capabilities.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/notebook/presentation/heritage_module_view.dart';
import 'package:family_hub/features/notebook/presentation/notebook_hub_screen.dart';
import 'package:family_hub/features/notebook/presentation/tasks_plans_views.dart';
import 'package:family_hub/features/vault/presentation/vault_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader(AppTheme.fontFamily);
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final p = File('assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf').existsSync()
        ? 'assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf'
        : 'mobile/assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf';
    if (File(p).existsSync()) loader.addFont(Future.value(ByteData.sublistView(await File(p).readAsBytes())));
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

  FamilyHubState createState(WidgetTester t) {
    hubNowOverride = () => DateTime(2026, 12, 7, 7, 30);
    addTearDown(() => hubNowOverride = null);
    final state = FamilyHubState.sample(storage: MemoryKeyValueStore(), alarmService: MockLocalAlarmService())
      ..setSpace(AppSpace.family);
    addTearDown(state.dispose);
    return state;
  }

  Future<void> pumpHost(WidgetTester t, FamilyHubState state, Widget child) async {
    await t.pumpWidget(
      FamilyHubScope(state: state, child: MaterialApp(theme: AppTheme.lightTheme, home: Scaffold(body: child))),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets('NotebookHubScreen: 1440x900 2 khung song song; 390x844 1 cot day trang', (t) async {
    final state = createState(t);
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, const NotebookHubScreen());

    expect(find.byType(HubListDetail), findsOneWidget);
    final divX = t.getRect(find.byType(VerticalDivider)).left;
    expect(t.getRect(find.text('Sổ tay gia đình')).right, lessThan(divX));
    expect(t.getRect(find.text('Công việc & kế hoạch')).right, lessThan(divX));

    await t.tap(find.text('Công việc & kế hoạch'));
    await t.pumpAndSettle();
    expect(find.byType(TasksModuleView), findsOneWidget);
    expect(t.getRect(find.byType(TasksModuleView)).left, greaterThan(divX));
    expect(find.byType(FloatingActionButton), findsNothing);

    await t.tap(find.text('Kế hoạch').last);
    await t.pumpAndSettle();
    expect(find.byType(PlansModuleView), findsOneWidget);

    await t.tap(find.text('Tài chính'));
    await t.pumpAndSettle();
    await t.tap(find.text('Vay & trả góp'));
    await t.pumpAndSettle();
    expect(find.text('Thêm khoản vay'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);

    setViewport(t, const Size(390, 844));
    await pumpHost(t, state, const NotebookHubScreen());
    expect(find.byType(VerticalDivider), findsNothing);
    await t.tap(find.text('Công việc & kế hoạch'));
    await t.pumpAndSettle();
    expect(find.byType(TasksModuleView), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  testWidgets('NotebookHubScreen 1440x900: Web Vault va pendingModule doi khong gian', (t) async {
    PlatformCapabilities.debugOverrideIsWeb = true;
    addTearDown(() => PlatformCapabilities.debugOverrideIsWeb = null);
    final state = createState(t);
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, const NotebookHubScreen());

    await t.tap(find.text(PlatformCapabilities.vaultWebOnlyMessage));
    await t.pumpAndSettle();
    expect(find.byType(VaultScreen), findsOneWidget);
    expect(find.byType(VerticalDivider), findsOneWidget);

    state.openNotebookModule('heritage', space: AppSpace.clan);
    await t.pumpAndSettle();
    expect(find.text('Sổ tay dòng họ'), findsOneWidget);
    expect(find.byType(HeritageModuleView), findsOneWidget);
  });

  testWidgets('TasksModuleView: 1440x900 2 khung bo FAB; 390x844 giu FAB', (t) async {
    final state = createState(t);
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, TasksModuleView(state: state));

    expect(find.byType(HubListDetail), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    final divX = t.getRect(find.byType(VerticalDivider)).left;
    expect(t.getRect(find.text('Thêm việc')).right, lessThan(divX));
    expect(find.text('Đánh dấu xong'), findsOneWidget);
    expect(find.text('Sửa'), findsOneWidget);
    expect(find.text('Xoá'), findsOneWidget);

    await t.tap(find.text('Tổng vệ sinh phòng khách & giặt rèm cửa cuối tuần'));
    await t.pumpAndSettle();
    expect(t.getRect(find.text('Tổng vệ sinh phòng khách & giặt rèm cửa cuối tuần').last).left, greaterThan(divX));

    setViewport(t, const Size(390, 844));
    await pumpHost(t, state, TasksModuleView(state: state));
    expect(find.byType(VerticalDivider), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  testWidgets('PlansModuleView: 1440x900 2 khung bo FAB; 390x844 giu FAB', (t) async {
    final state = createState(t);
    state.addPlan(const FamilyPlan(
      id: 'plan_extra',
      title: 'Sửa lại ban công tầng hai',
      startDate: '10/01/2027',
      endDate: '20/01/2027',
      leader: 'Nguyễn Hùng',
      steps: [PlanStep(id: 'ps_ex1', title: 'Đo kích thước lan can')],
    ));

    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, PlansModuleView(state: state));
    expect(find.byType(HubListDetail), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    final divX = t.getRect(find.byType(VerticalDivider)).left;
    expect(t.getRect(find.text('Tạo kế hoạch')).right, lessThan(divX));
    expect(find.byType(PlanDetailBody), findsOneWidget);
    expect(find.text('Thêm bước'), findsOneWidget);
    expect(t.getRect(find.text('Đo kích thước lan can')).left, greaterThan(divX));

    await t.tap(find.text('Kế hoạch du lịch Đà Nẵng – Hội An dịp hè cho cả nhà'));
    await t.pumpAndSettle();
    expect(t.getRect(find.text('Đặt vé máy bay khứ hồi cho cả gia đình')).left, greaterThan(divX));

    setViewport(t, const Size(390, 844));
    await pumpHost(t, state, PlansModuleView(state: state));
    expect(find.byType(VerticalDivider), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  testWidgets('HeritageModuleView: 1440x900 2 khung bo FAB; 390x844 giu FAB', (t) async {
    final state = createState(t);
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, HeritageModuleView(state: state));
    expect(find.byType(HubListDetail), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    final divX = t.getRect(find.byType(VerticalDivider)).left;
    expect(t.getRect(find.text('Viết bài mới')).right, lessThan(divX));
    expect(find.byType(HeritageArticleReaderBody), findsOneWidget);

    await t.tap(find.text('Kinh nghiệm chuẩn bị 5 mâm cỗ giỗ tại nhà gọn nhẹ & đủ vị'));
    await t.pumpAndSettle();
    expect(t.getRect(find.textContaining('Thực đơn chuẩn 5 mâm')).left, greaterThan(divX));

    setViewport(t, const Size(390, 844));
    await pumpHost(t, state, HeritageModuleView(state: state));
    expect(find.byType(VerticalDivider), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });
}
