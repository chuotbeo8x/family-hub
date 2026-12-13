// Test luật Firestore trên emulator. Chạy: `npm test` (tự bật emulator).
//
// Dữ liệu ghi giống app (lib/core/cloud/cloud_family_service.dart và
// lib/core/sync/sync_engine.dart): mỗi bản ghi kèm `_by` (mã máy) và `_at`.
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';
import {
  assertFails,
  assertSucceeds,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  increment,
  setDoc,
  updateDoc,
  writeBatch,
  type Firestore,
} from 'firebase/firestore';
import {
  anonFor,
  createRulesTestEnv,
  DAY,
  dbFor,
  familyInviteDoc,
  familyMemberDoc,
  stamp,
} from './helpers.js';

let env: RulesTestEnvironment;

const db = (uid: string): Firestore => dbFor(env, uid);

const anon = (): Firestore => anonFor(env);

const member = (level: string, personId = 'p') =>
  familyMemberDoc(level, personId);

const invite = (
  familyId: string,
  opts: { expiresAtMs?: number; uses?: number; maxUses?: number } = {},
) => familyInviteDoc(familyId, opts);

beforeAll(async () => {
  env = await createRulesTestEnv();
});

afterAll(async () => {
  await env?.cleanup();
});

/// Nhà F1: admin, member (thành viên), senior (ông bà). Nhà F2: admin2.
/// Mã mời: GOOD (F1, còn hạn), OLD (F1, hết hạn), FULL (F1, hết lượt),
/// OTHER (F2, còn hạn).
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore() as unknown as Firestore;
    const at = '2026-12-01T00:00:00.000Z';
    await setDoc(doc(f, 'families/F1'), { name: 'Nhà 1', createdBy: 'admin', createdAt: at });
    await setDoc(doc(f, 'families/F1/members/admin'), member('admin', 'p_admin'));
    await setDoc(doc(f, 'families/F1/members/member'), member('member', 'p_member'));
    await setDoc(doc(f, 'families/F1/members/senior'), member('senior', 'p_senior'));
    await setDoc(doc(f, 'families/F1/tasks/t1'), { id: 't1', title: 'Đi chợ' });
    await setDoc(doc(f, 'families/F1/spaceSettings/value'), { value: { name: 'Nhà 1' } });
    await setDoc(doc(f, 'users/admin'), { familyId: 'F1' });
    await setDoc(doc(f, 'users/member'), { familyId: 'F1' });
    await setDoc(doc(f, 'families/F2'), { name: 'Nhà 2', createdBy: 'admin2', createdAt: at });
    await setDoc(doc(f, 'families/F2/members/admin2'), member('admin', 'p_admin2'));
    await setDoc(doc(f, 'invites/GOOD'), invite('F1'));
    await setDoc(doc(f, 'invites/OLD'), invite('F1', { expiresAtMs: Date.now() - DAY }));
    await setDoc(doc(f, 'invites/FULL'), invite('F1', { uses: 2, maxUses: 2 }));
    await setDoc(doc(f, 'invites/OTHER'), { ...invite('F2'), createdBy: 'admin2' });
  });
});

/// Lô ghi khi vào nhà, giống joinWithCode của app.
const joinBatch = (
  f: Firestore,
  uid: string,
  code: string,
  fid: string,
  opts: { level?: string; delta?: number; extra?: Record<string, unknown> } = {},
) => {
  const b = writeBatch(f);
  b.update(doc(f, `invites/${code}`), { uses: increment(opts.delta ?? 1), ...stamp() });
  b.set(doc(f, `families/${fid}/members/${uid}`), {
    ...member(opts.level ?? 'member', `p_${uid}`),
    inviteCode: code,
    ...opts.extra,
    ...stamp(),
  });
  b.set(doc(f, `users/${uid}`), { familyId: fid, ...stamp() });
  return b.commit();
};

/// Lô ghi khi tạo nhà, giống createFamily của app.
const createBatch = (f: Firestore, uid: string, fid: string, createdBy = uid) => {
  const b = writeBatch(f);
  b.set(doc(f, `families/${fid}`), {
    name: 'Nhà mới',
    createdBy,
    createdAt: '2026-12-04T00:00:00.000Z',
    ...stamp(),
  });
  b.set(doc(f, `families/${fid}/members/${uid}`), { ...member('admin', `p_${uid}`), ...stamp() });
  b.set(doc(f, `users/${uid}`), { familyId: fid, ...stamp() });
  return b.commit();
};

describe('Người ngoài', () => {
  it('không đọc được tasks của nhà khác', async () => {
    const f = db('stranger');
    await assertFails(getDoc(doc(f, 'families/F1/tasks/t1')));
    await assertFails(getDocs(collection(f, 'families/F1/tasks')));
  });

  it('chưa đăng nhập thì không đọc được gì', async () => {
    await assertFails(getDoc(doc(anon(), 'families/F1/tasks/t1')));
    await assertFails(getDoc(doc(anon(), 'families/F1')));
  });

  it('không ghi được tasks của nhà khác', async () => {
    await assertFails(setDoc(doc(db('stranger'), 'families/F1/tasks/t2'), { id: 't2', ...stamp() }));
  });

  it('quản trị nhà khác cũng không đọc được', async () => {
    await assertFails(getDoc(doc(db('admin2'), 'families/F1/tasks/t1')));
  });
});

