// Giới hạn miễn phí kiểm ở máy chủ (DEC-034, docs/features/goi-ca-nhan-gia-dinh-dong-ho.md mục 14).
//
// - Con số: tài liệu `appConfig/limits` (sửa trong Firebase Console, sau này ở
//   trang quản trị). Thiếu số nào thì lấy số mặc định `DEFAULT_LIMITS` bên dưới.
//   Số âm (-1) = không giới hạn.
// - Gói: `spacePlans/{kind}_{id}` do trang quản trị bật tay (plan 'plus').
// - Số đã dùng: `spaceUsage/{kind}_{id}` (dung lượng, số người trong gia phả họ)
//   và `userUsage/{uid}` (số nhà/họ đã tạo, giấy tờ Két, dung lượng Két).
//   Chỉ máy chủ ghi; luật Firestore và Storage đọc để chặn.
//
// Luật Firestore/Storage có bản sao số mặc định (hàm `defaultLimits()`).
// tests/limits.test.ts so hai bản để không lệch nhau.
import { ensureDefaultApp } from './firebase_app';
import {
  FieldValue,
  getFirestore,
  type Firestore,
  type Transaction,
} from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import type { HttpsError } from 'firebase-functions/v2/https';
import type { MessageKey } from './messages';
import { userError } from './user_errors';
import { onObjectDeleted, onObjectFinalized } from 'firebase-functions/v2/storage';

const region = 'asia-southeast1';

export type SpaceKind = 'families' | 'clans';
export type Tier = 'free' | 'plus';

export interface SpaceLimits {
  familyMembers: number;
  familyStorageMb: number;
  familyGenerations: number;
  clanMembers: number;
  clanPersons: number;
  clanStorageMb: number;
}

export interface AccountLimits {
  familiesCreated: number;
  clansCreated: number;
  vaultDocs: number;
  vaultStorageMb: number;
}

export interface Limits {
  free: SpaceLimits;
  plus: SpaceLimits;
  account: AccountLimits;
}

export const UNLIMITED = -1;

export const DEFAULT_LIMITS: Limits = {
  free: {
    familyMembers: 8,
    familyStorageMb: 500,
    familyGenerations: 4,
    clanMembers: 30,
    clanPersons: 300,
    clanStorageMb: 1024,
  },
  plus: {
    familyMembers: UNLIMITED,
    familyStorageMb: 10240,
    familyGenerations: 5,
    clanMembers: UNLIMITED,
    clanPersons: UNLIMITED,
    clanStorageMb: 51200,
  },
  account: {
    familiesCreated: 2,
    clansCreated: 1,
    vaultDocs: 10,
    vaultStorageMb: 200,
  },
};

export const LIMITS_DOC = 'appConfig/limits';
export const PLAN_DOC = (kind: SpaceKind, id: string) => `spacePlans/${kind}_${id}`;
export const USER_PLAN_DOC = (uid: string) => `userPlans/${uid}`;
export const SPACE_USAGE_DOC = (kind: SpaceKind, id: string) => `spaceUsage/${kind}_${id}`;
export const USER_USAGE_DOC = (uid: string) => `userUsage/${uid}`;

function pickNumbers<T extends object>(defaults: T, raw: unknown): T {
  const src = (raw && typeof raw === 'object' ? raw : {}) as Record<string, unknown>;
  const out = { ...defaults } as Record<string, number>;
  for (const key of Object.keys(defaults)) {
    const v = src[key];
    if (typeof v === 'number' && Number.isFinite(v)) out[key] = v;
  }
  return out as T;
}

/** Ghép tài liệu cấu hình với số mặc định; số sai kiểu thì bỏ qua. */
export function mergeLimits(raw: unknown): Limits {
  const src = (raw && typeof raw === 'object' ? raw : {}) as Record<string, unknown>;
  return {
    free: pickNumbers(DEFAULT_LIMITS.free, src.free),
    plus: pickNumbers(DEFAULT_LIMITS.plus, src.plus),
    account: pickNumbers(DEFAULT_LIMITS.account, src.account),
  };
}

export async function readLimits(db: Firestore): Promise<Limits> {
  return mergeLimits((await db.doc(LIMITS_DOC).get()).data());
}

/** Gói còn hạn: plan 'plus' và (không có hạn hoặc chưa tới `untilMs`). */
export function tierOf(plan: Record<string, unknown> | undefined, nowMs: number): Tier {
  if (!plan || plan.plan !== 'plus') return 'free';
  const untilMs = typeof plan.untilMs === 'number' ? plan.untilMs : 0;
  return untilMs === 0 || nowMs < untilMs ? 'plus' : 'free';
}

