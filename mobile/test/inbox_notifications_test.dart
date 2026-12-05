import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/features/finances/presentation/finances_screen.dart';
import 'package:family_hub/main.dart';

Future<void> openInbox(WidgetTester tester, FamilyHubState state) async {
  await tester.pumpWidget(FamilyHubApp(initialState: state));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Hộp thư & Thông báo'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('notifications are split into sections with one-line filters',
      (tester) async {
    final state = FamilyHubState.sample();
    await openInbox(tester, state);

    expect(find.textContaining('Cần làm ngay ('), findsOneWidget);
    expect(find.text('Cần làm'), findsOneWidget);
    // Old three-chip filter and per-card buttons are gone.
    expect(find.text('Khẩn cấp & Cần xử lý'), findsNothing);
    expect(find.text('Hoãn 30p'), findsNothing);
  });

  testWidgets('medicine reminders are grouped and can be confirmed',
      (tester) async {
    final state = FamilyHubState.sample();
    final pending = state.medicineDoses.where((d) => !d.taken).length;
    await openInbox(tester, state);

    final group = find.textContaining('Uống thuốc · ');
    expect(group, findsOneWidget);
    await tester.tap(group);
    await tester.pumpAndSettle();

    final taken = find.text('Đã uống');
    expect(taken, findsWidgets);
    await tester.tap(taken.first);
    await tester.pumpAndSettle();
    expect(state.medicineDoses.where((d) => !d.taken).length, pending - 1);
  });

  testWidgets('tapping a bill reminder opens the finance module',
      (tester) async {
    final state = FamilyHubState.sample();
    // Due today whatever the date, so it is reminded.
    state.addRecurringBill(RecurringBill(
        id: 'bill_t', title: 'Internet Cáp Quang & Truyền Hình', estimatedAmount: 265000,
        dueDayOfMonth: DateTime.now().day));
    state.removeRecurringBill('bill_2');
    await openInbox(tester, state);

    final bill = find.text('Internet Cáp Quang & Truyền Hình');
    await tester.scrollUntilVisible(bill, 200,
        scrollable: find.byType(Scrollable).last);
    // Bring the row fully on screen: scrollUntilVisible can stop with it
    // just past the bottom edge.
    await tester.ensureVisible(bill);
    await tester.pumpAndSettle();
    await tester.tap(bill);
    await tester.pumpAndSettle();

    expect(state.currentTabIndex, 2);
    expect(find.byType(FinancesScreen), findsOneWidget);
  });

  testWidgets('hiding a notification can be undone', (tester) async {
    final state = FamilyHubState.sample();
    await openInbox(tester, state);
    final before = state.computeInboxNotifications().length;

    await tester.tap(find.byTooltip('Thêm lựa chọn').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ẩn thông báo'));
    await tester.pumpAndSettle();
    expect(state.computeInboxNotifications().length, before - 1);
    expect(find.text('Đã ẩn thông báo.'), findsOneWidget);

    await tester.tap(find.text('Hoàn tác'));
    await tester.pumpAndSettle();
    expect(state.computeInboxNotifications().length, before);
  });
}
