// Test luật Cloud Storage cho Gia đình, Dòng họ và Két mã hoá trên emulator.
// Chạy: `npm test` (tự bật cả Firestore và Storage emulator).
import { readFileSync } from 'node:fs';
import { afterAll, beforeAll, beforeEach, test } from 'vitest';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { doc, setDoc, type Firestore } from 'firebase/firestore';
import {
  deleteObject,
  getBytes,
  listAll,
  ref,
  uploadBytes,
  type FirebaseStorage,
  type StorageReference,
} from 'firebase/storage';
import { clanMemberDoc, familyMemberDoc } from './helpers.js';

const MB = 1024 * 1024;
const SMALL_IMG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]);
const SMALL_BIN = new Uint8Array([0x01, 0x02, 0x03, 0x04, 0x05, 0x06]);
const IMG_META = { contentType: 'image/jpeg' };
const PNG_META = { contentType: 'image/png' };
const WEBP_META = { contentType: 'image/webp' };
const VAULT_META = { contentType: 'application/octet-stream' };

let env: RulesTestEnvironment;

const storageFor = (uid: string): FirebaseStorage =>
  env.authenticatedContext(uid).storage() as unknown as FirebaseStorage;

const anonStorage = (): FirebaseStorage =>
  env.unauthenticatedContext().storage() as unknown as FirebaseStorage;

const upload = (
  storage: FirebaseStorage,
  path: string,
  bytes: Uint8Array = SMALL_IMG,
  meta: { contentType?: string } = IMG_META,
) => uploadBytes(ref(storage, path), bytes, meta);

const readObj = (storage: FirebaseStorage, path: string) =>
  getBytes(ref(storage, path));

const removeObj = (storage: FirebaseStorage, path: string) =>
  deleteObject(ref(storage, path));

/// Xoá đệ quy toàn bộ tệp trong Storage emulator (clearStorage của SDK chỉ xoá tầng gốc).
async function deleteAllUnder(prefixRef: StorageReference): Promise<void> {
  const res = await listAll(prefixRef);
  await Promise.all(res.items.map((item) => deleteObject(item)));
  await Promise.all(res.prefixes.map((sub) => deleteAllUnder(sub)));
}

async function clearStorageRecursive(): Promise<void> {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const s = ctx.storage() as unknown as FirebaseStorage;
    await deleteAllUnder(ref(s));
  });
}

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-familyhub',
    firestore: {
      rules: readFileSync(
        new URL('../firestore.rules', import.meta.url),
        'utf8',
      ),
    },
    storage: {
      rules: readFileSync(new URL('../storage.rules', import.meta.url), 'utf8'),
    },
  });
});

