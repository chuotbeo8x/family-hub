import { solarToLunar, lunarToSolar, getNextDeathAnniversarySolar } from '../../src/utils/lunar-calendar';

describe('Lunar Calendar Engine (Ho Ngoc Duc Algorithm - GMT+7)', () => {
  it('correctly converts Solar Date to Lunar Date for Tet Nguyen Dan 2024 (2024-02-10 -> 2024-01-01)', () => {
    const lunar = solarToLunar({ day: 10, month: 2, year: 2024 });
    expect(lunar).toEqual({ day: 1, month: 1, year: 2024, leap: false });
  });

  it('correctly converts Solar Date to Lunar Date for Mid-Autumn Festival 2024 (2024-09-17 -> 2024-08-15)', () => {
    const lunar = solarToLunar({ day: 17, month: 9, year: 2024 });
    expect(lunar).toEqual({ day: 15, month: 8, year: 2024, leap: false });
  });

  it('correctly converts Lunar Date to Solar Date for Tet 2025 (2025-01-01 Lunar -> 2025-01-29 Solar)', () => {
    const solar = lunarToSolar({ day: 1, month: 1, year: 2025, leap: false });
    expect(solar).toEqual({ day: 29, month: 1, year: 2025 });
  });

  it('correctly calculates next solar date for Death Anniversary (15th day of 8th Lunar Month in 2026)', () => {
    // 15/08 Âm lịch năm 2026 -> 25/09/2026 Dương lịch
    const nextSolar = getNextDeathAnniversarySolar(15, 8, false, 2026);
    expect(nextSolar.year).toBe(2026);
    expect(nextSolar.month).toBe(9);
    expect(nextSolar.day).toBe(25);
  });
});
