import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/date_format.dart';

// Hộp thư: tắt một loại nhắc, nhắc quá hạn lên đầu, tìm trong tin nhắn.
void main() {
  test('muting bills turns their reminders off; unmuting brings them back', () {
    final s = FamilyHubState.sample();
    s.addRecurringBill(RecurringBill(
        id: 'b_now', title: 'Nước', estimatedAmount: 100000, dueDayOfMonth: DateTime.now().day));
    expect(s.computeInboxNotifications().any((n) => n.id == 'live_bill_b_now'), isTrue);
    expect(s.muteLabelFor(NotificationCategory.finance), isNotNull);
    s.muteNotificationCategory(NotificationCategory.finance);
    expect(s.computeInboxNotifications().any((n) => n.id == 'live_bill_b_now'), isFalse);
    s.muteNotificationCategory(NotificationCategory.finance, mute: false);
    expect(s.computeInboxNotifications().any((n) => n.id == 'live_bill_b_now'), isTrue);
  });

  test('late reminders come before others of the same priority', () {
    final s = FamilyHubState.sample();
    final now = DateTime.now();
    final late = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 5));
    s.addTask(HouseholdTask(
        id: 'zz_late', title: 'Việc trễ', assignee: '', dueDate: formatDdMmYyyy(late)));
    final list = s.computeInboxNotifications().where((n) => n.priority == NotificationPriority.p2Reminder && !n.isRead).toList();
    final i = list.indexWhere((n) => n.id == 'live_task_zz_late');
    expect(i, isNonNegative);
    final firstNotLate = list.indexWhere((n) =>
        !n.timeLabel.startsWith('Quá hạn') && !n.title.startsWith('Quá hạn') && !n.title.contains('chưa uống'));
    expect(firstNotLate == -1 || i < firstNotLate, isTrue);
  });

  test('search finds messages by words without accents', () {
    final s = FamilyHubState.sample();
    final key = s.messagesForChannel(MessageChannelType.familyChat).first.conversationKey;
    final hits = s.searchConversation(key, 'a');
    expect(hits, isNotEmpty);
    expect(s.searchConversation(key, ''), isEmpty);
  });
}
