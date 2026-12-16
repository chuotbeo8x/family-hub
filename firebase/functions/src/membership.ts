import { ensureDefaultApp } from './firebase_app';
import {
  FieldValue,
  getFirestore,
  type DocumentReference,
  type DocumentSnapshot,
  type Firestore,
  type Transaction,
} from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { onCall } from 'firebase-functions/v2/https';
import type { MessageKey } from './messages';
import { PLAN_DOC, SPACE_USAGE_DOC } from './limits';
import { inUserLang, userError } from './user_errors';

const REGION = 'asia-southeast1';

function ensureApp(): void {
  ensureDefaultApp();
}

function cleanString(raw: unknown): string {
  return typeof raw === 'string' ? raw.trim() : '';
}

function isValidDocId(id: string): boolean {
  return (
    id.length > 0 &&
    !id.includes('/') &&
    !id.includes('\\') &&
    id !== '.' &&
    id !== '..'
  );
}

function normalizeName(raw: string): string {
  return raw.normalize('NFC').trim().toLocaleLowerCase('vi');
}

function extractSettingsName(
  data: Record<string, unknown> | undefined,
): string {
  if (!data) return '';
  const direct = cleanString(data.name);
  if (direct.length > 0) return direct;
  if (data.value && typeof data.value === 'object' && !Array.isArray(data.value)) {
    return cleanString((data.value as Record<string, unknown>).name);
  }
  return '';
}

function requireAuthUid(rawUid?: string): string {
  const uid = cleanString(rawUid);
  if (!uid) {
    throw userError('unauthenticated', 'errSignInFirst');
  }
  return uid;
}

function normalizeInputObject<T extends object>(
  raw: unknown,
): Partial<T> | undefined {
  if (raw === undefined || raw === null) return undefined;
  if (typeof raw !== 'object' || Array.isArray(raw)) {
    throw userError('invalid-argument', 'errBadInput');
  }
  return raw as Partial<T>;
}

export interface StorageFileLike {
  delete(options?: { ignoreNotFound?: boolean }): Promise<unknown>;
}

export interface StorageBucketLike {
  getFiles(options: {
    prefix: string;
    autoPaginate: false;
    maxResults: number;
    pageToken?: string;
  }): Promise<
    [
      StorageFileLike[],
      { pageToken?: string } | null | undefined,
      ...unknown[],
    ]
  >;
}

export interface StoragePrefixDeleter {
  deletePrefix(prefix: string): Promise<void>;
}

export interface LeaveFamilyInput {
  familyId?: unknown;
  successorUid?: unknown;
}

export interface LeaveFamilyResult {
  status: 'left';
  familyId: string;
  transferredToUid?: string;
}

export interface DeleteFamilyInput {
  familyId?: unknown;
  confirmName?: unknown;
}

export interface DeleteFamilyResult {
  status: 'deleted';
  familyId: string;
}

export interface LeaveClanInput {
  clanId?: unknown;
  successorUid?: unknown;
}

export interface LeaveClanResult {
  status: 'left';
  clanId: string;
  transferredToUid?: string;
}

export interface DeleteClanInput {
  clanId?: unknown;
  confirmName?: unknown;
}

export interface DeleteClanResult {
  status: 'deleted';
  clanId: string;
}

export function isNotFoundStorageError(err: unknown): boolean {
  if (Array.isArray(err)) {
    return err.length > 0 && err.every(isNotFoundStorageError);
  }
  if (!err || typeof err !== 'object') return false;
  const e = err as { code?: unknown; status?: unknown; message?: unknown };
  if (e.code === 404 || e.code === '404' || e.status === 404) return true;
  if (
    e.code === 'storage/object-not-found' ||
    e.code === 'storage/bucket-not-found'
  ) {
    return true;
  }
  if (typeof e.message === 'string') {
    const lower = e.message.toLowerCase();
    if (
      lower.includes('object-not-found') ||
      lower.includes('bucket-not-found') ||
      lower.includes('no such object') ||
      lower.includes('no such bucket') ||
      lower.includes('does not exist') ||
      lower.includes('not found')
    ) {
      return true;
    }
  }
  return false;
}

