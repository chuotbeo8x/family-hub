import { ensureDefaultApp } from './firebase_app';
import { getFirestore, type Firestore } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';
import {
  onDocumentCreated,
  onDocumentWritten,
} from 'firebase-functions/v2/firestore';
import {
  sendPushToUids,
  type MessagingLike,
  type SendPushResult,
} from './fcm';
import { t } from './messages';

const REGION = 'asia-southeast1';
const CHANNEL_MESSAGES = 'family_hub_messages';
const CHANNEL_REMINDERS = 'family_hub_reminders';

const EMPTY_RESULT: SendPushResult = {
  attemptedTokens: 0,
  successCount: 0,
  failureCount: 0,
  removedTokenCount: 0,
};

function ensureApp(): void {
  ensureDefaultApp();
}

function cleanText(raw: unknown): string {
  return typeof raw === 'string' ? raw.trim() : '';
}

function cleanStringList(raw: unknown): string[] {
  if (!Array.isArray(raw)) return [];
  const out: string[] = [];
  const seen = new Set<string>();
  for (const item of raw) {
    const text = cleanText(item);
    if (text.length > 0 && !seen.has(text)) {
      seen.add(text);
      out.push(text);
    }
  }
  return out;
}

function hasLinkedEvent(raw: unknown): boolean {
  if (raw === null || raw === undefined) return false;
  if (typeof raw === 'string') return raw.trim().length > 0;
  return true;
}

export function truncatePreview(raw: unknown, maxLength: number): string {
  const normalized = cleanText(raw).replace(/\s+/g, ' ');
  if (normalized.length === 0 || maxLength <= 0) return '';
  const chars = Array.from(normalized);
  if (chars.length <= maxLength && normalized.length <= maxLength) {
    return normalized;
  }
  if (maxLength <= 3) {
    const shortSlice = chars.slice(0, maxLength);
    while (shortSlice.length > 0 && shortSlice.join('').length > maxLength) {
      shortSlice.pop();
    }
    return shortSlice.join('');
  }
  const sliced = chars.slice(0, maxLength - 3);
  while (sliced.length > 0 && `${sliced.join('').trimEnd()}...`.length > maxLength) {
    sliced.pop();
  }
  const prefix = sliced.join('').trimEnd();
  return prefix.length > 0 ? `${prefix}...` : '';
}

export function directConversationKey(a: string, b: string): string {
  const ids = [a, b].sort((x, y) => (x < y ? -1 : x > y ? 1 : 0));
  return `dm:${ids.join('|')}`;
}

export interface MessageDoc {
  id?: unknown;
  channel?: unknown;
  senderPersonId?: unknown;
  senderName?: unknown;
  content?: unknown;
  linkedEventId?: unknown;
  participantIds?: unknown;
}

export interface EventInvitationDoc {
  id?: unknown;
  title?: unknown;
  dateLabel?: unknown;
  hostPersonId?: unknown;
  hostName?: unknown;
  inviteeIds?: unknown;
  cancelled?: unknown;
}

export interface TaskDoc {
  id?: unknown;
  title?: unknown;
  assigneeIds?: unknown;
  dueDate?: unknown;
  completed?: unknown;
  createdById?: unknown;
  createdByName?: unknown;
}

export interface SpaceMemberDoc {
  personId?: unknown;
  name?: unknown;
  level?: unknown;
  inviteCode?: unknown;
}

interface MemberRecord {
  uid: string;
  personId: string;
}

async function loadSpaceMembers(
  db: Firestore,
  space: 'family' | 'clan',
  spaceId: string,
): Promise<MemberRecord[]> {
  const collection = space === 'family' ? 'families' : 'clans';
  const snap = await db.collection(`${collection}/${spaceId}/members`).get();
  return snap.docs
    .map((doc) => ({
      uid: doc.id,
      personId: cleanText(doc.data()?.personId),
    }))
    .filter((m) => m.uid.length > 0);
}

function resolveUidsForPersonIds(
  members: MemberRecord[],
  personIds: string[],
  excludedPersonIds: Set<string>,
): string[] {
  const wanted = new Set(
    personIds.filter((pid) => pid.length > 0 && !excludedPersonIds.has(pid)),
  );
  if (wanted.size === 0) return [];
  const uids: string[] = [];
  const seen = new Set<string>();
  for (const m of members) {
    if (
      m.personId.length > 0 &&
      wanted.has(m.personId) &&
      !excludedPersonIds.has(m.personId) &&
      !seen.has(m.uid)
    ) {
      seen.add(m.uid);
      uids.push(m.uid);
    }
  }
  return uids;
}

