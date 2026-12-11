import 'package:flutter/material.dart';

import '../../../core/l10n/app_locale.dart';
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

/// Server level ('senior' is a family viewer) shown with the shared
/// [SpaceAccessLevelX.labelFor] names.
String _roleSubtitle(AppSpace space, String level, AppLocalizations l10n) {
  final access = switch (level) {
    'admin' => SpaceAccessLevel.admin,
    'manager' => SpaceAccessLevel.manager,
    'viewer' => SpaceAccessLevel.viewer,
    'senior' when space == AppSpace.family => SpaceAccessLevel.viewer,
    _ => SpaceAccessLevel.member,
  };
  return access.labelFor(space, l10n);
}

Future<bool> _showSingleLineConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  String? cancelLabel,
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
          child: hubButtonLabel(cancelLabel ?? ctx.l10n.commonCancel),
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
      title: isFamily ? context.l10n.spaceLeaveFamilyTitle : context.l10n.spaceLeaveClanTitle,
      message: isFamily
          ? context.l10n.spaceLeaveFamilyMessage
          : context.l10n.spaceLeaveClanMessage,
      confirmLabel: isFamily ? context.l10n.spaceLeaveFamily : context.l10n.spaceLeaveClan,
      filledDanger: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await onLeave();
      if (context.mounted) {
        showHubSnackBar(
          context,
          isFamily ? context.l10n.spaceLeftFamily : context.l10n.spaceLeftClan,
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
        label: m.name.trim().isNotEmpty ? m.name.trim() : context.l10n.roleMember,
        subtitle: _roleSubtitle(space, m.level, context.l10n),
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
        ? context.l10n.spacePickFamilyAdmin
        : context.l10n.spacePickClanAdmin,
    options: options,
    selectedValue: null,
    searchHint: context.l10n.spaceSearchMember,
  );
  if (picked == null || picked.value == null || !context.mounted) return;

  final successor = picked.value!;
  final successorName =
      successor.name.trim().isNotEmpty ? successor.name.trim() : context.l10n.roleMember;

  final confirmed = await _showSingleLineConfirmDialog(
    context: context,
    title: isFamily
        ? context.l10n.spaceHandOverFamilyTitle(successorName)
        : context.l10n.spaceHandOverClanTitle(successorName),
    message: isFamily
        ? context.l10n.spaceHandOverFamilyMessage(successorName)
        : context.l10n.spaceHandOverClanMessage(successorName),
    confirmLabel: context.l10n.spaceHandOverAndLeave,
    filledDanger: true,
  );
  if (!confirmed || !context.mounted) return;

  try {
    await onLeave(successorUid: successor.uid);
    if (context.mounted) {
      showHubSnackBar(
        context,
        isFamily
            ? context.l10n.spaceHandedOverFamily(successorName)
            : context.l10n.spaceHandedOverClan(successorName),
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
  final defaultName = isFamily ? 'Gia đình' : 'Dòng họ'; // l10n-ignore: saved default name
  final expectedName = (serverName != null && serverName.isNotEmpty)
      ? serverName
      : (localName.isNotEmpty ? localName : defaultName);

  final step1 = await _showSingleLineConfirmDialog(
    context: context,
    title: isFamily ? context.l10n.spaceDeleteFamilyTitle : context.l10n.spaceDeleteClanTitle,
    message: isFamily
        ? context.l10n.spaceDeleteFamilyMessage
        : context.l10n.spaceDeleteClanMessage,
    confirmLabel: context.l10n.commonContinue,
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
        isFamily ? context.l10n.spaceDeletedFamily : context.l10n.spaceDeletedClan,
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
    final l10n = context.l10n;
    final actionLabel = isFamily ? l10n.spaceDeleteFamily : l10n.spaceDeleteClan;
    final title = isFamily ? l10n.spaceConfirmDeleteFamily : l10n.spaceConfirmDeleteClan;
    final fieldLabel = isFamily ? l10n.spaceFamilyName : l10n.commonClanName;
    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.spaceTypeNameToDelete(widget.expectedName),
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
          child: hubButtonLabel(l10n.commonCancel),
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
