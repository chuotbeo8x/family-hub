import 'package:flutter/material.dart';

import '../../../core/state/app_state.dart';
import '../../../core/sync/cloud_member_info.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../onboarding/presentation/sign_in_screen.dart';

/// Kiểm tra nhanh dựa trên danh sách thành viên đã đồng bộ xem tài khoản hiện
/// tại có phải quản trị viên duy nhất và chỉ còn 1 mình trong không gian không.
bool isSoloAdminMemberList(
  List<CloudMemberInfo>? members, {
  required String? uid,
}) {
  if (uid == null || uid.isEmpty || members == null) {
    return false;
  }
  return members.length == 1 &&
      members.first.uid == uid &&
      members.first.level == 'admin';
}

int _successorPriority(String level) => switch (level) {
      'manager' => 0,
      'member' => 1,
      'senior' => 2,
      'viewer' => 3,
      _ => 1,
    };

String _roleSubtitle(AppSpace space, String level) {
  if (space == AppSpace.clan) {
    return switch (level) {
      'admin' => 'Quản trị viên số',
      'manager' => 'Biên tập viên chi',
      'viewer' => 'Chỉ xem',
      _ => 'Thành viên họ',
    };
  }
  return switch (level) {
    'admin' => 'Quản trị',
    'manager' => 'Đồng quản trị',
    'senior' => 'Cần chăm sóc / Chỉ xem',
    'viewer' => 'Chỉ xem',
    _ => 'Thành viên',
  };
}

Future<bool> _showSingleLineConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Huỷ',
  bool filledDanger = true,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(message)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: hubButtonLabel(cancelLabel),
        ),
        if (filledDanger)
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.loveRoseDark,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: hubButtonLabel(confirmLabel),
          )
        else
          OutlinedButton(
            style: hubDangerOutlinedStyle(ctx),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: hubButtonLabel(confirmLabel),
          ),
      ],
    ),
  );
  return confirmed == true;
}

/// Luồng khi người dùng bấm nút `Rời nhà` / `Rời dòng họ`:
/// 1. Tải danh sách thành viên mới nhất từ server.
/// 2. Nếu chỉ còn một mình là quản trị -> chuyển thẳng sang luồng Xoá nhà / Xoá họ.
/// 3. Nếu không phải quản trị duy nhất -> mở hộp thoại xác nhận rời bình thường.
/// 4. Nếu là quản trị duy nhất và còn người khác -> mở sheet chọn người quản
///    lý thay, xác nhận lần cuối rồi trao quyền và rời.
Future<void> runLeaveSpaceFlow({
  required BuildContext context,
  required AppSpace space,
  required FamilyHubState state,
  required Future<List<CloudMemberInfo>> Function() fetchServerMembers,
  required Future<String?> Function({bool requireOnline}) fetchServerSpaceName,
  required Future<void> Function({String? successorUid}) onLeave,
  required Future<void> Function({required String confirmName}) onDelete,
}) async {
  final List<CloudMemberInfo> members;
  try {
    members = await fetchServerMembers();
  } catch (e) {
    if (context.mounted) {
      showHubSnackBar(context, cloudErrorMessage(e));
    }
    return;
  }
  if (!context.mounted) return;
  await _dispatchMemberBasedLeaveOrDelete(
    context: context,
    space: space,
    state: state,
    members: members,
    fetchServerSpaceName: fetchServerSpaceName,
    onLeave: onLeave,
    onDelete: onDelete,
  );
}

/// Luồng khi người dùng bấm nút `Xoá nhà` / `Xoá họ`:
/// Kiểm tra danh sách thành viên mới nhất từ server trước; nếu vừa có thành
/// viên mới vào hoặc đổi quyền, chuyển thẳng sang luồng rời / chọn người quản
/// lý thay thay vì bắt nhập qua 2 hộp thoại xoá.
Future<void> runDeleteSpaceFlow({
  required BuildContext context,
  required AppSpace space,
  required FamilyHubState state,
  required Future<List<CloudMemberInfo>> Function() fetchServerMembers,
  required Future<String?> Function({bool requireOnline}) fetchServerSpaceName,
  required Future<void> Function({String? successorUid}) onLeave,
  required Future<void> Function({required String confirmName}) onDelete,
}) async {
  final List<CloudMemberInfo> members;
  try {
    members = await fetchServerMembers();
  } catch (e) {
    if (context.mounted) {
      showHubSnackBar(context, cloudErrorMessage(e));
    }
    return;
  }
  if (!context.mounted) return;
  await _dispatchMemberBasedLeaveOrDelete(
    context: context,
    space: space,
    state: state,
    members: members,
    fetchServerSpaceName: fetchServerSpaceName,
    onLeave: onLeave,
    onDelete: onDelete,
  );
}

