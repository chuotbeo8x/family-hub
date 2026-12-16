import { randomBytes } from 'node:crypto';
import { ensureDefaultApp } from './firebase_app';
import { getAuth } from 'firebase-admin/auth';
import { FieldValue, getFirestore, type Firestore } from 'firebase-admin/firestore';
import { onCall } from 'firebase-functions/v2/https';
import { inUserLang, userError } from './user_errors';

import { assertRoomForMember } from './limits';
import {
  callerRateKey,
  releaseRateSlot,
  takeRateSlot,
  type RateWindow,
  uidRateKey,
} from './rate_limit';

/** Mã ghép máy ông bà sống lâu nhất 24 giờ kể từ lúc dùng thử (B-002). */
export const SENIOR_INVITE_MAX_TTL_MS = 24 * 60 * 60 * 1000;
/** Số lần nhập sai mã ghép máy ông bà cho phép trong một khung giờ. */
export const SENIOR_REDEEM_MAX_FAILS = 10;
/** Độ dài khung giờ đếm số lần nhập sai. */
export const SENIOR_REDEEM_WINDOW_MS = 60 * 60 * 1000;
/** Số lần nhập sai mã mời nhà/họ cho phép trong một khung giờ. */
export const INVITE_CODE_MAX_FAILS = 10;
/** Độ dài khung giờ đếm số lần nhập sai mã mời nhà/họ. */
export const INVITE_CODE_WINDOW_MS = 60 * 60 * 1000;
function ensureApp(): void {
  ensureDefaultApp();
}

function normalizeCode(raw: unknown): string {
  return typeof raw === 'string' ? raw.trim().toUpperCase() : '';
}

function cleanString(raw: unknown): string {
  return typeof raw === 'string' ? raw.trim() : '';
}

function isValidDocId(id: string): boolean {
  return id.length > 0 && !id.includes('/') && id !== '.' && id !== '..';
}

function isInviteExpired(invite: Record<string, unknown>, nowMs: number): boolean {
  const rawMs = invite.expiresAtMs;
  if (typeof rawMs === 'number' && Number.isFinite(rawMs)) {
    return rawMs <= nowMs;
  }
  const rawIso = invite.expiresAt;
  if (typeof rawIso === 'string') {
    const parsed = Date.parse(rawIso);
    if (Number.isFinite(parsed)) {
      return parsed <= nowMs;
    }
  }
  return true;
}

/**
 * Mã ghép máy ông bà (B-002): ngoài hạn ghi trên mã, mã còn hơn 24 giờ mới
 * hết hạn cũng coi là hết hạn, phòng mã cũ tạo trước khi luật siết lại.
 */
function isSeniorInviteExpired(
  invite: Record<string, unknown>,
  nowMs: number,
): boolean {
  if (isInviteExpired(invite, nowMs)) return true;
  const rawMs = invite.expiresAtMs;
  return (
    typeof rawMs !== 'number' ||
    !Number.isFinite(rawMs) ||
    rawMs - nowMs > SENIOR_INVITE_MAX_TTL_MS
  );
}

/** Giới hạn nhập sai mã ghép máy ông bà theo địa chỉ mạng (B-002). */
const SENIOR_REDEEM_LIMIT: RateWindow = {
  max: SENIOR_REDEEM_MAX_FAILS,
  windowMs: SENIOR_REDEEM_WINDOW_MS,
  messageKey: 'inviteTooManyTries',
};

/**
 * Khoá đếm số lần nhập sai theo địa chỉ mạng của máy gọi. Chỉ lưu mã băm,
 * không lưu địa chỉ. Không biết địa chỉ thì trả rỗng và bỏ qua giới hạn.
 */
export function redeemRateKey(rawRequest: unknown): string {
  return callerRateKey('seniorRedeem', rawRequest);
}

async function takeSeniorRedeemSlot(
  db: Firestore,
  key: string,
  nowMs: number,
): Promise<void> {
  await takeRateSlot(db, key, SENIOR_REDEEM_LIMIT, nowMs);
}

async function releaseSeniorRedeemSlot(
  db: Firestore,
  key: string,
  nowMs: number,
): Promise<void> {
  await releaseRateSlot(db, key, SENIOR_REDEEM_LIMIT, nowMs);
}

/**
 * Giới hạn nhập sai mã mời nhà/họ (xem trước và vào nhà/họ dùng chung một
 * bộ đếm), để không ai dò ra mã của nhà khác.
 */