interface TaskAssigneeExclusions {
  rawIds: Set<string>;
  personIds: Set<string>;
  uids: Set<string>;
}

const EMPTY_EXCLUSIONS: TaskAssigneeExclusions = {
  rawIds: new Set(),
  personIds: new Set(),
  uids: new Set(),
};

function buildMemberIndexes(members: MemberRecord[]): {
  personUidMap: Map<string, string[]>;
  uidPersonMap: Map<string, string>;
} {
  const personUidMap = new Map<string, string[]>();
  const uidPersonMap = new Map<string, string>();
  for (const m of members) {
    if (m.personId.length > 0) {
      uidPersonMap.set(m.uid, m.personId);
      const list = personUidMap.get(m.personId);
      if (list) {
        list.push(m.uid);
      } else {
        personUidMap.set(m.personId, [m.uid]);
      }
    }
  }
  return { personUidMap, uidPersonMap };
}

function buildTaskCreatorExclusions(
  createdById: string,
  members: MemberRecord[],
  spaceMemberPersonMap?: Map<string, string>,
): TaskAssigneeExclusions {
  const rawIds = new Set<string>();
  const personIds = new Set<string>();
  const uids = new Set<string>();
  if (createdById.length === 0) {
    return { rawIds, personIds, uids };
  }

  rawIds.add(createdById);
  if (createdById === 'self') {
    return { rawIds, personIds, uids };
  }

  const { personUidMap, uidPersonMap } = buildMemberIndexes(members);

  const excludePersonAndUids = (pid: string) => {
    if (pid.length === 0) return;
    personIds.add(pid);
    for (const u of personUidMap.get(pid) ?? []) {
      uids.add(u);
    }
  };

  if (createdById.startsWith('cm_')) {
    const targetUid = createdById.slice(3);
    if (targetUid.length > 0) {
      uids.add(targetUid);
      const pid =
        uidPersonMap.get(targetUid) ?? spaceMemberPersonMap?.get(createdById);
      if (pid) {
        excludePersonAndUids(pid);
      }
    }
    return { rawIds, personIds, uids };
  }

  const mappedFromSpace = spaceMemberPersonMap?.get(createdById);
  const normalizedPid = mappedFromSpace
    ? mappedFromSpace
    : createdById.startsWith('gen_')
      ? createdById.slice(4)
      : createdById;
  excludePersonAndUids(normalizedPid);

  if (!mappedFromSpace && !createdById.startsWith('gen_')) {
    for (const m of members) {
      if (m.uid === createdById) {
        uids.add(m.uid);
        if (m.personId.length > 0) {
          excludePersonAndUids(m.personId);
        }
      }
    }
  }

  return { rawIds, personIds, uids };
}

function resolveTaskAssigneeUids(
  members: MemberRecord[],
  rawIds: string[],
  exclusions: TaskAssigneeExclusions,
  spaceMemberPersonMap?: Map<string, string>,
): { uids: string[]; hasUnresolved: boolean } {
  const uids: string[] = [];
  const seen = new Set<string>();
  let hasUnresolved = false;

  const addUid = (m: MemberRecord) => {
    if (m.personId.length > 0 && exclusions.personIds.has(m.personId)) return;
    if (exclusions.uids.has(m.uid)) return;
    if (!seen.has(m.uid)) {
      seen.add(m.uid);
      uids.push(m.uid);
    }
  };

  for (const rawId of rawIds) {
    if (rawId.length === 0 || rawId === 'self') continue;
    if (exclusions.rawIds.has(rawId)) continue;

    if (rawId.startsWith('cm_')) {
      const targetUid = rawId.slice(3);
      if (targetUid.length === 0) continue;
      if (exclusions.uids.has(targetUid)) continue;
      let matched = false;
      for (const m of members) {
        if (m.uid === targetUid) {
          matched = true;
          addUid(m);
        }
      }
      if (!matched) hasUnresolved = true;
      continue;
    }

    const mappedFromSpace = spaceMemberPersonMap?.get(rawId);
    const normalizedPid = mappedFromSpace
      ? mappedFromSpace
      : rawId.startsWith('gen_')
        ? rawId.slice(4)
        : rawId;
    if (normalizedPid.length === 0) continue;
    if (exclusions.personIds.has(normalizedPid)) {
      continue;
    }

    let matchedByPerson = false;
    for (const m of members) {
      if (m.personId === normalizedPid) {
        matchedByPerson = true;
        addUid(m);
      }
    }

    if (!matchedByPerson && !rawId.startsWith('gen_')) {
      if (exclusions.uids.has(rawId)) continue;
      let matchedByUid = false;
      for (const m of members) {
        if (m.uid === rawId) {
          matchedByUid = true;
          addUid(m);
        }
      }
      if (!matchedByUid) {
        hasUnresolved = true;
      }
    } else if (!matchedByPerson) {
      hasUnresolved = true;
    }
  }

  return { uids, hasUnresolved };
}