Future<void> _dispatchMemberBasedLeaveOrDelete({
  required BuildContext context,
  required AppSpace space,
  required FamilyHubState state,
  required List<CloudMemberInfo> members,
  required Future<String?> Function({bool requireOnline}) fetchServerSpaceName,
  required Future<void> Function({String? successorUid}) onLeave,
  required Future<void> Function({required String confirmName}) onDelete,
}) async {
  final isFamily = space == AppSpace.family;
  final uid = state.authAccount.cloudUid;
  CloudMemberInfo? me;
  final others = <CloudMemberInfo>[];
  for (final m in members) {
    if (uid != null && m.uid == uid) {
      me = m;
    } else {
      others.add(m);
    }
  }

  final isMeAdmin = me != null && me.level == 'admin';
  final hasOtherAdmin = others.any((m) => m.level == 'admin');

  if (isMeAdmin && others.isEmpty) {
    await _runDeleteSpaceConfirmation(
      context: context,
      space: space,
      state: state,
      fetchServerSpaceName: fetchServerSpaceName,
      onDelete: onDelete,
    );
    return;
  }

  if (!isMeAdmin || hasOtherAdmin) {
    final ok = await _showSingleLineConfirmDialog(
      context: context,
      title: isFamily ? 'Rời nhà?' : 'Rời dòng họ?',
      message: isFamily
          ? 'Bạn sẽ không còn xem hay đồng bộ dữ liệu của nhà này nữa. Dữ liệu cá nhân và Két trên máy vẫn giữ lại.'
          : 'Dữ liệu dòng họ trên máy này sẽ được xoá. Gia đình và mục Cá nhân giữ nguyên.',
      confirmLabel: isFamily ? 'Rời nhà' : 'Rời dòng họ',
      filledDanger: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await onLeave();
      if (context.mounted) {
        showHubSnackBar(
          context,
          isFamily ? 'Đã rời nhà.' : 'Đã rời dòng họ.',
        );
      }
    } catch (e) {
      if (context.mounted) {
        showHubSnackBar(context, cloudErrorMessage(e));
      }
    }
    return;
  }

  final sortedOthers = [...others]..sort((a, b) {
      final byRole =
          _successorPriority(a.level).compareTo(_successorPriority(b.level));
      if (byRole != 0) return byRole;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

  final options = [
    for (final m in sortedOthers)
      HubSelectOption<CloudMemberInfo>(
        value: m,
        label: m.name.trim().isNotEmpty ? m.name.trim() : 'Thành viên',
        subtitle: _roleSubtitle(space, m.level),
        icon: (m.level == 'senior' || m.level == 'viewer')
            ? Icons.visibility_outlined
            : Icons.person_rounded,
        color: m.level == 'manager'
            ? AppTheme.accentIndigo
            : ((m.level == 'senior' || m.level == 'viewer')
                ? AppTheme.inkSecondary
                : AppTheme.primaryEmerald),
      ),
  ];

  final picked = await showHubSelectSheet<CloudMemberInfo>(
    context: context,
    title: isFamily
        ? 'Chọn người quản lý nhà thay bạn'
        : 'Chọn người quản lý họ thay bạn',
    options: options,
    selectedValue: null,
    searchHint: 'Tìm thành viên',
  );
  if (picked == null || picked.value == null || !context.mounted) return;

  final successor = picked.value!;
  final successorName =
      successor.name.trim().isNotEmpty ? successor.name.trim() : 'Thành viên';

  final confirmed = await _showSingleLineConfirmDialog(
    context: context,
    title: isFamily
        ? 'Trao quyền quản lý cho $successorName và rời nhà?'
        : 'Trao quyền quản lý cho $successorName và rời dòng họ?',
    message: isFamily
        ? 'Sau khi rời, $successorName sẽ thành quản trị viên của nhà. Dữ liệu cá nhân và Két trên máy vẫn giữ lại.'
        : 'Sau khi rời, $successorName sẽ thành quản trị viên số của dòng họ. Gia đình và mục Cá nhân trên máy vẫn giữ lại.',
    confirmLabel: 'Trao quyền và rời',
    filledDanger: true,
  );
  if (!confirmed || !context.mounted) return;

  try {
    await onLeave(successorUid: successor.uid);
    if (context.mounted) {
      showHubSnackBar(
        context,
        isFamily
            ? 'Đã trao quyền quản lý cho $successorName và rời nhà.'
            : 'Đã trao quyền quản lý cho $successorName và rời dòng họ.',
      );
    }
  } catch (e) {
    if (context.mounted) {
      showHubSnackBar(context, cloudErrorMessage(e));
    }
  }
}

/// Luồng xoá vĩnh viễn không gian gồm 2 bước:
/// 1. Cảnh báo các dữ liệu sẽ mất trên máy chủ và các phần giữ lại trên máy.
/// 2. Nhập chính xác tên nhà / dòng họ hiện tại mới mở khoá nút Xoá.
Future<void> _runDeleteSpaceConfirmation({
  required BuildContext context,
  required AppSpace space,
  required FamilyHubState state,
  required Future<String?> Function({bool requireOnline}) fetchServerSpaceName,
  required Future<void> Function({required String confirmName}) onDelete,
}) async {
  final isFamily = space == AppSpace.family;
  final String? serverName;
  try {
    serverName = await fetchServerSpaceName(requireOnline: true);
  } catch (e) {
    if (context.mounted) {
      showHubSnackBar(context, cloudErrorMessage(e));
    }
    return;
  }
  if (!context.mounted) return;

  final localName = state.spaceSettings(space).name.trim();
  final defaultName = isFamily ? 'Gia đình' : 'Dòng họ';
  final expectedName = (serverName != null && serverName.isNotEmpty)
      ? serverName
      : (localName.isNotEmpty ? localName : defaultName);

  final step1 = await _showSingleLineConfirmDialog(
    context: context,
    title: isFamily ? 'Xoá nhà?' : 'Xoá họ?',
    message: isFamily
        ? 'Toàn bộ dữ liệu đồng bộ của nhà trên máy chủ, mã mời và ảnh trong nhà sẽ bị xoá vĩnh viễn và không thể khôi phục.\n\nDữ liệu Cá nhân, Két và Dòng họ trên máy này vẫn được giữ lại.'
        : 'Toàn bộ dữ liệu đồng bộ của dòng họ trên máy chủ, mã mời họ và ảnh trong họ sẽ bị xoá vĩnh viễn và không thể khôi phục.\n\nDữ liệu Cá nhân, Két và Gia đình trên máy này vẫn được giữ lại.',
    confirmLabel: 'Tiếp tục',
    cancelLabel: 'Huỷ',
    filledDanger: false,
  );
  if (!step1 || !context.mounted) return;

  final confirmedName = await showDialog<String>(
    context: context,
    builder: (_) => _DeleteSpaceConfirmDialog(
      space: space,
      expectedName: expectedName,
    ),
  );
  if (confirmedName == null || !context.mounted) return;

  try {
    await onDelete(confirmName: confirmedName);
    if (context.mounted) {
      showHubSnackBar(
        context,
        isFamily ? 'Đã xoá nhà.' : 'Đã xoá họ.',
      );
    }
  } catch (e) {
    if (context.mounted) {
      showHubSnackBar(context, cloudErrorMessage(e));
    }
  }
}

class _DeleteSpaceConfirmDialog extends StatefulWidget {
  const _DeleteSpaceConfirmDialog({
    required this.space,
    required this.expectedName,
  });

  final AppSpace space;
  final String expectedName;

  @override
  State<_DeleteSpaceConfirmDialog> createState() =>
      _DeleteSpaceConfirmDialogState();
}

class _DeleteSpaceConfirmDialogState extends State<_DeleteSpaceConfirmDialog> {
  late final TextEditingController _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get _matches =>
      normalizeVietnameseNfc(_ctrl.text).trim().toLowerCase() ==
      normalizeVietnameseNfc(widget.expectedName).trim().toLowerCase();

  @override
  Widget build(BuildContext context) {
    final isFamily = widget.space == AppSpace.family;
    final actionLabel = isFamily ? 'Xoá nhà' : 'Xoá họ';
    final title = isFamily ? 'Xác nhận xoá nhà' : 'Xác nhận xoá họ';
    final fieldLabel = isFamily ? 'Tên nhà' : 'Tên dòng họ';
    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Nhập chính xác tên "${widget.expectedName}" để xác nhận xoá vĩnh viễn.',
              style: HubText.bodySmall(context),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: _ctrl,
              decoration: InputDecoration(
                labelText: fieldLabel,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: hubButtonLabel('Huỷ'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.loveRoseDark,
            foregroundColor: Colors.white,
            side: BorderSide(
              color: _matches
                  ? AppTheme.loveRose
                  : AppTheme.loveRose.withValues(alpha: 0.25),
            ),
          ),
          onPressed: _matches
              ? () => Navigator.of(context)
                  .pop(normalizeVietnameseNfc(_ctrl.text).trim())
              : null,
          child: hubButtonLabel(actionLabel),
        ),
      ],
    );
  }
}
