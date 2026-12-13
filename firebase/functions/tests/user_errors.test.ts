import { HttpsError, type CallableRequest } from 'firebase-functions/v2/https';
import { describe, expect, it } from 'vitest';
import { inUserLang, langOfCall, userError } from '../src/user_errors';

function request<T>(data: T): CallableRequest<T> {
  return { data, rawRequest: {} } as unknown as CallableRequest<T>;
}

describe('câu báo lỗi theo ngôn ngữ người dùng', () => {
  it('mặc định là câu tiếng Việt', () => {
    const err = userError('unauthenticated', 'errSignInFirst');
    expect(err).toBeInstanceOf(HttpsError);
    expect(err.code).toBe('unauthenticated');
    expect(err.message).toBe('Cần đăng nhập trước khi thực hiện thao tác này.');
  });

  it('hàm bọc viết lại câu theo lang app gửi kèm, giữ mã và details', async () => {
    const handler = inUserLang(async (_req: CallableRequest<{ lang?: string }>) => {
      throw userError('failed-precondition', 'limitFamilyMembers', { limit: 8 }, {
        reason: 'limit',
        key: 'familyMembers',
        limit: 8,
      });
    });
    await expect(handler(request({ lang: 'en-US' }))).rejects.toMatchObject({
      code: 'failed-precondition',
      message: 'This family already has 8 people. Contact the Gia Ký team to allow more.',
      details: { reason: 'limit', key: 'familyMembers', limit: 8 },
    });
    await expect(handler(request({}))).rejects.toMatchObject({
      message: 'Nhà đã đủ 8 người. Liên hệ đội Gia Ký để mở thêm.',
    });
  });

  it('lỗi khác đi qua nguyên vẹn, kết quả đúng thì trả về như cũ', async () => {
    const boom = new HttpsError('internal', 'x');
    const failing = inUserLang(async () => {
      throw boom;
    });
    await expect(failing(request({ lang: 'en' }))).rejects.toBe(boom);
    const ok = inUserLang(async () => 42);
    await expect(ok(request(undefined))).resolves.toBe(42);
  });

  it('đọc lang an toàn với mọi kiểu dữ liệu gọi', () => {
    expect(langOfCall({ lang: 'en' })).toBe('en');
    expect(langOfCall({ lang: 7 })).toBe('vi');
    expect(langOfCall(null)).toBe('vi');
    expect(langOfCall('en')).toBe('vi');
  });
});
