import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/main.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';

// Phần còn lại sau đợt rà sâu: đọc hết theo nhóm, bài viết nhiều ảnh,
// ngày quá dày trên Lịch.
void main() {
  test('read one batch of notes, then take it back', () {
    final s = FamilyHubState.sample();
    final unread = s.computeInboxNotifications().where((n) => !n.isRead).toList();
    expect(unread.length, greaterThan(1));
    final batch = unread.take(2).map((n) => n.id).toList();
    final before = s.unreadNotificationCount;
    s.markNotificationsRead(batch);
    expect(s.unreadNotificationCount, before - 2);
    final now = s.computeInboxNotifications();
    expect(now.where((n) => batch.contains(n.id)).every((n) => n.isRead), isTrue);
    s.markNotificationsUnread(batch);
    expect(s.unreadNotificationCount, before);
  });

  test('article photos: old single photo still read; many kept in order', () {
    final old = HeritageArticle.fromJson({
      'id': 'a', 'title': 'Văn khấn', 'imagePath': '/x/1.jpg',
    });
    expect(old.photos, ['/x/1.jpg']);
    const many = HeritageArticle(
      id: 'b', title: 'Sách cũ', category: 'Ký ức', author: '', summary: '', content: 'x',
      updatedAt: '', imagePath: '/p/1.jpg', imagePaths: ['/p/1.jpg', '/p/2.jpg', '/p/3.jpg'],
    );
    final back = HeritageArticle.fromJson(many.toJson());
    expect(back.photos, ['/p/1.jpg', '/p/2.jpg', '/p/3.jpg']);
    final cleared = back.copyWith(clearImage: true);
    expect(cleared.photos, isEmpty);
  });

  testWidgets('a crowded day lists 5, then "Xem thêm N mục"', (tester) async {
    final state = FamilyHubState.sample();
    final t = DateTime.now();
    final today = SolarDate(day: t.day, month: t.month, year: t.year);
    for (var i = 0; i < 8; i++) {
      state.addCustomEvent(CustomCalendarEvent(
          id: 'crowd_$i', title: 'Việc đông $i', solarDate: today, lunarLabel: ''));
    }
    final n = state.unifiedEventsForDate(DateTime(t.year, t.month, t.day)).length;
    expect(n, greaterThanOrEqualTo(8));
    await tester.pumpWidget(FamilyHubApp(initialState: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lịch'));
    await tester.pumpAndSettle();
    final more = find.text('Xem thêm ${n - 5} mục');
    await tester.scrollUntilVisible(more, 250,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
    await tester.pumpAndSettle();
    // The week list below also lists it once; the day list adds one more.
    final before = find.textContaining('Việc đông 7').evaluate().length;
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('Thu gọn'), findsOneWidget);
    expect(find.textContaining('Việc đông 7').evaluate().length, before + 1);
  });
}