async function loadSpaceMemberPersonMap(
  db: Firestore,
  space: 'family' | 'clan',
  spaceId: string,
): Promise<Map<string, string>> {
  const collection = space === 'family' ? 'families' : 'clans';
  const snap = await db
    .doc(`${collection}/${spaceId}/spaceSettings/value`)
    .get();
  const map = new Map<string, string>();
  if (!snap.exists) return map;
  const raw = (snap.data() ?? {}) as Record<string, unknown>;
  const unwrapped =
    raw.value && typeof raw.value === 'object'
      ? (raw.value as Record<string, unknown>)
      : raw;
  const nestedSpace = unwrapped[space];
  const rawMembers = Array.isArray(unwrapped.members)
    ? unwrapped.members
    : nestedSpace &&
        typeof nestedSpace === 'object' &&
        Array.isArray((nestedSpace as Record<string, unknown>).members)
      ? (nestedSpace as Record<string, unknown>).members
      : null;
  if (!Array.isArray(rawMembers)) return map;
  for (const item of rawMembers) {
    if (!item || typeof item !== 'object') continue;
    const rec = item as Record<string, unknown>;
    const id = cleanText(rec.id);
    const personId = cleanText(rec.personId);
    if (id.length > 0 && personId.length > 0) {
      map.set(id, personId);
    }
  }
  return map;
}

export async function handleFamilyMessageCreated(params: {
  db: Firestore;
  messaging: MessagingLike;
  familyId: string;
  msgId: string;
  message: MessageDoc;
  nowDate?: Date;
  /** `event.id` của sự kiện gây ra tin: giao lặp thì không gửi lại. */
  eventId?: string;
}): Promise<SendPushResult> {
  const familyId = params.familyId.trim();
  const msgId = params.msgId.trim();
  if (!familyId || !msgId) return EMPTY_RESULT;

  if (hasLinkedEvent(params.message.linkedEventId)) {
    return EMPTY_RESULT;
  }

  const channel = cleanText(params.message.channel);
  if (channel !== 'familyChat' && channel !== 'seniorMailbox') {
    return EMPTY_RESULT;
  }

  const senderPersonId = cleanText(params.message.senderPersonId);
  const members = await loadSpaceMembers(params.db, 'family', familyId);
  const recipientUids = members
    .filter(
      (m) =>
        senderPersonId.length === 0 || m.personId !== senderPersonId,
    )
    .map((m) => m.uid);

  if (recipientUids.length === 0) return EMPTY_RESULT;

  const savedName = cleanText(params.message.senderName);
  const preview = truncatePreview(params.message.content, 120);

  return sendPushToUids(params.db, params.messaging, {
    dedupeKey: params.eventId,
    uids: recipientUids,
    text: (lang) => {
      const name = savedName || t('commonFamilyMember', {}, lang);
      return {
        title: t(
          channel === 'seniorMailbox' ? 'pushSeniorMailTitle' : 'pushFamilyChatTitle',
          { name },
          lang,
        ),
        body: preview || t('pushFamilyChatEmpty', {}, lang),
      };
    },
    channelId: CHANNEL_MESSAGES,
    categoryKey: 'notifyMessages',
    isEmergency: false,
    nowDate: params.nowDate,
    data: {
      type: 'message',
      space: 'family',
      targetId: channel,
      familyId,
      clanId: '',
      alertId: '',
    },
  });
}

