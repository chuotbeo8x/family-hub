import { getApps, initializeApp } from 'firebase-admin/app';
import {
  getFirestore,
  Query,
  type Firestore,
  type QuerySnapshot,
} from 'firebase-admin/firestore';
import type { BatchResponse, MulticastMessage } from 'firebase-admin/messaging';
import { afterEach, beforeAll, beforeEach, describe, expect, test, vi } from 'vitest';
import type { MessagingLike } from '../src/fcm';
import * as functionsIndex from '../src/index';
import { runDailyRemindersForDate } from '../src/daily_reminders';

const PROJECT_ID = 'demo-familyhub';

if (getApps().length === 0) {
  initializeApp({ projectId: PROJECT_ID });
}

const db = getFirestore();
const EMOJI_RE = /[\p{Extended_Pictographic}\u2600-\u27BF]/u;

class FakeMessaging implements MessagingLike {
  readonly sent: MulticastMessage[] = [];

  async sendEachForMulticast(msg: MulticastMessage): Promise<BatchResponse> {
    this.sent.push(msg);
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

function expectNoEmoji(msg: MulticastMessage): void {
  expect(msg.notification?.title).toBeTruthy();
  expect(msg.notification?.body).toBeTruthy();
  expect(EMOJI_RE.test(msg.notification?.title ?? '')).toBe(false);
  expect(EMOJI_RE.test(msg.notification?.body ?? '')).toBe(false);
}

function expectValidStandardData(
  data: Record<string, string> | undefined,
  expected: {
    type: 'anniversary' | 'vehicle';
    space: 'clan' | 'family';
    targetId: string;
    familyId: string;
    clanId: string;
  },
): void {
  expect(data).toEqual({
    type: expected.type,
    space: expected.space,
    targetId: expected.targetId,
    familyId: expected.familyId,
    clanId: expected.clanId,
    alertId: '',
  });
  for (const val of Object.values(data ?? {})) {
    expect(typeof val).toBe('string');
  }
}

describe('Cloud Functions daily_reminders.ts', () => {
  beforeAll(() => {
    if (!process.env.FIRESTORE_EMULATOR_HOST) {
      throw new Error('Cần chạy với FIRESTORE_EMULATOR_HOST');
    }
  });

  beforeEach(async () => {
    await clearEmulatorFirestore();
  });

  afterEach(() => {
    vi.restoreAllMocks();
  });

  test('index.ts export sendDailyReminders và runDailyRemindersForDate', () => {
    expect(functionsIndex.sendDailyReminders).toBeDefined();
    expect(functionsIndex.runDailyRemindersForDate).toBeDefined();
  });

  test('nhắc ngày giỗ trong clans/{cid}/clanPersons theo đúng value.anniversaryRemindDaysBefore ở spaceSettings/value và đúng ngày giỗ', async () => {
    // Ngày 25/10/2026 Âm lịch = 03/12/2026 Dương lịch.
    await db.doc('clans/C1/spaceSettings/value').set({
      value: {
        space: 'clan',
        name: 'Họ Nguyễn',
        anniversaryRemindDaysBefore: 5,
      },
    });
    await db.doc('clans/C1/members/u_c1').set({
      personId: 'm_c1',
      name: 'Anh Minh',
      level: 'admin',
    });
    await db.doc('users/u_c1/devices/d1').set({
      fcmToken: 'tok_c1',
      platform: 'android',
      notifyAnniversary: true,
    });
    await db.doc('clans/C1/clanPersons/p_cu').set({
      id: 'p_cu',
      name: 'Nguyễn Văn Cụ',
      relation: 'Cụ tổ',
      isAlive: false,
      deathLunarDay: 25,
      deathLunarMonth: 10,
      deathLunarLeap: false,
      deathAnniversaryLunar: '25/10 Âm',
    });
    // Người còn sống không được nhắc giỗ dù có ngày âm.
    await db.doc('clans/C1/clanPersons/p_alive').set({
      id: 'p_alive',
      name: 'Nguyễn Văn Sống',
      relation: 'Chú',
      isAlive: true,
      deathLunarDay: 25,
      deathLunarMonth: 10,
      deathLunarLeap: false,
    });

    // Họ C2 không có spaceSettings -> mặc định 3 ngày trước và 0 ngày.
    await db.doc('clans/C2/members/u_c2').set({
      personId: 'm_c2',
      name: 'Chú Tùng',
      level: 'member',
    });
    await db.doc('users/u_c2/devices/d1').set({
      fcmToken: 'tok_c2',
      platform: 'ios',
      notifyAnniversary: true,
    });
    await db.doc('clans/C2/clanPersons/p_ba').set({
      id: 'p_ba',
      name: 'Lê Thị Cúc',
      relation: 'Bà nội',
      isAlive: false,
      deathLunarDay: 25,
      deathLunarMonth: 10,
      deathLunarLeap: false,
    });

    // 1. Trước 5 ngày: 28/11/2026 07:30 VN (00:30 UTC) -> chỉ C1 gửi, C2 chưa.
    const msg5 = new FakeMessaging();
    const res5 = await runDailyRemindersForDate(
      db,
      msg5,
      new Date('2026-11-28T00:30:00.000Z'),
    );
    expect(res5.sent).toBe(1);
    expect(msg5.sent).toHaveLength(1);
    expect(msg5.sent[0].tokens).toEqual(['tok_c1']);
    expect(msg5.sent[0].android?.notification?.channelId).toBe(
      'family_hub_reminders',
    );
    expect(msg5.sent[0].android?.priority).toBe('normal');
    expectValidStandardData(msg5.sent[0].data, {
      type: 'anniversary',
      space: 'clan',
      targetId: 'p_cu',
      familyId: '',
      clanId: 'C1',
    });
    expect(msg5.sent[0].notification?.title).toContain('Nguyễn Văn Cụ');
    expectNoEmoji(msg5.sent[0]);

    // 2. Trước 3 ngày: 30/11/2026 07:30 VN -> chỉ C2 (mặc định 3) gửi, C1 không gửi.
    const msg3 = new FakeMessaging();
    const res3 = await runDailyRemindersForDate(
      db,
      msg3,
      new Date('2026-11-30T00:30:00.000Z'),
    );
    expect(res3.sent).toBe(1);
    expect(msg3.sent).toHaveLength(1);
    expect(msg3.sent[0].tokens).toEqual(['tok_c2']);
    expectValidStandardData(msg3.sent[0].data, {
      type: 'anniversary',
      space: 'clan',
      targetId: 'p_ba',
      familyId: '',
      clanId: 'C2',
    });
    expectNoEmoji(msg3.sent[0]);

    // 3. Đúng ngày giỗ: 03/12/2026 07:30 VN -> cả C1 và C2 đều gửi.
    const msg0 = new FakeMessaging();
    const res0 = await runDailyRemindersForDate(
      db,
      msg0,
      new Date('2026-12-03T00:30:00.000Z'),
    );
    expect(res0.sent).toBe(2);
    expect(msg0.sent).toHaveLength(2);
    const tokens0 = msg0.sent.flatMap((m) => m.tokens);
    expect(tokens0).toContain('tok_c1');
    expect(tokens0).toContain('tok_c2');
    for (const m of msg0.sent) {
      expectNoEmoji(m);
    }

    // 4. Khi đặt anniversaryRemindDaysBefore = 0 -> chỉ gửi đúng 1 lần trong ngày giỗ, không gửi trùng.
    await db.doc('clans/C3/spaceSettings/value').set({
      value: { anniversaryRemindDaysBefore: 0 },
    });
    await db.doc('clans/C3/members/u_c3').set({
      personId: 'm_c3',
      name: 'Cô Lan',
      level: 'admin',
    });
    await db.doc('users/u_c3/devices/d1').set({
      fcmToken: 'tok_c3',
      platform: 'android',
      notifyAnniversary: true,
    });
    await db.doc('clans/C3/clanPersons/p_ong').set({
      id: 'p_ong',
      name: 'Trần Văn Ông',
      relation: 'Ông',
      isAlive: false,
      deathLunarDay: 26,
      deathLunarMonth: 10,
      deathLunarLeap: false,
    });
    // 26/10/2026 Âm = 04/12/2026 Dương
    const msgZero = new FakeMessaging();
    const resZero = await runDailyRemindersForDate(
      db,
      msgZero,
      new Date('2026-12-04T00:30:00.000Z'),
    );
    expect(resZero.sent).toBe(1);
    expect(msgZero.sent).toHaveLength(1);
    expect(msgZero.sent[0].tokens).toEqual(['tok_c3']);
  });

  test('nhắc customEvents lặp âm lịch khi remindBefore == null và BỎ QUA khi remindBefore != null để không trùng máy', async () => {
    await db.doc('clans/C1/members/u_c1').set({
      personId: 'm_c1',
      name: 'Anh Minh',
      level: 'admin',
    });
    await db.doc('users/u_c1/devices/d1').set({
      fcmToken: 'tok_c1',
      platform: 'android',
      notifyAnniversary: true,
    });
    await db.doc('families/F1/members/u_f1').set({
      personId: 'm_f1',
      name: 'Chị Mai',
      level: 'member',
    });
    await db.doc('users/u_f1/devices/d1').set({
      fcmToken: 'tok_f1',
      platform: 'android',
      notifyAnniversary: true,
    });

    // 25/10/2026 Âm = 03/12/2026 Dương -> nhắc trước 3 ngày vào 30/11/2026.
    await db.doc('clans/C1/customEvents/ev_clan_no_alarm').set({
      id: 'ev_clan_no_alarm',
      title: 'Giỗ Tổ chi 2',
      day: 3,
      month: 12,
      year: 2026,
      lunarLabel: '25/10 âm lịch',
      lunarDay: 25,
      lunarMonth: 10,
      lunarLeap: false,
      repeatYearlyLunar: true,
      spaceOwner: 'clan',
    });
    await db.doc('families/F1/customEvents/ev_fam_no_alarm').set({
      id: 'ev_fam_no_alarm',
      title: 'Giỗ Ông Ngoại',
      day: 3,
      month: 12,
      year: 2026,
      lunarLabel: '25/10 âm lịch',
      lunarDay: 25,
      lunarMonth: 10,
      lunarLeap: false,
      repeatYearlyLunar: true,
      remindBefore: null,
      spaceOwner: 'family',
    });
    // Có remindBefore != null (kể cả 0) -> bỏ qua vì máy đã đặt chuông cục bộ.
    await db.doc('clans/C1/customEvents/ev_clan_with_alarm').set({
      id: 'ev_clan_with_alarm',
      title: 'Sự kiện đã có chuông 60p',
      day: 3,
      month: 12,
      year: 2026,
      lunarLabel: '25/10 âm lịch',
      lunarDay: 25,
      lunarMonth: 10,
      lunarLeap: false,
      repeatYearlyLunar: true,
      remindBefore: 60,
      spaceOwner: 'clan',
    });
    await db.doc('families/F1/customEvents/ev_fam_zero_alarm').set({
      id: 'ev_fam_zero_alarm',
      title: 'Sự kiện đã có chuông đúng giờ',
      day: 3,
      month: 12,
      year: 2026,
      lunarLabel: '25/10 âm lịch',
      lunarDay: 25,
      lunarMonth: 10,
      lunarLeap: false,
      repeatYearlyLunar: true,
      remindBefore: 0,
      spaceOwner: 'family',
    });
    // Không phải lặp âm lịch -> bỏ qua.
    await db.doc('families/F1/customEvents/ev_solar_only').set({
      id: 'ev_solar_only',
      title: 'Sinh nhật dương',
      day: 3,
      month: 12,
      year: 2026,
      lunarLabel: '25/10 âm lịch',
      lunarDay: 25,
      lunarMonth: 10,
      repeatYearlyLunar: false,
      repeatYearlySolar: true,
      spaceOwner: 'family',
    });

    const messaging = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      db,
      messaging,
      new Date('2026-11-30T00:30:00.000Z'),
    );

    expect(res.sent).toBe(2);
    expect(messaging.sent).toHaveLength(2);

    const clanMsg = messaging.sent.find(
      (m) => m.data?.targetId === 'ev_clan_no_alarm',
    );
    expect(clanMsg).toBeDefined();
    expect(clanMsg!.tokens).toEqual(['tok_c1']);
    expectValidStandardData(clanMsg!.data, {
      type: 'anniversary',
      space: 'clan',
      targetId: 'ev_clan_no_alarm',
      familyId: '',
      clanId: 'C1',
    });
    expectNoEmoji(clanMsg!);

    const famMsg = messaging.sent.find(
      (m) => m.data?.targetId === 'ev_fam_no_alarm',
    );
    expect(famMsg).toBeDefined();
    expect(famMsg!.tokens).toEqual(['tok_f1']);
    expectValidStandardData(famMsg!.data, {
      type: 'anniversary',
      space: 'family',
      targetId: 'ev_fam_no_alarm',
      familyId: 'F1',
      clanId: '',
    });
    expectNoEmoji(famMsg!);
  });

  test('nhắc hạn đăng kiểm, bảo hiểm, phí đường bộ của vehicles đúng mốc 30, 7 và 1 ngày (theo định dạng dd/mm/yyyy)', async () => {
    await db.doc('families/F1/members/u_hung').set({
      personId: 'm5',
      name: 'Nguyễn Hùng',
      level: 'admin',
    });
    await db.doc('users/u_hung/devices/d1').set({
      fcmToken: 'tok_hung',
      platform: 'android',
      notifyBillsAndVehicles: true,
    });

    // Ngày chạy: 06/12/2026 (giờ VN 07:30 = 2026-12-06T00:30:00Z)
    // +30 ngày = 05/01/2027
    // +7 ngày  = 13/12/2026
    // +1 ngày  = 07/12/2026
    await db.doc('families/F1/vehicles/veh_car').set({
      id: 'veh_car',
      name: 'Toyota Vios',
      plate: '30A-123.45',
      kind: 'car',
      inspectionDue: '05/01/2027',
      insuranceDue: '13/12/2026',
      roadFeeDue: '07/12/2026',
      spaceOwner: 'family',
    });
    await db.doc('families/F1/vehicles/veh_skip').set({
      id: 'veh_skip',
      name: 'Xe không đúng mốc',
      plate: '30A-999.99',
      kind: 'car',
      inspectionDue: '04/01/2027', // 29 ngày
      insuranceDue: '06/12/2026', // 0 ngày
      roadFeeDue: '31/02/2026', // ngày sai
      spaceOwner: 'family',
    });
    await db.doc('families/F1/vehicles/veh_moto').set({
      id: 'veh_moto',
      name: 'Honda Lead',
      plate: '29B1-567.89',
      kind: 'moto',
      inspectionDue: '07/12/2026', // xe máy không nhắc đăng kiểm
      insuranceDue: '13/12/2026', // 7 ngày
      roadFeeDue: '07/12/2026', // xe máy không nhắc phí đường bộ
      spaceOwner: 'family',
    });

    const messaging = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      db,
      messaging,
      new Date('2026-12-06T00:30:00.000Z'),
    );

    expect(res.sent).toBe(4);
    expect(messaging.sent).toHaveLength(4);

    const carMsgs = messaging.sent.filter(
      (m) => m.data?.targetId === 'veh_car',
    );
    expect(carMsgs).toHaveLength(3);
    for (const m of carMsgs) {
      expect(m.tokens).toEqual(['tok_hung']);
      expect(m.android?.notification?.channelId).toBe('family_hub_reminders');
      expectValidStandardData(m.data, {
        type: 'vehicle',
        space: 'family',
        targetId: 'veh_car',
        familyId: 'F1',
        clanId: '',
      });
      expectNoEmoji(m);
    }

    const motoMsgs = messaging.sent.filter(
      (m) => m.data?.targetId === 'veh_moto',
    );
    expect(motoMsgs).toHaveLength(1);
    expect(motoMsgs[0].notification?.title).toContain('Bảo hiểm');
    expectValidStandardData(motoMsgs[0].data, {
      type: 'vehicle',
      space: 'family',
      targetId: 'veh_moto',
      familyId: 'F1',
      clanId: '',
    });
    expectNoEmoji(motoMsgs[0]);
  });

  test('không bao giờ đọc medicineDoses, tasks hoặc vaultDocs trong bộ nhắc hằng ngày', async () => {
    await db.doc('families/F1/members/u_hung').set({
      personId: 'm5',
      name: 'Nguyễn Hùng',
      level: 'admin',
    });
    await db.doc('users/u_hung/devices/d1').set({
      fcmToken: 'tok_hung',
      platform: 'android',
      notifyMedicine: true,
      notifyTasks: true,
      notifyBillsAndVehicles: true,
      notifyAnniversary: true,
    });
    await db.doc('families/F1/medicineDoses/101').set({
      alarmId: 101,
      title: 'Thuốc huyết áp',
      timeLabel: '07:30',
      dosage: '1 viên',
      memberName: 'Bà Hoa',
      alarmEnabled: true,
    });
    await db.doc('families/F1/tasks/t_due').set({
      id: 't_due',
      title: 'Đóng tiền điện',
      dueDate: '06/12/2026',
      dueTime: '08:00',
      completed: false,
      remindBefore: 30,
    });
    await db.doc('families/F1/vaultDocs/vd_1').set({
      id: 'vd_1',
      title: 'CCCD bí mật',
      expiryDate: '05/01/2027',
    });
    await db.doc('families/F1/vehicles/veh_1').set({
      id: 'veh_1',
      name: 'Xe gia đình',
      kind: 'car',
      insuranceDue: '07/12/2026',
    });

    const touchedPaths: string[] = [];
    const spyDb = new Proxy(db, {
      get(target, prop, receiver) {
        if (prop === 'collection' || prop === 'doc' || prop === 'collectionGroup') {
          const orig = Reflect.get(target, prop, target) as (
            path: string,
          ) => unknown;
          return (path: string) => {
            touchedPaths.push(String(path));
            return orig.call(target, path);
          };
        }
        return Reflect.get(target, prop, receiver);
      },
    }) as Firestore;

    const messaging = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      spyDb,
      messaging,
      new Date('2026-12-06T00:30:00.000Z'),
    );

    expect(res.sent).toBe(1);
    expect(messaging.sent).toHaveLength(1);
    expect(messaging.sent[0].data?.type).toBe('vehicle');
    for (const p of touchedPaths) {
      expect(p).not.toContain('medicineDoses');
      expect(p).not.toContain('tasks');
      expect(p).not.toContain('vaultDocs');
    }
  });

