import { Edge } from './graph-engine';

export type LifecycleStatus = 'CLAIMED' | 'INVITED' | 'MANAGED' | 'DECEASED';
export type Gender = 'MALE' | 'FEMALE' | 'OTHER';
export type SpaceKind = 'FAMILY' | 'CLAN';
export type AccessLevel = 'ADMIN' | 'MANAGER' | 'MEMBER' | 'VIEWER';

export interface PersonProfile {
  id: string;
  fullName: string;
  gender: Gender;
  birthYear?: number;
  phone?: string;
  branch?: string;
  generation?: number;
  isAlive: boolean;
  lifecycleStatus: LifecycleStatus;
  claimedByAccountId?: string | null;
}

export interface InviteRecord {
  id: string;
  code: string;
  spaceType: SpaceKind;
  spaceId: string;
  targetPersonId?: string | null;
  presetAccessLevel: AccessLevel;
  isSeniorPairing: boolean;
  maxUses: number;
  usedCount: number;
  revoked: boolean;
  expiresAtIso: string;
}

export interface ClaimRequestRecord {
  id: string;
  spaceType: SpaceKind;
  spaceId: string;
  targetPersonId: string;
  requesterAccountId: string;
  requesterName: string;
  requesterPhone?: string;
  matchReason: string;
  status: 'PENDING' | 'APPROVED' | 'REJECTED';
}

export interface RedeemInviteResult {
  success: boolean;
  mode: 'CLAIMED_DIRECT' | 'CLAIMED_AUTO_PHONE' | 'SENIOR_PAIRED' | 'PENDING_APPROVAL' | 'CREATED_NEW' | 'ERROR';
  personId?: string;
  claimRequest?: ClaimRequestRecord;
  error?: string;
}

export interface MergeResult {
  primary: PersonProfile;
  updatedEdges: Edge[];
  removedPersonId: string;
}

/** Normalizes Vietnamese phone numbers to local 0xxxxxxxxx digits. */
export function normalizeVietnamPhone(raw?: string | null): string {
  if (!raw) return '';
  const cleaned = raw.replace(/[^0-9+]/g, '');
  if (!cleaned) return '';
  if (cleaned.startsWith('+84')) return `0${cleaned.slice(3)}`;
  if (cleaned.startsWith('84') && cleaned.length >= 10) return `0${cleaned.slice(2)}`;
  return cleaned.replace(/\+/g, '');
}

/** Strips Vietnamese diacritics for resilient shadow-profile matching. */
export function normalizeName(raw: string): string {
  return raw
    .trim()
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/đ/g, 'd')
    .replace(/\s+/g, ' ');
}

/** Finds likely duplicate shadow profiles by verified phone OR name + branch + birthYear. */
export function findShadowDuplicates(
  persons: PersonProfile[],
  candidate: { fullName: string; phone?: string; branch?: string; birthYear?: number; excludeId?: string }
): PersonProfile[] {
  const normPhone = normalizeVietnamPhone(candidate.phone);
  const normName = normalizeName(candidate.fullName);
  const normBranch = candidate.branch ? normalizeName(candidate.branch) : '';

  return persons.filter((p) => {
    if (candidate.excludeId && p.id === candidate.excludeId) return false;
    const pPhone = normalizeVietnamPhone(p.phone);
    if (normPhone && pPhone && normPhone === pPhone) return true;
    if (!normName) return false;
    const sameName = normalizeName(p.fullName) === normName;
    if (!sameName) return false;
    const branchOk = !normBranch || !p.branch || normalizeName(p.branch) === normBranch;
    const yearOk = !candidate.birthYear || !p.birthYear || candidate.birthYear === p.birthYear;
    return branchOk && yearOk;
  });
}

