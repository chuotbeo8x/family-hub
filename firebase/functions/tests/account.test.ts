import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { beforeEach, describe, expect, test } from 'vitest';
import {
  handleDeleteMyAccount,
  type AuthUserDeleter,
} from '../src/account';
import type { StoragePrefixDeleter } from '../src/membership';

const PROJECT_ID = 'demo-familyhub';
if (getApps().length === 0) initializeApp({ projectId: PROJECT_ID });
const db = getFirestore();

class FakeStorage implements StoragePrefixDeleter {
  readonly prefixes: string[] = [];
  async deletePrefix(prefix: string): Promise<void> {
    this.prefixes.push(prefix);
  }
}

class FakeAuth implements AuthUserDeleter {
  readonly deleted: string[] = [];
  async deleteUser(uid: string): Promise<void> {
    this.deleted.push(uid);
  }
}

async function clearDb(): Promise<void> {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  if (!host) throw new Error('Thiếu FIRESTORE_EMULATOR_HOST');
  await fetch(
    `http://${host}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,
    { method: 'DELETE' },
  );
}

async function seedSpace(
  root: 'families' | 'clans',
  id: string,
  members: Array<{ uid: string; level: string }>,
): Promise<void> {
  await db.doc(`${root}/${id}`).set({ name: id });
  for (const m of members) {
    await db.doc(`${root}/${id}/members/${m.uid}`).set({ level: m.level });
  }
}

function run(uid: string | undefined, storage = new FakeStorage(), auth = new FakeAuth()) {
  return {
    storage,
    auth,
    call: () =>
      handleDeleteMyAccount({ db, storageDeleter: storage, authDeleter: auth, uid }),
  };
}

describe('deleteMyAccount: xoá tài khoản của chính mình', () => {
  beforeEach(async () => {
    await clearDb();
  });

  test('chưa đăng nhập thì bị từ chối', async () => {
    await expect(run(undefined).call()).rejects.toMatchObject({
      code: 'unauthenticated',
    });
  });

  test('thành viên thường: rời nhà và họ, xoá dữ liệu riêng, Két, tài khoản', async () => {
    await seedSpace('families', 'f1', [
      { uid: 'boss', level: 'admin' },
      { uid: 'u1', level: 'member' },
    ]);
    await seedSpace('clans', 'c1', [
      { uid: 'boss', level: 'admin' },
      { uid: 'u1', level: 'member' },
    ]);
    await db.doc('users/u1').set({ familyId: 'f1', clanId: 'c1' });
    await db.doc('users/u1/devices/d1').set({ fcmToken: 't' });
    await db.doc('users/u1/vaultDocs/v1').set({ title: 'x' });
    await db.doc('userUsage/u1').set({ familiesCreated: 0, vaultDocs: 1 });
    await db.doc('userPlans/u1').set({ uid: 'u1', plan: 'plus', until: '', untilMs: 0 });
    await db.doc('userUsage/boss').set({ familiesCreated: 1 });

    const r = run('u1');
    const res = await r.call();

    expect(res).toEqual({ status: 'deleted', leftFamilyId: 'f1', leftClanId: 'c1' });
    expect((await db.doc('families/f1/members/u1').get()).exists).toBe(false);
    expect((await db.doc('clans/c1/members/u1').get()).exists).toBe(false);
    expect((await db.doc('families/f1/members/boss').get()).exists).toBe(true);
    expect((await db.doc('users/u1').get()).exists).toBe(false);
    expect((await db.doc('users/u1/devices/d1').get()).exists).toBe(false);
    expect((await db.doc('users/u1/vaultDocs/v1').get()).exists).toBe(false);
    // Số đếm và gói của tài khoản đã xoá không còn; của người khác giữ nguyên.
    expect((await db.doc('userUsage/u1').get()).exists).toBe(false);
    expect((await db.doc('userPlans/u1').get()).exists).toBe(false);
    expect((await db.doc('userUsage/boss').get()).exists).toBe(true);
    expect(r.storage.prefixes).toEqual(['users/u1/']);
    expect(r.auth.deleted).toEqual(['u1']);
  });

  test('chưa vào nhà hay họ nào vẫn xoá được', async () => {
    const r = run('solo');
    await expect(r.call()).resolves.toEqual({ status: 'deleted' });
    expect(r.auth.deleted).toEqual(['solo']);
  });

  test('quản trị duy nhất của họ còn người khác: chặn, không rời nhà nào', async () => {
    await seedSpace('families', 'f1', [
      { uid: 'a', level: 'admin' },
      { uid: 'u1', level: 'member' },
    ]);
    await seedSpace('clans', 'c1', [
      { uid: 'u1', level: 'admin' },
      { uid: 'x', level: 'member' },
    ]);
    await db.doc('users/u1').set({ familyId: 'f1', clanId: 'c1' });

    const r = run('u1');
    await expect(r.call()).rejects.toMatchObject({
      code: 'failed-precondition',
      message: expect.stringContaining('trao quyền'),
    });
    // Không rời nửa chừng: vẫn còn trong nhà, tài khoản chưa xoá.
    expect((await db.doc('families/f1/members/u1').get()).exists).toBe(true);
    expect((await db.doc('users/u1').get()).exists).toBe(true);
    expect(r.auth.deleted).toEqual([]);
  });

  test('một mình trong nhà: bảo xoá nhà trước', async () => {
    await seedSpace('families', 'f1', [{ uid: 'u1', level: 'admin' }]);
    await db.doc('users/u1').set({ familyId: 'f1' });
    await expect(run('u1').call()).rejects.toMatchObject({
      code: 'failed-precondition',
      message: expect.stringContaining('xoá nhà'),
    });
  });

  test('quản trị còn quản trị khác thì rời được', async () => {
    await seedSpace('families', 'f1', [
      { uid: 'u1', level: 'admin' },
      { uid: 'a2', level: 'admin' },
    ]);
    await db.doc('users/u1').set({ familyId: 'f1' });
    await expect(run('u1').call()).resolves.toMatchObject({ leftFamilyId: 'f1' });
    expect((await db.doc('families/f1/members/a2').get()).exists).toBe(true);
  });

  test('M-01: lỗi xoá Auth dừng trước khi xoá dữ liệu users/{uid} và xoá thành công dọn luôn adminUsers/{uid}', async () => {
    await db.doc('users/u_fail').set({ familyId: '' });
    await db.doc('users/u_fail/vaultDocs/v1').set({ title: 'k' });
    await db.doc('adminUsers/u_fail').set({ email: 'u_fail@example.com' });

    const failingAuth: AuthUserDeleter = {
      async deleteUser(): Promise<void> {
        throw new Error('auth delete failed');
      },
    };
    await expect(run('u_fail', new FakeStorage(), failingAuth).call()).rejects.toThrow(
      'auth delete failed',
    );
    expect((await db.doc('users/u_fail').get()).exists).toBe(true);
    expect((await db.doc('users/u_fail/vaultDocs/v1').get()).exists).toBe(true);
    expect((await db.doc('adminUsers/u_fail').get()).exists).toBe(true);

    const ok = run('u_fail');
    await expect(ok.call()).resolves.toEqual({ status: 'deleted' });
    expect((await db.doc('users/u_fail').get()).exists).toBe(false);
    expect((await db.doc('adminUsers/u_fail').get()).exists).toBe(false);
  });

  test('dùng adminUsers/{uid} làm dự phòng khi users/{uid} thiếu con trỏ nhà/họ', async () => {
    await seedSpace('families', 'f_fb', [
      { uid: 'boss', level: 'admin' },
      { uid: 'u_fb', level: 'member' },
    ]);
    await seedSpace('clans', 'c_fb', [
      { uid: 'boss', level: 'admin' },
      { uid: 'u_fb', level: 'member' },
    ]);
    await db.doc('users/u_fb').set({ name: 'No pointers' });
    await db.doc('adminUsers/u_fb').set({
      familyId: 'f_fb',
      familyIds: ['f_fb'],
      clanId: 'c_fb',
    });

    const r = run('u_fb');
    const res = await r.call();
    expect(res).toEqual({
      status: 'deleted',
      leftFamilyId: 'f_fb',
      leftClanId: 'c_fb',
    });
    expect((await db.doc('families/f_fb/members/u_fb').get()).exists).toBe(false);
    expect((await db.doc('clans/c_fb/members/u_fb').get()).exists).toBe(false);
    expect((await db.doc('adminUsers/u_fb').get()).exists).toBe(false);
  });
});
