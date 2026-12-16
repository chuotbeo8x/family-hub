import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/tools/presentation/tools_screens.dart';
import 'package:family_hub/core/utils/date_format.dart';

// The large extra sample (demo_extras.dart) that "Xem thử" shows.
void main() {
  setUp(() => FamilyHubState.withDemoExtras = true);
  tearDown(() => FamilyHubState.withDemoExtras = false);

  test('long lists: enough to page with "Xem thêm"', () {
    final s = FamilyHubState.sample();
    final now = DateTime.now();
    expect(s.expensesInMonth(now.year, now.month, space: AppSpace.family).length,
        greaterThan(20));
    final read = s.computeInboxNotifications().where((n) => n.isRead);
    expect(read.length, greaterThan(20));
    expect(s.splits.length, greaterThan(20));
    expect(s.medicalVisits.length, greaterThan(20));
    expect(s.vaultDocs.length, greaterThan(20));
    expect(s.tasks.length, greaterThan(20));
    expect(s.messageConversations().length, greaterThanOrEqualTo(8));
  });

  test('every main case has at least one record', () {
    final s = FamilyHubState.sample();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Tasks overdue and done.
    expect(s.overdueCalendarItems(now: now), isNotEmpty);
    expect(s.tasks.any((t) => t.completed), isTrue);

    // Papers expired and expiring soon.
    final expiries = [
      for (final d in s.vaultDocs)
        if (d.expiryDate.isNotEmpty) parseDdMmYyyy(d.expiryDate)!,
    ];
    expect(expiries.any((d) => d.isBefore(today)), isTrue);
    expect(expiries.any((d) => !d.isBefore(today) && d.difference(today).inDays < 30), isTrue);

    // Invitations: all kinds, locked, cancelled, past reply-by.
    final inv = s.invitations.where((i) => i.id.startsWith('demo_')).toList();
    expect(inv.map((i) => i.kind).toSet(), InvitationKind.values.toSet());
    expect(inv.any((i) => i.locked), isTrue);
    expect(inv.any((i) => i.isPastDeadline(now)), isTrue);
    expect(s.invitationById('demo_inv_3')!.cancelled, isTrue);

    // Splits: settled and still missing money.
    expect(s.splits.any((x) => x.settled), isTrue);
    expect(s.splits.any((x) => x.missing > 0), isTrue);

    // Vaccines overdue (not done, date passed) and done.
    final vx = s.vaccines.where((v) => v.id.startsWith('demo_'));
    expect(vx.any((v) => v.completed), isTrue);
    expect(
        vx.any((v) =>
            !v.completed && parseDdMmYyyy(v.scheduledDate)!.isBefore(today)),
        isTrue);

    // Sinh hoạt is over its budget this month.
    final sum = s.monthSummary(now.year, now.month, space: AppSpace.family);
    final budget = s.categoryBudgetsFor(AppSpace.family)['Sinh hoạt']!;
    expect(sum.byCategory['Sinh hoạt']!, greaterThan(budget));
  });

  test('a new account still starts empty', () {
    final s = FamilyHubState.sample();
    s.completeOnboardingCreateNew(fullName: 'Lê Văn Nam', familyName: 'Nhà Nam');
    expect(s.expenses, isEmpty);
    expect(s.tasks, isEmpty);
    expect(s.splits, isEmpty);
    expect(s.vaultDocs, isEmpty);
    expect(s.invitations, isEmpty);
    expect(s.medicalVisits, isEmpty);
  });

  test('saved and read back unchanged', () {
    final s = FamilyHubState.sample();
    final back =
        FamilyHubState()..importBackupJson(s.exportBackupJson(includeSensitive: true));
    expect(back.expenses.length, s.expenses.length);
    expect(back.splits.length, s.splits.length);
    expect(back.invitations.map((i) => i.kind), s.invitations.map((i) => i.kind));
    expect(back.vaultDocs.length, s.vaultDocs.length);
  });

  testWidgets('split history pages with "Xem thêm"', (t) async {
    t.view.physicalSize = const Size(390, 4000) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final s = FamilyHubState.sample();
    await t.pumpWidget(FamilyHubScope(
      state: s,
      child: MaterialApp(theme: AppTheme.lightTheme, home: const SplitScreen()),
    ));
    await t.pumpAndSettle();
    final more = s.splits.length - kHubPageSize;
    expect(find.text('Xem thêm (còn $more)'), findsOneWidget);
    await t.tap(find.text('Xem thêm (còn $more)'));
    await t.pumpAndSettle();
    expect(find.textContaining('Xem thêm'), findsNothing);
  });
}
