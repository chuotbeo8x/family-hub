import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/state/app_state.dart';
import '../../../core/sync/cloud_member_info.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import 'space_leave_dialogs.dart';

/// Dòng chữ nhỏ màu xám ở cuối trang Không gian: "Rời hoặc xoá nhà" /
/// "Rời hoặc xoá dòng họ". Cố ý kín đáo để không ai bấm nhầm (L-001).
class SpaceLeaveLink extends StatelessWidget {
  const SpaceLeaveLink({super.key, required this.space, required this.onTap});

  final AppSpace space;
  final VoidCallback onTap;

  static String labelFor(AppSpace space) =>
      space == AppSpace.clan ? 'Rời hoặc xoá dòng họ' : 'Rời hoặc xoá nhà';

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.center,
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: AppTheme.muted(context),
          textStyle: const TextStyle(
            fontSize: HubFontSize.caption,
            fontWeight: FontWeight.w500,
          ),
        ),
        onPressed: onTap,
        child: Text(labelFor(space), maxLines: 1, softWrap: false),
      ),
    );
  }
}

/// Bọc một lần gọi máy chủ trong luồng rời/xoá (xem [SpaceLeavePage.runFlow]).
typedef SpaceLeaveTracker = Future<T> Function<T>(Future<T> Function() action);

/// Trang riêng để rời hoặc xoá nhà / dòng họ. Quản trị duy nhất thì nút là
/// "Xoá ...", và phải gõ đúng tên mới xoá được (luồng [runLeaveSpaceFlow]).
class SpaceLeavePage extends StatefulWidget {
  const SpaceLeavePage({
    super.key,
    required this.space,
    required this.spaceName,
    required this.members,
    required this.myUid,
    required this.runFlow,
  });

  final AppSpace space;
  final String spaceName;
  final ValueListenable<List<CloudMemberInfo>?> members;
  final String? myUid;

  /// Chạy luồng rời/xoá với context của trang này. Bọc mỗi lần gọi máy chủ
  /// bằng `track` để nút hiện vòng quay chỉ khi đang chờ máy chủ, không phải
  /// lúc hộp thoại đang hỏi người dùng.
  final Future<void> Function(BuildContext context, SpaceLeaveTracker track)
      runFlow;

  @override
  State<SpaceLeavePage> createState() => _SpaceLeavePageState();
}

class _SpaceLeavePageState extends State<SpaceLeavePage> {
  bool _busy = false;
  int _remotePending = 0;

  Future<T> _track<T>(Future<T> Function() action) async {
    if (mounted) setState(() => _remotePending++);
    try {
      return await action();
    } finally {
      if (mounted) setState(() => _remotePending--);
    }
  }

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.runFlow(context, _track);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // Đã rời hoặc xoá xong: trang không còn việc gì, tự đóng.
    if (!mounted) return;
    final state = FamilyHubScope.maybeOf(context);
    final stillBound = state == null ||
        (widget.space == AppSpace.clan
            ? state.isClanCloudBound
            : state.isCloudBound);
    if (!stillBound) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final isClan = widget.space == AppSpace.clan;
    final noun = isClan ? 'dòng họ' : 'nhà';
    return Scaffold(
      appBar: AppBar(title: Text(SpaceLeaveLink.labelFor(widget.space))),
      body: ValueListenableBuilder<List<CloudMemberInfo>?>(
        valueListenable: widget.members,
        builder: (context, members, _) {
          final soloAdmin = isSoloAdminMemberList(members, uid: widget.myUid);
          return ListView(
            padding: hubPagePadding(context, top: HubSpacing.md, bottom: 32),
            children: [
              Text(
                widget.spaceName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: HubText.heading(context),
              ),
              HubGap.sm,
              Text(
                soloAdmin
                    ? 'Bạn là người duy nhất trong $noun này. Xoá $noun thì '
                        'mọi dữ liệu của $noun trên máy chủ mất hẳn, không '
                        'lấy lại được.'
                    : 'Rời $noun thì máy này không còn thấy dữ liệu của $noun. '
                        'Người khác trong $noun vẫn dùng bình thường. Muốn '
                        'quay lại thì xin mã mời mới.',
                style: HubText.body(context),
              ),
              if (!soloAdmin) ...[
                HubGap.xs,
                Text(
                  'Nếu bạn là quản trị duy nhất, app sẽ hỏi chọn người quản '
                  'lý thay trước khi rời.',
                  style: HubText.caption(context),
                ),
              ],
              HubGap.lg,
              OutlinedButton.icon(
                style: hubDangerOutlinedStyle(context).copyWith(
                  minimumSize:
                      const WidgetStatePropertyAll(Size(double.infinity, 48)),
                ),
                icon: _remotePending > 0
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        soloAdmin
                            ? Icons.delete_forever_rounded
                            : Icons.exit_to_app_rounded,
                        size: 18,
                      ),
                label: hubButtonLabel(
                  soloAdmin
                      ? (isClan ? 'Xoá họ' : 'Xoá nhà')
                      : (isClan ? 'Rời dòng họ' : 'Rời nhà'),
                ),
                onPressed: _busy ? null : _run,
              ),
            ],
          );
        },
      ),
    );
  }
}
