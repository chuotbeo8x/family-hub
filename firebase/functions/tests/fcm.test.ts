/**
 * Test riêng cho fcm.ts (gửi thông báo đẩy), chạy không cần emulator:
 * Firestore và FCM đều là bản giả trong bộ nhớ, nên kiểm được cả những
 * nhánh khó dựng trên emulator (FCM báo lỗi khác, xoá token thất bại...).
 * Luồng SOS thật (qua emulator) vẫn ở sos.test.ts.
 */
import type { Firestore } from 'firebase-admin/firestore';
import type { BatchResponse, MulticastMessage } from 'firebase-admin/messaging';
import { describe, expect, test } from 'vitest';
import {
  buildMulticast,
  parseClockMinutes,
  sendPushToUids,
  shouldSuppressByQuietHours,
  WEB_APP_URL,
  type DeviceDoc,
  type MessagingLike,
  type SendPushParams,
} from '../src/fcm';

// 12:00 trưa giờ Việt Nam (UTC+7) — ngoài mọi giờ yên tĩnh dùng trong file.
const NOON_VN = new Date('2026-12-09T05:00:00Z');
// 23:30 giờ Việt Nam.
const LATE_NIGHT_VN = new Date('2026-12-09T16:30:00Z');

interface FakeDeviceRef {
  path: string;
  updates: Record<string, unknown>[];
  failUpdate: boolean;
  update(data: Record<string, unknown>): Promise<void>;
}

/** Firestore giả: chỉ đủ cho `collection('users/{uid}/devices').get()`. */
class FakeDb {
  readonly devices = new Map<string, Map<string, DeviceDoc>>();
  readonly refs = new Map<string, FakeDeviceRef>();
  readonly readPaths: string[] = [];

  addDevice(uid: string, id: string, data: DeviceDoc): FakeDeviceRef {
    const path = `users/${uid}/devices`;
    if (!this.devices.has(path)) this.devices.set(path, new Map());
    this.devices.get(path)!.set(id, data);
    const ref: FakeDeviceRef = {
      path: `${path}/${id}`,
      updates: [],
      failUpdate: false,
      async update(patch) {
        if (this.failUpdate) throw new Error('NOT_FOUND');
        this.updates.push(patch);
      },
    };
    this.refs.set(ref.path, ref);
    return ref;
  }

  collection(path: string) {
    return {
      get: async () => {
        this.readPaths.push(path);
        const docs = [...(this.devices.get(path) ?? new Map()).entries()].map(
          ([id, data]) => ({
            data: () => data,
            ref: this.refs.get(`${path}/${id}`),
          }),
        );
        return { docs };
      },
    };
  }

  asFirestore(): Firestore {
    return this as unknown as Firestore;
  }
}

type TokenResult = 'ok' | { code: string };

class FakeMessaging implements MessagingLike {
  readonly sent: MulticastMessage[] = [];
  /** Kết quả cho từng token; không ghi thì coi như gửi được. */
  readonly results = new Map<string, TokenResult>();

  async sendEachForMulticast(msg: MulticastMessage): Promise<BatchResponse> {
    this.sent.push(msg);
    const responses = msg.tokens.map((token, i) => {
      const r = this.results.get(token) ?? 'ok';
      if (r === 'ok') return { success: true, messageId: `m_${i}` };
      return {
        success: false,
        error: { code: r.code, message: r.code } as never,
      };
    });
    const successCount = responses.filter((r) => r.success).length;
    return {
      successCount,
      failureCount: responses.length - successCount,
      responses,
    };
  }

  allTokens(): string[] {
    return this.sent.flatMap((m) => m.tokens);
  }
}

function params(overrides: Partial<SendPushParams> = {}): SendPushParams {
  return {
    uids: ['u1'],
    title: 'Việc mới',
    body: 'Anh Hùng giao cho bạn một việc',
    channelId: 'family_hub_tasks',
    data: { type: 'task' },
    nowDate: NOON_VN,
    ...overrides,
  };
}

describe('parseClockMinutes', () => {
  test('đọc đúng giờ:phút hợp lệ, kể cả một chữ số giờ và khoảng trắng', () => {
    expect(parseClockMinutes('00:00')).toBe(0);
    expect(parseClockMinutes('7:05')).toBe(7 * 60 + 5);
    expect(parseClockMinutes(' 22:30 ')).toBe(22 * 60 + 30);
    expect(parseClockMinutes('23:59')).toBe(23 * 60 + 59);
  });

  test('trả null với giờ sai hoặc không phải chuỗi', () => {
    for (const raw of [
      '24:00',
      '12:60',
      '7:5',
      '123:00',
      '12-30',
      '',
      'abc',
      '-1:00',
      null,
      undefined,
      720,
      {},
    ]) {
      expect(parseClockMinutes(raw), String(raw)).toBeNull();
    }
  });
});

