// Ai được đọc gì: người trong nhà/họ đọc được, người ngoài và chưa đăng nhập
// thì không. Bước thử nới luật (`npm run test:mutation`) cho thấy nhiều luật
// đọc chưa có test nào giữ: nới thành "ai cũng đọc được" mà test vẫn qua.
// Tệp này giữ từng luật đọc một.
// Chạy: `npm test` (tự bật emulator).
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';
import {
  assertFails,
  assertSucceeds,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  doc,
  getDoc,
  getDocs,
  setDoc,
  type Firestore,
} from 'firebase/firestore';
import {
  anonFor,
  clanMemberDoc,
  createRulesTestEnv,
  dbFor,
  familyMemberDoc,
} from './helpers.js';

let env: RulesTestEnvironment;
const db = (uid: string): Firestore => dbFor(env, uid);

// Các collection con của họ mà luật đọc là "người trong họ".
const CLAN_MEMBER_READ = [
  'members',
  'clanPersons',
  'clanEdges',
  'treeEdits',
  'treeChanges',
  'claimRequests',
  'fundAccount',
  'fundCampaigns',
  'expenses',
  'categoryBudgets',
  'fundEntries',
  'scholarshipRounds',
  'scholarshipAwards',
  'heritageArticles',
  'customEvents',
  'tasks',
  'plans',
  'sharedNotes',
  'eventInvitations',
  'familyMessages',
  'spaceInvites',
  'eventRsvps',
  'spaceSettings',
  'syncDeletes',
];

// Collection con của nhà mà người trong nhà đọc được.
const FAMILY_MEMBER_READ = ['members', 'sosAlerts', 'syncDeletes', 'tasks', 'notes'];

// Collection con của nhà không ai đọc qua đường chung (có luật riêng hoặc cấm hẳn).
const FAMILY_BLOCKED = [
  'invites',
  'audit',
  'sentReminders',
  'vaultDocs',
  'vaultAuditLogs',
  'emergencyGrant',
  'vaultMeta',
];

// Dữ liệu riêng của từng tài khoản.
const OWN_DOCS = [
  'users/u1',
  'users/u1/devices/d1',
  'users/u1/webSessions/s1',
  'users/u1/personal/v1/tasks/t1',
  'users/u1/vaultMeta/m1',
  'users/u1/vaultDocs/v1',
  'userPlans/u1',
  'userUsage/u1',
  'sysAdmins/u1',
];

// Chỉ máy chủ đọc/ghi.
const SERVER_ONLY = [
  'families/F1/sentReminders/r1',
  'clans/C1/sentReminders/r1',
  'adminAudit/a1',
  'adminUsers/u1',
  'adminSpaces/s1',
  'webLogins/w1',
  'rateLimits/r1',
  'invites/CODE1',
  'clanInvites/CODE2',
];

beforeAll(async () => {
  env = await createRulesTestEnv();
});

afterAll(async () => {
  await env?.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore() as unknown as Firestore;
    const put = (path: string, data: Record<string, unknown> = { v: 1 }) =>
      setDoc(doc(f, path), data);

    await put('clans/C1', { name: 'Họ', createdBy: 'mem', createdAt: '2026-12-01' });
    await put('clans/C1/members/mem', clanMemberDoc('member', { personId: 'p_mem' }));
    await put('clans/C1/members/view', clanMemberDoc('viewer', { personId: 'p_view' }));
    for (const c of CLAN_MEMBER_READ) {
      if (c !== 'members') await put(`clans/C1/${c}/x1`);
    }
    await put('clans/C1/scholarshipSubmissions/s1', { submittedById: 'p_mem' });
    await put('clans/C1/scholarshipSubmissions/s2', { submittedById: 'p_other' });

    await put('families/F1', { name: 'Nhà', createdBy: 'fmem', createdAt: '2026-12-01' });
    await put('families/F1/members/fmem', familyMemberDoc('member', 'p_fmem'));
    for (const c of FAMILY_MEMBER_READ) {
      if (c !== 'members') await put(`families/F1/${c}/x1`);
    }
    for (const c of FAMILY_BLOCKED) await put(`families/F1/${c}/x1`);
    await put('families/F1/sosAlerts/x1/acks/fmem', { uid: 'fmem', name: 'A' });

    await put('spacePlans/clans_C1', { plan: 'plus' });
    await put('spacePlans/families_F1', { plan: 'plus' });
    await put('spaceUsage/clans_C1', { members: 2 });
    await put('spaceUsage/families_F1', { members: 1 });

    for (const p of OWN_DOCS) await put(p);
    for (const p of SERVER_ONLY) await put(p);
  });
});

