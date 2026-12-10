// Trang quản trị hệ thống (chỉ chủ hệ thống dùng).
//
// - Ai là quản trị hệ thống: có tài liệu `sysAdmins/{uid}`. Tài liệu này chỉ
//   tạo được trong Firebase Console (luật Firestore chặn mọi ghi từ app).
// - Mọi thao tác đi qua một hàm `systemAdmin` với `action`. Hàm kiểm quyền
//   trước, rồi ghi nhật ký vào `adminAudit`.
// - Chỉ xem thông tin khung (tên nhà, số người, ai quản trị, gói). Không đọc
//   nội dung bên trong nhà/họ (việc, thu chi, tin nhắn, Két, gia phả).
import { ensureDefaultApp } from './firebase_app';
import { getAuth } from 'firebase-admin/auth';
import {
  FieldPath,
  getFirestore,
  type DocumentSnapshot,
  type Firestore,
  type Query,
} from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { HttpsError, onCall } from 'firebase-functions/v2/https';

import {
  createDefaultAuthUserDeleter,
  handleDeleteMyAccount,
  type AuthUserDeleter,
} from './account';
import {
  createDefaultStoragePrefixDeleter,
  type StoragePrefixDeleter,
} from './membership';
import {
  SPACES,
  USERS,
  indexSpace,
  indexUser,
  queryKey,
  rebuildStep,
  type RebuildStage,
} from './admin_index';

import {
  DEFAULT_LIMITS,
  LIMITS_DOC,
  USER_PLAN_DOC,
  defaultBucketLister,
  isSysAdmin,
  mergeLimits,
  recountSpaceUsage,
  recountUserUsage,
  syncSpacePlanFromAdmins,
  syncSpacesForUserPlan,
  type BucketLister,
  type Limits,
} from './limits';
import { VERSION_DOC, parseMinBuilds, readMinBuilds } from './app_version';

export { fold } from './admin_index';
export { isSysAdmin } from './limits';

export const PLANS = ['free', 'plus'] as const;
export type Plan = (typeof PLANS)[number];
type SpaceKind = 'families' | 'clans';

/** Số dòng mỗi trang. */
export const PAGE = 25;

/** Phần Firebase Auth trang quản trị cần. Tách ra để test thay được. */
export interface AdminAuthApi {
  getUser(uid: string): Promise<AuthRecord>;
  getUserByEmail(email: string): Promise<AuthRecord>;
  listUsers(maxResults: number, pageToken?: string): Promise<{
    users: AuthRecord[];
    pageToken?: string;
  }>;
  updateUser(uid: string, props: { disabled: boolean }): Promise<unknown>;
  revokeRefreshTokens(uid: string): Promise<void>;
}

export interface AuthRecord {
  uid: string;
  email?: string;
  displayName?: string;
  disabled: boolean;
  providerData: Array<{ providerId: string }>;
  metadata: {
    creationTime?: string;
    lastSignInTime?: string;
    lastRefreshTime?: string | null;
  };
}

export interface UserSummary {
  uid: string;
  email: string;
  name: string;
  providers: string[];
  disabled: boolean;
  createdAt: string;
  lastActiveAt: string;
}

export interface AdminDeps {
  db: Firestore;
  auth: AdminAuthApi;
  storageDeleter: StoragePrefixDeleter;
  authDeleter: AuthUserDeleter;
  /** Đếm dung lượng Storage khi đếm lại số đã dùng (test thay được). */
  bucket?: BucketLister;
  nowMs?: number;
}

function str(raw: unknown): string {
  return typeof raw === 'string' ? raw.trim() : '';
}

function docId(raw: unknown): string {
  const id = str(raw);
  if (!id || id.includes('/') || id === '.' || id === '..' || id.length > 200) {
    throw new HttpsError('invalid-argument', 'Mã không hợp lệ.');
  }
  return id;
}

function kindOf(raw: unknown): SpaceKind {
  if (raw === 'families' || raw === 'clans') return raw;
  throw new HttpsError('invalid-argument', 'Loại không gian không hợp lệ.');
}

