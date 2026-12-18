// Helper dùng chung cho test luật Firestore (families và clans) trên emulator.
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { serverTimestamp, type Firestore } from 'firebase/firestore';

export const DAY = 24 * 60 * 60 * 1000;

/// Luật đang thử. Bước thử nới luật (`npm run test:mutation`) đặt
/// FIRESTORE_RULES_FILE / STORAGE_RULES_FILE trỏ tới bản đã nới; chạy thường
/// thì đọc tệp luật thật.
export const firestoreRules = (): string =>
  readFileSync(
    process.env.FIRESTORE_RULES_FILE ?? new URL('../firestore.rules', import.meta.url),
    'utf8',
  );

export const storageRules = (): string =>
  readFileSync(
    process.env.STORAGE_RULES_FILE ?? new URL('../storage.rules', import.meta.url),
    'utf8',
  );

export const createRulesTestEnv = (): Promise<RulesTestEnvironment> =>
  initializeTestEnvironment({
    projectId: 'demo-familyhub',
    firestore: { rules: firestoreRules() },
  });

/// Dấu máy ghi mà app thêm vào mọi bản ghi.
export const stamp = () => ({ _by: 'device-1', _at: serverTimestamp() });

export const dbFor = (env: RulesTestEnvironment, uid: string): Firestore =>
  env.authenticatedContext(uid).firestore() as unknown as Firestore;

export const anonFor = (env: RulesTestEnvironment): Firestore =>
  env.unauthenticatedContext().firestore() as unknown as Firestore;

export const familyMemberDoc = (level: string, personId = 'p') => ({
  personId,
  name: personId,
  level,
  joinedAt: '2026-12-01T00:00:00.000Z',
});

export const familyInviteDoc = (
  familyId: string,
  opts: { expiresAtMs?: number; uses?: number; maxUses?: number } = {},
) => {
  const expiresAtMs = opts.expiresAtMs ?? Date.now() + 7 * DAY;
  return {
    familyId,
    createdBy: 'admin',
    expiresAt: new Date(expiresAtMs).toISOString(),
    expiresAtMs,
    maxUses: opts.maxUses ?? 10,
    uses: opts.uses ?? 0,
  };
};

export const clanMemberDoc = (
  level: string,
  opts: {
    personId?: string;
    name?: string;
    duties?: string[];
    branchKey?: string;
  } = {},
) => {
  const personId = opts.personId ?? 'p';
  return {
    personId,
    name: opts.name ?? personId,
    level,
    duties: opts.duties ?? [],
    branchKey: opts.branchKey ?? '',
    joinedAt: '2026-12-01T00:00:00.000Z',
  };
};

export const clanInviteDoc = (
  clanId: string,
  opts: {
    createdBy?: string;
    expiresAtMs?: number;
    uses?: number;
    maxUses?: number;
    presetLevel?: string;
    targetPersonId?: string;
  } = {},
) => {
  const expiresAtMs = opts.expiresAtMs ?? Date.now() + 7 * DAY;
  return {
    clanId,
    createdBy: opts.createdBy ?? 'admin',
    expiresAt: new Date(expiresAtMs).toISOString(),
    expiresAtMs,
    maxUses: opts.maxUses ?? 30,
    uses: opts.uses ?? 0,
    presetLevel: opts.presetLevel ?? 'member',
    ...(opts.targetPersonId ? { targetPersonId: opts.targetPersonId } : {}),
  };
};
