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
import '../../../core/l10n/app_locale.dart';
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
              tooltip: ctx.l10n.commonClose,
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
  final useCloudClan =
      space == AppSpace.clan && state.isClanCloudBound && cloud?.clan != null;
  final useCloud = useCloudFamily || useCloudClan;
  if (!state.canManageMembers(space)) {
    showHubSnackBar(context, context.l10n.commonNoPermission);
    return;
  }

  var isSenior = seniorPairing && space != AppSpace.clan;
  String? selectedPersonId = directMember?.effectivePersonId;
  SpaceAccessLevel presetLevel = (useCloudClan &&
          directMember?.accessLevel == SpaceAccessLevel.viewer)
      ? SpaceAccessLevel.viewer
      : SpaceAccessLevel.member;
  SpaceInvite? generated;
  String? generatedCloudCode;
  String? generatedTargetName;
  bool generatedCloudSenior = false;
  bool generatedCloudDirect = false;
  int generatedCloudMaxUses = 10;
  bool createBusy = false;
  String? createError;

  // Auto-generate immediately if directMember was provided in local-only mode.
  if (directMember != null && !useCloud) {
    generated = state.createSpaceInvite(
      space: space,
      targetPersonId: directMember.effectivePersonId,
      targetPersonName: directMember.name,
      presetAccessLevel: directMember.accessLevel,
      isSeniorPairing: isSenior,
    );
  }

  final members = state.spaceSettings(space).members;
  final selfPid = state.actorPersonIdFor(space);
  final inviteablePersons = members
      .where((m) {
        if (useCloud &&
            selfPid.isNotEmpty &&
            m.effectivePersonId == selfPid) {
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
        final accent = useCloud
            ? AppTheme.primaryEmerald
            : (isSenior
                ? AppTheme.primaryAmber
                : state.spaceSettings(space).accentColor);
        final activeInvites = useCloud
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
              final uses = (isSenior || hasTargetPerson) ? 1 : 10;
              final code = await cloud.family.createInviteCode(
                ttl: isSenior
                    ? const Duration(minutes: 30)
                    : const Duration(days: 7),
                maxUses: uses,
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
                generatedCloudMaxUses = uses;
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

          if (useCloudClan) {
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
              final cid = state.cloudClanId;
              if (cid != null &&
                  await stopIfOverLimit(
                      ctx, (l) => l.checkInvite(LimitSpace.clan, cid))) {
                return;
              }
              final uses = hasTargetPerson ? 1 : 30;
              final level =
                  presetLevel == SpaceAccessLevel.viewer ? 'viewer' : 'member';
              final code = await cloud!.clan!.createClanInvite(
                maxUses: uses,
                presetLevel: level,
                targetPersonId: hasTargetPerson ? cleanTargetId : null,
              );
              if (!ctx.mounted) return;
              HubHaptics.medium();
              setSheetState(() {
                generatedCloudCode = code;
                generatedTargetName = targetName;
                generatedCloudSenior = false;
                generatedCloudDirect = hasTargetPerson;
                generatedCloudMaxUses = uses;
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
              ctx.l10n.inviteSeniorPickFirst,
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
          if (inv == null) {
            showHubSnackBar(ctx, ctx.l10n.commonNoPermission);
            return;
          }
          HubHaptics.medium();
          setSheetState(() => generated = inv);
        }

        final displayCode =
            useCloud ? generatedCloudCode : generated?.code;
        final displaySenior =
            useCloud ? generatedCloudSenior : (generated?.isSeniorPairing ?? false);
        final displayTargetName =
            useCloud ? generatedTargetName : generated?.targetPersonName;
        final spaceTitle = state.spaceTitleFor(space);

        return _buildAdaptiveSheetBody(
          ctx,
          title: isSenior
              ? ctx.l10n.inviteSeniorPairTitle
              : directMember != null
                  ? ctx.l10n.inviteDirectTitle(directMember.name)
                  : ctx.l10n.inviteToSpace(spaceTitle),
          subtitle: isSenior
              ? ctx.l10n.inviteSeniorHint
              : ctx.l10n.inviteHint,
          children: [
            const SizedBox(height: HubSpacing.sm),
                if (directMember == null) ...[
                  if (space != AppSpace.clan)
                    HubChoiceChips<bool>(
                      label: ctx.l10n.inviteMode,
                      value: isSenior,
                      accentColor:
                          useCloudFamily ? AppTheme.primaryEmerald : null,
                      options: [
                        HubSelectOption(
                          value: false,
                          label: ctx.l10n.inviteMember,
                          icon: Icons.group_add_rounded,
                        ),
                        HubSelectOption(
                          value: true,
                          label: ctx.l10n.invitePairSenior,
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
                          ? ctx.l10n.invitePickSeniorProfile
                          : ctx.l10n.inviteLinkProfileOptional,
                      placeholder: isSenior
                          ? (useCloudFamily
                              ? ctx.l10n.inviteSeniorCreateOnRedeem
                              : ctx.l10n.inviteSeniorPickNeeded)
                          : ctx.l10n.inviteGroupCode,
                      value: selectedPersonId,
                      allowClear: useCloudFamily || !isSenior,
                      clearLabel: isSenior && useCloudFamily
                          ? ctx.l10n.inviteNoProfile
                          : ctx.l10n.inviteGroupCode,
                      leadingIcon: Icons.badge_rounded,
                      options: inviteablePersons
                          .map((m) => HubSelectOption<String>(
                                value: m.effectivePersonId,
                                label: m.name,
                                subtitle:
                                    '${state.relativeRelationFor(m.effectivePersonId, fallback: m.relation)} • ${state.personForId(m.effectivePersonId)?.lifecycleStatus.label ?? ctx.l10n.identityManaged}',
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
                      label: ctx.l10n.inviteRoleOnJoin,
                      value: (useCloudClan &&
                              presetLevel == SpaceAccessLevel.manager)
                          ? SpaceAccessLevel.member
                          : presetLevel,
                      options: [
                        HubSelectOption(
                          value: SpaceAccessLevel.member,
                          label: SpaceAccessLevel.member.shortLabelFor(space),
                        ),
                        if (!useCloudClan)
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
                if (directMember == null || useCloud) ...[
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
                      isSenior ? ctx.l10n.inviteCreatePairCode : ctx.l10n.inviteCreate,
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
                          key: useCloud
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
                              ? ctx.l10n.invitePairFor(displayTargetName ?? ctx.l10n.adminLevelSenior)
                              : (displayTargetName != null ||
                                      (useCloud && generatedCloudDirect) ||
                                      (!useCloud &&
                                          generated?.targetPersonId != null &&
                                          generated!
                                              .targetPersonId!.isNotEmpty))
                                  ? (displayTargetName != null
                                      ? ctx.l10n.inviteDirectOnceNamed(displayTargetName)
                                      : ctx.l10n.inviteDirectOnce)
                                  : ctx.l10n.inviteGroupLine(useCloud ? generatedCloudMaxUses : generated!.maxUses),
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
                                label: hubButtonLabel(ctx.l10n.commonCopyCode),
                                onPressed: () {
                                  Clipboard.setData(
                                    ClipboardData(text: displayCode),
                                  );
                                  HubHaptics.selection();
                                  showHubSnackBar(
                                    ctx,
                                    ctx.l10n.inviteCodeCopied(displayCode),
                                    icon: Icons.check_circle_rounded,
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: HubSpacing.xs),
                            Expanded(
                              child: FilledButton.icon(
                                icon: const Icon(Icons.share_rounded, size: 17),
                                label: hubButtonLabel(ctx.l10n.inviteShareZaloSms),
                                onPressed: () {
                                  final msg = displaySenior
                                      ? ctx.l10n.inviteShareSeniorNamed(
                                          displayTargetName ?? ctx.l10n.adminLevelSenior, displayCode)
                                      : ctx.l10n.inviteShareText(spaceTitle, displayCode);
                                  NativeActionsService.shareTextContent(
                                    subject: ctx.l10n.inviteToSpace(spaceTitle),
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
                    ctx.l10n.inviteActiveCount(activeInvites.length),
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
                                        ? ctx.l10n.inviteDirectFor(inv.targetPersonName!)
                                        : ctx.l10n.inviteGroupUsed(inv.usedCount, inv.maxUses),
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
                              child: Text(
                                ctx.l10n.commonRevoke,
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
          title: seniorModeOnly ? ctx.l10n.inviteSeniorPairTitle : ctx.l10n.onboardingEnterCodeTitle,
          subtitle: seniorModeOnly
              ? ctx.l10n.inviteRedeemSeniorHint
              : clanOnly
                  ? ctx.l10n.inviteRedeemClanHint
                  : ctx.l10n.inviteRedeemFamilyHint,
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
                        ? ctx.l10n.adminPairingCode
                        : ctx.l10n.commonInviteCode,
                    prefixIcon: const Icon(Icons.confirmation_number_outlined),
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: hubButtonLabel(ctx.l10n.commonScanQr),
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
                    ctx.l10n.inviteCodeMadeHere,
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
                                ? ctx.l10n.invitePreviewSenior(
                                    preview.targetPersonName ?? ctx.l10n.adminLevelSenior)
                                : preview.isDirectInvite
                                    ? ctx.l10n.invitePreviewDirect(
                                        '${preview.targetPersonName}', preview.spaceName)
                                    : ctx.l10n.invitePreviewGroup(
                                        preview.spaceName, preview.createdByName),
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
                    decoration: InputDecoration(
                      labelText: ctx.l10n.inviteYourFullName,
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.sm),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: ctx.l10n.commonPhoneNumber,
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  if (preview != null && unclaimedOptions.isNotEmpty) ...[
                    const SizedBox(height: HubSpacing.sm),
                    HubSelectField<String>(
                      label: ctx.l10n.inviteAreYouExisting,
                      placeholder: ctx.l10n.inviteNewPerson,
                      value: selectedTargetPersonId,
                      allowClear: true,
                      clearLabel: ctx.l10n.inviteImNew,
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
                    seniorModeOnly ? ctx.l10n.invitePairNow : ctx.l10n.inviteJoinGroup,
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
                                () => cloudError = ctx.l10n.inviteEnterPairCode,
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
                                        ? navigator.context.l10n.invitePairedNamed(name, outcome.familyName)
                                        : navigator.context.l10n.invitePaired(outcome.familyName),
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
                              cloud != null) {
                            if (normalizedCode.isEmpty) {
                              setSheetState(
                                () => cloudError = ctx.l10n.clanEnterCode,
                              );
                              return;
                            }
                            setSheetState(() {
                              busy = true;
                              cloudError = null;
                            });
                            try {
                              AuthUser? user = cloud.auth.currentUser;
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
                              final displayName = nameCtrl.text.trim().isNotEmpty
                                  ? nameCtrl.text.trim()
                                  : null;

                              Future<
                                  ({
                                    bool done,
                                    JoinResult result,
                                    String? error,
                                  })> tryClan() async {
                                final clan = cloud.clan;
                                if (clan == null) {
                                  return (
                                    done: false,
                                    result: JoinResult.notFound,
                                    error: ctx.l10n.commonNotDoneTryLater,
                                  );
                                }
                                final result = await clan.joinClanWithCode(
                                  user!,
                                  normalizedCode,
                                  displayName: displayName,
                                );
                                if (!ctx.mounted) {
                                  return (
                                    done: true,
                                    result: result,
                                    error: null,
                                  );
                                }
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
                                      clanJoinResultMessage(
                                          result, context.l10n),
                                      icon: Icons.verified_user_rounded,
                                      accentColor: AppTheme.primaryEmerald,
                                    );
                                  }
                                  return (
                                    done: true,
                                    result: result,
                                    error: null,
                                  );
                                }
                                return (
                                  done: false,
                                  result: result,
                                  error: clanJoinResultMessage(
                                      result, ctx.l10n),
                                );
                              }

                              Future<
                                  ({
                                    bool done,
                                    JoinResult result,
                                    String? error,
                                  })> tryFamily() async {
                                final outcome =
                                    await cloud.family.joinWithCodeDetails(
                                  user!,
                                  normalizedCode,
                                  displayName: displayName,
                                );
                                if (!ctx.mounted) {
                                  return (
                                    done: true,
                                    result: outcome.result,
                                    error: null,
                                  );
                                }
                                if (outcome.result == JoinResult.joined ||
                                    (outcome.result ==
                                            JoinResult.alreadyMember &&
                                        state.isCloudBound)) {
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
                                      joinResultMessage(
                                          outcome.result, context.l10n),
                                      icon: Icons.verified_user_rounded,
                                      accentColor: AppTheme.primaryEmerald,
                                    );
                                  }
                                  return (
                                    done: true,
                                    result: outcome.result,
                                    error: null,
                                  );
                                }
                                return (
                                  done: false,
                                  result: outcome.result,
                                  error: joinResultMessage(
                                      outcome.result, ctx.l10n),
                                );
                              }

                              ({
                                bool done,
                                JoinResult result,
                                String? error,
                              }) attempt;
                              if (clanOnly) {
                                attempt = await tryClan();
                              } else {
                                final clanFirst = cloud.clan != null &&
                                    ((state.activeSpace == AppSpace.clan &&
                                            !state.isClanCloudBound) ||
                                        (state.isCloudBound &&
                                            !state.isClanCloudBound));
                                if (clanFirst) {
                                  attempt = await tryClan();
                                  if (!attempt.done &&
                                      attempt.result == JoinResult.notFound) {
                                    attempt = await tryFamily();
                                  }
                                } else {
                                  attempt = await tryFamily();
                                  if (!attempt.done &&
                                      attempt.result == JoinResult.notFound &&
                                      cloud.clan != null) {
                                    attempt = await tryClan();
                                  }
                                }
                              }
                              if (attempt.done || !ctx.mounted) return;
                              setSheetState(() => cloudError = attempt.error);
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
        final isCloudForSpace = space == AppSpace.family
            ? state.isCloudBound
            : (space == AppSpace.clan ? state.isClanCloudBound : false);
        final currentAdmins = members
            .where((m) => m.accessLevel == SpaceAccessLevel.admin)
            .toList();
        final transferCandidates = members
            .where((m) =>
                m.accessLevel != SpaceAccessLevel.admin &&
                (!isCloudForSpace || m.id.startsWith('cm_')))
            .toList();

        return _buildAdaptiveSheetBody(
          ctx,
          title: ctx.l10n.claimTitle,
          subtitle:
              ctx.l10n.claimSubtitle,
          children: [
            const SizedBox(height: HubSpacing.md),

                // Section 1: Pending Claim Requests
                Text(
                  ctx.l10n.claimPendingCount(pendingClaims.length),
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
                      ctx.l10n.claimNoPending,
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
                              ctx.l10n.claimRequestLine(req.requesterName, req.targetPersonName),
                              style: TextStyle(
                                fontSize: HubFontSize.small,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink(ctx),
                              ),
                            ),
                            const SizedBox(height: HubSpacing.xxs),
                            Text(
                              '${req.matchReason}${req.requesterPhone.isNotEmpty ? ' • ${ctx.l10n.claimPhone(req.requesterPhone)}' : ''}',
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
                                    child: Text(ctx.l10n.commonReject),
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
                                          ctx.l10n.claimApproved(req.targetPersonName),
                                          icon: Icons.verified_rounded,
                                        );
                                      }
                                    },
                                    child: Text(ctx.l10n.commonApprove),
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
                  ctx.l10n.mergeTitle,
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
                HubSelectField<String>(
                  label: ctx.l10n.mergeKeep,
                  placeholder: ctx.l10n.mergeKeepPick,
                  value: primaryPersonId,
                  leadingIcon: Icons.star_rounded,
                  options: persons
                      .map((p) {
                        final phoneHint = state.canSeeContactOf(p.id)
                            ? state.maskPhone(p.phone)
                            : '';
                        return HubSelectOption<String>(
                          value: p.id,
                          label: p.fullName,
                          subtitle:
                              '${p.lifecycleStatus.label}${phoneHint.isNotEmpty ? ' • $phoneHint' : ''}',
                        );
                      })
                      .toList(),
                  onChanged: (v) => setSheetState(() => primaryPersonId = v),
                ),
                const SizedBox(height: HubSpacing.xs),
                HubSelectField<String>(
                  label: ctx.l10n.mergeDuplicate,
                  placeholder: ctx.l10n.mergeDuplicatePick,
                  value: duplicatePersonId,
                  leadingIcon: Icons.merge_type_rounded,
                  options: persons
                      .where((p) => p.id != primaryPersonId)
                      .map((p) {
                        final phoneHint = state.canSeeContactOf(p.id)
                            ? state.maskPhone(p.phone)
                            : '';
                        return HubSelectOption<String>(
                          value: p.id,
                          label: p.fullName,
                          subtitle:
                              '${p.lifecycleStatus.label}${phoneHint.isNotEmpty ? ' • $phoneHint' : ''}',
                        );
                      })
                      .toList(),
                  onChanged: (v) => setSheetState(() => duplicatePersonId = v),
                ),
                const SizedBox(height: HubSpacing.xs),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.call_merge_rounded),
                  label: Text(ctx.l10n.mergeButton),
                  onPressed: (primaryPersonId == null || duplicatePersonId == null)
                      ? null
                      : () async {
                          final ok = await confirmDeleteDialog(
                            ctx,
                            title: ctx.l10n.mergeConfirmTitle,
                            message:
                                ctx.l10n.mergeConfirmMessage,
                            confirmLabel: ctx.l10n.mergeConfirm,
                          );
                          if (!ok) return;
                          final merged = state.mergeDuplicatePersons(
                            primaryPersonId: primaryPersonId!,
                            duplicatePersonId: duplicatePersonId!,
                          );
                          if (!ctx.mounted) return;
                          if (merged) {
                            HubHaptics.medium();
                            setSheetState(() {
                              primaryPersonId = null;
                              duplicatePersonId = null;
                            });
                            showHubSnackBar(
                              ctx,
                              ctx.l10n.mergeDone,
                              icon: Icons.merge_type_rounded,
                            );
                          } else {
                            showHubSnackBar(
                              ctx,
                              ctx.l10n.commonNoPermission,
                              accentColor: AppTheme.loveRose,
                            );
                          }
                        },
                ),

                if (state.canAssignRoles(space)) ...[
                  const SizedBox(height: HubSpacing.md),
                  // Section 3: Safe 2-Step Admin / Clan Head Transfer
                  Text(
                    space == AppSpace.clan
                        ? ctx.l10n.transferTitleClan
                        : ctx.l10n.transferTitleFamily,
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
                        ctx.l10n.transferNeedMember,
                        style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
                      ),
                    )
                  else ...[
                    HubSelectField<String>(
                      label: space == AppSpace.clan
                          ? ctx.l10n.transferPickClan
                          : ctx.l10n.transferPickFamily,
                      placeholder: ctx.l10n.transferPickPlaceholder,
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
                        space == AppSpace.clan
                            ? ctx.l10n.transferButtonClan
                            : ctx.l10n.transferButtonFamily,
                      ),
                      onPressed: transferToMemberId == null
                          ? null
                          : () async {
                              final ok = await confirmDeleteDialog(
                                ctx,
                                title: ctx.l10n.transferConfirmTitle,
                                message:
                                    space == AppSpace.clan
                                        ? ctx.l10n.transferConfirmClan
                                        : ctx.l10n.transferConfirmFamily,
                                confirmLabel: ctx.l10n.transferConfirm,
                              );
                              if (!ok || !ctx.mounted) return;
                              final toMember = transferCandidates
                                  .where((m) => m.id == transferToMemberId)
                                  .firstOrNull;
                              if (toMember == null) return;
                              if (isCloudForSpace) {
                                final cloud = (ctx.mounted
                                        ? CloudScope.maybeOf(ctx)
                                        : null) ??
                                    (context.mounted
                                        ? CloudScope.maybeOf(context)
                                        : null);
                                if (cloud != null &&
                                    toMember.id.startsWith('cm_')) {
                                  final targetUid = toMember.id.substring(3);
                                  try {
                                    if (space == AppSpace.clan) {
                                      if (cloud.clan != null) {
                                        await cloud.clan!.setMemberLevel(
                                          targetUid,
                                          'admin',
                                          branchKey: toMember.branchKey,
                                        );
                                      }
                                    } else if (space == AppSpace.family) {
                                      await cloud.family
                                          .setMemberLevel(targetUid, 'admin');
                                    }
                                  } catch (e) {
                                    if (ctx.mounted) {
                                      showHubSnackBar(
                                        ctx,
                                        cloudErrorMessage(e),
                                        icon: Icons.error_outline_rounded,
                                        accentColor: AppTheme.loveRose,
                                      );
                                    }
                                    return;
                                  }
                                }
                              }
                              if (!ctx.mounted) return;
                              final actorMember =
                                  state.actingMemberForSpace(space);
                              final actorPid = state.actorPersonIdFor(space);
                              final fromAdmin = currentAdmins
                                      .where((m) =>
                                          (actorMember != null &&
                                              m.id == actorMember.id) ||
                                          (actorPid.isNotEmpty &&
                                              m.effectivePersonId == actorPid))
                                      .firstOrNull ??
                                  currentAdmins.first;
                              final done = state.transferSpaceAdmin(
                                space: space,
                                fromMemberId: fromAdmin.id,
                                toMemberId: toMember.id,
                              );
                              if (done && ctx.mounted) {
                                HubHaptics.medium();
                                setSheetState(() => transferToMemberId = null);
                                showHubSnackBar(
                                  ctx,
                                  ctx.l10n.transferDone,
                                  icon: Icons.verified_user_rounded,
                                );
                              }
                            },
                    ),
                  ],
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
    title: context.l10n.spaceCreateTitle,
    saveLabel: context.l10n.spaceCreateSave,
    accentColor: accentColor,
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: pageCtx.l10n.spaceType,
        children: [
          HubChoiceChips<AppSpace>(
            label: pageCtx.l10n.vaultPickType,
            value: selectedType,
            options: [
              HubSelectOption(
                value: AppSpace.family,
                label: pageCtx.l10n.commonFamily,
                icon: Icons.home_rounded,
              ),
              HubSelectOption(
                value: AppSpace.clan,
                label: pageCtx.l10n.commonClan,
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
        title: pageCtx.l10n.spaceInfo,
        children: [
          TextField(
            controller: nameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: selectedType == AppSpace.clan
                  ? pageCtx.l10n.commonClanName
                  : pageCtx.l10n.spaceFamilyLabel,
              prefixIcon: Icon(selectedType.icon),
            ),
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: subtitleCtrl,
            decoration: InputDecoration(
              labelText: pageCtx.l10n.spaceDescription,
            ),
          ),
          if (selectedType == AppSpace.clan) ...[
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: branchCtrl,
              decoration: InputDecoration(
                labelText: pageCtx.l10n.spaceBranch,
                prefixIcon: Icon(Icons.alt_route_rounded),
              ),
            ),
          ],
          const SizedBox(height: HubSpacing.sm),
          Text(
            pageCtx.l10n.spaceColor,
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
          pageCtx.l10n.spaceNeedName,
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

      if (state.isSeniorAccount) {
        showHubSnackBar(
          pageCtx,
          selectedType == AppSpace.clan
              ? pageCtx.l10n.spaceSeniorNoClan
              : pageCtx.l10n.spaceSeniorNoFamily,
          icon: Icons.lock_outline_rounded,
          accentColor: AppTheme.primaryAmber,
        );
        return false;
      }

      if (selectedType == AppSpace.family && useCloud) {
        if (state.authAccount.cloudLevel == 'senior') {
          showHubSnackBar(
            pageCtx,
            pageCtx.l10n.spaceSeniorNoFamily,
            icon: Icons.lock_outline_rounded,
            accentColor: AppTheme.primaryAmber,
          );
          return false;
        }
        if (user == null || state.cloudSessionExpired) {
          showHubSnackBar(
            pageCtx,
            pageCtx.l10n.spaceSessionExpiredFamily,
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
            // The server's no-permission text is still Vietnamese.
            final denied = cloudErrorMessage(e).contains('quyền'); // l10n-ignore: checks the Vietnamese error text
            final msg = cloudErrorMessage(e, pageCtx.l10n);
            showHubSnackBar(
              pageCtx,
              denied
                  ? pageCtx.l10n.spaceFamilyLimit
                  : pageCtx.l10n.spaceCreateFamilyFailed(msg),
              icon: Icons.lock_outline_rounded,
              accentColor: AppTheme.primaryAmber,
            );
          }
          return false;
        }
        if (context.mounted) {
          showHubSnackBar(
            context,
            context.l10n.spaceCreatedSwitched(clean),
            icon: Icons.check_circle_rounded,
          );
        }
        return true;
      }

      if (selectedType == AppSpace.clan && useCloud && cloud.clan != null) {
        if (state.authAccount.cloudLevel == 'senior') {
          showHubSnackBar(
            pageCtx,
            pageCtx.l10n.spaceSeniorNoClan,
            icon: Icons.lock_outline_rounded,
            accentColor: AppTheme.primaryAmber,
          );
          return false;
        }
        if (state.isClanCloudBound) {
          showHubSnackBar(
            pageCtx,
            pageCtx.l10n.spaceOneClan,
            icon: Icons.lock_outline_rounded,
            accentColor: AppTheme.primaryAmber,
          );
          return false;
        }
        if (user == null || state.cloudSessionExpired) {
          showHubSnackBar(
            pageCtx,
            pageCtx.l10n.spaceSessionExpiredClan,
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
            final denied = cloudErrorMessage(e).contains('quyền'); // l10n-ignore: checks the Vietnamese error text
            final msg = cloudErrorMessage(e, pageCtx.l10n);
            showHubSnackBar(
              pageCtx,
              denied
                  ? pageCtx.l10n.spaceClanLimit
                  : pageCtx.l10n.spaceCreateClanFailed(msg),
              icon: Icons.lock_outline_rounded,
              accentColor: AppTheme.primaryAmber,
            );
          }
          return false;
        }
        if (context.mounted) {
          showHubSnackBar(
            context,
            context.l10n.spaceClanCreatedSwitched(clean),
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
        context.l10n.spaceCreatedSwitched(clean),
        icon: Icons.check_circle_rounded,
      );
      return true;
    },
  );
  // Không dispose ngay: trang form còn đang đóng (hiệu ứng).
}
