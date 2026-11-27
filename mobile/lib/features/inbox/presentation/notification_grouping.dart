import 'package:flutter/material.dart';

import '../../../core/state/inbox_models.dart';
import '../../../core/state/settings_models.dart';
import '../../../core/theme/app_theme.dart';

/// Sections of the notification list, in display order.
enum NotificationSection { urgent, upcoming, social, read }

extension NotificationSectionX on NotificationSection {
  String get title => switch (this) {
        NotificationSection.urgent => 'Cần làm ngay',
        NotificationSection.upcoming => 'Sắp tới',
        NotificationSection.social => 'Gắn kết',
        NotificationSection.read => 'Đã xem',
      };
}

NotificationSection sectionOf(HubNotification item) {
  if (item.isRead) return NotificationSection.read;
  return switch (item.priority) {
    NotificationPriority.p0Emergency ||
    NotificationPriority.p1Action =>
      NotificationSection.urgent,
    NotificationPriority.p2Reminder => NotificationSection.upcoming,
    NotificationPriority.p3Social => NotificationSection.social,
  };
}

/// Splits [items] into sections (urgent first, read last), keeping the order
/// inside each section. Empty sections are left out.
Map<NotificationSection, List<HubNotification>> splitIntoSections(
  List<HubNotification> items,
) {
  final result = <NotificationSection, List<HubNotification>>{};
  for (final section in NotificationSection.values) {
    final inSection = items.where((i) => sectionOf(i) == section).toList();
    if (inSection.isNotEmpty) result[section] = inSection;
  }
  return result;
}

/// One line in a section: a single notification or a group of the same kind.
sealed class NotificationEntry {
  const NotificationEntry();
}

class SingleNotification extends NotificationEntry {
  final HubNotification item;
  const SingleNotification(this.item);
}

class NotificationGroup extends NotificationEntry {
  final NotificationCategory category;
  final List<HubNotification> items;
  const NotificationGroup(this.category, this.items);

  String get title => switch (category) {
        NotificationCategory.medicine => 'Uống thuốc · ${items.length} cữ',
        NotificationCategory.task => 'Việc nhà · ${items.length} việc',
        _ => '${category.label} · ${items.length}',
      };

  int get unreadCount => items.where((i) => !i.isRead).length;
}

/// Kinds that pile up during a day and read better as one expandable line.
const groupableCategories = {
  NotificationCategory.medicine,
  NotificationCategory.task,
};

/// Groups 2+ notifications of a groupable kind into one entry, placed where
/// the first of them appeared. Everything else stays a single line.
List<NotificationEntry> groupNotifications(List<HubNotification> items) {
  final counts = <NotificationCategory, int>{};
  for (final i in items) {
    counts[i.category] = (counts[i.category] ?? 0) + 1;
  }
  final entries = <NotificationEntry>[];
  final placed = <NotificationCategory>{};
  for (final i in items) {
    final groupable =
        groupableCategories.contains(i.category) && (counts[i.category]! >= 2);
    if (!groupable) {
      entries.add(SingleNotification(i));
      continue;
    }
    if (placed.add(i.category)) {
      entries.add(NotificationGroup(
        i.category,
        items.where((x) => x.category == i.category).toList(),
      ));
    }
  }
  return entries;
}

const _titlePrefixes = [
  'Nhắc uống thuốc: ',
  'Hóa đơn chưa thanh toán: ',
  'Việc cần làm: ',
];

/// Title without the prefix that repeats the kind of notification (the icon
/// and section already say it); a trailing "(08:00)" becomes "· 08:00".
String shortNotificationTitle(HubNotification item) {
  var t = item.title;
  for (final p in _titlePrefixes) {
    if (t.startsWith(p)) {
      t = t.substring(p.length);
      break;
    }
  }
  final time = RegExp(r'\s*\((\d{1,2}:\d{2})\)$').firstMatch(t);
  if (time != null) t = '${t.substring(0, time.start)} · ${time.group(1)}';
  return t;
}

/// Small grey line under a notification: space, then time — the time is
/// left out when the title already says it (e.g. "Còn 1 ngày tới Giỗ…").
String notificationMetaLine(HubNotification item) {
  final time = item.timeLabel.trim();
  final title = item.title.toLowerCase();
  if (time.isEmpty || title.contains(time.toLowerCase())) {
    return item.space.shortLabel;
  }
  return '${item.space.shortLabel} · $time';
}

extension NotificationActionShortLabel on NotificationActionType {
  /// Short verb for the button on a notification line.
  String? get shortLabel => switch (this) {
        NotificationActionType.markMedicineTaken => 'Đã uống',
        NotificationActionType.markBillPaid => 'Đã trả',
        NotificationActionType.completeTask => 'Xong',
        NotificationActionType.openRsvp => 'Đi dự',
        NotificationActionType.approveClaim => 'Duyệt',
        NotificationActionType.cancelBreakGlass => 'Thu hồi',
        NotificationActionType.callPerson => 'Gọi',
        NotificationActionType.openMessages => 'Xem',
        NotificationActionType.none => null,
      };
}

/// Icon and colour per kind of notification (the colour carries the kind;
/// urgency is shown by the section, not by tinting every card).
(IconData, Color) notificationVisual(NotificationCategory category) =>
    switch (category) {
      NotificationCategory.medicine => (
          Icons.medication_rounded,
          AppTheme.loveRose
        ),
      NotificationCategory.anniversary => (
          Icons.local_fire_department_rounded,
          AppTheme.primaryAmber
        ),
      NotificationCategory.finance => (
          Icons.receipt_long_rounded,
          AppTheme.accentSky
        ),
      NotificationCategory.task => (Icons.task_alt_rounded, AppTheme.accentTeal),
      NotificationCategory.care => (Icons.favorite_rounded, AppTheme.loveRose),
      NotificationCategory.approval => (
          Icons.verified_user_rounded,
          AppTheme.accentIndigo
        ),
      NotificationCategory.security => (
          Icons.shield_rounded,
          AppTheme.loveRose
        ),
      NotificationCategory.message => (
          Icons.chat_bubble_rounded,
          AppTheme.accentIndigo
        ),
    };