export async function readTier(
  db: Firestore,
  kind: SpaceKind,
  id: string,
  nowMs = Date.now(),
): Promise<Tier> {
  return tierOf((await db.doc(PLAN_DOC(kind, id)).get()).data(), nowMs);
}

/**
 * Tính lại gói hiệu lực của một nhà/họ dựa trên `userPlans/{uid}` của các
 * quản trị viên (`level == 'admin'`).
 * - Có ít nhất 1 quản trị đang ở gói `plus` còn hạn -> nhà/họ ăn theo `plus`
 *   (ưu tiên không thời hạn `untilMs == 0`, hoặc hạn dài nhất).
 * - Không còn quản trị nào là `plus` -> hạ về `free` (trừ khi nhà/họ đang có
 *   ghi đè thủ công `source == 'manual'` còn hiệu lực).
 */
export async function syncSpacePlanFromAdmins(
  db: Firestore,
  kind: SpaceKind,
  id: string,
  nowMs = Date.now(),
): Promise<{ plan: Tier; until: string; untilMs: number; ownerUid: string } | null> {
  if (!id) return null;
  const spaceSnap = await db.doc(`${kind}/${id}`).get();
  if (!spaceSnap.exists) return null;

  const adminsSnap = await db.collection(`${kind}/${id}/members`).where('level', '==', 'admin').get();
  const adminUids = adminsSnap.docs.map((d) => d.id);
  const planSnaps = adminUids.length
    ? await db.getAll(...adminUids.map((uid) => db.doc(USER_PLAN_DOC(uid))))
    : [];

  let best: { until: string; untilMs: number; ownerUid: string } | null = null;
  for (let i = 0; i < adminUids.length; i++) {
    const data = planSnaps[i]?.data();
    if (tierOf(data, nowMs) !== 'plus') continue;
    const until = typeof data?.until === 'string' ? data.until.trim() : '';
    const untilMs = typeof data?.untilMs === 'number' ? data.untilMs : 0;
    if (!best) {
      best = { until, untilMs, ownerUid: adminUids[i] };
    } else if (untilMs === 0 && best.untilMs !== 0) {
      best = { until: '', untilMs: 0, ownerUid: adminUids[i] };
    } else if (best.untilMs !== 0 && untilMs > best.untilMs) {
      best = { until, untilMs, ownerUid: adminUids[i] };
    }
  }

  const planRef = db.doc(PLAN_DOC(kind, id));
  const existing = (await planRef.get()).data();
  if (existing?.source === 'manual' && tierOf(existing, nowMs) === 'plus') {
    const until = typeof existing.until === 'string' ? existing.until : '';
    const untilMs = typeof existing.untilMs === 'number' ? existing.untilMs : 0;
    const manualWins =
      !best ||
      untilMs === 0 ||
      (best.untilMs !== 0 && untilMs >= best.untilMs);
    if (manualWins) {
      await applySpaceStorageLimit(db, kind, id);
      return { plan: 'plus', until, untilMs, ownerUid: '' };
    }
  }

  if (best) {
    await planRef.set({
      kind,
      spaceId: id,
      plan: 'plus',
      until: best.until,
      untilMs: best.untilMs,
      source: 'account',
      ownerUid: best.ownerUid,
      updatedAtMs: nowMs,
    });
    await applySpaceStorageLimit(db, kind, id);
    return { plan: 'plus', until: best.until, untilMs: best.untilMs, ownerUid: best.ownerUid };
  }

  if (existing && (existing.plan === 'plus' || existing.source === 'account')) {
    await planRef.set({
      kind,
      spaceId: id,
      plan: 'free',
      until: '',
      untilMs: 0,
      source: 'account',
      ownerUid: '',
      updatedAtMs: nowMs,
    });
    await applySpaceStorageLimit(db, kind, id);
  }
  return { plan: 'free', until: '', untilMs: 0, ownerUid: '' };
}

/**
 * Lan truyền gói của tài khoản `uid` xuống tất cả Nhà và Dòng họ mà `uid`
 * đang tham gia (chỉ Nhà/Họ mà `uid` là `admin` mới hưởng gói của `uid`).
 */