function summarize(u: AuthRecord): UserSummary {
  const lastActive =
    u.metadata.lastRefreshTime || u.metadata.lastSignInTime || '';
  return {
    uid: u.uid,
    email: u.email ?? '',
    name: u.displayName ?? '',
    providers: u.providerData.map((p) => p.providerId),
    disabled: u.disabled,
    createdAt: u.metadata.creationTime ?? '',
    lastActiveAt: lastActive,
  };
}

function otherKind(kind: SpaceKind): SpaceKind {
  return kind === 'families' ? 'clans' : 'families';
}

function ptrField(kind: SpaceKind): 'familyId' | 'clanId' {
  return kind === 'families' ? 'familyId' : 'clanId';
}

function isNotFound(err: unknown): boolean {
  return (err as { code?: unknown })?.code === 'auth/user-not-found';
}


async function audit(
  deps: AdminDeps,
  by: string,
  action: string,
  target: string,
  detail: Record<string, unknown> = {},
): Promise<void> {
  await deps.db.collection('adminAudit').add({
    atMs: deps.nowMs ?? Date.now(),
    by,
    action,
    target,
    detail,
  });
}

async function planOf(db: Firestore, kind: SpaceKind, id: string) {
  const d = (await db.doc(`spacePlans/${kind}_${id}`).get()).data() ?? {};
  const plan = PLANS.includes(d.plan) ? (d.plan as Plan) : 'free';
  return {
    plan,
    planUntil: str(d.until),
    planSource: str(d.source),
    planOwnerUid: str(d.ownerUid),
  };
}

async function userPlanOf(db: Firestore, uid: string) {
  const d = (await db.doc(USER_PLAN_DOC(uid)).get()).data() ?? {};
  const plan = PLANS.includes(d.plan) ? (d.plan as Plan) : 'free';
  return { plan, planUntil: str(d.until) };
}

type Cursor = [string | number, string];

function decodeCursor(raw: unknown): Cursor | null {
  const s = str(raw);
  if (!s) return null;
  try {
    const v = JSON.parse(s);
    if (
      Array.isArray(v) &&
      v.length === 2 &&
      (typeof v[0] === 'string' || typeof v[0] === 'number') &&
      typeof v[1] === 'string'
    ) {
      return v as Cursor;
    }
  } catch {
    // rơi xuống báo lỗi
  }
  throw new HttpsError('invalid-argument', 'Con trỏ trang không hợp lệ.');
}

/**
 * Một trang của truy vấn: sắp theo `field` rồi theo mã, đọc thừa một dòng để
 * biết còn trang sau. Tổng số dùng phép đếm, không đọc từng dòng.
 */
async function pageOf(
  q: Query,
  field: string,
  dir: 'asc' | 'desc',
  cursor: Cursor | null,
  limit: number,
): Promise<{ docs: DocumentSnapshot[]; total: number; next: string | null }> {
  let ordered = q.orderBy(field, dir).orderBy(FieldPath.documentId(), dir);
  if (cursor) ordered = ordered.startAfter(cursor[0], cursor[1]);
  const [snap, total] = await Promise.all([ordered.limit(limit + 1).get(), q.count().get()]);
  const docs = snap.docs.slice(0, limit);
  const last = docs[docs.length - 1];
  return {
    docs,
    total: total.data().count,
    next: snap.size > limit && last ? JSON.stringify([last.get(field), last.id]) : null,
  };
}

