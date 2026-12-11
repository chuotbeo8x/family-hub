/// Khoá nhập PIN ứng dụng khi nhập sai nhiều lần.
///
/// Thuần Dart, không phụ thuộc Flutter, để kiểm thử dễ.
/// - Sai 5 lần liên tiếp: khoá 30 giây.
/// - Mỗi lần sai thêm sau đó: thời gian khoá gấp đôi, tối đa 15 phút.
/// - Nhập đúng hoặc đặt PIN mới: xoá bộ đếm.
library;

class PinGuard {
  const PinGuard._();

  /// Số lần sai được phép trước khi bắt đầu khoá.
  static const int freeAttempts = 5;

  /// Thời gian khoá ở lần sai thứ [freeAttempts].
  static const Duration firstLock = Duration(seconds: 30);

  /// Thời gian khoá tối đa.
  static const Duration maxLock = Duration(minutes: 15);

  /// Thời gian khoá sau khi đã sai [failedCount] lần liên tiếp.
  static Duration lockFor(int failedCount) {
    if (failedCount < freeAttempts) return Duration.zero;
    final extra = failedCount - freeAttempts;
    // Gấp đôi mỗi lần, chặn số mũ để không tràn số.
    final factor = 1 << (extra > 10 ? 10 : extra);
    final seconds = firstLock.inSeconds * factor;
    return seconds >= maxLock.inSeconds ? maxLock : Duration(seconds: seconds);
  }

  /// Thời gian còn phải chờ tính từ [now]; `Duration.zero` khi không khoá.
  static Duration remaining(String lockedUntilIso, DateTime now) {
    if (lockedUntilIso.isEmpty) return Duration.zero;
    final until = DateTime.tryParse(lockedUntilIso);
    if (until == null) return Duration.zero;
    final left = until.difference(now);
    if (left <= Duration.zero) return Duration.zero;
    // Đồng hồ máy bị chỉnh lùi: không bắt chờ quá mức tối đa.
    return left > maxLock ? maxLock : left;
  }

  /// Mốc hết khoá (ISO 8601 UTC) sau khi sai lần thứ [failedCount] lúc [now];
  /// chuỗi rỗng khi chưa tới ngưỡng khoá.
  static String lockedUntilAfterFailure(int failedCount, DateTime now) {
    final lock = lockFor(failedCount);
    if (lock == Duration.zero) return '';
    return now.toUtc().add(lock).toIso8601String();
  }
}