function isBucketNotConfiguredError(err: unknown): boolean {
  if (!err || typeof err !== 'object' || Array.isArray(err)) return false;
  const e = err as { code?: unknown; message?: unknown };
  return (
    e.code === 'storage/invalid-argument' &&
    typeof e.message === 'string' &&
    e.message.toLowerCase().includes('bucket name not specified')
  );
}

export function createDefaultStoragePrefixDeleter(
  bucketProvider?: () => StorageBucketLike,
): StoragePrefixDeleter {
  return {
    async deletePrefix(prefix: string): Promise<void> {
      try {
        const bucket = bucketProvider
          ? bucketProvider()
          : (() => {
              ensureApp();
              return getStorage().bucket();
            })();
        let pageToken: string | undefined;
        while (true) {
          const query: {
            prefix: string;
            autoPaginate: false;
            maxResults: number;
            pageToken?: string;
          } = pageToken
            ? { prefix, autoPaginate: false, maxResults: 200, pageToken }
            : { prefix, autoPaginate: false, maxResults: 200 };
          const [files, nextQuery] = await bucket.getFiles(query);
          for (const file of files) {
            try {
              await file.delete({ ignoreNotFound: true });
            } catch (fileErr: unknown) {
              if (isNotFoundStorageError(fileErr)) continue;
              throw fileErr;
            }
          }
          const nextToken =
            nextQuery && typeof nextQuery === 'object'
              ? (nextQuery as { pageToken?: unknown }).pageToken
              : undefined;
          if (
            typeof nextToken !== 'string' ||
            nextToken.length === 0 ||
            nextToken === pageToken
          ) {
            break;
          }
          pageToken = nextToken;
        }
      } catch (err: unknown) {
        if (isNotFoundStorageError(err) || isBucketNotConfiguredError(err)) {
          return;
        }
        throw err;
      }
    },
  };
}

interface SpaceMeta {
  rootCollection: 'families' | 'clans';
  invitesCollection: 'invites' | 'clanInvites';
  pointerField: 'familyId' | 'clanId';
  otherPointerField: 'clanId' | 'familyId';
  defaultName: 'Gia đình' | 'Dòng họ';
  invalidIdMessage: MessageKey;
  notDeterminedMessage: MessageKey;
  soleMemberLeaveMessage: MessageKey;
  onlyAdminDeleteMessage: MessageKey;
  otherMembersDeleteMessage: MessageKey;
  confirmNameMismatchMessage: MessageKey;
  invalidSuccessorMemberMessage: MessageKey;
  noOtherMemberForSuccessorMessage: MessageKey;
}

const FAMILY_META: SpaceMeta = {
  rootCollection: 'families',
  invitesCollection: 'invites',
  pointerField: 'familyId',
  otherPointerField: 'clanId',
  defaultName: 'Gia đình',
  invalidIdMessage: 'familyInvalidId',
  notDeterminedMessage: 'familyNotDetermined',
  soleMemberLeaveMessage: 'familySoleMemberLeave',
  onlyAdminDeleteMessage: 'familyOnlyAdminDelete',
  otherMembersDeleteMessage: 'familyOtherMembersDelete',
  confirmNameMismatchMessage: 'familyConfirmNameMismatch',
  invalidSuccessorMemberMessage: 'familySuccessorNotMember',
  noOtherMemberForSuccessorMessage: 'familyNoOtherMember',
};

const CLAN_META: SpaceMeta = {
  rootCollection: 'clans',
  invitesCollection: 'clanInvites',
  pointerField: 'clanId',
  otherPointerField: 'familyId',
  defaultName: 'Dòng họ',
  invalidIdMessage: 'clanInvalidId',
  notDeterminedMessage: 'clanNotDetermined',
  soleMemberLeaveMessage: 'clanSoleMemberLeave',
  onlyAdminDeleteMessage: 'clanOnlyAdminDelete',
  otherMembersDeleteMessage: 'clanOtherMembersDelete',
  confirmNameMismatchMessage: 'clanConfirmNameMismatch',
  invalidSuccessorMemberMessage: 'clanSuccessorNotMember',
  noOtherMemberForSuccessorMessage: 'clanNoOtherMember',
};

