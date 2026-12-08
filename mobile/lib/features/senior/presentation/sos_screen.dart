import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/cloud/cloud_scope.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/services/sos_service.dart';
import '../../../core/state/app_state.dart';
import 'emergency_card.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/widgets/hub_components.dart';

/// Full-screen SOS (DEC-029).
///
/// 1. Red screen, 5-second countdown, one huge "Huỷ" button.
/// 2. At zero the phone calls the first person directly (family by default,
///    or 115 if chosen in Settings) — no second tap in the dialer.
/// 3. Back from the call: text everyone the location in one go, call the
///    next person, call 115, and read the home address to the operator.
///
/// [isTest] runs the same screens without calling anyone.
class SosScreen extends StatefulWidget {
  final bool isTest;
  final int countdownSeconds;

  const SosScreen({super.key, this.isTest = false, this.countdownSeconds = 5});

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

enum _Phase { countdown, after }

class _SosScreenState extends State<SosScreen> {
  static const _red = Color(0xFFB91C1C);
  static const _darkRed = Color(0xFF7F1D1D);

  FamilyHubState? _state;
  Timer? _timer;
  late int _remaining = widget.countdownSeconds;
  _Phase _phase = _Phase.countdown;
  DeviceLocationResult? _loc;
  int? _battery;
  final List<String> _done = [];
  bool _logged = false;
  bool _started = false;
  bool _locFresh = false;
  bool _alertDispatched = false;
  SosCallResult? _firstResult;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _state ??= FamilyHubScope.of(context);
    if (_started) return;
    _started = true;
    if (!PlatformCapabilities.canCallPhoneDirect) return;
    // Location may already be warm (prefetched by the senior screen).
    _loc = LocationWeatherService.lastKnownMemoryLocation;
    unawaited(_warmUp());
    HapticFeedback.heavyImpact();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  Future<void> _warmUp() async {
    // Never shows a permission prompt here: permissions are asked at setup.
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

  void _tick() {
    if (!mounted) return;
    if (_remaining <= 1) {
      _timer?.cancel();
      unawaited(_callFirst());
      return;
    }
    HapticFeedback.heavyImpact();
    setState(() => _remaining--);
  }

  Future<void> _callFirst() async {
    _timer?.cancel();
    final state = _state ?? FamilyHubScope.of(context);
    final first = state.sosFirstCall;
    if (widget.isTest) {
      _done.add('thử: lúc thật sẽ gọi ${first.name}');
    } else {
      final sosAlerts =
          mounted ? CloudScope.maybeOf(context)?.sosAlerts : null;
      if (!_alertDispatched && sosAlerts != null) {
        _alertDispatched = true;
        unawaited(
          sosAlerts
              .sendSosAlert(
                lat: _loc?.lat,
                lng: _loc?.lng,
                accuracyM: _loc?.accuracyM,
                locationIsOld: _loc != null && !_locFresh,
                batteryPercent: _battery,
                calledName: first.name,
                calledPhone: first.phone,
              )
              .catchError((_) => null),
        );
      }
      final r = await SosService.call(first.phone);
      _firstResult = r;
      _done.add(switch (r) {
        SosCallResult.called => 'đã gọi ${first.name}',
        SosCallResult.dialer => 'đã mở cuộc gọi ${first.name}',
        SosCallResult.failed => 'không gọi được ${first.name}',
      });
    }
    if (mounted) setState(() => _phase = _Phase.after);
  }

  Future<void> _call(String name, String phone) async {
    HapticFeedback.mediumImpact();
    if (widget.isTest) {
      _done.add('thử: gọi $name');
      setState(() {});
      return;
    }
    final r = await SosService.call(phone);
    _done.add(r == SosCallResult.failed ? 'không gọi được $name' : 'đã gọi $name');
    if (mounted) setState(() {});
  }

  Future<void> _textEveryone() async {
    HapticFeedback.mediumImpact();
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
    final ok = await NativeActionsService.sendSmsToMany(
      contacts.map((c) => c.phone).toList(),
      msg,
    );
    _done.add(ok
        ? 'đã mở tin nhắn cho ${contacts.length} người'
        : 'không mở được tin nhắn');
    if (mounted) setState(() {});
  }

  void _cancel() {
    _timer?.cancel();
    _done.add('huỷ (bấm nhầm)');
    Navigator.of(context).pop();
  }

  void _writeLog() {
    if (_logged || !PlatformCapabilities.canCallPhoneDirect) return;
    final state = _state;
    if (state == null) return;
    _logged = true;
    final summary = _done.isEmpty ? 'mở rồi đóng' : _done.join(' · ');
    final isTest = widget.isTest;
    // Called from dispose, when the tree is locked: write right after.
    scheduleMicrotask(() => state.recordSos(
          summary[0].toUpperCase() + summary.substring(1),
          isTest: isTest,
        ));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _writeLog();
    super.dispose();
  }

  // --------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (!PlatformCapabilities.canCallPhoneDirect) {
      return Scaffold(
        backgroundColor: const Color(0xFFFFF5F5),
        appBar: AppBar(
          backgroundColor: const Color(0xFFFFF5F5),
          title: const Text('Thẻ khẩn cấp'),
        ),
        body: ListView(
          padding: context.hubUsesSplitView
              ? hubPagePadding(
                  context,
                  maxWidth: 600,
                  top: HubSpacing.md,
                  bottom: HubSpacing.md,
                )
              : const EdgeInsets.all(HubSpacing.md),
          children: [
            Container(
              padding: const EdgeInsets.all(HubSpacing.md),
              decoration: BoxDecoration(
                color: _red,
                borderRadius: HubRadius.lgAll,
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.phone_in_talk_rounded,
                      color: Colors.white, size: 24),
                  SizedBox(width: HubSpacing.sm),
                  Expanded(
                    child: Text(
                      PlatformCapabilities.sosWebCallPrompt,
                      style: TextStyle(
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
            const SizedBox(height: HubSpacing.md),
            const EmergencyCard(large: true),
            const SizedBox(height: HubSpacing.md),
            SizedBox(
              height: 52,
              child: TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Đóng'),
              ),
            ),
          ],
        ),
      );
    }

    return PopScope(
      // Back = cancel during the countdown, so a stray back press is safe.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && _phase == _Phase.countdown && _done.isEmpty) {
          _done.add('huỷ (bấm nhầm)');
        }
      },
      child: Scaffold(
        backgroundColor: _phase == _Phase.countdown ? _red : const Color(0xFFFFF5F5),
        body: SafeArea(
          child: _phase == _Phase.countdown ? _countdown() : _after(),
        ),
      ),
    );
  }

