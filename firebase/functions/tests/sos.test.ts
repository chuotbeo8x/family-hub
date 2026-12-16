import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import type { BatchResponse, MulticastMessage } from 'firebase-admin/messaging';
import { beforeAll, beforeEach, describe, expect, test } from 'vitest';
import {
  sendPushToUids,
  shouldSuppressByQuietHours,
  type MessagingLike,
} from '../src/fcm';
import {
  handleSosAckCreated,
  handleSosAlertCreated,
  SOS_CLAIM_STALE_MS,
  SOS_MAX_EVENT_AGE_MS,
  SosRetryableError,
} from '../src/sos';

const PROJECT_ID = 'demo-familyhub';

if (getApps().length === 0) {
  initializeApp({ projectId: PROJECT_ID });
}

const db = getFirestore();

const EMOJI_RE = /[\p{Extended_Pictographic}\u2600-\u27BF]/u;

class FakeMessaging implements MessagingLike {
  readonly sent: MulticastMessage[] = [];
  nextResponseFactory?: (msg: MulticastMessage) => BatchResponse;

  async sendEachForMulticast(msg: MulticastMessage): Promise<BatchResponse> {
    this.sent.push(msg);
    if (this.nextResponseFactory) {
      return this.nextResponseFactory(msg);
    }
    return {
      successCount: msg.tokens.length,
      failureCount: 0,
      responses: msg.tokens.map((_, i) => ({
        success: true,
        messageId: `msg_${i}`,
      })),
    };
  }
}

