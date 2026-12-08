// Trang quản trị hệ thống (chỉ chủ hệ thống dùng).
//
// - Ai là quản trị hệ thống: có tài liệu `sysAdmins/{uid}`. Tài liệu này chỉ
//   tạo được trong Firebase Console (luật Firestore chặn mọi ghi từ app).
// - Mọi thao tác đi qua một hàm `systemAdmin` với `action`. Hàm kiểm quyền
//   trước, rồi ghi nhật ký vào `adminAudit`.
// - Chỉ xem thông tin khung (tên nhà, số người, ai quản trị, gói). Không đọc
//   nội dung bên trong nhà/họ (việc, thu chi, tin nhắn, Két, gia phả).
import { getApps, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, type Firestore } from 'firebase-admin/firestore';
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

export const PLANS = ['free', 'plus'] as const;
export type Plan = (typeof PLANS)[number];
type SpaceKind = 'families' | 'clans';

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

function isNotFound(err: unknown): boolean {
  return (err as { code?: unknown })?.code === 'auth/user-not-found';
}

export async function isSysAdmin(db: Firestore, uid: string | undefined): Promise<boolean> {
  if (!uid) return false;
  return (await db.doc(`sysAdmins/${uid}`).get()).exists;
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

async function allUsers(auth: AdminAuthApi, cap = 20000): Promise<AuthRecord[]> {
  const out: AuthRecord[] = [];
  let token: string | undefined;
  do {
    const page = await auth.listUsers(1000, token);
    out.push(...page.users);
    token = page.pageToken;
  } while (token && out.length < cap);
  return out;
}

async function planOf(db: Firestore, kind: SpaceKind, id: string) {
  const d = (await db.doc(`spacePlans/${kind}_${id}`).get()).data() ?? {};
  const plan = PLANS.includes(d.plan) ? (d.plan as Plan) : 'free';
  return { plan, planUntil: str(d.until) };
}

async function membersOf(db: Firestore, kind: SpaceKind, id: string) {
  const snap = await db.collection(`${kind}/${id}/members`).get();
  return snap.docs.map((m) => ({
    uid: m.id,
    name: str(m.data().name),
    level: str(m.data().level) || 'member',
  }));
}

async function spaceSummary(db: Firestore, kind: SpaceKind, id: string, name: string) {
  const members = await membersOf(db, kind, id);
  return {
    id,
    name,
    memberCount: members.length,
    admins: members.filter((m) => m.level === 'admin'),
    ...(await planOf(db, kind, id)),
  };
}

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
      const users = await allUsers(deps.auth);
      const now = deps.nowMs ?? Date.now();
      const weekAgo = now - 7 * 24 * 3600 * 1000;
      const active = users.filter((u) => {
        const t = Date.parse(u.metadata.lastRefreshTime || u.metadata.lastSignInTime || '');
        return Number.isFinite(t) && t >= weekAgo;
      }).length;
      const [families, clans, cfg] = await Promise.all([
        db.collection('families').count().get(),
        db.collection('clans').count().get(),
        db.doc('appConfig/web').get(),
      ]);
      return {
        users: users.length,
        activeUsers7d: active,
        disabledUsers: users.filter((u) => u.disabled).length,
        families: families.data().count,
        clans: clans.data().count,
        qrLoginOnly: cfg.data()?.qrLoginOnly !== false,
      };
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

    case 'searchUsers': {
      const q = str(data.query).toLowerCase();
      if (q.includes('@')) {
        try {
          return { users: [summarize(await deps.auth.getUserByEmail(q))] };
        } catch (err) {
          if (isNotFound(err)) return { users: [] };
          throw err;
        }
      }
      const users = await allUsers(deps.auth);
      const hit = users
        .filter(
          (u) =>
            !q ||
            u.uid.toLowerCase() === q ||
            (u.displayName ?? '').toLowerCase().includes(q) ||
            (u.email ?? '').toLowerCase().includes(q),
        )
        .map(summarize);
      // Mới hoạt động gần đây lên trước.
      hit.sort((a, b) => Date.parse(b.lastActiveAt || '0') - Date.parse(a.lastActiveAt || '0'));
      return { users: hit.slice(0, 50), total: hit.length };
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
      const ptr = (await db.doc(`users/${uid}`).get()).data() ?? {};
      const spaceOf = async (kind: SpaceKind, id: string) => {
        if (!id) return null;
        const [space, member] = await Promise.all([
          db.doc(`${kind}/${id}`).get(),
          db.doc(`${kind}/${id}/members/${uid}`).get(),
        ]);
        if (!space.exists || !member.exists) return null;
        return { id, name: str(space.data()?.name), level: str(member.data()?.level) };
      };
      return {
        user,
        family: await spaceOf('families', str(ptr.familyId)),
        clan: await spaceOf('clans', str(ptr.clanId)),
        sysAdmin: await isSysAdmin(db, uid),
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
      await handleDeleteMyAccount({
        db,
        storageDeleter: deps.storageDeleter,
        authDeleter: deps.authDeleter,
        uid,
      });
      await audit(deps, callerUid, 'deleteUser', uid);
      return { ok: true };
    }

    case 'listSpaces': {
      const kind = kindOf(data.kind);
      const snap = await db.collection(kind).limit(500).get();
      const spaces = await Promise.all(
        snap.docs.map((d) => spaceSummary(db, kind, d.id, str(d.data().name))),
      );
      spaces.sort((a, b) => a.name.localeCompare(b.name, 'vi'));
      return { spaces };
    }

    case 'getSpace': {
      const kind = kindOf(data.kind);
      const id = docId(data.id);
      const space = await db.doc(`${kind}/${id}`).get();
      if (!space.exists) throw new HttpsError('not-found', 'Không có nhà/họ này.');
      return {
        id,
        name: str(space.data()?.name),
        members: await membersOf(db, kind, id),
        ...(await planOf(db, kind, id)),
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
      await ref.update({ level: 'admin', _by: 'system_admin', _at: new Date(deps.nowMs ?? Date.now()).toISOString() });
      await audit(deps, callerUid, 'setSpaceAdmin', `${kind}/${id}`, { uid });
      return { ok: true };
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
        updatedAtMs: deps.nowMs ?? Date.now(),
        updatedBy: callerUid,
      });
      await audit(deps, callerUid, 'setSpacePlan', `${kind}/${id}`, { plan, until });
      return { ok: true };
    }

    case 'auditLog': {
      const snap = await db
        .collection('adminAudit')
        .orderBy('atMs', 'desc')
        .limit(100)
        .get();
      return { entries: snap.docs.map((d) => ({ id: d.id, ...d.data() })) };
    }

    default:
      throw new HttpsError('invalid-argument', 'Lệnh không hợp lệ.');
  }
}

function ensureApp(): void {
  if (getApps().length === 0) initializeApp();
}

export const systemAdmin = onCall<Record<string, unknown>, Promise<Record<string, unknown>>>(
  { region: 'asia-southeast1', timeoutSeconds: 120 },
  async (request) => {
    ensureApp();
    return handleSystemAdmin(
      {
        db: getFirestore(),
        auth: getAuth() as unknown as AdminAuthApi,
        storageDeleter: createDefaultStoragePrefixDeleter(),
        authDeleter: createDefaultAuthUserDeleter(),
      },
      request.auth?.uid,
      (request.data ?? {}) as Record<string, unknown>,
    );
  },
);