export async function syncSpacesForUserPlan(
  db: Firestore,
  uid: string,
  nowMs = Date.now(),
): Promise<Array<{ kind: SpaceKind; id: string; plan: Tier }>> {
  const ptr = (await db.doc(`users/${uid}`).get()).data() ?? {};
  const familyIds = new Set<string>();
  const clanIds = new Set<string>();
  const addId = (set: Set<string>, raw: unknown) => {
    if (typeof raw === 'string' && raw.trim()) set.add(raw.trim());
  };
  addId(familyIds, ptr.familyId);
  if (Array.isArray(ptr.familyIds)) {
    for (const fid of ptr.familyIds) addId(familyIds, fid);
  }
  addId(clanIds, ptr.clanId);
  if (Array.isArray(ptr.clanIds)) {
    for (const cid of ptr.clanIds) addId(clanIds, cid);
  }

  const results: Array<{ kind: SpaceKind; id: string; plan: Tier }> = [];
  for (const fid of familyIds) {
    const res = await syncSpacePlanFromAdmins(db, 'families', fid, nowMs);
    if (res) results.push({ kind: 'families', id: fid, plan: res.plan });
  }
  for (const cid of clanIds) {
    const res = await syncSpacePlanFromAdmins(db, 'clans', cid, nowMs);
    if (res) results.push({ kind: 'clans', id: cid, plan: res.plan });
  }
  return results;
}

/** Quản trị hệ thống (có `sysAdmins/{uid}`): không bị giới hạn theo tài khoản. */
export async function isSysAdmin(db: Firestore, uid: string | undefined): Promise<boolean> {
  if (!uid) return false;
  return (await db.doc(`sysAdmins/${uid}`).get()).exists;
}

export function underLimit(used: number, limit: number): boolean {
  return limit < 0 || used < limit;
}

/** Lỗi gửi về app khi chạm giới hạn. App cũ hiện nguyên câu (failed-precondition). */
export function limitError(key: string, limit: number, messageKey: MessageKey): HttpsError {
  return userError('failed-precondition', messageKey, { limit }, { reason: 'limit', key, limit });
}

/**
 * Kiểm nhà/họ còn chỗ cho một người dùng mới. Gọi trong giao dịch nhận mã mời.
 * Máy ông bà (level senior) không tính (mục 6 đặc tả).
 */
export async function assertRoomForMember(
  db: Firestore,
  tx: Transaction,
  kind: SpaceKind,
  id: string,
): Promise<void> {
  const [limits, tier] = await Promise.all([readLimits(db), readTier(db, kind, id)]);
  const key = kind === 'families' ? 'familyMembers' : 'clanMembers';
  const limit = limits[tier][key];
  if (limit < 0) return;
  const members = await tx.get(db.collection(`${kind}/${id}/members`));
  const used = members.docs.filter((d) => d.data()?.level !== 'senior').length;
  if (underLimit(used, limit)) return;
  throw limitError(
    key,
    limit,
    kind === 'families' ? 'limitFamilyMembers' : 'limitClanMembers',
  );
}

// --- Đếm số nhà/họ một tài khoản đã tạo ---

const CREATED_KEY: Record<SpaceKind, 'familiesCreated' | 'clansCreated'> = {
  families: 'familiesCreated',
  clans: 'clansCreated',
};

/**
 * Ghi một số đếm vào `userUsage/{uid}`. Số bằng 0 mà dòng chưa có thì bỏ qua:
 * xoá tài khoản dọn luôn dòng này, nên các trigger chạy sau (xoá giấy tờ Két,
 * xoá nhà/họ) không tạo lại dòng rỗng cho tài khoản đã xoá.
 */
async function setUserUsageCount(
  db: Firestore,
  uid: string,
  field: string,
  count: number,
): Promise<void> {
  const ref = db.doc(USER_USAGE_DOC(uid));
  await db.runTransaction(async (tx) => {
    if (count === 0 && !(await tx.get(ref)).exists) return;
    tx.set(ref, { [field]: count }, { merge: true });
  });
}

export async function countCreated(db: Firestore, kind: SpaceKind, uid: string): Promise<number> {
  const snap = await db.collection(kind).where('createdBy', '==', uid).count().get();
  return snap.data().count;
}

/**
 * Nhà/họ vừa được tạo hoặc xoá: đếm lại số tài khoản đó đã tạo.
 * Luật Firestore chặn tạo khi đủ số, nhưng tạo dồn nhiều cái cùng lúc có thể
 * lọt trước khi số kịp cập nhật. Xếp các nhà/họ của tài khoản theo lúc tạo
 * (giờ máy chủ), giữ N cái đầu; cái vừa tạo nằm ngoài N thì xoá (vừa tạo, chưa có gì).
 * Mỗi trigger chỉ xoá nhà/họ của chính nó, nên tạo dồn chỉ mất phần lọt quá số.
 */