describe('shouldSuppressByQuietHours — trường hợp biên', () => {
  test('khoảng trong ngày 13:00–14:00 tính cả hai đầu', () => {
    const d = { quietHoursEnabled: true, quietStart: '13:00', quietEnd: '14:00' };
    expect(shouldSuppressByQuietHours(d, 12 * 60 + 59)).toBe(false);
    expect(shouldSuppressByQuietHours(d, 13 * 60)).toBe(true);
    expect(shouldSuppressByQuietHours(d, 14 * 60)).toBe(true);
    expect(shouldSuppressByQuietHours(d, 14 * 60 + 1)).toBe(false);
  });

  test('giờ sai, thiếu giờ hoặc công tắc không phải true thì không chặn', () => {
    const at = 23 * 60;
    expect(
      shouldSuppressByQuietHours(
        { quietHoursEnabled: true, quietStart: '25:00', quietEnd: '06:00' },
        at,
      ),
    ).toBe(false);
    expect(
      shouldSuppressByQuietHours({ quietHoursEnabled: true, quietStart: '22:00' }, at),
    ).toBe(false);
    expect(
      shouldSuppressByQuietHours(
        { quietHoursEnabled: 'true', quietStart: '22:00', quietEnd: '06:00' },
        at,
      ),
    ).toBe(false);
  });

  test('số phút lạ (NaN, âm, quá 1 ngày) không làm hỏng phép tính', () => {
    const d = { quietHoursEnabled: true, quietStart: '22:00', quietEnd: '06:00' };
    expect(shouldSuppressByQuietHours(d, Number.NaN)).toBe(false);
    expect(shouldSuppressByQuietHours(d, Number.POSITIVE_INFINITY)).toBe(false);
    // -60 phút = 23:00 hôm trước; 1440 + 60 = 01:00 hôm sau.
    expect(shouldSuppressByQuietHours(d, -60)).toBe(true);
    expect(shouldSuppressByQuietHours(d, 1440 + 60)).toBe(true);
    expect(shouldSuppressByQuietHours(d, 1440 + 12 * 60)).toBe(false);
  });
});

