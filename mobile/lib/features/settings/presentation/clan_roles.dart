import 'package:flutter/material.dart';

import '../../../core/cloud/cloud_scope.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../onboarding/presentation/sign_in_screen.dart';

/// "Ban và nhiệm vụ": who holds each clan duty (DEC-002).
class ClanDutiesSection extends StatelessWidget {
  final FamilyHubState state;
  const ClanDutiesSection({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: context.l10n.settingsDutiesTitle,
          actionLabel: context.l10n.settingsWhoCanDoWhat,
          onAction: () => showWhoCanDoWhat(context),
        ),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
          child: Column(
            children: [
              for (var i = 0; i < ClanDuty.values.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 72),
                _row(context, ClanDuty.values[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, ClanDuty d) {
    final holders = state.clanDutyHolders(d);
    return HubListRow(
      icon: d.icon,
      iconColor: AppTheme.primaryEmerald,
      title: d.label,
      subtitle: holders.isEmpty
          ? context.l10n.settingsDutyNoneAdminCovers
          : holders.map((m) => m.name).join(', '),
      trailing: const Icon(Icons.chevron_right_rounded, size: 20, color: AppTheme.inkMuted),
      onTap: () => showClanDutySheet(context, state, d),
    );
  }
}

/// "Ban khuyến học: Nguyễn Minh Tuấn" line at the top of a module.
class ClanDutyHoldersLine extends StatelessWidget {
  final FamilyHubState state;
  final ClanDuty duty;
  const ClanDutyHoldersLine({super.key, required this.state, required this.duty});

  @override
  Widget build(BuildContext context) {
    final holders = state.clanDutyHolders(duty);
    final names = holders.isEmpty
        ? context.l10n.settingsDutyUnassignedLine
        : holders.map((m) => m.name).join(', ');
    return Row(
      children: [
        Icon(duty.icon, size: 16, color: AppTheme.muted(context)),
        const SizedBox(width: HubSpacing.xs),
        Expanded(
          child: Text(
            '${duty.label}: $names',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(context)),
          ),
        ),
        if (state.canAssignRoles(AppSpace.clan))
          HubRowAction(
            label: context.l10n.commonChange,
            outlined: true,
            onPressed: () => showClanDutySheet(context, state, duty),
          ),
      ],
    );
  }
}

Future<void> _updateClanDuty(
  BuildContext ctx,
  FamilyHubState state,
  SpaceMember member,
  ClanDuty duty,
  bool on,
) async {
  final clan = CloudScope.maybeOf(ctx)?.clan;
  if (state.isClanCloudBound && member.id.startsWith('cm_') && clan != null) {
    final uid = member.id.substring(3);
    final next = [
      ...member.duties.where((x) => x != duty.name),
      if (on) duty.name,
    ];
    try {
      await clan.setMemberDuties(uid, next);
    } catch (e) {
      if (ctx.mounted) {
        showHubSnackBar(ctx, cloudErrorMessage(e));
      }
    }
    return;
  }
  state.setClanDuty(member.id, duty, on);
}

/// One duty: what it allows, who holds it, and (admins) give or take it.
Future<void> showClanDutySheet(BuildContext context, FamilyHubState state, ClanDuty d) {
  return showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: HubBreakpoints.maxFormWidth,
    builder: (ctx) => ListenableBuilder(
      listenable: state,
      builder: (ctx, _) {
        final isDialog = ctx.hubUsesDialogOverlay;
        final holders = state.clanDutyHolders(d);
        final canAssign = state.canAssignRoles(AppSpace.clan);
        final others = state
            .spaceSettings(AppSpace.clan)
            .members
            .where((m) => !m.hasDuty(d) && m.accessLevel != SpaceAccessLevel.viewer)
            .toList();
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            HubSpacing.md,
            isDialog ? HubSpacing.md : HubSpacing.sm,
            HubSpacing.md,
            HubSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isDialog) ...[
                const HubSheetHandle(),
                const SizedBox(height: HubSpacing.md),
              ],
              Row(
                children: [
                  SoftIconBadge(icon: d.icon, color: AppTheme.primaryEmerald, size: 40),
                  const SizedBox(width: HubSpacing.sm),
                  Expanded(
                    child: Text(
                      d.label,
                      style: TextStyle(
                        fontSize: HubFontSize.title,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink(ctx),
                      ),
                    ),
                  ),
                  if (isDialog) const CloseButton(),
                ],
              ),
              const SizedBox(height: HubSpacing.sm),
              Text(
                ctx.l10n.settingsDutyAllows(d.rightsIn(ctx.l10n)),
                style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.ink(ctx)),
              ),
              const SizedBox(height: HubSpacing.md),
              Text(
                ctx.l10n.settingsDutyHolders,
                style: TextStyle(
                  fontSize: HubFontSize.caption,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.muted(ctx),
                ),
              ),
              const SizedBox(height: HubSpacing.xxs),
              if (holders.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
                  child: Text(
                    ctx.l10n.settingsDutyNoHolder,
                    style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
                  ),
                ),
              for (final m in holders)
                HubListRow(
                  icon: Icons.person_outline_rounded,
                  iconColor: AppTheme.primaryEmerald,
                  title: m.name,
                  subtitle: m.accessLevel.shortLabelFor(AppSpace.clan, ctx.l10n),
                  trailing: canAssign
                      ? HubRowAction(
                          label: ctx.l10n.commonRemove,
                          outlined: true,
                          onPressed: () => _updateClanDuty(ctx, state, m, d, false),
                        )
                      : null,
                ),
              if (canAssign) ...[
                const SizedBox(height: HubSpacing.sm),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.person_add_alt_rounded, size: 18),
                    label: hubButtonLabel(ctx.l10n.settingsDutyAssignOther),
                    onPressed: others.isEmpty
                        ? null
                        : () async {
                            final pick = await showHubSelectSheet<String>(
                              context: ctx,
                              title: ctx.l10n.settingsDutyAssignTitle(d.label.toLowerCase()),
                              selectedValue: null,
                              options: [
                                for (final m in others)
                                  HubSelectOption(
                                    value: m.id,
                                    label: m.name,
                                    subtitle: m.accessLevel.shortLabelFor(AppSpace.clan, ctx.l10n),
                                  ),
                              ],
                            );
                            if (!ctx.mounted || pick?.value == null) return;
                            final picked = others
                                .where((m) => m.id == pick!.value)
                                .firstOrNull;
                            if (picked != null) {
                              await _updateClanDuty(ctx, state, picked, d, true);
                            }
                          },
                  ),
                ),
              ] else ...[
                const SizedBox(height: HubSpacing.sm),
                Text(
                  ctx.l10n.settingsDutyAdminOnly,
                  style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(ctx)),
                ),
              ],
            ],
          ),
        );
      },
    ),
  );
}

