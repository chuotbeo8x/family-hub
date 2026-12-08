import 'package:flutter/services.dart';

import '../platform/platform_capabilities.dart';
import '../platform/platform_runtime.dart';
import 'native_actions_service.dart';

/// Result of [SosService.call].
enum SosCallResult { called, dialer, failed }

/// Quyền gọi thẳng khi bấm SOS. [blocked]: máy đã chặn, không hiện hộp hỏi
/// nữa, phải bật trong Cài đặt Android.
enum CallPermissionState { granted, denied, blocked }

/// Native helpers for SOS (DEC-029). On Android the call is placed directly
/// once CALL_PHONE was granted at setup; elsewhere (and without the
/// permission) the dialer opens with the number filled in.
class SosService {
  SosService._();
  static const _channel = MethodChannel('familyhub/sos');

  /// Test hook: replaces native calls in widget tests.
  static Future<SosCallResult> Function(String number)? debugCallOverride;
  static int? debugBatteryOverride;

  /// Test hook cho trạng thái quyền gọi (thay kênh native).
  static CallPermissionState? debugPermissionOverride;
  static CallPermissionState Function()? debugRequestOverride;
  static int debugOpenSettingsCount = 0;

  static bool get _android => !_isTest && isAndroidNative;
  static bool get _isTest => debugCallOverride != null;

  static Future<SosCallResult> call(String number) async {
    if (debugCallOverride != null) return debugCallOverride!(number);
    if (!PlatformCapabilities.canCallPhoneDirect) {
      return SosCallResult.failed;
    }
    if (isAndroidNative) {
      try {
        final r =
            await _channel.invokeMethod<String>('call', {'number': number});
        return switch (r) {
          'called' => SosCallResult.called,
          'dialer' => SosCallResult.dialer,
          _ => SosCallResult.failed,
        };
      } catch (_) {
        // Fall through to the dialer.
      }
    }
    return await NativeActionsService.dialPhone(number)
        ? SosCallResult.dialer
        : SosCallResult.failed;
  }

  /// Máy này có thể gọi thẳng (Android) — mới cần hỏi quyền.
  static bool get supportsDirectCall =>
      debugPermissionOverride != null || _android;

  static Future<bool> hasCallPermission() async {
    if (debugPermissionOverride != null) {
      return debugPermissionOverride == CallPermissionState.granted;
    }
    if (!_android) return false;
    try {
      return await _channel.invokeMethod<bool>('hasCallPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Ask while family sets up the phone — never during an emergency.
  static Future<bool> requestCallPermission() async =>
      await requestCallPermissionState() == CallPermissionState.granted;

  static Future<CallPermissionState> requestCallPermissionState() async {
    if (debugRequestOverride != null) {
      final r = debugRequestOverride!();
      debugPermissionOverride = r;
      return r;
    }
    if (!_android) return CallPermissionState.denied;
    try {
      final r = await _channel.invokeMethod<Object>('requestCallPermission');
      return switch (r) {
        'granted' || true => CallPermissionState.granted,
        'blocked' => CallPermissionState.blocked,
        _ => CallPermissionState.denied,
      };
    } catch (_) {
      return CallPermissionState.denied;
    }
  }

  /// Mở trang quyền của app trong Cài đặt Android.
  static Future<bool> openAppSettings() async {
    if (debugPermissionOverride != null) {
      debugOpenSettingsCount++;
      return true;
    }
    if (!_android) return false;
    try {
      return await _channel.invokeMethod<bool>('openAppSettings') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Battery percent, or null when unknown.
  static Future<int?> batteryLevel() async {
    if (debugBatteryOverride != null) return debugBatteryOverride;
    if (!isAndroidNative) return null;
    try {
      final v = await _channel.invokeMethod<int>('batteryLevel');
      return (v == null || v < 0) ? null : v;
    } catch (_) {
      return null;
    }
  }
}
