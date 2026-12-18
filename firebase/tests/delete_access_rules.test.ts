// Ai được xoá gì trong họ: đúng ban (thủ quỹ, khuyến học, lễ nghi) hoặc
// đúng cấp (quản trị, biên tập chi) mới xoá được; người thường, người ngoài
// thì không; vài sổ không ai xoá được. Bước thử nới luật
// (`npm run test:mutation`) cho thấy luật xoá chưa có test nào giữ.
// Chạy: `npm test` (tự bật emulator).
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';
import {
  assertFails,
  assertSucceeds,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { deleteDoc, doc, setDoc, type Firestore } from 'firebase/firestore';
import {
  clanMemberDoc,
  createRulesTestEnv,
  dbFor,
  familyMemberDoc,
} from './helpers.js';

let env: RulesTestEnvironment;
const db = (uid: string): Firestore => dbFor(env, uid);

// collection → những người xoá được (ngoài họ là không ai).
const CLAN_DELETERS: Record<string, string[]> = {
  fundAccount: ['admin', 'tres'],
  fundCampaigns: ['admin', 'tres'],
  expenses: ['admin', 'tres'],
  categoryBudgets: ['admin', 'tres'],
  scholarshipRounds: ['admin', 'sch'],
  scholarshipAwards: ['admin', 'sch'],
  heritageArticles: ['admin', 'rites'],
  customEvents: ['admin', 'rites'],
  tasks: ['admin', 'mgr'],
  plans: ['admin', 'mgr'],
  sharedNotes: ['admin', 'mgr'],
  eventInvitations: ['admin', 'mgr'],
  familyMessages: ['admin', 'mgr'],
  spaceInvites: ['admin', 'mgr'],
  spaceSettings: ['admin'],
  claimRequests: ['admin'],
  treeChanges: ['admin'],
};

// Sổ không ai xoá được, kể cả quản trị.
const CLAN_NO_DELETE = ['fundEntries', 'syncDeletes', 'treeEdits'];

const CLAN_PEOPLE = ['admin', 'mgr', 'tres', 'sch', 'rites', 'member', 'viewer', 'out'];

beforeAll(async () => {
  env = await createRulesTestEnv();
});

afterAll(async () => {
  await env?.cleanup();
});

const seed = () =>
  env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore() as unknown as Firestore;
    const put = (path: string, data: Record<string, unknown> = { v: 1 }) =>
      setDoc(doc(f, path), data);
    await put('clans/C1', { name: 'Họ', createdBy: 'admin', createdAt: '2026-12-01' });
    await put('spacePlans/clans_C1', { plan: 'plus', untilMs: 0 });
    const m = (uid: string, level: string, duties: string[] = []) =>
      put(`clans/C1/members/${uid}`, clanMemberDoc(level, { personId: `p_${uid}`, duties }));
    await m('admin', 'admin');
    await m('mgr', 'manager');
    await m('tres', 'member', ['treasurer']);
    await m('sch', 'member', ['scholarship']);
    await m('rites', 'member', ['rites']);
    await m('member', 'member');
    await m('viewer', 'viewer', ['treasurer', 'scholarship', 'rites']);
    for (const c of [...Object.keys(CLAN_DELETERS), ...CLAN_NO_DELETE]) {
      await put(`clans/C1/${c}/x1`);
    }
    await put('clans/C1/eventRsvps/mine', { personId: 'p_member' });
    await put('clans/C1/eventRsvps/theirs', { personId: 'p_other' });

    await put('families/F1', { name: 'Nhà', createdBy: 'fadmin', createdAt: '2026-12-01' });
    await put('families/F1/members/fadmin', familyMemberDoc('admin', 'p_fadmin'));
    await put('families/F1/syncDeletes/x1');
  });

beforeEach(async () => {
  await env.clearFirestore();
  await seed();
});

describe('Xoá trong họ', () => {
  it('chỉ đúng ban hoặc đúng cấp xoá được từng loại mục', async () => {
    for (const [c, allowed] of Object.entries(CLAN_DELETERS)) {
      for (const uid of CLAN_PEOPLE) {
        const ref = doc(db(uid), `clans/C1/${c}/x1`);
        if (allowed.includes(uid)) {
          await assertSucceeds(deleteDoc(ref));
          // Đặt lại cho người sau.
          await env.withSecurityRulesDisabled((ctx) =>
            setDoc(doc(ctx.firestore() as unknown as Firestore, `clans/C1/${c}/x1`), { v: 1 }),
          );
        } else {
          await assertFails(deleteDoc(ref));
        }
      }
    }
  }, 60_000);

  it('sổ quỹ, nhật ký xoá đồng bộ và lịch sử sửa cây không ai xoá được', async () => {
    for (const c of CLAN_NO_DELETE) {
      for (const uid of CLAN_PEOPLE) {
        await assertFails(deleteDoc(doc(db(uid), `clans/C1/${c}/x1`)));
      }
    }
    await assertFails(deleteDoc(doc(db('fadmin'), 'families/F1/syncDeletes/x1')));
  });

  it('trả lời mời: người thường chỉ xoá câu trả lời của mình, người chỉ xem không xoá', async () => {
    await assertFails(deleteDoc(doc(db('member'), 'clans/C1/eventRsvps/theirs')));
    await assertFails(deleteDoc(doc(db('viewer'), 'clans/C1/eventRsvps/mine')));
    await assertFails(deleteDoc(doc(db('out'), 'clans/C1/eventRsvps/mine')));
    await assertSucceeds(deleteDoc(doc(db('member'), 'clans/C1/eventRsvps/mine')));
    await assertSucceeds(deleteDoc(doc(db('admin'), 'clans/C1/eventRsvps/theirs')));
  });
});
