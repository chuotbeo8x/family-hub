// Luật sổ xoá `{root}/{id}/syncDeletes/{coll}~{docId}` (xem firestore.rules).
// Máy xoá bản ghi đồng bộ ghi thêm một dòng; chỉ ghi được cho bản ghi thật
// sự không còn, và phải đúng dạng.
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';
import {
  assertFails,
  assertSucceeds,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  deleteDoc,
  doc,
  getDocs,
  collection,
  setDoc,
  type Firestore,
} from 'firebase/firestore';
import {
  clanMemberDoc,
  createRulesTestEnv,
  dbFor,
  familyMemberDoc,
  stamp,
} from './helpers.js';

let env: RulesTestEnvironment;
const db = (uid: string): Firestore => dbFor(env, uid);

const logOf = (coll: string, docId: string) => ({ coll, docId, ...stamp() });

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
    const at = '2026-12-01T00:00:00.000Z';
    await setDoc(doc(f, 'families/F1'), { name: 'Nhà 1', createdBy: 'admin', createdAt: at });
    await setDoc(doc(f, 'families/F1/members/admin'), familyMemberDoc('admin', 'p_admin'));
    await setDoc(doc(f, 'families/F1/members/senior'), familyMemberDoc('senior', 'p_senior'));
    await setDoc(doc(f, 'families/F1/tasks/t1'), { id: 't1', title: 'Đi chợ' });
    await setDoc(doc(f, 'families/F2'), { name: 'Nhà 2', createdBy: 'admin2', createdAt: at });
    await setDoc(doc(f, 'families/F2/members/admin2'), familyMemberDoc('admin', 'p_admin2'));
    await setDoc(doc(f, 'clans/C1'), { name: 'Họ 1', createdBy: 'cadmin', createdAt: at });
    await setDoc(doc(f, 'clans/C1/members/cadmin'), clanMemberDoc('admin', { personId: 'p1' }));
    await setDoc(doc(f, 'clans/C1/members/viewer'), clanMemberDoc('viewer', { personId: 'p2' }));
    await setDoc(doc(f, 'clans/C1/tasks/k1'), { id: 'k1', title: 'Giỗ tổ' });
  });
});

describe('Sổ xoá của nhà', () => {
  it('thành viên ghi được sổ xoá cho bản ghi đã xoá, và đọc được', async () => {
    const f = db('admin');
    await assertSucceeds(deleteDoc(doc(f, 'families/F1/tasks/t1')));
    await assertSucceeds(setDoc(doc(f, 'families/F1/syncDeletes/tasks~t1'), logOf('tasks', 't1')));
    await assertSucceeds(getDocs(collection(f, 'families/F1/syncDeletes')));
  });

  it('ông bà cũng ghi được (đã xoá được thì báo được)', async () => {
    await assertSucceeds(
      setDoc(doc(db('senior'), 'families/F1/syncDeletes/medTakes~m9'), logOf('medTakes', 'm9')),
    );
  });

  it('không báo xoá giả bản ghi còn đang có', async () => {
    await assertFails(
      setDoc(doc(db('admin'), 'families/F1/syncDeletes/tasks~t1'), logOf('tasks', 't1')),
    );
  });

  it('mã dòng phải khớp coll~docId, không thêm trường lạ, `_at` phải là giờ server', async () => {
    const f = db('admin');
    await assertFails(setDoc(doc(f, 'families/F1/syncDeletes/tasks~khac'), logOf('tasks', 't9')));
    await assertFails(
      setDoc(doc(f, 'families/F1/syncDeletes/tasks~t9'), { ...logOf('tasks', 't9'), x: 1 }),
    );
    await assertFails(
      setDoc(doc(f, 'families/F1/syncDeletes/tasks~t9'), {
        coll: 'tasks',
        docId: 't9',
        _by: 'device-1',
        _at: '2020-01-01T00:00:00.000Z',
      }),
    );
    await assertFails(
      setDoc(doc(f, 'families/F1/syncDeletes/members~x'), logOf('members', 'x')),
    );
  });

  it('không xoá được dòng sổ xoá, người ngoài không đọc không ghi được', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore() as unknown as Firestore;
      await setDoc(doc(f, 'families/F1/syncDeletes/tasks~t9'), { coll: 'tasks', docId: 't9' });
    });
    await assertFails(deleteDoc(doc(db('admin'), 'families/F1/syncDeletes/tasks~t9')));
    await assertFails(getDocs(collection(db('admin2'), 'families/F1/syncDeletes')));
    await assertFails(
      setDoc(doc(db('admin2'), 'families/F1/syncDeletes/tasks~t8'), logOf('tasks', 't8')),
    );
  });
});

describe('Sổ xoá của họ', () => {
  it('thành viên họ ghi được cho bản ghi đã xoá, kể cả chỉ xem; đọc được', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore() as unknown as Firestore;
      await deleteDoc(doc(f, 'clans/C1/tasks/k1'));
    });
    await assertSucceeds(
      setDoc(doc(db('viewer'), 'clans/C1/syncDeletes/tasks~k1'), logOf('tasks', 'k1')),
    );
    await assertSucceeds(getDocs(collection(db('viewer'), 'clans/C1/syncDeletes')));
  });

  it('không báo xoá giả bản ghi còn đang có, người ngoài không đọc được', async () => {
    await assertFails(
      setDoc(doc(db('cadmin'), 'clans/C1/syncDeletes/tasks~k1'), logOf('tasks', 'k1')),
    );
    await assertFails(getDocs(collection(db('admin'), 'clans/C1/syncDeletes')));
  });
});
