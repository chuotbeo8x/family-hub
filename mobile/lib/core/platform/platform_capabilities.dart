import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import '../l10n/app_locale.dart';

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

  static String get vaultWebOnlyMessage => appL10n.platformVaultPhoneOnly;

  static String get vaultWebOnlyDetail => appL10n.platformVaultWebDetail;

  static String get settingsDeviceOnlyMessage => appL10n.platformDeviceOnly;

  static String get localAlarmWebOnlyMessage => appL10n.platformAlarmPhoneOnly;

  static String get sosWebCallPrompt => appL10n.platformSosWebCall;

  static String directCallPhoneNotice(String name, String phone) {
    final cleanName = name.trim();
    final cleanPhone = phone.trim();
    if (cleanName.isEmpty) {
      return appL10n.platformCallNotice(cleanPhone);
    }
    return appL10n.platformCallNoticeNamed(cleanName, cleanPhone);
  }
}
