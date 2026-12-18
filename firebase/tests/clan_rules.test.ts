// Test luật Firestore cho Dòng họ và con trỏ users/{uid} hai không gian.
// Chạy: `npm test` (tự bật emulator).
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
  query,
  where,
  setDoc,
  updateDoc,
  writeBatch,
  type Firestore,
} from 'firebase/firestore';
import {
  anonFor,
  clanInviteDoc,
  clanMemberDoc,
  createRulesTestEnv,
  DAY,
  dbFor,
  familyMemberDoc,
  stamp,
} from './helpers.js';

let env: RulesTestEnvironment;

const db = (uid: string): Firestore => dbFor(env, uid);
const anon = (): Firestore => anonFor(env);

const joinClanBatch = (
  f: Firestore,
  uid: string,
  code: string,
  cid: string,
  opts: {
    level?: string;
    personId?: string;
    duties?: string[];
    branchKey?: string;
    delta?: number;
    extra?: Record<string, unknown>;
    mergeUser?: boolean;
  } = {},
) => {
  const b = writeBatch(f);
  b.update(doc(f, `clanInvites/${code}`), {
    uses: increment(opts.delta ?? 1),
    ...stamp(),
  });
  b.set(doc(f, `clans/${cid}/members/${uid}`), {
    ...clanMemberDoc(opts.level ?? 'member', {
      personId: opts.personId ?? `p_${uid}`,
      duties: opts.duties ?? [],
      branchKey: opts.branchKey ?? '',
    }),
    inviteCode: code,
    ...opts.extra,
    ...stamp(),
  });
  const userRef = doc(f, `users/${uid}`);
  const userData = { clanId: cid, ...stamp() };
  if (opts.mergeUser) {
    b.set(userRef, userData, { merge: true });
  } else {
    b.set(userRef, userData);
  }
  return b.commit();
};

const createClanBatch = (
  f: Firestore,
  uid: string,
  cid: string,
  opts: { createdBy?: string; duties?: string[]; branchKey?: string } = {},
) => {
  const b = writeBatch(f);
  b.set(doc(f, `clans/${cid}`), {
    name: 'Họ mới',
    createdBy: opts.createdBy ?? uid,
    createdAt: '2026-12-04T00:00:00.000Z',
    ...stamp(),
  });
  b.set(doc(f, `clans/${cid}/members/${uid}`), {
    ...clanMemberDoc('admin', {
      personId: `p_${uid}`,
      duties: opts.duties ?? [],
      branchKey: opts.branchKey ?? 'chi 1',
    }),
    ...stamp(),
  });
  b.set(doc(f, `users/${uid}`), { clanId: cid, ...stamp() }, { merge: true });
  return b.commit();
};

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

    // Nhà F1: famOnly (chỉ ở nhà), dual (ở cả F1 và C1).
    await setDoc(doc(f, 'families/F1'), {
      name: 'Nhà 1',
      createdBy: 'famAdmin',
      createdAt: at,
    });
    await setDoc(
      doc(f, 'families/F1/members/famAdmin'),
      familyMemberDoc('admin', 'p_fam_admin'),
    );
    await setDoc(
      doc(f, 'families/F1/members/famOnly'),
      familyMemberDoc('member', 'p_fam_only'),
    );
    await setDoc(
      doc(f, 'families/F1/members/dual'),
      familyMemberDoc('member', 'p_dual_fam'),
    );
    await setDoc(doc(f, 'users/famOnly'), { familyId: 'F1' });
    await setDoc(doc(f, 'users/dual'), { familyId: 'F1', clanId: 'C1' });

    // Họ C1 với đủ các cấp và nhiệm vụ.
    await setDoc(doc(f, 'clans/C1'), {
      name: 'Họ Nguyễn',
      createdBy: 'admin',
      createdAt: at,
    });
    // C1 có gói Dòng họ để thử Quỹ họ, Khuyến học (họ miễn phí: tests/limits_rules.test.ts).
    await setDoc(doc(f, 'spacePlans/clans_C1'), { plan: 'plus', untilMs: 0 });
    await setDoc(
      doc(f, 'clans/C1/members/admin'),
      clanMemberDoc('admin', { personId: 'p_admin', branchKey: 'chi 1' }),
    );
    await setDoc(
      doc(f, 'clans/C1/members/mgr2'),
      clanMemberDoc('manager', { personId: 'p_mgr2', branchKey: 'chi 2' }),
    );
    await setDoc(
      doc(f, 'clans/C1/members/mgrEmpty'),
      clanMemberDoc('manager', { personId: 'p_mgr_empty', branchKey: '' }),
    );
    await setDoc(
      doc(f, 'clans/C1/members/sec'),
      clanMemberDoc('member', {
        personId: 'p_sec',
        duties: ['secretary'],
        branchKey: 'chi 1',
      }),
    );
    await setDoc(
      doc(f, 'clans/C1/members/tres'),
      clanMemberDoc('member', {
        personId: 'p_tres',
        duties: ['treasurer'],
        branchKey: 'chi 1',
      }),
    );
    await setDoc(
      doc(f, 'clans/C1/members/sch'),
      clanMemberDoc('member', {
        personId: 'p_sch',
        duties: ['scholarship'],
        branchKey: 'chi 1',
      }),
    );
    await setDoc(
      doc(f, 'clans/C1/members/rites'),
      clanMemberDoc('member', {
        personId: 'p_rites',
        duties: ['rites'],
        branchKey: 'chi 1',
      }),
    );
    await setDoc(
      doc(f, 'clans/C1/members/member'),
      clanMemberDoc('member', { personId: 'p_mem', branchKey: 'chi 2' }),
    );
    await setDoc(
      doc(f, 'clans/C1/members/dual'),
      clanMemberDoc('member', { personId: 'p_dual_clan', branchKey: 'chi 2' }),
    );
    await setDoc(
      doc(f, 'clans/C1/members/viewer'),
      clanMemberDoc('viewer', { personId: 'p_view', branchKey: 'chi 2' }),
    );
    await setDoc(
      doc(f, 'clans/C1/members/badViewer'),
      clanMemberDoc('viewer', {
        personId: 'p_bad_view',
        duties: ['treasurer', 'scholarship', 'secretary', 'rites'],
        branchKey: 'chi 2',
      }),
    );
    await setDoc(doc(f, 'users/admin'), { clanId: 'C1' });
    await setDoc(doc(f, 'users/member'), { clanId: 'C1' });

    // Cây gia phả C1.
    await setDoc(doc(f, 'clans/C1/clanPersons/p_c2'), {
      id: 'p_c2',
      name: 'Ông Hai Chi 2',
      branch: 'Chi 2 (Thứ)',
      branchKey: 'chi 2',
      parentId: 'p_root',
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_c3'), {
      id: 'p_c3',
      name: 'Ông Ba Chi 3',
      branch: 'Chi 3',
      branchKey: 'chi 3',
      parentId: 'p_root',
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_unbranched'), {
      id: 'p_unbranched',
      name: 'Người Chưa Xếp Chi',
      branch: '',
      branchKey: '',
      parentId: 'p_root',
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_mem'), {
      id: 'p_mem',
      name: 'Nguyễn Thành Viên',
      branch: 'Chi 2',
      branchKey: 'chi 2',
      parentId: 'p_c2',
      phone: '0901111222',
      biography: 'Cũ',
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_child'), {
      id: 'p_child',
      name: 'Bé Con',
      branch: 'Chi 2',
      branchKey: 'chi 2',
      parentId: 'p_mem',
      phone: '',
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_view'), {
      id: 'p_view',
      name: 'Người Chỉ Xem',
      branch: 'Chi 2',
      branchKey: 'chi 2',
      parentId: 'p_c2',
      phone: '0901234567',
    });

    await setDoc(doc(f, 'clans/C1/clanEdges/PC_p_c2_p_mem'), {
      id: 'PC_p_c2_p_mem',
      from: 'p_c2',
      to: 'p_mem',
      type: 'PARENT_CHILD',
    });
    await setDoc(doc(f, 'clans/C1/clanEdges/PC_p_c3_p_other'), {
      id: 'PC_p_c3_p_other',
      from: 'p_c3',
      to: 'p_other',
      type: 'PARENT_CHILD',
    });
    await setDoc(doc(f, 'clans/C1/treeEdits/te_1'), {
      id: 'te_1',
      atIso: at,
      byName: 'Admin',
      personId: 'p_c2',
      personName: 'Ông Hai Chi 2',
      action: 'add',
    });

    await setDoc(doc(f, 'clans/C1/treeChanges/tc_c2'), {
      id: 'tc_c2',
      personId: 'p_c2',
      requesterId: 'p_mem',
      kind: 'structure',
      note: 'Sửa cha/mẹ',
      status: 'pending',
    });
    await setDoc(doc(f, 'clans/C1/treeChanges/tc_c3'), {
      id: 'tc_c3',
      personId: 'p_c3',
      requesterId: 'p_mem',
      kind: 'remove',
      note: 'Trùng',
      status: 'pending',
    });
    await setDoc(doc(f, 'clans/C1/treeChanges/tc_done'), {
      id: 'tc_done',
      personId: 'p_c2',
      requesterId: 'p_mem',
      kind: 'structure',
      note: 'Đã xong',
      status: 'approved',
    });

    await setDoc(doc(f, 'clans/C1/claimRequests/cl_c2'), {
      id: 'cl_c2',
      spaceType: 'clan',
      targetPersonId: 'p_c2',
      requesterAccountId: 'member',
      matchReason: 'Khớp SĐT',
      status: 'pending',
    });
    await setDoc(doc(f, 'clans/C1/claimRequests/cl_c3'), {
      id: 'cl_c3',
      spaceType: 'clan',
      targetPersonId: 'p_c3',
      requesterAccountId: 'member',
      matchReason: 'Khớp SĐT',
      status: 'pending',
    });
    await setDoc(doc(f, 'clans/C1/claimRequests/cl_done'), {
      id: 'cl_done',
      spaceType: 'clan',
      targetPersonId: 'p_c2',
      requesterAccountId: 'member',
      matchReason: 'Khớp SĐT',
      status: 'approved',
    });

    // Quỹ họ C1.
    await setDoc(doc(f, 'clans/C1/fundCampaigns/camp_open'), {
      id: 'camp_open',
      title: 'Giỗ tổ 2026',
      closed: false,
    });
    await setDoc(doc(f, 'clans/C1/fundCampaigns/camp_closed'), {
      id: 'camp_closed',
      title: 'Đợt cũ đã đóng',
      closed: true,
    });
    await setDoc(doc(f, 'clans/C1/fundEntries/fe_pending'), {
      id: 'fe_pending',
      campaignId: 'camp_open',
      kind: 'in',
      personName: 'Thành Viên',
      amount: 300000,
      confirmed: false,
      confirmedBy: '',
    });
    await setDoc(doc(f, 'clans/C1/fundEntries/fe_confirmed'), {
      id: 'fe_confirmed',
      campaignId: 'camp_open',
      kind: 'in',
      personName: 'Admin',
      amount: 500000,
      confirmed: true,
      confirmedBy: 'Admin',
    });

    // Khuyến học & lịch & việc họ C1.
    await setDoc(doc(f, 'clans/C1/scholarshipSubmissions/ss_pending'), {
      id: 'ss_pending',
      roundId: 'sr_1',
      personId: 'p_child',
      studentName: 'Bé Con',
      schoolYear: '2026–2027',
      submittedById: 'p_mem',
      achievement: 'HSG',
      category: 'hsg_tinh',
      photoPath: null,
      status: 'pending',
      reviewNote: '',
      submittedAtIso: at,
    });
    await setDoc(doc(f, 'clans/C1/scholarshipSubmissions/ss_rejected'), {
      id: 'ss_rejected',
      roundId: 'sr_1',
      personId: 'p_child',
      studentName: 'Bé Con',
      schoolYear: '2026–2027',
      submittedById: 'p_mem',
      achievement: 'HSG',
      category: 'hsg_tinh',
      photoPath: null,
      status: 'rejected',
      reviewNote: 'Thiếu ảnh',
      submittedAtIso: at,
    });
    await setDoc(doc(f, 'clans/C1/scholarshipSubmissions/ss_other'), {
      id: 'ss_other',
      roundId: 'sr_1',
      personId: 'p_other',
      studentName: 'Cháu Khác',
      schoolYear: '2026–2027',
      submittedById: 'p_other',
      achievement: 'HSG',
      category: 'hsg_huyen',
      photoPath: null,
      status: 'rejected',
      reviewNote: 'Thiếu',
      submittedAtIso: at,
    });

    await setDoc(doc(f, 'clans/C1/tasks/t1'), {
      id: 't1',
      title: 'Dọn từ đường',
      spaceOwner: 'clan',
    });
    await setDoc(doc(f, 'clans/C1/spaceSettings/value'), {
      value: { name: 'Họ Nguyễn' },
    });
    await setDoc(doc(f, 'clans/C1/eventRsvps/rsvp_mem'), {
      id: 'rsvp_mem',
      eventId: 'ev1',
      personId: 'p_mem',
      status: 'going',
    });
    await setDoc(doc(f, 'clans/C1/eventRsvps/rsvp_other'), {
      id: 'rsvp_other',
      eventId: 'ev1',
      personId: 'p_c2',
      status: 'going',
    });

    // Họ C2.
    await setDoc(doc(f, 'clans/C2'), {
      name: 'Họ Trần',
      createdBy: 'adminC2',
      createdAt: at,
    });
    await setDoc(
      doc(f, 'clans/C2/members/adminC2'),
      clanMemberDoc('admin', { personId: 'p_admin2', branchKey: 'chi 1' }),
    );
    await setDoc(doc(f, 'clans/C2/clanPersons/p_other2'), {
      id: 'p_other2',
      name: 'Cụ Trần',
      branchKey: 'chi 1',
    });

    // Mã mời họ.
    await setDoc(doc(f, 'clanInvites/CGOOD'), clanInviteDoc('C1'));
    await setDoc(
      doc(f, 'clanInvites/CVIEW'),
      clanInviteDoc('C1', { presetLevel: 'viewer' }),
    );
    await setDoc(
      doc(f, 'clanInvites/CTARGET'),
      clanInviteDoc('C1', {
        createdBy: 'mgr2',
        maxUses: 1,
        targetPersonId: 'p_c2',
      }),
    );
    await setDoc(
      doc(f, 'clanInvites/COLD'),
      clanInviteDoc('C1', { expiresAtMs: Date.now() - DAY }),
    );
    await setDoc(
      doc(f, 'clanInvites/CFULL'),
      clanInviteDoc('C1', { uses: 2, maxUses: 2 }),
    );
    await setDoc(
      doc(f, 'clanInvites/COTHER'),
      clanInviteDoc('C2', { createdBy: 'adminC2' }),
    );
  });
});

