import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

/// Ranh giới tính năng theo nền tảng (Mobile native vs Trình duyệt Web).
///
/// Tệp thuần Dart, không nhập `dart:io` để biên dịch sạch trên Web.
class PlatformCapabilities {
  PlatformCapabilities._();

  /// Cho phép kiểm thử widget/unit test giả lập chế độ Web ngay trên Linux VM.
  /// Nhớ đặt lại `null` trong `tearDown`.
  @visibleForTesting
  static bool? debugOverrideIsWeb;

  /// Đang chạy trên trình duyệt Web (hoặc giả lập Web trong test).
  static bool get isWeb => debugOverrideIsWeb ?? kIsWeb;

  /// Lựa chọn A đã chốt: Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn.
  static bool get canAccessVault => !isWeb;

  /// Gọi điện thoại trực tiếp (`tel:`) / gửi SMS (`sms:`) từ ứng dụng.
  static bool get canCallPhoneDirect => !isWeb;

  /// Xác thực vân tay / khuôn mặt của thiết bị di động (`local_auth`).
  static bool get canUseBiometrics => !isWeb;

  /// Lập lịch chuông báo thức cục bộ trên thiết bị (`flutter_local_notifications`).
  static bool get canScheduleLocalAlarms => !isWeb;

  static const String vaultWebOnlyMessage =
      'Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn';

  static const String vaultWebOnlyDetail =
      'Để tránh rủi ro lộ giấy tờ trên máy tính dùng chung, Két giấy tờ và đồng bộ Két không mở trên trình duyệt Web.';

  static const String settingsDeviceOnlyMessage =
      'Nhắc giờ trên máy và mở khoá vân tay chỉ dùng trên điện thoại.';

  static const String localAlarmWebOnlyMessage =
      'Chuông nhắc giờ trên máy chỉ dùng trên điện thoại.';

  static const String sosWebCallPrompt =
      'Gọi 115 hoặc số người thân trực tiếp bằng điện thoại.';

  static String directCallPhoneNotice(String name, String phone) {
    final cleanName = name.trim();
    final cleanPhone = phone.trim();
    if (cleanName.isEmpty) {
      return 'Số điện thoại: $cleanPhone. Gọi trực tiếp bằng điện thoại.';
    }
    return 'Số điện thoại $cleanName: $cleanPhone. Gọi trực tiếp bằng điện thoại.';
  }
}
