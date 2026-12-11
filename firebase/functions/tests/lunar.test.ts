import { readFileSync } from 'node:fs';
import { describe, expect, test } from 'vitest';
import {
  anniversaryOccurrences,
  daysUntilLunarAnniversary,
  deathAnniversaryDate,
  jdFromDate,
  lunarToSolar,
  lunarToSolarSafe,
  nextAnniversaryOccurrences,
  parseAnniversaryCustom,
  parseVnDate,
  solarToLunar,
  toVnDateComponents,
  type AnniversaryLeapRule,
  type AnniversaryObserve,
  type LunarDateParts,
} from '../src/lunar';

describe('lunar.ts', () => {
  test('đổi dương sang âm và âm sang dương khớp đúng các mốc chuẩn Việt Nam', () => {
    // Mùng 1 Tết Bính Ngọ 2026: 17/02/2026
    expect(solarToLunar(17, 2, 2026)).toEqual({
      day: 1,
      month: 1,
      year: 2026,
      isLeap: false,
    });
    expect(lunarToSolar(1, 1, 2026)).toEqual({ day: 17, month: 2, year: 2026 });

    // Các năm nhuận chuẩn Việt Nam: 2023 nhuận tháng 2, 2025 nhuận tháng 6
    expect(solarToLunar(22, 3, 2023)).toEqual({
      day: 1,
      month: 2,
      year: 2023,
      isLeap: true,
    });
    expect(lunarToSolar(10, 2, 2023, true)).toEqual({ day: 31, month: 3, year: 2023 });

    expect(solarToLunar(25, 7, 2025)).toEqual({
      day: 1,
      month: 6,
      year: 2025,
      isLeap: true,
    });
    expect(lunarToSolar(15, 6, 2025, true)).toEqual({ day: 8, month: 8, year: 2025 });

    // Đối chiếu chéo với kết quả từ mobile/lib/core/utils/lunar_calendar.dart
    const referencePairs: Array<{
      solar: [number, number, number];
      lunar: LunarDateParts;
    }> = [
      { solar: [16, 2, 2026], lunar: { day: 29, month: 12, year: 2025, isLeap: false } },
      { solar: [29, 1, 2025], lunar: { day: 1, month: 1, year: 2025, isLeap: false } },
      { solar: [10, 8, 2025], lunar: { day: 17, month: 6, year: 2025, isLeap: true } },
      { solar: [19, 4, 2023], lunar: { day: 29, month: 2, year: 2023, isLeap: true } },
      { solar: [23, 5, 2020], lunar: { day: 1, month: 4, year: 2020, isLeap: true } },
      { solar: [3, 12, 2026], lunar: { day: 25, month: 10, year: 2026, isLeap: false } },
      { solar: [6, 12, 2026], lunar: { day: 28, month: 10, year: 2026, isLeap: false } },
      { solar: [2, 9, 2026], lunar: { day: 21, month: 7, year: 2026, isLeap: false } },
      { solar: [30, 4, 1975], lunar: { day: 20, month: 3, year: 1975, isLeap: false } },
      { solar: [6, 2, 2027], lunar: { day: 1, month: 1, year: 2027, isLeap: false } },
      { solar: [15, 1, 2026], lunar: { day: 27, month: 11, year: 2025, isLeap: false } },
      { solar: [1, 1, 2026], lunar: { day: 13, month: 11, year: 2025, isLeap: false } },
      { solar: [25, 9, 2026], lunar: { day: 15, month: 8, year: 2026, isLeap: false } },
      { solar: [1, 1, 2000], lunar: { day: 25, month: 11, year: 1999, isLeap: false } },
      { solar: [19, 5, 2028], lunar: { day: 25, month: 4, year: 2028, isLeap: false } },
      { solar: [28, 6, 2028], lunar: { day: 6, month: 5, year: 2028, isLeap: true } },
    ];

    for (const { solar: [d, m, y], lunar } of referencePairs) {
      expect(solarToLunar(d, m, y)).toEqual(lunar);
      expect(lunarToSolar(lunar.day, lunar.month, lunar.year, lunar.isLeap)).toEqual({
        day: d,
        month: m,
        year: y,
      });
    }

    // Trường hợp lunarToSolar trả về null khi không tồn tại
    expect(lunarToSolar(15, 6, 2026, true)).toBeNull();
    expect(lunarToSolar(30, 12, 2025, false)).toBeNull();
    expect(lunarToSolar(0, 1, 2026)).toBeNull();
    expect(lunarToSolar(1, 13, 2026)).toBeNull();
    expect(lunarToSolar(31, 1, 2026)).toBeNull();
  });

  test('ngày 30 tháng thiếu và ngày giỗ tháng nhuận quy đổi an toàn không mất giỗ', () => {
    // Tháng Chạp năm 2025 chỉ có 29 ngày -> ngày 30 lùi về 29 (16/02/2026)
    const chap2025 = lunarToSolarSafe({ day: 30, month: 12, year: 2025, isLeap: false });
    expect(chap2025).toEqual({ day: 16, month: 2, year: 2026 });
    expect(solarToLunar(chap2025.day, chap2025.month, chap2025.year)).toEqual({
      day: 29,
      month: 12,
      year: 2025,
      isLeap: false,
    });

    // Kiểm tra mọi tháng 2024..2030: ngày 30 luôn giữ đúng tháng và lùi về 29 nếu thiếu
    for (let y = 2024; y <= 2030; y++) {
      for (let m = 1; m <= 12; m++) {
        const s = lunarToSolarSafe({ day: 30, month: m, year: y, isLeap: false });
        const back = solarToLunar(s.day, s.month, s.year);
        expect(back.month).toBe(m);
        expect(back.year).toBe(y);
        expect(back.day).toBeGreaterThanOrEqual(29);
      }
    }

    // Giỗ tháng nhuận: giữ tháng nhuận nếu năm đích có đúng tháng nhuận đó, lùi về tháng thường nếu không có
    expect(lunarToSolarSafe({ day: 15, month: 6, year: 2025, isLeap: true })).toEqual({
      day: 8,
      month: 8,
      year: 2025,
    });
    const nonLeap2026 = lunarToSolarSafe({ day: 15, month: 6, year: 2026, isLeap: true });
    expect(nonLeap2026).toEqual({ day: 28, month: 7, year: 2026 });
    expect(solarToLunar(nonLeap2026.day, nonLeap2026.month, nonLeap2026.year)).toEqual({
      day: 15,
      month: 6,
      year: 2026,
      isLeap: false,
    });

    // Năm có tháng nhuận khác (2025 nhuận tháng 6), giỗ tháng 2 nhuận lùi về tháng 2 thường
    const febLeapIn2025 = lunarToSolarSafe({ day: 10, month: 2, year: 2025, isLeap: true });
    expect(solarToLunar(febLeapIn2025.day, febLeapIn2025.month, febLeapIn2025.year)).toEqual({
      day: 10,
      month: 2,
      year: 2025,
      isLeap: false,
    });
  });

  test('daysUntilLunarAnniversary tính đúng số ngày còn lại khi qua Tết và đúng ngày giỗ', () => {
    // Trùng đúng ngày âm
    expect(daysUntilLunarAnniversary(1, 1, false, { day: 17, month: 2, year: 2026 })).toBe(0);
    expect(daysUntilLunarAnniversary(25, 10, false, { day: 3, month: 12, year: 2026 })).toBe(0);

    // Còn 3 ngày vắt qua tháng 12 âm lịch sang tháng 1 (27/12/2025 -> 1/1/2026)
    expect(daysUntilLunarAnniversary(1, 1, false, { day: 14, month: 2, year: 2026 })).toBe(3);

    // Còn 3 ngày trong năm (22/10 -> 25/10 âm 2026)
    expect(daysUntilLunarAnniversary(25, 10, false, { day: 30, month: 11, year: 2026 })).toBe(3);

    // Ngày giỗ 30 Chạp vào năm thiếu 29 ngày (13/02/2026 -> 16/02/2026 = 29/12/2025)
    expect(daysUntilLunarAnniversary(30, 12, false, { day: 13, month: 2, year: 2026 })).toBe(3);
    expect(daysUntilLunarAnniversary(30, 12, false, { day: 16, month: 2, year: 2026 })).toBe(0);

    // Đã qua trong năm âm lịch hiện tại -> chuyển sang năm âm lịch tiếp theo (06/02/2027)
    expect(daysUntilLunarAnniversary(1, 1, false, { day: 18, month: 2, year: 2026 })).toBe(353);

    // Đầu tháng 1 dương lịch (02/01/2026 = 14/11/2025 âm) -> 15/11/2025 âm (03/01/2026)
    expect(daysUntilLunarAnniversary(15, 11, false, { day: 2, month: 1, year: 2026 })).toBe(1);

    // Giỗ tháng nhuận (15/6 nhuận): năm 2025 vào 08/08/2025, năm 2026 lùi về 28/07/2026
    expect(daysUntilLunarAnniversary(15, 6, true, { day: 5, month: 8, year: 2025 })).toBe(3);
    expect(daysUntilLunarAnniversary(15, 6, true, { day: 25, month: 7, year: 2026 })).toBe(3);
  });

  test('parseVnDate đọc chuẩn dd/mm/yyyy của xe và bỏ qua chuỗi sai hoặc rỗng', () => {
    expect(parseVnDate('05/12/2026')).toEqual({ day: 5, month: 12, year: 2026 });
    expect(parseVnDate('5/2/2026')).toEqual({ day: 5, month: 2, year: 2026 });
    expect(parseVnDate(' 29/02/2024 ')).toEqual({ day: 29, month: 2, year: 2024 });

    expect(parseVnDate('')).toBeNull();
    expect(parseVnDate('   ')).toBeNull();
    expect(parseVnDate('31/02/2026')).toBeNull();
    expect(parseVnDate('29/02/2025')).toBeNull();
    expect(parseVnDate('31/04/2026')).toBeNull();
    expect(parseVnDate('00/05/2026')).toBeNull();
    expect(parseVnDate('2026-12-05')).toBeNull();
    expect(parseVnDate('05/12/26')).toBeNull();
    expect(parseVnDate('Không cần')).toBeNull();

    // Kiểm tra toVnDateComponents theo UTC+7 bất kể múi giờ máy chạy
    expect(toVnDateComponents(new Date('2026-12-05T18:30:00.000Z'))).toEqual({
      day: 6,
      month: 12,
      year: 2026,
      isoDate: '2026-12-06',
      minutesOfDay: 90,
    });
    expect(toVnDateComponents(new Date('2026-12-05T00:30:00.000Z'))).toEqual({
      day: 5,
      month: 12,
      year: 2026,
      isoDate: '2026-12-05',
      minutesOfDay: 450,
    });
    expect(toVnDateComponents(new Date('2026-12-31T17:00:00.000Z'))).toEqual({
      day: 1,
      month: 1,
      year: 2027,
      isoDate: '2027-01-01',
      minutesOfDay: 0,
    });
  });
});

