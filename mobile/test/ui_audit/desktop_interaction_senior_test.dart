import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/hub/presentation/clan_pdf_export_page.dart';
import 'package:family_hub/features/inbox/presentation/conversation_screens.dart';
import 'package:family_hub/features/senior/presentation/emergency_card.dart';
import 'package:family_hub/features/senior/presentation/senior_dashboard_screen.dart';
import 'package:family_hub/features/senior/presentation/sos_screen.dart';
import 'package:family_hub/features/today/presentation/today_screen.dart';
import 'package:family_hub/features/tools/presentation/tools_screens.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void setViewport(WidgetTester t, Size size) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
  }

  FamilyHubState createState(WidgetTester t, {bool seniorMode = false}) {
    hubNowOverride = () => DateTime(2026, 12, 7, 7, 30);
    addTearDown(() => hubNowOverride = null);
    final state = FamilyHubState.sample(
      storage: MemoryKeyValueStore(),
      alarmService: MockLocalAlarmService(),
    );
    if (seniorMode) state.toggleSeniorMode(true);
    addTearDown(state.dispose);
    return state;
  }

  testWidgets('MessageComposer 1440x900: Enter gui, Shift+Enter xuong dong, IME composing an toan', (t) async {
    setViewport(t, const Size(1440, 900));
    final sent = <(String, bool)>[];
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: MessageComposer(
          hint: 'Nhắn cả nhà',
          accent: AppTheme.primaryEmerald,
          onSend: (text, pin) {
            sent.add((text, pin));
            return FamilyMessage(
              id: 'm_${sent.length}',
              channel: MessageChannelType.familyChat,
              senderPersonId: 'm5',
              senderName: 'Bạn',
              content: text,
              createdAtIso: '2026-12-07T07:30:00',
              timeLabel: '07:30',
            );
          },
        ),
      ),
    ));
    await t.pumpAndSettle();

    final field = find.byType(TextField);
    await t.enterText(field, 'Chào cả nhà');
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(sent, [('Chào cả nhà', false)]);
    expect(t.widget<TextField>(field).controller!.text, isEmpty);

    await t.enterText(field, 'Dòng 1');
    await t.pump();
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    final handled = await t.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await t.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.pump();
    expect(handled, isFalse);
    final ctrl = t.widget<TextField>(field).controller!;
    t.testTextInput.updateEditingValue(const TextEditingValue(
      text: 'Dòng 1\nDòng 2',
      selection: TextSelection.collapsed(offset: 13),
    ));
    await t.pump();
    expect(ctrl.text, contains('\n'));
    expect(sent.length, 1);

    t.testTextInput.updateEditingValue(const TextEditingValue(
      text: 'an',
      selection: TextSelection.collapsed(offset: 2),
      composing: TextRange(start: 0, end: 2),
    ));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(sent.length, 1);

    await t.enterText(field, 'Tin 2');
    await t.pump();
    await t.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(sent.length, 2);
    expect(ctrl.text, isEmpty);
    final repeatHandled = await t.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await t.pump();
    await t.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(repeatHandled, isTrue);
    expect(sent.length, 2);
    expect(ctrl.text, isEmpty);
  });

  testWidgets('SeniorDashboardScreen 1440x900 & 390x844 textScale 1.6: 1 cot <= 720px, AppBar gon, nut 1 dong', (t) async {
    for (final vp in const [Size(1440, 900), Size(390, 844)]) {
      setViewport(t, vp);
      final state = createState(t, seniorMode: true);
      state.updateAppSettings(state.appSettings.copyWith(textScale: 1.6));

      await t.pumpWidget(FamilyHubApp(key: ValueKey('senior_$vp'), initialState: state));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: '$vp');
      expect(find.byType(SeniorDashboardScreen), findsOneWidget);
      expect(find.byType(VerticalDivider), findsNothing);

      final todayCard = find.ancestor(of: find.text('HÔM NAY'), matching: find.byType(SoftSurfaceCard));
      expect(t.getSize(todayCard).width, lessThanOrEqualTo(720));
      final titleRect = t.getRect(find.text('Sổ tay gia đình'));
      final exitRect = t.getRect(find.text('Về giao diện thường'));
      expect(exitRect.right - titleRect.left, lessThanOrEqualTo(760));

      for (final reply in const [
        'Đã đọc, cảm ơn con nhiều',
        'Đã uống thuốc đầy đủ rồi',
        'Ông/Bà khoẻ, con yên tâm nhé',
        'Lúc nào rảnh gọi cho Ông/Bà nhé',
      ]) {
        final tf = find.text(reply);
        expect(t.widget<Text>(tf).maxLines, 1);
        expect(t.widget<Text>(tf).softWrap, isFalse);
        final boxes = t.renderObject<RenderParagraph>(tf).getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: reply.length),
        );
        expect(boxes.map((b) => b.top.round()).toSet().length, 1);
      }

      await t.tap(find.textContaining('Lời chúc từ'));
      await t.pumpAndSettle();
      if (vp.width >= HubBreakpoints.expanded) {
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.byType(HubSheetHandle), findsNothing);
        expect(find.byType(CloseButton), findsOneWidget);
        await t.tap(find.byType(CloseButton));
      } else {
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.byType(HubSheetHandle), findsOneWidget);
        Navigator.of(t.element(find.byType(BottomSheet))).pop();
      }
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('Chuot, Scrollbar, SpacePicker & SosScreen tren 1440x900 vs 390x844', (t) async {
    final state = createState(t);
    setViewport(t, const Size(390, 844));
    await t.pumpWidget(FamilyHubApp(key: const ValueKey('app_390'), initialState: state));
    await t.pumpAndSettle();
    expect(find.byType(Scrollbar), findsNothing);

    setViewport(t, const Size(1440, 900));
    await t.pumpWidget(FamilyHubApp(key: const ValueKey('app_1440'), initialState: state));
    await t.pumpAndSettle();
    expect(find.byType(Scrollbar), findsWidgets);
    await t.drag(find.byType(TodayScreen), const Offset(0, -180));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);

    await t.tap(find.text(state.spaceTitle));
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(HubSheetHandle), findsNothing);
    expect(find.byType(CloseButton), findsOneWidget);
    expect(t.getSize(find.descendant(of: find.byType(Dialog), matching: find.byType(Material)).first).width, lessThanOrEqualTo(480));
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();

    await t.pumpWidget(FamilyHubScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(body: Column(children: [
          const SosHeaderButton(),
          HubSegmentedBar<int>(value: 0, onChanged: (_) {}, items: const [(value: 0, label: 'A', icon: null), (value: 1, label: 'B', icon: null)]),
          const Expanded(child: WheelScreen()),
        ])),
      ),
    ));
    await t.pumpAndSettle();
    expect(t.widget<MouseRegion>(find.descendant(of: find.byType(SosHeaderButton), matching: find.byType(MouseRegion)).first).cursor, SystemMouseCursors.click);
    expect(t.widget<MouseRegion>(find.descendant(of: find.byType(HubSegmentedBar<int>), matching: find.byType(MouseRegion)).first).cursor, SystemMouseCursors.click);
    expect(find.descendant(of: find.byType(WheelScreen), matching: find.byType(HubClickable)), findsWidgets);

    await t.pumpWidget(FamilyHubScope(state: state, child: MaterialApp(theme: AppTheme.lightTheme, home: ClanPdfExportPage(state: state))));
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byType(ClanPdfExportPage), matching: find.byType(HubClickable)), findsNWidgets(2));

    await t.pumpWidget(FamilyHubScope(state: state, child: MaterialApp(theme: AppTheme.lightTheme, home: const SosScreen(isTest: true))));
    await t.pump();
    expect(t.getSize(find.byKey(const ValueKey('sos-send-alert'))).width, lessThanOrEqualTo(600));
  });
}
