import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/main.dart';

void main() {
  group('Ho Ngoc Duc Lunar Calendar (Dart)', () {
    test('converts Tet Nguyen Dan 2024 accurately (2024-02-10 -> 1/1/2024)', () {
      final lunar = VietnameseLunarCalendar.solarToLunar(
        const SolarDate(day: 10, month: 2, year: 2024),
      );
      expect(lunar, const LunarDate(day: 1, month: 1, year: 2024, leap: false));
      expect(VietnameseLunarCalendar.getCanChiYear(2024), 'Giáp Thìn');
    });

    test('calculates 2026 Mid-Autumn death anniversary accurately (15/8 -> 25/9/2026)', () {
      final solar = VietnameseLunarCalendar.getDeathAnniversarySolar(15, 8, false, 2026);
      expect(solar, const SolarDate(day: 25, month: 9, year: 2026));
      expect(VietnameseLunarCalendar.getCanChiYear(2026), 'Bính Ngọ');
    });

    test('handles leap-month death anniversary safely in non-leap year without crashing', () {
      final solar = VietnameseLunarCalendar.getDeathAnniversarySolar(15, 4, true, 2026);
      expect(solar.year, 2026);
      expect(solar.month, greaterThanOrEqualTo(5));
    });
  });

  group('Genealogy Graph Review Focus (Cycles & Duplicate Detection)', () {
    test('rejects cyclic parent-child relationship with CYCLIC_RELATIONSHIP_ERROR', () {
      final g = GenealogyState();
      // m1 -> m2 -> m4 already exists; linking m4 -> m1 must be rejected
      final res = g.linkParentChild('m4', 'm1');
      expect(res.valid, isFalse);
      expect(res.error, 'CYCLIC_RELATIONSHIP_ERROR');
    });

    test('detects duplicate shadow profiles by name, branch, and birth year', () {
      final g = GenealogyState();
      final dups = g.findPotentialDuplicates(
        name: 'Nguyễn Bá Thứ',
        branch: 'Chi 2 (Thứ)',
        birthYear: 1936,
      );
      expect(dups.length, 1);
      expect(dups.first.id, 'm3');
    });
  });

  group('FamilyHubState Business Rules & Sync', () {
    test('promotes only selected personal expense to family without leaking others', () {
      final state = FamilyHubState();
      state.addExpense(const ExpenseRecord(
        id: 'priv_a',
        title: 'Chi tiêu cá nhân A',
        amount: 100000,
        category: 'Cá nhân',
        isShared: false,
        date: 'Hôm nay',
      ));
      state.addExpense(const ExpenseRecord(
        id: 'priv_b',
        title: 'Chi tiêu cá nhân B (bí mật)',
        amount: 200000,
        category: 'Cá nhân',
        isShared: false,
        date: 'Hôm nay',
      ));

      final promoted = state.promoteExpenseToFamily('priv_a', targetFamilyId: 'fam-100');
      expect(promoted, isTrue);

      final expA = state.expenses.firstWhere((e) => e.id == 'priv_a');
      final expB = state.expenses.firstWhere((e) => e.id == 'priv_b');
      expect(expA.isShared, isTrue);
      expect(expA.familyId, 'fam-100');
      expect(expB.isShared, isFalse);
      expect(expB.familyId, isNull);
    });

    test('parses Vietnamese quick-log expense accurately', () {
      final parsed = FamilyHubState.parseQuickExpense('mua sua cho con 250k quy chung');
      expect(parsed, isNotNull);
      expect(parsed!.amount, 250000);
      expect(parsed.isFamily, isTrue);
      expect(parsed.description, 'mua sua cho con');
    });

    test('cancels local alarm immediately when medicine is marked taken', () async {
      final alarmService = MockLocalAlarmService();
      final state = FamilyHubState(alarmService: alarmService);
      await Future<void>.delayed(Duration.zero);

      final beforeAlarms = await alarmService.getActiveAlarms();
      expect(beforeAlarms.any((a) => a.id == 101), isTrue);

      await state.toggleMedicineTaken(101);
      final afterAlarms = await alarmService.getActiveAlarms();
      expect(afterAlarms.any((a) => a.id == 101), isFalse);
    });
  });

  group('FamilyHubApp Widget & Spec Integration Tests', () {
    testWidgets('renders 4-tab navigation, switches to Senior Mode, and shows SOS & Love Inbox',
        (WidgetTester tester) async {
      await tester.pumpWidget(const FamilyHubApp());
      await tester.pumpAndSettle();

      // Core Love Bridge is visible on Today tab
      expect(find.text('NHỊP CẦU YÊU THƯƠNG'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Lịch'), findsOneWidget);
      expect(find.text('Sổ Tay'), findsOneWidget);
      expect(find.text('Gia Đình'), findsOneWidget);

      // Navigate to Sổ Tay tab
      await tester.tap(find.text('Sổ Tay'));
      await tester.pumpAndSettle();
      expect(find.text('Quản lý mô-đun'), findsOneWidget);

      // Switch to Senior Mode
      await tester.tap(find.byTooltip('Chế độ Người Cao Tuổi'));
      await tester.pumpAndSettle();
      expect(find.text('BÁO ĐỘNG KHẨN CẤP (SOS)'), findsOneWidget);
      expect(find.text('Về Chế Độ Thường'), findsOneWidget);
    });
  });
}