const INVITE_CODE_LIMIT: RateWindow = {
  max: INVITE_CODE_MAX_FAILS,
  windowMs: INVITE_CODE_WINDOW_MS,
  messageKey: 'inviteTooManyTries',
};

/**
 * Khoá đếm số lần nhập sai mã mời nhà/họ: một theo tài khoản, một theo địa
 * chỉ mạng (để đổi tài khoản cũng không dò tiếp được). Khoá rỗng thì bỏ qua.
 */
export function inviteCodeRateKeys(uid: string, rawRequest: unknown): string[] {
  return [
    uidRateKey('inviteCode', uid),
    callerRateKey('inviteCode', rawRequest),
  ].filter((key) => key.length > 0);
}

/**
 * Chạy [run] trong giới hạn nhập sai mã mời nhà/họ: lấy slot ngay khi vào
 * để tránh gọi song song vượt giới hạn; trả slot nếu không phải mã sai.
 */
async function limitInviteCodeTries<R extends { status: string }>(
  uid: string,
  rawRequest: unknown,
  run: () => Promise<R>,
): Promise<R> {
  const db = getFirestore();
  const keys = inviteCodeRateKeys(uid, rawRequest);
  const nowMs = Date.now();
  const taken: string[] = [];
  try {
    for (const key of keys) {
      await takeRateSlot(db, key, INVITE_CODE_LIMIT, nowMs);
      taken.push(key);
    }
  } catch (err) {
    for (const key of taken) {
      await releaseRateSlot(db, key, INVITE_CODE_LIMIT, nowMs).catch(() => {});
    }
    throw err;
  }
  try {
    const result = await run();
    if (result.status !== 'notFound') {
      const releaseMs = Date.now();
      for (const key of taken) {
        await releaseRateSlot(db, key, INVITE_CODE_LIMIT, releaseMs);
      }
    }
    return result;
  } catch (err) {
    const releaseMs = Date.now();
    for (const key of taken) {
      await releaseRateSlot(db, key, INVITE_CODE_LIMIT, releaseMs).catch(
        () => {},
      );
    }
    throw err;
  }
}

function normalizeFamilyLevel(raw: unknown): 'admin' | 'member' | 'senior' {
  if (raw === 'admin' || raw === 'senior') return raw;
  return 'member';
}

function normalizeClanLevel(
  raw: unknown,
): 'admin' | 'manager' | 'member' | 'viewer' {
  if (raw === 'admin' || raw === 'manager' || raw === 'viewer') return raw;
  return 'member';
}

function normalizeDuties(raw: unknown): string[] {
  if (!Array.isArray(raw)) return [];
  return raw.filter(
    (item): item is string => typeof item === 'string' && item.length > 0,
  );
}

// Tên và mã hồ sơ do app gửi lên: giới hạn độ dài để không ai ghi chuỗi
// dài bất thường vào bản ghi thành viên (hiện trong danh sách, thông báo).
const MAX_NAME_LENGTH = 80;
const MAX_PERSON_ID_LENGTH = 128;

function cleanPersonId(raw: unknown): string {
  const id = cleanString(raw);
  return isValidDocId(id) && id.length <= MAX_PERSON_ID_LENGTH ? id : '';
}

function newSelfPersonId(nowMs: number): string {
  return `p_self_${nowMs}_${randomBytes(4).toString('hex')}`;
}

function clipName(name: string): string {
  const chars = Array.from(name);
  return chars.length <= MAX_NAME_LENGTH
    ? name
    : chars.slice(0, MAX_NAME_LENGTH).join('').trim();
}

/** Mã hồ sơ đang gắn với tài khoản khác trong nhà/họ (trừ chính mình). */
function personIdsOfOtherMembers(
  docs: ReadonlyArray<{ id: string; data(): Record<string, unknown> | undefined }>,
  uid: string,
): Set<string> {
  const out = new Set<string>();
  for (const d of docs) {
    if (d.id === uid) continue;
    const pid = cleanString(d.data()?.personId);
    if (pid.length > 0) out.add(pid);
  }
  return out;
}

function sanitizeUid(raw: string): string {
  const cleaned = raw.replace(/[^a-zA-Z0-9_-]/g, '_');
  return cleaned.length <= 128 ? cleaned : cleaned.slice(0, 128);
}

