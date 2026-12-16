import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import { beforeEach, describe, expect, test } from 'vitest';
import * as allExports from '../src/index';
import { handleSetClanMemberPersonId } from '../src/clan_members';

const PROJECT_ID = 'demo-familyhub';

if (getApps().length === 0) {
  initializeApp({ projectId: PROJECT_ID });
}

const db = getFirestore();
const CID = 'c_link';

async function clearEmulatorFirestore(): Promise<void> {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  if (!host) {
    throw new Error('Missing FIRESTORE_EMULATOR_HOST (run through the Firebase Emulator)');
  }
  const resp = await fetch(
    `http://${host}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,
    { method: 'DELETE' },
  );
  if (!resp.ok) throw new Error(`Could not clear Firestore Emulator: ${resp.status}`);
}

async function seed(): Promise<void> {
  await db.doc(`clans/${CID}`).set({ name: 'Ho', createdBy: 'u_admin' });
  const members: Array<[string, string, string]> = [
    ['u_admin', 'admin', 'p_admin'],
    ['u_mgr', 'manager', 'p_mgr'],
    ['u_b', 'member', 'p_b_stray'],
    ['u_c', 'member', 'p_c'],
  ];
  for (const [uid, level, personId] of members) {
    await db.doc(`clans/${CID}/members/${uid}`).set({
      personId,
      name: uid,
      level,
      duties: [],
      branchKey: '',
    });
  }
  for (const pid of ['p_admin', 'p_mgr', 'p_c', 'p_real']) {
    await db.doc(`clans/${CID}/clanPersons/${pid}`).set({ id: pid, name: pid });
  }
}

async function codeOf(p: Promise<unknown>): Promise<string> {
  try {
    await p;
  } catch (e) {
    expect(e).toBeInstanceOf(HttpsError);
    return (e as HttpsError).code;
  }
  throw new Error('expected an HttpsError');
}

async function personIdOf(uid: string): Promise<unknown> {
  return (await db.doc(`clans/${CID}/members/${uid}`).get()).get('personId');
}

describe('setClanMemberPersonId', () => {
  beforeEach(async () => {
    await clearEmulatorFirestore();
    await seed();
  });

  test('is exported from index.ts', () => {
    expect('setClanMemberPersonId' in allExports).toBe(true);
  });

  test('admin links a member to a person on the tree', async () => {
    const res = await handleSetClanMemberPersonId({
      db,
      uid: 'u_admin',
      data: { clanId: CID, uid: 'u_b', personId: 'p_real' },
    });
    expect(res.status).toBe('linked');
    expect(await personIdOf('u_b')).toBe('p_real');
    const doc = await db.doc(`clans/${CID}/members/u_b`).get();
    expect(doc.get('_by')).toBe('cloud_function');
    expect(doc.get('level')).toBe('member');
  });

  test('same person again changes nothing', async () => {
    const res = await handleSetClanMemberPersonId({
      db,
      uid: 'u_admin',
      data: { clanId: CID, uid: 'u_c', personId: 'p_c' },
    });
    expect(res.status).toBe('unchanged');
  });

  test('a manager or member cannot link', async () => {
    for (const caller of ['u_mgr', 'u_c']) {
      expect(
        await codeOf(
          handleSetClanMemberPersonId({
            db,
            uid: caller,
            data: { clanId: CID, uid: caller, personId: 'p_real' },
          }),
        ),
      ).toBe('permission-denied');
    }
    expect(await personIdOf('u_c')).toBe('p_c');
  });

  test('signed-out caller and bad input are refused', async () => {
    expect(
      await codeOf(
        handleSetClanMemberPersonId({
          db,
          data: { clanId: CID, uid: 'u_b', personId: 'p_real' },
        }),
      ),
    ).toBe('unauthenticated');
    for (const data of [
      null,
      { clanId: CID, uid: 'u_b' },
      { clanId: CID, uid: 'u_b', personId: 'a/b' },
      { clanId: CID, uid: '..', personId: 'p_real' },
    ]) {
      expect(
        await codeOf(handleSetClanMemberPersonId({ db, uid: 'u_admin', data })),
      ).toBe('invalid-argument');
    }
  });

  test('person must exist on the tree', async () => {
    expect(
      await codeOf(
        handleSetClanMemberPersonId({
          db,
          uid: 'u_admin',
          data: { clanId: CID, uid: 'u_b', personId: 'p_nobody' },
        }),
      ),
    ).toBe('failed-precondition');
    expect(await personIdOf('u_b')).toBe('p_b_stray');
  });

  test('a person already linked to another account is refused, also for the admin itself', async () => {
    expect(
      await codeOf(
        handleSetClanMemberPersonId({
          db,
          uid: 'u_admin',
          data: { clanId: CID, uid: 'u_b', personId: 'p_c' },
        }),
      ),
    ).toBe('failed-precondition');
    expect(
      await codeOf(
        handleSetClanMemberPersonId({
          db,
          uid: 'u_admin',
          data: { clanId: CID, uid: 'u_admin', personId: 'p_c' },
        }),
      ),
    ).toBe('failed-precondition');
    expect(await personIdOf('u_b')).toBe('p_b_stray');
    expect(await personIdOf('u_admin')).toBe('p_admin');
  });

  test('target account must still be in the clan', async () => {
    expect(
      await codeOf(
        handleSetClanMemberPersonId({
          db,
          uid: 'u_admin',
          data: { clanId: CID, uid: 'u_gone', personId: 'p_real' },
        }),
      ),
    ).toBe('failed-precondition');
  });

  test('deceased person cannot be linked to an account', async () => {
    await db.doc(`clans/${CID}/clanPersons/p_deceased`).set({
      id: 'p_deceased',
      name: 'Cụ Đã Mất',
      isAlive: false,
    });
    expect(
      await codeOf(
        handleSetClanMemberPersonId({
          db,
          uid: 'u_admin',
          data: { clanId: CID, uid: 'u_b', personId: 'p_deceased' },
        }),
      ),
    ).toBe('failed-precondition');
    expect(await personIdOf('u_b')).toBe('p_b_stray');
  });
});
