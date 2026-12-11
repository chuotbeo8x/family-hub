/// Ngày tháng kiểu dd/mm/yyyy dùng chung cho cả app.
///
/// Ngày lưu trên bản ghi (hạn, ngày khám, ngày chi...) đều theo dạng
/// `dd/mm/yyyy`, nên mọi chỗ ghi, đọc và so ngày đi qua các hàm ở đây
/// thay vì tự ghép chuỗi.
library;

/// Same day at 00:00 local time, for comparing or counting days.
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Whole calendar days from [from] to [to] (negative when [to] is earlier),
/// counted by date alone so a summer-time change never makes it 1 short.
int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

/// `7` → `07`.
String twoDigits(int n) => n.toString().padLeft(2, '0');

/// `03/12/2026`.
String formatDdMmYyyy(DateTime d) =>
    '${twoDigits(d.day)}/${twoDigits(d.month)}/${d.year}';

/// `03/12`.
String formatDdMm(DateTime d) => '${twoDigits(d.day)}/${twoDigits(d.month)}';

/// `21:05`. Nhận giờ và phút riêng để dùng được cho cả `DateTime` lẫn
/// `TimeOfDay`.
String formatHhMm(int hour, int minute) =>
    '${twoDigits(hour)}:${twoDigits(minute)}';

/// Đọc giờ phút dạng `H:mm` hoặc `HH:mm` (`07:30`). Trống, sai dạng hoặc
/// ngoài khoảng thì `null`.
({int hour, int minute})? parseHhMm(String? raw) {
  final match = RegExp(r'^\s*(\d{1,2}):(\d{2})\s*$').firstMatch(raw ?? '');
  if (match == null) return null;
  final hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2)!);
  if (hour > 23 || minute > 59) return null;
  return (hour: hour, minute: minute);
}

/// Đọc `d/m/yyyy` hoặc `dd/mm/yyyy` ở bất kỳ đâu trong chuỗi.
/// Trả `null` khi không có ngày hoặc ngày, tháng ngoài khoảng.
DateTime? parseDdMmYyyy(String raw) {
  final match = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(raw);
  if (match == null) return null;
  final d = int.tryParse(match.group(1)!);
  final m = int.tryParse(match.group(2)!);
  final y = int.tryParse(match.group(3)!);
  if (d == null || m == null || y == null) return null;
  if (m < 1 || m > 12 || d < 1 || d > 31) return null;
  return DateTime(y, m, d);
}

/// Cùng ngày, bỏ qua giờ.
bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Năm sinh từ `dd/mm/yyyy` hoặc chỉ `yyyy`: lấy phần sau dấu `/` cuối,
/// chỉ nhận đúng bốn chữ số. Trả `null` khi trống hoặc không phải năm.
int? birthYearOf(String? raw) {
  final lastPart = (raw ?? '').trim().split('/').last.trim();
  if (!RegExp(r'^\d{4}$').hasMatch(lastPart)) return null;
  return int.tryParse(lastPart);
}