export async function handleDirectMessageCreated(params: {
  db: Firestore;
  messaging: MessagingLike;
  familyId: string;
  msgId: string;
  message: MessageDoc;
  nowDate?: Date;
  /** `event.id` của sự kiện gây ra tin: giao lặp thì không gửi lại. */
  eventId?: string;
}): Promise<SendPushResult> {
  const familyId = params.familyId.trim();
  const msgId = params.msgId.trim();
  if (!familyId || !msgId) return EMPTY_RESULT;

  const channel = cleanText(params.message.channel);
  if (channel.length > 0 && channel !== 'direct') {
    return EMPTY_RESULT;
  }

  const senderPersonId = cleanText(params.message.senderPersonId);
  if (senderPersonId.length === 0) return EMPTY_RESULT;

  const participants = cleanStringList(params.message.participantIds);
  if (participants.length < 2 || !participants.includes(senderPersonId)) {
    return EMPTY_RESULT;
  }

  const recipientPersonIds = participants.filter(
    (pid) => pid !== senderPersonId,
  );
  if (recipientPersonIds.length === 0) return EMPTY_RESULT;

  const members = await loadSpaceMembers(params.db, 'family', familyId);
  const recipientUids = resolveUidsForPersonIds(
    members,
    recipientPersonIds,
    new Set([senderPersonId]),
  );
  if (recipientUids.length === 0) return EMPTY_RESULT;

  const savedName = cleanText(params.message.senderName);
  const preview = truncatePreview(params.message.content, 80);
  const targetId = directConversationKey(senderPersonId, recipientPersonIds[0]);

  return sendPushToUids(params.db, params.messaging, {
    dedupeKey: params.eventId,
    uids: recipientUids,
    text: (lang, device) => {
      const name = savedName || t('commonFamilyMember', {}, lang);
      const hiddenBody = t('pushDmHidden', { name }, lang);
      return {
        title: t('pushDmTitle', { name }, lang),
        // Nội dung tin chỉ hiện khi máy bật xem trước trên màn hình khoá.
        body:
          device.showDmPreviewOnLockScreen === true && preview
            ? preview
            : hiddenBody,
      };
    },
    channelId: CHANNEL_MESSAGES,
    categoryKey: 'notifyMessages',
    isEmergency: false,
    nowDate: params.nowDate,
    data: {
      type: 'dm',
      space: 'family',
      targetId,
      familyId,
      clanId: '',
      alertId: '',
    },
  });
}

export async function handleClanMessageCreated(params: {
  db: Firestore;
  messaging: MessagingLike;
  clanId: string;
  msgId: string;
  message: MessageDoc;
  nowDate?: Date;
  /** `event.id` của sự kiện gây ra tin: giao lặp thì không gửi lại. */
  eventId?: string;
}): Promise<SendPushResult> {
  const clanId = params.clanId.trim();
  const msgId = params.msgId.trim();
  if (!clanId || !msgId) return EMPTY_RESULT;

  if (hasLinkedEvent(params.message.linkedEventId)) {
    return EMPTY_RESULT;
  }

  const channel = cleanText(params.message.channel);
  if (channel !== 'clanBroadcast') {
    return EMPTY_RESULT;
  }

  const senderPersonId = cleanText(params.message.senderPersonId);
  const members = await loadSpaceMembers(params.db, 'clan', clanId);
  const recipientUids = members
    .filter(
      (m) =>
        senderPersonId.length === 0 || m.personId !== senderPersonId,
    )
    .map((m) => m.uid);

  if (recipientUids.length === 0) return EMPTY_RESULT;

  const savedName = cleanText(params.message.senderName);
  const preview = truncatePreview(params.message.content, 120);

  return sendPushToUids(params.db, params.messaging, {
    dedupeKey: params.eventId,
    uids: recipientUids,
    text: (lang) => ({
      title: t(
        'pushClanBoardTitle',
        { name: savedName || t('pushClanBoardSenderDefault', {}, lang) },
        lang,
      ),
      body: preview || t('pushClanBoardEmpty', {}, lang),
    }),
    channelId: CHANNEL_MESSAGES,
    categoryKey: 'notifyMessages',
    isEmergency: false,
    nowDate: params.nowDate,
    data: {
      type: 'message',
      space: 'clan',
      targetId: 'clanBroadcast',
      familyId: '',
      clanId,
      alertId: '',
    },
  });
}

