// Máy đăng nhập web (DEC-039, docs/features/may-dang-nhap-web.md).
//
// Mỗi lần bản web đăng nhập (QR, Google, email) tạo một dòng trong
// `users/{uid}/webSessions/{id}` qua registerWebSession. Chủ tài khoản xem
// danh sách từ app và xoá dòng để đăng xuất máy đó: máy web đang mở thấy dòng
// của mình biến mất thì tự thoát. Trường `_at` là lần dùng gần nhất (bản web
// tự cập nhật tối đa mỗi giờ một lần).
//
// signOutAllWebSessions xoá mọi dòng và thu hồi mọi phiên của tài khoản (đẩy
// ra cả máy web đăng nhập trước khi có tính năng này), rồi trả vé để điện thoại
// đang dùng đăng nhập lại ngay.
import { randomBytes } from 'node:crypto';
import { ensureDefaultApp } from './firebase_app';
import { getAuth } from 'firebase-admin/auth';
import {
  Timestamp,
  getFirestore,
  type Firestore,
  type QueryDocumentSnapshot,
} from 'firebase-admin/firestore';
import { onCall } from 'firebase-functions/v2/https';
import { inUserLang, userError } from './user_errors';
import { describeDeviceParts } from './web_login';

/** Tối đa số máy web mỗi tài khoản; thêm máy thứ 21 thì máy cũ nhất thoát. */
export const MAX_WEB_SESSIONS = 20;
/** Máy web bỏ không quá lâu thì coi như đã thoát. */
export const WEB_SESSION_IDLE_MS = 30 * 24 * 60 * 60 * 1000;

export type WebSessionMethod = 'qr' | 'google' | 'email';
const METHODS = new Set<WebSessionMethod>(['qr', 'google', 'email']);

export interface SessionTokenAuth {
  createCustomToken(uid: string, claims?: Record<string, unknown>): Promise<string>;
  revokeRefreshTokens(uid: string): Promise<void>;
}

function sessionsPath(uid: string): string {
  return `users/${uid}/webSessions`;
}

function millisOf(raw: unknown): number {
  if (raw instanceof Timestamp) return (raw as Timestamp).toMillis();
  return 0;
}

function needUid(uid: string | undefined): string {
  if (!uid) {
    throw userError('unauthenticated', 'errSignInFirst');
  }
  return uid;
}

export async function handleRegisterWebSession(args: {
  db: Firestore;
  uid: string | undefined;
  method: unknown;
  userAgent: string;
  nowMs?: number;
}): Promise<{ sessionId: string }> {
  const uid = needUid(args.uid);
  const method = typeof args.method === 'string' ? args.method : '';
  if (!METHODS.has(method as WebSessionMethod)) {
    throw userError('invalid-argument', 'webBadMethod');
  }
  const now = args.nowMs ?? Date.now();
  const { browser, os } = describeDeviceParts(args.userAgent);
  const sessionId = randomBytes(15).toString('base64url');
  const at = Timestamp.fromMillis(now);
  const coll = args.db.collection(sessionsPath(uid));
  await coll.doc(sessionId).create({
    browser,
    os,
    method,
    createdAt: at,
    _at: at,
    _by: 'server',
  });
  await pruneWebSessions(args.db, uid, now, sessionId);
  return { sessionId };
}

/**
 * Bỏ dòng của máy đã lâu không dùng, rồi giữ tối đa [MAX_WEB_SESSIONS] dòng
 * (xoá dòng đăng nhập sớm nhất). Không bao giờ xoá dòng [keepId] vừa tạo.
 */
export async function pruneWebSessions(
  db: Firestore,
  uid: string,
  nowMs: number,
  keepId: string,
): Promise<void> {
  const snap = await db.collection(sessionsPath(uid)).get();
  const doomed: QueryDocumentSnapshot[] = [];
  const alive: QueryDocumentSnapshot[] = [];
  for (const doc of snap.docs) {
    if (doc.id === keepId) {
      alive.push(doc);
      continue;
    }
    const lastSeen = millisOf(doc.get('_at')) || millisOf(doc.get('createdAt'));
    if (nowMs - lastSeen > WEB_SESSION_IDLE_MS) {
      doomed.push(doc);
    } else {
      alive.push(doc);
    }
  }
  if (alive.length > MAX_WEB_SESSIONS) {
    const oldestFirst = alive
      .filter((d) => d.id !== keepId)
      .sort((a, b) => millisOf(a.get('createdAt')) - millisOf(b.get('createdAt')));
    doomed.push(...oldestFirst.slice(0, alive.length - MAX_WEB_SESSIONS));
  }
  await Promise.all(doomed.map((d) => d.ref.delete()));
}

export async function handleSignOutAllWebSessions(args: {
  db: Firestore;
  auth: SessionTokenAuth;
  uid: string | undefined;
}): Promise<{ token: string }> {
  const uid = needUid(args.uid);
  const snap = await args.db.collection(sessionsPath(uid)).get();
  await Promise.all(snap.docs.map((d) => d.ref.delete()));
  // Thu hồi mọi phiên: máy web cũ không có dòng cũng phải đăng nhập lại.
  await args.auth.revokeRefreshTokens(uid);
  const token = await args.auth.createCustomToken(uid);
  return { token };
}

const opts = { region: 'asia-southeast1' } as const;

export const registerWebSession = onCall<
  { method?: unknown },
  Promise<{ sessionId: string }>
>(opts, inUserLang(async (request) => {
  ensureDefaultApp();
  const ua = request.rawRequest?.headers?.['user-agent'];
  return handleRegisterWebSession({
    db: getFirestore(),
    uid: request.auth?.uid,
    method: request.data?.method,
    userAgent: typeof ua === 'string' ? ua : '',
  });
}));

export const signOutAllWebSessions = onCall<unknown, Promise<{ token: string }>>(
  opts,
  inUserLang(async (request) => {
    ensureDefaultApp();
    return handleSignOutAllWebSessions({
      db: getFirestore(),
      auth: getAuth(),
      uid: request.auth?.uid,
    });
  }),
);
