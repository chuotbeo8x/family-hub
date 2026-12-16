import { ensureDefaultApp } from './firebase_app';
import {
  FieldValue,
  getFirestore,
  type Firestore,
} from 'firebase-admin/firestore';
import { onCall } from 'firebase-functions/v2/https';
import { inUserLang, userError } from './user_errors';

const REGION = 'asia-southeast1';

export interface SetClanMemberPersonIdInput {
  clanId?: string;
  uid?: string;
  personId?: string;
}

export interface SetClanMemberPersonIdResult {
  status: 'linked' | 'unchanged';
  clanId: string;
  uid: string;
  personId: string;
}

function cleanString(raw: unknown): string {
  return typeof raw === 'string' ? raw.trim() : '';
}

function isValidDocId(id: string): boolean {
  return (
    id.length > 0 &&
    id.length <= 200 &&
    !id.includes('/') &&
    !id.includes('\\') &&
    id !== '.' &&
    id !== '..'
  );
}

/**
 * Quản trị họ gắn tài khoản [uid] với người [personId] trên cây.
 *
 * Luật Firestore không cho ai tự đổi `personId` của bản ghi thành viên
 * (kể cả quản trị), vì mã này mở quyền theo người. Việc đổi đi qua đây:
 * người gọi phải là quản trị họ, người trên cây phải có thật và chưa có
 * tài khoản khác gắn vào. Chạy trong giao dịch để hai lần duyệt cùng lúc
 * không gắn một người cho hai tài khoản.
 */
export async function handleSetClanMemberPersonId(params: {
  db: Firestore;
  uid?: string;
  data?: unknown;
}): Promise<SetClanMemberPersonIdResult> {
  const callerUid = cleanString(params.uid);
  if (!callerUid) {
    throw userError('unauthenticated', 'errSignInFirst');
  }
  const raw = params.data;
  if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) {
    throw userError('invalid-argument', 'clanLinkBadInput');
  }
  const input = raw as SetClanMemberPersonIdInput;
  const clanId = cleanString(input.clanId);
  const targetUid = cleanString(input.uid);
  const personId = cleanString(input.personId);
  if (!isValidDocId(clanId) || !isValidDocId(targetUid) || !isValidDocId(personId)) {
    throw userError('invalid-argument', 'clanLinkBadInput');
  }

  const db = params.db;
  const membersCol = db.collection(`clans/${clanId}/members`);
  const callerRef = membersCol.doc(callerUid);
  const targetRef = membersCol.doc(targetUid);
  const personRef = db.doc(`clans/${clanId}/clanPersons/${personId}`);
  const sameCol = membersCol.where('personId', '==', personId);

  return db.runTransaction<SetClanMemberPersonIdResult>(async (tx) => {
    const [callerSnap, targetSnap, personSnap, sameSnap] = await Promise.all([
      tx.get(callerRef),
      tx.get(targetRef),
      tx.get(personRef),
      tx.get(sameCol),
    ]);
    if (!callerSnap.exists || callerSnap.get('level') !== 'admin') {
      throw userError('permission-denied', 'clanLinkAdminOnly');
    }
    if (!targetSnap.exists) {
      throw userError('failed-precondition', 'clanLinkMemberMissing');
    }
    if (!personSnap.exists) {
      throw userError('failed-precondition', 'clanLinkPersonMissing');
    }
    if (personSnap.data()?.isAlive === false) {
      throw userError('failed-precondition', 'clanLinkPersonDeceased');
    }
    if (sameSnap.docs.some((d) => d.id !== targetUid)) {
      throw userError('failed-precondition', 'clanLinkPersonTaken');
    }
    if (targetSnap.get('personId') === personId) {
      return { status: 'unchanged', clanId, uid: targetUid, personId };
    }
    tx.update(targetRef, {
      personId,
      _by: 'cloud_function',
      _at: FieldValue.serverTimestamp(),
    });
    return { status: 'linked', clanId, uid: targetUid, personId };
  });
}

export const setClanMemberPersonId = onCall<
  SetClanMemberPersonIdInput,
  Promise<SetClanMemberPersonIdResult>
>({ region: REGION }, inUserLang(async (request) => {
  ensureDefaultApp();
  return handleSetClanMemberPersonId({
    db: getFirestore(),
    uid: request.auth?.uid,
    data: request.data,
  });
}));