afterAll(async () => {
  await env?.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await clearStorageRecursive();

  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore() as unknown as Firestore;
    const s = ctx.storage() as unknown as FirebaseStorage;
    const at = '2026-12-01T00:00:00.000Z';

    // --- Nhà F1 ---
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
      doc(f, 'families/F1/members/famMember'),
      familyMemberDoc('member', 'p_fam_member'),
    );
    await setDoc(
      doc(f, 'families/F1/members/senior'),
      familyMemberDoc('senior', 'p_senior'),
    );
    await setDoc(
      doc(f, 'families/F1/members/dual'),
      familyMemberDoc('member', 'p_dual_fam'),
    );

    // --- Nhà F2 ---
    await setDoc(doc(f, 'families/F2'), {
      name: 'Nhà 2',
      createdBy: 'fam2Admin',
      createdAt: at,
    });
    await setDoc(
      doc(f, 'families/F2/members/fam2Admin'),
      familyMemberDoc('admin', 'p_fam2_admin'),
    );

    // --- Họ C1 ---
    await setDoc(doc(f, 'clans/C1'), {
      name: 'Họ Nguyễn',
      createdBy: 'admin',
      createdAt: at,
    });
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
      doc(f, 'clans/C1/members/noPerson'),
      clanMemberDoc('member', { personId: '', branchKey: 'chi 2' }),
    );
    await setDoc(
      doc(f, 'clans/C1/members/dual'),
      clanMemberDoc('member', { personId: 'p_dual_clan', branchKey: 'chi 2' }),
    );
    await setDoc(
      doc(f, 'clans/C1/members/con'),
      clanMemberDoc('member', { personId: 'p_con', branchKey: 'chi 2' }),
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

    // Cây gia phả C1.
    await setDoc(doc(f, 'clans/C1/clanPersons/p_root'), {
      id: 'p_root',
      name: 'Cụ Tổ',
      branchKey: 'chi 1',
      parentId: '',
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_c2'), {
      id: 'p_c2',
      name: 'Ông Hai Chi 2',
      branchKey: 'chi 2',
      parentId: 'p_root',
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_c3'), {
      id: 'p_c3',
      name: 'Ông Ba Chi 3',
      branchKey: 'chi 3',
      parentId: 'p_root',
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_unbranched'), {
      id: 'p_unbranched',
      name: 'Người Chưa Xếp Chi',
      branchKey: '',
      parentId: 'p_root',
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_mem'), {
      id: 'p_mem',
      name: 'Nguyễn Thành Viên',
      branchKey: 'chi 2',
      parentId: 'p_c2',
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_child'), {
      id: 'p_child',
      name: 'Bé Con',
      branchKey: 'chi 2',
      parentId: 'p_mem',
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_view'), {
      id: 'p_view',
      name: 'Người Chỉ Xem',
      branchKey: 'chi 2',
      parentId: 'p_c2',
    });

    // Hồ sơ khuyến học C1.
    await setDoc(doc(f, 'clans/C1/scholarshipSubmissions/ss_pending'), {
      id: 'ss_pending',
      submittedById: 'p_mem',
      status: 'pending',
    });
    await setDoc(doc(f, 'clans/C1/scholarshipSubmissions/ss_rejected'), {
      id: 'ss_rejected',
      submittedById: 'p_mem',
      status: 'rejected',
    });
    await setDoc(doc(f, 'clans/C1/scholarshipSubmissions/ss_approved'), {
      id: 'ss_approved',
      submittedById: 'p_mem',
      status: 'approved',
    });
    await setDoc(
      doc(f, 'clans/C1/scholarshipSubmissions/sub_member_approved'),
      {
        id: 'sub_member_approved',
        submittedById: 'p_mem',
        status: 'approved',
      },
    );
    await setDoc(doc(f, 'clans/C1/scholarshipSubmissions/ss_other'), {
      id: 'ss_other',
      submittedById: 'p_other',
      status: 'pending',
    });
    await setDoc(
      doc(f, 'clans/C1/scholarshipSubmissions/sub_member_other'),
      {
        id: 'sub_member_other',
        submittedById: 'p_other',
        status: 'pending',
      },
    );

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

    // Tệp mẫu sẵn có trong Storage để test đọc / ghi đè / xoá.
    const familyCategories = [
      'avatars',
      'heritage',
      'appliances',
      'medical',
      'education',
    ];
    for (const cat of familyCategories) {
      await upload(s, `families/F1/media/${cat}/rec1/seed.jpg`);
    }
    await upload(s, 'families/F2/media/avatars/rec1/seed.jpg');

    await upload(s, 'clans/C1/media/genealogy/p_c2/seed.jpg');
    await upload(s, 'clans/C1/media/genealogy/p_c3/seed.jpg');
    await upload(s, 'clans/C1/media/genealogy/p_mem/seed.jpg');
    await upload(s, 'clans/C1/media/genealogy/p_child/seed.jpg');
    await upload(s, 'clans/C1/media/genealogy/p_view/seed.jpg');
    await upload(s, 'clans/C1/media/scholarship/ss_pending/seed.jpg');
    await upload(s, 'clans/C1/media/scholarship/ss_rejected/seed.jpg');
    await upload(s, 'clans/C1/media/scholarship/ss_approved/seed.jpg');
    await upload(s, 'clans/C1/media/scholarship/sub_member_approved/seed.jpg');
    await upload(s, 'clans/C1/media/scholarship/ss_other/seed.jpg');
    await upload(s, 'clans/C1/media/scholarship/sub_member_other/seed.jpg');
    await upload(s, 'clans/C1/media/scholarship/aw_1/seed.jpg');
    await upload(s, 'clans/C1/media/heritage/ha_1/seed.jpg');
    await upload(s, 'clans/C1/media/fund/fe_1/seed.jpg');

    await upload(s, 'users/dual/vault/doc1/seed.enc', SMALL_BIN, VAULT_META);
  });
});

