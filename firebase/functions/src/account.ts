import { ensureDefaultApp } from './firebase_app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, type Firestore } from 'firebase-admin/firestore';
import { onCall } from 'firebase-functions/v2/https';
import { inUserLang, userError } from './user_errors';

import { USER_PLAN_DOC, USER_USAGE_DOC } from './limits';
import {
  createDefaultStoragePrefixDeleter,
  handleLeaveClan,
  handleLeaveFamily,
  type StoragePrefixDeleter,
} from './membership';

const REGION = 'asia-southeast1';

function ensureApp(): void {
  ensureDefaultApp();
}

/** Xoá tài khoản đăng nhập. Tách ra để test thay được. */
export interface AuthUserDeleter {
  deleteUser(uid: string): Promise<void>;
}

export function createDefaultAuthUserDeleter(): AuthUserDeleter {
  return {
    async deleteUser(uid: string): Promise<void> {
      try {
        await getAuth().deleteUser(uid);
      } catch (err) {
        const code = (err as { code?: unknown })?.code;
        if (code === 'auth/user-not-found') return;
        throw err;
      }
    },
  };
}

export interface DeleteMyAccountResult {
  status: 'deleted';
  leftFamilyId?: string;
  leftClanId?: string;
}

function cleanId(raw: unknown): string {
  return typeof raw === 'string' ? raw.trim() : '';
}

/**
 * Kiểm tra trước khi xoá: là quản trị duy nhất của nhà hoặc họ thì phải trao
 * quyền (hoặc xoá nhà, xoá họ) trước, để không bỏ lại nhóm không ai quản lý.
 * Kiểm tra cả hai rồi mới rời, tránh rời được một nơi rồi kẹt ở nơi kia.
 */
async function assertCanLeave(
  db: Firestore,
  uid: string,
  root: 'families' | 'clans',
  spaceId: string,
): Promise<void> {
  const members = await db.collection(`${root}/${spaceId}/members`).get();
  const me = members.docs.find((d) => d.id === uid);
  if (!me || cleanId(me.data()?.level) !== 'admin') return;
  const others = members.docs.filter((d) => d.id !== uid);
  const isFamily = root === 'families';
  if (others.length === 0) {
    throw userError(
      'failed-precondition',
      isFamily ? 'accountSoleMemberFamily' : 'accountSoleMemberClan',
    );
  }
  const otherAdmins = others.filter(
    (d) => cleanId(d.data()?.level) === 'admin',
  );
  if (otherAdmins.length === 0) {
    throw userError(
      'failed-precondition',
      isFamily ? 'accountSoleAdminFamily' : 'accountSoleAdminClan',
    );
  }
}

/**
 * Xoá hẳn tài khoản của người đang gọi: rời nhà và họ, xoá dữ liệu riêng
 * (thiết bị nhận thông báo, Két, số đếm, gói), ảnh trong Két, rồi xoá tài
 * khoản đăng nhập.
 * Dữ liệu chung đã ghi trong nhà, họ (việc, gia phả, quỹ...) vẫn giữ cho
 * những người còn lại.
 */
export async function handleDeleteMyAccount(params: {
  db: Firestore;
  storageDeleter: StoragePrefixDeleter;
  authDeleter: AuthUserDeleter;
  uid?: string;
}): Promise<DeleteMyAccountResult> {
  const uid = cleanId(params.uid);
  if (!uid) {
    throw userError('unauthenticated', 'errSignInFirst');
  }
  const userRef = params.db.doc(`users/${uid}`);
  const [userSnap, adminUserSnap] = await Promise.all([
    userRef.get(),
    params.db.doc(`adminUsers/${uid}`).get(),
  ]);
  const data = (userSnap.exists ? userSnap.data() : undefined) ?? {};
  const adminData = (adminUserSnap.exists ? adminUserSnap.data() : undefined) ?? {};
  const validId = (raw: unknown): string => {
    const s = cleanId(raw);
    return s && !s.includes('/') && s !== '.' && s !== '..' ? s : '';
  };
  const familyId = validId(data.familyId);
  const adminFamilyId = validId(adminData.familyId);
  const rawFamilyIds = Array.isArray(data.familyIds) ? data.familyIds : [];
  const allFamilyIds = Array.from(
    new Set(
      [familyId, adminFamilyId, ...rawFamilyIds.map((v) => validId(v))].filter(
        Boolean,
      ),
    ),
  );
  const clanId = validId(data.clanId) || validId(adminData.clanId);

  for (const fid of allFamilyIds) {
    await assertCanLeave(params.db, uid, 'families', fid);
  }
  if (clanId) await assertCanLeave(params.db, uid, 'clans', clanId);

  const result: DeleteMyAccountResult = { status: 'deleted' };
  for (const fid of allFamilyIds) {
    await handleLeaveFamily({ db: params.db, uid, data: { familyId: fid } });
    result.leftFamilyId ??= fid;
  }
  if (clanId) {
    await handleLeaveClan({ db: params.db, uid, data: { clanId } });
    result.leftClanId = clanId;
  }

  await params.authDeleter.deleteUser(uid);
  await params.db.recursiveDelete(userRef);
  await params.storageDeleter.deletePrefix(`users/${uid}/`);
  // Số đếm (nhà/họ đã tạo, Két), gói và chỉ mục quản trị của tài khoản này cũng xoá luôn.
  await params.db.doc(USER_USAGE_DOC(uid)).delete();
  await params.db.doc(USER_PLAN_DOC(uid)).delete();
  await params.db.doc(`adminUsers/${uid}`).delete();
  return result;
}

export const deleteMyAccount = onCall<unknown, Promise<DeleteMyAccountResult>>(
  { region: REGION },
  inUserLang(async (request) => {
    ensureApp();
    return handleDeleteMyAccount({
      db: getFirestore(),
      storageDeleter: createDefaultStoragePrefixDeleter(),
      authDeleter: createDefaultAuthUserDeleter(),
      uid: request.auth?.uid,
    });
  }),
);