describe('Người ngoài họ', () => {
  it('chưa đăng nhập không đọc được họ hay mã mời', async () => {
    await assertFails(getDoc(doc(anon(), 'clans/C1')));
    await assertFails(getDoc(doc(anon(), 'clans/C1/clanPersons/p_c2')));
    await assertFails(getDoc(doc(anon(), 'clanInvites/CGOOD')));
  });

  it('người lạ không đọc, list hay ghi dữ liệu họ C1', async () => {
    const f = db('stranger');
    await assertFails(getDoc(doc(f, 'clans/C1/clanPersons/p_c2')));
    await assertFails(getDocs(collection(f, 'clans/C1/clanPersons')));
    await assertFails(getDoc(doc(f, 'clans/C1/tasks/t1')));
    await assertFails(
      setDoc(doc(f, 'clans/C1/clanPersons/p_hack'), {
        id: 'p_hack',
        name: 'Hack',
        ...stamp(),
      }),
    );
  });

  it('thành viên nhà F1 không ở họ C1 cũng không đọc/ghi được C1', async () => {
    const f = db('famOnly');
    await assertFails(getDoc(doc(f, 'clans/C1')));
    await assertFails(getDoc(doc(f, 'clans/C1/clanPersons/p_c2')));
    await assertFails(getDocs(collection(f, 'clans/C1/clanPersons')));
    await assertFails(
      setDoc(doc(f, 'clans/C1/tasks/t_hack'), { id: 't_hack', ...stamp() }),
    );
  });

  it('quản trị họ khác (C2) không đọc/ghi được C1', async () => {
    const f = db('adminC2');
    await assertFails(getDoc(doc(f, 'clans/C1/clanPersons/p_c2')));
    await assertFails(
      setDoc(doc(f, 'clans/C1/members/adminC2'), clanMemberDoc('admin')),
    );
  });

  it('collection lạ hoặc lồng sâu dưới clans/C1 bị chặn kể cả với admin', async () => {
    const f = db('admin');
    await assertFails(
      setDoc(doc(f, 'clans/C1/rogue/x'), { a: 1, ...stamp() }),
    );
    await assertFails(getDoc(doc(f, 'clans/C1/rogue/x')));
    await assertFails(
      setDoc(doc(f, 'clans/C1/tasks/t1/sub/x'), { a: 1, ...stamp() }),
    );
  });
});

