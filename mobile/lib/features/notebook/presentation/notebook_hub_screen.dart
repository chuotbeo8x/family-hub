import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../finances/presentation/finances_screen.dart';
import '../../hub/presentation/clan_pdf_export_page.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../vault/presentation/vault_screen.dart';
import 'heritage_module_view.dart';
import 'tasks_plans_views.dart';
import '../../../core/utils/money_format.dart';

/// Opens Space Settings (Tab 2) for configuring the active space's features.
void showModuleConfigSheet(BuildContext context, FamilyHubState state) {
  HubHaptics.selection();
  Navigator.of(context).push(
    HubPageRoute<void>(
      builder: (_) => SettingsScreen(
        initialTab: 2,
        initialSpace: state.activeSpace,
      ),
    ),
  );
}

class _SubModuleEntry {
  final String id;
  final String label;
  final IconData icon;

  const _SubModuleEntry({
    required this.id,
    required this.label,
    required this.icon,
  });
}

class _GroupModuleCardData {
  final String title;
  final String primaryMetric;
  final String secondaryMetric;
  final IconData icon;
  final Color color;
  final bool hasAlert;
  final List<_SubModuleEntry> children;

  const _GroupModuleCardData({
    required this.title,
    required this.primaryMetric,
    required this.secondaryMetric,
    required this.icon,
    required this.color,
    required this.children,
    this.hasAlert = false,
  });
}

