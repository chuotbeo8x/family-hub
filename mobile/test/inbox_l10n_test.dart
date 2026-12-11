import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/inbox_models.dart';
import 'package:family_hub/core/state/settings_models.dart';
import 'package:family_hub/features/inbox/presentation/notification_grouping.dart';
import 'package:family_hub/l10n/app_localizations.dart';

HubNotification note(NotificationCategory category, {String time = ''}) =>
    HubNotification(
      id: 'n_${category.name}',
      space: AppSpace.family,
      priority: NotificationPriority.p2Reminder,
      category: category,
      title: 'x',
      body: '',
      createdAtIso: '2026-12-11T08:00:00',
      timeLabel: time,
    );

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('tên nhóm và loại thông báo theo ngôn ngữ, mặc định tiếng Việt', () {
    expect(NotificationSection.urgent.titleIn(), 'Cần làm ngay');
    expect(NotificationSection.read.titleIn(en), 'Seen');
    expect(NotificationCategory.security.labelIn(), 'An toàn & Két giấy tờ');
    expect(NotificationCategory.finance.labelIn(en), 'Money');
  });

  test('dòng gộp thông báo đếm đúng ở cả hai ngôn ngữ', () {
    final meds = NotificationGroup(NotificationCategory.medicine,
        [note(NotificationCategory.medicine), note(NotificationCategory.medicine)]);
    expect(meds.titleIn(), 'Uống thuốc · 2 cữ');
    expect(meds.titleIn(en), 'Medicine · 2 doses');
    final bills = NotificationGroup(
        NotificationCategory.finance, [note(NotificationCategory.finance)]);
    expect(bills.titleIn(en), 'Money · 1');
  });

  test('nút ngắn và dòng phụ của thông báo theo ngôn ngữ', () {
    expect(NotificationActionType.markBillPaid.shortLabel, 'Đã trả');
    expect(NotificationActionType.approveClaim.shortLabelIn(en), 'Approve');
    expect(NotificationActionType.none.shortLabelIn(en), isNull);
    final n = note(NotificationCategory.task, time: '08:00');
    expect(notificationMetaLine(n), 'Gia đình · 08:00');
    expect(notificationMetaLine(n, en), 'Family · 08:00');
  });

  test('chữ Hộp thư và Tin nhắn đếm số đúng ở cả hai ngôn ngữ', () {
    expect(vi.inboxClearedRead(4), 'Đã dọn 4 thông báo đã đọc.');
    expect(en.inboxClearedRead(1), 'Cleared 1 read notification.');
    expect(en.msgReplyCount(1), '1 reply');
    expect(vi.msgReplyCount(3), '3 trả lời');
    expect(en.msgReactionVoters('Like', 2), 'Like, 2 people');
    expect(vi.msgDeleteWithReplies(2), 'Xoá tin nhắn và 2 trả lời');
    expect(vi.inboxQuietHours('22:00', '06:30'),
        'Giờ yên tĩnh 22:00–06:30, chỉ SOS đổ chuông.');
  });
}
