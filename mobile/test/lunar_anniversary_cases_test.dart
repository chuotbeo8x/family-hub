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
    final occ = anniversaryOccurrencesInSolarYear(25, 11, false, 2027);
    expect(occ, hasLength(2));
    final keys = occ
        .map((o) => VietnameseLunarCalendar.anniversaryOccurrenceKey('m1', o))
        .toSet();
    expect(keys, hasLength(2));
  });

  test('tiên thường và chánh kỵ của cùng một lần giỗ có mã khác nhau', () {
    const both = AnniversaryCustom(observe: AnniversaryObserve.both);
    final occ = anniversaryOccurrences(25, 10, false, 2026, both);
    expect(occ.map((o) => o.kind),
        [AnniversaryKind.tienThuong, AnniversaryKind.chinhKy]);
    expect(
      occ.map((o) => VietnameseLunarCalendar.anniversaryOccurrenceKey('m1', o)),
      ['m1_2026_tt', 'm1_2026'],
    );
  });

  List<Map<String, Object>> occJson(List<AnniversaryOccurrence> list) => [
        for (final o in list)
          {
            'kind': o.kind.name,
            'solar': _fmt(o.solar),
            'lunarYear': o.lunarYear,
            'notes': [for (final n in o.notes) n.name],
          },
      ];

  AnniversaryCustom customOf(Map<String, dynamic> c) =>
      AnniversaryCustom.parse(c['leapRule'], c['observe']);

  test('nếp giỗ của họ khớp bộ ví dụ chung với máy chủ (DEC-036)', () {
    final list = cases['custom'] as List<dynamic>;
    expect(list, isNotEmpty);
    for (final raw in list) {
      final c = raw as Map<String, dynamic>;
      final got = anniversaryOccurrences(
        c['lunarDay'] as int,
        c['lunarMonth'] as int,
        c['leap'] as bool,
        c['lunarYear'] as int,
        customOf(c),
      );
      expect(occJson(got), c['occurrences'], reason: jsonEncode(c));
    }
  });

  test('lần giỗ kế tiếp theo nếp khớp bộ ví dụ chung với máy chủ', () {
    final list = cases['next'] as List<dynamic>;
    expect(list, isNotEmpty);
    for (final raw in list) {
      final c = raw as Map<String, dynamic>;
      final p = (c['ref'] as String).split('/').map(int.parse).toList();
      final got = nextAnniversaryOccurrences(
        c['lunarDay'] as int,
        c['lunarMonth'] as int,
        c['leap'] as bool,
        DateTime(p[2], p[1], p[0]),
        customOf(c),
      );
      expect(occJson(got), c['occurrences'], reason: jsonEncode(c));
    }
  });

  test('đọc nếp đã lưu: thiếu hoặc lạ thì dùng mặc định', () {
    expect(AnniversaryCustom.parse(null, null), AnniversaryCustom.standard);
    expect(AnniversaryCustom.parse('xyz', 'abc'), AnniversaryCustom.standard);
    expect(
      AnniversaryCustom.parse('leap', 'dayBefore'),
      const AnniversaryCustom(
        leapRule: AnniversaryLeapRule.leap,
        observe: AnniversaryObserve.dayBefore,
      ),
    );
  });

  test('cài đặt họ lưu và đọc lại nếp giỗ', () {
    final s = FamilyHubState.sample();
    final cfg = s.spaceSettings(AppSpace.clan).copyWith(
          anniversaryLeapRule: 'leap',
          anniversaryObserve: 'both',
        );
    final back = SpaceSettings.fromJson(cfg.toJson(), cfg);
    expect(back.anniversaryCustom, cfg.anniversaryCustom);
    expect(back.anniversaryCustom.observe, AnniversaryObserve.both);
  });

  test('nhà cúng cả hai ngày: lịch có tiên thường hôm trước, giỗ hôm sau', () {
    final s = FamilyHubState.sample();
    s.genealogy.addMembersQuiet([
      const ClanMember(
        id: 'gio2n',
        name: 'Cụ Hai Ngày',
        relation: 'Cụ',
        branch: 'Trưởng',
        generation: 1,
        isAlive: false,
        deathLunarDay: 25,
        deathLunarMonth: 10,
      ),
    ]);
    s.setActingMember('cm3'); // quản trị họ
    s.setAnniversaryCustom(observe: AnniversaryObserve.both);
    expect(s.anniversaryCustom.observe, AnniversaryObserve.both);
    List<String> ids(SolarDate d) => [
          for (final e in s.eventsForDate(d))
            if (e.id.startsWith('anniv_gio2n_')) e.id,
        ];
    // Giỗ 25/10 âm năm 2026 là 03/12/2026.
    expect(ids(const SolarDate(day: 2, month: 12, year: 2026)),
        ['anniv_gio2n_2026_tt']);
    expect(ids(const SolarDate(day: 3, month: 12, year: 2026)),
        ['anniv_gio2n_2026']);

    s.setAnniversaryCustom(observe: AnniversaryObserve.dayBefore);
    expect(ids(const SolarDate(day: 2, month: 12, year: 2026)),
        ['anniv_gio2n_2026_tt']);
    expect(ids(const SolarDate(day: 3, month: 12, year: 2026)), isEmpty);
  });

  test('người mất tháng nhuận: lịch theo nếp tháng chính hay tháng nhuận', () {
    final s = FamilyHubState.sample();
    s.genealogy.addMembersQuiet([
      const ClanMember(
        id: 'gioNhuan',
        name: 'Cụ Nhuận',
        relation: 'Cụ',
        branch: 'Trưởng',
        generation: 1,
        isAlive: false,
        deathLunarDay: 10,
        deathLunarMonth: 4,
        deathLunarLeap: true,
      ),
    ]);
    final m = s.genealogy.findMember('gioNhuan')!;
    bool hasGio(SolarDate d) =>
        s.eventsForDate(d).any((e) => e.id.startsWith('anniv_gioNhuan_'));
    // Năm 2020 có tháng 4 nhuận: tháng chính 02/05, tháng nhuận 01/06.
    const regular = SolarDate(day: 2, month: 5, year: 2020);
    const leap = SolarDate(day: 1, month: 6, year: 2020);
    expect(hasGio(regular), isTrue);
    expect(hasGio(leap), isFalse);
    expect(s.anniversaryNote(m, s.anniversaryOccurrencesOn(m, regular).single),
        isNotNull);

    s.setActingMember('cm3'); // quản trị họ
    s.setAnniversaryCustom(leapRule: AnniversaryLeapRule.leap);
    expect(hasGio(regular), isFalse);
    expect(hasGio(leap), isTrue);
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
