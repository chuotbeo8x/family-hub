// Test giới hạn miễn phí (DEC-034) ở Cloud Functions, trên Firestore emulator.
import { readFileSync } from 'node:fs';
import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import functionsTest from 'firebase-functions-test';
import { afterAll, beforeEach, describe, expect, test } from 'vitest';
import { handleSystemAdmin, type AdminDeps } from '../src/admin';
import { redeemClanInvite, redeemFamilyInvite } from '../src/invites';
import {
  DEFAULT_LIMITS,
  handleClanPersonWritten,
  handleLimitsConfigChanged,
  handleSpaceCreatedOrDeleted,
  handleStorageChange,
  handleVaultDocWritten,
  mergeLimits,
  rankOf,
  syncSpacePlanFromAdmins,
  tierOf,
  trimClanPersonOverflow,
  trimVaultOverflow,
  usageTargetOf,
  vaultDocLimit,
} from '../src/limits';

const PROJECT_ID = 'demo-familyhub';
if (getApps().length === 0) initializeApp({ projectId: PROJECT_ID });
const fft = functionsTest({ projectId: PROJECT_ID });
const db = getFirestore();
const MB = 1024 * 1024;
const DAY = 86_400_000;

const callRedeemFamily = fft.wrap(redeemFamilyInvite);
const callRedeemClan = fft.wrap(redeemClanInvite);

function req<T>(data: T, uid: string) {
  return {
    data,
    auth: { uid, token: { uid, name: uid }, rawToken: 't' } as never,
    rawRequest: {} as never,
    acceptsStreaming: false,
  };
}