describe('Cấu hình chung và phiên đăng nhập web', () => {
  it('ai cũng đọc được appConfig, kể cả chưa đăng nhập', async () => {
    await assertSucceeds(getDoc(doc(anon(), 'appConfig/web')));
    await assertSucceeds(getDoc(doc(db('stranger'), 'appConfig/web')));
  });

  it('không ai sửa được appConfig từ app', async () => {
    await assertFails(setDoc(doc(db('admin'), 'appConfig/web'), { qrLoginOnly: false }));
    await assertFails(setDoc(doc(anon(), 'appConfig/web'), { qrLoginOnly: false }));
  });

  it('dữ liệu quản trị hệ thống: app không ghi; chỉ đọc được quyền của mình và gói của nhà mình', async () => {
    for (const path of ['sysAdmins/admin', 'spacePlans/families_F1']) {
      await assertSucceeds(getDoc(doc(db('admin'), path)));
      await assertFails(setDoc(doc(db('admin'), path), { x: 1 }));
      await assertFails(getDoc(doc(anon(), path)));
      await assertFails(getDoc(doc(db('stranger'), path)));
    }
    await assertFails(getDoc(doc(db('admin'), 'sysAdmins/someoneElse')));
    await assertFails(getDoc(doc(db('admin'), 'spacePlans/families_F2')));
    for (const path of [
      'adminAudit/a1',
      'adminUsers/admin',
      'adminSpaces/families_F1',
    ]) {
      await assertFails(getDoc(doc(db('admin'), path)));
      await assertFails(setDoc(doc(db('admin'), path), { x: 1 }));
      await assertFails(getDoc(doc(anon(), path)));
    }
  });

  it('bộ đếm nhập sai mã chỉ máy chủ đụng vào (B-002)', async () => {
    await assertFails(getDoc(doc(anon(), 'rateLimits/seniorRedeem_abc')));
    await assertFails(getDoc(doc(db('admin'), 'rateLimits/seniorRedeem_abc')));
    await assertFails(setDoc(doc(db('admin'), 'rateLimits/seniorRedeem_abc'), { fails: 0 }));
    await assertFails(setDoc(doc(anon(), 'rateLimits/seniorRedeem_abc'), { fails: 0 }));
  });

  it('phiên đăng nhập web chỉ máy chủ đụng vào', async () => {
    await assertFails(getDoc(doc(anon(), 'webLogins/abc')));
    await assertFails(getDoc(doc(db('admin'), 'webLogins/abc')));
    await assertFails(setDoc(doc(db('admin'), 'webLogins/abc'), { status: 'approved', uid: 'admin' }));
  });

  it('máy đăng nhập web: chủ tài khoản xem, xoá, chạm giờ dùng; không tự tạo hay sửa nội dung', async () => {
    const path = 'users/member/webSessions/s1';
    await env.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore() as unknown as Firestore;
      await setDoc(doc(f, path), {
        browser: 'Chrome',
        os: 'Windows',
        method: 'qr',
        createdAt: new Date('2026-12-01T00:00:00.000Z'),
        _at: new Date('2026-12-01T00:00:00.000Z'),
        _by: 'server',
      });
    });
    const owner = db('member');
    await assertSucceeds(getDoc(doc(owner, path)));
    await assertSucceeds(getDocs(collection(owner, 'users/member/webSessions')));
    await assertFails(getDoc(doc(db('admin'), path)));
    await assertFails(getDocs(collection(db('admin'), 'users/member/webSessions')));
    await assertFails(getDoc(doc(anon(), path)));

    // Chạm giờ dùng gần nhất: chỉ _by và _at, _at là giờ máy chủ.
    await assertSucceeds(setDoc(doc(owner, path), stamp(), { merge: true }));
    await assertFails(
      setDoc(doc(owner, path), { _by: 'web', _at: new Date('2030-01-01T00:00:00.000Z') }, { merge: true }),
    );
    await assertFails(setDoc(doc(owner, path), { method: 'google', ...stamp() }, { merge: true }));
    await assertFails(setDoc(doc(db('admin'), path), stamp(), { merge: true }));

    // Không tự tạo dòng mới, kể cả tạo lại dòng vừa bị xoá.
    await assertFails(
      setDoc(doc(owner, 'users/member/webSessions/s2'), {
        browser: 'Chrome', os: 'Windows', method: 'qr', ...stamp(),
      }),
    );
    await assertFails(deleteDoc(doc(db('admin'), path)));
    await assertSucceeds(deleteDoc(doc(owner, path)));
    await assertFails(setDoc(doc(owner, path), stamp(), { merge: true }));
  });
});

