// Đăng nhập bản web bằng cách quét QR từ app trên điện thoại.
//
// 1. Web gọi startWebLogin: nhận số hiệu phiên (in vào QR) và một chuỗi bí
//    mật chỉ trình duyệt giữ. Máy chủ chỉ lưu mã băm của chuỗi bí mật.
// 2. App (đã đăng nhập) quét QR, gọi peekWebLogin để xem máy nào đang xin
//    vào, người dùng đồng ý thì gọi approveWebLogin.
// 3. Web hỏi claimWebLogin (kèm chuỗi bí mật) vài giây một lần. Đã được
//    đồng ý thì máy chủ trả vé đăng nhập cho đúng tài khoản đã quét, rồi
//    xoá phiên: mỗi QR chỉ dùng được một lần.
//
// Bản web không có đăng ký: tài khoản chỉ đến từ app.
import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';
import { ensureDefaultApp } from './firebase_app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, type Firestore } from 'firebase-admin/firestore';
import { onCall } from 'firebase-functions/v2/https';
import { inUserLang, userError } from './user_errors';
import { callerRateKey, takeRateSlot, type RateWindow } from './rate_limit';

/** QR sống bao lâu nếu chưa ai quét. */
export const WEB_LOGIN_TTL_MS = 2 * 60 * 1000;
/** Sau khi app đồng ý, web còn bao lâu để nhận vé. */
export const WEB_LOGIN_CLAIM_MS = 60 * 1000;

const COLLECTION = 'webLogins';

/**
 * Hàm tạo QR gọi được khi chưa đăng nhập, nên mỗi máy chỉ tạo được bấy
 * nhiêu QR trong 10 phút. Trang web làm mới QR 2 phút một lần, nên để
 * trang mở cả 10 phút cũng chỉ tốn khoảng 5 lượt.
 */
export const WEB_LOGIN_START_LIMIT: RateWindow = {
  max: 20,
  windowMs: 10 * 60 * 1000,
  messageKey: 'webQrTooMany',
};

export interface TokenMinter {
  createCustomToken(uid: string, claims?: Record<string, unknown>): Promise<string>;
}

export type WebLoginStatus =
  | 'pending'
  | 'approved'
  | 'expired'
  | 'notFound';

export interface StartWebLoginResult {
  id: string;
  secret: string;
  expiresAtMs: number;
}

export interface PeekWebLoginResult {
  status: WebLoginStatus;
  device?: string;
}

export interface ClaimWebLoginResult {
  status: WebLoginStatus;
  token?: string;
}

function hashSecret(secret: string): string {
  return createHash('sha256').update(secret).digest('hex');
}

function sameHash(a: string, b: string): boolean {
  const ba = Buffer.from(a, 'hex');
  const bb = Buffer.from(b, 'hex');
  return ba.length === bb.length && ba.length > 0 && timingSafeEqual(ba, bb);
}

function cleanId(raw: unknown): string {
  const id = typeof raw === 'string' ? raw.trim() : '';
  return /^[A-Za-z0-9_-]{16,64}$/.test(id) ? id : '';
}

/** Trình duyệt và hệ điều hành đọc từ user-agent; chuỗi rỗng khi không rõ. */
export function describeDeviceParts(userAgent: string): {
  browser: string;
  os: string;
} {
  const ua = userAgent || '';
  const browser = /Edg\//.test(ua)
    ? 'Edge'
    : /OPR\/|Opera/.test(ua)
      ? 'Opera'
      : /CocCoc|coc_coc/i.test(ua)
        ? 'Cốc Cốc'
        : /Firefox\//.test(ua)
          ? 'Firefox'
          : /Chrome\//.test(ua)
            ? 'Chrome'
            : /Safari\//.test(ua)
              ? 'Safari'
              : '';
  const os = /Windows/.test(ua)
    ? 'Windows'
    : /iPhone|iPad/.test(ua)
      ? 'iPhone/iPad'
      : /Mac OS X|Macintosh/.test(ua)
        ? 'Mac'
        : /Android/.test(ua)
          ? 'Android'
          : /Linux|X11/.test(ua)
            ? 'Linux'
            : '';
  return { browser, os };
}

/** Đổi user-agent thành câu dễ đọc: "Chrome trên Windows". */
export function describeDevice(userAgent: string): string {
  const { browser, os } = describeDeviceParts(userAgent);
  const name = browser || 'Trình duyệt';
  return os ? `${name} trên ${os}` : name;
}

export async function handleStartWebLogin(args: {
  db: Firestore;
  userAgent: string;
  /** Khoá đếm theo máy gọi (xem callerRateKey); rỗng thì không giới hạn. */
  rateKey?: string;
  nowMs?: number;
}): Promise<StartWebLoginResult> {
  const now = args.nowMs ?? Date.now();
  await takeRateSlot(args.db, args.rateKey ?? '', WEB_LOGIN_START_LIMIT, now);
  const id = randomBytes(18).toString('base64url');
  const secret = randomBytes(32).toString('base64url');
  const expiresAtMs = now + WEB_LOGIN_TTL_MS;
  await args.db.doc(`${COLLECTION}/${id}`).create({
    secretHash: hashSecret(secret),
    status: 'pending',
    device: describeDevice(args.userAgent).slice(0, 80),
    createdAtMs: now,
    expiresAtMs,
    // Cho chính sách TTL của Firestore tự dọn phiên bỏ dở.
    expireAt: new Date(expiresAtMs + WEB_LOGIN_CLAIM_MS),
  });
  return { id, secret, expiresAtMs };
}