async function userItems(db: Firestore, docs: DocumentSnapshot[]) {
  const keys = new Set<string>();
  for (const d of docs) {
    const u = d.data() ?? {};
    if (str(u.familyId)) keys.add(`families_${str(u.familyId)}`);
    if (str(u.clanId)) keys.add(`clans_${str(u.clanId)}`);
  }
  const spaces = keys.size ? await db.getAll(...[...keys].map((k) => db.doc(`${SPACES}/${k}`))) : [];
  const names = new Map(spaces.filter((s) => s.exists).map((s) => [s.id, str(s.data()?.name)]));
  return docs.map((d) => {
    const u = d.data() ?? {};
    const fam = `families_${str(u.familyId)}`;
    const clan = `clans_${str(u.clanId)}`;
    const ms = Number(u.lastActiveMs) || 0;
    return {
      uid: d.id,
      name: str(u.name),
      email: str(u.email),
      disabled: u.disabled === true,
      plan: u.plan === 'plus' ? 'plus' : 'free',
      planUntil: str(u.planUntil),
      lastActiveAt: ms ? new Date(ms).toISOString() : '',
      familyId: names.has(fam) ? str(u.familyId) : '',
      familyName: names.get(fam) ?? '',
      clanId: names.has(clan) ? str(u.clanId) : '',
      clanName: names.get(clan) ?? '',
    };
  });
}

function spaceItem(d: DocumentSnapshot) {
  const s = d.data() ?? {};
  return {
    kind: str(s.kind),
    id: str(s.id),
    name: str(s.name),
    memberCount: Number(s.memberCount) || 0,
    adminCount: Number(s.adminCount) || 0,
    plan: s.plan === 'plus' ? 'plus' : 'free',
    planUntil: str(s.planUntil),
  };
}

/** Giới hạn khi tính nhà/họ liên quan của một họ rất lớn. */
const RELATED_CAP = 5000;