  Widget _countdown() {
    final state = _state ?? FamilyHubScope.of(context);
    final first = state.sosFirstCall;
    final content = Padding(
      padding: const EdgeInsets.all(HubSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.isTest) _testBadge(onRed: true),
          const Spacer(),
          Text(
            'Sẽ gọi',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 26,
              color: Colors.white.withValues(alpha: 0.9),
              fontWeight: FontWeight.w600,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              first.name.split(' (').first,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 36,
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: HubSpacing.lg),
          Center(
            child: Container(
              width: 168,
              height: 168,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.14),
                border: Border.all(color: Colors.white, width: 4),
              ),
              child: Semantics(
                liveRegion: true,
                label: 'Gọi sau $_remaining giây',
                child: Text(
                  '$_remaining',
                  style: const TextStyle(
                    fontSize: 96,
                    height: 1,
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
          const Spacer(),
          SizedBox(
            height: 76,
            child: FilledButton(
              key: const ValueKey('sos-cancel'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: _red,
                shape: RoundedRectangleBorder(borderRadius: HubRadius.lgAll),
                textStyle: const TextStyle(
                  fontFamily: AppTheme.fontFamily,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onPressed: _cancel,
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('HUỶ – TÔI BẤM NHẦM', maxLines: 1),
              ),
            ),
          ),
          const SizedBox(height: HubSpacing.sm),
          SizedBox(
            height: 56,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white, width: 2),
                shape: RoundedRectangleBorder(borderRadius: HubRadius.lgAll),
                textStyle: const TextStyle(
                  fontFamily: AppTheme.fontFamily,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: _callFirst,
              child: const Text('Gọi ngay'),
            ),
          ),
        ],
      ),
    );
    if (!context.hubUsesSplitView) return content;
    return HubContentFrame(
      maxWidth: 600,
      alignment: Alignment.center,
      child: content,
    );
  }

  Widget _after() {
    final state = _state ?? FamilyHubScope.of(context);
    final first = state.sosFirstCall;
    final others = state.sosContacts
        .where((c) => FamilyHubState.sosDialable(c.phone) != FamilyHubState.sosDialable(first.phone))
        .toList();
    final home = state.userProfile.homeAddress.trim();
    final hasContacts = state.sosContacts.isNotEmpty;
    // Built all at once (short list) so "Xong" is always reachable.
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.isTest) _testBadge(onRed: false),
        Text(
          widget.isTest
              ? 'Đây là thử. Lúc thật, máy sẽ tự gọi ${first.name.split(' (').first}.'
              : _firstResult == SosCallResult.failed
                  ? 'Không gọi được ${first.name.split(' (').first}. Gọi người khác bên dưới.'
                  : 'Đã gọi ${first.name.split(' (').first}',
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: _darkRed,
          ),
        ),
        const SizedBox(height: HubSpacing.xs),
        const Text(
          'Tiếp theo:',
          style: TextStyle(fontSize: 20, color: AppTheme.inkBody),
        ),
        const SizedBox(height: HubSpacing.md),
        if (hasContacts)
          _bigButton(
            icon: Icons.sms_rounded,
            label: 'Nhắn vị trí cho người thân',
            filled: true,
            onTap: _textEveryone,
          ),
        for (final c in others)
          _bigButton(
            icon: Icons.call_rounded,
            label: 'Gọi ${c.name.split(' (').first}',
            onTap: () => _call(c.name, c.phone),
          ),
        if (first.phone != '115')
          _bigButton(
            icon: Icons.local_hospital_rounded,
            label: 'Gọi cấp cứu 115',
            onTap: () => _call('115', '115'),
          ),
        const SizedBox(height: HubSpacing.sm),
        _addressCard(home),
        const SizedBox(height: HubSpacing.sm),
        // For whoever helps: blood type, illness, medicines, who to call.
        const EmergencyCard(includeAddress: false),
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
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Xong'),
          ),
        ),
      ],
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(HubSpacing.md),
      child: context.hubUsesSplitView
          ? HubContentFrame(
              maxWidth: 600,
              alignment: Alignment.center,
              child: content,
            )
          : content,
    );
  }