async function resolveSpaceIdInTx(
  tx: Transaction,
  db: Firestore,
  uid: string,
  rawExplicitId: unknown,
  meta: SpaceMeta,
): Promise<{
  spaceId: string;
  userRef: DocumentReference;
  userSnap: DocumentSnapshot;
}> {
  const userRef = db.doc(`users/${uid}`);
  const userSnap = await tx.get(userRef);

  if (rawExplicitId !== undefined && rawExplicitId !== null) {
    if (typeof rawExplicitId !== 'string') {
      throw userError('failed-precondition', meta.invalidIdMessage);
    }
    const explicit = rawExplicitId.trim();
    if (!isValidDocId(explicit)) {
      throw userError('failed-precondition', meta.invalidIdMessage);
    }
    return { spaceId: explicit, userRef, userSnap };
  }

  const pointer = userSnap.exists
    ? (userSnap.data()?.[meta.pointerField] as unknown)
    : undefined;
  if (typeof pointer !== 'string') {
    throw userError('failed-precondition', meta.notDeterminedMessage);
  }
  const fromUser = pointer.trim();
  if (!isValidDocId(fromUser)) {
    throw userError('failed-precondition', meta.invalidIdMessage);
  }
  return { spaceId: fromUser, userRef, userSnap };
}

function cleanUserSpacePointerInTx(
  tx: Transaction,
  userRef: DocumentReference,
  userSnap: DocumentSnapshot,
  spaceId: string,
  pointerField: 'familyId' | 'clanId',
  otherPointerField: 'clanId' | 'familyId',
): void {
  if (!userSnap.exists) return;
  const userData = (userSnap.data() ?? {}) as Record<string, unknown>;
  const currentActive = cleanString(userData[pointerField]);
  if (pointerField === 'familyId') {
    const rawList = Array.isArray(userData.familyIds) ? userData.familyIds : [];
    const existingList = rawList
      .map((item) => cleanString(item))
      .filter((id) => id.length > 0);
    const hasInList = existingList.includes(spaceId);
    if (currentActive !== spaceId && !hasInList) {
      return;
    }
    const remaining = existingList.filter((id) => id !== spaceId);
    const nextActive =
      currentActive && currentActive !== spaceId
        ? currentActive
        : (remaining[0] ?? '');
    const otherValue = cleanString(userData[otherPointerField]);
    if (nextActive.length > 0) {
      const nextList = remaining.includes(nextActive)
        ? remaining
        : [nextActive, ...remaining];
      tx.set(
        userRef,
        {
          familyId: nextActive,
          familyIds: nextList,
          _by: 'cloud_function',
          _at: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
    } else if (otherValue.length > 0) {
      tx.set(
        userRef,
        {
          familyId: FieldValue.delete(),
          familyIds: FieldValue.delete(),
          _by: 'cloud_function',
          _at: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
    } else {
      tx.delete(userRef);
    }
    return;
  }

  if (currentActive !== spaceId) {
    return;
  }
  const otherValue = cleanString(userData[otherPointerField]);
  if (otherValue.length > 0) {
    tx.set(
      userRef,
      {
        [pointerField]: FieldValue.delete(),
        _by: 'cloud_function',
        _at: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
  } else {
    tx.delete(userRef);
  }
}

async function handleLeaveSpace(params: {
  db: Firestore;
  uid?: string;
  rawSpaceId: unknown;
  rawSuccessorUid: unknown;
  meta: SpaceMeta;
}): Promise<{ spaceId: string; transferredToUid?: string }> {
  const uid = requireAuthUid(params.uid);

  if (
    params.rawSuccessorUid !== undefined &&
    params.rawSuccessorUid !== null &&
    typeof params.rawSuccessorUid !== 'string'
  ) {
    throw userError('invalid-argument', 'errSuccessorInvalid');
  }
  const successorUid = cleanString(params.rawSuccessorUid);
  const hasSuccessor = successorUid.length > 0;

  return params.db.runTransaction(async (tx) => {
    const { spaceId, userRef, userSnap } = await resolveSpaceIdInTx(
      tx,
      params.db,
      uid,
      params.rawSpaceId,
      params.meta,
    );

    const spaceRef = params.db.doc(`${params.meta.rootCollection}/${spaceId}`);
    const membersColRef = params.db.collection(
      `${params.meta.rootCollection}/${spaceId}/members`,
    );
    const [spaceSnap, membersSnap] = await Promise.all([
      tx.get(spaceRef),
      tx.get(membersColRef),
    ]);

    const callerDoc = membersSnap.docs.find((d) => d.id === uid);
    if (!callerDoc) {
      cleanUserSpacePointerInTx(
        tx,
        userRef,
        userSnap,
        spaceId,
        params.meta.pointerField,
        params.meta.otherPointerField,
      );
      return { spaceId };
    }

    if (!spaceSnap.exists) {
      tx.delete(callerDoc.ref);
      cleanUserSpacePointerInTx(
        tx,
        userRef,
        userSnap,
        spaceId,
        params.meta.pointerField,
        params.meta.otherPointerField,
      );
      return { spaceId };
    }

    const callerLevel = cleanString(callerDoc.data()?.level);
    const otherDocs = membersSnap.docs.filter((d) => d.id !== uid);
    const otherAdmins = otherDocs.filter(
      (d) => cleanString(d.data()?.level) === 'admin',
    );

    if (callerLevel !== 'admin' && hasSuccessor) {
      throw userError('permission-denied', 'errOnlyAdminHandsOver');
    }

    if (callerLevel === 'admin' && otherDocs.length === 0) {
      if (hasSuccessor) {
        throw userError('invalid-argument', params.meta.noOtherMemberForSuccessorMessage);
      }
      throw userError('failed-precondition', params.meta.soleMemberLeaveMessage);
    }

    if (callerLevel === 'admin' && otherAdmins.length === 0) {
      if (!hasSuccessor) {
        throw userError('failed-precondition', 'errPickSuccessorFirst');
      }
      if (!isValidDocId(successorUid) || successorUid === uid) {
        throw userError('invalid-argument', 'errSuccessorInvalid');
      }
      const successorDoc = otherDocs.find((d) => d.id === successorUid);
      if (!successorDoc) {
        throw userError('failed-precondition', params.meta.invalidSuccessorMemberMessage);
      }

      tx.set(
        successorDoc.ref,
        {
          level: 'admin',
          _by: 'cloud_function',
          _at: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
      tx.delete(callerDoc.ref);
      cleanUserSpacePointerInTx(
        tx,
        userRef,
        userSnap,
        spaceId,
        params.meta.pointerField,
        params.meta.otherPointerField,
      );
      return {
        spaceId,
        transferredToUid: successorUid,
      };
    }

    if (callerLevel === 'admin' && otherAdmins.length > 0 && hasSuccessor) {
      const successorDoc = isValidDocId(successorUid)
        ? otherDocs.find((d) => d.id === successorUid)
        : undefined;
      if (!successorDoc) {
        throw userError('invalid-argument', 'errSuccessorNotInGroup');
      }

      tx.set(
        successorDoc.ref,
        {
          level: 'admin',
          _by: 'cloud_function',
          _at: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
      tx.delete(callerDoc.ref);
      cleanUserSpacePointerInTx(
        tx,
        userRef,
        userSnap,
        spaceId,
        params.meta.pointerField,
        params.meta.otherPointerField,
      );
      return {
        spaceId,
        transferredToUid: successorUid,
      };
    }

    tx.delete(callerDoc.ref);
    cleanUserSpacePointerInTx(
      tx,
      userRef,
      userSnap,
      spaceId,
      params.meta.pointerField,
      params.meta.otherPointerField,
    );
    return { spaceId };
  });
}

async function handleDeleteSpace(params: {
  db: Firestore;
  storageDeleter: StoragePrefixDeleter;
  uid?: string;
  rawSpaceId: unknown;
  rawConfirmName: unknown;
  meta: SpaceMeta;
}): Promise<{ spaceId: string }> {
  const uid = requireAuthUid(params.uid);

  const txResult = await params.db.runTransaction(async (tx) => {
    const { spaceId, userRef, userSnap } = await resolveSpaceIdInTx(
      tx,
      params.db,
      uid,
      params.rawSpaceId,
      params.meta,
    );

    const spaceRef = params.db.doc(`${params.meta.rootCollection}/${spaceId}`);
    const settingsRef = params.db.doc(
      `${params.meta.rootCollection}/${spaceId}/spaceSettings/value`,
    );
    const membersColRef = params.db.collection(
      `${params.meta.rootCollection}/${spaceId}/members`,
    );
    const invitesQuery = params.db
      .collection(params.meta.invitesCollection)
      .where(params.meta.pointerField, '==', spaceId)
      .limit(100);

    const [spaceSnap, settingsSnap, membersSnap, invitesSnap] =
      await Promise.all([
        tx.get(spaceRef),
        tx.get(settingsRef),
        tx.get(membersColRef),
        tx.get(invitesQuery),
      ]);

    if (!spaceSnap.exists) {
      cleanUserSpacePointerInTx(
        tx,
        userRef,
        userSnap,
        spaceId,
        params.meta.pointerField,
        params.meta.otherPointerField,
      );
      return { spaceId, deletedInTx: false, hasMoreInvites: false };
    }

    const callerDoc = membersSnap.docs.find((d) => d.id === uid);
    if (!callerDoc || cleanString(callerDoc.data()?.level) !== 'admin') {
      throw userError('permission-denied', params.meta.onlyAdminDeleteMessage);
    }

    if (membersSnap.docs.length !== 1) {
      throw userError('failed-precondition', params.meta.otherMembersDeleteMessage);
    }

    const settingsName = extractSettingsName(
      settingsSnap.exists
        ? (settingsSnap.data() as Record<string, unknown>)
        : undefined,
    );
    const spaceDocName = cleanString(spaceSnap.data()?.name);
    const expectedName =
      settingsName || spaceDocName || params.meta.defaultName;
    if (
      typeof params.rawConfirmName !== 'string' ||
      normalizeName(params.rawConfirmName) !== normalizeName(expectedName)
    ) {
      throw userError('invalid-argument', params.meta.confirmNameMismatchMessage);
    }

    tx.delete(spaceRef);
    tx.delete(callerDoc.ref);
    for (const inv of invitesSnap.docs) {
      tx.delete(inv.ref);
    }
    cleanUserSpacePointerInTx(
      tx,
      userRef,
      userSnap,
      spaceId,
      params.meta.pointerField,
      params.meta.otherPointerField,
    );

    return {
      spaceId,
      deletedInTx: true,
      hasMoreInvites: invitesSnap.docs.length === 100,
    };
  });

  if (!txResult.deletedInTx) {
    return { spaceId: txResult.spaceId };
  }

  if (txResult.hasMoreInvites) {
    while (true) {
      const extraInvites = await params.db
        .collection(params.meta.invitesCollection)
        .where(params.meta.pointerField, '==', txResult.spaceId)
        .limit(200)
        .get();
      if (extraInvites.empty) break;
      const batch = params.db.batch();
      for (const d of extraInvites.docs) {
        batch.delete(d.ref);
      }
      await batch.commit();
    }
  }

  await params.db.recursiveDelete(
    params.db.doc(`${params.meta.rootCollection}/${txResult.spaceId}`),
  );
  await params.storageDeleter.deletePrefix(
    `${params.meta.rootCollection}/${txResult.spaceId}/`,
  );
  await params.db
    .doc(PLAN_DOC(params.meta.rootCollection, txResult.spaceId))
    .delete();
  await params.db
    .doc(SPACE_USAGE_DOC(params.meta.rootCollection, txResult.spaceId))
    .delete();

  return { spaceId: txResult.spaceId };
}

export async function handleLeaveFamily(params: {
  db: Firestore;
  uid?: string;
  data?: LeaveFamilyInput;
}): Promise<LeaveFamilyResult> {
  const uid = requireAuthUid(params.uid);
  const input = normalizeInputObject<LeaveFamilyInput>(params.data);
  const res = await handleLeaveSpace({
    db: params.db,
    uid,
    rawSpaceId: input?.familyId,
    rawSuccessorUid: input?.successorUid,
    meta: FAMILY_META,
  });
  return res.transferredToUid
    ? {
        status: 'left',
        familyId: res.spaceId,
        transferredToUid: res.transferredToUid,
      }
    : { status: 'left', familyId: res.spaceId };
}

export async function handleDeleteFamily(params: {
  db: Firestore;
  storageDeleter: StoragePrefixDeleter;
  uid?: string;
  data?: DeleteFamilyInput;
}): Promise<DeleteFamilyResult> {
  const uid = requireAuthUid(params.uid);
  const input = normalizeInputObject<DeleteFamilyInput>(params.data);
  const res = await handleDeleteSpace({
    db: params.db,
    storageDeleter: params.storageDeleter,
    uid,
    rawSpaceId: input?.familyId,
    rawConfirmName: input?.confirmName,
    meta: FAMILY_META,
  });
  return { status: 'deleted', familyId: res.spaceId };
}

export async function handleLeaveClan(params: {
  db: Firestore;
  uid?: string;
  data?: LeaveClanInput;
}): Promise<LeaveClanResult> {
  const uid = requireAuthUid(params.uid);
  const input = normalizeInputObject<LeaveClanInput>(params.data);
  const res = await handleLeaveSpace({
    db: params.db,
    uid,
    rawSpaceId: input?.clanId,
    rawSuccessorUid: input?.successorUid,
    meta: CLAN_META,
  });
  return res.transferredToUid
    ? {
        status: 'left',
        clanId: res.spaceId,
        transferredToUid: res.transferredToUid,
      }
    : { status: 'left', clanId: res.spaceId };
}

export async function handleDeleteClan(params: {
  db: Firestore;
  storageDeleter: StoragePrefixDeleter;
  uid?: string;
  data?: DeleteClanInput;
}): Promise<DeleteClanResult> {
  const uid = requireAuthUid(params.uid);
  const input = normalizeInputObject<DeleteClanInput>(params.data);
  const res = await handleDeleteSpace({
    db: params.db,
    storageDeleter: params.storageDeleter,
    uid,
    rawSpaceId: input?.clanId,
    rawConfirmName: input?.confirmName,
    meta: CLAN_META,
  });
  return { status: 'deleted', clanId: res.spaceId };
}

export const leaveFamily = onCall<
  LeaveFamilyInput,
  Promise<LeaveFamilyResult>
>({ region: REGION }, inUserLang(async (request) => {
  ensureApp();
  return handleLeaveFamily({
    db: getFirestore(),
    uid: request.auth?.uid,
    data: request.data,
  });
}));

export const deleteFamily = onCall<
  DeleteFamilyInput,
  Promise<DeleteFamilyResult>
>({ region: REGION }, inUserLang(async (request) => {
  ensureApp();
  return handleDeleteFamily({
    db: getFirestore(),
    storageDeleter: createDefaultStoragePrefixDeleter(),
    uid: request.auth?.uid,
    data: request.data,
  });
}));

export const leaveClan = onCall<LeaveClanInput, Promise<LeaveClanResult>>(
  { region: REGION },
  inUserLang(async (request) => {
    ensureApp();
    return handleLeaveClan({
      db: getFirestore(),
      uid: request.auth?.uid,
      data: request.data,
    });
  }),
);

export const deleteClan = onCall<DeleteClanInput, Promise<DeleteClanResult>>(
  { region: REGION },
  inUserLang(async (request) => {
    ensureApp();
    return handleDeleteClan({
      db: getFirestore(),
      storageDeleter: createDefaultStoragePrefixDeleter(),
      uid: request.auth?.uid,
      data: request.data,
    });
  }),
);