test('người ngoài nhà bị chặn đọc và ghi families/{fid}/media', async () => {
  const path = 'families/F1/media/avatars/rec1/seed.jpg';
  const newPath = 'families/F1/media/avatars/rec2/new.jpg';

  // Chưa đăng nhập, người lạ, quản trị nhà khác (F2), thành viên chỉ ở họ (C1) đều bị chặn.
  for (const s of [
    anonStorage(),
    storageFor('stranger'),
    storageFor('fam2Admin'),
    storageFor('admin'),
  ]) {
    await assertFails(readObj(s, path));
    await assertFails(upload(s, newPath));
    await assertFails(upload(s, path));
    await assertFails(removeObj(s, path));
  }

  // Thành viên và quản trị nhà F1 đọc, tải lên, ghi đè và xoá được ở đủ 5 mục hợp lệ.
  for (const uid of ['famAdmin', 'famMember']) {
    const s = storageFor(uid);
    for (const cat of [
      'avatars',
      'heritage',
      'appliances',
      'medical',
      'education',
    ]) {
      const p = `families/F1/media/${cat}/${uid}_r/photo.jpg`;
      await assertSucceeds(readObj(s, `families/F1/media/${cat}/rec1/seed.jpg`));
      await assertSucceeds(upload(s, p));
      await assertSucceeds(upload(s, p, SMALL_IMG, PNG_META));
      await assertSucceeds(removeObj(s, p));
    }
  }
});

test('ông bà senior đọc được ảnh nhà, nhưng bị chặn ghi hoặc xoá mọi mục dưới families/{fid}/media', async () => {
  const senior = storageFor('senior');
  const categories = [
    'avatars',
    'heritage',
    'appliances',
    'medical',
    'education',
  ];

  for (const cat of categories) {
    const existing = `families/F1/media/${cat}/rec1/seed.jpg`;
    const fresh = `families/F1/media/${cat}/rec2/new.jpg`;
    await assertSucceeds(readObj(senior, existing));
    await assertFails(upload(senior, fresh));
    await assertFails(upload(senior, existing));
    await assertFails(removeObj(senior, existing));
  }

  // Không đọc được ảnh nhà khác.
  await assertFails(readObj(senior, 'families/F2/media/avatars/rec1/seed.jpg'));
});

test('thành viên họ viewer chỉ đọc; manager đúng chi ghi được genealogy/{personId} chi mình và bị chặn chi khác', async () => {
  // Người ngoài họ (chưa đăng nhập, người lạ, chỉ ở nhà F1, admin họ C2) bị chặn đọc & ghi.
  for (const s of [
    anonStorage(),
    storageFor('stranger'),
    storageFor('famAdmin'),
    storageFor('adminC2'),
  ]) {
    await assertFails(readObj(s, 'clans/C1/media/genealogy/p_c2/seed.jpg'));
    await assertFails(upload(s, 'clans/C1/media/genealogy/p_c2/hack.jpg'));
    await assertFails(readObj(s, 'clans/C1/media/fund/fe_1/seed.jpg'));
  }

  // viewer đọc được mọi mục hợp lệ của họ, nhưng bị chặn ghi/xoá mọi mục (kể cả chính mình).
  const viewer = storageFor('viewer');
  await assertSucceeds(readObj(viewer, 'clans/C1/media/genealogy/p_c2/seed.jpg'));
  await assertSucceeds(readObj(viewer, 'clans/C1/media/scholarship/aw_1/seed.jpg'));
  await assertSucceeds(readObj(viewer, 'clans/C1/media/heritage/ha_1/seed.jpg'));
  await assertSucceeds(readObj(viewer, 'clans/C1/media/fund/fe_1/seed.jpg'));

  await assertFails(upload(viewer, 'clans/C1/media/genealogy/p_view/new.jpg'));
  await assertFails(removeObj(viewer, 'clans/C1/media/genealogy/p_view/seed.jpg'));
  await assertFails(upload(viewer, 'clans/C1/media/scholarship/sub_viewer_1/a.jpg'));
  await assertFails(upload(viewer, 'clans/C1/media/heritage/ha_2/a.jpg'));
  await assertFails(upload(viewer, 'clans/C1/media/fund/fe_2/a.jpg'));

  // badViewer dù có duties rác trong DB vẫn bị chặn ghi/xoá.
  const badViewer = storageFor('badViewer');
  await assertFails(upload(badViewer, 'clans/C1/media/genealogy/p_c2/a.jpg'));
  await assertFails(upload(badViewer, 'clans/C1/media/scholarship/aw_1/a.jpg'));
  await assertFails(upload(badViewer, 'clans/C1/media/heritage/ha_1/a.jpg'));
  await assertFails(upload(badViewer, 'clans/C1/media/fund/fe_1/a.jpg'));

  // manager chi 2 (mgr2): ghi/xoá được người thuộc chi 2, bị chặn chi 3 / chưa xếp chi / chưa tồn tại.
  const mgr2 = storageFor('mgr2');
  await assertSucceeds(upload(mgr2, 'clans/C1/media/genealogy/p_c2/new.jpg'));
  await assertSucceeds(upload(mgr2, 'clans/C1/media/genealogy/p_c2/seed.jpg'));
  await assertSucceeds(removeObj(mgr2, 'clans/C1/media/genealogy/p_c2/new.jpg'));

  await assertFails(upload(mgr2, 'clans/C1/media/genealogy/p_c3/new.jpg'));
  await assertFails(removeObj(mgr2, 'clans/C1/media/genealogy/p_c3/seed.jpg'));
  await assertFails(upload(mgr2, 'clans/C1/media/genealogy/p_unbranched/new.jpg'));
  await assertFails(upload(mgr2, 'clans/C1/media/genealogy/p_missing/new.jpg'));

  // manager chưa gắn chi (branchKey rỗng) bị chặn hoàn toàn trên genealogy người khác.
  const mgrEmpty = storageFor('mgrEmpty');
  await assertFails(upload(mgrEmpty, 'clans/C1/media/genealogy/p_unbranched/new.jpg'));
  await assertFails(upload(mgrEmpty, 'clans/C1/media/genealogy/p_c2/new.jpg'));

  // Thư ký họ (secretary) và quản trị họ (admin) ghi/xoá được mọi nhánh kể cả hồ sơ mới.
  for (const uid of ['sec', 'admin']) {
    const s = storageFor(uid);
    await assertSucceeds(upload(s, `clans/C1/media/genealogy/p_c3/${uid}.jpg`));
    await assertSucceeds(removeObj(s, `clans/C1/media/genealogy/p_c3/${uid}.jpg`));
    await assertSucceeds(upload(s, `clans/C1/media/genealogy/p_brand_new/${uid}.jpg`));
    await assertSucceeds(removeObj(s, `clans/C1/media/genealogy/p_brand_new/${uid}.jpg`));
  }
});

