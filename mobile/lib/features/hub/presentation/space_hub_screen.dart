import 'package:flutter/material.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../genealogy/presentation/genealogy_dual_view.dart';
import '../../onboarding/presentation/account_identity_sheets.dart';
import '../../settings/presentation/settings_screen.dart';
import 'clan_pdf_export_page.dart';

/// Tab 4: Cá Nhân / Gia Đình / Dòng Họ — Dữ liệu động từ Settings 3 tầng + Gia Phả.
class SpaceHubScreen extends StatefulWidget {
  final ScrollController? scrollController;
  const SpaceHubScreen({super.key, this.scrollController});

  @override
  State<SpaceHubScreen> createState() => _SpaceHubScreenState();
}

class _SpaceHubScreenState extends State<SpaceHubScreen> {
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

  Widget _buildPersonalHub(BuildContext context, FamilyHubState state) {
    final profile = state.userProfile;
    final personalExpenseCount = state.expensesForSpace(AppSpace.personal).length;
    final personalVaultCount = state.vaultDocsForSpace(AppSpace.personal).length;

    return ListView(
      controller: widget.scrollController,
      physics: AppTheme.scrollPhysics,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              PersonMonogramAvatar(
                name: profile.fullName,
                size: 68,
                startColor: state.spaceSettings(AppSpace.personal).accentColor,
                endColor: AppTheme.royalIndigo,
              ),
              const SizedBox(height: 12),
              Text(
                profile.fullName,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: AppTheme.ink(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${profile.email} • ${state.maskPhone(profile.phone)}',
                style: TextStyle(fontSize: 13, color: AppTheme.muted(context)),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  PersonLifecycleBadge(
                    status: state.authAccount.isCloudSignedIn
                        ? PersonLifecycleStatus.claimed
                        : PersonLifecycleStatus.managed,
                  ),
                  StatusPill(
                    label: 'Sinh ${profile.birthDate}',
                    backgroundColor: AppTheme.tintSky(context),
                    textColor: AppTheme.onTintSky(context),
                    fontSize: 11.5,
                  ),
                  StatusPill(
                    label: 'Nhóm máu ${profile.bloodType}',
                    backgroundColor: AppTheme.tintRose(context),
                    textColor: AppTheme.onTintRose(context),
                    fontSize: 11.5,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.edit_rounded, size: 17),
                      label: const Text('Sửa Hồ sơ'),
                      onPressed: () => _openSettings(context, 1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      icon: Icon(
                        state.authAccount.isCloudSignedIn
                            ? Icons.verified_user_rounded
                            : Icons.login_rounded,
                        size: 17,
                      ),
                      label: Text(
                        state.authAccount.isCloudSignedIn
                            ? 'Tài khoản'
                            : 'Đăng nhập',
                      ),
                      onPressed: () => showAccountAuthSheet(context, state),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              ListTile(
                leading: const SoftIconBadge(
                  icon: Icons.lock_person_rounded,
                  color: AppTheme.primaryEmerald,
                ),
                title: const Text(
                  'Sổ tay cá nhân riêng tư',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                ),
                subtitle: Text(
                  '$personalExpenseCount giao dịch riêng • $personalVaultCount giấy tờ cá nhân',
                  style: const TextStyle(fontSize: 12.5),
                ),
                trailing: Icon(Icons.chevron_right_rounded,
                    color: AppTheme.muted(context)),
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
                title: const Text(
                  'Cài đặt không gian Cá nhân',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                ),
                subtitle: const Text(
                  'Đổi tên, chọn màu & bật tắt tính năng riêng',
                  style: TextStyle(fontSize: 12.5),
                ),
                trailing: Icon(Icons.chevron_right_rounded,
                    color: AppTheme.muted(context)),
                onTap: () =>
                    _openSettings(context, 2, space: AppSpace.personal),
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
                title: const Text(
                  'Cài đặt Ứng dụng & Sao lưu',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                ),
                subtitle: const Text(
                  'Sáng/Tối, cỡ chữ, đổi PIN két sắt & sao lưu dữ liệu',
                  style: TextStyle(fontSize: 12.5),
                ),
                trailing: Icon(Icons.chevron_right_rounded,
                    color: AppTheme.muted(context)),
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
                title: const Text(
                  'Chế Độ Người Cao Tuổi',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                ),
                subtitle: const Text(
                  'Cỡ chữ lớn, tương phản cao & nút SOS 115',
                  style: TextStyle(fontSize: 12.5),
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
        ),
      ],
    );
  }

  Widget _buildFamilyHub(BuildContext context, FamilyHubState state) {
    final famCfg = state.spaceSettings(AppSpace.family);
    final clanCfg = state.spaceSettings(AppSpace.clan);

    return ListView(
      controller: widget.scrollController,
      physics: AppTheme.scrollPhysics,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        SectionHeader(
          title: state.spaceTitleFor(AppSpace.family),
          trailing: GestureDetector(
            onTap: () => _openSettings(context, 2, space: AppSpace.family),
            child: StatusPill(
              label: '${famCfg.members.length} Thành viên • Cài đặt',
              backgroundColor: famCfg.accentColor.withValues(alpha: 0.14),
              textColor: famCfg.accentColor,
            ),
          ),
        ),
        const SizedBox(height: 12),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < famCfg.members.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    indent: 68,
                    endIndent: 16,
                    color: AppTheme.divider(context),
                  ),
                InkWell(
                  onTap: () =>
                      _openSettings(context, 2, space: AppSpace.family),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PersonMonogramAvatar(
                          name: famCfg.members[i].name,
                          size: 42,
                          startColor: famCfg.members[i].accessLevel.color,
                          endColor: famCfg.members[i].accessLevel.color
                              .withValues(alpha: 0.78),
                          badgeIcon: famCfg.members[i].accessLevel ==
                                  SpaceAccessLevel.admin
                              ? Icons.workspace_premium_rounded
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Builder(builder: (_) {
                            final m = famCfg.members[i];
                            final person = state.personForId(m.effectivePersonId);
                            final relLabel = state.relativeRelationFor(
                              m.effectivePersonId,
                              fallback: m.relation,
                            );
                            final status = person?.lifecycleStatus ??
                                PersonLifecycleStatus.managed;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m.name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    color: AppTheme.ink(context),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$relLabel${m.note.isNotEmpty ? " (${m.note})" : ""}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: AppTheme.muted(context),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    StatusPill(
                                      label: m.accessLevel
                                          .shortLabelFor(AppSpace.family),
                                      icon: m.accessLevel.icon,
                                      backgroundColor: m.accessLevel.color
                                          .withValues(alpha: 0.14),
                                      textColor: m.accessLevel.color,
                                      fontSize: 11,
                                    ),
                                    PersonLifecycleBadge(status: status),
                                  ],
                                ),
                              ],
                            );
                          }),
                        ),
                        if (state.canManageMembers(AppSpace.family) &&
                            (state
                                    .personForId(
                                        famCfg.members[i].effectivePersonId)
                                    ?.canBeInvited ??
                                true))
                          IconButton(
                            tooltip: 'Mời ${famCfg.members[i].name}',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.qr_code_2_rounded,
                                size: 18, color: AppTheme.accentIndigo),
                            onPressed: () => showCreateInviteSheet(
                              context,
                              state,
                              space: AppSpace.family,
                              directMember: famCfg.members[i],
                            ),
                          ),
                        if (famCfg.members[i].phone.isNotEmpty)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.call_rounded,
                                size: 18, color: AppTheme.primaryEmerald),
                            onPressed: () {
                              HubHaptics.light();
                              NativeActionsService.dialPhone(
                                  famCfg.members[i].phone);
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              Divider(height: 1, color: AppTheme.divider(context)),
              TextButton.icon(
                icon: const Icon(Icons.settings_rounded, size: 17),
                label: const Text('Quản lý thành viên & cài đặt Gia đình'),
                onPressed: () =>
                    _openSettings(context, 2, space: AppSpace.family),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        RepaintBoundary(
          child: Container(
            decoration: BoxDecoration(
              borderRadius: HubRadius.lgAll,
              gradient: LinearGradient(
                colors: [
                  Color.lerp(clanCfg.accentColor, const Color(0xFF451A03), 0.45)!,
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
                      const StatusPill(
                        label: 'GIA PHẢ DÒNG HỌ',
                        backgroundColor: Color(0x33FFFFFF),
                        textColor: Colors.white,
                        fontSize: 10.5,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        state.spaceTitleFor(AppSpace.clan),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${state.genealogy.members.length} thành viên nhiều thế hệ. Mọi thông tin tài chính & riêng tư gia đình luôn được tách biệt khỏi cấp Dòng họ.',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: 0.88),
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppTheme.primaryAmberDark,
                          ),
                          icon: const Icon(Icons.account_tree_rounded),
                          label: const Text('Mở Cây Phả Hệ & Sơ Đồ Họ Hàng'),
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
    );
  }

  Widget _buildClanHub(BuildContext context, FamilyHubState state) {
    final clanCfg = state.spaceSettings(AppSpace.clan);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
          child: SoftSurfaceCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                SoftIconBadge(
                  icon: Icons.account_balance_rounded,
                  color: clanCfg.accentColor,
                  size: 44,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.spaceTitleFor(AppSpace.clan),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      Text(
                        'Trưởng họ: ${clanCfg.clanHeadName} • ${state.genealogy.members.length} hồ sơ',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.onTintAmber(context),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  icon: const Icon(Icons.settings_rounded, size: 19),
                  tooltip: 'Cài đặt Dòng họ',
                  onPressed: () =>
                      _openSettings(context, 2, space: AppSpace.clan),
                ),
                if (state.isModuleEnabled(
                    OptionalModule.genealogyBook, AppSpace.clan)) ...[
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.picture_as_pdf_rounded),
                    tooltip: 'Xuất PDF Gia Phả & Lịch Giỗ',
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
