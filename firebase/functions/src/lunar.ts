// Thuật toán lịch âm Việt Nam của Hồ Ngọc Đức (múi giờ GMT+7),
// chuyển trực tiếp từ mobile/lib/core/utils/lunar_calendar.dart để đồng nhất 100% giữa app và máy chủ.

const TIMEZONE = 7.0;
const PI = Math.PI;
const VN_OFFSET_MS = 7 * 60 * 60 * 1000;

export interface LunarDateParts {
  day: number;
  month: number;
  year: number;
  isLeap: boolean;
}

export interface SolarDateParts {
  day: number;
  month: number;
  year: number;
}

export interface VnDateComponents {
  day: number;
  month: number;
  year: number;
  isoDate: string;
  minutesOfDay: number;
}

export function jdFromDate(dd: number, mm: number, yy: number): number {
  const a = Math.floor((14 - mm) / 12);
  const y = yy + 4800 - a;
  const m = mm + 12 * a - 3;
  let jd =
    dd +
    Math.floor((153 * m + 2) / 5) +
    365 * y +
    Math.floor(y / 4) -
    Math.floor(y / 100) +
    Math.floor(y / 400) -
    32045;
  if (jd < 2299161) {
    jd =
      dd +
      Math.floor((153 * m + 2) / 5) +
      365 * y +
      Math.floor(y / 4) -
      32083;
  }
  return jd;
}

export function jdToDate(jd: number): SolarDateParts {
  let b: number;
  let c: number;
  if (jd > 2299160) {
    const a = jd + 32044;
    b = Math.floor((4 * a + 3) / 146097);
    c = a - Math.floor((146097 * b) / 4);
  } else {
    b = 0;
    c = jd + 32082;
  }
  const d = Math.floor((4 * c + 3) / 1461);
  const e = c - Math.floor((1461 * d) / 4);
  const m = Math.floor((5 * e + 2) / 153);
  const day = e - Math.floor((153 * m + 2) / 5) + 1;
  const month = m + 3 - 12 * Math.floor(m / 10);
  const year = b * 100 + d - 4800 + Math.floor(m / 10);
  return { day, month, year };
}

function getNewMoonDay(k: number, timeZone: number): number {
  const t = k / 1236.85;
  const t2 = t * t;
  const t3 = t2 * t;
  const dr = PI / 180;
  let jd1 =
    2415020.75933 + 29.53058868 * k + 0.0001178 * t2 - 0.000000155 * t3;
  jd1 += 0.00033 * Math.sin((166.56 + 132.87 * t - 0.009173 * t2) * dr);
  const m = 359.2242 + 29.10535608 * k - 0.0000333 * t2 - 0.00000347 * t3;
  const mpr = 306.0253 + 385.81691806 * k + 0.0107306 * t2 + 0.00001236 * t3;
  const f = 21.2964 + 390.67050646 * k - 0.0016528 * t2 - 0.00000239 * t3;
  const c1 =
    (0.1734 - 0.000393 * t) * Math.sin(m * dr) +
    0.0021 * Math.sin(2 * dr * m) -
    0.4068 * Math.sin(mpr * dr) +
    0.0161 * Math.sin(2 * dr * mpr) -
    0.0004 * Math.sin(3 * dr * mpr) +
    0.0104 * Math.sin(2 * dr * f) -
    0.0051 * Math.sin((m + mpr) * dr) -
    0.0074 * Math.sin((m - mpr) * dr) +
    0.0004 * Math.sin((2 * f + m) * dr) -
    0.0004 * Math.sin((2 * f - m) * dr) -
    0.0006 * Math.sin((2 * f + mpr) * dr) +
    0.001 * Math.sin((2 * f - mpr) * dr) +
    0.0005 * Math.sin((2 * mpr + m) * dr);
  const deltat =
    t < -4
      ? 0.00117 * (t + 4) * (t + 4)
      : -0.000078 + 0.000215 * t + 0.000244 * t2;
  const jdNew = jd1 + c1 - deltat;
  return Math.floor(jdNew + 0.5 + timeZone / 24);
}

