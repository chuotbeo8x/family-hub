// Bảng chỉ mục riêng cho trang quản trị: tìm và phân trang mà không phải đọc
// toàn bộ tài khoản hay toàn bộ nhà/họ.
//
// - `adminUsers/{uid}`: một dòng mỗi tài khoản.
// - `adminSpaces/{kind}_{id}`: một dòng mỗi nhà hoặc họ.
//
// Chỉ máy chủ đọc/ghi (luật Firestore chặn app). Tự cập nhật qua trigger,
// và có lệnh dựng lại từng đợt (`rebuildIndex`).
import { ensureDefaultApp } from './firebase_app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, type Firestore } from 'firebase-admin/firestore';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';

import type { AdminAuthApi, AuthRecord } from './admin';
import { syncSpacePlanFromAdmins, USER_PLAN_DOC } from './limits';

export type SpaceKind = 'families' | 'clans';

export const USERS = 'adminUsers';
export const SPACES = 'adminSpaces';

/** Chữ thường, bỏ dấu, đ thành d, gộp khoảng trắng: "Nhà  Lan" -> "nha lan". */
export function fold(s: string): string {
  return s
    .toLowerCase()
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/đ/g, 'd')
    .replace(/\s+/g, ' ')
    .trim();
}

const MAX_KEY = 40;

/** Chuỗi tìm từ ô tìm: cùng cách bỏ dấu với khoá, cắt đúng độ dài khoá. */
export function queryKey(q: string): string {
  return fold(q).slice(0, MAX_KEY).trim();
}

function prefixes(s: string, out: Set<string>): void {
  const t = s.slice(0, MAX_KEY);
  for (let i = 1; i <= t.length; i++) {
    const p = t.slice(0, i).trim();
    if (p) out.add(p);
  }
}

/**
 * Khoá tìm: tiền tố của tên tính từ mỗi chữ ("nguyen van an" cho cả
 * "nguyen va", "van a", "an"), tiền tố của email, và nguyên mã.
 */
export function searchKeys(name: string, email: string, id: string): string[] {
  const out = new Set<string>();
  const words = fold(name).split(' ').filter(Boolean);
  for (let i = 0; i < words.length; i++) prefixes(words.slice(i).join(' '), out);
  const mail = fold(email);
  if (mail) {
    prefixes(mail, out);
    for (const part of mail.split('@')[0].split(/[._\-+]/)) if (part) prefixes(part, out);
  }
  if (id) out.add(fold(id));
  return [...out];
}

function str(raw: unknown): string {
  return typeof raw === 'string' ? raw.trim() : '';
}

function lastActiveMs(u: AuthRecord): number {
  const t = Date.parse(u.metadata.lastRefreshTime || u.metadata.lastSignInTime || '');
  return Number.isFinite(t) ? t : 0;
}

export function userRow(
  u: AuthRecord,
  ptr: Record<string, unknown>,
  prev?: number,
  planData?: Record<string, unknown>,
) {
  const created = Date.parse(u.metadata.creationTime ?? '');
  const p = planData ?? {};
  return {
    uid: u.uid,
    name: u.displayName ?? '',
    email: u.email ?? '',
    nameFold: fold(u.displayName ?? u.email ?? ''),
    keys: searchKeys(u.displayName ?? '', u.email ?? '', u.uid),
    disabled: u.disabled,
    providers: u.providerData.map((p) => p.providerId),
    createdMs: Number.isFinite(created) ? created : 0,
    lastActiveMs: Math.max(lastActiveMs(u), prev ?? 0),
    familyId: str(ptr.familyId),
    clanId: str(ptr.clanId),
    plan: p.plan === 'plus' ? 'plus' : 'free',
    planUntil: str(p.until),
  };
}

function isNotFound(err: unknown): boolean {
  return (err as { code?: unknown })?.code === 'auth/user-not-found';
}

/** Cập nhật dòng của một tài khoản. Tài khoản đã xoá thì bỏ dòng. */
export async function indexUser(
  db: Firestore,
  auth: AdminAuthApi,
  uid: string,
  activeAtMs?: number,
): Promise<void> {
  const ref = db.doc(`${USERS}/${uid}`);
  let u: AuthRecord;
  try {
    u = await auth.getUser(uid);
  } catch (err) {
    if (isNotFound(err)) {
      await ref.delete();
      return;
    }
    throw err;
  }
  const [ptr, prev, plan] = await Promise.all([
    db.doc(`users/${uid}`).get(),
    ref.get(),
    db.doc(USER_PLAN_DOC(uid)).get(),
  ]);
  const prevMs = Math.max(Number(prev.data()?.lastActiveMs) || 0, activeAtMs ?? 0);
  await ref.set(userRow(u, ptr.data() ?? {}, prevMs, plan.data()));
}

export async function spaceRow(db: Firestore, kind: SpaceKind, id: string, name: string) {
  const members = db.collection(`${kind}/${id}/members`);
  const [all, admins, plan] = await Promise.all([
    members.count().get(),
    members.where('level', '==', 'admin').count().get(),
    db.doc(`spacePlans/${kind}_${id}`).get(),
  ]);
  const p = plan.data() ?? {};
  return {
    kind,
    id,
    name,
    nameFold: fold(name),
    keys: searchKeys(name, '', id),
    memberCount: all.data().count,
    adminCount: admins.data().count,
    plan: p.plan === 'plus' ? 'plus' : 'free',
    planUntil: str(p.until),
    planSource: str(p.source),
    planOwnerUid: str(p.ownerUid),
  };
}

