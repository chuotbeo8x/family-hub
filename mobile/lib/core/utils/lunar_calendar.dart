import 'dart:math' as math;

import '../l10n/app_locale.dart';
import 'anniversary_custom.dart';
import 'date_format.dart';

export 'anniversary_custom.dart';

/// Vietnamese Lunar Calendar Engine based on Ho Ngoc Duc's astronomical algorithm.
/// Timezone: GMT+7 (Vietnam standard time, 105 degrees East).
class LunarDate {
  final int day;
  final int month;
  final int year;
  final bool leap;

  const LunarDate({
    required this.day,
    required this.month,
    required this.year,
    this.leap = false,
  });

  String get shortLabel =>
      leap ? appL10n.lunarShortLeap('$day/$month') : '$day/$month';

  /// "19/10 âm lịch, năm Bính Ngọ" — short enough for one line; callers
  /// must not add another "Âm lịch:" prefix.
  String get fullLabel => fullLabelIn();

  String fullLabelIn([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    final canChi = VietnameseLunarCalendar.getCanChiYear(year);
    return leap
        ? t.lunarFullLeap('$day/$month', canChi)
        : t.lunarFull('$day/$month', canChi);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LunarDate &&
          day == other.day &&
          month == other.month &&
          year == other.year &&
          leap == other.leap;

  @override
  int get hashCode => Object.hash(day, month, year, leap);
}

class SolarDate {
  final int day;
  final int month;
  final int year;

  const SolarDate({
    required this.day,
    required this.month,
    required this.year,
  });

  DateTime toDateTime() => DateTime(year, month, day);

  factory SolarDate.fromDateTime(DateTime dt) =>
      SolarDate(day: dt.day, month: dt.month, year: dt.year);

  String get formatted =>
      '${day.toString().padLeft(2, '0')}/${month.toString().padLeft(2, '0')}/$year';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SolarDate &&
          day == other.day &&
          month == other.month &&
          year == other.year;

  @override
  int get hashCode => Object.hash(day, month, year);
}

class VietnameseLunarCalendar {
  static const double _timeZone = 7.0;
  static const double _pi = math.pi;

  static const List<String> _can = [
    'Giáp', // l10n-ignore: lunar calendar term
    'Ất', // l10n-ignore: lunar calendar term
    'Bính', // l10n-ignore: lunar calendar term
    'Đinh', // l10n-ignore: lunar calendar term
    'Mậu', // l10n-ignore: lunar calendar term
    'Kỷ', // l10n-ignore: lunar calendar term
    'Canh',
    'Tân', // l10n-ignore: lunar calendar term
    'Nhâm', // l10n-ignore: lunar calendar term
    'Quý', // l10n-ignore: lunar calendar term
  ];

  static const List<String> _chi = [
    'Tý', // l10n-ignore: lunar calendar term
    'Sửu', // l10n-ignore: lunar calendar term
    'Dần', // l10n-ignore: lunar calendar term
    'Mão', // l10n-ignore: lunar calendar term
    'Thìn', // l10n-ignore: lunar calendar term
    'Tỵ', // l10n-ignore: lunar calendar term
    'Ngọ', // l10n-ignore: lunar calendar term
    'Mùi', // l10n-ignore: lunar calendar term
    'Thân', // l10n-ignore: lunar calendar term
    'Dậu', // l10n-ignore: lunar calendar term
    'Tuất', // l10n-ignore: lunar calendar term
    'Hợi', // l10n-ignore: lunar calendar term
  ];

  static int _floor(double d) => d.floor();

  static int jdFromDate(int dd, int mm, int yy) {
    final a = _floor((14 - mm) / 12);
    final y = yy + 4800 - a;
    final m = mm + 12 * a - 3;
    var jd = dd +
        _floor((153 * m + 2) / 5) +
        365 * y +
        _floor(y / 4) -
        _floor(y / 100) +
        _floor(y / 400) -
        32045;
    if (jd < 2299161) {
      jd = dd +
          _floor((153 * m + 2) / 5) +
          365 * y +
          _floor(y / 4) -
          32083;
    }
    return jd;
  }

  static SolarDate jdToDate(int jd) {
    int a, b, c;
    if (jd > 2299160) {
      a = jd + 32044;
      b = _floor((4 * a + 3) / 146097);
      c = a - _floor((146097 * b) / 4);
    } else {
      b = 0;
      c = jd + 32082;
    }
    final d = _floor((4 * c + 3) / 1461);
    final e = c - _floor((1461 * d) / 4);
    final m = _floor((5 * e + 2) / 153);
    final day = e - _floor((153 * m + 2) / 5) + 1;
    final month = m + 3 - 12 * _floor(m / 10);
    final year = b * 100 + d - 4800 + _floor(m / 10);
    return SolarDate(day: day, month: month, year: year);
  }

  static int _getNewMoonDay(int k, double timeZone) {
    final t = k / 1236.85;
    final t2 = t * t;
    final t3 = t2 * t;
    const dr = _pi / 180;
    var jd1 = 2415020.75933 + 29.53058868 * k + 0.0001178 * t2 - 0.000000155 * t3;
    jd1 += 0.00033 * math.sin((166.56 + 132.87 * t - 0.009173 * t2) * dr);
    final m = 359.2242 + 29.10535608 * k - 0.0000333 * t2 - 0.00000347 * t3;
    final mpr = 306.0253 + 385.81691806 * k + 0.0107306 * t2 + 0.00001236 * t3;
    final f = 21.2964 + 390.67050646 * k - 0.0016528 * t2 - 0.00000239 * t3;
    final c1 = (0.1734 - 0.000393 * t) * math.sin(m * dr) +
        0.0021 * math.sin(2 * dr * m) -
        0.4068 * math.sin(mpr * dr) +
        0.0161 * math.sin(2 * dr * mpr) -
        0.0004 * math.sin(3 * dr * mpr) +
        0.0104 * math.sin(2 * dr * f) -
        0.0051 * math.sin((m + mpr) * dr) -
        0.0074 * math.sin((m - mpr) * dr) +
        0.0004 * math.sin((2 * f + m) * dr) -
        0.0004 * math.sin((2 * f - m) * dr) -
        0.0006 * math.sin((2 * f + mpr) * dr) +
        0.001 * math.sin((2 * f - mpr) * dr) +
        0.0005 * math.sin((2 * mpr + m) * dr);
    final deltat = t < -4
        ? 0.00117 * (t + 4) * (t + 4)
        : -0.000078 + 0.000215 * t + 0.000244 * t2;
    final jdNew = jd1 + c1 - deltat;
    return _floor(jdNew + 0.5 + timeZone / 24);
  }

  static int _getSunLongitude(int dayNumber, double timeZone) {
    final t = (dayNumber - 2451545.5 - timeZone / 24) / 36525;
    final t2 = t * t;
    const dr = _pi / 180;
    final m = 357.5291 + 35999.0503 * t - 0.0001559 * t2 - 0.00000048 * t * t2;
    final l0 = 280.46645 + 36000.76983 * t + 0.0003032 * t2;
    final dl = (1.9146 - 0.004817 * t - 0.000014 * t2) * math.sin(dr * m) +
        (0.019993 - 0.000101 * t) * math.sin(dr * 2 * m) +
        0.00029 * math.sin(dr * 3 * m);
    var l = l0 + dl;
    l = (l * dr) % (2 * _pi);
    if (l < 0) l += 2 * _pi;
    return _floor((l / _pi) * 6);
  }

  static int _getLunarMonth11(int yy, double timeZone) {
    final off = jdFromDate(31, 12, yy) - 2415021;
    final k = _floor(off / 29.530588853);
    var nm = _getNewMoonDay(k, timeZone);
    final sunLong = _getSunLongitude(nm, timeZone);
    if (sunLong >= 9) {
      nm = _getNewMoonDay(k - 1, timeZone);
    }
    return nm;
  }

  static int _getLeapMonthOffset(int a11, double timeZone) {
    final k = _floor((a11 - 2415021.076998695) / 29.530588853 + 0.5);
    var last = 0;
    var i = 1;
    var arc = _getSunLongitude(_getNewMoonDay(k + i, timeZone), timeZone);
    do {
      last = arc;
      i += 1;
      arc = _getSunLongitude(_getNewMoonDay(k + i, timeZone), timeZone);
    } while (arc != last && i < 14);
    return i - 1;
  }

  static LunarDate solarToLunar(SolarDate solar) {
    final dayNumber = jdFromDate(solar.day, solar.month, solar.year);
    final k = _floor((dayNumber - 2415021.076998695) / 29.530588853);
    var monthStart = _getNewMoonDay(k + 1, _timeZone);
    if (monthStart > dayNumber) {
      monthStart = _getNewMoonDay(k, _timeZone);
    }

    var a11 = _getLunarMonth11(solar.year, _timeZone);
    var b11 = a11;
    var lunarYear = solar.year;
    if (a11 >= monthStart) {
      lunarYear = solar.year;
      a11 = _getLunarMonth11(solar.year - 1, _timeZone);
    } else {
      lunarYear = solar.year + 1;
      b11 = _getLunarMonth11(solar.year + 1, _timeZone);
    }

    final lunarDay = dayNumber - monthStart + 1;
    final diff = _floor((monthStart - a11) / 29);
    var lunarLeap = false;
    var lunarMonth = diff + 11;

    if (b11 - a11 > 365) {
      final leapMonthDiff = _getLeapMonthOffset(a11, _timeZone);
      if (diff >= leapMonthDiff) {
        lunarMonth = diff + 10;
        if (diff == leapMonthDiff) {
          lunarLeap = true;
        }
      }
    }

    if (lunarMonth > 12) {
      lunarMonth -= 12;
    }
    if (lunarMonth >= 11 && diff < 4) {
      lunarYear -= 1;
    }

    return LunarDate(
      day: lunarDay,
      month: lunarMonth,
      year: lunarYear,
      leap: lunarLeap,
    );
  }

  static SolarDate lunarToSolar(LunarDate lunar) {
    int a11, b11;
    if (lunar.month < 11) {
      a11 = _getLunarMonth11(lunar.year - 1, _timeZone);
      b11 = _getLunarMonth11(lunar.year, _timeZone);
    } else {
      a11 = _getLunarMonth11(lunar.year, _timeZone);
      b11 = _getLunarMonth11(lunar.year + 1, _timeZone);
    }

    int off;
    if (b11 - a11 > 365) {
      final leapOff = _getLeapMonthOffset(a11, _timeZone);
      var m = lunar.month;
      if (m < 11) m += 12;
      if (m < leapOff + 10) {
        off = m - 11;
      } else if (m == leapOff + 10) {
        off = lunar.leap ? leapOff : leapOff - 1;
      } else {
        off = m - 10;
      }
    } else {
      // Target lunar year has no leap month: safely fall back to regular month.
      var m = lunar.month;
      if (m < 11) m += 12;
      off = m - 11;
    }

    final k = _floor((a11 - 2415021.076998695) / 29.530588853 + 0.5);
    final monthStart = _getNewMoonDay(k + off, _timeZone);
    return jdToDate(monthStart + lunar.day - 1);
  }

  /// Ngày dương của ngày giỗ âm trong năm âm [targetLunarYear].
  ///
  /// Giỗ ngày 30 mà tháng năm đó thiếu thì lùi về ngày 29 (không trôi sang
  /// mùng 1 tháng sau). Người mất tháng nhuận giỗ tháng chính, trừ khi họ
  /// chọn giỗ tháng nhuận ([leapRule]) và năm đó có đúng tháng nhuận ấy.
  /// Cùng cách tính với máy chủ (`functions/src/lunar.ts`), kiểm bằng
  /// `test-fixtures/lunar_anniversary_cases.json`.
  static SolarDate getDeathAnniversarySolar(
    int lunarDay,
    int lunarMonth,
    bool isLeap,
    int targetLunarYear, {
    AnniversaryLeapRule leapRule = AnniversaryLeapRule.regular,
  }) =>
      deathAnniversaryDate(
              lunarDay, lunarMonth, isLeap, targetLunarYear, leapRule)
          .solar;

  /// Các ngày cúng giỗ rơi trong năm dương [solarYear], theo thứ tự ngày
  /// (xem [anniversaryOccurrencesInSolarYear]).
  static List<SolarDate> anniversariesInSolarYear(
    int lunarDay,
    int lunarMonth,
    bool isLeap,
    int solarYear, {
    AnniversaryCustom custom = AnniversaryCustom.standard,
  }) =>
      anniversaryOccurrencesInSolarYear(
              lunarDay, lunarMonth, isLeap, solarYear, custom)
          .map((o) => o.solar)
          .toList();

  /// Khoá của một ngày cúng: mã người, năm âm của lần giỗ và, với tiên
  /// thường, đuôi `_tt`. Dùng năm âm vì một năm dương có thể có hai lần giỗ
  /// của cùng một người.
  static String anniversaryOccurrenceKey(
          String memberId, AnniversaryOccurrence occurrence) =>
      '${memberId}_${occurrence.lunarYear}${occurrence.isEve ? '_tt' : ''}';

  /// Ngày cúng giỗ gần nhất từ [referenceDate] trở đi.
  static SolarDate getUpcomingAnniversarySolar(
    int lunarDay,
    int lunarMonth,
    bool isLeap,
    DateTime referenceDate, {
    AnniversaryCustom custom = AnniversaryCustom.standard,
  }) {
    final safeDay = lunarDay.clamp(1, 30);
    final safeMonth = lunarMonth.clamp(1, 12);
    final ref = dateOnly(referenceDate);
    final matches = nextAnniversaryOccurrences(
            safeDay, safeMonth, isLeap, ref, custom)
        .where((o) => !o.solar.toDateTime().isBefore(ref));
    if (matches.isNotEmpty) return matches.first.solar;
    return lunarToSolarSafe(LunarDate(
      day: safeDay,
      month: safeMonth,
      year: ref.year,
      leap: isLeap,
    ));
  }

  static String getCanChiYear(int lunarYear) {
    final canIndex = (lunarYear + 6) % 10;
    final chiIndex = (lunarYear + 8) % 12;
    return '${_can[canIndex]} ${_chi[chiIndex]}';
  }

  static String getAuspiciousHours(SolarDate solar) {
    final jd = jdFromDate(solar.day, solar.month, solar.year);
    final chiDay = (jd + 1) % 12;
    switch (chiDay % 6) {
      case 0:
        return 'Tý, Sửu, Mão, Ngọ'; // l10n-ignore: lunar calendar term
      case 1:
        return 'Dần, Mão, Tỵ, Thân'; // l10n-ignore: lunar calendar term
      case 2:
        return 'Tý, Sửu, Thìn, Tỵ'; // l10n-ignore: lunar calendar term
      case 3:
        return 'Tý, Dần, Mão, Ngọ'; // l10n-ignore: lunar calendar term
      case 4:
        return 'Dần, Thìn, Tỵ, Thân'; // l10n-ignore: lunar calendar term
      default:
        return 'Thìn, Tỵ, Thân, Tuất'; // l10n-ignore: lunar calendar term
    }
  }

  static bool isFullOrNewMoon(LunarDate lunar) =>
      lunar.day == 1 || lunar.day == 15;

  /// Exact ecliptic longitude of the Sun in degrees `[0, 360)` at midnight UTC+7 on Julian Day [jdn].
  static double _sunLongitudeDegrees(int jdn) {
    final t = (jdn - 0.5 - _timeZone / 24.0 - 2451545.0) / 36525.0;
    final t2 = t * t;
    const dr = _pi / 180.0;
    final m = 357.52910 + 35999.05030 * t - 0.0001559 * t2 - 0.00000048 * t * t2;
    final l0 = 280.46645 + 36000.76983 * t + 0.0003032 * t2;
    var dl = (1.914600 - 0.004817 * t - 0.000014 * t2) * math.sin(dr * m);
    dl = dl +
        (0.019993 - 0.000101 * t) * math.sin(dr * 2 * m) +
        0.00029 * math.sin(dr * 3 * m);
    var deg = (l0 + dl) % 360.0;
    if (deg < 0) deg += 360.0;
    return deg;
  }

  /// 24 Tiết Khí indexed by `floor(sunLongitudeDegrees / 15)` (0° = Xuân Phân, 15° = Thanh Minh, ..., 345° = Kinh Trập).
  static const List<String> _solarTerms = [
    'Xuân Phân', // l10n-ignore: lunar calendar term
    'Thanh Minh',
    'Cốc Vũ', // l10n-ignore: lunar calendar term
    'Lập Hạ', // l10n-ignore: lunar calendar term
    'Tiểu Mãn', // l10n-ignore: lunar calendar term
    'Mang Chủng', // l10n-ignore: lunar calendar term
    'Hạ Chí', // l10n-ignore: lunar calendar term
    'Tiểu Thử', // l10n-ignore: lunar calendar term
    'Đại Thử', // l10n-ignore: lunar calendar term
    'Lập Thu', // l10n-ignore: lunar calendar term
    'Xử Thử', // l10n-ignore: lunar calendar term
    'Bạch Lộ', // l10n-ignore: lunar calendar term
    'Thu Phân', // l10n-ignore: lunar calendar term
    'Hàn Lộ', // l10n-ignore: lunar calendar term
    'Sương Giáng', // l10n-ignore: lunar calendar term
    'Lập Đông', // l10n-ignore: lunar calendar term
    'Tiểu Tuyết', // l10n-ignore: lunar calendar term
    'Đại Tuyết', // l10n-ignore: lunar calendar term
    'Đông Chí', // l10n-ignore: lunar calendar term
    'Tiểu Hàn', // l10n-ignore: lunar calendar term
    'Đại Hàn', // l10n-ignore: lunar calendar term
    'Lập Xuân', // l10n-ignore: lunar calendar term
    'Vũ Thuỷ', // l10n-ignore: lunar calendar term
    'Kinh Trập', // l10n-ignore: lunar calendar term
  ];

  static int _solarTermIndex(int jdn) =>
      (_sunLongitudeDegrees(jdn) / 15.0).floor() % 24;

  /// Returns the active Tiết Khí name for any solar date.
  static String getSolarTerm(SolarDate solar) {
    final jd = jdFromDate(solar.day, solar.month, solar.year);
    return _solarTerms[_solarTermIndex(jd)];
  }

  /// Returns the Tiết Khí name ONLY if it starts on [solar] (exact day the Sun enters that 15° sector).
  static String? getSolarTermStartOnDate(SolarDate solar) {
    final jd = jdFromDate(solar.day, solar.month, solar.year);
    final idxToday = _solarTermIndex(jd);
    final idxYesterday = _solarTermIndex(jd - 1);
    if (idxToday != idxYesterday) {
      return _solarTerms[idxToday];
    }
    return null;
  }

  /// Returns true if [date] is the last day of the lunar year (29 or 30 Chạp — Giao Thừa).
  static bool isLunarNewYearsEve(DateTime date) {
    final todayLunar = solarToLunar(SolarDate.fromDateTime(date));
    if (todayLunar.month != 12) return false;
    final tomorrow = DateTime(date.year, date.month, date.day + 1);
    final nextLunar = solarToLunar(SolarDate.fromDateTime(tomorrow));
    return nextLunar.month == 1 && nextLunar.day == 1;
  }

  /// Returns all Vietnamese cultural markers (Rằm/Mùng 1, exact Tiết Khí, traditional lunar & national solar holidays)
  /// occurring on [date], enriched with cross-module context links.
  static List<VietnameseCalendarMarker> getCulturalMarkersForDate(
    DateTime date,
  ) {
    final solar = SolarDate.fromDateTime(date);
    final lunar = solarToLunar(solar);
    final markers = <VietnameseCalendarMarker>[];

    // 1. Traditional Lunar Holidays & Rằm / Mùng 1
    if (!lunar.leap) {
      if (isLunarNewYearsEve(date)) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_giao_thua',
          title: appL10n.markerLunarGiaoThuaTitle,
          subtitle: appL10n.markerLunarGiaoThuaSub,
          kind: CulturalMarkerKind.lunarHoliday,
          heritageKeyword: 'Giao Thừa', // l10n-ignore: saved value
          isTombSweepingOccasion: true,
          careAudience: 'parents_elders',
        ));
      }
      if (lunar.month == 1 && lunar.day == 1) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_tet_1',
          title: appL10n.markerLunarTet1Title,
          subtitle: appL10n.markerLunarTet1Sub,
          kind: CulturalMarkerKind.lunarHoliday,
          heritageKeyword: 'Tết', // l10n-ignore: saved value
          careAudience: 'all_family',
        ));
      } else if (lunar.month == 1 && lunar.day == 2) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_tet_2',
          title: appL10n.markerLunarTet2Title,
          subtitle: appL10n.markerLunarTet2Sub,
          kind: CulturalMarkerKind.lunarHoliday,
          careAudience: 'parents_elders',
        ));
      } else if (lunar.month == 1 && lunar.day == 3) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_tet_3',
          title: appL10n.markerLunarTet3Title,
          subtitle: appL10n.markerLunarTet3Sub,
          kind: CulturalMarkerKind.lunarHoliday,
          heritageKeyword: 'Tết', // l10n-ignore: saved value
        ));
      } else if (lunar.month == 1 && lunar.day == 15) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_nguyen_tieu',
          title: appL10n.markerLunarNguyenTieuTitle,
          subtitle: appL10n.markerLunarNguyenTieuSub,
          kind: CulturalMarkerKind.lunarHoliday,
          heritageKeyword: 'Rằm', // l10n-ignore: saved value
        ));
      } else if (lunar.month == 3 && lunar.day == 3) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_han_thuc',
          title: appL10n.markerLunarHanThucTitle,
          subtitle: appL10n.markerLunarHanThucSub,
          kind: CulturalMarkerKind.lunarHoliday,
          heritageKeyword: 'Rằm', // l10n-ignore: saved value
        ));
      } else if (lunar.month == 3 && lunar.day == 10) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_gio_to_hv',
          title: appL10n.markerLunarGioToHvTitle,
          subtitle: appL10n.markerLunarGioToHvSub,
          kind: CulturalMarkerKind.lunarHoliday,
        ));
      } else if (lunar.month == 4 && lunar.day == 15) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_phat_dan',
          title: appL10n.markerLunarPhatDanTitle,
          subtitle: appL10n.markerLunarPhatDanSub,
          kind: CulturalMarkerKind.lunarHoliday,
          heritageKeyword: 'Rằm', // l10n-ignore: saved value
        ));
      } else if (lunar.month == 5 && lunar.day == 5) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_doan_ngo',
          title: appL10n.markerLunarDoanNgoTitle,
          subtitle: appL10n.markerLunarDoanNgoSub,
          kind: CulturalMarkerKind.lunarHoliday,
          heritageKeyword: 'Rằm', // l10n-ignore: saved value
        ));
      } else if (lunar.month == 7 && lunar.day == 15) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_vu_lan',
          title: appL10n.markerLunarVuLanTitle,
          subtitle: appL10n.markerLunarVuLanSub,
          kind: CulturalMarkerKind.lunarHoliday,
          heritageKeyword: 'Rằm', // l10n-ignore: saved value
          careAudience: 'parents_elders',
        ));
      } else if (lunar.month == 8 && lunar.day == 15) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_trung_thu',
          title: appL10n.markerLunarTrungThuTitle,
          subtitle: appL10n.markerLunarTrungThuSub,
          kind: CulturalMarkerKind.lunarHoliday,
          heritageKeyword: 'Rằm', // l10n-ignore: saved value
          careAudience: 'children',
        ));
      } else if (lunar.month == 10 && lunar.day == 15) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_ha_nguyen',
          title: appL10n.markerLunarHaNguyenTitle,
          subtitle: appL10n.markerLunarHaNguyenSub,
          kind: CulturalMarkerKind.lunarHoliday,
          heritageKeyword: 'Rằm', // l10n-ignore: saved value
        ));
      } else if (lunar.month == 12 && lunar.day == 23) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_ong_tao',
          title: appL10n.markerLunarOngTaoTitle,
          subtitle: appL10n.markerLunarOngTaoSub,
          kind: CulturalMarkerKind.lunarHoliday,
          heritageKeyword: 'Ông Táo', // l10n-ignore: saved value
          isTombSweepingOccasion: true,
        ));
      } else if (lunar.day == 1) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_mung1_${lunar.month}',
          title: appL10n.markerLunarFirstTitle(lunar.month),
          subtitle: appL10n.markerLunarFirstSub,
          kind: CulturalMarkerKind.fullOrNewMoon,
          heritageKeyword: 'Rằm', // l10n-ignore: saved value
        ));
      } else if (lunar.day == 15) {
        markers.add(VietnameseCalendarMarker(
          id: 'lunar_ram_${lunar.month}',
          title: appL10n.markerLunarFullTitle(lunar.month),
          subtitle: appL10n.markerLunarFullSub,
          kind: CulturalMarkerKind.fullOrNewMoon,
          heritageKeyword: 'Rằm', // l10n-ignore: saved value
        ));
      }
    } else if (lunar.day == 1) {
      markers.add(VietnameseCalendarMarker(
        id: 'lunar_mung1_${lunar.month}_leap',
        title: appL10n.markerLunarFirstLeapTitle(lunar.month),
        subtitle: appL10n.markerLunarFirstSub,
        kind: CulturalMarkerKind.fullOrNewMoon,
        heritageKeyword: 'Rằm', // l10n-ignore: saved value
      ));
    } else if (lunar.day == 15) {
      markers.add(VietnameseCalendarMarker(
        id: 'lunar_ram_${lunar.month}_leap',
        title: appL10n.markerLunarFullLeapTitle(lunar.month),
        subtitle: appL10n.markerLunarFullSub,
        kind: CulturalMarkerKind.fullOrNewMoon,
        heritageKeyword: 'Rằm', // l10n-ignore: saved value
      ));
    }

    // 2. Exact Astronomical 24 Tiết Khí (on transition day)
    final termStart = getSolarTermStartOnDate(solar);
    if (termStart != null) {
      final isThanhMinh = termStart == 'Thanh Minh';
      final isSeasonalShift = const [
        'Lập Đông', // l10n-ignore: lunar calendar term
        'Tiểu Hàn', // l10n-ignore: lunar calendar term
        'Đại Hàn', // l10n-ignore: lunar calendar term
        'Tiểu Thử', // l10n-ignore: lunar calendar term
        'Đại Thử', // l10n-ignore: lunar calendar term
        'Lập Xuân', // l10n-ignore: lunar calendar term
      ].contains(termStart);
      markers.add(VietnameseCalendarMarker(
        id: 'term_${solar.month}_${solar.day}',
        title: appL10n.markerSolarTermTitle(termStart),
        subtitle: isThanhMinh
            ? appL10n.markerThanhMinhSub
            : (isSeasonalShift
                ? appL10n.markerSeasonShiftSub
                : appL10n.markerSolarTermSub(termStart)),
        kind: CulturalMarkerKind.solarTerm,
        heritageKeyword: isThanhMinh ? 'Giỗ' : null, // l10n-ignore: saved value
        isTombSweepingOccasion: isThanhMinh,
        careAudience: isSeasonalShift ? 'parents_elders' : null,
      ));
    }

    // 3. Vietnamese National & Commemorative Solar Holidays
    final key = '${solar.day}/${solar.month}';
    final solarHolidays = <String, VietnameseCalendarMarker>{
      '1/1': VietnameseCalendarMarker(
        id: 'sol_1_1',
        title: appL10n.markerSol11Title,
        subtitle: appL10n.markerSol11Sub,
        kind: CulturalMarkerKind.solarHoliday,
        careAudience: 'all_family',
      ),
      '27/2': VietnameseCalendarMarker(
        id: 'sol_27_2',
        title: appL10n.markerSol272Title,
        subtitle: appL10n.markerSol272Sub,
        kind: CulturalMarkerKind.solarHoliday,
      ),
      '8/3': VietnameseCalendarMarker(
        id: 'sol_8_3',
        title: appL10n.markerSol83Title,
        subtitle: appL10n.markerSol83Sub,
        kind: CulturalMarkerKind.solarHoliday,
        careAudience: 'women',
      ),
      '30/4': VietnameseCalendarMarker(
        id: 'sol_30_4',
        title: appL10n.markerSol304Title,
        subtitle: appL10n.markerSol304Sub,
        kind: CulturalMarkerKind.solarHoliday,
      ),
      '1/5': VietnameseCalendarMarker(
        id: 'sol_1_5',
        title: appL10n.markerSol15Title,
        subtitle: appL10n.markerSol15Sub,
        kind: CulturalMarkerKind.solarHoliday,
      ),
      '1/6': VietnameseCalendarMarker(
        id: 'sol_1_6',
        title: appL10n.markerSol16Title,
        subtitle: appL10n.markerSol16Sub,
        kind: CulturalMarkerKind.solarHoliday,
        careAudience: 'children',
      ),
      '28/6': VietnameseCalendarMarker(
        id: 'sol_28_6',
        title: appL10n.markerSol286Title,
        subtitle: appL10n.markerSol286Sub,
        kind: CulturalMarkerKind.solarHoliday,
        careAudience: 'all_family',
      ),
      '27/7': VietnameseCalendarMarker(
        id: 'sol_27_7',
        title: appL10n.markerSol277Title,
        subtitle: appL10n.markerSol277Sub,
        kind: CulturalMarkerKind.solarHoliday,
      ),
      '2/9': VietnameseCalendarMarker(
        id: 'sol_2_9',
        title: appL10n.markerSol29Title,
        subtitle: appL10n.markerSol29Sub,
        kind: CulturalMarkerKind.solarHoliday,
      ),
      '1/10': VietnameseCalendarMarker(
        id: 'sol_1_10',
        title: appL10n.markerSol110Title,
        subtitle: appL10n.markerSol110Sub,
        kind: CulturalMarkerKind.solarHoliday,
        careAudience: 'parents_elders',
      ),
      '20/10': VietnameseCalendarMarker(
        id: 'sol_20_10',
        title: appL10n.markerSol2010Title,
        subtitle: appL10n.markerSol2010Sub,
        kind: CulturalMarkerKind.solarHoliday,
        careAudience: 'women',
      ),
      '20/11': VietnameseCalendarMarker(
        id: 'sol_20_11',
        title: appL10n.markerSol2011Title,
        subtitle: appL10n.markerSol2011Sub,
        kind: CulturalMarkerKind.solarHoliday,
      ),
      '22/12': VietnameseCalendarMarker(
        id: 'sol_22_12',
        title: appL10n.markerSol2212Title,
        subtitle: appL10n.markerSol2212Sub,
        kind: CulturalMarkerKind.solarHoliday,
      ),
    };
    final sol = solarHolidays[key];
    if (sol != null) markers.add(sol);

    return markers;
  }
}

