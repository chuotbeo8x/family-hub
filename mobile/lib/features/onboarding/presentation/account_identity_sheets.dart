import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/widgets/usage_limit_sheet.dart';
import '../../../core/cloud/usage_limits.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/cloud/cloud_clan_service.dart';
import '../../../core/cloud/cloud_family_service.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/widgets/qr_scan_screen.dart';
import '../../../core/widgets/hub_select.dart';
import '../../settings/presentation/account_sync_section.dart';
import '../../settings/presentation/clan_cloud_section.dart';
import 'sign_in_screen.dart';
import '../../../core/utils/hub_clock.dart';
import '../../genealogy/presentation/person_account_link.dart';

/// Xin quyền thông báo trực tiếp bằng hộp thoại của hệ điều hành (đúng 1 lần)
/// và đăng ký token FCM sau khi vào/tạo nhà hoặc bắt đầu dùng app.
/// Bỏ qua khi đang ở bản Dùng thử.
Future<void> requestNotificationPermissionAfterCloudJoin(
  CloudServices? cloud,
  FamilyHubState state,
) async {
  if (state.isExploreMode) return;
  final uid = cloud?.auth.currentUser?.uid ?? state.authAccount.cloudUid;
  if (cloud?.push != null && uid != null && uid.isNotEmpty) {
    final granted = await cloud!.push!.requestPermissionAndRegister(
      uid: uid,
      settings: state.appSettings,
    );
    if (granted) {
      await state.requestNotificationPermissionIfNeeded();
    }
    return;
  }
  await state.requestNotificationPermissionIfNeeded();
}

/// Compact semantic badge showing a Person's lifecycle state (Claimed / Invited / Managed / Deceased).
class PersonLifecycleBadge extends StatelessWidget {
  final PersonLifecycleStatus status;
  final bool compact;