test('thành viên thường non-viewer tự sửa được ảnh genealogy/{myPersonId} và con, nộp được ảnh sub_<uid>_*, nhưng bị chặn sửa/xoá ảnh aw_* trên Bảng Vàng và hồ sơ khuyến học của người khác hoặc đã duyệt', async () => {
  const mem = storageFor('member');

  // Gia phả: tự sửa/xoá ảnh của chính mình (p_mem) và con (p_child).
  await assertSucceeds(upload(mem, 'clans/C1/media/genealogy/p_mem/new.jpg'));
  await assertSucceeds(upload(mem, 'clans/C1/media/genealogy/p_mem/seed.jpg'));
  await assertSucceeds(removeObj(mem, 'clans/C1/media/genealogy/p_mem/new.jpg'));

  await assertSucceeds(upload(mem, 'clans/C1/media/genealogy/p_child/new.jpg'));
  await assertSucceeds(removeObj(mem, 'clans/C1/media/genealogy/p_child/new.jpg'));

  // Gia phả: bị chặn trên người khác (cha p_c2, nhánh khác p_c3, mã không tồn tại).
  await assertFails(upload(mem, 'clans/C1/media/genealogy/p_c2/new.jpg'));
  await assertFails(removeObj(mem, 'clans/C1/media/genealogy/p_c2/seed.jpg'));
  await assertFails(upload(mem, 'clans/C1/media/genealogy/p_c3/new.jpg'));
  await assertFails(upload(mem, 'clans/C1/media/genealogy/p_missing/new.jpg'));

  // Thành viên chưa gắn personId bị chặn kể cả trên người có parentId rỗng.
  const noPerson = storageFor('noPerson');
  await assertFails(upload(noPerson, 'clans/C1/media/genealogy/p_root/new.jpg'));

  // Khuyến học: nộp mới cùng lúc với tiền tố sub_<uid>_*.
  await assertSucceeds(
    upload(mem, 'clans/C1/media/scholarship/sub_member_new1/cert.jpg'),
  );
  // Bị chặn nếu giả mạo tiền tố của uid khác.
  await assertFails(
    upload(mem, 'clans/C1/media/scholarship/sub_other_new1/cert.jpg'),
  );
  await assertFails(
    upload(mem, 'clans/C1/media/scholarship/sub_member2_new1/cert.jpg'),
  );

  // Khuyến học: sửa và xoá được hồ sơ của chính mình chưa duyệt (pending / rejected).
  await assertSucceeds(
    upload(mem, 'clans/C1/media/scholarship/ss_pending/cert2.jpg'),
  );
  await assertSucceeds(
    removeObj(mem, 'clans/C1/media/scholarship/ss_pending/cert2.jpg'),
  );
  await assertSucceeds(
    upload(mem, 'clans/C1/media/scholarship/ss_rejected/cert2.jpg'),
  );
  await assertSucceeds(
    removeObj(mem, 'clans/C1/media/scholarship/ss_rejected/cert2.jpg'),
  );

  // Bị chặn sửa/xoá hồ sơ đã duyệt (kể cả trùng tiền tố sub_<uid>_!).
  await assertFails(
    upload(mem, 'clans/C1/media/scholarship/ss_approved/hack.jpg'),
  );
  await assertFails(
    removeObj(mem, 'clans/C1/media/scholarship/ss_approved/seed.jpg'),
  );
  await assertFails(
    upload(mem, 'clans/C1/media/scholarship/sub_member_approved/hack.jpg'),
  );
  await assertFails(
    removeObj(mem, 'clans/C1/media/scholarship/sub_member_approved/seed.jpg'),
  );

  // Bị chặn sửa/xoá hồ sơ khuyến học của người khác (kể cả trùng tiền tố sub_<uid>_!) và ảnh aw_* trên Bảng Vàng.
  await assertFails(
    upload(mem, 'clans/C1/media/scholarship/ss_other/hack.jpg'),
  );
  await assertFails(
    removeObj(mem, 'clans/C1/media/scholarship/ss_other/seed.jpg'),
  );
  await assertFails(
    upload(mem, 'clans/C1/media/scholarship/sub_member_other/hack.jpg'),
  );
  await assertFails(
    removeObj(mem, 'clans/C1/media/scholarship/sub_member_other/seed.jpg'),
  );

  // Thành viên thứ ba (p_con, không thuộc ban khuyến học) bị chặn đọc/ghi/xoá ảnh bài nộp của p_other
  // (B-006: ảnh hồ sơ nộp chỉ người nộp và ban khuyến học xem), người ngoài họ cũng bị chặn.
  const con = storageFor('con');
  await assertFails(
    readObj(con, 'clans/C1/media/scholarship/sub_member_other/seed.jpg'),
  );
  await assertFails(
    upload(con, 'clans/C1/media/scholarship/sub_member_other/hack.jpg'),
  );
  await assertFails(
    upload(con, 'clans/C1/media/scholarship/sub_member_other/seed.jpg'),
  );
  await assertFails(
    removeObj(con, 'clans/C1/media/scholarship/sub_member_other/seed.jpg'),
  );
  await assertFails(
    readObj(
      storageFor('stranger'),
      'clans/C1/media/scholarship/sub_member_other/seed.jpg',
    ),
  );
  await assertFails(
    removeObj(
      storageFor('stranger'),
      'clans/C1/media/scholarship/sub_member_other/seed.jpg',
    ),
  );

  await assertFails(
    upload(mem, 'clans/C1/media/scholarship/aw_1/hack.jpg'),
  );
  await assertFails(
    removeObj(mem, 'clans/C1/media/scholarship/aw_1/seed.jpg'),
  );

  // Ban khuyến học (sch) và quản trị họ (admin) ghi/xoá được Bảng Vàng aw_* và mọi hồ sơ.
  for (const uid of ['sch', 'admin']) {
    const s = storageFor(uid);
    await assertSucceeds(
      upload(s, `clans/C1/media/scholarship/aw_1/${uid}.jpg`),
    );
    await assertSucceeds(
      removeObj(s, `clans/C1/media/scholarship/aw_1/${uid}.jpg`),
    );
    await assertSucceeds(
      upload(s, `clans/C1/media/scholarship/ss_approved/${uid}.jpg`),
    );
    await assertSucceeds(
      removeObj(s, `clans/C1/media/scholarship/ss_approved/${uid}.jpg`),
    );
    await assertSucceeds(
      upload(s, `clans/C1/media/scholarship/sub_member_other/${uid}.jpg`),
    );
    await assertSucceeds(
      removeObj(s, `clans/C1/media/scholarship/sub_member_other/${uid}.jpg`),
    );
  }
});