/** Redeems a direct, group, or senior-pairing invite code following strict anti-hijack rules. */
export function redeemInvite(params: {
  invite: InviteRecord;
  persons: PersonProfile[];
  requesterAccountId: string;
  requesterName: string;
  requesterPhone?: string;
  requesterPhoneVerified?: boolean;
  selectedTargetPersonId?: string;
  now?: Date;
}): RedeemInviteResult {
  const { invite, persons, requesterAccountId, requesterName } = params;
  const now = params.now ?? new Date();

  if (invite.revoked) {
    return { success: false, mode: 'ERROR', error: 'INVITE_REVOKED' };
  }
  if (invite.usedCount >= invite.maxUses) {
    return { success: false, mode: 'ERROR', error: 'INVITE_EXHAUSTED' };
  }
  if (now.getTime() > new Date(invite.expiresAtIso).getTime()) {
    return { success: false, mode: 'ERROR', error: 'INVITE_EXPIRED' };
  }

  // 1. Senior Companion QR pairing (passwordless elderly device link)
  if (invite.isSeniorPairing) {
    if (!invite.targetPersonId) {
      return { success: false, mode: 'ERROR', error: 'MISSING_SENIOR_TARGET' };
    }
    const target = persons.find((p) => p.id === invite.targetPersonId);
    if (!target || !target.isAlive) {
      return { success: false, mode: 'ERROR', error: 'INVALID_TARGET_PERSON' };
    }
    target.claimedByAccountId = requesterAccountId;
    target.lifecycleStatus = 'CLAIMED';
    invite.usedCount += 1;
    return { success: true, mode: 'SENIOR_PAIRED', personId: target.id };
  }

  // 2. Direct 1-1 Invite bound to a specific shadow profile
  if (invite.targetPersonId) {
    const target = persons.find((p) => p.id === invite.targetPersonId);
    if (!target || !target.isAlive) {
      return { success: false, mode: 'ERROR', error: 'INVALID_TARGET_PERSON' };
    }
    if (target.claimedByAccountId && target.claimedByAccountId !== requesterAccountId) {
      return { success: false, mode: 'ERROR', error: 'PROFILE_ALREADY_CLAIMED' };
    }
    target.claimedByAccountId = requesterAccountId;
    target.lifecycleStatus = 'CLAIMED';
    if (params.requesterPhone && !target.phone) {
      target.phone = normalizeVietnamPhone(params.requesterPhone);
    }
    invite.usedCount += 1;
    return { success: true, mode: 'CLAIMED_DIRECT', personId: target.id };
  }

  // 3. Group Invite: check verified phone auto-match first
  const reqPhone = normalizeVietnamPhone(params.requesterPhone);
  if (params.requesterPhoneVerified && reqPhone) {
    const phoneMatch = persons.find(
      (p) => p.isAlive && !p.claimedByAccountId && normalizeVietnamPhone(p.phone) === reqPhone
    );
    if (phoneMatch) {
      phoneMatch.claimedByAccountId = requesterAccountId;
      phoneMatch.lifecycleStatus = 'CLAIMED';
      invite.usedCount += 1;
      return { success: true, mode: 'CLAIMED_AUTO_PHONE', personId: phoneMatch.id };
    }
  }

  // 4. Group Invite: name/branch match requires Admin/Clan Head approval (anti-hijack)
  const targetId = params.selectedTargetPersonId;
  const candidate = targetId
    ? persons.find((p) => p.id === targetId && p.isAlive && !p.claimedByAccountId)
    : findShadowDuplicates(persons, { fullName: requesterName, phone: reqPhone }).find(
        (p) => p.isAlive && !p.claimedByAccountId
      );

  if (candidate) {
    const claimRequest: ClaimRequestRecord = {
      id: `claim_${Date.now()}_${candidate.id}`,
      spaceType: invite.spaceType,
      spaceId: invite.spaceId,
      targetPersonId: candidate.id,
      requesterAccountId,
      requesterName,
      requesterPhone: reqPhone || undefined,
      matchReason: 'Khớp hồ sơ có sẵn — chờ Quản trị / Trưởng họ xác nhận',
      status: 'PENDING',
    };
    invite.usedCount += 1;
    return {
      success: true,
      mode: 'PENDING_APPROVAL',
      personId: candidate.id,
      claimRequest,
    };
  }

  // 5. No matching shadow profile -> create brand new claimed Person
  const newPerson: PersonProfile = {
    id: `person_${Date.now()}`,
    fullName: requesterName.trim(),
    gender: 'OTHER',
    phone: reqPhone || undefined,
    isAlive: true,
    lifecycleStatus: 'CLAIMED',
    claimedByAccountId: requesterAccountId,
  };
  persons.push(newPerson);
  invite.usedCount += 1;
  return { success: true, mode: 'CREATED_NEW', personId: newPerson.id };
}

/** Merges a duplicate shadow profile into primary profile without losing graph edges. */
export function mergePersonRecords(params: {
  primary: PersonProfile;
  duplicate: PersonProfile;
  edges: Edge[];
}): MergeResult {
  const { primary, duplicate, edges } = params;
  if (primary.id === duplicate.id) {
    throw new Error('CANNOT_MERGE_SAME_PERSON');
  }

  const merged: PersonProfile = {
    ...primary,
    phone: primary.phone || duplicate.phone,
    birthYear: primary.birthYear ?? duplicate.birthYear,
    branch: primary.branch || duplicate.branch,
    generation: primary.generation ?? duplicate.generation,
    claimedByAccountId: primary.claimedByAccountId || duplicate.claimedByAccountId,
    lifecycleStatus:
      primary.claimedByAccountId || duplicate.claimedByAccountId
        ? 'CLAIMED'
        : primary.lifecycleStatus,
  };

  const seen = new Set<string>();
  const updatedEdges: Edge[] = [];
  for (const e of edges) {
    const from = e.from === duplicate.id ? primary.id : e.from;
    const to = e.to === duplicate.id ? primary.id : e.to;
    if (from === to) continue; // drop self-loop caused by merge
    const key = `${from}|${to}|${e.type}`;
    if (!seen.has(key)) {
      seen.add(key);
      updatedEdges.push({ from, to, type: e.type });
    }
  }

  return {
    primary: merged,
    updatedEdges,
    removedPersonId: duplicate.id,
  };
}
