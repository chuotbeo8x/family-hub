import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_ledger_layout.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../finances/presentation/finances_screen.dart';
import '../../hub/presentation/clan_pdf_export_page.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../vault/presentation/vault_screen.dart';
import 'heritage_module_view.dart';
import 'tasks_plans_views.dart';
import '../../care/presentation/health_screens.dart';
import '../../kitchen/presentation/kitchen_screens.dart';
import '../../scholarship/presentation/scholarship_screens.dart';
import '../../education/presentation/education_screens.dart';
import '../../vehicles/presentation/vehicle_screens.dart';
import '../../appliances/presentation/appliance_screens.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/utils/hub_clock.dart';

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
  String? _selectedModuleId;
  AppSpace? _lastSpace;

  String _shortMoney(int amount) => formatVndShort(amount, context.l10n);

  String _notebookTitle(AppSpace space) => switch (space) {
        AppSpace.personal => context.l10n.notebookPersonalTitle,
        AppSpace.family => context.l10n.notebookFamilyTitle,
        AppSpace.clan => context.l10n.notebookClanTitle,
      };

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
                // Up to 3 tabs fill the width; more scroll.
                isScrollable: group.children.length > 3,
                tabAlignment:
                    group.children.length > 3 ? TabAlignment.start : TabAlignment.fill,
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

  void _pushWebVaultPage(BuildContext context, FamilyHubState state, AppSpace space) {
    Navigator.of(context).push(
      HubPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(
              space == AppSpace.clan ? context.l10n.notebookClanRecords : context.l10n.vaultSafeTitle,
            ),
            actions: [_spacePill(state)],
          ),
          body: const VaultScreen(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final space = state.activeSpace;
    if (_lastSpace != space) {
      _lastSpace = space;
      _selectedModuleId = null;
    }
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
    final now = hubNow();
    final pendingTasks = spaceTasks.where((t) => !t.isCompletedAt(now)).length;
    final spacePlans = state.plansForSpace(space);

    final spaceMeds = state.dosesToday(space: space);
    final takenMeds = spaceMeds.where((m) => state.isDoseTakenOn(m, now)).length;
    final spaceVaccines = state.vaccinesForSpace(space);
    final pendingVaccines = spaceVaccines.where((v) => !v.completed).length;
    final spaceExams = state.examsForSpace(space);

    final allowVaultOnPlatform = PlatformCapabilities.canAccessVault;
    final spaceVaultDocs = allowVaultOnPlatform
        ? state.vaultDocsForSpace(space)
        : const <VaultDocument>[];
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
        label: space == AppSpace.clan ? context.l10n.notebookModuleFundFinance : context.l10n.notebookModuleFinance,
        icon: Icons.account_balance_wallet_rounded,
      ),
      if (state.isModuleEnabled(OptionalModule.loans, space))
        _SubModuleEntry(
          id: 'loans',
          label: context.l10n.notebookModuleLoans,
          icon: Icons.credit_card_rounded,
        ),
    ];
    groups.add(_GroupModuleCardData(
      title: financeChildren.length == 1
          ? (space == AppSpace.clan ? context.l10n.clanFundModuleName : context.l10n.notebookModuleFinance)
          : context.l10n.notebookGroupFinance,
      primaryMetric: space == AppSpace.personal
          ? context.l10n.notebookSpentShort(state.maskMoney(_shortMoney(spaceExpenseTotal)))
          : context.l10n.notebookBalanceShort(state.maskMoney(_shortMoney(spaceBalance))),
      secondaryMetric: financeChildren.length > 1 && spaceLoans.isNotEmpty
          ? context.l10n.notebookTxWithDebt(spaceExpenses.length, state.maskMoney(_shortMoney(totalDebt)))
          : (unpaidBills > 0
              ? context.l10n.notebookUnpaidBills(unpaidBills)
              : context.l10n.notebookTxRecorded(spaceExpenses.length)),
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
              ? context.l10n.notebookModuleChores
              : (space == AppSpace.clan ? context.l10n.notebookModuleClanTasks : context.l10n.applianceCareTask),
          icon: Icons.task_alt_rounded,
        ),
      if (state.isModuleEnabled(OptionalModule.plans, space))
        _SubModuleEntry(
          id: 'plans',
          label: context.l10n.notebookPlan,
          icon: Icons.flag_rounded,
        ),
    ];
    if (workChildren.isNotEmpty) {
      final single = workChildren.length == 1 ? workChildren.first : null;
      groups.add(_GroupModuleCardData(
        title: single != null ? single.label : context.l10n.notebookGroupWork,
        primaryMetric: single?.id == 'plans'
            ? context.l10n.notebookPlanCount(spacePlans.length)
            : context.l10n.notebookPendingTaskCount(pendingTasks),
        secondaryMetric: workChildren.length > 1
            ? context.l10n.notebookPlanCount(spacePlans.length)
            : (single?.id == 'plans'
                ? context.l10n.notebookPlansHint
                : context.l10n.todayCountTasks(spaceTasks.length)),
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
        _SubModuleEntry(
          id: 'health',
          label: context.l10n.notebookModuleHealth,
          icon: Icons.medical_services_rounded,
        ),
      if (state.isModuleEnabled(OptionalModule.mealPlan, space))
        _SubModuleEntry(
          id: 'meals',
          label: context.l10n.kitchenMenu,
          icon: Icons.restaurant_menu_rounded,
        ),
      if (state.isModuleEnabled(OptionalModule.shopping, space))
        _SubModuleEntry(
          id: 'shopping',
          label: context.l10n.kitchenShopping,
          icon: Icons.shopping_cart_rounded,
        ),
      if (state.isModuleEnabled(OptionalModule.education, space))
        _SubModuleEntry(
          id: 'education',
          label: context.l10n.memberProfileStudy,
          icon: Icons.school_rounded,
        ),
    ];
    if (lifeChildren.isNotEmpty) {
      final single = lifeChildren.length == 1 ? lifeChildren.first : null;
      groups.add(_GroupModuleCardData(
        title: single != null ? single.label : context.l10n.notebookGroupLife,
        primaryMetric: state.isModuleEnabled(OptionalModule.health, space)
            ? context.l10n.notebookMedsTaken(takenMeds, spaceMeds.length)
            : (state.isModuleEnabled(OptionalModule.education, space)
                ? context.l10n.notebookExamCount(spaceExams.length)
                : context.l10n.todayWeeklyMenu),
        secondaryMetric: lifeChildren.length > 1
            ? '${context.l10n.healthShotCount(spaceVaccines.length)} • ${context.l10n.notebookExamScheduleCount(spaceExams.length)}'
            : (single?.id == 'health'
                ? context.l10n.healthShotCount(spaceVaccines.length)
                : (single?.id == 'meals'
                    ? (state.tonightDinner.isEmpty ? context.l10n.kitchenNoDinner : state.tonightDinner)
                    : context.l10n.notebookExamsHint)),
        icon: single?.icon ?? Icons.favorite_rounded,
        color: AppTheme.loveRose,
        hasAlert: state.isModuleEnabled(OptionalModule.health, space) &&
            (pendingVaccines > 0 ||
                takenMeds < spaceMeds.length ||
                state.lowMedicines(null, space).isNotEmpty ||
                (space == AppSpace.family && state.vitalAlerts().isNotEmpty)),
        children: lifeChildren,
      ));
    }

    // 4. TÀI SẢN & GIẤY TỜ (Két giấy tờ + Phương tiện)
    final assetChildren = <_SubModuleEntry>[
      if (allowVaultOnPlatform)
        _SubModuleEntry(
          id: 'vault',
          label: space == AppSpace.clan ? context.l10n.notebookClanRecords : context.l10n.vaultSafeTitle,
          icon: Icons.shield_rounded,
        ),
      if (state.isModuleEnabled(OptionalModule.vehicles, space))
        _SubModuleEntry(
          id: 'vehicles',
          label: context.l10n.notebookModuleVehicles,
          icon: Icons.directions_car_rounded,
        ),
      if (state.isModuleEnabled(OptionalModule.appliances, space))
        _SubModuleEntry(
          id: 'appliances',
          label: context.l10n.notebookModuleAppliances,
          icon: Icons.kitchen_rounded,
        ),
    ];
    if (assetChildren.isNotEmpty) {
      final hasVehicles =
          state.isModuleEnabled(OptionalModule.vehicles, space);
      final hasAppliances =
          state.isModuleEnabled(OptionalModule.appliances, space);
      final singleAsset =
          assetChildren.length == 1 ? assetChildren.first : null;
      groups.add(_GroupModuleCardData(
        title: !allowVaultOnPlatform
            ? (singleAsset != null ? singleAsset.label : context.l10n.notebookGroupAssetsDevices)
            : (assetChildren.length == 1
                ? (space == AppSpace.clan ? context.l10n.notebookClanRecords : context.l10n.vaultSafeTitle)
                : context.l10n.notebookGroupAssetsDocs),
        primaryMetric: allowVaultOnPlatform
            ? context.l10n.notebookVaultDocCount(spaceVaultDocs.length)
            : (hasVehicles
                ? context.l10n.notebookVehicleCount(spaceVehicles.length)
                : context.l10n.notebookDeviceCount(state.appliances.length)),
        secondaryMetric: allowVaultOnPlatform
            ? (assetChildren.length > 1
                ? context.l10n.notebookVehicleCount(spaceVehicles.length)
                : context.l10n.notebookVaultHint)
            : (hasVehicles && hasAppliances
                ? context.l10n.notebookApplianceCount(state.appliances.length)
                : (hasVehicles
                    ? context.l10n.notebookVehiclesHint
                    : context.l10n.notebookAppliancesHint)),
        icon: allowVaultOnPlatform
            ? Icons.shield_rounded
            : (singleAsset?.icon ?? Icons.directions_car_rounded),
        color: AppTheme.royalIndigo,
        hasAlert: (allowVaultOnPlatform &&
                state.expiringDocs().any((e) =>
                    e.daysLeft <= 30 &&
                    ownerCodeToSpace(e.doc.spaceOwner) == space)) ||
            (hasVehicles &&
                state.servicesDue.any((d) => d.vehicle.spaceOwner == space)),
        children: assetChildren,
      ));
    }

    // 5. NẾP NHÀ & GHI CHÉP (Nếp Nhà + Ghi chú nhanh)
    final knowledgeChildren = <_SubModuleEntry>[
      if (state.isModuleEnabled(OptionalModule.heritage, space))
        _SubModuleEntry(
          id: 'heritage',
          label: context.l10n.notebookModuleHeritage,
          icon: Icons.auto_stories_rounded,
        ),
      if (state.isModuleEnabled(OptionalModule.notes, space))
        _SubModuleEntry(
          id: 'notes',
          label: context.l10n.notebookModuleQuickNotes,
          icon: Icons.sticky_note_2_rounded,
        ),
    ];
    if (knowledgeChildren.isNotEmpty) {
      final single =
          knowledgeChildren.length == 1 ? knowledgeChildren.first : null;
      groups.add(_GroupModuleCardData(
        title: single != null ? single.label : context.l10n.notebookGroupKnowledge,
        primaryMetric: single?.id == 'notes'
            ? context.l10n.settingsNotesCount(spaceNotes.length)
            : context.l10n.notebookArticleCount(spaceHeritage.length),
        secondaryMetric: knowledgeChildren.length > 1
            ? '${context.l10n.notebookHeritageShort} • ${context.l10n.settingsNotesCount(spaceNotes.length)}'
            : (single?.id == 'heritage'
                ? context.l10n.notebookHeritageHint
                : (pinnedNotes > 0
                    ? context.l10n.notebookPinnedNotes(pinnedNotes)
                    : context.l10n.notebookNotesHint)),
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
        _SubModuleEntry(
          id: 'scholarship',
          label: context.l10n.scholarModuleName,
          icon: Icons.emoji_events_rounded,
        ),
      if (state.isModuleEnabled(OptionalModule.genealogyBook, space))
        _SubModuleEntry(
          id: 'genealogy_book',
          label: context.l10n.notebookModuleExportPdf,
          icon: Icons.picture_as_pdf_rounded,
        ),
    ];
    if (clanChildren.isNotEmpty) {
      final single = clanChildren.length == 1 ? clanChildren.first : null;
      groups.add(_GroupModuleCardData(
        title: single != null ? single.label : context.l10n.notebookGroupRoots,
        primaryMetric: single?.id == 'genealogy_book'
            ? context.l10n.hubProfileCount(state.genealogy.members.length)
            : _shortMoney(totalAwardsVnd),
        secondaryMetric: clanChildren.length > 1
            ? context.l10n.notebookAwardCount(spaceAwards.length)
            : (single?.id == 'genealogy_book'
                ? context.l10n.notebookExportBookHint
                : context.l10n.notebookHonourCount(spaceAwards.length)),
        icon: single?.icon ?? Icons.emoji_events_rounded,
        color: AppTheme.primaryAmberDark,
        hasAlert: state.canReviewScholarship &&
            state.isModuleEnabled(OptionalModule.scholarship, space) &&
            state.pendingScholarships.isNotEmpty,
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

    // Tiles with something to handle (red dot) come first; otherwise the
    // usual order is kept.
    final ordered = [
      ...groups.where((g) => g.hasAlert),
      ...groups.where((g) => !g.hasAlert),
    ];
    groups
      ..clear()
      ..addAll(ordered);

    // Opened from a notification: jump straight to the requested module.
    String? pendingToProcess = state.consumeNotebookModule();

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        final isWide = availableWidth >= HubBreakpoints.expanded;

        if (pendingToProcess != null) {
          final pendingModule = pendingToProcess!;
          pendingToProcess = null;
          if (isWide) {
            if (pendingModule == 'vault' && !allowVaultOnPlatform) {
              _selectedModuleId = 'vault';
            } else if (groups.any((g) => g.children.any((c) => c.id == pendingModule))) {
              _selectedModuleId = pendingModule;
            }
          } else {
            if (pendingModule == 'vault' && !allowVaultOnPlatform) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _pushWebVaultPage(context, state, space);
                }
              });
            } else {
              final target = groups
                  .where((g) => g.children.any((c) => c.id == pendingModule))
                  .firstOrNull;
              if (target != null) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    _openGroupPage(
                      context,
                      state,
                      target,
                      initialModuleId: pendingModule,
                    );
                  }
                });
              }
            }
          }
        }

        final bool selectedIsWebVault =
            !allowVaultOnPlatform && _selectedModuleId == 'vault';
        _GroupModuleCardData? selectedGroup;
        _SubModuleEntry? selectedChild;
        if (!selectedIsWebVault && groups.isNotEmpty) {
          selectedGroup = groups
                  .where((g) => g.children.any((c) => c.id == _selectedModuleId))
                  .firstOrNull ??
              groups.first;
          selectedChild = selectedGroup.children
                  .where((c) => c.id == _selectedModuleId)
                  .firstOrNull ??
              selectedGroup.children.first;
        }

        Widget buildDetailPane(BuildContext detailCtx) {
          if (selectedIsWebVault) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(
                      HubSpacing.lg, HubSpacing.md, HubSpacing.lg, HubSpacing.sm),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: AppTheme.divider(detailCtx)),
                    ),
                  ),
                  child: Row(
                    children: [
                      const SoftIconBadge(
                        icon: Icons.shield_outlined,
                        color: AppTheme.royalIndigo,
                        size: 36,
                      ),
                      const SizedBox(width: HubSpacing.sm),
                      Expanded(
                        child: Text(
                          space == AppSpace.clan ? context.l10n.notebookClanRecords : context.l10n.vaultSafeTitle,
                          style: HubText.heading(detailCtx),
                        ),
                      ),
                      _spacePill(state),
                    ],
                  ),
                ),
                const Expanded(child: VaultScreen()),
              ],
            );
          }

          if (selectedGroup == null || selectedChild == null) {
            return const SizedBox.shrink();
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(
                    HubSpacing.lg, HubSpacing.md, HubSpacing.lg, HubSpacing.sm),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: AppTheme.divider(detailCtx)),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SoftIconBadge(
                          icon: selectedGroup.icon,
                          color: selectedGroup.color,
                          size: 36,
                        ),
                        const SizedBox(width: HubSpacing.sm),
                        Expanded(
                          child: Text(
                            selectedGroup.title,
                            style: HubText.heading(detailCtx),
                          ),
                        ),
                        _spacePill(state),
                      ],
                    ),
                    if (selectedGroup.children.length > 1) ...[
                      const SizedBox(height: HubSpacing.sm),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final child in selectedGroup.children)
                              Padding(
                                padding: const EdgeInsets.only(right: HubSpacing.xs),
                                child: ChoiceChip(
                                  avatar: Icon(child.icon, size: 16),
                                  label: Text(child.label),
                                  selected: child.id == selectedChild.id,
                                  onSelected: (_) {
                                    HubHaptics.selection();
                                    setState(() => _selectedModuleId = child.id);
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: KeyedSubtree(
                  key: ValueKey('${space.name}_${selectedChild.id}'),
                  child: _buildSelectedModuleBody(
                    detailCtx,
                    state,
                    selectedChild.id,
                    embedded: true,
                  ),
                ),
              ),
            ],
          );
        }

        return HubListDetail(
          listBuilder: (listCtx, isSplit) {
            if (!isSplit) {
              return ListView(
                controller: widget.scrollController,
                physics: AppTheme.scrollPhysics,
                padding: hubPagePadding(
                  listCtx,
                  top: 8,
                  bottom: 28,
                  availableWidth: HubLayoutScope.availableWidthOf(listCtx),
                ),
                children: [
                  // 1. Clean Space Notebook Header (NO redundant Tuỳ chỉnh button)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _notebookTitle(space),
                        style: TextStyle(
                          fontSize: HubFontSize.heading,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                          color: AppTheme.ink(listCtx),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.xxs),
                      Text(
                        state.spaceTitleFor(space),
                        style: TextStyle(
                          fontSize: HubFontSize.small,
                          color: AppTheme.muted(listCtx),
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
                            label: space == AppSpace.personal ? context.l10n.notebookSpentThisMonth : context.l10n.notebookFundBalance,
                            value: space == AppSpace.personal
                                ? _shortMoney(spaceExpenseTotal)
                                : _shortMoney(spaceBalance),
                          ),
                          _summaryDivider(),
                          _summaryKpi(
                            label: context.l10n.notebookPendingTasks,
                            value: context.l10n.todayCountTasks(pendingTasks),
                          ),
                          _summaryDivider(),
                          _summaryKpi(
                            label: context.l10n.notebookTotalItems,
                            value: context.l10n.calendarItemCount(totalManagedItems),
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
                          92 + 108 * MediaQuery.textScalerOf(listCtx).scale(16) / 16,
                    ),
                    itemBuilder: (ctx, idx) {
                      final group = groups[idx];
                      return SoftSurfaceCard(
                        padding: const EdgeInsets.all(HubSpacing.md),
                        onTap: () => _openGroupPage(listCtx, state, group),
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
                            // Text sits right under the icon (no gap in the middle of
                            // the card); spare height stays at the bottom.
                            const SizedBox(height: HubSpacing.sm),
                            Text(
                              group.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: HubFontSize.body,
                                fontWeight: FontWeight.w700,
                                height: 1.25,
                                color: AppTheme.ink(listCtx),
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: HubSpacing.xxs),
                            Text(
                              group.primaryMetric,
                              style: TextStyle(
                                fontSize: HubFontSize.small,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.accentText(listCtx, group.color),
                              ),
                            ),
                            const SizedBox(height: HubSpacing.xxs),
                            Text(
                              group.secondaryMetric,
                              style: TextStyle(
                                fontSize: HubFontSize.caption,
                                height: 1.3,
                                color: AppTheme.muted(listCtx),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  if (!allowVaultOnPlatform) ...[
                    const SizedBox(height: HubSpacing.md),
                    SoftSurfaceCard(
                      padding: const EdgeInsets.all(HubSpacing.md),
                      onTap: () => _pushWebVaultPage(listCtx, state, space),
                      child: Row(
                        children: [
                          const SoftIconBadge(
                            icon: Icons.shield_outlined,
                            color: AppTheme.royalIndigo,
                            size: 42,
                          ),
                          const SizedBox(width: HubSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  space == AppSpace.clan ? context.l10n.notebookClanRecords : context.l10n.vaultSafeTitle,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: HubFontSize.small,
                                    color: AppTheme.ink(listCtx),
                                  ),
                                ),
                                const SizedBox(height: HubSpacing.xxs),
                                Text(
                                  PlatformCapabilities.vaultWebOnlyMessage,
                                  style: TextStyle(
                                    fontSize: HubFontSize.caption,
                                    color: AppTheme.muted(listCtx),
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              );
            }

            return ListView(
              controller: widget.scrollController,
              physics: AppTheme.scrollPhysics,
              padding: const EdgeInsets.fromLTRB(
                HubSpacing.md,
                HubSpacing.md,
                HubSpacing.md,
                HubSpacing.lg,
              ),
              children: [
                Text(
                  _notebookTitle(space),
                  style: TextStyle(
                    fontSize: HubFontSize.heading,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: AppTheme.ink(listCtx),
                  ),
                ),
                const SizedBox(height: HubSpacing.xxs),
                Text(
                  state.spaceTitleFor(space),
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    color: AppTheme.muted(listCtx),
                  ),
                ),
                const SizedBox(height: HubSpacing.sm),
                RepaintBoundary(
                  child: Container(
                    padding: const EdgeInsets.all(HubSpacing.sm),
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
                        _compactSummaryKpi(
                          label: space == AppSpace.personal ? context.l10n.notebookSpentThisMonth : context.l10n.notebookFundBalance,
                          value: space == AppSpace.personal
                              ? _shortMoney(spaceExpenseTotal)
                              : _shortMoney(spaceBalance),
                        ),
                        _compactSummaryDivider(),
                        _compactSummaryKpi(
                          label: context.l10n.notebookPendingTasks,
                          value: context.l10n.todayCountTasks(pendingTasks),
                        ),
                        _compactSummaryDivider(),
                        _compactSummaryKpi(
                          label: context.l10n.notebookTotalItems,
                          value: context.l10n.calendarItemCount(totalManagedItems),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: HubSpacing.md),
                for (final group in groups) ...[
                  Builder(builder: (itemCtx) {
                    final isSelected =
                        !selectedIsWebVault && selectedGroup == group;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: HubSpacing.xs),
                      child: HubClickable(
                        borderRadius: HubRadius.mdAll,
                        semanticLabel:
                            '${group.title}. ${group.primaryMetric}. ${group.secondaryMetric}',
                        onTap: () {
                          HubHaptics.selection();
                          setState(() => _selectedModuleId = group.children.first.id);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(HubSpacing.sm),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppTheme.tintSurface(itemCtx, group.color)
                                : AppTheme.cardColor(itemCtx),
                            borderRadius: HubRadius.mdAll,
                            border: Border.all(
                              color: isSelected
                                  ? group.color.withValues(alpha: 0.75)
                                  : AppTheme.border(itemCtx),
                              width: isSelected ? 1.5 : 1,
                            ),
                            boxShadow: isSelected
                                ? HubElevation.flat
                                : HubElevation.cardOf(itemCtx),
                          ),
                          child: Row(
                            children: [
                              SoftIconBadge(
                                icon: group.icon,
                                color: group.color,
                                size: 40,
                              ),
                              const SizedBox(width: HubSpacing.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      group.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: HubFontSize.body,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.ink(itemCtx),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      group.primaryMetric,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: HubFontSize.small,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.accentText(itemCtx, group.color),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      group.secondaryMetric,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: HubFontSize.caption,
                                        height: 1.3,
                                        color: AppTheme.muted(itemCtx),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: HubSpacing.xs),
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
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: isSelected
                                      ? AppTheme.accentText(itemCtx, group.color)
                                      : AppTheme.muted(itemCtx),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ],
                if (!allowVaultOnPlatform) ...[
                  const SizedBox(height: HubSpacing.xs),
                  HubClickable(
                    borderRadius: HubRadius.mdAll,
                    onTap: () {
                      HubHaptics.selection();
                      setState(() => _selectedModuleId = 'vault');
                    },
                    child: Container(
                      padding: const EdgeInsets.all(HubSpacing.sm),
                      decoration: BoxDecoration(
                        color: selectedIsWebVault
                            ? AppTheme.tintSurface(listCtx, AppTheme.royalIndigo)
                            : AppTheme.cardColor(listCtx),
                        borderRadius: HubRadius.mdAll,
                        border: Border.all(
                          color: selectedIsWebVault
                              ? AppTheme.royalIndigo.withValues(alpha: 0.75)
                              : AppTheme.border(listCtx),
                          width: selectedIsWebVault ? 1.5 : 1,
                        ),
                        boxShadow: selectedIsWebVault
                            ? HubElevation.flat
                            : HubElevation.cardOf(listCtx),
                      ),
                      child: Row(
                        children: [
                          const SoftIconBadge(
                            icon: Icons.shield_outlined,
                            color: AppTheme.royalIndigo,
                            size: 40,
                          ),
                          const SizedBox(width: HubSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  space == AppSpace.clan ? context.l10n.notebookClanRecords : context.l10n.vaultSafeTitle,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: HubFontSize.small,
                                    color: AppTheme.ink(listCtx),
                                  ),
                                ),
                                const SizedBox(height: HubSpacing.xxs),
                                Text(
                                  PlatformCapabilities.vaultWebOnlyMessage,
                                  style: TextStyle(
                                    fontSize: HubFontSize.caption,
                                    color: AppTheme.muted(listCtx),
                                    height: 1.4,
                                  ),
                                ),
                              ],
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
          detailPane: Builder(builder: buildDetailPane),
        );
      },
    );
  }

  Widget _compactSummaryKpi({required String label, required String value}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: HubFontSize.caption,
              color: Colors.white.withValues(alpha: 0.8),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: HubSpacing.xxs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontSize: HubFontSize.body,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _compactSummaryDivider() {
    return Container(
      width: 1,
      height: 32,
      margin: const EdgeInsets.symmetric(horizontal: HubSpacing.xs),
      color: Colors.white.withValues(alpha: 0.25),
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
    String moduleId, {
    bool embedded = false,
  }) {
    switch (moduleId) {
      case 'finance':
        return FinancesScreen(isSeniorMode: false, embedded: embedded);
      case 'vault':
        return VaultScreen(embedded: embedded);
      case 'tasks':
        return TasksModuleView(state: state, embedded: embedded);
      case 'plans':
        return PlansModuleView(state: state, embedded: embedded);
      case 'heritage':
        return HeritageModuleView(state: state, embedded: embedded);
      case 'loans':
        return _LoansModuleView(state: state, embedded: embedded);
      case 'health':
        return HealthView(embedded: embedded);
      case 'education':
        return EducationView(embedded: embedded);
      case 'vehicles':
        return VehiclesView(embedded: embedded);
      case 'notes':
        return NotesModuleView(state: state, embedded: embedded);
      case 'meals':
        return _buildMealsView(context, state, embedded: embedded);
      case 'shopping':
        return ShoppingListView(embedded: embedded);
      case 'scholarship':
        return ScholarshipView(embedded: embedded);
      case 'appliances':
        return AppliancesView(embedded: embedded);
      case 'genealogy_book':
        return _buildGenealogyBookView(context, state);
      default:
        return FinancesScreen(isSeniorMode: false, embedded: embedded);
    }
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
                '${state.clanHeadDisplayName.isEmpty ? '' : '${context.l10n.commonClanHeadLine(state.clanHeadDisplayName)}\n'}${context.l10n.clanPdfHometown(clanCfg.clanHometown)}',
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
                    label: context.l10n.commonPeopleCount(members.length),
                    backgroundColor: HubColors.success(context).tint,
                    textColor: HubColors.success(context).onTint,
                  ),
                  StatusPill(
                    label: context.l10n.todayCountAnniversaries(deceased.length),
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
                  label: Text(context.l10n.notebookPrintTreeBook),
                  onPressed: () => openClanPdfExportPage(context, state),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.sm),
        SectionHeader(title: context.l10n.notebookTreeMembersList),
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
                    '${context.l10n.commonGeneration(members[i].generation)} • ${members[i].relation} (${members[i].branch})'
                    '${!members[i].isAlive && members[i].deathAnniversaryLunar != null ? ' • ${context.l10n.commonAnniversaryShort(members[i].deathAnniversaryLunar!)}' : ''}',
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ==================== 6. WEEKLY MEALS (TAP ANY DAY TO EDIT) ====================
  Widget _buildMealsView(BuildContext context, FamilyHubState state, {bool embedded = false}) =>
      MealPlanView(embedded: embedded);
}

// ==================== 1. LOANS (FULL CRUD + DETAIL + SPLIT) ====================
class _LoansModuleView extends StatefulWidget {
  final FamilyHubState state;
  final bool embedded;

  const _LoansModuleView({
    required this.state,
    this.embedded = false,
  });

  @override
  State<_LoansModuleView> createState() => _LoansModuleViewState();
}

class _LoansModuleViewState extends State<_LoansModuleView> {
  String? _selectedLoanId;
  String _loanFilter = 'ALL';
  String _loanQuery = '';
  final FocusNode _loanPanelFocus = FocusNode(skipTraversal: true);

  @override
  void dispose() {
    _loanPanelFocus.dispose();
    super.dispose();
  }

  /// Máy tính (từ 840px): thanh trên cùng, danh sách ở giữa, khung phải
  /// tổng quan / chi tiết (X hoặc Esc để đóng).
  Widget _buildDesktopLoans(
    BuildContext context,
    FamilyHubState state,
    double availableWidth,
  ) {
    final loans = state.loansForSpace();
    final totals = state.loanTotals(space: state.activeSpace);
    final canAdd = state.activeSpace != AppSpace.clan &&
        state.canEditFinance(state.activeSpace);
    final showPanel = HubLedgerLayout.showsPanel(availableWidth);
    final danger = HubColors.danger(context).fg;
    final emerald = AppTheme.onTintEmerald(context);
    final q = normalizeVietnamese(_loanQuery);
    bool matches(LoanRecord l) =>
        q.isEmpty || normalizeVietnamese('${l.title} ${l.lender} ${l.note}').contains(q);
    final owe = loans.where((l) => !l.isLend && !l.isSettled && matches(l)).toList();
    final owed = loans.where((l) => l.isLend && !l.isSettled && matches(l)).toList();
    final done = loans.where((l) => l.isSettled && matches(l)).toList();
    final selected =
        showPanel ? loans.where((l) => l.id == _selectedLoanId).firstOrNull : null;
    final dueLoans = loans.where((l) => !l.isSettled && l.monthlyPayment > 0).toList()
      ..sort((a, b) => a.dueDay.compareTo(b.dueDay));
    void closeDetail() => setState(() => _selectedLoanId = null);
    // Chi tiết luôn mở thành hộp giữa màn (cùng kiểu với các mục khác).
    // Khung phải hẹp (320-360px) không đủ chỗ cho số tiền dài.
    void open(LoanRecord loan) => _showLoanDetailSheet(context, state, loan);

    Widget row(LoanRecord loan) {
      final orig = loan.originalAmount > 0 ? loan.originalAmount : loan.remainingAmount;
      final pct = orig <= 0 ? 0 : (((orig - loan.remainingAmount) / orig) * 100).round();
      return HubListRow(
        icon: loan.isLend ? Icons.call_received_rounded : Icons.account_balance_outlined,
        iconColor: AppTheme.accentIndigo,
        title: loan.title,
        highlight: selected?.id == loan.id
            ? HubColors.accent(context, AppTheme.accentIndigo)
            : null,
        subtitle: [
          loan.lender,
          if (!loan.isSettled) context.l10n.notebookLoanRemaining(state.maskedVnd(loan.remainingAmount)),
          if (!loan.isSettled) (loan.isLend ? context.l10n.notebookLoanCollectedPct(pct) : context.l10n.notebookLoanRepaidPct(pct)),
          if (!loan.isSettled && loan.dueDay > 0) context.l10n.notebookLoanDueDayShort(loan.dueDay),
        ].join(' · '),
        trailing: !state.canToggleLoan(loan)
            ? const Icon(Icons.chevron_right_rounded)
            : HubRowAction(
                label: loan.paidThisMonth ? context.l10n.notebookLoanPeriodDone : (loan.isLend ? context.l10n.notebookLoanReceived : context.l10n.notebookLoanPayPeriod),
                outlined: loan.paidThisMonth,
                onPressed: () {
                  final wasPaid = loan.paidThisMonth;
                  state.toggleLoanPaid(loan.id);
                  showHubSnackBar(
                    context,
                    wasPaid
                        ? context.l10n.notebookLoanPeriodUndone
                        : (loan.isLend
                            ? context.l10n.notebookLoanIncomeLogged
                            : context.l10n.notebookLoanPaidLogged),
                  );
                },
              ),
        onTap: () => open(loan),
        swipeId: 'loan-${loan.id}',
        swipeRight: !state.canToggleLoan(loan)
            ? null
            : HubRowSwipe(
                label: loan.paidThisMonth
                    ? context.l10n.notebookLoanUndoThisMonth
                    : (loan.isLend ? context.l10n.notebookLoanReceived : context.l10n.notebookLoanPayPeriod),
                icon: loan.paidThisMonth ? Icons.undo_rounded : Icons.payments_rounded,
                onAction: () => state.toggleLoanPaid(loan.id),
              ),
        swipeLeft: state.canEditFinance(loan.spaceOwner)
            ? hubSwipeDelete(
                context,
                state: state,
                message: context.l10n.notebookLoanDeleted,
                delete: () => state.removeLoan(loan.id),
              )
            : null,
      );
    }

    List<Widget> section(String title, List<LoanRecord> items) => [
          const SizedBox(height: HubSpacing.sm),
          SectionHeader(title: '$title (${items.length})'),
          const SizedBox(height: HubSpacing.xs),
          HubListGroup(children: [for (final l in items) row(l)]),
        ];

    final showOwe = _loanFilter == 'ALL' || _loanFilter == 'BORROW';
    final showOwed = _loanFilter == 'ALL' || _loanFilter == 'LEND';
    final showDone = _loanFilter == 'ALL' || _loanFilter == 'DONE';
    final nothing = (!showOwe || owe.isEmpty) &&
        (!showOwed || owed.isEmpty) &&
        (!showDone || done.isEmpty);

    List<Widget> overview() => [
          Text(context.l10n.notebookLoanOverview, style: HubText.title(context)),
          const SizedBox(height: HubSpacing.sm),
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HubLedgerStat(label: context.l10n.notebookLoanIOwe, value: state.maskedVnd(totals.owe), color: danger),
                const SizedBox(height: HubSpacing.sm),
                HubLedgerStat(label: context.l10n.notebookLoanOwedToMe, value: state.maskedVnd(totals.owed), color: emerald),
                const SizedBox(height: HubSpacing.sm),
                HubLedgerStat(
                  label: context.l10n.notebookLoanTracking,
                  value: context.l10n.notebookLoanTrackingCount(loans.where((l) => !l.isSettled).length, loans.where((l) => l.isSettled).length),
                ),
              ],
            ),
          ),
          const SizedBox(height: HubSpacing.md),
          SectionHeader(title: context.l10n.notebookLoanMonthlyDue),
          const SizedBox(height: HubSpacing.xs),
          if (dueLoans.isEmpty)
            Text(context.l10n.notebookLoanNoDue, style: HubText.caption(context))
          else
            HubListGroup(children: [
              for (final l in dueLoans)
                HubListRow(
                  icon: l.paidThisMonth ? Icons.check_circle_rounded : Icons.event_repeat_rounded,
                  iconColor: l.paidThisMonth ? AppTheme.primaryEmerald : AppTheme.accentIndigo,
                  title: l.title,
                  subtitle: [
                    if (l.dueDay > 0) context.l10n.settingsDayOfMonth('${l.dueDay}'),
                    state.maskedVnd(l.monthlyPayment),
                    if (l.paidThisMonth) context.l10n.notebookLoanDoneThisMonth,
                  ].join(' · '),
                  onTap: () => open(l),
                ),
            ]),
        ];

    final topBar = Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: HubSpacing.lg,
      runSpacing: HubSpacing.xs,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: HubSpacing.lg,
          runSpacing: HubSpacing.xs,
          children: [
            HubLedgerStat(label: context.l10n.notebookLoanIOwe, value: state.maskedVnd(totals.owe), color: danger),
            HubLedgerStat(label: context.l10n.notebookLoanOwedToMe, value: state.maskedVnd(totals.owed), color: emerald),
          ],
        ),
        if (canAdd)
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryEmerald,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: hubButtonLabel(context.l10n.notebookLoanAdd),
            onPressed: () => _showLoanEditorDialog(context, state),
          ),
      ],
    );

    final segmented = HubSegmentedBar<String>(
      value: _loanFilter,
      onChanged: (v) => setState(() => _loanFilter = v),
      items: [
        (value: 'ALL', label: context.l10n.commonAll, icon: null),
        (value: 'BORROW', label: context.l10n.notebookLoanBorrow, icon: null),
        (value: 'LEND', label: context.l10n.notebookLoanLend, icon: null),
        (value: 'DONE', label: context.l10n.adminDone, icon: null),
      ],
    );
    final search = TextField(
      onChanged: (v) => setState(() => _loanQuery = v.trim()),
      decoration: InputDecoration(
        isDense: true,
        prefixIcon: Icon(Icons.search_rounded, size: 19),
        hintText: context.l10n.notebookLoanSearch,
      ),
    );

    final center = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              HubSpacing.lg, HubSpacing.md, HubSpacing.lg, HubSpacing.xs),
          child: LayoutBuilder(
            builder: (context, c) => c.maxWidth < 600
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [segmented, const SizedBox(height: HubSpacing.xs), search],
                  )
                : Row(
                    children: [
                      SizedBox(width: 380, child: segmented),
                      const SizedBox(width: HubSpacing.sm),
                      Expanded(child: search),
                    ],
                  ),
          ),
        ),
        Expanded(
          child: ListView(
            key: const ValueKey('loan-list'),
            padding: const EdgeInsets.fromLTRB(
                HubSpacing.lg, 0, HubSpacing.lg, HubSpacing.lg),
            children: [
              if (nothing) ...[
                const SizedBox(height: HubSpacing.md),
                Text(
                  loans.isEmpty
                      ? context.l10n.notebookLoanEmpty
                      : context.l10n.notebookLoanNoMatch,
                  style: TextStyle(color: AppTheme.muted(context)),
                ),
              ],
              if (showOwe && owe.isNotEmpty) ...section(context.l10n.notebookLoanIBorrowed, owe),
              if (showOwed && owed.isNotEmpty) ...section(context.l10n.notebookLoanILent, owed),
              if (showDone && done.isNotEmpty) ...section(context.l10n.adminDone, done),
              if (!showPanel) ...[
                const SizedBox(height: HubSpacing.lg),
                ...overview(),
              ],
            ],
          ),
        ),
      ],
    );

    final panel = !showPanel
        ? null
        : Focus(
            focusNode: _loanPanelFocus,
            child: selected == null
                ? ListView(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    children: overview(),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      HubLedgerPanelHeader(
                        title: context.l10n.notebookLoanDetail,
                        onClose: closeDetail,
                      ),
                      Expanded(
                        child: _buildLoanDetailPane(context, state, selected),
                      ),
                    ],
                  ),
          );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: HubEscShortcut(
        enabled: selected != null,
        onEscape: closeDetail,
        child: HubLedgerLayout(
          availableWidth: availableWidth,
          topBar: topBar,
          center: center,
          panel: panel,
        ),
      ),
    );
  }

  void _showLoanDetailSheet(
    BuildContext context,
    FamilyHubState state,
    LoanRecord loan,
  ) {
    final orig = loan.originalAmount > 0 ? loan.originalAmount : loan.remainingAmount;
    final paid = orig - loan.remainingAmount;
    final canEdit = state.canEditFinance(loan.spaceOwner);
    showHubDetailSheet(
      context,
      icon: loan.isLend ? Icons.call_received_rounded : Icons.account_balance_outlined,
      accent: AppTheme.accentIndigo,
      title: loan.title,
      subtitle: loan.isLend ? context.l10n.notebookLoanOwesMe(loan.lender) : context.l10n.notebookLoanIOweName(loan.lender),
      tags: [
        if (loan.isSettled) loan.isLend ? context.l10n.notebookLoanFullyCollected : context.l10n.notebookLoanFullyRepaid,
        if (!loan.isSettled && loan.paidThisMonth) loan.isLend ? context.l10n.notebookLoanReceivedThisMonth : context.l10n.notebookLoanPaidThisMonth,
      ],
      lines: [
        HubDetailLine(Icons.account_balance_wallet_outlined, context.l10n.financeRemaining, state.maskedVnd(loan.remainingAmount)),
        HubDetailLine(Icons.done_all_rounded, loan.isLend ? context.l10n.clanFundCollected : context.l10n.notifActionPaid,
            '${state.maskedVnd(paid)} / ${state.maskedVnd(orig)}'),
        if (loan.monthlyPayment > 0)
          HubDetailLine(Icons.event_repeat_rounded, context.l10n.notebookLoanMonthly,
              context.l10n.notebookLoanMonthlyLeft(state.maskedVnd(loan.monthlyPayment), loan.monthsLeft)),
        if (loan.dueDay > 0) HubDetailLine(Icons.event_rounded, context.l10n.notebookLoanDueDay, context.l10n.financeBillDueDay(loan.dueDay)),
        if (loan.interestRate > 0)
          HubDetailLine(Icons.percent_rounded, context.l10n.notebookLoanInterest,
              context.l10n.notebookLoanInterestLine('${loan.interestRate}', state.maskedVnd(loan.monthInterest))),
      ],
      note: loan.note,
      primaryLabel: state.canToggleLoan(loan)
          ? (loan.paidThisMonth
              ? context.l10n.notebookLoanUndoThisMonth
              : (loan.isLend ? context.l10n.notebookLoanMarkReceived : context.l10n.notebookLoanPayThisMonth))
          : null,
      primaryIcon: Icons.payments_rounded,
      onPrimary: state.canToggleLoan(loan) ? () => state.toggleLoanPaid(loan.id) : null,
      onEdit: canEdit ? () => _showLoanEditorDialog(context, state, existing: loan) : null,
      onDelete: canEdit
          ? () => deleteWithUndo(context,
              state: state, message: context.l10n.notebookLoanDeleted, delete: () => state.removeLoan(loan.id))
          : null,
    );
  }

  void _showLoanEditorDialog(
    BuildContext context,
    FamilyHubState state, {
    LoanRecord? existing,
  }) {
    final targetSpace = existing?.spaceOwner ?? state.activeSpace;
    if (targetSpace == AppSpace.clan || !state.canEditFinance(targetSpace)) {
      return;
    }
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final lenderCtrl = TextEditingController(text: existing?.lender ?? '');
    final origCtrl = TextEditingController(
      text: existing != null && existing.originalAmount > 0 ? '${existing.originalAmount}' : '',
    );
    final remCtrl = TextEditingController(
      text: existing != null ? '${existing.remainingAmount}' : '',
    );
    final payCtrl = TextEditingController(
      text: existing != null && existing.monthlyPayment > 0 ? '${existing.monthlyPayment}' : '',
    );
    final rateCtrl = TextEditingController(
      text: existing != null && existing.interestRate > 0 ? '${existing.interestRate}' : '',
    );
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    String direction = existing?.direction ?? 'borrow';
    int? dueDay = existing != null && existing.dueDay > 0 ? existing.dueDay : null;

    openFullScreenForm(
      context: context,
      title: existing == null ? context.l10n.notebookLoanAdd : context.l10n.notebookLoanEdit,
      saveLabel: context.l10n.commonSave,
      accentColor: AppTheme.accentIndigo,
      deleteLabel: context.l10n.notebookLoanDeleteThis,
      onDelete: existing == null ? null : () => state.removeLoan(existing.id),
      onSave: (pageCtx, setFormState) {
        final orig = parseMoney(origCtrl.text);
        // Ô "còn lại" để trống: khoản mới lấy bằng số gốc, khoản cũ giữ nguyên.
        // Gõ 0 là đã trả xong, không được đặt lại về số gốc.
        final remText = remCtrl.text.trim();
        final rem = remText.isEmpty
            ? (existing?.remainingAmount ?? orig)
            : parseMoney(remText);
        final hasAmount = existing == null
            ? rem > 0
            : rem > 0 || orig > 0 || existing.originalAmount > 0;
        if (titleCtrl.text.trim().isEmpty || !hasAmount) {
          showHubSnackBar(pageCtx, pageCtx.l10n.notebookLoanEnterTitleAmount);
          return false;
        }
        if (lenderCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, direction == 'lend' ? pageCtx.l10n.notebookLoanEnterBorrower : pageCtx.l10n.notebookLoanEnterLender);
          return false;
        }
        final rate = double.tryParse(rateCtrl.text.replaceAll(',', '.')) ?? 0;
        if (existing == null) {
          state.addLoan(LoanRecord(
            id: state.newUniqueId('loan', state.loans.map((l) => l.id)),
            title: titleCtrl.text.trim(),
            lender: lenderCtrl.text.trim(),
            originalAmount: orig > 0 ? orig : rem,
            remainingAmount: rem,
            monthlyPayment: parseMoney(payCtrl.text),
            dueDate: '',
            note: noteCtrl.text.trim(),
            direction: direction,
            interestRate: rate,
            dueDay: dueDay ?? 0,
            spaceOwner: targetSpace,
          ));
        } else {
          state.updateLoan(existing.copyWith(
            title: titleCtrl.text.trim(),
            lender: lenderCtrl.text.trim(),
            originalAmount: orig > 0 ? orig : existing.originalAmount,
            remainingAmount: rem,
            monthlyPayment: parseMoney(payCtrl.text),
            note: noteCtrl.text.trim(),
            direction: direction,
            interestRate: rate,
            dueDay: dueDay ?? 0,
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: pageCtx.l10n.notebookLoan,
          children: [
            HubChoiceChips<String>(
              label: '',
              value: direction,
              options: [
                HubSelectOption(value: 'borrow', label: pageCtx.l10n.notebookLoanIBorrowed),
                HubSelectOption(value: 'lend', label: pageCtx.l10n.notebookLoanILent),
              ],
              onChanged: (v) => setFormState(() => direction = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: titleCtrl,
              decoration: InputDecoration(
                labelText: direction == 'lend' ? pageCtx.l10n.notebookLoanLendFor : pageCtx.l10n.notebookLoanName,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: lenderCtrl,
              decoration: InputDecoration(
                labelText: direction == 'lend' ? pageCtx.l10n.notebookLoanBorrower : pageCtx.l10n.notebookLoanLenderField,
              ),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: pageCtx.l10n.notebookLoanMoneySection,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: origCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: pageCtx.l10n.notebookLoanAmount, suffixText: vndSign),
                  ),
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: TextField(
                    controller: remCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: pageCtx.l10n.financeRemaining, suffixText: vndSign),
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: payCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: pageCtx.l10n.notebookLoanMonthlyOptional, suffixText: vndSign),
                  ),
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: TextField(
                    controller: rateCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: pageCtx.l10n.notebookLoanInterestOptional, suffixText: pageCtx.l10n.notebookLoanPerYear),
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.sm),
            HubSelectField<int>(
              label: pageCtx.l10n.financeBillDueDayLabel,
              placeholder: pageCtx.l10n.notebookLoanNoFixedDay,
              value: dueDay,
              allowClear: true,
              clearLabel: pageCtx.l10n.notebookLoanNoFixedDay,
              searchable: false,
              options: [
                for (var d = 1; d <= 31; d++) HubSelectOption(value: d, label: pageCtx.l10n.settingsDayOfMonth('$d')),
              ],
              onChanged: (v) => setFormState(() => dueDay = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: noteCtrl,
              minLines: 2,
              maxLines: 5,
              decoration: InputDecoration(labelText: pageCtx.l10n.commonNoteOptional),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLoanDetailPane(
    BuildContext context,
    FamilyHubState state,
    LoanRecord loan,
  ) {
    final orig = loan.originalAmount > 0 ? loan.originalAmount : loan.remainingAmount;
    final paid = orig - loan.remainingAmount;
    final canEdit = state.canEditFinance(loan.spaceOwner);
    final lines = <HubDetailLine>[
      HubDetailLine(Icons.account_balance_wallet_outlined, context.l10n.financeRemaining, state.maskedVnd(loan.remainingAmount)),
      HubDetailLine(
        Icons.done_all_rounded,
        loan.isLend ? context.l10n.clanFundCollected : context.l10n.notifActionPaid,
        '${state.maskedVnd(paid)} / ${state.maskedVnd(orig)}',
      ),
      if (loan.monthlyPayment > 0)
        HubDetailLine(
          Icons.event_repeat_rounded,
          context.l10n.notebookLoanMonthly,
          context.l10n.notebookLoanMonthlyLeft(state.maskedVnd(loan.monthlyPayment), loan.monthsLeft),
        ),
      if (loan.dueDay > 0)
        HubDetailLine(Icons.event_rounded, context.l10n.notebookLoanDueDay, context.l10n.financeBillDueDay(loan.dueDay)),
      if (loan.interestRate > 0)
        HubDetailLine(
          Icons.percent_rounded,
          context.l10n.notebookLoanInterest,
          context.l10n.notebookLoanInterestLine('${loan.interestRate}', state.maskedVnd(loan.monthInterest)),
        ),
    ];

    return ListView(
      padding: hubPagePadding(
        context,
        top: HubSpacing.lg,
        bottom: HubSpacing.xl,
        availableWidth: HubLayoutScope.availableWidthOf(context),
      ),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SoftIconBadge(
                    icon: loan.isLend ? Icons.call_received_rounded : Icons.account_balance_outlined,
                    color: AppTheme.accentIndigo,
                    size: 44,
                  ),
                  HubGap.sm,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(loan.title, style: HubText.heading(context)),
                        HubGap.xxs,
                        Text(
                          loan.isLend ? context.l10n.notebookLoanOwesMe(loan.lender) : context.l10n.notebookLoanIOweName(loan.lender),
                          style: HubText.bodySmall(context).copyWith(color: AppTheme.muted(context)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (loan.isSettled || loan.paidThisMonth) ...[
                HubGap.sm,
                Wrap(
                  spacing: HubSpacing.xs,
                  runSpacing: HubSpacing.xs,
                  children: [
                    if (loan.isSettled)
                      StatusPill.role(
                        label: loan.isLend ? context.l10n.notebookLoanFullyCollected : context.l10n.notebookLoanFullyRepaid,
                        role: HubColors.success(context),
                      ),
                    if (!loan.isSettled && loan.paidThisMonth)
                      StatusPill.role(
                        label: loan.isLend ? context.l10n.notebookLoanReceivedThisMonth : context.l10n.notebookLoanPaidThisMonth,
                        role: HubColors.accent(context, AppTheme.accentIndigo),
                      ),
                  ],
                ),
              ],
              const Divider(height: 24),
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
                  child: Row(
                    children: [
                      Icon(line.icon, size: 20, color: AppTheme.muted(context)),
                      HubGap.sm,
                      SizedBox(
                        width: 112,
                        child: Text(line.label, style: HubText.caption(context)),
                      ),
                      Expanded(
                        child: Text(
                          line.value,
                          style: HubText.bodySmall(context).copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppTheme.ink(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (loan.note.trim().isNotEmpty) ...[
                HubGap.sm,
                Container(
                  padding: const EdgeInsets.all(HubSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppTheme.subtleBg(context),
                    borderRadius: HubRadius.smAll,
                  ),
                  child: Text(
                    loan.note.trim(),
                    style: HubText.bodySmall(context).copyWith(
                      color: AppTheme.ink(context),
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        HubGap.md,
        if (state.canToggleLoan(loan)) ...[
          HubButton(
            label: loan.paidThisMonth
                ? context.l10n.notebookLoanUndoThisMonth
                : (loan.isLend ? context.l10n.notebookLoanMarkReceived : context.l10n.notebookLoanPayThisMonth),
            icon: Icons.payments_rounded,
            expand: true,
            size: HubButtonSize.lg,
            onPressed: () {
              final wasPaid = loan.paidThisMonth;
              state.toggleLoanPaid(loan.id);
              showHubSnackBar(
                context,
                wasPaid
                    ? context.l10n.notebookLoanPeriodUndone
                    : (loan.isLend
                        ? context.l10n.notebookLoanIncomeLogged
                        : context.l10n.notebookLoanPaidLogged),
              );
            },
          ),
          HubGap.sm,
        ],
        if (canEdit)
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: hubButtonLabel(context.l10n.commonEdit),
                  onPressed: () => _showLoanEditorDialog(context, state, existing: loan),
                ),
              ),
              HubGap.xs,
              Expanded(
                child: OutlinedButton.icon(
                  style: hubDangerOutlinedStyle(context),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: hubButtonLabel(context.l10n.commonDelete),
                  onPressed: () => deleteWithUndo(
                    context,
                    state: state,
                    message: context.l10n.notebookLoanDeleted,
                    delete: () => state.removeLoan(loan.id),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final loans = state.loansForSpace();
        final totals = state.loanTotals(space: state.activeSpace);
        final owe = loans.where((l) => !l.isLend && !l.isSettled).toList();
        final owed = loans.where((l) => l.isLend && !l.isSettled).toList();
        final done = loans.where((l) => l.isSettled).toList();
        final canAdd = state.activeSpace != AppSpace.clan &&
            state.canEditFinance(state.activeSpace);

        return LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : HubLayoutScope.availableWidthOf(context);
            final isWide = availableWidth >= HubBreakpoints.expanded;
            if (widget.embedded || isWide || context.hubUsesSplitView) {
              return _buildDesktopLoans(context, state, availableWidth);
            }
            // Điện thoại (dưới 840px): một cột, nút nổi Thêm khoản vay.
            Widget row(LoanRecord loan) {
              final orig = loan.originalAmount > 0 ? loan.originalAmount : loan.remainingAmount;
              final pct = orig <= 0 ? 0 : (((orig - loan.remainingAmount) / orig) * 100).round();
              return HubListRow(
                icon: loan.isLend ? Icons.call_received_rounded : Icons.account_balance_outlined,
                iconColor: AppTheme.accentIndigo,
                title: loan.title,
                subtitle: [
                  loan.lender,
                  if (!loan.isSettled) context.l10n.notebookLoanRemaining(state.maskedVnd(loan.remainingAmount)),
                  if (!loan.isSettled) (loan.isLend ? context.l10n.notebookLoanCollectedPct(pct) : context.l10n.notebookLoanRepaidPct(pct)),
                  if (!loan.isSettled && loan.dueDay > 0) context.l10n.notebookLoanDueDayShort(loan.dueDay),
                ].join(' · '),
                trailing: !state.canToggleLoan(loan)
                    ? const Icon(Icons.chevron_right_rounded)
                    : HubRowAction(
                        label: loan.paidThisMonth ? context.l10n.notebookLoanPeriodDone : (loan.isLend ? context.l10n.notebookLoanReceived : context.l10n.notebookLoanPayPeriod),
                        outlined: loan.paidThisMonth,
                        onPressed: () {
                          final wasPaid = loan.paidThisMonth;
                          state.toggleLoanPaid(loan.id);
                          showHubSnackBar(
                            context,
                            wasPaid
                                ? context.l10n.notebookLoanPeriodUndone
                                : (loan.isLend
                                    ? context.l10n.notebookLoanIncomeLogged
                                    : context.l10n.notebookLoanPaidLogged),
                          );
                        },
                      ),
                onTap: () => _showLoanDetailSheet(context, state, loan),
                swipeId: 'loan-${loan.id}',
                swipeRight: !state.canToggleLoan(loan)
                    ? null
                    : HubRowSwipe(
                        label: loan.paidThisMonth
                            ? context.l10n.notebookLoanUndoThisMonth
                            : (loan.isLend ? context.l10n.notebookLoanReceived : context.l10n.notebookLoanPayPeriod),
                        icon: loan.paidThisMonth ? Icons.undo_rounded : Icons.payments_rounded,
                        onAction: () => state.toggleLoanPaid(loan.id),
                      ),
                swipeLeft: state.canEditFinance(loan.spaceOwner)
                    ? hubSwipeDelete(
                        context,
                        state: state,
                        message: context.l10n.notebookLoanDeleted,
                        delete: () => state.removeLoan(loan.id),
                      )
                    : null,
              );
            }

            return Scaffold(
              backgroundColor: Colors.transparent,
              floatingActionButton: canAdd
                  ? FloatingActionButton.extended(
                      icon: const Icon(Icons.add_rounded),
                      label: Text(context.l10n.notebookLoanAdd),
                      onPressed: () => _showLoanEditorDialog(context, state),
                    )
                  : null,
              body: HubListDetail(
                listBuilder: (listCtx, _) => ListView(
                  padding: hubPagePadding(
                    listCtx,
                    top: 8,
                    bottom: HubSpacing.fabSafe,
                    availableWidth: HubLayoutScope.availableWidthOf(listCtx),
                  ),
                  children: [
                    SoftSurfaceCard(
                      padding: const EdgeInsets.all(HubSpacing.md),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(context.l10n.notebookLoanIOwe,
                                    style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(listCtx))),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    state.maskedVnd(totals.owe),
                                    style: const TextStyle(fontSize: HubFontSize.title, fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: HubSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(context.l10n.notebookLoanOwedToMe,
                                    style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(listCtx))),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    state.maskedVnd(totals.owed),
                                    style: const TextStyle(fontSize: HubFontSize.title, fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (loans.isEmpty) ...[
                      const SizedBox(height: HubSpacing.md),
                      Text(context.l10n.notebookLoanEmpty,
                          style: TextStyle(color: AppTheme.muted(listCtx))),
                    ],
                    if (owe.isNotEmpty) ...[
                      const SizedBox(height: HubSpacing.md),
                      SectionHeader(title: '${context.l10n.notebookLoanIBorrowed} (${owe.length})'),
                      const SizedBox(height: HubSpacing.xs),
                      HubListGroup(children: [for (final l in owe) row(l)]),
                    ],
                    if (owed.isNotEmpty) ...[
                      const SizedBox(height: HubSpacing.md),
                      SectionHeader(title: '${context.l10n.notebookLoanILent} (${owed.length})'),
                      const SizedBox(height: HubSpacing.xs),
                      HubListGroup(children: [for (final l in owed) row(l)]),
                    ],
                    if (done.isNotEmpty) ...[
                      const SizedBox(height: HubSpacing.md),
                      SectionHeader(title: '${context.l10n.adminDone} (${done.length})'),
                      const SizedBox(height: HubSpacing.xs),
                      HubListGroup(children: [for (final l in done) row(l)]),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ==================== 5. SHARED NOTES (SPACE ISOLATED + PIN + SENSITIVE LOCK + FULL CRUD) ====================
class NotesModuleView extends StatefulWidget {
  final FamilyHubState state;
  final bool embedded;

  const NotesModuleView({
    super.key,
    required this.state,
    this.embedded = false,
  });

  @override
  State<NotesModuleView> createState() => _NotesModuleViewState();
}

class _NotesModuleViewState extends State<NotesModuleView> {
  String? _selectedNoteId;
  String? _unlockedNoteId;
  int _unlockedNoteEpoch = -1;
  AppSpace? _lastSpace;

  bool _isSplitNoteUnlocked(FamilyHubState state, SharedNote note) {
    if (!note.isSensitive) return true;
    if (state.isSecuritySessionUnlocked) return true;
    return state.appSettings.autoLockMinutes == 0 &&
        _unlockedNoteId == note.id &&
        _unlockedNoteEpoch == state.securityLockEpoch;
  }

  String _noteSpaceLabel(BuildContext context, String rawSpaceOwner) =>
      switch (ownerCodeToSpace(rawSpaceOwner)) {
        AppSpace.personal => context.l10n.commonPersonal,
        AppSpace.clan => context.l10n.commonClan,
        AppSpace.family => context.l10n.commonFamily,
      };

  Future<void> _handleOpenNote(
    BuildContext context,
    FamilyHubState state,
    SharedNote note, {
    required bool isSplit,
  }) async {
    if (note.isSensitive &&
        !state.isSecuritySessionUnlocked &&
        (!isSplit || !_isSplitNoteUnlocked(state, note))) {
      final verified = await verifySensitiveAccess(
        context,
        state,
        title: context.l10n.notebookNoteOpenSensitive,
        subtitle: context.l10n.notebookNoteEnterPin(note.title),
      );
      if (!verified || !context.mounted) return;
      if (isSplit) {
        setState(() {
          _unlockedNoteId = note.id;
          _unlockedNoteEpoch = state.securityLockEpoch;
        });
      }
    } else if (isSplit && _unlockedNoteId != note.id) {
      setState(() {
        _unlockedNoteId = null;
        _unlockedNoteEpoch = -1;
      });
    }
    if (isSplit) {
      setState(() => _selectedNoteId = note.id);
    } else {
      _showNoteDetailSheet(context, state, note);
    }
  }

  void _showNoteDetailSheet(
    BuildContext context,
    FamilyHubState state,
    SharedNote note,
  ) {
    final canEdit = state.canEditSharedNotes(ownerCodeToSpace(note.spaceOwner));
    final openLockEpoch = state.securityLockEpoch;
    final unlockedByVisitOnly =
        note.isSensitive && !state.isSecuritySessionUnlocked;
    var poppedForLock = false;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => AnimatedBuilder(
        animation: state,
        builder: (ctx, _) {
          final stillAllowed = !note.isSensitive ||
              (state.securityLockEpoch == openLockEpoch &&
                  (state.isSecuritySessionUnlocked ||
                      (unlockedByVisitOnly &&
                          state.appSettings.autoLockMinutes == 0)));
          if (!stillAllowed) {
            if (!poppedForLock) {
              poppedForLock = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (ctx.mounted) Navigator.of(ctx).maybePop();
              });
            }
            return const SizedBox.shrink();
          }
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.9,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  HubSpacing.lg,
                  HubSpacing.md,
                  HubSpacing.lg,
                  HubSpacing.lg,
                ),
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
                      tooltip: ctx.l10n.notebookNoteCopyContent,
                      icon: const Icon(Icons.copy_rounded, size: 20),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text: note.isWifi
                                ? [
                                    'Wi-Fi: ${note.wifiSsid}',
                                    if (note.wifiSecurity != 'nopass') ctx.l10n.notebookWifiPasswordLine(note.wifiPassword),
                                    if (note.content.trim().isNotEmpty) note.content.trim(),
                                  ].join('\n')
                                : note.content));
                        if (!ctx.mounted) return;
                        showHubSnackBar(ctx, ctx.l10n.notebookNoteCopied);
                      },
                    ),
                    if (canEdit)
                      IconButton(
                        tooltip: ctx.l10n.notebookNotePinToggle,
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
                      '${note.updatedBy} • ${_noteSpaceLabel(ctx, note.spaceOwner)}',
                      style: const TextStyle(
                        fontSize: HubFontSize.caption,
                        color: AppTheme.inkMuted,
                      ),
                    ),
                    if (note.isSensitive)
                      StatusPill(
                        label: ctx.l10n.notebookNoteUnlocked,
                        icon: Icons.lock_open_rounded,
                        backgroundColor: HubColors.accent(context, HubColors.accent(context, AppTheme.accentIndigo).onTint).tint,
                        textColor: HubColors.accent(context, AppTheme.accentIndigo).onTint,
                        fontSize: HubFontSize.caption,
                      ),
                  ],
                ),
                const Divider(height: 22, color: AppTheme.borderNeutral),
                if (note.isWifi) ...[
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(HubSpacing.sm),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: HubRadius.mdAll),
                      child: QrImageView(
                        data: wifiQrPayload(note.wifiSsid, note.wifiPassword, security: note.wifiSecurity),
                        size: 180,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  Center(
                    child: Text(ctx.l10n.notebookWifiScanHint(note.wifiSsid),
                        textAlign: TextAlign.center, style: HubText.caption(ctx)),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          note.wifiSecurity == 'nopass'
                              ? ctx.l10n.notebookWifiOpenNetwork(note.wifiSsid)
                              : ctx.l10n.notebookWifiNetworkPassword(note.wifiSsid, note.wifiPassword),
                          style: const TextStyle(fontSize: HubFontSize.small, fontWeight: FontWeight.w600),
                        ),
                      ),
                      IconButton(
                        tooltip: ctx.l10n.notebookWifiShare,
                        icon: const Icon(Icons.share_rounded, size: 20),
                        onPressed: () => NativeActionsService.shareTextContent(
                          subject: 'Wi-Fi ${note.wifiSsid}',
                          text: note.wifiSecurity == 'nopass'
                              ? ctx.l10n.notebookWifiShareOpen(note.wifiSsid)
                              : ctx.l10n.notebookWifiShareText(note.wifiSsid, note.wifiPassword),
                        ),
                      ),
                    ],
                  ),
                  if (note.content.trim().isNotEmpty) const SizedBox(height: HubSpacing.sm),
                ],
                if (note.content.trim().isNotEmpty)
                  SelectableText(
                    note.content,
                    style: const TextStyle(fontSize: HubFontSize.small, height: 1.55),
                  ),
                if (canEdit) ...[
                  const SizedBox(height: HubSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: hubButtonLabel(ctx.l10n.notebookNoteEdit),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showNoteEditorDialog(context, state, existing: note);
                          },
                        ),
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: hubDangerOutlinedStyle(ctx),
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          label: hubButtonLabel(ctx.l10n.commonDelete),
                          onPressed: () async {
                            deleteWithUndo(
                              ctx,
                              state: state,
                              message: ctx.l10n.notebookNoteDeleted,
                              delete: () => state.removeSharedNote(note.id),
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      );
        },
      ),
    );
  }

  void _showNoteEditorDialog(
    BuildContext context,
    FamilyHubState state, {
    SharedNote? existing,
  }) {
    final entrySpace = existing == null
        ? state.activeSpace
        : ownerCodeToSpace(existing.spaceOwner);
    if (!state.canEditSharedNotes(entrySpace)) return;

    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final bodyCtrl = TextEditingController(text: existing?.content ?? '');
    String spaceOwner = existing != null
        ? spaceToOwnerCode(ownerCodeToSpace(existing.spaceOwner))
        : spaceToOwnerCode(state.activeSpace);
    final spaceOptions = <HubSelectOption<String>>[
      if (state.canEditSharedNotes(AppSpace.family))
        HubSelectOption(
          value: 'FAMILY',
          label: context.l10n.commonFamily,
          icon: Icons.home_rounded,
          color: AppTheme.primaryEmerald,
        ),
      HubSelectOption(
        value: 'PERSONAL',
        label: context.l10n.commonPersonal,
        icon: Icons.person_rounded,
        color: AppTheme.accentIndigo,
      ),
      if ((state.hasClan && state.canEditSharedNotes(AppSpace.clan)) ||
          spaceOwner == 'CLAN')
        HubSelectOption(
          value: 'CLAN',
          label: context.l10n.commonClan,
          icon: Icons.account_tree_rounded,
          color: AppTheme.accentViolet,
        ),
    ];
    if (!spaceOptions.any((o) => o.value == spaceOwner)) {
      spaceOwner = spaceOptions.first.value;
    }
    bool isSensitive = existing?.isSensitive ?? false;
    bool isWifi = existing?.isWifi ?? false;
    final ssidCtrl = TextEditingController(text: existing?.wifiSsid ?? '');
    final passCtrl = TextEditingController(text: existing?.wifiPassword ?? '');
    String wifiSecurity = existing?.wifiSecurity ?? 'WPA';

    openFullScreenForm(
      context: context,
      title: existing == null ? context.l10n.notebookNoteAddNew : context.l10n.notebookNoteEdit,
      saveLabel: context.l10n.notebookNoteSave,
      accentColor: AppTheme.accentViolet,
      deleteLabel: context.l10n.notebookNoteDeleteThis,
      onDelete: existing != null &&
              state.canEditSharedNotes(ownerCodeToSpace(existing.spaceOwner))
          ? () => state.removeSharedNote(existing.id)
          : null,
      onSave: (pageCtx, setFormState) {
        if (isWifi && ssidCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, pageCtx.l10n.notebookWifiEnterSsid);
          return false;
        }
        if (titleCtrl.text.trim().isEmpty ||
            (!isWifi && bodyCtrl.text.trim().isEmpty)) {
          showHubSnackBar(pageCtx, pageCtx.l10n.notebookNoteEnterTitleBody);
          return false;
        }
        if (isWifi) {
          final problem = wifiPasswordProblem(passCtrl.text, wifiSecurity, pageCtx.l10n);
          if (problem != null) {
            showHubSnackBar(pageCtx, problem);
            return false;
          }
        }
        final ssid = isWifi ? ssidCtrl.text.trim() : '';
        final pass = isWifi ? passCtrl.text : '';
        if (existing == null) {
          state.addSharedNote(
            titleCtrl.text,
            bodyCtrl.text,
            spaceOwner: spaceOwner,
            isSensitive: isSensitive,
            wifiSsid: ssid,
            wifiPassword: pass,
            wifiSecurity: wifiSecurity,
          );
        } else {
          state.updateSharedNote(existing.copyWith(
            title: titleCtrl.text.trim(),
            content: bodyCtrl.text.trim(),
            spaceOwner: spaceOwner,
            isSensitive: isSensitive,
            wifiSsid: ssid,
            wifiPassword: pass,
            wifiSecurity: wifiSecurity,
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: pageCtx.l10n.notebookNoteInfo,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: InputDecoration(labelText: pageCtx.l10n.notebookNoteTitle),
            ),
            if (spaceOptions.length > 1) ...[
              const SizedBox(height: HubSpacing.sm),
              HubChoiceChips<String>(
                label: pageCtx.l10n.vaultStorageSpace,
                value: spaceOwner,
                options: spaceOptions,
                onChanged: (v) => setFormState(() => spaceOwner = v),
              ),
            ],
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
              title: Text(
                pageCtx.l10n.notebookNoteSensitive,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
              ),
              subtitle: Text(
                pageCtx.l10n.notebookNoteSensitiveHint,
                style: TextStyle(fontSize: HubFontSize.caption),
              ),
              value: isSensitive,
              onChanged: (v) => setFormState(() => isSensitive = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: pageCtx.l10n.notebookWifiSection,
          children: [
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(pageCtx.l10n.notebookWifiToggle),
              subtitle: Text(pageCtx.l10n.notebookWifiToggleHint),
              value: isWifi,
              onChanged: (v) => setFormState(() {
                isWifi = v;
                if (v && titleCtrl.text.trim().isEmpty) titleCtrl.text = pageCtx.l10n.notebookWifiDefaultTitle;
              }),
            ),
            if (isWifi) ...[
              TextField(
                controller: ssidCtrl,
                decoration: InputDecoration(labelText: pageCtx.l10n.notebookWifiSsid),
              ),
              const SizedBox(height: HubSpacing.sm),
              HubChoiceChips<String>(
                label: pageCtx.l10n.notebookWifiSecurity,
                value: wifiSecurity,
                options: [
                  HubSelectOption(value: 'WPA', label: 'WPA/WPA2'),
                  HubSelectOption(value: 'WEP', label: 'WEP'),
                  HubSelectOption(value: 'nopass', label: pageCtx.l10n.notebookWifiNoPassword),
                ],
                onChanged: (v) => setFormState(() => wifiSecurity = v),
              ),
              if (wifiSecurity != 'nopass') ...[
                const SizedBox(height: HubSpacing.sm),
                TextField(
                  controller: passCtrl,
                  decoration: InputDecoration(labelText: pageCtx.l10n.accountPassword),
                ),
              ],
            ],
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: isWifi ? pageCtx.l10n.notebookNoteExtraOptional : pageCtx.l10n.notebookNoteBody,
          children: [
            TextField(
              controller: bodyCtrl,
              minLines: 8,
              maxLines: 18,
              decoration: const InputDecoration(
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNoteDetailPane(
    BuildContext context,
    FamilyHubState state,
    SharedNote? note,
  ) {
    final canAdd = state.canEditSharedNotes(state.activeSpace);
    if (note == null) {
      return HubEmptyState(
        icon: Icons.sticky_note_2_rounded,
        color: AppTheme.accentViolet,
        title: context.l10n.notebookNoteEmptyTitle,
        subtitle: context.l10n.notebookNoteEmptyHint,
        actionLabel: canAdd ? context.l10n.notebookNoteAdd : null,
        onAction: canAdd ? () => _showNoteEditorDialog(context, state) : null,
      );
    }

    final locked = !_isSplitNoteUnlocked(state, note);
    final canEdit = state.canEditSharedNotes(ownerCodeToSpace(note.spaceOwner));
    return ListView(
      padding: hubPagePadding(
        context,
        top: HubSpacing.lg,
        bottom: HubSpacing.xl,
        availableWidth: HubLayoutScope.availableWidthOf(context),
      ),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      note.title,
                      style: HubText.heading(context),
                    ),
                  ),
                  if (!locked)
                    IconButton(
                      tooltip: context.l10n.notebookNoteCopyContent,
                      icon: const Icon(Icons.copy_rounded, size: 20),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text: note.isWifi
                                ? [
                                    'Wi-Fi: ${note.wifiSsid}',
                                    if (note.wifiSecurity != 'nopass') context.l10n.notebookWifiPasswordLine(note.wifiPassword),
                                    if (note.content.trim().isNotEmpty) note.content.trim(),
                                  ].join('\n')
                                : note.content));
                        if (!context.mounted) return;
                        showHubSnackBar(context, context.l10n.notebookNoteCopied);
                      },
                    ),
                  if (!locked && canEdit)
                    IconButton(
                      tooltip: context.l10n.notebookNotePinToggle,
                      icon: Icon(
                        note.pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                        color: note.pinned ? AppTheme.accentViolet : AppTheme.muted(context),
                      ),
                      onPressed: () => state.togglePinNote(note.id),
                    ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${note.updatedBy} • ${_noteSpaceLabel(context, note.spaceOwner)}',
                    style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
                  ),
                  if (note.isSensitive)
                    StatusPill(
                      label: locked ? context.l10n.adminLocked : context.l10n.notebookNoteUnlocked,
                      icon: locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                      backgroundColor: HubColors.accent(
                              context, HubColors.accent(context, AppTheme.accentIndigo).onTint)
                          .tint,
                      textColor: HubColors.accent(context, AppTheme.accentIndigo).onTint,
                      fontSize: HubFontSize.caption,
                    ),
                ],
              ),
              const Divider(height: 22),
              if (locked)
                Column(
                  children: [
                    const SoftIconBadge(
                      icon: Icons.lock_rounded,
                      color: AppTheme.accentIndigo,
                      size: 48,
                    ),
                    HubGap.sm,
                    Text(
                      context.l10n.notebookNoteProtected,
                      textAlign: TextAlign.center,
                      style: HubText.bodySmall(context),
                    ),
                    HubGap.md,
                    FilledButton.icon(
                      icon: const Icon(Icons.lock_open_rounded, size: 18),
                      label: hubButtonLabel(context.l10n.notebookNoteUnlockToView),
                      onPressed: () => _handleOpenNote(context, state, note, isSplit: true),
                    ),
                  ],
                )
              else ...[
                if (note.isWifi) ...[
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(HubSpacing.sm),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: HubRadius.mdAll),
                      child: QrImageView(
                        data: wifiQrPayload(note.wifiSsid, note.wifiPassword, security: note.wifiSecurity),
                        size: 180,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  Center(
                    child: Text(
                      context.l10n.notebookWifiScanHint(note.wifiSsid),
                      textAlign: TextAlign.center,
                      style: HubText.caption(context),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          note.wifiSecurity == 'nopass'
                              ? context.l10n.notebookWifiOpenNetwork(note.wifiSsid)
                              : context.l10n.notebookWifiNetworkPassword(note.wifiSsid, note.wifiPassword),
                          style: const TextStyle(fontSize: HubFontSize.small, fontWeight: FontWeight.w600),
                        ),
                      ),
                      IconButton(
                        tooltip: context.l10n.notebookWifiShare,
                        icon: const Icon(Icons.share_rounded, size: 20),
                        onPressed: () => NativeActionsService.shareTextContent(
                          subject: 'Wi-Fi ${note.wifiSsid}',
                          text: note.wifiSecurity == 'nopass'
                              ? context.l10n.notebookWifiShareOpen(note.wifiSsid)
                              : context.l10n.notebookWifiShareText(note.wifiSsid, note.wifiPassword),
                        ),
                      ),
                    ],
                  ),
                  if (note.content.trim().isNotEmpty) const SizedBox(height: HubSpacing.sm),
                ],
                if (note.content.trim().isNotEmpty)
                  SelectableText(
                    note.content,
                    style: const TextStyle(fontSize: HubFontSize.small, height: 1.55),
                  ),
              ],
            ],
          ),
        ),
        if (!locked && canEdit) ...[
          HubGap.md,
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: hubButtonLabel(context.l10n.notebookNoteEdit),
                  onPressed: () => _showNoteEditorDialog(context, state, existing: note),
                ),
              ),
              HubGap.xs,
              Expanded(
                child: OutlinedButton.icon(
                  style: hubDangerOutlinedStyle(context),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: hubButtonLabel(context.l10n.commonDelete),
                  onPressed: () => deleteWithUndo(
                    context,
                    state: state,
                    message: context.l10n.notebookNoteDeleted,
                    delete: () => state.removeSharedNote(note.id),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        if (_lastSpace != state.activeSpace ||
            (_unlockedNoteId != null &&
                _unlockedNoteEpoch != state.securityLockEpoch)) {
          _lastSpace = state.activeSpace;
          _unlockedNoteId = null;
          _unlockedNoteEpoch = -1;
        }
        final canAdd = state.canEditSharedNotes(state.activeSpace);
        final notes = state.visibleNotes;
        final selectedNote =
            notes.where((n) => n.id == _selectedNoteId).firstOrNull ?? notes.firstOrNull;

        return LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : HubLayoutScope.availableWidthOf(context);
            final isWide = availableWidth >= HubBreakpoints.expanded;
            final isSplit = !widget.embedded && isWide;
            final showFab = canAdd && !widget.embedded && !isWide;
            final showInlineAdd = canAdd && (widget.embedded || isWide);

            return Scaffold(
              backgroundColor: Colors.transparent,
              floatingActionButton: showFab
                  ? FloatingActionButton.extended(
                      icon: const Icon(Icons.note_add_rounded),
                      label: Text(context.l10n.notebookNoteAdd),
                      onPressed: () => _showNoteEditorDialog(context, state),
                    )
                  : null,
              body: HubListDetail(
                forceSinglePane: widget.embedded,
                listBuilder: (listCtx, split) => ListView(
                  padding: hubPagePadding(
                    listCtx,
                    top: 8,
                    bottom: showFab ? HubSpacing.fabSafe : HubSpacing.xl,
                    availableWidth: HubLayoutScope.availableWidthOf(listCtx),
                  ),
                  children: [
                    if (showInlineAdd) ...[
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          icon: const Icon(Icons.note_add_rounded, size: 18),
                          label: hubButtonLabel(context.l10n.notebookNoteAdd),
                          onPressed: () => _showNoteEditorDialog(listCtx, state),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.sm),
                    ],
                    SectionHeader(
                      title: state.activeSpace == AppSpace.personal
                          ? context.l10n.notebookNotePrivateHeader
                          : context.l10n.notebookNoteSharedHeader,
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    if (notes.isEmpty)
                      SoftSurfaceCard(
                        padding: EdgeInsets.all(20),
                        child: Center(
                          child: Text(
                            context.l10n.notebookNoteEmpty,
                            style: TextStyle(color: AppTheme.inkMuted),
                          ),
                        ),
                      )
                    else
                      ...notes.map((note) {
                        final isSelected = split && selectedNote?.id == note.id;
                        final noteCanEdit = state.canEditSharedNotes(
                            ownerCodeToSpace(note.spaceOwner));
                        final noteLocked = !_isSplitNoteUnlocked(state, note);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: HubSpacing.sm),
                          child: HubSwipeRow(
                          swipeId: 'note-${note.id}',
                          menuTitle: note.title,
                          swipeRight: noteCanEdit && !noteLocked
                              ? HubRowSwipe(
                                  label: note.pinned ? listCtx.l10n.rowSwipeUnpin : listCtx.l10n.rowSwipePin,
                                  icon: note.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                                  onAction: () => state.togglePinNote(note.id),
                                )
                              : null,
                          // Ghi chú có khoá phải mở khoá trước, nên không xoá bằng vuốt.
                          swipeLeft: noteCanEdit && !note.isSensitive
                              ? hubSwipeDelete(
                                  listCtx,
                                  state: state,
                                  message: listCtx.l10n.notebookNoteDeleted,
                                  delete: () => state.removeSharedNote(note.id),
                                )
                              : null,
                          child: SoftSurfaceCard(
                            padding: const EdgeInsets.all(HubSpacing.md),
                            color: isSelected
                                ? AppTheme.tintSurface(listCtx, AppTheme.accentViolet)
                                : null,
                            border: isSelected
                                ? Border.all(
                                    color: AppTheme.accentViolet.withValues(alpha: 0.75),
                                    width: 1.5,
                                  )
                                : null,
                            onTap: () => _handleOpenNote(listCtx, state, note, isSplit: split),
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
                                          color: AppTheme.ink(listCtx),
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
                                      backgroundColor: AppTheme.subtleBg(listCtx),
                                      textColor: AppTheme.muted(listCtx),
                                      fontSize: HubFontSize.caption,
                                    ),
                                    if (note.isSensitive)
                                      StatusPill(
                                        label: context.l10n.notebookNoteSensitiveBadge,
                                        icon: Icons.lock_rounded,
                                        backgroundColor: HubColors.accent(
                                                listCtx,
                                                HubColors.accent(listCtx, AppTheme.accentIndigo)
                                                    .onTint)
                                            .tint,
                                        textColor:
                                            HubColors.accent(listCtx, AppTheme.accentIndigo).onTint,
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
                                          '•••••••• • ${context.l10n.notebookNoteTapToOpen}',
                                          style: const TextStyle(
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
                                      color: AppTheme.inkSecondaryOf(listCtx),
                                    ),
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                          ),
                        );
                      }),
                  ],
                ),
                detailPane: isSplit
                    ? Builder(
                        builder: (detailCtx) =>
                            _buildNoteDetailPane(detailCtx, state, selectedNote),
                      )
                    : null,
              ),
            );
          },
        );
      },
    );
  }
}
