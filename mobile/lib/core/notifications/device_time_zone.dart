import 'package:timezone/timezone.dart' as tz;

/// Múi giờ dùng để đặt nhắc trên máy (DEC-041): nhắc có giờ kêu theo giờ nơi
/// máy đang ở, không cố định giờ Việt Nam.
///
/// Dart không cho biết tên múi giờ của máy, chỉ biết độ lệch. Nên chọn một
/// múi giờ có cùng độ lệch vào tháng 1 và tháng 7 (để giờ mùa hè đổi đúng
/// lúc), ưu tiên giờ Việt Nam, rồi múi có cùng tên viết tắt với máy.
const String vnTimeZoneName = 'Asia/Ho_Chi_Minh';

String pickDeviceTimeZoneName({
  required Iterable<tz.Location> locations,
  required int year,
  required Duration januaryOffset,
  required Duration julyOffset,
  String? abbreviation,
}) {
  final jan = DateTime.utc(year, 1, 15).millisecondsSinceEpoch;
  final jul = DateTime.utc(year, 7, 15).millisecondsSinceEpoch;
  bool fits(tz.Location l) =>
      l.timeZone(jan).offset == januaryOffset.inMilliseconds &&
      l.timeZone(jul).offset == julyOffset.inMilliseconds;

  final matches = [
    for (final l in locations)
      if (fits(l)) l
  ]..sort((a, b) => a.name.compareTo(b.name));
  if (matches.isEmpty) return vnTimeZoneName;
  for (final l in matches) {
    if (l.name == vnTimeZoneName) return l.name;
  }
  // Tên vùng thật (Châu lục/Thành phố) trước tên kỹ thuật như Etc/GMT+5.
  final real = [
    for (final l in matches)
      if (l.name.contains('/') && !l.name.startsWith('Etc/')) l
  ];
  final pool = real.isEmpty ? matches : real;
  final abbr = abbreviation?.trim() ?? '';
  if (abbr.isNotEmpty) {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final l in pool) {
      if (l.timeZone(now).abbreviation == abbr) return l.name;
    }
  }
  return pool.first.name;
}

/// Múi giờ của máy lúc này.
String deviceTimeZoneName() {
  final now = DateTime.now();
  return pickDeviceTimeZoneName(
    locations: tz.timeZoneDatabase.locations.values,
    year: now.year,
    januaryOffset: DateTime(now.year, 1, 15).timeZoneOffset,
    julyOffset: DateTime(now.year, 7, 15).timeZoneOffset,
    abbreviation: now.timeZoneName,
  );
}