  test('chạy lại runDailyRemindersForDate lần thứ hai trong cùng ngày không gửi trùng nhờ sentReminders', async () => {
    await db.doc('clans/C1/members/u_c1').set({
      personId: 'm_c1',
      name: 'Anh Minh',
      level: 'admin',
    });
    await db.doc('users/u_c1/devices/d1').set({
      fcmToken: 'tok_c1',
      platform: 'android',
      notifyAnniversary: true,
    });
    await db.doc('clans/C1/clanPersons/p_cu').set({
      id: 'p_cu',
      name: 'Nguyễn Văn Cụ',
      relation: 'Cụ tổ',
      isAlive: false,
      deathLunarDay: 25,
      deathLunarMonth: 10,
      deathLunarLeap: false,
    });

    await db.doc('families/F1/members/u_f1').set({
      personId: 'm_f1',
      name: 'Nguyễn Hùng',
      level: 'admin',
    });
    await db.doc('users/u_f1/devices/d1').set({
      fcmToken: 'tok_f1',
      platform: 'android',
      notifyBillsAndVehicles: true,
    });
    await db.doc('families/F1/vehicles/veh_1').set({
      id: 'veh_1',
      name: 'Toyota Vios',
      kind: 'car',
      inspectionDue: '07/12/2026', // +1 ngày so với 06/12/2026
    });

    // 06/12/2026 = 28/10 Âm (không giỗ), đổi sang 30/11/2026:
    // Chỉnh giỗ thành 28/10 Âm (= 06/12/2026 Dương) để cùng ngày 06/12 có cả giỗ và xe.
    await db.doc('clans/C1/clanPersons/p_cu').update({
      deathLunarDay: 28,
      deathLunarMonth: 10,
    });

    const msg1 = new FakeMessaging();
    const res1 = await runDailyRemindersForDate(
      db,
      msg1,
      new Date('2026-12-06T00:30:00.000Z'),
    );
    expect(res1.sent).toBe(2);
    expect(res1.skippedDuplicates).toBe(0);
    expect(msg1.sent).toHaveLength(2);

    const clanMarkers = await db.collection('clans/C1/sentReminders').get();
    const famMarkers = await db.collection('families/F1/sentReminders').get();
    expect(clanMarkers.size).toBe(1);
    expect(clanMarkers.docs[0].id.startsWith('2026-12-06_')).toBe(true);
    expect(famMarkers.size).toBe(1);
    expect(famMarkers.docs[0].id.startsWith('2026-12-06_')).toBe(true);

    // Chạy lại lần 2 trong cùng ngày 06/12/2026 (10:00 sáng VN = 03:00 UTC).
    const msg2 = new FakeMessaging();
    const res2 = await runDailyRemindersForDate(
      db,
      msg2,
      new Date('2026-12-06T03:00:00.000Z'),
    );
    expect(res2.sent).toBe(0);
    expect(res2.skippedDuplicates).toBe(2);
    expect(msg2.sent).toHaveLength(0);
  });