export async function handleEventInvitationCreated(params: {
  db: Firestore;
  messaging: MessagingLike;
  space: 'family' | 'clan';
  spaceId: string;
  invId: string;
  invitation: EventInvitationDoc;
  nowDate?: Date;
  /** `event.id` của sự kiện gây ra tin: giao lặp thì không gửi lại. */
  eventId?: string;
}): Promise<SendPushResult> {
  const spaceId = params.spaceId.trim();
  const invId = params.invId.trim();
  if (!spaceId || !invId) return EMPTY_RESULT;
  if (params.invitation.cancelled === true) return EMPTY_RESULT;

  const hostPersonId = cleanText(params.invitation.hostPersonId);
  const excluded = new Set<string>(hostPersonId ? [hostPersonId] : []);
  const inviteeIds = cleanStringList(params.invitation.inviteeIds).filter(
    (pid) => !excluded.has(pid),
  );
  if (inviteeIds.length === 0) return EMPTY_RESULT;

  const members = await loadSpaceMembers(params.db, params.space, spaceId);
  const recipientUids = resolveUidsForPersonIds(members, inviteeIds, excluded);
  if (recipientUids.length === 0) return EMPTY_RESULT;

  const hostName = cleanText(params.invitation.hostName);
  const invTitle = cleanText(params.invitation.title);
  const dateLabel = cleanText(params.invitation.dateLabel);

  return sendPushToUids(params.db, params.messaging, {
    dedupeKey: params.eventId,
    uids: recipientUids,
    text: (lang) => ({
      title: t(
        'pushInviteTitle',
        {
          host: hostName || t('commonFamilyMember', {}, lang),
          event: invTitle || t('pushInviteEventDefault', {}, lang),
        },
        lang,
      ),
      body: dateLabel || t('pushInviteOpenApp', {}, lang),
    }),
    channelId: CHANNEL_REMINDERS,
    categoryKey: 'notifyInvitations',
    isEmergency: false,
    nowDate: params.nowDate,
    data: {
      type: 'invitation',
      space: params.space,
      targetId: invId,
      familyId: params.space === 'family' ? spaceId : '',
      clanId: params.space === 'clan' ? spaceId : '',
      alertId: '',
    },
  });
}

export interface ScholarshipRoundDoc {
  schoolYear?: unknown;
  deadline?: unknown;
  closed?: unknown;
}

/**
 * Ban khuyến học vừa mở đợt (tạo mới, hoặc mở lại đợt đã đóng): báo cả họ
 * để nộp thành tích. Sửa đợt đang mở hay đóng đợt thì không gửi.
 */
export async function handleScholarshipRoundWritten(params: {
  db: Firestore;
  messaging: MessagingLike;
  clanId: string;
  roundId: string;
  before: ScholarshipRoundDoc | null;
  after: ScholarshipRoundDoc | null;
  nowDate?: Date;
  /** `event.id` của sự kiện gây ra tin: giao lặp thì không gửi lại. */
  eventId?: string;
}): Promise<SendPushResult> {
  const clanId = params.clanId.trim();
  const roundId = params.roundId.trim();
  if (!clanId || !roundId || !params.after) return EMPTY_RESULT;
  if (params.after.closed === true) return EMPTY_RESULT;
  const justOpened =
    params.before === null || params.before.closed === true;
  if (!justOpened) return EMPTY_RESULT;

  const members = await loadSpaceMembers(params.db, 'clan', clanId);
  const recipientUids = members.map((m) => m.uid);
  if (recipientUids.length === 0) return EMPTY_RESULT;

  const year = cleanText(params.after.schoolYear);
  const deadline = cleanText(params.after.deadline);
  return sendPushToUids(params.db, params.messaging, {
    dedupeKey: params.eventId,
    uids: recipientUids,
    text: (lang) => ({
      title: year
        ? t('pushScholarshipTitleYear', { year }, lang)
        : t('pushScholarshipTitle', {}, lang),
      body: deadline
        ? t('pushScholarshipBodyDeadline', { deadline }, lang)
        : t('pushScholarshipBody', {}, lang),
    }),
    channelId: CHANNEL_REMINDERS,
    categoryKey: 'notifyMessages',
    isEmergency: false,
    nowDate: params.nowDate,
    data: {
      type: 'scholarship',
      space: 'clan',
      targetId: roundId,
      familyId: '',
      clanId,
      alertId: '',
    },
  });
}

