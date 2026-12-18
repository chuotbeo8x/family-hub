// Gọi lặp cùng một sự kiện / cùng một yêu cầu (Cloud Functions giao "ít nhất
// một lần"): không gửi trùng thông báo, không đếm trùng, không trừ quá lượt.
import { readFileSync } from 'node:fs';
import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import type { BatchResponse, MulticastMessage } from 'firebase-admin/messaging';
import functionsTest from 'firebase-functions-test';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import type { MessagingLike } from '../src/fcm';
import {
  handleFamilyMemberJoined,
  handleFamilyMessageCreated,
  handleTaskWritten,
} from '../src/events';
import { redeemClanInvite, redeemFamilyInvite } from '../src/invites';
import { handleStorageChange } from '../src/limits';
import { claimEventOnce, eventMarkerRef } from '../src/once';
import { runDuePendingPushes } from '../src/pending_pushes';

const PROJECT_ID = 'demo-familyhub';
const DAY = 24 * 60 * 60 * 1000;
const MB = 1024 * 1024;
// 10:00 sáng giờ Việt Nam: ngoài giờ yên lặng.
const DAYTIME_VN = new Date('2026-12-06T03:00:00.000Z');

if (getApps().length === 0) {
  initializeApp({ projectId: PROJECT_ID });
}
const db = getFirestore();
const fft = functionsTest({ projectId: PROJECT_ID });
const callRedeemFamily = fft.wrap(redeemFamilyInvite);
const callRedeemClan = fft.wrap(redeemClanInvite);

class FakeMessaging implements MessagingLike {
  readonly sent: MulticastMessage[] = [];

  async sendEachForMulticast(msg: MulticastMessage): Promise<BatchResponse> {
    this.sent.push(msg);
    return {
      successCount: msg.tokens.length,
      failureCount: 0,
      responses: msg.tokens.map((_, i) => ({ success: true, messageId: `m_${i}` })),
    };
  }

  get tokens(): string[] {
    return this.sent.flatMap((m) => m.tokens);
  }
}

function makeRequest<T>(data: T, uid: string) {
  return {
    data,
    auth: {
      uid,
      token: { uid, name: 'Người Thử', email: `${uid}@example.com` },
      rawToken: 'emulator-token',
    } as never,
    rawRequest: {} as never,
    acceptsStreaming: false,
  };
}

