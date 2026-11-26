/**
 * Sharing & Privacy Bridge
 * Implements granular cross-tier data sharing: Personal -> Family promotion
 * and Break-Glass Emergency Health Access with strict expiry constraints.
 */

export interface ExpenseItem {
  id: string;
  ownerId: string;
  amount: number;
  description: string;
  familyId?: string;
  isShared: boolean;
}

export interface EmergencyAccessGrant {
  profileId: string;
  grantedToProfileId: string;
  active: boolean;
  expiresAt: Date;
}

export interface HealthRecord {
  id: string;
  profileId: string;
  title: string;
  isEmergencyCrucial: boolean; // e.g., blood type, severe drug allergies, chronic conditions
}

/**
 * Promotes a private personal expense into a shared family fund expense.
 */
export function promoteExpenseToFamily(expense: ExpenseItem, targetFamilyId: string): ExpenseItem {
  if (!targetFamilyId || targetFamilyId.trim().length === 0) {
    throw new Error('INVALID_FAMILY_ID');
  }

  return {
    ...expense,
    familyId: targetFamilyId,
    isShared: true,
  };
}

/**
 * Validates whether an emergency break-glass token/grant is currently active and not expired.
 */
export function checkEmergencyAccess(grant: EmergencyAccessGrant, currentTime: Date): boolean {
  if (!grant.active) {
    return false;
  }
  return currentTime.getTime() <= grant.expiresAt.getTime();
}

/**
 * Filters health records according to break-glass access status.
 * Under emergency access, only life-critical records (blood type, allergies, medications)
 * are unlocked; sensitive private medical diary entries remain sealed.
 */
export function filterAccessibleHealthRecords(
  records: HealthRecord[],
  hasActiveEmergencyAccess: boolean
): HealthRecord[] {
  if (!hasActiveEmergencyAccess) {
    return [];
  }
  return records.filter((r) => r.isEmergencyCrucial);
}