export async function handleTaskWritten(params: {
  db: Firestore;
  messaging: MessagingLike;
  space: 'family' | 'clan';
  spaceId: string;
  taskId: string;
  before: TaskDoc | null;
  after: TaskDoc | null;
  nowDate?: Date;
  /** `event.id` của sự kiện gây ra tin: giao lặp thì không gửi lại. */
  eventId?: string;
}): Promise<SendPushResult> {
  const spaceId = params.spaceId.trim();
  const taskId = params.taskId.trim();
  if (!spaceId || !taskId) return EMPTY_RESULT;

  const after = params.after;
  if (!after || after.completed === true) return EMPTY_RESULT;

  const isCreate = params.before === null;
  const beforeIdList = cleanStringList(params.before?.assigneeIds);
  const beforeIdSet = new Set(beforeIdList);
  const afterIdList = cleanStringList(after.assigneeIds);
  const newlyAddedIds = afterIdList.filter((id) => !beforeIdSet.has(id));
  if (newlyAddedIds.length === 0) return EMPTY_RESULT;

  const members = await loadSpaceMembers(params.db, params.space, spaceId);
  if (members.length === 0) return EMPTY_RESULT;

  const createdById = cleanText(after.createdById);
  const { personUidMap } = buildMemberIndexes(members);
  let exclusions = isCreate
    ? buildTaskCreatorExclusions(createdById, members)
    : EMPTY_EXCLUSIONS;

  let beforeResolved = isCreate
    ? { uids: [] as string[], hasUnresolved: false }
    : resolveTaskAssigneeUids(members, beforeIdList, EMPTY_EXCLUSIONS);
  let addedResolved = resolveTaskAssigneeUids(
    members,
    newlyAddedIds,
    exclusions,
  );

  const needsCreatorSpaceMap =
    isCreate &&
    createdById.length > 0 &&
    createdById !== 'self' &&
    !createdById.startsWith('cm_') &&
    !createdById.startsWith('gen_') &&
    !personUidMap.has(createdById);

  if (
    beforeResolved.hasUnresolved ||
    addedResolved.hasUnresolved ||
    (needsCreatorSpaceMap && addedResolved.uids.length > 0)
  ) {
    const spaceMemberMap = await loadSpaceMemberPersonMap(
      params.db,
      params.space,
      spaceId,
    );
    if (spaceMemberMap.size > 0) {
      if (isCreate) {
        exclusions = buildTaskCreatorExclusions(
          createdById,
          members,
          spaceMemberMap,
        );
      }
      if (!isCreate) {
        beforeResolved = resolveTaskAssigneeUids(
          members,
          beforeIdList,
          EMPTY_EXCLUSIONS,
          spaceMemberMap,
        );
      }
      addedResolved = resolveTaskAssigneeUids(
        members,
        newlyAddedIds,
        exclusions,
        spaceMemberMap,
      );
    }
  }

  const beforeUids = new Set(beforeResolved.uids);
  const recipientUids = addedResolved.uids.filter((uid) => !beforeUids.has(uid));

  if (recipientUids.length === 0) return EMPTY_RESULT;

  const savedTaskTitle = cleanText(after.title);
  const createdByName = cleanText(after.createdByName);
  const dueDate = cleanText(after.dueDate);

  return sendPushToUids(params.db, params.messaging, {
    dedupeKey: params.eventId,
    uids: recipientUids,
    text: (lang) => {
      const task = savedTaskTitle || t('pushTaskDefaultTitle', {}, lang);
      return {
        title:
          isCreate && createdByName.length > 0
            ? t('pushTaskAssignedBy', { name: createdByName }, lang)
            : t('pushTaskAssigned', {}, lang),
        body:
          dueDate.length > 0
            ? t('pushTaskDue', { task, due: dueDate }, lang)
            : task,
      };
    },
    channelId: CHANNEL_REMINDERS,
    categoryKey: 'notifyTasks',
    isEmergency: false,
    nowDate: params.nowDate,
    data: {
      type: 'task',
      space: params.space,
      targetId: taskId,
      familyId: params.space === 'family' ? spaceId : '',
      clanId: params.space === 'clan' ? spaceId : '',
      alertId: '',
    },
  });
}