/** Một lệnh quản trị. `callerUid` đã đăng nhập; kiểm quyền ở đây. */
export async function handleSystemAdmin(
  deps: AdminDeps,
  callerUid: string | undefined,
  data: Record<string, unknown>,
): Promise<Record<string, unknown>> {
  const action = str(data.action);
  if (!callerUid) {
    throw new HttpsError('unauthenticated', 'Cần đăng nhập.');
  }
  const admin = await isSysAdmin(deps.db, callerUid);
  if (action === 'whoAmI') return { isAdmin: admin };
  if (!admin) {
    throw new HttpsError('permission-denied', 'Tài khoản này không phải quản trị hệ thống.');
  }
  const db = deps.db;

  switch (action) {
    case 'overview': {
      // Chỉ dùng phép đếm trên bảng chỉ mục.
      const now = deps.nowMs ?? Date.now();
      const weekAgo = now - 7 * 24 * 3600 * 1000;
      const U = db.collection(USERS);
      const S = db.collection(SPACES);
      const n = (q: Query) => q.count().get().then((r) => r.data().count);
      const [users, active, disabled, families, clans, noAdmin, realFamilies, realClans] =
        await Promise.all([
          n(U),
          n(U.where('lastActiveMs', '>=', weekAgo)),
          n(U.where('disabled', '==', true)),
          n(S.where('kind', '==', 'families')),
          n(S.where('kind', '==', 'clans')),
          n(S.where('adminCount', '==', 0)),
          n(db.collection('families')),
          n(db.collection('clans')),
        ]);
      return {
        users,
        activeUsers7d: active,
        disabledUsers: disabled,
        families,
        clans,
        spacesWithoutAdmin: noAdmin,
        // Chỉ mục trống hoặc lệch số nhà/họ thật: nhắc dựng lại.
        indexStale: users === 0 || families !== realFamilies || clans !== realClans,
      };
    }

    case 'getConfig': {
      const cfg = await db.doc('appConfig/web').get();
      return { qrLoginOnly: cfg.data()?.qrLoginOnly !== false };
    }

    case 'setConfig': {
      if (typeof data.qrLoginOnly !== 'boolean') {
        throw new HttpsError('invalid-argument', 'Thiếu giá trị công tắc.');
      }
      await db.doc('appConfig/web').set({ qrLoginOnly: data.qrLoginOnly }, { merge: true });
      await audit(deps, callerUid, 'setConfig', 'appConfig/web', {
        qrLoginOnly: data.qrLoginOnly,
      });
      return { ok: true };
    }

    case 'search': {
      // Tìm trên bảng chỉ mục theo khoá đã bỏ dấu, từng trang.
      // type: all (5 dòng mỗi loại) | users | families | clans | disabled | noAdmin
      const q = queryKey(str(data.query));
      const type = str(data.type) || 'all';
      const cursor = decodeCursor(data.cursor);
      const withKey = (base: Query) => (q ? base.where('keys', 'array-contains', q) : base);
      const users = async (base: Query, limit: number) => {
        const p = await pageOf(withKey(base), 'lastActiveMs', 'desc', cursor, limit);
        return { items: await userItems(db, p.docs), total: p.total, next: p.next };
      };
      const spaces = async (base: Query, limit: number) => {
        const p = await pageOf(withKey(base), 'nameFold', 'asc', cursor, limit);
        return { items: p.docs.map(spaceItem), total: p.total, next: p.next };
      };
      const U = db.collection(USERS);
      const ofKind = (k: SpaceKind) => db.collection(SPACES).where('kind', '==', k);
      switch (type) {
        case 'all': {
          const [u, f, c] = await Promise.all([
            users(U, 5),
            spaces(ofKind('families'), 5),
            spaces(ofKind('clans'), 5),
          ]);
          return { users: u, families: f, clans: c };
        }
        case 'users':
          return users(U, PAGE);
        case 'families':
        case 'clans':
          return spaces(ofKind(type), PAGE);
        case 'disabled':
          return users(U.where('disabled', '==', true), PAGE);
        case 'noAdmin':
          return spaces(db.collection(SPACES).where('adminCount', '==', 0), PAGE);
        default:
          throw new HttpsError('invalid-argument', 'Loại tìm không hợp lệ.');
      }
    }

    case 'getUser': {
      const uid = docId(data.uid);
      let user: UserSummary;
      try {
        user = summarize(await deps.auth.getUser(uid));
      } catch (err) {
        if (isNotFound(err)) throw new HttpsError('not-found', 'Không có tài khoản này.');
        throw err;
      }
      const [ptrSnap, userPlan, sysAdmin] = await Promise.all([
        db.doc(`users/${uid}`).get(),
        userPlanOf(db, uid),
        isSysAdmin(db, uid),
      ]);
      const ptr = ptrSnap.data() ?? {};
      const spaceOf = async (kind: SpaceKind, id: string) => {
        if (!id) return null;
        const [space, member, sp] = await Promise.all([
          db.doc(`${kind}/${id}`).get(),
          db.doc(`${kind}/${id}/members/${uid}`).get(),
          planOf(db, kind, id),
        ]);
        if (!space.exists || !member.exists) return null;
        return {
          id,
          name: str(space.data()?.name),
          level: str(member.data()?.level),
          plan: sp.plan,
          planUntil: sp.planUntil,
        };
      };
      const familyIds = new Set<string>();
      if (str(ptr.familyId)) familyIds.add(str(ptr.familyId));
      if (Array.isArray(ptr.familyIds)) {
        for (const raw of ptr.familyIds) {
          const fid = str(raw);
          if (fid) familyIds.add(fid);
        }
      }
      const families = (
        await Promise.all([...familyIds].map((fid) => spaceOf('families', fid)))
      ).filter((x): x is NonNullable<typeof x> => x !== null);
      const clan = await spaceOf('clans', str(ptr.clanId));
      return {
        user,
        ...userPlan,
        family: families[0] ?? null,
        families,
        clan,
        sysAdmin,
      };
    }

    case 'setUserDisabled': {
      const uid = docId(data.uid);
      if (typeof data.disabled !== 'boolean') {
        throw new HttpsError('invalid-argument', 'Thiếu giá trị khoá.');
      }
      if (uid === callerUid) {
        throw new HttpsError('failed-precondition', 'Không tự khoá tài khoản của mình.');
      }
      await deps.auth.updateUser(uid, { disabled: data.disabled });
      if (data.disabled) await deps.auth.revokeRefreshTokens(uid);
      await indexUser(db, deps.auth, uid);
      await audit(deps, callerUid, data.disabled ? 'disableUser' : 'enableUser', uid);
      return { ok: true };
    }

    case 'revokeSessions': {
      const uid = docId(data.uid);
      await deps.auth.revokeRefreshTokens(uid);
      await audit(deps, callerUid, 'revokeSessions', uid);
      return { ok: true };
    }

    case 'deleteUser': {
      const uid = docId(data.uid);
      if (uid === callerUid) {
        throw new HttpsError('failed-precondition', 'Không tự xoá tài khoản quản trị ở đây.');
      }
      const ptr = (await db.doc(`users/${uid}`).get()).data() ?? {};
      await handleDeleteMyAccount({
        db,
        storageDeleter: deps.storageDeleter,
        authDeleter: deps.authDeleter,
        uid,
      });
      await db.doc(`${USERS}/${uid}`).delete();
      if (str(ptr.familyId)) await indexSpace(db, 'families', str(ptr.familyId));
      if (str(ptr.clanId)) await indexSpace(db, 'clans', str(ptr.clanId));
      await audit(deps, callerUid, 'deleteUser', uid);
      return { ok: true };
    }

    case 'getSpace': {
      const kind = kindOf(data.kind);
      const id = docId(data.id);
      const space = await db.doc(`${kind}/${id}`).get();
      if (!space.exists) throw new HttpsError('not-found', 'Không có nhà/họ này.');
      // Nhà/họ kia mà thành viên đang ở: nối qua người, vì hai bên không trỏ
      // thẳng vào nhau. Truy vấn chỉ mục, chỉ lấy một trường, có giới hạn.
      const other = otherKind(kind);
      const members = db.collection(`${kind}/${id}/members`);
      const [all, admins, ptrs, plan] = await Promise.all([
        members.count().get(),
        members.where('level', '==', 'admin').count().get(),
        db
          .collection(USERS)
          .where(ptrField(kind), '==', id)
          .select(ptrField(other))
          .limit(RELATED_CAP)
          .get(),
        planOf(db, kind, id),
      ]);
      const counts = new Map<string, number>();
      for (const p of ptrs.docs) {
        const oid = str(p.get(ptrField(other)));
        if (oid) counts.set(oid, (counts.get(oid) ?? 0) + 1);
      }
      const rows = counts.size
        ? await db.getAll(...[...counts.keys()].map((oid) => db.doc(`${SPACES}/${other}_${oid}`)))
        : [];
      const related = rows
        .filter((r) => r.exists)
        .map((r) => ({
          kind: other,
          id: str(r.data()?.id),
          name: str(r.data()?.name),
          count: counts.get(str(r.data()?.id)) ?? 0,
        }))
        .sort((a, b) => b.count - a.count || a.name.localeCompare(b.name, 'vi'));
      return {
        id,
        kind,
        name: str(space.data()?.name),
        memberCount: all.data().count,
        adminCount: admins.data().count,
        related,
        relatedCapped: ptrs.size >= RELATED_CAP,
        ...plan,
      };
    }

    case 'spaceMembers': {
      const kind = kindOf(data.kind);
      const id = docId(data.id);
      const cursor = decodeCursor(data.cursor);
      const base = db.collection(`${kind}/${id}/members`);
      let q = base.orderBy(FieldPath.documentId());
      if (cursor) q = q.startAfter(cursor[1]);
      const [snap, total] = await Promise.all([q.limit(PAGE + 1).get(), base.count().get()]);
      const docs = snap.docs.slice(0, PAGE);
      const idx = docs.length
        ? await db.getAll(...docs.map((m) => db.doc(`${USERS}/${m.id}`)))
        : [];
      const last = docs[docs.length - 1];
      return {
        items: docs.map((m, i) => ({
          uid: m.id,
          name: str(m.data().name),
          level: str(m.data().level) || 'member',
          email: str(idx[i]?.data()?.email),
        })),
        total: total.data().count,
        next: snap.size > PAGE && last ? JSON.stringify(['', last.id]) : null,
      };
    }

    case 'setSpaceAdmin': {
      const kind = kindOf(data.kind);
      const id = docId(data.id);
      const uid = docId(data.uid);
      const ref = db.doc(`${kind}/${id}/members/${uid}`);
      const member = await ref.get();
      if (!member.exists) {
        throw new HttpsError('not-found', 'Người này không ở trong nhà/họ đó.');
      }
      const nowMs = deps.nowMs ?? Date.now();
      await ref.update({ level: 'admin', _by: 'system_admin', _at: new Date(nowMs).toISOString() });
      await syncSpacePlanFromAdmins(db, kind, id, nowMs);
      await indexSpace(db, kind, id);
      await audit(deps, callerUid, 'setSpaceAdmin', `${kind}/${id}`, { uid });
      return { ok: true };
    }

    case 'setUserPlan': {
      const uid = docId(data.uid);
      const plan = str(data.plan);
      if (!(PLANS as readonly string[]).includes(plan)) {
        throw new HttpsError('invalid-argument', 'Gói không hợp lệ.');
      }
      const until = str(data.until);
      if (until && !/^\d{4}-\d{2}-\d{2}$/.test(until)) {
        throw new HttpsError('invalid-argument', 'Ngày hết hạn phải dạng YYYY-MM-DD.');
      }
      try {
        await deps.auth.getUser(uid);
      } catch (err) {
        if (isNotFound(err)) throw new HttpsError('not-found', 'Không có tài khoản này.');
        throw err;
      }
      const nowMs = deps.nowMs ?? Date.now();
      await db.doc(USER_PLAN_DOC(uid)).set({
        uid,
        plan,
        until: plan === 'free' ? '' : until,
        untilMs: plan === 'free' || !until ? 0 : endOfDayVnMs(until),
        updatedAtMs: nowMs,
        updatedBy: callerUid,
      });
      const synced = await syncSpacesForUserPlan(db, uid, nowMs);
      for (const s of synced) {
        await indexSpace(db, s.kind, s.id);
      }
      await indexUser(db, deps.auth, uid);
      await audit(deps, callerUid, 'setUserPlan', uid, {
        plan,
        until,
        syncedSpaces: synced.length,
      });
      return { ok: true, syncedSpaces: synced.length };
    }

    case 'setSpacePlan': {
      const kind = kindOf(data.kind);
      const id = docId(data.id);
      const plan = str(data.plan);
      if (!(PLANS as readonly string[]).includes(plan)) {
        throw new HttpsError('invalid-argument', 'Gói không hợp lệ.');
      }
      const until = str(data.until);
      if (until && !/^\d{4}-\d{2}-\d{2}$/.test(until)) {
        throw new HttpsError('invalid-argument', 'Ngày hết hạn phải dạng YYYY-MM-DD.');
      }
      if (!(await db.doc(`${kind}/${id}`).get()).exists) {
        throw new HttpsError('not-found', 'Không có nhà/họ này.');
      }
      await db.doc(`spacePlans/${kind}_${id}`).set({
        kind,
        spaceId: id,
        plan,
        until: plan === 'free' ? '' : until,
        // Luật Firestore/Storage so giờ bằng số này: hết ngày `until` theo giờ VN.
        untilMs: plan === 'free' || !until ? 0 : endOfDayVnMs(until),
        source: 'manual',
        ownerUid: '',
        updatedAtMs: deps.nowMs ?? Date.now(),
        updatedBy: callerUid,
      });
      await indexSpace(db, kind, id);
      await audit(deps, callerUid, 'setSpacePlan', `${kind}/${id}`, { plan, until });
      return { ok: true };
    }

    case 'auditLog': {
      const p = await pageOf(
        db.collection('adminAudit'),
        'atMs',
        'desc',
        decodeCursor(data.cursor),
        PAGE,
      );
      return {
        items: p.docs.map((d) => ({ id: d.id, ...d.data() })),
        total: p.total,
        next: p.next,
      };
    }

    case 'rebuildIndex': {
      // Mỗi lần gọi làm một đợt; giao diện gọi tiếp tới khi `done`.
      const stage = (str(data.stage) || 'users') as RebuildStage;
      if (!['users', 'families', 'clans'].includes(stage)) {
        throw new HttpsError('invalid-argument', 'Bước không hợp lệ.');
      }
      const r = await rebuildStep(db, deps.auth, stage, str(data.cursor));
      if (r.done) await audit(deps, callerUid, 'rebuildIndex', 'adminIndex');
      return r;
    }

    case 'recountUsage': {
      // Đếm lại số đã dùng của một nhà/họ (kind + id) hoặc một tài khoản (uid).
      // Dùng lần đầu bật giới hạn (dữ liệu cũ chưa được đếm) hoặc khi số lệch.
      const bucket = deps.bucket ?? defaultBucketLister();
      if (data.uid !== undefined) {
        const uid = docId(data.uid);
        const usage = await recountUserUsage(db, bucket, uid);
        await audit(deps, callerUid, 'recountUsage', `users/${uid}`, usage);
        return { usage };
      }
      const kind = kindOf(data.kind);
      const id = docId(data.id);
      const usage = await recountSpaceUsage(db, bucket, kind, id);
      await audit(deps, callerUid, 'recountUsage', `${kind}/${id}`, usage);
      return { usage };
    }

    case 'getLimits': {
      // Số đang dùng (đã ghép số mặc định) và số mặc định, cho trang chỉnh số.
      const raw = (await db.doc(LIMITS_DOC).get()).data();
      return { limits: mergeLimits(raw), defaults: DEFAULT_LIMITS };
    }

    case 'setLimits': {
      const limits = parseLimits(data.limits);
      // Ghi đè cả tài liệu: luôn đủ mọi số, không còn số cũ sai kiểu sót lại.
      await db.doc(LIMITS_DOC).set({
        ...limits,
        updatedAtMs: deps.nowMs ?? Date.now(),
        updatedBy: callerUid,
      });
      await audit(deps, callerUid, 'setLimits', LIMITS_DOC, { ...limits });
      return { limits };
    }

    case 'getVersionPolicy': {
      return { minBuild: readMinBuilds((await db.doc(VERSION_DOC).get()).data()) };
    }

    case 'setVersionPolicy': {
      const minBuild = parseMinBuilds(data.minBuild);
      await db.doc(VERSION_DOC).set({
        minBuild,
        updatedAtMs: deps.nowMs ?? Date.now(),
        updatedBy: callerUid,
      });
      await audit(deps, callerUid, 'setVersionPolicy', VERSION_DOC, { ...minBuild });
      return { minBuild };
    }

    case 'recountAllUsage': {
      // Mỗi lần gọi đếm lại một đợt (nhà, rồi họ, rồi tài khoản); gọi tiếp tới khi `done`.
      return recountAllStep(deps, callerUid, str(data.stage) || 'families', str(data.cursor));
    }

    default:
      throw new HttpsError('invalid-argument', 'Lệnh không hợp lệ.');
  }
}

