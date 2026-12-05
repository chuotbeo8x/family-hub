import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/widgets/qr_scan_screen.dart';

class _RecordingAlarmService extends MockLocalAlarmService {
  final List<int> scheduledIds = [];

  @override
  Future<void> scheduleMedicineReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
  }) {
    scheduledIds.add(id);
    return super.scheduleMedicineReminder(
      id: id,
      title: title,
      body: body,
      time: time,
    );
  }

  @override
  Future<void> scheduleOneShotReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool isEmergency = false,
  }) {
    scheduledIds.add(id);
    return super.scheduleOneShotReminder(
      id: id,
      title: title,
      body: body,
      time: time,
      isEmergency: isEmergency,
    );
  }
}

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

  test('FamilyHubState() mới khởi tạo trống hoàn toàn và không đặt nhắc nào',
      () async {
    final alarms = _RecordingAlarmService();
    final s = FamilyHubState(alarmService: alarms);
    await Future<void>.delayed(Duration.zero);

    expect(s.expenses, isEmpty);
    expect(s.tasks, isEmpty);
    expect(s.medicineDoses, isEmpty);
    expect(s.vaultDocs, isEmpty);
    expect(s.genealogy.members, isEmpty);
    expect(s.genealogy.history, isEmpty);
    expect(s.allPersons, isEmpty);
    expect(s.spaceSettings(AppSpace.family).members, isEmpty);
    expect(s.spaceSettings(AppSpace.clan).members, isEmpty);

    expect(s.needsOnboarding, isTrue);
    expect(s.isExploreMode, isFalse);
    expect(s.hasClan, isFalse);
    expect(s.appSettings.vaultPin, '');
    expect(s.appSettings.vaultPinInitialized, isFalse);
    expect(s.needsInitialPinSetup, isTrue);

    expect(alarms.scheduledIds, isEmpty);
    expect(await alarms.getActiveAlarms(), isEmpty);
  });

  test('sau completeOnboardingCreateNew không còn sót 6 giá trị mẫu', () {
    void expectClean(FamilyHubState s) {
      s.completeOnboardingCreateNew(
        fullName: 'Lê Văn Nam',
        familyName: 'Nhà Nam',
      );
      expect(s.authAccount.email, '');
      expect(s.userProfile.email, '');
      expect(s.emergencyGrant.grantedToName, '');
      expect(s.emergencyGrant.active, isFalse);
      final clan = s.spaceSettings(AppSpace.clan);
      expect(clan.clanHometown, '');
      expect(clan.clanHeadName, '');
      expect(clan.clanBranch, '');
      expect(clan.genealogyBookPreface, '');
      for (final sp in AppSpace.values) {
        expect(s.spaceSettings(sp).monthlyBudget, 0, reason: sp.name);
      }
      expect(s.genealogy.history, isEmpty);
      expect(s.appSettings.vaultPin, '');
      expect(s.needsInitialPinSetup, isTrue);
    }

    expectClean(FamilyHubState());

    final sampled = FamilyHubState.sample();
    final m4 = sampled.genealogy.findMember('m4')!;
    sampled.genealogy.updateMember(m4.copyWith(biography: 'Sửa thử'));
    expect(sampled.genealogy.history, isNotEmpty);
    expectClean(sampled);
  });
}
