import { getApps, initializeApp } from 'firebase-admin/app';
import { Timestamp, getFirestore } from 'firebase-admin/firestore';
import { beforeEach, describe, expect, test } from 'vitest';
import { describeDeviceParts } from '../src/web_login';
import {
  MAX_WEB_SESSIONS,
  WEB_SESSION_IDLE_MS,
  handleRegisterWebSession,
  handleSignOutAllWebSessions,
  type SessionTokenAuth,
} from '../src/web_sessions';

const PROJECT_ID = 'demo-familyhub';
if (getApps().length === 0) initializeApp({ projectId: PROJECT_ID });
const db = getFirestore();

class FakeAuth implements SessionTokenAuth {
  readonly minted: string[] = [];
  readonly revoked: string[] = [];
  async createCustomToken(uid: string): Promise<string> {
    this.minted.push(uid);
    return `token-for-${uid}`;
  }
  async revokeRefreshTokens(uid: string): Promise<void> {
    this.revoked.push(uid);
  }
}

async function clearDb(): Promise<void> {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  if (!host) throw new Error('Thiếu FIRESTORE_EMULATOR_HOST');
  await fetch(
    `http://${host}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,
    { method: 'DELETE' },
  );
}

const CHROME_WIN =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36';
const DAY = 24 * 60 * 60 * 1000;

describe('Máy đăng nhập web', () => {
  beforeEach(async () => {
    await clearDb();
  });

  test('tách trình duyệt và hệ điều hành, để trống khi không rõ', () => {
    expect(describeDeviceParts(CHROME_WIN)).toEqual({ browser: 'Chrome', os: 'Windows' });
    expect(describeDeviceParts('')).toEqual({ browser: '', os: '' });
  });

  test('ghi một dòng cho máy vừa đăng nhập', async () => {
    const now = Date.UTC(2026, 11, 11, 3);
    const { sessionId } = await handleRegisterWebSession({
      db,
      uid: 'u1',
      method: 'qr',
      userAgent: CHROME_WIN,
      nowMs: now,
    });
    expect(sessionId).toMatch(/^[A-Za-z0-9_-]{20}$/);
    const data = (await db.doc(`users/u1/webSessions/${sessionId}`).get()).data() ?? {};
    expect(data.browser).toBe('Chrome');
    expect(data.os).toBe('Windows');
    expect(data.method).toBe('qr');
    expect((data.createdAt as Timestamp).toMillis()).toBe(now);
    expect((data._at as Timestamp).toMillis()).toBe(now);
    expect(data._by).toBe('server');
  });

  test('chưa đăng nhập hoặc cách đăng nhập lạ thì từ chối', async () => {
    await expect(
      handleRegisterWebSession({ db, uid: undefined, method: 'qr', userAgent: '' }),
    ).rejects.toMatchObject({ code: 'unauthenticated' });
    await expect(
      handleRegisterWebSession({ db, uid: 'u1', method: 'facebook', userAgent: '' }),
    ).rejects.toMatchObject({ code: 'invalid-argument' });
    expect((await db.collection('users/u1/webSessions').get()).size).toBe(0);
  });

  test('bỏ dòng máy để không quá 30 ngày, giữ máy còn dùng', async () => {
    const now = Date.UTC(2026, 11, 11, 3);
    const coll = db.collection('users/u1/webSessions');
    await coll.doc('cu').set({
      browser: 'Edge',
      os: 'Windows',
      method: 'email',
      createdAt: Timestamp.fromMillis(now - 60 * DAY),
      _at: Timestamp.fromMillis(now - WEB_SESSION_IDLE_MS - 1000),
      _by: 'x',
    });
    await coll.doc('vua_dung').set({
      browser: 'Safari',
      os: 'macOS',
      method: 'google',
      createdAt: Timestamp.fromMillis(now - 60 * DAY),
      _at: Timestamp.fromMillis(now - 2 * DAY),
      _by: 'x',
    });
    const { sessionId } = await handleRegisterWebSession({
      db,
      uid: 'u1',
      method: 'email',
      userAgent: CHROME_WIN,
      nowMs: now,
    });
    const ids = (await coll.get()).docs.map((d) => d.id).sort();
    expect(ids).toEqual([sessionId, 'vua_dung'].sort());
  });

  test('máy thứ 21 đăng nhập thì máy đăng nhập sớm nhất bị bỏ', async () => {
    const now = Date.UTC(2026, 11, 11, 3);
    const coll = db.collection('users/u1/webSessions');
    for (let i = 0; i < MAX_WEB_SESSIONS; i++) {
      await coll.doc(`m${i}`).set({
        browser: 'Chrome',
        os: 'Windows',
        method: 'qr',
        createdAt: Timestamp.fromMillis(now - (100 - i) * 60_000),
        _at: Timestamp.fromMillis(now - 60_000),
        _by: 'x',
      });
    }
    const { sessionId } = await handleRegisterWebSession({
      db,
      uid: 'u1',
      method: 'qr',
      userAgent: CHROME_WIN,
      nowMs: now,
    });
    const ids = (await coll.get()).docs.map((d) => d.id);
    expect(ids).toHaveLength(MAX_WEB_SESSIONS);
    expect(ids).toContain(sessionId);
    expect(ids).not.toContain('m0');
    expect(ids).toContain('m1');
  });

  test('đăng xuất tất cả: xoá mọi dòng, thu hồi phiên, trả vé cho điện thoại', async () => {
    const coll = db.collection('users/u1/webSessions');
    await coll.doc('a').set({ browser: 'Chrome', os: 'Windows', method: 'qr' });
    await coll.doc('b').set({ browser: 'Safari', os: 'macOS', method: 'google' });
    await db.doc('users/u2/webSessions/c').set({ browser: 'Edge', os: '', method: 'qr' });

    const auth = new FakeAuth();
    const res = await handleSignOutAllWebSessions({ db, auth, uid: 'u1' });
    expect(res).toEqual({ token: 'token-for-u1' });
    expect(auth.revoked).toEqual(['u1']);
    expect((await coll.get()).size).toBe(0);
    // Không đụng tới tài khoản khác.
    expect((await db.doc('users/u2/webSessions/c').get()).exists).toBe(true);
  });

  test('đăng xuất tất cả khi chưa đăng nhập thì từ chối', async () => {
    const auth = new FakeAuth();
    await expect(
      handleSignOutAllWebSessions({ db, auth, uid: undefined }),
    ).rejects.toMatchObject({ code: 'unauthenticated' });
    expect(auth.revoked).toEqual([]);
  });
});