/** Cập nhật dòng của một nhà/họ. Nhà/họ đã xoá thì bỏ dòng. */
export async function indexSpace(db: Firestore, kind: SpaceKind, id: string): Promise<void> {
  const ref = db.doc(`${SPACES}/${kind}_${id}`);
  const space = await db.doc(`${kind}/${id}`).get();
  if (!space.exists) {
    await ref.delete();
    return;
  }
  await ref.set(await spaceRow(db, kind, id, str(space.data()?.name)));
}

export type RebuildStage = 'users' | 'families' | 'clans';

/**
 * Dựng lại chỉ mục một đợt. Trả đợt kế tiếp; `done` khi hết.
 * Người: 500 mỗi đợt; nhà/họ: 100 mỗi đợt.
 */
export async function rebuildStep(
  db: Firestore,
  auth: AdminAuthApi,
  stage: RebuildStage,
  cursor: string,
): Promise<{ stage: RebuildStage; cursor: string; done: boolean; processed: number }> {
  if (stage === 'users') {
    const page = await auth.listUsers(500, cursor || undefined);
    const ptrs = page.users.length
      ? await db.getAll(...page.users.map((u) => db.doc(`users/${u.uid}`)))
      : [];
    const prevs = page.users.length
      ? await db.getAll(...page.users.map((u) => db.doc(`${USERS}/${u.uid}`)))
      : [];
    const plans = page.users.length
      ? await db.getAll(...page.users.map((u) => db.doc(USER_PLAN_DOC(u.uid))))
      : [];
    const batch = db.batch();
    page.users.forEach((u, i) =>
      batch.set(
        db.doc(`${USERS}/${u.uid}`),
        userRow(
          u,
          ptrs[i]?.data() ?? {},
          Number(prevs[i]?.data()?.lastActiveMs) || 0,
          plans[i]?.data(),
        ),
      ),
    );
    await batch.commit();
    return page.pageToken
      ? { stage, cursor: page.pageToken, done: false, processed: page.users.length }
      : { stage: 'families', cursor: '', done: false, processed: page.users.length };
  }
  let q = db.collection(stage).orderBy('__name__').limit(100);
  if (cursor) q = q.startAfter(cursor);
  const snap = await q.get();
  const rows = await Promise.all(
    snap.docs.map((d) => spaceRow(db, stage, d.id, str(d.data().name))),
  );
  const batch = db.batch();
  rows.forEach((r) => batch.set(db.doc(`${SPACES}/${stage}_${r.id}`), r));
  await batch.commit();
  if (snap.size === 100) {
    return { stage, cursor: snap.docs[snap.size - 1].id, done: false, processed: snap.size };
  }
  if (stage === 'families') return { stage: 'clans', cursor: '', done: false, processed: snap.size };
  return { stage, cursor: '', done: true, processed: snap.size };
}

// --- Tự cập nhật ------------------------------------------------------------

const region = 'asia-southeast1';

function prodAuth(): AdminAuthApi {
  return getAuth() as unknown as AdminAuthApi;
}

/** Đổi nhà/họ (con trỏ `users/{uid}`): cập nhật dòng người. */
export const adminIndexUserPointer = onDocumentWritten(
  { document: 'users/{uid}', region },
  async (event) => {
    ensureDefaultApp();
    await indexUser(getFirestore(), prodAuth(), event.params.uid);
  },
);

/** App ghi máy (mở app, đổi token): lấy làm lần hoạt động cuối. */
export const adminIndexUserDevice = onDocumentWritten(
  { document: 'users/{uid}/devices/{deviceId}', region },
  async (event) => {
    if (!event.data?.after.exists) return;
    ensureDefaultApp();
    await indexUser(getFirestore(), prodAuth(), event.params.uid, Date.now());
  },
);

function nameChanged(before: unknown, after: unknown): boolean {
  const b = before as { exists: boolean; data(): Record<string, unknown> | undefined } | undefined;
  const a = after as { exists: boolean; data(): Record<string, unknown> | undefined } | undefined;
  if (!b?.exists || !a?.exists) return true;
  return str(b.data()?.name) !== str(a.data()?.name);
}

export const adminIndexFamily = onDocumentWritten(
  { document: 'families/{id}', region },
  async (event) => {
    if (!nameChanged(event.data?.before, event.data?.after)) return;
    ensureDefaultApp();
    await indexSpace(getFirestore(), 'families', event.params.id);
  },
);

export const adminIndexClan = onDocumentWritten(
  { document: 'clans/{id}', region },
  async (event) => {
    if (!nameChanged(event.data?.before, event.data?.after)) return;
    ensureDefaultApp();
    await indexSpace(getFirestore(), 'clans', event.params.id);
  },
);

function levelChanged(before: unknown, after: unknown): boolean {
  const b = before as { exists: boolean; data(): Record<string, unknown> | undefined } | undefined;
  const a = after as { exists: boolean; data(): Record<string, unknown> | undefined } | undefined;
  if (!b?.exists || !a?.exists) return true;
  return str(b.data()?.level) !== str(a.data()?.level);
}

export const adminIndexFamilyMember = onDocumentWritten(
  { document: 'families/{id}/members/{uid}', region },
  async (event) => {
    if (!levelChanged(event.data?.before, event.data?.after)) return;
    ensureDefaultApp();
    const db = getFirestore();
    await syncSpacePlanFromAdmins(db, 'families', event.params.id);
    await indexSpace(db, 'families', event.params.id);
  },
);

export const adminIndexClanMember = onDocumentWritten(
  { document: 'clans/{id}/members/{uid}', region },
  async (event) => {
    if (!levelChanged(event.data?.before, event.data?.after)) return;
    ensureDefaultApp();
    const db = getFirestore();
    await syncSpacePlanFromAdmins(db, 'clans', event.params.id);
    await indexSpace(db, 'clans', event.params.id);
  },
);
