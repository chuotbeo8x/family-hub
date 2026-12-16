import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/cloud/cloud_scope.dart';
import '../../../core/cloud/sos_alert_service.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/services/sos_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/widgets/hub_components.dart';
import 'emergency_card.dart';
import 'sos_ack_widgets.dart';

/// Màn Khẩn cấp / SOS: kết hợp báo động thật cho cả nhà + gọi nhanh (mở bàn
/// phím điền sẵn số, không tự động gọi) + Thẻ khẩn cấp y tế.
///
/// [isTest] chạy thử giao diện mà không gửi cảnh báo thật hay gọi ai.
class SosScreen extends StatefulWidget {
  final bool isTest;

  const SosScreen({super.key, this.isTest = false});

  static Future<void> open(BuildContext context, {bool isTest = false}) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => SosScreen(isTest: isTest),
      ),
    );
  }

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  static const _red = Color(0xFFB91C1C);
  static const _darkRed = Color(0xFF7F1D1D);

  FamilyHubState? _state;
  DeviceLocationResult? _loc;
  int? _battery;
  final List<String> _done = [];
  bool _logged = false;
  bool _started = false;
  bool _locFresh = false;
  bool _sendingAlert = false;
  bool _alertSent = false;
  bool _alertQueued = false;
  String? _alertNote;

  /// Báo khẩn đã tới máy chủ: từ đây theo dõi ai đã nhận và đếm 3 phút.
  IncomingSosAlert? _deliveredAlert;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _state ??= FamilyHubScope.of(context);
    if (_started) return;
    _started = true;
    _loc = LocationWeatherService.lastKnownMemoryLocation;
    if (PlatformCapabilities.canCallPhoneDirect) {
      unawaited(_warmUp());
    }
  }

  Future<void> _warmUp() async {
    // Không bao giờ bật hộp xin quyền ở màn khẩn cấp; chỉ dùng quyền đã có.
    final loc = await LocationWeatherService.getCurrentPositionSafe(
      requestPermissionIfNeeded: false,
      timeout: const Duration(seconds: 6),
    );
    final battery = await SosService.batteryLevel();
    if (!mounted) return;
    setState(() {
      if (loc != null) {
        _loc = loc;
        _locFresh = !loc.isCachedLastKnown;
      }
      _battery = battery;
    });
  }

  Future<void> _sendFamilyAlert() async {
    if (_sendingAlert || _alertQueued || _alertSent) return;
    HapticFeedback.heavyImpact();
    final state = _state ?? FamilyHubScope.of(context);
    final l10n = context.l10n;
    if (widget.isTest) {
      setState(() {
        _alertSent = true;
        _alertNote = l10n.sosAlertTestNote;
      });
      _done.add(l10n.sosLogAlertTest);
      return;
    }

    final sosAlerts = mounted ? CloudScope.maybeOf(context)?.sosAlerts : null;
    if (sosAlerts == null || !state.isCloudBound) {
      setState(() => _alertNote = l10n.sosAlertNotLinkedNote);
      return;
    }

    setState(() {
      _sendingAlert = true;
      _alertNote = null;
    });
    final first = state.sosFirstCall;
    SosSendOutcome? outcome;
    try {
      outcome = await sosAlerts.sendSosAlert(
        lat: _loc?.lat,
        lng: _loc?.lng,
        accuracyM: _loc?.accuracyM,
        locationIsOld: _loc != null && !_locFresh,
        batteryPercent: _battery,
        calledName: first.name,
        calledPhone: first.phone,
      );
    } catch (_) {
      outcome = null;
    }
    if (!mounted) return;
    setState(() {
      _sendingAlert = false;
      switch (outcome?.status) {
        case SosSendStatus.sent:
          _alertSent = true;
          _deliveredAlert = outcome?.alert;
          _alertNote = l10n.sosAlertSentNote;
          _done.add(l10n.sosLogAlertSent);
        case SosSendStatus.queued:
          // Cả nhà chưa nhận được gì: không được báo "Đã gửi".
          _alertQueued = true;
          _alertNote = l10n.sosAlertQueuedNote;
          _done.add(l10n.sosLogAlertQueued);
        case SosSendStatus.failed:
        case null:
          _alertNote = l10n.sosAlertFailedNote;
      }
    });
    final delivered = outcome?.delivered;
    if (delivered != null) {
      unawaited(_watchQueuedAlert(delivered, outcome!.alert, l10n));
    }
  }

  /// Báo khẩn đang chờ mạng: đổi sang "Đã báo" khi server nhận, hoặc cho bấm
  /// lại khi server từ chối.
  Future<void> _watchQueuedAlert(
    Future<bool> delivered,
    IncomingSosAlert alert,
    AppLocalizations l10n,
  ) async {
    final ok = await delivered;
    if (!mounted) return;
    setState(() {
      _alertQueued = false;
      if (ok) {
        _alertSent = true;
        _deliveredAlert = alert;
        _alertNote = l10n.sosAlertDeliveredLateNote;
        _done.add(l10n.sosLogAlertSent);
      } else {
        _alertNote = l10n.sosAlertFailedNote;
      }
    });
  }

  Future<void> _call(String name, String phone) async {
    HapticFeedback.mediumImpact();
    final l10n = context.l10n;
    if (widget.isTest) {
      _done.add(l10n.sosLogCallTest(name));
      setState(() {
        _alertNote = l10n.sosCallTestNote(name);
      });
      return;
    }
    final r = await SosService.call(phone);
    _done.add(r == SosCallResult.failed
        ? l10n.sosLogCallFailed(name)
        : l10n.sosLogCallOpened(name));
    if (mounted) {
      if (r == SosCallResult.failed) {
        setState(() {
          _alertNote = l10n.sosCallFailedNote(name, phone);
        });
      } else {
        setState(() {});
      }
    }
  }

  Future<void> _textEveryone() async {
    HapticFeedback.mediumImpact();
    final l10n = context.l10n;
    final state = _state ?? FamilyHubScope.of(context);
    final contacts = state.sosContacts;
    final msg = state.buildSosMessage(
      at: hubNow(),
      lat: _loc?.lat,
      lng: _loc?.lng,
      accuracyM: _loc?.accuracyM,
      batteryPercent: _battery,
      isTest: widget.isTest,
      locationIsOld: _loc != null && !_locFresh,
    );
    if (widget.isTest) {
      _done.add(l10n.sosLogSmsOpened(contacts.length));
      if (mounted) {
        setState(() {
          _alertNote = '${l10n.sosAlertTestNote}\n$msg';
        });
      }
      return;
    }
    final ok = await NativeActionsService.sendSmsToMany(
      contacts.map((c) => c.phone).toList(),
      msg,
    );
    _done.add(ok
        ? l10n.sosLogSmsOpened(contacts.length)
        : l10n.sosLogSmsFailed);
    if (mounted) setState(() {});
  }

  void _writeLog() {
    if (_logged || _done.isEmpty) return;
    final state = _state;
    if (state == null) return;
    _logged = true;
    final summary = _done.join(' · ');
    final isTest = widget.isTest;
    scheduleMicrotask(() => state.recordSos(
          summary[0].toUpperCase() + summary.substring(1),
          isTest: isTest,
        ));
  }

  @override
  void dispose() {
    _writeLog();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state ?? FamilyHubScope.of(context);
    final contacts = state.sosContacts;
    final home = state.userProfile.homeAddress.trim();
    final canCall = PlatformCapabilities.canCallPhoneDirect;
    final ackService = CloudScope.maybeOf(context)?.sosAlerts;
    final nextCall = state.sosNextCall;
    final canSendAlert =
        widget.isTest || (ackService != null && state.isCloudBound);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.isTest) _testBadge(),
        if (canSendAlert) ...[
          _bigButton(
            key: const ValueKey('sos-send-alert'),
            icon: _alertSent
                ? Icons.check_circle_rounded
                : _alertQueued
                    ? Icons.cloud_off_rounded
                    : Icons.notifications_active_rounded,
            label: _sendingAlert
                ? context.l10n.sosAlertSendingButton
                : _alertSent
                    ? context.l10n.sosAlertSentButton
                    : _alertQueued
                        ? context.l10n.sosAlertQueuedButton
                        : context.l10n.sosAlertSendButton,
            filled: true,
            onTap: _sendingAlert || _alertQueued || _alertSent
                ? null
                : _sendFamilyAlert,
          ),
        ],
        if (_alertNote != null) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: HubSpacing.sm),
            child: Text(
              _alertNote!,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _darkRed,
                height: 1.35,
              ),
            ),
          ),
        ],
        if (widget.isTest && _alertSent)
          Padding(
            padding: const EdgeInsets.only(bottom: HubSpacing.sm),
            child: Text(
              context.l10n.sosAckTestNote,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _darkRed,
              ),
            ),
          ),
        if (!widget.isTest && _deliveredAlert != null && ackService != null)
          SosSenderAckCard(
            service: ackService,
            alert: _deliveredAlert!,
            nextCallName: nextCall.name,
            isNext115: nextCall.phone == '115',
            onCallNext:
                canCall ? () => _call(nextCall.name, nextCall.phone) : null,
          ),
                if (canCall) ...[
          for (final c in contacts)
            _bigButton(
              icon: Icons.call_rounded,
              label: context.l10n.commonCallPerson(c.name.split(' (').first),
              onTap: () => _call(c.name, c.phone),
            ),
          _bigButton(
            icon: Icons.local_hospital_rounded,
            label: context.l10n.sosCall115,
            onTap: () => _call('115', '115'),
          ),
          if (contacts.isNotEmpty)
            _bigButton(
              icon: Icons.sms_rounded,
              label: context.l10n.sosTextLocation,
              onTap: _textEveryone,
            ),
        ] else ...[
          Container(
            margin: const EdgeInsets.only(bottom: HubSpacing.md),
            padding: const EdgeInsets.all(HubSpacing.md),
            decoration: BoxDecoration(
              color: _red,
              borderRadius: HubRadius.lgAll,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.phone_in_talk_rounded,
                    color: Colors.white, size: 24),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: Text(
                    PlatformCapabilities.sosWebCallPrompt,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: HubFontSize.body,
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: HubSpacing.xs),
        if (canCall) ...[
          _addressCard(home),
          const SizedBox(height: HubSpacing.sm),
        ],
        EmergencyCard(large: !canCall, includeAddress: !canCall),
        const SizedBox(height: HubSpacing.md),
        SizedBox(
          height: 56,
          child: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: _darkRed,
              textStyle: const TextStyle(
                fontFamily: AppTheme.fontFamily,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: () => Navigator.of(context).maybePop(),
            child: Text(context.l10n.commonDone),
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: const Color(0xFFFFF5F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFF5F5),
        foregroundColor: _darkRed,
        title: Text(
          canCall ? context.l10n.sosTitle : context.l10n.emergencyCardTitle,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: context.hubUsesSplitView
              ? HubContentFrame(
                  maxWidth: 600,
                  alignment: Alignment.center,
                  child: content,
                )
              : content,
        ),
      ),
    );
  }

  Widget _bigButton({
    Key? key,
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    bool filled = false,
  }) {
    final style = (filled ? FilledButton.styleFrom : OutlinedButton.styleFrom)(
      backgroundColor: filled ? _red : Colors.white,
      foregroundColor: filled ? Colors.white : _darkRed,
      side: filled ? null : const BorderSide(color: _red, width: 2),
      shape: RoundedRectangleBorder(borderRadius: HubRadius.lgAll),
      textStyle: const TextStyle(
        fontFamily: AppTheme.fontFamily,
        fontSize: 22,
        fontWeight: FontWeight.w700,
      ),
    );
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 28),
        const SizedBox(width: HubSpacing.sm),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1),
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: HubSpacing.sm),
      child: SizedBox(
        height: 68,
        child: filled
            ? FilledButton(key: key, style: style, onPressed: onTap, child: child)
            : OutlinedButton(key: key, style: style, onPressed: onTap, child: child),
      ),
    );
  }

  /// What to read to the 115 operator.
  Widget _addressCard(String home) {
    final l10n = context.l10n;
    final locLine = _loc == null
        ? l10n.sosNoLocation
        : (_loc!.accuracyM != null
            ? l10n.sosLocationReadyAccuracy(_loc!.accuracyM!.round())
            : l10n.sosLocationReady);
    return Container(
      padding: const EdgeInsets.all(HubSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: HubRadius.lgAll,
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.sosReadTo115,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: _red,
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
          Text(
            home.isNotEmpty
                ? home
                : l10n.sosNoHomeAddress,
            style: TextStyle(
              fontSize: home.isNotEmpty ? 26 : 18,
              fontWeight: FontWeight.w800,
              color: home.isNotEmpty ? AppTheme.inkPrimary : AppTheme.inkSecondary,
              height: 1.3,
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
          Row(
            children: [
              Icon(
                _loc == null
                    ? Icons.location_searching_rounded
                    : Icons.my_location_rounded,
                size: 20,
                color: _loc == null ? _darkRed : AppTheme.primaryEmeraldDark,
              ),
              const SizedBox(width: HubSpacing.xs),
              Expanded(
                child: Text(
                  locLine,
                  style: const TextStyle(fontSize: 17, color: AppTheme.inkBody),
                ),
              ),
            ],
          ),
          if (_battery != null) ...[
            const SizedBox(height: HubSpacing.xxs),
            Text(
              l10n.sosBatteryLeft(_battery!),
              style: TextStyle(
                fontSize: 17,
                fontWeight: _battery! <= 20 ? FontWeight.w800 : FontWeight.w400,
                color: _battery! <= 20 ? _red : AppTheme.inkBody,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _testBadge() {
    return Align(
      alignment: Alignment.center,
      child: Container(
        margin: const EdgeInsets.only(bottom: HubSpacing.sm),
        padding: const EdgeInsets.symmetric(
          horizontal: HubSpacing.md,
          vertical: HubSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: _red,
          borderRadius: HubRadius.pillAll,
        ),
        child: Text(
          context.l10n.sosTestBadge,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
