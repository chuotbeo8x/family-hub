import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import functionsTest from 'firebase-functions-test';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import * as allExports from '../src/index';
import {
  createDefaultStoragePrefixDeleter,
  deleteClan,
  deleteFamily,
  handleDeleteClan,
  handleDeleteFamily,
  isNotFoundStorageError,
  leaveClan,
  leaveFamily,
  type StoragePrefixDeleter,
} from '../src/membership';

const PROJECT_ID = 'demo-familyhub';

if (getApps().length === 0) {
  initializeApp({ projectId: PROJECT_ID });
}

const fft = functionsTest({ projectId: PROJECT_ID });
const db = getFirestore();

const callLeaveFamily = fft.wrap(leaveFamily);
const callLeaveClan = fft.wrap(leaveClan);
const callDeleteFamily = fft.wrap(deleteFamily);
const callDeleteClan = fft.wrap(deleteClan);

class FakeStoragePrefixDeleter implements StoragePrefixDeleter {
  readonly prefixes: string[] = [];

  async deletePrefix(prefix: string): Promise<void> {
    this.prefixes.push(prefix);
  }
}

function makeRequest<T>(data: T, uid?: string) {
  return {
    data,
    auth: uid
      ? ({
          uid,
          token: {
            uid,
            name: 'Người Thử',
            email: `${uid}@example.com`,
          },
          rawToken: 'emulator-token',
        } as never)
      : undefined,
    rawRequest: {} as never,
    acceptsStreaming: false,
  };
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

async function seedFamily(
  fid: string,
  name: string,
  members: Array<{ uid: string; level: string; personId?: string; clanId?: string }>,
  opts: { settingsName?: string; wrappedSettings?: boolean } = {},
): Promise<void> {
  const nowIso = new Date().toISOString();
  await db.doc(`families/${fid}`).set({
    name,
    createdBy: members[0]?.uid ?? 'u_admin',
    createdAt: nowIso,
  });
  if (opts.settingsName !== undefined) {
    await db.doc(`families/${fid}/spaceSettings/value`).set(
      opts.wrappedSettings
        ? { value: { name: opts.settingsName } }
        : { name: opts.settingsName },
    );
  }
  for (const m of members) {
    await db.doc(`families/${fid}/members/${m.uid}`).set({
      personId: m.personId ?? `p_${m.uid}`,
      name: `Tên ${m.uid}`,
      level: m.level,
      joinedAt: nowIso,
    });
    const userPayload: Record<string, unknown> = { familyId: fid };
    if (m.clanId) userPayload.clanId = m.clanId;
    await db.doc(`users/${m.uid}`).set(userPayload, { merge: true });
  }
}

async function seedClan(
  cid: string,
  name: string,
  members: Array<{
    uid: string;
    level: string;
    personId?: string;
    duties?: string[];
    branchKey?: string;
    familyId?: string;
  }>,
  opts: { settingsName?: string; wrappedSettings?: boolean } = {},
): Promise<void> {
  const nowIso = new Date().toISOString();
  await db.doc(`clans/${cid}`).set({
    name,
    createdBy: members[0]?.uid ?? 'u_admin',
    createdAt: nowIso,
  });
  if (opts.settingsName !== undefined) {
    await db.doc(`clans/${cid}/spaceSettings/value`).set(
      opts.wrappedSettings
        ? { value: { name: opts.settingsName } }
        : { name: opts.settingsName },
    );
  }
  for (const m of members) {
    await db.doc(`clans/${cid}/members/${m.uid}`).set({
      personId: m.personId ?? `p_${m.uid}`,
      name: `Tên ${m.uid}`,
      level: m.level,
      duties: m.duties ?? [],
      branchKey: m.branchKey ?? 'chi 1',
      joinedAt: nowIso,
    });
    const userPayload: Record<string, unknown> = { clanId: cid };
    if (m.familyId) userPayload.familyId = m.familyId;
    await db.doc(`users/${m.uid}`).set(userPayload, { merge: true });
  }
}

describe('Cloud Functions membership.ts', () => {
  beforeAll(() => {
    if (!process.env.FIRESTORE_EMULATOR_HOST) {
      throw new Error('Cần chạy với FIRESTORE_EMULATOR_HOST');
    }
  });

  beforeEach(async () => {
    await clearEmulatorFirestore();
  });

  afterAll(() => {
    fft.cleanup();
  });

  test('index.ts export đủ 4 callable leaveFamily, deleteFamily, leaveClan, deleteClan ở vùng asia-southeast1', () => {
    for (const [name, fn] of [
      ['leaveFamily', leaveFamily],
      ['deleteFamily', deleteFamily],
      ['leaveClan', leaveClan],
      ['deleteClan', deleteClan],
    ] as const) {
      expect((allExports as Record<string, unknown>)[name]).toBeDefined();
      const endpoint = (fn as unknown as { __endpoint?: Record<string, unknown> }).__endpoint;
      expect(endpoint?.callableTrigger).toBeDefined();
      expect(endpoint?.region).toEqual(['asia-southeast1']);
    }
  });

  test('isNotFoundStorageError nhận diện đúng các lỗi not-found/bucket trống, mảng [Error(404)] và bỏ qua lỗi khác', () => {
    expect(isNotFoundStorageError({ code: 404 })).toBe(true);
    expect(isNotFoundStorageError({ code: '404' })).toBe(true);
    expect(isNotFoundStorageError({ status: 404 })).toBe(true);
    expect(isNotFoundStorageError({ code: 'storage/object-not-found' })).toBe(true);
    expect(isNotFoundStorageError({ code: 'storage/bucket-not-found' })).toBe(true);
    expect(isNotFoundStorageError(new Error('No such bucket'))).toBe(true);
    expect(isNotFoundStorageError(new Error('No such object'))).toBe(true);
    expect(isNotFoundStorageError(new Error('The specified bucket does not exist'))).toBe(true);
    expect(isNotFoundStorageError([Object.assign(new Error('Not Found'), { code: 404 })])).toBe(true);
    expect(
      isNotFoundStorageError([
        { code: 404 },
        new Error('No such object'),
        { code: 'storage/object-not-found' },
      ]),
    ).toBe(true);
    expect(isNotFoundStorageError([{ code: 404 }, { code: 500 }])).toBe(false);
    expect(isNotFoundStorageError([])).toBe(false);
    expect(isNotFoundStorageError(['not-found'])).toBe(false);
    expect(isNotFoundStorageError({ code: 500, message: 'Internal error' })).toBe(false);
    expect(isNotFoundStorageError(new Error('Permission denied'))).toBe(false);
    expect(isNotFoundStorageError(null)).toBe(false);
  });

  test('createDefaultStoragePrefixDeleter phân trang với autoPaginate: false, ignoreNotFound: true, chịu được [Error(404)] và bucket chưa khởi tạo', async () => {
    const getFilesCalls: Array<Record<string, unknown>> = [];
    const deleteCalls: Array<{ path: string; options: unknown }> = [];

    const makeFakeFile = (path: string, errorToThrow?: unknown) => ({
      async delete(options?: { ignoreNotFound?: boolean }) {
        deleteCalls.push({ path, options });
        if (errorToThrow !== undefined) {
          throw errorToThrow;
        }
      },
    });

    const fakeBucket = {
      async getFiles(options: {
        prefix: string;
        autoPaginate: false;
        maxResults: number;
        pageToken?: string;
      }) {
        getFilesCalls.push(options);
        if (!options.pageToken) {
          return [
            [
              makeFakeFile('families/F1/a.jpg'),
              makeFakeFile('families/F1/raced.jpg', [
                Object.assign(new Error('No such object'), { code: 404 }),
              ]),
            ],
            { pageToken: 'page_2' },
          ] as const;
        }
        return [
          [
            makeFakeFile('families/F1/b.jpg', { code: 404 }),
            makeFakeFile('families/F1/c.jpg'),
          ],
          null,
        ] as const;
      },
    };

    const deleter = createDefaultStoragePrefixDeleter(() => fakeBucket as never);
    await expect(deleter.deletePrefix('families/F1/')).resolves.toBeUndefined();

    expect(getFilesCalls).toEqual([
      { prefix: 'families/F1/', autoPaginate: false, maxResults: 200 },
      { prefix: 'families/F1/', autoPaginate: false, maxResults: 200, pageToken: 'page_2' },
    ]);
    expect(deleteCalls).toEqual([
      { path: 'families/F1/a.jpg', options: { ignoreNotFound: true } },
      { path: 'families/F1/raced.jpg', options: { ignoreNotFound: true } },
      { path: 'families/F1/b.jpg', options: { ignoreNotFound: true } },
      { path: 'families/F1/c.jpg', options: { ignoreNotFound: true } },
    ]);

    // Bucket chưa khởi tạo hoặc getFiles gặp mảng [Error(404)] -> bỏ qua an toàn.
    const missingBucketDeleter = createDefaultStoragePrefixDeleter(
      () =>
        ({
          async getFiles() {
            throw [Object.assign(new Error('No such bucket'), { code: 404 })];
          },
        }) as never,
    );
    await expect(
      missingBucketDeleter.deletePrefix('families/F_NO_BUCKET/'),
    ).resolves.toBeUndefined();

    const defaultMissingConfigDeleter = createDefaultStoragePrefixDeleter();
    await expect(
      defaultMissingConfigDeleter.deletePrefix('families/F_NO_CONFIG/'),
    ).resolves.toBeUndefined();

    // Lỗi thật (500 hoặc mảng lẫn lỗi 500) phải ném ra ngoài, không nuốt lỗi.
    const brokenDeleter = createDefaultStoragePrefixDeleter(
      () =>
        ({
          async getFiles() {
            return [[makeFakeFile('families/F1/fail.jpg', [{ code: 404 }, { code: 500 }])], null];
          },
        }) as never,
    );
    await expect(brokenDeleter.deletePrefix('families/F1/')).rejects.toEqual([
      { code: 404 },
      { code: 500 },
    ]);
  });

  describe('Nhóm 1: Quản trị duy nhất gọi rời khi còn người khác nhưng thiếu hoặc sai successorUid', () => {
    test('leaveFamily từ chối failed-precondition với thông báo yêu cầu chọn người quản trị thay, giữ nguyên dữ liệu', async () => {
      await seedFamily('F1', 'Nhà 1', [
        { uid: 'u_admin', level: 'admin' },
        { uid: 'u_mem', level: 'member' },
      ]);

      await expect(
        callLeaveFamily(makeRequest({ familyId: 'F1' }, 'u_admin')),
      ).rejects.toMatchObject({
        code: 'failed-precondition',
        message: 'Hãy chọn người quản trị thay bạn trước khi rời.',
      });

      await expect(
        callLeaveFamily(makeRequest({ familyId: 'F1', successorUid: '   ' }, 'u_admin')),
      ).rejects.toMatchObject({
        code: 'failed-precondition',
        message: 'Hãy chọn người quản trị thay bạn trước khi rời.',
      });

      // successorUid sai (tự chọn mình, đường dẫn bẩn, hoặc không có trong nhà).
      await expect(
        callLeaveFamily(makeRequest({ familyId: 'F1', successorUid: 'u_admin' }, 'u_admin')),
      ).rejects.toMatchObject({ code: 'invalid-argument' });
      await expect(
        callLeaveFamily(makeRequest({ familyId: 'F1', successorUid: 'a/b' }, 'u_admin')),
      ).rejects.toMatchObject({ code: 'invalid-argument' });
      await expect(
        callLeaveFamily(makeRequest({ familyId: 'F1', successorUid: 'u_stranger' }, 'u_admin')),
      ).rejects.toMatchObject({ code: 'failed-precondition' });

      expect((await db.doc('families/F1/members/u_admin').get()).exists).toBe(true);
      expect((await db.doc('families/F1/members/u_mem').get()).data()?.level).toBe('member');
      expect((await db.doc('users/u_admin').get()).data()?.familyId).toBe('F1');
    });

    test('leaveClan từ chối failed-precondition với thông báo yêu cầu chọn người quản trị thay, giữ nguyên dữ liệu', async () => {
      await seedClan('C1', 'Họ 1', [
        { uid: 'u_admin', level: 'admin' },
        { uid: 'u_mgr', level: 'manager' },
      ]);

      await expect(
        callLeaveClan(makeRequest({ clanId: 'C1' }, 'u_admin')),
      ).rejects.toMatchObject({
        code: 'failed-precondition',
        message: 'Hãy chọn người quản trị thay bạn trước khi rời.',
      });

      await expect(
        callLeaveClan(makeRequest({ clanId: 'C1', successorUid: 'u_admin' }, 'u_admin')),
      ).rejects.toMatchObject({ code: 'invalid-argument' });
      await expect(
        callLeaveClan(makeRequest({ clanId: 'C1', successorUid: '..' }, 'u_admin')),
      ).rejects.toMatchObject({ code: 'invalid-argument' });
      await expect(
        callLeaveClan(makeRequest({ clanId: 'C1', successorUid: 'u_stranger' }, 'u_admin')),
      ).rejects.toMatchObject({ code: 'failed-precondition' });

      expect((await db.doc('clans/C1/members/u_admin').get()).exists).toBe(true);
      expect((await db.doc('clans/C1/members/u_mgr').get()).data()?.level).toBe('manager');
      expect((await db.doc('users/u_admin').get()).data()?.clanId).toBe('C1');
    });
  });

  describe('Nhóm 2: Quản trị duy nhất truyền successorUid hợp lệ -> trao quyền nguyên tử và rời', () => {
    test('leaveFamily nâng successorUid lên admin, xoá mình khỏi members và dọn users/{uid}.familyId (giữ clanId nếu có)', async () => {
      await seedFamily('F1', 'Nhà 1', [
        { uid: 'u_admin', level: 'admin', clanId: 'C9' },
        { uid: 'u_mem', level: 'member' },
      ]);
      await seedFamily('F2', 'Nhà 2', [
        { uid: 'u_only_fam', level: 'admin' },
        { uid: 'u_mem2', level: 'member' },
      ]);

      // Có clanId -> giữ clanId, xoá familyId. Đọc familyId từ users/{uid} khi không truyền.
      const res1 = await callLeaveFamily(
        makeRequest({ successorUid: 'u_mem' }, 'u_admin'),
      );
      expect(res1).toEqual({
        status: 'left',
        familyId: 'F1',
        transferredToUid: 'u_mem',
      });
      expect((await db.doc('families/F1/members/u_admin').get()).exists).toBe(false);
      expect((await db.doc('families/F1/members/u_mem').get()).data()).toMatchObject({
        personId: 'p_u_mem',
        level: 'admin',
        _by: 'cloud_function',
      });
      const user1 = await db.doc('users/u_admin').get();
      expect(user1.exists).toBe(true);
      expect(user1.data()?.familyId).toBeUndefined();
      expect(user1.data()?.clanId).toBe('C9');

      // Không có clanId -> xoá hẳn users/{uid}.
      const res2 = await callLeaveFamily(
        makeRequest({ familyId: 'F2', successorUid: 'u_mem2' }, 'u_only_fam'),
      );
      expect(res2).toEqual({
        status: 'left',
        familyId: 'F2',
        transferredToUid: 'u_mem2',
      });
      expect((await db.doc('families/F2/members/u_mem2').get()).data()?.level).toBe('admin');
      expect((await db.doc('users/u_only_fam').get()).exists).toBe(false);
    });

    test('leaveClan nâng successorUid lên admin, giữ nguyên duties/branchKey và dọn users/{uid}.clanId (giữ familyId nếu có)', async () => {
      await seedClan('C1', 'Họ Nguyễn', [
        { uid: 'u_admin', level: 'admin', familyId: 'F9' },
        { uid: 'u_mgr', level: 'manager', duties: ['treasurer'], branchKey: 'chi 2' },
      ]);
      await seedClan('C2', 'Họ Trần', [
        { uid: 'u_only_clan', level: 'admin' },
        { uid: 'u_mem2', level: 'member' },
      ]);

      const res1 = await callLeaveClan(
        makeRequest({ successorUid: 'u_mgr' }, 'u_admin'),
      );
      expect(res1).toEqual({
        status: 'left',
        clanId: 'C1',
        transferredToUid: 'u_mgr',
      });
      expect((await db.doc('clans/C1/members/u_admin').get()).exists).toBe(false);
      expect((await db.doc('clans/C1/members/u_mgr').get()).data()).toMatchObject({
        personId: 'p_u_mgr',
        level: 'admin',
        duties: ['treasurer'],
        branchKey: 'chi 2',
        _by: 'cloud_function',
      });
      const user1 = await db.doc('users/u_admin').get();
      expect(user1.exists).toBe(true);
      expect(user1.data()?.clanId).toBeUndefined();
      expect(user1.data()?.familyId).toBe('F9');

      const res2 = await callLeaveClan(
        makeRequest({ clanId: 'C2', successorUid: 'u_mem2' }, 'u_only_clan'),
      );
      expect(res2).toEqual({
        status: 'left',
        clanId: 'C2',
        transferredToUid: 'u_mem2',
      });
      expect((await db.doc('clans/C2/members/u_mem2').get()).data()?.level).toBe('admin');
      expect((await db.doc('users/u_only_clan').get()).exists).toBe(false);
    });
  });

  describe('Nhóm 3: Hai quản trị cùng gọi rời đồng thời -> chỉ 1 người rời được', () => {
    test('leaveFamily đồng thời của 2 admin: 1 thành công, 1 nhận failed-precondition', async () => {
      await seedFamily('F_RACE', 'Nhà Đua', [
        { uid: 'u_a1', level: 'admin' },
        { uid: 'u_a2', level: 'admin' },
        { uid: 'u_mem', level: 'member' },
      ]);

      const results = await Promise.allSettled([
        callLeaveFamily(makeRequest({ familyId: 'F_RACE' }, 'u_a1')),
        callLeaveFamily(makeRequest({ familyId: 'F_RACE' }, 'u_a2')),
      ]);

      const fulfilled = results.filter((r) => r.status === 'fulfilled');
      const rejected = results.filter((r) => r.status === 'rejected');
      expect(fulfilled).toHaveLength(1);
      expect(rejected).toHaveLength(1);
      expect((rejected[0] as PromiseRejectedResult).reason).toMatchObject({
        code: 'failed-precondition',
        message: 'Hãy chọn người quản trị thay bạn trước khi rời.',
      });

      const membersSnap = await db.collection('families/F_RACE/members').get();
      expect(membersSnap.size).toBe(2);
      const adminDocs = membersSnap.docs.filter((d) => d.data().level === 'admin');
      expect(adminDocs).toHaveLength(1);
    });

    test('leaveClan đồng thời của 2 admin: 1 thành công, 1 nhận failed-precondition', async () => {
      await seedClan('C_RACE', 'Họ Đua', [
        { uid: 'u_a1', level: 'admin' },
        { uid: 'u_a2', level: 'admin' },
        { uid: 'u_mem', level: 'member' },
      ]);

      const results = await Promise.allSettled([
        callLeaveClan(makeRequest({ clanId: 'C_RACE' }, 'u_a1')),
        callLeaveClan(makeRequest({ clanId: 'C_RACE' }, 'u_a2')),
      ]);

      const fulfilled = results.filter((r) => r.status === 'fulfilled');
      const rejected = results.filter((r) => r.status === 'rejected');
      expect(fulfilled).toHaveLength(1);
      expect(rejected).toHaveLength(1);
      expect((rejected[0] as PromiseRejectedResult).reason).toMatchObject({
        code: 'failed-precondition',
        message: 'Hãy chọn người quản trị thay bạn trước khi rời.',
      });

      const membersSnap = await db.collection('clans/C_RACE/members').get();
      expect(membersSnap.size).toBe(2);
      const adminDocs = membersSnap.docs.filter((d) => d.data().level === 'admin');
      expect(adminDocs).toHaveLength(1);
    });
  });

  describe('Nhóm 4: Thành viên thường / admin còn admin khác rời bình thường, chặn non-admin truyền successorUid', () => {
    test('leaveFamily cho member, senior và admin khi còn admin khác; chặn non-admin truyền successorUid, chưa đăng nhập và fid bẩn', async () => {
      await seedFamily('F1', 'Nhà 1', [
        { uid: 'u_a1', level: 'admin' },
        { uid: 'u_a2', level: 'admin' },
        { uid: 'u_mem', level: 'member', clanId: 'C1' },
        { uid: 'u_sen', level: 'senior' },
      ]);

      await expect(
        callLeaveFamily(makeRequest({ familyId: 'F1' })),
      ).rejects.toMatchObject({ code: 'unauthenticated' });

      await expect(
        callLeaveFamily(makeRequest({ familyId: 'F1/sub' }, 'u_mem')),
      ).rejects.toMatchObject({ code: 'failed-precondition' });
      await expect(
        callLeaveFamily(makeRequest({ familyId: '..' }, 'u_mem')),
      ).rejects.toMatchObject({ code: 'failed-precondition' });

      // Thành viên thường truyền successorUid -> permission-denied.
      await expect(
        callLeaveFamily(makeRequest({ familyId: 'F1', successorUid: 'u_sen' }, 'u_mem')),
      ).rejects.toMatchObject({ code: 'permission-denied' });

      // Member (có clanId) rời bình thường.
      expect(
        await callLeaveFamily(makeRequest({ familyId: 'F1' }, 'u_mem')),
      ).toEqual({ status: 'left', familyId: 'F1' });
      expect((await db.doc('families/F1/members/u_mem').get()).exists).toBe(false);
      expect((await db.doc('users/u_mem').get()).data()?.clanId).toBe('C1');
      expect((await db.doc('users/u_mem').get()).data()?.familyId).toBeUndefined();

      // Senior rời bình thường.
      expect(
        await callLeaveFamily(makeRequest({ familyId: 'F1' }, 'u_sen')),
      ).toEqual({ status: 'left', familyId: 'F1' });
      expect((await db.doc('families/F1/members/u_sen').get()).exists).toBe(false);

      // Admin 1 khi vẫn còn Admin 2 -> rời bình thường mà không cần successorUid.
      expect(
        await callLeaveFamily(makeRequest({ familyId: 'F1' }, 'u_a1')),
      ).toEqual({ status: 'left', familyId: 'F1' });
      expect((await db.doc('families/F1/members/u_a1').get()).exists).toBe(false);
      expect((await db.doc('families/F1/members/u_a2').get()).data()?.level).toBe('admin');

      // Idempotent khi đã bị xoá khỏi members nhưng users/{uid} còn stale.
      await db.doc('users/u_stale').set({ familyId: 'F1', clanId: 'C1' });
      expect(
        await callLeaveFamily(makeRequest({ familyId: 'F1' }, 'u_stale')),
      ).toEqual({ status: 'left', familyId: 'F1' });
      expect((await db.doc('users/u_stale').get()).data()?.familyId).toBeUndefined();
      expect((await db.doc('users/u_stale').get()).data()?.clanId).toBe('C1');
    });

    test('leaveClan cho member, viewer và admin khi còn admin khác; chặn non-admin truyền successorUid', async () => {
      await seedClan('C1', 'Họ 1', [
        { uid: 'u_a1', level: 'admin' },
        { uid: 'u_a2', level: 'admin' },
        { uid: 'u_mem', level: 'member', familyId: 'F1' },
        { uid: 'u_view', level: 'viewer' },
      ]);

      await expect(
        callLeaveClan(makeRequest({ clanId: 'C1' })),
      ).rejects.toMatchObject({ code: 'unauthenticated' });

      await expect(
        callLeaveClan(makeRequest({ clanId: '' }, 'u_mem')),
      ).rejects.toMatchObject({ code: 'failed-precondition' });

      await expect(
        callLeaveClan(makeRequest({ clanId: 'C1', successorUid: 'u_view' }, 'u_mem')),
      ).rejects.toMatchObject({ code: 'permission-denied' });

      expect(
        await callLeaveClan(makeRequest({ clanId: 'C1' }, 'u_mem')),
      ).toEqual({ status: 'left', clanId: 'C1' });
      expect((await db.doc('users/u_mem').get()).data()?.familyId).toBe('F1');
      expect((await db.doc('users/u_mem').get()).data()?.clanId).toBeUndefined();

      expect(
        await callLeaveClan(makeRequest({ clanId: 'C1' }, 'u_view')),
      ).toEqual({ status: 'left', clanId: 'C1' });

      expect(
        await callLeaveClan(makeRequest({ clanId: 'C1' }, 'u_a1')),
      ).toEqual({ status: 'left', clanId: 'C1' });
      expect((await db.doc('clans/C1/members/u_a1').get()).exists).toBe(false);
      expect((await db.doc('clans/C1/members/u_a2').get()).data()?.level).toBe('admin');

      // Idempotent khi đã không còn trong members nhưng pointer vẫn trỏ C1.
      await db.doc('users/u_stale').set({ clanId: 'C1' });
      expect(
        await callLeaveClan(makeRequest({ clanId: 'C1' }, 'u_stale')),
      ).toEqual({ status: 'left', clanId: 'C1' });
      expect((await db.doc('users/u_stale').get()).exists).toBe(false);
    });

    test('admin còn admin khác truyền successorUid sai -> invalid-argument; hợp lệ -> nâng/giữ quyền và rời', async () => {
      await seedFamily('F_MULTI', 'Nhà Nhiều Admin', [
        { uid: 'u_a1', level: 'admin' },
        { uid: 'u_a2', level: 'admin' },
        { uid: 'u_mem', level: 'member' },
      ]);

      await expect(
        callLeaveFamily(
          makeRequest({ familyId: 'F_MULTI', successorUid: 'u_stranger' }, 'u_a1'),
        ),
      ).rejects.toMatchObject({
        code: 'invalid-argument',
        message: 'Người được chọn quản trị thay không tồn tại trong nhóm.',
      });
      await expect(
        callLeaveFamily(
          makeRequest({ familyId: 'F_MULTI', successorUid: 'u_a1' }, 'u_a1'),
        ),
      ).rejects.toMatchObject({
        code: 'invalid-argument',
        message: 'Người được chọn quản trị thay không tồn tại trong nhóm.',
      });
      await expect(
        callLeaveFamily(
          makeRequest({ familyId: 'F_MULTI', successorUid: 'bad/id' }, 'u_a1'),
        ),
      ).rejects.toMatchObject({
        code: 'invalid-argument',
        message: 'Người được chọn quản trị thay không tồn tại trong nhóm.',
      });
      expect((await db.doc('families/F_MULTI/members/u_a1').get()).exists).toBe(true);

      // Admin truyền successorUid là member hợp lệ -> nâng lên admin trước khi rời.
      expect(
        await callLeaveFamily(
          makeRequest({ familyId: 'F_MULTI', successorUid: 'u_mem' }, 'u_a1'),
        ),
      ).toEqual({ status: 'left', familyId: 'F_MULTI', transferredToUid: 'u_mem' });
      expect((await db.doc('families/F_MULTI/members/u_a1').get()).exists).toBe(false);
      expect((await db.doc('families/F_MULTI/members/u_mem').get()).data()?.level).toBe('admin');

      // Kiểm tra tương tự cho clan: admin còn admin khác truyền successorUid sai/đúng.
      await seedClan('C_MULTI', 'Họ Nhiều Admin', [
        { uid: 'u_ca1', level: 'admin' },
        { uid: 'u_ca2', level: 'admin' },
        { uid: 'u_cmem', level: 'member' },
      ]);

      await expect(
        callLeaveClan(
          makeRequest({ clanId: 'C_MULTI', successorUid: 'u_stranger' }, 'u_ca1'),
        ),
      ).rejects.toMatchObject({
        code: 'invalid-argument',
        message: 'Người được chọn quản trị thay không tồn tại trong nhóm.',
      });
      await expect(
        callLeaveClan(
          makeRequest({ clanId: 'C_MULTI', successorUid: 'u_ca1' }, 'u_ca1'),
        ),
      ).rejects.toMatchObject({
        code: 'invalid-argument',
        message: 'Người được chọn quản trị thay không tồn tại trong nhóm.',
      });

      // Truyền admin khác làm successorUid -> giữ admin cho u_ca2 và rời.
      expect(
        await callLeaveClan(
          makeRequest({ clanId: 'C_MULTI', successorUid: 'u_ca2' }, 'u_ca1'),
        ),
      ).toEqual({ status: 'left', clanId: 'C_MULTI', transferredToUid: 'u_ca2' });
      expect((await db.doc('clans/C_MULTI/members/u_ca1').get()).exists).toBe(false);
      expect((await db.doc('clans/C_MULTI/members/u_ca2').get()).data()?.level).toBe('admin');
    });
  });

  describe('Nhóm 5: Chỉ còn một mình gọi rời -> admin bị từ chối, thành viên thường vẫn rời được', () => {
    test('leaveFamily: admin duy nhất bị từ chối failed-precondition (hoặc invalid-argument nếu truyền successorUid)', async () => {
      await seedFamily('F_SOLO', 'Nhà Một Mình', [
        { uid: 'u_solo', level: 'admin' },
      ]);

      await expect(
        callLeaveFamily(makeRequest({ familyId: 'F_SOLO' }, 'u_solo')),
      ).rejects.toMatchObject({
        code: 'failed-precondition',
        message: 'Chỉ còn mình bạn trong nhà. Hãy dùng chức năng Xoá nhà.',
      });

      await expect(
        callLeaveFamily(
          makeRequest({ familyId: 'F_SOLO', successorUid: 'u_other' }, 'u_solo'),
        ),
      ).rejects.toMatchObject({ code: 'invalid-argument' });

      expect((await db.doc('families/F_SOLO/members/u_solo').get()).exists).toBe(true);
    });

    test('leaveClan: admin duy nhất bị từ chối failed-precondition (hoặc invalid-argument nếu truyền successorUid)', async () => {
      await seedClan('C_SOLO', 'Họ Một Mình', [
        { uid: 'u_solo', level: 'admin' },
      ]);

      await expect(
        callLeaveClan(makeRequest({ clanId: 'C_SOLO' }, 'u_solo')),
      ).rejects.toMatchObject({
        code: 'failed-precondition',
        message: 'Chỉ còn mình bạn trong họ. Hãy dùng chức năng Xoá họ.',
      });

      await expect(
        callLeaveClan(
          makeRequest({ clanId: 'C_SOLO', successorUid: 'u_other' }, 'u_solo'),
        ),
      ).rejects.toMatchObject({ code: 'invalid-argument' });

      expect((await db.doc('clans/C_SOLO/members/u_solo').get()).exists).toBe(true);
    });

    test('thành viên thường (member/senior trong nhà, viewer/member/manager trong họ) còn một mình vẫn rời được và dọn sạch dữ liệu', async () => {
      await seedFamily('F_SOLO_MEM', 'Nhà Thành Viên', [
        { uid: 'u_solo_mem', level: 'member', clanId: 'C_KEEP' },
      ]);
      await seedFamily('F_SOLO_SEN', 'Nhà Cao Tuổi', [
        { uid: 'u_solo_sen', level: 'senior' },
      ]);

      // Non-admin truyền successorUid vẫn bị chặn permission-denied.
      await expect(
        callLeaveFamily(
          makeRequest({ familyId: 'F_SOLO_MEM', successorUid: 'u_other' }, 'u_solo_mem'),
        ),
      ).rejects.toMatchObject({ code: 'permission-denied' });

      expect(
        await callLeaveFamily(makeRequest({ familyId: 'F_SOLO_MEM' }, 'u_solo_mem')),
      ).toEqual({ status: 'left', familyId: 'F_SOLO_MEM' });
      expect((await db.doc('families/F_SOLO_MEM/members/u_solo_mem').get()).exists).toBe(false);
      const userMem = await db.doc('users/u_solo_mem').get();
      expect(userMem.exists).toBe(true);
      expect(userMem.data()?.familyId).toBeUndefined();
      expect(userMem.data()?.clanId).toBe('C_KEEP');

      expect(
        await callLeaveFamily(makeRequest({ familyId: 'F_SOLO_SEN' }, 'u_solo_sen')),
      ).toEqual({ status: 'left', familyId: 'F_SOLO_SEN' });
      expect((await db.doc('families/F_SOLO_SEN/members/u_solo_sen').get()).exists).toBe(false);
      expect((await db.doc('users/u_solo_sen').get()).exists).toBe(false);

      // Các vai trò không phải admin trong họ: viewer, member, manager.
      for (const [idx, role] of (['viewer', 'member', 'manager'] as const).entries()) {
        const cid = `C_SOLO_${idx}`;
        const uid = `u_solo_${role}`;
        await seedClan(cid, `Họ ${role}`, [
          { uid, level: role, familyId: role === 'viewer' ? 'F_KEEP' : undefined },
        ]);

        expect(
          await callLeaveClan(makeRequest({ clanId: cid }, uid)),
        ).toEqual({ status: 'left', clanId: cid });
        expect((await db.doc(`clans/${cid}/members/${uid}`).get()).exists).toBe(false);
        const uSnap = await db.doc(`users/${uid}`).get();
        if (role === 'viewer') {
          expect(uSnap.exists).toBe(true);
          expect(uSnap.data()?.clanId).toBeUndefined();
          expect(uSnap.data()?.familyId).toBe('F_KEEP');
        } else {
          expect(uSnap.exists).toBe(false);
        }
      }
    });
  });

  describe('Nhóm 6: deleteFamily và deleteClan xoá sạch dữ liệu, subcollections, invites và Storage', () => {
    test('deleteFamily xoá sạch nhà, toàn bộ subcollection, invites, gọi storageDeleter và giữ nguyên clanId nếu có', async () => {
      const storageDeleter = new FakeStoragePrefixDeleter();
      await seedFamily(
        'F_DEL',
        'Tên Cũ',
        [{ uid: 'u_admin', level: 'admin', clanId: 'C_KEEP' }],
        { settingsName: 'Nhà Ông Nội' },
      );
      await db.doc('families/F_DEL/persons/p1').set({ id: 'p1', fullName: 'Ông Nội' });
      await db.doc('families/F_DEL/tasks/t1').set({ id: 't1', title: 'Giỗ' });
      await db.doc('families/F_DEL/heritageArticles/h1').set({ id: 'h1', title: 'Kỷ niệm' });
      await db.doc('families/F_DEL/directMessages/dm1').set({ id: 'dm1', content: 'Chào' });
      await db.doc('families/F_DEL/sosAlerts/s1').set({ id: 's1', isTest: false });
      await db.doc('families/F_DEL/sentReminders/r1').set({ sentAt: '2026-12-06' });
      await db.doc('invites/INV_DEL_1').set({ familyId: 'F_DEL', maxUses: 5, uses: 0 });
      await db.doc('invites/INV_DEL_2').set({ familyId: 'F_DEL', maxUses: 5, uses: 1 });
      await db.doc('invites/INV_KEEP').set({ familyId: 'F_OTHER', maxUses: 5, uses: 0 });

      const res = await handleDeleteFamily({
        db,
        storageDeleter,
        uid: 'u_admin',
        data: { confirmName: '  nhà ông nội  ' },
      });

      expect(res).toEqual({ status: 'deleted', familyId: 'F_DEL' });
      expect((await db.doc('families/F_DEL').get()).exists).toBe(false);
      expect((await db.doc('families/F_DEL/members/u_admin').get()).exists).toBe(false);
      expect((await db.doc('families/F_DEL/spaceSettings/value').get()).exists).toBe(false);
      expect((await db.doc('families/F_DEL/persons/p1').get()).exists).toBe(false);
      expect((await db.doc('families/F_DEL/tasks/t1').get()).exists).toBe(false);
      expect((await db.doc('families/F_DEL/heritageArticles/h1').get()).exists).toBe(false);
      expect((await db.doc('families/F_DEL/directMessages/dm1').get()).exists).toBe(false);
      expect((await db.doc('families/F_DEL/sosAlerts/s1').get()).exists).toBe(false);
      expect((await db.doc('families/F_DEL/sentReminders/r1').get()).exists).toBe(false);
      expect((await db.doc('invites/INV_DEL_1').get()).exists).toBe(false);
      expect((await db.doc('invites/INV_DEL_2').get()).exists).toBe(false);
      expect((await db.doc('invites/INV_KEEP').get()).exists).toBe(true);
      expect(storageDeleter.prefixes).toEqual(['families/F_DEL/']);

      const userSnap = await db.doc('users/u_admin').get();
      expect(userSnap.exists).toBe(true);
      expect(userSnap.data()?.familyId).toBeUndefined();
      expect(userSnap.data()?.clanId).toBe('C_KEEP');
    });

    test('deleteFamily dùng tên từ families/{fid}.name khi thiếu spaceSettings, xoá > 100 invites và subcollection lồng sâu', async () => {
      const storageDeleter = new FakeStoragePrefixDeleter();
      await seedFamily('F_FALLBACK', 'Nhà Ngoại', [{ uid: 'u_solo', level: 'admin' }]);
      await db.doc('families/F_FALLBACK/tasks/t1/sub/nested').set({ ok: true });
      // Tạo 105 mã mời để kiểm tra dọn hết cả phần vượt ngưỡng 100 trong transaction.
      const batch = db.batch();
      for (let i = 0; i < 105; i++) {
        batch.set(db.doc(`invites/INV_MANY_${i}`), {
          familyId: 'F_FALLBACK',
          maxUses: 5,
          uses: 0,
        });
      }
      await batch.commit();

      const res = await handleDeleteFamily({
        db,
        storageDeleter,
        uid: 'u_solo',
        data: { confirmName: 'nhà ngoại' },
      });

      expect(res).toEqual({ status: 'deleted', familyId: 'F_FALLBACK' });
      expect((await db.doc('families/F_FALLBACK').get()).exists).toBe(false);
      expect((await db.doc('families/F_FALLBACK/tasks/t1/sub/nested').get()).exists).toBe(false);
      const remainingInvites = await db
        .collection('invites')
        .where('familyId', '==', 'F_FALLBACK')
        .get();
      expect(remainingInvites.empty).toBe(true);
      expect((await db.doc('users/u_solo').get()).exists).toBe(false);
      expect(storageDeleter.prefixes).toEqual(['families/F_FALLBACK/']);
    });

    test('deleteFamily dùng tên mặc định "Gia đình" khi spaceSettings và family.name đều rỗng, xoá users/{uid} nếu không ở họ', async () => {
      const storageDeleter = new FakeStoragePrefixDeleter();
      await seedFamily('F_DEF', '', [{ uid: 'u_solo', level: 'admin' }]);

      const res = await handleDeleteFamily({
        db,
        storageDeleter,
        uid: 'u_solo',
        data: { familyId: 'F_DEF', confirmName: 'gia đình' },
      });

      expect(res).toEqual({ status: 'deleted', familyId: 'F_DEF' });
      expect((await db.doc('families/F_DEF').get()).exists).toBe(false);
      expect((await db.doc('users/u_solo').get()).exists).toBe(false);
      expect(storageDeleter.prefixes).toEqual(['families/F_DEF/']);
    });

    test('deleteFamily từ chối sai tên xác nhận, còn người khác, hoặc không phải admin (không gọi storageDeleter)', async () => {
      const storageDeleter = new FakeStoragePrefixDeleter();
      await seedFamily('F_LOCK', 'Nhà An Toàn', [
        { uid: 'u_admin', level: 'admin' },
        { uid: 'u_mem', level: 'member' },
      ]);
      await seedFamily('F_ONE', 'Nhà Một Người', [
        { uid: 'u_one_mem', level: 'member' },
      ]);
      await seedFamily('F_SOLO_ADM', 'Nhà Riêng', [
        { uid: 'u_solo_adm', level: 'admin' },
      ]);

      await expect(
        handleDeleteFamily({
          db,
          storageDeleter,
          uid: undefined,
          data: { familyId: 'F_SOLO_ADM', confirmName: 'Nhà Riêng' },
        }),
      ).rejects.toMatchObject({ code: 'unauthenticated' });

      await expect(
        handleDeleteFamily({
          db,
          storageDeleter,
          uid: 'u_admin',
          data: { familyId: 'F_LOCK', confirmName: 'Nhà An Toàn' },
        }),
      ).rejects.toMatchObject({
        code: 'failed-precondition',
        message: 'Nhà vẫn còn thành viên khác. Hãy trao quyền quản trị rồi rời nhà.',
      });

      await expect(
        handleDeleteFamily({
          db,
          storageDeleter,
          uid: 'u_mem',
          data: { familyId: 'F_LOCK', confirmName: 'Nhà An Toàn' },
        }),
      ).rejects.toMatchObject({
        code: 'permission-denied',
        message: 'Chỉ quản trị mới được xoá nhà.',
      });

      await expect(
        handleDeleteFamily({
          db,
          storageDeleter,
          uid: 'u_one_mem',
          data: { familyId: 'F_ONE', confirmName: 'Nhà Một Người' },
        }),
      ).rejects.toMatchObject({
        code: 'permission-denied',
        message: 'Chỉ quản trị mới được xoá nhà.',
      });

      await expect(
        handleDeleteFamily({
          db,
          storageDeleter,
          uid: 'u_solo_adm',
          data: { familyId: 'F_SOLO_ADM', confirmName: 'Sai Tên' },
        }),
      ).rejects.toMatchObject({
        code: 'invalid-argument',
        message: 'Tên nhà xác nhận chưa khớp.',
      });

      expect((await db.doc('families/F_LOCK').get()).exists).toBe(true);
      expect((await db.doc('families/F_SOLO_ADM').get()).exists).toBe(true);
      expect(storageDeleter.prefixes).toEqual([]);

      // Nếu nhà đã bị xoá trước đó, gọi lại deleteFamily dọn users/{uid}.familyId idempotent.
      await db.doc('users/u_ghost').set({ familyId: 'F_MISSING', clanId: 'C_KEEP' });
      const ghostRes = await handleDeleteFamily({
        db,
        storageDeleter,
        uid: 'u_ghost',
        data: { familyId: 'F_MISSING', confirmName: 'Bất Kỳ' },
      });
      expect(ghostRes).toEqual({ status: 'deleted', familyId: 'F_MISSING' });
      expect((await db.doc('users/u_ghost').get()).data()?.familyId).toBeUndefined();
      expect((await db.doc('users/u_ghost').get()).data()?.clanId).toBe('C_KEEP');
      expect(storageDeleter.prefixes).toEqual([]);
    });

    test('deleteClan xoá sạch họ, toàn bộ subcollection, clanInvites, gọi storageDeleter và giữ nguyên familyId nếu có', async () => {
      const storageDeleter = new FakeStoragePrefixDeleter();
      await seedClan(
        'C_DEL',
        'Họ Cũ',
        [{ uid: 'u_admin', level: 'admin', familyId: 'F_KEEP' }],
        { settingsName: 'Họ Trần Văn', wrappedSettings: true },
      );
      await db.doc('clans/C_DEL/clanPersons/cp1').set({ id: 'cp1', name: 'Cụ Tổ' });
      await db.doc('clans/C_DEL/clanEdges/e1').set({ id: 'e1', from: 'cp1', to: 'cp2' });
      await db.doc('clans/C_DEL/fundEntries/fe1').set({ id: 'fe1', amount: 500000 });
      await db.doc('clans/C_DEL/scholarshipAwards/aw1').set({ id: 'aw1' });
      await db.doc('clans/C_DEL/heritageArticles/ha1').set({ id: 'ha1' });
      await db.doc('clans/C_DEL/sentReminders/sr1').set({ sentAt: '2026-12-06' });
      await db.doc('clanInvites/CINV_1').set({ clanId: 'C_DEL', maxUses: 10, uses: 0 });
      await db.doc('clanInvites/CINV_KEEP').set({ clanId: 'C_OTHER', maxUses: 10, uses: 0 });

      const res = await handleDeleteClan({
        db,
        storageDeleter,
        uid: 'u_admin',
        data: { confirmName: 'HỌ TRẦN VĂN' },
      });

      expect(res).toEqual({ status: 'deleted', clanId: 'C_DEL' });
      expect((await db.doc('clans/C_DEL').get()).exists).toBe(false);
      expect((await db.doc('clans/C_DEL/members/u_admin').get()).exists).toBe(false);
      expect((await db.doc('clans/C_DEL/spaceSettings/value').get()).exists).toBe(false);
      expect((await db.doc('clans/C_DEL/clanPersons/cp1').get()).exists).toBe(false);
      expect((await db.doc('clans/C_DEL/clanEdges/e1').get()).exists).toBe(false);
      expect((await db.doc('clans/C_DEL/fundEntries/fe1').get()).exists).toBe(false);
      expect((await db.doc('clans/C_DEL/scholarshipAwards/aw1').get()).exists).toBe(false);
      expect((await db.doc('clans/C_DEL/heritageArticles/ha1').get()).exists).toBe(false);
      expect((await db.doc('clans/C_DEL/sentReminders/sr1').get()).exists).toBe(false);
      expect((await db.doc('clanInvites/CINV_1').get()).exists).toBe(false);
      expect((await db.doc('clanInvites/CINV_KEEP').get()).exists).toBe(true);
      expect(storageDeleter.prefixes).toEqual(['clans/C_DEL/']);

      const userSnap = await db.doc('users/u_admin').get();
      expect(userSnap.exists).toBe(true);
      expect(userSnap.data()?.clanId).toBeUndefined();
      expect(userSnap.data()?.familyId).toBe('F_KEEP');
    });

    test('deleteClan dùng mặc định "Dòng họ", xoá users/{uid} nếu không ở nhà, và từ chối sai tên / còn thành viên / không phải admin', async () => {
      const storageDeleter = new FakeStoragePrefixDeleter();
      await seedClan('C_DEF', '', [{ uid: 'u_solo', level: 'admin' }]);
      await seedClan('C_MULTI', 'Họ Đông', [
        { uid: 'u_a', level: 'admin' },
        { uid: 'u_m', level: 'member' },
      ]);

      await expect(
        handleDeleteClan({
          db,
          storageDeleter,
          uid: 'u_m',
          data: { clanId: 'C_MULTI', confirmName: 'Họ Đông' },
        }),
      ).rejects.toMatchObject({ code: 'permission-denied' });

      await expect(
        handleDeleteClan({
          db,
          storageDeleter,
          uid: 'u_a',
          data: { clanId: 'C_MULTI', confirmName: 'Họ Đông' },
        }),
      ).rejects.toMatchObject({ code: 'failed-precondition' });

      await expect(
        handleDeleteClan({
          db,
          storageDeleter,
          uid: 'u_solo',
          data: { clanId: 'C_DEF', confirmName: 'Sai tên' },
        }),
      ).rejects.toMatchObject({ code: 'invalid-argument' });

      expect(storageDeleter.prefixes).toEqual([]);

      const ok = await handleDeleteClan({
        db,
        storageDeleter,
        uid: 'u_solo',
        data: { clanId: 'C_DEF', confirmName: ' dòng họ ' },
      });
      expect(ok).toEqual({ status: 'deleted', clanId: 'C_DEF' });
      expect((await db.doc('clans/C_DEF').get()).exists).toBe(false);
      expect((await db.doc('users/u_solo').get()).exists).toBe(false);
      expect(storageDeleter.prefixes).toEqual(['clans/C_DEF/']);
    });
  });

  describe('Nhóm 7: Đầu vào sai kiểu luôn trả invalid-argument / failed-precondition, không lỗi 500', () => {
    test('leaveFamily, leaveClan, deleteFamily, deleteClan xử lý an toàn data: undefined và các trường sai kiểu', async () => {
      const storageDeleter = new FakeStoragePrefixDeleter();
      await seedFamily('F_TYPE', 'Nhà Kiểm Tra', [
        { uid: 'u_f_adm', level: 'admin' },
      ]);
      await seedClan('C_TYPE', 'Họ Kiểm Tra', [
        { uid: 'u_c_adm', level: 'admin' },
      ]);

      // data: undefined với người dùng không có pointer -> failed-precondition.
      await expect(
        callLeaveFamily(makeRequest(undefined as never, 'u_no_pointer')),
      ).rejects.toMatchObject({ code: 'failed-precondition' });
      await expect(
        callLeaveClan(makeRequest(undefined as never, 'u_no_pointer')),
      ).rejects.toMatchObject({ code: 'failed-precondition' });
      await expect(
        callDeleteFamily(makeRequest(undefined as never, 'u_no_pointer')),
      ).rejects.toMatchObject({ code: 'failed-precondition' });
      await expect(
        callDeleteClan(makeRequest(undefined as never, 'u_no_pointer')),
      ).rejects.toMatchObject({ code: 'failed-precondition' });

      // data: undefined với admin đang trỏ đúng nhà/họ -> invalid-argument khi thiếu confirmName.
      await expect(
        callDeleteFamily(makeRequest(undefined as never, 'u_f_adm')),
      ).rejects.toMatchObject({ code: 'invalid-argument' });
      await expect(
        callDeleteClan(makeRequest(undefined as never, 'u_c_adm')),
      ).rejects.toMatchObject({ code: 'invalid-argument' });

      // data không phải object (ví dụ số hoặc mảng) -> invalid-argument.
      await expect(
        callLeaveFamily(makeRequest(123 as never, 'u_f_adm')),
      ).rejects.toMatchObject({ code: 'invalid-argument' });
      await expect(
        callLeaveClan(makeRequest(['C_TYPE'] as never, 'u_c_adm')),
      ).rejects.toMatchObject({ code: 'invalid-argument' });

      // familyId: 123, clanId: {} -> failed-precondition.
      await expect(
        callLeaveFamily(makeRequest({ familyId: 123 as never }, 'u_f_adm')),
      ).rejects.toMatchObject({ code: 'failed-precondition' });
      await expect(
        callLeaveClan(makeRequest({ clanId: {} as never }, 'u_c_adm')),
      ).rejects.toMatchObject({ code: 'failed-precondition' });
      await expect(
        handleDeleteFamily({
          db,
          storageDeleter,
          uid: 'u_f_adm',
          data: { familyId: 123, confirmName: 'Nhà Kiểm Tra' },
        }),
      ).rejects.toMatchObject({ code: 'failed-precondition' });
      await expect(
        handleDeleteClan({
          db,
          storageDeleter,
          uid: 'u_c_adm',
          data: { clanId: {}, confirmName: 'Họ Kiểm Tra' },
        }),
      ).rejects.toMatchObject({ code: 'failed-precondition' });

      // successorUid: {} -> invalid-argument.
      await expect(
        callLeaveFamily(
          makeRequest({ familyId: 'F_TYPE', successorUid: {} as never }, 'u_f_adm'),
        ),
      ).rejects.toMatchObject({ code: 'invalid-argument' });
      await expect(
        callLeaveClan(
          makeRequest({ clanId: 'C_TYPE', successorUid: {} as never }, 'u_c_adm'),
        ),
      ).rejects.toMatchObject({ code: 'invalid-argument' });

      // confirmName: null, confirmName: 123 -> invalid-argument.
      await expect(
        callDeleteFamily(
          makeRequest({ familyId: 'F_TYPE', confirmName: null as never }, 'u_f_adm'),
        ),
      ).rejects.toMatchObject({ code: 'invalid-argument' });
      await expect(
        callDeleteFamily(
          makeRequest({ familyId: 'F_TYPE', confirmName: 123 as never }, 'u_f_adm'),
        ),
      ).rejects.toMatchObject({ code: 'invalid-argument' });
      await expect(
        callDeleteClan(
          makeRequest({ clanId: 'C_TYPE', confirmName: null as never }, 'u_c_adm'),
        ),
      ).rejects.toMatchObject({ code: 'invalid-argument' });
      await expect(
        callDeleteClan(
          makeRequest({ clanId: 'C_TYPE', confirmName: 123 as never }, 'u_c_adm'),
        ),
      ).rejects.toMatchObject({ code: 'invalid-argument' });

      expect(storageDeleter.prefixes).toEqual([]);
      expect((await db.doc('families/F_TYPE').get()).exists).toBe(true);
      expect((await db.doc('clans/C_TYPE').get()).exists).toBe(true);
    });
  });

  describe('Nhóm 8: Dọn dẹp spacePlans và spaceUsage khi xoá không gian (M-02)', () => {
    test('deleteFamily và deleteClan xoá luôn spacePlans/{kind}_{id} và spaceUsage/{kind}_{id}', async () => {
      const storageDeleter = new FakeStoragePrefixDeleter();
      await seedFamily('F_DEL_PLAN', 'Nhà Xoá Sạch', [
        { uid: 'u_f_only', level: 'admin' },
      ]);
      await db.doc('spacePlans/families_F_DEL_PLAN').set({ tier: 'pro' });
      await db.doc('spaceUsage/families_F_DEL_PLAN').set({ storageBytes: 1234 });

      await seedClan('C_DEL_PLAN', 'Họ Xoá Sạch', [
        { uid: 'u_c_only', level: 'admin' },
      ]);
      await db.doc('spacePlans/clans_C_DEL_PLAN').set({ tier: 'pro' });
      await db.doc('spaceUsage/clans_C_DEL_PLAN').set({ storageBytes: 5678 });

      const fRes = await handleDeleteFamily({
        db,
        storageDeleter,
        uid: 'u_f_only',
        data: { familyId: 'F_DEL_PLAN', confirmName: 'Nhà Xoá Sạch' },
      });
      expect(fRes).toEqual({ status: 'deleted', familyId: 'F_DEL_PLAN' });
      expect((await db.doc('spacePlans/families_F_DEL_PLAN').get()).exists).toBe(false);
      expect((await db.doc('spaceUsage/families_F_DEL_PLAN').get()).exists).toBe(false);

      const cRes = await handleDeleteClan({
        db,
        storageDeleter,
        uid: 'u_c_only',
        data: { clanId: 'C_DEL_PLAN', confirmName: 'Họ Xoá Sạch' },
      });
      expect(cRes).toEqual({ status: 'deleted', clanId: 'C_DEL_PLAN' });
      expect((await db.doc('spacePlans/clans_C_DEL_PLAN').get()).exists).toBe(false);
      expect((await db.doc('spaceUsage/clans_C_DEL_PLAN').get()).exists).toBe(false);
    });
  });
});