test('ảnh Khuyến học: hồ sơ nộp chỉ người nộp và ban khuyến học xem, ảnh Bảng Vàng aw_* cả họ xem (B-006)', async () => {
  const mem = storageFor('member');
  const con = storageFor('con');
  const viewer = storageFor('viewer');

  // Người nộp (p_mem) xem được ảnh hồ sơ của mình, cả khi đã duyệt.
  for (const id of ['ss_pending', 'ss_rejected', 'ss_approved', 'sub_member_approved']) {
    await assertSucceeds(readObj(mem, `clans/C1/media/scholarship/${id}/seed.jpg`));
  }
  // Ảnh vừa tải lên trước khi hồ sơ được tạo (tiền tố sub_<uid>_ của chính mình).
  await assertSucceeds(
    upload(mem, 'clans/C1/media/scholarship/sub_member_fresh/cert.jpg'),
  );
  await assertSucceeds(
    readObj(mem, 'clans/C1/media/scholarship/sub_member_fresh/cert.jpg'),
  );

  // Hồ sơ của người khác: thành viên thường và người chỉ xem đều bị chặn,
  // kể cả khi mã hồ sơ trùng tiền tố sub_<uid>_ của mình (sub_member_other là của p_other).
  for (const s of [mem, con, viewer]) {
    await assertFails(readObj(s, 'clans/C1/media/scholarship/ss_other/seed.jpg'));
    await assertFails(
      readObj(s, 'clans/C1/media/scholarship/sub_member_other/seed.jpg'),
    );
  }
  for (const id of ['ss_pending', 'ss_approved']) {
    await assertFails(readObj(con, `clans/C1/media/scholarship/${id}/seed.jpg`));
    await assertFails(readObj(viewer, `clans/C1/media/scholarship/${id}/seed.jpg`));
  }
  // Ảnh vừa tải của người khác cũng bị chặn.
  await assertFails(
    readObj(con, 'clans/C1/media/scholarship/sub_member_fresh/cert.jpg'),
  );

  // Ban khuyến học và quản trị họ xem được mọi hồ sơ.
  for (const uid of ['sch', 'admin']) {
    const s = storageFor(uid);
    for (const id of ['ss_pending', 'ss_other', 'sub_member_other', 'sub_member_fresh']) {
      const file = id === 'sub_member_fresh' ? 'cert.jpg' : 'seed.jpg';
      await assertSucceeds(readObj(s, `clans/C1/media/scholarship/${id}/${file}`));
    }
  }
  // badViewer có duties rác nhưng là người chỉ xem: không được coi là ban khuyến học.
  await assertFails(
    readObj(storageFor('badViewer'), 'clans/C1/media/scholarship/ss_other/seed.jpg'),
  );

  // Ảnh Bảng Vàng aw_* cả họ xem được; người ngoài họ thì không.
  for (const s of [mem, con, viewer]) {
    await assertSucceeds(readObj(s, 'clans/C1/media/scholarship/aw_1/seed.jpg'));
  }
  await assertFails(
    readObj(storageFor('stranger'), 'clans/C1/media/scholarship/aw_1/seed.jpg'),
  );

  // Các mục khác của họ vẫn theo luật cũ: thành viên nào cũng xem được.
  await assertSucceeds(readObj(con, 'clans/C1/media/genealogy/p_c2/seed.jpg'));
  await assertSucceeds(readObj(con, 'clans/C1/media/heritage/ha_1/seed.jpg'));
});

