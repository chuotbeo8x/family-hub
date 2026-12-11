import 'date_format.dart';

/// Cho phép test chụp ảnh hoặc kiểm thử UI cố định đồng hồ theo giờ định sẵn.
DateTime Function()? hubNowOverride;

/// Thời điểm hiện tại của giao diện, ưu tiên [hubNowOverride] khi đang chạy test cố định giờ.
DateTime hubNow() => hubNowOverride?.call() ?? DateTime.now();

/// Hôm nay lúc 00:00 theo [hubNow].
DateTime hubToday() => dateOnly(hubNow());

/// Ngày giỗ, ngày âm và giờ nhắc của Gia Ký tính theo giờ Việt Nam (UTC+7).
/// Đúng khi máy đang đặt múi giờ khác, để app nói rõ điều đó.
bool isOutsideVietnamTime([Duration? offset]) =>
    (offset ?? hubNow().timeZoneOffset) != const Duration(hours: 7);