function resolveDisplayName(
  rawDisplayName: unknown,
  token: Record<string, unknown> | undefined,
  fallback = 'Thành viên',
): string {
  const direct = cleanString(rawDisplayName);
  if (direct.length > 0) return clipName(direct);
  const tokenName = cleanString(token?.name);
  if (tokenName.length > 0) return clipName(tokenName);
  const tokenEmail = cleanString(token?.email);
  if (tokenEmail.length > 0) return clipName(tokenEmail);
  return fallback;
}

export interface RedeemFamilyInviteInput {
  code?: unknown;
  personId?: unknown;
  displayName?: unknown;
}

export interface RedeemFamilyInviteResult {
  status: 'joined' | 'notFound' | 'expired' | 'used' | 'alreadyMember';
  familyId?: string;
  familyName?: string;
  memberCount?: number;
  personId?: string;
  level?: string;
  memberName?: string;
}

export interface RedeemClanInviteInput {
  code?: unknown;
  personId?: unknown;
  displayName?: unknown;
}

export interface RedeemClanInviteResult {
  status: 'joined' | 'notFound' | 'expired' | 'used' | 'alreadyMember';
  clanId?: string;
  clanName?: string;
  personId?: string;
  level?: string;
  duties?: string[];
  branchKey?: string;
  memberName?: string;
  targetPersonId?: string | null;
}

export interface RedeemSeniorInviteInput {
  code?: unknown;
}

export interface RedeemSeniorInviteResult {
  status: 'joined' | 'notFound' | 'expired' | 'used' | 'notSeniorInvite';
  customToken?: string;
  seniorUid?: string;
  familyId?: string;
  familyName?: string;
  personId?: string;
  memberName?: string;
}

export interface PreviewFamilyInviteInput {
  code?: unknown;
}

export interface PreviewFamilyInviteResult {
  status: 'ok' | 'notFound' | 'expired' | 'used' | 'senior' | 'alreadyMember';
  familyName?: string;
  adminName?: string;
  targetName?: string;
}

/**
 * Xem trước mã mời gia đình trước khi vào nhà (L-006). Chỉ đọc, không ghi gì.
 * Chỉ trả tên nhà, tên người tạo mã và tên hồ sơ đã gắn; không bao giờ trả
 * danh sách người trong nhà. Mã không dùng được thì chỉ trả trạng thái.
 */
export const previewFamilyInvite = onCall<
  PreviewFamilyInviteInput,
  Promise<PreviewFamilyInviteResult>
>({ region: 'asia-southeast1' }, inUserLang(async (request) => {
  ensureApp();
  const uid = request.auth?.uid;
  if (!uid) {
    throw userError('unauthenticated', 'inviteSignInFirst');
  }
  return limitInviteCodeTries(uid, request.rawRequest, async () => {
    const code = normalizeCode(request.data?.code);
    if (!isValidDocId(code)) {
      return { status: 'notFound' };
    }
    const db = getFirestore();
    const inviteSnap = await db.doc(`invites/${code}`).get();
    if (!inviteSnap.exists) {
      return { status: 'notFound' };
    }
    const invite = inviteSnap.data() ?? {};
    const familyId = cleanString(invite.familyId);
    if (!isValidDocId(familyId)) {
      return { status: 'notFound' };
    }
    const createdBy = cleanString(invite.createdBy);
    const [familySnap, memberSnap, adminSnap] = await Promise.all([
      db.doc(`families/${familyId}`).get(),
      db.doc(`families/${familyId}/members/${uid}`).get(),
      isValidDocId(createdBy)
        ? db.doc(`families/${familyId}/members/${createdBy}`).get()
        : Promise.resolve(null),
    ]);
    if (!familySnap.exists) {
      return { status: 'notFound' };
    }
    const rawFamilyName = cleanString(familySnap.data()?.name);
    const familyName = rawFamilyName.length > 0 ? rawFamilyName : 'Gia đình';

    if (memberSnap.exists) {
      return { status: 'alreadyMember', familyName };
    }
    if (invite.presetLevel === 'senior') {
      return { status: 'senior' };
    }
    if (isInviteExpired(invite, Date.now())) {
      return { status: 'expired' };
    }
    const uses = typeof invite.uses === 'number' ? invite.uses : -1;
    const maxUses = typeof invite.maxUses === 'number' ? invite.maxUses : 0;
    if (uses < 0 || maxUses <= 0 || uses >= maxUses) {
      return { status: 'used' };
    }

    const result: PreviewFamilyInviteResult = { status: 'ok', familyName };
    const adminName = cleanString(adminSnap?.data()?.name);
    if (adminName.length > 0) result.adminName = adminName;
    const targetName = cleanString(invite.targetName);
    if (targetName.length > 0) result.targetName = targetName;
    return result;
  });
}));