function getSunLongitude(dayNumber: number, timeZone: number): number {
  const t = (dayNumber - 2451545.5 - timeZone / 24) / 36525;
  const t2 = t * t;
  const dr = PI / 180;
  const m =
    357.5291 + 35999.0503 * t - 0.0001559 * t2 - 0.00000048 * t * t2;
  const l0 = 280.46645 + 36000.76983 * t + 0.0003032 * t2;
  const dl =
    (1.9146 - 0.004817 * t - 0.000014 * t2) * Math.sin(dr * m) +
    (0.019993 - 0.000101 * t) * Math.sin(dr * 2 * m) +
    0.00029 * Math.sin(dr * 3 * m);
  let l = l0 + dl;
  l = (l * dr) % (2 * PI);
  if (l < 0) l += 2 * PI;
  return Math.floor((l / PI) * 6);
}

function getLunarMonth11(yy: number, timeZone: number): number {
  const off = jdFromDate(31, 12, yy) - 2415021;
  const k = Math.floor(off / 29.530588853);
  let nm = getNewMoonDay(k, timeZone);
  const sunLong = getSunLongitude(nm, timeZone);
  if (sunLong >= 9) {
    nm = getNewMoonDay(k - 1, timeZone);
  }
  return nm;
}

function getLeapMonthOffset(a11: number, timeZone: number): number {
  const k = Math.floor((a11 - 2415021.076998695) / 29.530588853 + 0.5);
  let last = 0;
  let i = 1;
  let arc = getSunLongitude(getNewMoonDay(k + i, timeZone), timeZone);
  do {
    last = arc;
    i += 1;
    arc = getSunLongitude(getNewMoonDay(k + i, timeZone), timeZone);
  } while (arc !== last && i < 14);
  return i - 1;
}

export function solarToLunar(
  dd: number,
  mm: number,
  yy: number,
): LunarDateParts {
  const dayNumber = jdFromDate(dd, mm, yy);
  const k = Math.floor((dayNumber - 2415021.076998695) / 29.530588853);
  let monthStart = getNewMoonDay(k + 1, TIMEZONE);
  if (monthStart > dayNumber) {
    monthStart = getNewMoonDay(k, TIMEZONE);
  }

  let a11 = getLunarMonth11(yy, TIMEZONE);
  let b11 = a11;
  let lunarYear = yy;
  if (a11 >= monthStart) {
    lunarYear = yy;
    a11 = getLunarMonth11(yy - 1, TIMEZONE);
  } else {
    lunarYear = yy + 1;
    b11 = getLunarMonth11(yy + 1, TIMEZONE);
  }

  const lunarDay = dayNumber - monthStart + 1;
  const diff = Math.floor((monthStart - a11) / 29);
  let isLeap = false;
  let lunarMonth = diff + 11;

  if (b11 - a11 > 365) {
    const leapMonthDiff = getLeapMonthOffset(a11, TIMEZONE);
    if (diff >= leapMonthDiff) {
      lunarMonth = diff + 10;
      if (diff === leapMonthDiff) {
        isLeap = true;
      }
    }
  }

  if (lunarMonth > 12) {
    lunarMonth -= 12;
  }
  if (lunarMonth >= 11 && diff < 4) {
    lunarYear -= 1;
  }

  return {
    day: lunarDay,
    month: lunarMonth,
    year: lunarYear,
    isLeap,
  };
}

