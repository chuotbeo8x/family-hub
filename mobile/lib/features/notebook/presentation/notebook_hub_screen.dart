import 'package:flutter/material.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../finances/presentation/finances_screen.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../vault/presentation/vault_screen.dart';

/// Opens Space Settings (Tab 2) for configuring the active space's features.
void showModuleConfigSheet(BuildContext context, FamilyHubState state) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => SettingsScreen(
        initialTab: 2,
        initialSpace: state.activeSpace,
      ),
    ),
  );
}

class _GridModuleCardData {
  final String id;
  final String title;
  final String primaryMetric;
  final String secondaryMetric;
  final IconData icon;
  final Color color;
  final bool hasAlert;

  const _GridModuleCardData({
    required this.id,
    required this.title,
    required this.primaryMetric,
    required this.secondaryMetric,
    required this.icon,
    required this.color,
    this.hasAlert = false,
  });
}

/// Tab 3: Sổ Tay — Grid chức năng + thông tin tổng hợp sống theo từng Không gian.
/// Chạm vào từng ô sẽ dẫn vào màn hình quản lý danh sách & chi tiết item của module đó.
class NotebookHubScreen extends StatefulWidget {
  const NotebookHubScreen({super.key});

  @override
  State<NotebookHubScreen> createState() => _NotebookHubScreenState();
}

class _NotebookHubScreenState extends State<NotebookHubScreen> {
  String _shortMoney(int amount) {
    final abs = amount.abs();
    final sign = amount < 0 ? '-' : '';
    if (abs >= 1000000) {
      return '$sign${(abs / 1000000).toStringAsFixed(1)}tr';
    }
    if (abs >= 1000) {
      return '$sign${(abs / 1000).round()}k';
    }
    return '$sign${abs}đ';
  }

  String _notebookTitle(AppSpace space) {
    switch (space) {
      case AppSpace.personal:
        return 'Sổ Tay Cá Nhân';
      case AppSpace.family:
        return 'Sổ Tay Gia Đình';
      case AppSpace.clan:
        return 'Sổ Tay Dòng Họ';
    }
  }