export async function handlePeekWebLogin(args: {
  db: Firestore;
  uid: string | undefined;
  id: unknown;
  nowMs?: number;
}): Promise<PeekWebLoginResult> {
  if (!args.uid) {
    throw userError('unauthenticated', 'webSignInOnApp');
  }
  const id = cleanId(args.id);
  if (!id) return { status: 'notFound' };
  const snap = await args.db.doc(`${COLLECTION}/${id}`).get();
  if (!snap.exists) return { status: 'notFound' };
  const data = snap.data() ?? {};
  const now = args.nowMs ?? Date.now();
  if (data.status !== 'pending') return { status: 'notFound' };
  if (typeof data.expiresAtMs !== 'number' || data.expiresAtMs <= now) {
    return { status: 'expired' };
  }
  return { status: 'pending', device: String(data.device ?? '') };
}

export async function handleApproveWebLogin(args: {
  db: Firestore;
  uid: string | undefined;
  id: unknown;
  nowMs?: number;
}): Promise<{ status: WebLoginStatus }> {
  const uid = args.uid;
  if (!uid) {
    throw userError('unauthenticated', 'webSignInOnApp');
  }
  const id = cleanId(args.id);
  if (!id) return { status: 'notFound' };
  const ref = args.db.doc(`${COLLECTION}/${id}`);
  const now = args.nowMs ?? Date.now();
  return args.db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return { status: 'notFound' as const };
    const data = snap.data() ?? {};
    if (data.status !== 'pending') return { status: 'notFound' as const };
    if (typeof data.expiresAtMs !== 'number' || data.expiresAtMs <= now) {
      return { status: 'expired' as const };
    }
    tx.update(ref, {
      status: 'approved',
      uid,
      approvedAtMs: now,
      claimBeforeMs: now + WEB_LOGIN_CLAIM_MS,
    });
    return { status: 'approved' as const };
  });
}

export async function handleClaimWebLogin(args: {
  db: Firestore;
  minter: TokenMinter;
  id: unknown;
  secret: unknown;
  nowMs?: number;
}): Promise<ClaimWebLoginResult> {
  const id = cleanId(args.id);
  const secret = typeof args.secret === 'string' ? args.secret : '';
  if (!id || secret.length < 20) return { status: 'notFound' };
  const ref = args.db.doc(`${COLLECTION}/${id}`);
  const now = args.nowMs ?? Date.now();

  const outcome = await args.db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return { status: 'notFound' as const };
    const data = snap.data() ?? {};
    if (!sameHash(String(data.secretHash ?? ''), hashSecret(secret))) {
      return { status: 'notFound' as const };
    }
    if (data.status === 'approved') {
      if (typeof data.claimBeforeMs !== 'number' || data.claimBeforeMs <= now) {
        tx.delete(ref);
        return { status: 'expired' as const };
      }
      // Dùng một lần: nhận vé xong thì phiên biến mất.
      tx.delete(ref);
      return { status: 'approved' as const, uid: String(data.uid) };
    }
    if (typeof data.expiresAtMs !== 'number' || data.expiresAtMs <= now) {
      tx.delete(ref);
      return { status: 'expired' as const };
    }
    return { status: 'pending' as const };
  });

  if (outcome.status !== 'approved') return { status: outcome.status };
  const token = await args.minter.createCustomToken(outcome.uid, { webQr: true });
  return { status: 'approved', token };
}

function ensureApp(): void {
  ensureDefaultApp();
}

const opts = { region: 'asia-southeast1' } as const;

export const startWebLogin = onCall<unknown, Promise<StartWebLoginResult>>(
  opts,
  inUserLang(async (request) => {
    ensureApp();
    const ua = request.rawRequest?.headers?.['user-agent'];
    return handleStartWebLogin({
      db: getFirestore(),
      userAgent: typeof ua === 'string' ? ua : '',
      rateKey: callerRateKey('webLoginStart', request.rawRequest),
    });
  }),
);

export const peekWebLogin = onCall<{ id?: unknown }, Promise<PeekWebLoginResult>>(
  opts,
  inUserLang(async (request) => {
    ensureApp();
    return handlePeekWebLogin({
      db: getFirestore(),
      uid: request.auth?.uid,
      id: request.data?.id,
    });
  }),
);

export const approveWebLogin = onCall<
  { id?: unknown },
  Promise<{ status: WebLoginStatus }>
>(opts, inUserLang(async (request) => {
  ensureApp();
  return handleApproveWebLogin({
    db: getFirestore(),
    uid: request.auth?.uid,
    id: request.data?.id,
  });
}));

export const claimWebLogin = onCall<
  { id?: unknown; secret?: unknown },
  Promise<ClaimWebLoginResult>
>(opts, inUserLang(async (request) => {
  ensureApp();
  return handleClaimWebLogin({
    db: getFirestore(),
    minter: getAuth(),
    id: request.data?.id,
    secret: request.data?.secret,
  });
}));