export async function handleSpaceCreatedOrDeleted(params: {
  db: Firestore;
  kind: SpaceKind;
  id: string;
  before: Record<string, unknown> | undefined;
  after: Record<string, unknown> | undefined;
}): Promise<{ removed: boolean }> {
  const { db, kind, id, before, after } = params;
  if (before && after) return { removed: false };
  const owner = String((after ?? before)?.createdBy ?? '');
  if (!owner || owner.includes('/')) return { removed: false };

  const key = CREATED_KEY[kind];
  const count = await countCreated(db, kind, owner);
  await setUserUsageCount(db, owner, key, count);

  if (!after) return { removed: false };
  const limit = (await readLimits(db)).account[key];
  if (underLimit(count - 1, limit) || (await isSysAdmin(db, owner))) {
    return { removed: false };
  }
  const owned = await db.collection(kind).where('createdBy', '==', owner).get();
  const order = owned.docs
    .map((d) => ({ id: d.id, at: d.createTime.toMillis() }))
    .sort((a, b) => a.at - b.at || a.id.localeCompare(b.id));
  const rank = order.findIndex((d) => d.id === id);
  if (rank < 0 || rank < limit) return { removed: false };

  await db.recursiveDelete(db.doc(`${kind}/${id}`));
  const pointerKey = kind === 'families' ? 'familyId' : 'clanId';
  const userRef = db.doc(`users/${owner}`);
  const user = (await userRef.get()).data();
  if (kind === 'families' && user) {
    const rawList = Array.isArray(user.familyIds) ? user.familyIds : [];
    const remaining = rawList
      .map((v) => String(v ?? '').trim())
      .filter((fid) => fid.length > 0 && fid !== id);
    const patch: Record<string, unknown> = {};
    if (rawList.includes(id)) {
      patch.familyIds = remaining.length > 0 ? remaining : FieldValue.delete();
    }
    if (user.familyId === id) {
      patch.familyId = remaining[0] ?? FieldValue.delete();
    }
    if (Object.keys(patch).length > 0) {
      await userRef.update(patch);
    }
  } else if (user?.[pointerKey] === id) {
    await userRef.update({ [pointerKey]: FieldValue.delete() });
  }
  await db.doc(USER_USAGE_DOC(owner)).set({ [key]: count - 1 }, { merge: true });
  return { removed: true };
}

// --- Đếm giấy tờ Két (users/{uid}/vaultDocs, bản xoá mềm deleted: true không tính) ---

/** Giấy tờ còn dùng: mọi giấy trừ giấy đã xoá mềm (thiếu trường `deleted` = còn dùng, như luật). */
export async function countVaultDocs(db: Firestore, uid: string): Promise<number> {
  const col = db.collection(`users/${uid}/vaultDocs`);
  const [all, deleted] = await Promise.all([
    col.count().get(),
    col.where('deleted', '==', true).count().get(),
  ]);
  return all.data().count - deleted.data().count;
}

export async function handleVaultDocWritten(db: Firestore, uid: string): Promise<void> {
  await setUserUsageCount(db, uid, 'vaultDocs', await countVaultDocs(db, uid));
}

/** Xoá mọi tệp dưới một thư mục trên Storage. */
export type PrefixRemover = (prefix: string) => Promise<void>;

export function defaultPrefixRemover(): PrefixRemover {
  return async (prefix) => {
    await getStorage().bucket().deleteFiles({ prefix, force: true });
  };
}

/**
 * Thứ hạng của `id` khi xếp theo `at` tăng dần rồi theo mã (0 = cũ nhất).
 * Trả -1 khi không thấy `id`.
 */
export function rankOf(items: ReadonlyArray<{ id: string; at: number }>, id: string): number {
  const order = [...items].sort((a, b) => a.at - b.at || a.id.localeCompare(b.id));
  return order.findIndex((d) => d.id === id);
}

/**
 * Két được bao nhiêu giấy tờ: âm là không giới hạn (quản trị hệ thống, hoặc
 * nhà đang ở có gói Gia đình), giống `vaultRoom` trong luật.
 */