async function clearEmulatorFirestore(): Promise<void> {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  if (!host) {
    throw new Error('Thiếu FIRESTORE_EMULATOR_HOST (phải chạy qua Firebase Emulator)');
  }
  const resp = await fetch(
    `http://${host}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,
    { method: 'DELETE' },
  );
  if (!resp.ok) {
    throw new Error(`Không xoá được dữ liệu Firestore Emulator: ${resp.status}`);
  }
}

/** Nhà F1: người gửi u_hung (m5) và người nhận u_mai (m6), mỗi người một máy. */
async function seedFamilyWithTwoDevices(): Promise<void> {
  await db.doc('families/F1').set({ name: 'Nhà Nguyễn', createdBy: 'u_hung' });
  await db.doc('families/F1/members/u_hung').set({
    personId: 'm5',
    name: 'Nguyễn Hùng',
    level: 'admin',
  });
  await db.doc('families/F1/members/u_mai').set({
    personId: 'm6',
    name: 'Trần Thị Mai',
    level: 'member',
  });
  for (const uid of ['u_hung', 'u_mai']) {
    await db.doc(`users/${uid}/devices/d1`).set({
      fcmToken: `tok_${uid}`,
      platform: 'android',
      notifyMessages: true,
      notifyTasks: true,
      notifyMemberJoined: true,
    });
  }
}

// Nhiều giao dịch giành cùng một tài liệu: máy giả lập thử lại có độ trễ,
// một test có thể mất vài giây.
describe('Gọi lặp Cloud Functions', { timeout: 30_000 }, () => {
  beforeAll(() => {
    if (!process.env.FIRESTORE_EMULATOR_HOST) {
      throw new Error('Cần chạy với FIRESTORE_EMULATOR_HOST');
    }
  });

  beforeEach(async () => {
    await clearEmulatorFirestore();
  });

  afterAll(() => {
    fft.cleanup();
  });

  describe('claimEventOnce', () => {
    test('cùng việc, cùng sự kiện: chỉ lần đầu được làm; việc khác cùng sự kiện vẫn được làm', async () => {
      expect(await claimEventOnce(db, 'push', 'ev/1')).toBe(true);
      expect(await claimEventOnce(db, 'push', 'ev/1')).toBe(false);
      // Một thay đổi Firestore gửi cùng event.id cho mọi hàm: việc khác không bị chặn.
      expect(await claimEventOnce(db, 'usage', 'ev/1')).toBe(true);
      const marker = await eventMarkerRef(db, 'push', 'ev/1').get();
      expect(marker.exists).toBe(true);
      expect(marker.data()?.expireAt).toBeInstanceOf(Timestamp);
    });

    test('hai lần giành cùng lúc: đúng một lần thắng', async () => {
      const results = await Promise.all(
        Array.from({ length: 5 }, () => claimEventOnce(db, 'push', 'ev_race')),
      );
      expect(results.filter(Boolean)).toHaveLength(1);
    });
  });

  describe('thông báo theo sự kiện Firestore', () => {
    test('tin nhắn nhà: cùng event.id giao hai lần chỉ gửi một lần; sự kiện khác vẫn gửi', async () => {
      await seedFamilyWithTwoDevices();
      const messaging = new FakeMessaging();
      const call = (eventId: string) =>
        handleFamilyMessageCreated({
          db,
          messaging,
          familyId: 'F1',
          msgId: 'fmsg_1',
          message: {
            id: 'fmsg_1',
            channel: 'familyChat',
            senderPersonId: 'm5',
            senderName: 'Nguyễn Hùng',
            content: 'Tối nay ăn cơm nhà nhé.',
          },
          nowDate: DAYTIME_VN,
          eventId,
        });

      const first = await call('ev_msg_1');
      const again = await call('ev_msg_1');
      expect(first.successCount).toBe(1);
      expect(again.attemptedTokens).toBe(0);
      expect(messaging.tokens).toEqual(['tok_u_mai']);

      await call('ev_msg_2');
      expect(messaging.tokens).toEqual(['tok_u_mai', 'tok_u_mai']);
    });

    test('tin nhắn nhà: hai lần giao cùng lúc vẫn chỉ gửi một lần', async () => {
      await seedFamilyWithTwoDevices();
      const messaging = new FakeMessaging();
      const call = () =>
        handleFamilyMessageCreated({
          db,
          messaging,
          familyId: 'F1',
          msgId: 'fmsg_race',
          message: {
            id: 'fmsg_race',
            channel: 'familyChat',
            senderPersonId: 'm5',
            senderName: 'Nguyễn Hùng',
            content: 'Ai đón con hôm nay?',
          },
          nowDate: DAYTIME_VN,
          eventId: 'ev_msg_race',
        });
      await Promise.all([call(), call(), call()]);
      expect(messaging.tokens).toEqual(['tok_u_mai']);
    });

    test('giao việc: cùng event.id giao hai lần chỉ báo người được giao một lần', async () => {
      await seedFamilyWithTwoDevices();
      const messaging = new FakeMessaging();
      const call = () =>
        handleTaskWritten({
          db,
          messaging,
          space: 'family',
          spaceId: 'F1',
          taskId: 'task_1',
          before: null,
          after: {
            id: 'task_1',
            title: 'Mua hoa thắp hương',
            assigneeIds: ['m6'],
            completed: false,
            createdById: 'm5',
            createdByName: 'Nguyễn Hùng',
          },
          nowDate: DAYTIME_VN,
          eventId: 'ev_task_1',
        });
      await call();
      await call();
      expect(messaging.tokens).toEqual(['tok_u_mai']);
    });

    test('người mới vào nhà: cùng event.id giao hai lần chỉ báo một lần', async () => {
      await seedFamilyWithTwoDevices();
      const messaging = new FakeMessaging();
      const member = { personId: 'm7', name: 'Cô Lan', level: 'member', inviteCode: 'FAM001' };
      await db.doc('families/F1/members/u_lan').set(member);
      const call = () =>
        handleFamilyMemberJoined({
          db,
          messaging,
          familyId: 'F1',
          uid: 'u_lan',
          member,
          nowDate: DAYTIME_VN,
          eventId: 'ev_join_1',
        });
      await call();
      const sentAfterFirst = messaging.sent.length;
      expect(sentAfterFirst).toBeGreaterThan(0);
      await call();
      expect(messaging.sent).toHaveLength(sentAfterFirst);
    });

    test('mọi hàm nghe Firestore có gửi thông báo đều truyền event.id vào việc gửi', () => {
      const src = readFileSync(new URL('../src/events.ts', import.meta.url), 'utf8');
      const blocks = src
        .split(/(?=export const \w+ = onDocument(?:Created|Written)\()/)
        .filter((b) => /^export const \w+ = onDocument/.test(b));
      expect(blocks.length).toBeGreaterThanOrEqual(10);
      for (const block of blocks) {
        const name = /^export const (\w+)/.exec(block)?.[1];
        expect(block, `${name} thiếu eventId: event.id`).toContain('eventId: event.id');
      }
      // Và mọi lệnh gửi trong events.ts đều mang mã chống gửi trùng.
      const sends = src.match(/sendPushToUids\(params\.db, params\.messaging, \{/g) ?? [];
      const keyed = src.match(/dedupeKey: params\.eventId,/g) ?? [];
      expect(sends.length).toBeGreaterThan(0);
      expect(keyed.length).toBe(sends.length);
    });
  });

  describe('tin hẹn sau giờ yên lặng (pendingPushes)', () => {
    async function seedPending(id: string, extra: Record<string, unknown> = {}) {
      await db.doc('families/F1/members/u_mai').set({ personId: 'm6', level: 'member' });
      await db.doc('users/u_mai/devices/d1').set({ fcmToken: 'tok_mai', platform: 'android' });
      await db.doc(`users/u_mai/pendingPushes/${id}`).set({
        deviceId: 'd1',
        dueAt: Timestamp.fromDate(new Date(DAYTIME_VN.getTime() - 60_000)),
        title: 'Nhắc việc',
        body: 'Mua hoa thắp hương',
        channelId: 'family_hub_tasks',
        data: { type: 'task', space: 'family', familyId: 'F1', clanId: '', targetId: 't1' },
        createdAt: Timestamp.fromDate(new Date(DAYTIME_VN.getTime() - 3_600_000)),
        ...extra,
      });
    }

    test('hai lượt chạy chồng nhau: tin chỉ gửi một lần', async () => {
      await seedPending('p1');
      const messaging = new FakeMessaging();
      const [a, b] = await Promise.all([
        runDuePendingPushes(db, messaging, DAYTIME_VN),
        runDuePendingPushes(db, messaging, DAYTIME_VN),
      ]);
      expect(a.sent + b.sent).toBe(1);
      expect(messaging.tokens).toEqual(['tok_mai']);
      expect((await db.doc('users/u_mai/pendingPushes/p1').get()).exists).toBe(false);

      // Chạy lại lần nữa: không còn gì để gửi.
      const c = await runDuePendingPushes(db, messaging, DAYTIME_VN);
      expect(c.sent).toBe(0);
      expect(messaging.tokens).toEqual(['tok_mai']);
    });

    test('tin đang có lượt khác giữ thì bỏ qua; lượt giữ đã quá hạn thì gửi thay', async () => {
      await seedPending('p_held', {
        claimedUntil: Timestamp.fromDate(new Date(DAYTIME_VN.getTime() + 60_000)),
      });
      await seedPending('p_stale', {
        claimedUntil: Timestamp.fromDate(new Date(DAYTIME_VN.getTime() - 60_000)),
      });
      const messaging = new FakeMessaging();
      const res = await runDuePendingPushes(db, messaging, DAYTIME_VN);
      expect(res.sent).toBe(1);
      expect((await db.doc('users/u_mai/pendingPushes/p_held').get()).exists).toBe(true);
      expect((await db.doc('users/u_mai/pendingPushes/p_stale').get()).exists).toBe(false);
    });

    test('gửi lỗi tạm thời: hẹn lại và bỏ quyền giữ để lượt sau gửi được', async () => {
      await seedPending('p_retry');
      const failing: MessagingLike = {
        async sendEachForMulticast(msg) {
          return {
            successCount: 0,
            failureCount: msg.tokens.length,
            responses: msg.tokens.map(() => ({
              success: false,
              error: { code: 'messaging/internal-error' } as never,
            })),
          };
        },
      };
      const res = await runDuePendingPushes(db, failing, DAYTIME_VN);
      expect(res.rescheduled).toBe(1);
      const after = (await db.doc('users/u_mai/pendingPushes/p_retry').get()).data();
      expect(after?.attempts).toBe(1);
      expect(after?.claimedUntil).toBeUndefined();

      const later = new Date(DAYTIME_VN.getTime() + 16 * 60_000);
      const messaging = new FakeMessaging();
      expect((await runDuePendingPushes(db, messaging, later)).sent).toBe(1);
    });
  });

  describe('bộ đếm dung lượng (userUsage / spaceUsage)', () => {
    test('cùng sự kiện Storage giao hai lần (kể cả cùng lúc): chỉ cộng một lần', async () => {
      const path = 'users/u_lan/vault/a.jpg';
      await handleStorageChange({ db, eventId: 'st_1', path, size: 3 * MB, sign: 1 });
      await Promise.all([
        handleStorageChange({ db, eventId: 'st_1', path, size: 3 * MB, sign: 1 }),
        handleStorageChange({ db, eventId: 'st_1', path, size: 3 * MB, sign: 1 }),
      ]);
      const usage = (await db.doc('userUsage/u_lan').get()).data() ?? {};
      expect(Object.values(usage).filter((v) => v === 3 * MB)).toHaveLength(1);

      await handleStorageChange({ db, eventId: 'st_2', path, size: 3 * MB, sign: -1 });
      await handleStorageChange({ db, eventId: 'st_2', path, size: 3 * MB, sign: -1 });
      const after = (await db.doc('userUsage/u_lan').get()).data() ?? {};
      expect(Object.values(after).some((v) => typeof v === 'number' && v < 0)).toBe(false);
      expect(Object.values(after).filter((v) => v === 0)).toHaveLength(1);
    });
  });

  describe('mã mời: một người gửi lại cùng yêu cầu', () => {
    test('mã nhà: gửi lại liền nhau hoặc cùng lúc chỉ tốn một lượt', async () => {
      const now = Date.now();
      await db.doc('families/F1').set({ name: 'Nhà Nguyễn', createdBy: 'u_admin' });
      await db.doc('families/F1/members/u_admin').set({
        personId: 'p_admin',
        name: 'Bố A',
        level: 'admin',
      });
      await db.doc('invites/FAM001').set({
        familyId: 'F1',
        createdBy: 'u_admin',
        expiresAt: new Date(now + 7 * DAY).toISOString(),
        expiresAtMs: now + 7 * DAY,
        maxUses: 5,
        uses: 0,
        presetLevel: 'member',
      });
      const req = makeRequest({ code: 'FAM001', personId: 'p_lan', displayName: 'Cô Lan' }, 'u_lan');

      const first = await callRedeemFamily(req);
      expect(first.status).toBe('joined');
      const again = await callRedeemFamily(req);
      expect(again.status).toBe('alreadyMember');
      expect((await db.doc('invites/FAM001').get()).data()?.uses).toBe(1);

      const reqBinh = makeRequest({ code: 'FAM001', personId: 'p_binh', displayName: 'Chú Bình' }, 'u_binh');
      const both = await Promise.all([callRedeemFamily(reqBinh), callRedeemFamily(reqBinh)]);
      expect(both.map((r) => r.status).sort()).toEqual(['alreadyMember', 'joined']);
      expect((await db.doc('invites/FAM001').get()).data()?.uses).toBe(2);
    });

    test('mã họ: gửi lại cùng lúc chỉ tốn một lượt', async () => {
      const now = Date.now();
      await db.doc('clans/C1').set({ name: 'Họ Trần', createdBy: 'u_c_admin' });
      await db.doc('clans/C1/members/u_c_admin').set({
        personId: 'p_c_admin',
        name: 'Admin Họ',
        level: 'admin',
        duties: [],
        branchKey: '',
      });
      await db.doc('clanInvites/CLAN01').set({
        clanId: 'C1',
        createdBy: 'u_c_admin',
        expiresAt: new Date(now + DAY).toISOString(),
        expiresAtMs: now + DAY,
        maxUses: 3,
        uses: 0,
        presetLevel: 'member',
      });
      const req = makeRequest({ code: 'CLAN01', personId: 'p_v', displayName: 'Cháu Vy' }, 'u_vy');
      const both = await Promise.all([callRedeemClan(req), callRedeemClan(req)]);
      expect(both.map((r) => r.status).sort()).toEqual(['alreadyMember', 'joined']);
      expect((await db.doc('clanInvites/CLAN01').get()).data()?.uses).toBe(1);
    });
  });
});
