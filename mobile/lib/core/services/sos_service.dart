import 'package:flutter/services.dart';

import '../platform/platform_capabilities.dart';
import '../platform/platform_runtime.dart';
import 'native_actions_service.dart';

/// Result of [SosService.call].
enum SosCallResult { called, dialer, failed }

/// Native helpers for SOS (DEC-029). On Android the call is placed directly
/// once CALL_PHONE was granted at setup; elsewhere (and without the
/// permission) the dialer opens with the number filled in.
class SosService {
  SosService._();
  static const _channel = MethodChannel('familyhub/sos');

  /// Test hook: replaces native calls in widget tests.
  static Future<SosCallResult> Function(String number)? debugCallOverride;
  static int? debugBatteryOverride;

  static bool get _android => !_isTest && isAndroidNative;
  static bool get _isTest => debugCallOverride != null;

  static Future<SosCallResult> call(String number) async {
    if (debugCallOverride != null) return debugCallOverride!(number);
    if (!PlatformCapabilities.canCallPhoneDirect) {
      return SosCallResult.failed;
    }
    if (isAndroidNative) {
      try {
        final r = await _channel.invokeMethod<String>('call', {'number': number});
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

  static Future<bool> hasCallPermission() async {
    if (!_android) return false;
    try {
      return await _channel.invokeMethod<bool>('hasCallPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Ask while family sets up the phone — never during an emergency.
  static Future<bool> requestCallPermission() async {
    if (!_android) return false;
    try {
      return await _channel.invokeMethod<bool>('requestCallPermission') ?? false;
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
