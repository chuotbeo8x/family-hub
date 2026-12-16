import 'dart:async';

import 'package:flutter/material.dart';

import '../../onboarding/presentation/sign_in_screen.dart' show cloudErrorMessage;
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/cloud/web_session_service.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/widgets/hub_components.dart';

/// Tên máy web: "Chrome trên Windows", không rõ thì "Trình duyệt".
String webSessionDeviceName(AppLocalizations l10n, WebSession s) {
  final browser =
      s.browser.isNotEmpty ? s.browser : l10n.webSessionsUnknownBrowser;
  return s.os.isNotEmpty ? l10n.webSessionsDevice(browser, s.os) : browser;
}

String webSessionMethodLabel(AppLocalizations l10n, WebSessionMethod m) =>
    switch (m) {
      WebSessionMethod.qr => l10n.webSessionsMethodQr,
      WebSessionMethod.google => l10n.webSessionsMethodGoogle,
      WebSessionMethod.email => l10n.webSessionsMethodEmail,
    };

/// "hôm nay 21:10", "hôm qua 21:10", hoặc "05/12".
String webSessionWhen(AppLocalizations l10n, DateTime at, DateTime now) {
  final local = at.toLocal();
  final time = formatHhMm(local.hour, local.minute);
  final days = daysBetween(local, now);
  if (days <= 0) return l10n.webSessionsToday(time);
  if (days == 1) return l10n.webSessionsYesterday(time);
  return formatDdMm(local);
}

/// Màn "Máy đăng nhập web" (DEC-039): xem và đăng xuất máy web của mình.
class WebDevicesScreen extends StatefulWidget {
  const WebDevicesScreen({
    super.key,
    required this.cloud,
    required this.uid,
    this.isWeb = false,
    this.onSignedOutHere,
    this.clock,
  });

  final CloudServices cloud;
  final String uid;

  /// Đang mở trên bản web (có dòng "Máy này").
  final bool isWeb;

  /// Bản web tự đăng xuất (bấm Đăng xuất ở dòng của chính máy này, hoặc
  /// Đăng xuất tất cả).
  final Future<void> Function()? onSignedOutHere;
  final DateTime Function()? clock;

  @override
  State<WebDevicesScreen> createState() => _WebDevicesScreenState();
}

