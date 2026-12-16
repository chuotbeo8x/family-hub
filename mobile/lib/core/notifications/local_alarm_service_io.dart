/// Cài đặt thông báo & chuông nhắc cục bộ trên Android / iOS.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'device_time_zone_io.dart';

import '../l10n/app_locale.dart';
import 'local_alarm_service.dart';

/// Real Android/iOS Local Notification & Alarm scheduler using flutter_local_notifications
/// with 3 dedicated channels: Emergency (MAX), Reminders (HIGH), Messages (HIGH).
class NativeLocalAlarmService implements LocalAlarmService {
  static const String defaultAndroidNotificationIcon = 'ic_stat_giaky';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final Map<int, ScheduledAlarm> _tracked = {};
  bool _initialized = false;
  void Function(String? payload)? _onNotificationTap;

  static AndroidNotificationChannel get _emergencyChannel =>
      AndroidNotificationChannel(
    'family_hub_emergency',
    appL10n.notifChannelEmergency,
    description: appL10n.notifChannelEmergencyDesc,
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  static AndroidNotificationChannel get _reminderChannel =>
      AndroidNotificationChannel(
    'family_hub_reminders',
    appL10n.notifChannelReminders,
    description: appL10n.notifChannelRemindersDesc,
    importance: Importance.high,
    playSound: true,
    enableVibration: true,
  );

  static AndroidNotificationChannel get _messageChannel =>
      AndroidNotificationChannel(
    'family_hub_messages',
    appL10n.notifChannelMessages,
    description: appL10n.notifChannelMessagesDesc,
    importance: Importance.high,
    playSound: true,
  );

  static const DarwinNotificationDetails _emergencyIosDetails =
      DarwinNotificationDetails(
    presentAlert: true,
    presentBanner: true,
    presentList: true,
    presentSound: true,
    presentBadge: true,
    interruptionLevel: InterruptionLevel.timeSensitive,
  );

  static const DarwinNotificationDetails _reminderIosDetails =
      DarwinNotificationDetails(
    presentAlert: true,
    presentBanner: true,
    presentList: true,
    presentSound: true,
    presentBadge: true,
  );

  static const DarwinNotificationDetails _messageIosDetails =
      DarwinNotificationDetails(
    presentAlert: true,
    presentBanner: true,
    presentList: true,
    presentSound: true,
    presentBadge: true,
  );

  static AndroidNotificationDetails get _emergencyDetails =>
      AndroidNotificationDetails(
    'family_hub_emergency',
    appL10n.notifChannelEmergency,
    channelDescription: appL10n.notifChannelEmergencyDesc,
    importance: Importance.max,
    priority: Priority.max,
    playSound: true,
    enableVibration: true,
  );

  static AndroidNotificationDetails get _reminderDetails =>
      AndroidNotificationDetails(
    'family_hub_reminders',
    appL10n.notifChannelReminders,
    channelDescription: appL10n.notifChannelRemindersDesc,
    importance: Importance.high,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
  );

  static AndroidNotificationDetails get _messageDetails =>
      AndroidNotificationDetails(
    'family_hub_messages',
    appL10n.notifChannelMessages,
    channelDescription: appL10n.notifChannelMessagesDesc,
    importance: Importance.high,
    priority: Priority.high,
    playSound: true,
  );

  @override
  Future<void> initialize({
    void Function(String? payload)? onNotificationTap,
  }) async {
    if (onNotificationTap != null) {
      _onNotificationTap = onNotificationTap;
    }
    if (_initialized) return;
    try {
      tz_data.initializeTimeZones();
      _applyDeviceTimeZone();
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      Future<void> initWithIcon(String androidIcon) {
        return _plugin.initialize(
          settings: InitializationSettings(
            android: AndroidInitializationSettings(androidIcon),
            iOS: iosInit,
          ),
          onDidReceiveNotificationResponse: (response) {
            _onNotificationTap?.call(response.payload);
          },
        );
      }

      try {
        await initWithIcon(defaultAndroidNotificationIcon);
      } catch (e) {
        debugPrint(
            'NativeLocalAlarmService icon init failed ($defaultAndroidNotificationIcon): $e');
        await initWithIcon('@mipmap/ic_launcher');
      }
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        await android.createNotificationChannel(_emergencyChannel);
        await android.createNotificationChannel(_reminderChannel);
        await android.createNotificationChannel(_messageChannel);
      }
      _initialized = true;
    } catch (e) {
      // Gracefully fall back to tracked map in headless environments
      debugPrint('NativeLocalAlarmService initialize skipped: $e');
    }
  }

  /// Nhắc có giờ kêu theo giờ nơi máy đang ở (DEC-041). Không đọc được
  /// múi giờ thì giữ giờ Việt Nam như trước.
  String _applyDeviceTimeZone() {
    var name = vnTimeZoneName;
    try {
      name = deviceTimeZoneName();
    } catch (_) {}
    try {
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      name = vnTimeZoneName;
      tz.setLocalLocation(tz.getLocation(name));
    }
    return name;
  }

