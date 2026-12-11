/// Nếp giỗ của một họ (DEC-036): người mất tháng nhuận giỗ tháng nào, và nhà
/// cúng đúng ngày mất, trước một ngày (tiên thường) hay cả hai ngày.
///
/// Cùng cách tính với máy chủ (`functions/src/lunar.ts`), kiểm bằng phần
/// `custom` và `next` của `test-fixtures/lunar_anniversary_cases.json`.
/// Giỗ làm đúng ngày hoặc sớm hơn, không bao giờ sau ngày mất.
library;

import 'date_format.dart';
import 'lunar_calendar.dart';

/// Người mất tháng nhuận giỗ vào tháng chính ([regular], mặc định) hay vào
/// tháng nhuận khi năm đó có đúng tháng nhuận ấy ([leap]). Tên là giá trị
/// lưu trong cài đặt của họ.
enum AnniversaryLeapRule { regular, leap }

/// Nhà cúng đúng ngày mất ([exact], mặc định), trước một ngày ([dayBefore],
/// tiên thường) hay cả hai ngày ([both]). Tên là giá trị lưu trong cài đặt.
enum AnniversaryObserve { exact, dayBefore, both }

/// Vì sao ngày giỗ năm đó khác ngày mất ghi trong gia phả.
enum AnniversaryNote {
  /// Tháng thiếu, giỗ ngày 30 lùi về 29.
  shortMonth,

  /// Mất tháng nhuận, giỗ theo tháng chính.
  leapAsRegular,

  /// Năm có đúng tháng nhuận ấy, nhà giỗ theo tháng nhuận.
  leapThisYear,
}

/// Lần cúng: tiên thường (hôm trước) hay chánh kỵ (đúng ngày mất).
enum AnniversaryKind { tienThuong, chinhKy }

class AnniversaryCustom {
  final AnniversaryLeapRule leapRule;
  final AnniversaryObserve observe;

  const AnniversaryCustom({
    this.leapRule = AnniversaryLeapRule.regular,
    this.observe = AnniversaryObserve.exact,
  });

  /// Nếp mặc định: tháng chính, đúng ngày mất.
  static const standard = AnniversaryCustom();

  /// Đọc từ giá trị đã lưu; thiếu hoặc lạ thì dùng mặc định.
  factory AnniversaryCustom.parse(Object? leapRule, Object? observe) =>
      AnniversaryCustom(
        leapRule: leapRule == AnniversaryLeapRule.leap.name
            ? AnniversaryLeapRule.leap
            : AnniversaryLeapRule.regular,
        observe: AnniversaryObserve.values.firstWhere(
          (o) => o.name == observe,
          orElse: () => AnniversaryObserve.exact,
        ),
      );

  @override
  bool operator ==(Object other) =>
      other is AnniversaryCustom &&
      other.leapRule == leapRule &&
      other.observe == observe;

  @override
  int get hashCode => Object.hash(leapRule, observe);
}

class AnniversaryOccurrence {
  final AnniversaryKind kind;
  final SolarDate solar;

  /// Năm âm của lần giỗ (không phải của ngày cúng: tiên thường của giỗ mùng
  /// 1 Tết rơi vào cuối năm âm trước).
  final int lunarYear;
  final List<AnniversaryNote> notes;

  const AnniversaryOccurrence({
    required this.kind,
    required this.solar,
    required this.lunarYear,
    this.notes = const [],
  });

  bool get isEve => kind == AnniversaryKind.tienThuong;
}

/// Ngày dương của ngày mất âm trong năm âm [lunarYear], theo nếp tháng nhuận.
({SolarDate solar, List<AnniversaryNote> notes}) deathAnniversaryDate(
  int lunarDay,
  int lunarMonth,
  bool isLeap,
  int lunarYear,
  AnniversaryLeapRule leapRule,
) {
  final useLeap = isLeap &&
      leapRule == AnniversaryLeapRule.leap &&
      lunarYearHasLeapMonth(lunarYear, lunarMonth);
  final notes = <AnniversaryNote>[
    if (isLeap)
      useLeap ? AnniversaryNote.leapThisYear : AnniversaryNote.leapAsRegular,
  ];
  final lunar = LunarDate(
    day: lunarDay,
    month: lunarMonth,
    year: lunarYear,
    leap: useLeap,
  );
  final exact = VietnameseLunarCalendar.lunarToSolar(lunar);
  if (VietnameseLunarCalendar.solarToLunar(exact) == lunar) {
    return (solar: exact, notes: notes);
  }
  if (lunarDay == 30) notes.add(AnniversaryNote.shortMonth);
  return (solar: lunarToSolarSafe(lunar), notes: notes);
}

/// Các ngày nhà cúng cho lần giỗ năm âm [lunarYear], ngày sớm trước.
List<AnniversaryOccurrence> anniversaryOccurrences(
  int lunarDay,
  int lunarMonth,
  bool isLeap,
  int lunarYear, [
  AnniversaryCustom custom = AnniversaryCustom.standard,
]) {
  final main = deathAnniversaryDate(
      lunarDay, lunarMonth, isLeap, lunarYear, custom.leapRule);
  final s = main.solar;
  final tienThuong = AnniversaryOccurrence(
    kind: AnniversaryKind.tienThuong,
    solar: SolarDate.fromDateTime(DateTime(s.year, s.month, s.day - 1)),
    lunarYear: lunarYear,
    notes: main.notes,
  );
  final chinhKy = AnniversaryOccurrence(
    kind: AnniversaryKind.chinhKy,
    solar: s,
    lunarYear: lunarYear,
    notes: main.notes,
  );
  return switch (custom.observe) {
    AnniversaryObserve.exact => [chinhKy],
    AnniversaryObserve.dayBefore => [tienThuong],
    AnniversaryObserve.both => [tienThuong, chinhKy],
  };
}

/// Các ngày cúng của lần giỗ kế tiếp tính từ [referenceDate]: lần giỗ còn ít
/// nhất một ngày cúng từ hôm đó trở đi.
List<AnniversaryOccurrence> nextAnniversaryOccurrences(
  int lunarDay,
  int lunarMonth,
  bool isLeap,
  DateTime referenceDate, [
  AnniversaryCustom custom = AnniversaryCustom.standard,
]) {
  final ref = dateOnly(referenceDate);
  final refLunar =
      VietnameseLunarCalendar.solarToLunar(SolarDate.fromDateTime(ref));
  final thisYear = anniversaryOccurrences(
      lunarDay, lunarMonth, isLeap, refLunar.year, custom);
  if (!thisYear.last.solar.toDateTime().isBefore(ref)) return thisYear;
  return anniversaryOccurrences(
      lunarDay, lunarMonth, isLeap, refLunar.year + 1, custom);
}

/// Các ngày cúng rơi trong năm dương [solarYear], theo thứ tự ngày.
///
/// Năm dương không trùng năm âm: giỗ tháng 11, 12 âm có năm rơi hai lần
/// (đầu và cuối năm dương), có năm không lần nào.
List<AnniversaryOccurrence> anniversaryOccurrencesInSolarYear(
  int lunarDay,
  int lunarMonth,
  bool isLeap,
  int solarYear, [
  AnniversaryCustom custom = AnniversaryCustom.standard,
]) {
  return [
    for (final lunarYear in [solarYear - 1, solarYear])
      ...anniversaryOccurrences(
          lunarDay, lunarMonth, isLeap, lunarYear, custom),
  ].where((o) => o.solar.year == solarYear).toList()
    ..sort((a, b) => a.solar.toDateTime().compareTo(b.solar.toDateTime()));
}