interface SharedSafeCase {
  lunarDay: number;
  lunarMonth: number;
  leap: boolean;
  lunarYear: number;
  solar: string;
}

describe('bộ ví dụ chung với app (test-fixtures/lunar_anniversary_cases.json)', () => {
  const shared = JSON.parse(
    readFileSync(
      new URL('../../../test-fixtures/lunar_anniversary_cases.json', import.meta.url),
      'utf8',
    ),
  ) as { safe: SharedSafeCase[] };

  test('ngày giỗ theo năm âm khớp với app', () => {
    expect(shared.safe.length).toBeGreaterThan(0);
    for (const c of shared.safe) {
      const s = lunarToSolarSafe({
        day: c.lunarDay,
        month: c.lunarMonth,
        year: c.lunarYear,
        isLeap: c.leap,
      });
      const got = `${String(s.day).padStart(2, '0')}/${String(s.month).padStart(2, '0')}/${s.year}`;
      expect(got, JSON.stringify(c)).toBe(c.solar);
    }
  });
});

interface SharedOccurrence {
  kind: string;
  solar: string;
  lunarYear: number;
  notes: string[];
}

interface SharedCustomCase {
  lunarDay: number;
  lunarMonth: number;
  leap: boolean;
  lunarYear?: number;
  ref?: string;
  leapRule: AnniversaryLeapRule;
  observe: AnniversaryObserve;
  occurrences: SharedOccurrence[];
}