/// Summary of what each level and duty may do in the clan.
Future<void> showWhoCanDoWhat(BuildContext context) {
  const levels = [
    SpaceAccessLevel.admin,
    SpaceAccessLevel.manager,
    SpaceAccessLevel.member,
    SpaceAccessLevel.viewer,
  ];
  return showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: HubBreakpoints.maxFormWidth,
    builder: (ctx) {
      final isDialog = ctx.hubUsesDialogOverlay;
      Widget block(IconData icon, Color color, String title, String body) => Padding(
            padding: const EdgeInsets.only(bottom: HubSpacing.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SoftIconBadge(icon: icon, color: color, size: 32),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: HubFontSize.body,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink(ctx),
                        ),
                      ),
                      Text(
                        body,
                        style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
      Widget head(String t) => Padding(
            padding: const EdgeInsets.only(top: HubSpacing.xs, bottom: HubSpacing.sm),
            child: Text(
              t,
              style: TextStyle(
                fontSize: HubFontSize.caption,
                fontWeight: FontWeight.w700,
                color: AppTheme.muted(ctx),
              ),
            ),
          );
      final items = <Widget>[
        if (!isDialog) ...[
          const HubSheetHandle(),
          const SizedBox(height: HubSpacing.md),
          Text(
            ctx.l10n.settingsWhoCanDoWhat,
            style: TextStyle(
              fontSize: HubFontSize.title,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink(ctx),
            ),
          ),
        ] else
          Row(
            children: [
              Expanded(
                child: Text(
                  ctx.l10n.settingsWhoCanDoWhat,
                  style: TextStyle(
                    fontSize: HubFontSize.title,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(ctx),
                  ),
                ),
              ),
              const CloseButton(),
            ],
          ),
        const SizedBox(height: HubSpacing.xs),
        Text(
          ctx.l10n.settingsWhoCanDoWhatIntro,
          style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
        ),
        const SizedBox(height: HubSpacing.md),
        head(ctx.l10n.settingsAccessLevels),
        for (final l in levels)
          block(l.icon, l.color, l.labelFor(AppSpace.clan, ctx.l10n), l.descriptionFor(AppSpace.clan, ctx.l10n)),
        head(ctx.l10n.settingsDuties),
        for (final d in ClanDuty.values)
          block(d.icon, AppTheme.primaryEmerald, d.labelIn(ctx.l10n), d.rightsIn(ctx.l10n)),
        const SizedBox(height: HubSpacing.xs),
        Text(
          ctx.l10n.settingsWhoCanDoWhatFooter,
          style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(ctx)),
        ),
      ];
      if (isDialog) {
        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(
            HubSpacing.md,
            HubSpacing.md,
            HubSpacing.md,
            HubSpacing.lg,
          ),
          children: items,
        );
      }
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.sm, HubSpacing.md, HubSpacing.lg),
          children: items,
        ),
      );
    },
  );
}
