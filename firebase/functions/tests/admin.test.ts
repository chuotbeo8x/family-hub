import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { beforeEach, describe, expect, test } from 'vitest';
import {
  handleSystemAdmin,
  type AdminAuthApi,
  type AdminDeps,
  type AuthRecord,
} from '../src/admin';
import { searchKeys } from '../src/admin_index';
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
  async listUsers(max: number, token?: string) {
    const all = [...this.users.values()];
    const from = token ? Number(token) : 0;
    const next = from + max;
    return { users: all.slice(from, next), pageToken: next < all.length ? String(next) : undefined };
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

/** Dựng lại chỉ mục như nút trong trang quản trị: gọi từng đợt tới khi xong. */
async function rebuild(): Promise<number> {
  let stage = 'users';
  let cursor = '';
  for (let i = 0; i < 100; i++) {
    const r = await call('boss', { action: 'rebuildIndex', stage, cursor });
    if (r.done) return i + 1;
    stage = r.stage as string;
    cursor = r.cursor as string;
  }
  throw new Error('không xong');
}

type Page = { items: Array<Record<string, unknown>>; total: number; next: string | null };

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

  test('khoá tìm: tiền tố từ mỗi chữ, bỏ dấu, email, mã', () => {
    const k = searchKeys('Nguyễn Văn An', 'van.an@Example.com', 'AbC9');
    for (const x of ['n', 'nguyen van a', 'van a', 'an', 'van.an@', 'an@ex'.slice(0, 2), 'abc9']) {
      expect(k).toContain(x);
    }
    expect(k).not.toContain('Nguyễn');
  });

  test('một ô tìm: người, nhà, họ; không dấu vẫn khớp; nhà và họ nối qua người', async () => {
    await db.doc('clans/C1/members/lan').set({ name: 'Lan', level: 'member' });
    await db.doc('users/lan').set({ familyId: 'F1', clanId: 'C1' });
    await rebuild();

    const r = await call('boss', { action: 'search', query: 'nha lan' });
    const fams = r.families as Page;
    expect(fams.items.map((f) => f.id)).toEqual(['F1']);
    expect(fams.items[0].memberCount).toBe(2);
    expect((r.users as Page).items).toEqual([]);

    const byClan = await call('boss', { action: 'search', query: 'nguyen' });
    expect((byClan.clans as Page).items.map((c) => c.id)).toEqual(['C1']);

    const person = await call('boss', { action: 'search', query: 'LAN@example.com' });
    expect((person.users as Page).items).toEqual([
      expect.objectContaining({
        uid: 'lan',
        familyId: 'F1',
        familyName: 'Nhà Lan',
        clanId: 'C1',
        clanName: 'Họ Nguyễn',
      }),
    ]);

    const all = await call('boss', { action: 'search', query: '' });
    expect((all.users as Page).total).toBe(3);
    expect((all.families as Page).total).toBe(1);
    expect((all.clans as Page).total).toBe(1);

    const fam = await call('boss', { action: 'getSpace', kind: 'families', id: 'F1' });
    expect(fam.related).toEqual([{ kind: 'clans', id: 'C1', name: 'Họ Nguyễn', count: 1 }]);
    expect(fam).toMatchObject({ memberCount: 2, adminCount: 1, relatedCapped: false });
    const clan = await call('boss', { action: 'getSpace', kind: 'clans', id: 'C1' });
    expect(clan.related).toEqual([{ kind: 'families', id: 'F1', name: 'Nhà Lan', count: 1 }]);

    const mem = (await call('boss', { action: 'spaceMembers', kind: 'families', id: 'F1' })) as Page;
    expect(mem.total).toBe(2);
    expect(mem.items).toEqual(
      expect.arrayContaining([expect.objectContaining({ uid: 'lan', email: 'lan@example.com' })]),
    );
  });

  test('phân trang: mỗi trang 25, có con trỏ trang sau, tổng số đúng', async () => {
    for (let i = 0; i < 40; i++) {
      const id = `u${String(i).padStart(2, '0')}`;
      auth.users.set(
        id,
        rec(id, {
          displayName: `Người ${i}`,
          metadata: { lastRefreshTime: new Date(NOW - i * 60000).toISOString() },
        }),
      );
      await db.doc(`families/F1/members/${id}`).set({ name: `Người ${i}`, level: 'member' });
    }
    await rebuild();

    const p1 = (await call('boss', { action: 'search', type: 'users', query: 'nguoi' })) as Page;
    expect(p1.items).toHaveLength(25);
    expect(p1.total).toBe(40);
    expect(p1.items[0].uid).toBe('u00');
    expect(p1.next).not.toBeNull();
    const p2 = (await call('boss', {
      action: 'search',
      type: 'users',
      query: 'nguoi',
      cursor: p1.next,
    })) as Page;
    expect(p2.items).toHaveLength(15);
    expect(p2.next).toBeNull();
    const seen = new Set([...p1.items, ...p2.items].map((u) => u.uid));
    expect(seen.size).toBe(40);

    const m1 = (await call('boss', { action: 'spaceMembers', kind: 'families', id: 'F1' })) as Page;
    expect(m1.items).toHaveLength(25);
    expect(m1.total).toBe(42);
    const m2 = (await call('boss', {
      action: 'spaceMembers',
      kind: 'families',
      id: 'F1',
      cursor: m1.next,
    })) as Page;
    expect(m2.items).toHaveLength(17);
    expect(m2.next).toBeNull();

    await expect(
      call('boss', { action: 'search', type: 'users', cursor: 'rác' }),
    ).rejects.toMatchObject({ code: 'invalid-argument' });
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

  test('tổng quan chỉ đếm trên chỉ mục; công tắc QR có ghi nhật ký', async () => {
    expect((await call('boss', { action: 'overview' })).indexStale).toBe(true);
    await rebuild();
    const o = await call('boss', { action: 'overview' });
    expect(o).toMatchObject({
      users: 3,
      activeUsers7d: 2,
      disabledUsers: 0,
      families: 1,
      clans: 1,
      spacesWithoutAdmin: 1, // họ C1 chưa có ai
      indexStale: false,
    });
    expect((await call('boss', { action: 'getConfig' })).qrLoginOnly).toBe(true);
    // Nhật ký xếp theo giờ: cho lần đổi cấu hình muộn hơn lần dựng chỉ mục, không thì hai dòng trùng giờ xếp ngẫu nhiên.
    deps.nowMs = NOW + 1000;
    await call('boss', { action: 'setConfig', qrLoginOnly: false });
    expect((await db.doc('appConfig/web').get()).data()).toEqual({ qrLoginOnly: false });
    expect((await call('boss', { action: 'getConfig' })).qrLoginOnly).toBe(false);
    const log = (await call('boss', { action: 'auditLog' })) as Page;
    // Hai mục nhật ký cùng giờ NOW nên thứ tự giữa chúng do id ngẫu nhiên quyết định;
    // chỉ kiểm có mục đổi cấu hình, không kiểm nó đứng đầu.
    expect(log.items).toContainEqual(
      expect.objectContaining({ by: 'boss', action: 'setConfig' }),
    );
    expect(log.total).toBe(2); // dựng lại chỉ mục + đổi cấu hình
  });

  test('số bản tối thiểu: đọc, lưu có nhật ký, từ chối số sai, người thường không sửa được', async () => {
    expect(await call('boss', { action: 'getVersionPolicy' })).toEqual({
      minBuild: { android: 0, web: 0 },
    });
    await call('boss', { action: 'setVersionPolicy', minBuild: { android: 7, web: 6 } });
    expect((await db.doc('appConfig/version').get()).data()).toEqual({
      minBuild: { android: 7, web: 6 },
      updatedAtMs: NOW,
      updatedBy: 'boss',
    });
    expect(await call('boss', { action: 'getVersionPolicy' })).toEqual({
      minBuild: { android: 7, web: 6 },
    });
    const log = (await call('boss', { action: 'auditLog' })) as Page;
    expect(log.items).toContainEqual(
      expect.objectContaining({ by: 'boss', action: 'setVersionPolicy' }),
    );

    for (const bad of [
      undefined,
      { android: 7 },
      { android: -1, web: 0 },
      { android: 1.5, web: 0 },
      { android: '7', web: 0 },
      { android: 3_000_000_000, web: 0 },
    ]) {
      await expect(
        call('boss', { action: 'setVersionPolicy', minBuild: bad }),
      ).rejects.toMatchObject({ code: 'invalid-argument' });
    }
    await expect(
      call('lan', { action: 'setVersionPolicy', minBuild: { android: 0, web: 0 } }),
    ).rejects.toMatchObject({ code: 'permission-denied' });
    // Số sai lọt vào tài liệu (sửa tay trong Console) thì coi như 0, không chặn.
    await db.doc('appConfig/version').set({ minBuild: { android: 'x', web: -3 } });
    expect(await call('boss', { action: 'getVersionPolicy' })).toEqual({
      minBuild: { android: 0, web: 0 },
    });
  });

  test('tìm và xem tài khoản kèm nhà đang ở', async () => {
    await rebuild();
    const byName = (await call('boss', { action: 'search', type: 'users', query: 'lan' })) as Page;
    expect(byName.items.map((u) => u.uid)).toEqual(['lan']);
    const byEmail = (await call('boss', {
      action: 'search',
      type: 'users',
      query: 'minh@example.com',
    })) as Page;
    expect(byEmail.items.map((u) => u.uid)).toEqual(['minh']);
    expect(
      ((await call('boss', { action: 'search', type: 'users', query: 'x@y.z' })) as Page).items,
    ).toEqual([]);

    const detail = await call('boss', { action: 'getUser', uid: 'lan' });
    expect(detail.family).toEqual({
      id: 'F1',
      name: 'Nhà Lan',
      level: 'admin',
      plan: 'free',
      planUntil: '',
    });
    expect(detail.clan).toBeNull();
    expect(detail.sysAdmin).toBe(false);
  });

  test('khoá, mở, đăng xuất mọi máy; không tự khoá mình', async () => {
    await call('boss', { action: 'setUserDisabled', uid: 'minh', disabled: true });
    expect(auth.users.get('minh')?.disabled).toBe(true);
    expect(auth.revoked).toContain('minh');
    const locked = (await call('boss', { action: 'search', type: 'disabled' })) as Page;
    expect(locked.items.map((u) => u.uid)).toEqual(['minh']);
    await call('boss', { action: 'setUserDisabled', uid: 'minh', disabled: false });
    expect(auth.users.get('minh')?.disabled).toBe(false);
    await expect(
      call('boss', { action: 'setUserDisabled', uid: 'boss', disabled: true }),
    ).rejects.toMatchObject({ code: 'failed-precondition' });
    await call('boss', { action: 'revokeSessions', uid: 'lan' });
    expect(auth.revoked).toContain('lan');
  });

  test('xoá tài khoản: rời nhà và xoá đăng nhập; quản trị duy nhất thì bị chặn', async () => {
    await rebuild();
    await call('boss', { action: 'deleteUser', uid: 'minh' });
    expect(del.deleted).toEqual(['minh']);
    expect((await db.doc('adminUsers/minh').get()).exists).toBe(false);
    expect((await db.doc('adminSpaces/families_F1').get()).data()?.memberCount).toBe(1);
    expect((await db.doc('families/F1/members/minh').get()).exists).toBe(false);
    await expect(call('boss', { action: 'deleteUser', uid: 'lan' })).rejects.toMatchObject({
      code: 'failed-precondition',
    });
    expect(del.deleted).toEqual(['minh']);
    await expect(call('boss', { action: 'deleteUser', uid: 'boss' })).rejects.toMatchObject({
      code: 'failed-precondition',
    });
  });

  test('nhà/họ: danh sách, chưa có quản trị, trao quyền, đặt gói', async () => {
    await rebuild();
    const list = (await call('boss', { action: 'search', type: 'families' })) as Page;
    expect(list.items).toEqual([
      {
        kind: 'families',
        id: 'F1',
        name: 'Nhà Lan',
        memberCount: 2,
        adminCount: 1,
        plan: 'free',
        planUntil: '',
      },
    ]);
    const noAdmin = (await call('boss', { action: 'search', type: 'noAdmin' })) as Page;
    expect(noAdmin.items.map((x) => x.id)).toEqual(['C1']);

    await call('boss', { action: 'setSpaceAdmin', kind: 'families', id: 'F1', uid: 'minh' });
    expect((await db.doc('families/F1/members/minh').get()).data()?.level).toBe('admin');
    expect((await db.doc('adminSpaces/families_F1').get()).data()?.adminCount).toBe(2);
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
    expect(space).toMatchObject({ plan: 'plus', planUntil: '2027-12-31', memberCount: 2 });
    const again = (await call('boss', { action: 'search', type: 'families', query: 'lan' })) as Page;
    expect(again.items[0]).toMatchObject({ plan: 'plus', planUntil: '2027-12-31' });

    await expect(
      call('boss', { action: 'setSpacePlan', kind: 'families', id: 'F1', plan: 'vip' }),
    ).rejects.toMatchObject({ code: 'invalid-argument' });
    await expect(
      call('boss', { action: 'setSpacePlan', kind: 'clans', id: 'NOPE', plan: 'plus' }),
    ).rejects.toMatchObject({ code: 'not-found' });
    await expect(call('boss', { action: 'search', type: 'láo' })).rejects.toMatchObject({
      code: 'invalid-argument',
    });
  });
  test('getLimits / setLimits: đọc và chỉnh con số giới hạn miễn phí', async () => {
    const first = await call('boss', { action: 'getLimits' });
    expect(first.limits).toEqual(first.defaults);
    const limits = first.limits as Record<string, Record<string, number>>;

    const next = {
      ...limits,
      free: { ...limits.free, familyMembers: 10 },
      account: { ...limits.account, vaultDocs: -1 },
    };
    await call('boss', { action: 'setLimits', limits: next });
    const saved = (await db.doc('appConfig/limits').get()).data();
    expect(saved).toMatchObject({ free: { familyMembers: 10 }, account: { vaultDocs: -1 } });
    expect(saved?.updatedBy).toBe('boss');
    const again = await call('boss', { action: 'getLimits' });
    expect(again.limits).toEqual(next);
    const log = await db.collection('adminAudit').where('action', '==', 'setLimits').get();
    expect(log.size).toBe(1);

    for (const bad of [1.5, -2, '8', 10_000_001]) {
      await expect(
        call('boss', {
          action: 'setLimits',
          limits: { ...next, free: { ...next.free, clanPersons: bad } },
        }),
      ).rejects.toMatchObject({ code: 'invalid-argument' });
    }
    const { familyMembers: _drop, ...missing } = next.free;
    await expect(
      call('boss', { action: 'setLimits', limits: { ...next, free: missing } }),
    ).rejects.toMatchObject({ code: 'invalid-argument' });
    await expect(call('lan', { action: 'setLimits', limits: next })).rejects.toMatchObject({
      code: 'permission-denied',
    });
  });

  test('setUserPlan: nâng gói tài khoản tự lan sang các Nhà/Họ mà tài khoản làm quản trị (không nâng nơi chỉ là thành viên)', async () => {
    // lan là admin của F1 và F2, nhưng chỉ là member của C1.
    await db.doc('families/F2').set({ name: 'Nhà Phụ' });
    await db.doc('families/F2/members/lan').set({ level: 'admin' });
    await db.doc('clans/C1/members/lan').set({ level: 'member' });
    await db.doc('users/lan').set({ familyId: 'F1', familyIds: ['F1', 'F2'], clanId: 'C1' });

    await call('boss', {
      action: 'setUserPlan',
      uid: 'lan',
      plan: 'plus',
      until: '2027-06-30',
    });

    // userPlans/lan và adminUsers/lan đều cập nhật.
    expect((await db.doc('userPlans/lan').get()).data()).toMatchObject({
      plan: 'plus',
      until: '2027-06-30',
    });
    expect((await db.doc('adminUsers/lan').get()).data()).toMatchObject({
      plan: 'plus',
      planUntil: '2027-06-30',
    });

    // F1 và F2 (lan là admin) tự ăn theo plus; C1 (lan chỉ là member) vẫn free.
    expect((await db.doc('spacePlans/families_F1').get()).data()).toMatchObject({
      plan: 'plus',
      until: '2027-06-30',
      source: 'account',
      ownerUid: 'lan',
    });
    expect((await db.doc('spacePlans/families_F2').get()).data()).toMatchObject({
      plan: 'plus',
      until: '2027-06-30',
      source: 'account',
      ownerUid: 'lan',
    });
    expect((await db.doc('spacePlans/clans_C1').get()).exists).toBe(false);

    // Trao quyền admin C1 cho lan -> C1 tự hưởng plus ngay.
    await call('boss', { action: 'setSpaceAdmin', kind: 'clans', id: 'C1', uid: 'lan' });
    expect((await db.doc('spacePlans/clans_C1').get()).data()).toMatchObject({
      plan: 'plus',
      source: 'account',
      ownerUid: 'lan',
    });

    // getUser trả về đủ plan và cả 2 nhà trong families.
    const detail = await call('boss', { action: 'getUser', uid: 'lan' });
    expect(detail).toMatchObject({ plan: 'plus', planUntil: '2027-06-30' });
    expect((detail.families as Array<{ id: string }>).map((x) => x.id).sort()).toEqual(['F1', 'F2']);

    // Hạ gói lan về free -> F1, F2, C1 tự về free.
    await call('boss', { action: 'setUserPlan', uid: 'lan', plan: 'free' });
    expect((await db.doc('spacePlans/families_F1').get()).data()?.plan).toBe('free');
    expect((await db.doc('spacePlans/families_F2').get()).data()?.plan).toBe('free');
    expect((await db.doc('spacePlans/clans_C1').get()).data()?.plan).toBe('free');
  });
});
