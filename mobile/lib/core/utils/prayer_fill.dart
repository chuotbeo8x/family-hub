import 'lunar_calendar.dart';

// DEC-015: fill a sample prayer with today's context.

const prayerPlaceholders = [
  'Ngày Âm lịch hôm nay',
  'Năm Can Chi',
  'Họ tên gia chủ',
  'Địa chỉ nhà',
];

/// "ngày mùng 5 tháng 10" / "ngày 20 tháng 10 nhuận".
String lunarDayPhrase(LunarDate l) {
  final day = l.day <= 10 ? 'mùng ${l.day}' : '${l.day}';
  return 'ngày $day tháng ${l.month}${l.leap ? ' nhuận' : ''}';
}

/// Values for the placeholders; empty when unknown.
Map<String, String> prayerValues({
  required DateTime now,
  required String householder,
  required String address,
}) {
  final lunar =
      VietnameseLunarCalendar.solarToLunar(SolarDate.fromDateTime(now));
  return {
    'Ngày Âm lịch hôm nay': lunarDayPhrase(lunar),
    'Năm Can Chi': VietnameseLunarCalendar.getCanChiYear(lunar.year),
    'Họ tên gia chủ': householder.trim(),
    'Địa chỉ nhà': address.trim(),
  };
}

/// Splits [content] into plain text and filled placeholders. A placeholder
/// with no value keeps its name and is marked [missing] so the reader can
/// say it aloud.
List<({String text, bool filled, bool missing})> fillPrayer(
  String content,
  Map<String, String> values,
) {
  final out = <({String text, bool filled, bool missing})>[];
  final re = RegExp(r'\{([^{}]+)\}');
  var last = 0;
  for (final m in re.allMatches(content)) {
    if (m.start > last) {
      out.add((text: content.substring(last, m.start), filled: false, missing: false));
    }
    final key = m.group(1)!.trim();
    final match = values.keys.firstWhere(
      (k) => k.toLowerCase() == key.toLowerCase(),
      orElse: () => '',
    );
    if (match.isEmpty) {
      out.add((text: m.group(0)!, filled: false, missing: false));
    } else if ((values[match] ?? '').isEmpty) {
      out.add((text: '(${match.toLowerCase()})', filled: false, missing: true));
    } else {
      out.add((text: values[match]!, filled: true, missing: false));
    }
    last = m.end;
  }
  if (last < content.length) {
    out.add((text: content.substring(last), filled: false, missing: false));
  }
  return out;
}

bool hasPrayerPlaceholders(String content) =>
    prayerPlaceholders.any((p) => content.contains('{$p}'));
