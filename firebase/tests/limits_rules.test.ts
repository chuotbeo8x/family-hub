// Test giới hạn miễn phí (DEC-034) ở luật Firestore và Storage, trên emulator.
// Số đã dùng (spaceUsage, userUsage) do Cloud Function ghi; ở đây ghi tay để thử luật.
import { readFileSync } from 'node:fs';
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  deleteDoc,
  doc,
  getDoc,
  setDoc,
  updateDoc,
  writeBatch,
  type Firestore,
} from 'firebase/firestore';
import { ref, uploadBytes, type FirebaseStorage } from 'firebase/storage';
import { clanMemberDoc, familyMemberDoc, stamp } from './helpers.js';

const MB = 1024 * 1024;
const IMG = new Uint8Array(1024);
const IMG_META = { contentType: 'image/jpeg' };
const VAULT_META = { contentType: 'application/octet-stream' };

let env: RulesTestEnvironment;

const db = (uid: string): Firestore =>
  env.authenticatedContext(uid).firestore() as unknown as Firestore;
const storage = (uid: string): FirebaseStorage =>
  env.authenticatedContext(uid).storage() as unknown as FirebaseStorage;

/** Ghi thẳng (bỏ qua luật), như Cloud Function hoặc Firebase Console. */
const seed = (path: string, data: Record<string, unknown>) =>
  env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore() as unknown as Firestore, path), data);
  });

/// Lô ghi khi tạo nhà / họ, giống app.
const createFamily = (uid: string, fid: string) => {
  const f = db(uid);
  const b = writeBatch(f);
  b.set(doc(f, `families/${fid}`), { name: 'Nhà', createdBy: uid, createdAt: 'x', ...stamp() });
  b.set(doc(f, `families/${fid}/members/${uid}`), { ...familyMemberDoc('admin', `p_${uid}`), ...stamp() });
  return b.commit();
};

const createClan = (uid: string, cid: string) => {
  const f = db(uid);
  const b = writeBatch(f);
  b.set(doc(f, `clans/${cid}`), { name: 'Họ', createdBy: uid, createdAt: 'x', ...stamp() });
  b.set(doc(f, `clans/${cid}/members/${uid}`), {
    ...clanMemberDoc('admin', { personId: `p_${uid}` }),
    ...stamp(),
  });
  return b.commit();
};

const vaultDoc = (id: string, deleted = false) => ({
  id,
  version: 2,
  updatedAtIso: '2026-12-09T00:00:00.000Z',
  deleted,
  ...(deleted
    ? {}
    : {
        envelopeIvBase64: 'AAAA',
        envelopeCipherBase64: 'BBBB',
        envelopeTagBase64: 'CCCC',
      }),
  ...stamp(),
});

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-familyhub',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
    storage: { rules: readFileSync(new URL('../storage.rules', import.meta.url), 'utf8') },
  });
});

afterAll(async () => {
  await env?.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await seed('families/F1', { name: 'Nhà 1', createdBy: 'admin', createdAt: 'x' });
  await seed('families/F1/members/admin', familyMemberDoc('admin', 'p_admin'));
  await seed('clans/C1', { name: 'Họ 1', createdBy: 'cadmin', createdAt: 'x' });
  await seed('clans/C1/members/cadmin', clanMemberDoc('admin', { personId: 'p_cadmin' }));
  await seed('clans/C1/members/viewer', clanMemberDoc('viewer', { personId: 'p_viewer' }));
});

describe('Số nhà / họ một tài khoản được tạo', () => {
  it('tạo được nhà thứ 2, bị chặn nhà thứ 3', async () => {
    await seed('userUsage/u1', { familiesCreated: 1 });
    await assertSucceeds(createFamily('u1', 'Fa'));
    await seed('userUsage/u1', { familiesCreated: 2 });
    await assertFails(createFamily('u1', 'Fb'));
  });

  it('chưa có số đã dùng thì coi như 0', async () => {
    await assertSucceeds(createFamily('u2', 'Fa'));
  });

  it('tạo được 1 họ, bị chặn họ thứ 2', async () => {
    await assertSucceeds(createClan('u1', 'Ca'));
    await seed('userUsage/u1', { clansCreated: 1 });
    await assertFails(createClan('u1', 'Cb'));
  });

  it('số trong appConfig/limits thay số mặc định', async () => {
    await seed('userUsage/u1', { familiesCreated: 2, clansCreated: 1 });
    await seed('appConfig/limits', { account: { familiesCreated: 5 } });
    await assertSucceeds(createFamily('u1', 'Fa'));
    await assertFails(createClan('u1', 'Ca'));
  });

  it('quản trị hệ thống không bị giới hạn', async () => {
    await seed('sysAdmins/boss', { note: 'chủ dự án' });
    await seed('userUsage/boss', { familiesCreated: 9, clansCreated: 9 });
    await assertSucceeds(createFamily('boss', 'Fa'));
    await assertSucceeds(createClan('boss', 'Ca'));
  });
});