export async function vaultDocLimit(db: Firestore, uid: string): Promise<number> {
  if (await isSysAdmin(db, uid)) return UNLIMITED;
  const nowMs = Date.now();
  const [userPlanSnap, userSnap] = await Promise.all([
    db.doc(USER_PLAN_DOC(uid)).get(),
    db.doc(`users/${uid}`).get(),
  ]);
  if (tierOf(userPlanSnap.data(), nowMs) === 'plus') return UNLIMITED;

  const userData = userSnap.data();
  const activeFid = String(userData?.familyId ?? '').trim();
  const rawIds = Array.isArray(userData?.familyIds)
    ? (userData!.familyIds as unknown[]).map((v) => String(v ?? '').trim())
    : [];
  const fids = Array.from(
    new Set(
      [activeFid, ...rawIds].filter(
        (f) => f.length > 0 && !f.includes('/') && f !== '.' && f !== '..',
      ),
    ),
  );
  for (const fid of fids) {
    const memberSnap = await db.doc(`families/${fid}/members/${uid}`).get();
    if (memberSnap.exists && (await readTier(db, 'families', fid, nowMs)) === 'plus') {
      return UNLIMITED;
    }
  }
  return (await readLimits(db)).account.vaultDocs;
}

/**
 * Giấy tờ Két vừa thành "còn dùng" (tạo mới hoặc khôi phục). Luật chặn khi
 * đủ số, nhưng ghi dồn một lô có thể lọt trước khi số kịp cập nhật (B-003).
 * Xếp giấy còn dùng theo lần ghi gần nhất; giấy này nằm ngoài N giấy đầu thì
 * ghi dấu xoá (như app xoá) và xoá tệp của nó. Mỗi trigger chỉ đụng giấy của
 * chính nó, nên ghi dồn chỉ mất phần lọt quá số.
 */
export async function trimVaultOverflow(params: {
  db: Firestore;
  uid: string;
  docId: string;
  removePrefix?: PrefixRemover;
  nowMs?: number;
}): Promise<{ removed: boolean }> {
  const { db, uid, docId } = params;
  const limit = await vaultDocLimit(db, uid);
  if (limit < 0) return { removed: false };
  if (underLimit((await countVaultDocs(db, uid)) - 1, limit)) return { removed: false };
  const all = await db.collection(`users/${uid}/vaultDocs`).get();
  const active = all.docs
    .filter((d) => d.data()?.deleted !== true)
    .map((d) => ({ id: d.id, at: d.updateTime.toMillis() }));
  const rank = rankOf(active, docId);
  if (rank < 0 || rank < limit) return { removed: false };

  const nowMs = params.nowMs ?? Date.now();
  await db.doc(`users/${uid}/vaultDocs/${docId}`).set({
    id: docId,
    version: 2,
    updatedAtIso: new Date(nowMs).toISOString(),
    deleted: true,
    _by: 'cloud_function',
    _at: FieldValue.serverTimestamp(),
  });
  await (params.removePrefix ?? defaultPrefixRemover())(`users/${uid}/vault/${docId}/`);
  return { removed: true };
}

// --- Đếm người trong gia phả họ (clans/{cid}/clanPersons) ---

export async function countClanPersons(db: Firestore, cid: string): Promise<number> {
  return (await db.collection(`clans/${cid}/clanPersons`).count().get()).data().count;
}

/** Đếm lại (không cộng dồn) để sự kiện bị gửi lặp không làm lệch số. */
export async function handleClanPersonWritten(
  db: Firestore,
  cid: string,
  existedBefore: boolean,
  existsAfter: boolean,
): Promise<void> {
  if (existedBefore === existsAfter) return;
  const count = await countClanPersons(db, cid);
  const usageRef = db.doc(SPACE_USAGE_DOC('clans', cid));
  if (count === 0) {
    const [clanSnap, usageSnap] = await Promise.all([
      db.doc(`clans/${cid}`).get(),
      usageRef.get(),
    ]);
    if (!clanSnap.exists || !usageSnap.exists) return;
  }
  await usageRef.set({ persons: count }, { merge: true });
}

/**
 * Người vừa thêm vào gia phả họ. Luật chặn khi đủ số, nhưng ghi dồn một lô có
 * thể lọt trước khi số kịp cập nhật (B-003). Xếp người trong gia phả theo lúc
 * tạo (giờ máy chủ); người này nằm ngoài N người đầu thì xoá, và ghi sổ xoá để
 * máy khác cũng bỏ. Mỗi trigger chỉ xoá người của chính nó.
 */
