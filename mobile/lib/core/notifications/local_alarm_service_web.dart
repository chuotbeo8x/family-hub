/// Cài đặt chuông nhắc cục bộ trên nền tảng Web (không dùng plugin native).
library;

import 'local_alarm_service.dart';
import 'noop_local_alarm_service.dart';

export 'noop_local_alarm_service.dart';

/// Hàm khởi tạo nền tảng Web cho conditional import.
LocalAlarmService createPlatformAlarmServiceImpl() => NoopLocalAlarmService();
