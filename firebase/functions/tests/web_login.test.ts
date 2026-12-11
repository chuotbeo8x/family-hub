import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { beforeEach, describe, expect, test } from 'vitest';
import {
  WEB_LOGIN_CLAIM_MS,
  WEB_LOGIN_START_LIMIT,
  WEB_LOGIN_TTL_MS,
  describeDevice,
  handleApproveWebLogin,
  handleClaimWebLogin,
  handlePeekWebLogin,
  handleStartWebLogin,
  type TokenMinter,
} from '../src/web_login';

const PROJECT_ID = 'demo-familyhub';
if (getApps().length === 0) initializeApp({ projectId: PROJECT_ID });
const db = getFirestore();

class FakeMinter implements TokenMinter {
  readonly minted: string[] = [];
  async createCustomToken(uid: string): Promise<string> {
    this.minted.push(uid);
    return `token-for-${uid}`;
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

describe('Đăng nhập web bằng QR', () => {
  beforeEach(async () => {
    await clearDb();
  });

  test('đủ vòng: tạo, xem, đồng ý, nhận vé một lần', async () => {
    const now = 1_000_000;
    const s = await handleStartWebLogin({ db, userAgent: CHROME_WIN, nowMs: now });
    expect(s.expiresAtMs).toBe(now + WEB_LOGIN_TTL_MS);

    const stored = (await db.doc(`webLogins/${s.id}`).get()).data() ?? {};
    expect(stored.secretHash).not.toContain(s.secret);
    expect(JSON.stringify(stored)).not.toContain(s.secret);

    const minter = new FakeMinter();
    expect(
      await handleClaimWebLogin({ db, minter, id: s.id, secret: s.secret, nowMs: now + 1000 }),
    ).toEqual({ status: 'pending' });

    expect(await handlePeekWebLogin({ db, uid: 'u1', id: s.id, nowMs: now + 2000 })).toEqual({
      status: 'pending',
      device: 'Chrome trên Windows',
    });
    expect(await handleApproveWebLogin({ db, uid: 'u1', id: s.id, nowMs: now + 3000 })).toEqual({
      status: 'approved',
    });

    expect(
      await handleClaimWebLogin({ db, minter, id: s.id, secret: s.secret, nowMs: now + 4000 }),
    ).toEqual({ status: 'approved', token: 'token-for-u1' });
    expect(minter.minted).toEqual(['u1']);

    // Dùng lại lần hai: không còn.
    expect(
      await handleClaimWebLogin({ db, minter, id: s.id, secret: s.secret, nowMs: now + 5000 }),
    ).toEqual({ status: 'notFound' });
    expect(minter.minted).toEqual(['u1']);
  });

  test('sai chuỗi bí mật thì không nhận được vé', async () => {
    const s = await handleStartWebLogin({ db, userAgent: '', nowMs: 0 });
    await handleApproveWebLogin({ db, uid: 'u1', id: s.id, nowMs: 1 });
    const minter = new FakeMinter();
    expect(
      await handleClaimWebLogin({ db, minter, id: s.id, secret: 'x'.repeat(43), nowMs: 2 }),
    ).toEqual({ status: 'notFound' });
    expect(minter.minted).toEqual([]);
    // Phiên vẫn còn cho đúng trình duyệt.
    expect(
      (await handleClaimWebLogin({ db, minter, id: s.id, secret: s.secret, nowMs: 3 })).status,
    ).toBe('approved');
  });

  test('chưa đăng nhập trên app thì không xem, không đồng ý được', async () => {
    const s = await handleStartWebLogin({ db, userAgent: '', nowMs: 0 });
    await expect(handlePeekWebLogin({ db, uid: undefined, id: s.id })).rejects.toMatchObject({
      code: 'unauthenticated',
    });
    await expect(handleApproveWebLogin({ db, uid: undefined, id: s.id })).rejects.toMatchObject({
      code: 'unauthenticated',
    });
  });

  test('QR quá 2 phút thì hết hạn', async () => {
    const s = await handleStartWebLogin({ db, userAgent: '', nowMs: 0 });
    const late = WEB_LOGIN_TTL_MS + 1;
    expect(await handlePeekWebLogin({ db, uid: 'u1', id: s.id, nowMs: late })).toEqual({
      status: 'expired',
    });
    expect(await handleApproveWebLogin({ db, uid: 'u1', id: s.id, nowMs: late })).toEqual({
      status: 'expired',
    });
    expect(
      await handleClaimWebLogin({ db, minter: new FakeMinter(), id: s.id, secret: s.secret, nowMs: late }),
    ).toEqual({ status: 'expired' });
    expect((await db.doc(`webLogins/${s.id}`).get()).exists).toBe(false);
  });

  test('đồng ý rồi mà web không nhận vé kịp thì hết hạn', async () => {
    const s = await handleStartWebLogin({ db, userAgent: '', nowMs: 0 });
    await handleApproveWebLogin({ db, uid: 'u1', id: s.id, nowMs: 10 });
    const minter = new FakeMinter();
    expect(
      await handleClaimWebLogin({
        db,
        minter,
        id: s.id,
        secret: s.secret,
        nowMs: 10 + WEB_LOGIN_CLAIM_MS + 1,
      }),
    ).toEqual({ status: 'expired' });
    expect(minter.minted).toEqual([]);
  });

  test('QR đã được người khác đồng ý thì không đồng ý lần hai', async () => {
    const s = await handleStartWebLogin({ db, userAgent: '', nowMs: 0 });
    await handleApproveWebLogin({ db, uid: 'u1', id: s.id, nowMs: 1 });
    expect(await handleApproveWebLogin({ db, uid: 'u2', id: s.id, nowMs: 2 })).toEqual({
      status: 'notFound',
    });
    const claim = await handleClaimWebLogin({
      db,
      minter: new FakeMinter(),
      id: s.id,
      secret: s.secret,
      nowMs: 3,
    });
    expect(claim.token).toBe('token-for-u1');
  });

  test('tạo mã QR quá nhiều lần từ một máy thì bị chặn, máy khác vẫn tạo được', async () => {
    const now = 5_000_000;
    const key = 'webLoginStart_testA';
    for (let i = 0; i < WEB_LOGIN_START_LIMIT.max; i++) {
      await handleStartWebLogin({ db, userAgent: '', nowMs: now + i, rateKey: key });
    }
    await expect(
      handleStartWebLogin({ db, userAgent: '', nowMs: now + 100, rateKey: key }),
    ).rejects.toMatchObject({ code: 'resource-exhausted' });
    // Máy khác, hoặc không biết địa chỉ, vẫn tạo được.
    await handleStartWebLogin({ db, userAgent: '', nowMs: now + 100, rateKey: 'webLoginStart_testB' });
    await handleStartWebLogin({ db, userAgent: '', nowMs: now + 100 });
    // Qua khung giờ thì tạo lại được.
    await handleStartWebLogin({
      db,
      userAgent: '',
      nowMs: now + WEB_LOGIN_START_LIMIT.windowMs + 1,
      rateKey: key,
    });
  });

  test('mã rác thì báo không có', async () => {
    expect(await handlePeekWebLogin({ db, uid: 'u1', id: '../users/x' })).toEqual({
      status: 'notFound',
    });
    expect(await handleApproveWebLogin({ db, uid: 'u1', id: 42 })).toEqual({ status: 'notFound' });
  });

  test('tên máy dễ đọc', () => {
    expect(describeDevice(CHROME_WIN)).toBe('Chrome trên Windows');
    expect(
      describeDevice(
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15',
      ),
    ).toBe('Safari trên Mac');
    expect(describeDevice('')).toBe('Trình duyệt');
  });
});
