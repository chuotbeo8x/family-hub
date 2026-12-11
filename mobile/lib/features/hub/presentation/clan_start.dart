import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/widgets/usage_limit_sheet.dart';
import '../../../core/cloud/usage_limits.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../onboarding/presentation/account_identity_sheets.dart';
import '../../onboarding/presentation/sign_in_screen.dart';
import '../../settings/presentation/account_sync_section.dart';

// A clan is opt-in (DEC-001): join one with an invite code / QR (the only
// way in, DEC-003) or start a new one. Whoever starts it is the digital
// admin, not automatically "Trưởng họ" (DEC-002).

/// The two ways into a clan, shown wherever the clan would be.
class ClanStartPanel extends StatelessWidget {
  final bool compact;
  const ClanStartPanel({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final accent = AppSpace.clan.defaultColor;
    final l10n = context.l10n;
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SoftIconBadge(
                  icon: Icons.account_tree_rounded, color: accent, size: 44),
              HubGap.sm,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.commonClan, style: HubText.heading(context)),
                    Text(
                      l10n.clanStartNotInClan,
                      style: HubText.bodySmall(context)
                          .copyWith(color: AppTheme.muted(context)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          HubGap.md,
          _Option(
            icon: Icons.qr_code_scanner_rounded,
            title: l10n.clanStartJoin,
            subtitle: l10n.clanStartJoinHint,
            onTap: () {
              if (state.isExploreMode) {
                exitExploreFromUi(context, state);
                return;
              }
              showRedeemInviteSheet(context, state, clanOnly: true);
            },
          ),
          HubGap.xs,
          _Option(
            icon: Icons.add_circle_outline_rounded,
            title: l10n.clanStartCreateNew,
            subtitle: l10n.clanStartCreateNewHint,
            onTap: () {
              if (state.isExploreMode) {
                exitExploreFromUi(context, state);
                return;
              }
              showCreateClanForm(context, state);
            },
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _Option({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Material(
      color: AppTheme.tintSurface(context, primary),
      borderRadius: HubRadius.mdAll,
      child: InkWell(
        borderRadius: HubRadius.mdAll,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(HubSpacing.sm),
          child: Row(
            children: [
              Icon(icon, color: AppTheme.accentText(context, primary)),
              HubGap.sm,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: HubText.title(context).copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.accentText(context, primary),
                      ),
                    ),
                    Text(subtitle, style: HubText.caption(context)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  color: AppTheme.muted(context)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet with [ClanStartPanel] (from the space picker).
Future<void> showClanStartSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => const SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            HubSpacing.md, HubSpacing.sm, HubSpacing.md, HubSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HubSheetHandle(),
            HubGap.sm,
            ClanStartPanel(),
          ],
        ),
      ),
    ),
  );
}

/// Start a new clan: name, where it worships, which side it is for me.
Future<void> showCreateClanForm(
  BuildContext context,
  FamilyHubState state,
) async {
  if (state.isExploreMode) {
    await exitExploreFromUi(context, state);
    return;
  }
  final nameCtrl = TextEditingController();
  final placeCtrl = TextEditingController();
  String side = '';
  await openFullScreenForm(
    context: context,
    title: context.l10n.clanCreateTitle,
    saveLabel: context.l10n.clanCreateSave,
    accentColor: AppSpace.clan.defaultColor,
    onSave: (pageCtx, setFormState) async {
      if (nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.clanCreateNameMissing);
        return false;
      }
      // Sắp lập họ trên máy chủ: tài khoản đã tạo đủ số họ thì báo trước.
      final willCreateOnServer = !state.cloudSessionExpired &&
          !state.isClanCloudBound &&
          CloudScope.maybeOf(pageCtx)?.clan != null &&
          CloudScope.maybeOf(pageCtx)?.auth.currentUser != null;
      if (willCreateOnServer &&
          await stopIfOverLimit(
              pageCtx, (l) => l.checkCreateSpace(LimitSpace.clan))) {
        return false;
      }
      state.createClan(
        name: nameCtrl.text.trim(),
        templePlace: placeCtrl.text.trim(),
        side: side,
      );
      final cloud = (pageCtx.mounted ? CloudScope.maybeOf(pageCtx) : null) ??
          (context.mounted ? CloudScope.maybeOf(context) : null);
      final AuthUser? user = cloud?.auth.currentUser;
      if (cloud?.clan != null &&
          user != null &&
          !state.cloudSessionExpired &&
          !state.isClanCloudBound) {
        try {
          await cloud!.clan!.createClan(user);
          if (pageCtx.mounted || context.mounted) {
            unawaited(
              requestNotificationPermissionAfterCloudJoin(cloud, state),
            );
          }
        } catch (e) {
          if (pageCtx.mounted) {
            showHubSnackBar(pageCtx, cloudErrorMessage(e));
          } else if (context.mounted) {
            showHubSnackBar(context, cloudErrorMessage(e));
          }
        }
      }
      if (context.mounted) {
        final nav = Navigator.of(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (nav.canPop()) nav.popUntil((r) => r.isFirst);
        });
      }
      return true;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: pageCtx.l10n.commonClan,
        children: [
          TextField(
            controller: nameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: pageCtx.l10n.commonClanName),
          ),
          HubGap.sm,
          TextField(
            controller: placeCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration:
                InputDecoration(labelText: pageCtx.l10n.clanCreateTemple),
          ),
          HubGap.sm,
          HubChoiceChips<String>(
            label: pageCtx.l10n.clanCreateSideLabel,
            value: side,
            options: [
              for (final s in clanSideKeys)
                HubSelectOption(
                  value: s,
                  label: clanSideLabel(s, pageCtx.l10n),
                ),
            ],
            onChanged: (v) => setFormState(() => side = v),
          ),
        ],
      ),
      HubGap.sm,
      Text(
        pageCtx.l10n.clanCreateAdminNote,
        style: HubText.caption(pageCtx),
      ),
    ],
  );
}
