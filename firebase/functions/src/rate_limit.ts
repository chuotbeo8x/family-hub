// Giới hạn số lần gọi theo địa chỉ mạng của máy gọi, cho các hàm gọi được
// khi chưa đăng nhập. Một cách làm chung: mỗi máy một dòng trong
// `rateLimits`, đếm trong một khung giờ. Chỉ lưu mã băm, không lưu địa chỉ.
import { createHash } from 'node:crypto';
import type { Firestore } from 'firebase-admin/firestore';
import type { MessageKey } from './messages';
import { userError } from './user_errors';

export const RATE_LIMITS = 'rateLimits';

function isPrivateIp(rawIp: string): boolean {
  let ip = rawIp.trim().toLowerCase();
  if (ip.length === 0) return true;
  if (ip.startsWith('::ffff:')) {
    ip = ip.slice(7);
  }
  const v4 = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(ip);
  if (v4) {
    const a = Number(v4[1]);
    const b = Number(v4[2]);
    if (a === 10 || a === 127 || a === 0) return true;
    if (a === 169 && b === 254) return true;
    if (a === 172 && b >= 16 && b <= 31) return true;
    if (a === 192 && b === 168) return true;
    if (a === 100 && b >= 64 && b <= 127) return true;
    return false;
  }
  return (
    ip === '::1' ||
    ip === '::' ||
    ip.startsWith('fe80:') ||
    /^f[cd][0-9a-f]{0,2}:/.test(ip)
  );
}

/**
 * Khoá đếm cho [scope] theo địa chỉ mạng (lấy địa chỉ công cộng ngoài cùng
 * bên phải trong x-forwarded-for, bỏ qua proxy nội bộ để chống giả XFF).
 * Không biết địa chỉ thì trả rỗng và bỏ qua giới hạn.
 */
export function callerRateKey(scope: string, rawRequest: unknown): string {
  const req = (rawRequest ?? {}) as {
    ip?: unknown;
    headers?: Record<string, unknown>;
  };
  const forwarded = req.headers?.['x-forwarded-for'];
  const rawParts =
    typeof forwarded === 'string'
      ? forwarded.split(',')
      : Array.isArray(forwarded)
        ? forwarded.flatMap((entry) =>
            typeof entry === 'string' ? entry.split(',') : [],
          )
        : [];
  const hops = rawParts.map((s) => s.trim()).filter((s) => s.length > 0);
  let ip = '';
  for (let i = hops.length - 1; i >= 0; i--) {
    if (!isPrivateIp(hops[i])) {
      ip = hops[i];
      break;
    }
  }
  if (ip.length === 0 && hops.length > 0) {
    ip = hops[hops.length - 1];
  }
  if (ip.length === 0 && typeof req.ip === 'string') {
    ip = req.ip.trim();
  }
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

/** Trả lại một lượt khi lượt gọi hợp lệ không phải đoán sai. */
export async function releaseRateSlot(
  db: Firestore,
  key: string,
  limit: RateWindow,
  nowMs: number,
): Promise<void> {
  if (key.length === 0) return;
  const ref = db.doc(`${RATE_LIMITS}/${key}`);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return;
    const data = snap.data();
    const start =
      typeof data?.windowStartMs === 'number' ? data.windowStartMs : 0;
    if (nowMs - start >= limit.windowMs) return;
    const fails = typeof data?.fails === 'number' ? data.fails : 0;
    if (fails <= 1) {
      tx.delete(ref);
      return;
    }
    tx.set(ref, {
      fails: fails - 1,
      windowStartMs: start,
      expireAt: new Date(start + limit.windowMs),
    });
  });
}
