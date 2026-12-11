import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/features/senior/presentation/emergency_card.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  test('card shows what is filled in and hides what the owner turned off', () {
    final s = FamilyHubState.sample();
    s.updateUserProfile(s.userProfile.copyWith(
      bloodType: 'O+',
      medicalNotes: 'Dị ứng penicillin',
      homeAddress: 'Số 12 ngõ 5',
    ));
    var labels = emergencyCardLines(s).map((l) => l.label).toList();
    expect(labels, containsAll(['Họ tên', 'Nhóm máu', 'Bệnh, dị ứng', 'Báo cho', 'Địa chỉ nhà']));
    s.updateAppSettings(s.appSettings.copyWith(cardShowMedical: false, cardShowAddress: false));
    labels = emergencyCardLines(s).map((l) => l.label).toList();
    expect(labels, isNot(contains('Nhóm máu')));
    expect(labels, isNot(contains('Địa chỉ nhà')));
    expect(labels, contains('Báo cho'));
  });

  test('nhãn thẻ khẩn cấp theo ngôn ngữ truyền vào', () {
    final s = FamilyHubState.sample();
    s.updateUserProfile(s.userProfile.copyWith(bloodType: 'O+'));
    final en = lookupAppLocalizations(const Locale('en'));
    final labels = emergencyCardLines(s, l10n: en).map((l) => l.label).toList();
    expect(labels, containsAll(['Full name', 'Blood type']));
    expect(labels, isNot(contains('Nhóm máu')));
  });

  test('SOS button is off by default and is saved', () {
    final s = FamilyHubState.sample();
    expect(s.appSettings.showSosButton, isFalse);
    s.updateAppSettings(s.appSettings.copyWith(showSosButton: true));
    final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
    expect(back.appSettings.showSosButton, isTrue);
  });

  test(
      'T7-M1: emergencyCardLines luôn lấy thuốc theo hồ sơ gia đình dù đang ở tab Dòng họ',
      () async {
    final s = FamilyHubState()
      ..completeOnboardingCreateNew(
        fullName: 'Ông Nội',
        familyName: 'Nhà Nội',
      );
    addTearDown(s.dispose);
    final famPid = s.myPersonId;
    s.bindCloudIdentity(
      uid: 'u1',
      personId: famPid,
      level: SpaceAccessLevel.admin,
      familyId: 'f_1',
    );
    s.bindCloudClan(
      uid: 'u1',
      clanId: 'c_1',
      personId: 'p_clan_khac',
      level: SpaceAccessLevel.member,
    );
    s.setSpace(AppSpace.clan);
    await s.addMedicineDose(
      title: 'Amlodipine',
      timeLabel: '07:00',
      dosage: '5mg',
      memberName: 'Tên khác trên đơn',
      memberIds: [famPid],
    );
    s.updateAppSettings(s.appSettings.copyWith(cardShowMedicines: true));

    final lines = emergencyCardLines(s);
    expect(lines.any((l) => l.label == 'Thuốc đang dùng'), isTrue);
    expect(
      lines.firstWhere((l) => l.label == 'Thuốc đang dùng').value,
      contains('Amlodipine'),
    );
  });
}