export async function trimClanPersonOverflow(
  db: Firestore,
  cid: string,
  pid: string,
): Promise<{ removed: boolean }> {
  const [limits, tier] = await Promise.all([readLimits(db), readTier(db, 'clans', cid)]);
  const limit = limits[tier].clanPersons;
  if (limit < 0) return { removed: false };
  if (underLimit((await countClanPersons(db, cid)) - 1, limit)) return { removed: false };
  const all = await db.collection(`clans/${cid}/clanPersons`).select().get();
  const rank = rankOf(
    all.docs.map((d) => ({ id: d.id, at: d.createTime.toMillis() })),
    pid,
  );
  if (rank < 0 || rank < limit) return { removed: false };

  const batch = db.batch();
  batch.delete(db.doc(`clans/${cid}/clanPersons/${pid}`));
  batch.set(db.doc(`clans/${cid}/syncDeletes/clanPersons~${pid}`), {
    coll: 'clanPersons',
    docId: pid,
    _by: 'cloud_function',
    _at: FieldValue.serverTimestamp(),
  });
  await batch.commit();
  return { removed: true };
}

// --- Dung lượng Storage ---

/** Tệp thuộc nhà/họ/Két nào: trả đường dẫn tài liệu đếm và tên trường. */
export function usageTargetOf(path: string): { doc: string; field: string } | null {
  const parts = path.split('/');
  if (parts.length < 4) return null;
  const [root, id, sub] = parts;
  if (!id) return null;
  if (root === 'families' && sub === 'media') {
    return { doc: SPACE_USAGE_DOC('families', id), field: 'storageBytes' };
  }
  if (root === 'clans' && sub === 'media') {
    return { doc: SPACE_USAGE_DOC('clans', id), field: 'storageBytes' };
  }
  if (root === 'users' && sub === 'vault') {
    return { doc: USER_USAGE_DOC(id), field: 'vaultBytes' };
  }
  return null;
}

const MB = 1024 * 1024;

function mbToBytes(mb: number): number {
  return mb < 0 ? UNLIMITED : Math.round(mb * MB);
}

/** Trần dung lượng (byte) của một nhà/họ theo gói đang có. */
export async function spaceStorageLimitBytes(
  db: Firestore,
  kind: SpaceKind,
  id: string,
  nowMs = Date.now(),
): Promise<number> {
  const [limits, tier] = await Promise.all([readLimits(db), readTier(db, kind, id, nowMs)]);
  return mbToBytes(limits[tier][kind === 'families' ? 'familyStorageMb' : 'clanStorageMb']);
}

/** Trần dung lượng Két (byte) của một tài khoản. Quản trị hệ thống không giới hạn. */
export async function vaultStorageLimitBytes(db: Firestore, uid: string): Promise<number> {
  if (await isSysAdmin(db, uid)) return UNLIMITED;
  return mbToBytes((await readLimits(db)).account.vaultStorageMb);
}

/**
 * Luật Storage chỉ được đọc tối đa 2 tài liệu Firestore mỗi lần kiểm, nên trần
 * dung lượng được tính sẵn và ghi cạnh số đã dùng (`storageLimitBytes`,
 * `vaultLimitBytes`). Hàm này ghi lại trần cho đúng gói và cấu hình hiện tại.
 */
export async function applySpaceStorageLimit(
  db: Firestore,
  kind: SpaceKind,
  id: string,
): Promise<number> {
  const limit = await spaceStorageLimitBytes(db, kind, id);
  await db.doc(SPACE_USAGE_DOC(kind, id)).set({ storageLimitBytes: limit }, { merge: true });
  return limit;
}

export async function applyVaultStorageLimit(db: Firestore, uid: string): Promise<number> {
  const limit = await vaultStorageLimitBytes(db, uid);
  await db.doc(USER_USAGE_DOC(uid)).set({ vaultLimitBytes: limit }, { merge: true });
  return limit;
}

export type ObjectRemover = (path: string) => Promise<void>;

export function defaultObjectRemover(): ObjectRemover {
  return async (path) => {
    await getStorage().bucket().file(path).delete({ ignoreNotFound: true });
  };
}

/**
 * Cộng/trừ dung lượng khi có tệp mới hoặc tệp bị xoá. Tệp mới làm vượt trần
 * thì xoá tệp đó: chặn dự phòng cho trường hợp luật Storage không kiểm được
 * (ảnh dòng họ: luật đã dùng hết 2 lần đọc Firestore để kiểm quyền) hoặc
 * nhiều tệp tải lên cùng lúc.
 */