function rawLunarToSolar(
  lunarDay: number,
  lunarMonth: number,
  lunarYear: number,
  lunarLeap: boolean,
): SolarDateParts {
  let a11: number;
  let b11: number;
  if (lunarMonth < 11) {
    a11 = getLunarMonth11(lunarYear - 1, TIMEZONE);
    b11 = getLunarMonth11(lunarYear, TIMEZONE);
  } else {
    a11 = getLunarMonth11(lunarYear, TIMEZONE);
    b11 = getLunarMonth11(lunarYear + 1, TIMEZONE);
  }

  let off: number;
  if (b11 - a11 > 365) {
    const leapOff = getLeapMonthOffset(a11, TIMEZONE);
    let m = lunarMonth;
    if (m < 11) m += 12;
    if (m < leapOff + 10) {
      off = m - 11;
    } else if (m === leapOff + 10) {
      off = lunarLeap ? leapOff : leapOff - 1;
    } else {
      off = m - 10;
    }
  } else {
    let m = lunarMonth;
    if (m < 11) m += 12;
    off = m - 11;
  }

  const k = Math.floor((a11 - 2415021.076998695) / 29.530588853 + 0.5);
  const monthStart = getNewMoonDay(k + off, TIMEZONE);
  return jdToDate(monthStart + lunarDay - 1);
}

export function lunarToSolar(
  lunarDay: number,
  lunarMonth: number,
  lunarYear: number,
  lunarLeap = false,
): SolarDateParts | null {
  if (
    !Number.isInteger(lunarDay) ||
    !Number.isInteger(lunarMonth) ||
    !Number.isInteger(lunarYear) ||
    lunarYear < 1 ||
    lunarMonth < 1 ||
    lunarMonth > 12 ||
    lunarDay < 1 ||
    lunarDay > 30
  ) {
    return null;
  }

  const solar = rawLunarToSolar(lunarDay, lunarMonth, lunarYear, lunarLeap);
  const back = solarToLunar(solar.day, solar.month, solar.year);
  if (
    back.day !== lunarDay ||
    back.month !== lunarMonth ||
    back.year !== lunarYear ||
    back.isLeap !== lunarLeap
  ) {
    return null;
  }
  return solar;
}

export function lunarYearHasLeapMonth(year: number, month: number): boolean {
  return lunarToSolar(1, month, year, true) !== null;
}

/**
 * Quy đổi âm -> dương an toàn cho ngày giỗ:
 * - Nếu năm đích không có tháng nhuận đó, tự chuyển về tháng thường.
 * - Nếu tháng đích thiếu (chỉ có 29 ngày) mà giỗ là ngày 30, lùi về ngày 29.
 */
export function lunarToSolarSafe(lunar: LunarDateParts): SolarDateParts {
  const useLeap =
    Boolean(lunar.isLeap) && lunarYearHasLeapMonth(lunar.year, lunar.month);
  const exact = lunarToSolar(lunar.day, lunar.month, lunar.year, useLeap);
  if (exact !== null) {
    return exact;
  }
  if (lunar.day === 30) {
    const fallback29 = lunarToSolar(29, lunar.month, lunar.year, useLeap);
    if (fallback29 !== null) {
      return fallback29;
    }
  }
  const clampedDay = Math.min(29, Math.max(1, Math.trunc(lunar.day)));
  return rawLunarToSolar(clampedDay, lunar.month, lunar.year, useLeap);
}

/**
 * Nếp giỗ của một họ (DEC-036), lưu trong spaceSettings cùng chỗ với
 * "Nhắc trước ngày giỗ". Cùng cách tính với app
 * (`mobile/lib/core/utils/anniversary_custom.dart`), kiểm bằng phần
 * `custom` của `test-fixtures/lunar_anniversary_cases.json`.
 *
 * - leapRule: người mất tháng nhuận giỗ vào tháng chính ('regular', mặc định)
 *   hay vào tháng nhuận khi năm đó có đúng tháng nhuận ấy ('leap').
 * - observe: cúng đúng ngày mất ('exact', mặc định), trước một ngày
 *   ('dayBefore', tiên thường) hay cả hai ngày ('both').
 *
 * Giỗ làm đúng ngày hoặc sớm hơn, không bao giờ sau ngày mất.
 */
export type AnniversaryLeapRule = 'regular' | 'leap';
export type AnniversaryObserve = 'exact' | 'dayBefore' | 'both';

export interface AnniversaryCustom {
  leapRule: AnniversaryLeapRule;
  observe: AnniversaryObserve;
}

