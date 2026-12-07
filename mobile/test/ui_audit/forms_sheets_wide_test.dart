import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/core/widgets/hub_date_time_picker.dart';
import 'package:family_hub/core/widgets/hub_detail_sheet.dart';
import 'package:family_hub/core/widgets/hub_lunar_date_picker.dart';
import 'package:family_hub/core/widgets/hub_select.dart';
import 'package:family_hub/core/widgets/member_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void setViewport(WidgetTester t, Size size) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1.0;
    addTearDown(() {
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    });
  }

  Future<BuildContext> pumpHost(WidgetTester t, Size size) async {
    setViewport(t, size);
    late BuildContext captured;
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(body: Builder(builder: (ctx) {
        captured = ctx;
        return const SizedBox.expand();
      })),
    ));
    await t.pumpAndSettle();
    return captured;
  }

  double boxWidth(WidgetTester t, Type container) => t
      .getSize(find.descendant(of: find.byType(container), matching: find.byType(Material)).first)
      .width;

  Future<void> closeOverlay(WidgetTester t) async {
    final close = find.byType(CloseButton);
    if (close.evaluate().isNotEmpty) {
      await t.tap(close.last);
    } else {
      Navigator.of(t.element(find.byType(BottomSheet))).pop();
    }
    await t.pumpAndSettle();
  }

  Future<void> openTestForm(BuildContext ctx) {
    final ctrl = TextEditingController();
    return openFullScreenForm(
      context: ctx,
      title: 'Thêm mục mới',
      onSave: (_, __) => true,
      builder: (_, __) => [
        const SizedBox(key: Key('form-probe'), width: double.infinity, height: 24),
        TextField(key: const Key('form-input'), controller: ctrl),
      ],
    );
  }

  Future<void> openTestAction(BuildContext ctx) => showHubActionSheet<String>(
        context: ctx,
        title: 'Tuỳ chọn',
        actions: const [
          HubSheetAction('a', 'Chỉnh sửa', Icons.edit_outlined),
          HubSheetAction('b', 'Xoá mục', Icons.delete_outline_rounded, danger: true),
        ],
      );

  Future<void> openTestDetail(BuildContext ctx) => showHubDetailSheet(
        ctx,
        icon: Icons.event_note_rounded,
        accent: AppTheme.primaryEmerald,
        title: 'Chi tiết công việc',
        subtitle: 'Gia đình',
        lines: const [HubDetailLine(Icons.schedule_rounded, 'Thời gian', '08:30')],
      );

  Future<void> openTestSheet(BuildContext ctx) => showHubSheet<void>(
        context: ctx,
        title: 'Bảng thông tin',
        builder: (_) => const SizedBox(width: 900, height: 80, child: Text('Nội dung')),
      );

  Future<void> openTestSelect(BuildContext ctx) => showHubSelectSheet<String>(
        context: ctx,
        title: 'Chọn danh mục',
        selectedValue: 'a',
        options: const [
          HubSelectOption(value: 'a', label: 'Mục A'),
          HubSelectOption(value: 'b', label: 'Mục B'),
        ],
      );

  testWidgets('390x844 (< 600): form day toan man, sheet dung BottomSheet co HubSheetHandle', (t) async {
    final ctx = await pumpHost(t, const Size(390, 844));
    openTestForm(ctx);
    await t.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    final saveBtn = find.ancestor(of: find.text('Lưu'), matching: find.byType(FilledButton));
    expect(t.getSize(saveBtn).width, greaterThanOrEqualTo(350));
    await closeOverlay(t);

    for (final open in [openTestAction, openTestDetail, openTestSelect]) {
      open(ctx);
      await t.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(HubSheetHandle), findsOneWidget);
      await closeOverlay(t);
    }
  });

  testWidgets('800x600 & 820x1180 (600-839): form van day route <= 560px, sheet giu BottomSheet <= 560px', (t) async {
    for (final vp in [const Size(800, 600), const Size(820, 1180)]) {
      final ctx = await pumpHost(t, vp);
      openTestForm(ctx);
      await t.pumpAndSettle();

      expect(find.byType(Dialog), findsNothing, reason: '$vp');
      expect(find.byType(AlertDialog), findsNothing, reason: '$vp');
      expect(t.getSize(find.byKey(const Key('form-probe'))).width, lessThanOrEqualTo(560), reason: '$vp');
      final saveBtn = find.ancestor(of: find.text('Lưu'), matching: find.byType(FilledButton));
      expect(t.getSize(saveBtn).width, lessThanOrEqualTo(560), reason: '$vp');
      await closeOverlay(t);

      for (final open in [openTestAction, openTestDetail, openTestSheet, openTestSelect, (BuildContext c) => showHubLunarDatePicker(c)]) {
        open(ctx);
        await t.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget, reason: '$vp');
        expect(find.byType(Dialog), findsNothing, reason: '$vp');
        expect(find.byType(HubSheetHandle), findsOneWidget, reason: '$vp');
        expect(boxWidth(t, BottomSheet), lessThanOrEqualTo(560), reason: '$vp');
        await closeOverlay(t);
      }
    }
  });

  testWidgets('1180x820 & 1440x900 (>= 840): form & sheet mo Dialog <= 560px, Esc dong/hoi Bo thay doi', (t) async {
    for (final vp in [const Size(1180, 820), const Size(1440, 900)]) {
      final ctx = await pumpHost(t, vp);

      openTestForm(ctx);
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget, reason: '$vp');
      expect(find.byType(AlertDialog), findsNothing, reason: '$vp');
      expect(boxWidth(t, Dialog), lessThanOrEqualTo(560), reason: '$vp');
      expect(find.byType(CloseButton), findsOneWidget, reason: '$vp');
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing, reason: '$vp');

      openTestForm(ctx);
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('form-input')), 'Da sua');
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.text('Bỏ thay đổi?'), findsOneWidget, reason: '$vp');
      await t.tap(find.text('Bỏ thay đổi'));
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing, reason: '$vp');

      openTestAction(ctx);
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget, reason: '$vp');
      expect(find.byType(HubSheetHandle), findsNothing, reason: '$vp');
      expect(find.byType(CloseButton), findsOneWidget, reason: '$vp');
      expect(boxWidth(t, Dialog), lessThanOrEqualTo(420), reason: '$vp');
      await closeOverlay(t);

      for (final open in [openTestDetail, openTestSheet, openTestSelect, (BuildContext c) => showHubLunarDatePicker(c)]) {
        open(ctx);
        await t.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget, reason: '$vp');
        expect(find.byType(AlertDialog), findsNothing, reason: '$vp');
        expect(find.byType(BottomSheet), findsNothing, reason: '$vp');
        expect(find.byType(HubSheetHandle), findsNothing, reason: '$vp');
        expect(find.byType(CloseButton), findsOneWidget, reason: '$vp');
        expect(boxWidth(t, Dialog), lessThanOrEqualTo(560), reason: '$vp');
        await closeOverlay(t);
      }

      final state = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);
      await t.pumpWidget(FamilyHubScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Column(children: [
              HubMemberPicker(state: state, space: AppSpace.family, label: 'Chọn người', selectedIds: const [], onSelected: (_) {}),
              HubDatePickerField(label: 'Sinh nhật', value: '', dayMonthOnly: true, onChanged: (_) {}),
              HubSegmentedBar<int>(value: 0, items: const [(value: 0, label: 'Tuần', icon: null), (value: 1, label: 'Tháng', icon: null)], onChanged: (_) {}),
            ]),
          ),
        ),
      ));
      await t.pumpAndSettle();

      final segRegion = t.widget<MouseRegion>(find.descendant(of: find.byType(HubSegmentedBar<int>), matching: find.byType(MouseRegion)).first);
      expect(segRegion.cursor, SystemMouseCursors.click);

      await t.tap(find.byType(HubMemberPicker));
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget, reason: 'MemberPicker at $vp');
      expect(find.byType(HubSheetHandle), findsNothing, reason: '$vp');
      expect(find.byType(CloseButton), findsOneWidget, reason: '$vp');
      expect(boxWidth(t, Dialog), lessThanOrEqualTo(560), reason: '$vp');
      await closeOverlay(t);

      await t.tap(find.byType(HubDatePickerField));
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget, reason: 'DayMonthPicker at $vp');
      expect(find.byType(HubSheetHandle), findsNothing, reason: '$vp');
      expect(find.byType(CloseButton), findsOneWidget, reason: '$vp');
      expect(boxWidth(t, Dialog), lessThanOrEqualTo(480), reason: '$vp');
      await closeOverlay(t);
    }
  });
}