/** Trần cho một con số giới hạn: đủ lớn mà không tràn khi đổi MB ra byte. */
const LIMIT_MAX = 10_000_000;

/**
 * Kiểm bộ số gửi từ trang quản trị: phải đủ mọi số của [DEFAULT_LIMITS],
 * mỗi số là số nguyên từ -1 (không giới hạn) tới [LIMIT_MAX].
 */
export function parseLimits(raw: unknown): Limits {
  const src = (raw && typeof raw === 'object' ? raw : {}) as Record<string, unknown>;
  const out: Record<string, Record<string, number>> = {};
  for (const [group, defaults] of Object.entries(DEFAULT_LIMITS)) {
    const g = (src[group] && typeof src[group] === 'object' ? src[group] : {}) as Record<
      string,
      unknown
    >;
    out[group] = {};
    for (const key of Object.keys(defaults)) {
      const v = g[key];
      if (typeof v !== 'number' || !Number.isInteger(v) || v < -1 || v > LIMIT_MAX) {
        throw new HttpsError(
          'invalid-argument',
          `Số "${group}.${key}" phải là số nguyên từ -1 tới ${LIMIT_MAX}.`,
        );
      }
      out[group][key] = v;
    }
  }
  return out as unknown as Limits;
}

const RECOUNT_STAGES = ['families', 'clans', 'users'] as const;
const RECOUNT_BATCH = 20;

