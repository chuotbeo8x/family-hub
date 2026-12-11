import 'dart:convert';
import 'dart:io';

import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:flutter_test/flutter_test.dart';

/// Bộ ví dụ chung với máy chủ (`firebase/functions/tests/lunar.test.ts`):
/// app và máy chủ phải ra cùng một ngày giỗ.
Map<String, dynamic> _loadCases() => jsonDecode(
      File('../test-fixtures/lunar_anniversary_cases.json').readAsStringSync(),
    ) as Map<String, dynamic>;

String _fmt(SolarDate s) =>
    '${s.day.toString().padLeft(2, '0')}/${s.month.toString().padLeft(2, '0')}/${s.year}';

void main() {
  final cases = _loadCases();

  test('ngày giỗ theo năm âm khớp bộ ví dụ chung với máy chủ', () {
    final list = cases['safe'] as List<dynamic>;
    expect(list, isNotEmpty);
    for (final raw in list) {
      final c = raw as Map<String, dynamic>;
      final got = VietnameseLunarCalendar.getDeathAnniversarySolar(
        c['lunarDay'] as int,
        c['lunarMonth'] as int,
        c['leap'] as bool,
        c['lunarYear'] as int,
      );
      expect(_fmt(got), c['solar'], reason: jsonEncode(c));
    }
  });

  test('các lần giỗ trong một năm dương khớp bộ ví dụ (có năm 2 lần, có năm 0 lần)',
      () {
    final list = cases['inYear'] as List<dynamic>;
    expect(list.any((c) => (c['dates'] as List).length == 2), isTrue);
    expect(list.any((c) => (c['dates'] as List).isEmpty), isTrue);
    for (final raw in list) {
      final c = raw as Map<String, dynamic>;
      final got = VietnameseLunarCalendar.anniversariesInSolarYear(
        c['lunarDay'] as int,
        c['lunarMonth'] as int,
        c['leap'] as bool,
        c['solarYear'] as int,
      );
      expect(got.map(_fmt).toList(), c['dates'], reason: jsonEncode(c));
    }
  });

  test('giỗ 30 tháng Chạp năm tháng thiếu: lịch hiện ngày 29 Tết, không hiện mùng 1',
      () {
    final s = FamilyHubState.sample();
    s.genealogy.addMembersQuiet([
      const ClanMember(
        id: 'gio30',
        name: 'Cụ Tổ',
        relation: 'Cụ',
        branch: 'Trưởng',
        generation: 1,
        isAlive: false,
        deathLunarDay: 30,
        deathLunarMonth: 12,
      ),
    ]);
    bool hasGio(SolarDate d) =>
        s.eventsForDate(d).any((e) => e.id.startsWith('anniv_gio30_'));
    // Tháng Chạp năm Bính Ngọ (2026) chỉ có 29 ngày; 06/02/2027 là mùng 1 Tết.
    expect(hasGio(const SolarDate(day: 5, month: 2, year: 2027)), isTrue);
    expect(hasGio(const SolarDate(day: 6, month: 2, year: 2027)), isFalse);
  });

  test('hai lần giỗ trong cùng một năm dương có mã khác nhau', () {
    final dates = VietnameseLunarCalendar.anniversariesInSolarYear(25, 11, false, 2027);
    expect(dates, hasLength(2));
    final keys = dates
        .map((d) => VietnameseLunarCalendar.anniversaryOccurrenceKey('m1', d))
        .toSet();
    expect(keys, hasLength(2));
  });

  test('thẻ gia phả ghi đủ các lần giỗ trong năm dương', () {
    const m = ClanMember(
      id: 'g',
      name: 'Cụ Bà',
      relation: 'Cụ',
      branch: 'Trưởng',
      generation: 1,
      isAlive: false,
      deathLunarDay: 25,
      deathLunarMonth: 11,
    );
    expect(m.computeSolarAnniversaryForYear(2027), '02/01/2027, 22/12/2027');
    expect(m.computeSolarAnniversaryForYear(2028), isNull);
  });

  // Phong tục: giỗ làm đúng ngày hoặc sớm hơn, không ai làm sau ngày giỗ.
  // Cùng phép quét với máy chủ (`tests/lunar.test.ts`).
  test('giỗ không bao giờ rơi sau ngày mất (quét 1950–2100)', () {
    final problems = <String>[];
    for (var year = 1950; year <= 2100; year++) {
      for (var month = 1; month <= 12; month++) {
        for (final day in const [1, 15, 29, 30]) {
          for (final isLeap in const [false, true]) {
            final s = VietnameseLunarCalendar.getDeathAnniversarySolar(
                day, month, isLeap, year);
            final back = VietnameseLunarCalendar.solarToLunar(s);
            final ok = back.year == year &&
                back.month == month &&
                (back.day == day || (day == 30 && back.day == 29)) &&
                (!back.leap || isLeap);
            if (!ok) {
              problems.add('$day/$month${isLeap ? ' nhuận' : ''}/$year → '
                  '${back.day}/${back.month}${back.leap ? ' nhuận' : ''}/${back.year}');
            }
          }
        }
      }
    }
    expect(problems, isEmpty);
  });
}