  void _openModulePage(
    BuildContext context,
    FamilyHubState state,
    _GridModuleCardData card,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(card.title),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Center(
                  child: StatusPill(
                    label: state.activeSpace.shortLabel,
                    backgroundColor: state
                        .spaceSettings()
                        .accentColor
                        .withValues(alpha: 0.14),
                    textColor: state.spaceSettings().accentColor,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          body: AnimatedBuilder(
            animation: state,
            builder: (ctx, _) => _buildSelectedModuleBody(ctx, state, card.id),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final space = state.activeSpace;
    final spaceCfg = state.spaceSettings(space);

    final spaceExpenses = state.expensesForSpace(space);
    final spaceBills = state.billsForSpace(space);
    final unpaidBills = spaceBills.where((b) => !b.paidThisMonth).length;
    final spaceBalance = state.balanceForSpace(space);
    final spaceExpenseTotal = state.expenseTotalForSpace(space);

    final spaceVaultDocs = state.vaultDocsForSpace(space);
    final spaceLoans = state.loansForSpace(space);
    final totalDebt =
        spaceLoans.fold<int>(0, (sum, l) => sum + l.remainingAmount);

    final spaceMeds = state.medicinesForSpace(space);
    final takenMeds = spaceMeds.where((m) => m.taken).length;
    final spaceVaccines = state.vaccinesForSpace(space);
    final pendingVaccines = spaceVaccines.where((v) => !v.completed).length;

    final spaceExams = state.examsForSpace(space);
    final spaceVehicles = state.vehiclesForSpace(space);
    final spaceNotes = state.notesForSpace(space);
    final pinnedNotes = spaceNotes.where((n) => n.pinned).length;
    final spaceAwards = state.scholarshipsForSpace(space);
    final totalAwardsVnd =
        spaceAwards.fold<int>(0, (sum, a) => sum + a.rewardAmount);

    final cards = <_GridModuleCardData>[
      _GridModuleCardData(
        id: 'finance',
        title: space == AppSpace.clan ? 'Quỹ Dòng Họ' : 'Thu & Chi',
        primaryMetric: space == AppSpace.personal
            ? 'Chi ${_shortMoney(spaceExpenseTotal)}'
            : 'Số dư ${_shortMoney(spaceBalance)}',
        secondaryMetric: unpaidBills > 0
            ? '${spaceExpenses.length} mục • $unpaidBills hóa đơn chưa trả'
            : '${spaceExpenses.length} giao dịch đã ghi',
        icon: Icons.account_balance_wallet_rounded,
        color: AppTheme.primaryEmeraldDark,
        hasAlert: unpaidBills > 0,
      ),
      _GridModuleCardData(
        id: 'vault',
        title: space == AppSpace.clan ? 'Tư Liệu Họ' : 'Két Giấy Tờ',
        primaryMetric: '${spaceVaultDocs.length} giấy tờ',
        secondaryMetric: 'Khóa bảo mật riêng tư',
        icon: Icons.shield_rounded,
        color: AppTheme.royalIndigo,
      ),
      if (state.isModuleEnabled(OptionalModule.loans, space))
        _GridModuleCardData(
          id: 'loans',
          title: 'Vay & Nợ',
          primaryMetric:
              spaceLoans.isEmpty ? 'Không có nợ' : 'Dư ${_shortMoney(totalDebt)}',
          secondaryMetric: '${spaceLoans.length} khoản đang theo dõi',
          icon: Icons.credit_card_rounded,
          color: AppTheme.accentIndigo,
          hasAlert: spaceLoans.any((l) => !l.paidThisMonth),
        ),
      if (state.isModuleEnabled(OptionalModule.health, space))
        _GridModuleCardData(
          id: 'health',
          title: 'Sức Khỏe',
          primaryMetric: '${spaceMeds.length} cữ thuốc',
          secondaryMetric:
              'Đã uống $takenMeds/${spaceMeds.length} • ${spaceVaccines.length} mũi tiêm',
          icon: Icons.medical_services_rounded,
          color: AppTheme.loveRose,
          hasAlert: pendingVaccines > 0 || takenMeds < spaceMeds.length,
        ),
      if (state.isModuleEnabled(OptionalModule.education, space))
        _GridModuleCardData(
          id: 'education',
          title: 'Học Tập',
          primaryMetric: '${spaceExams.length} kỳ thi',
          secondaryMetric: spaceExams.isEmpty
              ? 'Chưa có lịch thi mới'
              : spaceExams.first.studentName,
          icon: Icons.school_rounded,
          color: AppTheme.primaryAmberDark,
        ),
      if (state.isModuleEnabled(OptionalModule.vehicles, space))
        _GridModuleCardData(
          id: 'vehicles',
          title: 'Xe Cộ',
          primaryMetric: '${spaceVehicles.length} phương tiện',
          secondaryMetric: spaceVehicles.isEmpty
              ? 'Chưa thêm xe nào'
              : spaceVehicles.first.name,
          icon: Icons.directions_car_rounded,
          color: AppTheme.accentSky,
        ),
      if (state.isModuleEnabled(OptionalModule.notes, space))
        _GridModuleCardData(
          id: 'notes',
          title: 'Ghi Chú',
          primaryMetric: '${spaceNotes.length} ghi chú',
          secondaryMetric:
              pinnedNotes > 0 ? '$pinnedNotes ghi chú đang ghim' : 'Lưu ý nhanh',
          icon: Icons.sticky_note_2_rounded,
          color: AppTheme.accentViolet,
        ),
      if (state.isModuleEnabled(OptionalModule.mealPlan, space))
        _GridModuleCardData(
          id: 'meals',
          title: 'Thực Đơn',
          primaryMetric: '${state.weeklyMeals.length} ngày tuần',
          secondaryMetric: state.tonightDinner,
          icon: Icons.restaurant_menu_rounded,
          color: AppTheme.accentTeal,
        ),
      if (state.isModuleEnabled(OptionalModule.scholarship, space))
        _GridModuleCardData(
          id: 'scholarship',
          title: 'Quỹ Khuyến Học',
          primaryMetric: _shortMoney(totalAwardsVnd),
          secondaryMetric: '${spaceAwards.length} suất khen thưởng',
          icon: Icons.emoji_events_rounded,
          color: AppTheme.primaryAmber,
        ),
      if (state.isModuleEnabled(OptionalModule.genealogyBook, space))
        _GridModuleCardData(
          id: 'genealogy_book',
          title: 'Sách Gia Phả',
          primaryMetric: '${state.genealogy.members.length} hồ sơ',
          secondaryMetric: 'Tổng hợp & xuất bản PDF',
          icon: Icons.menu_book_rounded,
          color: const Color(0xFF92400E),
        ),
    ];

    final totalManagedItems = spaceExpenses.length +
        spaceVaultDocs.length +
        spaceLoans.length +
        spaceMeds.length +
        spaceVaccines.length +
        spaceExams.length +
        spaceVehicles.length +
        spaceNotes.length +
        spaceAwards.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        // 1. Dynamic Space Notebook Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _notebookTitle(space),
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: AppTheme.ink(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${state.spaceTitleFor(space)} • ${cards.length} chức năng đang bật',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.muted(context),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => showModuleConfigSheet(context, state),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.cardColor(context),
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(
                    color: AppTheme.borderNeutral.withValues(alpha: 0.7),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.tune_rounded,
                        size: 15, color: spaceCfg.accentColor),
                    const SizedBox(width: 6),
                    Text(
                      'Tùy chỉnh',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 2. Space Summary Card (KPI strip)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: [
                spaceCfg.accentColor,
                Color.lerp(spaceCfg.accentColor, const Color(0xFF0F172A), 0.35)!,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: AppTheme.coloredShadow(spaceCfg.accentColor),
          ),
          child: Row(
            children: [
              _summaryKpi(
                label: space == AppSpace.personal ? 'Chi tháng này' : 'Số dư quỹ',
                value: space == AppSpace.personal
                    ? _shortMoney(spaceExpenseTotal)
                    : _shortMoney(spaceBalance),
              ),
              _summaryDivider(),
              _summaryKpi(
                label: 'Giấy tờ két',
                value: '${spaceVaultDocs.length} mục',
              ),
              _summaryDivider(),
              _summaryKpi(
                label: 'Tổng quản lý',
                value: '$totalManagedItems mục',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 3. 2-Column Functional Module Grid
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cards.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.06,
          ),
          itemBuilder: (ctx, idx) {
            final card = cards[idx];
            return SoftSurfaceCard(
              padding: const EdgeInsets.all(15),
              onTap: () => _openModulePage(context, state, card),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SoftIconBadge(
                        icon: card.icon,
                        color: card.color,
                        size: 42,
                      ),
                      if (card.hasAlert)
                        Container(
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(
                            color: AppTheme.loveRose,
                            shape: BoxShape.circle,
                          ),
                        )
                      else
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 13,
                          color: AppTheme.inkMuted,
                        ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    card.title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink(context),
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    card.primaryMetric,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: card.color,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    card.secondaryMetric,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.muted(context),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _summaryKpi({required String label, required String value}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.white.withValues(alpha: 0.8),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _summaryDivider() {
    return Container(
      width: 1,
      height: 32,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: Colors.white.withValues(alpha: 0.25),
    );
  }

  Widget _buildSelectedModuleBody(
    BuildContext context,
    FamilyHubState state,
    String moduleId,
  ) {
    switch (moduleId) {
      case 'finance':
        return const FinancesScreen(isSeniorMode: false);
      case 'vault':
        return const VaultScreen();
      case 'loans':
        return _buildLoansView(context, state);
      case 'health':
        return _buildHealthView(context, state);
      case 'education':
        return _buildEducationView(context, state);
      case 'vehicles':
        return _buildVehiclesView(context, state);
      case 'notes':
        return _buildNotesView(context, state);
      case 'meals':
        return _buildMealsView(context, state);
      case 'scholarship':
        return _buildScholarshipOnlyView(context, state);
      case 'genealogy_book':
        return _buildGenealogyBookView(context, state);
      default:
        return const FinancesScreen(isSeniorMode: false);
    }
  }

  Widget _buildScholarshipOnlyView(BuildContext context, FamilyHubState state) {
    final awards = state.scholarshipsForSpace();
    final total = awards.fold<int>(0, (s, a) => s + a.rewardAmount);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              const SoftIconBadge(
                icon: Icons.emoji_events_rounded,
                color: AppTheme.primaryAmber,
                size: 48,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tổng thưởng khuyến học đã trao',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.inkMuted),
                    ),
                    Text(
                      '${_fmt(total)} đ',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.primaryAmberDark,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Thêm'),
                onPressed: () => _showAddScholarshipDialog(context, state),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (awards.isEmpty)
          SoftSurfaceCard(
            padding: const EdgeInsets.all(18),
            child: Text(
              'Chưa có bản ghi khen thưởng nào trong không gian này.',
              style: TextStyle(color: AppTheme.muted(context)),
            ),
          )
        else
          ...awards.map((award) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftSurfaceCard(
                  padding: const EdgeInsets.all(15),
                  child: Row(
                    children: [
                      const SoftIconBadge(
                        icon: Icons.workspace_premium_rounded,
                        color: AppTheme.primaryAmberDark,
                        size: 42,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              award.studentName,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                                color: AppTheme.ink(context),
                              ),
                            ),
                            Text(
                              '${award.achievement} (${award.schoolYear})',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.muted(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${_fmt(award.rewardAmount)}đ',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryEmeraldDark,
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18, color: AppTheme.inkMuted),
                            onPressed: () =>
                                state.removeScholarshipAward(award.id),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )),
      ],
    );
  }

  Widget _buildGenealogyBookView(BuildContext context, FamilyHubState state) {
    final clanCfg = state.spaceSettings(AppSpace.clan);
    final members = state.genealogy.members;
    final deceased = members.where((m) => !m.isAlive).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                state.spaceTitleFor(AppSpace.clan),
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink(context),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Trưởng họ: ${clanCfg.clanHeadName}\nQuê quán: ${clanCfg.clanHometown}',
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.muted(context),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '"${clanCfg.genealogyBookPreface}"',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontStyle: FontStyle.italic,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: StatusPill(
                      label: '${members.length} thành viên phả đồ',
                      backgroundColor: const Color(0xFFD1FAE5),
                      textColor: AppTheme.primaryEmeraldDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StatusPill(
                      label: '${deceased.length} ngày giỗ Âm lịch',
                      backgroundColor: const Color(0xFFFEF3C7),
                      textColor: AppTheme.primaryAmberDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.picture_as_pdf_rounded),
                  label: const Text('Xuất & Chia Sẻ Sách Gia Phả PDF'),
                  onPressed: () async {
                    try {
                      await NativeActionsService.generateAndShareGenealogyPdf(
                        clanName: state.spaceTitleFor(AppSpace.clan),
                        members: members,
                        preface: clanCfg.genealogyBookPreface,
                        clanHeadName: clanCfg.clanHeadName,
                        hometown: clanCfg.clanHometown,
                        shareImmediately: true,
                      );
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          content: Text('Không thể xuất PDF: $e'),
                        ),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const SectionHeader(title: 'Danh sách thành viên trong sách'),
        const SizedBox(height: 8),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < members.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  dense: true,
                  title: Text(
                    'Đời ${members[i].generation} • ${members[i].name}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${members[i].relation} (${members[i].branch})'
                    '${!members[i].isAlive && members[i].deathAnniversaryLunar != null ? " — Giỗ ${members[i].deathAnniversaryLunar}" : ""}',
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ==================== 1. LOANS (FULL CRUD + DETAIL) ====================
  void _showLoanDetailSheet(
    BuildContext context,
    FamilyHubState state,
    LoanRecord loan,
  ) {
    final orig = loan.originalAmount > 0 ? loan.originalAmount : loan.remainingAmount;
    final paidPct = orig <= 0
        ? 0.0
        : ((orig - loan.remainingAmount) / orig).clamp(0.0, 1.0);
    final monthsLeft = loan.monthlyPayment > 0
        ? (loan.remainingAmount / loan.monthlyPayment).ceil()
        : 0;

    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                loan.title,
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              StatusPill(
                label: loan.lender,
                backgroundColor: const Color(0xFFEEF2FF),
                textColor: AppTheme.accentIndigo,
              ),
              const SizedBox(height: 14),
              Text(
                'Dư nợ hiện tại: ${_fmt(loan.remainingAmount)} đ',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.loveRoseDark,
                ),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: LinearProgressIndicator(
                  value: paidPct,
                  minHeight: 8,
                  backgroundColor: AppTheme.surfaceSubtle,
                  valueColor:
                      const AlwaysStoppedAnimation(AppTheme.accentIndigo),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Đã trả ${(paidPct * 100).round()}% • Gốc+Lãi/tháng: ${_fmt(loan.monthlyPayment)} đ • Ước tính còn ~$monthsLeft kỳ • Hạn: ${loan.dueDate}',
                style: const TextStyle(fontSize: 12.5, color: AppTheme.inkMuted),
              ),
              if (loan.note.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Ghi chú: ${loan.note}',
                  style: const TextStyle(fontSize: 13.5, height: 1.45),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Sửa'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showLoanEditorDialog(context, state, existing: loan);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.loveRose,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa'),
                      onPressed: () {
                        state.removeLoan(loan.id);
                        Navigator.pop(ctx);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showLoanEditorDialog(
    BuildContext context,
    FamilyHubState state, {
    LoanRecord? existing,
  }) {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final lenderCtrl = TextEditingController(text: existing?.lender ?? '');
    final remCtrl = TextEditingController(
      text: existing != null ? '${existing.remainingAmount}' : '',
    );
    final payCtrl = TextEditingController(
      text: existing != null ? '${existing.monthlyPayment}' : '',
    );
    final dueCtrl = TextEditingController(text: existing?.dueDate ?? '05/12/2026');
    final noteCtrl = TextEditingController(text: existing?.note ?? '');

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm khoản vay / trả góp' : 'Sửa khoản vay',
      saveLabel: 'Lưu',
      accentColor: AppTheme.accentIndigo,
      deleteLabel: 'Xóa khoản vay này',
      onDelete: existing == null ? null : () => state.removeLoan(existing.id),
      onSave: (pageCtx, setFormState) {
        final rem = int.tryParse(
              remCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
            ) ??
            0;
        final pay = int.tryParse(
              payCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
            ) ??
            0;
        if (titleCtrl.text.trim().isEmpty || rem <= 0) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập tên khoản vay và dư nợ hợp lệ.'),
            ),
          );
          return false;
        }
        if (existing == null) {
          state.addLoan(LoanRecord(
            id: 'loan_${DateTime.now().millisecondsSinceEpoch}',
            title: titleCtrl.text.trim(),
            lender: lenderCtrl.text.trim().isEmpty
                ? 'Cá nhân'
                : lenderCtrl.text.trim(),
            originalAmount: rem,
            remainingAmount: rem,
            monthlyPayment: pay,
            dueDate: dueCtrl.text.trim(),
            note: noteCtrl.text.trim(),
            spaceOwner: state.activeSpace,
          ));
        } else {
          state.updateLoan(existing.copyWith(
            title: titleCtrl.text.trim(),
            lender: lenderCtrl.text.trim(),
            remainingAmount: rem,
            monthlyPayment: pay,
            dueDate: dueCtrl.text.trim(),
            note: noteCtrl.text.trim(),
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin khoản vay',
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Tên khoản vay *'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: lenderCtrl,
              decoration:
                  const InputDecoration(labelText: 'Ngân hàng / Bên cho vay'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        HubFormSection(
          title: 'Dư nợ & Kỳ thanh toán',
          children: [
            TextField(
              controller: remCtrl,
              keyboardType: TextInputType.number,
              decoration:
                  const InputDecoration(labelText: 'Dư nợ còn lại (VNĐ) *'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: payCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Gốc + Lãi hàng tháng (VNĐ) *',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: dueCtrl,
              decoration: const InputDecoration(
                labelText: 'Ngày đến hạn kỳ tới (dd/mm/yyyy)',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: noteCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Ghi chú / Lãi suất / Số hợp đồng',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLoansView(BuildContext context, FamilyHubState state) {
    final loans = state.loansForSpace();
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm Khoản Vay'),
        backgroundColor: AppTheme.accentIndigo,
        foregroundColor: Colors.white,
        onPressed: () => _showLoanEditorDialog(context, state),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 84),
        children: [
          const SectionHeader(title: 'Khoản Vay & Trả Góp'),
          const SizedBox(height: 12),
          if (loans.isEmpty)
            SoftSurfaceCard(
              padding: const EdgeInsets.all(18),
              child: Text(
                'Chưa có khoản vay hay trả góp nào trong không gian này.',
                style: TextStyle(color: AppTheme.muted(context)),
              ),
            ),
          ...loans.map((loan) {
            final orig = loan.originalAmount > 0
                ? loan.originalAmount
                : loan.remainingAmount;
            final paidPct = orig <= 0
                ? 0.0
                : ((orig - loan.remainingAmount) / orig).clamp(0.0, 1.0);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(18),
                onTap: () => _showLoanDetailSheet(context, state, loan),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            loan.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                              color: AppTheme.inkPrimary,
                            ),
                          ),
                        ),
                        StatusPill(
                          label: loan.lender,
                          backgroundColor: const Color(0xFFEEF2FF),
                          textColor: AppTheme.accentIndigo,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Dư nợ: ${_fmt(loan.remainingAmount)} đ',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.loveRoseDark,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(100),
                      child: LinearProgressIndicator(
                        value: paidPct,
                        minHeight: 6,
                        backgroundColor: AppTheme.surfaceSubtle,
                        valueColor:
                            const AlwaysStoppedAnimation(AppTheme.accentIndigo),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Gốc + Lãi: ${_fmt(loan.monthlyPayment)} đ/tháng • Hạn ${loan.dueDate}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: loan.paidThisMonth
                              ? AppTheme.primaryEmerald
                              : AppTheme.accentIndigo,
                        ),
                        icon: Icon(
                          loan.paidThisMonth
                              ? Icons.check_circle_rounded
                              : Icons.payments_rounded,
                        ),
                        label: Text(
                          loan.paidThisMonth
                              ? 'Đã thanh toán kỳ này ✓'
                              : 'Đánh dấu đã thanh toán tháng này',
                        ),
                        onPressed: () => state.toggleLoanPaid(loan.id),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ==================== 2. HEALTH: VACCINES + MEDICINES (FULL CRUD) ====================
  void _showVaccineDetailOrEditor(
    BuildContext context,
    FamilyHubState state, {
    VaccineShot? existing,
  }) {
    final memberCtrl =
        TextEditingController(text: existing?.memberName ?? 'Bé Bắp (18 tháng)');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final dateCtrl =
        TextEditingController(text: existing?.scheduledDate ?? '15/12/2026');
    final noteCtrl = TextEditingController(text: existing?.clinicNote ?? '');

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm mũi tiêm chủng' : 'Chi tiết mũi tiêm',
      saveLabel: 'Lưu',
      accentColor: AppTheme.primaryEmerald,
      deleteLabel: 'Xóa mũi tiêm này',
      onDelete:
          existing == null ? null : () => state.removeVaccine(existing.id),
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập tên vắc-xin.'),
            ),
          );
          return false;
        }
        if (existing == null) {
          state.addVaccine(VaccineShot(
            id: 'vac_${DateTime.now().millisecondsSinceEpoch}',
            memberName: memberCtrl.text.trim(),
            name: nameCtrl.text.trim(),
            scheduledDate: dateCtrl.text.trim(),
            clinicNote: noteCtrl.text.trim(),
            spaceOwner: state.activeSpace,
          ));
        } else {
          state.updateVaccine(existing.copyWith(
            memberName: memberCtrl.text.trim(),
            name: nameCtrl.text.trim(),
            scheduledDate: dateCtrl.text.trim(),
            clinicNote: noteCtrl.text.trim(),
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin mũi tiêm',
          children: [
            TextField(
              controller: memberCtrl,
              decoration: const InputDecoration(labelText: 'Thành viên'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Tên vắc-xin *'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: dateCtrl,
              decoration: const InputDecoration(
                labelText: 'Ngày tiêm / Dự kiến (dd/mm/yyyy)',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: noteCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Phòng tiêm / Ghi chú phản ứng sau tiêm',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showMedicineEditorDialog(
    BuildContext context,
    FamilyHubState state, {
    MedicineDose? existing,
  }) {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final timeCtrl = TextEditingController(text: existing?.timeLabel ?? '08:00');
    final dosageCtrl = TextEditingController(text: existing?.dosage ?? '');
    final memberCtrl =
        TextEditingController(text: existing?.memberName ?? 'Ông Nội');

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm lịch uống thuốc' : 'Sửa lịch uống thuốc',
      saveLabel: 'Lưu & Đặt chuông',
      accentColor: AppTheme.loveRose,
      deleteLabel: 'Xóa cữ thuốc này',
      onDelete: existing == null
          ? null
          : () => state.removeMedicineDose(existing.alarmId),
      onSave: (pageCtx, setFormState) async {
        if (titleCtrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập tên cữ thuốc.'),
            ),
          );
          return false;
        }
        if (existing == null) {
          await state.addMedicineDose(
            title: titleCtrl.text,
            timeLabel: timeCtrl.text,
            dosage: dosageCtrl.text,
            memberName: memberCtrl.text,
          );
        } else {
          await state.updateMedicineDose(existing.copyWith(
            title: titleCtrl.text.trim(),
            timeLabel: timeCtrl.text.trim(),
            dosage: dosageCtrl.text.trim(),
            memberName: memberCtrl.text.trim(),
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin cữ thuốc & Chuông báo',
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Tên cữ thuốc *'),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: timeCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Giờ nhắc (HH:mm) *'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: memberCtrl,
                    decoration: const InputDecoration(labelText: 'Người uống'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: dosageCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Liều dùng & Hướng dẫn cách uống',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildHealthView(BuildContext context, FamilyHubState state) {
    final spaceVaccines = state.vaccinesForSpace();
    final spaceMeds = state.medicinesForSpace();
    final completedShots = spaceVaccines.where((v) => v.completed).length;
    final ratio =
        spaceVaccines.isEmpty ? 0.0 : completedShots / spaceVaccines.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sổ Tiêm Chủng (${state.activeSpace.shortLabel})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const Text(
                          'Ngày hẹn tiêm tự động hiện trên Tab Lịch',
                          style: TextStyle(fontSize: 12, color: AppTheme.inkMuted),
                        ),
                      ],
                    ),
                  ),
                  StatusPill(
                    label: '$completedShots/${spaceVaccines.length} mũi',
                    backgroundColor: const Color(0xFFD1FAE5),
                    textColor: AppTheme.primaryEmeraldDark,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 7,
                  backgroundColor: AppTheme.surfaceSubtle,
                  valueColor:
                      const AlwaysStoppedAnimation(AppTheme.primaryEmerald),
                ),
              ),
              const SizedBox(height: 8),
              if (spaceVaccines.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'Chưa có mũi tiêm nào trong không gian này.',
                    style: TextStyle(color: AppTheme.muted(context)),
                  ),
                ),
              ...spaceVaccines.map((shot) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Checkbox(
                      activeColor: AppTheme.primaryEmerald,
                      value: shot.completed,
                      onChanged: (_) => state.toggleVaccine(shot.id),
                    ),
                    title: Text(
                      shot.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        decoration:
                            shot.completed ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    subtitle: Text(
                      '${shot.memberName} • ${shot.scheduledDate}${shot.clinicNote.isNotEmpty ? "\n${shot.clinicNote}" : ""}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.edit_outlined,
                        size: 18, color: AppTheme.inkMuted),
                    onTap: () =>
                        _showVaccineDetailOrEditor(context, state, existing: shot),
                  )),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Thêm Mũi Tiêm Mới'),
                  onPressed: () => _showVaccineDetailOrEditor(context, state),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        SectionHeader(
          title: 'Tủ Thuốc & Chuông Báo',
          actionLabel: '+ Thêm thuốc',
          onAction: () => _showMedicineEditorDialog(context, state),
        ),
        const SizedBox(height: 10),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: spaceMeds.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Chưa có cữ thuốc nào trong không gian này.',
                    style: TextStyle(color: AppTheme.muted(context)),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < spaceMeds.length; i++) ...[
                      if (i > 0)
                        const Divider(
                          height: 1,
                          indent: 68,
                          endIndent: 16,
                          color: AppTheme.borderNeutral,
                        ),
                      ListTile(
                        onTap: () => _showMedicineEditorDialog(
                          context,
                          state,
                          existing: spaceMeds[i],
                        ),
                        leading: SoftIconBadge(
                          icon: spaceMeds[i].taken
                              ? Icons.check_circle_rounded
                              : Icons.medication_rounded,
                          color: spaceMeds[i].taken
                              ? AppTheme.primaryEmerald
                              : AppTheme.loveRose,
                        ),
                        title: Text(
                          '${spaceMeds[i].title} (${spaceMeds[i].timeLabel})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                        subtitle: Text(
                          '${spaceMeds[i].memberName} • ${spaceMeds[i].dosage}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Switch(
                          value: spaceMeds[i].taken,
                          activeThumbColor: AppTheme.primaryEmerald,
                          onChanged: (_) =>
                              state.toggleMedicineTaken(spaceMeds[i].alarmId),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  // ==================== 3. EDUCATION & SCHOLARSHIP (FULL CRUD) ====================
  void _showExamEditorDialog(
    BuildContext context,
    FamilyHubState state, {
    ExamSchedule? existing,
  }) {
    final studentCtrl = TextEditingController(
      text: existing?.studentName ?? 'Nguyễn Minh An (Lớp 7)',
    );
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final dateCtrl =
        TextEditingController(text: existing?.examDate ?? '18/12/2026');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm lịch thi / học tập' : 'Sửa lịch thi',
      saveLabel: 'Lưu',
      accentColor: AppTheme.primaryAmber,
      deleteLabel: 'Xóa lịch thi này',
      onDelete: existing == null
          ? null
          : () => state.removeExamSchedule(existing.id),
      onSave: (pageCtx, setFormState) {
        if (titleCtrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập tên kỳ thi hoặc môn học.'),
            ),
          );
          return false;
        }
        if (existing == null) {
          state.addExamSchedule(ExamSchedule(
            id: 'ex_${DateTime.now().millisecondsSinceEpoch}',
            studentName: studentCtrl.text.trim(),
            title: titleCtrl.text.trim(),
            examDate: dateCtrl.text.trim(),
            notes: notesCtrl.text.trim(),
            spaceOwner: state.activeSpace,
          ));
        } else {
          state.updateExamSchedule(existing.copyWith(
            studentName: studentCtrl.text.trim(),
            title: titleCtrl.text.trim(),
            examDate: dateCtrl.text.trim(),
            notes: notesCtrl.text.trim(),
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin kỳ thi',
          children: [
            TextField(
              controller: studentCtrl,
              decoration: const InputDecoration(labelText: 'Tên con / lớp'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: titleCtrl,
              decoration:
                  const InputDecoration(labelText: 'Kỳ thi / Môn học *'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: dateCtrl,
              decoration:
                  const InputDecoration(labelText: 'Ngày thi (dd/mm/yyyy)'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: notesCtrl,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Nội dung ôn tập / dặn dò',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showAddScholarshipDialog(BuildContext context, FamilyHubState state) {
    final nameCtrl = TextEditingController();
    final achCtrl = TextEditingController();
    final yearCtrl = TextEditingController(text: '2026 - 2027');
    final amtCtrl = TextEditingController(text: '500000');

    openFullScreenForm(
      context: context,
      title: 'Đề xuất Quỹ Khuyến Học',
      saveLabel: 'Lưu Sổ Vàng',
      accentColor: AppTheme.primaryAmber,
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty || achCtrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập họ tên và thành tích đạt được.'),
            ),
          );
          return false;
        }
        final amt = int.tryParse(
              amtCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
            ) ??
            500000;
        state.addScholarshipAward(ScholarshipAward(
          id: 'sch_${DateTime.now().millisecondsSinceEpoch}',
          studentName: nameCtrl.text.trim(),
          achievement: achCtrl.text.trim(),
          schoolYear: yearCtrl.text.trim(),
          rewardAmount: amt,
          spaceOwner: state.activeSpace,
        ));
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin vinh danh Sổ Vàng',
          children: [
            TextField(
              controller: nameCtrl,
              decoration:
                  const InputDecoration(labelText: 'Họ tên cháu / chi họ *'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: achCtrl,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Thành tích đạt được *',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: yearCtrl,
                    decoration: const InputDecoration(labelText: 'Năm học'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: amtCtrl,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Mức thưởng (VNĐ)'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEducationView(BuildContext context, FamilyHubState state) {
    final spaceExams = state.examsForSpace();
    final spaceAwards = state.scholarshipsForSpace();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        SectionHeader(
          title: 'Hồ Sơ Học Tập & Kỳ Thi',
          actionLabel: '+ Kỳ thi',
          onAction: () => _showExamEditorDialog(context, state),
        ),
        const SizedBox(height: 4),
        Text(
          'Ngày thi đã nhập sẽ tự động xuất hiện trên Tab Lịch.',
          style: TextStyle(fontSize: 12, color: AppTheme.muted(context)),
        ),
        const SizedBox(height: 10),
        if (spaceExams.isEmpty)
          SoftSurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Chưa có lịch thi nào trong không gian này.',
              style: TextStyle(color: AppTheme.muted(context)),
            ),
          ),
        ...spaceExams.map((ex) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(16),
                onTap: () => _showExamEditorDialog(context, state, existing: ex),
                child: Row(
                  children: [
                    const SoftIconBadge(
                      icon: Icons.school_rounded,
                      color: AppTheme.primaryEmerald,
                      size: 46,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ex.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          Text(
                            '${ex.studentName} • Ngày thi: ${ex.examDate}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.inkMuted,
                            ),
                          ),
                          if (ex.notes.isNotEmpty)
                            Text(
                              ex.notes,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.inkSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Icon(Icons.edit_outlined,
                        size: 18, color: AppTheme.inkMuted),
                  ],
                ),
              ),
            )),
        if (spaceAwards.isNotEmpty) ...[
          const SizedBox(height: 14),
          SectionHeader(
            title: 'Khen Thưởng Học Tập',
            actionLabel: '+ Khen thưởng',
            onAction: () => _showAddScholarshipDialog(context, state),
          ),
          const SizedBox(height: 10),
          ...spaceAwards.map((award) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(16),
                color: Colors.white,
                child: Row(
                  children: [
                    const SoftIconBadge(
                      icon: Icons.emoji_events_rounded,
                      color: AppTheme.primaryAmber,
                      size: 46,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            award.studentName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${award.achievement} (${award.schoolYear})',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          StatusPill(
                            label: 'Thưởng Quỹ Họ: ${_fmt(award.rewardAmount)} đ',
                            backgroundColor: const Color(0xFFFEF3C7),
                            textColor: AppTheme.primaryAmberDark,
                            fontSize: 11,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded,
                          size: 18, color: AppTheme.inkMuted),
                      onPressed: () => state.removeScholarshipAward(award.id),
                    ),
                  ],
                ),
              ),
            )),
        ],
      ],
    );
  }

  // ==================== 4. VEHICLES (FULL CRUD + DETAIL) ====================
  void _showVehicleDetailSheet(
    BuildContext context,
    FamilyHubState state,
    VehicleRecord v,
  ) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${v.name} (${v.plate})',
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Người lái chính: ${v.driver} • ODO: ${_fmt(v.odometerKm)} km',
                style: const TextStyle(fontSize: 13.5, color: AppTheme.inkMuted),
              ),
              const Divider(height: 24, color: AppTheme.borderNeutral),
              Text('• Hạn đăng kiểm: ${v.inspectionDue}',
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text('• Hạn bảo hiểm TNDS: ${v.insuranceDue}',
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
              if (v.maintenanceNote.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Nhật ký bảo dưỡng: ${v.maintenanceNote}',
                    style: const TextStyle(fontSize: 13.5),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Sửa / Cập nhật ODO'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showVehicleEditorDialog(context, state, existing: v);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.loveRose,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa xe'),
                      onPressed: () {
                        state.removeVehicle(v.id);
                        Navigator.pop(ctx);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showVehicleEditorDialog(
    BuildContext context,
    FamilyHubState state, {
    VehicleRecord? existing,
  }) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final plateCtrl = TextEditingController(text: existing?.plate ?? '');
    final driverCtrl = TextEditingController(text: existing?.driver ?? 'Bố Hùng');
    final odoCtrl = TextEditingController(
      text: existing != null ? '${existing.odometerKm}' : '0',
    );
    final inspCtrl =
        TextEditingController(text: existing?.inspectionDue ?? '16/12/2026');
    final insCtrl =
        TextEditingController(text: existing?.insuranceDue ?? '01/03/2027');
    final maintCtrl =
        TextEditingController(text: existing?.maintenanceNote ?? '');

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm phương tiện' : 'Cập nhật xe',
      saveLabel: 'Lưu',
      accentColor: AppTheme.accentSky,
      deleteLabel: 'Xóa phương tiện này',
      onDelete: existing == null ? null : () => state.removeVehicle(existing.id),
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty || plateCtrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập tên xe và biển số.'),
            ),
          );
          return false;
        }
        final odo = int.tryParse(
              odoCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
            ) ??
            0;
        if (existing == null) {
          state.addVehicle(VehicleRecord(
            id: 'veh_${DateTime.now().millisecondsSinceEpoch}',
            name: nameCtrl.text.trim(),
            plate: plateCtrl.text.trim(),
            driver: driverCtrl.text.trim(),
            odometerKm: odo,
            inspectionDue: inspCtrl.text.trim(),
            insuranceDue: insCtrl.text.trim(),
            maintenanceNote: maintCtrl.text.trim(),
            spaceOwner: state.activeSpace,
          ));
        } else {
          state.updateVehicle(existing.copyWith(
            name: nameCtrl.text.trim(),
            plate: plateCtrl.text.trim(),
            driver: driverCtrl.text.trim(),
            odometerKm: odo,
            inspectionDue: inspCtrl.text.trim(),
            insuranceDue: insCtrl.text.trim(),
            maintenanceNote: maintCtrl.text.trim(),
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin phương tiện',
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Tên xe *'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: plateCtrl,
              decoration: const InputDecoration(labelText: 'Biển số *'),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: driverCtrl,
                    decoration: const InputDecoration(labelText: 'Người lái chính'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: odoCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Số ODO (km)'),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        HubFormSection(
          title: 'Hạn đăng kiểm, bảo hiểm & Bảo dưỡng',
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: inspCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Hạn đăng kiểm'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: insCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Hạn bảo hiểm TNDS'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: maintCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Ghi chú thay dầu / lịch sử bảo dưỡng',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildVehiclesView(BuildContext context, FamilyHubState state) {
    final spaceVehicles = state.vehiclesForSpace();
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm Xe'),
        backgroundColor: AppTheme.accentSky,
        foregroundColor: Colors.white,
        onPressed: () => _showVehicleEditorDialog(context, state),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 84),
        children: [
          const SectionHeader(title: 'Phương Tiện & Bảo Dưỡng'),
          const SizedBox(height: 4),
          Text(
            'Hạn đăng kiểm & bảo hiểm tự động đồng bộ sang Tab Lịch.',
            style: TextStyle(fontSize: 12, color: AppTheme.muted(context)),
          ),
          const SizedBox(height: 12),
          if (spaceVehicles.isEmpty)
            SoftSurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Chưa có phương tiện nào trong không gian này.',
                style: TextStyle(color: AppTheme.muted(context)),
              ),
            ),
          ...spaceVehicles.map((v) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SoftSurfaceCard(
                  padding: const EdgeInsets.all(16),
                  onTap: () => _showVehicleDetailSheet(context, state, v),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const SoftIconBadge(
                            icon: Icons.directions_car_rounded,
                            color: Color(0xFF0284C7),
                            size: 46,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  v.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15.5,
                                  ),
                                ),
                                Text(
                                  '${v.driver} • ODO ${_fmt(v.odometerKm)} km',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppTheme.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceSubtle,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              v.plate,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 24, color: AppTheme.borderNeutral),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Đăng kiểm: ${v.inspectionDue}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                'Bảo hiểm TNDS: ${v.insuranceDue}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.inkMuted,
                                ),
                              ),
                            ],
                          ),
                          FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 42),
                            ),
                            onPressed: () => state.toggleInspectionBooked(v.id),
                            child: Text(v.inspectionBooked ? 'Đã đặt ✓' : 'Đặt lịch'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )),
        ],
      ),
    );
  }

  // ==================== 5. SHARED NOTES (SPACE ISOLATED + PIN + FULL CRUD) ====================
  void _showNoteDetailSheet(
    BuildContext context,
    FamilyHubState state,
    SharedNote note,
  ) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      note.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      note.pinned
                          ? Icons.push_pin_rounded
                          : Icons.push_pin_outlined,
                      color: note.pinned ? AppTheme.accentViolet : AppTheme.inkMuted,
                    ),
                    onPressed: () {
                      state.togglePinNote(note.id);
                      Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
              Text(
                '${note.updatedBy} • ${note.spaceOwner == "PERSONAL" ? "Riêng tư Cá nhân" : "Dùng chung Gia đình"}',
                style: const TextStyle(fontSize: 12.5, color: AppTheme.inkMuted),
              ),
              const Divider(height: 22, color: AppTheme.borderNeutral),
              Text(
                note.content,
                style: const TextStyle(fontSize: 14.5, height: 1.55),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Sửa ghi chú'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showNoteEditorDialog(context, state, existing: note);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.loveRose,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa'),
                      onPressed: () {
                        state.removeSharedNote(note.id);
                        Navigator.pop(ctx);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showNoteEditorDialog(
    BuildContext context,
    FamilyHubState state, {
    SharedNote? existing,
  }) {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final bodyCtrl = TextEditingController(text: existing?.content ?? '');
    String spaceOwner = existing?.spaceOwner ??
        (state.activeSpace == AppSpace.personal ? 'PERSONAL' : 'FAMILY');

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm ghi chú mới' : 'Chỉnh sửa ghi chú',
      saveLabel: 'Lưu ghi chú',
      accentColor: AppTheme.accentViolet,
      deleteLabel: 'Xóa ghi chú này',
      onDelete: existing == null
          ? null
          : () => state.removeSharedNote(existing.id),
      onSave: (pageCtx, setFormState) {
        if (titleCtrl.text.trim().isEmpty || bodyCtrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập đầy đủ tiêu đề và nội dung.'),
            ),
          );
          return false;
        }
        if (existing == null) {
          state.addSharedNote(
            titleCtrl.text,
            bodyCtrl.text,
            spaceOwner: spaceOwner,
          );
        } else {
          state.updateSharedNote(existing.copyWith(
            title: titleCtrl.text.trim(),
            content: bodyCtrl.text.trim(),
            spaceOwner: spaceOwner,
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin ghi chú',
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Tiêu đề *'),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: spaceOwner,
              decoration: const InputDecoration(labelText: 'Không gian lưu trữ'),
              items: const [
                DropdownMenuItem(
                    value: 'FAMILY', child: Text('Dùng chung Gia đình')),
                DropdownMenuItem(
                    value: 'PERSONAL', child: Text('Riêng tư Cá nhân')),
              ],
              onChanged: (v) {
                if (v != null) setFormState(() => spaceOwner = v);
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        HubFormSection(
          title: 'Nội dung ghi chú',
          children: [
            TextField(
              controller: bodyCtrl,
              minLines: 8,
              maxLines: 18,
              decoration: const InputDecoration(
                hintText: 'Viết nội dung ghi chú, mật khẩu WiFi, danh sách việc cần làm...',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNotesView(BuildContext context, FamilyHubState state) {
    final notes = state.visibleNotes;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.note_add_rounded),
        label: const Text('Thêm Ghi Chú'),
        backgroundColor: AppTheme.accentViolet,
        foregroundColor: Colors.white,
        onPressed: () => _showNoteEditorDialog(context, state),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 84),
        children: [
          SectionHeader(
            title: state.activeSpace == AppSpace.personal
                ? 'Ghi Chú Riêng Tư (Cá Nhân)'
                : 'Ghi Chú Dùng Chung (Gia Đình)',
          ),
          const SizedBox(height: 12),
          if (notes.isEmpty)
            const SoftSurfaceCard(
              padding: EdgeInsets.all(20),
              child: Center(
                child: Text(
                  'Chưa có ghi chú nào trong không gian này.',
                  style: TextStyle(color: AppTheme.inkMuted),
                ),
              ),
            )
          else
            ...notes.map((note) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SoftSurfaceCard(
                    padding: const EdgeInsets.all(16),
                    onTap: () => _showNoteDetailSheet(context, state, note),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  if (note.pinned) ...[
                                    const Icon(Icons.push_pin_rounded,
                                        size: 16, color: AppTheme.accentViolet),
                                    const SizedBox(width: 6),
                                  ],
                                  Expanded(
                                    child: Text(
                                      note.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(
                              label: note.updatedBy,
                              backgroundColor: AppTheme.surfaceSubtle,
                              textColor: AppTheme.inkSecondary,
                              fontSize: 11,
                            ),
                          ],
                        ),
                        const Divider(height: 18, color: AppTheme.borderNeutral),
                        Text(
                          note.content,
                          style: const TextStyle(
                            fontSize: 13.5,
                            height: 1.55,
                            color: AppTheme.inkSecondary,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                )),
        ],
      ),
    );
  }

  // ==================== 6. WEEKLY MEALS (TAP ANY DAY TO EDIT) ====================
  void _showEditDayMealDialog(
    BuildContext context,
    FamilyHubState state,
    String dayKey,
    String currentMenu,
  ) {
    final ctrl = TextEditingController(text: currentMenu);
    openFullScreenForm(
      context: context,
      title: 'Thực đơn $dayKey',
      saveLabel: 'Lưu',
      accentColor: AppTheme.accentTeal,
      extraBottomActions: (pageCtx, setFormState) => [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
          ),
          icon: const Icon(Icons.restaurant_rounded, size: 18),
          label: const Text('Lưu & Đặt làm bữa tối nay'),
          onPressed: () {
            if (ctrl.text.trim().isEmpty) return;
            state.updateWeeklyMeal(dayKey, ctrl.text);
            state.updateTonightDinner(ctrl.text, planner: 'Chọn từ $dayKey');
            Navigator.of(pageCtx).pop();
          },
        ),
      ],
      onSave: (pageCtx, setFormState) {
        if (ctrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập món ăn cho ngày này.'),
            ),
          );
          return false;
        }
        state.updateWeeklyMeal(dayKey, ctrl.text);
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Các món ăn trong $dayKey',
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(
                hintText: 'Ví dụ: Cá kho tộ, canh rau ngót thịt băm, đậu phụ rán...',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMealsView(BuildContext context, FamilyHubState state) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        const SectionHeader(title: 'Thực Đơn Tuần (Chạm Để Sửa Món)'),
        const SizedBox(height: 12),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < state.weeklyMeals.entries.length; i++) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    indent: 68,
                    endIndent: 16,
                    color: AppTheme.borderNeutral,
                  ),
                Builder(builder: (_) {
                  final entry = state.weeklyMeals.entries.elementAt(i);
                  return ListTile(
                    onTap: () => _showEditDayMealDialog(
                      context,
                      state,
                      entry.key,
                      entry.value,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFCCFBF1),
                      child: Text(
                        entry.key
                            .replaceFirst('Thứ ', 'T')
                            .replaceFirst('Chủ Nhật', 'CN'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          color: AppTheme.accentTeal,
                        ),
                      ),
                    ),
                    title: Text(
                      entry.key,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      entry.value,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    trailing: const Icon(Icons.edit_outlined,
                        size: 18, color: AppTheme.inkMuted),
                  );
                }),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _fmt(int amount) {
    return amount.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
        );
  }
}
