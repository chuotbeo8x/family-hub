import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/core/utils/prayer_fill.dart';

void main() {
  group('DEC-015 prayer mode', () {
    test('placeholders are filled with today, can chi, name and address', () {
      final now = DateTime(2026, 11, 28); // 20/10 âm, Bính Ngọ
      final values = prayerValues(
          now: now, householder: 'Nguyễn Hùng', address: 'Số 12 ngõ 5');
      expect(values['Ngày Âm lịch hôm nay'], 'ngày 20 tháng 10');
      expect(values['Năm Can Chi'], 'Bính Ngọ');
      final parts = fillPrayer(
          'Hôm nay là {Ngày Âm lịch hôm nay}, năm {Năm Can Chi}. '
          'Tín chủ {Họ tên gia chủ}, ngụ tại {Địa chỉ nhà}.',
          values);
      final text = parts.map((p) => p.text).join();
      expect(text,
          'Hôm nay là ngày 20 tháng 10, năm Bính Ngọ. Tín chủ Nguyễn Hùng, ngụ tại Số 12 ngõ 5.');
      expect(parts.where((p) => p.filled).length, 4);
    });

    test('a missing value stays visible to be read aloud', () {
      final parts = fillPrayer('ngụ tại {Địa chỉ nhà}.',
          prayerValues(now: DateTime(2026, 1, 1), householder: 'A', address: ''));
      expect(parts.any((p) => p.missing && p.text == '(địa chỉ nhà)'), isTrue);
    });

    test('mùng for the first ten days', () {
      expect(lunarDayPhrase(const LunarDate(day: 5, month: 1, year: 2027)),
          'ngày mùng 5 tháng 1');
    });

    test('sample prayers carry the placeholders', () {
      final s = FamilyHubState.sample();
      final prayers =
          s.heritageArticles.where((a) => hasPrayerPlaceholders(a.content));
      expect(prayers.length, greaterThanOrEqualTo(2));
    });
  });

  group('DEC-012 shopping checkout', () {
    test('bought items become one expense and leave the list', () {
      final s = FamilyHubState.sample();
      final before = s.shoppingList.length;
      final fresh = s.shoppingList.firstWhere((i) => !i.bought);
      s.toggleShoppingItem(fresh.id);
      expect(s.shoppingList.firstWhere((i) => i.id == fresh.id).boughtBy,
          s.actingDisplayName);
      final bought = s.boughtShoppingItems.length;
      final exp = s.checkoutShopping(total: 350000)!;
      expect(exp.amount, 350000);
      expect(exp.title, startsWith('Đi chợ:'));
      expect(s.expenses.first.id, exp.id);
      expect(s.shoppingList.length, before - bought);
      expect(s.boughtShoppingItems, isEmpty);
      expect(s.checkoutShopping(total: 1000), isNull);
    });
  });

  group('DEC-012 checklist templates', () {
    test('a template becomes a plan with its steps', () {
      final s = FamilyHubState.sample();
      final tet = planTemplates.firstWhere((t) => t.id == 'tet');
      final plan = s.createPlanFromTemplate(tet, from: DateTime(2026, 12, 1));
      expect(plan.steps.length, tet.steps.length);
      expect(plan.steps.every((st) => !st.done), isTrue);
      expect(s.plansForSpace().any((p) => p.id == plan.id), isTrue);
    });

    test('the giỗ checklist ends on the next giỗ', () {
      final s = FamilyHubState.sample();
      final gio = planTemplates.firstWhere((t) => t.id == 'gio');
      final now = DateTime(2026, 11, 28);
      final next = s.getNextAnniversary(now)!;
      final plan = s.createPlanFromTemplate(gio, from: now);
      expect(plan.endDate, next.solarDate.formatted);
      expect(plan.title, contains(next.member.name));
    });
  });

  group('DEC-012 lunar repeating tasks', () {
    test('Mùng 1 and Rằm fall on the right solar days', () {
      const task = HouseholdTask(
        id: 't1',
        title: 'Thắp hương',
        assignee: 'Hùng',
        dueDate: '01/12/2026',
        recurrence: 'Theo ngày âm',
        lunarDays: [1, 15],
      );
      final mung1 = lunarToSolarSafe(
              const LunarDate(day: 1, month: 11, year: 2026))
          .toDateTime();
      final ram = lunarToSolarSafe(
              const LunarDate(day: 15, month: 11, year: 2026))
          .toDateTime();
      expect(task.occursOnDate(mung1, null), isTrue);
      expect(task.occursOnDate(ram, null), isTrue);
      expect(task.occursOnDate(mung1.add(const Duration(days: 1)), null),
          isFalse);
      expect(task.scheduleSummary, contains('Mùng 1, Rằm'));
      final back = HouseholdTask.fromJson(task.toJson());
      expect(back.lunarDays, [1, 15]);
    });
  });

  group('Văn khấn gán vào dịp', () {
    test('only assigned occasions get a prayer, nothing guessed', () {
      final s = FamilyHubState.sample();
      expect(s.prayerForOccasion('Giỗ'), isNotNull);
      expect(s.prayerForOccasion('Rằm'), isNotNull);
      expect(s.prayerForOccasion('Tết'), isNull);
    });

    test('one event first, then its kind; one prayer per occasion', () {
      final s = FamilyHubState.sample();
      final gio = s.prayerForOccasion('Giỗ')!;
      final ram = s.prayerForOccasion('Rằm')!;
      final item = UnifiedCalendarItem(
        id: 'u_anniv_m2_2026',
        sourceId: 'm2',
        sourceType: CalendarSourceType.anniversary,
        space: AppSpace.clan,
        date: DateTime(2026, 12, 1),
        title: 'Giỗ',
        subtitle: '',
        heritageKeyword: 'Giỗ',
      );
      expect(s.prayerForCalendarItem(item)!.id, gio.id);
      s.assignPrayer(ram.id, 'anniv:m2');
      expect(s.prayerForCalendarItem(item)!.id, ram.id);
      s.assignPrayer(ram.id, 'Giỗ');
      expect(s.heritageArticles.firstWhere((a) => a.id == gio.id).occasions, isNot(contains('Giỗ')));
      s.unassignPrayer(ram.id, 'anniv:m2');
      s.unassignPrayer(ram.id, 'Giỗ');
      expect(s.prayerForCalendarItem(item), isNull);
      final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
      expect(back.prayerForOccasion('Rằm')!.id, ram.id);
    });
  });
}