enum CulturalMarkerKind {
  fullOrNewMoon,
  solarTerm,
  lunarHoliday,
  solarHoliday,
}

class VietnameseCalendarMarker {
  final String id;
  final String title;
  final String subtitle;
  final CulturalMarkerKind kind;
  final String? heritageKeyword;
  final bool isTombSweepingOccasion;
  final String? careAudience; // 'parents_elders' | 'women' | 'children' | 'all_family'

  const VietnameseCalendarMarker({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.kind,
    this.heritageKeyword,
    this.isTombSweepingOccasion = false,
    this.careAudience,
  });
}

/// Lunar → solar that keeps day 30 inside its month: when the month has
/// only 29 days, day 30 falls on day 29 (how families keep a giỗ).
SolarDate lunarToSolarSafe(LunarDate lunar) {
  final safeLunar = LunarDate(
    day: lunar.day.clamp(1, 30),
    month: lunar.month.clamp(1, 12),
    year: lunar.year,
    leap: lunar.leap,
  );
  final s = VietnameseLunarCalendar.lunarToSolar(safeLunar);
  final back = VietnameseLunarCalendar.solarToLunar(s);
  if (back.month == safeLunar.month && back.day == safeLunar.day) return s;
  if (safeLunar.day == 30) {
    return VietnameseLunarCalendar.lunarToSolar(LunarDate(
      day: 29,
      month: safeLunar.month,
      year: safeLunar.year,
      leap: safeLunar.leap,
    ));
  }
  return s;
}

/// Whether lunar [year] has a leap [month].
bool lunarYearHasLeapMonth(int year, int month) {
  final s = VietnameseLunarCalendar.lunarToSolar(
      LunarDate(day: 1, month: month, year: year, leap: true));
  final back = VietnameseLunarCalendar.solarToLunar(s);
  return back.leap && back.month == month;
}
