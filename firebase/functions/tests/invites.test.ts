import { getApps, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import functionsTest from 'firebase-functions-test';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import {
  previewFamilyInvite,
  redeemClanInvite,
  redeemFamilyInvite,
  redeemRateKey,
  inviteCodeRateKeys,
  INVITE_CODE_MAX_FAILS,
  redeemSeniorInvite,
  SENIOR_REDEEM_MAX_FAILS,
} from '../src/invites';

const PROJECT_ID = 'demo-familyhub';
const DAY = 24 * 60 * 60 * 1000;

if (getApps().length === 0) {
  initializeApp({ projectId: PROJECT_ID });
}

const fft = functionsTest({ projectId: PROJECT_ID });
const db = getFirestore();

const callRedeemFamily = fft.wrap(redeemFamilyInvite);
const callRedeemClan = fft.wrap(redeemClanInvite);
const callRedeemSenior = fft.wrap(redeemSeniorInvite);
const callPreviewFamily = fft.wrap(previewFamilyInvite);

function makeRequest<T>(data: T, uid?: string, displayName = 'Người Thử') {
  return {
    data,
    auth: uid
      ? ({
          uid,
          token: {
            uid,
            name: displayName,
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
    throw new Error('Thiếu FIRESTORE_EMULATOR_HOST (phải chạy qua Firebase Emulator)');
  }
  const resp = await fetch(
    `http://${host}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,
    { method: 'DELETE' },
  );
  if (!resp.ok) {
    throw new Error(`Không xoá được dữ liệu Firestore Emulator: ${resp.status}`);
  }
}

describe('Cloud Functions invites.ts', () => {
  beforeAll(() => {
    if (!process.env.FIRESTORE_EMULATOR_HOST) {
      throw new Error('Cần chạy với FIRESTORE_EMULATOR_HOST');
    }
    if (!process.env.FIREBASE_AUTH_EMULATOR_HOST) {
      throw new Error('Cần chạy với FIREBASE_AUTH_EMULATOR_HOST');
    }
  });

  beforeEach(async () => {
    await clearEmulatorFirestore();
  });

  afterAll(() => {
    fft.cleanup();
  });

  test('redeemFamilyInvite vào nhà hợp lệ tăng uses lên 1, ghi members/{uid} và users/{uid}.familyId', async () => {
    const now = Date.now();
    await db.doc('families/F1').set({
      name: 'Nhà Họ Nguyễn',
      createdBy: 'u_admin',
      createdAt: new Date(now).toISOString(),
    });
    await db.doc('families/F1/members/u_admin').set({
      personId: 'p_admin',
      name: 'Bố A',
      level: 'admin',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('invites/FAM001').set({
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + 7 * DAY).toISOString(),
      expiresAtMs: now + 7 * DAY,
      maxUses: 5,
      uses: 0,
      presetLevel: 'member',
    });

    const res = await callRedeemFamily(
      makeRequest(
        { code: ' fam001 ', personId: 'p_joiner', displayName: 'Cô Lan' },
        'u_joiner',
      ),
    );

    expect(res).toEqual({
      status: 'joined',
      familyId: 'F1',
      familyName: 'Nhà Họ Nguyễn',
      memberCount: 2,
      personId: 'p_joiner',
      level: 'member',
      memberName: 'Cô Lan',
    });

    const inviteSnap = await db.doc('invites/FAM001').get();
    expect(inviteSnap.data()?.uses).toBe(1);

    const memberSnap = await db.doc('families/F1/members/u_joiner').get();
    expect(memberSnap.exists).toBe(true);
    expect(memberSnap.data()).toMatchObject({
      personId: 'p_joiner',
      name: 'Cô Lan',
      level: 'member',
      inviteCode: 'FAM001',
    });

    const userSnap = await db.doc('users/u_joiner').get();
    expect(userSnap.data()?.familyId).toBe('F1');
  });

  test('redeemFamilyInvite trả về notFound, expired, used, alreadyMember và từ chối nếu user đang ở nhà khác', async () => {
    const now = Date.now();
    await db.doc('families/F1').set({ name: 'Nhà 1', createdBy: 'u_admin' });
    await db.doc('families/F1/members/u_admin').set({
      personId: 'p_admin',
      name: 'Admin 1',
      level: 'admin',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('families/F1/members/u_existing').set({
      personId: 'p_existing',
      name: 'Thành viên cũ',
      level: 'member',
      joinedAt: new Date(now).toISOString(),
    });

    await db.doc('families/F2').set({ name: 'Nhà 2', createdBy: 'u_other_fam' });
    await db.doc('families/F2/members/u_other_fam').set({
      personId: 'p_other_fam',
      name: 'Chủ Nhà 2',
      level: 'admin',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('users/u_other_fam').set({ familyId: 'F2' });

    // Con trỏ bị stale (admin nhà F2 đã xoá u_stale khỏi F2/members) -> vẫn cho vào F1.
    await db.doc('users/u_stale').set({ familyId: 'F2' });

    await db.doc('invites/OLD111').set({
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now - 1000).toISOString(),
      expiresAtMs: now - 1000,
      maxUses: 5,
      uses: 0,
    });
    await db.doc('invites/FULL11').set({
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 1,
      uses: 1,
    });
    await db.doc('invites/GOOD11').set({
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 5,
      uses: 0,
    });

    expect(
      await callRedeemFamily(makeRequest({ code: 'NOPE99', personId: 'p1', displayName: 'X' }, 'u1')),
    ).toEqual({ status: 'notFound' });

    expect(
      await callRedeemFamily(makeRequest({ code: 'OLD111', personId: 'p1', displayName: 'X' }, 'u1')),
    ).toEqual({ status: 'expired' });

    expect(
      await callRedeemFamily(makeRequest({ code: 'FULL11', personId: 'p1', displayName: 'X' }, 'u1')),
    ).toEqual({ status: 'used' });

    // alreadyMember được kiểm tra trước cả used và không làm tăng uses.
    const already = await callRedeemFamily(
      makeRequest({ code: 'FULL11', personId: 'p_fallback', displayName: 'Ignored' }, 'u_existing'),
    );
    expect(already).toMatchObject({
      status: 'alreadyMember',
      familyId: 'F1',
      familyName: 'Nhà 1',
      memberCount: 2,
      personId: 'p_existing',
      level: 'member',
      memberName: 'Thành viên cũ',
    });
    expect((await db.doc('invites/FULL11').get()).data()?.uses).toBe(1);

    // Đang là thành viên nhà F2 -> từ chối failed-precondition.
    await expect(
      callRedeemFamily(
        makeRequest({ code: 'GOOD11', personId: 'p_other_fam', displayName: 'Chủ Nhà 2' }, 'u_other_fam'),
      ),
    ).rejects.toMatchObject({ code: 'failed-precondition' });
    expect((await db.doc('invites/GOOD11').get()).data()?.uses).toBe(0);

    // Con trỏ stale -> vẫn vào được F1 và cập nhật users/u_stale.familyId = 'F1'.
    const staleJoined = await callRedeemFamily(
      makeRequest({ code: 'GOOD11', personId: 'p_stale', displayName: 'Người Stale' }, 'u_stale'),
    );
    expect(staleJoined).toMatchObject({ status: 'joined', familyId: 'F1' });
    expect((await db.doc('users/u_stale').get()).data()?.familyId).toBe('F1');
  });

  test('redeemClanInvite áp đúng presetLevel member hoặc viewer, giữ branchKey rỗng và targetPersonId, từ chối nếu đang ở họ khác', async () => {
    const now = Date.now();
    await db.doc('clans/C1').set({ name: 'Họ Trần', createdBy: 'u_c_admin' });
    await db.doc('clans/C1/members/u_c_admin').set({
      personId: 'p_c_admin',
      name: 'Admin Họ',
      level: 'admin',
      duties: [],
      branchKey: 'chi 1',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('clans/C2').set({ name: 'Họ Lê', createdBy: 'u_other_clan' });
    await db.doc('clans/C2/members/u_other_clan').set({
      personId: 'p_other_clan',
      name: 'Thành viên C2',
      level: 'member',
      duties: [],
      branchKey: '',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('users/u_other_clan').set({ clanId: 'C2' });

    await db.doc('clanInvites/CLANV1').set({
      clanId: 'C1',
      createdBy: 'u_c_admin',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 10,
      uses: 0,
      presetLevel: 'viewer',
    });
    await db.doc('clans/C1/clanPersons/p_target_node').set({
      id: 'p_target_node',
      name: 'Cháu Đích',
      branchKey: 'chi 2',
      isAlive: true,
    });
    await db.doc('clanInvites/CLANTG').set({
      clanId: 'C1',
      createdBy: 'u_c_admin',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 1,
      uses: 0,
      presetLevel: 'member',
      targetPersonId: 'p_target_node',
    });

    const viewerRes = await callRedeemClan(
      makeRequest({ code: 'CLANV1', personId: 'p_v', displayName: 'Khách Xem' }, 'u_viewer'),
    );
    expect(viewerRes).toEqual({
      status: 'joined',
      clanId: 'C1',
      clanName: 'Họ Trần',
      personId: 'p_v',
      level: 'viewer',
      duties: [],
      branchKey: '',
      memberName: 'Khách Xem',
      targetPersonId: null,
    });
    expect((await db.doc('clans/C1/members/u_viewer').get()).data()).toMatchObject({
      level: 'viewer',
      duties: [],
      branchKey: '',
    });

    const targetRes = await callRedeemClan(
      makeRequest({ code: 'CLANTG', personId: 'p_local_ignored', displayName: 'Cháu Đích' }, 'u_target'),
    );
    expect(targetRes).toEqual({
      status: 'joined',
      clanId: 'C1',
      clanName: 'Họ Trần',
      personId: 'p_target_node',
      level: 'member',
      duties: [],
      branchKey: '',
      memberName: 'Cháu Đích',
      targetPersonId: 'p_target_node',
    });
    expect((await db.doc('clans/C1/members/u_target').get()).data()).toMatchObject({
      personId: 'p_target_node',
      level: 'member',
      duties: [],
      branchKey: '',
    });

    await expect(
      callRedeemClan(
        makeRequest({ code: 'CLANV1', personId: 'p_other', displayName: 'Khác Họ' }, 'u_other_clan'),
      ),
    ).rejects.toMatchObject({ code: 'failed-precondition' });
  });

  test('hai người dùng đồng thời mã còn 1 lượt cuối: chỉ 1 người vào được, người thứ 2 nhận used', async () => {
    const now = Date.now();
    await db.doc('families/F1').set({ name: 'Nhà Tranh Chấp', createdBy: 'u_admin' });
    await db.doc('families/F1/members/u_admin').set({
      personId: 'p_admin',
      name: 'Admin',
      level: 'admin',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('invites/LAST01').set({
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 1,
      uses: 0,
      presetLevel: 'member',
    });

    const [r1, r2] = await Promise.all([
      callRedeemFamily(makeRequest({ code: 'LAST01', personId: 'p_1', displayName: 'Người 1' }, 'u_1')),
      callRedeemFamily(makeRequest({ code: 'LAST01', personId: 'p_2', displayName: 'Người 2' }, 'u_2')),
    ]);

    const statuses = [r1.status, r2.status].sort();
    expect(statuses).toEqual(['joined', 'used']);

    const inviteSnap = await db.doc('invites/LAST01').get();
    expect(inviteSnap.data()?.uses).toBe(1);

    const membersSnap = await db.collection('families/F1/members').get();
    expect(membersSnap.size).toBe(2);
  });

  test('redeemSeniorInvite chỉ chấp nhận mã presetLevel == senior, cấp level senior và không tăng uses khi nhập nhầm mã thường', async () => {
    const now = Date.now();
    await db.doc('families/F1').set({ name: 'Nhà Nội', createdBy: 'u_admin' });
    await db.doc('families/F1/members/u_admin').set({
      personId: 'p_admin',
      name: 'Admin',
      level: 'admin',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('invites/NORM01').set({
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 5,
      uses: 0,
      presetLevel: 'member',
    });
    await db.doc('invites/SEN001').set({
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + 30 * 60 * 1000).toISOString(),
      expiresAtMs: now + 30 * 60 * 1000,
      maxUses: 1,
      uses: 0,
      presetLevel: 'senior',
      targetPersonId: 'p_ong',
      targetName: 'Ông Nội',
    });
    await db.doc('invites/SEN002').set({
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + 30 * 60 * 1000).toISOString(),
      expiresAtMs: now + 30 * 60 * 1000,
      maxUses: 2,
      uses: 0,
      presetLevel: 'senior',
    });

    // Nhập nhầm mã member thường -> notSeniorInvite và không tăng uses.
    const wrongType = await callRedeemSenior(makeRequest({ code: 'NORM01' }));
    expect(wrongType).toEqual({ status: 'notSeniorInvite' });
    expect((await db.doc('invites/NORM01').get()).data()?.uses).toBe(0);

    // Dùng mã senior có gắn targetPersonId (không cần đăng nhập trước).
    const seniorRes = await callRedeemSenior(makeRequest({ code: 'sen001' }));
    expect(seniorRes.status).toBe('joined');
    expect(seniorRes.familyId).toBe('F1');
    expect(seniorRes.familyName).toBe('Nhà Nội');
    expect(seniorRes.personId).toBe('p_ong');
    expect(seniorRes.memberName).toBe('Ông Nội');
    expect(seniorRes.seniorUid).toBe('senior_F1_p_ong');
    expect(typeof seniorRes.customToken).toBe('string');
    expect(seniorRes.customToken.length).toBeGreaterThan(20);

    // Custom token đăng nhập được trên Auth Emulator với đúng seniorUid.
    const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST!;
    const signInResp = await fetch(
      `http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=fake-api-key`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ token: seniorRes.customToken, returnSecureToken: true }),
      },
    );
    expect(signInResp.ok).toBe(true);
    const signInJson = (await signInResp.json()) as { idToken: string };
    const decoded = await getAuth().verifyIdToken(signInJson.idToken);
    expect(decoded.uid).toBe('senior_F1_p_ong');

    const seniorMember = await db.doc('families/F1/members/senior_F1_p_ong').get();
    expect(seniorMember.data()).toMatchObject({
      personId: 'p_ong',
      name: 'Ông Nội',
      level: 'senior',
      inviteCode: 'SEN001',
    });
    expect((await db.doc('users/senior_F1_p_ong').get()).data()?.familyId).toBe('F1');

    // Dùng lại mã SEN001 đã maxUses: 1 -> used.
    expect(await callRedeemSenior(makeRequest({ code: 'SEN001' }))).toEqual({
      status: 'used',
    });

    // Mã senior KHÔNG có targetPersonId: máy đầu vào được với seniorUid riêng.
    // Mã ghép máy ông bà chỉ dùng một lần (B-002), dù mã ghi maxUses: 2.
    const sA = await callRedeemSenior(makeRequest({ code: 'SEN002' }));
    const sB = await callRedeemSenior(makeRequest({ code: 'SEN002' }));
    expect(sA.status).toBe('joined');
    expect(sA.seniorUid).toMatch(/^senior_F1_/);
    expect(sA.seniorUid).not.toBe('senior_F1_p_ong');
    expect(sB).toEqual({ status: 'used' });
    expect((await db.doc('invites/SEN002').get()).data()?.uses).toBe(1);
  });

  test('redeemSeniorInvite coi mã còn hạn hơn 24 giờ là hết hạn (B-002)', async () => {
    const now = Date.now();
    await db.doc('families/F1').set({ name: 'Nhà Nội', createdBy: 'u_admin' });
    await db.doc('invites/SENLONG').set({
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + 7 * DAY).toISOString(),
      expiresAtMs: now + 7 * DAY,
      maxUses: 1,
      uses: 0,
      presetLevel: 'senior',
    });
    await db.doc('invites/SENDAY').set({
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + DAY - 60 * 1000).toISOString(),
      expiresAtMs: now + DAY - 60 * 1000,
      maxUses: 1,
      uses: 0,
      presetLevel: 'senior',
    });

    expect(await callRedeemSenior(makeRequest({ code: 'SENLONG' }))).toEqual({
      status: 'expired',
    });
    expect((await db.doc('invites/SENLONG').get()).data()?.uses).toBe(0);
    const ok = await callRedeemSenior(makeRequest({ code: 'SENDAY' }));
    expect(ok.status).toBe('joined');
  });

  test('redeemSeniorInvite khoá máy nhập sai quá nhiều lần trong một giờ (B-002)', async () => {
    const now = Date.now();
    await db.doc('families/F1').set({ name: 'Nhà Nội', createdBy: 'u_admin' });
    await db.doc('invites/SENOK1').set({
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + 30 * 60 * 1000).toISOString(),
      expiresAtMs: now + 30 * 60 * 1000,
      maxUses: 1,
      uses: 0,
      presetLevel: 'senior',
    });
    const fromIp = (code: string, ip: string) => ({
      ...makeRequest({ code }),
      rawRequest: { ip, headers: {} } as never,
    });

    for (let i = 0; i < SENIOR_REDEEM_MAX_FAILS; i++) {
      const res = await callRedeemSenior(fromIp(`SAI${i}`, '203.0.113.7'));
      expect(res).toEqual({ status: 'notFound' });
    }
    // Lần kế tiếp từ cùng địa chỉ bị chặn, kể cả khi mã đúng.
    await expect(
      callRedeemSenior(fromIp('SENOK1', '203.0.113.7')),
    ).rejects.toMatchObject({ code: 'resource-exhausted' });
    expect((await db.doc('invites/SENOK1').get()).data()?.uses).toBe(0);

    // Máy khác vẫn dùng mã đúng bình thường.
    const other = await callRedeemSenior(fromIp('SENOK1', '198.51.100.9'));
    expect(other.status).toBe('joined');

    // Không lưu địa chỉ mạng, chỉ lưu mã băm.
    const key = redeemRateKey({ ip: '203.0.113.7', headers: {} });
    const rate = await db.doc(`rateLimits/${key}`).get();
    expect(rate.data()?.fails).toBe(SENIOR_REDEEM_MAX_FAILS);
    expect(JSON.stringify(rate.data())).not.toContain('203.0.113.7');
    expect(key).not.toContain('203.0.113.7');
  });

  test('mã mời nhà/họ: nhập sai quá số lần thì bị chặn theo tài khoản và theo địa chỉ mạng, kể cả mã đúng', async () => {
    const now = Date.now();
    await db.doc('families/F1').set({ name: 'Nhà Nội', createdBy: 'u_admin' });
    await db.doc('invites/GOODF1').set({
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 10,
      uses: 0,
    });
    await db.doc('clans/C1').set({ name: 'Họ Trần', createdBy: 'u_c_admin' });
    await db.doc('clanInvites/GOODC1').set({
      clanId: 'C1',
      createdBy: 'u_c_admin',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 10,
      uses: 0,
      presetLevel: 'member',
    });
    const fromIp = <T,>(data: T, uid: string, ip: string) => ({
      ...makeRequest(data, uid),
      rawRequest: { ip, headers: {} } as never,
    });

    // Xem trước, vào nhà và vào họ dùng chung một bộ đếm.
    for (let i = 0; i < INVITE_CODE_MAX_FAILS; i++) {
      const call =
        i % 3 === 0
          ? callPreviewFamily(fromIp({ code: `SAI${i}` }, 'u_guess', '203.0.113.7'))
          : i % 3 === 1
            ? callRedeemFamily(fromIp({ code: `SAI${i}` }, 'u_guess', '203.0.113.7'))
            : callRedeemClan(fromIp({ code: `SAI${i}` }, 'u_guess', '203.0.113.7'));
      expect((await call).status).toBe('notFound');
    }

    // Tài khoản đó bị chặn, kể cả với mã đúng, và mã không bị dùng.
    await expect(
      callRedeemFamily(fromIp({ code: 'GOODF1' }, 'u_guess', '198.51.100.9')),
    ).rejects.toMatchObject({ code: 'resource-exhausted' });
    await expect(
      callPreviewFamily(fromIp({ code: 'GOODF1' }, 'u_guess', '198.51.100.9')),
    ).rejects.toMatchObject({ code: 'resource-exhausted' });
    expect((await db.doc('invites/GOODF1').get()).data()?.uses).toBe(0);

    // Đổi tài khoản nhưng cùng địa chỉ mạng cũng bị chặn.
    await expect(
      callRedeemClan(fromIp({ code: 'GOODC1' }, 'u_guess2', '203.0.113.7')),
    ).rejects.toMatchObject({ code: 'resource-exhausted' });
    expect((await db.doc('clanInvites/GOODC1').get()).data()?.uses).toBe(0);

    // Người khác, máy khác vẫn dùng mã đúng bình thường.
    const ok = await callRedeemFamily(fromIp({ code: 'GOODF1' }, 'u_new', '192.0.2.4'));
    expect(ok.status).toBe('joined');

    // Dùng mã đúng thì không bị đếm; khoá chỉ lưu mã băm.
    const keys = inviteCodeRateKeys('u_new', { ip: '192.0.2.4', headers: {} });
    expect(keys).toHaveLength(2);
    for (const key of keys) {
      expect((await db.doc(`rateLimits/${key}`).get()).exists).toBe(false);
      expect(key).not.toContain('u_new');
      expect(key).not.toContain('192.0.2.4');
    }
  });

  test('redeemRateKey lấy địa chỉ đầu trong x-forwarded-for, không có địa chỉ thì trả rỗng', () => {
    expect(redeemRateKey({})).toBe('');
    expect(redeemRateKey(undefined)).toBe('');
    const a = redeemRateKey({ headers: { 'x-forwarded-for': '203.0.113.7, 10.0.0.1' } });
    const b = redeemRateKey({ ip: '203.0.113.7', headers: {} });
    expect(a).toBe(b);
    expect(a).toMatch(/^seniorRedeem_[0-9a-f]{40}$/);
  });

  test('redeemFamilyInvite từ chối mã cấp senior với lỗi failed-precondition và không tăng uses', async () => {
    const now = Date.now();
    await db.doc('families/F1').set({ name: 'Nhà Nội', createdBy: 'u_admin' });
    await db.doc('families/F1/members/u_admin').set({
      personId: 'p_admin',
      name: 'Admin',
      level: 'admin',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('invites/SENONLY').set({
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 1,
      uses: 0,
      presetLevel: 'senior',
      targetPersonId: 'p_ong',
      targetName: 'Ông Nội',
    });

    await expect(
      callRedeemFamily(
        makeRequest({ code: 'SENONLY', personId: 'p_joiner', displayName: 'Cháu A' }, 'u_joiner'),
      ),
    ).rejects.toMatchObject({ code: 'failed-precondition' });

    expect((await db.doc('invites/SENONLY').get()).data()?.uses).toBe(0);
    expect((await db.doc('families/F1/members/u_joiner').get()).exists).toBe(false);
  });
  async function seedPreviewFamily(now: number): Promise<void> {
    await db.doc('families/F1').set({ name: 'Nhà Thử', createdBy: 'u_admin' });
    await db.doc('families/F1/members/u_admin').set({
      personId: 'p_admin',
      name: 'Nguyễn Hùng',
      level: 'admin',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('families/F1/members/u_mem').set({
      personId: 'p_mem',
      name: 'Bí mật',
      level: 'member',
      joinedAt: new Date(now).toISOString(),
    });
    const base = {
      familyId: 'F1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 5,
      uses: 0,
      presetLevel: 'member',
    };
    await db.doc('invites/GOOD11').set(base);
    await db.doc('invites/LAN111').set({
      ...base,
      maxUses: 1,
      targetPersonId: 'p_lan',
      targetName: 'Lan',
    });
    await db.doc('invites/OLD111').set({
      ...base,
      expiresAt: new Date(now - 1000).toISOString(),
      expiresAtMs: now - 1000,
    });
    await db.doc('invites/FULL11').set({ ...base, maxUses: 1, uses: 1 });
    await db.doc('invites/SEN111').set({ ...base, presetLevel: 'senior' });
  }

  test('previewFamilyInvite cần đăng nhập', async () => {
    await expect(callPreviewFamily(makeRequest({ code: 'GOOD11' }))).rejects.toMatchObject({
      code: 'unauthenticated',
    });
  });

  test('câu báo lỗi theo ngôn ngữ app gửi kèm (lang), không gửi thì tiếng Việt', async () => {
    await expect(
      callPreviewFamily(makeRequest({ code: 'GOOD11', lang: 'en' })),
    ).rejects.toMatchObject({
      code: 'unauthenticated',
      message: 'Please sign in before using an invite code.',
    });
    await expect(callPreviewFamily(makeRequest({ code: 'GOOD11' }))).rejects.toMatchObject({
      message: 'Cần đăng nhập trước khi dùng mã mời.',
    });
  });

  test('previewFamilyInvite mã hợp lệ trả tên nhà, tên quản trị, không ghi gì', async () => {
    await seedPreviewFamily(Date.now());
    const res = await callPreviewFamily(makeRequest({ code: ' good11 ' }, 'u_new'));
    expect(res).toEqual({ status: 'ok', familyName: 'Nhà Thử', adminName: 'Nguyễn Hùng' });
    expect(JSON.stringify(res)).not.toContain('Bí mật');
    expect((await db.doc('invites/GOOD11').get()).data()?.uses).toBe(0);
    expect((await db.doc('families/F1/members/u_new').get()).exists).toBe(false);
    expect((await db.doc('users/u_new').get()).exists).toBe(false);
  });

  test('previewFamilyInvite mã gắn hồ sơ trả targetName', async () => {
    await seedPreviewFamily(Date.now());
    expect(await callPreviewFamily(makeRequest({ code: 'LAN111' }, 'u_new'))).toEqual({
      status: 'ok',
      familyName: 'Nhà Thử',
      adminName: 'Nguyễn Hùng',
      targetName: 'Lan',
    });
  });

  test('previewFamilyInvite mã sai, hết hạn, hết lượt, senior chỉ trả trạng thái', async () => {
    await seedPreviewFamily(Date.now());
    expect(await callPreviewFamily(makeRequest({ code: 'NOPE99' }, 'u_new'))).toEqual({
      status: 'notFound',
    });
    expect(await callPreviewFamily(makeRequest({ code: 'A/B' }, 'u_new'))).toEqual({
      status: 'notFound',
    });
    expect(await callPreviewFamily(makeRequest({ code: 'OLD111' }, 'u_new'))).toEqual({
      status: 'expired',
    });
    expect(await callPreviewFamily(makeRequest({ code: 'FULL11' }, 'u_new'))).toEqual({
      status: 'used',
    });
    expect(await callPreviewFamily(makeRequest({ code: 'SEN111' }, 'u_new'))).toEqual({
      status: 'senior',
    });
  });

  test('previewFamilyInvite người đã ở nhà đó trả alreadyMember kèm tên nhà', async () => {
    await seedPreviewFamily(Date.now());
    expect(await callPreviewFamily(makeRequest({ code: 'FULL11' }, 'u_mem'))).toEqual({
      status: 'alreadyMember',
      familyName: 'Nhà Thử',
    });
  });

  test('redeemFamilyInvite mã gắn hồ sơ chưa ai nối thì nối vào đúng hồ sơ', async () => {
    await seedPreviewFamily(Date.now());
    const res = await callRedeemFamily(
      makeRequest({ code: 'LAN111', personId: 'p_fb', displayName: 'Lan' }, 'u_lan'),
    );
    expect(res).toMatchObject({ status: 'joined', personId: 'p_lan' });
  });

  test('redeemFamilyInvite không nối tài khoản thứ hai vào hồ sơ đã có người nối', async () => {
    const now = Date.now();
    await seedPreviewFamily(now);
    await db.doc('families/F1/members/u_lan_old').set({
      personId: 'p_lan',
      name: 'Lan',
      level: 'member',
      joinedAt: new Date(now).toISOString(),
    });
    const res = await callRedeemFamily(
      makeRequest({ code: 'LAN111', personId: 'p_fb', displayName: 'Người khác' }, 'u_other'),
    );
    expect(res).toMatchObject({ status: 'joined', personId: 'p_fb' });
    const member = await db.doc('families/F1/members/u_other').get();
    expect(member.data()?.personId).toBe('p_fb');
  });

  test('redeemFamilyInvite không cho gửi mã hồ sơ của người đang ở trong nhà (đọc trộm tin nhắn riêng)', async () => {
    await seedPreviewFamily(Date.now());
    const res = await callRedeemFamily(
      makeRequest({ code: 'GOOD11', personId: 'p_admin', displayName: 'Kẻ lạ' }, 'u_bad'),
    );
    expect(res.status).toBe('joined');
    expect(res.personId).not.toBe('p_admin');
    expect(res.personId).toMatch(/^p_self_/);
    const member = await db.doc('families/F1/members/u_bad').get();
    expect(member.data()?.personId).toBe(res.personId);
  });

  test('redeemFamilyInvite bỏ mã hồ sơ sai dạng và cắt tên quá dài', async () => {
    await seedPreviewFamily(Date.now());
    const res = await callRedeemFamily(
      makeRequest(
        { code: 'GOOD11', personId: 'a/b', displayName: 'A'.repeat(500) },
        'u_long',
      ),
    );
    expect(res.status).toBe('joined');
    expect(res.personId).toMatch(/^p_self_/);
    const member = await db.doc('families/F1/members/u_long').get();
    expect(member.data()?.name).toBe('A'.repeat(80));
  });

  async function seedClanForPersonIds(now: number): Promise<void> {
    await db.doc('clans/C7').set({ name: 'Họ Thử', createdBy: 'u_c_admin' });
    await db.doc('clans/C7/members/u_c_admin').set({
      personId: 'p_c_admin',
      name: 'Admin Họ',
      level: 'admin',
      duties: [],
      branchKey: '',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('clans/C7/clanPersons/p_tree').set({ name: 'Cụ Tổ', branchKey: '' });
    const base = {
      clanId: 'C7',
      createdBy: 'u_c_admin',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 10,
      uses: 0,
      presetLevel: 'member',
    };
    await db.doc('clanInvites/CLAN77').set(base);
    await db.doc('clanInvites/TAKEN7').set({ ...base, targetPersonId: 'p_c_admin' });
  }

  test('redeemClanInvite không cho gửi mã hồ sơ của thành viên khác hay người đã có trong gia phả', async () => {
    await seedClanForPersonIds(Date.now());
    const a = await callRedeemClan(
      makeRequest({ code: 'CLAN77', personId: 'p_c_admin', displayName: 'Kẻ lạ' }, 'u_x1'),
    );
    expect(a.status).toBe('joined');
    expect(a.personId).toMatch(/^p_self_/);

    const b = await callRedeemClan(
      makeRequest({ code: 'CLAN77', personId: 'p_tree', displayName: 'Kẻ lạ 2' }, 'u_x2'),
    );
    expect(b.status).toBe('joined');
    expect(b.personId).toMatch(/^p_self_/);

    const c = await callRedeemClan(
      makeRequest({ code: 'CLAN77', personId: 'p_moi', displayName: 'Người mới' }, 'u_x3'),
    );
    expect(c).toMatchObject({ status: 'joined', personId: 'p_moi' });
  });

  test('redeemClanInvite mã gắn hồ sơ đã có người nối thì không nối thêm', async () => {
    await seedClanForPersonIds(Date.now());
    const res = await callRedeemClan(
      makeRequest({ code: 'TAKEN7', personId: 'p_moi', displayName: 'Người khác' }, 'u_x4'),
    );
    expect(res).toMatchObject({ status: 'joined', personId: 'p_moi', targetPersonId: null });
  });

  test('redeemRateKey và inviteCodeRateKeys bỏ qua IP giả mạo ở đầu x-forwarded-for và bỏ qua IP nội bộ từ phải sang trái (N-09)', () => {
    const spoofed = {
      headers: { 'x-forwarded-for': '198.51.100.9, 203.0.113.7, 10.0.0.1' },
    };
    expect(redeemRateKey(spoofed)).toBe(
      redeemRateKey({ ip: '203.0.113.7', headers: {} }),
    );
    expect(redeemRateKey(spoofed)).not.toBe(
      redeemRateKey({ ip: '198.51.100.9', headers: {} }),
    );
    expect(inviteCodeRateKeys('u_spoof', spoofed)).toEqual(
      inviteCodeRateKeys('u_spoof', { ip: '203.0.113.7', headers: {} }),
    );
  });

  test(
    'giới hạn nhập sai cấp atomic chống gọi song song cho mã senior (N-09)',
    async () => {
      const now = Date.now();
      await db.doc('families/F1').set({ name: 'Nhà Nội', createdBy: 'u_admin' });
      await db.doc('invites/SENOK2').set({
        familyId: 'F1',
        createdBy: 'u_admin',
        expiresAt: new Date(now + 30 * 60 * 1000).toISOString(),
        expiresAtMs: now + 30 * 60 * 1000,
        maxUses: 1,
        uses: 0,
        presetLevel: 'senior',
      });

      // Dùng đúng mã senior ở lần đầu phải trả slot sạch sẽ.
      const seniorIp = '203.0.113.77';
      const firstOk = await callRedeemSenior({
        ...makeRequest({ code: 'SENOK2' }),
        rawRequest: { ip: '203.0.113.88', headers: {} } as never,
      });
      expect(firstOk.status).toBe('joined');
      const cleanKey = redeemRateKey({ ip: '203.0.113.88', headers: {} });
      expect((await db.doc(`rateLimits/${cleanKey}`).get()).exists).toBe(false);

      // Bắn đồng thời vượt SENIOR_REDEEM_MAX_FAILS từ cùng IP: tổng số lần qua không bao giờ vượt giới hạn.
      const seniorBurst = await Promise.allSettled(
        Array.from({ length: SENIOR_REDEEM_MAX_FAILS + 3 }, (_, i) =>
          callRedeemSenior({
            ...makeRequest({ code: `BAD${i}` }),
            rawRequest: { ip: seniorIp, headers: {} } as never,
          }),
        ),
      );
      const seniorNotFound = seniorBurst.filter(
        (r) => r.status === 'fulfilled' && r.value.status === 'notFound',
      );
      const seniorRejected = seniorBurst.filter((r) => r.status === 'rejected');
      expect(seniorNotFound.length).toBeLessThanOrEqual(SENIOR_REDEEM_MAX_FAILS);
      expect(seniorNotFound.length).toBeGreaterThanOrEqual(1);
      expect(seniorRejected.length).toBeGreaterThanOrEqual(3);
    },
    20000,
  );

  test(
    'giới hạn nhập sai cấp atomic chống gọi song song cho mã mời nhà/họ (N-09)',
    async () => {
      // Bắn đồng thời vượt INVITE_CODE_MAX_FAILS cho preview/redeem: không bao giờ vượt giới hạn.
      const inviteBurst = await Promise.allSettled(
        Array.from({ length: INVITE_CODE_MAX_FAILS + 3 }, (_, i) =>
          callPreviewFamily({
            ...makeRequest({ code: `XBAD${i}` }, 'u_par_guess'),
            rawRequest: { ip: '198.51.100.77', headers: {} } as never,
          }),
        ),
      );
      const inviteNotFound = inviteBurst.filter(
        (r) => r.status === 'fulfilled' && r.value.status === 'notFound',
      );
      const inviteRejected = inviteBurst.filter((r) => r.status === 'rejected');
      expect(inviteNotFound.length).toBeLessThanOrEqual(INVITE_CODE_MAX_FAILS);
      expect(inviteNotFound.length).toBeGreaterThanOrEqual(1);
      expect(inviteRejected.length).toBeGreaterThanOrEqual(3);
    },
    20000,
  );

  test('redeemFamilyInvite kiểm tra toàn bộ user.familyIds khi primary familyId rỗng hoặc khác', async () => {
    const now = Date.now();
    await db.doc('families/F_ACTIVE').set({ name: 'Nhà Đang Ở', createdBy: 'u_a' });
    await db.doc('families/F_ACTIVE/members/u_multi').set({
      personId: 'p_multi',
      name: 'Thành viên đa nhà',
      level: 'member',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('users/u_multi').set({
      familyId: 'F_STALE',
      familyIds: ['F_STALE', 'F_ACTIVE'],
    });

    await db.doc('families/F_NEW').set({ name: 'Nhà Mới', createdBy: 'u_b' });
    await db.doc('invites/NEWF1').set({
      familyId: 'F_NEW',
      createdBy: 'u_b',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 5,
      uses: 0,
    });

    await expect(
      callRedeemFamily(makeRequest({ code: 'NEWF1', displayName: 'Thử' }, 'u_multi')),
    ).rejects.toMatchObject({ code: 'failed-precondition' });
    expect((await db.doc('invites/NEWF1').get()).data()?.uses).toBe(0);
    expect((await db.doc('families/F_NEW/members/u_multi').get()).exists).toBe(false);
  });

  test('Wave 9: redeemFamilyInvite trả notFound khi nhà đích không tồn tại dù đang ở nhà khác', async () => {
    const now = Date.now();
    await db.doc('families/F_EXISTING').set({ name: 'Nhà Cũ', createdBy: 'u_a' });
    await db.doc('families/F_EXISTING/members/u_in_fam').set({
      personId: 'p_in_fam',
      name: 'Ở Nhà Cũ',
      level: 'member',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('users/u_in_fam').set({ familyId: 'F_EXISTING', familyIds: ['F_EXISTING'] });
    await db.doc('invites/GONE_FAM').set({
      familyId: 'F_DELETED',
      createdBy: 'u_x',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 5,
      uses: 0,
    });

    const res = await callRedeemFamily(
      makeRequest({ code: 'GONE_FAM', displayName: 'Thử' }, 'u_in_fam'),
    );
    expect(res).toEqual({ status: 'notFound' });
  });

  test('Wave 9: redeemClanInvite bỏ qua targetPersonId đã mất, không tồn tại, hoặc khác chi với manager tạo mã', async () => {
    const now = Date.now();
    await db.doc('clans/C1').set({ name: 'Họ Trần', createdBy: 'u_admin' });
    await db.doc('clans/C1/members/u_admin').set({
      personId: 'p_admin',
      name: 'Admin',
      level: 'admin',
      duties: [],
      branchKey: 'chi 1',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('clans/C1/members/u_mgr1').set({
      personId: 'p_mgr1',
      name: 'Trưởng Chi 1',
      level: 'manager',
      duties: [],
      branchKey: 'chi 1',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('clans/C1/clanPersons/p_dead').set({
      id: 'p_dead',
      name: 'Cụ Đã Mất',
      branchKey: 'chi 1',
      isAlive: false,
    });
    await db.doc('clans/C1/clanPersons/p_chi2').set({
      id: 'p_chi2',
      name: 'Cháu Chi 2',
      branchKey: 'chi 2',
      isAlive: true,
    });

    await db.doc('clanInvites/C_DEAD').set({
      clanId: 'C1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 1,
      uses: 0,
      presetLevel: 'member',
      targetPersonId: 'p_dead',
    });
    await db.doc('clanInvites/C_GHOST').set({
      clanId: 'C1',
      createdBy: 'u_admin',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 1,
      uses: 0,
      presetLevel: 'member',
      targetPersonId: 'p_missing_tree',
    });
    await db.doc('clanInvites/C_CROSS').set({
      clanId: 'C1',
      createdBy: 'u_mgr1',
      expiresAt: new Date(now + DAY).toISOString(),
      expiresAtMs: now + DAY,
      maxUses: 1,
      uses: 0,
      presetLevel: 'member',
      targetPersonId: 'p_chi2',
    });

    const rDead = await callRedeemClan(makeRequest({ code: 'C_DEAD', personId: 'p_new_dead' }, 'u_j1'));
    expect(rDead.targetPersonId).toBeNull();
    expect(rDead.personId).not.toBe('p_dead');

    const rGhost = await callRedeemClan(makeRequest({ code: 'C_GHOST', personId: 'p_new_ghost' }, 'u_j2'));
    expect(rGhost.targetPersonId).toBeNull();
    expect(rGhost.personId).not.toBe('p_missing_tree');

    const rCross = await callRedeemClan(makeRequest({ code: 'C_CROSS', personId: 'p_new_cross' }, 'u_j3'));
    expect(rCross.targetPersonId).toBeNull();
    expect(rCross.personId).not.toBe('p_chi2');
  });

  test('Wave 9: redeemSeniorInvite chặn targetPersonId đã gắn tài khoản khác và chặn hạ cấp non-senior', async () => {
    const now = Date.now();
    await db.doc('families/FS').set({ name: 'Nhà Senior', createdBy: 'u_adm' });
    await db.doc('families/FS/members/u_adm').set({
      personId: 'p_taken',
      name: 'Đã Gắn',
      level: 'admin',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('invites/SEN_TAKEN').set({
      familyId: 'FS',
      createdBy: 'u_adm',
      expiresAt: new Date(now + 30 * 60 * 1000).toISOString(),
      expiresAtMs: now + 30 * 60 * 1000,
      maxUses: 1,
      uses: 0,
      presetLevel: 'senior',
      targetPersonId: 'p_taken',
    });

    await expect(
      callRedeemSenior(makeRequest({ code: 'SEN_TAKEN' })),
    ).rejects.toMatchObject({ code: 'failed-precondition' });

    // Nếu uid Senior đã tồn tại với vai trò admin/member thì từ chối ghi đè xuống senior.
    await db.doc('families/FS/members/senior_FS_p_free_ong').set({
      personId: 'p_free_ong',
      name: 'Đang Là Admin',
      level: 'admin',
      joinedAt: new Date(now).toISOString(),
    });
    await db.doc('invites/SEN_NON_SEN').set({
      familyId: 'FS',
      createdBy: 'u_adm',
      expiresAt: new Date(now + 30 * 60 * 1000).toISOString(),
      expiresAtMs: now + 30 * 60 * 1000,
      maxUses: 1,
      uses: 0,
      presetLevel: 'senior',
      targetPersonId: 'p_free_ong',
    });

    await expect(
      callRedeemSenior(makeRequest({ code: 'SEN_NON_SEN' })),
    ).rejects.toMatchObject({ code: 'failed-precondition' });
  });
});