  Widget _bigButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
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
            ? FilledButton(style: style, onPressed: onTap, child: child)
            : OutlinedButton(style: style, onPressed: onTap, child: child),
      ),
    );
  }

  /// What to read to the 115 operator.
  Widget _addressCard(String home) {
    final locLine = _loc == null
        ? 'Chưa lấy được vị trí'
        : 'Đã có vị trí${_loc!.accuracyM != null ? ' (sai số ~${_loc!.accuracyM!.round()}m)' : ''}, gửi kèm tin nhắn';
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
          const Text(
            'ĐỌC CHO TỔNG ĐÀI 115',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: _red,
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
          Text(
            home.isNotEmpty ? home : 'Chưa có địa chỉ nhà (thêm ở Cài đặt > Cá nhân > Liên hệ khẩn cấp)',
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
              'Pin còn $_battery%',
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

  Widget _testBadge({required bool onRed}) {
    return Align(
      alignment: Alignment.center,
      child: Container(
        margin: const EdgeInsets.only(bottom: HubSpacing.sm),
        padding: const EdgeInsets.symmetric(
            horizontal: HubSpacing.md, vertical: HubSpacing.xs),
        decoration: BoxDecoration(
          color: onRed ? Colors.white : _red,
          borderRadius: HubRadius.pillAll,
        ),
        child: Text(
          'ĐANG THỬ · KHÔNG GỌI AI',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: onRed ? _red : Colors.white,
          ),
        ),
      ),
    );
  }
}
