import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

void main() {
  test('kind is guessed from the event name', () {
    expect(invitationKindFor('Giỗ ông nội'), InvitationKind.meal);
    expect(invitationKindFor('Mừng thọ bà 80'), InvitationKind.meal);
    expect(invitationKindFor('Cơm cuối tuần'), InvitationKind.meal);
    expect(invitationKindFor('Họp họ cuối năm'), InvitationKind.meeting);
    expect(invitationKindFor('Tảo mộ'), InvitationKind.meeting);
    expect(invitationKindFor('Đi Ba Vì'), InvitationKind.other);
    expect(invitationKindFor('Đi khám cho bà'), InvitationKind.other);
  });

  test('only a meal counts tables; old saves stay meals', () {
    final s = FamilyHubState();
    final inv = s.createInvitation(
      eventKey: 'k1',
      title: 'Họp gia đình',
      eventDate: DateTime(2026, 12, 20),
      space: AppSpace.family,
      inviteeIds: const ['fm2'],
    )!;
    expect(inv.kind, InvitationKind.meeting);
    expect(inv.countsTables, isFalse);
    expect(s.invitationSummaryText(inv), isNot(contains('mâm')));

    final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
    expect(back.invitationById(inv.id)!.kind, InvitationKind.meeting);

    final old = Map<String, dynamic>.from(inv.toJson())..remove('kind');
    expect(EventInvitation.fromJson(old).kind, InvitationKind.meal);
  });
}