test('thủ quỹ tải được ảnh hoá đơn quỹ lên clans/{cid}/media/fund nhưng KHÔNG ghi đè hay xoá được; lễ nghi ghi/xoá được heritage', async () => {
  // Quỹ họ: thủ quỹ, khuyến học và admin tải mới được nhưng KHÔNG ai ghi đè hay xoá được.
  for (const uid of ['tres', 'sch', 'admin']) {
    const s = storageFor(uid);
    const p = `clans/C1/media/fund/fe_${uid}/receipt.jpg`;
    await assertSucceeds(upload(s, p));
    await assertFails(upload(s, p, SMALL_IMG, WEBP_META));
    await assertFails(removeObj(s, p));
    await assertFails(removeObj(s, 'clans/C1/media/fund/fe_1/seed.jpg'));
  }

  // Các vai trò không có quyền quỹ bị chặn tải hoá đơn.
  for (const uid of ['member', 'mgr2', 'sec', 'rites', 'viewer', 'badViewer']) {
    await assertFails(
      upload(storageFor(uid), `clans/C1/media/fund/fe_${uid}/hack.jpg`),
    );
  }

  // Di sản / lễ nghi: rites và admin ghi/xoá được; các vai trò khác bị chặn.
  for (const uid of ['rites', 'admin']) {
    const s = storageFor(uid);
    const p = `clans/C1/media/heritage/ha_${uid}/photo.jpg`;
    await assertSucceeds(upload(s, p));
    await assertSucceeds(upload(s, p, SMALL_IMG, PNG_META));
    await assertSucceeds(removeObj(s, p));
  }

  for (const uid of ['member', 'mgr2', 'sec', 'tres', 'sch', 'viewer', 'badViewer']) {
    const s = storageFor(uid);
    await assertFails(upload(s, `clans/C1/media/heritage/ha_${uid}/hack.jpg`));
    await assertFails(removeObj(s, 'clans/C1/media/heritage/ha_1/seed.jpg'));
  }
});

