import 'package:family_hub/core/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

HubNotification _notif(
  String id, {
  required DateTime createdAt,
  bool isRead = false,
}) =>
    HubNotification(
      id: id,
      title: 'Thông báo $id',
      body: 'Nội dung $id',
      category: NotificationCategory.message,
      priority: NotificationPriority.p2Reminder,
      space: AppSpace.personal,
      timeLabel: 'Vừa xong',
      createdAtIso: createdAt.toIso8601String(),
      isRead: isRead,
    );

void main() {
  test('tự động dọn thông báo lưu cũ hơn 30 ngày, quá 100 mục và hoãn nhắc hết hạn', () async {
    final state = FamilyHubState();
    final now = DateTime.now();

    // 1 thông báo cũ 35 ngày + 105 thông báo mới trong 10 ngày qua.
    await state.dispatchLocalNotification(
      notification: _notif('old_35d', createdAt: now.subtract(const Duration(days: 35))),
      nowOverride: now,
    );
    for (var i = 0; i < 105; i++) {
      await state.dispatchLocalNotification(
        notification: _notif(
          'recent_$i',
          createdAt: now.subtract(Duration(minutes: 105 - i)),
        ),
        nowOverride: now,
      );
    }

    final saved = (state.toJson()['savedNotifications'] as List).cast<Map>();
    expect(saved.length, FamilyHubState.maxSavedNotifications);
    expect(saved.any((m) => m['id'] == 'old_35d'), isFalse);
    // 5 bản cũ nhất trong 105 bản bị cắt, bản mới nhất recent_104 được giữ.
    expect(saved.any((m) => m['id'] == 'recent_104'), isTrue);
    expect(saved.any((m) => m['id'] == 'recent_0'), isFalse);

    // Hoãn nhắc đã hết hạn tự bị dọn khi gọi pruneNotifications.
    state.snoozeNotification('recent_104', const Duration(minutes: 10));
    expect(
      (state.toJson()['snoozedNotificationUntilIso'] as Map).containsKey('recent_104'),
      isTrue,
    );
    state.pruneNotifications(nowOverride: DateTime.now().add(const Duration(hours: 2)));
    expect(
      (state.toJson()['snoozedNotificationUntilIso'] as Map).containsKey('recent_104'),
      isFalse,
    );
  });

  test('chủ động dọn: archiveNotification xoá hẳn thông báo lưu, clearRead và clearAll hoạt động đúng', () async {
    final state = FamilyHubState();
    final now = DateTime.now();

    await state.dispatchLocalNotification(
      notification: _notif('n1', createdAt: now.subtract(const Duration(minutes: 3)), isRead: true),
      nowOverride: now,
    );
    await state.dispatchLocalNotification(
      notification: _notif('n2', createdAt: now.subtract(const Duration(minutes: 2)), isRead: false),
      nowOverride: now,
    );
    await state.dispatchLocalNotification(
      notification: _notif('n3', createdAt: now.subtract(const Duration(minutes: 1)), isRead: false),
      nowOverride: now,
    );

    // Xoá 1 thông báo lưu -> mất hẳn khỏi savedNotifications và không để rác trong archivedNotificationIds.
    state.archiveNotification('n3');
    expect(
      (state.toJson()['savedNotifications'] as List).any((m) => m['id'] == 'n3'),
      isFalse,
    );
    expect(
      (state.toJson()['archivedNotificationIds'] as List).contains('n3'),
      isFalse,
    );

    // Dọn thông báo đã đọc -> xoá n1, giữ nguyên n2 chưa đọc.
    final clearedRead = state.clearReadNotifications();
    expect(clearedRead, greaterThanOrEqualTo(1));
    final afterRead = (state.toJson()['savedNotifications'] as List).cast<Map>();
    expect(afterRead.any((m) => m['id'] == 'n1'), isFalse);
    expect(afterRead.any((m) => m['id'] == 'n2'), isTrue);

    // Dọn tất cả thông báo -> sạch hoàn toàn hộp thư.
    final clearedAll = state.clearAllNotifications();
    expect(clearedAll, greaterThanOrEqualTo(1));
    expect((state.toJson()['savedNotifications'] as List), isEmpty);
    expect(state.computeInboxNotifications(), isEmpty);
  });
}
