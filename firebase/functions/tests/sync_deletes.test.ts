import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { beforeEach, describe, expect, test } from 'vitest';
import { pruneSyncDeletes, SYNC_DELETES_KEEP_MS } from '../src/sync_deletes';

const PROJECT_ID = 'demo-familyhub';

if (getApps().length === 0) {
  initializeApp({ projectId: PROJECT_ID });
}

const db = getFirestore();

async function clear(): Promise<void> {
  await fetch(
    `http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,
    { method: 'DELETE' },
  );
}

describe('pruneSyncDeletes', () => {
  beforeEach(clear);

  test('xoá dòng sổ xoá cũ hơn 60 ngày ở mọi nhà/họ, giữ dòng mới', async () => {
    const now = new Date('2026-12-09T00:00:00Z');
    const old = Timestamp.fromMillis(now.getTime() - SYNC_DELETES_KEEP_MS - 1000);
    const fresh = Timestamp.fromMillis(now.getTime() - 1000);
    await db.doc('families/F1/syncDeletes/tasks~a').set({ coll: 'tasks', docId: 'a', _at: old });
    await db.doc('families/F1/syncDeletes/tasks~b').set({ coll: 'tasks', docId: 'b', _at: fresh });
    await db.doc('clans/C1/syncDeletes/plans~c').set({ coll: 'plans', docId: 'c', _at: old });

    expect(await pruneSyncDeletes(db, now)).toBe(2);
    expect((await db.doc('families/F1/syncDeletes/tasks~a').get()).exists).toBe(false);
    expect((await db.doc('clans/C1/syncDeletes/plans~c').get()).exists).toBe(false);
    expect((await db.doc('families/F1/syncDeletes/tasks~b').get()).exists).toBe(true);
  });
});