export async function handleStorageChange(params: {
  db: Firestore;
  path: string;
  size: number;
  sign: 1 | -1;
  /** Mã sự kiện: Storage có thể gửi lặp một sự kiện, mã đã xử lý thì bỏ qua. */
  eventId: string;
  remove?: ObjectRemover;
  nowMs?: number;
}): Promise<{ removed: boolean }> {
  const { db, path, size, sign, eventId } = params;
  const target = usageTargetOf(path);
  if (!target || !Number.isFinite(size) || size <= 0) return { removed: false };
  const ref = db.doc(target.doc);
  const marker = db.doc(`usageEvents/${eventId.replace(/\//g, '_')}`);
  const fresh = await db.runTransaction(async (tx) => {
    if ((await tx.get(marker)).exists) return false;
    const refSnap = await tx.get(ref);
    // Trừ dung lượng khi chưa có dòng đếm (tài khoản/nhà vừa xoá đã dọn dòng
    // này) thì bỏ qua, không tạo lại dòng với số âm.
    const skip = sign < 0 && !refSnap.exists;
    // expireAt: bật chính sách TTL cho usageEvents để Firestore tự dọn.
    const nowMs = params.nowMs ?? Date.now();
    tx.set(marker, { path, at: nowMs, expireAt: new Date(nowMs + 7 * 86_400_000) });
    if (!skip) {
      const current = Number(refSnap.data()?.[target.field] ?? 0);
      const safeCurrent = Number.isFinite(current) ? current : 0;
      const nextVal = Math.max(0, safeCurrent + sign * size);
      tx.set(ref, { [target.field]: nextVal }, { merge: true });
    }
    return true;
  });
  if (!fresh || sign < 0) return { removed: false };

  const [root, id] = path.split('/');
  const limit =
    root === 'users'
      ? await applyVaultStorageLimit(db, id)
      : await applySpaceStorageLimit(db, root as SpaceKind, id);
  const used = Number((await ref.get()).data()?.[target.field] ?? 0);
  if (limit < 0 || used <= limit) return { removed: false };
  await (params.remove ?? defaultObjectRemover())(path);
  return { removed: true };
}

/** Đổi cấu hình giới hạn: ghi lại trần dung lượng cho mọi nhà/họ/tài khoản đã có số. */
export async function handleLimitsConfigChanged(db: Firestore): Promise<number> {
  let n = 0;
  for (const d of (await db.collection('spaceUsage').get()).docs) {
    const sep = d.id.indexOf('_');
    const kind = d.id.slice(0, sep);
    if (kind !== 'families' && kind !== 'clans') continue;
    await applySpaceStorageLimit(db, kind, d.id.slice(sep + 1));
    n++;
  }
  for (const d of (await db.collection('userUsage').get()).docs) {
    await applyVaultStorageLimit(db, d.id);
    n++;
  }
  return n;
}

// --- Đếm lại từ đầu (lần đầu bật, hoặc khi số lệch) ---

export interface BucketLister {
  sumBytes(prefix: string): Promise<number>;
}

export function defaultBucketLister(): BucketLister {
  return {
    async sumBytes(prefix: string): Promise<number> {
      const [files] = await getStorage().bucket().getFiles({ prefix });
      return files.reduce((s, f) => s + Number(f.metadata.size ?? 0), 0);
    },
  };
}

export async function recountSpaceUsage(
  db: Firestore,
  bucket: BucketLister,
  kind: SpaceKind,
  id: string,
): Promise<Record<string, number>> {
  const usage: Record<string, number> = {
    storageBytes: await bucket.sumBytes(`${kind}/${id}/media/`),
  };
  if (kind === 'clans') {
    usage.persons = await countClanPersons(db, id);
  }
  usage.storageLimitBytes = await spaceStorageLimitBytes(db, kind, id);
  await db.doc(SPACE_USAGE_DOC(kind, id)).set(usage, { merge: true });
  return usage;
}

export async function recountUserUsage(
  db: Firestore,
  bucket: BucketLister,
  uid: string,
): Promise<Record<string, number>> {
  const usage = {
    familiesCreated: await countCreated(db, 'families', uid),
    clansCreated: await countCreated(db, 'clans', uid),
    vaultDocs: await countVaultDocs(db, uid),
    vaultBytes: await bucket.sumBytes(`users/${uid}/vault/`),
    vaultLimitBytes: await vaultStorageLimitBytes(db, uid),
  };
  await db.doc(USER_USAGE_DOC(uid)).set(usage, { merge: true });
  return usage;
}