/// Tab 3: Sổ Tay — Phân cấp 2 tầng (Nhóm chức năng lớn -> Mô-đun con bên trong) gọn gàng theo từng Không gian.
class NotebookHubScreen extends StatefulWidget {
  final ScrollController? scrollController;
  const NotebookHubScreen({super.key, this.scrollController});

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
        return 'Sổ tay cá nhân';
      case AppSpace.family:
        return 'Sổ tay gia đình';
      case AppSpace.clan:
        return 'Sổ tay dòng họ';
    }
  }

  void _openGroupPage(
    BuildContext context,
    FamilyHubState state,
    _GroupModuleCardData group, {
    String? initialModuleId,
  }) {
    if (group.children.isEmpty) return;
    HubHaptics.selection();

    // Smart Collapse: nếu chỉ có 1 mô-đun con đang bật -> mở thẳng không hiện tab thừa
    if (group.children.length == 1) {
      final only = group.children.first;
      if (only.id == 'genealogy_book') {
        openClanPdfExportPage(context, state);
        return;
      }
      Navigator.of(context).push(
        HubPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(
              title: Text(group.title),
              actions: [_spacePill(state)],
            ),
            body: AnimatedBuilder(
              animation: state,
              builder: (ctx, _) => _buildSelectedModuleBody(ctx, state, only.id),
            ),
          ),
        ),
      );
      return;
    }

    // Nhóm có >= 2 mô-đun con đang bật -> mở trang phân tab con mượt mà
    Navigator.of(context).push(
      HubPageRoute<void>(
        builder: (_) => DefaultTabController(
          length: group.children.length,
          initialIndex: initialModuleId == null
              ? 0
              : group.children
                  .indexWhere((c) => c.id == initialModuleId)
                  .clamp(0, group.children.length - 1),
          child: Scaffold(
            appBar: AppBar(
              title: Text(group.title),
              actions: [_spacePill(state)],
              bottom: TabBar(
                isScrollable: group.children.length > 2,
                tabAlignment:
                    group.children.length > 2 ? TabAlignment.start : TabAlignment.fill,
                indicatorColor: AppTheme.accentText(context, group.color),
                labelColor: AppTheme.accentText(context, group.color),
                labelStyle: const TextStyle(fontFamily: AppTheme.fontFamily,
                  fontWeight: FontWeight.w700,
                  fontSize: HubFontSize.small,
                ),
                tabs: group.children
                    .map((c) => Tab(
                          text: c.label,
                          icon: Icon(c.icon, size: 18),
                          iconMargin: const EdgeInsets.only(bottom: HubSpacing.xxs),
                        ))
                    .toList(),
              ),
            ),
            body: AnimatedBuilder(
              animation: state,
              builder: (ctx, _) => TabBarView(
                children: group.children
                    .map((c) => _buildSelectedModuleBody(ctx, state, c.id))
                    .toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _spacePill(FamilyHubState state) {
    final color = state.spaceSettings().accentColor;
    return Padding(
      padding: const EdgeInsets.only(right: HubSpacing.sm),
      child: Center(
        child: StatusPill(
          label: state.activeSpace.shortLabel,
          backgroundColor: color.withValues(alpha: 0.14),
          textColor: color,
          fontSize: HubFontSize.caption,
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

    final spaceLoans = state.loansForSpace(space);
    final totalDebt =
        spaceLoans.fold<int>(0, (sum, l) => sum + l.remainingAmount);

    final spaceTasks = state.tasksForSpace(space);
    final now = DateTime.now();
    final pendingTasks = spaceTasks.where((t) => !t.isCompletedAt(now)).length;
    final spacePlans = state.plansForSpace(space);

    final spaceMeds = state.medicinesForSpace(space);
    final takenMeds = spaceMeds.where((m) => m.taken).length;
    final spaceVaccines = state.vaccinesForSpace(space);
    final pendingVaccines = spaceVaccines.where((v) => !v.completed).length;
    final spaceExams = state.examsForSpace(space);

    final spaceVaultDocs = state.vaultDocsForSpace(space);
    final spaceVehicles = state.vehiclesForSpace(space);

    final spaceHeritage = state.heritageArticlesForSpace(space);
    final spaceNotes = state.notesForSpace(space);
    final pinnedNotes = spaceNotes.where((n) => n.pinned).length;

    final spaceAwards = state.scholarshipsForSpace(space);
    final totalAwardsVnd =
        spaceAwards.fold<int>(0, (sum, a) => sum + a.rewardAmount);

    final groups = <_GroupModuleCardData>[];

    // 1. TÀI CHÍNH (Thu & Chi + Vay & Trả góp)
    final financeChildren = <_SubModuleEntry>[
      _SubModuleEntry(
        id: 'finance',
        label: space == AppSpace.clan ? 'Quỹ & Thu Chi' : 'Thu & Chi',
        icon: Icons.account_balance_wallet_rounded,
      ),
      if (state.isModuleEnabled(OptionalModule.loans, space))
        const _SubModuleEntry(
          id: 'loans',
          label: 'Vay & Trả Góp',
          icon: Icons.credit_card_rounded,
        ),
    ];
    groups.add(_GroupModuleCardData(
      title: financeChildren.length == 1
          ? (space == AppSpace.clan ? 'Quỹ Dòng Họ' : 'Thu & Chi')
          : 'Tài Chính',
      primaryMetric: space == AppSpace.personal
          ? 'Chi ${state.maskMoney(_shortMoney(spaceExpenseTotal))}'
          : 'Dư ${state.maskMoney(_shortMoney(spaceBalance))}',
      secondaryMetric: financeChildren.length > 1 && spaceLoans.isNotEmpty
          ? '${spaceExpenses.length} giao dịch • Dư nợ ${state.maskMoney(_shortMoney(totalDebt))}'
          : (unpaidBills > 0
              ? '$unpaidBills hóa đơn chưa thanh toán'
              : '${spaceExpenses.length} giao dịch đã ghi'),
      icon: Icons.account_balance_wallet_rounded,
      color: AppTheme.primaryEmeraldDark,
      hasAlert: unpaidBills > 0 || spaceLoans.any((l) => !l.paidThisMonth),
      children: financeChildren,
    ));

    // 2. CÔNG VIỆC & KẾ HOẠCH (Việc nhà/Việc cần làm + Kế hoạch)
    final workChildren = <_SubModuleEntry>[
      if (state.isModuleEnabled(OptionalModule.tasks, space))
        _SubModuleEntry(
          id: 'tasks',
          label: space == AppSpace.family
              ? 'Việc Nhà'
              : (space == AppSpace.clan ? 'Việc Họ' : 'Việc Cần Làm'),
          icon: Icons.task_alt_rounded,
        ),
      if (state.isModuleEnabled(OptionalModule.plans, space))
        const _SubModuleEntry(
          id: 'plans',
          label: 'Kế hoạch',
          icon: Icons.flag_rounded,
        ),
    ];
    if (workChildren.isNotEmpty) {
      final single = workChildren.length == 1 ? workChildren.first : null;
      groups.add(_GroupModuleCardData(
        title: single != null ? single.label : 'Công Việc & Kế Hoạch',
        primaryMetric: single?.id == 'plans'
            ? '${spacePlans.length} kế hoạch'
            : '$pendingTasks việc chưa xong',
        secondaryMetric: workChildren.length > 1
            ? '${spacePlans.length} kế hoạch đang theo dõi'
            : (single?.id == 'plans'
                ? 'Checklist & ngân sách'
                : '${spaceTasks.length} đầu việc tổng cộng'),
        icon: single?.id == 'plans'
            ? Icons.flag_rounded
            : Icons.task_alt_rounded,
        color: AppTheme.accentTeal,
        hasAlert: pendingTasks > 0,
        children: workChildren,
      ));
    }

    // 3. CHĂM SÓC & ĐỜI SỐNG (Y tế + Thực đơn + Học tập)
    final lifeChildren = <_SubModuleEntry>[
      if (state.isModuleEnabled(OptionalModule.health, space))
        const _SubModuleEntry(
          id: 'health',
          label: 'Y tế & thuốc',
          icon: Icons.medical_services_rounded,
        ),
      if (state.isModuleEnabled(OptionalModule.mealPlan, space))
        const _SubModuleEntry(
          id: 'meals',
          label: 'Thực đơn',
          icon: Icons.restaurant_menu_rounded,
        ),
      if (state.isModuleEnabled(OptionalModule.education, space))
        const _SubModuleEntry(
          id: 'education',
          label: 'Học tập',
          icon: Icons.school_rounded,
        ),
    ];
    if (lifeChildren.isNotEmpty) {
      final single = lifeChildren.length == 1 ? lifeChildren.first : null;
      groups.add(_GroupModuleCardData(
        title: single != null ? single.label : 'Chăm Sóc & Đời Sống',
        primaryMetric: state.isModuleEnabled(OptionalModule.health, space)
            ? 'Thuốc $takenMeds/${spaceMeds.length}'
            : (state.isModuleEnabled(OptionalModule.education, space)
                ? '${spaceExams.length} kỳ thi'
                : 'Thực đơn tuần'),
        secondaryMetric: lifeChildren.length > 1
            ? '${spaceVaccines.length} mũi tiêm • ${spaceExams.length} lịch thi'
            : (single?.id == 'health'
                ? '${spaceVaccines.length} mũi tiêm chủng'
                : (single?.id == 'meals'
                    ? state.tonightDinner
                    : 'Lịch thi & ôn tập')),
        icon: single?.icon ?? Icons.favorite_rounded,
        color: AppTheme.loveRose,
        hasAlert: state.isModuleEnabled(OptionalModule.health, space) &&
            (pendingVaccines > 0 || takenMeds < spaceMeds.length),
        children: lifeChildren,
      ));
    }

    // 4. TÀI SẢN & GIẤY TỜ (Két Giấy Tờ + Phương tiện)
    final assetChildren = <_SubModuleEntry>[
      _SubModuleEntry(
        id: 'vault',
        label: space == AppSpace.clan ? 'Tư Liệu Họ' : 'Két Giấy Tờ',
        icon: Icons.shield_rounded,
      ),
      if (state.isModuleEnabled(OptionalModule.vehicles, space))
        const _SubModuleEntry(
          id: 'vehicles',
          label: 'Phương tiện',
          icon: Icons.directions_car_rounded,
        ),
    ];
    groups.add(_GroupModuleCardData(
      title: assetChildren.length == 1
          ? (space == AppSpace.clan ? 'Tư Liệu Họ' : 'Két Giấy Tờ')
          : 'Tài Sản & Giấy Tờ',
      primaryMetric: '${spaceVaultDocs.length} giấy tờ két',
      secondaryMetric: assetChildren.length > 1
          ? '${spaceVehicles.length} phương tiện đang theo dõi'
          : 'Bảo mật riêng tư',
      icon: Icons.shield_rounded,
      color: AppTheme.royalIndigo,
      children: assetChildren,
    ));

    // 5. NẾP NHÀ & GHI CHÉP (Nếp Nhà + Ghi chú nhanh)
    final knowledgeChildren = <_SubModuleEntry>[
      if (state.isModuleEnabled(OptionalModule.heritage, space))
        const _SubModuleEntry(
          id: 'heritage',
          label: 'Nếp Nhà',
          icon: Icons.auto_stories_rounded,
        ),
      if (state.isModuleEnabled(OptionalModule.notes, space))
        const _SubModuleEntry(
          id: 'notes',
          label: 'Ghi Chú Nhanh',
          icon: Icons.sticky_note_2_rounded,
        ),
    ];
    if (knowledgeChildren.isNotEmpty) {
      final single =
          knowledgeChildren.length == 1 ? knowledgeChildren.first : null;
      groups.add(_GroupModuleCardData(
        title: single != null ? single.label : 'Nếp Nhà & Ghi Chép',
        primaryMetric: single?.id == 'notes'
            ? '${spaceNotes.length} ghi chú'
            : '${spaceHeritage.length} bài viết',
        secondaryMetric: knowledgeChildren.length > 1
            ? 'Văn cúng, gia phong • ${spaceNotes.length} ghi chú'
            : (single?.id == 'heritage'
                ? 'Văn cúng, gia phong, kinh nghiệm'
                : (pinnedNotes > 0
                    ? '$pinnedNotes ghi chú đang ghim'
                    : 'WiFi, mã cửa, ghi chép nhanh')),
        icon: single?.icon ?? Icons.auto_stories_rounded,
        color: single?.id == 'notes'
            ? AppTheme.accentViolet
            : AppTheme.primaryAmberDark,
        children: knowledgeChildren,
      ));
    }

    // 6. CỘI NGUỒN & KHUYẾN HỌC (Quỹ Khuyến học + Xuất PDF Gia phả / Lịch giỗ)
    final clanChildren = <_SubModuleEntry>[
      if (state.isModuleEnabled(OptionalModule.scholarship, space))
        const _SubModuleEntry(
          id: 'scholarship',
          label: 'Khuyến học',
          icon: Icons.emoji_events_rounded,
        ),
      if (state.isModuleEnabled(OptionalModule.genealogyBook, space))
        const _SubModuleEntry(
          id: 'genealogy_book',
          label: 'Xuất PDF',
          icon: Icons.picture_as_pdf_rounded,
        ),
    ];
    if (clanChildren.isNotEmpty) {
      final single = clanChildren.length == 1 ? clanChildren.first : null;
      groups.add(_GroupModuleCardData(
        title: single != null ? single.label : 'Cội Nguồn & Khuyến Học',
        primaryMetric: single?.id == 'genealogy_book'
            ? '${state.genealogy.members.length} hồ sơ'
            : _shortMoney(totalAwardsVnd),
        secondaryMetric: clanChildren.length > 1
            ? '${spaceAwards.length} suất thưởng • In Gia phả & Lịch giỗ'
            : (single?.id == 'genealogy_book'
                ? 'Xuất Sách Gia Phả & Lịch Giỗ'
                : '${spaceAwards.length} suất khen thưởng'),
        icon: single?.icon ?? Icons.emoji_events_rounded,
        color: AppTheme.primaryAmberDark,
        children: clanChildren,
      ));
    }

    final totalManagedItems = spaceExpenses.length +
        spaceVaultDocs.length +
        spaceLoans.length +
        spaceTasks.length +
        spacePlans.length +
        spaceHeritage.length +
        spaceMeds.length +
        spaceVaccines.length +
        spaceExams.length +
        spaceVehicles.length +
        spaceNotes.length +
        spaceAwards.length;

    // Opened from a notification: jump straight to the requested module.
    final pendingModule = state.consumeNotebookModule();
    if (pendingModule != null) {
      final target = groups
          .where((g) => g.children.any((c) => c.id == pendingModule))
          .firstOrNull;
      if (target != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _openGroupPage(context, state, target, initialModuleId: pendingModule);
          }
        });
      }
    }

    return ListView(
      controller: widget.scrollController,
      physics: AppTheme.scrollPhysics,
      padding: hubPagePadding(context, top: 8, bottom: 28),
      children: [
        // 1. Clean Space Notebook Header (NO redundant Tùy chỉnh button)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _notebookTitle(space),
              style: TextStyle(
                fontSize: HubFontSize.heading,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: AppTheme.ink(context),
              ),
            ),
            const SizedBox(height: HubSpacing.xxs),
            Text(
              '${state.spaceTitleFor(space)} • ${groups.length} nhóm chức năng',
              style: TextStyle(
                fontSize: HubFontSize.small,
                color: AppTheme.muted(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.sm),

        // 2. Space Summary Card (KPI strip)
        RepaintBoundary(
          child: Container(
            padding: const EdgeInsets.all(HubSpacing.md),
            decoration: BoxDecoration(
              borderRadius: HubRadius.mdAll,
              gradient: LinearGradient(
                colors: [
                  spaceCfg.accentColor,
                  Color.lerp(spaceCfg.accentColor, AppTheme.primaryDeepPine, 0.35)!,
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
                  label: 'Việc chưa xong',
                  value: '$pendingTasks việc',
                ),
                _summaryDivider(),
                _summaryKpi(
                  label: 'Tổng mục lưu',
                  value: '$totalManagedItems mục',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: HubSpacing.md),

        // 3. 2-Column Tier-1 Functional Group Grid (4-6 clean cards, never overwhelming)
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: groups.length,
          // Card height follows the text size (no clipping with large text);
          // width is capped so tablets show 3 columns instead of 2 giant
          // cards with the content pushed to the bottom.
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 280,
            crossAxisSpacing: HubSpacing.sm,
            mainAxisSpacing: HubSpacing.sm,
            mainAxisExtent:
                100 + 108 * MediaQuery.textScalerOf(context).scale(16) / 16,
          ),
          itemBuilder: (ctx, idx) {
            final group = groups[idx];
            return SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
              onTap: () => _openGroupPage(context, state, group),
              semanticLabel:
                  '${group.title}. ${group.primaryMetric}. ${group.secondaryMetric}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SoftIconBadge(
                        icon: group.icon,
                        color: group.color,
                        size: 42,
                      ),
                      if (group.hasAlert)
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
                    group.title,
                    style: TextStyle(
                      fontSize: HubFontSize.body,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: AppTheme.ink(context),
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Text(
                    group.primaryMetric,
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.accentText(context, group.color),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Text(
                    group.secondaryMetric,
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      height: 1.3,
                      color: AppTheme.muted(context),
                    ),
                    maxLines: 2,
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
              fontSize: HubFontSize.caption,
              color: Colors.white.withValues(alpha: 0.8),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: HubSpacing.xxs),
          Text(
            value,
            style: const TextStyle(
              fontSize: HubFontSize.body,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryDivider() {
    return Container(
      width: 1,
      height: 32,
      margin: const EdgeInsets.symmetric(horizontal: HubSpacing.sm),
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
      case 'tasks':
        return TasksModuleView(state: state);
      case 'plans':
        return PlansModuleView(state: state);
      case 'heritage':
        return HeritageModuleView(state: state);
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
      padding: hubPagePadding(context, top: 12, bottom: 32),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const SoftIconBadge(
                    icon: Icons.emoji_events_rounded,
                    color: AppTheme.primaryAmber,
                    size: 48,
                  ),
                  const SizedBox(width: HubSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Tổng thưởng khuyến học đã trao',
                          style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.inkMuted),
                        ),
                        Text(
                          state.maskMoney('${formatVndDigits(total)} đ'),
                          style: const TextStyle(
                            fontSize: HubFontSize.display,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primaryAmberDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: HubSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Đề xuất khen thưởng mới'),
                  onPressed: () => _showAddScholarshipDialog(context, state),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.md),
        if (awards.isEmpty)
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Text(
              'Chưa có bản ghi khen thưởng nào trong không gian này.',
              style: TextStyle(color: AppTheme.muted(context)),
            ),
          )
        else
          ...awards.map((award) => Padding(
                padding: const EdgeInsets.only(bottom: HubSpacing.sm),
                child: SoftSurfaceCard(
                  padding: const EdgeInsets.all(HubSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Full-width student name, never truncated
                      Text(
                        award.studentName,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: HubFontSize.body,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.xxs),
                      Text(
                        '${award.achievement} (${award.schoolYear})',
                        style: TextStyle(
                          fontSize: HubFontSize.small,
                          height: 1.4,
                          color: AppTheme.muted(context),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.xs),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          StatusPill(
                            label:
                                'Thưởng ${state.maskMoney('${formatVndDigits(award.rewardAmount)} đ')}',
                            backgroundColor: HubColors.success(context).tint,
                            textColor: HubColors.success(context).onTint,
                            fontSize: HubFontSize.caption,
                          ),
                          IconButton(tooltip: 'Xoá khen thưởng', 
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 20, color: AppTheme.loveRose),
                            onPressed: () async {
                              deleteWithUndo(
                                context,
                                state: state,
                                message: 'Đã xoá khen thưởng.',
                                delete: () => state.removeScholarshipAward(award.id),
                              );
                            },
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
      padding: hubPagePadding(context, top: 12, bottom: 32),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                state.spaceTitleFor(AppSpace.clan),
                style: TextStyle(
                  fontSize: HubFontSize.heading,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink(context),
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              Text(
                'Trưởng họ: ${clanCfg.clanHeadName}\nQuê quán: ${clanCfg.clanHometown}',
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  color: AppTheme.muted(context),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: HubSpacing.sm),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  StatusPill(
                    label: '${members.length} thành viên phả đồ',
                    backgroundColor: HubColors.success(context).tint,
                    textColor: HubColors.success(context).onTint,
                  ),
                  StatusPill(
                    label: '${deceased.length} ngày giỗ Âm lịch',
                    backgroundColor: HubColors.warning(context).tint,
                    textColor: HubColors.warning(context).onTint,
                  ),
                ],
              ),
              const SizedBox(height: HubSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.picture_as_pdf_rounded),
                  label: const Text('Chọn xuất Sách Gia Phả hoặc Lịch Giỗ (PDF)'),
                  onPressed: () => openClanPdfExportPage(context, state),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.sm),
        const SectionHeader(title: 'Danh sách thành viên trong gia phả'),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
          child: Column(
            children: [
              for (var i = 0; i < members.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  title: Text(
                    members[i].name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: HubFontSize.body,
                    ),
                  ),
                  subtitle: Text(
                    'Đời ${members[i].generation} • ${members[i].relation} (${members[i].branch})'
                    '${!members[i].isAlive && members[i].deathAnniversaryLunar != null ? " • Giỗ ${members[i].deathAnniversaryLunar}" : ""}',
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
          padding: const EdgeInsets.fromLTRB(HubSpacing.lg, HubSpacing.md, HubSpacing.lg, HubSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                loan.title,
                style: const TextStyle(fontSize: HubFontSize.heading, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: HubSpacing.xxs),
              StatusPill(
                label: loan.lender,
                backgroundColor: HubColors.accent(context, HubColors.accent(context, AppTheme.accentIndigo).onTint).tint,
                textColor: HubColors.accent(context, AppTheme.accentIndigo).onTint,
              ),
              const SizedBox(height: HubSpacing.sm),
              Text(
                'Dư nợ hiện tại: ${state.maskMoney('${formatVndDigits(loan.remainingAmount)} đ')}',
                style: const TextStyle(
                  fontSize: HubFontSize.heading,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.loveRoseDark,
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              ClipRRect(
                borderRadius: HubRadius.pillAll,
                child: LinearProgressIndicator(
                  value: paidPct,
                  minHeight: 8,
                  backgroundColor: AppTheme.surfaceSecondary(context),
                  valueColor:
                      const AlwaysStoppedAnimation(AppTheme.accentIndigo),
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              Text(
                'Đã trả ${(paidPct * 100).round()}% • Gốc+Lãi/tháng: ${state.maskMoney('${formatVndDigits(loan.monthlyPayment)} đ')} • Ước tính còn ~$monthsLeft kỳ • Hạn: ${loan.dueDate}',
                style: const TextStyle(fontSize: HubFontSize.caption, color: AppTheme.inkMuted),
              ),
              if (loan.note.isNotEmpty) ...[
                const SizedBox(height: HubSpacing.sm),
                Text(
                  'Ghi chú: ${loan.note}',
                  style: const TextStyle(fontSize: HubFontSize.small, height: 1.45),
                ),
              ],
              const SizedBox(height: HubSpacing.md),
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
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.loveRose,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa'),
                      onPressed: () async {
                        deleteWithUndo(
                          ctx,
                          state: state,
                          message: 'Đã xoá khoản vay.',
                          delete: () => state.removeLoan(loan.id),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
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
          showHubSnackBar(pageCtx, 'Vui lòng nhập tên khoản vay và dư nợ hợp lệ.');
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
              decoration: const InputDecoration(labelText: 'Tên khoản vay'),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: lenderCtrl,
              decoration:
                  const InputDecoration(labelText: 'Ngân hàng / Bên cho vay'),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Dư nợ & Kỳ thanh toán',
          children: [
            TextField(
              controller: remCtrl,
              keyboardType: TextInputType.number,
              decoration:
                  const InputDecoration(labelText: 'Dư nợ còn lại (VNĐ)'),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: payCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Gốc + Lãi hàng tháng (VNĐ)',
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubDatePickerField(
              label: 'Ngày đến hạn kỳ tới',
              value: dueCtrl.text,
              showQuickChips: true,
              onChanged: (v) => setFormState(() => dueCtrl.text = v),
            ),
            const SizedBox(height: HubSpacing.sm),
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
        label: const Text('Thêm khoản vay'),
        onPressed: () => _showLoanEditorDialog(context, state),
      ),
      body: ListView(
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.fabSafe),
        children: [
          const SectionHeader(title: 'Khoản vay & trả góp'),
          const SizedBox(height: HubSpacing.sm),
          if (loans.isEmpty)
            SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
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
              padding: const EdgeInsets.only(bottom: HubSpacing.sm),
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                onTap: () => _showLoanDetailSheet(context, state, loan),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      loan.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: HubFontSize.body,
                        height: 1.3,
                        color: AppTheme.ink(context),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xs),
                    StatusPill(
                      label: loan.lender,
                      backgroundColor: HubColors.accent(context, HubColors.accent(context, AppTheme.accentIndigo).onTint).tint,
                      textColor: HubColors.accent(context, AppTheme.accentIndigo).onTint,
                    ),
                    const SizedBox(height: HubSpacing.xs),
                    Text(
                      'Dư nợ: ${state.maskMoney('${formatVndDigits(loan.remainingAmount)} đ')}',
                      style: const TextStyle(
                        fontSize: HubFontSize.heading,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.loveRoseDark,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xs),
                    ClipRRect(
                      borderRadius: HubRadius.pillAll,
                      child: LinearProgressIndicator(
                        value: paidPct,
                        minHeight: 6,
                        backgroundColor: AppTheme.surfaceSecondary(context),
                        valueColor:
                            const AlwaysStoppedAnimation(AppTheme.accentIndigo),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xs),
                    Text(
                      'Gốc + Lãi: ${state.maskMoney('${formatVndDigits(loan.monthlyPayment)} đ')}/tháng • Hạn ${loan.dueDate}',
                      style: const TextStyle(
                        fontSize: HubFontSize.caption,
                        color: AppTheme.inkMuted,
                      ),
                    ),
                    const SizedBox(height: HubSpacing.sm),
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
                              ? 'Đã thanh toán kỳ này'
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
    final targetSpace = existing?.spaceOwner ?? state.activeSpace;
    List<String> memberIds = HubMemberPicker.resolveInitialIds(
      state,
      targetSpace,
      legacyName: existing?.memberName ?? 'Bé Bắp',
    );
    String memberName = existing?.memberName ?? 'Bé Bắp';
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
          showHubSnackBar(pageCtx, 'Vui lòng nhập tên vắc-xin.');
          return false;
        }
        final resolvedMember = memberIds.isNotEmpty
            ? state.resolveMemberName(memberIds.first, memberName)
            : (memberName.trim().isEmpty
                ? state.actingDisplayName
                : memberName.trim());
        if (existing == null) {
          state.addVaccine(VaccineShot(
            id: 'vac_${DateTime.now().millisecondsSinceEpoch}',
            memberName: resolvedMember,
            name: nameCtrl.text.trim(),
            scheduledDate: dateCtrl.text.trim(),
            clinicNote: noteCtrl.text.trim(),
            spaceOwner: state.activeSpace,
          ));
        } else {
          state.updateVaccine(existing.copyWith(
            memberName: resolvedMember,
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
            HubMemberPicker(
              state: state,
              space: targetSpace,
              label: 'Thành viên tiêm chủng',
              selectedIds: memberIds,
              fallbackSelectedText: memberName,
              onSelected: (picked) {
                setFormState(() {
                  memberIds = picked.map((c) => c.id).toList();
                  memberName = picked.isEmpty ? '' : picked.first.name;
                });
              },
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Tên vắc-xin'),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubDatePickerField(
              label: 'Ngày tiêm / Dự kiến',
              value: dateCtrl.text,
              showQuickChips: true,
              onChanged: (v) => setFormState(() => dateCtrl.text = v),
            ),
            const SizedBox(height: HubSpacing.sm),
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
    final targetSpace = existing?.spaceOwner ?? state.activeSpace;
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    String timeLabel = existing?.timeLabel ?? '08:00';
    final dosageCtrl = TextEditingController(text: existing?.dosage ?? '');
    String mealTiming = existing?.mealTiming ?? 'Sau ăn';
    bool alarmEnabled = existing?.alarmEnabled ?? true;
    List<int> repeatDays = List<int>.from(existing?.repeatDays ?? const []);
    List<String> memberIds = HubMemberPicker.resolveInitialIds(
      state,
      targetSpace,
      legacyName: existing?.memberName ?? 'Nguyễn Minh Tuấn',
    );
    String memberName = existing?.memberName ?? 'Ông Nội';

    const dayLabels = <(int, String)>[
      (1, 'T2'),
      (2, 'T3'),
      (3, 'T4'),
      (4, 'T5'),
      (5, 'T6'),
      (6, 'T7'),
      (7, 'CN'),
    ];

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm lịch uống thuốc' : 'Sửa lịch uống thuốc',
      saveLabel: alarmEnabled ? 'Lưu & Đặt chuông' : 'Lưu lịch uống',
      accentColor: AppTheme.loveRose,
      deleteLabel: 'Xóa cữ thuốc này',
      onDelete: existing == null
          ? null
          : () => state.removeMedicineDose(existing.alarmId),
      onSave: (pageCtx, setFormState) async {
        if (titleCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Vui lòng nhập tên cữ thuốc.');
          return false;
        }
        final resolvedMember = memberIds.isNotEmpty
            ? state.resolveMemberName(memberIds.first, memberName)
            : (memberName.trim().isEmpty
                ? state.actingDisplayName
                : memberName.trim());
        final normalizedDays = repeatDays.length == 7
            ? <int>[]
            : (List<int>.from(repeatDays)..sort());
        if (existing == null) {
          await state.addMedicineDose(
            title: titleCtrl.text,
            timeLabel: timeLabel,
            dosage: dosageCtrl.text,
            memberName: resolvedMember,
            alarmEnabled: alarmEnabled,
            mealTiming: mealTiming,
            repeatDays: normalizedDays,
          );
        } else {
          await state.updateMedicineDose(existing.copyWith(
            title: titleCtrl.text.trim(),
            timeLabel: timeLabel.trim(),
            dosage: dosageCtrl.text.trim(),
            memberName: resolvedMember,
            alarmEnabled: alarmEnabled,
            mealTiming: mealTiming,
            repeatDays: normalizedDays,
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin cữ thuốc',
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Tên cữ thuốc',
                hintText: 'VD: Thuốc huyết áp sáng, Vitamin D3...',
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubTimePickerField(
              label: 'Giờ nhắc uống thuốc',
              value: timeLabel,
              presets: const [
                (label: 'Sáng 07:00', time: '07:00'),
                (label: 'Sáng 08:00', time: '08:00'),
                (label: 'Trưa 12:30', time: '12:30'),
                (label: 'Chiều 18:00', time: '18:00'),
                (label: 'Tối 21:00', time: '21:00'),
              ],
              onChanged: (v) => setFormState(() => timeLabel = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubMemberPicker(
              state: state,
              space: targetSpace,
              label: 'Người uống thuốc',
              selectedIds: memberIds,
              fallbackSelectedText: memberName,
              onSelected: (picked) {
                setFormState(() {
                  memberIds = picked.map((c) => c.id).toList();
                  memberName = picked.isEmpty ? '' : picked.first.name;
                });
              },
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: dosageCtrl,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Liều dùng & Hướng dẫn cách uống',
                hintText: 'VD: 1 viên Amlodipine 5mg + uống nhiều nước ấm',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Thời điểm & Lịch nhắc chuông',
          children: [
            HubChoiceChips<String>(
              label: 'Thời điểm uống',
              value: mealTiming,
              accentColor: AppTheme.loveRose,
              options: const [
                HubSelectOption(value: 'Trước ăn', label: 'Trước ăn'),
                HubSelectOption(value: 'Sau ăn', label: 'Sau ăn'),
                HubSelectOption(value: 'Trước ngủ', label: 'Trước ngủ'),
                HubSelectOption(value: 'Bất kỳ', label: 'Bất kỳ'),
              ],
              onChanged: (v) => setFormState(() => mealTiming = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            Text(
              'Lặp lại các ngày trong tuần',
              style: TextStyle(
                fontSize: HubFontSize.caption,
                fontWeight: FontWeight.w700,
                color: AppTheme.muted(pageCtx),
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                FilterChip(
                  label: const Text('Hằng ngày'),
                  selected: repeatDays.isEmpty,
                  selectedColor: AppTheme.loveRose.withValues(alpha: 0.16),
                  onSelected: (_) => setFormState(() => repeatDays = []),
                ),
                for (final (dayNum, dayText) in dayLabels)
                  FilterChip(
                    label: Text(dayText),
                    selected: repeatDays.contains(dayNum),
                    selectedColor: AppTheme.loveRose.withValues(alpha: 0.16),
                    onSelected: (sel) {
                      setFormState(() {
                        if (sel) {
                          if (!repeatDays.contains(dayNum)) {
                            repeatDays.add(dayNum);
                          }
                        } else {
                          repeatDays.remove(dayNum);
                        }
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: HubSpacing.xs),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              activeTrackColor: AppTheme.loveRose,
              title: const Text(
                'Bật chuông nhắc uống thuốc',
                style: TextStyle(fontSize: HubFontSize.small, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                alarmEnabled
                    ? 'Phát chuông & hiện thông báo đúng $timeLabel (${repeatDays.isEmpty ? 'Hằng ngày' : 'Theo ngày đã chọn'})'
                    : 'Đang tạm tắt chuông — vẫn lưu trong Tủ thuốc',
                style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(pageCtx)),
              ),
              value: alarmEnabled,
              onChanged: (v) => setFormState(() => alarmEnabled = v),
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
      padding: hubPagePadding(context, top: 8, bottom: 28),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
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
                            fontWeight: FontWeight.w700,
                            fontSize: HubFontSize.body,
                          ),
                        ),
                        const Text(
                          'Ngày hẹn tiêm sẽ hiện trong Lịch',
                          style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.inkMuted),
                        ),
                      ],
                    ),
                  ),
                  StatusPill(
                    label: '$completedShots/${spaceVaccines.length} mũi',
                    backgroundColor: AppTheme.tintEmerald(context),
                    textColor: AppTheme.onTintEmerald(context),
                  ),
                ],
              ),
              const SizedBox(height: HubSpacing.sm),
              ClipRRect(
                borderRadius: HubRadius.pillAll,
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 7,
                  backgroundColor: AppTheme.surfaceSecondary(context),
                  valueColor:
                      const AlwaysStoppedAnimation(AppTheme.primaryEmerald),
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              if (spaceVaccines.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: HubSpacing.sm),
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
                        fontSize: HubFontSize.small,
                        decoration:
                            shot.completed ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    subtitle: Text(
                      '${shot.memberName} • ${shot.scheduledDate}${shot.clinicNote.isNotEmpty ? "\n${shot.clinicNote}" : ""}',
                      style: const TextStyle(fontSize: HubFontSize.caption),
                    ),
                    trailing: const Icon(Icons.edit_outlined,
                        size: 18, color: AppTheme.inkMuted),
                    onTap: () =>
                        _showVaccineDetailOrEditor(context, state, existing: shot),
                  )),
              const SizedBox(height: HubSpacing.xs),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Thêm mũi tiêm mới'),
                  onPressed: () => _showVaccineDetailOrEditor(context, state),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.md),
        SectionHeader(
          title: 'Tủ thuốc & chuông báo',
          actionLabel: '+ Thêm thuốc',
          onAction: () => _showMedicineEditorDialog(context, state),
        ),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
          child: spaceMeds.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(HubSpacing.md),
                  child: Text(
                    'Chưa có cữ thuốc nào trong không gian này.',
                    style: TextStyle(color: AppTheme.muted(context)),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < spaceMeds.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: 68,
                          endIndent: 16,
                          color: AppTheme.divider(context),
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
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: HubFontSize.small,
                            decoration: spaceMeds[i].taken
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${spaceMeds[i].memberName} • ${spaceMeds[i].dosage}',
                              style: const TextStyle(fontSize: HubFontSize.caption),
                            ),
                            const SizedBox(height: HubSpacing.xxs),
                            Row(
                              children: [
                                Icon(
                                  spaceMeds[i].alarmEnabled
                                      ? Icons.notifications_active_rounded
                                      : Icons.notifications_off_rounded,
                                  size: 14,
                                  color: spaceMeds[i].alarmEnabled
                                      ? AppTheme.loveRose
                                      : AppTheme.muted(context),
                                ),
                                const SizedBox(width: HubSpacing.xxs),
                                Expanded(
                                  child: Text(
                                    spaceMeds[i].alarmEnabled
                                        ? spaceMeds[i].scheduleSummary
                                        : 'Tạm tắt chuông • ${spaceMeds[i].mealTiming}',
                                    style: TextStyle(
                                      fontSize: HubFontSize.caption,
                                      fontWeight: FontWeight.w600,
                                      color: spaceMeds[i].alarmEnabled
                                          ? AppTheme.loveRose
                                          : AppTheme.muted(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        isThreeLine: true,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: spaceMeds[i].alarmEnabled
                                  ? 'Tạm tắt chuông nhắc'
                                  : 'Bật lại chuông nhắc',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                spaceMeds[i].alarmEnabled
                                    ? Icons.notifications_active_rounded
                                    : Icons.notifications_off_outlined,
                                size: 20,
                                color: spaceMeds[i].alarmEnabled
                                    ? AppTheme.loveRose
                                    : AppTheme.muted(context),
                              ),
                              onPressed: () {
                                HubHaptics.light();
                                state.toggleMedicineAlarmEnabled(
                                  spaceMeds[i].alarmId,
                                );
                                showHubSnackBar(
                                  context,
                                  spaceMeds[i].alarmEnabled
                                      ? 'Đã tạm tắt chuông nhắc cữ thuốc này.'
                                      : 'Đã bật lại chuông nhắc lúc ${spaceMeds[i].timeLabel}.',
                                  icon: spaceMeds[i].alarmEnabled
                                      ? Icons.notifications_off_outlined
                                      : Icons.notifications_active_rounded,
                                );
                              },
                            ),
                            Checkbox(
                              value: spaceMeds[i].taken,
                              activeColor: AppTheme.primaryEmerald,
                              onChanged: (_) => state
                                  .toggleMedicineTaken(spaceMeds[i].alarmId),
                            ),
                          ],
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
    final targetSpace = existing?.spaceOwner ?? state.activeSpace;
    List<String> studentIds = HubMemberPicker.resolveInitialIds(
      state,
      targetSpace,
      legacyName: existing?.studentName ?? 'Nguyễn Minh An',
    );
    String studentName = existing?.studentName ?? 'Nguyễn Minh An';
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
          showHubSnackBar(pageCtx, 'Vui lòng nhập tên kỳ thi hoặc môn học.');
          return false;
        }
        final resolvedStudent = studentIds.isNotEmpty
            ? state.resolveMemberName(studentIds.first, studentName)
            : (studentName.trim().isEmpty
                ? state.actingDisplayName
                : studentName.trim());
        if (existing == null) {
          state.addExamSchedule(ExamSchedule(
            id: 'ex_${DateTime.now().millisecondsSinceEpoch}',
            studentName: resolvedStudent,
            title: titleCtrl.text.trim(),
            examDate: dateCtrl.text.trim(),
            notes: notesCtrl.text.trim(),
            spaceOwner: state.activeSpace,
          ));
        } else {
          state.updateExamSchedule(existing.copyWith(
            studentName: resolvedStudent,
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
            HubMemberPicker(
              state: state,
              space: targetSpace,
              label: 'Con / Thành viên học tập',
              selectedIds: studentIds,
              fallbackSelectedText: studentName,
              onSelected: (picked) {
                setFormState(() {
                  studentIds = picked.map((c) => c.id).toList();
                  studentName = picked.isEmpty ? '' : picked.first.name;
                });
              },
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: titleCtrl,
              decoration:
                  const InputDecoration(labelText: 'Kỳ thi / Môn học'),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubDatePickerField(
              label: 'Ngày thi',
              value: dateCtrl.text,
              showQuickChips: true,
              onChanged: (v) => setFormState(() => dateCtrl.text = v),
            ),
            const SizedBox(height: HubSpacing.sm),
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
    List<String> studentIds = [];
    String studentName = '';
    final achCtrl = TextEditingController();
    final yearCtrl = TextEditingController(text: '2026 - 2027');
    final amtCtrl = TextEditingController(text: '500000');

    openFullScreenForm(
      context: context,
      title: 'Đề xuất Quỹ Khuyến Học',
      saveLabel: 'Lưu sổ vàng',
      accentColor: AppTheme.primaryAmber,
      onSave: (pageCtx, setFormState) {
        final resolvedName = studentIds.isNotEmpty
            ? state.resolveMemberName(studentIds.first, studentName)
            : studentName.trim();
        if (resolvedName.isEmpty || achCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Vui lòng chọn thành viên và nhập thành tích đạt được.');
          return false;
        }
        final amt = int.tryParse(
              amtCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
            ) ??
            500000;
        state.addScholarshipAward(ScholarshipAward(
          id: 'sch_${DateTime.now().millisecondsSinceEpoch}',
          studentName: resolvedName,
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
            HubMemberPicker(
              state: state,
              space: state.activeSpace,
              label: 'Cháu / Thành viên được vinh danh',
              selectedIds: studentIds,
              fallbackSelectedText: studentName,
              onSelected: (picked) {
                setFormState(() {
                  studentIds = picked.map((c) => c.id).toList();
                  studentName = picked.isEmpty ? '' : picked.first.name;
                });
              },
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: achCtrl,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Thành tích đạt được',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: yearCtrl,
                    decoration: const InputDecoration(labelText: 'Năm học'),
                  ),
                ),
                const SizedBox(width: HubSpacing.sm),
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
      padding: hubPagePadding(context, top: 8, bottom: 28),
      children: [
        SectionHeader(
          title: 'Hồ sơ học tập & kỳ thi',
          actionLabel: '+ Kỳ thi',
          onAction: () => _showExamEditorDialog(context, state),
        ),
        const SizedBox(height: HubSpacing.xxs),
        Text(
          'Ngày thi sẽ hiện trong Lịch.',
          style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
        ),
        const SizedBox(height: HubSpacing.xs),
        if (spaceExams.isEmpty)
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Text(
              'Chưa có lịch thi nào trong không gian này.',
              style: TextStyle(color: AppTheme.muted(context)),
            ),
          ),
        ...spaceExams.map((ex) => Padding(
              padding: const EdgeInsets.only(bottom: HubSpacing.sm),
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                onTap: () => _showExamEditorDialog(context, state, existing: ex),
                child: Row(
                  children: [
                    const SoftIconBadge(
                      icon: Icons.school_rounded,
                      color: AppTheme.primaryEmerald,
                      size: 46,
                    ),
                    const SizedBox(width: HubSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ex.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: HubFontSize.small,
                            ),
                          ),
                          Text(
                            '${ex.studentName} • Ngày thi: ${ex.examDate}',
                            style: const TextStyle(
                              fontSize: HubFontSize.caption,
                              color: AppTheme.inkMuted,
                            ),
                          ),
                          if (ex.notes.isNotEmpty)
                            Text(
                              ex.notes,
                              style: TextStyle(
                                fontSize: HubFontSize.caption,
                                color: AppTheme.inkSecondaryOf(context),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Icon(Icons.edit_outlined,
                        size: 18, color: AppTheme.muted(context)),
                  ],
                ),
              ),
            )),
        if (spaceAwards.isNotEmpty) ...[
          const SizedBox(height: HubSpacing.sm),
          SectionHeader(
            title: 'Khen thưởng học tập',
            actionLabel: '+ Khen thưởng',
            onAction: () => _showAddScholarshipDialog(context, state),
          ),
          const SizedBox(height: HubSpacing.xs),
          ...spaceAwards.map((award) => Padding(
              padding: const EdgeInsets.only(bottom: HubSpacing.sm),
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                child: Row(
                  children: [
                    const SoftIconBadge(
                      icon: Icons.emoji_events_rounded,
                      color: AppTheme.primaryAmber,
                      size: 46,
                    ),
                    const SizedBox(width: HubSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            award.studentName,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: HubFontSize.small,
                              color: AppTheme.ink(context),
                            ),
                          ),
                          const SizedBox(height: HubSpacing.xxs),
                          Text(
                            '${award.achievement} (${award.schoolYear})',
                            style: TextStyle(
                              fontSize: HubFontSize.caption,
                              color: AppTheme.inkSecondaryOf(context),
                            ),
                          ),
                          const SizedBox(height: HubSpacing.xxs),
                          StatusPill(
                            label:
                                'Thưởng Quỹ Họ: ${state.maskMoney('${formatVndDigits(award.rewardAmount)} đ')}',
                            backgroundColor: AppTheme.tintAmber(context),
                            textColor: AppTheme.onTintAmber(context),
                            fontSize: HubFontSize.caption,
                          ),
                        ],
                      ),
                    ),
                    IconButton(tooltip: 'Xoá khen thưởng', 
                      icon: Icon(Icons.delete_outline_rounded,
                          size: 18, color: AppTheme.muted(context)),
                      onPressed: () async {
                        deleteWithUndo(
                          context,
                          state: state,
                          message: 'Đã xoá khen thưởng.',
                          delete: () => state.removeScholarshipAward(award.id),
                        );
                      },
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
          padding: const EdgeInsets.fromLTRB(HubSpacing.lg, HubSpacing.md, HubSpacing.lg, HubSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const HubSheetHandle(),
              const SizedBox(height: HubSpacing.sm),
              Text(
                '${v.name} (${v.plate})',
                style: TextStyle(
                  fontSize: HubFontSize.heading,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink(ctx),
                ),
              ),
              const SizedBox(height: HubSpacing.xxs),
              Text(
                'Người lái chính: ${v.driver} • ODO: ${formatVndDigits(v.odometerKm)} km',
                style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
              ),
              Divider(height: 24, color: AppTheme.divider(ctx)),
              Text('• Hạn đăng kiểm: ${v.inspectionDue}',
                  style: const TextStyle(fontSize: HubFontSize.small, fontWeight: FontWeight.w600)),
              const SizedBox(height: HubSpacing.xs),
              Text('• Hạn bảo hiểm TNDS: ${v.insuranceDue}',
                  style: const TextStyle(fontSize: HubFontSize.small, fontWeight: FontWeight.w600)),
              if (v.maintenanceNote.isNotEmpty) ...[
                const SizedBox(height: HubSpacing.xs),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(HubSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppTheme.subtleBg(ctx),
                    borderRadius: HubRadius.smAll,
                  ),
                  child: Text(
                    'Nhật ký bảo dưỡng: ${v.maintenanceNote}',
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      color: AppTheme.ink(ctx),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: HubSpacing.md),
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
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.loveRose,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa xe'),
                      onPressed: () async {
                        deleteWithUndo(
                          ctx,
                          state: state,
                          message: 'Đã xoá phương tiện.',
                          delete: () => state.removeVehicle(v.id),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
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
    final targetSpace = existing?.spaceOwner ?? state.activeSpace;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final plateCtrl = TextEditingController(text: existing?.plate ?? '');
    List<String> driverIds = HubMemberPicker.resolveInitialIds(
      state,
      targetSpace,
      legacyName: existing?.driver ?? state.actingDisplayName,
    );
    String driverName = existing?.driver ?? state.actingDisplayName;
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
          showHubSnackBar(pageCtx, 'Vui lòng nhập tên xe và biển số.');
          return false;
        }
        final odo = int.tryParse(
              odoCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
            ) ??
            0;
        final resolvedDriver = driverIds.isNotEmpty
            ? state.resolveMemberName(driverIds.first, driverName)
            : (driverName.trim().isEmpty
                ? state.actingDisplayName
                : driverName.trim());
        if (existing == null) {
          state.addVehicle(VehicleRecord(
            id: 'veh_${DateTime.now().millisecondsSinceEpoch}',
            name: nameCtrl.text.trim(),
            plate: plateCtrl.text.trim(),
            driver: resolvedDriver,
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
            driver: resolvedDriver,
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
              decoration: const InputDecoration(labelText: 'Tên xe'),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: plateCtrl,
              decoration: const InputDecoration(labelText: 'Biển số'),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubMemberPicker(
              state: state,
              space: targetSpace,
              label: 'Người lái chính',
              selectedIds: driverIds,
              fallbackSelectedText: driverName,
              onSelected: (picked) {
                setFormState(() {
                  driverIds = picked.map((c) => c.id).toList();
                  driverName = picked.isEmpty ? '' : picked.first.name;
                });
              },
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: odoCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Số ODO (km)'),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Hạn đăng kiểm, bảo hiểm & Bảo dưỡng',
          children: [
            HubDatePickerField(
              label: 'Hạn đăng kiểm',
              value: inspCtrl.text,
              onChanged: (v) => setFormState(() => inspCtrl.text = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubDatePickerField(
              label: 'Hạn bảo hiểm TNDS',
              value: insCtrl.text,
              onChanged: (v) => setFormState(() => insCtrl.text = v),
            ),
            const SizedBox(height: HubSpacing.sm),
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
        label: const Text('Thêm xe'),
        onPressed: () => _showVehicleEditorDialog(context, state),
      ),
      body: ListView(
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.fabSafe),
        children: [
          const SectionHeader(title: 'Phương Tiện & Bảo Dưỡng'),
          const SizedBox(height: HubSpacing.xxs),
          Text(
            'Hạn đăng kiểm và bảo hiểm sẽ hiện trong Lịch.',
            style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
          ),
          const SizedBox(height: HubSpacing.sm),
          if (spaceVehicles.isEmpty)
            SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
              child: Text(
                'Chưa có phương tiện nào trong không gian này.',
                style: TextStyle(color: AppTheme.muted(context)),
              ),
            ),
          ...spaceVehicles.map((v) => Padding(
                padding: const EdgeInsets.only(bottom: HubSpacing.sm),
                child: SoftSurfaceCard(
                  padding: const EdgeInsets.all(HubSpacing.md),
                  onTap: () => _showVehicleDetailSheet(context, state, v),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SoftIconBadge(
                            icon: Icons.directions_car_rounded,
                            color: AppTheme.accentSky,
                            size: 44,
                          ),
                          const SizedBox(width: HubSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  v.name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: HubFontSize.body,
                                    height: 1.3,
                                    color: AppTheme.ink(context),
                                  ),
                                ),
                                const SizedBox(height: HubSpacing.xxs),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: HubSpacing.xs,
                                        vertical: HubSpacing.xxs,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppTheme.subtleBg(context),
                                        borderRadius: HubRadius.xsAll,
                                      ),
                                      child: Text(
                                        v.plate,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: HubFontSize.caption,
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${v.driver} • ODO ${formatVndDigits(v.odometerKm)} km',
                                      style: TextStyle(
                                        fontSize: HubFontSize.caption,
                                        color: AppTheme.muted(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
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
                                  fontSize: HubFontSize.small,
                                ),
                              ),
                              Text(
                                'Bảo hiểm TNDS: ${v.insuranceDue}',
                                style: const TextStyle(
                                  fontSize: HubFontSize.caption,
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
                            child: Text(v.inspectionBooked ? 'Đã đặt' : 'Đặt lịch'),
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

  // ==================== 5. SHARED NOTES (SPACE ISOLATED + PIN + SENSITIVE LOCK + FULL CRUD) ====================
  Future<void> _handleOpenNote(
    BuildContext context,
    FamilyHubState state,
    SharedNote note,
  ) async {
    if (note.isSensitive) {
      final verified = await verifySensitiveAccess(
        context,
        state,
        title: 'Mở ghi chú nhạy cảm',
        subtitle:
            'Ghi chú "${note.title}" được bảo vệ. Nhập mã PIN bảo mật để xem nội dung:',
      );
      if (!verified || !context.mounted) return;
    }
    _showNoteDetailSheet(context, state, note);
  }

  void _showNoteDetailSheet(
    BuildContext context,
    FamilyHubState state,
    SharedNote note,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(HubSpacing.lg, HubSpacing.md, HubSpacing.lg, HubSpacing.lg),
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
                        fontSize: HubFontSize.title,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sao chép nội dung',
                    icon: const Icon(Icons.copy_rounded, size: 20),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: note.content));
                      if (!ctx.mounted) return;
                      showHubSnackBar(ctx, 'Đã sao chép nội dung ghi chú.');
                    },
                  ),
                  IconButton(tooltip: 'Ghim hoặc bỏ ghim', 
                    icon: Icon(
                      note.pinned
                          ? Icons.push_pin_rounded
                          : Icons.push_pin_outlined,
                      color: note.pinned
                          ? AppTheme.accentViolet
                          : AppTheme.inkMuted,
                    ),
                    onPressed: () {
                      state.togglePinNote(note.id);
                      Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${note.updatedBy} • ${note.spaceOwner == "PERSONAL" ? "Riêng tư Cá nhân" : "Dùng chung Gia đình"}',
                    style:
                        const TextStyle(fontSize: HubFontSize.caption, color: AppTheme.inkMuted),
                  ),
                  if (note.isSensitive)
                    StatusPill(
                      label: 'Đã mở khóa',
                      icon: Icons.lock_open_rounded,
                      backgroundColor: HubColors.accent(context, HubColors.accent(context, AppTheme.accentIndigo).onTint).tint,
                      textColor: HubColors.accent(context, AppTheme.accentIndigo).onTint,
                      fontSize: HubFontSize.caption,
                    ),
                ],
              ),
              const Divider(height: 22, color: AppTheme.borderNeutral),
              SelectableText(
                note.content,
                style: const TextStyle(fontSize: HubFontSize.small, height: 1.55),
              ),
              const SizedBox(height: HubSpacing.md),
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
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.loveRose,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa'),
                      onPressed: () async {
                        deleteWithUndo(
                          ctx,
                          state: state,
                          message: 'Đã xoá ghi chú.',
                          delete: () => state.removeSharedNote(note.id),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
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
    bool isSensitive = existing?.isSensitive ?? false;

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
          showHubSnackBar(pageCtx, 'Vui lòng nhập đầy đủ tiêu đề và nội dung.');
          return false;
        }
        if (existing == null) {
          state.addSharedNote(
            titleCtrl.text,
            bodyCtrl.text,
            spaceOwner: spaceOwner,
            isSensitive: isSensitive,
          );
        } else {
          state.updateSharedNote(existing.copyWith(
            title: titleCtrl.text.trim(),
            content: bodyCtrl.text.trim(),
            spaceOwner: spaceOwner,
            isSensitive: isSensitive,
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
              decoration: const InputDecoration(labelText: 'Tiêu đề'),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubChoiceChips<String>(
              label: 'Không gian lưu trữ',
              value: spaceOwner,
              options: const [
                HubSelectOption(
                  value: 'FAMILY',
                  label: 'Dùng chung Gia đình',
                  icon: Icons.home_rounded,
                  color: AppTheme.primaryEmerald,
                ),
                HubSelectOption(
                  value: 'PERSONAL',
                  label: 'Riêng tư Cá nhân',
                  icon: Icons.person_rounded,
                  color: AppTheme.accentIndigo,
                ),
              ],
              onChanged: (v) => setFormState(() => spaceOwner = v),
            ),
            const SizedBox(height: HubSpacing.xs),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              secondary: SoftIconBadge(
                icon: isSensitive
                    ? Icons.lock_rounded
                    : Icons.lock_open_rounded,
                color: isSensitive
                    ? AppTheme.accentIndigo
                    : AppTheme.muted(pageCtx),
                size: 38,
              ),
              title: const Text(
                'Ghi chú nhạy cảm',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
              ),
              subtitle: const Text(
                'Che nội dung ngoài danh sách và yêu cầu PIN / Sinh trắc học khi mở (mật khẩu WiFi, mã khóa cửa, số thẻ...).',
                style: TextStyle(fontSize: HubFontSize.caption),
              ),
              value: isSensitive,
              onChanged: (v) => setFormState(() => isSensitive = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Nội dung ghi chú',
          children: [
            TextField(
              controller: bodyCtrl,
              minLines: 8,
              maxLines: 18,
              decoration: const InputDecoration(
                hintText:
                    'Viết nội dung ghi chú, mật khẩu WiFi, mã khóa cửa, dặn dò hằng ngày...',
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
        label: const Text('Thêm ghi chú'),
        onPressed: () => _showNoteEditorDialog(context, state),
      ),
      body: ListView(
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.fabSafe),
        children: [
          SectionHeader(
            title: state.activeSpace == AppSpace.personal
                ? 'Ghi Chú Riêng Tư (Cá Nhân)'
                : 'Ghi Chú Dùng Chung (Gia Đình)',
          ),
          const SizedBox(height: HubSpacing.sm),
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
                  padding: const EdgeInsets.only(bottom: HubSpacing.sm),
                  child: SoftSurfaceCard(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    onTap: () => _handleOpenNote(context, state, note),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (note.pinned) ...[
                              const Padding(
                                padding: EdgeInsets.only(top: 2, right: HubSpacing.xs),
                                child: Icon(Icons.push_pin_rounded,
                                    size: 16, color: AppTheme.accentViolet),
                              ),
                            ],
                            Expanded(
                              child: Text(
                                note.title,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: HubFontSize.body,
                                  height: 1.3,
                                  color: AppTheme.ink(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: HubSpacing.xs),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            StatusPill(
                              label: note.updatedBy,
                              backgroundColor: AppTheme.subtleBg(context),
                              textColor: AppTheme.muted(context),
                              fontSize: HubFontSize.caption,
                            ),
                            if (note.isSensitive)
                              StatusPill(
                                label: 'Nhạy cảm',
                                icon: Icons.lock_rounded,
                                backgroundColor: HubColors.accent(context, HubColors.accent(context, AppTheme.accentIndigo).onTint).tint,
                                textColor: HubColors.accent(context, AppTheme.accentIndigo).onTint,
                                fontSize: HubFontSize.caption,
                              ),
                          ],
                        ),
                        const Divider(height: 18, color: AppTheme.borderNeutral),
                        if (note.isSensitive)
                          Row(
                            children: [
                              const Icon(Icons.visibility_off_rounded,
                                  size: 16, color: AppTheme.accentIndigo),
                              const SizedBox(width: HubSpacing.xs),
                              Expanded(
                                child: Text(
                                  '•••••••• • Chạm để mở',
                                  style: TextStyle(
                                    fontSize: HubFontSize.small,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.accentIndigo,
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          Text(
                            note.content,
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              height: 1.55,
                              color: AppTheme.inkSecondaryOf(context),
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
          showHubSnackBar(pageCtx, 'Vui lòng nhập món ăn cho ngày này.');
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
      padding: hubPagePadding(context, top: 8, bottom: 28),
      children: [
        const SectionHeader(title: 'Thực đơn tuần (chạm để sửa món)'),
        const SizedBox(height: HubSpacing.sm),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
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
                          fontWeight: FontWeight.w700,
                          fontSize: HubFontSize.caption,
                          color: AppTheme.accentTeal,
                        ),
                      ),
                    ),
                    title: Text(
                      entry.key,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: HubFontSize.small,
                      ),
                    ),
                    subtitle: Text(
                      entry.value,
                      style: const TextStyle(fontSize: HubFontSize.caption),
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

}
