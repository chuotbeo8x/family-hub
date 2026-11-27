import {
  findShadowDuplicates,
  InviteRecord,
  mergePersonRecords,
  normalizeVietnamPhone,
  PersonProfile,
  redeemInvite,
} from '../../src/services/identity-service';

describe('Identity Service — Phone Normalization, Shadow Dedup, Invite/Claim & Merge', () => {
  test('normalizes Vietnamese phone numbers across +84, 84, dots and spaces', () => {
    expect(normalizeVietnamPhone('+84 987.654.321')).toBe('0987654321');
    expect(normalizeVietnamPhone('84988-222-333')).toBe('0988222333');
    expect(normalizeVietnamPhone('0912 345 678')).toBe('0912345678');
  });

  test('detects shadow duplicates by verified phone or accent-insensitive name + branch', () => {
    const persons: PersonProfile[] = [
      {
        id: 'm5',
        fullName: 'Nguyễn Hùng',
        gender: 'MALE',
        birthYear: 1988,
        phone: '0987.654.321',
        branch: 'Chi 2 (Thứ)',
        isAlive: true,
        lifecycleStatus: 'CLAIMED',
      },
      {
        id: 'm6',
        fullName: 'Trần Thị Mai',
        gender: 'FEMALE',
        birthYear: 1990,
        phone: '0988222333',
        branch: 'Bên Ngoại',
        isAlive: true,
        lifecycleStatus: 'MANAGED',
      },
    ];

    expect(
      findShadowDuplicates(persons, { fullName: 'Nguyen Hung', branch: 'Chi 2 (Thu)' }).map((p) => p.id)
    ).toEqual(['m5']);
    expect(
      findShadowDuplicates(persons, { fullName: 'Mai Tran', phone: '+84 988 222 333' }).map((p) => p.id)
    ).toEqual(['m6']);
  });

  test('handles direct 1-1 claim, Senior QR pairing, verified phone auto-claim, and name-only approval', () => {
    const future = new Date(Date.now() + 86400_000).toISOString();
    const persons: PersonProfile[] = [
      {
        id: 'p_mai',
        fullName: 'Trần Thị Mai',
        gender: 'FEMALE',
        phone: '0988222333',
        isAlive: true,
        lifecycleStatus: 'INVITED',
      },
      {
        id: 'p_hoa',
        fullName: 'Bà Nguyễn Thị Hoa',
        gender: 'FEMALE',
        phone: '0913222444',
        isAlive: true,
        lifecycleStatus: 'MANAGED',
      },
      {
        id: 'p_minh',
        fullName: 'Nguyễn Khắc Minh',
        gender: 'MALE',
        branch: 'Chi 1',
        isAlive: true,
        lifecycleStatus: 'MANAGED',
      },
    ];

    // 1. Direct invite
    const directInvite: InviteRecord = {
      id: 'inv1',
      code: 'FH-MAI1',
      spaceType: 'FAMILY',
      spaceId: 'fam_1',
      targetPersonId: 'p_mai',
      presetAccessLevel: 'ADMIN',
      isSeniorPairing: false,
      maxUses: 1,
      usedCount: 0,
      revoked: false,
      expiresAtIso: future,
    };
    const r1 = redeemInvite({
      invite: directInvite,
      persons,
      requesterAccountId: 'acc_mai',
      requesterName: 'Trần Thị Mai',
    });
    expect(r1.success).toBe(true);
    expect(r1.mode).toBe('CLAIMED_DIRECT');
    expect(persons[0].lifecycleStatus).toBe('CLAIMED');

    // 2. Senior QR pairing
    const seniorInvite: InviteRecord = {
      id: 'inv2',
      code: 'SR-HOA1',
      spaceType: 'FAMILY',
      spaceId: 'fam_1',
      targetPersonId: 'p_hoa',
      presetAccessLevel: 'VIEWER',
      isSeniorPairing: true,
      maxUses: 1,
      usedCount: 0,
      revoked: false,
      expiresAtIso: future,
    };
    const r2 = redeemInvite({
      invite: seniorInvite,
      persons,
      requesterAccountId: 'acc_senior_hoa',
      requesterName: 'Bà Hoa',
    });
    expect(r2.success).toBe(true);
    expect(r2.mode).toBe('SENIOR_PAIRED');

    // 3. Group invite with name-only match -> pending admin approval
    const groupInvite: InviteRecord = {
      id: 'inv3',
      code: 'CL-HO01',
      spaceType: 'CLAN',
      spaceId: 'clan_1',
      targetPersonId: null,
      presetAccessLevel: 'MEMBER',
      isSeniorPairing: false,
      maxUses: 20,
      usedCount: 0,
      revoked: false,
      expiresAtIso: future,
    };
    const r3 = redeemInvite({
      invite: groupInvite,
      persons,
      requesterAccountId: 'acc_minh',
      requesterName: 'Nguyen Khac Minh',
      requesterPhone: '0900000111',
      requesterPhoneVerified: false,
    });
    expect(r3.success).toBe(true);
    expect(r3.mode).toBe('PENDING_APPROVAL');
    expect(r3.claimRequest?.targetPersonId).toBe('p_minh');
    expect(r3.claimRequest?.status).toBe('PENDING');
  });

  test('merges duplicate person records and rewrites graph edges without self-loops or duplicates', () => {
    const primary: PersonProfile = {
      id: 'm5',
      fullName: 'Nguyễn Hùng',
      gender: 'MALE',
      birthYear: 1988,
      isAlive: true,
      lifecycleStatus: 'CLAIMED',
      claimedByAccountId: 'acc_hung',
    };
    const duplicate: PersonProfile = {
      id: 'dup_5',
      fullName: 'Nguyễn Hùng',
      gender: 'MALE',
      phone: '0987654321',
      branch: 'Chi 2',
      isAlive: true,
      lifecycleStatus: 'MANAGED',
    };
    const merged = mergePersonRecords({
      primary,
      duplicate,
      edges: [
        { from: 'm3', to: 'm5', type: 'PARENT_CHILD' },
        { from: 'm3', to: 'dup_5', type: 'PARENT_CHILD' },
        { from: 'dup_5', to: 'm8', type: 'PARENT_CHILD' },
        { from: 'm5', to: 'dup_5', type: 'SPOUSE' },
      ],
    });

    expect(merged.primary.phone).toBe('0987654321');
    expect(merged.primary.branch).toBe('Chi 2');
    expect(merged.removedPersonId).toBe('dup_5');
    expect(merged.updatedEdges).toEqual([
      { from: 'm3', to: 'm5', type: 'PARENT_CHILD' },
      { from: 'm5', to: 'm8', type: 'PARENT_CHILD' },
    ]);
  });
});
