import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/widgets/qr_scan_screen.dart';

void main() {
  test('a new account starts empty, with only what the user typed', () {
    final s = FamilyHubState();
    s.completeOnboardingCreateNew(fullName: 'Lê Văn Nam', familyName: 'Nhà Nam');
    // No sample records anywhere.
    expect(s.expenses, isEmpty);
    expect(s.tasks, isEmpty);
    expect(s.shoppingList, isEmpty);
    expect(s.vaultDocs, isEmpty);
    expect(s.heritageArticles, isEmpty);
    expect(s.medicalVisits, isEmpty);
    expect(s.dishes, isEmpty);
    expect(s.appliances, isEmpty);
    expect(s.classSchedules, isEmpty);
    expect(s.fundCampaigns, isEmpty);
    expect(s.dietTags, isEmpty);
    expect(s.vitalPeople, isEmpty);
    expect(s.fundAccount.isSet, isFalse);
    expect(s.tonightDinner, '');
    // Profile holds only the name; nothing borrowed from the sample person.
    final p = s.userProfile;
    expect(p.fullName, 'Lê Văn Nam');
    expect(p.email, '');
    expect(p.bloodType, '');
    expect(p.medicalNotes, '');
    expect(p.birthDate, '');
    expect(p.emergencyContactName, '');
    expect(p.breakGlassDelegateName, '');
    expect(p.sosContacts, isEmpty);
    expect(p.homeAddress, '');
  });

  test('invite QR carries the code and reads back', () {
    final s = FamilyHubState();
    final inv = s.createSpaceInvite(space: AppSpace.family);
    final payload = inviteQrPayload(inv.code);
    expect(inviteCodeFromQr(payload), inv.code.toUpperCase());
    expect(s.findInviteByCode(inviteCodeFromQr(payload)!), isNotNull);
    expect(inviteCodeFromQr('fh-ab12cd'), 'FH-AB12CD');
    expect(inviteCodeFromQr('https://example.com'), isNull);
  });
}
