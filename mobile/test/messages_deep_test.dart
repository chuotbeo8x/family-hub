import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

// Tin nhắn & Lời mời: giờ tin nhắn theo ngày thật, chỉ xoá tin của mình,
// xoá tin gốc thì xoá trả lời, huỷ/sửa lời mời báo cho mọi người.
void main() {
  test('message time label follows the real date', () {
    final now = DateTime(2026, 12, 4, 10);
    FamilyMessage at(DateTime d) => FamilyMessage(
        id: 'x', channel: MessageChannelType.familyChat, senderPersonId: 'p', senderName: 'A', recipientName: 'B',
        content: 'c', createdAtIso: d.toIso8601String(), timeLabel: 'Hôm nay, 00:00');
    expect(FamilyHubState.messageTimeLabel(at(DateTime(2026, 12, 4, 9, 5)), now: now), 'Hôm nay, 09:05');
    expect(FamilyHubState.messageTimeLabel(at(DateTime(2026, 12, 3, 20, 30)), now: now), 'Hôm qua, 20:30');
    expect(FamilyHubState.messageTimeLabel(at(DateTime(2026, 11, 2, 8)), now: now), '02/11, 08:00');
    expect(FamilyHubState.messageTimeLabel(at(DateTime(2025, 11, 2, 8)), now: now), '02/11/2025');
  });

  test('only my messages can be deleted; a root takes its replies', () {
    final s = FamilyHubState.sample();
    final root = s.sendFamilyMessage(channel: MessageChannelType.familyChat, content: 'Tối nay ăn gì?')!;
    s.setActingMember('fm3');
    final reply = s.sendFamilyMessage(
        channel: MessageChannelType.familyChat, content: 'Bún chả', threadRootId: root.id)!;
    expect(s.canDeleteMessage(root), isFalse);
    expect(s.deleteFamilyMessage(root.id), isFalse);
    expect(s.messageById(root.id), isNotNull);
    expect(s.canDeleteMessage(reply), isTrue);
    s.setActingMember(null);
    expect(s.deleteFamilyMessage(root.id), isTrue);
    expect(s.messageById(reply.id), isNull);
  });

  test('cancelling an invitation tells the thread and drops the answer notice', () {
    final s = FamilyHubState.sample();
    final inv = s.createInvitation(
        eventKey: 'k1', title: 'Cơm cuối tuần', eventDate: DateTime.now().add(const Duration(days: 5)),
        space: AppSpace.family, inviteeIds: ['fm2', 'fm3'])!;
    expect(s.computeInboxNotifications().any((n) => n.id == 'notif_inv_${inv.id}'), isTrue);
    s.cancelInvitation(inv.id);
    expect(s.computeInboxNotifications().any((n) => n.id == 'notif_inv_${inv.id}'), isFalse);
    expect(s.threadReplies(inv.messageId!).any((m) => m.content.startsWith('Huỷ lời mời')), isTrue);
    s.cancelInvitation(inv.id); // twice: one notice only
    expect(s.threadReplies(inv.messageId!).where((m) => m.content.startsWith('Huỷ lời mời')).length, 1);
  });

  test('changing the deadline posts a note; going counts at least one', () {
    final s = FamilyHubState.sample();
    final inv = s.createInvitation(
        eventKey: 'k2', title: 'Giỗ ông', eventDate: DateTime.now().add(const Duration(days: 10)),
        space: AppSpace.family, inviteeIds: ['fm2'])!;
    final dl = DateTime.now().add(const Duration(days: 3));
    s.updateInvitationWithNotice(inv.copyWith(deadlineIso: DateTime(dl.year, dl.month, dl.day).toIso8601String()));
    expect(s.threadReplies(inv.messageId!).any((m) => m.content.contains('hạn trả lời mới')), isTrue);
    s.setActingMember('fm2');
    s.submitEventRsvp(eventId: inv.id, eventTitle: inv.title, space: AppSpace.family,
        status: RsvpStatus.going, adultsCount: 0, childrenCount: 0);
    expect(s.myRsvpForEvent(inv.id)!.adultsCount, 1);
  });

  test('no direct chat with myself', () {
    final s = FamilyHubState.sample();
    expect(s.sendFamilyMessage(channel: MessageChannelType.direct, content: 'hi',
        directPeerId: s.currentActorPersonId), isNull);
  });
}