test('tệp không phải ảnh hoặc vượt 5 MB bị Storage rules từ chối; đường dẫn lạ bị chặn', async () => {
  const famAdmin = storageFor('famAdmin');
  const clanAdmin = storageFor('admin');

  // Sai contentType bị từ chối ở cả nhà và họ.
  for (const ct of ['text/plain', 'application/pdf', 'application/octet-stream']) {
    await assertFails(
      upload(famAdmin, 'families/F1/media/avatars/r1/bad.bin', SMALL_BIN, {
        contentType: ct,
      }),
    );
    await assertFails(
      upload(clanAdmin, 'clans/C1/media/heritage/h1/bad.bin', SMALL_BIN, {
        contentType: ct,
      }),
    );
  }

  // Ảnh đúng 5 MB hợp lệ; 5 MB + 1 byte bị từ chối.
  const exact5Mb = new Uint8Array(5 * MB);
  const over5Mb = new Uint8Array(5 * MB + 1);
  await assertSucceeds(
    upload(famAdmin, 'families/F1/media/heritage/r5m/ok.jpg', exact5Mb, IMG_META),
  );
  await assertFails(
    upload(famAdmin, 'families/F1/media/heritage/r5m/big.jpg', over5Mb, IMG_META),
  );
  await assertSucceeds(
    upload(clanAdmin, 'clans/C1/media/heritage/h5m/ok.png', exact5Mb, PNG_META),
  );
  await assertFails(
    upload(clanAdmin, 'clans/C1/media/heritage/h5m/big.png', over5Mb, PNG_META),
  );

  // Category rác và đường dẫn lạ / sai độ sâu bị chặn kể cả với admin.
  await assertFails(upload(famAdmin, 'families/F1/media/rogue/r1/a.jpg'));
  await assertFails(readObj(famAdmin, 'families/F1/media/rogue/r1/a.jpg'));
  await assertFails(upload(famAdmin, 'families/F1/media/avatars/r1/sub/a.jpg'));
  await assertFails(upload(famAdmin, 'families/F1/media/avatars/a.jpg'));

  await assertFails(upload(clanAdmin, 'clans/C1/media/rogue/r1/a.jpg'));
  await assertFails(readObj(clanAdmin, 'clans/C1/media/rogue/r1/a.jpg'));
  await assertFails(upload(clanAdmin, 'clans/C1/media/heritage/h1/sub/a.jpg'));
  await assertFails(upload(clanAdmin, 'clans/C1/other/a.jpg'));

  await assertFails(upload(famAdmin, 'public/a.jpg'));
  await assertFails(
    upload(famAdmin, 'users/famAdmin/other/a.bin', SMALL_BIN, VAULT_META),
  );
}, 20000);

