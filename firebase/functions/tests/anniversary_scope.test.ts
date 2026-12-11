import { describe, expect, test } from 'vitest';
import {
  directLineIds,
  isAnniversaryInScopeFor,
  parseAnniversaryScope,
  treePersonFromDoc,
  type TreePerson,
} from '../src/anniversary_scope';
import {
  deviceMinutesOfDay,
  quietHoursEndAt,
  shouldSuppressByQuietHours,
} from '../src/fcm';

// Cây mẫu:
// to (đời 1) ── ong (2, chi A) ── bo (3, A) ── toi (4, A)
//            │                 └─ chu (3, A)
//            └─ ong2 (2, chi B) ── bac (3, B)
function tree(): Map<string, TreePerson> {
  const rows: Array<[string, string | null, number, string]> = [
    ['to', null, 1, ''],
    ['ong', 'to', 2, 'A'],
    ['ong2', 'to', 2, 'B'],
    ['bo', 'ong', 3, 'A'],
    ['chu', 'ong', 3, 'A'],
    ['bac', 'ong2', 3, 'B'],
    ['toi', 'bo', 4, 'A'],
    ['anh_ho', 'chu', 4, 'A'],
  ];
  return new Map(
    rows.map(([id, parentId, generation, branch]) => [
      id,
      { id, parentId, generation, branch },
    ]),
  );
}

describe('Phạm vi nhắc giỗ', () => {
  test('nhánh trực hệ: tổ tiên, anh chị em của tổ tiên và Giỗ Tổ', () => {
    const ids = directLineIds('toi', tree());
    expect([...ids].sort()).toEqual(['bo', 'chu', 'ong', 'ong2', 'to'].sort());
    expect(ids.has('bac')).toBe(false);
    expect(ids.has('anh_ho')).toBe(false);
  });

  test('phạm vi 1 chỉ nhắc nhánh trực hệ; 2 thêm cả chi; 3 cả họ', () => {
    const t = tree();
    expect(isAnniversaryInScopeFor(1, 'bo', 'toi', t)).toBe(true);
    expect(isAnniversaryInScopeFor(1, 'to', 'toi', t)).toBe(true);
    expect(isAnniversaryInScopeFor(1, 'bac', 'toi', t)).toBe(false);
    expect(isAnniversaryInScopeFor(1, 'anh_ho', 'toi', t)).toBe(false);
    expect(isAnniversaryInScopeFor(2, 'anh_ho', 'toi', t)).toBe(true);
    expect(isAnniversaryInScopeFor(2, 'bac', 'toi', t)).toBe(false);
    expect(isAnniversaryInScopeFor(3, 'bac', 'toi', t)).toBe(true);
  });

  test('tài khoản chưa gắn với người trên cây thì vẫn được nhắc', () => {
    expect(isAnniversaryInScopeFor(1, 'bac', null, tree())).toBe(true);
    expect(isAnniversaryInScopeFor(1, 'bac', 'khong_co', tree())).toBe(true);
  });

  test('đọc phạm vi và bản ghi cây sai kiểu thì dùng mặc định', () => {
    expect(parseAnniversaryScope(undefined)).toBe(1);
    expect(parseAnniversaryScope('3')).toBe(1);
    expect(parseAnniversaryScope(9)).toBe(1);
    expect(parseAnniversaryScope(2)).toBe(2);
    const p = treePersonFromDoc('x', { parentId: '  ', generation: 'hai' });
    expect(p).toEqual({
      id: 'x',
      parentId: null,
      generation: Number.MAX_SAFE_INTEGER,
      branch: '',
    });
  });
});

describe('Giờ yên lặng theo giờ của máy', () => {
  // 00:30 UTC = 07:30 Việt Nam = 01:30 ở Đức (UTC+1) = 16:30 hôm trước ở California (UTC-8).
  const now = new Date('2026-12-03T00:30:00.000Z');
  const quiet = {
    quietHoursEnabled: true,
    quietStart: '22:00',
    quietEnd: '06:30',
  };

  test('máy không gửi lệch múi giờ thì dùng giờ Việt Nam như trước', () => {
    expect(deviceMinutesOfDay(quiet, now)).toBe(7 * 60 + 30);
    expect(shouldSuppressByQuietHours(quiet, deviceMinutesOfDay(quiet, now))).toBe(false);
  });

  test('máy ở Đức đang 01:30 đêm thì yên lặng, hẹn gửi lúc 06:31 giờ Đức', () => {
    const de = { ...quiet, timezoneOffsetMinutes: 60 };
    expect(deviceMinutesOfDay(de, now)).toBe(90);
    expect(shouldSuppressByQuietHours(de, deviceMinutesOfDay(de, now))).toBe(true);
    expect(quietHoursEndAt(de, now).toISOString()).toBe('2026-12-03T05:31:00.000Z');
  });

  test('máy ở California đang 16:30 thì gửi ngay', () => {
    const ca = { ...quiet, timezoneOffsetMinutes: -480 };
    expect(deviceMinutesOfDay(ca, now)).toBe(16 * 60 + 30);
    expect(shouldSuppressByQuietHours(ca, deviceMinutesOfDay(ca, now))).toBe(false);
  });

  test('lệch múi giờ vô lý thì bỏ qua', () => {
    const bad = { ...quiet, timezoneOffsetMinutes: 5000 };
    expect(deviceMinutesOfDay(bad, now)).toBe(7 * 60 + 30);
  });
});
