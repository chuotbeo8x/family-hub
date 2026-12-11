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
  handleScholarshipRoundWritten,
  handleTaskWritten,
  truncatePreview,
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
    // events.ts
    expect(functionsIndex.onFamilyMessageCreated).toBeDefined();
    expect(functionsIndex.onDirectMessageCreated).toBeDefined();
    expect(functionsIndex.onClanMessageCreated).toBeDefined();
    expect(functionsIndex.onFamilyEventInvitationCreated).toBeDefined();
    expect(functionsIndex.onClanEventInvitationCreated).toBeDefined();
    expect(functionsIndex.onFamilyTaskWritten).toBeDefined();
    expect(functionsIndex.onClanTaskWritten).toBeDefined();
    expect(functionsIndex.onClanScholarshipRoundWritten).toBeDefined();
    expect(functionsIndex.onFamilyMemberJoined).toBeDefined();
    expect(functionsIndex.onClanMemberJoined).toBeDefined();
    // sos.ts
    expect(functionsIndex.onSosAlertCreated).toBeDefined();
    // invites.ts
    expect(functionsIndex.redeemFamilyInvite).toBeDefined();
    expect(functionsIndex.redeemClanInvite).toBeDefined();
    expect(functionsIndex.redeemSeniorInvite).toBeDefined();
    // lunar.ts
    expect(functionsIndex.solarToLunar).toBeDefined();
    expect(functionsIndex.lunarToSolar).toBeDefined();
    expect(functionsIndex.lunarToSolarSafe).toBeDefined();
    expect(functionsIndex.daysUntilLunarAnniversary).toBeDefined();
    expect(functionsIndex.parseVnDate).toBeDefined();
    expect(functionsIndex.toVnDateComponents).toBeDefined();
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

    // 2b. Giao việc dùng SpaceMember.id ('fm2') ánh xạ qua cấu trúc thật spaceSettings/value.
    await db.doc('families/F1/spaceSettings/value').set({
      value: {
        space: 'family',
        name: 'Nhà Họ Nguyễn',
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

  test('đọc đúng spaceSettings/value cho cả Gia đình và Dòng họ, cập nhật đổi ID cùng 1 người không gửi trùng, và giữ fallback cấu trúc cũ', async () => {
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

    await db.doc('families/F1/spaceSettings/value').set({
      value: {
        space: 'family',
        name: 'Gia đình',
        members: [
          { id: 'fm1', personId: 'm5', name: 'Nguyễn Hùng' },
          { id: 'fm2', personId: 'm6', name: 'Trần Thị Mai' },
          { id: 'mem_an', personId: 'm8', name: 'Nguyễn Minh An' },
        ],
      },
    });

    // Cập nhật đổi từ SpaceMember.id ('fm2') sang personId ('m6') của cùng 1 người -> KHÔNG gửi trùng.
    const samePerson1 = new FakeMessaging();
    const res1 = await handleTaskWritten({
      db,
      messaging: samePerson1,
      space: 'family',
      spaceId: 'F1',
      taskId: 'task_rename_1',
      before: { assigneeIds: ['fm2'], completed: false },
      after: { title: 'Đón con', assigneeIds: ['m6'], completed: false },
      nowDate: DAYTIME_VN,
    });
    expect(res1.attemptedTokens).toBe(0);
    expect(samePerson1.sent).toHaveLength(0);

    // Cập nhật đổi từ personId ('m6') sang SpaceMember.id ('fm2') và thêm 'mem_an' -> CHỈ gửi cho u_an.
    const samePerson2 = new FakeMessaging();
    const res2 = await handleTaskWritten({
      db,
      messaging: samePerson2,
      space: 'family',
      spaceId: 'F1',
      taskId: 'task_rename_2',
      before: { assigneeIds: ['m6'], completed: false },
      after: {
        title: 'Đón con',
        assigneeIds: ['fm2', 'mem_an'],
        completed: false,
      },
      nowDate: DAYTIME_VN,
    });
    expect(res2.attemptedTokens).toBe(1);
    expect(samePerson2.sent).toHaveLength(1);
    expect(samePerson2.sent[0].tokens).toEqual(['tok_an']);

    // Dòng họ: clans/{cid}/spaceSettings/value cấu trúc thật { value: { space: 'clan', members: [...] } }.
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
    await db.doc('users/u_clan_1/devices/d1').set({
      fcmToken: 'tok_clan_1',
      platform: 'android',
      notifyTasks: true,
    });
    await db.doc('users/u_clan_2/devices/d1').set({
      fcmToken: 'tok_clan_2',
      platform: 'android',
      notifyTasks: true,
    });
    await db.doc('clans/C1/spaceSettings/value').set({
      value: {
        space: 'clan',
        name: 'Họ Nguyễn',
        members: [
          { id: 'mem_tuan', personId: 'p_tuan', name: 'Chú Tuấn' },
          { id: 'mem_binh', personId: 'p_binh', name: 'Anh Bình' },
        ],
      },
    });

    const clanCreateMessaging = new FakeMessaging();
    const clanCreateRes = await handleTaskWritten({
      db,
      messaging: clanCreateMessaging,
      space: 'clan',
      spaceId: 'C1',
      taskId: 'ctask_space_1',
      before: null,
      after: {
        title: 'Sửa cổng nhà thờ',
        assigneeIds: ['mem_binh'],
        completed: false,
        createdById: 'mem_tuan',
        createdByName: 'Chú Tuấn',
      },
      nowDate: DAYTIME_VN,
    });
    expect(clanCreateRes.attemptedTokens).toBe(1);
    expect(clanCreateMessaging.sent[0].tokens).toEqual(['tok_clan_2']);

    // Cập nhật việc dòng họ đổi 'mem_binh' -> 'p_binh' -> KHÔNG gửi trùng.
    const clanRenameMessaging = new FakeMessaging();
    const clanRenameRes = await handleTaskWritten({
      db,
      messaging: clanRenameMessaging,
      space: 'clan',
      spaceId: 'C1',
      taskId: 'ctask_space_1',
      before: { assigneeIds: ['mem_binh'], completed: false },
      after: {
        title: 'Sửa cổng nhà thờ',
        assigneeIds: ['p_binh'],
        completed: false,
      },
      nowDate: DAYTIME_VN,
    });
    expect(clanRenameRes.attemptedTokens).toBe(0);
    expect(clanRenameMessaging.sent).toHaveLength(0);

    // Fallback an toàn cho cấu trúc lồng cũ { family: { members: [...] } }.
    await db.doc('families/F1/spaceSettings/value').set({
      family: {
        members: [{ id: 'fm_legacy', personId: 'm8', name: 'Nguyễn Minh An' }],
      },
    });
    const legacyMessaging = new FakeMessaging();
    const legacyRes = await handleTaskWritten({
      db,
      messaging: legacyMessaging,
      space: 'family',
      spaceId: 'F1',
      taskId: 'task_legacy_nested',
      before: null,
      after: {
        title: 'Kiểm tra điện nước',
        assigneeIds: ['fm_legacy'],
        completed: false,
        createdById: 'm5',
        createdByName: 'Nguyễn Hùng',
      },
      nowDate: DAYTIME_VN,
    });
    expect(legacyRes.attemptedTokens).toBe(1);
    expect(legacyMessaging.sent[0].tokens).toEqual(['tok_an']);
  });

  test('chuẩn hoá và loại đúng createdById khi tạo việc mới dù createdById và assigneeIds dùng hai dạng ID khác nhau', async () => {
    await db.doc('families/F1/members/u_creator').set({
      personId: 'm_creator',
      name: 'Nguyễn Hùng',
      level: 'admin',
    });
    await db.doc('families/F1/members/u_other').set({
      personId: 'm_other',
      name: 'Trần Thị Mai',
      level: 'member',
    });
    await db.doc('users/u_creator/devices/d1').set({
      fcmToken: 'tok_creator',
      platform: 'android',
      notifyTasks: true,
    });
    await db.doc('users/u_other/devices/d1').set({
      fcmToken: 'tok_other',
      platform: 'android',
      notifyTasks: true,
    });
    await db.doc('families/F1/spaceSettings/value').set({
      value: {
        space: 'family',
        name: 'Gia đình',
        members: [
          { id: 'fm1', personId: 'm_creator', name: 'Nguyễn Hùng' },
          { id: 'fm_self', personId: 'm_creator', name: 'Nguyễn Hùng' },
          { id: 'fm2', personId: 'm_other', name: 'Trần Thị Mai' },
        ],
      },
    });

    // Case 1: createdById = 'fm1', assigneeIds = ['fm1', 'm_other']
    const m1 = new FakeMessaging();
    const r1 = await handleTaskWritten({
      db,
      messaging: m1,
      space: 'family',
      spaceId: 'F1',
      taskId: 't_c1',
      before: null,
      after: {
        title: 'Việc 1',
        assigneeIds: ['fm1', 'm_other'],
        completed: false,
        createdById: 'fm1',
        createdByName: 'Nguyễn Hùng',
      },
      nowDate: DAYTIME_VN,
    });
    expect(r1.attemptedTokens).toBe(1);
    expect(m1.sent[0].tokens).toEqual(['tok_other']);

    // Case 2: createdById = 'fm1', assigneeIds toàn personId thuần ['m_creator', 'm_other']
    // -> vẫn phải tải spaceSettings/value để chuẩn hoá 'fm1' -> 'm_creator' và loại u_creator.
    const m2 = new FakeMessaging();
    const r2 = await handleTaskWritten({
      db,
      messaging: m2,
      space: 'family',
      spaceId: 'F1',
      taskId: 't_c2',
      before: null,
      after: {
        title: 'Việc 2',
        assigneeIds: ['m_creator', 'm_other'],
        completed: false,
        createdById: 'fm1',
        createdByName: 'Nguyễn Hùng',
      },
      nowDate: DAYTIME_VN,
    });
    expect(r2.attemptedTokens).toBe(1);
    expect(m2.sent[0].tokens).toEqual(['tok_other']);

    // Case 3: createdById = 'fm_self', assigneeIds = ['cm_u_creator', 'm_other']
    const m3 = new FakeMessaging();
    const r3 = await handleTaskWritten({
      db,
      messaging: m3,
      space: 'family',
      spaceId: 'F1',
      taskId: 't_c3',
      before: null,
      after: {
        title: 'Việc 3',
        assigneeIds: ['cm_u_creator', 'm_other'],
        completed: false,
        createdById: 'fm_self',
        createdByName: 'Nguyễn Hùng',
      },
      nowDate: DAYTIME_VN,
    });
    expect(r3.attemptedTokens).toBe(1);
    expect(m3.sent[0].tokens).toEqual(['tok_other']);

    // Case 4: createdById = 'cm_u_creator', assigneeIds = ['m_creator', 'm_other']
    const m4 = new FakeMessaging();
    const r4 = await handleTaskWritten({
      db,
      messaging: m4,
      space: 'family',
      spaceId: 'F1',
      taskId: 't_c4',
      before: null,
      after: {
        title: 'Việc 4',
        assigneeIds: ['m_creator', 'm_other'],
        completed: false,
        createdById: 'cm_u_creator',
        createdByName: 'Nguyễn Hùng',
      },
      nowDate: DAYTIME_VN,
    });
    expect(r4.attemptedTokens).toBe(1);
    expect(m4.sent[0].tokens).toEqual(['tok_other']);

    // Case 5: createdById = 'cm_u_creator', assigneeIds = ['fm1', 'fm2']
    const m5 = new FakeMessaging();
    const r5 = await handleTaskWritten({
      db,
      messaging: m5,
      space: 'family',
      spaceId: 'F1',
      taskId: 't_c5',
      before: null,
      after: {
        title: 'Việc 5',
        assigneeIds: ['fm1', 'fm2'],
        completed: false,
        createdById: 'cm_u_creator',
        createdByName: 'Nguyễn Hùng',
      },
      nowDate: DAYTIME_VN,
    });
    expect(r5.attemptedTokens).toBe(1);
    expect(m5.sent[0].tokens).toEqual(['tok_other']);

    // Case 6: createdById = 'gen_m_creator', assigneeIds = ['m_creator', 'cm_u_creator', 'fm1', 'm_other']
    const m6 = new FakeMessaging();
    const r6 = await handleTaskWritten({
      db,
      messaging: m6,
      space: 'family',
      spaceId: 'F1',
      taskId: 't_c6',
      before: null,
      after: {
        title: 'Việc 6',
        assigneeIds: ['m_creator', 'cm_u_creator', 'fm1', 'm_other'],
        completed: false,
        createdById: 'gen_m_creator',
        createdByName: 'Nguyễn Hùng',
      },
      nowDate: DAYTIME_VN,
    });
    expect(r6.attemptedTokens).toBe(1);
    expect(m6.sent[0].tokens).toEqual(['tok_other']);

    // Case 7: Dòng họ: createdById = 'mem_tuan', assigneeIds toàn personId ['p_tuan', 'p_binh']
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
    await db.doc('users/u_clan_1/devices/d1').set({
      fcmToken: 'tok_clan_1',
      platform: 'android',
      notifyTasks: true,
    });
    await db.doc('users/u_clan_2/devices/d1').set({
      fcmToken: 'tok_clan_2',
      platform: 'android',
      notifyTasks: true,
    });
    await db.doc('clans/C1/spaceSettings/value').set({
      value: {
        space: 'clan',
        name: 'Họ Nguyễn',
        members: [
          { id: 'mem_tuan', personId: 'p_tuan', name: 'Chú Tuấn' },
          { id: 'mem_binh', personId: 'p_binh', name: 'Anh Bình' },
        ],
      },
    });
    const m7 = new FakeMessaging();
    const r7 = await handleTaskWritten({
      db,
      messaging: m7,
      space: 'clan',
      spaceId: 'C1',
      taskId: 'ct_c7',
      before: null,
      after: {
        title: 'Việc họ',
        assigneeIds: ['p_tuan', 'p_binh'],
        completed: false,
        createdById: 'mem_tuan',
        createdByName: 'Chú Tuấn',
      },
      nowDate: DAYTIME_VN,
    });
    expect(r7.attemptedTokens).toBe(1);
    expect(m7.sent[0].tokens).toEqual(['tok_clan_2']);

    // Case 8: tự giao việc cho mình qua 2 SpaceMember.id khác nhau cùng trỏ tới m_creator -> 0 thông báo;
    // và cm_<uid> khi không có spaceSettings/value vẫn loại đúng m_creator.
    const m8 = new FakeMessaging();
    const r8 = await handleTaskWritten({
      db,
      messaging: m8,
      space: 'family',
      spaceId: 'F1',
      taskId: 't_c8',
      before: null,
      after: {
        title: 'Việc tự nhắc',
        assigneeIds: ['fm_self'],
        completed: false,
        createdById: 'fm1',
        createdByName: 'Nguyễn Hùng',
      },
      nowDate: DAYTIME_VN,
    });
    expect(r8.attemptedTokens).toBe(0);
    expect(m8.sent).toHaveLength(0);

    await db.doc('families/F2/members/u_creator').set({
      personId: 'm_creator',
      name: 'Nguyễn Hùng',
      level: 'admin',
    });
    await db.doc('families/F2/members/u_other').set({
      personId: 'm_other',
      name: 'Trần Thị Mai',
      level: 'member',
    });
    const m9 = new FakeMessaging();
    const r9 = await handleTaskWritten({
      db,
      messaging: m9,
      space: 'family',
      spaceId: 'F2',
      taskId: 't_c9',
      before: null,
      after: {
        title: 'Việc F2 không có spaceSettings',
        assigneeIds: ['m_creator', 'm_other'],
        completed: false,
        createdById: 'cm_u_creator',
        createdByName: 'Nguyễn Hùng',
      },
      nowDate: DAYTIME_VN,
    });
    expect(r9.attemptedTokens).toBe(1);
    expect(m9.sent[0].tokens).toEqual(['tok_other']);
  });

  test('fcm.ts dọn fcmToken lỗi registration-token-not-registered khi onDirectMessageCreated tách 2 nhóm body và khi 1 nhóm vượt quá 500 token', async () => {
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

    // Tạo 502 thiết bị ẩn DM (tách thành 2 chunk: 500 + 2) + 2 thiết bị bật xem trước DM.
    const batch1 = db.batch();
    for (let i = 0; i < 400; i++) {
      const idx = String(i).padStart(3, '0');
      batch1.set(db.doc(`users/u_mai/devices/d_hidden_${idx}`), {
        fcmToken: `tok_hidden_${idx}`,
        platform: 'android',
        showDmPreviewOnLockScreen: false,
      });
    }
    await batch1.commit();

    const batch2 = db.batch();
    for (let i = 400; i < 502; i++) {
      const idx = String(i).padStart(3, '0');
      batch2.set(db.doc(`users/u_mai/devices/d_hidden_${idx}`), {
        fcmToken: `tok_hidden_${idx}`,
        platform: 'android',
        showDmPreviewOnLockScreen: false,
      });
    }
    batch2.set(db.doc('users/u_mai/devices/d_preview_dead'), {
      fcmToken: 'tok_preview_dead',
      platform: 'ios',
      showDmPreviewOnLockScreen: true,
    });
    batch2.set(db.doc('users/u_mai/devices/d_preview_alive'), {
      fcmToken: 'tok_preview_alive',
      platform: 'ios',
      showDmPreviewOnLockScreen: true,
    });
    await batch2.commit();

    const deadTokens = new Set([
      'tok_hidden_010',
      'tok_hidden_501',
      'tok_preview_dead',
    ]);
    const messaging = new FakeMessaging();
    messaging.nextResponseFactory = (msg) => {
      let successCount = 0;
      let failureCount = 0;
      const responses = msg.tokens.map((tok, i) => {
        if (deadTokens.has(tok)) {
          failureCount += 1;
          return {
            success: false,
            error: {
              code:
                tok === 'tok_hidden_501'
                  ? 'messaging/registration-token-not-registered'
                  : 'registration-token-not-registered',
              message: 'Requested entity was not found.',
            } as never,
          };
        }
        successCount += 1;
        return { success: true, messageId: `ok_${i}` };
      });
      return { successCount, failureCount, responses };
    };

    const res = await handleDirectMessageCreated({
      db,
      messaging,
      familyId: 'F1',
      msgId: 'dm_chunk_cleanup',
      message: {
        id: 'dm_chunk_cleanup',
        channel: 'direct',
        senderPersonId: 'm5',
        senderName: 'Nguyễn Hùng',
        content: 'Nội dung tin riêng cần bảo mật khi ở màn khoá',
        participantIds: ['m5', 'm6'],
      },
      nowDate: DAYTIME_VN,
    });

    expect(res.attemptedTokens).toBe(504);
    expect(res.successCount).toBe(501);
    expect(res.failureCount).toBe(3);
    expect(res.removedTokenCount).toBe(3);

    // 3 lần gọi: nhóm ẩn chunk 1 (500), nhóm ẩn chunk 2 (2), nhóm xem trước (2).
    expect(messaging.sent).toHaveLength(3);
    expect(messaging.sent.map((m) => m.tokens.length)).toEqual([500, 2, 2]);
    expect(messaging.sent[0].notification?.body).toBe(
      'Tin nhắn mới từ Nguyễn Hùng',
    );
    expect(messaging.sent[1].notification?.body).toBe(
      'Tin nhắn mới từ Nguyễn Hùng',
    );
    expect(messaging.sent[2].notification?.body).toBe(
      'Nội dung tin riêng cần bảo mật khi ở màn khoá',
    );

    const [
      deadChunk1Snap,
      deadChunk2Snap,
      deadPreviewSnap,
      aliveChunk1Snap,
      aliveChunk2Snap,
      alivePreviewSnap,
    ] = await Promise.all([
      db.doc('users/u_mai/devices/d_hidden_010').get(),
      db.doc('users/u_mai/devices/d_hidden_501').get(),
      db.doc('users/u_mai/devices/d_preview_dead').get(),
      db.doc('users/u_mai/devices/d_hidden_000').get(),
      db.doc('users/u_mai/devices/d_hidden_500').get(),
      db.doc('users/u_mai/devices/d_preview_alive').get(),
    ]);

    expect(deadChunk1Snap.data()?.fcmToken).toBeUndefined();
    expect(deadChunk2Snap.data()?.fcmToken).toBeUndefined();
    expect(deadPreviewSnap.data()?.fcmToken).toBeUndefined();
    expect(aliveChunk1Snap.data()?.fcmToken).toBe('tok_hidden_000');
    expect(aliveChunk2Snap.data()?.fcmToken).toBe('tok_hidden_500');
    expect(alivePreviewSnap.data()?.fcmToken).toBe('tok_preview_alive');
  });

  test('truncatePreview cắt chuỗi dài có UTF-16 surrogate pair ngay tại ranh giới 80 không làm vỡ surrogate pair', () => {
    const LONE_SURROGATE_RE =
      /[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]/;
    const surrogateChar = '\uD835\uDC00'; // Ký tự surrogate pair (2 UTF-16 code units)

    // 1. Surrogate pair nằm tại vị trí UTF-16 76..77 (với '...' thành 81 > 80) -> phải lùi trọn ký tự.
    const at76 = `${'a'.repeat(76)}${surrogateChar}bcdef`;
    const out76 = truncatePreview(at76, 80);
    expect(out76).toBe(`${'a'.repeat(76)}...`);
    expect(out76.length).toBeLessThanOrEqual(80);
    expect(LONE_SURROGATE_RE.test(out76)).toBe(false);
    expect(() => encodeURIComponent(out76)).not.toThrow();

    // 2. Surrogate pair nằm tại vị trí UTF-16 75..76 (cộng '...' vừa tròn 80).
    const at75 = `${'a'.repeat(75)}${surrogateChar}bcdef`;
    const out75 = truncatePreview(at75, 80);
    expect(out75).toBe(`${'a'.repeat(75)}${surrogateChar}...`);
    expect(out75.length).toBe(80);
    expect(LONE_SURROGATE_RE.test(out75)).toBe(false);
    expect(() => encodeURIComponent(out75)).not.toThrow();

    // 3. Surrogate pair vắt qua đúng ranh giới UTF-16 thứ 80 (vị trí 79..80).
    const cross80 = `${'a'.repeat(79)}${surrogateChar}`;
    const outCross80 = truncatePreview(cross80, 80);
    expect(outCross80).toBe(`${'a'.repeat(77)}...`);
    expect(outCross80.length).toBe(80);
    expect(LONE_SURROGATE_RE.test(outCross80)).toBe(false);
    expect(() => encodeURIComponent(outCross80)).not.toThrow();

    // 4. Chuỗi dài vừa tròn 80 UTF-16 code units kết thúc bằng surrogate pair -> giữ nguyên.
    const exact80 = `${'a'.repeat(78)}${surrogateChar}`;
    const outExact80 = truncatePreview(exact80, 80);
    expect(outExact80).toBe(exact80);
    expect(outExact80.length).toBe(80);
    expect(LONE_SURROGATE_RE.test(outExact80)).toBe(false);

    // 5. Nhiều surrogate pair ở đầu làm UTF-16 length > 80 dù số code point < 80.
    const manySurrogates = `${surrogateChar.repeat(10)}${'a'.repeat(65)}`;
    const outMany = truncatePreview(manySurrogates, 80);
    expect(outMany.length).toBeLessThanOrEqual(80);
    expect(outMany.endsWith('...')).toBe(true);
    expect(LONE_SURROGATE_RE.test(outMany)).toBe(false);
    expect(() => encodeURIComponent(outMany)).not.toThrow();

    // 6. Ranh giới maxLength <= 3 với surrogate pair không vượt maxLength và không vỡ surrogate.
    const shortSurrogates = `${surrogateChar}${surrogateChar}`;
    const outShort = truncatePreview(shortSurrogates, 3);
    expect(outShort).toBe(surrogateChar);
    expect(outShort.length).toBeLessThanOrEqual(3);
    expect(LONE_SURROGATE_RE.test(outShort)).toBe(false);
  });
});

describe('Khuyến học: báo cả họ khi mở đợt', () => {
  beforeAll(() => {
    if (!process.env.FIRESTORE_EMULATOR_HOST) {
      throw new Error('Cần chạy với FIRESTORE_EMULATOR_HOST');
    }
  });

  beforeEach(async () => {
    await clearEmulatorFirestore();
    await db.doc('clans/C1/members/u_a').set({ personId: 'm1', level: 'admin' });
    await db.doc('clans/C1/members/u_b').set({ personId: 'm2', level: 'member' });
    await db.doc('users/u_a/devices/d1').set({ fcmToken: 'tok_a', platform: 'android' });
    await db.doc('users/u_b/devices/d1').set({ fcmToken: 'tok_b', platform: 'android' });
  });

  test('tạo đợt mới: gửi cho mọi thành viên họ, có năm học và hạn nộp', async () => {
    const m = new FakeMessaging();
    const res = await handleScholarshipRoundWritten({
      db,
      messaging: m,
      clanId: 'C1',
      roundId: 'sr_1',
      before: null,
      after: { schoolYear: '2026-2027', deadline: '30/06/2027', closed: false },
      nowDate: DAYTIME_VN,
    });
    expect(res.attemptedTokens).toBe(2);
    const msg = m.sent[0];
    expect([...msg.tokens].sort()).toEqual(['tok_a', 'tok_b']);
    expect(msg.notification?.title).toBe('Đã mở đợt khuyến học 2026-2027');
    expect(msg.notification?.body).toContain('30/06/2027');
    expect(msg.data?.type).toBe('scholarship');
    expect(EMOJI_RE.test(`${msg.notification?.title}${msg.notification?.body}`)).toBe(false);
  });

  test('mở lại đợt đã đóng thì gửi; sửa đợt đang mở hoặc đóng đợt thì không', async () => {
    const reopen = new FakeMessaging();
    await handleScholarshipRoundWritten({
      db, messaging: reopen, clanId: 'C1', roundId: 'sr_1',
      before: { schoolYear: '2026-2027', closed: true },
      after: { schoolYear: '2026-2027', closed: false },
      nowDate: DAYTIME_VN,
    });
    expect(reopen.sent).toHaveLength(1);

    const edit = new FakeMessaging();
    await handleScholarshipRoundWritten({
      db, messaging: edit, clanId: 'C1', roundId: 'sr_1',
      before: { schoolYear: '2026-2027', deadline: '30/06/2027', closed: false },
      after: { schoolYear: '2026-2027', deadline: '15/07/2027', closed: false },
      nowDate: DAYTIME_VN,
    });
    expect(edit.sent).toHaveLength(0);

    const close = new FakeMessaging();
    await handleScholarshipRoundWritten({
      db, messaging: close, clanId: 'C1', roundId: 'sr_1',
      before: { schoolYear: '2026-2027', closed: false },
      after: { schoolYear: '2026-2027', closed: true },
      nowDate: DAYTIME_VN,
    });
    expect(close.sent).toHaveLength(0);
  });
});

describe('Thông báo theo ngôn ngữ của từng máy', () => {
  beforeAll(() => {
    if (!process.env.FIRESTORE_EMULATOR_HOST) {
      throw new Error('Cần chạy với FIRESTORE_EMULATOR_HOST');
    }
  });

  beforeEach(async () => {
    await clearEmulatorFirestore();
    await db.doc('families/F1/members/u_hung').set({ personId: 'm5', name: 'Nguyễn Hùng', level: 'admin' });
    await db.doc('families/F1/members/u_mai').set({ personId: 'm6', name: 'Trần Thị Mai', level: 'member' });
    await db.doc('users/u_hung/devices/d1').set({ fcmToken: 'tok_hung', platform: 'android' });
    // Hai máy của Mai: một máy tiếng Anh bật xem trước, một máy không ghi ngôn ngữ.
    await db.doc('users/u_mai/devices/d_en').set({
      fcmToken: 'tok_mai_en',
      platform: 'ios',
      language: 'en',
      showDmPreviewOnLockScreen: true,
    });
    await db.doc('users/u_mai/devices/d_vi').set({ fcmToken: 'tok_mai_vi', platform: 'android' });
  });

  test('tin nhắn riêng: máy tiếng Anh nhận tiêu đề tiếng Anh, máy không ghi ngôn ngữ vẫn nhận tiếng Việt', async () => {
    const m = new FakeMessaging();
    await handleDirectMessageCreated({
      db,
      messaging: m,
      familyId: 'F1',
      msgId: 'dm_lang',
      message: {
        id: 'dm_lang',
        channel: 'direct',
        senderPersonId: 'm5',
        senderName: 'Nguyễn Hùng',
        content: 'Tối nay về ăn cơm nhé',
        participantIds: ['m5', 'm6'],
      },
      nowDate: DAYTIME_VN,
    });
    expect(m.sent).toHaveLength(2);
    const en = m.sent.find((x) => x.tokens.includes('tok_mai_en'))!;
    const vi = m.sent.find((x) => x.tokens.includes('tok_mai_vi'))!;
    expect(en.notification).toEqual({
      title: 'Private message from Nguyễn Hùng',
      body: 'Tối nay về ăn cơm nhé',
    });
    expect(vi.notification).toEqual({
      title: 'Tin nhắn riêng từ Nguyễn Hùng',
      body: 'Tin nhắn mới từ Nguyễn Hùng',
    });
  });

  test('thành viên mới vào nhà: mỗi máy nhận đúng ngôn ngữ của máy', async () => {
    const m = new FakeMessaging();
    await handleFamilyMemberJoined({
      db,
      messaging: m,
      familyId: 'F1',
      uid: 'u_hung',
      member: { personId: 'm5', name: 'Nguyễn Hùng', inviteCode: 'ABC123' },
      nowDate: DAYTIME_VN,
    });
    const en = m.sent.find((x) => x.tokens.includes('tok_mai_en'))!;
    const vi = m.sent.find((x) => x.tokens.includes('tok_mai_vi'))!;
    expect(en.notification).toEqual({
      title: 'New member in your family',
      body: 'Nguyễn Hùng just joined your family.',
    });
    expect(vi.notification).toEqual({
      title: 'Thành viên mới vào gia đình',
      body: 'Nguyễn Hùng vừa vào nhà.',
    });
  });
});