describe('Thành viên', () => {
  it('đọc và ghi được tasks', async () => {
    const f = db('member');
    await assertSucceeds(getDoc(doc(f, 'families/F1/tasks/t1')));
    await assertSucceeds(getDocs(collection(f, 'families/F1/tasks')));
    await assertSucceeds(setDoc(doc(f, 'families/F1/tasks/t2'), { id: 't2', ...stamp() }));
    await assertSucceeds(deleteDoc(doc(f, 'families/F1/tasks/t1')));
  });

  it('đọc được nhà và danh sách thành viên', async () => {
    const f = db('member');
    await assertSucceeds(getDoc(doc(f, 'families/F1')));
    await assertSucceeds(getDocs(collection(f, 'families/F1/members')));
  });

  it('không ghi được members/*', async () => {
    const f = db('member');
    await assertFails(setDoc(doc(f, 'families/F1/members/newbie'), member('member')));
    await assertFails(updateDoc(doc(f, 'families/F1/members/senior'), { name: 'X' }));
    await assertFails(deleteDoc(doc(f, 'families/F1/members/senior')));
  });

  it('member tự sửa tên của mình (chỉ name, không rỗng, không kèm trường khác)', async () => {
    const f = db('member');
    await assertSucceeds(updateDoc(doc(f, 'families/F1/members/member'), { name: 'Tên Mới', ...stamp() }));
    await assertSucceeds(updateDoc(doc(f, 'families/F1/members/member'), { name: '  Tên Hợp Lệ  ', ...stamp() }));
    await assertSucceeds(setDoc(doc(f, 'families/F1/members/member'), { name: 'Tên Merge', ...stamp() }, { merge: true }));
    await assertFails(updateDoc(doc(f, 'families/F1/members/member'), { name: '', ...stamp() }));
    await assertFails(updateDoc(doc(f, 'families/F1/members/member'), { name: '   ', ...stamp() }));
    await assertFails(updateDoc(doc(f, 'families/F1/members/member'), { name: 123 as unknown as string, ...stamp() }));
    await assertFails(updateDoc(doc(f, 'families/F1/members/member'), { name: 'Tên Mới', level: 'admin', ...stamp() }));
    await assertFails(updateDoc(doc(f, 'families/F1/members/member'), { name: 'Tên Mới', personId: 'hack', ...stamp() }));
    await assertFails(updateDoc(doc(f, 'families/F1/members/senior'), { name: 'X', ...stamp() }));
  });

  it('member tự sửa avatarPath của mình (đúng prefix nhà <= 512 ký tự hoặc null); chặn vượt độ dài, khác nhà, sai mục và đường dẫn lạ', async () => {
    const f = db('member');
    await assertSucceeds(
      updateDoc(doc(f, 'families/F1/members/member'), {
        avatarPath: 'storage:families/F1/media/avatars/p_member/a.jpg',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(f, 'families/F1/members/member'), {
        name: 'Tên Kèm Ảnh',
        avatarPath: 'storage:families/F1/media/avatars/p_member/b.jpg',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(f, 'families/F1/members/member'), {
        avatarPath: null,
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(f, 'families/F1/members/member'), {
        avatarPath: 123 as unknown as string,
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(f, 'families/F1/members/member'), {
        avatarPath: `storage:families/F1/media/avatars/p_member/${'a'.repeat(500)}.jpg`,
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(f, 'families/F1/members/member'), {
        avatarPath: 'storage:families/F2/media/avatars/p_member/other_fam.jpg',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(f, 'families/F1/members/member'), {
        avatarPath: 'storage:clans/C1/media/genealogy/p_member/clan.jpg',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(f, 'families/F1/members/member'), {
        avatarPath: 'storage:families/F1/media/heritage/h1/wrong_cat.jpg',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(f, 'families/F1/members/member'), {
        avatarPath: 'https://example.com/evil.jpg',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(f, 'families/F1/members/member'), {
        avatarPath: 'local_media:m_123',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(f, 'families/F1/members/member'), {
        avatarPath: 'storage:families/F1/media/avatars/p_member/c.jpg',
        level: 'admin',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(f, 'families/F1/members/senior'), {
        avatarPath: 'storage:families/F1/media/avatars/p_senior/x.jpg',
        ...stamp(),
      }),
    );
  });

  it('không tự nâng quyền của mình', async () => {
    const f = db('member');
    await assertFails(updateDoc(doc(f, 'families/F1/members/member'), { level: 'admin', ...stamp() }));
  });

  it('không ghi được spaceSettings, không sửa được tài liệu nhà', async () => {
    const f = db('member');
    await assertFails(setDoc(doc(f, 'families/F1/spaceSettings/value'), { value: {}, ...stamp() }));
    await assertFails(updateDoc(doc(f, 'families/F1'), { name: 'Đổi tên' }));
  });

  it('không tự xoá trực tiếp members/{uid} từ client khi rời nhà (phải qua Cloud Function); vẫn dọn được users/{uid}', async () => {
    const f = db('member');
    await assertFails(deleteDoc(doc(f, 'families/F1/members/member')));
    const b = writeBatch(f);
    b.delete(doc(f, 'families/F1/members/member'));
    b.delete(doc(f, 'users/member'));
    await assertFails(b.commit());
    await assertFails(deleteDoc(doc(db('senior'), 'families/F1/members/senior')));
    await assertSucceeds(deleteDoc(doc(f, 'users/member')));
  });

  it('dữ liệu chung phải mang giờ máy chủ ở _at (thiếu hoặc giờ giả thì bị chặn)', async () => {
    const f = db('member');
    const ref = doc(f, 'families/F1/tasks/t_time');
    await assertFails(setDoc(ref, { id: 't_time', _by: 'device-1' }));
    await assertFails(
      setDoc(ref, { id: 't_time', _by: 'device-1', _at: new Date('2099-01-01T00:00:00.000Z') }),
    );
    await assertSucceeds(setDoc(ref, { id: 't_time', ...stamp() }));
    // Sửa cũng vậy: giữ nguyên _at cũ hay ghi giờ giả đều bị chặn.
    await assertFails(updateDoc(ref, { title: 'mới' }));
    await assertFails(
      updateDoc(ref, { title: 'mới', _at: new Date('2099-01-01T00:00:00.000Z') }),
    );
    await assertSucceeds(updateDoc(ref, { title: 'mới', ...stamp() }));
    await assertSucceeds(setDoc(ref, { done: 1, ...stamp() }, { merge: true }));
    await assertSucceeds(deleteDoc(ref));
  });

  it('không ghi vào collection lồng sâu hơn', async () => {
    await assertFails(setDoc(doc(db('member'), 'families/F1/tasks/t1/sub/x'), { a: 1 }));
  });
});

describe('Quản trị', () => {
  it('ghi và xoá được members của người khác, không tự xoá hay tự hạ quyền chính mình', async () => {
    const f = db('admin');
    await assertSucceeds(updateDoc(doc(f, 'families/F1/members/member'), { level: 'senior', ...stamp() }));
    // Thêm người chỉ qua mã mời (Cloud Function đếm giới hạn, DEC-034), admin không tự thêm được.
    await assertFails(setDoc(doc(f, 'families/F1/members/newbie'), { ...member('member'), ...stamp() }));
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore() as unknown as Firestore, 'families/F1/members/newbie'), member('member'));
    });
    await assertSucceeds(deleteDoc(doc(f, 'families/F1/members/newbie')));

    // Chặn admin tự xoá mình hoặc tự hạ quyền để né luật admin cuối.
    await assertFails(deleteDoc(doc(f, 'families/F1/members/admin')));
    await assertFails(updateDoc(doc(f, 'families/F1/members/admin'), { level: 'member', ...stamp() }));
    await assertFails(updateDoc(doc(f, 'families/F1/members/admin'), { level: 'senior', ...stamp() }));
    await assertFails(setDoc(doc(f, 'families/F1/members/admin'), { ...member('member', 'p_admin'), ...stamp() }));

    // Admin vẫn tự sửa tên và avatarPath của chính mình bình thường.
    await assertSucceeds(updateDoc(doc(f, 'families/F1/members/admin'), { name: 'Quản trị mới', ...stamp() }));
    await assertSucceeds(
      updateDoc(doc(f, 'families/F1/members/admin'), {
        avatarPath: 'storage:families/F1/media/avatars/p_admin/av.jpg',
        ...stamp(),
      }),
    );
  });

  it('không đặt được level lạ', async () => {
    await assertFails(updateDoc(doc(db('admin'), 'families/F1/members/member'), { level: 'owner' }));
  });

  it('không xoá được nhà', async () => {
    await assertFails(deleteDoc(doc(db('admin'), 'families/F1')));
  });

  it('ghi được spaceSettings và sửa tài liệu nhà', async () => {
    const f = db('admin');
    await assertSucceeds(setDoc(doc(f, 'families/F1/spaceSettings/value'), { value: {}, ...stamp() }));
    await assertSucceeds(updateDoc(doc(f, 'families/F1'), { name: 'Đổi tên', ...stamp() }));
  });

  it('quản trị nhà khác không ghi được members của F1', async () => {
    await assertFails(setDoc(doc(db('admin2'), 'families/F1/members/admin2'), member('admin')));
  });
});

describe('Tạo nhà', () => {
  it('lô tạo nhà (nhà + mình là quản trị + con trỏ users) được phép', async () => {
    await assertSucceeds(createBatch(db('newuser'), 'newuser', 'F9'));
  });

  it('không chiếm được nhà đã có', async () => {
    await assertFails(createBatch(db('stranger'), 'stranger', 'F1'));
  });

  it('createdBy phải là chính mình', async () => {
    await assertFails(createBatch(db('newuser'), 'newuser', 'F9', 'someone'));
  });

  it('quản trị sửa được tên nhà nhưng không đổi được người tạo (createdBy)', async () => {
    const a = db('admin');
    await assertSucceeds(updateDoc(doc(a, 'families/F1'), { name: 'Nhà Mới', ...stamp() }));
    await assertFails(updateDoc(doc(a, 'families/F1'), { createdBy: 'someone', ...stamp() }));
  });

  it('tạo nhà mà không thêm mình là quản trị thì không được', async () => {
    const f = db('newuser');
    await assertFails(setDoc(doc(f, 'families/F9'), { name: 'X', createdBy: 'newuser', ...stamp() }));
  });
});

describe('Vào nhà bằng mã mời (đã chuyển sang Cloud Functions callable)', () => {
  it('chặn client tự thêm mình qua mã mời kể cả khi kèm lô tăng uses hợp lệ', async () => {
    await assertFails(joinBatch(db('joiner'), 'joiner', 'GOOD', 'F1'));
    await assertFails(joinBatch(db('joiner'), 'joiner', 'OLD', 'F1'));
    await assertFails(joinBatch(db('joiner'), 'joiner', 'FULL', 'F1'));
    await assertFails(joinBatch(db('joiner'), 'joiner', 'OTHER', 'F1'));
    await assertFails(joinBatch(db('joiner'), 'joiner', 'GOOD', 'F1', { level: 'admin' }));
  });

  it('chặn tự thêm mình vào members/{uid} hoặc tự tăng uses đơn lẻ', async () => {
    const f = db('joiner');
    await assertFails(
      setDoc(doc(f, 'families/F1/members/joiner'), { ...member('member'), inviteCode: 'GOOD', ...stamp() }),
    );
    await assertFails(updateDoc(doc(f, 'invites/GOOD'), { uses: increment(1), ...stamp() }));

    const b = writeBatch(f);
    b.update(doc(f, 'invites/GOOD'), { uses: increment(1), ...stamp() });
    b.set(doc(f, 'families/F1/members/victim'), { ...member('member'), inviteCode: 'GOOD', ...stamp() });
    await assertFails(b.commit());
  });
});

describe('Ông bà (senior)', () => {
  it('ghi được medTakes, familyMessages, eventRsvps', async () => {
    const f = db('senior');
    await assertSucceeds(setDoc(doc(f, 'families/F1/medTakes/m1'), { id: 'm1', ...stamp() }));
    await assertSucceeds(setDoc(doc(f, 'families/F1/familyMessages/c1'), { id: 'c1', ...stamp() }));
    await assertSucceeds(setDoc(doc(f, 'families/F1/eventRsvps/r1'), { id: 'r1', ...stamp() }));
  });

  it('không ghi được expenses và tasks', async () => {
    const f = db('senior');
    await assertFails(setDoc(doc(f, 'families/F1/expenses/e1'), { id: 'e1', ...stamp() }));
    await assertFails(setDoc(doc(f, 'families/F1/tasks/t2'), { id: 't2', ...stamp() }));
  });

  it('vẫn đọc được dữ liệu nhà', async () => {
    await assertSucceeds(getDoc(doc(db('senior'), 'families/F1/tasks/t1')));
  });

  it('senior tự sửa tên của mình (chỉ name, không rỗng, không kèm trường khác)', async () => {
    const f = db('senior');
    await assertSucceeds(updateDoc(doc(f, 'families/F1/members/senior'), { name: 'Bà Mới', ...stamp() }));
    await assertFails(updateDoc(doc(f, 'families/F1/members/senior'), { name: '', ...stamp() }));
    await assertFails(updateDoc(doc(f, 'families/F1/members/senior'), { name: '   ', ...stamp() }));
    await assertFails(updateDoc(doc(f, 'families/F1/members/senior'), { name: 'Bà Mới', level: 'member', ...stamp() }));
    await assertFails(updateDoc(doc(f, 'families/F1/members/member'), { name: 'X', ...stamp() }));
  });

  it('senior bị chặn tự sửa avatarPath (nhưng vẫn tự sửa tên được)', async () => {
    const f = db('senior');
    await assertFails(
      updateDoc(doc(f, 'families/F1/members/senior'), {
        avatarPath: 'storage:families/F1/media/avatars/p_senior/a.jpg',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(f, 'families/F1/members/senior'), {
        name: 'Bà Mới',
        avatarPath: null,
        ...stamp(),
      }),
    );
  });
  it('không ai sửa ngược DM cũ trong familyMessages sang familyChat nhưng vẫn xoá dọn được', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore() as unknown as Firestore;
      await setDoc(doc(f, 'families/F1/familyMessages/old_dm'), {
        id: 'old_dm',
        channel: 'direct',
        senderPersonId: 'p_member',
        participantIds: ['p_member', 'p_senior'],
        content: 'Tin riêng cũ',
      });
    });

    await assertFails(
      updateDoc(doc(db('member'), 'families/F1/familyMessages/old_dm'), {
        channel: 'familyChat',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('admin'), 'families/F1/familyMessages/old_dm'), {
        id: 'old_dm',
        channel: 'familyChat',
        ...stamp(),
      }),
    );
    await assertSucceeds(deleteDoc(doc(db('member'), 'families/F1/familyMessages/old_dm')));
  });
});

describe('Mã mời', () => {
  it('get và list trên invites bị chặn hoàn toàn từ client (cả admin lẫn stranger)', async () => {
    await assertFails(getDocs(collection(db('member'), 'invites')));
    await assertFails(getDocs(collection(db('admin'), 'invites')));
    await assertFails(getDoc(doc(db('stranger'), 'invites/GOOD')));
    await assertFails(getDoc(doc(db('admin'), 'invites/GOOD')));
    await assertFails(getDoc(doc(db('admin'), 'invites/NOPE')));
    await assertFails(getDoc(doc(anon(), 'invites/GOOD')));
  });

  it('chỉ quản trị của nhà tạo được mã (kể cả presetLevel senior / targetPersonId) mà không cần quyền get', async () => {
    const data = { ...invite('F1'), createdBy: 'admin', ...stamp() };
    await assertSucceeds(setDoc(doc(db('admin'), 'invites/NEW1'), data));
    await assertSucceeds(
      setDoc(doc(db('admin'), 'invites/NEWSEN'), {
        ...invite('F1', { expiresAtMs: Date.now() + 30 * 60 * 1000, maxUses: 1 }),
        createdBy: 'admin',
        presetLevel: 'senior',
        targetPersonId: 'p_senior',
        targetName: 'Ông Nội',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('admin'), 'invites/NEWADM'), {
        ...invite('F1'),
        createdBy: 'admin',
        presetLevel: 'admin',
        ...stamp(),
      }),
    );
    await assertFails(setDoc(doc(db('member'), 'invites/NEW2'), { ...data, createdBy: 'member' }));
    await assertFails(setDoc(doc(db('admin2'), 'invites/NEW3'), { ...data, createdBy: 'admin2' }));
  });

  it('mã ghép máy ông bà chỉ dùng một lần và sống tối đa 24 giờ (B-002)', async () => {
    const senior = (opts: { expiresAtMs?: number; maxUses?: number }) => ({
      ...invite('F1', opts),
      createdBy: 'admin',
      presetLevel: 'senior',
      ...stamp(),
    });
    await assertSucceeds(
      setDoc(doc(db('admin'), 'invites/SENDAY'), senior({ expiresAtMs: Date.now() + DAY - 60 * 1000, maxUses: 1 })),
    );
    await assertFails(
      setDoc(doc(db('admin'), 'invites/SENTWO'), senior({ expiresAtMs: Date.now() + 30 * 60 * 1000, maxUses: 2 })),
    );
    await assertFails(
      setDoc(doc(db('admin'), 'invites/SENWEEK'), senior({ expiresAtMs: Date.now() + 7 * DAY, maxUses: 1 })),
    );
    // Mã thường vẫn tạo được với hạn 7 ngày, nhiều lượt.
    await assertSucceeds(
      setDoc(doc(db('admin'), 'invites/MEMWEEK'), { ...invite('F1'), createdBy: 'admin', presetLevel: 'member', ...stamp() }),
    );
  });

  it('mã mời có giới hạn: tối đa 50 lượt và hạn tối đa 30 ngày', async () => {
    const mk = (opts: { expiresAtMs?: number; maxUses?: number }) => ({
      ...invite('F1', opts),
      createdBy: 'admin',
      presetLevel: 'member',
      ...stamp(),
    });
    await assertSucceeds(setDoc(doc(db('admin'), 'invites/CAP50'), mk({ maxUses: 50, expiresAtMs: Date.now() + 29 * DAY })));
    await assertFails(setDoc(doc(db('admin'), 'invites/CAP51'), mk({ maxUses: 51 })));
    await assertFails(setDoc(doc(db('admin'), 'invites/CAP31D'), mk({ expiresAtMs: Date.now() + 31 * DAY })));
  });

  it('mã mới phải có uses = 0', async () => {
    const data = { ...invite('F1', { uses: 5 }), createdBy: 'admin', ...stamp() };
    await assertFails(setDoc(doc(db('admin'), 'invites/NEW4'), data));
  });

  it('chặn ghi đè mã đã có và chặn mọi update từ client (kể cả admin)', async () => {
    const data = { ...invite('F1'), createdBy: 'admin', ...stamp() };
    await assertFails(setDoc(doc(db('admin'), 'invites/GOOD'), data));
    await assertFails(updateDoc(doc(db('admin'), 'invites/GOOD'), { uses: increment(1), ...stamp() }));
    await assertFails(updateDoc(doc(db('member'), 'invites/OLD'), { expiresAtMs: Date.now() + DAY }));
  });

  it('quản trị xoá được mã của nhà mình; người khác thì không', async () => {
    await assertFails(deleteDoc(doc(db('member'), 'invites/GOOD')));
    await assertFails(deleteDoc(doc(db('admin2'), 'invites/GOOD')));
    await assertSucceeds(deleteDoc(doc(db('admin'), 'invites/GOOD')));
  });
});

describe('Con trỏ users/{uid}', () => {
  it('đọc được của mình, không đọc được của người khác', async () => {
    await assertSucceeds(getDoc(doc(db('member'), 'users/member')));
    await assertFails(getDoc(doc(db('member'), 'users/admin')));
  });

  it('không ghi được con trỏ của người khác', async () => {
    await assertFails(setDoc(doc(db('member'), 'users/admin'), { familyId: 'F1', ...stamp() }));
    await assertFails(deleteDoc(doc(db('member'), 'users/admin')));
  });

  it('không trỏ tới nhà mình không ở', async () => {
    await assertFails(setDoc(doc(db('member'), 'users/member'), { familyId: 'F2', ...stamp() }));
  });

  it('trỏ lại tới nhà mình đang ở thì được', async () => {
    await assertSucceeds(setDoc(doc(db('member'), 'users/member'), { familyId: 'F1', ...stamp() }));
  });
});

// Các lần đọc app làm khi chưa là thành viên (cloud_family_service.dart).
describe('Đọc trước khi vào nhà', () => {
  it('resumeFamily: get bản ghi thành viên của chính mình (chưa có)', async () => {
    const f = db('stranger');
    await assertSucceeds(getDoc(doc(f, 'families/F1/members/stranger')));
  });

  it('nhưng không get được bản ghi người khác, không list được members', async () => {
    const f = db('stranger');
    await assertFails(getDoc(doc(f, 'families/F1/members/admin')));
    await assertFails(getDocs(collection(f, 'families/F1/members')));
    await assertFails(getDoc(doc(anon(), 'families/F1/members/stranger')));
  });

  it('resumeFamily: get users/{mình} (chưa có)', async () => {
    await assertSucceeds(getDoc(doc(db('stranger'), 'users/stranger')));
  });

  it('client không get được invites/{code} (kể cả mã không tồn tại hay admin)', async () => {
    const f = db('stranger');
    await assertFails(getDoc(doc(f, 'invites/GOOD')));
    await assertFails(getDoc(doc(f, 'invites/NOPE')));
    await assertFails(getDoc(doc(db('admin'), 'invites/NOPE')));
  });
});

describe('Đường dẫn khác', () => {
  it('bị chặn', async () => {
    const f = db('admin');
    await assertFails(getDoc(doc(f, 'other/x')));
    await assertFails(setDoc(doc(f, 'other/x'), { a: 1 }));
    await assertFails(getDocs(collection(f, 'users')));
  });
});

describe('Két bảo mật riêng theo tài khoản (users/{uid}/vault*) và chặn ở families/clans', () => {
  const validEncryptedBlock = () => ({
    nonceBase64: 'AAAAAAAAAAAAAAAA',
    cipherBase64: 'BBBBBBBBBBBBBBBBBBBBBBBB',
    tagBase64: 'CCCCCCCCCCCCCCCCCCCCCC==',
  });

  const validKeyBundle = () => ({
    version: 2,
    saltBase64: 'U0FMVDEyMzQ1Njc4OTAxMg==',
    iterations: 210000,
    wrappedByPassphrase: validEncryptedBlock(),
    wrappedByRecovery: validEncryptedBlock(),
    updatedAtIso: '2026-12-06T10:00:00.000Z',
    ...stamp(),
  });

  const validVaultDoc = (id = 'v1') => ({
    id,
    version: 2,
    updatedAtIso: '2026-12-06T10:00:00.000Z',
    deleted: false,
    envelopeIvBase64: 'AAAAAAAAAAAAAAAA',
    envelopeCipherBase64: 'ZW5jcnlwdGVkX2pzb25fcGF5bG9hZA==',
    envelopeTagBase64: 'CCCCCCCCCCCCCCCCCCCCCC==',
    ...stamp(),
  });

  it('chính chủ uid đọc, ghi, cập nhật và xoá được users/{uid}/vaultMeta/keyBundle và users/{uid}/vaultDocs/{docId}', async () => {
    const owner = db('member');

    await assertSucceeds(
      setDoc(doc(owner, 'users/member/vaultMeta/keyBundle'), validKeyBundle()),
    );
    await assertSucceeds(
      getDoc(doc(owner, 'users/member/vaultMeta/keyBundle')),
    );
    await assertSucceeds(
      updateDoc(doc(owner, 'users/member/vaultMeta/keyBundle'), {
        wrappedByPassphrase: validEncryptedBlock(),
        updatedAtIso: '2026-12-06T10:05:00.000Z',
        ...stamp(),
      }),
    );

    await assertSucceeds(
      setDoc(doc(owner, 'users/member/vaultDocs/v1'), validVaultDoc('v1')),
    );
    await assertSucceeds(getDoc(doc(owner, 'users/member/vaultDocs/v1')));
    await assertSucceeds(getDocs(collection(owner, 'users/member/vaultDocs')));
    await assertSucceeds(
      setDoc(doc(owner, 'users/member/vaultDocs/v1'), {
        id: 'v1',
        version: 2,
        updatedAtIso: '2026-12-06T10:10:00.000Z',
        deleted: true,
        ...stamp(),
      }),
    );
    await assertSucceeds(deleteDoc(doc(owner, 'users/member/vaultDocs/v1')));
    await assertSucceeds(
      deleteDoc(doc(owner, 'users/member/vaultMeta/keyBundle')),
    );
  });

  it('update users/{uid}/vaultMeta/keyBundle chỉ được đổi wrappedByPassphrase; cấm thay saltBase64, iterations hoặc wrappedByRecovery', async () => {
    const owner = db('member');
    const initial = validKeyBundle();
    await assertSucceeds(
      setDoc(doc(owner, 'users/member/vaultMeta/keyBundle'), initial),
    );

    const newWrappedPass = {
      nonceBase64: 'DDDDDDDDDDDDDDDD',
      cipherBase64: 'EEEEEEEEEEEEEEEEEEEEEEEE',
      tagBase64: 'FFFFFFFFFFFFFFFFFFFFFF==',
    };

    // Đổi mật khẩu bằng updateDoc giữ nguyên các trường bất biến -> ĐƯỢC.
    await assertSucceeds(
      updateDoc(doc(owner, 'users/member/vaultMeta/keyBundle'), {
        wrappedByPassphrase: newWrappedPass,
        updatedAtIso: '2026-12-06T10:15:00.000Z',
        ...stamp(),
      }),
    );

    // Đổi mật khẩu bằng setDoc (giống UpsertOp của app) giữ nguyên trường bất biến -> ĐƯỢC.
    await assertSucceeds(
      setDoc(doc(owner, 'users/member/vaultMeta/keyBundle'), {
        ...initial,
        wrappedByPassphrase: {
          nonceBase64: 'GGGGGGGGGGGGGGGG',
          cipherBase64: 'HHHHHHHHHHHHHHHHHHHHHHHH',
          tagBase64: 'IIIIIIIIIIIIIIIIIIIIII==',
        },
        updatedAtIso: '2026-12-06T10:20:00.000Z',
        ...stamp(),
      }),
    );

    // Thay saltBase64 -> PERMISSION_DENIED.
    await assertFails(
      updateDoc(doc(owner, 'users/member/vaultMeta/keyBundle'), {
        saltBase64: 'TkVXU0FMVDEyMzQ1Njc4OQ==',
        updatedAtIso: '2026-12-06T10:25:00.000Z',
        ...stamp(),
      }),
    );

    // Thay iterations -> PERMISSION_DENIED.
    await assertFails(
      updateDoc(doc(owner, 'users/member/vaultMeta/keyBundle'), {
        iterations: 100000,
        updatedAtIso: '2026-12-06T10:26:00.000Z',
        ...stamp(),
      }),
    );

    // Thay wrappedByRecovery -> PERMISSION_DENIED.
    await assertFails(
      updateDoc(doc(owner, 'users/member/vaultMeta/keyBundle'), {
        wrappedByRecovery: {
          nonceBase64: 'XXXXXXXXXXXXXXXX',
          cipherBase64: 'YYYYYYYYYYYYYYYYYYYYYYYY',
          tagBase64: 'ZZZZZZZZZZZZZZZZZZZZZZ==',
        },
        updatedAtIso: '2026-12-06T10:27:00.000Z',
        ...stamp(),
      }),
    );

    // Ghi đè toàn bộ bằng keyBundle mới (mô phỏng TOCTOU máy 2 tạo khoá đè lên) -> PERMISSION_DENIED.
    await assertFails(
      setDoc(doc(owner, 'users/member/vaultMeta/keyBundle'), {
        ...validKeyBundle(),
        saltBase64: 'T1ZFUldSSVRFU0FMVDEyMzQ=',
        wrappedByRecovery: {
          nonceBase64: '1111111111111111',
          cipherBase64: '222222222222222222222222',
          tagBase64: '3333333333333333333333==',
        },
      }),
    );
  });

  it('vaultDocs khi deleted == true cấm giữ envelopeCipherBase64 khác rỗng', async () => {
    const owner = db('member');
    await assertSucceeds(
      setDoc(doc(owner, 'users/member/vaultDocs/v_tomb'), validVaultDoc('v_tomb')),
    );

    // updateDoc chỉ đặt deleted: true mà giữ lại envelopeCipherBase64 cũ -> PERMISSION_DENIED.
    await assertFails(
      updateDoc(doc(owner, 'users/member/vaultDocs/v_tomb'), {
        deleted: true,
        updatedAtIso: '2026-12-06T10:30:00.000Z',
        ...stamp(),
      }),
    );

    // setDoc gửi đồng thời deleted: true và envelopeCipherBase64 khác rỗng -> PERMISSION_DENIED.
    await assertFails(
      setDoc(doc(owner, 'users/member/vaultDocs/v_tomb'), {
        ...validVaultDoc('v_tomb'),
        deleted: true,
        updatedAtIso: '2026-12-06T10:31:00.000Z',
      }),
    );

    // Tombstone sạch không chứa envelopeCipherBase64 -> ĐƯỢC.
    await assertSucceeds(
      setDoc(doc(owner, 'users/member/vaultDocs/v_tomb'), {
        id: 'v_tomb',
        version: 2,
        updatedAtIso: '2026-12-06T10:32:00.000Z',
        deleted: true,
        ...stamp(),
      }),
    );
  });

  it('chặn lưu DEK trần, mật khẩu hoặc metadata plaintext lên users/{uid}/vaultMeta và vaultDocs', async () => {
    const owner = db('member');

    // vaultMeta chứa DEK trần hoặc mật khẩu hoặc thiếu gói bọc -> bị chặn.
    await assertFails(
      setDoc(doc(owner, 'users/member/vaultMeta/keyBundle'), {
        ...validKeyBundle(),
        dek: 'plaintext-dek',
      }),
    );
    await assertFails(
      setDoc(doc(owner, 'users/member/vaultMeta/keyBundle'), {
        ...validKeyBundle(),
        passphrase: 'MatKhauKetPlaintext',
      }),
    );
    await assertFails(
      setDoc(doc(owner, 'users/member/vaultMeta/keyBundle'), {
        ...validKeyBundle(),
        recoveryCode: 'ABCD-EFGH-JKLM-NPQR-STUV-WXYZ',
      }),
    );
    await assertFails(
      setDoc(doc(owner, 'users/member/vaultMeta/keyBundle'), {
        version: 2,
        saltBase64: 'abc',
        iterations: 210000,
        ...stamp(),
      }),
    );

    // vaultDocs chứa trường chữ thường (title/docNumber/ownerName/note) hoặc thiếu bản mã khi deleted=false -> bị chặn.
    await assertFails(
      setDoc(doc(owner, 'users/member/vaultDocs/v_plain'), {
        ...validVaultDoc('v_plain'),
        title: 'CCCD Nguyễn Văn A',
      }),
    );
    await assertFails(
      setDoc(doc(owner, 'users/member/vaultDocs/v_plain2'), {
        ...validVaultDoc('v_plain2'),
        docNumber: '001190012345',
      }),
    );
    await assertFails(
      setDoc(doc(owner, 'users/member/vaultDocs/v_missing_enc'), {
        id: 'v_missing_enc',
        version: 2,
        updatedAtIso: '2026-12-06T10:00:00.000Z',
        deleted: false,
        ...stamp(),
      }),
    );
  });

  it('người khác (kể cả admin cùng nhà, admin nhà khác, admin họ, người lạ, chưa đăng nhập) bị PERMISSION_DENIED với users/{uid}/vault*', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore() as unknown as Firestore;
      await setDoc(doc(f, 'clans/C1'), {
        name: 'Họ 1',
        createdBy: 'clanAdmin',
        createdAt: '2026-12-01T00:00:00.000Z',
      });
      await setDoc(doc(f, 'clans/C1/members/clanAdmin'), {
        personId: 'p_ca',
        name: 'Trưởng họ',
        level: 'admin',
        duties: [],
        branchKey: 'chi 1',
        joinedAt: '2026-12-01T00:00:00.000Z',
      });
      await setDoc(doc(f, 'clans/C1/members/member'), {
        personId: 'p_cm',
        name: 'Thành viên',
        level: 'member',
        duties: [],
        branchKey: 'chi 1',
        joinedAt: '2026-12-01T00:00:00.000Z',
      });
      await setDoc(doc(f, 'users/member/vaultMeta/keyBundle'), validKeyBundle());
      await setDoc(doc(f, 'users/member/vaultDocs/v1'), validVaultDoc('v1'));
    });

    for (const other of [
      db('admin'), // admin cùng gia đình F1
      db('senior'), // thành viên khác cùng gia đình F1
      db('admin2'), // admin gia đình khác F2
      db('clanAdmin'), // admin cùng dòng họ C1
      db('stranger'),
      anon(),
    ]) {
      await assertFails(
        getDoc(doc(other, 'users/member/vaultMeta/keyBundle')),
      );
      await assertFails(
        getDocs(collection(other, 'users/member/vaultMeta')),
      );
      await assertFails(
        setDoc(doc(other, 'users/member/vaultMeta/keyBundle'), validKeyBundle()),
      );
      await assertFails(
        updateDoc(doc(other, 'users/member/vaultMeta/keyBundle'), {
          updatedAtIso: '2026-12-06T11:00:00.000Z',
          ...stamp(),
        }),
      );
      await assertFails(
        deleteDoc(doc(other, 'users/member/vaultMeta/keyBundle')),
      );

      await assertFails(getDoc(doc(other, 'users/member/vaultDocs/v1')));
      await assertFails(getDocs(collection(other, 'users/member/vaultDocs')));
      await assertFails(
        setDoc(doc(other, 'users/member/vaultDocs/v2'), validVaultDoc('v2')),
      );
      await assertFails(
        updateDoc(doc(other, 'users/member/vaultDocs/v1'), {
          deleted: true,
          ...stamp(),
        }),
      );
      await assertFails(deleteDoc(doc(other, 'users/member/vaultDocs/v1')));
    }
  });

  it('mọi thao tác đọc/ghi vaultDocs, vaultAuditLogs, emergencyGrant vào families/{fid} hoặc clans/{cid} đều bị PERMISSION_DENIED (kể cả admin)', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore() as unknown as Firestore;
      await setDoc(doc(f, 'clans/C1'), {
        name: 'Họ 1',
        createdBy: 'clanAdmin',
        createdAt: '2026-12-01T00:00:00.000Z',
      });
      await setDoc(doc(f, 'clans/C1/members/clanAdmin'), {
        personId: 'p_ca',
        name: 'Trưởng họ',
        level: 'admin',
        duties: [],
        branchKey: 'chi 1',
        joinedAt: '2026-12-01T00:00:00.000Z',
      });
      await setDoc(doc(f, 'families/F1/vaultDocs/legacy'), { id: 'legacy' });
      await setDoc(doc(f, 'families/F1/vaultAuditLogs/value'), { value: [] });
      await setDoc(doc(f, 'families/F1/emergencyGrant/value'), { active: false });
    });

    for (const famUser of [db('admin'), db('member'), db('senior')]) {
      for (const coll of ['vaultDocs', 'vaultAuditLogs', 'emergencyGrant', 'vaultMeta']) {
        await assertFails(getDoc(doc(famUser, `families/F1/${coll}/legacy`)));
        await assertFails(getDocs(collection(famUser, `families/F1/${coll}`)));
        await assertFails(
          setDoc(doc(famUser, `families/F1/${coll}/x1`), {
            id: 'x1',
            ...stamp(),
          }),
        );
        await assertFails(
          updateDoc(doc(famUser, `families/F1/${coll}/legacy`), {
            updatedAtIso: '2026-12-06T12:00:00.000Z',
            ...stamp(),
          }),
        );
        await assertFails(
          deleteDoc(doc(famUser, `families/F1/${coll}/legacy`)),
        );
      }
    }

    const clanAdm = db('clanAdmin');
    for (const coll of ['vaultDocs', 'vaultAuditLogs', 'emergencyGrant', 'vaultMeta']) {
      await assertFails(getDoc(doc(clanAdm, `clans/C1/${coll}/x1`)));
      await assertFails(getDocs(collection(clanAdm, `clans/C1/${coll}`)));
      await assertFails(
        setDoc(doc(clanAdm, `clans/C1/${coll}/x1`), {
          id: 'x1',
          ...stamp(),
        }),
      );
      await assertFails(deleteDoc(doc(clanAdm, `clans/C1/${coll}/x1`)));
    }
  });
});
