// Giới hạn số lần gọi theo địa chỉ mạng của máy gọi, cho các hàm gọi được
// khi chưa đăng nhập. Một cách làm chung: mỗi máy một dòng trong
// `rateLimits`, đếm trong một khung giờ. Chỉ lưu mã băm, không lưu địa chỉ.
import { createHash } from 'node:crypto';
import type { Firestore } from 'firebase-admin/firestore';
import type { MessageKey } from './messages';
import { userError } from './user_errors';

export const RATE_LIMITS = 'rateLimits';

/**
 * Khoá đếm cho [scope] theo địa chỉ mạng (lấy địa chỉ đầu trong
 * x-forwarded-for). Không biết địa chỉ thì trả rỗng và bỏ qua giới hạn.
 */
export function callerRateKey(scope: string, rawRequest: unknown): string {
  const req = (rawRequest ?? {}) as {
    ip?: unknown;
    headers?: Record<string, unknown>;
  };
  const forwarded = req.headers?.['x-forwarded-for'];
  const first =
    typeof forwarded === 'string'
      ? forwarded.split(',')[0]?.trim() ?? ''
      : Array.isArray(forwarded) && typeof forwarded[0] === 'string'
        ? forwarded[0].split(',')[0]?.trim() ?? ''
        : '';
  const ip = first.length > 0 ? first : typeof req.ip === 'string' ? req.ip.trim() : '';
  if (ip.length === 0) return '';
  const hash = createHash('sha256').update(`${scope}|${ip}`).digest('hex');
  return `${scope}_${hash.slice(0, 40)}`;
}

/**
 * Khoá đếm cho [scope] theo tài khoản, dùng cho hàm cần đăng nhập. Chỉ lưu
 * mã băm của mã tài khoản. Không có tài khoản thì trả rỗng.
 */
export function uidRateKey(scope: string, uid: string): string {
  if (uid.length === 0) return '';
  const hash = createHash('sha256').update(`${scope}|uid|${uid}`).digest('hex');
  return `${scope}_u${hash.slice(0, 40)}`;
}

export interface RateWindow {
  /** Số lần tối đa trong một khung. */
  max: number;
  /** Độ dài khung, tính bằng mili giây. */
  windowMs: number;
  /** Khoá câu báo khi vượt giới hạn (messages.ts). */
  messageKey: MessageKey;
}

interface RateDoc {
  fails: number;
  windowStartMs: number;
}

function readRate(
  data: Record<string, unknown> | undefined,
  nowMs: number,
  windowMs: number,
): RateDoc {
  const fails = typeof data?.fails === 'number' ? data.fails : 0;
  const start = typeof data?.windowStartMs === 'number' ? data.windowStartMs : 0;
  if (nowMs - start >= windowMs) return { fails: 0, windowStartMs: nowMs };
  return { fails, windowStartMs: start };
}

/** Báo lỗi nếu [key] đã dùng hết lượt trong khung hiện tại (không đếm thêm). */
export async function assertUnderRateLimit(
  db: Firestore,
  key: string,
  limit: RateWindow,
  nowMs: number,
): Promise<void> {
  if (key.length === 0) return;
  const snap = await db.doc(`${RATE_LIMITS}/${key}`).get();
  const rate = readRate(snap.data(), nowMs, limit.windowMs);
  if (rate.fails >= limit.max) {
    throw userError('resource-exhausted', limit.messageKey);
  }
}

/** Đếm thêm một lần cho [key]. */
export async function recordRateHit(
  db: Firestore,
  key: string,
  limit: RateWindow,
  nowMs: number,
): Promise<void> {
  if (key.length === 0) return;
  const ref = db.doc(`${RATE_LIMITS}/${key}`);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const rate = readRate(snap.data(), nowMs, limit.windowMs);
    tx.set(ref, {
      fails: rate.fails + 1,
      windowStartMs: rate.windowStartMs,
      // Cho chính sách TTL của Firestore tự dọn (nếu đã bật).
      expireAt: new Date(rate.windowStartMs + limit.windowMs),
    });
  });
}

/** Kiểm và đếm luôn trong một lần: dùng cho hàm mà mỗi lần gọi đều tính. */
export async function takeRateSlot(
  db: Firestore,
  key: string,
  limit: RateWindow,
  nowMs: number,
): Promise<void> {
  if (key.length === 0) return;
  const ref = db.doc(`${RATE_LIMITS}/${key}`);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const rate = readRate(snap.data(), nowMs, limit.windowMs);
    if (rate.fails >= limit.max) {
      throw userError('resource-exhausted', limit.messageKey);
    }
    tx.set(ref, {
      fails: rate.fails + 1,
      windowStartMs: rate.windowStartMs,
      expireAt: new Date(rate.windowStartMs + limit.windowMs),
    });
  });
}