export const DEFAULT_ANNIVERSARY_CUSTOM: AnniversaryCustom = {
  leapRule: 'regular',
  observe: 'exact',
};

/** Đọc nếp giỗ từ cài đặt của họ; giá trị lạ hoặc thiếu thì dùng mặc định. */
export function parseAnniversaryCustom(
  settings: Record<string, unknown>,
): AnniversaryCustom {
  const leap = settings.anniversaryLeapRule;
  const observe = settings.anniversaryObserve;
  return {
    leapRule: leap === 'leap' ? 'leap' : 'regular',
    observe:
      observe === 'dayBefore' || observe === 'both' ? observe : 'exact',
  };
}

/**
 * Vì sao ngày giỗ năm đó khác ngày mất ghi trong gia phả:
 * - shortMonth: tháng thiếu, giỗ ngày 30 lùi về 29.
 * - leapAsRegular: mất tháng nhuận, giỗ theo tháng chính.
 * - leapThisYear: năm có đúng tháng nhuận ấy, nhà giỗ theo tháng nhuận.
 */
export type AnniversaryNote = 'shortMonth' | 'leapAsRegular' | 'leapThisYear';

/** Lần cúng: tiên thường (hôm trước) hay chánh kỵ (đúng ngày mất). */
export type AnniversaryKind = 'tienThuong' | 'chinhKy';

export interface AnniversaryOccurrence {
  kind: AnniversaryKind;
  solar: SolarDateParts;
  /** Năm âm của lần giỗ (không phải của ngày cúng). */
  lunarYear: number;
  notes: AnniversaryNote[];
}

/** Ngày dương của ngày mất âm trong năm âm [lunarYear], theo nếp tháng nhuận. */
export function deathAnniversaryDate(
  lunarDay: number,
  lunarMonth: number,
  isLeap: boolean,
  lunarYear: number,
  leapRule: AnniversaryLeapRule,
): { solar: SolarDateParts; notes: AnniversaryNote[] } {
  const useLeap =
    isLeap &&
    leapRule === 'leap' &&
    lunarYearHasLeapMonth(lunarYear, lunarMonth);
  const notes: AnniversaryNote[] = [];
  if (isLeap) notes.push(useLeap ? 'leapThisYear' : 'leapAsRegular');
  const exact = lunarToSolar(lunarDay, lunarMonth, lunarYear, useLeap);
  if (exact !== null) return { solar: exact, notes };
  if (lunarDay === 30) notes.push('shortMonth');
  return {
    solar: lunarToSolarSafe({
      day: lunarDay,
      month: lunarMonth,
      year: lunarYear,
      isLeap: useLeap,
    }),
    notes,
  };
}

function shiftSolar(s: SolarDateParts, days: number): SolarDateParts {
  return jdToDate(jdFromDate(s.day, s.month, s.year) + days);
}

/** Các ngày nhà cúng cho lần giỗ năm âm [lunarYear], ngày sớm trước. */
export function anniversaryOccurrences(
  lunarDay: number,
  lunarMonth: number,
  isLeap: boolean,
  lunarYear: number,
  custom: AnniversaryCustom = DEFAULT_ANNIVERSARY_CUSTOM,
): AnniversaryOccurrence[] {
  const main = deathAnniversaryDate(
    lunarDay,
    lunarMonth,
    isLeap,
    lunarYear,
    custom.leapRule,
  );
  const tienThuong: AnniversaryOccurrence = {
    kind: 'tienThuong',
    solar: shiftSolar(main.solar, -1),
    lunarYear,
    notes: main.notes,
  };
  const chinhKy: AnniversaryOccurrence = {
    kind: 'chinhKy',
    solar: main.solar,
    lunarYear,
    notes: main.notes,
  };
  switch (custom.observe) {
    case 'dayBefore':
      return [tienThuong];
    case 'both':
      return [tienThuong, chinhKy];
    default:
      return [chinhKy];
  }
}

/**
 * Các ngày cúng của lần giỗ kế tiếp tính từ [refDateVn]: lần giỗ còn ít nhất
 * một ngày cúng từ hôm nay trở đi.
 */
