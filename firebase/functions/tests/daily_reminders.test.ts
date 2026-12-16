import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore, type Firestore } from 'firebase-admin/firestore';
import type { BatchResponse, MulticastMessage } from 'firebase-admin/messaging';
import { beforeAll, beforeEach, describe, expect, test } from 'vitest';
import type { MessagingLike } from '../src/fcm';
import * as functionsIndex from '../src/index';
import { runDailyRemindersForDate } from '../src/daily_reminders';
import { runDuePendingPushes } from '../src/pending_pushes';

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
    focusDate?: string;
  },
): void {
  expect(data).toEqual({
    type: expected.type,
    space: expected.space,
    targetId: expected.targetId,
    familyId: expected.familyId,
    clanId: expected.clanId,
    alertId: '',
    ...(expected.focusDate !== undefined ? { focusDate: expected.focusDate } : {}),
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
      focusDate: '03/12/2026',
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
      focusDate: '03/12/2026',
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

  test('nếp giỗ của họ (DEC-036): cả hai ngày nhắc trước theo ngày tiên thường và báo cả hai ngày; trước một ngày không báo ngày mất', async () => {
    // 25/10/2026 Âm = 03/12/2026 Dương, tiên thường 02/12/2026.
    const seed = async (cid: string, observe: string) => {
      await db.doc(`clans/${cid}/spaceSettings/value`).set({
        value: { anniversaryRemindDaysBefore: 3, anniversaryObserve: observe },
      });
      await db.doc(`clans/${cid}/members/u_${cid}`).set({
        personId: `m_${cid}`,
        name: 'Anh Minh',
        level: 'admin',
      });
      await db.doc(`users/u_${cid}/devices/d1`).set({
        fcmToken: `tok_${cid}`,
        platform: 'android',
        notifyAnniversary: true,
      });
      await db.doc(`clans/${cid}/clanPersons/p_cu`).set({
        id: 'p_cu',
        name: 'Nguyễn Văn Cụ',
        relation: 'Cụ',
        isAlive: false,
        deathLunarDay: 25,
        deathLunarMonth: 10,
        deathLunarLeap: false,
      });
    };
    await seed('CB', 'both');
    await seed('CD', 'dayBefore');

    const run = async (iso: string) => {
      const m = new FakeMessaging();
      await runDailyRemindersForDate(db, m, new Date(iso));
      return m.sent.map((x) => ({
        token: x.tokens[0],
        title: x.notification?.title ?? '',
      }));
    };

    // 29/11: còn 3 ngày tới hôm tiên thường (02/12) -> cả hai họ được nhắc.
    const d29 = await run('2026-11-29T00:30:00.000Z');
    expect(d29.map((x) => x.token).sort()).toEqual(['tok_CB', 'tok_CD']);
    for (const x of d29) expect(x.title).toContain('Còn 3 ngày');

    // 30/11: còn 3 ngày tới ngày mất nhưng không phải ngày cúng đầu -> không nhắc.
    expect(await run('2026-11-30T00:30:00.000Z')).toEqual([]);

    // 02/12: hôm tiên thường -> cả hai họ nhận câu tiên thường.
    const d02 = await run('2026-12-02T00:30:00.000Z');
    expect(d02.map((x) => x.token).sort()).toEqual(['tok_CB', 'tok_CD']);
    for (const x of d02) {
      expect(x.title).toBe('Mai giỗ Cụ Nguyễn Văn Cụ, hôm nay tiên thường');
    }

    // 03/12: đúng ngày mất -> chỉ họ cúng cả hai ngày được báo.
    const d03 = await run('2026-12-03T00:30:00.000Z');
    expect(d03).toEqual([
      { token: 'tok_CB', title: 'Hôm nay giỗ Cụ Nguyễn Văn Cụ' },
    ]);
  });

  test('nếp giỗ của họ (DEC-036): người mất tháng nhuận mặc định giỗ tháng chính, chọn tháng nhuận thì giỗ tháng nhuận khi năm đó có', async () => {
    // Năm 2020 nhuận tháng 4: 10/4 = 02/05/2020, 10/4 nhuận = 01/06/2020.
    const seed = async (cid: string, leapRule?: string) => {
      await db.doc(`clans/${cid}/spaceSettings/value`).set({
        value: {
          anniversaryRemindDaysBefore: 0,
          ...(leapRule ? { anniversaryLeapRule: leapRule } : {}),
        },
      });
      await db.doc(`clans/${cid}/members/u_${cid}`).set({
        personId: `m_${cid}`,
        name: 'Anh Minh',
        level: 'admin',
      });
      await db.doc(`users/u_${cid}/devices/d1`).set({
        fcmToken: `tok_${cid}`,
        platform: 'android',
        notifyAnniversary: true,
      });
      await db.doc(`clans/${cid}/clanPersons/p_ba`).set({
        id: 'p_ba',
        name: 'Lê Thị Cúc',
        relation: 'Bà',
        isAlive: false,
        deathLunarDay: 10,
        deathLunarMonth: 4,
        deathLunarLeap: true,
      });
    };
    await seed('CR');
    await seed('CL', 'leap');

    const tokensOn = async (iso: string) => {
      const m = new FakeMessaging();
      await runDailyRemindersForDate(db, m, new Date(iso));
      return m.sent.flatMap((x) => x.tokens).sort();
    };
    expect(await tokensOn('2020-05-02T00:30:00.000Z')).toEqual(['tok_CR']);
    expect(await tokensOn('2020-06-01T00:30:00.000Z')).toEqual(['tok_CL']);
    // Năm 2021 không nhuận tháng 4: cả hai họ giỗ 10/4 = 21/05/2021.
    expect(await tokensOn('2021-05-21T00:30:00.000Z')).toEqual([
      'tok_CL',
      'tok_CR',
    ]);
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
      focusDate: '03/12/2026',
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
      focusDate: '03/12/2026',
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

    // Bốn việc của cùng một người gom thành một thông báo (DEC-038).
    expect(res.sent).toBe(4);
    expect(messaging.sent).toHaveLength(1);
    const m = messaging.sent[0];
    expect(m.tokens).toEqual(['tok_hung']);
    expect(m.android?.notification?.channelId).toBe('family_hub_reminders');
    expect(m.notification?.title).toBe('Hôm nay có 4 việc cần nhớ');
    const body = m.notification?.body ?? '';
    expect(body.startsWith('Xe 30A-123.45 hết phí đường bộ còn 1 ngày · ')).toBe(true);
    expect(body).toContain('Xe 29B1-567.89 hết bảo hiểm còn 7 ngày');
    expect(body).toContain('Xe 30A-123.45 hết bảo hiểm còn 7 ngày');
    expect(body).not.toContain('đăng kiểm');
    expect(body.endsWith(' và 1 việc khác')).toBe(true);
    expect(m.data).toEqual({
      type: 'today',
      space: 'family',
      targetId: '',
      familyId: '',
      clanId: '',
      alertId: '',
    });
    expectNoEmoji(m);
    expect((await db.collection('families/F1/sentReminders').get()).size).toBe(4);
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

  test('chỉ đọc mục đến hạn hôm nay, không quét cả nhóm clanPersons/customEvents/vehicles', async () => {
    // Quét cả nhóm (collectionGroup(...).get() không lọc) sẽ ném lỗi.
    const strictDb = new Proxy(db, {
      get(target, prop) {
        if (prop === 'collectionGroup') {
          return (group: string) => {
            const cg = target.collectionGroup(group);
            cg.get = () => {
              throw new Error(`quét cả nhóm ${group}`);
            };
            return cg;
          };
        }
        const v = Reflect.get(target, prop, target);
        return typeof v === 'function' ? v.bind(target) : v;
      },
    }) as Firestore;

    const addMember = async (path: string, uid: string, token: string) => {
      await db.doc(`${path}/members/${uid}`).set({ level: 'admin' });
      await db.doc(`users/${uid}/devices/d1`).set({
        fcmToken: token,
        platform: 'android',
        notifyAnniversary: true,
        notifyBillsAndVehicles: true,
      });
    };

    // Ngày chạy 05/05/2027 = 29/3 âm, tháng 3 âm năm 2027 thiếu (29 ngày).
    await addMember('clans/C9', 'u9', 'tok9');
    await db.doc('clans/C9/clanPersons/p30').set({
      name: 'Giỗ ba mươi',
      isAlive: false,
      deathLunarDay: 30,
      deathLunarMonth: 3,
    });
    await db.doc('clans/C9/clanPersons/p_khac').set({
      name: 'Giỗ tháng khác',
      isAlive: false,
      deathLunarDay: 15,
      deathLunarMonth: 7,
    });

    // Họ C8 nhắc trước 5 ngày (số không có trong app): 10/05/2027 = 5/4 âm.
    await addMember('clans/C8', 'u8', 'tok8');
    await db.doc('clans/C8/spaceSettings/value').set({
      value: { anniversaryRemindDaysBefore: 5 },
    });
    await db.doc('clans/C8/clanPersons/p5').set({
      name: 'Nhắc trước năm ngày',
      isAlive: false,
      deathLunarDay: 5,
      deathLunarMonth: 4,
    });
    // Họ C7 mặc định 3 ngày: cùng ngày giỗ thì chưa nhắc.
    await addMember('clans/C7', 'u7', 'tok7');
    await db.doc('clans/C7/clanPersons/p5').set({
      name: 'Chưa tới mốc',
      isAlive: false,
      deathLunarDay: 5,
      deathLunarMonth: 4,
    });

    // Sự kiện âm lịch của nhà, đúng hôm nay.
    await addMember('families/F9', 'uf9', 'tokf9');
    await db.doc('families/F9/customEvents/e1').set({
      title: 'Lễ ông bà',
      repeatYearlyLunar: true,
      remindBefore: null,
      lunarDay: 29,
      lunarMonth: 3,
      spaceOwner: 'family',
    });
    // Hạn xe viết không có số 0 đầu, còn 1 ngày.
    await db.doc('families/F9/vehicles/v1').set({
      name: 'Xe máy',
      kind: 'moto',
      insuranceDue: '6/5/2027',
      spaceOwner: 'family',
    });
    await db.doc('families/F9/vehicles/v_xa').set({
      name: 'Xe xa hạn',
      kind: 'moto',
      insuranceDue: '20/08/2027',
      spaceOwner: 'family',
    });

    const messaging = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      strictDb,
      messaging,
      new Date('2027-05-05T00:30:00.000Z'),
    );

    const targets = messaging.sent.map((m) => m.data?.targetId).sort();
    expect(targets).toEqual(['', 'p30', 'p5']);
    expect(res.sent).toBe(4);
    // Nhà F9 có sự kiện hôm nay và hạn xe: gom chung, sự kiện đứng trước.
    const f9 = messaging.sent.find((m) => m.tokens.includes('tokf9'));
    expect(f9?.notification).toEqual({
      title: 'Hôm nay có 2 việc cần nhớ',
      body: 'Lễ ông bà hôm nay · Xe máy hết bảo hiểm còn 1 ngày',
    });
    const p5 = messaging.sent.find((m) => m.data?.targetId === 'p5');
    expect(p5?.tokens).toEqual(['tok8']);
    expect(p5?.notification?.title).toContain('Còn 5 ngày');
  });
  test('phạm vi nhắc giỗ 1: chỉ nhắc tài khoản có người mất trong nhánh trực hệ', async () => {
    // 25/10/2026 Âm = 03/12/2026 Dương.
    await db.doc('clans/C5/spaceSettings/value').set({
      value: { anniversaryRemindDaysBefore: 0, anniversaryScope: 1 },
    });
    const person = (id: string, parentId: string | null, generation: number, branch: string, extra = {}) =>
      db.doc(`clans/C5/clanPersons/${id}`).set({ id, parentId, generation, branch, isAlive: true, ...extra });
    await person('to', null, 1, '');
    await person('ong', 'to', 2, 'A');
    await person('ong2', 'to', 2, 'B');
    await person('toi', 'ong', 3, 'A');
    await person('bac', 'ong2', 3, 'B', {
      name: 'Bác Hai', isAlive: false, deathLunarDay: 25, deathLunarMonth: 10,
    });
    await person('con_bac', 'bac', 4, 'B');
    const member = async (uid: string, personId: string | null, token: string) => {
      await db.doc(`clans/C5/members/${uid}`).set(
        personId ? { personId, level: 'member' } : { level: 'member' },
      );
      await db.doc(`users/${uid}/devices/d1`).set({
        fcmToken: token, platform: 'android', notifyAnniversary: true,
      });
    };
    await member('u_toi', 'toi', 'tok_toi');
    await member('u_con', 'con_bac', 'tok_con');
    await member('u_chua_gan', null, 'tok_chua_gan');

    const messaging = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      db, messaging, new Date('2026-12-03T00:30:00.000Z'),
    );
    expect(res.sent).toBe(1);
    // Mỗi người một thông báo riêng (gom nhắc theo từng người, DEC-038).
    const tokensOf = (m: FakeMessaging) => m.sent.flatMap((x) => [...x.tokens]).sort();
    expect(tokensOf(messaging)).toEqual(['tok_chua_gan', 'tok_con']);

    // Đổi sang cả họ thì người khác chi cũng được nhắc.
    await db.doc('clans/C5/spaceSettings/value').set({
      value: { anniversaryRemindDaysBefore: 0, anniversaryScope: 3 },
    });
    await db.recursiveDelete(db.collection('clans/C5/sentReminders'));
    const all = new FakeMessaging();
    await runDailyRemindersForDate(db, all, new Date('2026-12-03T00:30:00.000Z'));
    expect(tokensOf(all)).toEqual(['tok_chua_gan', 'tok_con', 'tok_toi']);
  });

  test('máy ở nước khác đang giờ yên lặng thì hẹn nhắc lúc hết giờ yên lặng, không bỏ', async () => {
    await db.doc('clans/C6/spaceSettings/value').set({
      value: { anniversaryRemindDaysBefore: 0, anniversaryScope: 3 },
    });
    await db.doc('clans/C6/clanPersons/p1').set({
      name: 'Cụ Ba', isAlive: false, deathLunarDay: 25, deathLunarMonth: 10,
    });
    await db.doc('clans/C6/members/u_vn').set({ level: 'member' });
    await db.doc('users/u_vn/devices/d1').set({
      fcmToken: 'tok_vn', platform: 'android', notifyAnniversary: true,
      quietHoursEnabled: true, quietStart: '22:00', quietEnd: '06:30',
      timezoneOffsetMinutes: 420,
    });
    await db.doc('clans/C6/members/u_de').set({ level: 'member' });
    await db.doc('users/u_de/devices/d1').set({
      fcmToken: 'tok_de', platform: 'android', notifyAnniversary: true,
      quietHoursEnabled: true, quietStart: '22:00', quietEnd: '06:30',
      timezoneOffsetMinutes: 60,
    });

    const now = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      db, now, new Date('2026-12-03T00:30:00.000Z'),
    );
    expect(res.sent).toBe(1);
    expect(now.sent.flatMap((m) => m.tokens)).toEqual(['tok_vn']);
    const pending = await db.collection('users/u_de/pendingPushes').get();
    expect(pending.size).toBe(1);
    expect(pending.docs[0].get('dueAt').toDate().toISOString()).toBe(
      '2026-12-03T05:31:00.000Z',
    );

    const early = new FakeMessaging();
    const r1 = await runDuePendingPushes(db, early, new Date('2026-12-03T05:00:00.000Z'));
    expect(r1.sent).toBe(0);
    expect(early.sent).toHaveLength(0);

    const later = new FakeMessaging();
    const r2 = await runDuePendingPushes(db, later, new Date('2026-12-03T05:31:00.000Z'));
    expect(r2.sent).toBe(1);
    expect(later.sent[0].tokens).toEqual(['tok_de']);
    expect(later.sent[0].notification?.title).toContain('Cụ Ba');
    expect(later.sent[0].data?.clanId).toBe('C6');
    expect((await db.collection('users/u_de/pendingPushes').get()).size).toBe(0);
  });

  test('gom nhắc trong ngày (DEC-038): mỗi máy một thông báo, giỗ hôm nay đứng đầu, theo bật/tắt và giờ yên lặng của máy, chạy lại không gửi thêm', async () => {
    // 24/10/2026 Âm = 02/12/2026 Dương; 25/10 Âm = 03/12 nên 02/12 là tiên thường.
    await db.doc('clans/CG/spaceSettings/value').set({
      value: { anniversaryRemindDaysBefore: 3, anniversaryObserve: 'both' },
    });
    await db.doc('clans/CG/members/u_an').set({ personId: 'm_an', level: 'member' });
    await db.doc('clans/CG/clanPersons/p_cu').set({
      name: 'Nguyễn Văn Cụ', relation: 'Cụ', isAlive: false,
      deathLunarDay: 25, deathLunarMonth: 10,
    });
    await db.doc('clans/CG/clanPersons/p_ba').set({
      name: 'Lê Thị Cúc', relation: 'Bà', isAlive: false,
      deathLunarDay: 24, deathLunarMonth: 10,
    });
    await db.doc('families/FG/members/u_an').set({ personId: 'm_an', level: 'admin' });
    await db.doc('families/FG/members/u_chi').set({ personId: 'm_chi', level: 'member' });
    await db.doc('families/FG/vehicles/v_vios').set({
      name: 'Toyota Vios', kind: 'car', roadFeeDue: '03/12/2026',
    });
    await db.doc('families/FH/members/u_an').set({ personId: 'm_an', level: 'admin' });
    await db.doc('families/FH/vehicles/v_lead').set({
      name: 'Honda Lead', plate: '30A-123.45', kind: 'moto', insuranceDue: '09/12/2026',
    });
    // Máy 1 của An bật hết; máy 2 tắt nhắc giỗ; máy 3 đang giờ yên lặng (UTC+1).
    await db.doc('users/u_an/devices/d1').set({ fcmToken: 'tok_an_1', platform: 'android' });
    await db.doc('users/u_an/devices/d2').set({
      fcmToken: 'tok_an_2', platform: 'ios', notifyAnniversary: false,
    });
    await db.doc('users/u_an/devices/d3').set({
      fcmToken: 'tok_an_3', platform: 'android',
      quietHoursEnabled: true, quietStart: '22:00', quietEnd: '06:30',
      timezoneOffsetMinutes: 60,
    });
    // Chi chỉ ở nhà FG nên chỉ có một việc: giữ câu cũ.
    await db.doc('users/u_chi/devices/d1').set({
      fcmToken: 'tok_chi', platform: 'android', language: 'en',
    });

    const messaging = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      db, messaging, new Date('2026-12-02T00:30:00.000Z'),
    );
    expect(res.sent).toBe(4);
    expect(messaging.sent).toHaveLength(3);

    const all = messaging.sent.find((m) => m.tokens.includes('tok_an_1'))!;
    expect(all.tokens).toEqual(['tok_an_1']);
    expect(all.notification).toEqual({
      title: 'Hôm nay có 4 việc cần nhớ',
      body:
        'Giỗ Bà Lê Thị Cúc hôm nay · Tiên thường Cụ Nguyễn Văn Cụ hôm nay · ' +
        'Toyota Vios hết phí đường bộ còn 1 ngày và 1 việc khác',
    });
    expect(all.data?.type).toBe('today');
    expect(all.data?.space).toBe('clan');
    expectNoEmoji(all);

    const noAnniv = messaging.sent.find((m) => m.tokens.includes('tok_an_2'))!;
    expect(noAnniv.notification).toEqual({
      title: 'Hôm nay có 2 việc cần nhớ',
      body: 'Toyota Vios hết phí đường bộ còn 1 ngày · Xe 30A-123.45 hết bảo hiểm còn 7 ngày',
    });
    expect(noAnniv.data?.type).toBe('today');

    const chi = messaging.sent.find((m) => m.tokens.includes('tok_chi'))!;
    expect(chi.notification?.title).toBe('Vehicle Road fee expiring soon: Toyota Vios');
    expectValidStandardData(chi.data, {
      type: 'vehicle', space: 'family', targetId: 'v_vios', familyId: 'FG', clanId: '',
    });

    const pending = await db.collection('users/u_an/pendingPushes').get();
    expect(pending.size).toBe(1);
    expect(pending.docs[0].get('deviceId')).toBe('d3');
    expect(pending.docs[0].get('title')).toBe('Hôm nay có 4 việc cần nhớ');
    expect(pending.docs[0].get('categoryKey')).toBe('');
    expect(pending.docs[0].get('data').type).toBe('today');

    const again = new FakeMessaging();
    const res2 = await runDailyRemindersForDate(
      db, again, new Date('2026-12-02T03:00:00.000Z'),
    );
    expect(res2.sent).toBe(0);
    expect(res2.skippedDuplicates).toBe(4);
    expect(again.sent).toHaveLength(0);
    expect((await db.collection('users/u_an/pendingPushes').get()).size).toBe(1);
  });

  test('gom nhắc trong ngày: tiếng Anh, và việc không tới được máy nào thì bỏ dấu để lần sau còn gửi', async () => {
    await db.doc('families/FE/members/u_en').set({ level: 'admin' });
    await db.doc('users/u_en/devices/d1').set({
      fcmToken: 'tok_en', platform: 'android', language: 'en',
      notifyAnniversary: false,
    });
    await db.doc('families/FE/vehicles/v1').set({
      name: 'Honda Lead', kind: 'moto', insuranceDue: '13/12/2026',
    });
    await db.doc('families/FE/vehicles/v2').set({
      plate: '29B1-567.89', kind: 'car', roadFeeDue: '05/01/2027',
    });
    await db.doc('families/FE/customEvents/e1').set({
      title: 'Lễ ông bà', repeatYearlyLunar: true, remindBefore: null,
      lunarDay: 28, lunarMonth: 10, spaceOwner: 'family',
    });

    const messaging = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      db, messaging, new Date('2026-12-06T00:30:00.000Z'),
    );
    expect(res.sent).toBe(2);
    expect(messaging.sent).toHaveLength(1);
    expect(messaging.sent[0].notification).toEqual({
      title: 'You have 2 things to remember today',
      body: 'Honda Lead insurance due in 7 days · Vehicle 29B1-567.89 road fee due in 30 days',
    });
    // Sự kiện giỗ không tới máy nào (máy tắt nhắc giỗ) nên không giữ dấu.
    const markers = await db.collection('families/FE/sentReminders').get();
    expect(markers.size).toBe(2);
    expect(markers.docs.some((d) => d.id.includes('anniv_event_e1'))).toBe(false);
  });

  test('nhắc hạn xe theo ngôn ngữ từng máy, kể cả tin hẹn gửi sau giờ yên lặng', async () => {
    await db.doc('families/F1/members/u_hung').set({ personId: 'm5', name: 'Nguyễn Hùng', level: 'admin' });
    await db.doc('families/F1/members/u_anna').set({ personId: 'm9', name: 'Anna', level: 'member' });
    await db.doc('users/u_hung/devices/d1').set({ fcmToken: 'tok_hung', platform: 'android' });
    await db.doc('users/u_anna/devices/d1').set({ fcmToken: 'tok_anna', platform: 'ios', language: 'en' });
    // Máy thứ hai của Anna ở múi giờ UTC+1, lúc chạy là 01:30 nên đang yên lặng.
    await db.doc('users/u_anna/devices/d2').set({
      fcmToken: 'tok_anna_eu',
      platform: 'android',
      language: 'en',
      quietHoursEnabled: true,
      quietStart: '22:00',
      quietEnd: '06:30',
      timezoneOffsetMinutes: 60,
    });
    await db.doc('families/F1/vehicles/veh_moto').set({
      id: 'veh_moto',
      name: 'Honda Lead',
      plate: '29B1-567.89',
      kind: 'moto',
      insuranceDue: '13/12/2026', // 7 ngày
      spaceOwner: 'family',
    });

    const messaging = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      db,
      messaging,
      new Date('2026-12-06T00:30:00.000Z'),
    );
    expect(res.sent).toBe(1);
    expect(messaging.sent).toHaveLength(2);
    const en = messaging.sent.find((m) => m.tokens.includes('tok_anna'))!;
    const vi = messaging.sent.find((m) => m.tokens.includes('tok_hung'))!;
    expect(en.notification).toEqual({
      title: 'Vehicle Insurance expiring soon: Honda Lead',
      body: '7 days left (due 13/12/2026) · Plate 29B1-567.89',
    });
    expect(vi.notification).toEqual({
      title: 'Bảo hiểm xe sắp hết hạn: Honda Lead',
      body: 'Còn 7 ngày (hạn 13/12/2026) · Biển số 29B1-567.89',
    });

    const pending = await db.collection('users/u_anna/pendingPushes').get();
    expect(pending.size).toBe(1);
    expect(pending.docs[0].get('title')).toBe('Vehicle Insurance expiring soon: Honda Lead');
  });

  test('nhắc giỗ tới máy tiếng Anh dựng ngày âm theo tiếng Anh, không dùng chữ tiếng Việt đã lưu', async () => {
    await db.doc('clans/CE/members/u_en').set({ personId: 'm_en', name: 'Anna', level: 'member' });
    await db.doc('users/u_en/devices/d1').set({
      fcmToken: 'tok_en', platform: 'android', language: 'en', notifyAnniversary: true,
    });
    await db.doc('clans/CE/clanPersons/p_en').set({
      id: 'p_en',
      name: 'Nguyen Van Cu',
      isAlive: false,
      deathLunarDay: 25,
      deathLunarMonth: 10,
      deathLunarLeap: false,
      deathAnniversaryLunar: '25/10 Âm',
    });

    const messaging = new FakeMessaging();
    const res = await runDailyRemindersForDate(
      db, messaging, new Date('2026-12-03T00:30:00.000Z'),
    );
    expect(res.sent).toBe(1);
    expect(messaging.sent[0].tokens).toEqual(['tok_en']);
    expect(messaging.sent[0].notification?.body).toBe(
      '25/10 lunar calendar · Solar date 03/12/2026',
    );
  });

  test('tin hẹn sau giờ yên lặng không gửi khi người nhận đã rời họ', async () => {
    await db.doc('clans/C7/spaceSettings/value').set({
      value: { anniversaryRemindDaysBefore: 0, anniversaryScope: 3 },
    });
    await db.doc('clans/C7/clanPersons/p1').set({
      name: 'Cụ Tư', isAlive: false, deathLunarDay: 25, deathLunarMonth: 10,
    });
    for (const uid of ['u_stay', 'u_left']) {
      await db.doc(`clans/C7/members/${uid}`).set({ level: 'member' });
      await db.doc(`users/${uid}/devices/d1`).set({
        fcmToken: `tok_${uid}`, platform: 'android', notifyAnniversary: true,
        quietHoursEnabled: true, quietStart: '22:00', quietEnd: '06:30',
        timezoneOffsetMinutes: 60,
      });
    }

    const first = new FakeMessaging();
    await runDailyRemindersForDate(db, first, new Date('2026-12-03T00:30:00.000Z'));
    expect(first.sent).toHaveLength(0);
    const held = await db.collection('users/u_left/pendingPushes').get();
    expect(held.size).toBe(1);
    expect(held.docs[0].get('spaces')).toEqual(['clan:C7']);

    // Rời họ trong lúc tin còn chờ.
    await db.doc('clans/C7/members/u_left').delete();

    const later = new FakeMessaging();
    const res = await runDuePendingPushes(db, later, new Date('2026-12-03T05:31:00.000Z'));
    expect(res.sent).toBe(1);
    expect(res.dropped).toBe(1);
    expect(later.sent.flatMap((m) => m.tokens)).toEqual(['tok_u_stay']);
    expect((await db.collection('users/u_left/pendingPushes').get()).size).toBe(0);
  });

  test('pendingPushes tôn trọng mảng categoryKeys, xoá token chết và thử lại lỗi tạm thời tối đa 5 lần', async () => {
    const due = new Date('2026-12-03T06:00:00.000Z');
    await db.doc('clans/C7/members/u_p').set({ level: 'member' });

    // Tắt cả 2 loại trong categoryKeys -> dropped, không gửi.
    await db.doc('users/u_p/devices/d_off').set({
      fcmToken: 'tok_off',
      notifyAnniversary: false,
      notifyVehicle: false,
    });
    await db.doc('users/u_p/pendingPushes/p_off').set({
      deviceId: 'd_off',
      dueAt: due,
      title: 'T',
      body: 'B',
      data: { type: 'anniversary', space: 'clan', clanId: 'C7' },
      spaces: ['clan:C7'],
      categoryKeys: ['notifyAnniversary', 'notifyVehicle'],
    });

    // Chỉ tắt 1 trong 2 loại -> vẫn gửi.
    await db.doc('users/u_p/devices/d_partial').set({
      fcmToken: 'tok_partial',
      notifyAnniversary: false,
      notifyVehicle: true,
    });
    await db.doc('users/u_p/pendingPushes/p_partial').set({
      deviceId: 'd_partial',
      dueAt: due,
      title: 'Gửi phần còn lại',
      body: 'B',
      data: { type: 'anniversary', space: 'clan', clanId: 'C7' },
      spaces: ['clan:C7'],
      categoryKeys: ['notifyAnniversary', 'notifyVehicle'],
    });

    // Token hỏng -> xoá fcmToken khỏi device và xoá pendingPush.
    await db.doc('users/u_p/devices/d_dead').set({ fcmToken: 'tok_dead' });
    await db.doc('users/u_p/pendingPushes/p_dead').set({
      deviceId: 'd_dead',
      dueAt: due,
      title: 'Token hỏng',
      body: 'B',
      data: { type: 'anniversary', space: 'clan', clanId: 'C7' },
      spaces: ['clan:C7'],
    });

    // Lỗi tạm thời: lần 0..3 hẹn lại +15 phút; lần thứ 5 thì bỏ.
    await db.doc('users/u_p/devices/d_retry').set({ fcmToken: 'tok_retry' });
    await db.doc('users/u_p/pendingPushes/p_retry').set({
      deviceId: 'd_retry',
      dueAt: due,
      attempts: 0,
      title: 'Lỗi tạm',
      body: 'B',
      data: { type: 'anniversary', space: 'clan', clanId: 'C7' },
      spaces: ['clan:C7'],
    });
    await db.doc('users/u_p/pendingPushes/p_giveup').set({
      deviceId: 'd_retry',
      dueAt: due,
      attempts: 4,
      title: 'Quá số lần',
      body: 'B',
      data: { type: 'anniversary', space: 'clan', clanId: 'C7' },
      spaces: ['clan:C7'],
    });

    const fcm: MessagingLike = {
      async sendEachForMulticast(msg: MulticastMessage): Promise<BatchResponse> {
        const tok = msg.tokens[0];
        if (tok === 'tok_dead') {
          return {
            successCount: 0,
            failureCount: 1,
            responses: [
              {
                success: false,
                error: { code: 'messaging/registration-token-not-registered', message: 'dead' } as never,
              },
            ],
          };
        }
        if (tok === 'tok_retry') {
          return {
            successCount: 0,
            failureCount: 1,
            responses: [
              {
                success: false,
                error: { code: 'messaging/internal-error', message: 'busy' } as never,
              },
            ],
          };
        }
        return {
          successCount: 1,
          failureCount: 0,
          responses: [{ success: true, messageId: 'ok' }],
        };
      },
    };

    const res = await runDuePendingPushes(db, fcm, due);
    expect(res).toEqual({ sent: 1, rescheduled: 1, dropped: 3 });

    expect((await db.doc('users/u_p/pendingPushes/p_off').get()).exists).toBe(false);
    expect((await db.doc('users/u_p/pendingPushes/p_partial').get()).exists).toBe(false);
    expect((await db.doc('users/u_p/pendingPushes/p_dead').get()).exists).toBe(false);
    expect((await db.doc('users/u_p/pendingPushes/p_giveup').get()).exists).toBe(false);

    expect((await db.doc('users/u_p/devices/d_dead').get()).data()?.fcmToken).toBeUndefined();
    const retryDoc = (await db.doc('users/u_p/pendingPushes/p_retry').get()).data();
    expect(retryDoc?.attempts).toBe(1);
    expect(retryDoc?.dueAt.toMillis()).toBe(due.getTime() + 15 * 60 * 1000);
  });

  test('daily_reminders gỡ dấu sentReminders khi không gửi được để lần sau thử lại', async () => {
    await db.doc('clans/CR/spaceSettings/value').set({
      value: { anniversaryRemindDaysBefore: 0, anniversaryScope: 3 },
    });
    await db.doc('clans/CR/members/u_fail').set({ level: 'member' });
    await db.doc('users/u_fail/devices/d1').set({
      fcmToken: 'tok_fail',
      platform: 'android',
      notifyAnniversary: true,
    });
    await db.doc('clans/CR/clanPersons/p1').set({
      id: 'p1',
      name: 'Cụ Năm',
      isAlive: false,
      deathLunarDay: 25,
      deathLunarMonth: 10,
    });

    const brokenFcm: MessagingLike = {
      async sendEachForMulticast(): Promise<BatchResponse> {
        return {
          successCount: 0,
          failureCount: 1,
          responses: [
            {
              success: false,
              error: { code: 'messaging/internal-error', message: 'down' } as never,
            },
          ],
        };
      },
    };

    const first = await runDailyRemindersForDate(
      db,
      brokenFcm,
      new Date('2026-12-03T00:30:00.000Z'),
    );
    expect(first.sent).toBe(0);
    const markersAfterFail = await db.collection('clans/CR/sentReminders').get();
    expect(markersAfterFail.empty).toBe(true);

    const okFcm = new FakeMessaging();
    const second = await runDailyRemindersForDate(
      db,
      okFcm,
      new Date('2026-12-03T00:30:00.000Z'),
    );
    expect(second.sent).toBe(1);
    expect(okFcm.sent).toHaveLength(1);
  });
});
