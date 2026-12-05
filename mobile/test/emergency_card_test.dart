import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/features/senior/presentation/emergency_card.dart';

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

  test('SOS button is off by default and is saved', () {
    final s = FamilyHubState.sample();
    expect(s.appSettings.showSosButton, isFalse);
    s.updateAppSettings(s.appSettings.copyWith(showSosButton: true));
    final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
    expect(back.appSettings.showSosButton, isTrue);
  });
}
