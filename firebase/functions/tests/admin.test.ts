import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { beforeEach, describe, expect, test } from 'vitest';
import {
  handleSystemAdmin,
  type AdminAuthApi,
  type AdminDeps,
  type AuthRecord,
} from '../src/admin';
import type { AuthUserDeleter } from '../src/account';
import type { StoragePrefixDeleter } from '../src/membership';

const PROJECT_ID = 'demo-familyhub';
if (getApps().length === 0) initializeApp({ projectId: PROJECT_ID });
const db = getFirestore();
const NOW = Date.parse('2026-12-08T10:00:00Z');

function rec(uid: string, extra: Partial<AuthRecord> = {}): AuthRecord {
  return {
    uid,
    email: `${uid}@example.com`,
    displayName: uid.toUpperCase(),
    disabled: false,
    providerData: [{ providerId: 'google.com' }],
    metadata: {
      creationTime: '2026-01-01T00:00:00Z',
      lastRefreshTime: new Date(NOW - 24 * 3600 * 1000).toISOString(),
    },
    ...extra,
  };
}

class FakeAuth implements AdminAuthApi {
  users = new Map<string, AuthRecord>();
  revoked: string[] = [];
  constructor(list: AuthRecord[]) {
    for (const u of list) this.users.set(u.uid, u);
  }
  async getUser(uid: string) {
    const u = this.users.get(uid);
    if (!u) throw Object.assign(new Error('nf'), { code: 'auth/user-not-found' });
    return u;
  }
  async getUserByEmail(email: string) {
    const u = [...this.users.values()].find((x) => x.email === email);
    if (!u) throw Object.assign(new Error('nf'), { code: 'auth/user-not-found' });
    return u;
  }
  async listUsers() {
    return { users: [...this.users.values()] };
  }
  async updateUser(uid: string, p: { disabled: boolean }) {
    const u = await this.getUser(uid);
    u.disabled = p.disabled;
  }
  async revokeRefreshTokens(uid: string) {
    this.revoked.push(uid);
  }
}

class FakeDeleter implements AuthUserDeleter, StoragePrefixDeleter {
  deleted: string[] = [];
  async deleteUser(uid: string) {
    this.deleted.push(uid);
  }
  async deletePrefix() {}
}

