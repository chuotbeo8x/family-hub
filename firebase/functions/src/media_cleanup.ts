import { getApps, initializeApp } from 'firebase-admin/app';
import { getFirestore, type Firestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';

const REGION = 'asia-southeast1';
const STORAGE_REF_PREFIX = 'storage:';

export type MediaSpace = 'family' | 'clan';

export interface StorageObjectDeleter {
  deleteObject(storagePath: string): Promise<void>;
}

export interface MediaDocWrittenInput {
  db?: Firestore;
  deleter: StorageObjectDeleter;
  space: MediaSpace;
  spaceId: string;
  collection: string;
  docId: string;
  before: Record<string, unknown> | null;
  after: Record<string, unknown> | null;
}

export interface MediaCleanupResult {
  deletedPaths: string[];
  skippedPaths: string[];
}

interface CollectionCleanupRule {
  readonly category: string;
  readonly fields: readonly string[];
  readonly useBeforePersonId?: boolean;
  readonly siblingCollection?: string;
  readonly siblingFields?: readonly string[];
}

// Tuyệt đối KHÔNG đăng ký fundEntries / category 'fund': hoá đơn quỹ họ là bất biến.
const CLEANUP_RULES: Readonly<Record<string, CollectionCleanupRule>> = {
  'family:persons': {
    category: 'avatars',
    fields: ['avatarPath'],
  },
  'family:members': {
    category: 'avatars',
    fields: ['avatarPath'],
    useBeforePersonId: true,
    siblingCollection: 'persons',
    siblingFields: ['avatarPath'],
  },
  'family:heritageArticles': {
    category: 'heritage',
    fields: ['imagePath', 'imagePaths'],
  },
  'family:appliances': {
    category: 'appliances',
    fields: ['photos'],
  },
  'family:medicalVisits': {
    category: 'medical',
    fields: ['prescriptionPhoto'],
  },
  'family:termResults': {
    category: 'education',
    fields: ['photoPath'],
  },
  'clan:clanPersons': {
    category: 'genealogy',
    fields: ['portraitPath', 'burialPhotoPath'],
  },
  'clan:members': {
    category: 'genealogy',
    fields: ['avatarPath'],
    useBeforePersonId: true,
    siblingCollection: 'clanPersons',
    siblingFields: ['portraitPath', 'burialPhotoPath'],
  },
  'clan:heritageArticles': {
    category: 'heritage',
    fields: ['imagePath', 'imagePaths'],
  },
  'clan:scholarshipSubmissions': {
    category: 'scholarship',
    fields: ['photoPath'],
  },
  'clan:scholarshipAwards': {
    category: 'scholarship',
    fields: ['photoPath'],
  },
};

function ensureApp(): void {
  if (getApps().length === 0) {
    initializeApp();
  }
}

function cleanSegment(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  if (
    trimmed.length === 0 ||
    trimmed === '.' ||
    trimmed === '..' ||
    trimmed.includes('/') ||
    trimmed.includes('\\')
  ) {
    return null;
  }
  return trimmed;
}

export function normalizeStorageRefToPath(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  if (!trimmed.startsWith(STORAGE_REF_PREFIX)) return null;
  const rest = trimmed.slice(STORAGE_REF_PREFIX.length).trim();
  if (!rest || rest.startsWith('/') || rest.includes('\\')) return null;
  const parts = rest.split('/');
  if (parts.length !== 6) return null;
  if (parts.some((p) => !p || p === '.' || p === '..')) return null;
  return rest;
}

function extractRawStorageValues(
  doc: Record<string, unknown> | null | undefined,
  fields: readonly string[],
): string[] {
  if (!doc) return [];
  const out: string[] = [];
  const seen = new Set<string>();
  const push = (val: unknown) => {
    if (typeof val !== 'string') return;
    const trimmed = val.trim();
    if (!trimmed.startsWith(STORAGE_REF_PREFIX)) return;
    if (!seen.has(trimmed)) {
      seen.add(trimmed);
      out.push(trimmed);
    }
  };
  for (const field of fields) {
    const raw = doc[field];
    if (typeof raw === 'string') {
      push(raw);
    } else if (Array.isArray(raw)) {
      for (const item of raw) {
        push(item);
      }
    }
  }
  return out;
}

function extractNormalizedPaths(
  doc: Record<string, unknown> | null | undefined,
  fields: readonly string[],
): Set<string> {
  const out = new Set<string>();
  for (const raw of extractRawStorageValues(doc, fields)) {
    const normalized = normalizeStorageRefToPath(raw);
    if (normalized) out.add(normalized);
  }
  return out;
}

export function isNotFoundError(err: unknown): boolean {
  if (!err || typeof err !== 'object') return false;
  const e = err as { code?: unknown; status?: unknown; message?: unknown };
  if (e.code === 404 || e.code === '404' || e.status === 404) return true;
  if (e.code === 'storage/object-not-found') return true;
  if (typeof e.message === 'string') {
    const lower = e.message.toLowerCase();
    if (
      lower.includes('object-not-found') ||
      lower.includes('no such object')
    ) {
      return true;
    }
  }
  return false;
}

export function createDefaultStorageDeleter(): StorageObjectDeleter {
  return {
    async deleteObject(storagePath: string): Promise<void> {
      ensureApp();
      try {
        await getStorage()
          .bucket()
          .file(storagePath)
          .delete({ ignoreNotFound: true });
      } catch (err: unknown) {
        if (isNotFoundError(err)) return;
        throw err;
      }
    },
  };
}

function matchesOwnedMediaPath(
  storagePath: string,
  expectedRoot: string,
  expectedSpaceId: string,
  expectedCategory: string,
  expectedRecordId: string,
): boolean {
  const parts = storagePath.split('/');
  if (parts.length !== 6) return false;
  return (
    parts[0] === expectedRoot &&
    parts[1] === expectedSpaceId &&
    parts[2] === 'media' &&
    parts[3] === expectedCategory &&
    parts[4] === expectedRecordId &&
    cleanSegment(parts[5]) !== null
  );
}

/**
 * Xoá các đối tượng Cloud Storage mồ côi khi một document Firestore bị xoá hoặc
 * gỡ/thay đường dẫn ảnh. Chỉ xoá đối tượng nằm đúng trong phạm vi không gian,
 * category và recordId của bản ghi đang kích hoạt trigger; không bao giờ động tới
 * `fundEntries` / `clans/{cid}/media/fund/...`.
 */
export async function handleMediaDocWritten(
  input: MediaDocWrittenInput,
): Promise<MediaCleanupResult> {
  const deletedPaths: string[] = [];
  const skippedPaths: string[] = [];

  if (!input.before) {
    return { deletedPaths, skippedPaths };
  }

  const rule = CLEANUP_RULES[`${input.space}:${input.collection}`];
  if (!rule) {
    return { deletedPaths, skippedPaths };
  }

  const cleanSpaceId = cleanSegment(input.spaceId);
  const cleanDocId = cleanSegment(input.docId);
  if (!cleanSpaceId || !cleanDocId) {
    return { deletedPaths, skippedPaths };
  }

  const expectedRoot = input.space === 'family' ? 'families' : 'clans';
  const expectedRecordId = rule.useBeforePersonId
    ? cleanSegment(input.before.personId)
    : cleanDocId;

  const beforeRawRefs = extractRawStorageValues(input.before, rule.fields);
  if (beforeRawRefs.length === 0) {
    return { deletedPaths, skippedPaths };
  }

  const afterNormalized = extractNormalizedPaths(input.after, rule.fields);

  const candidates: string[] = [];
  const seenCandidates = new Set<string>();
  for (const rawRef of beforeRawRefs) {
    const normalized = normalizeStorageRefToPath(rawRef);
    if (!normalized) {
      skippedPaths.push(rawRef);
      continue;
    }
    if (afterNormalized.has(normalized)) {
      continue;
    }
    if (
      !expectedRecordId ||
      !matchesOwnedMediaPath(
        normalized,
        expectedRoot,
        cleanSpaceId,
        rule.category,
        expectedRecordId,
      )
    ) {
      skippedPaths.push(normalized);
      continue;
    }
    if (!seenCandidates.has(normalized)) {
      seenCandidates.add(normalized);
      candidates.push(normalized);
    }
  }

  if (candidates.length === 0) {
    return { deletedPaths, skippedPaths };
  }

  // Với members/{uid}, đối chiếu bản ghi persons/{personId} hoặc clanPersons/{personId}
  // để không xoá nhầm ảnh đại diện vẫn đang được sử dụng.
  let siblingRefs = new Set<string>();
  if (
    rule.siblingCollection &&
    rule.siblingFields &&
    expectedRecordId &&
    input.db
  ) {
    const siblingSnap = await input.db
      .doc(`${expectedRoot}/${cleanSpaceId}/${rule.siblingCollection}/${expectedRecordId}`)
      .get();
    if (siblingSnap.exists) {
      siblingRefs = extractNormalizedPaths(
        siblingSnap.data() as Record<string, unknown>,
        rule.siblingFields,
      );
    }
  }

  for (const storagePath of candidates) {
    if (siblingRefs.has(storagePath)) {
      skippedPaths.push(storagePath);
      continue;
    }
    try {
      await input.deleter.deleteObject(storagePath);
      deletedPaths.push(storagePath);
    } catch (err: unknown) {
      if (isNotFoundError(err)) {
        skippedPaths.push(storagePath);
        continue;
      }
      throw err;
    }
  }

  return { deletedPaths, skippedPaths };
}

function makeMediaCleanupTrigger(
  document: string,
  space: MediaSpace,
  collection: string,
  spaceParam: 'fid' | 'cid',
  docParam: 'docId' | 'uid',
) {
  return onDocumentWritten({ document, region: REGION }, async (event) => {
    ensureApp();
    const beforeSnap = event.data?.before;
    const afterSnap = event.data?.after;
    const params = event.params as Record<string, string>;
    await handleMediaDocWritten({
      db: getFirestore(),
      deleter: createDefaultStorageDeleter(),
      space,
      spaceId: params[spaceParam] ?? '',
      collection,
      docId: params[docParam] ?? '',
      before: beforeSnap?.exists
        ? (beforeSnap.data() as Record<string, unknown>)
        : null,
      after: afterSnap?.exists
        ? (afterSnap.data() as Record<string, unknown>)
        : null,
    });
  });
}

// --- Triggers cho Gia đình (families/{fid}/...) ---

export const onFamilyPersonMediaWritten = makeMediaCleanupTrigger(
  'families/{fid}/persons/{docId}',
  'family',
  'persons',
  'fid',
  'docId',
);

export const onFamilyMemberMediaWritten = makeMediaCleanupTrigger(
  'families/{fid}/members/{uid}',
  'family',
  'members',
  'fid',
  'uid',
);

export const onFamilyHeritageMediaWritten = makeMediaCleanupTrigger(
  'families/{fid}/heritageArticles/{docId}',
  'family',
  'heritageArticles',
  'fid',
  'docId',
);

export const onFamilyApplianceMediaWritten = makeMediaCleanupTrigger(
  'families/{fid}/appliances/{docId}',
  'family',
  'appliances',
  'fid',
  'docId',
);

export const onFamilyMedicalVisitMediaWritten = makeMediaCleanupTrigger(
  'families/{fid}/medicalVisits/{docId}',
  'family',
  'medicalVisits',
  'fid',
  'docId',
);

export const onFamilyTermResultMediaWritten = makeMediaCleanupTrigger(
  'families/{fid}/termResults/{docId}',
  'family',
  'termResults',
  'fid',
  'docId',
);

// --- Triggers cho Dòng họ (clans/{cid}/...) ---
// Lưu ý: tuyệt đối KHÔNG gắn trigger lên clans/{cid}/fundEntries/{docId}.

export const onClanPersonMediaWritten = makeMediaCleanupTrigger(
  'clans/{cid}/clanPersons/{docId}',
  'clan',
  'clanPersons',
  'cid',
  'docId',
);

export const onClanMemberMediaWritten = makeMediaCleanupTrigger(
  'clans/{cid}/members/{uid}',
  'clan',
  'members',
  'cid',
  'uid',
);

export const onClanHeritageMediaWritten = makeMediaCleanupTrigger(
  'clans/{cid}/heritageArticles/{docId}',
  'clan',
  'heritageArticles',
  'cid',
  'docId',
);

export const onClanScholarshipSubmissionMediaWritten = makeMediaCleanupTrigger(
  'clans/{cid}/scholarshipSubmissions/{docId}',
  'clan',
  'scholarshipSubmissions',
  'cid',
  'docId',
);

export const onClanScholarshipAwardMediaWritten = makeMediaCleanupTrigger(
  'clans/{cid}/scholarshipAwards/{docId}',
  'clan',
  'scholarshipAwards',
  'cid',
  'docId',
);