// --- Trigger ---

function dataOf(snap: unknown): Record<string, unknown> | undefined {
  const s = snap as { exists: boolean; data(): Record<string, unknown> | undefined } | undefined;
  return s?.exists ? s.data() : undefined;
}

export const limitsFamilyWritten = onDocumentWritten(
  { document: 'families/{id}', region },
  async (event) => {
    ensureDefaultApp();
    await handleSpaceCreatedOrDeleted({
      db: getFirestore(),
      kind: 'families',
      id: event.params.id,
      before: dataOf(event.data?.before),
      after: dataOf(event.data?.after),
    });
  },
);

export const limitsClanWritten = onDocumentWritten(
  { document: 'clans/{id}', region },
  async (event) => {
    ensureDefaultApp();
    await handleSpaceCreatedOrDeleted({
      db: getFirestore(),
      kind: 'clans',
      id: event.params.id,
      before: dataOf(event.data?.before),
      after: dataOf(event.data?.after),
    });
  },
);

export const limitsVaultDocWritten = onDocumentWritten(
  { document: 'users/{uid}/vaultDocs/{docId}', region },
  async (event) => {
    const before = dataOf(event.data?.before);
    const after = dataOf(event.data?.after);
    // Chỉ đếm lại khi số giấy tờ có thể đổi (tạo, xoá, xoá mềm, khôi phục).
    if (before && after && before.deleted === after.deleted) return;
    ensureDefaultApp();
    const db = getFirestore();
    await handleVaultDocWritten(db, event.params.uid);
    const activeBefore = Boolean(before) && before?.deleted !== true;
    const activeAfter = Boolean(after) && after?.deleted !== true;
    if (!activeBefore && activeAfter) {
      await trimVaultOverflow({ db, uid: event.params.uid, docId: event.params.docId });
    }
  },
);

export const limitsClanPersonWritten = onDocumentWritten(
  { document: 'clans/{cid}/clanPersons/{pid}', region },
  async (event) => {
    ensureDefaultApp();
    const db = getFirestore();
    const existedBefore = Boolean(event.data?.before.exists);
    const existsAfter = Boolean(event.data?.after.exists);
    await handleClanPersonWritten(db, event.params.cid, existedBefore, existsAfter);
    if (!existedBefore && existsAfter) {
      await trimClanPersonOverflow(db, event.params.cid, event.params.pid);
    }
  },
);

// Ghi đè một tệp: Storage báo "tệp mới" cho bản mới và "đã xoá" cho bản cũ,
// nên cộng/trừ vẫn đúng.
// Hàm theo dõi Storage phải cùng vùng với kho ảnh: kho gia-ky.firebasestorage.app
// nằm ở us-east1 (các hàm khác vẫn ở asia-southeast1).
const STORAGE_REGION = 'us-east1';

export const limitsStorageFinalized = onObjectFinalized({ region: STORAGE_REGION }, async (event) => {
  ensureDefaultApp();
  await handleStorageChange({
    db: getFirestore(),
    path: event.data.name,
    size: Number(event.data.size),
    sign: 1,
    eventId: event.id,
  });
});

export const limitsStorageDeleted = onObjectDeleted({ region: STORAGE_REGION }, async (event) => {
  ensureDefaultApp();
  await handleStorageChange({
    db: getFirestore(),
    path: event.data.name,
    size: Number(event.data.size),
    sign: -1,
    eventId: event.id,
  });
});

/** Bật/tắt gói cho một nhà/họ: đổi trần dung lượng theo gói mới. */
export const limitsPlanWritten = onDocumentWritten(
  { document: 'spacePlans/{key}', region },
  async (event) => {
    const key = event.params.key;
    const sep = key.indexOf('_');
    if (sep <= 0) return;
    const kind = key.slice(0, sep);
    const spaceId = key.slice(sep + 1);
    if ((kind !== 'families' && kind !== 'clans') || !spaceId || spaceId.includes('/')) {
      return;
    }
    ensureDefaultApp();
    const db = getFirestore();
    if (!(await db.doc(`${kind}/${spaceId}`).get()).exists) return;
    await applySpaceStorageLimit(db, kind, spaceId);
  },
);

export const limitsConfigWritten = onDocumentWritten(
  { document: 'appConfig/{doc}', region },
  async (event) => {
    if (event.params.doc !== 'limits') return;
    ensureDefaultApp();
    await handleLimitsConfigChanged(getFirestore());
  },
);