async function clearDb(): Promise<void> {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  if (!host) throw new Error('Thiếu FIRESTORE_EMULATOR_HOST');
  await fetch(
    `http://${host}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,
    { method: 'DELETE' },
  );
}

let auth: FakeAuth;
let del: FakeDeleter;
let deps: AdminDeps;
const call = (uid: string | undefined, data: Record<string, unknown>) =>
  handleSystemAdmin(deps, uid, data);

describe('systemAdmin: trang quản trị hệ thống', () => {
  beforeEach(async () => {
    await clearDb();
    auth = new FakeAuth([
      rec('boss'),
      rec('lan'),
      rec('minh', {
        metadata: { creationTime: '2026-01-01T00:00:00Z', lastSignInTime: '2026-06-01T00:00:00Z' },
      }),
    ]);
    del = new FakeDeleter();
    deps = { db, auth, storageDeleter: del, authDeleter: del, nowMs: NOW };
    await db.doc('sysAdmins/boss').set({ note: 'chủ hệ thống' });
    await db.doc('families/F1').set({ name: 'Nhà Lan' });
    await db.doc('families/F1/members/lan').set({ name: 'Lan', level: 'admin' });
    await db.doc('families/F1/members/minh').set({ name: 'Minh', level: 'member' });
    await db.doc('users/lan').set({ familyId: 'F1' });
    await db.doc('users/minh').set({ familyId: 'F1' });
    await db.doc('clans/C1').set({ name: 'Họ Nguyễn' });
  });

  test('một ô tìm: người, nhà, họ; không dấu vẫn khớp; nhà và họ nối qua người', async () => {
    await db.doc('clans/C1/members/lan').set({ name: 'Lan', level: 'member' });
    await db.doc('users/lan').set({ familyId: 'F1', clanId: 'C1' });

    const r = await call('boss', { action: 'search', query: 'nha lan' });
    expect((r.families as Array<{ id: string }>).map((f) => f.id)).toEqual(['F1']);
    expect((r.families as Array<{ memberCount: number }>)[0].memberCount).toBe(2);
    expect(r.users).toEqual([]);

    const byClan = await call('boss', { action: 'search', query: 'nguyen' });
    expect((byClan.clans as Array<{ id: string }>).map((c) => c.id)).toEqual(['C1']);

    const person = await call('boss', { action: 'search', query: 'lan@example.com' });
    expect(person.users).toEqual([
      expect.objectContaining({ uid: 'lan', familyId: 'F1', familyName: 'Nhà Lan', clanId: 'C1', clanName: 'Họ Nguyễn' }),
    ]);

    const all = await call('boss', { action: 'search', query: '' });
    expect(all.userTotal).toBe(3);
    expect(all.familyTotal).toBe(1);
    expect(all.clanTotal).toBe(1);

    const fam = await call('boss', { action: 'getSpace', kind: 'families', id: 'F1' });
    expect(fam.related).toEqual([{ kind: 'clans', id: 'C1', name: 'Họ Nguyễn', count: 1 }]);
    expect(fam.members).toEqual(
      expect.arrayContaining([expect.objectContaining({ uid: 'lan', email: 'lan@example.com' })]),
    );
    const clan = await call('boss', { action: 'getSpace', kind: 'clans', id: 'C1' });
    expect(clan.related).toEqual([{ kind: 'families', id: 'F1', name: 'Nhà Lan', count: 1 }]);
  });

  test('người thường không làm được gì, chỉ hỏi được mình có quyền không', async () => {
    expect(await call('lan', { action: 'whoAmI' })).toEqual({ isAdmin: false });
    expect(await call('boss', { action: 'whoAmI' })).toEqual({ isAdmin: true });
    await expect(call('lan', { action: 'overview' })).rejects.toMatchObject({
      code: 'permission-denied',
    });
    await expect(call(undefined, { action: 'whoAmI' })).rejects.toMatchObject({
      code: 'unauthenticated',
    });
    await expect(call('boss', { action: 'láo' })).rejects.toMatchObject({
      code: 'invalid-argument',
    });
  });

  test('tổng quan và công tắc QR, có ghi nhật ký', async () => {
    const o = await call('boss', { action: 'overview' });
    expect(o).toMatchObject({
      users: 3,
      activeUsers7d: 2,
      disabledUsers: 0,
      families: 1,
      clans: 1,
      qrLoginOnly: true,
    });
    await call('boss', { action: 'setConfig', qrLoginOnly: false });
    expect((await db.doc('appConfig/web').get()).data()).toEqual({ qrLoginOnly: false });
    expect((await call('boss', { action: 'overview' })).qrLoginOnly).toBe(false);
    const log = (await call('boss', { action: 'auditLog' })).entries as Array<Record<string, unknown>>;
    expect(log[0]).toMatchObject({ by: 'boss', action: 'setConfig' });
  });

  test('tìm và xem tài khoản kèm nhà đang ở', async () => {
    const byName = (await call('boss', { action: 'searchUsers', query: 'lan' })).users as Array<{
      uid: string;
    }>;
    expect(byName.map((u) => u.uid)).toEqual(['lan']);
    const byEmail = (await call('boss', { action: 'searchUsers', query: 'minh@example.com' }))
      .users as Array<{ uid: string }>;
    expect(byEmail.map((u) => u.uid)).toEqual(['minh']);
    expect((await call('boss', { action: 'searchUsers', query: 'x@y.z' })).users).toEqual([]);

    const detail = await call('boss', { action: 'getUser', uid: 'lan' });
    expect(detail.family).toEqual({ id: 'F1', name: 'Nhà Lan', level: 'admin' });
    expect(detail.clan).toBeNull();
    expect(detail.sysAdmin).toBe(false);
  });

  test('khoá, mở, đăng xuất mọi máy; không tự khoá mình', async () => {
    await call('boss', { action: 'setUserDisabled', uid: 'minh', disabled: true });
    expect(auth.users.get('minh')?.disabled).toBe(true);
    expect(auth.revoked).toContain('minh');
    await call('boss', { action: 'setUserDisabled', uid: 'minh', disabled: false });
    expect(auth.users.get('minh')?.disabled).toBe(false);
    await expect(
      call('boss', { action: 'setUserDisabled', uid: 'boss', disabled: true }),
    ).rejects.toMatchObject({ code: 'failed-precondition' });
    await call('boss', { action: 'revokeSessions', uid: 'lan' });
    expect(auth.revoked).toContain('lan');
  });

  test('xoá tài khoản: rời nhà và xoá đăng nhập; quản trị duy nhất thì bị chặn', async () => {
    await call('boss', { action: 'deleteUser', uid: 'minh' });
    expect(del.deleted).toEqual(['minh']);
    expect((await db.doc('families/F1/members/minh').get()).exists).toBe(false);
    await expect(call('boss', { action: 'deleteUser', uid: 'lan' })).rejects.toMatchObject({
      code: 'failed-precondition',
    });
    expect(del.deleted).toEqual(['minh']);
    await expect(call('boss', { action: 'deleteUser', uid: 'boss' })).rejects.toMatchObject({
      code: 'failed-precondition',
    });
  });

  test('nhà/họ: danh sách, trao quyền quản trị, đặt gói', async () => {
    const list = (await call('boss', { action: 'listSpaces', kind: 'families' })).spaces;
    expect(list).toEqual([
      {
        id: 'F1',
        name: 'Nhà Lan',
        memberCount: 2,
        admins: [{ uid: 'lan', name: 'Lan', level: 'admin' }],
        plan: 'free',
        planUntil: '',
      },
    ]);

    await call('boss', { action: 'setSpaceAdmin', kind: 'families', id: 'F1', uid: 'minh' });
    expect((await db.doc('families/F1/members/minh').get()).data()?.level).toBe('admin');
    await expect(
      call('boss', { action: 'setSpaceAdmin', kind: 'families', id: 'F1', uid: 'nobody' }),
    ).rejects.toMatchObject({ code: 'not-found' });

    await call('boss', {
      action: 'setSpacePlan',
      kind: 'families',
      id: 'F1',
      plan: 'plus',
      until: '2027-12-31',
    });
    const space = await call('boss', { action: 'getSpace', kind: 'families', id: 'F1' });
    expect(space).toMatchObject({ plan: 'plus', planUntil: '2027-12-31' });
    expect((space.members as unknown[]).length).toBe(2);

    await expect(
      call('boss', { action: 'setSpacePlan', kind: 'families', id: 'F1', plan: 'vip' }),
    ).rejects.toMatchObject({ code: 'invalid-argument' });
    await expect(
      call('boss', { action: 'setSpacePlan', kind: 'clans', id: 'NOPE', plan: 'plus' }),
    ).rejects.toMatchObject({ code: 'not-found' });
    await expect(
      call('boss', { action: 'listSpaces', kind: 'users' }),
    ).rejects.toMatchObject({ code: 'invalid-argument' });
  });
});
