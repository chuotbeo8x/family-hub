import 'dart:async';

import 'package:flutter/material.dart';

import '../core/l10n/app_locale.dart';
import '../core/theme/app_theme.dart';

/// Hiện ngay một hộp "Đang chuyển sang …" rồi mới chạy [action].
///
/// Đổi sang nhà khác phải hỏi máy chủ và tải dữ liệu nhà đó, mất vài giây.
/// Hộp này cho người dùng thấy app đã nhận lần bấm, và chặn bấm thêm trong lúc
/// chờ. Hộp tự đóng khi [action] xong, kể cả khi lỗi (lỗi được ném lại).
Future<void> runSpaceSwitchWithProgress(
  BuildContext context, {
  required String title,
  required Future<void> Function() action,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  var open = true;
  unawaited(
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: SpaceSwitchProgressDialog(title: title),
      ),
    ).whenComplete(() => open = false),
  );
  try {
    await action();
  } finally {
    if (open && navigator.mounted) navigator.pop();
  }
}

/// Hộp nhỏ có vòng quay và dòng "Đang chuyển sang …".
class SpaceSwitchProgressDialog extends StatelessWidget {
  const SpaceSwitchProgressDialog({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: const ValueKey('space_switch_progress'),
      backgroundColor: AppTheme.cardColor(context),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: HubRadius.lgAll),
      child: Padding(
        padding: const EdgeInsets.all(HubSpacing.lg),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const SizedBox(width: HubSpacing.md),
            Flexible(
              child: Text(
                context.l10n.spaceSwitching(title),
                style: TextStyle(
                  fontSize: HubFontSize.body,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.ink(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