  @override
  Future<String?> refreshTimeZone() async {
    try {
      await initialize();
      if (!_initialized) return null;
      return _applyDeviceTimeZone();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> hasNotificationPermission() async {
    try {
      await initialize();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        return await android.areNotificationsEnabled() ?? false;
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        final perms = await ios.checkPermissions();
        return perms?.isEnabled ?? false;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestNotificationPermission() async {
    try {
      await initialize();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        return await android.requestNotificationsPermission() ?? false;
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        return await ios.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<AndroidScheduleMode> _androidScheduleMode() async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null &&
          await android.canScheduleExactNotifications() == true) {
        return AndroidScheduleMode.exactAllowWhileIdle;
      }
    } catch (_) {}
    return AndroidScheduleMode.inexactAllowWhileIdle;
  }

  @visibleForTesting
  static DateTimeComponents? resolveMedicineMatchComponents(
    tz.TZDateTime target,
    tz.TZDateTime now, {
    required bool weekly,
  }) {
    var nextImmediate = tz.TZDateTime(
      target.location,
      now.year,
      now.month,
      now.day + (weekly ? (target.weekday - now.weekday) % 7 : 0),
      target.hour,
      target.minute,
    );
    if (nextImmediate.isBefore(now)) {
      nextImmediate = tz.TZDateTime(
        target.location,
        nextImmediate.year,
        nextImmediate.month,
        nextImmediate.day + (weekly ? 7 : 1),
        target.hour,
        target.minute,
      );
    }
    if (target.isAfter(nextImmediate)) {
      return null;
    }
    return weekly ? DateTimeComponents.dayOfWeekAndTime : DateTimeComponents.time;
  }

  @override
  Future<void> scheduleMedicineReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool weekly = false,
    String? payload,
  }) async {
    _tracked[id] = ScheduledAlarm(
      id: id,
      title: title,
      body: body,
      scheduledTime: time,
      isRepeating: true,
      channelId: 'family_hub_reminders',
      payload: payload,
    );

    try {
      await initialize();
      final now = tz.TZDateTime.now(tz.local);
      // Lần kêu đầu: đúng [time] nếu còn ở phía trước (thuốc chưa tới ngày
      // bắt đầu), không thì lần kế tiếp cùng giờ (cùng thứ khi lặp theo tuần).
      var target = tz.TZDateTime(
        tz.local,
        time.year,
        time.month,
        time.day,
        time.hour,
        time.minute,
      );
      if (target.isBefore(now)) {
        target = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day + (weekly ? (time.weekday - now.weekday) % 7 : 0),
          time.hour,
          time.minute,
        );
        if (target.isBefore(now)) {
          target = tz.TZDateTime(tz.local, target.year, target.month,
              target.day + (weekly ? 7 : 1), time.hour, time.minute);
        }
      }
      final mode = await _androidScheduleMode();
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: target,
        notificationDetails: NotificationDetails(
          android: _reminderDetails,
          iOS: _reminderIosDetails,
        ),
        androidScheduleMode: mode,
        matchDateTimeComponents:
            resolveMedicineMatchComponents(target, now, weekly: weekly),
        payload: payload,
      );
    } catch (_) {
      // Keep in-memory record even if OS permission is denied
    }
  }

  @override
  Future<void> scheduleOneShotReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool isEmergency = false,
    String? payload,
  }) async {
    try {
      await initialize();
      if (_initialized) {
        final target = tz.TZDateTime.from(time, tz.local);
        if (target.isBefore(tz.TZDateTime.now(tz.local))) {
          _tracked.remove(id);
          return;
        }
        _tracked[id] = ScheduledAlarm(
          id: id,
          title: title,
          body: body,
          scheduledTime: time,
          isRepeating: false,
          channelId:
              isEmergency ? 'family_hub_emergency' : 'family_hub_reminders',
          payload: payload,
        );
        final mode = await _androidScheduleMode();
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: target,
          notificationDetails: NotificationDetails(
            android: isEmergency ? _emergencyDetails : _reminderDetails,
            iOS: isEmergency ? _emergencyIosDetails : _reminderIosDetails,
          ),
          androidScheduleMode: mode,
          payload: payload,
        );
      } else {
        if (time.isBefore(DateTime.now())) {
          _tracked.remove(id);
          return;
        }
        _tracked[id] = ScheduledAlarm(
          id: id,
          title: title,
          body: body,
          scheduledTime: time,
          isRepeating: false,
          channelId:
              isEmergency ? 'family_hub_emergency' : 'family_hub_reminders',
          payload: payload,
        );
      }
    } catch (_) {
      if (time.isBefore(DateTime.now())) {
        _tracked.remove(id);
      } else {
        _tracked[id] = ScheduledAlarm(
          id: id,
          title: title,
          body: body,
          scheduledTime: time,
          isRepeating: false,
          channelId:
              isEmergency ? 'family_hub_emergency' : 'family_hub_reminders',
          payload: payload,
        );
      }
    }
  }

  @override
  Future<void> showInstantNotification({
    required int id,
    required String title,
    required String body,
    bool isEmergency = false,
    bool isMessage = false,
    String? payload,
  }) async {
    try {
      await initialize();
      final details = isEmergency
          ? _emergencyDetails
          : (isMessage ? _messageDetails : _reminderDetails);
      final iosDetails = isEmergency
          ? _emergencyIosDetails
          : (isMessage ? _messageIosDetails : _reminderIosDetails);
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: details,
          iOS: iosDetails,
        ),
        payload: payload,
      );
    } catch (_) {}
  }

  @override
  Future<void> cancelReminder(int id) async {
    _tracked.remove(id);
    try {
      await initialize();
      await _plugin.cancel(id: id);
    } catch (_) {}
  }

  @override
  Future<void> cancelAll() async {
    _tracked.clear();
    try {
      await initialize();
      await _plugin.cancelAll();
    } catch (_) {}
  }

  @override
  Future<List<ScheduledAlarm>> getActiveAlarms() async {
    return _tracked.values.toList();
  }

  @override
  Future<String?> initialNotificationPayload() async {
    try {
      await initialize();
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp == true) {
        return details?.notificationResponse?.payload;
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}

/// Hàm khởi tạo nền tảng IO cho conditional import.
LocalAlarmService createPlatformAlarmServiceImpl() => NativeLocalAlarmService();