async function handleMemberJoined(params: {
  db: Firestore;
  messaging: MessagingLike;
  space: 'family' | 'clan';
  spaceId: string;
  uid: string;
  member: SpaceMemberDoc;
  nowDate?: Date;
  /** `event.id` của sự kiện gây ra tin: giao lặp thì không gửi lại. */
  eventId?: string;
}): Promise<SendPushResult> {
  const spaceId = params.spaceId.trim();
  const joinedUid = params.uid.trim();
  if (!spaceId || !joinedUid) return EMPTY_RESULT;

  const inviteCode = cleanText(params.member.inviteCode);
  if (inviteCode.length === 0) return EMPTY_RESULT;

  const members = await loadSpaceMembers(params.db, params.space, spaceId);
  const recipientUids = members
    .map((m) => m.uid)
    .filter((uid) => uid !== joinedUid);

  if (recipientUids.length === 0) return EMPTY_RESULT;

  const savedName = cleanText(params.member.name);
  const isFamily = params.space === 'family';

  return sendPushToUids(params.db, params.messaging, {
    dedupeKey: params.eventId,
    uids: recipientUids,
    text: (lang) => {
      const name = savedName || t('pushMemberDefaultName', {}, lang);
      return isFamily
        ? {
            title: t('pushMemberJoinedFamilyTitle', {}, lang),
            body: t('pushMemberJoinedFamilyBody', { name }, lang),
          }
        : {
            title: t('pushMemberJoinedClanTitle', {}, lang),
            body: t('pushMemberJoinedClanBody', { name }, lang),
          };
    },
    channelId: CHANNEL_REMINDERS,
    categoryKey: 'notifyMemberJoined',
    isEmergency: false,
    nowDate: params.nowDate,
    data: {
      type: 'member',
      space: params.space,
      targetId: joinedUid,
      familyId: isFamily ? spaceId : '',
      clanId: isFamily ? '' : spaceId,
      alertId: '',
    },
  });
}

export async function handleFamilyMemberJoined(params: {
  db: Firestore;
  messaging: MessagingLike;
  familyId: string;
  uid: string;
  member: SpaceMemberDoc;
  nowDate?: Date;
  /** `event.id` của sự kiện gây ra tin: giao lặp thì không gửi lại. */
  eventId?: string;
}): Promise<SendPushResult> {
  return handleMemberJoined({
    db: params.db,
    messaging: params.messaging,
    space: 'family',
    spaceId: params.familyId,
    uid: params.uid,
    member: params.member,
    nowDate: params.nowDate,
    eventId: params.eventId,
  });
}

export async function handleClanMemberJoined(params: {
  db: Firestore;
  messaging: MessagingLike;
  clanId: string;
  uid: string;
  member: SpaceMemberDoc;
  nowDate?: Date;
  /** `event.id` của sự kiện gây ra tin: giao lặp thì không gửi lại. */
  eventId?: string;
}): Promise<SendPushResult> {
  return handleMemberJoined({
    db: params.db,
    messaging: params.messaging,
    space: 'clan',
    spaceId: params.clanId,
    uid: params.uid,
    member: params.member,
    nowDate: params.nowDate,
    eventId: params.eventId,
  });
}

export const onFamilyMessageCreated = onDocumentCreated(
  {
    document: 'families/{fid}/familyMessages/{msgId}',
    region: REGION,
  },
  async (event) => {
    ensureApp();
    const snap = event.data;
    if (!snap) return;
    await handleFamilyMessageCreated({
      db: getFirestore(),
      messaging: getMessaging(),
      eventId: event.id,
      familyId: event.params.fid,
      msgId: event.params.msgId,
      message: (snap.data() ?? {}) as MessageDoc,
    });
  },
);

export const onDirectMessageCreated = onDocumentCreated(
  {
    document: 'families/{fid}/directMessages/{msgId}',
    region: REGION,
  },
  async (event) => {
    ensureApp();
    const snap = event.data;
    if (!snap) return;
    await handleDirectMessageCreated({
      db: getFirestore(),
      messaging: getMessaging(),
      eventId: event.id,
      familyId: event.params.fid,
      msgId: event.params.msgId,
      message: (snap.data() ?? {}) as MessageDoc,
    });
  },
);

export const onClanMessageCreated = onDocumentCreated(
  {
    document: 'clans/{cid}/familyMessages/{msgId}',
    region: REGION,
  },
  async (event) => {
    ensureApp();
    const snap = event.data;
    if (!snap) return;
    await handleClanMessageCreated({
      db: getFirestore(),
      messaging: getMessaging(),
      eventId: event.id,
      clanId: event.params.cid,
      msgId: event.params.msgId,
      message: (snap.data() ?? {}) as MessageDoc,
    });
  },
);