/** Hết ngày YYYY-MM-DD theo giờ Việt Nam (UTC+7), tính bằng mili giây. */
export function endOfDayVnMs(ymd: string): number {
  const [y, m, d] = ymd.split('-').map(Number);
  return Date.UTC(y, m - 1, d + 1) - 7 * 60 * 60 * 1000;
}

async function recountAllStep(
  deps: AdminDeps,
  callerUid: string,
  stage: string,
  cursor: string,
): Promise<Record<string, unknown>> {
  const idx = (RECOUNT_STAGES as readonly string[]).indexOf(stage);
  if (idx < 0) throw new HttpsError('invalid-argument', 'Bước không hợp lệ.');
  const { db } = deps;
  const bucket = deps.bucket ?? defaultBucketLister();
  let q = db.collection(stage).orderBy(FieldPath.documentId()).limit(RECOUNT_BATCH);
  if (cursor) q = q.startAfter(cursor);
  const snap = await q.get();
  for (const d of snap.docs) {
    if (stage === 'users') await recountUserUsage(db, bucket, d.id);
    else await recountSpaceUsage(db, bucket, stage as SpaceKind, d.id);
  }
  if (snap.size === RECOUNT_BATCH) {
    return { done: false, stage, cursor: snap.docs[snap.size - 1].id };
  }
  const next = RECOUNT_STAGES[idx + 1];
  if (next) return { done: false, stage: next, cursor: '' };
  await audit(deps, callerUid, 'recountAllUsage', 'usage');
  return { done: true };
}

