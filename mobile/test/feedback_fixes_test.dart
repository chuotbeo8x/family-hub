import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/features/finances/presentation/finances_screen.dart';
import 'package:family_hub/features/today/presentation/today_screen.dart';

void main() {
  test('plan templates belong to their space', () {
    final clan = planTemplatesFor(AppSpace.clan).map((t) => t.id);
    expect(clan, containsAll(['gioto', 'tamo', 'tusua', 'khuyenhoc']));
    expect(clan, isNot(contains('dulich')));
    expect(planTemplatesFor(AppSpace.family).map((t) => t.id),
        containsAll(['gio', 'tet', 'dulich', 'khambenh']));
    expect(planTemplatesFor(AppSpace.personal).map((t) => t.id), isNot(contains('gioto')));
  });

  test('finance categories follow the space and income/spending', () {
    List<String> v(AppSpace s, bool income) =>
        financeCategoryOptions(s, income: income).map((o) => o.value).toList();
    expect(v(AppSpace.clan, false), contains('Tu sửa từ đường'));
    expect(v(AppSpace.clan, true), contains('Công đức'));
    expect(v(AppSpace.clan, false), isNot(contains('Sinh hoạt')));
    expect(v(AppSpace.family, true), contains('Lương'));
    expect(v(AppSpace.family, false), contains('Sinh hoạt'));
    expect(v(AppSpace.personal, true), isNot(contains('Quỹ chung')));
  });

  test('holidays show in every space filter, marked common', () {
    final s = FamilyHubState.sample();
    final d = DateTime(2026, 11, 23); // Rằm tháng 10 âm
    for (final sp in AppSpace.values) {
      final items = s.unifiedEventsForDate(d, spaceFilter: sp);
      final hol = items.where((i) => i.sourceType == CalendarSourceType.holiday);
      expect(hol, isNotEmpty, reason: '$sp');
      expect(hol.every((i) => i.isCommon), isTrue);
    }
  });

  test('overdue: one-time task past its date and not done', () {
    final s = FamilyHubState.sample();
    final now = DateTime(2026, 11, 28);
    s.addTask(HouseholdTask(
      id: 't_old',
      title: 'Nộp hồ sơ',
      assignee: 'Hùng',
      dueDate: '20/11/2026',
      recurrence: 'Một lần',
      spaceOwner: AppSpace.family,
    ));
    final overdue = s.overdueCalendarItems(now: now);
    expect(overdue.any((i) => i.sourceId == 't_old'), isTrue);
    final item = overdue.firstWhere((i) => i.sourceId == 't_old');
    expect(s.isCalendarItemOverdue(item, now), isTrue);
    expect(s.isCalendarItemOverdue(item, DateTime(2026, 11, 20)), isFalse);
  });

  test('weather icon follows the code and the time of day', () {
    expect(weatherIconFor(0), Icons.wb_sunny_rounded);
    expect(weatherIconFor(0, night: true), Icons.bedtime_rounded);
    expect(weatherIconFor(2), Icons.wb_cloudy_rounded);
    expect(weatherIconFor(3), Icons.cloud_rounded);
    expect(weatherIconFor(45), Icons.foggy);
    expect(weatherIconFor(61), Icons.water_drop_rounded);
    expect(weatherIconFor(81), Icons.water_drop_rounded);
    expect(weatherIconFor(95), Icons.thunderstorm_rounded);
  });

  test('Wi-Fi QR text, with special characters escaped', () {
    expect(wifiQrPayload('Nha Hung', '12345678'), 'WIFI:T:WPA;S:Nha Hung;P:12345678;;');
    expect(wifiQrPayload('A;B', r'p:a,s"s\x'), r'WIFI:T:WPA;S:A\;B;P:p\:a\,s\"s\\x;;');
    expect(wifiQrPayload('Khach', '', security: 'nopass'), 'WIFI:T:nopass;S:Khach;;');
  });

  test('greeting uses whoever is using the phone', () {
    final s = FamilyHubState.sample();
    expect(s.greetingName, s.userProfile.nickname);
    s.setActingMember('fm5');
    expect(s.greetingName, 'Bà Hoa');
  });

  test('văn khấn only fits occasions with a rite', () {
    for (final t in ['Giỗ ông nội', 'Cúng đầy tháng', 'Lễ tất niên', 'Tân gia nhà mới']) {
      expect(isRitualTitle(t), isTrue, reason: t);
    }
    for (final t in ['Bữa cơm cuối tuần mời Ông Bà sang chơi', 'Đi Ba Vì', 'Họp phụ huynh', 'Lễ hội hoa']) {
      expect(isRitualTitle(t), isFalse, reason: t);
    }
    final s = FamilyHubState.sample();
    final meal = s.unifiedEventsForDate(DateTime(2026, 11, 29)).firstWhere((i) => i.sourceId == 'ev_2');
    expect(FamilyHubState.isRitualCalendarItem(meal), isFalse);
    final gio = s.unifiedEventsForDate(DateTime(2026, 12, 3)).firstWhere((i) => i.sourceId == 'ev_4');
    expect(FamilyHubState.isRitualCalendarItem(gio), isTrue);
    final ram = s
        .unifiedEventsForDate(DateTime(2026, 11, 23))
        .firstWhere((i) => i.sourceType == CalendarSourceType.holiday);
    expect(FamilyHubState.isRitualCalendarItem(ram), isTrue);
  });
}
