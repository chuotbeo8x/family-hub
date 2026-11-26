import 'package:flutter/material.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../genealogy/presentation/genealogy_dual_view.dart';
import '../../settings/presentation/settings_screen.dart';

/// Tab 4: Cá Nhân / Gia Đình / Dòng Họ — Dữ liệu động từ Settings 3 tầng + Gia Phả.
class SpaceHubScreen extends StatefulWidget {
  const SpaceHubScreen({super.key});

  @override
  State<SpaceHubScreen> createState() => _SpaceHubScreenState();
}

class _SpaceHubScreenState extends State<SpaceHubScreen> {
  bool _exportingPdf = false;

  void _openSettings(BuildContext context, int initialTab, {AppSpace? space}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          initialTab: initialTab,
          initialSpace: space,
        ),
      ),
    );
  }

  Future<void> _exportRealPdf(BuildContext context, FamilyHubState state) async {
    final clanCfg = state.spaceSettings(AppSpace.clan);
    setState(() => _exportingPdf = true);
    try {
      final filePath = await NativeActionsService.generateAndShareGenealogyPdf(
        clanName: state.spaceTitleFor(AppSpace.clan),
        members: state.genealogy.members,
        preface: clanCfg.genealogyBookPreface,
        clanHeadName: clanCfg.clanHeadName,
        hometown: clanCfg.clanHometown,
        shareImmediately: true,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Đã xuất file PDF Sách Gia Phả tại: $filePath'),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Không thể xuất PDF: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  void _showGenealogyBookSummary(BuildContext context, FamilyHubState state) {
    final clanCfg = state.spaceSettings(AppSpace.clan);
    final members = state.genealogy.members;
    final deceased = members.where((m) => !m.isAlive).toList();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sách Gia Phả In Ấn (PDF)'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                state.spaceTitleFor(AppSpace.clan).toUpperCase(),
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 6),
              Text('Tổng số hồ sơ phả đồ: ${members.length} thành viên'),
              Text('Số ngày giỗ đã lưu: ${deceased.length} ngày giỗ Âm lịch'),
              if (clanCfg.genealogyBookPreface.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '"${clanCfg.genealogyBookPreface}"',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              const Divider(height: 20),
              ...members.map((m) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '• Đời ${m.generation} | ${m.name} (${m.relation} - ${m.branch})'
                      '${!m.isAlive && m.deathAnniversaryLunar != null ? " — Giỗ: ${m.deathAnniversaryLunar}" : ""}',
                      style: const TextStyle(fontSize: 13),
                    ),
                  )),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Đóng')),
          FilledButton.icon(
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
            label: const Text('Xuất & Chia Sẻ File PDF'),
            onPressed: _exportingPdf
                ? null
                : () {
                    Navigator.pop(ctx);
                    _exportRealPdf(context, state);
                  },
          ),
        ],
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
                '${profile.email} • ${profile.phone}',
                style: TextStyle(fontSize: 13, color: AppTheme.muted(context)),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  StatusPill(
                    label: 'Sinh ${profile.birthDate}',
                    backgroundColor: const Color(0xFFE0F2FE),
                    textColor: const Color(0xFF0369A1),
                    fontSize: 11.5,
                  ),
                  StatusPill(
                    label: 'Nhóm máu ${profile.bloodType}',
                    backgroundColor: const Color(0xFFFFE4E6),
                    textColor: AppTheme.loveRoseDark,
                    fontSize: 11.5,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.edit_rounded, size: 17),
                  label: const Text('Chỉnh sửa Hồ sơ & Riêng tư'),
                  onPressed: () => _openSettings(context, 1),
                ),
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
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: AppTheme.inkMuted),
                onTap: () => state.setTabIndex(2),
              ),
              const Divider(
                height: 1,
                indent: 68,
                endIndent: 16,
                color: AppTheme.borderNeutral,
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
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: AppTheme.inkMuted),
                onTap: () =>
                    _openSettings(context, 2, space: AppSpace.personal),
              ),
              const Divider(
                height: 1,
                indent: 68,
                endIndent: 16,
                color: AppTheme.borderNeutral,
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
                trailing: const Icon(Icons.chevron_right_rounded,
                    color: AppTheme.inkMuted),
                onTap: () => _openSettings(context, 0),
              ),
              const Divider(
                height: 1,
                indent: 68,
                endIndent: 16,
                color: AppTheme.borderNeutral,
              ),
              ListTile(
                leading: const SoftIconBadge(
                  icon: Icons.accessibility_new_rounded,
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
                  onChanged: (v) => state.toggleSeniorMode(v),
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
                  const Divider(
                    height: 1,
                    indent: 68,
                    endIndent: 16,
                    color: AppTheme.borderNeutral,
                  ),
                InkWell(
                  onTap: () =>
                      _openSettings(context, 2, space: AppSpace.family),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        PersonMonogramAvatar(
                          name: famCfg.members[i].name,
                          size: 42,
                          startColor: i.isEven
                              ? AppTheme.primaryEmerald
                              : famCfg.accentColor,
                          endColor: i.isEven
                              ? AppTheme.primaryEmeraldDark
                              : AppTheme.royalIndigo,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                famCfg.members[i].name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                  color: AppTheme.ink(context),
                                ),
                              ),
                              Text(
                                famCfg.members[i].relation,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.muted(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (famCfg.members[i].phone.isNotEmpty)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.call_rounded,
                                size: 18, color: AppTheme.primaryEmerald),
                            onPressed: () => NativeActionsService.dialPhone(
                                famCfg.members[i].phone),
                          ),
                        StatusPill(
                          label: famCfg.members[i].role,
                          backgroundColor: AppTheme.surfaceSubtle,
                          textColor: AppTheme.inkSecondary,
                          fontSize: 11,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const Divider(height: 1),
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
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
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
            borderRadius: BorderRadius.circular(24),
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
                        onPressed: () => state.setSpace(AppSpace.clan),
                      ),
                    ),
                  ],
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
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.primaryAmberDark,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
                    icon: _exportingPdf
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.picture_as_pdf_rounded),
                    tooltip: 'Xuất Sách Gia Phả PDF',
                    onPressed: _exportingPdf
                        ? null
                        : () => _showGenealogyBookSummary(context, state),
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
