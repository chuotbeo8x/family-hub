/**
 * Lỗi Firestore "đã có" (ALREADY_EXISTS) khi `create()` một tài liệu đã tồn
 * tại. Dùng cho các dấu chống gửi trùng: lần chạy thứ hai gặp lỗi này thì
 * biết lần trước đã nhận việc.
 */
export function isAlreadyExistsError(err: unknown): boolean {
  if (!err || typeof err !== 'object') return false;
  const code = (err as { code?: unknown }).code;
  if (code === 6 || code === '6' || code === 'already-exists') {
    return true;
  }
  const msg = (err as { message?: unknown }).message;
  return typeof msg === 'string' && msg.includes('ALREADY_EXISTS');
}