describe('sendPushToUids', () => {
  test('không có người nhận (rỗng hoặc toàn khoảng trắng): không đọc Firestore, không gửi', async () => {
    const db = new FakeDb();
    const fcm = new FakeMessaging();
    const res = await sendPushToUids(
      db.asFirestore(),
      fcm,
      params({ uids: ['', '   '] }),
    );
    expect(res).toEqual({
      attemptedTokens: 0,
      successCount: 0,
      failureCount: 0,
      removedTokenCount: 0,
    });
    expect(db.readPaths).toEqual([]);
    expect(fcm.sent).toEqual([]);
  });

  test('uid trùng hoặc có khoảng trắng chỉ đọc và gửi một lần', async () => {
    const db = new FakeDb();
    db.addDevice('u1', 'd1', { fcmToken: 'tok_1' });
    const fcm = new FakeMessaging();
    const res = await sendPushToUids(
      db.asFirestore(),
      fcm,
      params({ uids: ['u1', ' u1 ', 'u1'] }),
    );
    expect(db.readPaths).toEqual(['users/u1/devices']);
    expect(fcm.allTokens()).toEqual(['tok_1']);
    expect(res.attemptedTokens).toBe(1);
    expect(res.successCount).toBe(1);
  });

  test('máy không có token (thiếu, rỗng, sai kiểu) bị bỏ qua; người dùng không có máy nào thì không gửi', async () => {
    const db = new FakeDb();
    db.addDevice('u1', 'd_none', {});
    db.addDevice('u1', 'd_blank', { fcmToken: '  ' });
    db.addDevice('u1', 'd_num', { fcmToken: 123 });
    const fcm = new FakeMessaging();
    const res = await sendPushToUids(
      db.asFirestore(),
      fcm,
      params({ uids: ['u1', 'u_no_devices'] }),
    );
    expect(res.attemptedTokens).toBe(0);
    expect(fcm.sent).toEqual([]);
  });

  test('token có khoảng trắng hai đầu được cắt trước khi gửi', async () => {
    const db = new FakeDb();
    db.addDevice('u1', 'd1', { fcmToken: '  tok_space  ' });
    const fcm = new FakeMessaging();
    await sendPushToUids(db.asFirestore(), fcm, params());
    expect(fcm.allTokens()).toEqual(['tok_space']);
  });

  test('tắt loại thông báo (categoryKey = false) thì máy đó không nhận; thiếu công tắc coi như bật', async () => {
    const db = new FakeDb();
    db.addDevice('u1', 'd_off', { fcmToken: 'tok_off', notifyTasks: false });
    db.addDevice('u1', 'd_on', { fcmToken: 'tok_on', notifyTasks: true });
    db.addDevice('u1', 'd_unset', { fcmToken: 'tok_unset' });
    // Công tắc của loại khác không ảnh hưởng.
    db.addDevice('u1', 'd_other', { fcmToken: 'tok_other', notifyMessages: false });
    const fcm = new FakeMessaging();
    const res = await sendPushToUids(
      db.asFirestore(),
      fcm,
      params({ categoryKey: 'notifyTasks' }),
    );
    expect(fcm.allTokens().sort()).toEqual(['tok_on', 'tok_other', 'tok_unset']);
    expect(res.attemptedTokens).toBe(3);
  });

  test('không truyền categoryKey thì công tắc loại không chặn gì', async () => {
    const db = new FakeDb();
    db.addDevice('u1', 'd1', { fcmToken: 'tok_1', notifyTasks: false });
    const fcm = new FakeMessaging();
    await sendPushToUids(db.asFirestore(), fcm, params());
    expect(fcm.allTokens()).toEqual(['tok_1']);
  });

  test('giờ yên tĩnh tính theo giờ Việt Nam: 23:30 VN bị chặn, 12:00 VN thì gửi', async () => {
    const db = new FakeDb();
    db.addDevice('u1', 'd_quiet', {
      fcmToken: 'tok_quiet',
      quietHoursEnabled: true,
      quietStart: '22:00',
      quietEnd: '06:30',
    });
    db.addDevice('u1', 'd_awake', { fcmToken: 'tok_awake' });

    const night = new FakeMessaging();
    await sendPushToUids(
      db.asFirestore(),
      night,
      params({ nowDate: LATE_NIGHT_VN }),
    );
    expect(night.allTokens()).toEqual(['tok_awake']);

    const noon = new FakeMessaging();
    await sendPushToUids(db.asFirestore(), noon, params({ nowDate: NOON_VN }));
    expect(noon.allTokens().sort()).toEqual(['tok_awake', 'tok_quiet']);
  });

  test('tất cả máy đều đang yên tĩnh: không gọi FCM, trả 0', async () => {
    const db = new FakeDb();
    db.addDevice('u1', 'd1', {
      fcmToken: 'tok_1',
      quietHoursEnabled: true,
      quietStart: '22:00',
      quietEnd: '06:30',
    });
    const fcm = new FakeMessaging();
    const res = await sendPushToUids(
      db.asFirestore(),
      fcm,
      params({ nowDate: LATE_NIGHT_VN }),
    );
    expect(fcm.sent).toEqual([]);
    expect(res.attemptedTokens).toBe(0);
  });

  test('bodyForDevice: máy cùng nội dung gộp chung một lần gửi, khác nội dung tách riêng', async () => {
    const db = new FakeDb();
    db.addDevice('u1', 'd1', { fcmToken: 'tok_show_1', showDmPreviewOnLockScreen: true });
    db.addDevice('u2', 'd2', { fcmToken: 'tok_show_2', showDmPreviewOnLockScreen: true });
    db.addDevice('u3', 'd3', { fcmToken: 'tok_hide', showDmPreviewOnLockScreen: false });
    const fcm = new FakeMessaging();
    const res = await sendPushToUids(
      db.asFirestore(),
      fcm,
      params({
        uids: ['u1', 'u2', 'u3'],
        body: 'Bạn có tin nhắn mới',
        bodyForDevice: (d) =>
          d.showDmPreviewOnLockScreen === true ? 'Tối nay về ăn cơm nhé' : 'Bạn có tin nhắn mới',
      }),
    );
    expect(fcm.sent).toHaveLength(2);
    const byBody = new Map(fcm.sent.map((m) => [m.notification?.body, m.tokens]));
    expect(byBody.get('Tối nay về ăn cơm nhé')?.sort()).toEqual(['tok_show_1', 'tok_show_2']);
    expect(byBody.get('Bạn có tin nhắn mới')).toEqual(['tok_hide']);
    expect(res.attemptedTokens).toBe(3);
    expect(res.successCount).toBe(3);
  });

  test('text: mỗi máy nhận câu theo ngôn ngữ của máy, thiếu hoặc lạ thì tiếng Việt', async () => {
    const db = new FakeDb();
    db.addDevice('u1', 'd1', { fcmToken: 'tok_vi' });
    db.addDevice('u2', 'd2', { fcmToken: 'tok_en', language: 'en' });
    db.addDevice('u3', 'd3', { fcmToken: 'tok_en_us', language: 'en-US' });
    db.addDevice('u4', 'd4', { fcmToken: 'tok_fr', language: 'fr' });
    const fcm = new FakeMessaging();
    const seen: string[] = [];
    const res = await sendPushToUids(
      db.asFirestore(),
      fcm,
      params({
        uids: ['u1', 'u2', 'u3', 'u4'],
        text: (lang, device) => {
          seen.push(`${String(device.fcmToken)}:${lang}`);
          return lang === 'en'
            ? { title: 'New task', body: 'Hung gave you a task' }
            : { title: 'Việc mới', body: 'Anh Hùng giao cho bạn một việc' };
        },
      }),
    );
    expect(seen.sort()).toEqual([
      'tok_en:en',
      'tok_en_us:en',
      'tok_fr:vi',
      'tok_vi:vi',
    ]);
    expect(fcm.sent).toHaveLength(2);
    const byTitle = new Map(fcm.sent.map((m) => [m.notification?.title, m]));
    expect(byTitle.get('New task')?.tokens.sort()).toEqual(['tok_en', 'tok_en_us']);
    expect(byTitle.get('New task')?.notification?.body).toBe('Hung gave you a task');
    expect(byTitle.get('Việc mới')?.tokens.sort()).toEqual(['tok_fr', 'tok_vi']);
    expect(res.attemptedTokens).toBe(4);
  });

  test('máy cùng nội dung nhưng khác tiêu đề vẫn gửi riêng', async () => {
    const db = new FakeDb();
    db.addDevice('u1', 'd1', { fcmToken: 'tok_a', language: 'vi' });
    db.addDevice('u2', 'd2', { fcmToken: 'tok_b', language: 'en' });
    const fcm = new FakeMessaging();
    await sendPushToUids(
      db.asFirestore(),
      fcm,
      params({
        uids: ['u1', 'u2'],
        text: (lang) => ({ title: lang === 'en' ? 'Hi' : 'Chào', body: 'Gia Ký' }),
      }),
    );
    expect(fcm.sent).toHaveLength(2);
    expect(fcm.sent.map((m) => m.notification?.title).sort()).toEqual(['Chào', 'Hi']);
  });

  test('thông báo thường: ưu tiên normal trên Android và web, không bắt bấm mới tắt', async () => {
    const db = new FakeDb();
    db.addDevice('u1', 'd1', { fcmToken: 'tok_1' });
    const fcm = new FakeMessaging();
    await sendPushToUids(db.asFirestore(), fcm, params());
    const msg = fcm.sent[0];
    expect(msg.notification).toEqual({
      title: 'Việc mới',
      body: 'Anh Hùng giao cho bạn một việc',
    });
    expect(msg.android?.priority).toBe('normal');
    expect(msg.android?.notification?.channelId).toBe('family_hub_tasks');
    expect(msg.webpush?.headers?.Urgency).toBe('normal');
    expect(msg.webpush?.notification?.requireInteraction).toBe(false);
    expect(msg.webpush?.fcmOptions?.link).toBe(WEB_APP_URL);
  });

  test('dữ liệu kèm theo luôn là chuỗi (FCM từ chối giá trị khác chuỗi)', async () => {
    const db = new FakeDb();
    db.addDevice('u1', 'd1', { fcmToken: 'tok_1' });
    const fcm = new FakeMessaging();
    await sendPushToUids(
      db.asFirestore(),
      fcm,
      params({
        data: {
          type: 'task',
          count: 3 as unknown as string,
          missing: null as unknown as string,
          gone: undefined as unknown as string,
        },
      }),
    );
    expect(fcm.sent[0].data).toEqual({
      type: 'task',
      count: '3',
      missing: '',
      gone: '',
    });
  });

  test('chỉ xoá token khi FCM báo token hết hạn/sai; lỗi tạm thời (quá tải, mạng) thì giữ', async () => {
    const db = new FakeDb();
    const dead = db.addDevice('u1', 'd_dead', { fcmToken: 'tok_dead' });
    const invalid = db.addDevice('u1', 'd_invalid', { fcmToken: 'tok_invalid' });
    const busy = db.addDevice('u1', 'd_busy', { fcmToken: 'tok_busy' });
    const ok = db.addDevice('u1', 'd_ok', { fcmToken: 'tok_ok' });
    const fcm = new FakeMessaging();
    fcm.results.set('tok_dead', { code: 'messaging/registration-token-not-registered' });
    fcm.results.set('tok_invalid', { code: 'messaging/invalid-registration-token' });
    fcm.results.set('tok_busy', { code: 'messaging/server-unavailable' });

    const res = await sendPushToUids(db.asFirestore(), fcm, params());

    expect(res).toEqual({
      attemptedTokens: 4,
      successCount: 1,
      failureCount: 3,
      removedTokenCount: 2,
    });
    expect(dead.updates).toHaveLength(1);
    expect(Object.keys(dead.updates[0])).toEqual(['fcmToken']);
    expect(invalid.updates).toHaveLength(1);
    expect(busy.updates).toEqual([]);
    expect(ok.updates).toEqual([]);
  });

  test('xoá token hỏng thất bại (máy vừa bị xoá) thì bỏ qua, không văng lỗi và không đếm', async () => {
    const db = new FakeDb();
    const gone = db.addDevice('u1', 'd_gone', { fcmToken: 'tok_gone' });
    gone.failUpdate = true;
    const dead = db.addDevice('u1', 'd_dead', { fcmToken: 'tok_dead' });
    const fcm = new FakeMessaging();
    fcm.results.set('tok_gone', { code: 'registration-token-not-registered' });
    fcm.results.set('tok_dead', { code: 'invalid-registration-token' });

    const res = await sendPushToUids(db.asFirestore(), fcm, params());

    expect(res.failureCount).toBe(2);
    expect(res.removedTokenCount).toBe(1);
    expect(dead.updates).toHaveLength(1);
  });

  test('hơn 500 máy: chia nhiều lần gửi, token hỏng ở lần sau vẫn xoá đúng máy', async () => {
    const db = new FakeDb();
    const refs: FakeDeviceRef[] = [];
    for (let i = 0; i < 1001; i++) {
      refs.push(db.addDevice(`u${i}`, 'd', { fcmToken: `tok_${i}` }));
    }
    const fcm = new FakeMessaging();
    // Token cuối nằm ở lần gửi thứ ba, vị trí 0 trong lần đó.
    fcm.results.set('tok_1000', { code: 'messaging/registration-token-not-registered' });
    const res = await sendPushToUids(
      db.asFirestore(),
      fcm,
      params({ uids: refs.map((_, i) => `u${i}`) }),
    );
    expect(fcm.sent.map((m) => m.tokens.length)).toEqual([500, 500, 1]);
    expect(res.attemptedTokens).toBe(1001);
    expect(res.successCount).toBe(1000);
    expect(res.removedTokenCount).toBe(1);
    expect(refs[1000].updates).toHaveLength(1);
    expect(refs[0].updates).toEqual([]);
  });

  test('buildMulticast gắn apns sound và time-sensitive cho tin khẩn cấp', () => {
    const emergency = buildMulticast({
      tokens: ['tok_ios'],
      title: 'SOS',
      body: 'Khẩn',
      data: { type: 'sos' },
      channelId: 'family_hub_emergency',
      isEmergency: true,
    });
    expect(emergency.apns?.headers).toEqual({
      'apns-priority': '10',
    });
    expect(emergency.apns?.payload?.aps).toMatchObject({
      sound: 'default',
      'interruption-level': 'time-sensitive',
    });

    const normal = buildMulticast({
      tokens: ['tok_ios'],
      title: 'Nhắc',
      body: 'Việc',
      data: { type: 'anniversary' },
      channelId: 'family_hub_reminders',
      isEmergency: false,
    });
    expect(normal.apns?.headers).toEqual({
      'apns-priority': '5',
    });
    expect(normal.apns?.payload?.aps).toMatchObject({
      sound: 'default',
    });
    expect(
      (normal.apns?.payload?.aps as Record<string, unknown>)['interruption-level'],
    ).toBeUndefined();
  });
});
