import 'package:flutter/material.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../genealogy/presentation/genealogy_dual_view.dart';
import '../../members/presentation/member_profile_screen.dart';
import '../../onboarding/presentation/account_identity_sheets.dart';
import '../../settings/presentation/settings_screen.dart';
import 'clan_pdf_export_page.dart';
import 'clan_start.dart';

/// Tab 4: Cá Nhân / Gia Đình / Dòng Họ — Dữ liệu động từ Settings 3 tầng + Gia Phả.
class SpaceHubScreen extends StatefulWidget {
  final ScrollController? scrollController;
  const SpaceHubScreen({super.key, this.scrollController});

  @override
  State<SpaceHubScreen> createState() => _SpaceHubScreenState();
}

class _SpaceHubScreenState extends State<SpaceHubScreen> {
  String? _selectedFamilyPersonId;

  void _openSettings(BuildContext context, int initialTab, {AppSpace? space}) {
    HubHaptics.selection();
    Navigator.of(context).push(
      HubPageRoute<void>(
        builder: (_) => SettingsScreen(
          initialTab: initialTab,
          initialSpace: space,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);

    switch (state.activeSpace) {
      case AppSpace.personal:
        return _buildPersonalHub(context, state);
      case AppSpace.family:
        return _buildFamilyHub(context, state);
      case AppSpace.clan:
        return _buildClanHub(context, state);
    }
  }

  Widget _buildPersonalProfileCard(BuildContext context, FamilyHubState state) {
    final profile = state.userProfile;
    final email = state.authAccount.email.isNotEmpty
        ? state.authAccount.email
        : profile.email;
    final cloud = CloudScope.maybeOf(context);
    final l10n = context.l10n;

    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.lg),
      child: Column(
        children: [
          PersonMonogramAvatar(
            name: profile.fullName,
            avatarPath: profile.avatarPath,
            size: 68,
            startColor: state.spaceSettings(AppSpace.personal).accentColor,
            endColor: AppTheme.royalIndigo,
          ),
          const SizedBox(height: HubSpacing.sm),
          Text(
            profile.fullName,
            style: TextStyle(
              fontSize: HubFontSize.heading,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: AppTheme.ink(context),
            ),
          ),
          const SizedBox(height: HubSpacing.xxs),
          Text(
            [
              if (email.isNotEmpty) email,
              if (profile.phone.isNotEmpty) state.maskPhone(profile.phone),
            ].join(' · '),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: HubFontSize.small,
              color: AppTheme.muted(context),
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
          // Plain info line instead of three pills; own profile needs no
          // "managed" status (the Đăng nhập button already says it).
          Text(
            [
              if (profile.birthDate.isNotEmpty) l10n.commonBornOn(profile.birthDate),
              if (profile.bloodType.isNotEmpty)
                '${l10n.commonBloodType} ${profile.bloodType}',
            ].join(' · '),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: HubFontSize.small,
              color: AppTheme.muted(context),
            ),
          ),
          const SizedBox(height: HubSpacing.sm),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.edit_rounded, size: 17),
                  label: hubButtonLabel(l10n.commonEditProfile),
                  onPressed: () => _openSettings(context, 1),
                ),
              ),
              if (cloud != null) ...[
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: FilledButton.tonalIcon(
                    icon: Icon(
                      (cloud.auth.currentUser != null || state.isAnyCloudBound)
                          ? Icons.verified_user_rounded
                          : Icons.login_rounded,
                      size: 17,
                    ),
                    label: hubButtonLabel(
                      (cloud.auth.currentUser != null || state.isAnyCloudBound)
                          ? l10n.accountTitle
                          : l10n.accountSignIn,
                    ),
                    onPressed: () => _openSettings(context, 1),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalQuickSettingsCard(
    BuildContext context,
    FamilyHubState state,
  ) {
    final personalExpenseCount =
        state.expensesForSpace(AppSpace.personal).length;
    final personalVaultCount =
        state.vaultDocsForSpace(AppSpace.personal).length;
    final l10n = context.l10n;

    return SoftSurfaceCard(
      padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
      child: Column(
        children: [
          ListTile(
            leading: const SoftIconBadge(
              icon: Icons.lock_person_rounded,
              color: AppTheme.primaryEmerald,
            ),
            title: Text(
              l10n.hubPersonalNotebook,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: HubFontSize.small,
              ),
            ),
            subtitle: Text(
              PlatformCapabilities.canAccessVault
                  ? l10n.hubPersonalNotebookCountsVault(
                      personalExpenseCount,
                      personalVaultCount,
                    )
                  : l10n.hubPersonalNotebookCounts(personalExpenseCount),
              style: const TextStyle(fontSize: HubFontSize.caption),
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.muted(context),
            ),
            onTap: () => state.setTabIndex(2),
          ),
          Divider(
            height: 1,
            indent: 68,
            endIndent: 16,
            color: AppTheme.divider(context),
          ),
          ListTile(
            leading: const SoftIconBadge(
              icon: Icons.workspaces_rounded,
              color: AppTheme.accentSky,
            ),
            title: Text(
              l10n.hubPersonalSpaceSettings,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: HubFontSize.small,
              ),
            ),
            subtitle: Text(
              l10n.hubPersonalSpaceSettingsHint,
              style: TextStyle(fontSize: HubFontSize.caption),
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.muted(context),
            ),
            onTap: () => _openSettings(context, 2, space: AppSpace.personal),
          ),
          Divider(
            height: 1,
            indent: 68,
            endIndent: 16,
            color: AppTheme.divider(context),
          ),
          ListTile(
            leading: const SoftIconBadge(
              icon: Icons.tune_rounded,
              color: AppTheme.accentIndigo,
            ),
            title: Text(
              l10n.hubAppSettings,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: HubFontSize.small,
              ),
            ),
            subtitle: Text(
              l10n.hubAppSettingsHint,
              style: TextStyle(fontSize: HubFontSize.caption),
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: AppTheme.muted(context),
            ),
            onTap: () => _openSettings(context, 0),
          ),
          Divider(
            height: 1,
            indent: 68,
            endIndent: 16,
            color: AppTheme.divider(context),
          ),
          ListTile(
            leading: const SoftIconBadge(
              icon: Icons.elderly_rounded,
              color: AppTheme.primaryAmber,
            ),
            title: Text(
              l10n.hubSeniorMode,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: HubFontSize.small,
              ),
            ),
            subtitle: Text(
              PlatformCapabilities.canCallPhoneDirect
                  ? l10n.hubSeniorModeHintCall
                  : l10n.hubSeniorModeHint,
              style: const TextStyle(fontSize: HubFontSize.caption),
            ),
            trailing: Switch(
              value: state.isSeniorMode,
              activeThumbColor: AppTheme.primaryEmerald,
              onChanged: (v) {
                HubHaptics.light();
                state.toggleSeniorMode(v);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalHub(BuildContext context, FamilyHubState state) {
    return LayoutBuilder(
      builder: (innerCtx, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(innerCtx);
        final profileCard = _buildPersonalProfileCard(innerCtx, state);
        final quickSettingsCard =
            _buildPersonalQuickSettingsCard(innerCtx, state);

        if (availableWidth >= HubBreakpoints.expanded) {
          return ListView(
            controller: widget.scrollController,
            physics: AppTheme.scrollPhysics,
            padding: hubPagePadding(
              innerCtx,
              top: 16,
              bottom: 28,
              maxWidth: HubBreakpoints.maxWideContentWidth,
              availableWidth: availableWidth,
            ),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: profileCard),
                  const SizedBox(width: HubSpacing.lg),
                  Expanded(flex: 7, child: quickSettingsCard),
                ],
              ),
            ],
          );
        }

        return ListView(
          controller: widget.scrollController,
          physics: AppTheme.scrollPhysics,
          padding: hubPagePadding(
            innerCtx,
            top: 8,
            bottom: 28,
            availableWidth: availableWidth,
          ),
          children: [
            profileCard,
            const SizedBox(height: HubSpacing.sm),
            quickSettingsCard,
          ],
        );
      },
    );
  }

  Widget _buildFamilyHub(BuildContext context, FamilyHubState state) {
    final famCfg = state.spaceSettings(AppSpace.family);
    final clanCfg = state.spaceSettings(AppSpace.clan);
    final hasSelected = _selectedFamilyPersonId != null &&
        famCfg.members
            .any((m) => m.effectivePersonId == _selectedFamilyPersonId);
    final effectivePersonId = hasSelected
        ? _selectedFamilyPersonId
        : (famCfg.members.isNotEmpty
            ? famCfg.members.first.effectivePersonId
            : null);

    return HubListDetail(
      expandedListWidth: 360,
      largeListWidth: 420,
      listBuilder: (innerCtx, isSplit) => ListView(
        controller: widget.scrollController,
        physics: AppTheme.scrollPhysics,
        padding: isSplit
            ? const EdgeInsets.fromLTRB(HubSpacing.md, 8, HubSpacing.md, 28)
            : hubPagePadding(innerCtx, top: 8, bottom: 28),
        children: [
          SectionHeader(
            title: state.spaceTitleFor(AppSpace.family),
            trailing: HubClickable(
              borderRadius: HubRadius.pillAll,
              onTap: () => _openSettings(innerCtx, 2, space: AppSpace.family),
              child: StatusPill(
                label: context.l10n.commonMemberCount(famCfg.members.length),
                backgroundColor: famCfg.accentColor.withValues(alpha: 0.14),
                textColor: famCfg.accentColor,
              ),
            ),
          ),
          const SizedBox(height: HubSpacing.sm),
          SoftSurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
            child: Column(
              children: [
                for (var i = 0; i < famCfg.members.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 72,
                      endIndent: 16,
                      color: AppTheme.divider(innerCtx),
                    ),
                  Builder(builder: (rowCtx) {
                    final m = famCfg.members[i];
                    final person = state.personForId(m.effectivePersonId);
                    final memberName =
                        (person != null && person.fullName.trim().isNotEmpty)
                            ? person.fullName
                            : m.name;
                    final memberPhone =
                        (person != null && person.phone.trim().isNotEmpty)
                            ? person.phone
                            : m.phone;
                    final relLabel = state.relativeRelationFor(
                      m.effectivePersonId,
                      fallback: m.relation,
                    );
                    final status =
                        person?.lifecycleStatus ?? PersonLifecycleStatus.managed;
                    final canInvite = state.canManageMembers(AppSpace.family) &&
                        (person?.canBeInvited ?? true);
                    final isSelected =
                        isSplit && m.effectivePersonId == effectivePersonId;
                    final row = HubMemberRow(
                      name: memberName,
                      avatarPath: person?.avatarPath ?? m.avatarPath,
                      relation:
                          '$relLabel${m.note.isNotEmpty ? " · ${m.note}" : ""}',
                      accessLabel: m.accessLevel.shortLabelFor(AppSpace.family),
                      accessColor: m.accessLevel.color,
                      extraStatus: [status.label],
                      isAdmin: m.accessLevel == SpaceAccessLevel.admin,
                      onTap: isSplit
                          ? () => setState(() =>
                              _selectedFamilyPersonId = m.effectivePersonId)
                          : () => openMemberProfile(
                                innerCtx,
                                m.effectivePersonId,
                              ),
                      actions: [
                        canInvite
                            ? IconButton(
                                tooltip: context.l10n.hubInviteMember(memberName),
                                icon: const Icon(Icons.qr_code_2_rounded,
                                    size: 20, color: AppTheme.accentIndigo),
                                onPressed: () => showCreateInviteSheet(
                                  innerCtx,
                                  state,
                                  space: AppSpace.family,
                                  directMember: m,
                                ),
                              )
                            : null,
                        memberPhone.isNotEmpty
                            ? IconButton(
                                tooltip: context.l10n.commonCallPerson(memberName),
                                icon: const Icon(Icons.call_rounded,
                                    size: 20, color: AppTheme.primaryEmerald),
                                onPressed: () {
                                  HubHaptics.light();
                                  if (!PlatformCapabilities.canCallPhoneDirect) {
                                    showHubSnackBar(
                                      innerCtx,
                                      PlatformCapabilities.directCallPhoneNotice(
                                        memberName,
                                        memberPhone,
                                      ),
                                      icon: Icons.call_rounded,
                                    );
                                    return;
                                  }
                                  NativeActionsService.dialPhone(memberPhone);
                                },
                              )
                            : null,
                      ],
                    );
                    if (!isSelected) return row;
                    return Material(
                      color: AppTheme.tintSurface(rowCtx, famCfg.accentColor),
                      child: row,
                    );
                  }),
                ],
                Divider(height: 1, color: AppTheme.divider(innerCtx)),
                TextButton.icon(
                  icon: const Icon(Icons.settings_rounded, size: 17),
                  label: Text(context.l10n.hubMembersAndSettings),
                  onPressed: () =>
                      _openSettings(innerCtx, 2, space: AppSpace.family),
                ),
              ],
            ),
          ),
          const SizedBox(height: HubSpacing.md),
          if (!state.hasClan)
            const ClanStartPanel()
          else
            RepaintBoundary(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: HubRadius.lgAll,
                  gradient: LinearGradient(
                    colors: [
                      Color.lerp(
                          clanCfg.accentColor, const Color(0xFF451A03), 0.45)!,
                      clanCfg.accentColor,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: AppTheme.coloredShadow(clanCfg.accentColor),
                ),
                child: ClipRRect(
                  borderRadius: HubRadius.lgAll,
                  child: CustomPaint(
                    painter: const HeritagePatternPainter(),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          StatusPill(
                            label: context.l10n.hubClanGenealogyLabel,
                            backgroundColor: Color(0x33FFFFFF),
                            textColor: Colors.white,
                            fontSize: HubFontSize.caption,
                          ),
                          const SizedBox(height: HubSpacing.sm),
                          Text(
                            state.spaceTitleFor(AppSpace.clan),
                            style: const TextStyle(
                              fontSize: HubFontSize.heading,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: HubSpacing.xs),
                          Text(
                            context.l10n.hubGenealogySummary(state.genealogy.members.length),
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              color: Colors.white.withValues(alpha: 0.88),
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: HubSpacing.md),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppTheme.primaryAmberDark,
                              ),
                              icon: const Icon(Icons.account_tree_rounded),
                              label: Text(context.l10n.hubOpenFamilyTree),
                              onPressed: () {
                                HubHaptics.selection();
                                state.setSpace(AppSpace.clan);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      detailPane: effectivePersonId == null
          ? HubEmptyState(
              icon: Icons.people_outline_rounded,
              title: context.l10n.hubNoMembers,
              subtitle: context.l10n.hubNoMembersHint,
            )
          : MemberProfileBody(
              key: ValueKey<String>(effectivePersonId),
              personId: effectivePersonId,
              embedded: true,
            ),
    );
  }

  Widget _buildClanHub(BuildContext context, FamilyHubState state) {
    final clanCfg = state.spaceSettings(AppSpace.clan);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.xs, HubSpacing.md, 2),
          child: SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Row(
              children: [
                SoftIconBadge(
                  icon: Icons.account_balance_rounded,
                  color: clanCfg.accentColor,
                  size: 44,
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.spaceTitleFor(AppSpace.clan),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: HubFontSize.body,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      Text(
                        [
                          if (state.clanHeadDisplayName.isNotEmpty)
                            context.l10n.commonClanHeadLine(state.clanHeadDisplayName),
                          context.l10n.hubProfileCount(state.genealogy.members.length),
                        ].join(' • '),
                        style: TextStyle(
                          fontSize: HubFontSize.caption,
                          color: AppTheme.onTintAmber(context),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  icon: const Icon(Icons.settings_rounded, size: 19),
                  tooltip: context.l10n.hubClanSettings,
                  onPressed: () =>
                      _openSettings(context, 2, space: AppSpace.clan),
                ),
                if (state.isModuleEnabled(
                    OptionalModule.genealogyBook, AppSpace.clan)) ...[
                  const SizedBox(width: HubSpacing.xxs),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.picture_as_pdf_rounded),
                    tooltip: context.l10n.hubExportPdf,
                    onPressed: () => openClanPdfExportPage(context, state),
                  ),
                ],
              ],
            ),
          ),
        ),
        const Expanded(
          child: GenealogyDualView(),
        ),
      ],
    );
  }
}