const fmtSolar = (s: { day: number; month: number; year: number }) =>
  `${String(s.day).padStart(2, '0')}/${String(s.month).padStart(2, '0')}/${s.year}`;

describe('nếp giỗ của họ: bộ ví dụ chung với app (DEC-036)', () => {
  const shared = JSON.parse(
    readFileSync(
      new URL('../../../test-fixtures/lunar_anniversary_cases.json', import.meta.url),
      'utf8',
    ),
  ) as { custom: SharedCustomCase[]; next: SharedCustomCase[] };
  const asShared = (o: ReturnType<typeof anniversaryOccurrences>) =>
    o.map((x) => ({
      kind: x.kind,
      solar: fmtSolar(x.solar),
      lunarYear: x.lunarYear,
      notes: x.notes,
    }));

  test('các ngày cúng theo năm âm khớp với app', () => {
    expect(shared.custom.length).toBeGreaterThan(0);
    for (const c of shared.custom) {
      const got = anniversaryOccurrences(
        c.lunarDay,
        c.lunarMonth,
        c.leap,
        c.lunarYear!,
        { leapRule: c.leapRule, observe: c.observe },
      );
      expect(asShared(got), JSON.stringify(c)).toEqual(c.occurrences);
    }
  });

  test('lần giỗ kế tiếp từ một ngày khớp với app', () => {
    expect(shared.next.length).toBeGreaterThan(0);
    for (const c of shared.next) {
      const [day, month, year] = c.ref!.split('/').map(Number);
      const got = nextAnniversaryOccurrences(
        c.lunarDay,
        c.lunarMonth,
        c.leap,
        { day, month, year },
        { leapRule: c.leapRule, observe: c.observe },
      );
      expect(asShared(got), JSON.stringify(c)).toEqual(c.occurrences);
    }
  });

  test('đọc nếp từ cài đặt: thiếu hoặc lạ thì dùng mặc định', () => {
    expect(parseAnniversaryCustom({})).toEqual({
      leapRule: 'regular',
      observe: 'exact',
    });
    expect(
      parseAnniversaryCustom({
        anniversaryLeapRule: 'leap',
        anniversaryObserve: 'both',
      }),
    ).toEqual({ leapRule: 'leap', observe: 'both' });
    expect(
      parseAnniversaryCustom({
        anniversaryLeapRule: 'sau',
        anniversaryObserve: 'dayAfter',
      }),
    ).toEqual({ leapRule: 'regular', observe: 'exact' });
  });
});

