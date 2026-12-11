import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../core/cloud/cloud_scope.dart';
import '../../../core/cloud/sos_alert_service.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import 'sos_ack_widgets.dart';

/// Màn nhận cảnh báo SOS khẩn cấp từ người thân trong gia đình.
class IncomingSosAlertScreen extends StatelessWidget {
  const IncomingSosAlertScreen({
    super.key,
    required this.alert,
    this.onCallPressed,
    this.onOpenMapPressed,
    this.onClosePressed,
    this.ackService,
  });

  final IncomingSosAlert alert;

  /// Dịch vụ ghi "Tôi đang xử lý". Bỏ trống thì lấy từ [CloudScope]; không
  /// có máy chủ thì không hiện phần nhận.
  final SosAlertService? ackService;
  final FutureOr<void> Function(String phone)? onCallPressed;
  final FutureOr<void> Function(IncomingSosAlert alert)? onOpenMapPressed;
  final VoidCallback? onClosePressed;

  static const _red = Color(0xFFB91C1C);
  static const _darkRed = Color(0xFF7F1D1D);

  static Future<void> open(
    BuildContext context, {
    required IncomingSosAlert alert,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => IncomingSosAlertScreen(alert: alert),
      ),
    );
  }

  String _formatTime(String atIso, AppLocalizations l10n) {
    final dt = DateTime.tryParse(atIso)?.toLocal();
    if (dt == null) {
      return atIso.trim().isNotEmpty ? atIso.trim() : l10n.sosIncomingJustNow;
    }
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    return '$hh:$mm · $dd/$mo/${dt.year}';
  }

  Widget _singleLineLabel(String text) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
        ),
      );

  Future<void> _handleCall(BuildContext context) async {
    final phone = alert.calledPhone.trim();
    if (phone.isEmpty) return;
    if (onCallPressed != null) {
      await onCallPressed!(phone);
      return;
    }
    if (!PlatformCapabilities.canCallPhoneDirect) {
      if (context.mounted) {
        showHubSnackBar(
          context,
          PlatformCapabilities.directCallPhoneNotice(alert.calledName, phone),
          icon: Icons.call_rounded,
        );
      }
      return;
    }
    await NativeActionsService.dialPhone(phone);
  }

  Future<void> _handleOpenMap() async {
    if (onOpenMapPressed != null) {
      await onOpenMapPressed!(alert);
      return;
    }
    await NativeActionsService.openGoogleMapsNavigation(
      lat: alert.lat,
      lng: alert.lng,
      queryLabel: alert.homeAddress,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sender =
        alert.senderName.trim().isNotEmpty ? alert.senderName.trim() : l10n.sosIncomingDefaultSender;
    final hasGps = alert.lat != null && alert.lng != null;
    final home = alert.homeAddress.trim();
    final calledPhone = alert.calledPhone.trim();
    final calledName = alert.calledName.trim();
    final hasMapTarget = hasGps || home.isNotEmpty;
    final timeText = _formatTime(alert.atIso, l10n);
    final acks = ackService ?? CloudScope.maybeOf(context)?.sosAlerts;

    final String gpsLine;
    if (hasGps) {
      final coords =
          '${alert.lat!.toStringAsFixed(5)}, ${alert.lng!.toStringAsFixed(5)}';
      if (alert.locationIsOld) {
        gpsLine = l10n.sosIncomingLocationOld(coords);
      } else if (alert.accuracyM != null) {
        gpsLine = l10n.sosIncomingLocationAccuracy(coords, alert.accuracyM!.round());
      } else {
        gpsLine = coords;
      }
    } else {
      gpsLine = l10n.sosIncomingNoGps;
    }

    final battery = alert.batteryPercent;
    final batteryLine =
        battery != null ? l10n.sosBatteryLeft(battery) : l10n.sosIncomingBatteryUnknown;

    return Scaffold(
      backgroundColor: _red,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: HubSpacing.sm,
                    vertical: HubSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: _darkRed,
                    borderRadius: HubRadius.pillAll,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.sos_rounded, color: Colors.white, size: 18),
                      const SizedBox(width: HubSpacing.xs),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            l10n.sosIncomingHeader,
                            maxLines: 1,
                            softWrap: false,
                            style: const TextStyle(
                              fontSize: HubFontSize.caption,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: HubSpacing.md),
              Text(
                l10n.sosIncomingTitle(sender),
                style: const TextStyle(
                  fontSize: 28,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              Text(
                l10n.sosIncomingAt(timeText),
                style: TextStyle(
                  fontSize: HubFontSize.title,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.92),
                ),
              ),
              const SizedBox(height: HubSpacing.md),
              Container(
                padding: const EdgeInsets.all(HubSpacing.md),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: HubRadius.lgAll,
                  border: Border.all(color: const Color(0xFFFECACA), width: 2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _InfoRow(
                      icon: battery != null && battery <= 20
                          ? Icons.battery_alert_rounded
                          : Icons.battery_std_rounded,
                      iconColor: battery != null && battery <= 20
                          ? _red
                          : AppTheme.inkPrimary,
                      label: l10n.sosIncomingBattery,
                      value: batteryLine,
                      emphasize: battery != null && battery <= 20,
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    _InfoRow(
                      icon: hasGps
                          ? Icons.my_location_rounded
                          : Icons.location_off_rounded,
                      iconColor:
                          hasGps ? AppTheme.primaryEmeraldDark : _darkRed,
                      label: l10n.sosIncomingGps,
                      value: gpsLine,
                    ),
                    if (home.isNotEmpty) ...[
                      const SizedBox(height: HubSpacing.sm),
                      _InfoRow(
                        icon: Icons.home_rounded,
                        iconColor: AppTheme.inkPrimary,
                        label: l10n.commonHomeAddress,
                        value: home,
                      ),
                    ],
                    if (calledPhone.isNotEmpty) ...[
                      const SizedBox(height: HubSpacing.sm),
                      _InfoRow(
                        icon: Icons.phone_in_talk_rounded,
                        iconColor: _red,
                        label: l10n.sosIncomingCalledFirst,
                        value: calledName.isNotEmpty
                            ? '$calledName ($calledPhone)'
                            : calledPhone,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: HubSpacing.lg),
              if (acks != null)
                SosAckPanel(
                  key: ValueKey('sos-ack-${alert.familyId}-${alert.id}'),
                  alert: alert,
                  service: acks,
                ),
              if (calledPhone.isNotEmpty) ...[
                SizedBox(
                  height: 60,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: _red,
                      shape: RoundedRectangleBorder(
                        borderRadius: HubRadius.lgAll,
                      ),
                      textStyle: const TextStyle(
                        fontFamily: AppTheme.fontFamily,
                        fontSize: HubFontSize.title,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    onPressed: () => unawaited(_handleCall(context)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.call_rounded, size: 24),
                        const SizedBox(width: HubSpacing.xs),
                        Flexible(
                          child: _singleLineLabel(l10n.commonCallPerson(calledPhone)),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: HubSpacing.sm),
              ],
              if (hasMapTarget) ...[
                SizedBox(
                  height: 56,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white, width: 2),
                      shape: RoundedRectangleBorder(
                        borderRadius: HubRadius.lgAll,
                      ),
                      textStyle: const TextStyle(
                        fontFamily: AppTheme.fontFamily,
                        fontSize: HubFontSize.body,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: () => unawaited(_handleOpenMap()),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.map_rounded, size: 22),
                        const SizedBox(width: HubSpacing.xs),
                        Flexible(
                          child: _singleLineLabel(l10n.sosIncomingOpenMaps),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: HubSpacing.sm),
              ],
              SizedBox(
                height: 52,
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(
                      fontFamily: AppTheme.fontFamily,
                      fontSize: HubFontSize.body,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed:
                      onClosePressed ?? () => Navigator.of(context).maybePop(),
                  child: _singleLineLabel(l10n.commonClose),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 22, color: iconColor),
        ),
        const SizedBox(width: HubSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: HubFontSize.small,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF7F1D1D),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: HubFontSize.body,
                  fontWeight: emphasize ? FontWeight.w800 : FontWeight.w700,
                  color: emphasize ? const Color(0xFFB91C1C) : AppTheme.inkPrimary,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