describe('Người trong gia phả họ', () => {
  const person = { fullName: 'Cụ', branchKey: '', ...stamp() };

  it('họ miễn phí: thêm được tới 300 người, người thứ 301 bị chặn; sửa người cũ vẫn được', async () => {
    await seed('clans/C1/clanPersons/p1', { fullName: 'A', branchKey: '' });
    await seed('spaceUsage/clans_C1', { persons: 299 });
    await assertSucceeds(setDoc(doc(db('cadmin'), 'clans/C1/clanPersons/p2'), person));
    await seed('spaceUsage/clans_C1', { persons: 300 });
    await assertFails(setDoc(doc(db('cadmin'), 'clans/C1/clanPersons/p3'), person));
    await assertSucceeds(updateDoc(doc(db('cadmin'), 'clans/C1/clanPersons/p1'), { fullName: 'B', ...stamp() }));
  });

  it('họ có gói Dòng họ còn hạn: không giới hạn; gói hết hạn thì về mức miễn phí', async () => {
    await seed('spaceUsage/clans_C1', { persons: 5000 });
    await seed('spacePlans/clans_C1', { plan: 'plus', untilMs: Date.now() + 86_400_000 });
    await assertSucceeds(setDoc(doc(db('cadmin'), 'clans/C1/clanPersons/p2'), person));
    await seed('spacePlans/clans_C1', { plan: 'plus', untilMs: Date.now() - 1000 });
    await assertFails(setDoc(doc(db('cadmin'), 'clans/C1/clanPersons/p3'), person));
  });
});

describe('Quỹ họ và Khuyến học khoá ở họ miễn phí', () => {
  it('họ miễn phí: không ghi được, vẫn đọc và xoá được', async () => {
    await seed('clans/C1/fundCampaigns/old', { name: 'Đợt cũ' });
    const a = db('cadmin');
    for (const c of ['fundAccount', 'fundCampaigns', 'expenses', 'categoryBudgets', 'scholarshipRounds', 'scholarshipAwards']) {
      await assertFails(setDoc(doc(a, `clans/C1/${c}/x`), { a: 1, ...stamp() }));
    }
    await assertFails(
      setDoc(doc(a, 'clans/C1/fundEntries/e1'), { kind: 'out', amount: 1, confirmed: true, ...stamp() }),
    );
    await assertFails(
      setDoc(doc(a, 'clans/C1/scholarshipSubmissions/s1'), {
        submittedById: 'p_cadmin',
        status: 'pending',
        ...stamp(),
      }),
    );
    await assertSucceeds(getDoc(doc(db('viewer'), 'clans/C1/fundCampaigns/old')));
    await assertSucceeds(deleteDoc(doc(a, 'clans/C1/fundCampaigns/old')));
  });

  it('người trong họ đọc được gói của họ để app báo trước; người ngoài thì không', async () => {
    await seed('spacePlans/clans_C1', { plan: 'plus', untilMs: 0 });
    await assertSucceeds(getDoc(doc(db('viewer'), 'spacePlans/clans_C1')));
    await assertFails(getDoc(doc(db('admin'), 'spacePlans/clans_C1')));
  });

  it('bật gói Dòng họ thì ghi được', async () => {
    await seed('spacePlans/clans_C1', { plan: 'plus', untilMs: 0 });
    await assertSucceeds(setDoc(doc(db('cadmin'), 'clans/C1/fundAccount/x'), { a: 1, ...stamp() }));
  });
});

describe('Giấy tờ Két', () => {
  it('giấy tờ thứ 10 được, thứ 11 bị chặn; sửa giấy cũ và xoá mềm vẫn được', async () => {
    await seed('users/u1/vaultDocs/old', vaultDoc('old'));
    await seed('users/u1/vaultDocs/gone', vaultDoc('gone', true));
    await seed('userUsage/u1', { vaultDocs: 9 });
    const u = db('u1');
    await assertSucceeds(setDoc(doc(u, 'users/u1/vaultDocs/v10'), vaultDoc('v10')));
    await seed('userUsage/u1', { vaultDocs: 10 });
    await assertFails(setDoc(doc(u, 'users/u1/vaultDocs/v11'), vaultDoc('v11')));
    // Khôi phục giấy đã xoá mềm cũng tính là thêm.
    await assertFails(setDoc(doc(u, 'users/u1/vaultDocs/gone'), vaultDoc('gone')));
    await assertSucceeds(setDoc(doc(u, 'users/u1/vaultDocs/old'), vaultDoc('old')));
    await assertSucceeds(setDoc(doc(u, 'users/u1/vaultDocs/old'), vaultDoc('old', true)));
  });

  it('nhà đang ở có gói Gia đình thì không giới hạn', async () => {
    await seed('families/F1/members/u1', familyMemberDoc('member', 'p_u1'));
    await seed('users/u1', { familyId: 'F1' });
    await seed('userUsage/u1', { vaultDocs: 50 });
    await seed('spacePlans/families_F1', { plan: 'plus', untilMs: 0 });
    await assertSucceeds(setDoc(doc(db('u1'), 'users/u1/vaultDocs/v51'), vaultDoc('v51')));
  });

  it('con trỏ familyId cũ (stale, không còn là thành viên F1) không được hưởng gói Két của F1; gói userPlans cá nhân vẫn mở khoá', async () => {
    // u_stale vẫn giữ users/u_stale.familyId = F1 nhưng không có families/F1/members/u_stale.
    await seed('users/u_stale', { familyId: 'F1' });
    await seed('userUsage/u_stale', { vaultDocs: 10 });
    await seed('spacePlans/families_F1', { plan: 'plus', untilMs: 0 });
    await assertFails(setDoc(doc(db('u_stale'), 'users/u_stale/vaultDocs/v11'), vaultDoc('v11')));

    // Có userPlans/u_personal_paid (plan: plus) thì không cần nhà vẫn không bị giới hạn.
    await seed('userUsage/u_personal_paid', { vaultDocs: 50 });
    await seed('userPlans/u_personal_paid', { plan: 'plus', untilMs: 0 });
    await assertSucceeds(
      setDoc(doc(db('u_personal_paid'), 'users/u_personal_paid/vaultDocs/v51'), vaultDoc('v51')),
    );
  });
});