async function clearDb(): Promise<void> {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  if (!host) throw new Error('Thiếu FIRESTORE_EMULATOR_HOST');
  await fetch(
    `http://${host}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,
    { method: 'DELETE' },
  );
}

async function seedFamily(fid: string, members: Record<string, string>): Promise<void> {
  await db.doc(`families/${fid}`).set({ name: 'Nhà', createdBy: 'admin' });
  for (const [uid, level] of Object.entries(members)) {
    await db.doc(`families/${fid}/members/${uid}`).set({ personId: `p_${uid}`, name: uid, level });
  }
  await db.doc('invites/CODE').set({
    familyId: fid,
    createdBy: 'admin',
    expiresAtMs: Date.now() + DAY,
    maxUses: 50,
    uses: 0,
  });
}

async function seedClan(cid: string, count: number): Promise<void> {
  await db.doc(`clans/${cid}`).set({ name: 'Họ', createdBy: 'admin' });
  for (let i = 0; i < count; i++) {
    await db.doc(`clans/${cid}/members/m${i}`).set({ personId: `p${i}`, level: 'member' });
  }
  await db.doc('clanInvites/CODE').set({
    clanId: cid,
    createdBy: 'admin',
    expiresAtMs: Date.now() + DAY,
    maxUses: 50,
    uses: 0,
    presetLevel: 'member',
  });
}

beforeEach(async () => {
  await clearDb();
});

afterAll(() => {
  fft.cleanup();
});

describe('Số mặc định', () => {
  test('luật Firestore có đúng bộ số mặc định như DEFAULT_LIMITS', () => {
    const rules = readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8');
    const block = rules.slice(rules.indexOf('function defaultLimits()'));
    for (const [tier, values] of Object.entries(DEFAULT_LIMITS)) {
      const tierBlock = block.slice(block.indexOf(`'${tier}': {`));
      const body = tierBlock.slice(0, tierBlock.indexOf('}'));
      for (const [key, value] of Object.entries(values as Record<string, number>)) {
        expect(body, `${tier}.${key}`).toContain(`'${key}': ${value}`);
      }
    }
  });

  test('luật Storage có đúng trần mặc định ảnh nhà và Két', () => {
    const rules = readFileSync(new URL('../../storage.rules', import.meta.url), 'utf8');
    expect(rules).toContain(`return ${DEFAULT_LIMITS.free.familyStorageMb} * 1024 * 1024;`);
    expect(rules).toContain(`return ${DEFAULT_LIMITS.account.vaultStorageMb} * 1024 * 1024;`);
  });

  test('cấu hình thiếu hoặc sai kiểu thì lấy số mặc định', () => {
    const l = mergeLimits({ free: { familyMembers: 12, clanMembers: 'nhiều' }, account: null });
    expect(l.free.familyMembers).toBe(12);
    expect(l.free.clanMembers).toBe(30);
    expect(l.account).toEqual(DEFAULT_LIMITS.account);
  });

  test('gói: plus còn hạn hoặc không hạn; hết hạn hoặc lạ là miễn phí', () => {
    const now = Date.now();
    expect(tierOf({ plan: 'plus', untilMs: 0 }, now)).toBe('plus');
    expect(tierOf({ plan: 'plus', untilMs: now + 1 }, now)).toBe('plus');
    expect(tierOf({ plan: 'plus', untilMs: now }, now)).toBe('free');
    expect(tierOf({ plan: 'gold' }, now)).toBe('free');
    expect(tierOf(undefined, now)).toBe('free');
  });
});

describe('Số người dùng trong nhà / họ', () => {
  test('nhà đủ 8 người thì người thứ 9 bị chặn; máy ông bà không tính', async () => {
    const members: Record<string, string> = { admin: 'admin', g1: 'senior', g2: 'senior' };
    for (let i = 0; i < 6; i++) members[`m${i}`] = 'member';
    await seedFamily('F1', members);
    // 7 người dùng + 2 máy ông bà: người thứ 8 vào được.
    const ok = await callRedeemFamily(req({ code: 'CODE' }, 'u8'));
    expect(ok.status).toBe('joined');

    const err = await callRedeemFamily(req({ code: 'CODE' }, 'u9')).catch((e) => e);
    expect(err.code).toBe('failed-precondition');
    expect(err.message).toContain('Nhà đã đủ 8 người');
    expect(err.details).toEqual({ reason: 'limit', key: 'familyMembers', limit: 8 });
    expect((await db.doc('families/F1/members/u9').get()).exists).toBe(false);
    expect((await db.doc('invites/CODE').get()).data()?.uses).toBe(1);
  });

  test('nhà có gói Gia đình thì không giới hạn; số trong appConfig/limits được dùng', async () => {
    const members: Record<string, string> = { admin: 'admin' };
    for (let i = 0; i < 7; i++) members[`m${i}`] = 'member';
    await seedFamily('F1', members);
    await db.doc('spacePlans/families_F1').set({ plan: 'plus', untilMs: 0 });
    expect((await callRedeemFamily(req({ code: 'CODE' }, 'u9'))).status).toBe('joined');

    await db.doc('spacePlans/families_F1').delete();
    await db.doc('appConfig/limits').set({ free: { familyMembers: 20 } });
    expect((await callRedeemFamily(req({ code: 'CODE' }, 'u10'))).status).toBe('joined');
  });

  test('người đã ở trong nhà dùng lại mã vẫn được khi nhà đã đủ', async () => {
    const members: Record<string, string> = { admin: 'admin' };
    for (let i = 0; i < 7; i++) members[`m${i}`] = 'member';
    await seedFamily('F1', members);
    expect((await callRedeemFamily(req({ code: 'CODE' }, 'm3'))).status).toBe('alreadyMember');
  });

  test('họ đủ 30 người dùng thì người thứ 31 bị chặn', async () => {
    await seedClan('C1', 30);
    const err = await callRedeemClan(req({ code: 'CODE' }, 'u31')).catch((e) => e);
    expect(err.code).toBe('failed-precondition');
    expect(err.message).toContain('Dòng họ đã đủ 30 thành viên');
    expect((await db.doc('clans/C1/members/u31').get()).exists).toBe(false);
  });

  test('họ 29 người: người thứ 30 vào được', async () => {
    await seedClan('C1', 29);
    expect((await callRedeemClan(req({ code: 'CODE' }, 'u30'))).status).toBe('joined');
  });
});

describe('Số nhà / họ đã tạo', () => {
  test('đếm số nhà đã tạo; nhà lọt quá số (tạo dồn) bị xoá cùng con trỏ', async () => {
    for (const id of ['A', 'B']) {
      await db.doc(`families/${id}`).set({ createdBy: 'u1' });
      await handleSpaceCreatedOrDeleted({ db, kind: 'families', id, before: undefined, after: { createdBy: 'u1' } });
    }
    expect((await db.doc('userUsage/u1').get()).data()?.familiesCreated).toBe(2);

    await db.doc('families/C').set({ createdBy: 'u1' });
    await db.doc('families/C/members/u1').set({ level: 'admin' });
    await db.doc('users/u1').set({ familyId: 'C' });
    const r = await handleSpaceCreatedOrDeleted({ db, kind: 'families', id: 'C', before: undefined, after: { createdBy: 'u1' } });
    expect(r.removed).toBe(true);
    expect((await db.doc('families/C').get()).exists).toBe(false);
    expect((await db.doc('families/C/members/u1').get()).exists).toBe(false);
    expect((await db.doc('users/u1').get()).data()?.familyId).toBeUndefined();
    expect((await db.doc('userUsage/u1').get()).data()?.familiesCreated).toBe(2);
  });

  test('xoá nhà thì số giảm; quản trị hệ thống không bị xoá nhà', async () => {
    await db.doc('sysAdmins/boss').set({});
    for (const id of ['A', 'B', 'C']) {
      await db.doc(`families/${id}`).set({ createdBy: 'boss' });
      const r = await handleSpaceCreatedOrDeleted({ db, kind: 'families', id, before: undefined, after: { createdBy: 'boss' } });
      expect(r.removed).toBe(false);
    }
    await db.doc('families/C').delete();
    await handleSpaceCreatedOrDeleted({ db, kind: 'families', id: 'C', before: { createdBy: 'boss' }, after: undefined });
    expect((await db.doc('userUsage/boss').get()).data()?.familiesCreated).toBe(2);
  });

  test('tạo dồn 3 nhà cùng lúc khi được 2: chỉ xoá nhà tạo sau cùng', async () => {
    for (const id of ['A', 'B', 'C']) await db.doc(`families/${id}`).set({ createdBy: 'u1' });
    const results = await Promise.all(
      ['C', 'A', 'B'].map((id) =>
        handleSpaceCreatedOrDeleted({ db, kind: 'families', id, before: undefined, after: { createdBy: 'u1' } }),
      ),
    );
    expect(results.map((r) => r.removed)).toEqual([true, false, false]);
    expect((await db.doc('families/A').get()).exists).toBe(true);
    expect((await db.doc('families/B').get()).exists).toBe(true);
    expect((await db.doc('families/C').get()).exists).toBe(false);
  });

  test('họ thứ 2 lọt quá số bị xoá', async () => {
    await db.doc('clans/A').set({ createdBy: 'u1' });
    await db.doc('clans/B').set({ createdBy: 'u1' });
    const r = await handleSpaceCreatedOrDeleted({ db, kind: 'clans', id: 'B', before: undefined, after: { createdBy: 'u1' } });
    expect(r.removed).toBe(true);
    expect((await db.doc('clans/A').get()).exists).toBe(true);
  });
});

describe('Đếm Két và gia phả họ', () => {
  test('Két chỉ đếm giấy tờ chưa xoá mềm (thiếu trường deleted = còn dùng)', async () => {
    await db.doc('users/u1/vaultDocs/a').set({ deleted: false });
    await db.doc('users/u1/vaultDocs/b').set({ deleted: false });
    await db.doc('users/u1/vaultDocs/c').set({ deleted: true });
    await db.doc('users/u1/vaultDocs/d').set({ version: 2 });
    await handleVaultDocWritten(db, 'u1');
    expect((await db.doc('userUsage/u1').get()).data()?.vaultDocs).toBe(3);
  });

  test('tài khoản đã xoá: trigger chạy sau không tạo lại dòng đếm rỗng hay số âm', async () => {
    // Xoá tài khoản đã dọn userUsage/u_gone; giấy tờ Két và ảnh xoá sau đó.
    await handleVaultDocWritten(db, 'u_gone');
    await handleStorageChange({ db, eventId: 'gone1', path: 'users/u_gone/vault/a.jpg', size: 5 * MB, sign: -1 });
    expect((await db.doc('userUsage/u_gone').get()).exists).toBe(false);

    // Tài khoản còn dùng thì vẫn ghi số như cũ.
    await db.doc('userUsage/u_live').set({ vaultBytes: 10 * MB, vaultDocs: 1 });
    await handleVaultDocWritten(db, 'u_live');
    await handleStorageChange({ db, eventId: 'live1', path: 'users/u_live/vault/a.jpg', size: 4 * MB, sign: -1 });
    const live = (await db.doc('userUsage/u_live').get()).data();
    expect(live?.vaultDocs).toBe(0);
    expect(live?.vaultBytes).toBe(6 * MB);
  });

  test('gia phả họ: đếm lại số người, sự kiện gửi lặp không làm lệch', async () => {
    await db.doc('clans/C1/clanPersons/p1').set({});
    await db.doc('clans/C1/clanPersons/p2').set({});
    await handleClanPersonWritten(db, 'C1', false, true);
    await handleClanPersonWritten(db, 'C1', false, true);
    await handleClanPersonWritten(db, 'C1', false, true);
    expect((await db.doc('spaceUsage/clans_C1').get()).data()?.persons).toBe(2);
    await db.doc('clans/C1/clanPersons/p2').delete();
    await handleClanPersonWritten(db, 'C1', true, false);
    await handleClanPersonWritten(db, 'C1', true, false);
    expect((await db.doc('spaceUsage/clans_C1').get()).data()?.persons).toBe(1);
  });
});

describe('Dọn phần lọt quá số khi ghi dồn (B-003)', () => {
  test('xếp hạng theo thời điểm rồi theo mã', () => {
    const items = [
      { id: 'b', at: 5 },
      { id: 'a', at: 5 },
      { id: 'c', at: 1 },
    ];
    expect(rankOf(items, 'c')).toBe(0);
    expect(rankOf(items, 'a')).toBe(1);
    expect(rankOf(items, 'b')).toBe(2);
    expect(rankOf(items, 'x')).toBe(-1);
  });

  test('gia phả họ: thêm dồn quá số thì chỉ xoá người thêm sau cùng, có ghi sổ xoá', async () => {
    await db.doc('appConfig/limits').set({ free: { clanPersons: 3 } });
    for (const pid of ['p1', 'p2', 'p3', 'p4', 'p5']) {
      await db.doc(`clans/C1/clanPersons/${pid}`).set({ fullName: pid });
    }
    const results = await Promise.all(
      ['p5', 'p1', 'p4', 'p2', 'p3'].map((pid) => trimClanPersonOverflow(db, 'C1', pid)),
    );
    expect(results.map((r) => r.removed)).toEqual([true, false, true, false, false]);
    const left = (await db.collection('clans/C1/clanPersons').get()).docs.map((d) => d.id).sort();
    expect(left).toEqual(['p1', 'p2', 'p3']);
    const log = await db.doc('clans/C1/syncDeletes/clanPersons~p5').get();
    expect(log.data()).toMatchObject({ coll: 'clanPersons', docId: 'p5', _by: 'cloud_function' });
    expect((await db.doc('clans/C1/syncDeletes/clanPersons~p4').get()).exists).toBe(true);
  });

  test('gia phả họ: đủ số thì không xoá; họ có gói Dòng họ thì không giới hạn', async () => {
    await db.doc('appConfig/limits').set({ free: { clanPersons: 2 } });
    await db.doc('clans/C1/clanPersons/p1').set({});
    await db.doc('clans/C1/clanPersons/p2').set({});
    expect((await trimClanPersonOverflow(db, 'C1', 'p2')).removed).toBe(false);
    await db.doc('spacePlans/clans_C1').set({ plan: 'plus', untilMs: 0 });
    await db.doc('clans/C1/clanPersons/p3').set({});
    expect((await trimClanPersonOverflow(db, 'C1', 'p3')).removed).toBe(false);
    expect((await db.doc('clans/C1/clanPersons/p3').get()).exists).toBe(true);
  });

  test('Két: ghi dồn quá số thì giấy ghi sau cùng bị đánh dấu xoá và xoá tệp', async () => {
    await db.doc('appConfig/limits').set({ account: { vaultDocs: 2 } });
    await db.doc('users/u1/vaultDocs/old').set({ deleted: true });
    for (const id of ['a', 'b', 'c']) {
      await db.doc(`users/u1/vaultDocs/${id}`).set({ version: 2, deleted: false, envelopeCipherBase64: 'x' });
    }
    const removedPrefixes: string[] = [];
    const removePrefix = async (prefix: string) => {
      removedPrefixes.push(prefix);
    };
    const results = await Promise.all(
      ['c', 'a', 'b'].map((docId) => trimVaultOverflow({ db, uid: 'u1', docId, removePrefix })),
    );
    expect(results.map((r) => r.removed)).toEqual([true, false, false]);
    const c = (await db.doc('users/u1/vaultDocs/c').get()).data();
    expect(c).toMatchObject({ id: 'c', version: 2, deleted: true, _by: 'cloud_function' });
    expect(c?.envelopeCipherBase64).toBeUndefined();
    expect((await db.doc('users/u1/vaultDocs/a').get()).data()?.deleted).toBe(false);
    expect(removedPrefixes).toEqual(['users/u1/vault/c/']);
  });

  test('Két: quản trị hệ thống và nhà có gói Gia đình thì không giới hạn', async () => {
    await db.doc('appConfig/limits').set({ account: { vaultDocs: 1 } });
    const removePrefix = async () => {
      throw new Error('không được xoá');
    };
    await db.doc('sysAdmins/boss').set({});
    await db.doc('users/boss/vaultDocs/a').set({ deleted: false });
    await db.doc('users/boss/vaultDocs/b').set({ deleted: false });
    expect((await trimVaultOverflow({ db, uid: 'boss', docId: 'b', removePrefix })).removed).toBe(false);

    await db.doc('families/F1/members/u2').set({ personId: 'p_u2', level: 'member' });
    await db.doc('users/u2').set({ familyId: 'F1' });
    await db.doc('spacePlans/families_F1').set({ plan: 'plus', untilMs: 0 });
    await db.doc('users/u2/vaultDocs/a').set({ deleted: false });
    await db.doc('users/u2/vaultDocs/b').set({ deleted: false });
    expect((await trimVaultOverflow({ db, uid: 'u2', docId: 'b', removePrefix })).removed).toBe(false);
  });
});

describe('Dung lượng Storage', () => {
  test('nhận đúng nhà/họ/Két từ đường dẫn tệp', () => {
    expect(usageTargetOf('families/F1/media/avatars/p/a.jpg')).toEqual({ doc: 'spaceUsage/families_F1', field: 'storageBytes' });
    expect(usageTargetOf('clans/C1/media/fund/r/a.jpg')).toEqual({ doc: 'spaceUsage/clans_C1', field: 'storageBytes' });
    expect(usageTargetOf('users/u1/vault/d/p.enc')).toEqual({ doc: 'userUsage/u1', field: 'vaultBytes' });
    expect(usageTargetOf('other/x.jpg')).toBeNull();
  });

  test('cộng, trừ và ghi trần theo gói; tệp làm vượt trần bị xoá', async () => {
    const removed: string[] = [];
    const remove = async (p: string) => {
      removed.push(p);
    };
    const path = 'clans/C1/media/genealogy/p/a.jpg';
    let r = await handleStorageChange({ db, eventId: 'ev1', path, size: 1000 * MB, sign: 1, remove });
    expect(r.removed).toBe(false);
    let usage = (await db.doc('spaceUsage/clans_C1').get()).data();
    expect(usage).toMatchObject({ storageBytes: 1000 * MB, storageLimitBytes: 1024 * MB });

    r = await handleStorageChange({ db, eventId: 'ev2', path: 'clans/C1/media/genealogy/p/b.jpg', size: 30 * MB, sign: 1, remove });
    expect(r.removed).toBe(true);
    expect(removed).toEqual(['clans/C1/media/genealogy/p/b.jpg']);
    // Storage báo xoá tệp đó: số trở lại như cũ.
    await handleStorageChange({ db, eventId: 'ev3', path: 'clans/C1/media/genealogy/p/b.jpg', size: 30 * MB, sign: -1, remove });
    usage = (await db.doc('spaceUsage/clans_C1').get()).data();
    expect(usage?.storageBytes).toBe(1000 * MB);

    await db.doc('spacePlans/clans_C1').set({ plan: 'plus', untilMs: 0 });
    r = await handleStorageChange({ db, eventId: 'ev4', path: 'clans/C1/media/genealogy/p/b.jpg', size: 30 * MB, sign: 1, remove });
    expect(r.removed).toBe(false);
    expect((await db.doc('spaceUsage/clans_C1').get()).data()?.storageLimitBytes).toBe(51200 * MB);
  });

  test('sự kiện Storage gửi lặp chỉ tính một lần', async () => {
    const path = 'families/F1/media/avatars/p/a.jpg';
    await handleStorageChange({ db, eventId: 'same', path, size: 5 * MB, sign: 1, remove: async () => {} });
    await handleStorageChange({ db, eventId: 'same', path, size: 5 * MB, sign: 1, remove: async () => {} });
    expect((await db.doc('spaceUsage/families_F1').get()).data()?.storageBytes).toBe(5 * MB);
  });

  test('Két: quản trị hệ thống không giới hạn', async () => {
    await db.doc('sysAdmins/boss').set({});
    const r = await handleStorageChange({ db, eventId: 'ev5', path: 'users/boss/vault/d/p.enc', size: 500 * MB, sign: 1, remove: async () => {} });
    expect(r.removed).toBe(false);
    expect((await db.doc('userUsage/boss').get()).data()).toMatchObject({ vaultBytes: 500 * MB, vaultLimitBytes: -1 });
  });

  test('đổi cấu hình thì ghi lại trần cho mọi nhà/họ/tài khoản đã có số', async () => {
    await db.doc('spaceUsage/families_F1').set({ storageBytes: 1 });
    await db.doc('userUsage/u1').set({ vaultDocs: 1 });
    await db.doc('appConfig/limits').set({ free: { familyStorageMb: 800 }, account: { vaultStorageMb: 50 } });
    expect(await handleLimitsConfigChanged(db)).toBe(2);
    expect((await db.doc('spaceUsage/families_F1').get()).data()?.storageLimitBytes).toBe(800 * MB);
    expect((await db.doc('userUsage/u1').get()).data()?.vaultLimitBytes).toBe(50 * MB);
  });
});

describe('Trang quản trị', () => {
  function deps(sizes: Record<string, number> = {}): AdminDeps {
    return {
      db,
      auth: {} as never,
      storageDeleter: { deletePrefix: async () => {} },
      authDeleter: { deleteUser: async () => {} },
      bucket: { sumBytes: async (prefix) => sizes[prefix] ?? 0 },
      nowMs: Date.parse('2026-12-09T00:00:00Z'),
    };
  }

  test('bật gói có hạn thì ghi untilMs là hết ngày đó theo giờ Việt Nam', async () => {
    await db.doc('sysAdmins/boss').set({});
    await db.doc('families/F1').set({ name: 'Nhà', createdBy: 'a' });
    await handleSystemAdmin(deps(), 'boss', { action: 'setSpacePlan', kind: 'families', id: 'F1', plan: 'plus', until: '2027-01-31' });
    const plan = (await db.doc('spacePlans/families_F1').get()).data();
    expect(plan?.untilMs).toBe(Date.parse('2027-01-31T17:00:00Z'));
    expect(tierOf(plan, Date.parse('2027-01-31T16:59:59Z'))).toBe('plus');
    expect(tierOf(plan, Date.parse('2027-01-31T17:00:00Z'))).toBe('free');
  });

  test('đếm lại số đã dùng của một nhà, một tài khoản, và tất cả', async () => {
    await db.doc('sysAdmins/boss').set({});
    await db.doc('families/F1').set({ createdBy: 'u1' });
    await db.doc('clans/C1').set({ createdBy: 'u1' });
    await db.doc('clans/C1/clanPersons/p1').set({});
    await db.doc('users/u1').set({ familyId: 'F1' });
    await db.doc('users/u1/vaultDocs/a').set({ deleted: false });
    const d = deps({ 'families/F1/media/': 7 * MB, 'users/u1/vault/': 3 * MB });

    const one = await handleSystemAdmin(d, 'boss', { action: 'recountUsage', kind: 'families', id: 'F1' });
    expect(one.usage).toEqual({ storageBytes: 7 * MB, storageLimitBytes: 500 * MB });

    const u = await handleSystemAdmin(d, 'boss', { action: 'recountUsage', uid: 'u1' });
    expect(u.usage).toEqual({ familiesCreated: 1, clansCreated: 1, vaultDocs: 1, vaultBytes: 3 * MB, vaultLimitBytes: 200 * MB });

    await db.doc('spaceUsage/clans_C1').delete();
    let step: Record<string, unknown> = { done: false, stage: 'families', cursor: '' };
    for (let i = 0; i < 10 && !step.done; i++) {
      step = await handleSystemAdmin(d, 'boss', { action: 'recountAllUsage', stage: step.stage, cursor: step.cursor });
    }
    expect(step.done).toBe(true);
    expect((await db.doc('spaceUsage/clans_C1').get()).data()).toMatchObject({ persons: 1, storageBytes: 0 });
  });

  test('người không phải quản trị hệ thống không đếm lại được', async () => {
    await expect(handleSystemAdmin(deps(), 'u1', { action: 'recountUsage', uid: 'u1' })).rejects.toMatchObject({
      code: 'permission-denied',
    });
  });
});

describe('Wave 9: bảo vệ gói, Két và đếm dung lượng', () => {
  test('syncSpacePlanFromAdmins giữ gói manual vĩnh viễn hoặc dài hạn hơn gói account của admin', async () => {
    const now = Date.parse('2026-12-09T00:00:00Z');
    await db.doc('families/F_MAN').set({ name: 'Nhà Manual', createdBy: 'u_adm' });
    await db.doc('families/F_MAN/members/u_adm').set({ level: 'admin' });
    await db.doc('userPlans/u_adm').set({
      plan: 'plus',
      until: '2027-01-01',
      untilMs: now + 20 * DAY,
    });

    // 1. Manual vĩnh viễn (untilMs: 0) thắng gói có hạn của admin.
    await db.doc('spacePlans/families_F_MAN').set({
      kind: 'families',
      spaceId: 'F_MAN',
      plan: 'plus',
      until: '',
      untilMs: 0,
      source: 'manual',
    });
    const perm = await syncSpacePlanFromAdmins(db, 'families', 'F_MAN', now);
    expect(perm).toMatchObject({ plan: 'plus', untilMs: 0, ownerUid: '' });
    expect((await db.doc('spacePlans/families_F_MAN').get()).data()?.source).toBe('manual');

    // 2. Manual hạn dài hơn vẫn thắng; nhưng nếu admin dài hơn nữa thì gói account lên thay.
    await db.doc('spacePlans/families_F_MAN').set({
      kind: 'families',
      spaceId: 'F_MAN',
      plan: 'plus',
      until: '2027-03-01',
      untilMs: now + 80 * DAY,
      source: 'manual',
    });
    const longerManual = await syncSpacePlanFromAdmins(db, 'families', 'F_MAN', now);
    expect(longerManual).toMatchObject({ plan: 'plus', untilMs: now + 80 * DAY, ownerUid: '' });

    await db.doc('userPlans/u_adm').set({
      plan: 'plus',
      until: '2028-01-01',
      untilMs: now + 365 * DAY,
    });
    const upgraded = await syncSpacePlanFromAdmins(db, 'families', 'F_MAN', now);
    expect(upgraded).toMatchObject({ plan: 'plus', ownerUid: 'u_adm', untilMs: now + 365 * DAY });
    expect((await db.doc('spacePlans/families_F_MAN').get()).data()?.source).toBe('account');
  });

  test('vaultDocLimit tôn trọng userPlans cá nhân và bỏ qua familyId cũ không còn thành viên', async () => {
    await db.doc('appConfig/limits').set({ account: { vaultDocs: 3 } });
    await db.doc('families/F_PAID').set({ name: 'Nhà Có Gói', createdBy: 'u_boss' });
    await db.doc('spacePlans/families_F_PAID').set({ plan: 'plus', untilMs: 0 });

    // Stale familyId -> không còn là member F_PAID -> vẫn chịu giới hạn 3.
    await db.doc('users/u_stale').set({ familyId: 'F_PAID' });
    expect(await vaultDocLimit(db, 'u_stale')).toBe(3);

    // Gói userPlans cá nhân -> không giới hạn (-1) dù không vào nhà nào.
    await db.doc('userPlans/u_plus').set({ plan: 'plus', untilMs: 0 });
    expect(await vaultDocLimit(db, 'u_plus')).toBe(-1);
  });

  test('handleClanPersonWritten không tạo lại spaceUsage cho họ đã bị xoá', async () => {
    await handleClanPersonWritten(db, 'C_GONE', true, false);
    expect((await db.doc('spaceUsage/clans_C_GONE').get()).exists).toBe(false);
  });

  test('handleStorageChange không ghi số âm khi trừ quá số đang có', async () => {
    const path = 'families/F_CLAMP/media/avatars/p1/a.jpg';
    await db.doc('spaceUsage/families_F_CLAMP').set({ storageBytes: 100 });
    await handleStorageChange({
      db,
      eventId: 'ev_clamp_neg',
      path,
      size: 500,
      sign: -1,
    });
    expect((await db.doc('spaceUsage/families_F_CLAMP').get()).data()?.storageBytes).toBe(0);
  });
});
