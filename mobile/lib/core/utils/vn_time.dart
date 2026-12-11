import '../l10n/app_locale.dart';
import 'date_format.dart';

/// Giờ Việt Nam (UTC+7). Ngày âm, ngày giỗ, Tết luôn tính theo giờ này cho
/// mọi người trong họ, ở đâu cũng vậy (DEC-041).
const Duration vnUtcOffset = Duration(hours: 7);

/// Buổi trong ngày theo giờ trên đồng hồ.
String dayPartLabel(int hour, AppLocalizations l10n) {
  if (hour >= 5 && hour < 11) return l10n.vnTimePartMorning;
  if (hour >= 11 && hour < 13) return l10n.vnTimePartNoon;
  if (hour >= 13 && hour < 18) return l10n.vnTimePartAfternoon;
  if (hour >= 18 && hour < 22) return l10n.vnTimePartEvening;
  return l10n.vnTimePartNight;
}

/// Dòng nhỏ cho người ở nơi khác giờ Việt Nam: sáng [day] ở Việt Nam là
/// buổi nào, ngày nào ở chỗ họ. Máy đang ở giờ Việt Nam: `null`.
///
/// [deviceOffset] để test; mặc định là độ lệch giờ của máy lúc đó.
String? vnTimeLine(
  DateTime day,
  AppLocalizations l10n, {
  Duration? deviceOffset,
}) {
  // 8 giờ sáng ở Việt Nam ngày đó.
  final moment = DateTime.utc(day.year, day.month, day.day, 8)
      .subtract(vnUtcOffset);
  final offset = deviceOffset ?? moment.toLocal().timeZoneOffset;
  if (offset == vnUtcOffset) return null;
  final there = moment.add(offset);
  final vnDay = DateTime(day.year, day.month, day.day);
  return l10n.vnTimeLine(
    dayPartLabel(8, l10n),
    weekdayName(vnDay.weekday, l10n),
    formatDdMm(vnDay),
    dayPartLabel(there.hour, l10n),
    weekdayName(there.weekday, l10n),
    formatDdMm(there),
  );
}
