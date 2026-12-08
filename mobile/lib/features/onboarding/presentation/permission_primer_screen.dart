import 'package:flutter/material.dart';

import '../../../core/cloud/cloud_scope.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import 'account_identity_sheets.dart'
    show requestNotificationPermissionAfterCloudJoin;

/// Các thao tác xin quyền, tách ra để test thay được (L-006).
class PermissionPrimerActions {
  const PermissionPrimerActions({
    required this.hasNotification,
    required this.requestNotification,
    required this.hasLocation,
    required this.requestLocation,
  });

  final Future<bool> Function() hasNotification;
  final Future<bool> Function() requestNotification;
  final Future<bool> Function() hasLocation;
  final Future<bool> Function() requestLocation;

  /// Bản thật: thông báo xin qua FCM rồi nhắc trên máy (như sau khi vào nhà),
  /// vị trí bật qua cài đặt vị trí của app (hộp xin quyền của hệ điều hành).
  factory PermissionPrimerActions.real(
    CloudServices? cloud,
    FamilyHubState state,
  ) {
    return PermissionPrimerActions(
      hasNotification: () async {
        try {
          return await state.alarmService.hasNotificationPermission();
        } catch (_) {
          return false;
        }
      },
      requestNotification: () async {
        await requestNotificationPermissionAfterCloudJoin(cloud, state);
        // Không có máy chủ (dùng một mình) thì chỉ xin nhắc trên máy.
        return state.requestNotificationPermissionIfNeeded(force: true);
      },
      hasLocation: () => LocationWeatherService.hasLocationPermission(),
      requestLocation: () async {
        await state.setLocationConsent(true);
        final granted = await LocationWeatherService.hasLocationPermission();
        if (!granted) await state.setLocationConsent(false);
        return granted;
      },
    );
  }
}

/// Có cần hiện màn xin quyền không: chỉ trên điện thoại, và chỉ khi còn ít
/// nhất một quyền chưa cho.
Future<bool> shouldShowPermissionPrimer(
  PermissionPrimerActions actions, {
  required bool isMobileNative,
}) async {
  if (!isMobileNative) return false;
  final results = await Future.wait([
    actions.hasNotification(),
    actions.hasLocation(),
  ]);
  return results.any((granted) => !granted);
}

enum _PermState { unknown, granted, denied }

/// Màn xin quyền một lần ở cuối luồng bắt đầu (L-006, đặc tả mục 3.6).
class PermissionPrimerScreen extends StatefulWidget {
  const PermissionPrimerScreen({
    super.key,
    required this.actions,
    required this.onDone,
  });

  final PermissionPrimerActions actions;
  final VoidCallback onDone;

  @override
  State<PermissionPrimerScreen> createState() => _PermissionPrimerScreenState();
}

class _PermissionPrimerScreenState extends State<PermissionPrimerScreen> {
  bool _loading = true;
  bool _showNotification = false;
  bool _showLocation = false;
  _PermState _notification = _PermState.unknown;
  _PermState _location = _PermState.unknown;
  bool _busy = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      widget.actions.hasNotification(),
      widget.actions.hasLocation(),
    ]);
    if (!mounted) return;
    setState(() {
      // Chỉ hiện quyền chưa cho (L-002: không hỏi lại điều máy đã cho).
      _showNotification = !results[0];
      _showLocation = !results[1];
      _loading = false;
    });
  }

  Future<void> _ask(bool notification) async {
    if (_busy) return;
    setState(() => _busy = true);
    bool granted;
    try {
      granted = notification
          ? await widget.actions.requestNotification()
          : await widget.actions.requestLocation();
    } catch (_) {
      granted = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      final s = granted ? _PermState.granted : _PermState.denied;
      if (notification) {
        _notification = s;
      } else {
        _location = s;
      }
    });
  }

  Future<void> _finish() async {
    if (_done) return;
    _done = true;
    await FamilyHubScope.of(context).markPermissionPrimerSeen();
    widget.onDone();
  }

  bool get _allGranted =>
      (!_showNotification || _notification == _PermState.granted) &&
      (!_showLocation || _location == _PermState.granted);

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        HubSpacing.lg,
        HubSpacing.xl,
        HubSpacing.lg,
        HubSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Để Gia Ký nhắc đúng lúc',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: HubSpacing.lg),
          if (_showNotification)
            _row(
              context,
              icon: Icons.notifications_active_rounded,
              title: 'Thông báo',
              body: 'Nhắc uống thuốc, ngày giỗ, tin nhắn và SOS.',
              state: _notification,
              onAllow: () => _ask(true),
            ),
          if (_showNotification && _showLocation)
            const SizedBox(height: HubSpacing.sm),
          if (_showLocation)
            _row(
              context,
              icon: Icons.place_rounded,
              title: 'Vị trí',
              body: 'Xem thời tiết nơi bạn đang ở.',
              state: _location,
              onAllow: () => _ask(false),
            ),
          const SizedBox(height: HubSpacing.xl),
          if (_allGranted)
            FilledButton(
              onPressed: _finish,
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
              ),
              child: hubButtonLabel('Tiếp tục'),
            )
          else
            TextButton(
              onPressed: _busy ? null : _finish,
              style: TextButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
              child: hubButtonLabel('Để sau'),
            ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String body,
    required _PermState state,
    required VoidCallback onAllow,
  }) {
    final primary = AppTheme.primaryEmerald;
    final Widget trailing = switch (state) {
      _PermState.granted => Text(
          'Đã bật',
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: AppTheme.accentText(context, primary),
          ),
        ),
      _PermState.denied => Text(
          'Chưa bật',
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: AppTheme.muted(context),
          ),
        ),
      _PermState.unknown => SizedBox(
          width: double.infinity,
          child: FilledButton.tonal(
            onPressed: _busy ? null : onAllow,
            child: hubButtonLabel('Cho phép'),
          ),
        ),
    };
    // Nút nằm dưới chữ để chữ to (người cao tuổi) không bị bóp hẹp.
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon,
                  color: AppTheme.accentText(context, primary), size: 28),
              const SizedBox(width: HubSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: HubFontSize.title,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      body,
                      style: TextStyle(
                        fontSize: HubFontSize.body,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.sm),
          trailing,
        ],
      ),
    );
  }
}