function ensureApp(): void {
  ensureDefaultApp();
}

export const systemAdmin = onCall<Record<string, unknown>, Promise<Record<string, unknown>>>(
  { region: 'asia-southeast1', timeoutSeconds: 120 },
  async (request) => {
    ensureApp();
    try {
      return await runSystemAdmin(request.auth?.uid, (request.data ?? {}) as Record<string, unknown>);
    } catch (err) {
      throw toHttpsError(err, str((request.data as Record<string, unknown> | undefined)?.action));
    }
  },
);

/**
 * Lỗi lạ thành câu đọc được, thay vì "internal" trống. Trang này chỉ chủ hệ
 * thống dùng, nên ghi kèm câu gốc của Firestore để biết đường sửa.
 */
export function toHttpsError(err: unknown, action: string): HttpsError {
  if (err instanceof HttpsError) return err;
  const code = (err as { code?: unknown })?.code;
  const message = err instanceof Error ? err.message : String(err);
  logger.error('systemAdmin lỗi', { action, code, message });
  if (code === 9 || /requires an index|index is currently building/i.test(message)) {
    return new HttpsError(
      'failed-precondition',
      'Firestore chưa có hoặc đang tạo chỉ mục cho lệnh này. Chạy deploy firestore:indexes rồi đợi vài phút.',
    );
  }
  return new HttpsError('internal', `Máy chủ lỗi ở lệnh ${action || '?'}: ${message.slice(0, 300)}`);
}

function runSystemAdmin(uid: string | undefined, data: Record<string, unknown>) {
  return handleSystemAdmin(
    {
      db: getFirestore(),
      auth: getAuth() as unknown as AdminAuthApi,
      storageDeleter: createDefaultStoragePrefixDeleter(),
      authDeleter: createDefaultAuthUserDeleter(),
    },
    uid,
    data,
  );
}