export const redeemFamilyInvite = onCall<
  RedeemFamilyInviteInput,
  Promise<RedeemFamilyInviteResult>
>({ region: 'asia-southeast1' }, inUserLang(async (request) => {
  ensureApp();
  const uid = request.auth?.uid;
  if (!uid) {
    throw userError('unauthenticated', 'inviteSignInFirst');
  }
  return limitInviteCodeTries(uid, request.rawRequest, async () => {
    const code = normalizeCode(request.data?.code);
    if (!isValidDocId(code)) {
      return { status: 'notFound' };
    }

    const fallbackPersonId = cleanPersonId(request.data?.personId);
    const memberName = resolveDisplayName(
      request.data?.displayName,
      request.auth?.token as Record<string, unknown> | undefined,
    );
    const db = getFirestore();

    return db.runTransaction<RedeemFamilyInviteResult>(async (tx) => {
      const inviteRef = db.doc(`invites/${code}`);
      const inviteSnap = await tx.get(inviteRef);
      if (!inviteSnap.exists) {
        return { status: 'notFound' };
      }

      const invite = inviteSnap.data() ?? {};
      const familyId = cleanString(invite.familyId);
      if (!isValidDocId(familyId)) {
        return { status: 'notFound' };
      }

      const memberRef = db.doc(`families/${familyId}/members/${uid}`);
      const userRef = db.doc(`users/${uid}`);
      const familyRef = db.doc(`families/${familyId}`);
      const membersColRef = db.collection(`families/${familyId}/members`);

      const [memberSnap, userSnap, familySnap, membersSnap] = await Promise.all([
        tx.get(memberRef),
        tx.get(userRef),
        tx.get(familyRef),
        tx.get(membersColRef),
      ]);

      if (!familySnap.exists) {
        return { status: 'notFound' };
      }

      const existingFamilyId = cleanString(userSnap.data()?.familyId);
      const rawFamilyName = cleanString(familySnap.data()?.name);
      const familyName = rawFamilyName.length > 0 ? rawFamilyName : 'Gia đình';

      if (memberSnap.exists) {
        const mData = memberSnap.data() ?? {};
        if (existingFamilyId !== familyId) {
          tx.set(
            userRef,
            {
              familyId,
              familyIds: FieldValue.arrayUnion(familyId),
              _by: 'cloud_function',
              _at: FieldValue.serverTimestamp(),
            },
            { merge: true },
          );
        }
        const existingPerson = cleanString(mData.personId);
        return {
          status: 'alreadyMember',
          familyId,
          familyName,
          memberCount: membersSnap.size,
          personId:
            existingPerson.length > 0
              ? existingPerson
              : fallbackPersonId || `p_self_${Date.now()}`,
          level: normalizeFamilyLevel(mData.level),
          memberName: cleanString(mData.name) || memberName,
        };
      }

      const rawFamilyIds = Array.isArray(userSnap.data()?.familyIds)
        ? (userSnap.data()!.familyIds as unknown[])
        : [];
      const otherFamilyIds = Array.from(
        new Set(
          [existingFamilyId, ...rawFamilyIds.map((v) => cleanString(v))].filter(
            (id) => isValidDocId(id) && id !== familyId,
          ),
        ),
      );
      if (otherFamilyIds.length > 0) {
        const otherMemberSnaps = await Promise.all(
          otherFamilyIds.map((otherFid) =>
            tx.get(db.doc(`families/${otherFid}/members/${uid}`)),
          ),
        );
        if (otherMemberSnaps.some((snap) => snap.exists)) {
          throw userError('failed-precondition', 'inviteInOtherFamily');
        }
      }

      if (invite.presetLevel === 'senior') {
        throw userError('failed-precondition', 'inviteIsSeniorCode');
      }

      const nowMs = Date.now();
      if (isInviteExpired(invite, nowMs)) {
        return { status: 'expired' };
      }

      const uses = typeof invite.uses === 'number' ? invite.uses : -1;
      const maxUses = typeof invite.maxUses === 'number' ? invite.maxUses : 0;
      if (uses < 0 || maxUses <= 0 || uses >= maxUses) {
        return { status: 'used' };
      }

      await assertRoomForMember(db, tx, 'families', familyId);

      const targetPersonId = cleanString(invite.targetPersonId);
      // Một hồ sơ chỉ gắn với một tài khoản. Hồ sơ gắn sẵn đã có người nối
      // (L-006), hoặc mã hồ sơ app gửi lên trùng người đang ở trong nhà, thì tạo
      // mã mới: không để người vào sau đọc tin nhắn riêng của người kia.
      const takenPersonIds = personIdsOfOtherMembers(membersSnap.docs, uid);
      const ownPersonId =
        fallbackPersonId.length > 0 && !takenPersonIds.has(fallbackPersonId)
          ? fallbackPersonId
          : newSelfPersonId(nowMs);
      const resolvedPersonId =
        isValidDocId(targetPersonId) && !takenPersonIds.has(targetPersonId)
          ? targetPersonId
          : ownPersonId;
      const level = 'member';

      tx.update(inviteRef, {
        uses: uses + 1,
        _by: 'cloud_function',
        _at: FieldValue.serverTimestamp(),
      });
      tx.set(memberRef, {
        personId: resolvedPersonId,
        name: memberName,
        level,
        joinedAt: new Date(nowMs).toISOString(),
        inviteCode: code,
        _by: 'cloud_function',
        _at: FieldValue.serverTimestamp(),
      });
      tx.set(
        userRef,
        {
          familyId,
          familyIds: FieldValue.arrayUnion(familyId),
          _by: 'cloud_function',
          _at: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );

      return {
        status: 'joined',
        familyId,
        familyName,
        memberCount: membersSnap.size + 1,
        personId: resolvedPersonId,
        level,
        memberName,
      };
    });
  });
}));

export const redeemClanInvite = onCall<
  RedeemClanInviteInput,
  Promise<RedeemClanInviteResult>
>({ region: 'asia-southeast1' }, inUserLang(async (request) => {
  ensureApp();
  const uid = request.auth?.uid;
  if (!uid) {
    throw userError('unauthenticated', 'inviteSignInFirst');
  }
  return limitInviteCodeTries(uid, request.rawRequest, async () => {
    const code = normalizeCode(request.data?.code);
    if (!isValidDocId(code)) {
      return { status: 'notFound' };
    }

    const fallbackPersonId = cleanPersonId(request.data?.personId);
    const memberName = resolveDisplayName(
      request.data?.displayName,
      request.auth?.token as Record<string, unknown> | undefined,
    );
    const db = getFirestore();

    return db.runTransaction<RedeemClanInviteResult>(async (tx) => {
      const inviteRef = db.doc(`clanInvites/${code}`);
      const inviteSnap = await tx.get(inviteRef);
      if (!inviteSnap.exists) {
        return { status: 'notFound' };
      }

      const invite = inviteSnap.data() ?? {};
      const clanId = cleanString(invite.clanId);
      if (!isValidDocId(clanId)) {
        return { status: 'notFound' };
      }

      const memberRef = db.doc(`clans/${clanId}/members/${uid}`);
      const userRef = db.doc(`users/${uid}`);
      const clanRef = db.doc(`clans/${clanId}`);

      const [memberSnap, userSnap, clanSnap] = await Promise.all([
        tx.get(memberRef),
        tx.get(userRef),
        tx.get(clanRef),
      ]);

      const existingClanId = cleanString(userSnap.data()?.clanId);
      if (isValidDocId(existingClanId) && existingClanId !== clanId) {
        const otherMemberSnap = await tx.get(
          db.doc(`clans/${existingClanId}/members/${uid}`),
        );
        if (otherMemberSnap.exists) {
          throw userError('failed-precondition', 'inviteInOtherClan');
        }
      }

      if (!clanSnap.exists) {
        return { status: 'notFound' };
      }

      const rawClanName = cleanString(clanSnap.data()?.name);
      const clanName = rawClanName.length > 0 ? rawClanName : 'Dòng họ';

      if (memberSnap.exists) {
        const mData = memberSnap.data() ?? {};
        if (existingClanId !== clanId) {
          tx.set(
            userRef,
            {
              clanId,
              _by: 'cloud_function',
              _at: FieldValue.serverTimestamp(),
            },
            { merge: true },
          );
        }
        const existingPerson = cleanString(mData.personId);
        return {
          status: 'alreadyMember',
          clanId,
          clanName,
          personId:
            existingPerson.length > 0
              ? existingPerson
              : fallbackPersonId || `p_self_${Date.now()}`,
          level: normalizeClanLevel(mData.level),
          duties: normalizeDuties(mData.duties),
          branchKey: typeof mData.branchKey === 'string' ? mData.branchKey : '',
          memberName: cleanString(mData.name) || memberName,
          targetPersonId: null,
        };
      }

      const nowMs = Date.now();
      if (isInviteExpired(invite, nowMs)) {
        return { status: 'expired' };
      }

      const uses = typeof invite.uses === 'number' ? invite.uses : -1;
      const maxUses = typeof invite.maxUses === 'number' ? invite.maxUses : 0;
      if (uses < 0 || maxUses <= 0 || uses >= maxUses) {
        return { status: 'used' };
      }

      const rawPreset = invite.presetLevel;
      if (rawPreset !== 'member' && rawPreset !== 'viewer') {
        throw userError('failed-precondition', 'inviteClanInvalid');
      }
      const presetLevel: 'member' | 'viewer' = rawPreset;

      await assertRoomForMember(db, tx, 'clans', clanId);

      // Một hồ sơ chỉ gắn với một tài khoản. Mã hồ sơ app gửi lên mà trùng
      // người đang ở trong họ, hoặc trùng một người đã có trong gia phả, thì tạo
      // mã mới: nhận người trong gia phả phải qua yêu cầu nhận hồ sơ (người quản
      // lý duyệt), không tự nhận bằng cách gửi mã của người đó.
      const membersSnap = await tx.get(db.collection(`clans/${clanId}/members`));
      const takenPersonIds = personIdsOfOtherMembers(membersSnap.docs, uid);
      const rawTarget = cleanString(invite.targetPersonId);
      let targetPersonId: string | null = null;
      if (isValidDocId(rawTarget) && !takenPersonIds.has(rawTarget)) {
        const targetPersonSnap = await tx.get(
          db.doc(`clans/${clanId}/clanPersons/${rawTarget}`),
        );
        const targetPersonData = targetPersonSnap.data();
        if (targetPersonSnap.exists && targetPersonData?.isAlive !== false) {
          const creatorUid = cleanString(invite.createdBy);
          const creatorDoc = membersSnap.docs
            .find((d) => d.id === creatorUid)
            ?.data();
          const creatorLevel = cleanString(creatorDoc?.level);
          const creatorBranch = cleanString(creatorDoc?.branchKey);
          const targetBranch = cleanString(targetPersonData?.branchKey);
          const creatorCanAssign =
            creatorLevel === 'admin' ||
            (creatorLevel === 'manager' &&
              creatorBranch.length > 0 &&
              targetBranch === creatorBranch);
          if (creatorCanAssign) {
            targetPersonId = rawTarget;
          }
        }
      }
      let ownPersonId = '';
      if (fallbackPersonId.length > 0 && !takenPersonIds.has(fallbackPersonId)) {
        const inTree = await tx.get(
          db.doc(`clans/${clanId}/clanPersons/${fallbackPersonId}`),
        );
        if (!inTree.exists) ownPersonId = fallbackPersonId;
      }
      const resolvedPersonId =
        targetPersonId ?? (ownPersonId || newSelfPersonId(nowMs));

      tx.update(inviteRef, {
        uses: uses + 1,
        _by: 'cloud_function',
        _at: FieldValue.serverTimestamp(),
      });
      tx.set(memberRef, {
        personId: resolvedPersonId,
        name: memberName,
        level: presetLevel,
        duties: [],
        branchKey: '',
        joinedAt: new Date(nowMs).toISOString(),
        inviteCode: code,
        _by: 'cloud_function',
        _at: FieldValue.serverTimestamp(),
      });
      tx.set(
        userRef,
        {
          clanId,
          _by: 'cloud_function',
          _at: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );

      return {
        status: 'joined',
        clanId,
        clanName,
        personId: resolvedPersonId,
        level: presetLevel,
        duties: [],
        branchKey: '',
        memberName,
        targetPersonId,
      };
    });
  });
}));

export const redeemSeniorInvite = onCall<
  RedeemSeniorInviteInput,
  Promise<RedeemSeniorInviteResult>
>({ region: 'asia-southeast1' }, inUserLang(async (request) => {
  ensureApp();
  const db = getFirestore();
  const rateKey = redeemRateKey(request.rawRequest);
  // Hàm này gọi được khi chưa đăng nhập, nên giới hạn số lần nhập sai để
  // không ai dò được mã 6 ký tự (B-002).
  await takeSeniorRedeemSlot(db, rateKey, Date.now());

  const code = normalizeCode(request.data?.code);
  if (!isValidDocId(code)) {
    return { status: 'notFound' };
  }

  const txResult = await db.runTransaction<RedeemSeniorInviteResult>(
    async (tx) => {
      const inviteRef = db.doc(`invites/${code}`);
      const inviteSnap = await tx.get(inviteRef);
      if (!inviteSnap.exists) {
        return { status: 'notFound' };
      }

      const invite = inviteSnap.data() ?? {};
      if (invite.presetLevel !== 'senior') {
        return { status: 'notSeniorInvite' };
      }

      const familyId = cleanString(invite.familyId);
      if (!isValidDocId(familyId)) {
        return { status: 'notFound' };
      }

      const familyRef = db.doc(`families/${familyId}`);
      const familySnap = await tx.get(familyRef);
      if (!familySnap.exists) {
        return { status: 'notFound' };
      }

      const nowMs = Date.now();
      if (isSeniorInviteExpired(invite, nowMs)) {
        return { status: 'expired' };
      }

      // Mã ghép máy ông bà chỉ dùng một lần, dù mã ghi cho phép nhiều hơn.
      const uses = typeof invite.uses === 'number' ? invite.uses : -1;
      const maxUses = typeof invite.maxUses === 'number' ? invite.maxUses : 0;
      if (uses !== 0 || maxUses <= 0) {
        return { status: 'used' };
      }

      const rawTarget = cleanString(invite.targetPersonId);
      const hasTarget = isValidDocId(rawTarget);
      const suffix = randomBytes(6).toString('hex');
      const personId = hasTarget ? rawTarget : `p_senior_${suffix}`;
      const seniorUid = hasTarget
        ? sanitizeUid(`senior_${familyId}_${personId}`)
        : sanitizeUid(`senior_${familyId}_${suffix}`);

      const memberRef = db.doc(`families/${familyId}/members/${seniorUid}`);
      const [membersSnap, memberSnap] = await Promise.all([
        tx.get(db.collection(`families/${familyId}/members`)),
        tx.get(memberRef),
      ]);
      if (
        hasTarget &&
        membersSnap.docs.some(
          (d) => d.id !== seniorUid && cleanString(d.data()?.personId) === rawTarget,
        )
      ) {
        throw userError('failed-precondition', 'inviteSeniorPersonTaken');
      }
      if (
        memberSnap.exists &&
        cleanString(memberSnap.data()?.level) !== 'senior'
      ) {
        throw userError('failed-precondition', 'inviteSeniorAlreadyMember');
      }

      let memberName = cleanString(invite.targetName);
      if (memberName.length === 0 && hasTarget) {
        const personSnap = await tx.get(
          db.doc(`families/${familyId}/persons/${personId}`),
        );
        memberName = cleanString(personSnap.data()?.fullName);
      }
      if (memberName.length === 0) {
        memberName = 'Ông Bà';
      }

      const rawFamilyName = cleanString(familySnap.data()?.name);
      const familyName = rawFamilyName.length > 0 ? rawFamilyName : 'Gia đình';

      const userRef = db.doc(`users/${seniorUid}`);

      tx.update(inviteRef, {
        uses: uses + 1,
        _by: 'cloud_function',
        _at: FieldValue.serverTimestamp(),
      });
      tx.set(memberRef, {
        personId,
        name: memberName,
        level: 'senior',
        joinedAt: new Date(nowMs).toISOString(),
        inviteCode: code,
        _by: 'cloud_function',
        _at: FieldValue.serverTimestamp(),
      });
      tx.set(
        userRef,
        {
          familyId,
          _by: 'cloud_function',
          _at: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );

      return {
        status: 'joined',
        seniorUid,
        familyId,
        familyName,
        personId,
        memberName,
      };
    },
  );

  if (txResult.status !== 'joined' || !txResult.seniorUid) {
    return txResult;
  }

  await releaseSeniorRedeemSlot(db, rateKey, Date.now());

  const customToken = await getAuth().createCustomToken(txResult.seniorUid, {
    familyId: txResult.familyId,
    personId: txResult.personId,
    level: 'senior',
  });

  return {
    ...txResult,
    customToken,
  };
}));
