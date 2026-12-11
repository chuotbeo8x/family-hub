import '../../core/l10n/app_locale.dart';
import '../../core/state/app_state.dart';

/// Mục có cần người dùng làm hay để ý không. Ngày lễ, tiết khí do lịch tự có
/// nên không tính là "việc" (L-005).
bool isActionableCalendarItem(UnifiedCalendarItem item) =>
    item.sourceType != CalendarSourceType.holiday;

/// "2 việc, 1 sự kiện, 1 ngày giỗ" cho các mục sắp tới, bỏ ngày lễ.
/// Trả về chuỗi rỗng khi không có mục nào cần để ý.
String upcomingCountsLabel(
  Iterable<UnifiedCalendarItem> items, [
  AppLocalizations? l10n,
]) {
  final t = l10n ?? appL10n;
  var tasks = 0, events = 0, anniversaries = 0;
  for (final it in items) {
    switch (it.sourceType) {
      case CalendarSourceType.holiday:
        break;
      case CalendarSourceType.anniversary:
        anniversaries++;
      case CalendarSourceType.event:
        events++;
      default:
        tasks++;
    }
  }
  return [
    if (tasks > 0) t.todayCountTasks(tasks),
    if (events > 0) t.todayCountEvents(events),
    if (anniversaries > 0) t.todayCountAnniversaries(anniversaries),
  ].join(', ');
}

/// Câu hiện khi hôm nay không có lịch.
String emptyTodayMessage(
  Iterable<UnifiedCalendarItem> upcoming, [
  AppLocalizations? l10n,
]) {
  final t = l10n ?? appL10n;
  final counts = upcomingCountsLabel(upcoming, t);
  return counts.isEmpty
      ? t.todayEmptySchedule
      : t.todayEmptyScheduleWithUpcoming(counts);
}
