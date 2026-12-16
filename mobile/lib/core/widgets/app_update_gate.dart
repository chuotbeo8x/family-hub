/// Màn chặn khi bản app quá cũ (DEC-035). Bọc toàn bộ app: cần cập nhật thì
/// chỉ hiện màn này, không vào được phần nào khác.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../cloud/app_update_policy.dart';
import '../l10n/app_locale.dart';
import '../theme/app_theme.dart';
import 'hub_components.dart';

class AppUpdateGate extends StatefulWidget {
  const AppUpdateGate({super.key, required this.policy, required this.child});

  /// Null: không kiểm (máy chưa có Firebase, nền tảng chưa hỗ trợ, test).
  final AppUpdatePolicy? policy;
  final Widget child;

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate> {
  StreamSubscription<Map<String, dynamic>?>? _sub;
  bool _required = false;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(AppUpdateGate old) {
    super.didUpdateWidget(old);
    if (old.policy != widget.policy) {
      unawaited(_sub?.cancel());
      _sub = null;
      _required = false;
      _listen();
    }
  }

  void _listen() {
    final policy = widget.policy;
    if (policy == null) return;
    _sub = policy.config.listen(
      (data) {
        final need = policy.requiresUpdate(data);
        if (need != _required && mounted) setState(() => _required = need);
      },
      // Lỗi đọc (mất mạng, luật cũ): giữ nguyên trạng thái, không chặn oan.
      onError: (Object _) {},
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final policy = widget.policy;
    if (!_required || policy == null) return widget.child;
    return UpdateRequiredScreen(
      platform: policy.platform,
      onUpdate: policy.openUpdate,
    );
  }
}

class UpdateRequiredScreen extends StatelessWidget {
  const UpdateRequiredScreen({
    super.key,
    required this.platform,
    required this.onUpdate,
  });

  final UpdatePlatform platform;
  final Future<void> Function() onUpdate;

  @override
  Widget build(BuildContext context) {
    final web = platform == UpdatePlatform.web;
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      child: Scaffold(
        key: const ValueKey('update_required_screen'),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(HubSpacing.lg),
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: HubBreakpoints.maxFormWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.system_update_rounded,
                      size: 56,
                      color: scheme.primary,
                    ),
                    HubGap.lg,
                    Text(
                      web
                          ? context.l10n.updateTitleWeb
                          : context.l10n.updateTitleApp,
                      style: HubText.display(context),
                      textAlign: TextAlign.center,
                    ),
                    HubGap.sm,
                    Text(
                      web
                          ? context.l10n.updateBodyWeb
                          : context.l10n.updateBodyApp,
                      style: HubText.body(context),
                      textAlign: TextAlign.center,
                    ),
                    HubGap.xl,
                    HubButton(
                      key: const ValueKey('update_required_action'),
                      label: web
                          ? context.l10n.updateReloadPage
                          : context.l10n.updateOpenPlay,
                      icon: web
                          ? Icons.refresh_rounded
                          : Icons.open_in_new_rounded,
                      expand: true,
                      size: HubButtonSize.lg,
                      onPressed: onUpdate,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
