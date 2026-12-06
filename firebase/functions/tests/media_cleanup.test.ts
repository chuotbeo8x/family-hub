import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { beforeAll, beforeEach, describe, expect, test } from 'vitest';
import * as allExports from '../src/index';
import * as mediaCleanupExports from '../src/media_cleanup';
import {
  handleMediaDocWritten,
  type StorageObjectDeleter,
} from '../src/media_cleanup';

const PROJECT_ID = 'demo-familyhub';

if (getApps().length === 0) {
  initializeApp({ projectId: PROJECT_ID });
}

const db = getFirestore();

class FakeStorageDeleter implements StorageObjectDeleter {
  readonly deleted: string[] = [];
  errorByPath = new Map<string, Error>();

  async deleteObject(storagePath: string): Promise<void> {
    const err = this.errorByPath.get(storagePath);
    if (err) {
      throw err;
    }
    this.deleted.push(storagePath);
  }
}

async function clearEmulatorFirestore(): Promise<void> {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  if (!host) {
    throw new Error(
      'Thiếu FIRESTORE_EMULATOR_HOST (phải chạy qua Firebase Emulator)',
    );
  }
  const resp = await fetch(
    `http://${host}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,
    { method: 'DELETE' },
  );
  if (!resp.ok) {
    throw new Error(
      `Không xoá được dữ liệu Firestore Emulator: ${resp.status}`,
    );
  }
}

function triggerDocumentPattern(exported: unknown): string | null {
  if (!exported || (typeof exported !== 'function' && typeof exported !== 'object')) {
    return null;
  }
  const endpoint = (exported as { __endpoint?: Record<string, unknown> }).__endpoint;
  if (!endpoint || typeof endpoint !== 'object') return null;
  const trigger = endpoint.eventTrigger as Record<string, unknown> | undefined;
  if (!trigger || typeof trigger !== 'object') return null;
  const patterns = trigger.eventFilterPathPatterns as Record<string, unknown> | undefined;
  if (patterns && typeof patterns.document === 'string') {
    return patterns.document;
  }
  const filters = trigger.eventFilters as Record<string, unknown> | undefined;
  if (filters && typeof filters.document === 'string') {
    return filters.document;
  }
  return null;
}

describe('Cloud Functions media_cleanup.ts', () => {
  beforeAll(() => {
    if (!process.env.FIRESTORE_EMULATOR_HOST) {
      throw new Error('Cần chạy với FIRESTORE_EMULATOR_HOST');
    }
  });

  beforeEach(async () => {
    await clearEmulatorFirestore();
  });

  test('xoá document heritageArticles/appliances/medicalVisits/termResults/scholarshipAwards/clanPersons xoá đúng object Storage thuộc đúng bản ghi', async () => {
    const deleter = new FakeStorageDeleter();

    // 1. families/{fid}/heritageArticles/{docId} (gồm trùng giữa imagePath và imagePaths)
    await handleMediaDocWritten({
      db,
      deleter,
      space: 'family',
      spaceId: 'F1',
      collection: 'heritageArticles',
      docId: 'her_1',
      before: {
        imagePath: 'storage:families/F1/media/heritage/her_1/p1.jpg',
        imagePaths: [
          'storage:families/F1/media/heritage/her_1/p1.jpg',
          'storage:families/F1/media/heritage/her_1/p2.jpg',
        ],
      },
      after: null,
    });

    // 2. families/{fid}/appliances/{docId}
    await handleMediaDocWritten({
      db,
      deleter,
      space: 'family',
      spaceId: 'F1',
      collection: 'appliances',
      docId: 'app_1',
      before: {
        photos: [
          'storage:families/F1/media/appliances/app_1/a1.jpg',
          'storage:families/F1/media/appliances/app_1/a2.jpg',
        ],
      },
      after: null,
    });

    // 3. families/{fid}/medicalVisits/{docId}
    await handleMediaDocWritten({
      db,
      deleter,
      space: 'family',
      spaceId: 'F1',
      collection: 'medicalVisits',
      docId: 'mv_1',
      before: {
        prescriptionPhoto: 'storage:families/F1/media/medical/mv_1/rx.jpg',
      },
      after: null,
    });

    // 4. families/{fid}/termResults/{docId}
    await handleMediaDocWritten({
      db,
      deleter,
      space: 'family',
      spaceId: 'F1',
      collection: 'termResults',
      docId: 'tr_1',
      before: {
        photoPath: 'storage:families/F1/media/education/tr_1/cert.jpg',
      },
      after: null,
    });

    // 5. families/{fid}/persons/{docId}
    await handleMediaDocWritten({
      db,
      deleter,
      space: 'family',
      spaceId: 'F1',
      collection: 'persons',
      docId: 'p_1',
      before: {
        avatarPath: 'storage:families/F1/media/avatars/p_1/av.jpg',
      },
      after: null,
    });

    // 6. clans/{cid}/heritageArticles/{docId}
    await handleMediaDocWritten({
      db,
      deleter,
      space: 'clan',
      spaceId: 'C1',
      collection: 'heritageArticles',
      docId: 'cher_1',
      before: {
        imagePath: 'storage:clans/C1/media/heritage/cher_1/c1.jpg',
        imagePaths: ['storage:clans/C1/media/heritage/cher_1/c1.jpg'],
      },
      after: null,
    });

    // 7. clans/{cid}/scholarshipSubmissions/{docId}
    await handleMediaDocWritten({
      db,
      deleter,
      space: 'clan',
      spaceId: 'C1',
      collection: 'scholarshipSubmissions',
      docId: 'sub_1',
      before: {
        photoPath: 'storage:clans/C1/media/scholarship/sub_1/sub.jpg',
      },
      after: null,
    });

    // 8. clans/{cid}/scholarshipAwards/{docId}
    await handleMediaDocWritten({
      db,
      deleter,
      space: 'clan',
      spaceId: 'C1',
      collection: 'scholarshipAwards',
      docId: 'aw_sub_1',
      before: {
        photoPath: 'storage:clans/C1/media/scholarship/aw_sub_1/award.jpg',
      },
      after: null,
    });

    // 9. clans/{cid}/clanPersons/{docId}
    await handleMediaDocWritten({
      db,
      deleter,
      space: 'clan',
      spaceId: 'C1',
      collection: 'clanPersons',
      docId: 'cp_1',
      before: {
        portraitPath: 'storage:clans/C1/media/genealogy/cp_1/por.jpg',
        burialPhotoPath: 'storage:clans/C1/media/genealogy/cp_1/bur.jpg',
      },
      after: null,
    });

    expect(deleter.deleted).toEqual([
      'families/F1/media/heritage/her_1/p1.jpg',
      'families/F1/media/heritage/her_1/p2.jpg',
      'families/F1/media/appliances/app_1/a1.jpg',
      'families/F1/media/appliances/app_1/a2.jpg',
      'families/F1/media/medical/mv_1/rx.jpg',
      'families/F1/media/education/tr_1/cert.jpg',
      'families/F1/media/avatars/p_1/av.jpg',
      'clans/C1/media/heritage/cher_1/c1.jpg',
      'clans/C1/media/scholarship/sub_1/sub.jpg',
      'clans/C1/media/scholarship/aw_sub_1/award.jpg',
      'clans/C1/media/genealogy/cp_1/por.jpg',
      'clans/C1/media/genealogy/cp_1/bur.jpg',
    ]);

    // 10. families/{fid}/members/{uid}: nếu persons/{personId} vẫn tham chiếu ảnh thì KHÔNG xoá;
    // nếu persons/{personId} đã bỏ ảnh thì xoá đúng object avatars/{personId}/...
    const famMemberDeleter = new FakeStorageDeleter();
    await db.doc('families/F1/persons/p_keep').set({
      id: 'p_keep',
      avatarPath: 'storage:families/F1/media/avatars/p_keep/still.jpg',
    });
    await handleMediaDocWritten({
      db,
      deleter: famMemberDeleter,
      space: 'family',
      spaceId: 'F1',
      collection: 'members',
      docId: 'u_keep',
      before: {
        personId: 'p_keep',
        avatarPath: 'storage:families/F1/media/avatars/p_keep/still.jpg',
      },
      after: null,
    });
    expect(famMemberDeleter.deleted).toEqual([]);

    await db.doc('families/F1/persons/p_gone').set({
      id: 'p_gone',
      avatarPath: 'storage:families/F1/media/avatars/p_gone/new.jpg',
    });
    await handleMediaDocWritten({
      db,
      deleter: famMemberDeleter,
      space: 'family',
      spaceId: 'F1',
      collection: 'members',
      docId: 'u_gone',
      before: {
        personId: 'p_gone',
        avatarPath: 'storage:families/F1/media/avatars/p_gone/old.jpg',
      },
      after: {
        personId: 'p_gone',
        avatarPath: 'storage:families/F1/media/avatars/p_gone/new.jpg',
      },
    });
    expect(famMemberDeleter.deleted).toEqual([
      'families/F1/media/avatars/p_gone/old.jpg',
    ]);

    // 11. clans/{cid}/members/{uid}: đối chiếu clanPersons/{personId} để không xoá nhầm ảnh còn dùng
    const clanMemberDeleter = new FakeStorageDeleter();
    await db.doc('clans/C1/clanPersons/cp_keep').set({
      id: 'cp_keep',
      portraitPath: 'storage:clans/C1/media/genealogy/cp_keep/still.jpg',
    });
    await handleMediaDocWritten({
      db,
      deleter: clanMemberDeleter,
      space: 'clan',
      spaceId: 'C1',
      collection: 'members',
      docId: 'u_ckeep',
      before: {
        personId: 'cp_keep',
        avatarPath: 'storage:clans/C1/media/genealogy/cp_keep/still.jpg',
      },
      after: null,
    });
    expect(clanMemberDeleter.deleted).toEqual([]);

    await db.doc('clans/C1/clanPersons/cp_gone').set({
      id: 'cp_gone',
      portraitPath: null,
    });
    await handleMediaDocWritten({
      db,
      deleter: clanMemberDeleter,
      space: 'clan',
      spaceId: 'C1',
      collection: 'members',
      docId: 'u_cgone',
      before: {
        personId: 'cp_gone',
        avatarPath: 'storage:clans/C1/media/genealogy/cp_gone/old.jpg',
      },
      after: null,
    });
    expect(clanMemberDeleter.deleted).toEqual([
      'clans/C1/media/genealogy/cp_gone/old.jpg',
    ]);

    // 12. Bỏ qua an toàn lỗi 404 / storage/object-not-found
    const notFoundDeleter = new FakeStorageDeleter();
    const err404 = Object.assign(new Error('No such object'), { code: 404 });
    const errCode = Object.assign(new Error('Not found'), {
      code: 'storage/object-not-found',
    });
    notFoundDeleter.errorByPath.set(
      'families/F1/media/heritage/her_nf/p1.jpg',
      err404,
    );
    notFoundDeleter.errorByPath.set(
      'families/F1/media/heritage/her_nf/p2.jpg',
      errCode,
    );
    const nfResult = await handleMediaDocWritten({
      db,
      deleter: notFoundDeleter,
      space: 'family',
      spaceId: 'F1',
      collection: 'heritageArticles',
      docId: 'her_nf',
      before: {
        imagePaths: [
          'storage:families/F1/media/heritage/her_nf/p1.jpg',
          'storage:families/F1/media/heritage/her_nf/p2.jpg',
          'storage:families/F1/media/heritage/her_nf/p3.jpg',
        ],
      },
      after: null,
    });
    expect(notFoundDeleter.deleted).toEqual([
      'families/F1/media/heritage/her_nf/p3.jpg',
    ]);
    expect(nfResult.deletedPaths).toEqual([
      'families/F1/media/heritage/her_nf/p3.jpg',
    ]);
  });

  test('cập nhật thay thế hoặc gỡ đường dẫn ảnh xoá object Storage cũ, giữ object mới và không xoá nhầm ảnh của doc khác hay không gian khác', async () => {
    const deleter = new FakeStorageDeleter();

    // Thay thế một phần ảnh: xoá p1, giữ p2 và p3
    await handleMediaDocWritten({
      db,
      deleter,
      space: 'family',
      spaceId: 'F1',
      collection: 'heritageArticles',
      docId: 'her_edit',
      before: {
        imagePath: 'storage:families/F1/media/heritage/her_edit/p1.jpg',
        imagePaths: [
          'storage:families/F1/media/heritage/her_edit/p1.jpg',
          'storage:families/F1/media/heritage/her_edit/p2.jpg',
        ],
      },
      after: {
        imagePath: 'storage:families/F1/media/heritage/her_edit/p2.jpg',
        imagePaths: [
          'storage:families/F1/media/heritage/her_edit/p2.jpg',
          'storage:families/F1/media/heritage/her_edit/p3.jpg',
        ],
      },
    });
    expect(deleter.deleted).toEqual([
      'families/F1/media/heritage/her_edit/p1.jpg',
    ]);

    // Gỡ imagePath nhưng imagePaths vẫn còn ref đó -> không xoá
    const keepDeleter = new FakeStorageDeleter();
    await handleMediaDocWritten({
      db,
      deleter: keepDeleter,
      space: 'family',
      spaceId: 'F1',
      collection: 'heritageArticles',
      docId: 'her_keep',
      before: {
        imagePath: 'storage:families/F1/media/heritage/her_keep/p1.jpg',
        imagePaths: ['storage:families/F1/media/heritage/her_keep/p1.jpg'],
      },
      after: {
        imagePath: null,
        imagePaths: ['storage:families/F1/media/heritage/her_keep/p1.jpg'],
      },
    });
    expect(keepDeleter.deleted).toEqual([]);

    // Chặn tấn công xoá chéo không gian, chéo category, chéo docId, traversal, vault, local_media
    const attackDeleter = new FakeStorageDeleter();
    const attackRes = await handleMediaDocWritten({
      db,
      deleter: attackDeleter,
      space: 'family',
      spaceId: 'F1',
      collection: 'heritageArticles',
      docId: 'her_1',
      before: {
        imagePaths: [
          'storage:families/F2/media/heritage/her_1/cross_family.jpg',
          'storage:clans/C1/media/heritage/her_1/cross_clan.jpg',
          'storage:families/F1/media/avatars/her_1/cross_cat.jpg',
          'storage:families/F1/media/heritage/her_other/cross_doc.jpg',
          'storage:families/F1/media/heritage/her_1/../../avatars/p1/traversal.jpg',
          'storage:users/u1/vault/doc1/secret.enc',
          'storage:clans/C1/media/fund/fe_1/receipt.jpg',
          'local_media:m_local_1',
          'https://example.com/a.jpg',
          'storage:families/F1/media/heritage/her_1/valid_own.jpg',
        ],
      },
      after: {
        imagePaths: [],
      },
    });
    expect(attackDeleter.deleted).toEqual([
      'families/F1/media/heritage/her_1/valid_own.jpg',
    ]);
    expect(attackRes.skippedPaths.length).toBeGreaterThanOrEqual(7);

    // reviewScholarship: scholarshipAwards/aw_sub_9 tạm trỏ ảnh của sub_9 rồi đổi sang aw_sub_9
    // -> tuyệt đối KHÔNG xoá ảnh clans/C1/media/scholarship/sub_9/... của submission!
    const awardDeleter = new FakeStorageDeleter();
    await handleMediaDocWritten({
      db,
      deleter: awardDeleter,
      space: 'clan',
      spaceId: 'C1',
      collection: 'scholarshipAwards',
      docId: 'aw_sub_9',
      before: {
        photoPath: 'storage:clans/C1/media/scholarship/sub_9/original.jpg',
      },
      after: {
        photoPath: 'storage:clans/C1/media/scholarship/aw_sub_9/copied.jpg',
      },
    });
    expect(awardDeleter.deleted).toEqual([]);

    // members/{uid} trỏ sang personId khác hoặc thiếu personId -> không xoá
    const memberAttackDeleter = new FakeStorageDeleter();
    await handleMediaDocWritten({
      db,
      deleter: memberAttackDeleter,
      space: 'family',
      spaceId: 'F1',
      collection: 'members',
      docId: 'u_1',
      before: {
        personId: 'p_1',
        avatarPath: 'storage:families/F1/media/avatars/p_victim/av.jpg',
      },
      after: {
        personId: 'p_1',
        avatarPath: null,
      },
    });
    await handleMediaDocWritten({
      db,
      deleter: memberAttackDeleter,
      space: 'family',
      spaceId: 'F1',
      collection: 'members',
      docId: 'u_2',
      before: {
        avatarPath: 'storage:families/F1/media/avatars/p_victim/av.jpg',
      },
      after: null,
    });
    expect(memberAttackDeleter.deleted).toEqual([]);
  });

  test('không bao giờ xoá ảnh hoá đơn của fundEntries và không có trigger nào gắn lên fundEntries', async () => {
    const deleter = new FakeStorageDeleter();
    const res = await handleMediaDocWritten({
      db,
      deleter,
      space: 'clan',
      spaceId: 'C1',
      collection: 'fundEntries',
      docId: 'fe_1',
      before: {
        receiptPath: 'storage:clans/C1/media/fund/fe_1/receipt.jpg',
      },
      after: null,
    });
    expect(res.deletedPaths).toEqual([]);
    expect(deleter.deleted).toEqual([]);

    // Kiểm tra mọi trigger export trong media_cleanup.ts và index.ts:
    // đủ 11 collection có ảnh và tuyệt đối không có trigger nào gắn lên fundEntries.
    const mediaTriggerDocs = new Set<string>();
    for (const [name, fn] of Object.entries(mediaCleanupExports)) {
      const docPattern = triggerDocumentPattern(fn);
      if (docPattern) {
        expect(docPattern, `Trigger ${name} không được gắn lên fundEntries`).not.toContain('fundEntries');
        mediaTriggerDocs.add(docPattern);
      }
    }

    const expectedTriggerDocs = [
      'families/{fid}/persons/{docId}',
      'families/{fid}/members/{uid}',
      'families/{fid}/heritageArticles/{docId}',
      'families/{fid}/appliances/{docId}',
      'families/{fid}/medicalVisits/{docId}',
      'families/{fid}/termResults/{docId}',
      'clans/{cid}/clanPersons/{docId}',
      'clans/{cid}/members/{uid}',
      'clans/{cid}/heritageArticles/{docId}',
      'clans/{cid}/scholarshipSubmissions/{docId}',
      'clans/{cid}/scholarshipAwards/{docId}',
    ];
    for (const expected of expectedTriggerDocs) {
      expect(mediaTriggerDocs.has(expected), `Thiếu trigger cho ${expected}`).toBe(true);
    }
    expect(mediaTriggerDocs.size).toBe(expectedTriggerDocs.length);

    // Bảo đảm index.ts re-export đầy đủ và không có bất kỳ trigger nào gắn fundEntries.
    const allTriggerDocs = new Set<string>();
    for (const [name, fn] of Object.entries(allExports)) {
      const docPattern = triggerDocumentPattern(fn);
      if (docPattern) {
        expect(docPattern, `Export ${name} ở index.ts không được gắn fundEntries`).not.toContain('fundEntries');
        allTriggerDocs.add(docPattern);
      }
    }
    for (const expected of expectedTriggerDocs) {
      expect(allTriggerDocs.has(expected), `index.ts chưa export trigger ${expected}`).toBe(true);
    }
  });
});
