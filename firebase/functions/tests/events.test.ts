import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import type { BatchResponse, MulticastMessage } from 'firebase-admin/messaging';
import { beforeAll, beforeEach, describe, expect, test } from 'vitest';
import type { MessagingLike } from '../src/fcm';
import {
  handleClanMemberJoined,
  handleClanMessageCreated,
  handleDirectMessageCreated,
  handleEventInvitationCreated,
  handleFamilyMemberJoined,
  handleFamilyMessageCreated,
  handleTaskWritten,
} from '../src/events';
import * as functionsIndex from '../src/index';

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

function expectValidStandardData(
  data: Record<string, string> | undefined,
  expected: {
    type: string;
    space: 'family' | 'clan';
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

function expectNoEmoji(msg: MulticastMessage): void {
  expect(msg.notification?.title).toBeTruthy();
  expect(msg.notification?.body).toBeTruthy();
  expect(EMOJI_RE.test(msg.notification?.title ?? '')).toBe(false);
  expect(EMOJI_RE.test(msg.notification?.body ?? '')).toBe(false);
}

// 10:00 sáng giờ Việt Nam (03:00 UTC) — ngoài giờ yên tĩnh.
const DAYTIME_VN = new Date('2026-12-06T03:00:00.000Z');
// 23:30 đêm giờ Việt Nam (16:30 UTC) — trong giờ yên tĩnh 22:00–06:30.
const QUIET_NIGHT_VN = new Date('2026-12-05T16:30:00.000Z');

describe('Cloud Functions events.ts', () => {
  beforeAll(() => {
    if (!process.env.FIRESTORE_EMULATOR_HOST) {
      throw new Error('Cần chạy với FIRESTORE_EMULATOR_HOST');
    }
  });

  beforeEach(async () => {
    await clearEmulatorFirestore();
  });

  test('index.ts export đầy đủ các trigger sự kiện và sos/invites/lunar', () => {
    expect(functionsIndex.onFamilyMessageCreated).toBeDefined();
    expect(functionsIndex.onDirectMessageCreated).toBeDefined();
    expect(functionsIndex.onClanMessageCreated).toBeDefined();
    expect(functionsIndex.onFamilyEventInvitationCreated).toBeDefined();
    expect(functionsIndex.onClanEventInvitationCreated).toBeDefined();
    expect(functionsIndex.onFamilyTaskWritten).toBeDefined();
    expect(functionsIndex.onClanTaskWritten).toBeDefined();
    expect(functionsIndex.onFamilyMemberJoined).toBeDefined();
    expect(functionsIndex.onClanMemberJoined).toBeDefined();
  });

  test('onFamilyMessageCreated bỏ qua tin tạo tự động kèm linkedEventId, đặt đúng targetId (familyChat/seniorMailbox) và không gửi lại cho chính người gửi', async () => {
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
    await db.doc('families/F1/members/u_hoa').set({
      personId: 'p_hoa',
      name: 'Bà Hoa',
      level: 'senior',
    });

    await db.doc('users/u_hung/devices/d_hung').set({
      fcmToken: 'tok_hung_sender',
      platform: 'android',
      notifyMessages: true,
    });
    await db.doc('users/u_mai/devices/d_mai').set({
      fcmToken: 'tok_mai',
      platform: 'android',
      notifyMessages: true,
    });
    await db.doc('users/u_mai/devices/d_mai_muted').set({
      fcmToken: 'tok_mai_muted',
      platform: 'ios',
      notifyMessages: false,
    });
    await db.doc('users/u_hoa/devices/d_hoa').set({
      fcmToken: 'tok_hoa',
      platform: 'android',
      notifyMessages: true,
    });

    // 1. Tin tạo tự động kèm linkedEventId -> phải bỏ qua.
    const autoMessaging = new FakeMessaging();
    const autoRes = await handleFamilyMessageCreated({
      db,
      messaging: autoMessaging,
      familyId: 'F1',
      msgId: 'fmsg_auto',
      message: {
        id: 'fmsg_auto',
        channel: 'familyChat',
        senderPersonId: 'm5',
        senderName: 'Nguyễn Hùng',
        content: 'Mời cả nhà dự cơm cuối tuần.',
        linkedEventId: 'inv_1',
      },
      nowDate: DAYTIME_VN,
    });
    expect(autoRes.attemptedTokens).toBe(0);
    expect(autoMessaging.sent).toHaveLength(0);

    // 2. Tin direct nằm nhầm -> bỏ qua.
    const directSkipMessaging = new FakeMessaging();
    const directSkipRes = await handleFamilyMessageCreated({
      db,
      messaging: directSkipMessaging,
      familyId: 'F1',
      msgId: 'fmsg_dm_skip',
      message: {
        id: 'fmsg_dm_skip',
        channel: 'direct',
        senderPersonId: 'm5',
        senderName: 'Nguyễn Hùng',
        content: 'Tin riêng không đi đường này',
        participantIds: ['m5', 'm6'],
      },
      nowDate: DAYTIME_VN,
    });
    expect(directSkipRes.attemptedTokens).toBe(0);
    expect(directSkipMessaging.sent).toHaveLength(0);

    // 3. Tin familyChat -> targetId = 'familyChat', trừ người gửi m5 và thiết bị tắt notifyMessages.
    const chatMessaging = new FakeMessaging();
    const chatRes = await handleFamilyMessageCreated({
      db,
      messaging: chatMessaging,
      familyId: 'F1',
      msgId: 'fmsg_chat_1',
      message: {
        id: 'fmsg_chat_1',
        channel: 'familyChat',
        senderPersonId: 'm5',
        senderName: 'Nguyễn Hùng',
        content: 'Chiều nay 6 giờ cả nhà ăn cơm nhé.',
        linkedEventId: null,
      },
      nowDate: DAYTIME_VN,
    });
    expect(chatRes.attemptedTokens).toBe(2);
    expect(chatMessaging.sent).toHaveLength(1);
    const chatMsg = chatMessaging.sent[0];
    expect(chatMsg.tokens).toHaveLength(2);
    expect(chatMsg.tokens).toContain('tok_mai');
    expect(chatMsg.tokens).toContain('tok_hoa');
    expect(chatMsg.tokens).not.toContain('tok_hung_sender');
    expect(chatMsg.tokens).not.toContain('tok_mai_muted');
    expect(chatMsg.android?.notification?.channelId).toBe('family_hub_messages');
    expect(chatMsg.android?.priority).toBe('normal');
    expectValidStandardData(chatMsg.data, {
      type: 'message',
      space: 'family',
      targetId: 'familyChat',
      familyId: 'F1',
      clanId: '',
    });
    expectNoEmoji(chatMsg);

    // 4. Tin seniorMailbox -> targetId = 'seniorMailbox', trừ người gửi p_hoa.
    const seniorMessaging = new FakeMessaging();
    const seniorRes = await handleFamilyMessageCreated({
      db,
      messaging: seniorMessaging,
      familyId: 'F1',
      msgId: 'sreply_1',
      message: {
        id: 'sreply_1',
        channel: 'seniorMailbox',
        senderPersonId: 'p_hoa',
        senderName: 'Bà Hoa',
        content: 'Bà đã uống thuốc buổi sáng rồi.',
      },
      nowDate: DAYTIME_VN,
    });
    expect(seniorRes.attemptedTokens).toBe(2);
    expect(seniorMessaging.sent).toHaveLength(1);
    const seniorMsg = seniorMessaging.sent[0];
    expect(seniorMsg.tokens).toContain('tok_hung_sender');
    expect(seniorMsg.tokens).toContain('tok_mai');
    expect(seniorMsg.tokens).not.toContain('tok_hoa');
    expect(seniorMsg.android?.notification?.channelId).toBe(
      'family_hub_messages',
    );
    expectValidStandardData(seniorMsg.data, {
      type: 'message',
      space: 'family',
      targetId: 'seniorMailbox',
      familyId: 'F1',
      clanId: '',
    });
    expectNoEmoji(seniorMsg);
  });

  test('onDirectMessageCreated CHỈ gửi cho người nhận trong participantIds, người thứ 3 tuyệt đối không nhận, mặc định ẩn nội dung trên màn khoá và hiện xem trước <= 80 ký tự khi bật showDmPreviewOnLockScreen', async () => {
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
    await db.doc('families/F1/members/u_third').set({
      personId: 'm8',
      name: 'Nguyễn Minh An',
      level: 'member',
    });

    await db.doc('users/u_hung/devices/d_hung').set({
      fcmToken: 'tok_hung_sender',
      platform: 'android',
    });
    // Máy mặc định (không bật showDmPreviewOnLockScreen).
    await db.doc('users/u_mai/devices/d_mai_locked').set({
      fcmToken: 'tok_mai_locked',
      platform: 'android',
      showDmPreviewOnLockScreen: false,
    });
    // Máy mặc định (không có trường showDmPreviewOnLockScreen trên Firestore).
    await db.doc('users/u_mai/devices/d_mai_omitted').set({
      fcmToken: 'tok_mai_omitted',
      platform: 'android',
    });
    // Máy thứ 2 của cùng user bật xem trước.
    await db.doc('users/u_mai/devices/d_mai_preview').set({
      fcmToken: 'tok_mai_preview',
      platform: 'ios',
      showDmPreviewOnLockScreen: true,
    });
    // Người thứ 3 trong nhà không nằm trong participantIds.
    await db.doc('users/u_third/devices/d_third').set({
      fcmToken: 'tok_third_forbidden',
      platform: 'android',
      showDmPreviewOnLockScreen: true,
    });

    const longSecret =
      'Mật khẩu két tạm thời không nói ra ngoài, chiều nay 5 giờ anh ghé đón em ở cổng cơ quan rồi đi mua thuốc cho bà nhé.';

    const messaging = new FakeMessaging();
    const res = await handleDirectMessageCreated({
      db,
      messaging,
      familyId: 'F1',
      msgId: 'dm_1',
      message: {
        id: 'dm_1',
        channel: 'direct',
        senderPersonId: 'm5',
        senderName: 'Nguyễn Hùng',
        content: longSecret,
        participantIds: ['m6', 'm5'], // Cố tình đảo ngược để kiểm tra chuẩn sort
      },
      nowDate: DAYTIME_VN,
    });

    expect(res.attemptedTokens).toBe(3);
    expect(messaging.sent).toHaveLength(2);

    const allTokens = messaging.sent.flatMap((m) => m.tokens);
    expect(allTokens).toContain('tok_mai_locked');
    expect(allTokens).toContain('tok_mai_omitted');
    expect(allTokens).toContain('tok_mai_preview');
    expect(allTokens).not.toContain('tok_hung_sender');
    expect(allTokens).not.toContain('tok_third_forbidden');

    const lockedMsg = messaging.sent.find((m) =>
      m.tokens.includes('tok_mai_locked'),
    )!;
    expect(lockedMsg.tokens).toContain('tok_mai_omitted');
    expect(lockedMsg.notification?.body).toBe('Tin nhắn mới từ Nguyễn Hùng');
    expect(lockedMsg.notification?.title).not.toContain('Mật khẩu');
    expect(lockedMsg.notification?.body).not.toContain('Mật khẩu');
    expect(lockedMsg.android?.notification?.channelId).toBe(
      'family_hub_messages',
    );
    expectValidStandardData(lockedMsg.data, {
      type: 'dm',
      space: 'family',
      targetId: 'dm:m5|m6',
      familyId: 'F1',
      clanId: '',
    });
    expectNoEmoji(lockedMsg);

    const previewMsg = messaging.sent.find((m) =>
      m.tokens.includes('tok_mai_preview'),
    )!;
    expect(previewMsg.notification?.body).toBeDefined();
    expect(previewMsg.notification!.body!.length).toBeLessThanOrEqual(80);
    expect(previewMsg.notification!.body).toContain('Mật khẩu két');
    expect(previewMsg.android?.notification?.channelId).toBe(
      'family_hub_messages',
    );
    expectValidStandardData(previewMsg.data, {
      type: 'dm',
      space: 'family',
      targetId: 'dm:m5|m6',
      familyId: 'F1',
      clanId: '',
    });
    expectNoEmoji(previewMsg);
  });

  test('onClanMessageCreated chỉ gửi cho thành viên trong họ và bỏ qua khi tắt notifyMessages', async () => {
    await db.doc('clans/C1/members/u_cuong').set({
      personId: 'm4',
      name: 'Bác Cường',
      level: 'admin',
    });
    await db.doc('clans/C1/members/u_tuan').set({
      personId: 'p_tuan',
      name: 'Chú Tuấn',
      level: 'member',
    });
    await db.doc('clans/C1/members/u_viewer').set({
      personId: 'p_view',
      name: 'Cô Lan',
      level: 'viewer',
    });
    // Họ khác không được nhận.
    await db.doc('clans/C2/members/u_other_clan').set({
      personId: 'p_other',
      name: 'Người họ khác',
      level: 'member',
    });

    await db.doc('users/u_cuong/devices/d1').set({
      fcmToken: 'tok_cuong_sender',
      platform: 'android',
      notifyMessages: true,
    });
    await db.doc('users/u_tuan/devices/d1').set({
      fcmToken: 'tok_tuan_muted',
      platform: 'android',
      notifyMessages: false,
    });
    await db.doc('users/u_viewer/devices/d1').set({
      fcmToken: 'tok_viewer_ok',
      platform: 'ios',
      notifyMessages: true,
    });
    await db.doc('users/u_other_clan/devices/d1').set({
      fcmToken: 'tok_other_clan',
      platform: 'android',
      notifyMessages: true,
    });

    // Bỏ qua nếu không phải kênh clanBroadcast hoặc có linkedEventId.
    const skipMessaging = new FakeMessaging();
    const skipRes = await handleClanMessageCreated({
      db,
      messaging: skipMessaging,
      clanId: 'C1',
      msgId: 'cmsg_skip',
      message: {
        id: 'cmsg_skip',
        channel: 'clanBroadcast',
        senderPersonId: 'm4',
        senderName: 'Bác Cường',
        content: 'Tin gắn lời mời',
        linkedEventId: 'inv_clan_1',
      },
      nowDate: DAYTIME_VN,
    });
    expect(skipRes.attemptedTokens).toBe(0);

    const messaging = new FakeMessaging();
    const res = await handleClanMessageCreated({
      db,
      messaging,
      clanId: 'C1',
      msgId: 'cmsg_1',
      message: {
        id: 'cmsg_1',
        channel: 'clanBroadcast',
        senderPersonId: 'm4',
        senderName: 'Bác Cường',
        content: 'Sáng Chủ nhật này họ ta họp bàn việc tu sửa nhà thờ.',
        linkedEventId: null,
      },
      nowDate: DAYTIME_VN,
    });

    expect(res.attemptedTokens).toBe(1);
    expect(messaging.sent).toHaveLength(1);
    const msg = messaging.sent[0];
    expect(msg.tokens).toEqual(['tok_viewer_ok']);
    expect(msg.tokens).not.toContain('tok_cuong_sender');
    expect(msg.tokens).not.toContain('tok_tuan_muted');
    expect(msg.tokens).not.toContain('tok_other_clan');
    expect(msg.android?.notification?.channelId).toBe('family_hub_messages');
    expectValidStandardData(msg.data, {
      type: 'message',
      space: 'clan',
      targetId: 'clanBroadcast',
      familyId: '',
      clanId: 'C1',
    });
    expectNoEmoji(msg);
  });

  test('onFamilyEventInvitationCreated và onClanEventInvitationCreated chỉ gửi cho người được mời trong inviteeIds trừ người mời', async () => {
    await db.doc('families/F1/members/u_host').set({
      personId: 'm5',
      name: 'Nguyễn Hùng',
      level: 'admin',
    });
    await db.doc('families/F1/members/u_invited').set({
      personId: 'm6',
      name: 'Trần Thị Mai',
      level: 'member',
    });
    await db.doc('families/F1/members/u_not_invited').set({
      personId: 'm8',
      name: 'Nguyễn Minh An',
      level: 'member',
    });

    await db.doc('users/u_host/devices/d1').set({
      fcmToken: 'tok_host',
      platform: 'android',
      notifyInvitations: true,
    });
    await db.doc('users/u_invited/devices/d1').set({
      fcmToken: 'tok_invited',
      platform: 'android',
      notifyInvitations: true,
    });
    await db.doc('users/u_not_invited/devices/d1').set({
      fcmToken: 'tok_not_invited',
      platform: 'android',
      notifyInvitations: true,
    });

    const famMessaging = new FakeMessaging();
    const famRes = await handleEventInvitationCreated({
      db,
      messaging: famMessaging,
      space: 'family',
      spaceId: 'F1',
      invId: 'inv_fam_1',
      invitation: {
        id: 'inv_fam_1',
        title: 'Cơm tất niên gia đình',
        dateLabel: 'Chủ Nhật 20/12/2026 · 12/11 âm',
        hostPersonId: 'm5',
        hostName: 'Nguyễn Hùng',
        inviteeIds: ['m5', 'm6'],
      },
      nowDate: DAYTIME_VN,
    });
    expect(famRes.attemptedTokens).toBe(1);
    expect(famMessaging.sent).toHaveLength(1);
    const famMsg = famMessaging.sent[0];
    expect(famMsg.tokens).toEqual(['tok_invited']);
    expect(famMsg.android?.notification?.channelId).toBe(
      'family_hub_reminders',
    );
    expectValidStandardData(famMsg.data, {
      type: 'invitation',
      space: 'family',
      targetId: 'inv_fam_1',
      familyId: 'F1',
      clanId: '',
    });
    expectNoEmoji(famMsg);

    // Dòng họ + tôn trọng công tắc notifyInvitations.
    await db.doc('clans/C1/members/u_clan_host').set({
      personId: 'm4',
      name: 'Bác Cường',
      level: 'admin',
    });
    await db.doc('clans/C1/members/u_clan_guest_1').set({
      personId: 'p_tuan',
      name: 'Chú Tuấn',
      level: 'member',
    });
    await db.doc('clans/C1/members/u_clan_guest_2').set({
      personId: 'p_hoa',
      name: 'Cô Hoa',
      level: 'member',
    });
    await db.doc('users/u_clan_guest_1/devices/d1').set({
      fcmToken: 'tok_clan_guest_1',
      platform: 'android',
      notifyInvitations: true,
    });
    await db.doc('users/u_clan_guest_2/devices/d1').set({
      fcmToken: 'tok_clan_guest_2_off',
      platform: 'android',
      notifyInvitations: false,
    });

    const clanMessaging = new FakeMessaging();
    const clanRes = await handleEventInvitationCreated({
      db,
      messaging: clanMessaging,
      space: 'clan',
      spaceId: 'C1',
      invId: 'inv_clan_1',
      invitation: {
        id: 'inv_clan_1',
        title: 'Giỗ Tổ họ Nguyễn',
        dateLabel: 'Thứ Bảy 26/12/2026 · 18/11 âm',
        hostPersonId: 'm4',
        hostName: 'Bác Cường',
        inviteeIds: ['p_tuan', 'p_hoa'],
      },
      nowDate: DAYTIME_VN,
    });
    expect(clanRes.attemptedTokens).toBe(1);
    expect(clanMessaging.sent).toHaveLength(1);
    expect(clanMessaging.sent[0].tokens).toEqual(['tok_clan_guest_1']);
    expect(clanMessaging.sent[0].android?.notification?.channelId).toBe(
      'family_hub_reminders',
    );
    expectValidStandardData(clanMessaging.sent[0].data, {
      type: 'invitation',
      space: 'clan',
      targetId: 'inv_clan_1',
      familyId: '',
      clanId: 'C1',
    });
    expectNoEmoji(clanMessaging.sent[0]);
  });

  test('onFamilyTaskWritten và onClanTaskWritten chỉ gửi cho người mới được thêm vào assigneeIds khi cập nhật, loại createdById khi tạo mới, và không gửi khi việc đã xong', async () => {
    await db.doc('families/F1/members/u_creator').set({
      personId: 'm5',
      name: 'Nguyễn Hùng',
      level: 'admin',
    });
    await db.doc('families/F1/members/u_mai').set({
      personId: 'm6',
      name: 'Trần Thị Mai',
      level: 'member',
    });
    await db.doc('families/F1/members/u_an').set({
      personId: 'm8',
      name: 'Nguyễn Minh An',
      level: 'member',
    });

    await db.doc('users/u_creator/devices/d1').set({
      fcmToken: 'tok_creator',
      platform: 'android',
      notifyTasks: true,
    });
    await db.doc('users/u_mai/devices/d1').set({
      fcmToken: 'tok_mai',
      platform: 'android',
      notifyTasks: true,
    });
    await db.doc('users/u_an/devices/d1').set({
      fcmToken: 'tok_an',
      platform: 'android',
      notifyTasks: true,
    });

    // 1. Tạo mới: loại createdById (kể cả qua cm_<uid> hay personId).
    const createMessaging = new FakeMessaging();
    const createRes = await handleTaskWritten({
      db,
      messaging: createMessaging,
      space: 'family',
      spaceId: 'F1',
      taskId: 'task_1',
      before: null,
      after: {
        id: 'task_1',
        title: 'Mua hoa thắp hương',
        assigneeIds: ['m5', 'cm_u_creator', 'cm_u_mai'],
        dueDate: '08/12/2026',
        completed: false,
        createdById: 'm5',
        createdByName: 'Nguyễn Hùng',
      },
      nowDate: DAYTIME_VN,
    });
    expect(createRes.attemptedTokens).toBe(1);
    expect(createMessaging.sent).toHaveLength(1);
    expect(createMessaging.sent[0].tokens).toEqual(['tok_mai']);
    expect(createMessaging.sent[0].android?.notification?.channelId).toBe(
      'family_hub_reminders',
    );
    expectValidStandardData(createMessaging.sent[0].data, {
      type: 'task',
      space: 'family',
      targetId: 'task_1',
      familyId: 'F1',
      clanId: '',
    });
    expectNoEmoji(createMessaging.sent[0]);

    // 2. Cập nhật thêm u_an (và chuẩn hoá cm_u_mai <-> m6): CHỈ gửi cho u_an, không gửi lại u_mai.
    const updateMessaging = new FakeMessaging();
    const updateRes = await handleTaskWritten({
      db,
      messaging: updateMessaging,
      space: 'family',
      spaceId: 'F1',
      taskId: 'task_1',
      before: {
        id: 'task_1',
        title: 'Mua hoa thắp hương',
        assigneeIds: ['m5', 'm6'],
        completed: false,
      },
      after: {
        id: 'task_1',
        title: 'Mua hoa thắp hương',
        assigneeIds: ['m5', 'cm_u_mai', 'm8'],
        dueDate: '08/12/2026',
        completed: false,
      },
      nowDate: DAYTIME_VN,
    });
    expect(updateRes.attemptedTokens).toBe(1);
    expect(updateMessaging.sent).toHaveLength(1);
    expect(updateMessaging.sent[0].tokens).toEqual(['tok_an']);
    expectNoEmoji(updateMessaging.sent[0]);

    // 2b. Giao việc dùng SpaceMember.id cũ ('fm2') ánh xạ qua spaceSettings/value.
    await db.doc('families/F1/spaceSettings/value').set({
      family: {
        members: [{ id: 'fm2', personId: 'm6', name: 'Trần Thị Mai' }],
      },
    });
    const legacyIdMessaging = new FakeMessaging();
    const legacyIdRes = await handleTaskWritten({
      db,
      messaging: legacyIdMessaging,
      space: 'family',
      spaceId: 'F1',
      taskId: 'task_legacy_id',
      before: null,
      after: {
        id: 'task_legacy_id',
        title: 'Đặt mâm cỗ',
        assigneeIds: ['fm2'],
        completed: false,
        createdById: 'm5',
        createdByName: 'Nguyễn Hùng',
      },
      nowDate: DAYTIME_VN,
    });
    expect(legacyIdRes.attemptedTokens).toBe(1);
    expect(legacyIdMessaging.sent[0].tokens).toEqual(['tok_mai']);

    // 3. Việc đã xong (completed: true) hoặc bị xoá (after: null) -> không gửi.
    const doneMessaging = new FakeMessaging();
    const doneRes = await handleTaskWritten({
      db,
      messaging: doneMessaging,
      space: 'family',
      spaceId: 'F1',
      taskId: 'task_1',
      before: { assigneeIds: ['m5'] },
      after: {
        id: 'task_1',
        title: 'Mua hoa thắp hương',
        assigneeIds: ['m5', 'm6'],
        completed: true,
      },
      nowDate: DAYTIME_VN,
    });
    expect(doneRes.attemptedTokens).toBe(0);

    const deletedMessaging = new FakeMessaging();
    const deletedRes = await handleTaskWritten({
      db,
      messaging: deletedMessaging,
      space: 'family',
      spaceId: 'F1',
      taskId: 'task_1',
      before: { assigneeIds: ['m6'] },
      after: null,
      nowDate: DAYTIME_VN,
    });
    expect(deletedRes.attemptedTokens).toBe(0);

    // 4. Việc dòng họ (onClanTaskWritten) + tôn trọng notifyTasks: false.
    await db.doc('clans/C1/members/u_clan_1').set({
      personId: 'p_tuan',
      name: 'Chú Tuấn',
      level: 'manager',
    });
    await db.doc('clans/C1/members/u_clan_2').set({
      personId: 'p_binh',
      name: 'Anh Bình',
      level: 'member',
    });
    await db.doc('users/u_clan_2/devices/d1').set({
      fcmToken: 'tok_clan_2',
      platform: 'android',
      notifyTasks: true,
    });
    await db.doc('users/u_clan_2/devices/d2_off').set({
      fcmToken: 'tok_clan_2_off',
      platform: 'ios',
      notifyTasks: false,
    });

    const clanTaskMessaging = new FakeMessaging();
    const clanTaskRes = await handleTaskWritten({
      db,
      messaging: clanTaskMessaging,
      space: 'clan',
      spaceId: 'C1',
      taskId: 'ctask_1',
      before: null,
      after: {
        id: 'ctask_1',
        title: 'Chuẩn bị hương hoa từ đường',
        assigneeIds: ['p_tuan', 'p_binh'],
        completed: false,
        createdById: 'p_tuan',
        createdByName: 'Chú Tuấn',
      },
      nowDate: DAYTIME_VN,
    });
    expect(clanTaskRes.attemptedTokens).toBe(1);
    expect(clanTaskMessaging.sent).toHaveLength(1);
    expect(clanTaskMessaging.sent[0].tokens).toEqual(['tok_clan_2']);
    expect(clanTaskMessaging.sent[0].android?.notification?.channelId).toBe(
      'family_hub_reminders',
    );
    expectValidStandardData(clanTaskMessaging.sent[0].data, {
      type: 'task',
      space: 'clan',
      targetId: 'ctask_1',
      familyId: '',
      clanId: 'C1',
    });
    expectNoEmoji(clanTaskMessaging.sent[0]);
  });

  test('onFamilyMemberJoined và onClanMemberJoined KHÔNG gửi khi người lập tạo mới không có inviteCode, chỉ gửi khi vào bằng mã', async () => {
    // 1. Người sáng lập tạo nhà (không có inviteCode).
    await db.doc('families/F1/members/u_founder').set({
      personId: 'm5',
      name: 'Nguyễn Hùng',
      level: 'admin',
    });
    await db.doc('users/u_founder/devices/d1').set({
      fcmToken: 'tok_founder',
      platform: 'android',
      notifyMemberJoined: true,
    });

    const founderFamMessaging = new FakeMessaging();
    const founderFamRes = await handleFamilyMemberJoined({
      db,
      messaging: founderFamMessaging,
      familyId: 'F1',
      uid: 'u_founder',
      member: {
        personId: 'm5',
        name: 'Nguyễn Hùng',
        level: 'admin',
      },
      nowDate: DAYTIME_VN,
    });
    expect(founderFamRes.attemptedTokens).toBe(0);
    expect(founderFamMessaging.sent).toHaveLength(0);

    // 2. Thành viên mới vào nhà bằng inviteCode -> gửi cho u_founder, không gửi lại cho u_new.
    await db.doc('families/F1/members/u_new').set({
      personId: 'm6',
      name: 'Trần Thị Mai',
      level: 'member',
      inviteCode: 'FAM001',
    });
    await db.doc('users/u_new/devices/d1').set({
      fcmToken: 'tok_new_should_not_receive',
      platform: 'android',
      notifyMemberJoined: true,
    });

    const joinFamMessaging = new FakeMessaging();
    const joinFamRes = await handleFamilyMemberJoined({
      db,
      messaging: joinFamMessaging,
      familyId: 'F1',
      uid: 'u_new',
      member: {
        personId: 'm6',
        name: 'Trần Thị Mai',
        level: 'member',
        inviteCode: 'FAM001',
      },
      nowDate: DAYTIME_VN,
    });
    expect(joinFamRes.attemptedTokens).toBe(1);
    expect(joinFamMessaging.sent).toHaveLength(1);
    const joinFamMsg = joinFamMessaging.sent[0];
    expect(joinFamMsg.tokens).toEqual(['tok_founder']);
    expect(joinFamMsg.android?.notification?.channelId).toBe(
      'family_hub_reminders',
    );
    expectValidStandardData(joinFamMsg.data, {
      type: 'member',
      space: 'family',
      targetId: 'u_new',
      familyId: 'F1',
      clanId: '',
    });
    expectNoEmoji(joinFamMsg);

    // 3. Người sáng lập tạo họ (inviteCode rỗng) -> KHÔNG gửi.
    await db.doc('clans/C1/members/u_clan_founder').set({
      personId: 'm4',
      name: 'Bác Cường',
      level: 'admin',
    });
    await db.doc('users/u_clan_founder/devices/d1').set({
      fcmToken: 'tok_clan_founder',
      platform: 'android',
      notifyMemberJoined: true,
    });
    await db.doc('users/u_clan_founder/devices/d2_off').set({
      fcmToken: 'tok_clan_founder_off',
      platform: 'ios',
      notifyMemberJoined: false,
    });

    const founderClanMessaging = new FakeMessaging();
    const founderClanRes = await handleClanMemberJoined({
      db,
      messaging: founderClanMessaging,
      clanId: 'C1',
      uid: 'u_clan_founder',
      member: {
        personId: 'm4',
        name: 'Bác Cường',
        level: 'admin',
        inviteCode: '   ',
      },
      nowDate: DAYTIME_VN,
    });
    expect(founderClanRes.attemptedTokens).toBe(0);

    // 4. Thành viên mới vào họ bằng mã -> gửi cho u_clan_founder (chỉ thiết bị bật notifyMemberJoined).
    await db.doc('clans/C1/members/u_clan_new').set({
      personId: 'p_tuan',
      name: 'Chú Tuấn',
      level: 'member',
      inviteCode: 'CLAN01',
    });
    await db.doc('users/u_clan_new/devices/d1').set({
      fcmToken: 'tok_clan_new',
      platform: 'android',
      notifyMemberJoined: true,
    });

    const joinClanMessaging = new FakeMessaging();
    const joinClanRes = await handleClanMemberJoined({
      db,
      messaging: joinClanMessaging,
      clanId: 'C1',
      uid: 'u_clan_new',
      member: {
        personId: 'p_tuan',
        name: 'Chú Tuấn',
        level: 'member',
        inviteCode: 'CLAN01',
      },
      nowDate: DAYTIME_VN,
    });
    expect(joinClanRes.attemptedTokens).toBe(1);
    expect(joinClanMessaging.sent).toHaveLength(1);
    expect(joinClanMessaging.sent[0].tokens).toEqual(['tok_clan_founder']);
    expect(joinClanMessaging.sent[0].android?.notification?.channelId).toBe(
      'family_hub_reminders',
    );
    expectValidStandardData(joinClanMessaging.sent[0].data, {
      type: 'member',
      space: 'clan',
      targetId: 'u_clan_new',
      familyId: '',
      clanId: 'C1',
    });
    expectNoEmoji(joinClanMessaging.sent[0]);
  });

  test('mọi thông báo thường bị tạm hoãn trong giờ yên tĩnh và toàn bộ chuỗi không chứa emoji', async () => {
    await db.doc('families/F1/members/u_a').set({
      personId: 'p_a',
      name: 'Anh A',
      level: 'admin',
    });
    await db.doc('families/F1/members/u_b').set({
      personId: 'p_b',
      name: 'Chị B',
      level: 'member',
    });
    await db.doc('clans/C1/members/u_a').set({
      personId: 'p_a',
      name: 'Anh A',
      level: 'admin',
    });
    await db.doc('clans/C1/members/u_b').set({
      personId: 'p_b',
      name: 'Chị B',
      level: 'member',
    });

    await db.doc('users/u_b/devices/d_quiet').set({
      fcmToken: 'tok_b_quiet',
      platform: 'android',
      quietHoursEnabled: true,
      quietStart: '22:00',
      quietEnd: '06:30',
      notifyMessages: true,
      notifyTasks: true,
      notifyInvitations: true,
      notifyMemberJoined: true,
      showDmPreviewOnLockScreen: true,
    });

    const m = new FakeMessaging();

    const results = await Promise.all([
      handleFamilyMessageCreated({
        db,
        messaging: m,
        familyId: 'F1',
        msgId: 'm1',
        message: {
          channel: 'familyChat',
          senderPersonId: 'p_a',
          senderName: 'Anh A',
          content: 'Tin nhắn thử giờ yên tĩnh',
        },
        nowDate: QUIET_NIGHT_VN,
      }),
      handleDirectMessageCreated({
        db,
        messaging: m,
        familyId: 'F1',
        msgId: 'dm1',
        message: {
          channel: 'direct',
          senderPersonId: 'p_a',
          senderName: 'Anh A',
          content: 'Tin riêng giờ yên tĩnh',
          participantIds: ['p_a', 'p_b'],
        },
        nowDate: QUIET_NIGHT_VN,
      }),
      handleClanMessageCreated({
        db,
        messaging: m,
        clanId: 'C1',
        msgId: 'cm1',
        message: {
          channel: 'clanBroadcast',
          senderPersonId: 'p_a',
          senderName: 'Anh A',
          content: 'Bảng tin họ giờ yên tĩnh',
        },
        nowDate: QUIET_NIGHT_VN,
      }),
      handleEventInvitationCreated({
        db,
        messaging: m,
        space: 'family',
        spaceId: 'F1',
        invId: 'i1',
        invitation: {
          title: 'Họp mặt',
          dateLabel: 'Thứ Bảy',
          hostPersonId: 'p_a',
          hostName: 'Anh A',
          inviteeIds: ['p_b'],
        },
        nowDate: QUIET_NIGHT_VN,
      }),
      handleTaskWritten({
        db,
        messaging: m,
        space: 'family',
        spaceId: 'F1',
        taskId: 't1',
        before: null,
        after: {
          title: 'Dọn sân',
          assigneeIds: ['p_b'],
          completed: false,
          createdById: 'p_a',
          createdByName: 'Anh A',
        },
        nowDate: QUIET_NIGHT_VN,
      }),
      handleFamilyMemberJoined({
        db,
        messaging: m,
        familyId: 'F1',
        uid: 'u_a',
        member: {
          personId: 'p_a',
          name: 'Anh A',
          inviteCode: 'FAM999',
        },
        nowDate: QUIET_NIGHT_VN,
      }),
      handleClanMemberJoined({
        db,
        messaging: m,
        clanId: 'C1',
        uid: 'u_a',
        member: {
          personId: 'p_a',
          name: 'Anh A',
          inviteCode: 'CLAN99',
        },
        nowDate: QUIET_NIGHT_VN,
      }),
    ]);

    for (const r of results) {
      expect(r.attemptedTokens).toBe(0);
    }
    expect(m.sent).toHaveLength(0);
  });
});