  test('bỏ qua thiết bị đã tắt notifyAnniversary hoặc notifyBillsAndVehicles', async () => {
    await db.doc('clans/C1/members/u_1').set({
      personId: 'm1',
      name: 'Người 1',
      level: 'member',
    });
    await db.doc('clans/C1/members/u_2').set({
      personId: 'm2',
      name: 'Người 2',
      level: 'member',
    });
    await db.doc('families/F1/members/u_1').set({
      personId: 'm1',
      name: 'Người 1',
      level: 'admin',
    });
    await db.doc('families/F1/members/u_2').set({
      personId: 'm2',
      name: 'Người 2',
      level: 'member',
    });

    // u_1: tắt giỗ, bật xe
    await db.doc('users/u_1/devices/d1').set({
      fcmToken: 'tok_u1_veh_only',
      platform: 'android',
      notifyAnniversary: false,
      notifyBillsAndVehicles: true,
    });
    // u_2: bật giỗ, tắt xe
    await db.doc('users/u_2/devices/d1').set({
      fcmToken: 'tok_u2_anniv_only',
      platform: 'ios',
      notifyAnniversary: true,
      notifyBillsAndVehicles: false,
    });

    await db.doc('clans/C1/clanPersons/p_cu').set({
      id: 'p_cu',
      name: 'Nguyễn Văn Cụ',
      relation: 'Cụ tổ',
      isAlive: false,
      deathLunarDay: 28,
      deathLunarMonth: 10,
      deathLunarLeap: false,
    });
    await db.doc('families/F1/vehicles/veh_1').set({
      id: 'veh_1',
      name: 'Xe nhà',
      kind: 'car',
      insuranceDue: '07/12/2026',
    });

    const messaging = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      db,
      messaging,
      new Date('2026-12-06T00:30:00.000Z'),
    );

    expect(res.sent).toBe(2);
    const annivMsg = messaging.sent.find((m) => m.data?.type === 'anniversary');
    const vehMsg = messaging.sent.find((m) => m.data?.type === 'vehicle');
    expect(annivMsg?.tokens).toEqual(['tok_u2_anniv_only']);
    expect(vehMsg?.tokens).toEqual(['tok_u1_veh_only']);
  });

  async function seedMemberWithDevice(
    root: 'clans' | 'families',
    spaceId: string,
    uid: string,
  ): Promise<void> {
    await db.doc(`${root}/${spaceId}/members/${uid}`).set({ name: uid });
    await db.doc(`users/${uid}/devices/d1`).set({
      fcmToken: `tok_${uid}`,
      platform: 'android',
      notifyAnniversary: true,
      notifyBillsAndVehicles: true,
    });
  }

  /** Đếm số bản ghi các truy vấn trả về, theo tên bộ sưu tập. */
  function countDocsRead(): Map<string, number> {
    const counts = new Map<string, number>();
    const origGet = Query.prototype.get;
    vi.spyOn(Query.prototype, 'get').mockImplementation(async function (
      this: Query,
    ) {
      const snap = (await origGet.call(this)) as QuerySnapshot;
      for (const doc of snap.docs) {
        const coll = doc.ref.parent.id;
        counts.set(coll, (counts.get(coll) ?? 0) + 1);
      }
      return snap;
    });
    return counts;
  }

  async function seedManyUnrelatedRecords(): Promise<void> {
    const batch = db.batch();
    for (let i = 0; i < 40; i++) {
      // Ngày âm 1..20 tháng 3: không rơi vào khoảng nhắc của tháng 12 dương.
      batch.set(db.doc(`clans/CX/clanPersons/p_${i}`), {
        isAlive: false,
        name: `Cụ ${i}`,
        deathLunarDay: (i % 20) + 1,
        deathLunarMonth: 3,
      });
      batch.set(db.doc(`families/FX/customEvents/e_${i}`), {
        title: `Lễ ${i}`,
        repeatYearlyLunar: true,
        lunarDay: (i % 20) + 1,
        lunarMonth: 3,
      });
      batch.set(db.doc(`families/FX/vehicles/v_${i}`), {
        name: `Xe ${i}`,
        kind: 'car',
        inspectionDue: '15/06/2027',
        roadFeeDue: '16/06/2027',
        insuranceDue: '17/06/2027',
      });
    }
    await batch.commit();
  }

  test('chỉ đọc bản ghi có ngày cần nhắc hôm nay, không quét hết mọi nhà/họ', async () => {
    // Hôm nay 06/12/2026 = 28/10 âm. Họ C9 nhắc trước 10 ngày -> 08/11 âm.
    await seedManyUnrelatedRecords();
    await db.doc('clans/C9/spaceSettings/value').set({
      value: { anniversaryRemindDaysBefore: 10 },
    });
    await seedMemberWithDevice('clans', 'C9', 'u_c9');
    await seedMemberWithDevice('families', 'F9', 'u_f9');
    await db.doc('clans/C9/clanPersons/p_10').set({
      isAlive: false,
      name: 'Cụ Mười',
      deathLunarDay: 8,
      deathLunarMonth: 11,
    });
    await db.doc('clans/C9/clanPersons/p_today').set({
      isAlive: false,
      name: 'Cụ Nay',
      deathLunarDay: 28,
      deathLunarMonth: 10,
    });
    await db.doc('families/F9/customEvents/e_3').set({
      title: 'Cúng rằm',
      repeatYearlyLunar: true,
      lunarDay: 1, // 01/11 âm = 09/12/2026, còn 3 ngày (mặc định)
      lunarMonth: 11,
    });
    await db.doc('families/F9/vehicles/v_due').set({
      name: 'Xe nhà',
      kind: 'car',
      insuranceDue: '7/12/2026', // viết không có số 0 đầu, còn 1 ngày
    });

    const counts = countDocsRead();
    const messaging = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      db,
      messaging,
      new Date('2026-12-06T00:30:00.000Z'),
    );

    expect(res.sent).toBe(4);
    const titles = messaging.sent.map((m) => m.notification?.title).sort();
    expect(titles).toEqual([
      'Bảo hiểm xe sắp hết hạn: Xe nhà',
      'Còn 10 ngày tới giỗ Cụ Mười',
      'Còn 3 ngày tới: Cúng rằm',
      'Hôm nay giỗ Cụ Nay',
    ]);
    // 40 bản ghi mỗi loại không liên quan thì không đọc bản nào.
    expect(counts.get('clanPersons')).toBe(2);
    expect(counts.get('customEvents')).toBe(1);
    expect(counts.get('vehicles')).toBe(1);
    expect(counts.get('spaceSettings')).toBe(1);
  });

  test('giỗ ngày 30 ở tháng thiếu vẫn được nhắc vào ngày 29', async () => {
    // Tháng Chạp năm Bính Ngọ chỉ 29 ngày: giỗ 30/12 âm rơi vào 05/02/2027.
    await seedMemberWithDevice('clans', 'C30', 'u_c30');
    await db.doc('clans/C30/clanPersons/p_30').set({
      isAlive: false,
      name: 'Cụ Ba Mươi',
      deathLunarDay: 30,
      deathLunarMonth: 12,
    });

    const messaging = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      db,
      messaging,
      new Date('2027-02-05T00:30:00.000Z'),
    );

    expect(res.sent).toBe(1);
    expect(messaging.sent[0].notification?.title).toBe('Hôm nay giỗ Cụ Ba Mươi');
  });

  test('chỉ mục chưa dựng xong thì tạm quét hết như cũ, vẫn nhắc đủ', async () => {
    await seedMemberWithDevice('clans', 'C7', 'u_c7');
    await db.doc('clans/C7/clanPersons/p_today').set({
      isAlive: false,
      name: 'Cụ Nay',
      deathLunarDay: 28,
      deathLunarMonth: 10,
    });
    const origGet = Query.prototype.get;
    vi.spyOn(Query.prototype, 'get').mockImplementation(async function (
      this: Query,
    ) {
      // Truy vấn có điều kiện lọc trên collectionGroup cần chỉ mục.
      const proto = (this as unknown as { _queryOptions: { allDescendants: boolean; filters: unknown[] } })._queryOptions;
      if (proto.allDescendants && proto.filters.length > 0) {
        throw Object.assign(new Error('FAILED_PRECONDITION: The query requires an index.'), { code: 9 });
      }
      return origGet.call(this);
    });

    const messaging = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      db,
      messaging,
      new Date('2026-12-06T00:30:00.000Z'),
    );

    expect(res.sent).toBe(1);
    expect(messaging.sent[0].notification?.title).toBe('Hôm nay giỗ Cụ Nay');
  });
});