describe('giỗ không bao giờ rơi sau ngày mất', () => {
  // Phong tục: giỗ làm đúng ngày hoặc sớm hơn, không ai làm sau ngày giỗ.
  // Quét mọi tháng của các năm 1950–2100: ngày tính ra phải cùng tháng âm,
  // không sang tháng nhuận khi người mất tháng thường, và không muộn hơn
  // ngày mất (chỉ được lùi 30 về 29 khi tháng thiếu).
  test('quét 1950–2100, ngày 1, 15, 29, 30, tháng thường và tháng nhuận', () => {
    const problems: string[] = [];
    for (let year = 1950; year <= 2100; year++) {
      for (let month = 1; month <= 12; month++) {
        for (const day of [1, 15, 29, 30]) {
          for (const isLeap of [false, true]) {
            const s = lunarToSolarSafe({ day, month, year, isLeap });
            const back = solarToLunar(s.day, s.month, s.year);
            const ok =
              back.year === year &&
              back.month === month &&
              (back.day === day || (day === 30 && back.day === 29)) &&
              (!back.isLeap || isLeap);
            if (!ok) {
              problems.push(
                `${day}/${month}${isLeap ? ' nhuận' : ''}/${year} → ${back.day}/${back.month}${back.isLeap ? ' nhuận' : ''}/${back.year}`,
              );
            }
          }
        }
      }
    }
    expect(problems).toEqual([]);
  });

  test('quét 1950–2100 với mọi nếp giỗ: không ngày cúng nào sau ngày mất', () => {
    const problems: string[] = [];
    const rules: AnniversaryLeapRule[] = ['regular', 'leap'];
    const observes: AnniversaryObserve[] = ['exact', 'dayBefore', 'both'];
    for (let year = 1950; year <= 2100; year++) {
      for (let month = 1; month <= 12; month++) {
        for (const day of [1, 15, 29, 30]) {
          for (const isLeap of [false, true]) {
            for (const leapRule of rules) {
              const main = deathAnniversaryDate(day, month, isLeap, year, leapRule);
              const back = solarToLunar(main.solar.day, main.solar.month, main.solar.year);
              const mainJd = jdFromDate(main.solar.day, main.solar.month, main.solar.year);
              const mainOk =
                back.year === year &&
                back.month === month &&
                (back.day === day || (day === 30 && back.day === 29)) &&
                (!back.isLeap || (isLeap && leapRule === 'leap'));
              if (!mainOk) {
                problems.push(`${day}/${month}${isLeap ? 'n' : ''}/${year} ${leapRule}`);
              }
              for (const observe of observes) {
                for (const o of anniversaryOccurrences(day, month, isLeap, year, {
                  leapRule,
                  observe,
                })) {
                  const jd = jdFromDate(o.solar.day, o.solar.month, o.solar.year);
                  const want = o.kind === 'tienThuong' ? mainJd - 1 : mainJd;
                  if (jd !== want) {
                    problems.push(
                      `${day}/${month}${isLeap ? 'n' : ''}/${year} ${leapRule} ${observe} ${o.kind}`,
                    );
                  }
                }
              }
            }
          }
        }
      }
    }
    expect(problems).toEqual([]);
  });
});
