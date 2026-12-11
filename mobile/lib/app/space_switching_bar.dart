import 'package:flutter/material.dart';

import '../core/cloud/cloud_family_service.dart';
import '../core/l10n/app_locale.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/hub_components.dart';
import '../features/onboarding/presentation/sign_in_screen.dart'
    show cloudErrorMessage;

/// Thanh mảnh chạy ngang trên cùng nội dung trong lúc nhà vừa chọn còn đang
/// tải với máy chủ. Không che, không chặn bấm: màn hình đã sang nhà mới và
/// dùng được ngay với dữ liệu trên máy.
///
/// Phần chạy nền báo lỗi (vd. không còn là thành viên nhà đó) thì hiện một
/// dòng báo ở dưới.
class SpaceSwitchingBar extends StatefulWidget {
  const SpaceSwitchingBar({
    super.key,
    required this.family,
    required this.familyName,
  });

  final CloudFamilyService family;

  /// Tên nhà đang mở, để máy đọc màn hình nói "Đang chuyển sang …".
  final String familyName;

  @override
  State<SpaceSwitchingBar> createState() => _SpaceSwitchingBarState();
}

class _SpaceSwitchingBarState extends State<SpaceSwitchingBar> {
  @override
  void initState() {
    super.initState();
    widget.family.switchErrorListenable.addListener(_onError);
  }

  @override
  void didUpdateWidget(SpaceSwitchingBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.family != widget.family) {
      oldWidget.family.switchErrorListenable.removeListener(_onError);
      widget.family.switchErrorListenable.addListener(_onError);
    }
  }

  @override
  void dispose() {
    widget.family.switchErrorListenable.removeListener(_onError);
    super.dispose();
  }

  void _onError() {
    final error = widget.family.switchErrorListenable.value;
    if (error == null || !mounted) return;
    widget.family.clearSwitchError();
    final l10n = context.l10n;
    showHubSnackBar(
      context,
      l10n.spaceSwitchFailed(cloudErrorMessage(error, l10n)),
      icon: Icons.info_outline_rounded,
      accentColor: AppTheme.primaryAmber,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: widget.family.switchingListenable,
      builder: (context, switching, _) {
        if (!switching) return const SizedBox.shrink();
        return Semantics(
          liveRegion: true,
          label: context.l10n.spaceSwitching(widget.familyName),
          child: const LinearProgressIndicator(
            key: ValueKey('space_switching_bar'),
            minHeight: 2,
            backgroundColor: Colors.transparent,
          ),
        );
      },
    );
  }
}