async function clearEmulatorFirestore(): Promise<void> {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  if (!host) {
    throw new Error(
      'Thiếu FIRESTORE_EMULATOR_HOST (phải chạy qua Firebase Emulator)',
    );
  }
  const resp = await fetch(
    `http://${host}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,
    { method: 'DELETE' },
  );
  if (!resp.ok) {
    throw new Error(
      `Không xoá được dữ liệu Firestore Emulator: ${resp.status}`,
    );
  }
}

describe('shouldSuppressByQuietHours', () => {
  test('xử lý đúng khoảng vắt qua nửa đêm 22:00–06:30, start === end và 00:00..23:59', () => {
    const overnight = {
      quietHoursEnabled: true,
      quietStart: '22:00',
      quietEnd: '06:30',
    };
    expect(shouldSuppressByQuietHours(overnight, 22 * 60)).toBe(true);
    expect(shouldSuppressByQuietHours(overnight, 23 * 60 + 45)).toBe(true);
    expect(shouldSuppressByQuietHours(overnight, 0)).toBe(true);
    expect(shouldSuppressByQuietHours(overnight, 6 * 60 + 30)).toBe(true);
    expect(shouldSuppressByQuietHours(overnight, 6 * 60 + 31)).toBe(false);
    expect(shouldSuppressByQuietHours(overnight, 12 * 60)).toBe(false);
    expect(shouldSuppressByQuietHours(overnight, 21 * 60 + 59)).toBe(false);

    expect(
      shouldSuppressByQuietHours(
        { quietHoursEnabled: false, quietStart: '22:00', quietEnd: '06:30' },
        23 * 60,
      ),
    ).toBe(false);

    expect(
      shouldSuppressByQuietHours(
        { quietHoursEnabled: true, quietStart: '22:00', quietEnd: '22:00' },
        22 * 60,
      ),
    ).toBe(false);

    const fullDay = {
      quietHoursEnabled: true,
      quietStart: '00:00',
      quietEnd: '23:59',
    };
    expect(shouldSuppressByQuietHours(fullDay, 0)).toBe(true);
    expect(shouldSuppressByQuietHours(fullDay, 12 * 60)).toBe(true);
    expect(shouldSuppressByQuietHours(fullDay, 23 * 60 + 59)).toBe(true);
  });
});

describe('Cloud Functions sos.ts & fcm.ts', () => {
  beforeAll(() => {
    if (!process.env.FIRESTORE_EMULATOR_HOST) {
      throw new Error('Cần chạy với FIRESTORE_EMULATOR_HOST');
    }
  });

  beforeEach(async () => {
    await clearEmulatorFirestore();
  });

  test('onSosAlertCreated gửi thông báo kênh family_hub_emergency tới mọi thành viên trong nhà trừ senderUid', async () => {
    await db.doc('families/F1/members/u_senior').set({
      personId: 'p_senior',
      name: 'Bà Hoa',
      level: 'senior',
    });
    await db.doc('families/F1/members/u_son').set({
      personId: 'p_son',
      name: 'Anh Hùng',
      level: 'admin',
    });
    await db.doc('families/F1/members/u_daughter').set({
      personId: 'p_daughter',
      name: 'Chị Lan',
      level: 'member',
    });

    await db.doc('users/u_senior/devices/d_senior').set({
      fcmToken: 'tok_senior_should_not_receive',
      platform: 'android',
    });
    await db.doc('users/u_son/devices/d_son_1').set({
      fcmToken: 'tok_son_1',
      platform: 'android',
    });
    await db.doc('users/u_son/devices/d_son_empty').set({
      fcmToken: '   ',
      platform: 'android',
    });
    await db.doc('users/u_daughter/devices/d_daughter_1').set({
      fcmToken: 'tok_daughter_1',
      platform: 'ios',
    });

    const messaging = new FakeMessaging();
    const res = await handleSosAlertCreated({
      db,
      messaging,
      familyId: 'F1',
      alertId: 'sos_1',
      alert: {
        id: 'sos_1',
        familyId: 'F1',
        senderUid: 'u_senior',
        senderPersonId: 'p_senior',
        senderName: 'Bà Hoa',
        atIso: '2026-12-06T02:15:00.000Z',
        lat: 21.0285,
        lng: 105.8542,
        accuracyM: 15,
        locationIsOld: false,
        batteryPercent: 18,
        homeAddress: 'Số 12 ngõ 5 Đông Sơn',
        calledName: 'Anh Hùng',
        calledPhone: '0987654321',
      },
    });

    expect(res.attemptedTokens).toBe(2);
    expect(res.successCount).toBe(2);
    expect(messaging.sent).toHaveLength(1);

    const msg = messaging.sent[0];
    expect(msg.tokens).toHaveLength(2);
    expect(msg.tokens).toContain('tok_son_1');
    expect(msg.tokens).toContain('tok_daughter_1');
    expect(msg.tokens).not.toContain('tok_senior_should_not_receive');

    expect(msg.android?.priority).toBe('high');
    expect(msg.android?.notification?.channelId).toBe('family_hub_emergency');
    // Bản web: bấm mở Gia Ký, tin SOS không tự tắt.
    expect(msg.webpush?.fcmOptions?.link).toBe('https://gia-ky.web.app/');
    expect(msg.webpush?.notification?.requireInteraction).toBe(true);
    expect(msg.webpush?.headers?.Urgency).toBe('high');
    expect(msg.data).toEqual({
      type: 'sos',
      space: 'family',
      targetId: 'sos_1',
      familyId: 'F1',
      clanId: '',
      alertId: 'sos_1',
      senderName: 'Bà Hoa',
      atIso: '2026-12-06T02:15:00.000Z',
    });
    for (const v of Object.values(msg.data ?? {})) {
      expect(typeof v).toBe('string');
    }
  });

  test('bỏ qua giờ yên tĩnh và mọi công tắc tắt thông báo khi gửi SOS', async () => {
    await db.doc('families/F1/members/u_senior').set({
      personId: 'p_senior',
      name: 'Bà Hoa',
      level: 'senior',
    });
    await db.doc('families/F1/members/u_son').set({
      personId: 'p_son',
      name: 'Anh Hùng',
      level: 'admin',
    });
    await db.doc('users/u_son/devices/d_son_quiet').set({
      fcmToken: 'tok_son_quiet',
      platform: 'android',
      quietHoursEnabled: true,
      quietStart: '22:00',
      quietEnd: '06:30',
      notifyMessages: false,
      notifyTasks: false,
      notifyInvitations: false,
      notifyMemberJoined: false,
      notifyAnniversary: false,
      notifyBillsAndVehicles: false,
    });

    // 23:30 giờ Việt Nam (16:30 UTC) — đang giữa giờ yên tĩnh 22:00–06:30.
    const quietNightVn = new Date('2026-12-05T16:30:00.000Z');

    const nonEmergencyMessaging = new FakeMessaging();
    const normalRes = await sendPushToUids(db, nonEmergencyMessaging, {
      uids: ['u_son'],
      title: 'Nhắc việc',
      body: 'Kiểm tra công tắc & giờ yên tĩnh',
      channelId: 'family_hub_reminders',
      categoryKey: 'notifyTasks',
      data: {
        type: 'task',
        space: 'family',
        targetId: 't1',
        familyId: 'F1',
        clanId: '',
      },
      nowDate: quietNightVn,
    });
    expect(normalRes.attemptedTokens).toBe(0);
    expect(nonEmergencyMessaging.sent).toHaveLength(0);

    const sosMessaging = new FakeMessaging();
    const sosRes = await handleSosAlertCreated({
      db,
      messaging: sosMessaging,
      familyId: 'F1',
      alertId: 'sos_night',
      alert: {
        id: 'sos_night',
        familyId: 'F1',
        senderUid: 'u_senior',
        senderName: 'Bà Hoa',
      },
      nowDate: quietNightVn,
    });

    expect(sosRes.attemptedTokens).toBe(1);
    expect(sosMessaging.sent).toHaveLength(1);
    expect(sosMessaging.sent[0].tokens).toEqual(['tok_son_quiet']);
    expect(sosMessaging.sent[0].android?.priority).toBe('high');
  });

  test('tự động xoá fcmToken khi FCM báo registration-token-not-registered', async () => {
    await db.doc('families/F1/members/u_senior').set({
      personId: 'p_senior',
      name: 'Bà Hoa',
      level: 'senior',
    });
    await db.doc('families/F1/members/u_son').set({
      personId: 'p_son',
      name: 'Anh Hùng',
      level: 'admin',
    });
    await db.doc('families/F1/members/u_daughter').set({
      personId: 'p_daughter',
      name: 'Chị Lan',
      level: 'member',
    });

    await db.doc('users/u_son/devices/d_dead_1').set({
      fcmToken: 'tok_dead_prefixed',
      platform: 'android',
      quietHoursEnabled: true,
    });
    await db.doc('users/u_son/devices/d_dead_2').set({
      fcmToken: 'tok_dead_unprefixed',
      platform: 'ios',
      quietHoursEnabled: false,
    });
    await db.doc('users/u_daughter/devices/d_alive').set({
      fcmToken: 'tok_alive',
      platform: 'android',
      quietHoursEnabled: false,
    });

    const messaging = new FakeMessaging();
    messaging.nextResponseFactory = (msg) => ({
      successCount: 1,
      failureCount: 2,
      responses: msg.tokens.map((tok) => {
        if (tok === 'tok_dead_prefixed') {
          return {
            success: false,
            error: {
              code: 'messaging/registration-token-not-registered',
              message: 'Requested entity was not found.',
            } as never,
          };
        }
        if (tok === 'tok_dead_unprefixed') {
          return {
            success: false,
            error: {
              code: 'invalid-registration-token',
              message: 'Invalid registration token.',
            } as never,
          };
        }
        return { success: true, messageId: 'ok_1' };
      }),
    });

    const res = await handleSosAlertCreated({
      db,
      messaging,
      familyId: 'F1',
      alertId: 'sos_cleanup',
      alert: {
        id: 'sos_cleanup',
        familyId: 'F1',
        senderUid: 'u_senior',
        senderName: 'Bà Hoa',
      },
    });

    expect(res.attemptedTokens).toBe(3);
    expect(res.successCount).toBe(1);
    expect(res.failureCount).toBe(2);
    expect(res.removedTokenCount).toBe(2);

    const dead1Snap = await db.doc('users/u_son/devices/d_dead_1').get();
    expect(dead1Snap.exists).toBe(true);
    expect(dead1Snap.data()?.fcmToken).toBeUndefined();
    expect(dead1Snap.data()?.platform).toBe('android');

    const dead2Snap = await db.doc('users/u_son/devices/d_dead_2').get();
    expect(dead2Snap.exists).toBe(true);
    expect(dead2Snap.data()?.fcmToken).toBeUndefined();
    expect(dead2Snap.data()?.platform).toBe('ios');

    const aliveSnap = await db.doc('users/u_daughter/devices/d_alive').get();
    expect(aliveSnap.data()?.fcmToken).toBe('tok_alive');
  });

  test('tiêu đề và nội dung SOS tiếng Việt đơn giản, không chứa emoji', async () => {
    await db.doc('families/F1/members/u_senior').set({
      personId: 'p_senior',
      name: 'Bà Hoa',
      level: 'senior',
    });
    await db.doc('families/F1/members/u_son').set({
      personId: 'p_son',
      name: 'Anh Hùng',
      level: 'admin',
    });
    await db.doc('users/u_son/devices/d1').set({
      fcmToken: 'tok_1',
      platform: 'android',
    });

    const messaging = new FakeMessaging();
    await handleSosAlertCreated({
      db,
      messaging,
      familyId: 'F1',
      alertId: 'sos_text',
      alert: {
        id: 'sos_text',
        familyId: 'F1',
        senderUid: 'u_senior',
        senderName: 'Bà Hoa',
        batteryPercent: 18,
        lat: 21.0285,
        lng: 105.8542,
        homeAddress: 'Số 12 ngõ 5 Đông Sơn',
      },
    });

    const notif = messaging.sent[0]?.notification;
    expect(notif?.title).toBeTruthy();
    expect(notif?.body).toBeTruthy();
    expect(notif?.title).toContain('Bà Hoa');
    expect(notif?.title).toContain('SOS');
    expect(EMOJI_RE.test(notif?.title ?? '')).toBe(false);
    expect(EMOJI_RE.test(notif?.body ?? '')).toBe(false);
  });

  test('chia chunk tối đa 500 token mỗi lần gọi sendEachForMulticast khi gửi SOS', async () => {
    await db.doc('families/F1/members/u_senior').set({
      personId: 'p_senior',
      name: 'Bà Hoa',
      level: 'senior',
    });
    await db.doc('families/F1/members/u_son').set({
      personId: 'p_son',
      name: 'Anh Hùng',
      level: 'admin',
    });

    const totalTokens = 505;
    const batch1 = db.batch();
    for (let i = 0; i < 500; i += 1) {
      batch1.set(db.doc(`users/u_son/devices/d_${i}`), {
        fcmToken: `tok_${i}`,
        platform: 'android',
      });
    }
    await batch1.commit();

    const batch2 = db.batch();
    for (let i = 500; i < totalTokens; i += 1) {
      batch2.set(db.doc(`users/u_son/devices/d_${i}`), {
        fcmToken: `tok_${i}`,
        platform: 'android',
      });
    }
    await batch2.commit();

    const messaging = new FakeMessaging();
    messaging.nextResponseFactory = (msg) => {
      const responses = msg.tokens.map((tok, i) => {
        if (tok === 'tok_503') {
          return {
            success: false,
            error: {
              code: 'messaging/registration-token-not-registered',
              message: 'Requested entity was not found.',
            } as never,
          };
        }
        return { success: true, messageId: `msg_${i}` };
      });
      const failureCount = responses.filter((r) => !r.success).length;
      return {
        successCount: msg.tokens.length - failureCount,
        failureCount,
        responses,
      };
    };

    const res = await handleSosAlertCreated({
      db,
      messaging,
      familyId: 'F1',
      alertId: 'sos_chunk_505',
      alert: {
        id: 'sos_chunk_505',
        familyId: 'F1',
        senderUid: 'u_senior',
        senderName: 'Bà Hoa',
      },
    });

    expect(res.attemptedTokens).toBe(505);
    expect(res.successCount).toBe(504);
    expect(res.failureCount).toBe(1);
    expect(res.removedTokenCount).toBe(1);
    expect(messaging.sent).toHaveLength(2);
    expect(messaging.sent[0]?.tokens).toHaveLength(500);
    expect(messaging.sent[1]?.tokens).toHaveLength(5);

    const allSentTokens = messaging.sent.flatMap((m) => m.tokens);
    expect(new Set(allSentTokens).size).toBe(505);

    const staleSnap = await db.doc('users/u_son/devices/d_503').get();
    expect(staleSnap.data()?.fcmToken).toBeUndefined();
    const validSnap = await db.doc('users/u_son/devices/d_504').get();
    expect(validSnap.data()?.fcmToken).toBe('tok_504');
  });
  describe('gửi đúng một lần và thử lại khi lỗi tạm thời', () => {
    async function seedFamily(): Promise<void> {
      await db.doc('families/F1/members/u_senior').set({ personId: 'p_senior' });
      await db.doc('families/F1/members/u_son').set({ personId: 'p_son' });
      await db.doc('users/u_son/devices/d_son').set({
        fcmToken: 'tok_son',
        platform: 'android',
      });
    }

    const alert = {
      id: 'sos_once',
      familyId: 'F1',
      senderUid: 'u_senior',
      senderName: 'Bà Hoa',
    };

    test('cùng một báo khẩn chạy hai lần chỉ gửi một lần', async () => {
      await seedFamily();
      const messaging = new FakeMessaging();
      const args = { db, messaging, familyId: 'F1', alertId: 'sos_once', alert };
      await handleSosAlertCreated(args);
      const second = await handleSosAlertCreated(args);
      expect(second.attemptedTokens).toBe(0);
      expect(messaging.sent).toHaveLength(1);
      const marker = await db.doc('families/F1/sentReminders/sos_sos_once').get();
      expect(marker.data()?.status).toBe('sent');
    });

    test('gửi hỏng hết vì lỗi tạm thời: ném lỗi để chạy lại, lần sau gửi được', async () => {
      await seedFamily();
      const broken = new FakeMessaging();
      broken.nextResponseFactory = (msg) => ({
        successCount: 0,
        failureCount: msg.tokens.length,
        responses: msg.tokens.map(() => ({
          success: false,
          error: { code: 'messaging/internal-error', message: 'x' } as never,
        })),
      });
      await expect(
        handleSosAlertCreated({
          db,
          messaging: broken,
          familyId: 'F1',
          alertId: 'sos_once',
          alert,
        }),
      ).rejects.toBeInstanceOf(SosRetryableError);
      const marker = await db.doc('families/F1/sentReminders/sos_sos_once').get();
      expect(marker.exists).toBe(false);

      const ok = new FakeMessaging();
      const res = await handleSosAlertCreated({
        db,
        messaging: ok,
        familyId: 'F1',
        alertId: 'sos_once',
        alert,
      });
      expect(res.successCount).toBe(1);
      expect(ok.sent).toHaveLength(1);
    });

    test('lần chạy trước chết giữa chừng quá lâu: lần chạy lại gửi thay', async () => {
      await seedFamily();
      const now = new Date('2026-12-11T03:00:00.000Z');
      await db.doc('families/F1/sentReminders/sos_sos_once').set({
        status: 'sending',
        claimedAtMs: now.getTime() - SOS_CLAIM_STALE_MS - 1000,
      });
      const messaging = new FakeMessaging();
      await handleSosAlertCreated({
        db,
        messaging,
        familyId: 'F1',
        alertId: 'sos_once',
        alert,
        nowDate: now,
      });
      expect(messaging.sent).toHaveLength(1);
    });

    test('lần chạy khác đang gửi (mới nhận): không gửi trùng', async () => {
      await seedFamily();
      const now = new Date('2026-12-11T03:00:00.000Z');
      await db.doc('families/F1/sentReminders/sos_sos_once').set({
        status: 'sending',
        claimedAtMs: now.getTime() - 5000,
      });
      const messaging = new FakeMessaging();
      await handleSosAlertCreated({
        db,
        messaging,
        familyId: 'F1',
        alertId: 'sos_once',
        alert,
        nowDate: now,
      });
      expect(messaging.sent).toHaveLength(0);
    });

    test('báo khẩn đã tới máy chủ quá lâu mà vẫn chạy lại: thôi không gửi', async () => {
      await seedFamily();
      const now = new Date('2026-12-11T03:00:00.000Z');
      const messaging = new FakeMessaging();
      const res = await handleSosAlertCreated({
        db,
        messaging,
        familyId: 'F1',
        alertId: 'sos_once',
        alert,
        nowDate: now,
        eventTime: new Date(now.getTime() - SOS_MAX_EVENT_AGE_MS - 1000),
      });
      expect(res.attemptedTokens).toBe(0);
      expect(messaging.sent).toHaveLength(0);
    });
  });

  describe('báo "đang xử lý" khi có người nhận SOS', () => {
    async function seed(alertExtra: Record<string, unknown> = {}): Promise<void> {
      await db.doc('families/F1/members/u_senior').set({ name: 'Bà Hoa' });
      await db.doc('families/F1/members/u_lan').set({ name: 'Lan' });
      await db.doc('families/F1/members/u_minh').set({ name: 'Minh' });
      for (const uid of ['u_senior', 'u_lan', 'u_minh']) {
        await db.doc(`users/${uid}/devices/d_${uid}`).set({
          fcmToken: `tok_${uid}`,
          platform: 'android',
          // Giờ yên lặng cả ngày: báo "đang xử lý" vẫn phải tới.
          quietHoursEnabled: true,
          quietStart: '00:00',
          quietEnd: '23:59',
        });
      }
      await db.doc('families/F1/sosAlerts/a1').set({
        senderUid: 'u_senior',
        senderName: 'Bà Hoa',
        familyId: 'F1',
        ...alertExtra,
      });
    }

    const ackArgs = (messaging: FakeMessaging, uid = 'u_lan') => ({
      db,
      messaging,
      familyId: 'F1',
      alertId: 'a1',
      ackUid: uid,
      ack: { uid, name: 'Tên máy ghi' },
    });

    test('người gửi nhận "Lan đang xử lý", người khác nhận "Lan đang xử lý SOS của Bà Hoa"', async () => {
      await seed();
      const messaging = new FakeMessaging();
      const res = await handleSosAckCreated(ackArgs(messaging));
      expect(res.successCount).toBe(2);
      expect(messaging.sent).toHaveLength(2);

      const toSender = messaging.sent.find((m) =>
        m.tokens.includes('tok_u_senior'),
      );
      expect(toSender?.tokens).toEqual(['tok_u_senior']);
      expect(toSender?.notification?.title).toBe('Lan đang xử lý');
      expect(toSender?.notification?.body).toBe(
        'Lan đã nhận báo SOS của bạn.',
      );
      expect(toSender?.android?.notification?.channelId).toBe(
        'family_hub_emergency',
      );

      const toOthers = messaging.sent.find((m) =>
        m.tokens.includes('tok_u_minh'),
      );
      expect(toOthers?.tokens).toEqual(['tok_u_minh']);
      expect(toOthers?.notification?.title).toBe(
        'Lan đang xử lý SOS của Bà Hoa',
      );
      expect(toOthers?.notification?.body).toBe(
        'Mở để xem vị trí và gọi nếu cần.',
      );
      expect(toOthers?.data).toMatchObject({
        type: 'sos',
        alertId: 'a1',
        familyId: 'F1',
        ackUid: 'u_lan',
      });

      const all = messaging.sent.flatMap((m) => m.tokens);
      expect(all).not.toContain('tok_u_lan');
    });

    test('máy bên tiếng Anh nhận câu tiếng Anh', async () => {
      await seed();
      await db.doc('users/u_senior/devices/d_u_senior').update({ language: 'en' });
      const messaging = new FakeMessaging();
      await handleSosAckCreated(ackArgs(messaging));
      const toSender = messaging.sent.find((m) =>
        m.tokens.includes('tok_u_senior'),
      );
      expect(toSender?.notification?.title).toBe('Lan is handling it');
    });

    test('cùng một người nhận chạy hai lần chỉ gửi một lần', async () => {
      await seed();
      const messaging = new FakeMessaging();
      await handleSosAckCreated(ackArgs(messaging));
      const second = await handleSosAckCreated(ackArgs(messaging));
      expect(second.attemptedTokens).toBe(0);
      expect(messaging.sent).toHaveLength(2);
    });

    test('người thứ hai nhận thì vẫn báo, không báo lại cho người thứ nhất là người gửi', async () => {
      await seed();
      const messaging = new FakeMessaging();
      await handleSosAckCreated(ackArgs(messaging, 'u_lan'));
      await handleSosAckCreated(ackArgs(messaging, 'u_minh'));
      expect(messaging.sent).toHaveLength(4);
      const minhAck = messaging.sent.slice(2);
      expect(minhAck.flatMap((m) => m.tokens)).not.toContain('tok_u_minh');
      expect(minhAck.flatMap((m) => m.tokens)).toContain('tok_u_lan');
    });

    test('SOS thử: không gửi gì', async () => {
      await seed({ isTest: true });
      const messaging = new FakeMessaging();
      const res = await handleSosAckCreated(ackArgs(messaging));
      expect(res.attemptedTokens).toBe(0);
      expect(messaging.sent).toHaveLength(0);
    });

    test('SOS đã quá 30 phút: không gửi gì', async () => {
      await seed();
      const messaging = new FakeMessaging();
      const res = await handleSosAckCreated({
        ...ackArgs(messaging),
        nowDate: new Date(Date.now() + SOS_MAX_EVENT_AGE_MS + 60_000),
      });
      expect(res.attemptedTokens).toBe(0);
      expect(messaging.sent).toHaveLength(0);
    });

    test('người gửi tự nhận hoặc người ngoài nhà nhận: không gửi gì', async () => {
      await seed();
      const messaging = new FakeMessaging();
      await handleSosAckCreated(ackArgs(messaging, 'u_senior'));
      await handleSosAckCreated(ackArgs(messaging, 'u_stranger'));
      expect(messaging.sent).toHaveLength(0);
    });

    test('gửi hỏng hết vì lỗi tạm thời: ném lỗi để chạy lại, lần sau gửi được', async () => {
      await seed();
      const broken = new FakeMessaging();
      broken.nextResponseFactory = (msg) => ({
        successCount: 0,
        failureCount: msg.tokens.length,
        responses: msg.tokens.map(() => ({
          success: false,
          error: { code: 'messaging/internal-error', message: 'x' } as never,
        })),
      });
      await expect(handleSosAckCreated(ackArgs(broken))).rejects.toBeInstanceOf(
        SosRetryableError,
      );
      const marker = await db
        .doc('families/F1/sentReminders/sosack_a1_u_lan')
        .get();
      expect(marker.exists).toBe(false);

      const ok = new FakeMessaging();
      const res = await handleSosAckCreated(ackArgs(ok));
      expect(res.successCount).toBe(2);
    });

    test('gửi cho người phát SOS xong nhưng gửi cho người khác lỗi tạm thời: thử lại không gửi trùng cho người phát', async () => {
      await seed();
      const partialFail = new FakeMessaging();
      partialFail.nextResponseFactory = (msg) => ({
        successCount: msg.tokens.includes('tok_u_senior') ? 1 : 0,
        failureCount: msg.tokens.includes('tok_u_senior') ? 0 : msg.tokens.length,
        responses: msg.tokens.map((tok) =>
          tok === 'tok_u_senior'
            ? { success: true, messageId: 'ok_sender' }
            : {
                success: false,
                error: { code: 'messaging/internal-error', message: 'transient' } as never,
              },
        ),
      });

      await expect(
        handleSosAckCreated(ackArgs(partialFail)),
      ).rejects.toBeInstanceOf(SosRetryableError);

      const markerAfterFail = (
        await db.doc('families/F1/sentReminders/sosack_a1_u_lan').get()
      ).data();
      expect(markerAfterFail?.senderDone).toBe(true);
      expect(markerAfterFail?.status).toBe('sending');

      const retryOk = new FakeMessaging();
      const retryRes = await handleSosAckCreated(ackArgs(retryOk));
      expect(retryRes.successCount).toBe(1);
      expect(retryOk.sent).toHaveLength(1);
      expect(retryOk.sent[0].tokens).toEqual(['tok_u_minh']);
      expect(
        (await db.doc('families/F1/sentReminders/sosack_a1_u_lan').get()).data()
          ?.status,
      ).toBe('sent');
    });
  });
});
