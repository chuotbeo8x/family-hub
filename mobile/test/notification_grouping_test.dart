import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/inbox_models.dart';
import 'package:family_hub/core/state/settings_models.dart';
import 'package:family_hub/features/inbox/presentation/notification_grouping.dart';

HubNotification n(
  String id, {
  NotificationPriority priority = NotificationPriority.p2Reminder,
  NotificationCategory category = NotificationCategory.finance,
  String title = 'Tiêu đề',
  bool read = false,
  NotificationActionType action = NotificationActionType.none,
}) =>
    HubNotification(
      id: id,
      space: AppSpace.family,
      priority: priority,
      category: category,
      title: title,
      body: '',
      createdAtIso: '2026-11-27T08:00:00',
      timeLabel: 'Hôm nay',
      isRead: read,
      actionType: action,
    );

void main() {
  group('Sections', () {
    test('urgent first, then upcoming, social, and read last', () {
      final sections = splitIntoSections([
        n('a', priority: NotificationPriority.p2Reminder),
        n('b', priority: NotificationPriority.p0Emergency),
        n('c', priority: NotificationPriority.p3Social),
        n('d', priority: NotificationPriority.p1Action),
        n('e', priority: NotificationPriority.p0Emergency, read: true),
      ]);
      expect(sections.keys.toList(), [
        NotificationSection.urgent,
        NotificationSection.upcoming,
        NotificationSection.social,
        NotificationSection.read,
      ]);
      expect(sections[NotificationSection.urgent]!.map((e) => e.id), ['b', 'd']);
      expect(sections[NotificationSection.read]!.map((e) => e.id), ['e']);
    });

    test('empty sections are left out', () {
      final sections =
          splitIntoSections([n('a', priority: NotificationPriority.p3Social)]);
      expect(sections.keys, [NotificationSection.social]);
    });
  });

  group('Grouping', () {
    test('two or more medicine reminders become one group in place', () {
      final entries = groupNotifications([
        n('bill', category: NotificationCategory.finance),
        n('m1', category: NotificationCategory.medicine),
        n('m2', category: NotificationCategory.medicine),
        n('m3', category: NotificationCategory.medicine),
      ]);
      expect(entries.length, 2);
      expect(entries[0], isA<SingleNotification>());
      final group = entries[1] as NotificationGroup;
      expect(group.category, NotificationCategory.medicine);
      expect(group.items.map((e) => e.id), ['m1', 'm2', 'm3']);
    });

    test('a single medicine reminder is not grouped', () {
      final entries =
          groupNotifications([n('m1', category: NotificationCategory.medicine)]);
      expect(entries.single, isA<SingleNotification>());
    });

    test('bills, anniversaries and emergencies are never grouped', () {
      final entries = groupNotifications([
        n('b1', category: NotificationCategory.finance),
        n('b2', category: NotificationCategory.finance),
        n('s1', category: NotificationCategory.security),
        n('s2', category: NotificationCategory.security),
      ]);
      expect(entries.length, 4);
      expect(entries.every((e) => e is SingleNotification), isTrue);
    });

    test('tasks are grouped too', () {
      final entries = groupNotifications([
        n('t1', category: NotificationCategory.task),
        n('t2', category: NotificationCategory.task),
      ]);
      expect((entries.single as NotificationGroup).items.length, 2);
    });
  });

  group('Short wording', () {
    test('drops repeated prefixes and turns "(08:00)" into "· 08:00"', () {
      expect(
        shortNotificationTitle(n('x',
            category: NotificationCategory.medicine,
            title: 'Nhắc uống thuốc: Thuốc Uống Sáng (08:00)')),
        'Thuốc Uống Sáng · 08:00',
      );
      expect(
        shortNotificationTitle(n('x', title: 'Hóa đơn chưa thanh toán: Internet')),
        'Internet',
      );
      expect(
        shortNotificationTitle(n('x', title: 'Việc cần làm: Thay lõi lọc nước')),
        'Thay lõi lọc nước',
      );
      expect(shortNotificationTitle(n('x', title: 'Còn 1 ngày tới Giỗ Cụ')),
          'Còn 1 ngày tới Giỗ Cụ');
    });

    test('meta line skips the time when the title already says it', () {
      final anniv = HubNotification(
        id: 'a',
        space: AppSpace.clan,
        priority: NotificationPriority.p1Action,
        category: NotificationCategory.anniversary,
        title: 'Còn 1 ngày tới Giỗ Cụ Thứ Chi',
        body: '',
        createdAtIso: '',
        timeLabel: 'Còn 1 ngày',
      );
      expect(notificationMetaLine(anniv), 'Dòng họ');
      expect(notificationMetaLine(n('b')), 'Gia đình · Hôm nay');
    });

    test('action buttons use short verbs', () {
      expect(NotificationActionType.markMedicineTaken.shortLabel, 'Đã uống');
      expect(NotificationActionType.markBillPaid.shortLabel, 'Đã trả');
      expect(NotificationActionType.completeTask.shortLabel, 'Xong');
      expect(NotificationActionType.openRsvp.shortLabel, 'Đi dự');
      expect(NotificationActionType.none.shortLabel, isNull);
    });

    test('group titles count the items', () {
      final g = NotificationGroup(NotificationCategory.medicine, [
        n('a', category: NotificationCategory.medicine),
        n('b', category: NotificationCategory.medicine),
        n('c', category: NotificationCategory.medicine),
      ]);
      expect(g.titleIn(), 'Uống thuốc · 3 cữ');
      expect(g.unreadCount, 3);
    });
  });
}
