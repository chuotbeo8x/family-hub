import 'package:flutter/material.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/state/inbox_models.dart';
import '../../../core/state/settings_models.dart';
import '../../../core/theme/app_theme.dart';

/// Sections of the notification list, in display order.
enum NotificationSection { urgent, upcoming, social, read }

extension NotificationSectionX on NotificationSection {
  String titleIn([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    return switch (this) {
      NotificationSection.urgent => t.notifSectionUrgent,
      NotificationSection.upcoming => t.notifSectionUpcoming,
      NotificationSection.social => t.notifSectionSocial,
      NotificationSection.read => t.notifSectionRead,
    };
  }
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

  String titleIn([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    return switch (category) {
      NotificationCategory.medicine => t.notifGroupMedicine(items.length),
      NotificationCategory.task => t.notifGroupTask(items.length),
      _ => '${category.labelIn(t)} · ${items.length}',
    };
  }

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
  'Nhắc uống thuốc: ', // l10n-ignore: reads saved titles
  'Hóa đơn chưa thanh toán: ', // l10n-ignore: reads saved titles
  'Việc cần làm: ', // l10n-ignore: reads saved titles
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
String notificationMetaLine(HubNotification item, [AppLocalizations? l10n]) {
  final time = item.timeLabel.trim();
  final title = item.title.toLowerCase();
  final space = item.space.labelIn(l10n);
  if (time.isEmpty || title.contains(time.toLowerCase())) {
    return space;
  }
  return '$space · $time';
}

extension NotificationActionShortLabel on NotificationActionType {
  /// Short verb for the button on a notification line, in the default
  /// language. Screens use [shortLabelIn] with `context.l10n`.
  String? get shortLabel => shortLabelIn();

  String? shortLabelIn([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    return switch (this) {
      NotificationActionType.markMedicineTaken => t.commonMarkTaken,
      NotificationActionType.markBillPaid => t.notifActionPaid,
      NotificationActionType.completeTask => t.commonDone,
      NotificationActionType.openRsvp => t.notifActionRsvp,
      NotificationActionType.approveClaim => t.commonApprove,
      NotificationActionType.cancelBreakGlass => t.commonRevoke,
      NotificationActionType.callPerson => t.commonCall,
      NotificationActionType.openMessages => t.commonView,
      NotificationActionType.none => null,
    };
  }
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
