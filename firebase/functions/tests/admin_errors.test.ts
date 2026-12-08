import { HttpsError } from 'firebase-functions/v2/https';
import { describe, expect, test } from 'vitest';
import { toHttpsError } from '../src/admin';

describe('systemAdmin: lỗi lạ thành câu đọc được', () => {
  test('thiếu chỉ mục Firestore', () => {
    const e = toHttpsError(
      Object.assign(new Error('9 FAILED_PRECONDITION: The query requires an index.'), { code: 9 }),
      'search',
    );
    expect(e.code).toBe('failed-precondition');
    expect(e.message).toContain('chỉ mục');
  });

  test('lỗi khác: ghi tên lệnh và câu gốc', () => {
    const e = toHttpsError(new Error('boom'), 'overview');
    expect(e.code).toBe('internal');
    expect(e.message).toBe('Máy chủ lỗi ở lệnh overview: boom');
  });

  test('HttpsError giữ nguyên', () => {
    const orig = new HttpsError('not-found', 'Không có.');
    expect(toHttpsError(orig, 'x')).toBe(orig);
  });
});
