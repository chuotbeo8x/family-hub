import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

// Ghi chú: sửa thì ghi người sửa và lên đầu, mật khẩu Wi-Fi hợp lệ.
void main() {
  test('an edited note records who changed it and moves to the top', () {
    final s = FamilyHubState.sample();
    s.addSharedNote('A', 'một', spaceOwner: 'FAMILY');
    s.addSharedNote('B', 'hai', spaceOwner: 'FAMILY');
    final a = s.notesForSpace(AppSpace.family).firstWhere((n) => n.title == 'A');
    s.setActingMember('fm3');
    s.updateSharedNote(a.copyWith(content: 'một (sửa)'));
    final list = s.notesForSpace(AppSpace.family).where((n) => !n.pinned).toList();
    expect(list.first.title, 'A');
    expect(list.first.updatedBy, s.actingDisplayName);
    expect(list.first.updatedAtIso, isNotEmpty);
    // Pinned notes stay on top.
    expect(s.notesForSpace(AppSpace.family).first.pinned || !s.notesForSpace(AppSpace.family).any((n) => n.pinned), isTrue);
  });

  test('wifi password rules', () {
    expect(wifiPasswordProblem('1234567', 'WPA'), isNotNull);
    expect(wifiPasswordProblem('12345678', 'WPA'), isNull);
    expect(wifiPasswordProblem('', 'nopass'), isNull);
    expect(wifiPasswordProblem('', 'WPA'), isNotNull);
    expect(wifiPasswordProblem('abcde', 'WEP'), isNull);
    expect(wifiPasswordProblem('abcdef', 'WEP'), isNotNull);
  });
}