describe('Đọc số đã dùng', () => {
  it('người trong nhà/họ đọc được số của nhà/họ mình; người ngoài không; không ai ghi được', async () => {
    await seed('spaceUsage/families_F1', { storageBytes: 1 });
    await seed('spaceUsage/clans_C1', { persons: 1 });
    await seed('userUsage/u1', { vaultDocs: 1 });
    await assertSucceeds(getDoc(doc(db('admin'), 'spaceUsage/families_F1')));
    await assertSucceeds(getDoc(doc(db('viewer'), 'spaceUsage/clans_C1')));
    await assertFails(getDoc(doc(db('admin'), 'spaceUsage/clans_C1')));
    await assertFails(getDoc(doc(db('u1'), 'spaceUsage/families_F1')));
    await assertSucceeds(getDoc(doc(db('u1'), 'userUsage/u1')));
    await assertFails(getDoc(doc(db('u2'), 'userUsage/u1')));
    await assertFails(setDoc(doc(db('admin'), 'spaceUsage/families_F1'), { storageBytes: 0 }));
    await assertFails(setDoc(doc(db('u1'), 'userUsage/u1'), { vaultDocs: 0 }));
  });
});

describe('Dung lượng Storage', () => {
  // Mỗi lần tải một tên tệp mới (tệp từ test trước không bị xoá giữa các test),
  // trừ test ghi đè dùng cùng một tên.
  let n = 0;
  const fresh = (base: string) => `${base}/f${++n}.jpg`;
  const famDir = 'families/F1/media/avatars/p1';

  it('ảnh nhà: tải được khi còn chỗ, bị chặn khi vượt trần', async () => {
    await seed('spaceUsage/families_F1', { storageBytes: 0, storageLimitBytes: 4096 });
    await assertSucceeds(uploadBytes(ref(storage('admin'), fresh(famDir)), IMG, IMG_META));
    await seed('spaceUsage/families_F1', { storageBytes: 3500, storageLimitBytes: 4096 });
    await assertFails(uploadBytes(ref(storage('admin'), fresh(famDir)), IMG, IMG_META));
  });

  it('ghi đè ảnh cùng chỗ: chỉ tính phần chênh lệch', async () => {
    const famPath = fresh(famDir);
    await assertSucceeds(uploadBytes(ref(storage('admin'), famPath), IMG, IMG_META));
    // Đã dùng đúng bằng trần, gồm cả 1024 byte của ảnh cũ: thay bằng ảnh cùng cỡ vẫn được.
    await seed('spaceUsage/families_F1', { storageBytes: 4096, storageLimitBytes: 4096 });
    await assertSucceeds(uploadBytes(ref(storage('admin'), famPath), IMG, IMG_META));
    await assertFails(uploadBytes(ref(storage('admin'), famPath), new Uint8Array(2048), IMG_META));
  });

  it('chưa có số thì dùng trần miễn phí mặc định 500 MB; trần âm = không giới hạn', async () => {
    await assertSucceeds(uploadBytes(ref(storage('admin'), fresh(famDir)), IMG, IMG_META));
    await seed('spaceUsage/families_F1', { storageBytes: 500 * MB });
    await assertFails(uploadBytes(ref(storage('admin'), fresh(famDir)), IMG, IMG_META));
    await seed('spaceUsage/families_F1', { storageBytes: 500 * MB, storageLimitBytes: -1 });
    await assertSucceeds(uploadBytes(ref(storage('admin'), fresh(famDir)), IMG, IMG_META));
  });

  it('Két: bị chặn khi vượt trần của tài khoản', async () => {
    await assertSucceeds(uploadBytes(ref(storage('u1'), fresh('users/u1/vault/d1')), IMG, VAULT_META));
    await seed('userUsage/u1', { vaultBytes: 200 * MB });
    await assertFails(uploadBytes(ref(storage('u1'), fresh('users/u1/vault/d1')), IMG, VAULT_META));
    await seed('userUsage/u1', { vaultBytes: 200 * MB, vaultLimitBytes: 300 * MB });
    await assertSucceeds(uploadBytes(ref(storage('u1'), fresh('users/u1/vault/d1')), IMG, VAULT_META));
  });
});
