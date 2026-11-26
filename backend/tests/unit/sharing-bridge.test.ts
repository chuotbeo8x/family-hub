import {
  promoteExpenseToFamily,
  checkEmergencyAccess,
  filterAccessibleHealthRecords,
  ExpenseItem,
  EmergencyAccessGrant,
  HealthRecord,
} from '../../src/services/sharing-bridge';

describe('Sharing & Privacy Bridge', () => {
  it('promotes a personal expense to a family expense cleanly', () => {
    const personal: ExpenseItem = {
      id: 'exp-1',
      ownerId: 'usr-1',
      amount: 500000,
      description: 'Bỉm sữa',
      isShared: false,
    };
    const shared = promoteExpenseToFamily(personal, 'fam-100');
    expect(shared.familyId).toBe('fam-100');
    expect(shared.isShared).toBe(true);
    expect(shared.ownerId).toBe('usr-1');
  });

  it('rejects promoting an expense if target familyId is missing', () => {
    const personal: ExpenseItem = {
      id: 'exp-1',
      ownerId: 'usr-1',
      amount: 500000,
      description: 'Bỉm sữa',
      isShared: false,
    };
    expect(() => promoteExpenseToFamily(personal, '')).toThrow('INVALID_FAMILY_ID');
  });

  it('verifies emergency break-glass access correctly respects expiration and active flag', () => {
    const now = new Date('2026-11-26T15:00:00Z');
    const validGrant: EmergencyAccessGrant = {
      profileId: 'usr-1',
      grantedToProfileId: 'usr-2',
      active: true,
      expiresAt: new Date('2026-11-26T16:00:00Z'),
    };
    const expiredGrant: EmergencyAccessGrant = {
      profileId: 'usr-1',
      grantedToProfileId: 'usr-2',
      active: true,
      expiresAt: new Date('2026-11-26T14:00:00Z'),
    };
    const revokedGrant: EmergencyAccessGrant = {
      profileId: 'usr-1',
      grantedToProfileId: 'usr-2',
      active: false,
      expiresAt: new Date('2026-11-26T16:00:00Z'),
    };

    expect(checkEmergencyAccess(validGrant, now)).toBe(true);
    expect(checkEmergencyAccess(expiredGrant, now)).toBe(false);
    expect(checkEmergencyAccess(revokedGrant, now)).toBe(false);
  });

  it('filters health records so only emergency-eligible records are accessible during break-glass', () => {
    const records: HealthRecord[] = [
      { id: 'hr-1', profileId: 'usr-1', title: 'Nhóm máu & Dị ứng Penicillin', isEmergencyCrucial: true },
      { id: 'hr-2', profileId: 'usr-1', title: 'Nhật ký tâm sự riêng', isEmergencyCrucial: false },
    ];
    const emergencyView = filterAccessibleHealthRecords(records, true);
    expect(emergencyView).toHaveLength(1);
    expect(emergencyView[0].id).toBe('hr-1');

    const normalNonAuthorizedView = filterAccessibleHealthRecords(records, false);
    expect(normalNonAuthorizedView).toHaveLength(0);
  });
});
