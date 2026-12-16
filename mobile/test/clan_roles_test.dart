import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

// Cấp quyền + nhiệm vụ trong Dòng họ (DEC-002): duties grant rights,
// branch editors are limited to their branch, only admins assign roles.
void main() {
  SpaceMember clanMember(FamilyHubState s, String id) =>
      s.spaceSettings(AppSpace.clan).members.firstWhere((m) => m.id == id);

  test('treasurer only: fund yes, scholarship review no', () {
    final s = FamilyHubState.sample();
    expect(s.setClanDuty('cm2', ClanDuty.scholarship, false), isTrue);
    s.setActingMember('cm2'); // Tuấn, Biên tập chi 2 + Thủ quỹ
    expect(s.canManageFund, isTrue);
    expect(s.canEditFinance(AppSpace.clan), isTrue);
    expect(s.canReviewScholarship, isFalse);
    expect(s.hasClanDuty(ClanDuty.rites), isFalse);
    expect(s.canEditHeritage(AppSpace.clan), isFalse);
  });

  test('Ban lễ nghi và quản trị đổi được nếp giỗ, người khác thì không', () {
    final s = FamilyHubState.sample();
    s.setActingMember('cm2'); // Thủ quỹ, không ở Ban lễ nghi
    expect(s.canEditAnniversaryCustom, isFalse);
    s.setAnniversaryCustom(observe: AnniversaryObserve.both);
    expect(s.anniversaryCustom, AnniversaryCustom.standard);

    s.setActingMember('cm3'); // quản trị
    expect(s.canEditAnniversaryCustom, isTrue);
    expect(s.setClanDuty('cm2', ClanDuty.rites, true), isTrue);

    s.setActingMember('cm2');
    expect(s.canEditAnniversaryCustom, isTrue);
    s.setAnniversaryCustom(observe: AnniversaryObserve.both);
    expect(s.anniversaryCustom.observe, AnniversaryObserve.both);
    expect(s.anniversaryCustom.leapRule, AnniversaryLeapRule.regular);
  });

  test('scholarship board only: review yes, fund no', () {
    final s = FamilyHubState.sample();
    s.setClanDuty('cm2', ClanDuty.treasurer, false);
    s.setActingMember('cm2');
    expect(s.canReviewScholarship, isTrue);
    expect(s.canManageFund, isFalse);
  });

  test('branch editor edits own branch only', () {
    final s = FamilyHubState.sample();
    s.setActingMember('cm2'); // note "Chi 2"
    expect(s.myClanBranch, 'Chi 2');
    expect(s.canEditGenealogy, isTrue);
    expect(s.canEditTreePerson('m5'), isTrue); // Chi 2 (Thứ)
    expect(s.canEditTreePerson('m4'), isFalse); // Chi 1 (Trưởng)
    expect(s.canEditWholeTree, isFalse);
  });

  test('branch editor reviews tree changes of own branch only', () {
    final s = FamilyHubState.sample();
    final a = s.requestTreeChange(personId: 'm8', kind: 'edit', note: 'Sửa năm sinh')!;
    final b = s.requestTreeChange(personId: 'm2', kind: 'edit', note: 'Sửa tên')!;
    s.setActingMember('cm2');
    final ids = s.reviewableTreeChanges.map((r) => r.id).toList();
    expect(ids, contains(a.id));
    expect(ids, isNot(contains(b.id)));
    s.resolveTreeChange(b.id, approve: true);
    expect(s.pendingTreeChanges.any((r) => r.id == b.id), isTrue); // untouched
    s.setActingMember('cm3'); // admin + secretary
    expect(s.reviewableTreeChanges.map((r) => r.id), containsAll([a.id, b.id]));
  });

  test('only admins change levels or duties', () {
    final s = FamilyHubState.sample();
    s.setActingMember('cm2');
    expect(s.canAssignRoles(AppSpace.clan), isFalse);
    final cuong = clanMember(s, 'cm1');
    final hung = clanMember(s, 'cm3');
    expect(s.updateSpaceMember(AppSpace.clan, hung.copyWith(duties: ['rites'])), isFalse);
    expect(s.setClanDuty('cm2', ClanDuty.rites, true), isFalse);
    expect(clanMember(s, 'cm3').duties, ['secretary']);
    // Non-role edits still go through.
    expect(s.updateSpaceMember(AppSpace.clan, cuong.copyWith(phone: '0912000111')), isTrue);
    s.setActingMember('cm1');
    expect(s.setClanDuty('cm2', ClanDuty.rites, true), isTrue);
    expect(clanMember(s, 'cm2').hasDuty(ClanDuty.rites), isTrue);
  });

  test('family space: only admins change levels', () {
    final s = FamilyHubState.sample();
    final fam = s.spaceSettings(AppSpace.family).members;
    final nonAdmin = fam.firstWhere((m) => m.accessLevel == SpaceAccessLevel.member);
    final other = fam.firstWhere((m) => m.id != nonAdmin.id && m.accessLevel == SpaceAccessLevel.member,
        orElse: () => fam.last);
    s.setActingMember(nonAdmin.id);
    expect(s.canAssignRoles(AppSpace.family), isFalse);
    expect(
        s.updateSpaceMember(AppSpace.family, other.copyWith(accessLevel: SpaceAccessLevel.admin)), isFalse);
  });

  test('unheld duty falls back to admins', () {
    final s = FamilyHubState.sample();
    expect(s.clanDutyHolders(ClanDuty.rites), isEmpty);
    s.setActingMember('cm1');
    expect(s.hasClanDuty(ClanDuty.rites), isTrue);
    expect(s.canEditHeritage(AppSpace.clan), isTrue);
  });

  test('old "Việc phụ trách" text becomes duties; duties survive save', () {
    final old = SpaceMember.fromJson({
      'id': 'x',
      'name': 'Bác Lâm',
      'relation': 'Bác',
      'role': 'Thủ quỹ họ, thư ký gia phả',
      'accessLevel': 'member',
    });
    expect(old.dutyList, containsAll([ClanDuty.treasurer, ClanDuty.secretary]));
    final s = FamilyHubState.sample();
    s.setClanDuty('cm1', ClanDuty.rites, true);
    final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
    expect(clanMember(back, 'cm1').hasDuty(ClanDuty.rites), isTrue);
    expect(clanMember(back, 'cm2').duties, containsAll(['treasurer', 'scholarship']));
  });
}