  const PersonLifecycleBadge({
    super.key,
    required this.status,
    this.compact = true,
  });

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (status) {
      PersonLifecycleStatus.claimed => (
          AppTheme.primaryEmerald,
          Icons.verified_user_rounded
        ),
      PersonLifecycleStatus.invited => (
          AppTheme.accentSky,
          Icons.mark_email_unread_rounded
        ),
      PersonLifecycleStatus.managed => (
          AppTheme.primaryAmber,
          Icons.manage_accounts_rounded
        ),
      PersonLifecycleStatus.deceased => (
          AppTheme.inkMuted,
          Icons.local_florist_rounded
        ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? HubSpacing.xs : HubSpacing.sm,
        vertical: compact ? HubSpacing.xxs : HubSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: AppTheme.tintSurface(context, color),
        borderRadius: HubRadius.pillAll,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 12 : 14, color: color),
          const SizedBox(width: HubSpacing.xxs),
          Text(
            status.label,
            style: TextStyle(
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.isDark(context)
                  ? color.withValues(alpha: 0.95)
                  : color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Crisp deterministic visual QR-matrix card rendered with CustomPainter (zero native bloat).
class VisualInviteQrBox extends StatelessWidget {
  final String code;
  final Color accentColor;
  final double size;

  const VisualInviteQrBox({
    super.key,
    required this.code,
    this.accentColor = AppTheme.primaryEmerald,
    this.size = 168,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(HubSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: HubRadius.mdAll,
        border: Border.all(color: accentColor.withValues(alpha: 0.25), width: 1.5),
        boxShadow: AppTheme.softShadow,
      ),
      // A real QR the other phone can scan ("Quét mã QR" in Nhập mã mời).
      child: QrImageView(
        data: inviteQrPayload(code),
        size: size,
        padding: EdgeInsets.zero,
        backgroundColor: Colors.white,
        eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: AppTheme.primaryDeepPine),
        dataModuleStyle: const QrDataModuleStyle(
            dataModuleShape: QrDataModuleShape.square, color: AppTheme.primaryDeepPine),
      ),
    );
  }
}

Widget _buildAdaptiveSheetBody(
  BuildContext ctx, {
  required String title,
  required String subtitle,
  required List<Widget> children,
}) {
  if (!ctx.hubUsesDialogOverlay) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(ctx).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HubSheetHandle(),
            const SizedBox(height: HubSpacing.md),
            Text(
              title,
              style: TextStyle(
                fontSize: HubFontSize.title,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink(ctx),
              ),
            ),
            const SizedBox(height: HubSpacing.xxs),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: HubFontSize.small,
                height: 1.4,
                color: AppTheme.muted(ctx),
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }

  return Padding(
    padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: HubFontSize.title,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink(ctx),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      height: 1.4,
                      color: AppTheme.muted(ctx),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: HubSpacing.xs),
            IconButton(
              tooltip: 'Đóng',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    ),
  );
}


/// Generates & shares Direct 1-1 Invite, Group Invite, or Senior Companion QR Pairing (`SR-XXXX` offline, or 6-char cloud code when bound).
Future<void> showCreateInviteSheet(
  BuildContext context,
  FamilyHubState state, {
  required AppSpace space,
  SpaceMember? directMember,
  bool seniorPairing = false,
}) async {
  final cloud = CloudScope.maybeOf(context);
  final useCloudFamily =
      space == AppSpace.family && state.isCloudBound && cloud != null;

  var isSenior = seniorPairing && space != AppSpace.clan;
  String? selectedPersonId = directMember?.effectivePersonId;
  SpaceAccessLevel presetLevel = SpaceAccessLevel.member;
  SpaceInvite? generated;
  String? generatedCloudCode;
  String? generatedTargetName;
  bool generatedCloudSenior = false;
  bool generatedCloudDirect = false;
  bool createBusy = false;
  String? createError;

  // Auto-generate immediately if directMember was provided in local-only mode.
  if (directMember != null && !useCloudFamily) {
    generated = state.createSpaceInvite(
      space: space,
      targetPersonId: directMember.effectivePersonId,
      targetPersonName: directMember.name,
      presetAccessLevel: directMember.accessLevel,
      isSeniorPairing: isSenior,
    );
  }

  final members = state.spaceSettings(space).members;
  final inviteablePersons = members
      .where((m) {
        if (useCloudFamily && m.effectivePersonId == state.myPersonId) {
          return false;
        }
        final p = state.personForId(m.effectivePersonId);
        return p == null || p.isAlive;
      })
      .toList();

  await showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: HubBreakpoints.maxFormWidth,
    backgroundColor: AppTheme.cardColor(context),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final accent = useCloudFamily
            ? AppTheme.primaryEmerald
            : (isSenior
                ? AppTheme.primaryAmber
                : state.spaceSettings(space).accentColor);
        final activeInvites = useCloudFamily
            ? const <SpaceInvite>[]
            : state.spaceInvites
                .where((i) => i.spaceType == space && i.isValidAt(hubNow()))
                .toList();

        String? resolveSelectedName(String? pid) {
          if (pid == null || pid.isEmpty) return null;
          final pName = state.personForId(pid)?.fullName.trim() ?? '';
          if (pName.isNotEmpty) return pName;
          final mName = members
                  .where((m) => m.effectivePersonId == pid)
                  .firstOrNull
                  ?.name
                  .trim() ??
              '';
          return mName.isNotEmpty ? mName : null;
        }

        Future<void> handleCreateInvite() async {
          if (useCloudFamily) {
            if (createBusy) return;
            setSheetState(() {
              createBusy = true;
              createError = null;
            });
            try {
              final cleanTargetId = selectedPersonId?.trim();
              final hasTargetPerson =
                  cleanTargetId != null && cleanTargetId.isNotEmpty;
              final targetName =
                  hasTargetPerson ? resolveSelectedName(cleanTargetId) : null;
              // Máy ông bà không tính vào số người của nhà.
              final fid = state.cloudFamilyId;
              if (!isSenior &&
                  fid != null &&
                  await stopIfOverLimit(
                      ctx, (l) => l.checkInvite(LimitSpace.family, fid))) {
                return;
              }
              final code = await cloud.family.createInviteCode(
                ttl: isSenior
                    ? const Duration(minutes: 30)
                    : const Duration(days: 7),
                maxUses: (isSenior || hasTargetPerson) ? 1 : 10,
                presetLevel: isSenior ? 'senior' : 'member',
                targetPersonId: hasTargetPerson ? cleanTargetId : null,
                targetName: targetName,
              );
              if (!ctx.mounted) return;
              HubHaptics.medium();
              setSheetState(() {
                generatedCloudCode = code;
                generatedTargetName = targetName;
                generatedCloudSenior = isSenior;
                generatedCloudDirect = hasTargetPerson;
              });
            } catch (e) {
              if (ctx.mounted) {
                setSheetState(() => createError = cloudErrorMessage(e));
              }
            } finally {
              if (ctx.mounted) {
                setSheetState(() => createBusy = false);
              }
            }
            return;
          }

          if (isSenior && selectedPersonId == null) {
            showHubSnackBar(
              ctx,
              'Chọn ông hoặc bà trước.',
              icon: Icons.info_outline_rounded,
              accentColor: AppTheme.primaryAmber,
            );
            return;
          }
          final targetName = resolveSelectedName(selectedPersonId);
          final inv = state.createSpaceInvite(
            space: space,
            targetPersonId: selectedPersonId,
            targetPersonName: targetName,
            presetAccessLevel: presetLevel,
            isSeniorPairing: isSenior,
          );
          HubHaptics.medium();
          setSheetState(() => generated = inv);
        }

        final displayCode =
            useCloudFamily ? generatedCloudCode : generated?.code;
        final displaySenior =
            useCloudFamily ? generatedCloudSenior : (generated?.isSeniorPairing ?? false);
        final displayTargetName =
            useCloudFamily ? generatedTargetName : generated?.targetPersonName;
        final spaceTitle = state.spaceTitleFor(space);

        return _buildAdaptiveSheetBody(
          ctx,
          title: isSenior
              ? 'Ghép máy cho ông bà'
              : directMember != null
                  ? 'Mời ${directMember.name} nhận hồ sơ'
                  : 'Mời vào $spaceTitle',
          subtitle: isSenior
              ? 'Mã dùng trong 30 phút, không cần mật khẩu.'
              : 'Mời một người hoặc tạo mã cho cả nhóm.',
          children: [
            const SizedBox(height: HubSpacing.sm),
                if (directMember == null) ...[
                  if (space != AppSpace.clan)
                    HubChoiceChips<bool>(
                      label: 'Chế độ mời',
                      value: isSenior,
                      accentColor:
                          useCloudFamily ? AppTheme.primaryEmerald : null,
                      options: const [
                        HubSelectOption(
                          value: false,
                          label: 'Mời thành viên',
                          icon: Icons.group_add_rounded,
                        ),
                        HubSelectOption(
                          value: true,
                          label: 'Ghép máy Ông/Bà',
                          icon: Icons.elderly_rounded,
                        ),
                      ],
                      onChanged: (v) => setSheetState(() {
                        isSenior = v;
                        generated = null;
                        generatedCloudCode = null;
                        generatedCloudDirect = false;
                        createError = null;
                        if (!useCloudFamily &&
                            isSenior &&
                            selectedPersonId == null &&
                            inviteablePersons.isNotEmpty) {
                          selectedPersonId =
                              inviteablePersons.last.effectivePersonId;
                        }
                      }),
                    ),
                  if (inviteablePersons.isNotEmpty) ...[
                    if (space != AppSpace.clan)
                      const SizedBox(height: HubSpacing.sm),
                    HubSelectField<String>(
                      label: isSenior
                          ? 'Chọn hồ sơ của Ông/Bà'
                          : 'Gắn sẵn hồ sơ (tuỳ chọn)',
                      placeholder: isSenior
                          ? (useCloudFamily
                              ? 'Tạo mới khi ông bà nhập mã (tuỳ chọn)'
                              : 'Chọn Ông/Bà cần ghép máy')
                          : 'Mã cho cả nhóm',
                      value: selectedPersonId,
                      allowClear: useCloudFamily || !isSenior,
                      clearLabel: isSenior && useCloudFamily
                          ? 'Không gắn sẵn hồ sơ'
                          : 'Mã cho cả nhóm',
                      leadingIcon: Icons.badge_rounded,
                      options: inviteablePersons
                          .map((m) => HubSelectOption<String>(
                                value: m.effectivePersonId,
                                label: m.name,
                                subtitle:
                                    '${state.relativeRelationFor(m.effectivePersonId, fallback: m.relation)} • ${state.personForId(m.effectivePersonId)?.lifecycleStatus.label ?? 'Quản lý hộ'}',
                                icon: Icons.person_rounded,
                              ))
                          .toList(),
                      onChanged: (v) => setSheetState(() {
                        selectedPersonId = v;
                        generated = null;
                        generatedCloudCode = null;
                        generatedCloudDirect = false;
                      }),
                    ),
                  ],
                  if (!useCloudFamily && !isSenior && selectedPersonId == null) ...[
                    if (space != AppSpace.clan || inviteablePersons.isNotEmpty)
                      const SizedBox(height: HubSpacing.sm),
                    HubChoiceChips<SpaceAccessLevel>(
                      label: 'Quyền khi vào',
                      value: presetLevel,
                      options: [
                        HubSelectOption(
                          value: SpaceAccessLevel.member,
                          label: SpaceAccessLevel.member.shortLabelFor(space),
                        ),
                        HubSelectOption(
                          value: SpaceAccessLevel.manager,
                          label: SpaceAccessLevel.manager.shortLabelFor(space),
                        ),
                        HubSelectOption(
                          value: SpaceAccessLevel.viewer,
                          label: SpaceAccessLevel.viewer.shortLabelFor(space),
                        ),
                      ],
                      onChanged: (v) => setSheetState(() => presetLevel = v),
                    ),
                  ],
                ],
                if (createError != null) ...[
                  const SizedBox(height: HubSpacing.sm),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color: AppTheme.accentText(ctx, AppTheme.loveRose),
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      Expanded(
                        child: Text(
                          createError!,
                          style: TextStyle(
                            fontSize: HubFontSize.small,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.accentText(ctx, AppTheme.loveRose),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (directMember == null || useCloudFamily) ...[
                  const SizedBox(height: HubSpacing.sm),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    icon: createBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.qr_code_2_rounded),
                    label: hubButtonLabel(
                      isSenior ? 'Tạo mã ghép máy' : 'Tạo mã mời',
                    ),
                    onPressed: createBusy ? null : handleCreateInvite,
                  ),
                ],
                if (displayCode != null) ...[
                  const SizedBox(height: HubSpacing.md),
                  Container(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    decoration: BoxDecoration(
                      color: AppTheme.tintSurface(ctx, accent),
                      borderRadius: HubRadius.mdAll,
                      border: Border.all(color: accent.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      children: [
                        VisualInviteQrBox(
                          code: displayCode,
                          accentColor: accent,
                        ),
                        const SizedBox(height: HubSpacing.sm),
                        SelectableText(
                          displayCode,
                          key: useCloudFamily
                              ? const ValueKey('cloud_invite_code')
                              : null,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 3,
                            color: AppTheme.ink(ctx),
                          ),
                        ),
                        const SizedBox(height: HubSpacing.xxs),
                        Text(
                          displaySenior
                              ? 'Ghép máy cho ${displayTargetName ?? 'Ông/Bà'} · dùng trong 30 phút'
                              : (displayTargetName != null ||
                                      (useCloudFamily && generatedCloudDirect) ||
                                      (!useCloudFamily &&
                                          generated?.targetPersonId != null &&
                                          generated!
                                              .targetPersonId!.isNotEmpty))
                                  ? 'Mời đích danh${displayTargetName != null ? ': $displayTargetName' : ''} · Dùng 1 lần'
                                  : 'Mã nhóm · tối đa ${useCloudFamily ? 10 : generated!.maxUses} người · 7 ngày',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.muted(ctx),
                          ),
                        ),
                        const SizedBox(height: HubSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.copy_rounded, size: 17),
                                label: hubButtonLabel('Sao chép mã'),
                                onPressed: () {
                                  Clipboard.setData(
                                    ClipboardData(text: displayCode),
                                  );
                                  HubHaptics.selection();
                                  showHubSnackBar(
                                    ctx,
                                    'Đã sao chép mã $displayCode',
                                    icon: Icons.check_circle_rounded,
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: HubSpacing.xs),
                            Expanded(
                              child: FilledButton.icon(
                                icon: const Icon(Icons.share_rounded, size: 17),
                                label: hubButtonLabel('Gửi Zalo / SMS'),
                                onPressed: () {
                                  final msg = displaySenior
                                      ? 'Mã ghép nối Gia Ký cho ${displayTargetName ?? 'Ông/Bà'}: $displayCode, dùng trong 30 phút. Mở Gia Ký, chọn "Máy của ông bà" rồi nhập mã.'
                                      : 'Mời bạn vào "$spaceTitle" trên Gia Ký!\nMã mời: $displayCode\nMở Gia Ký, chọn "Nhập mã mời" rồi quét mã QR hoặc gõ mã.';
                                  NativeActionsService.shareTextContent(
                                    subject: 'Mời vào $spaceTitle',
                                    text: msg,
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                if (activeInvites.isNotEmpty) ...[
                  const SizedBox(height: HubSpacing.md),
                  Text(
                    'Mã mời đang hoạt động (${activeInvites.length})',
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.muted(ctx),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  for (final inv in activeInvites.take(5))
                    Padding(
                      padding: const EdgeInsets.only(bottom: HubSpacing.xs),
                      child: SoftSurfaceCard(
                        padding: const EdgeInsets.fromLTRB(HubSpacing.sm, HubSpacing.sm, HubSpacing.xs, HubSpacing.sm),
                        child: Row(
                          children: [
                            SoftIconBadge(
                              icon: inv.isSeniorPairing
                                  ? Icons.elderly_rounded
                                  : Icons.qr_code_rounded,
                              color: inv.isSeniorPairing
                                  ? AppTheme.primaryAmber
                                  : accent,
                              size: 38,
                            ),
                            const SizedBox(width: HubSpacing.xs),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    inv.code,
                                    style: TextStyle(
                                      fontSize: HubFontSize.body,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.2,
                                      color: AppTheme.ink(ctx),
                                    ),
                                  ),
                                  Text(
                                    inv.targetPersonName != null
                                        ? 'Đích danh: ${inv.targetPersonName}'
                                        : 'Mã nhóm • Đã dùng ${inv.usedCount}/${inv.maxUses}',
                                    style: TextStyle(
                                      fontSize: HubFontSize.caption,
                                      color: AppTheme.muted(ctx),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                state.revokeSpaceInvite(inv.id);
                                if (generated?.id == inv.id) generated = null;
                                setSheetState(() {});
                              },
                              child: const Text(
                                'Thu hồi',
                                style: TextStyle(color: AppTheme.loveRose),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
          ],
        );
      },
    ),
  );
}

/// Redeems an Invite Code (`FH-XXXX` / `CL-XXXX` / `SR-XXXX`) to join a Family/Clan or pair a Senior device.
Future<bool> showRedeemInviteSheet(
  BuildContext context,
  FamilyHubState state, {
  bool seniorModeOnly = false,
  bool clanOnly = false,
}) async {
  if (state.isExploreMode) {
    await exitExploreFromUi(context, state);
    return false;
  }
  final codeCtrl = TextEditingController();
  // A new user types their own details; nothing from the sample profile.
  final nameCtrl = TextEditingController(
      text: state.isNewUser ? '' : state.userProfile.fullName);
  final phoneCtrl = TextEditingController(
      text: state.isNewUser ? '' : state.userProfile.phone);
  String? selectedTargetPersonId;
  String? cloudError;
  var succeeded = false;
  var busy = false;

  final activeLocalCodes = state.spaceInvites
      .where((i) =>
          i.isValidAt(hubNow()) &&
          (!seniorModeOnly || i.isSeniorPairing) &&
          (!clanOnly || i.spaceType == AppSpace.clan))
      .toList();

  await showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: HubBreakpoints.maxFormWidth,
    backgroundColor: AppTheme.cardColor(context),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final preview = state.findInviteByCode(codeCtrl.text);
        final unclaimedOptions = state.allPersons
            .where((p) =>
                p.isAlive &&
                p.lifecycleStatus != PersonLifecycleStatus.claimed)
            .toList();

        return _buildAdaptiveSheetBody(
          ctx,
          title: seniorModeOnly ? 'Ghép máy cho ông bà' : 'Nhập mã mời',
          subtitle: seniorModeOnly
              ? 'Quét mã QR hoặc nhập mã con cháu gửi.'
              : clanOnly
                  ? 'Quét mã QR hoặc nhập mã người trong họ gửi.'
                  : 'Quét mã QR hoặc nhập mã người thân gửi.',
          children: [
            const SizedBox(height: HubSpacing.sm),
                TextField(
                  controller: codeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (_) => setSheetState(() => cloudError = null),
                  style: const TextStyle(
                    fontSize: HubFontSize.title,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                  ),
                  decoration: InputDecoration(
                    labelText: seniorModeOnly
                        ? 'Mã ghép máy'
                        : 'Mã mời',
                    prefixIcon: const Icon(Icons.confirmation_number_outlined),
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: hubButtonLabel('Quét mã QR'),
                  onPressed: busy
                      ? null
                      : () async {
                          final code = await scanInviteQr(ctx);
                          if (code == null) return;
                          codeCtrl.text = code;
                          setSheetState(() => cloudError = null);
                        },
                ),
                if (activeLocalCodes.isNotEmpty) ...[
                  const SizedBox(height: HubSpacing.xs),
                  Text(
                    'Mã vừa tạo trên máy này:',
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.muted(ctx),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: activeLocalCodes.take(4).map((inv) {
                      return ActionChip(
                        avatar: Icon(
                          inv.isSeniorPairing
                              ? Icons.elderly_rounded
                              : Icons.confirmation_number_rounded,
                          size: 16,
                        ),
                        label: Text(
                          inv.targetPersonName != null
                              ? '${inv.code} (${inv.targetPersonName})'
                              : inv.code,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        onPressed: () {
                          codeCtrl.text = inv.code;
                          setSheetState(() => cloudError = null);
                        },
                      );
                    }).toList(),
                  ),
                ],
                if (preview != null) ...[
                  const SizedBox(height: HubSpacing.sm),
                  Container(
                    padding: const EdgeInsets.all(HubSpacing.sm),
                    decoration: BoxDecoration(
                      color: AppTheme.tintSurface(ctx, AppTheme.primaryEmerald),
                      borderRadius: HubRadius.smAll,
                      border: Border.all(
                        color: AppTheme.primaryEmerald.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          color: AppTheme.primaryEmerald,
                          size: 20,
                        ),
                        const SizedBox(width: HubSpacing.xs),
                        Expanded(
                          child: Text(
                            preview.isSeniorPairing
                                ? 'Mã ghép máy hợp lệ cho ${preview.targetPersonName ?? 'Ông/Bà'}'
                                : preview.isDirectInvite
                                    ? 'Mời đích danh "${preview.targetPersonName}" vào ${preview.spaceName}'
                                    : 'Mã mời vào ${preview.spaceName} (tạo bởi ${preview.createdByName})',
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(ctx),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (!seniorModeOnly &&
                    (preview == null ||
                        (!preview.isSeniorPairing && !preview.isDirectInvite))) ...[
                  const SizedBox(height: HubSpacing.sm),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Họ và tên của bạn',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.sm),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Số điện thoại',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  if (preview != null && unclaimedOptions.isNotEmpty) ...[
                    const SizedBox(height: HubSpacing.sm),
                    HubSelectField<String>(
                      label: 'Bạn có phải một trong các hồ sơ đã có?',
                      placeholder: 'Tạo người mới',
                      value: selectedTargetPersonId,
                      allowClear: true,
                      clearLabel: 'Không, tôi là người mới',
                      leadingIcon: Icons.person_search_rounded,
                      options: unclaimedOptions
                          .map((p) => HubSelectOption<String>(
                                value: p.id,
                                label: p.fullName,
                                subtitle: [
                                  if (p.birthYear != null) 'SN ${p.birthYear}',
                                  if (p.province.isNotEmpty) p.province,
                                  p.lifecycleStatus.label,
                                ].join(' • '),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setSheetState(() => selectedTargetPersonId = v),
                    ),
                  ],
                ],
                if (cloudError != null) ...[
                  const SizedBox(height: HubSpacing.sm),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color: AppTheme.accentText(ctx, AppTheme.loveRose),
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      Expanded(
                        child: Text(
                          cloudError!,
                          style: TextStyle(
                            fontSize: HubFontSize.small,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.accentText(ctx, AppTheme.loveRose),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: HubSpacing.md),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 50),
                  ),
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          seniorModeOnly
                              ? Icons.elderly_rounded
                              : Icons.how_to_reg_rounded,
                        ),
                  label: hubButtonLabel(
                    seniorModeOnly ? 'Ghép máy ngay' : 'Vào nhóm',
                  ),
                  onPressed: busy
                      ? null
                      : () async {
                          final navigator = Navigator.of(ctx);
                          final rawCode = codeCtrl.text.trim();
                          final normalizedCode =
                              rawCode.toUpperCase().replaceAll(' ', '');
                          final isLocalPrefix =
                              normalizedCode.startsWith('FH-') ||
                                  normalizedCode.startsWith('CL-') ||
                                  normalizedCode.startsWith('SR-') ||
                                  state.findInviteByCode(rawCode) != null;
                          final cloud = (ctx.mounted
                                  ? CloudScope.maybeOf(ctx)
                                  : null) ??
                              (context.mounted
                                  ? CloudScope.maybeOf(context)
                                  : null);
                          if (seniorModeOnly &&
                              cloud != null &&
                              !isLocalPrefix) {
                            if (normalizedCode.isEmpty) {
                              setSheetState(
                                () => cloudError = 'Nhập mã ghép máy.',
                              );
                              return;
                            }
                            setSheetState(() {
                              busy = true;
                              cloudError = null;
                            });
                            try {
                              final outcome = await cloud.family
                                  .joinAsSeniorWithCode(
                                cloud.auth,
                                normalizedCode,
                              );
                              if (!ctx.mounted) return;
                              if (outcome.result == JoinResult.joined) {
                                succeeded = true;
                                HubHaptics.medium();
                                Navigator.of(ctx).pop();
                                unawaited(
                                  requestNotificationPermissionAfterCloudJoin(
                                    cloud,
                                    state,
                                  ),
                                );
                                if (navigator.mounted) {
                                  final name = state.userProfile.fullName.trim();
                                  showHubSnackBar(
                                    navigator.context,
                                    name.isNotEmpty
                                        ? 'Đã ghép máy cho $name vào ${outcome.familyName}'
                                        : 'Đã ghép máy vào ${outcome.familyName}',
                                    icon: Icons.verified_user_rounded,
                                    accentColor: AppTheme.primaryEmerald,
                                  );
                                }
                                return;
                              }
                              setSheetState(
                                () => cloudError =
                                    joinResultMessage(outcome.result),
                              );
                            } catch (e) {
                              if (ctx.mounted) {
                                setSheetState(
                                  () => cloudError = cloudErrorMessage(e),
                                );
                              }
                            } finally {
                              if (ctx.mounted) {
                                setSheetState(() => busy = false);
                              }
                            }
                            return;
                          }
                          if (!seniorModeOnly &&
                              !isLocalPrefix &&
                              cloud?.clan != null) {
                            if (normalizedCode.isEmpty) {
                              setSheetState(
                                () => cloudError = 'Nhập mã mời.',
                              );
                              return;
                            }
                            setSheetState(() {
                              busy = true;
                              cloudError = null;
                            });
                            try {
                              AuthUser? user = cloud!.auth.currentUser;
                              if (user == null || state.cloudSessionExpired) {
                                if (state.cloudSessionExpired ||
                                    state.isAnyCloudBound) {
                                  await reSignInExpiredSession(
                                      ctx, cloud, state);
                                  if (!ctx.mounted) return;
                                  user = cloud.auth.currentUser;
                                  if (user == null ||
                                      state.cloudSessionExpired) {
                                    return;
                                  }
                                } else {
                                  user =
                                      await signInForCloud(ctx, cloud.auth);
                                  if (!ctx.mounted || user == null) return;
                                  state.syncFromFirebaseUser(user);
                                  state.setCloudSessionExpired(false);
                                }
                              }
                              final result = await cloud.clan!.joinClanWithCode(
                                user,
                                normalizedCode,
                                displayName: nameCtrl.text.trim().isNotEmpty
                                    ? nameCtrl.text.trim()
                                    : null,
                              );
                              if (!ctx.mounted) return;
                              if (result == JoinResult.joined ||
                                  (result == JoinResult.alreadyMember &&
                                      state.isClanCloudBound)) {
                                succeeded = true;
                                HubHaptics.medium();
                                Navigator.of(ctx).pop();
                                unawaited(
                                  requestNotificationPermissionAfterCloudJoin(
                                    cloud,
                                    state,
                                  ),
                                );
                                if (context.mounted) {
                                  showHubSnackBar(
                                    context,
                                    clanJoinResultMessage(result),
                                    icon: Icons.verified_user_rounded,
                                    accentColor: AppTheme.primaryEmerald,
                                  );
                                }
                                return;
                              }
                              setSheetState(
                                () => cloudError = clanJoinResultMessage(result),
                              );
                            } catch (e) {
                              if (ctx.mounted) {
                                setSheetState(
                                  () => cloudError = cloudErrorMessage(e),
                                );
                              }
                            } finally {
                              if (ctx.mounted) {
                                setSheetState(() => busy = false);
                              }
                            }
                            return;
                          }
                          final res = state.redeemInviteCode(
                            code: rawCode,
                            requesterName: nameCtrl.text.trim(),
                            requesterPhone: phoneCtrl.text.trim(),
                            requesterPhoneVerified: state.authAccount.isVerified,
                            selectedTargetPersonId: selectedTargetPersonId,
                          );
                          if (!res.success) {
                            showHubSnackBar(
                              ctx,
                              res.message,
                              icon: Icons.error_outline_rounded,
                              accentColor: AppTheme.loveRose,
                            );
                            return;
                          }
                          succeeded = true;
                          HubHaptics.medium();
                          Navigator.of(ctx).pop();
                          showHubSnackBar(
                            context,
                            res.message,
                            icon: res.pendingApproval
                                ? Icons.hourglass_top_rounded
                                : Icons.verified_user_rounded,
                            accentColor: res.pendingApproval
                                ? AppTheme.primaryAmber
                                : AppTheme.primaryEmerald,
                          );
                        },
                ),
          ],
        );
      },
    ),
  );
  return succeeded;
}

/// Admin Governance Sheet: Approve Claim Requests, Merge Duplicate Persons, Transfer Admin/Clan Head.
Future<void> showClaimAndMergeSheet(
  BuildContext context,
  FamilyHubState state,
  AppSpace space,
) async {
  String? primaryPersonId;
  String? duplicatePersonId;
  String? transferToMemberId;

  await showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: HubBreakpoints.maxFormWidth,
    backgroundColor: AppTheme.cardColor(context),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final pendingClaims = state.reviewableClaimRequests;
        final persons = state.allPersons;
        final members = state.spaceSettings(space).members;
        final currentAdmins = members
            .where((m) => m.accessLevel == SpaceAccessLevel.admin)
            .toList();
        final transferCandidates = members
            .where((m) => m.accessLevel != SpaceAccessLevel.admin)
            .toList();

        return _buildAdaptiveSheetBody(
          ctx,
          title: 'Duyệt và gộp hồ sơ',
          subtitle:
              'Duyệt người xin nhận hồ sơ, gộp hồ sơ trùng, chuyển quyền quản trị.',
          children: [
            const SizedBox(height: HubSpacing.md),

                // Section 1: Pending Claim Requests
                Text(
                  'Chờ duyệt (${pendingClaims.length})',
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
                if (pendingClaims.isEmpty)
                  SoftSurfaceCard(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    child: Text(
                      'Không có ai chờ duyệt.',
                      style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
                    ),
                  )
                else
                  for (final req in pendingClaims)
                    Padding(
                      padding: const EdgeInsets.only(bottom: HubSpacing.xs),
                      child: SoftSurfaceCard(
                        padding: const EdgeInsets.all(HubSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${req.requesterName} xin nhận hồ sơ "${req.targetPersonName}"',
                              style: TextStyle(
                                fontSize: HubFontSize.small,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink(ctx),
                              ),
                            ),
                            const SizedBox(height: HubSpacing.xxs),
                            Text(
                              '${req.matchReason}${req.requesterPhone.isNotEmpty ? ' • SĐT: ${req.requesterPhone}' : ''}',
                              style: TextStyle(
                                fontSize: HubFontSize.caption,
                                color: AppTheme.muted(ctx),
                              ),
                            ),
                            const SizedBox(height: HubSpacing.xs),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () {
                                      state.rejectClaimRequest(req.id);
                                      setSheetState(() {});
                                    },
                                    child: const Text('Từ chối'),
                                  ),
                                ),
                                const SizedBox(width: HubSpacing.xs),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: () async {
                                      state.approveClaimRequest(req.id);
                                      HubHaptics.medium();
                                      setSheetState(() {});
                                      final approved = state.claimRequests.any(
                                        (c) =>
                                            c.id == req.id &&
                                            c.status ==
                                                ClaimRequestStatus.approved,
                                      );
                                      if (approved &&
                                          req.spaceType == AppSpace.clan &&
                                          req.requesterAccountId.isNotEmpty &&
                                          state.isClanCloudBound &&
                                          state.canAssignRoles(AppSpace.clan)) {
                                        final clan =
                                            (ctx.mounted
                                                    ? CloudScope.maybeOf(ctx)
                                                        ?.clan
                                                    : null) ??
                                                (context.mounted
                                                    ? CloudScope.maybeOf(
                                                            context)
                                                        ?.clan
                                                    : null);
                                        if (clan != null) {
                                          final oldPid = clanPersonIdOfAccount(
                                              state, req.requesterAccountId);
                                          try {
                                            await clan.setMemberPersonId(
                                              req.requesterAccountId,
                                              req.targetPersonId,
                                            );
                                            dropStrayOldPerson(state, oldPid, req.targetPersonId);
                                          } catch (e) {
                                            if (ctx.mounted) {
                                              showHubSnackBar(
                                                ctx,
                                                cloudErrorMessage(e),
                                              );
                                            }
                                            return;
                                          }
                                        }
                                      }
                                      if (ctx.mounted) {
                                        showHubSnackBar(
                                          ctx,
                                          'Đã duyệt "${req.targetPersonName}".',
                                          icon: Icons.verified_rounded,
                                        );
                                      }
                                    },
                                    child: const Text('Duyệt'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                const SizedBox(height: HubSpacing.md),
                // Section 2: Merge Duplicate Persons
                Text(
                  'Gộp hồ sơ trùng',
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
                HubSelectField<String>(
                  label: 'Hồ sơ giữ lại',
                  placeholder: 'Chọn hồ sơ chính',
                  value: primaryPersonId,
                  leadingIcon: Icons.star_rounded,
                  options: persons
                      .map((p) => HubSelectOption<String>(
                            value: p.id,
                            label: p.fullName,
                            subtitle:
                                '${p.lifecycleStatus.label}${p.phone.isNotEmpty ? ' • ${p.phone}' : ''}',
                          ))
                      .toList(),
                  onChanged: (v) => setSheetState(() => primaryPersonId = v),
                ),
                const SizedBox(height: HubSpacing.xs),
                HubSelectField<String>(
                  label: 'Hồ sơ trùng',
                  placeholder: 'Chọn hồ sơ trùng',
                  value: duplicatePersonId,
                  leadingIcon: Icons.merge_type_rounded,
                  options: persons
                      .where((p) => p.id != primaryPersonId)
                      .map((p) => HubSelectOption<String>(
                            value: p.id,
                            label: p.fullName,
                            subtitle:
                                '${p.lifecycleStatus.label}${p.phone.isNotEmpty ? ' • ${p.phone}' : ''}',
                          ))
                      .toList(),
                  onChanged: (v) => setSheetState(() => duplicatePersonId = v),
                ),
                const SizedBox(height: HubSpacing.xs),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.call_merge_rounded),
                  label: const Text('Gộp hồ sơ'),
                  onPressed: (primaryPersonId == null || duplicatePersonId == null)
                      ? null
                      : () async {
                          final ok = await confirmDeleteDialog(
                            ctx,
                            title: 'Xác nhận gộp hồ sơ?',
                            message:
                                'Gia phả và số điện thoại của hồ sơ trùng chuyển sang hồ sơ giữ lại. Không hoàn tác được.',
                            confirmLabel: 'Gộp ngay',
                          );
                          if (!ok) return;
                          final merged = state.mergeDuplicatePersons(
                            primaryPersonId: primaryPersonId!,
                            duplicatePersonId: duplicatePersonId!,
                          );
                          if (merged && ctx.mounted) {
                            HubHaptics.medium();
                            setSheetState(() {
                              primaryPersonId = null;
                              duplicatePersonId = null;
                            });
                            showHubSnackBar(
                              ctx,
                              'Đã gộp hồ sơ.',
                              icon: Icons.merge_type_rounded,
                            );
                          }
                        },
                ),

                const SizedBox(height: HubSpacing.md),
                // Section 3: Safe 2-Step Admin / Clan Head Transfer
                Text(
                  'Chuyển quyền ${space == AppSpace.clan ? 'trưởng họ' : 'quản trị chính'}',
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
                if (currentAdmins.isEmpty || transferCandidates.isEmpty)
                  SoftSurfaceCard(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    child: Text(
                      'Cần có thành viên khác trước.',
                      style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
                    ),
                  )
                else ...[
                  HubSelectField<String>(
                    label: 'Chọn người nhận quyền ${space == AppSpace.clan ? 'trưởng họ' : 'quản trị'}',
                    placeholder: 'Chọn thành viên tin cậy',
                    value: transferToMemberId,
                    leadingIcon: Icons.admin_panel_settings_rounded,
                    options: transferCandidates
                        .map((m) => HubSelectOption<String>(
                              value: m.id,
                              label: m.name,
                              subtitle:
                                  '${state.relativeRelationFor(m.effectivePersonId, fallback: m.relation)} • ${m.accessLevel.shortLabelFor(space)}',
                            ))
                        .toList(),
                    onChanged: (v) =>
                        setSheetState(() => transferToMemberId = v),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.swap_horiz_rounded),
                    label: Text(
                      'Chuyển quyền ${space == AppSpace.clan ? 'trưởng họ' : 'quản trị'}',
                    ),
                    onPressed: transferToMemberId == null
                        ? null
                        : () async {
                            final ok = await confirmDeleteDialog(
                              ctx,
                              title: 'Xác nhận chuyển quyền?',
                              message:
                                  'Người được chọn sẽ trở thành ${space == AppSpace.clan ? 'trưởng họ' : 'quản trị chính'}.',
                              confirmLabel: 'Xác nhận chuyển',
                            );
                            if (!ok) return;
                            final done = state.transferSpaceAdmin(
                              space: space,
                              fromMemberId: currentAdmins.first.id,
                              toMemberId: transferToMemberId!,
                            );
                            if (done && ctx.mounted) {
                              HubHaptics.medium();
                              setSheetState(() => transferToMemberId = null);
                              showHubSnackBar(
                                ctx,
                                'Đã chuyển quyền quản trị.',
                                icon: Icons.verified_user_rounded,
                              );
                            }
                          },
                  ),
                ],
          ],
        );
      },
    ),
  );
}

/// Full-screen form to create an additional Family (e.g., Nhà Bố Mẹ Nội/Ngoại) or Clan space (1-N Multi-Space).
Future<void> showCreateSpaceSheet(
  BuildContext context,
  FamilyHubState state, {
  AppSpace initialType = AppSpace.family,
}) async {
  var selectedType =
      initialType == AppSpace.personal ? AppSpace.family : initialType;
  final nameCtrl = TextEditingController();
  final subtitleCtrl = TextEditingController();
  final branchCtrl = TextEditingController();
  var accentColor = selectedType.defaultColor;

  final presets = [
    AppTheme.primaryEmerald,
    AppTheme.accentIndigo,
    AppTheme.primaryAmber,
    AppTheme.accentSky,
    AppTheme.loveRose,
    AppTheme.accentViolet,
  ];

  await openFullScreenForm(
    context: context,
    title: 'Tạo không gian mới',
    saveLabel: 'Tạo không gian',
    accentColor: accentColor,
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: 'Loại không gian',
        children: [
          HubChoiceChips<AppSpace>(
            label: 'Chọn loại',
            value: selectedType,
            options: const [
              HubSelectOption(
                value: AppSpace.family,
                label: 'Gia đình',
                icon: Icons.home_rounded,
              ),
              HubSelectOption(
                value: AppSpace.clan,
                label: 'Dòng họ',
                icon: Icons.account_tree_rounded,
              ),
            ],
            onChanged: (v) => setFormState(() {
              selectedType = v;
              accentColor = v.defaultColor;
            }),
          ),
        ],
      ),
      const SizedBox(height: HubSpacing.sm),
      HubFormSection(
        title: 'Thông tin không gian',
        children: [
          TextField(
            controller: nameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: selectedType == AppSpace.clan
                  ? 'Tên dòng họ'
                  : 'Tên gia đình',
              prefixIcon: Icon(selectedType.icon),
            ),
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: subtitleCtrl,
            decoration: InputDecoration(
              labelText: 'Mô tả ngắn (tuỳ chọn)',
            ),
          ),
          if (selectedType == AppSpace.clan) ...[
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: branchCtrl,
              decoration: const InputDecoration(
                labelText: 'Chi / phái',
                prefixIcon: Icon(Icons.alt_route_rounded),
              ),
            ),
          ],
          const SizedBox(height: HubSpacing.sm),
          Text(
            'Màu đại diện',
            style: TextStyle(
              fontSize: HubFontSize.small,
              fontWeight: FontWeight.w700,
              color: AppTheme.muted(pageCtx),
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
          Wrap(
            spacing: 10,
            children: presets.map((c) {
              final active = c.toARGB32() == accentColor.toARGB32();
              return HubClickable(
                borderRadius: HubRadius.pillAll,
                onTap: () => setFormState(() => accentColor = c),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: c,
                    shape: BoxShape.circle,
                    border: active
                        ? Border.all(color: AppTheme.ink(pageCtx), width: 2.5)
                        : null,
                  ),
                  child: active
                      ? const Icon(Icons.check_rounded,
                          color: Colors.white, size: 18)
                      : null,
                ),
              );
            }).toList(),
          ),
        ],
      ),
    ],
    onSave: (pageCtx, _) async {
      final clean = nameCtrl.text.trim();
      if (clean.isEmpty) {
        showHubSnackBar(
          pageCtx,
          'Nhập tên.',
          icon: Icons.info_outline_rounded,
          accentColor: AppTheme.primaryAmber,
        );
        return false;
      }

      final cloud = CloudScope.maybeOf(context);
      final user = cloud?.auth.currentUser;
      final useCloud = cloud != null &&
          !state.isExploreMode &&
          (user != null || state.isAnyCloudBound);

      if (selectedType == AppSpace.family && useCloud) {
        if (state.authAccount.cloudLevel == 'senior') {
          showHubSnackBar(
            pageCtx,
            'Máy của ông bà không có quyền tạo thêm nhà mới.',
            icon: Icons.lock_outline_rounded,
            accentColor: AppTheme.primaryAmber,
          );
          return false;
        }
        if (user == null || state.cloudSessionExpired) {
          showHubSnackBar(
            pageCtx,
            'Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại trước khi tạo nhà mới.',
            icon: Icons.info_outline_rounded,
            accentColor: AppTheme.primaryAmber,
          );
          return false;
        }
        if (await stopIfOverLimit(
          pageCtx,
          (l) => l.checkCreateSpace(LimitSpace.family),
        )) {
          return false;
        }
        if (!pageCtx.mounted) return false;
        try {
          await cloud.family.createAdditionalFamily(
            user,
            name: clean,
            subtitle: subtitleCtrl.text.trim(),
            accentColorValue: accentColor.toARGB32(),
          );
        } catch (e) {
          if (pageCtx.mounted) {
            final msg = cloudErrorMessage(e);
            showHubSnackBar(
              pageCtx,
              msg.contains('quyền')
                  ? 'Tài khoản không có quyền hoặc đã đạt giới hạn số nhà được tạo.'
                  : 'Chưa tạo được nhà mới trên mạng. $msg',
              icon: Icons.lock_outline_rounded,
              accentColor: AppTheme.primaryAmber,
            );
          }
          return false;
        }
        if (context.mounted) {
          showHubSnackBar(
            context,
            'Đã tạo và chuyển sang "$clean".',
            icon: Icons.check_circle_rounded,
          );
        }
        return true;
      }

      if (selectedType == AppSpace.clan && useCloud && cloud.clan != null) {
        if (state.authAccount.cloudLevel == 'senior') {
          showHubSnackBar(
            pageCtx,
            'Máy của ông bà không có quyền lập dòng họ mới.',
            icon: Icons.lock_outline_rounded,
            accentColor: AppTheme.primaryAmber,
          );
          return false;
        }
        if (state.isClanCloudBound) {
          showHubSnackBar(
            pageCtx,
            'Tài khoản đã ở trong một dòng họ (mỗi tài khoản tối đa 1 dòng họ).',
            icon: Icons.lock_outline_rounded,
            accentColor: AppTheme.primaryAmber,
          );
          return false;
        }
        if (user == null || state.cloudSessionExpired) {
          showHubSnackBar(
            pageCtx,
            'Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại trước khi lập dòng họ.',
            icon: Icons.info_outline_rounded,
            accentColor: AppTheme.primaryAmber,
          );
          return false;
        }
        if (await stopIfOverLimit(
          pageCtx,
          (l) => l.checkCreateSpace(LimitSpace.clan),
        )) {
          return false;
        }
        if (!pageCtx.mounted) return false;
        state.createAdditionalSpace(
          type: AppSpace.clan,
          name: clean,
          subtitle: subtitleCtrl.text.trim(),
          clanBranch: branchCtrl.text.trim(),
          accentColorValue: accentColor.toARGB32(),
        );
        try {
          await cloud.clan!.createClan(user);
        } catch (e) {
          if (pageCtx.mounted) {
            final msg = cloudErrorMessage(e);
            showHubSnackBar(
              pageCtx,
              msg.contains('quyền')
                  ? 'Tài khoản không có quyền hoặc đã đạt giới hạn số dòng họ được tạo.'
                  : 'Chưa lập được dòng họ trên mạng. $msg',
              icon: Icons.lock_outline_rounded,
              accentColor: AppTheme.primaryAmber,
            );
          }
          return false;
        }
        if (context.mounted) {
          showHubSnackBar(
            context,
            'Đã lập và chuyển sang "$clean".',
            icon: Icons.check_circle_rounded,
          );
        }
        return true;
      }

      state.createAdditionalSpace(
        type: selectedType,
        name: clean,
        subtitle: subtitleCtrl.text.trim(),
        clanBranch: branchCtrl.text.trim(),
        accentColorValue: accentColor.toARGB32(),
      );
      showHubSnackBar(
        context,
        'Đã tạo và chuyển sang "$clean".',
        icon: Icons.check_circle_rounded,
      );
      return true;
    },
  );
  // Không dispose ngay: trang form còn đang đóng (hiệu ứng).
}