test('users/{uid}/vault chỉ chủ tài khoản đọc ghi xoá được tệp mã hoá application/octet-stream <= 15 MB, người cùng nhà/họ bị chặn', async () => {
  const owner = storageFor('dual');
  const seedPath = 'users/dual/vault/doc1/seed.enc';
  const freshPath = 'users/dual/vault/doc2/blob.enc';

  // Chủ tài khoản đọc, tải lên, ghi đè, xoá được tệp mã hoá <= 15 MB.
  await assertSucceeds(readObj(owner, seedPath));
  await assertSucceeds(upload(owner, freshPath, SMALL_BIN, VAULT_META));
  await assertSucceeds(upload(owner, freshPath, SMALL_BIN, VAULT_META));
  await assertSucceeds(removeObj(owner, freshPath));

  // Đúng 15 MB được phép; 15 MB + 1 byte bị từ chối.
  const exact15Mb = new Uint8Array(15 * MB);
  const over15Mb = new Uint8Array(15 * MB + 1);
  await assertSucceeds(
    upload(owner, 'users/dual/vault/doc15/ok.enc', exact15Mb, VAULT_META),
  );
  await assertFails(
    upload(owner, 'users/dual/vault/doc15/big.enc', over15Mb, VAULT_META),
  );

  // Sai contentType (không phải application/octet-stream) bị từ chối.
  for (const ct of ['image/jpeg', 'text/plain', 'application/pdf']) {
    await assertFails(
      upload(owner, 'users/dual/vault/doc3/bad.bin', SMALL_BIN, {
        contentType: ct,
      }),
    );
  }

  // Sai độ sâu đường dẫn bị chặn.
  await assertFails(
    upload(owner, 'users/dual/vault/doc1/nested/blob.enc', SMALL_BIN, VAULT_META),
  );
  await assertFails(
    upload(owner, 'users/dual/vault/blob.enc', SMALL_BIN, VAULT_META),
  );

  // Người cùng nhà (kể cả admin nhà F1), cùng họ (kể cả admin họ C1), người lạ, chưa đăng nhập đều bị chặn.
  for (const s of [
    storageFor('famAdmin'),
    storageFor('famMember'),
    storageFor('senior'),
    storageFor('admin'),
    storageFor('stranger'),
    anonStorage(),
  ]) {
    await assertFails(readObj(s, seedPath));
    await assertFails(upload(s, seedPath, SMALL_BIN, VAULT_META));
    await assertFails(upload(s, 'users/dual/vault/doc9/hack.enc', SMALL_BIN, VAULT_META));
    await assertFails(removeObj(s, seedPath));
  }
}, 20000);

test('Wave 9: ảnh gia phả cho phép motherId sửa con nhỏ còn sống chưa claim; ảnh chứng từ quỹ không cho ghi đè', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore() as unknown as Firestore;
    await setDoc(doc(f, 'clans/C1/clanPersons/p_st_mother_kid'), {
      id: 'p_st_mother_kid',
      branchKey: 'chi 2',
      motherId: 'p_mem',
      isAlive: true,
      birthYear: 2020,
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_st_dead_kid'), {
      id: 'p_st_dead_kid',
      branchKey: 'chi 2',
      parentId: 'p_mem',
      isAlive: false,
      birthYear: 2020,
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_st_adult_kid'), {
      id: 'p_st_adult_kid',
      branchKey: 'chi 2',
      parentId: 'p_mem',
      isAlive: true,
      birthYear: 2000,
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_st_claimed_kid'), {
      id: 'p_st_claimed_kid',
      branchKey: 'chi 2',
      parentId: 'p_mem',
      isAlive: true,
      birthYear: 2020,
      lifecycleStatus: 'claimed',
    });
    await setDoc(doc(f, 'clans/C1/clanPersons/p_st_uid_kid'), {
      id: 'p_st_uid_kid',
      branchKey: 'chi 2',
      parentId: 'p_mem',
      isAlive: true,
      birthYear: 2020,
      claimedByAccountId: 'u_other',
    });
  });

  const mem = storageFor('member');
  await assertSucceeds(upload(mem, 'clans/C1/media/genealogy/p_st_mother_kid/ok.jpg'));
  for (const blocked of [
    'p_st_dead_kid',
    'p_st_adult_kid',
    'p_st_claimed_kid',
    'p_st_uid_kid',
    'p_st_nonexistent',
  ]) {
    await assertFails(upload(mem, `clans/C1/media/genealogy/${blocked}/blocked.jpg`));
  }

  // Chứng từ quỹ: thủ quỹ tạo mới được nhưng ghi đè (update) cùng đường dẫn bị chặn.
  const tres = storageFor('tres');
  const receiptPath = 'clans/C1/media/fund/fe_w9/receipt.jpg';
  await assertSucceeds(upload(tres, receiptPath));
  await assertFails(upload(tres, receiptPath));
}, 20000);