export function nextAnniversaryOccurrences(
  lunarDay: number,
  lunarMonth: number,
  isLeap: boolean,
  refDateVn: SolarDateParts,
  custom: AnniversaryCustom = DEFAULT_ANNIVERSARY_CUSTOM,
): AnniversaryOccurrence[] {
  const refLunar = solarToLunar(
    refDateVn.day,
    refDateVn.month,
    refDateVn.year,
  );
  const refJd = jdFromDate(refDateVn.day, refDateVn.month, refDateVn.year);
  const thisYear = anniversaryOccurrences(
    lunarDay,
    lunarMonth,
    isLeap,
    refLunar.year,
    custom,
  );
  const last = thisYear[thisYear.length - 1].solar;
  if (jdFromDate(last.day, last.month, last.year) >= refJd) return thisYear;
  return anniversaryOccurrences(
    lunarDay,
    lunarMonth,
    isLeap,
    refLunar.year + 1,
    custom,
  );
}

/**
 * Số ngày còn lại từ [refDateVn] tới lần giỗ kế tiếp (hoặc 0 nếu đúng hôm nay).
 */
export function daysUntilLunarAnniversary(
  lunarDay: number,
  lunarMonth: number,
  isLeap: boolean,
  refDateVn: SolarDateParts,
): number {
  const refLunar = solarToLunar(
    refDateVn.day,
    refDateVn.month,
    refDateVn.year,
  );
  const refJd = jdFromDate(refDateVn.day, refDateVn.month, refDateVn.year);

  const thisYearSolar = lunarToSolarSafe({
    day: lunarDay,
    month: lunarMonth,
    year: refLunar.year,
    isLeap,
  });
  const thisYearJd = jdFromDate(
    thisYearSolar.day,
    thisYearSolar.month,
    thisYearSolar.year,
  );
  if (thisYearJd >= refJd) {
    return thisYearJd - refJd;
  }

  const nextYearSolar = lunarToSolarSafe({
    day: lunarDay,
    month: lunarMonth,
    year: refLunar.year + 1,
    isLeap,
  });
  const nextYearJd = jdFromDate(
    nextYearSolar.day,
    nextYearSolar.month,
    nextYearSolar.year,
  );
  return nextYearJd - refJd;
}

/**
 * Đọc chuỗi ngày 'dd/mm/yyyy' hoặc 'd/m/yyyy' của VehicleRecord / CustomCalendarEvent.
 * Trả về null nếu rỗng hoặc ngày dương lịch không hợp lệ (ví dụ '31/02/2026').
 */
export function parseVnDate(raw: string): SolarDateParts | null {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  const match = /^(\d{1,2})\/(\d{1,2})\/(\d{4})$/.exec(trimmed);
  if (!match) return null;

  const day = Number.parseInt(match[1], 10);
  const month = Number.parseInt(match[2], 10);
  const year = Number.parseInt(match[3], 10);
  if (year < 1000 || month < 1 || month > 12 || day < 1 || day > 31) {
    return null;
  }

  const probe = new Date(Date.UTC(year, month - 1, day));
  if (
    probe.getUTCFullYear() !== year ||
    probe.getUTCMonth() + 1 !== month ||
    probe.getUTCDate() !== day
  ) {
    return null;
  }
  return { day, month, year };
}

/**
 * Tách ngày/tháng/năm, chuỗi yyyy-mm-dd và phút trong ngày theo múi giờ Việt Nam (UTC+7),
 * bất kể múi giờ máy đang chạy hàm.
 */
export function toVnDateComponents(date: Date): VnDateComponents {
  const vn = new Date(date.getTime() + VN_OFFSET_MS);
  const year = vn.getUTCFullYear();
  const month = vn.getUTCMonth() + 1;
  const day = vn.getUTCDate();
  const isoDate = `${year}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
  const minutesOfDay = vn.getUTCHours() * 60 + vn.getUTCMinutes();
  return { day, month, year, isoDate, minutesOfDay };
}
