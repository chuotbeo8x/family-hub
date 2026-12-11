import 'package:flutter/widgets.dart';

import '../l10n/app_locale.dart';
import '../state/app_state.dart';

/// Câu báo cho người dùng biết phải chờ bao lâu khi PIN ứng dụng đang bị khoá
/// do nhập sai nhiều lần; `null` khi không khoá.
String? appPinLockMessage(BuildContext context, FamilyHubState state) {
  final left = state.appPinLockRemaining;
  if (left <= Duration.zero) return null;
  final seconds = (left.inMilliseconds / 1000).ceil();
  if (seconds < 60) return context.l10n.appPinLockedSeconds(seconds);
  return context.l10n.appPinLockedMinutes((seconds / 60).ceil());
}