describe('Thành viên họ, Chỉ xem (viewer) và tự sửa tên / hồ sơ', () => {
  it('thành viên và viewer đọc được cây, quỹ, việc họ', async () => {
    for (const uid of ['member', 'viewer']) {
      const f = db(uid);
      await assertSucceeds(getDoc(doc(f, 'clans/C1')));
      await assertSucceeds(getDocs(collection(f, 'clans/C1/members')));
      await assertSucceeds(getDocs(collection(f, 'clans/C1/clanPersons')));
      await assertSucceeds(getDoc(doc(f, 'clans/C1/fundEntries/fe_confirmed')));
      await assertSucceeds(getDoc(doc(f, 'clans/C1/tasks/t1')));
    }
  });

  it('thành viên chỉ sửa được ô nhỏ của chính mình và con, không sửa người khác hay parentId', async () => {
    const f = db('member');
    await assertSucceeds(
      updateDoc(doc(f, 'clans/C1/clanPersons/p_mem'), {
        phone: '0988777666',
        biography: 'Tiểu sử mới',
        portraitPath: '/tmp/me.jpg',
        shareContactWithClan: true,
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(f, 'clans/C1/clanPersons/p_child'), {
        phone: '0911222333',
        ...stamp(),
      }),
    );

    // Không đổi được tên, parentId, chức danh, branchKey, hay người khác.
    await assertFails(
      updateDoc(doc(f, 'clans/C1/clanPersons/p_mem'), {
        name: 'Tự Đổi Tên',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(f, 'clans/C1/clanPersons/p_mem'), {
        parentId: 'p_c3',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(f, 'clans/C1/clanPersons/p_mem'), {
        traditionalTitle: 'Trưởng họ',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(f, 'clans/C1/clanPersons/p_c2'), {
        phone: '0900000000',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(f, 'clans/C1/clanPersons/p_new'), {
        id: 'p_new',
        name: 'Mới',
        branchKey: 'chi 2',
        ...stamp(),
      }),
    );
    await assertFails(deleteDoc(doc(f, 'clans/C1/clanPersons/p_mem')));
  });

  it('viewer hoàn toàn chỉ đọc trên clanPersons (kể cả chính mình), dù có duties rác trong DB', async () => {
    const f = db('viewer');
    await assertFails(
      updateDoc(doc(f, 'clans/C1/clanPersons/p_view'), {
        phone: '0999999999',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(f, 'clans/C1/clanPersons/p_new'), {
        id: 'p_new',
        name: 'Mới',
        ...stamp(),
      }),
    );

    // badViewer dù có duties trong DB cũng không được vượt quyền viewer.
    const bad = db('badViewer');
    await assertFails(
      setDoc(doc(bad, 'clans/C1/fundAccount/value'), {
        value: { bankBin: '970415', accountNo: '123', accountName: 'Fake' },
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(bad, 'clans/C1/scholarshipRounds/sr_bad'), {
        id: 'sr_bad',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(bad, 'clans/C1/heritageArticles/ha_bad'), {
        id: 'ha_bad',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(bad, 'clans/C1/clanPersons/p_c2'), {
        name: 'Sửa',
        ...stamp(),
      }),
    );
  });

  it('member và viewer tự sửa tên trên members/{uid}; chặn tên rỗng hoặc đổi level/duties/personId', async () => {
    for (const uid of ['member', 'viewer']) {
      const f = db(uid);
      await assertSucceeds(
        updateDoc(doc(f, `clans/C1/members/${uid}`), {
          name: 'Tên Mới Hợp Lệ',
          ...stamp(),
        }),
      );
      await assertSucceeds(
        setDoc(
          doc(f, `clans/C1/members/${uid}`),
          { name: 'Tên Merge', ...stamp() },
          { merge: true },
        ),
      );
      await assertFails(
        updateDoc(doc(f, `clans/C1/members/${uid}`), {
          name: '',
          ...stamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(f, `clans/C1/members/${uid}`), {
          name: '   ',
          ...stamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(f, `clans/C1/members/${uid}`), {
          name: 123 as unknown as string,
          ...stamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(f, `clans/C1/members/${uid}`), {
          name: 'Tên Mới',
          level: 'admin',
          ...stamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(f, `clans/C1/members/${uid}`), {
          name: 'Tên Mới',
          duties: ['treasurer'],
          ...stamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(f, `clans/C1/members/${uid}`), {
          personId: 'p_c2',
          ...stamp(),
        }),
      );
      await assertFails(
        updateDoc(doc(f, `clans/C1/members/${uid}`), {
          name: 'Tên Mới',
          personId: 'p_c2',
          ...stamp(),
        }),
      );
    }
    await assertFails(
      updateDoc(doc(db('member'), 'clans/C1/members/viewer'), {
        name: 'Đổi Hộ',
        ...stamp(),
      }),
    );
  });

  it('member non-viewer tự sửa avatarPath đúng prefix họ <= 512 ký tự hoặc null; chặn vượt độ dài/khác họ/đường dẫn lạ; viewer bị chặn sửa avatarPath', async () => {
    const mem = db('member');
    await assertSucceeds(
      updateDoc(doc(mem, 'clans/C1/members/member'), {
        avatarPath: 'storage:clans/C1/media/genealogy/p_mem/a.jpg',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(mem, 'clans/C1/members/member'), {
        name: 'Thành Viên Có Ảnh',
        avatarPath: 'storage:clans/C1/media/genealogy/p_mem/b.jpg',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(mem, 'clans/C1/members/member'), {
        avatarPath: null,
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(mem, 'clans/C1/members/member'), {
        avatarPath: 999 as unknown as string,
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(mem, 'clans/C1/members/member'), {
        avatarPath: `storage:clans/C1/media/genealogy/p_mem/${'a'.repeat(500)}.jpg`,
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(mem, 'clans/C1/members/member'), {
        avatarPath: 'storage:clans/C2/media/genealogy/p_mem/other_clan.jpg',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(mem, 'clans/C1/members/member'), {
        avatarPath: 'storage:families/F1/media/avatars/p_mem/fam.jpg',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(mem, 'clans/C1/members/member'), {
        avatarPath: 'storage:clans/C1/media/fund/fe1/receipt.jpg',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(mem, 'clans/C1/members/member'), {
        avatarPath: 'https://example.com/evil.jpg',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(mem, 'clans/C1/members/member'), {
        avatarPath: 'local_media:m_123',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(mem, 'clans/C1/members/member'), {
        avatarPath: 'storage:clans/C1/media/genealogy/p_mem/c.jpg',
        level: 'admin',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(mem, 'clans/C1/members/viewer'), {
        avatarPath: 'storage:clans/C1/media/genealogy/p_view/hack.jpg',
        ...stamp(),
      }),
    );

    const view = db('viewer');
    await assertFails(
      updateDoc(doc(view, 'clans/C1/members/viewer'), {
        avatarPath: 'storage:clans/C1/media/genealogy/p_view/a.jpg',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(view, 'clans/C1/members/viewer'), {
        name: 'Viewer Mới',
        avatarPath: null,
        ...stamp(),
      }),
    );
  });

  it('treeEdits: mọi cấp trừ viewer chỉ tạo mới, không sửa hay xoá (kể cả admin)', async () => {
    const newEdit = {
      id: 'te_new',
      atIso: '2026-12-05T00:00:00Z',
      byName: 'Thành Viên',
      personId: 'p_mem',
      personName: 'Thành Viên',
      action: 'edit',
    };
    await assertSucceeds(
      setDoc(doc(db('member'), 'clans/C1/treeEdits/te_new'), {
        ...newEdit,
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('viewer'), 'clans/C1/treeEdits/te_view'), {
        ...newEdit,
        id: 'te_view',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(db('admin'), 'clans/C1/treeEdits/te_1'), {
        detail: 'Sửa',
        ...stamp(),
      }),
    );
    await assertFails(deleteDoc(doc(db('admin'), 'clans/C1/treeEdits/te_1')));
  });

  it('eventRsvps: thành viên chỉ ghi bản của mình, viewer bị chặn, admin ghi được mọi bản', async () => {
    const mem = db('member');
    await assertSucceeds(
      setDoc(doc(mem, 'clans/C1/eventRsvps/rsvp_new'), {
        id: 'rsvp_new',
        eventId: 'ev1',
        personId: 'p_mem',
        status: 'going',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(mem, 'clans/C1/eventRsvps/rsvp_mem'), {
        status: 'maybe',
        ...stamp(),
      }),
    );
    await assertSucceeds(deleteDoc(doc(mem, 'clans/C1/eventRsvps/rsvp_mem')));
    await assertFails(
      setDoc(doc(mem, 'clans/C1/eventRsvps/rsvp_spoof'), {
        id: 'rsvp_spoof',
        eventId: 'ev1',
        personId: 'p_c2',
        status: 'going',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(mem, 'clans/C1/eventRsvps/rsvp_other'), {
        status: 'declined',
        ...stamp(),
      }),
    );
    await assertFails(deleteDoc(doc(mem, 'clans/C1/eventRsvps/rsvp_other')));
    await assertFails(
      setDoc(doc(db('viewer'), 'clans/C1/eventRsvps/rsvp_v'), {
        id: 'rsvp_v',
        eventId: 'ev1',
        personId: 'p_view',
        status: 'going',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(db('admin'), 'clans/C1/eventRsvps/rsvp_other'), {
        status: 'maybe',
        ...stamp(),
      }),
    );
  });

  it('tasks/plans/sharedNotes/eventInvitations/familyMessages/spaceInvites: admin và manager ghi được, member/viewer bị chặn; spaceSettings chỉ admin', async () => {
    const managerColls = [
      'tasks',
      'plans',
      'sharedNotes',
      'eventInvitations',
      'familyMessages',
      'spaceInvites',
    ];
    for (const c of managerColls) {
      await assertSucceeds(
        setDoc(doc(db('mgr2'), `clans/C1/${c}/doc_m`), {
          id: 'doc_m',
          ...stamp(),
        }),
      );
      await assertSucceeds(
        setDoc(doc(db('admin'), `clans/C1/${c}/doc_a`), {
          id: 'doc_a',
          ...stamp(),
        }),
      );
      await assertFails(
        setDoc(doc(db('member'), `clans/C1/${c}/doc_u`), {
          id: 'doc_u',
          ...stamp(),
        }),
      );
      await assertFails(
        setDoc(doc(db('viewer'), `clans/C1/${c}/doc_v`), {
          id: 'doc_v',
          ...stamp(),
        }),
      );
    }

    await assertSucceeds(
      setDoc(doc(db('admin'), 'clans/C1/spaceSettings/value'), {
        value: { name: 'Họ Nguyễn Mới' },
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('mgr2'), 'clans/C1/spaceSettings/value'), {
        value: { name: 'Hack' },
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('sec'), 'clans/C1/spaceSettings/value'), {
        value: { name: 'Hack' },
        ...stamp(),
      }),
    );
  });
});

describe('Nếp giỗ của họ (DEC-036)', () => {
  it('Ban lễ nghi chỉ đổi được nếp giỗ trong cài đặt họ, không đổi gì khác', async () => {
    const baseValue = {
      name: 'Họ Nguyễn',
      anniversaryRemindDaysBefore: 3,
      anniversaryLeapRule: 'regular',
      anniversaryObserve: 'exact',
    };
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'clans/C1/spaceSettings/value'), {
        value: baseValue,
      });
    });
    const ref = (uid: string) => doc(db(uid), 'clans/C1/spaceSettings/value');
    await assertSucceeds(
      updateDoc(ref('rites'), {
        value: {
          ...baseValue,
          anniversaryLeapRule: 'leap',
          anniversaryObserve: 'both',
        },
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(ref('rites'), {
        value: { ...baseValue, name: 'Hack' },
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(ref('rites'), {
        value: {
          ...baseValue,
          anniversaryObserve: 'exact',
          anniversaryRemindDaysBefore: 7,
        },
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(ref('rites'), { extraTopLevel: true, ...stamp() }),
    );
    await assertFails(
      updateDoc(ref('member'), {
        value: { ...baseValue, anniversaryObserve: 'exact' },
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(ref('viewer'), {
        value: { ...baseValue, anniversaryObserve: 'exact' },
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(ref('admin'), {
        value: { ...baseValue, anniversaryObserve: 'dayBefore' },
        ...stamp(),
      }),
    );
  });
});

describe('Biên tập chi (manager) và Thư ký gia phả (secretary)', () => {
  it('biên tập chi chỉ ghi/xoá clanPersons thuộc chi mình, không chuyển chi', async () => {
    const m = db('mgr2');
    await assertSucceeds(
      setDoc(doc(m, 'clans/C1/clanPersons/p_c2_new'), {
        id: 'p_c2_new',
        name: 'Cháu Chi 2',
        branch: 'Chi 2',
        branchKey: 'chi 2',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(m, 'clans/C1/clanPersons/p_c2'), {
        name: 'Ông Hai Chi 2 Mới',
        ...stamp(),
      }),
    );
    await assertSucceeds(deleteDoc(doc(m, 'clans/C1/clanPersons/p_c2_new')));

    // Chi 3 bị chặn: sửa, tạo mới, xoá, chuyển từ chi 3 -> chi 2, hoặc chi 2 -> chi 3.
    await assertFails(
      updateDoc(doc(m, 'clans/C1/clanPersons/p_c3'), {
        name: 'Sửa Chi 3',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(m, 'clans/C1/clanPersons/p_c3_new'), {
        id: 'p_c3_new',
        name: 'Thêm Chi 3',
        branchKey: 'chi 3',
        ...stamp(),
      }),
    );
    await assertFails(deleteDoc(doc(m, 'clans/C1/clanPersons/p_c3')));
    await assertFails(
      updateDoc(doc(m, 'clans/C1/clanPersons/p_c3'), {
        branch: 'Chi 2',
        branchKey: 'chi 2',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(m, 'clans/C1/clanPersons/p_c2'), {
        branch: 'Chi 3',
        branchKey: 'chi 3',
        ...stamp(),
      }),
    );

    // Manager chưa gắn chi (branchKey: '') không sửa được người chưa xếp chi.
    await assertFails(
      updateDoc(doc(db('mgrEmpty'), 'clans/C1/clanPersons/p_unbranched'), {
        name: 'Sửa Trái Phép',
        ...stamp(),
      }),
    );
  });

  it('biên tập chi tạo/sửa/xoá clanEdges khi cả hai đầu thuộc chi mình, bị chặn khi chạm chi khác', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'clans/C1/clanPersons/p_kid'), {
        id: 'p_kid',
        name: 'Bé Chi 2',
        branch: 'Chi 2',
        branchKey: 'chi 2',
        parentId: 'p_c2',
      });
    });

    const m = db('mgr2');
    await assertSucceeds(
      setDoc(doc(m, 'clans/C1/clanEdges/PC_p_c2_p_kid'), {
        id: 'PC_p_c2_p_kid',
        from: 'p_c2',
        to: 'p_kid',
        type: 'PARENT_CHILD',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(m, 'clans/C1/clanEdges/PC_p_c2_p_mem'), {
        adopted: true,
        ...stamp(),
      }),
    );
    await assertSucceeds(
      deleteDoc(doc(m, 'clans/C1/clanEdges/PC_p_c2_p_kid')),
    );

    // Cùng lô writeBatch thêm người chi 2 và nối cạnh tới người đó vẫn được phép.
    const b = writeBatch(m);
    b.set(doc(m, 'clans/C1/clanPersons/p_kid_batch'), {
      id: 'p_kid_batch',
      name: 'Bé Trong Lô',
      branch: 'Chi 2',
      branchKey: 'chi 2',
      parentId: 'p_c2',
      ...stamp(),
    });
    b.set(doc(m, 'clans/C1/clanEdges/PC_p_c2_p_kid_batch'), {
      id: 'PC_p_c2_p_kid_batch',
      from: 'p_c2',
      to: 'p_kid_batch',
      type: 'PARENT_CHILD',
      ...stamp(),
    });
    await assertSucceeds(b.commit());

    // Chặn đầu kia (to) ở chi khác hoặc không tồn tại, và chặn đổi from/to khi update.
    await assertFails(
      setDoc(doc(m, 'clans/C1/clanEdges/PC_p_c2_p_c3'), {
        id: 'PC_p_c2_p_c3',
        from: 'p_c2',
        to: 'p_c3',
        type: 'PARENT_CHILD',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(m, 'clans/C1/clanEdges/PC_p_c3_p_kid'), {
        id: 'PC_p_c3_p_kid',
        from: 'p_c3',
        to: 'p_kid',
        type: 'PARENT_CHILD',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(m, 'clans/C1/clanEdges/PC_p_c2_p_mem'), {
        from: 'p_c3',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(m, 'clans/C1/clanEdges/PC_p_c2_p_mem'), {
        to: 'p_c3',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(m, 'clans/C1/clanEdges/PC_p_c3_p_other'), {
        adopted: true,
        ...stamp(),
      }),
    );
    await assertFails(
      deleteDoc(doc(m, 'clans/C1/clanEdges/PC_p_c3_p_other')),
    );
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'clans/C1/clanEdges/PC_p_c2_p_c3_seeded'), {
        id: 'PC_p_c2_p_c3_seeded',
        from: 'p_c2',
        to: 'p_c3',
        type: 'PARENT_CHILD',
      });
    });
    await assertFails(
      deleteDoc(doc(m, 'clans/C1/clanEdges/PC_p_c2_p_c3_seeded')),
    );
    await assertFails(
      setDoc(doc(db('member'), 'clans/C1/clanEdges/PC_p_mem_p_kid'), {
        id: 'PC_p_mem_p_kid',
        from: 'p_mem',
        to: 'p_kid',
        type: 'PARENT_CHILD',
        ...stamp(),
      }),
    );
  });

  it('biên tập chi duyệt treeChanges thuộc chi mình; claimRequests chỉ admin được duyệt', async () => {
    const m = db('mgr2');
    await assertSucceeds(
      updateDoc(doc(m, 'clans/C1/treeChanges/tc_c2'), {
        status: 'approved',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(m, 'clans/C1/claimRequests/cl_c2'), {
        status: 'rejected',
        ...stamp(),
      }),
    );

    // Chi 3 bị chặn.
    await assertFails(
      updateDoc(doc(m, 'clans/C1/treeChanges/tc_c3'), {
        status: 'approved',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(m, 'clans/C1/claimRequests/cl_c3'), {
        status: 'approved',
        ...stamp(),
      }),
    );

    // Không sửa được trường khác, trạng thái không hợp lệ, bản đã xử lý, hay xoá.
    await assertFails(
      updateDoc(doc(m, 'clans/C1/treeChanges/tc_c3'), {
        personId: 'p_c2',
        status: 'approved',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(m, 'clans/C1/claimRequests/cl_c3'), {
        targetPersonId: 'p_c2',
        status: 'approved',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(m, 'clans/C1/treeChanges/tc_done'), {
        status: 'rejected',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(m, 'clans/C1/claimRequests/cl_done'), {
        status: 'rejected',
        ...stamp(),
      }),
    );
    await assertFails(deleteDoc(doc(m, 'clans/C1/treeChanges/tc_done')));
    await assertFails(deleteDoc(doc(m, 'clans/C1/claimRequests/cl_done')));
  });

  it('thư ký gia phả (secretary) ghi được mọi chi trên clanPersons/clanEdges và duyệt treeChanges mọi chi; không duyệt claimRequests', async () => {
    const s = db('sec');
    await assertSucceeds(
      updateDoc(doc(s, 'clans/C1/clanPersons/p_c3'), {
        name: 'Ông Ba Đã Sửa',
        branch: 'Chi 2',
        branchKey: 'chi 2',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      setDoc(doc(s, 'clans/C1/clanPersons/p_c3_new'), {
        id: 'p_c3_new',
        name: 'Mới Chi 3',
        branchKey: 'chi 3',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      setDoc(doc(s, 'clans/C1/clanEdges/PC_p_c3_p_new'), {
        id: 'PC_p_c3_p_new',
        from: 'p_c3',
        to: 'p_c3_new',
        type: 'PARENT_CHILD',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(s, 'clans/C1/treeChanges/tc_c3'), {
        status: 'approved',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(s, 'clans/C1/claimRequests/cl_c3'), {
        status: 'approved',
        ...stamp(),
      }),
    );
    // Thư ký không phải admin nên không sửa được note khi duyệt treeChanges, không sửa/xoá claimRequests.
    await assertFails(
      updateDoc(doc(s, 'clans/C1/treeChanges/tc_c2'), {
        status: 'approved',
        note: 'Giả mạo',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(s, 'clans/C1/claimRequests/cl_c2'), {
        status: 'approved',
        matchReason: 'Giả mạo',
        ...stamp(),
      }),
    );
    await assertFails(deleteDoc(doc(s, 'clans/C1/claimRequests/cl_done')));

    // Admin xoá và sửa mọi trường được (gồm duyệt claimRequests).
    await assertSucceeds(
      updateDoc(doc(db('admin'), 'clans/C1/claimRequests/cl_c2'), {
        status: 'approved',
        matchReason: 'Admin xác minh',
        ...stamp(),
      }),
    );
    await assertSucceeds(deleteDoc(doc(db('admin'), 'clans/C1/treeChanges/tc_done')));
  });
});

describe('Đề nghị sửa cây (treeChanges) và Nhận hồ sơ (claimRequests)', () => {
  it('thành viên tạo được đề nghị/claim pending của chính mình; bị chặn khi giả mạo hay đặt sẵn approved', async () => {
    const m = db('member');
    await assertSucceeds(
      setDoc(doc(m, 'clans/C1/treeChanges/tc_new'), {
        id: 'tc_new',
        personId: 'p_c2',
        requesterId: 'p_mem',
        kind: 'structure',
        note: 'Sửa đời',
        status: 'pending',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(m, 'clans/C1/treeChanges/tc_spoof'), {
        id: 'tc_spoof',
        personId: 'p_c2',
        requesterId: 'p_other',
        kind: 'structure',
        status: 'pending',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(m, 'clans/C1/treeChanges/tc_app'), {
        id: 'tc_app',
        personId: 'p_c2',
        requesterId: 'p_mem',
        kind: 'structure',
        status: 'approved',
        ...stamp(),
      }),
    );

    await assertSucceeds(
      setDoc(doc(m, 'clans/C1/claimRequests/cl_new'), {
        id: 'cl_new',
        spaceType: 'clan',
        targetPersonId: 'p_c2',
        requesterAccountId: 'member',
        matchReason: 'Khớp SĐT',
        status: 'pending',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(m, 'clans/C1/claimRequests/cl_spoof'), {
        id: 'cl_spoof',
        spaceType: 'clan',
        targetPersonId: 'p_c2',
        requesterAccountId: 'uid_fake',
        matchReason: 'Khớp SĐT',
        status: 'pending',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(m, 'clans/C1/claimRequests/cl_app'), {
        id: 'cl_app',
        spaceType: 'clan',
        targetPersonId: 'p_c2',
        requesterAccountId: 'member',
        matchReason: 'Khớp SĐT',
        status: 'approved',
        ...stamp(),
      }),
    );

    // viewer bị chặn tạo cả hai.
    await assertFails(
      setDoc(doc(db('viewer'), 'clans/C1/treeChanges/tc_v'), {
        id: 'tc_v',
        personId: 'p_c2',
        requesterId: 'p_view',
        kind: 'other',
        status: 'pending',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('viewer'), 'clans/C1/claimRequests/cl_v'), {
        id: 'cl_v',
        spaceType: 'clan',
        targetPersonId: 'p_c2',
        requesterAccountId: 'viewer',
        status: 'pending',
        ...stamp(),
      }),
    );
  });
});

describe('Quỹ họ (fundAccount, fundCampaigns, expenses, categoryBudgets, fundEntries)', () => {
  it('chỉ thủ quỹ (hoặc admin) ghi được fundAccount, fundCampaigns, expenses, categoryBudgets', async () => {
    for (const c of [
      'fundAccount',
      'fundCampaigns',
      'expenses',
      'categoryBudgets',
    ]) {
      await assertSucceeds(
        setDoc(doc(db('tres'), `clans/C1/${c}/d_tres`), {
          id: 'd_tres',
          ...stamp(),
        }),
      );
      await assertSucceeds(
        setDoc(doc(db('admin'), `clans/C1/${c}/d_adm`), {
          id: 'd_adm',
          ...stamp(),
        }),
      );
      await assertFails(
        setDoc(doc(db('mgr2'), `clans/C1/${c}/d_mgr`), {
          id: 'd_mgr',
          ...stamp(),
        }),
      );
      await assertFails(
        setDoc(doc(db('sch'), `clans/C1/${c}/d_sch`), {
          id: 'd_sch',
          ...stamp(),
        }),
      );
      await assertFails(
        setDoc(doc(db('member'), `clans/C1/${c}/d_mem`), {
          id: 'd_mem',
          ...stamp(),
        }),
      );
      await assertFails(
        setDoc(doc(db('viewer'), `clans/C1/${c}/d_view`), {
          id: 'd_view',
          ...stamp(),
        }),
      );
    }
  });

  it('thành viên tạo được khoản in chưa xác nhận ở đợt mở; bị chặn ở đợt đóng, khoản xác nhận sẵn, khoản out và với viewer', async () => {
    const m = db('member');
    await assertSucceeds(
      setDoc(doc(m, 'clans/C1/fundEntries/fe_in_ok'), {
        id: 'fe_in_ok',
        campaignId: 'camp_open',
        kind: 'in',
        personName: 'Thành Viên',
        personId: 'p_mem',
        amount: 200000,
        voidOf: null,
        confirmed: false,
        confirmedBy: '',
        ...stamp(),
      }),
    );

    // Đợt đã đóng -> chặn (khoản đủ trường như khoản hợp lệ ở trên, chỉ khác đợt).
    await assertFails(
      setDoc(doc(m, 'clans/C1/fundEntries/fe_in_closed'), {
        id: 'fe_in_closed',
        campaignId: 'camp_closed',
        kind: 'in',
        personName: 'Thành Viên',
        personId: 'p_mem',
        amount: 200000,
        voidOf: null,
        confirmed: false,
        confirmedBy: '',
        ...stamp(),
      }),
    );
    // Đợt không tồn tại -> chặn.
    await assertFails(
      setDoc(doc(m, 'clans/C1/fundEntries/fe_in_missing'), {
        id: 'fe_in_missing',
        campaignId: 'camp_missing',
        kind: 'in',
        personName: 'Thành Viên',
        personId: 'p_mem',
        amount: 200000,
        voidOf: null,
        confirmed: false,
        confirmedBy: '',
        ...stamp(),
      }),
    );
    // Xác nhận sẵn -> chặn.
    await assertFails(
      setDoc(doc(m, 'clans/C1/fundEntries/fe_in_conf'), {
        id: 'fe_in_conf',
        campaignId: 'camp_open',
        kind: 'in',
        amount: 200000,
        confirmed: true,
        ...stamp(),
      }),
    );
    // Khoản out -> chặn.
    await assertFails(
      setDoc(doc(m, 'clans/C1/fundEntries/fe_out_mem'), {
        id: 'fe_out_mem',
        campaignId: 'camp_open',
        kind: 'out',
        amount: 200000,
        confirmed: true,
        ...stamp(),
      }),
    );
    // Viewer -> chặn.
    await assertFails(
      setDoc(doc(db('viewer'), 'clans/C1/fundEntries/fe_in_view'), {
        id: 'fe_in_view',
        campaignId: 'camp_open',
        kind: 'in',
        amount: 200000,
        confirmed: false,
        ...stamp(),
      }),
    );

    // Ban khuyến học tạo được khoản chi (out), không tạo được khoản in đã xác nhận.
    await assertSucceeds(
      setDoc(doc(db('sch'), 'clans/C1/fundEntries/fe_sch_out'), {
        id: 'fe_sch_out',
        campaignId: 'camp_open',
        kind: 'out',
        amount: 500000,
        confirmed: true,
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('sch'), 'clans/C1/fundEntries/fe_sch_in_conf'), {
        id: 'fe_sch_in_conf',
        campaignId: 'camp_open',
        kind: 'in',
        amount: 500000,
        confirmed: true,
        ...stamp(),
      }),
    );
    // Ban khuyến học huỷ được khoản chi (out), không huỷ được khoản thu (in) hay mã không tồn tại.
    await assertSucceeds(
      setDoc(doc(db('sch'), 'clans/C1/fundEntries/fe_sch_void_ok'), {
        id: 'fe_sch_void_ok',
        campaignId: 'camp_open',
        kind: 'void',
        amount: 500000,
        voidOf: 'fe_sch_out',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('sch'), 'clans/C1/fundEntries/fe_sch_void_in'), {
        id: 'fe_sch_void_in',
        campaignId: 'camp_open',
        kind: 'void',
        amount: 200000,
        voidOf: 'fe_in_ok',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('sch'), 'clans/C1/fundEntries/fe_sch_void_missing'), {
        id: 'fe_sch_void_missing',
        campaignId: 'camp_open',
        kind: 'void',
        amount: 500000,
        voidOf: 'fe_nonexistent',
        ...stamp(),
      }),
    );
  });

  it('thành viên chỉ báo khoản của chính mình, số tiền nguyên dương, không kèm huỷ hay xác nhận (Gói 3, L2)', async () => {
    const m = db('member');
    const base = {
      campaignId: 'camp_open',
      kind: 'in',
      personName: 'Thành Viên',
      personId: 'p_mem',
      amount: 200000,
      confirmed: false,
      confirmedBy: '',
    };
    const bad: Array<[string, Record<string, unknown>]> = [
      ['fe_other', { personId: 'p_c2' }],
      ['fe_noid', { personId: '' }],
      ['fe_zero', { amount: 0 }],
      ['fe_neg', { amount: -50000 }],
      ['fe_frac', { amount: 1000.5 }],
      ['fe_str', { amount: '200000' }],
      ['fe_void', { voidOf: 'fe_confirmed' }],
      ['fe_by', { confirmedBy: 'Thủ Quỹ' }],
    ];
    for (const [id, patch] of bad) {
      await assertFails(
        setDoc(doc(m, `clans/C1/fundEntries/${id}`), { id, ...base, ...patch, ...stamp() }),
      );
    }
    const { personId: _drop, ...noPerson } = base;
    await assertFails(
      setDoc(doc(m, 'clans/C1/fundEntries/fe_missing_pid'), {
        id: 'fe_missing_pid',
        ...noPerson,
        ...stamp(),
      }),
    );
    await assertSucceeds(
      setDoc(doc(m, 'clans/C1/fundEntries/fe_mine'), { id: 'fe_mine', ...base, ...stamp() }),
    );
    // Thủ quỹ vẫn ghi hộ người khác.
    await assertSucceeds(
      setDoc(doc(db('tres'), 'clans/C1/fundEntries/fe_for_other'), {
        id: 'fe_for_other',
        ...base,
        personId: 'p_c2',
        confirmed: true,
        confirmedBy: 'Thủ Quỹ',
        ...stamp(),
      }),
    );
  });

  it('thủ quỹ/admin xác nhận được nhưng không đổi amount, không lật confirmed true->false, không ai xoá được', async () => {
    const t = db('tres');
    const a = db('admin');

    // Thủ quỹ tạo được mọi loại.
    await assertSucceeds(
      setDoc(doc(t, 'clans/C1/fundEntries/fe_tres_in'), {
        id: 'fe_tres_in',
        campaignId: 'camp_open',
        kind: 'in',
        amount: 100000,
        confirmed: true,
        ...stamp(),
      }),
    );

    // Không đổi được amount khi xác nhận, kể cả admin.
    await assertFails(
      updateDoc(doc(a, 'clans/C1/fundEntries/fe_pending'), {
        confirmed: true,
        confirmedBy: 'Admin',
        amount: 999999,
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(t, 'clans/C1/fundEntries/fe_pending'), {
        confirmed: true,
        confirmedBy: 'Thủ quỹ',
        amount: 999999,
        ...stamp(),
      }),
    );

    // Thành viên không tự xác nhận được.
    await assertFails(
      updateDoc(doc(db('member'), 'clans/C1/fundEntries/fe_pending'), {
        confirmed: true,
        confirmedBy: 'Tự duyệt',
        ...stamp(),
      }),
    );

    // Thủ quỹ xác nhận hợp lệ.
    await assertSucceeds(
      updateDoc(doc(t, 'clans/C1/fundEntries/fe_pending'), {
        confirmed: true,
        confirmedBy: 'Thủ quỹ',
        ...stamp(),
      }),
    );

    // Không đặt lại được confirmed: false, kể cả admin.
    await assertFails(
      updateDoc(doc(a, 'clans/C1/fundEntries/fe_confirmed'), {
        confirmed: false,
        confirmedBy: '',
        ...stamp(),
      }),
    );

    // Không ai xoá được, kể cả admin và thủ quỹ.
    await assertFails(deleteDoc(doc(t, 'clans/C1/fundEntries/fe_confirmed')));
    await assertFails(deleteDoc(doc(a, 'clans/C1/fundEntries/fe_confirmed')));
  });
});

describe('Khuyến học và Lễ nghi', () => {
  it('scholarshipRounds & scholarshipAwards chỉ ban khuyến học/admin ghi; heritageArticles & customEvents chỉ ban lễ nghi/admin ghi', async () => {
    for (const c of ['scholarshipRounds', 'scholarshipAwards']) {
      await assertSucceeds(
        setDoc(doc(db('sch'), `clans/C1/${c}/d1`), { id: 'd1', ...stamp() }),
      );
      await assertSucceeds(
        setDoc(doc(db('admin'), `clans/C1/${c}/d2`), { id: 'd2', ...stamp() }),
      );
      await assertFails(
        setDoc(doc(db('tres'), `clans/C1/${c}/d3`), { id: 'd3', ...stamp() }),
      );
      await assertFails(
        setDoc(doc(db('member'), `clans/C1/${c}/d4`), { id: 'd4', ...stamp() }),
      );
      await assertFails(
        setDoc(doc(db('viewer'), `clans/C1/${c}/d5`), { id: 'd5', ...stamp() }),
      );
    }

    for (const c of ['heritageArticles', 'customEvents']) {
      await assertSucceeds(
        setDoc(doc(db('rites'), `clans/C1/${c}/d1`), { id: 'd1', ...stamp() }),
      );
      await assertSucceeds(
        setDoc(doc(db('admin'), `clans/C1/${c}/d2`), { id: 'd2', ...stamp() }),
      );
      await assertFails(
        setDoc(doc(db('sch'), `clans/C1/${c}/d3`), { id: 'd3', ...stamp() }),
      );
      await assertFails(
        setDoc(doc(db('member'), `clans/C1/${c}/d4`), { id: 'd4', ...stamp() }),
      );
      await assertFails(
        setDoc(doc(db('viewer'), `clans/C1/${c}/d5`), { id: 'd5', ...stamp() }),
      );
    }
  });

  it('scholarshipSubmissions: thành viên nộp/rút pending và nộp lại rejected->pending; viewer bị chặn; ban khuyến học duyệt được', async () => {
    const m = db('member');
    await assertSucceeds(
      setDoc(doc(m, 'clans/C1/scholarshipSubmissions/ss_new'), {
        id: 'ss_new',
        roundId: 'sr_1',
        personId: 'p_child',
        studentName: 'Bé Con',
        schoolYear: '2026–2027',
        submittedById: 'p_mem',
        achievement: 'HSG Toán',
        category: 'hsg_tinh',
        photoPath: null,
        status: 'pending',
        reviewNote: '',
        submittedAtIso: '2026-12-05T00:00:00Z',
        ...stamp(),
      }),
    );

    // Không tự đặt status approved hoặc giả submittedById.
    await assertFails(
      setDoc(doc(m, 'clans/C1/scholarshipSubmissions/ss_bad1'), {
        id: 'ss_bad1',
        submittedById: 'p_mem',
        status: 'approved',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(m, 'clans/C1/scholarshipSubmissions/ss_bad2'), {
        id: 'ss_bad2',
        submittedById: 'p_other',
        status: 'pending',
        ...stamp(),
      }),
    );

    // Nộp lại bài bị trả lại (rejected -> pending).
    await assertSucceeds(
      updateDoc(doc(m, 'clans/C1/scholarshipSubmissions/ss_rejected'), {
        achievement: 'HSG Nhất tỉnh',
        category: 'hsg_qg',
        photoPath: '/tmp/cert.jpg',
        status: 'pending',
        reviewNote: '',
        submittedAtIso: '2026-12-05T01:00:00Z',
        ...stamp(),
      }),
    );

    // Bị chặn tự duyệt, đổi roundId, hay sửa bài người khác.
    await assertFails(
      updateDoc(doc(m, 'clans/C1/scholarshipSubmissions/ss_pending'), {
        status: 'approved',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(m, 'clans/C1/scholarshipSubmissions/ss_rejected'), {
        roundId: 'sr_other',
        status: 'pending',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(m, 'clans/C1/scholarshipSubmissions/ss_other'), {
        achievement: 'Sửa bài người khác',
        status: 'pending',
        ...stamp(),
      }),
    );

    // Thành viên xoá được pending của mình, không xoá được bài người khác.
    await assertSucceeds(
      deleteDoc(doc(m, 'clans/C1/scholarshipSubmissions/ss_pending')),
    );
    await assertFails(
      deleteDoc(doc(m, 'clans/C1/scholarshipSubmissions/ss_other')),
    );

    // Viewer bị chặn hoàn toàn.
    const v = db('viewer');
    await assertFails(
      setDoc(doc(v, 'clans/C1/scholarshipSubmissions/ss_v'), {
        id: 'ss_v',
        submittedById: 'p_view',
        status: 'pending',
        ...stamp(),
      }),
    );

    // Ban khuyến học duyệt được.
    await assertSucceeds(
      updateDoc(doc(db('sch'), 'clans/C1/scholarshipSubmissions/ss_new'), {
        status: 'approved',
        reviewNote: 'Hợp lệ',
        ...stamp(),
      }),
    );
  });
});

describe('Khuyến học: hồ sơ chỉ người nộp và ban đọc', () => {
  it('người nộp đọc hồ sơ của mình; người khác trong họ không đọc được; ban và quản trị đọc hết', async () => {
    const m = db('member');
    await assertSucceeds(getDoc(doc(m, 'clans/C1/scholarshipSubmissions/ss_pending')));
    await assertFails(getDoc(doc(m, 'clans/C1/scholarshipSubmissions/ss_other')));
    await assertSucceeds(
      getDocs(query(
        collection(m, 'clans/C1/scholarshipSubmissions'),
        where('submittedById', '==', 'p_mem'),
      )),
    );
    // Không lọc theo mình, hoặc lọc theo người khác: bị chặn.
    await assertFails(getDocs(collection(m, 'clans/C1/scholarshipSubmissions')));
    await assertFails(
      getDocs(query(
        collection(m, 'clans/C1/scholarshipSubmissions'),
        where('submittedById', '==', 'p_other'),
      )),
    );
    // Thủ quỹ, thư ký, người xem không phải ban khuyến học.
    for (const uid of ['tres', 'sec', 'viewer']) {
      await assertFails(getDoc(doc(db(uid), 'clans/C1/scholarshipSubmissions/ss_other')));
    }
    for (const uid of ['sch', 'admin']) {
      await assertSucceeds(getDocs(collection(db(uid), 'clans/C1/scholarshipSubmissions')));
    }
  });
});

describe('Nhiệm vụ, quản trị thành viên và tài liệu họ', () => {
  it('thành viên không tự thêm duties hoặc nâng cấp; chỉ admin gán cấp/nhiệm vụ/chi hợp lệ, không ai ghi thẳng personId', async () => {
    const m = db('member');
    await assertFails(
      updateDoc(doc(m, 'clans/C1/members/member'), {
        duties: ['treasurer'],
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(db('mgr2'), 'clans/C1/members/mgr2'), {
        duties: ['treasurer'],
        ...stamp(),
      }),
    );

    const a = db('admin');
    await assertSucceeds(
      updateDoc(doc(a, 'clans/C1/members/member'), {
        duties: ['treasurer', 'rites'],
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(a, 'clans/C1/members/member'), {
        level: 'manager',
        branchKey: 'chi 3',
        ...stamp(),
      }),
    );
    // personId chỉ đổi qua hàm máy chủ setClanMemberPersonId (Gói 3).
    await assertFails(
      updateDoc(doc(a, 'clans/C1/members/member'), {
        personId: 'p_c3',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(a, 'clans/C1/members/admin'), {
        personId: 'p_c3',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      setDoc(
        doc(a, 'clans/C1/members/member'),
        { personId: 'p_mem', branchKey: 'chi 2', ...stamp() },
        { merge: true },
      ),
    );
    // Thêm người chỉ qua mã mời (Cloud Function đếm giới hạn, DEC-034).
    await assertFails(
      setDoc(doc(a, 'clans/C1/members/newbie'), {
        ...clanMemberDoc('viewer', { personId: 'p_newbie' }),
        ...stamp(),
      }),
    );
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(
        doc(ctx.firestore() as unknown as Firestore, 'clans/C1/members/newbie'),
        clanMemberDoc('viewer', { personId: 'p_newbie' }),
      );
    });
    await assertSucceeds(deleteDoc(doc(a, 'clans/C1/members/newbie')));

    // Cấp hoặc nhiệm vụ lạ bị chặn.
    await assertFails(
      updateDoc(doc(a, 'clans/C1/members/member'), {
        level: 'owner',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(a, 'clans/C1/members/member'), {
        duties: ['hacker'],
        ...stamp(),
      }),
    );
  });

  it('clans/{cid}: chỉ admin sửa được tên họ, không ai xoá được họ; chặn tự xoá/hạ quyền chính mình từ client nhưng admin vẫn tự sửa tên/avatar và xoá người khác', async () => {
    const a = db('admin');
    await assertSucceeds(
      updateDoc(doc(a, 'clans/C1'), {
        name: 'Họ Nguyễn Đổi Tên',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(db('mgr2'), 'clans/C1'), { name: 'Hack', ...stamp() }),
    );
    // Không đổi người tạo họ: số họ mỗi tài khoản đã tạo đếm theo trường này.
    await assertFails(
      updateDoc(doc(a, 'clans/C1'), { createdBy: 'someone', ...stamp() }),
    );
    await assertFails(deleteDoc(doc(a, 'clans/C1')));

    // Chặn tự xoá members/{uid} trực tiếp từ client (kể cả admin, member, viewer).
    await assertFails(deleteDoc(doc(db('member'), 'clans/C1/members/viewer')));
    await assertFails(deleteDoc(doc(db('member'), 'clans/C1/members/member')));
    await assertFails(deleteDoc(doc(db('viewer'), 'clans/C1/members/viewer')));
    await assertFails(deleteDoc(doc(a, 'clans/C1/members/admin')));

    // Chặn admin tự hạ quyền chính mình qua client (kể cả updateDoc và setDoc).
    for (const lower of ['manager', 'member', 'viewer']) {
      await assertFails(
        updateDoc(doc(a, 'clans/C1/members/admin'), {
          level: lower,
          ...stamp(),
        }),
      );
      await assertFails(
        setDoc(doc(a, 'clans/C1/members/admin'), {
          ...clanMemberDoc(lower, { personId: 'p_admin', branchKey: 'chi 1' }),
          ...stamp(),
        }),
      );
    }

    // Admin vẫn tự sửa tên và avatarPath của chính mình bình thường.
    await assertSucceeds(
      updateDoc(doc(a, 'clans/C1/members/admin'), {
        name: 'Trưởng họ mới',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(a, 'clans/C1/members/admin'), {
        avatarPath: 'storage:clans/C1/media/genealogy/p_admin/av.jpg',
        ...stamp(),
      }),
    );

    // Admin vẫn xoá được thành viên khác (uid != request.auth.uid).
    await assertSucceeds(deleteDoc(doc(a, 'clans/C1/members/viewer')));
  });
});

describe('Tạo họ, mã mời clanInvites và vào họ', () => {
  it('lô tạo họ hợp lệ được phép; chặn chiếm họ cũ hoặc thiếu admin member', async () => {
    await assertSucceeds(createClanBatch(db('founder'), 'founder', 'C9'));
    await assertFails(createClanBatch(db('stranger'), 'stranger', 'C1'));
    await assertFails(
      createClanBatch(db('founder2'), 'founder2', 'C10', {
        createdBy: 'someone',
      }),
    );
    await assertFails(
      createClanBatch(db('founder3'), 'founder3', 'C11', {
        duties: ['treasurer'],
      }),
    );
    await assertFails(
      setDoc(doc(db('founder4'), 'clans/C12'), {
        name: 'Thiếu member',
        createdBy: 'founder4',
        ...stamp(),
      }),
    );
  });

  it('clanInvites có giới hạn: tối đa 200 lượt và hạn tối đa 30 ngày', async () => {
    const mk = (opts: { expiresAtMs?: number; maxUses?: number }) => ({
      ...clanInviteDoc('C1', { createdBy: 'admin', presetLevel: 'member', ...opts }),
      ...stamp(),
    });
    await assertSucceeds(setDoc(doc(db('admin'), 'clanInvites/CCAP200'), mk({ maxUses: 200, expiresAtMs: Date.now() + 29 * DAY })));
    await assertFails(setDoc(doc(db('admin'), 'clanInvites/CCAP201'), mk({ maxUses: 201 })));
    await assertFails(setDoc(doc(db('admin'), 'clanInvites/CCAP31D'), mk({ expiresAtMs: Date.now() + 31 * DAY })));
  });

  it('clanInvites: list và get bị chặn từ client; admin/manager tạo được không cần get; chặn update/ghi đè; người tạo hoặc admin xoá được', async () => {
    await assertFails(getDocs(collection(db('admin'), 'clanInvites')));
    await assertFails(getDoc(doc(db('stranger'), 'clanInvites/CGOOD')));
    await assertFails(getDoc(doc(db('stranger'), 'clanInvites/NOPE')));
    await assertFails(getDoc(doc(db('admin'), 'clanInvites/CGOOD')));
    await assertFails(getDoc(doc(db('admin'), 'clanInvites/NOPE')));
    await assertSucceeds(getDoc(doc(db('stranger'), 'clans/C1/members/stranger')));

    await assertSucceeds(
      setDoc(doc(db('admin'), 'clanInvites/CNEW1'), {
        ...clanInviteDoc('C1', { createdBy: 'admin', presetLevel: 'viewer' }),
        ...stamp(),
      }),
    );
    await assertSucceeds(
      setDoc(doc(db('mgr2'), 'clanInvites/CNEW2'), {
        ...clanInviteDoc('C1', { createdBy: 'mgr2', presetLevel: 'member' }),
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('member'), 'clanInvites/CNEW3'), {
        ...clanInviteDoc('C1', { createdBy: 'member' }),
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('admin'), 'clanInvites/CNEW4'), {
        ...clanInviteDoc('C1', { createdBy: 'admin', presetLevel: 'admin' }),
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('admin'), 'clanInvites/CNEW5'), {
        ...clanInviteDoc('C1', { createdBy: 'admin', uses: 1 }),
        ...stamp(),
      }),
    );
    // Chặn ghi đè mã cũ hoặc update từ client (kể cả admin).
    await assertFails(
      setDoc(doc(db('admin'), 'clanInvites/CGOOD'), {
        ...clanInviteDoc('C1', { createdBy: 'admin' }),
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(db('admin'), 'clanInvites/CGOOD'), {
        uses: increment(1),
        ...stamp(),
      }),
    );

    // Xoá mã: người tạo (mgr2 trên CTARGET) hoặc admin C1 được; member/adminC2 bị chặn.
    await assertFails(deleteDoc(doc(db('member'), 'clanInvites/CTARGET')));
    await assertFails(deleteDoc(doc(db('adminC2'), 'clanInvites/CGOOD')));
    await assertSucceeds(deleteDoc(doc(db('mgr2'), 'clanInvites/CTARGET')));
    await assertSucceeds(deleteDoc(doc(db('admin'), 'clanInvites/CGOOD')));
  });

  it('chặn client tự vào họ bằng mã mời vòng ngoài Cloud Function callable', async () => {
    await assertFails(joinClanBatch(db('joiner'), 'joiner', 'CGOOD', 'C1'));
    await assertFails(
      joinClanBatch(db('vjoin'), 'vjoin', 'CVIEW', 'C1', { level: 'viewer' }),
    );
    await assertFails(
      joinClanBatch(db('tjoin'), 'tjoin', 'CTARGET', 'C1', {
        personId: 'p_c2',
      }),
    );
    await assertFails(
      setDoc(doc(db('joiner'), 'clans/C1/members/joiner'), {
        ...clanMemberDoc('member', { personId: 'p_joiner' }),
        inviteCode: 'CGOOD',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(db('bad12'), 'clanInvites/CGOOD'), {
        uses: increment(1),
        ...stamp(),
      }),
    );
  });
});

describe('Con trỏ users/{uid} hai không gian', () => {
  it('thêm clanId mà giữ familyId được phép; chặn tự xoá con trỏ khi vẫn đang là thành viên hoạt động', async () => {
    // Sau khi callable thêm famOnly vào clans/C1/members, user cập nhật users/famOnly với merge: true -> giữ nguyên familyId: 'F1'.
    await env.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore() as unknown as Firestore;
      await setDoc(
        doc(f, 'clans/C1/members/famOnly'),
        clanMemberDoc('member', { personId: 'p_fam_only' }),
      );
    });
    await assertSucceeds(
      setDoc(
        doc(db('famOnly'), 'users/famOnly'),
        { clanId: 'C1', ...stamp() },
        { merge: true },
      ),
    );
    const mergedUser = await getDoc(doc(db('famOnly'), 'users/famOnly'));
    if (mergedUser.data()?.familyId !== 'F1' || mergedUser.data()?.clanId !== 'C1') {
      throw new Error('Phải giữ nguyên familyId khi merge clanId');
    }

    // dual vẫn đang là thành viên hoạt động ở cả F1 và C1 -> không được tự xoá familyId/clanId thành null hay ghi đè clanId.
    await assertFails(
      setDoc(
        doc(db('dual'), 'users/dual'),
        { familyId: null, ...stamp() },
        { merge: true },
      ),
    );
    await assertFails(
      setDoc(
        doc(db('dual'), 'users/dual'),
        { clanId: null, ...stamp() },
        { merge: true },
      ),
    );
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(
        doc(ctx.firestore() as unknown as Firestore, 'clans/C2/members/dual'),
        clanMemberDoc('member', { personId: 'p_dual_c2' }),
      );
    });
    await assertFails(
      setDoc(
        doc(db('dual'), 'users/dual'),
        { clanId: 'C2', ...stamp() },
        { merge: true },
      ),
    );
  });

  it('chặn đặt cả hai null, chặn trỏ vào họ không thuộc, chặn trường lạ và chặn xoá từ client', async () => {
    const d = db('dual');
    await assertFails(
      updateDoc(doc(d, 'users/dual'), {
        familyId: null,
        clanId: null,
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(
        doc(d, 'users/dual'),
        { clanId: 'C2', ...stamp() },
        { merge: true },
      ),
    );
    await assertFails(
      setDoc(
        doc(d, 'users/dual'),
        { clanId: 'C1', extra: 1, ...stamp() },
        { merge: true },
      ),
    );
    await assertFails(deleteDoc(doc(d, 'users/dual')));
  });

  it('danh sách nhà (familyIds): chỉ thêm nhà đang vào, không tự bỏ nhà mình còn ở', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore() as unknown as Firestore;
      await setDoc(doc(f, 'families/F2'), { name: 'Nhà 2', createdBy: 'x', createdAt: '2026-12-01' });
      await setDoc(doc(f, 'families/F2/members/famOnly'), familyMemberDoc('member', 'p_fam_only_2'));
      await setDoc(doc(f, 'users/famOnly'), { familyId: 'F1', familyIds: ['F1', 'F2'] });
    });
    const d = db('famOnly');
    // Thêm nhà F9 mình không ở -> chặn.
    await assertFails(
      setDoc(doc(d, 'users/famOnly'), { familyIds: ['F1', 'F2', 'F9'], ...stamp() }, { merge: true }),
    );
    // Bỏ F2 khi vẫn còn là người trong F2 -> chặn.
    await assertFails(
      setDoc(doc(d, 'users/famOnly'), { familyIds: ['F1'], ...stamp() }, { merge: true }),
    );
    // Nhà đang mở phải nằm trong danh sách.
    await assertFails(
      setDoc(doc(d, 'users/famOnly'), { familyId: 'F2', familyIds: ['F1'], ...stamp() }, { merge: true }),
    );
    // Chuyển sang F2 (mình có ở) và giữ đủ danh sách -> được.
    await assertSucceeds(
      setDoc(doc(d, 'users/famOnly'), { familyId: 'F2', familyIds: ['F1', 'F2'], ...stamp() }, { merge: true }),
    );
    // Bị xoá khỏi F1 rồi thì tự bỏ F1 khỏi danh sách được.
    await env.withSecurityRulesDisabled(async (ctx) => {
      await deleteDoc(doc(ctx.firestore() as unknown as Firestore, 'families/F1/members/famOnly'));
    });
    await assertSucceeds(
      setDoc(doc(d, 'users/famOnly'), { familyIds: ['F2'], ...stamp() }, { merge: true }),
    );
  });

  it('tài khoản chưa ở nhà hay họ nào không tạo được con trỏ rỗng', async () => {
    await assertFails(setDoc(doc(db('newbie'), 'users/newbie'), { ...stamp() }));
    await assertFails(
      setDoc(doc(db('newbie'), 'users/newbie'), { familyId: null, clanId: null, ...stamp() }),
    );
    await assertFails(setDoc(doc(db('newbie'), 'users/newbie'), { familyIds: [], ...stamp() }));
  });

  it('khi con trỏ đã bị admin xoá khỏi members (stale), user tự dọn hoặc chuyển sang không gian mới qua merge: true', async () => {
    const d = db('dual');

    // Admin nhà xoá dual khỏi families/F1/members -> dual dọn được familyId: null trong khi vẫn giữ clanId: 'C1'.
    await env.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore() as unknown as Firestore;
      await deleteDoc(doc(f, 'families/F1/members/dual'));
    });
    await assertSucceeds(
      setDoc(
        doc(d, 'users/dual'),
        { familyId: null, ...stamp() },
        { merge: true },
      ),
    );

    // Khôi phục familyId: 'F1', admin họ xoá dual khỏi clans/C1/members và thêm vào clans/C2 -> chuyển sang C2 hoặc đặt clanId: null đều được.
    await env.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore() as unknown as Firestore;
      await setDoc(
        doc(f, 'families/F1/members/dual'),
        familyMemberDoc('member', 'p_dual_fam'),
      );
      await setDoc(doc(f, 'users/dual'), { familyId: 'F1', clanId: 'C1' });
      await deleteDoc(doc(f, 'clans/C1/members/dual'));
      await setDoc(
        doc(f, 'clans/C2/members/dual'),
        clanMemberDoc('member', { personId: 'p_dual_c2' }),
      );
    });
    await assertSucceeds(
      setDoc(
        doc(d, 'users/dual'),
        { clanId: 'C2', ...stamp() },
        { merge: true },
      ),
    );
    await assertFails(
      setDoc(
        doc(d, 'users/dual'),
        { clanId: null, ...stamp() },
        { merge: true },
      ),
    );
    await env.withSecurityRulesDisabled(async (ctx) => {
      await deleteDoc(doc(ctx.firestore() as unknown as Firestore, 'clans/C2/members/dual'));
    });
    await assertSucceeds(
      setDoc(
        doc(d, 'users/dual'),
        { clanId: null, ...stamp() },
        { merge: true },
      ),
    );
  });
});

describe('Bảo vệ Wave 9 trên Dòng họ và Cá nhân', () => {
  it('traditionalTitle chỉ admin được tạo hoặc sửa; secretary & manager chỉ giữ nguyên', async () => {
    const sec = db('sec');
    const mgr = db('mgr2');
    const adm = db('admin');

    // Secretary và manager không được tạo mới người có traditionalTitle khác rỗng.
    await assertFails(
      setDoc(doc(sec, 'clans/C1/clanPersons/p_title_sec'), {
        id: 'p_title_sec',
        name: 'Tạo Chức Danh',
        branchKey: 'chi 2',
        traditionalTitle: 'Tộc trưởng',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(mgr, 'clans/C1/clanPersons/p_title_mgr'), {
        id: 'p_title_mgr',
        name: 'Tạo Chức Danh 2',
        branchKey: 'chi 2',
        traditionalTitle: 'Trưởng chi',
        ...stamp(),
      }),
    );
    // Tạo với null hoặc rỗng vẫn được.
    await assertSucceeds(
      setDoc(doc(mgr, 'clans/C1/clanPersons/p_no_title'), {
        id: 'p_no_title',
        name: 'Không Chức Danh',
        branchKey: 'chi 2',
        traditionalTitle: null,
        ...stamp(),
      }),
    );

    // Không được thêm/đổi traditionalTitle khi update; giữ nguyên thì được (kể cả rỗng <-> null).
    await assertSucceeds(
      updateDoc(doc(mgr, 'clans/C1/clanPersons/p_no_title'), {
        name: 'Đổi Tên Giữ Title Null',
        traditionalTitle: '',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(sec, 'clans/C1/clanPersons/p_c2'), {
        traditionalTitle: 'Trưởng họ',
        ...stamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(mgr, 'clans/C1/clanPersons/p_c2'), {
        traditionalTitle: 'Trưởng chi',
        ...stamp(),
      }),
    );

    // Admin đặt/đổi được traditionalTitle, và sau đó secretary sửa ô khác mà giữ nguyên title vẫn được.
    await assertSucceeds(
      updateDoc(doc(adm, 'clans/C1/clanPersons/p_c2'), {
        traditionalTitle: 'Trưởng chi 2',
        ...stamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(sec, 'clans/C1/clanPersons/p_c2'), {
        name: 'Ông Hai Chi 2 (giữ chức danh)',
        traditionalTitle: 'Trưởng chi 2',
        ...stamp(),
      }),
    );
  });

  it('mẹ (motherId) sửa được ô nhỏ của con nhỏ còn sống chưa claim; chặn con đã mất, >=16 tuổi, hoặc đã claim', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore() as unknown as Firestore;
      await setDoc(doc(f, 'clans/C1/clanPersons/p_mother_kid'), {
        id: 'p_mother_kid',
        name: 'Bé Theo Mẹ',
        branchKey: 'chi 2',
        motherId: 'p_mem',
        isAlive: true,
        birthYear: 2020,
      });
      await setDoc(doc(f, 'clans/C1/clanPersons/p_dead_kid'), {
        id: 'p_dead_kid',
        name: 'Bé Đã Mất',
        branchKey: 'chi 2',
        parentId: 'p_mem',
        isAlive: false,
        birthYear: 2020,
      });
      await setDoc(doc(f, 'clans/C1/clanPersons/p_adult_kid'), {
        id: 'p_adult_kid',
        name: 'Con Đã Lớn',
        branchKey: 'chi 2',
        parentId: 'p_mem',
        isAlive: true,
        birthYear: 2000,
      });
      await setDoc(doc(f, 'clans/C1/clanPersons/p_claimed_kid'), {
        id: 'p_claimed_kid',
        name: 'Con Đã Có Tài Khoản',
        branchKey: 'chi 2',
        parentId: 'p_mem',
        isAlive: true,
        birthYear: 2020,
        lifecycleStatus: 'claimed',
      });
      await setDoc(doc(f, 'clans/C1/clanPersons/p_uid_kid'), {
        id: 'p_uid_kid',
        name: 'Con Gắn UID',
        branchKey: 'chi 2',
        parentId: 'p_mem',
        isAlive: true,
        birthYear: 2020,
        claimedByAccountId: 'u_other',
      });
    });

    const mem = db('member');
    await assertSucceeds(
      updateDoc(doc(mem, 'clans/C1/clanPersons/p_mother_kid'), {
        phone: '0909888777',
        ...stamp(),
      }),
    );
    for (const blockedPid of ['p_dead_kid', 'p_adult_kid', 'p_claimed_kid', 'p_uid_kid']) {
      await assertFails(
        updateDoc(doc(mem, `clans/C1/clanPersons/${blockedPid}`), {
          phone: '0909888777',
          ...stamp(),
        }),
      );
    }
  });

  it('bắt buộc _at là giờ máy chủ trên dữ liệu họ và Sổ Cá Nhân', async () => {
    const future = new Date('2099-01-01T00:00:00.000Z');
    await assertFails(
      setDoc(doc(db('admin'), 'clans/C1/tasks/t_nostamp'), {
        id: 't_nostamp',
        title: 'Thiếu _at',
      }),
    );
    await assertFails(
      setDoc(doc(db('admin'), 'clans/C1/tasks/t_future'), {
        id: 't_future',
        title: 'Giờ tương lai',
        _at: future,
      }),
    );
    await assertFails(
      setDoc(doc(db('member'), 'users/member/personal/v1/notes/n_nostamp'), {
        id: 'n_nostamp',
        title: 'Thiếu _at',
      }),
    );
    await assertSucceeds(
      setDoc(doc(db('member'), 'users/member/personal/v1/notes/n_ok'), {
        id: 'n_ok',
        title: 'Hợp lệ',
        ...stamp(),
      }),
    );
  });

  it('clanInvites.targetPersonId: biên tập chi chỉ gắn người thuộc chi mình, bị chặn chi khác hoặc không tồn tại', async () => {
    await assertSucceeds(
      setDoc(doc(db('mgr2'), 'clanInvites/CMGR_OK'), {
        ...clanInviteDoc('C1', { createdBy: 'mgr2', presetLevel: 'member' }),
        targetPersonId: 'p_c2',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('mgr2'), 'clanInvites/CMGR_CHI3'), {
        ...clanInviteDoc('C1', { createdBy: 'mgr2', presetLevel: 'member' }),
        targetPersonId: 'p_c3',
        ...stamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db('mgr2'), 'clanInvites/CMGR_GHOST'), {
        ...clanInviteDoc('C1', { createdBy: 'mgr2', presetLevel: 'member' }),
        targetPersonId: 'p_nonexistent',
        ...stamp(),
      }),
    );
  });
});
