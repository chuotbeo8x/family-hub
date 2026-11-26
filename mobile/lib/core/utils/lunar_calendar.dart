import 'dart:math' as math;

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

  String get shortLabel => leap ? '$day/$month nhuận' : '$day/$month';

  String get fullLabel {
    final leapText = leap ? ' (Nhuận)' : '';
    return 'Ngày $day Tháng $month$leapText Âm Lịch (Năm ${VietnameseLunarCalendar.getCanChiYear(year)})';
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
    'Giáp',
    'Ất',
    'Bính',
    'Đinh',
    'Mậu',
    'Kỷ',
    'Canh',
    'Tân',
    'Nhâm',
    'Quý',
  ];

  static const List<String> _chi = [
    'Tý',
    'Sửu',
    'Dần',
    'Mão',
    'Thìn',
    'Tỵ',
    'Ngọ',
    'Mùi',
    'Thân',
    'Dậu',
    'Tuất',
    'Hợi',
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

  /// Calculates the solar date of a lunar death anniversary in [targetLunarYear].
  /// Handles leap-month anniversaries safely even in non-leap years.
  static SolarDate getDeathAnniversarySolar(
    int lunarDay,
    int lunarMonth,
    bool isLeap,
    int targetLunarYear,
  ) {
    return lunarToSolar(LunarDate(
      day: lunarDay,
      month: lunarMonth,
      year: targetLunarYear,
      leap: isLeap,
    ));
  }

  /// Calculates the upcoming solar date on or after [referenceDate].
  static SolarDate getUpcomingAnniversarySolar(
    int lunarDay,
    int lunarMonth,
    bool isLeap,
    DateTime referenceDate,
  ) {
    final ref = DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
    final refLunar = solarToLunar(SolarDate.fromDateTime(ref));
    final thisYearSolar =
        getDeathAnniversarySolar(lunarDay, lunarMonth, isLeap, refLunar.year);
    if (!thisYearSolar.toDateTime().isBefore(ref)) {
      return thisYearSolar;
    }
    return getDeathAnniversarySolar(lunarDay, lunarMonth, isLeap, refLunar.year + 1);
  }

  static String getCanChiYear(int lunarYear) {
    final canIndex = (lunarYear + 6) % 10;
    final chiIndex = (lunarYear + 8) % 12;
    return '${_can[canIndex]} ${_chi[chiIndex]}';
  }

  static String getWeekdayVietnamese(DateTime date) {
    switch (date.weekday) {
      case DateTime.monday:
        return 'Thứ Hai';
      case DateTime.tuesday:
        return 'Thứ Ba';
      case DateTime.wednesday:
        return 'Thứ Tư';
      case DateTime.thursday:
        return 'Thứ Năm';
      case DateTime.friday:
        return 'Thứ Sáu';
      case DateTime.saturday:
        return 'Thứ Bảy';
      case DateTime.sunday:
        return 'Chủ Nhật';
      default:
        return '';
    }
  }

  static String getAuspiciousHours(SolarDate solar) {
    final jd = jdFromDate(solar.day, solar.month, solar.year);
    final chiDay = (jd + 1) % 12;
    switch (chiDay % 6) {
      case 0:
        return 'Tý, Sửu, Mão, Ngọ';
      case 1:
        return 'Dần, Mão, Tỵ, Thân';
      case 2:
        return 'Tý, Sửu, Thìn, Tỵ';
      case 3:
        return 'Tý, Dần, Mão, Ngọ';
      case 4:
        return 'Dần, Thìn, Tỵ, Thân';
      default:
        return 'Thìn, Tỵ, Thân, Tuất';
    }
  }

  static bool isFullOrNewMoon(LunarDate lunar) => lunar.day == 1 || lunar.day == 15;
}
