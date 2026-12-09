import 'package:flutter/services.dart';

import '../platform/platform_capabilities.dart';
import '../platform/platform_runtime.dart';
import 'native_actions_service.dart';

/// Result of [SosService.call].
enum SosCallResult { dialer, failed }

/// Native helpers for SOS & device settings.
/// Calling always opens the system dialer with the number filled in (no CALL_PHONE permission).
class SosService {
  SosService._();
  static const _channel = MethodChannel('familyhub/sos');

  /// Test hooks: replace native calls in widget tests.
  static Future<SosCallResult> Function(String number)? debugCallOverride;
  static int? debugBatteryOverride;
  static int debugOpenSettingsCount = 0;
  static bool debugTrackOpenSettings = false;

  /// Opens the system dialer with [number] pre-filled.
  static Future<SosCallResult> call(String number) async {
    if (debugCallOverride != null) return debugCallOverride!(number);
    if (!PlatformCapabilities.canCallPhoneDirect) {
      return SosCallResult.failed;
    }
    return await NativeActionsService.dialPhone(number)
        ? SosCallResult.dialer
        : SosCallResult.failed;
  }

  /// Mở trang quyền của app trong Cài đặt Android.
  static Future<bool> openAppSettings() async {
    if (debugTrackOpenSettings) {
      debugOpenSettingsCount++;
      return true;
    }
    if (!isAndroidNative) return false;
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
