/// Bộ khởi tạo [LocalAlarmService] theo nền tảng (native trên IO, Noop trên Web).
library;

import 'local_alarm_service.dart';
import 'local_alarm_service_web.dart'
    if (dart.library.io) 'local_alarm_service_io.dart' as platform;

/// Tạo dịch vụ chuông nhắc cục bộ phù hợp nền tảng đang chạy.
LocalAlarmService createPlatformAlarmService() =>
    platform.createPlatformAlarmServiceImpl();