class _WebDevicesScreenState extends State<WebDevicesScreen> {
  late WebSessionService _service;
  late Stream<List<WebSession>> _sessions;
  List<WebSession>? _last;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _service = widget.cloud.webSessions!;
    _sessions = _service.watchSessions(widget.uid);
  }

  @override
  void didUpdateWidget(covariant WebDevicesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextService = widget.cloud.webSessions!;
    if (oldWidget.uid != widget.uid || !identical(nextService, _service)) {
      _service = nextService;
      _last = null;
      _sessions = _service.watchSessions(widget.uid);
    }
  }

  DateTime _now() => (widget.clock ?? DateTime.now)();

  void _snack(String text) {
    if (mounted) showHubSnackBar(context, text);
  }

  Future<void> _signOutOne(WebSession s) async {
    final l10n = context.l10n;
    final name = webSessionDeviceName(l10n, s);
    final ok = await showHubDialog(
      context: context,
      title: l10n.webSessionsConfirmOne(name),
      confirmLabel: l10n.accountSignOut,
      danger: true,
    );
    if (!ok || !mounted || _busy) return;
    final isHere = widget.isWeb && s.id == _service.currentSessionId;
    if (isHere && widget.onSignedOutHere != null) {
      // Như bấm Đăng xuất thường trên web.
      setState(() => _busy = true);
      try {
        await widget.onSignedOutHere!();
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }
    setState(() => _busy = true);
    try {
      await _service.signOutSession(widget.uid, s.id);
    } catch (e) {
      _snack(cloudErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOutAll() async {
    final l10n = context.l10n;
    final ok = await showHubDialog(
      context: context,
      title: l10n.webSessionsConfirmAll,
      message: l10n.webSessionsConfirmAllNote,
      confirmLabel: l10n.webSessionsConfirmAllButton,
      danger: true,
    );
    if (!ok || !mounted || _busy) return;
    setState(() => _busy = true);
    final doneText = l10n.webSessionsSignedOutAll;
    try {
      final token = await _service.signOutAll();
      if (widget.isWeb && widget.onSignedOutHere != null) {
        // Máy web này cũng nằm trong "tất cả": đăng xuất luôn.
        await widget.onSignedOutHere!();
        return;
      }
      // Mọi phiên của tài khoản đã bị thu hồi: điện thoại đăng nhập lại
      // ngay bằng vé máy chủ vừa trả, người dùng không thấy bị thoát.
      try {
        await widget.cloud.auth.signInWithCustomToken(token);
      } catch (e) {
        _snack(cloudErrorMessage(e));
        return;
      }
      _snack(doneText);
    } on WebSessionFailure catch (e) {
      _snack(e.message);
    } catch (e) {
      _snack(cloudErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.webSessionsTitle)),
      body: ValueListenableBuilder<SyncStatus>(
        valueListenable: widget.cloud.sync.status,
        builder: (context, status, _) {
          final offline = status == SyncStatus.offline;
          return StreamBuilder<List<WebSession>>(
            stream: _sessions,
            builder: (context, snap) {
              if (snap.hasData) _last = snap.data;
              final list = _last;
              final canAct = !offline && !_busy;
              return ListView(
                padding: hubPagePadding(context, top: HubSpacing.md, bottom: 32),
                children: [
                  if (offline) ...[
                    Text(
                      l10n.webSessionsOffline,
                      key: const ValueKey('web-sessions-offline'),
                      style: HubText.caption(context),
                    ),
                    HubGap.sm,
                  ],
                  if (list == null && !snap.hasError)
                    const Padding(
                      padding: EdgeInsets.all(HubSpacing.lg),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (list == null)
                    Text(l10n.webSessionsLoadFailed,
                        style: HubText.body(context))
                  else if (list.isEmpty)
                    SoftSurfaceCard(
                      child: Text(
                        l10n.webSessionsEmpty,
                        style: HubText.body(context),
                      ),
                    )
                  else
                    for (final s in list) ...[
                      _row(context, s, canAct),
                      HubGap.xs,
                    ],
                  HubGap.md,
                  OutlinedButton.icon(
                    key: const ValueKey('web-sessions-sign-out-all'),
                    style: hubDangerOutlinedStyle(context).copyWith(
                      minimumSize: const WidgetStatePropertyAll(
                          Size(double.infinity, 48)),
                    ),
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.logout_rounded, size: 18),
                    label: hubButtonLabel(l10n.webSessionsSignOutAll),
                    onPressed: canAct ? _signOutAll : null,
                  ),
                  HubGap.sm,
                  Text(l10n.webSessionsClosedNote,
                      style: HubText.caption(context)),
                  HubGap.xs,
                  Text(l10n.webSessionsOldNote,
                      style: HubText.caption(context)),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _row(BuildContext context, WebSession s, bool canAct) {
    final l10n = context.l10n;
    final now = _now();
    final isHere = widget.isWeb && s.id == _service.currentSessionId;
    final details = [
      webSessionMethodLabel(l10n, s.method),
      if (s.createdAt != null)
        l10n.webSessionsSignedInOn(formatDdMm(s.createdAt!.toLocal())),
      if (s.lastSeen != null)
        l10n.webSessionsLastUsed(webSessionWhen(l10n, s.lastSeen!, now)),
    ].join(' · ');
    return SoftSurfaceCard(
      key: ValueKey('web-session-${s.id}'),
      padding: const EdgeInsets.symmetric(
          horizontal: HubSpacing.md, vertical: HubSpacing.sm),
      child: Row(
        children: [
          Icon(Icons.computer_rounded, color: AppTheme.muted(context)),
          const SizedBox(width: HubSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  webSessionDeviceName(l10n, s),
                  style: HubText.title(context),
                ),
                if (isHere)
                  Text(
                    l10n.webSessionsThisDevice,
                    style: HubText.caption(context)
                        .copyWith(color: AppTheme.primaryEmerald),
                  ),
                Text(details, style: HubText.caption(context)),
              ],
            ),
          ),
          TextButton(
            onPressed: canAct ? () => unawaited(_signOutOne(s)) : null,
            child: Text(l10n.accountSignOut),
          ),
        ],
      ),
    );
  }
}