describe('Đọc dữ liệu họ', () => {
  it('người trong họ (cả cấp chỉ xem) đọc được hồ sơ họ và mọi mục chung', async () => {
    for (const uid of ['mem', 'view']) {
      await assertSucceeds(getDoc(doc(db(uid), 'clans/C1')));
      for (const c of CLAN_MEMBER_READ) {
        const id = c === 'members' ? 'mem' : 'x1';
        await assertSucceeds(getDoc(doc(db(uid), `clans/C1/${c}/${id}`)));
        await assertSucceeds(getDocs(collection(db(uid), `clans/C1/${c}`)));
      }
    }
  });

  it('người ngoài họ và người chưa đăng nhập không đọc được gì của họ', async () => {
    for (const f of [db('out'), anonFor(env)]) {
      await assertFails(getDoc(doc(f, 'clans/C1')));
      for (const c of CLAN_MEMBER_READ) {
        const id = c === 'members' ? 'mem' : 'x1';
        await assertFails(getDoc(doc(f, `clans/C1/${c}/${id}`)));
        await assertFails(getDocs(collection(f, `clans/C1/${c}`)));
      }
      await assertFails(getDoc(doc(f, 'clans/C1/scholarshipSubmissions/s1')));
    }
  });

  it('người ngoài chỉ hỏi được bản ghi thành viên của chính mình', async () => {
    await assertSucceeds(getDoc(doc(db('out'), 'clans/C1/members/out')));
    await assertFails(getDoc(doc(db('out'), 'clans/C1/members/mem')));
  });

  it('hồ sơ khuyến học: người thường chỉ đọc hồ sơ mình nộp', async () => {
    await assertSucceeds(getDoc(doc(db('mem'), 'clans/C1/scholarshipSubmissions/s1')));
    await assertFails(getDoc(doc(db('mem'), 'clans/C1/scholarshipSubmissions/s2')));
  });
});

describe('Đọc dữ liệu nhà', () => {
  it('người trong nhà đọc được hồ sơ nhà và các mục chung', async () => {
    const f = db('fmem');
    await assertSucceeds(getDoc(doc(f, 'families/F1')));
    for (const c of FAMILY_MEMBER_READ) {
      const id = c === 'members' ? 'fmem' : 'x1';
      await assertSucceeds(getDoc(doc(f, `families/F1/${c}/${id}`)));
      await assertSucceeds(getDocs(collection(f, `families/F1/${c}`)));
    }
    await assertSucceeds(getDoc(doc(f, 'families/F1/sosAlerts/x1/acks/fmem')));
  });

  it('người ngoài nhà và người chưa đăng nhập không đọc được gì của nhà', async () => {
    for (const f of [db('out'), anonFor(env)]) {
      await assertFails(getDoc(doc(f, 'families/F1')));
      for (const c of FAMILY_MEMBER_READ) {
        const id = c === 'members' ? 'fmem' : 'x1';
        await assertFails(getDoc(doc(f, `families/F1/${c}/${id}`)));
        await assertFails(getDocs(collection(f, `families/F1/${c}`)));
      }
      await assertFails(getDoc(doc(f, 'families/F1/sosAlerts/x1/acks/fmem')));
    }
    await assertSucceeds(getDoc(doc(db('out'), 'families/F1/members/out')));
  });

  it('cả người trong nhà cũng không đọc được mã mời, nhật ký, Két qua đường chung', async () => {
    for (const c of FAMILY_BLOCKED) {
      await assertFails(getDoc(doc(db('fmem'), `families/F1/${c}/x1`)));
    }
  });
});

describe('Số gói và số đã dùng của nhà/họ', () => {
  it('chỉ người trong nhà/họ đọc được', async () => {
    await assertSucceeds(getDoc(doc(db('mem'), 'spacePlans/clans_C1')));
    await assertSucceeds(getDoc(doc(db('mem'), 'spaceUsage/clans_C1')));
    await assertSucceeds(getDoc(doc(db('fmem'), 'spacePlans/families_F1')));
    await assertSucceeds(getDoc(doc(db('fmem'), 'spaceUsage/families_F1')));
    for (const p of [
      'spacePlans/clans_C1',
      'spaceUsage/clans_C1',
      'spacePlans/families_F1',
      'spaceUsage/families_F1',
    ]) {
      await assertFails(getDoc(doc(db('out'), p)));
    }
    await assertFails(getDoc(doc(db('mem'), 'spacePlans/families_F1')));
    await assertFails(getDoc(doc(db('fmem'), 'spaceUsage/clans_C1')));
  });
});

describe('Dữ liệu riêng của từng tài khoản', () => {
  it('chỉ chính chủ đọc được', async () => {
    for (const p of OWN_DOCS) {
      await assertSucceeds(getDoc(doc(db('u1'), p)));
      await assertFails(getDoc(doc(db('u2'), p)));
      await assertFails(getDoc(doc(anonFor(env), p)));
    }
  });
});

describe('Chỉ máy chủ', () => {
  it('gói, số đã dùng và quyền quản trị: chính chủ hay người trong nhà/họ chỉ đọc, không ghi được', async () => {
    for (const p of ['userPlans/u1', 'userUsage/u1', 'sysAdmins/u1']) {
      await assertFails(setDoc(doc(db('u1'), p), { v: 2 }));
      await assertFails(setDoc(doc(db('u1'), `${p.split('/')[0]}/u_new`), { v: 2 }));
    }
    await assertFails(setDoc(doc(db('u1'), 'userPlans/u1'), { plan: 'plus', untilMs: 0 }));
    for (const [uid, p] of [
      ['mem', 'spacePlans/clans_C1'],
      ['mem', 'spaceUsage/clans_C1'],
      ['fmem', 'spacePlans/families_F1'],
      ['fmem', 'spaceUsage/families_F1'],
    ]) {
      await assertFails(setDoc(doc(db(uid), p), { plan: 'plus', members: 0 }));
    }
  });


  it('không tài khoản nào đọc hay ghi được, kể cả người trong nhà/họ', async () => {
    for (const p of SERVER_ONLY) {
      for (const uid of ['mem', 'fmem', 'u1']) {
        await assertFails(getDoc(doc(db(uid), p)));
        await assertFails(setDoc(doc(db(uid), p), { v: 2 }));
      }
    }
  });
});