export const onFamilyEventInvitationCreated = onDocumentCreated(
  {
    document: 'families/{fid}/eventInvitations/{invId}',
    region: REGION,
  },
  async (event) => {
    ensureApp();
    const snap = event.data;
    if (!snap) return;
    await handleEventInvitationCreated({
      db: getFirestore(),
      messaging: getMessaging(),
      eventId: event.id,
      space: 'family',
      spaceId: event.params.fid,
      invId: event.params.invId,
      invitation: (snap.data() ?? {}) as EventInvitationDoc,
    });
  },
);

export const onClanEventInvitationCreated = onDocumentCreated(
  {
    document: 'clans/{cid}/eventInvitations/{invId}',
    region: REGION,
  },
  async (event) => {
    ensureApp();
    const snap = event.data;
    if (!snap) return;
    await handleEventInvitationCreated({
      db: getFirestore(),
      messaging: getMessaging(),
      eventId: event.id,
      space: 'clan',
      spaceId: event.params.cid,
      invId: event.params.invId,
      invitation: (snap.data() ?? {}) as EventInvitationDoc,
    });
  },
);

export const onFamilyTaskWritten = onDocumentWritten(
  {
    document: 'families/{fid}/tasks/{taskId}',
    region: REGION,
  },
  async (event) => {
    ensureApp();
    const beforeSnap = event.data?.before;
    const afterSnap = event.data?.after;
    await handleTaskWritten({
      db: getFirestore(),
      messaging: getMessaging(),
      eventId: event.id,
      space: 'family',
      spaceId: event.params.fid,
      taskId: event.params.taskId,
      before: beforeSnap?.exists ? (beforeSnap.data() as TaskDoc) : null,
      after: afterSnap?.exists ? (afterSnap.data() as TaskDoc) : null,
    });
  },
);

export const onClanTaskWritten = onDocumentWritten(
  {
    document: 'clans/{cid}/tasks/{taskId}',
    region: REGION,
  },
  async (event) => {
    ensureApp();
    const beforeSnap = event.data?.before;
    const afterSnap = event.data?.after;
    await handleTaskWritten({
      db: getFirestore(),
      messaging: getMessaging(),
      eventId: event.id,
      space: 'clan',
      spaceId: event.params.cid,
      taskId: event.params.taskId,
      before: beforeSnap?.exists ? (beforeSnap.data() as TaskDoc) : null,
      after: afterSnap?.exists ? (afterSnap.data() as TaskDoc) : null,
    });
  },
);

export const onFamilyMemberJoined = onDocumentCreated(
  {
    document: 'families/{fid}/members/{uid}',
    region: REGION,
  },
  async (event) => {
    ensureApp();
    const snap = event.data;
    if (!snap) return;
    await handleFamilyMemberJoined({
      db: getFirestore(),
      messaging: getMessaging(),
      eventId: event.id,
      familyId: event.params.fid,
      uid: event.params.uid,
      member: (snap.data() ?? {}) as SpaceMemberDoc,
    });
  },
);

export const onClanMemberJoined = onDocumentCreated(
  {
    document: 'clans/{cid}/members/{uid}',
    region: REGION,
  },
  async (event) => {
    ensureApp();
    const snap = event.data;
    if (!snap) return;
    await handleClanMemberJoined({
      db: getFirestore(),
      messaging: getMessaging(),
      eventId: event.id,
      clanId: event.params.cid,
      uid: event.params.uid,
      member: (snap.data() ?? {}) as SpaceMemberDoc,
    });
  },
);

export const onClanScholarshipRoundWritten = onDocumentWritten(
  {
    document: 'clans/{cid}/scholarshipRounds/{roundId}',
    region: REGION,
  },
  async (event) => {
    ensureApp();
    const beforeSnap = event.data?.before;
    const afterSnap = event.data?.after;
    await handleScholarshipRoundWritten({
      db: getFirestore(),
      messaging: getMessaging(),
      eventId: event.id,
      clanId: event.params.cid,
      roundId: event.params.roundId,
      before: beforeSnap?.exists
        ? (beforeSnap.data() as ScholarshipRoundDoc)
        : null,
      after: afterSnap?.exists
        ? (afterSnap.data() as ScholarshipRoundDoc)
        : null,
    });
  },
);
