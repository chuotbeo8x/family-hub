import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/services/platform_file_share.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_ledger_layout.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/utils/money_format.dart';
import '../../clan_fund/presentation/clan_fund_screen.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';

/// Backwards-compatible Expense model used by unit tests.
class Expense {
  final String id;
  final String title;
  final int amount;
  final String category;
  final bool isShared;
  final String date;

  const Expense({
    required this.id,
    required this.title,
    required this.amount,
    required this.category,
    required this.isShared,
    required this.date,
  });
}

class FinancesScreen extends StatefulWidget {
  final bool isSeniorMode;
  final bool embedded;
  const FinancesScreen({
    super.key,
    this.isSeniorMode = false,
    this.embedded = false,
  });

  @override
  State<FinancesScreen> createState() => _FinancesScreenState();
}

class _FinancesScreenState extends State<FinancesScreen> {
  String _filter = 'ALL'; // 'ALL', 'SHARED', 'PERSONAL'
  int _visibleCount = 20;
  String _searchQuery = '';
  String? _selectedExpenseId;
  DateTime _month = DateTime(hubNow().year, hubNow().month);
  final TextEditingController _quickLogCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  // Hàng nhập nhanh trên máy tính (từ 840px).
  final TextEditingController _qeAmountCtrl = TextEditingController();
  final TextEditingController _qeTitleCtrl = TextEditingController();
  final FocusNode _qeAmountFocus = FocusNode();
  final FocusNode _qeTitleFocus = FocusNode();
  final FocusNode _panelFocus = FocusNode(skipTraversal: true);
  bool _qeIncome = false;
  String? _qeCategory;
  bool _qeCategoryManual = false;
  DateTime? _qeDate; // null: lấy ngày hôm nay lúc ghi
  String? _qePayer;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() => setState(() {}));
  }
  late final FamilyHubState _fallbackState = FamilyHubState();

  FamilyHubState _resolveState(BuildContext context) {
    return FamilyHubScope.maybeOf(context) ?? _fallbackState;
  }

  @override
  void dispose() {
    _quickLogCtrl.dispose();
    _searchFocus.dispose();
    _qeAmountCtrl.dispose();
    _qeTitleCtrl.dispose();
    _qeAmountFocus.dispose();
    _qeTitleFocus.dispose();
    _panelFocus.dispose();
    super.dispose();
  }

  void _handleQuickLog(FamilyHubState state) {
    final parsed = FamilyHubState.parseQuickExpense(_quickLogCtrl.text);
    if (parsed == null) {
      showHubSnackBar(
        context,
        context.l10n.financeQuickMissingAmount,
        icon: Icons.bolt_rounded,
        accentColor: AppTheme.primaryAmber,
      );
      return;
    }

    final canRouteFamily = state.canEditFinance(AppSpace.family);
    final targetSpace = parsed.isFamily && canRouteFamily
        ? AppSpace.family
        : (state.activeSpace == AppSpace.clan
            ? AppSpace.clan
            : (canRouteFamily && state.userProfile.defaultExpenseShared
                ? AppSpace.family
                : state.activeSpace));
    if (!state.canEditFinance(targetSpace)) return;

    final created = ExpenseRecord(
      id: state.newUniqueId('exp', state.expenses.map((e) => e.id)),
      title: parsed.description,
      amount: parsed.amount,
      category: targetSpace == AppSpace.clan
          ? 'Lễ giỗ & cúng tế' // l10n-ignore: saved value
          : 'Sinh hoạt', // l10n-ignore: saved value
      isShared: targetSpace == AppSpace.family,
      date: FamilyHubState.expenseDateStamp(
          hubNow().subtract(Duration(days: parsed.daysAgo))),
      note: 'Ghi chi nhanh (${targetSpace.shortLabel})',
      paidBy: targetSpace == AppSpace.family ? state.actingDisplayName : '',
      familyId: targetSpace == AppSpace.family ? 'fam-100' : null,
      spaceOwner: targetSpace,
    );
    state.addExpense(created);
    _quickLogCtrl.clear();
    HubHaptics.light();
    showHubSnackBar(
      context,
      context.l10n.financeQuickLogged(parsed.description, formatVnd(parsed.amount)),
      icon: Icons.bolt_rounded,
      undoLabel: context.l10n.financeEditDetails,
      onUndo: () => _showExpenseEditorDialog(state, existing: created),
    );
  }

  void _showExpenseDetailSheet(FamilyHubState state, ExpenseRecord item) {
    final canEditFinance = state.canEditFinance(item.spaceOwner);
    showHubAdaptiveSheet<void>(
      context: context,
      builder: (ctx) {
        final isDialog = ctx.hubUsesDialogOverlay;
        return SafeArea(
          top: !isDialog,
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
                if (!isDialog) ...[
                  const HubSheetHandle(),
                  const SizedBox(height: HubSpacing.md),
                ],
                Row(
                  children: [
                    SoftIconBadge(
                      icon: item.isIncome
                          ? Icons.savings_rounded
                          : (item.isShared
                              ? Icons.groups_rounded
                              : Icons.lock_person_rounded),
                      color: item.isIncome
                          ? AppTheme.primaryEmerald
                          : (item.isShared
                              ? AppTheme.accentSky
                              : AppTheme.primaryAmber),
                      size: 48,
                    ),
                    const SizedBox(width: HubSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: const TextStyle(
                              fontSize: HubFontSize.title,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: HubSpacing.xxs),
                          Text(
                            '${item.category} • ${item.date}',
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              color: AppTheme.muted(ctx),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isDialog)
                      IconButton(
                        tooltip: context.l10n.commonClose,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                  ],
                ),
                const SizedBox(height: HubSpacing.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(HubSpacing.md),
                  decoration: BoxDecoration(
                    color: AppTheme.subtleBg(ctx),
                    borderRadius: HubRadius.smAll,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        item.isIncome ? context.l10n.financeIncomeBudget : context.l10n.financeExpense,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppTheme.inkSecondaryOf(ctx),
                        ),
                      ),
                      Text(
                        state.maskMoney(
                          '${item.isIncome ? "+" : "-"}${formatVnd(item.amount)}',
                        ),
                        style: TextStyle(
                          fontSize: HubFontSize.heading,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: item.isIncome
                              ? AppTheme.onTintEmerald(ctx)
                              : AppTheme.ink(ctx),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: HubSpacing.sm),
                Row(
                  children: [
                    Text(
                      context.l10n.financeScopeLabel,
                      style: TextStyle(
                        fontSize: HubFontSize.small,
                        color: AppTheme.muted(ctx),
                      ),
                    ),
                    StatusPill(
                      label: item.spaceOwner == AppSpace.clan
                          ? context.l10n.financeScopeClan
                          : (item.isShared
                              ? context.l10n.financeScopeFamily
                              : context.l10n.financeScopePersonal),
                      backgroundColor: item.isShared
                          ? AppTheme.tintSky(ctx)
                          : AppTheme.tintAmber(ctx),
                      textColor: item.isShared
                          ? AppTheme.onTintSky(ctx)
                          : AppTheme.onTintAmber(ctx),
                    ),
                  ],
                ),
                if (item.note.isNotEmpty) ...[
                  const SizedBox(height: HubSpacing.sm),
                  Text(
                    context.l10n.financeNoteLine(item.note),
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      color: AppTheme.inkSecondaryOf(ctx),
                      height: 1.45,
                    ),
                  ),
                ],
                const SizedBox(height: HubSpacing.md),
                if (canEditFinance &&
                    state.canEditFinance(AppSpace.family) &&
                    !item.isShared &&
                    !item.isIncome &&
                    item.spaceOwner == AppSpace.personal) ...[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: Text(context.l10n.financePromoteToFamily),
                      onPressed: () {
                        if (state.promoteExpenseToFamily(item.id) &&
                            ctx.mounted) {
                          Navigator.pop(ctx);
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                ],
                if (canEditFinance)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: hubButtonLabel(context.l10n.commonEdit),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showExpenseEditorDialog(state, existing: item);
                          },
                        ),
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: hubDangerOutlinedStyle(ctx),
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          label: hubButtonLabel(context.l10n.commonDelete),
                          onPressed: () async {
                            deleteWithUndo(
                              ctx,
                              state: state,
                              message: context.l10n.financeDeleted,
                              delete: () => state.removeExpense(item.id),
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
        );
      },
    );
  }

  void _showExpenseEditorDialog(
    FamilyHubState state, {
    ExpenseRecord? existing,
  }) {
    final editSpace = existing?.spaceOwner ?? state.activeSpace;
    if (!state.canEditFinance(editSpace)) return;
    final canShareFamily =
        editSpace != AppSpace.clan && state.canEditFinance(AppSpace.family);
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final amountCtrl = TextEditingController(
      text: existing != null ? '${existing.amount}' : '',
    );
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    bool isIncome = existing?.isIncome ?? false;
    List<HubSelectOption<String>> optionsNow() =>
        financeCategoryOptions(editSpace, income: isIncome);
    String category = existing != null &&
            optionsNow().any((o) => o.value == existing.category)
        ? existing.category
        : optionsNow().first.value;
    bool isShared = canShareFamily
        ? (existing?.isShared ?? (state.activeSpace == AppSpace.family))
        : false;
    String date = existing == null
        ? FamilyHubState.expenseDateStamp()
        : FamilyHubState.expenseDateStamp(FamilyHubState.parseExpenseDate(existing.date));
    List<String> payerIds = const [];
    String payer = existing?.paidBy ?? (editSpace == AppSpace.family ? state.actingDisplayName : '');

    openFullScreenForm(
      context: context,
      title: existing == null ? context.l10n.financeAddTitle : context.l10n.financeEditTitle,
      accentColor: AppTheme.primaryEmeraldDark,
      deleteLabel: existing != null ? context.l10n.financeDeleteThis : null,
      onDelete:
          existing != null ? () => state.removeExpense(existing.id) : null,
      onSave: (pageCtx, _) {
        final amt = parseMoney(amountCtrl.text);
        if (titleCtrl.text.trim().isEmpty || amt <= 0) {
          showHubSnackBar(pageCtx, context.l10n.financeMissingTitleAmount);
          return false;
        }

        final targetSpace = editSpace == AppSpace.clan
            ? AppSpace.clan
            : (canShareFamily && isShared
                ? AppSpace.family
                : AppSpace.personal);
        final sharedTarget = targetSpace == AppSpace.family;

        if (existing == null) {
          state.addExpense(ExpenseRecord(
            id: state.newUniqueId('exp', state.expenses.map((e) => e.id)),
            title: titleCtrl.text.trim(),
            amount: amt,
            category: category,
            isShared: sharedTarget,
            isIncome: isIncome,
            date: date,
            note: noteCtrl.text.trim(),
            familyId: sharedTarget ? 'fam-100' : null,
            spaceOwner: targetSpace,
            paidBy: sharedTarget ? payer : '',
          ));
        } else {
          state.updateExpense(existing.copyWith(
            title: titleCtrl.text.trim(),
            amount: amt,
            category: category,
            isShared: sharedTarget,
            isIncome: isIncome,
            date: date,
            note: noteCtrl.text.trim(),
            familyId: sharedTarget ? 'fam-100' : null,
            spaceOwner: targetSpace,
            paidBy: sharedTarget ? payer : '',
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: context.l10n.financeTypeAmountSection,
          children: [
            HubSegmentedBar<bool>(
              items: [
                (value: false, label: context.l10n.financeExpense, icon: null),
                (value: true, label: context.l10n.financeIncome, icon: null),
              ],
              value: isIncome,
              onChanged: (v) => setFormState(() {
                isIncome = v;
                if (!optionsNow().any((o) => o.value == category)) {
                  category = optionsNow().first.value;
                }
              }),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: HubFontSize.heading, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                labelText: context.l10n.financeAmountVnd,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: context.l10n.financeDescription,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubSelectField<String>(
              label: context.l10n.financeCategory,
              sheetTitle: context.l10n.financeChooseCategory,
              value: category,
              options: optionsNow(),
              onChanged: (v) {
                if (v != null) setFormState(() => category = v);
              },
            ),
            const SizedBox(height: HubSpacing.sm),
            HubDatePickerField(
              label: context.l10n.commonDate,
              value: date,
              showQuickChips: true,
              onChanged: (v) => setFormState(() => date = v),
            ),
            if (isShared && editSpace == AppSpace.family) ...[
              const SizedBox(height: HubSpacing.sm),
              HubMemberPicker(
                state: state,
                space: AppSpace.family,
                label: isIncome ? context.l10n.financeWhoContributedReceived : context.l10n.financeWhoSpent,
                includeClanRelatives: false,
                allowClear: true,
                selectedIds: payerIds,
                fallbackSelectedText: payer,
                onSelected: (picked) => setFormState(() {
                  payerIds = picked.map((c) => c.id).toList();
                  payer = picked.isEmpty ? '' : picked.first.name;
                }),
              ),
            ],
          ],
        ),
        const SizedBox(height: HubSpacing.sm),
        HubFormSection(
          title: context.l10n.financeNoteSharingSection,
          children: [
            TextField(
              controller: noteCtrl,
              maxLines: 4,
              minLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: context.l10n.commonNote,
                alignLabelWithHint: true,
              ),
            ),
            if (canShareFamily) ...[
              const SizedBox(height: HubSpacing.xs),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(context.l10n.financeSaveToFamily),
                subtitle: Text(context.l10n.financeSaveToFamilyHint),
                value: isShared,
                onChanged: (v) => setFormState(() => isShared = v),
              ),
            ],
          ],
        ),
      ],
    );
  }

  /// Pays a bill with what it really cost this month.
  void _payBill(FamilyHubState state, RecurringBill bill) {
    final last = bill.lastPaidAmount > 0 ? bill.lastPaidAmount : bill.estimatedAmount;
    final ctrl = TextEditingController(text: '$last');
    openFullScreenForm(
      context: context,
      title: context.l10n.financeBillPayTitle(bill.title),
      saveLabel: context.l10n.financeBillPaid,
      accentColor: AppTheme.primaryEmeraldDark,
      onSave: (pageCtx, _) {
        final amt = parseMoney(ctrl.text);
        if (amt <= 0) {
          showHubSnackBar(pageCtx, context.l10n.financeBillMissingAmount);
          return false;
        }
        state.toggleRecurringBillPaid(bill.id, amount: amt);
        return true;
      },
      builder: (pageCtx, _) => [
        HubFormSection(
          title: context.l10n.financeMonthN(hubNow().month),
          children: [
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(labelText: context.l10n.financeBillThisMonthAmount, suffixText: vndSign),
            ),
            const SizedBox(height: HubSpacing.xs),
            Text(context.l10n.financeBillPayHint,
                style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(pageCtx))),
          ],
        ),
      ],
    );
  }

  void _showBillDetail(FamilyHubState state, RecurringBill bill) {
    final canEdit = state.canEditFinance(bill.spaceOwner);
    showHubDetailSheet(
      context,
      icon: Icons.receipt_long_rounded,
      accent: AppTheme.primaryAmber,
      title: bill.title,
      subtitle: bill.paidThisMonth ? context.l10n.financeBillPaidThisMonth : context.l10n.financeBillUnpaidThisMonth,
      lines: [
        HubDetailLine(Icons.event_rounded, context.l10n.financeBillDue, context.l10n.financeBillDueDay(bill.dueDayOfMonth)),
        HubDetailLine(Icons.payments_outlined, context.l10n.financeBillEstimate, formatVnd(bill.estimatedAmount)),
        if (bill.lastPaidAmount > 0)
          HubDetailLine(Icons.history_rounded, context.l10n.financeBillLastPaid, formatVnd(bill.lastPaidAmount)),
      ],
      onEdit: canEdit ? () => _showAddBillDialog(state, existing: bill) : null,
      onDelete: canEdit
          ? () => deleteWithUndo(context,
              state: state, message: context.l10n.financeBillDeleted, delete: () => state.removeRecurringBill(bill.id))
          : null,
    );
  }

  void _showYearReport(FamilyHubState state, AppSpace space, int year) {
    final r = state.yearReport(year, space: space);
    final cats = r.byCategory.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    showHubDetailSheet(
      context,
      icon: Icons.bar_chart_rounded,
      accent: AppTheme.primaryEmerald,
      title: context.l10n.commonYearN(year),
      subtitle: context.l10n.financeYearSummary(state.maskedVnd(r.income), state.maskedVnd(r.spent), state.maskedVnd(r.income - r.spent)),
      lines: [
        for (var m = 0; m < 12; m++)
          if (r.months[m].income > 0 || r.months[m].spent > 0)
            HubDetailLine(Icons.calendar_month_outlined, context.l10n.financeMonthN(m + 1),
                'Thu ${state.maskedVnd(r.months[m].income)} · Chi ${state.maskedVnd(r.months[m].spent)}'),
        for (final c in cats.take(8))
          HubDetailLine(Icons.category_outlined, c.key,
              '${state.maskedVnd(c.value)} (${r.spent == 0 ? 0 : (c.value * 100 / r.spent).round()}%)'),
      ],
    );
  }

  Future<void> _exportYear(FamilyHubState state, AppSpace space, int year) async {
    final csv = state.expensesCsv(year, space: space);
    await PlatformFileShare.shareGeneratedFile(
      bytes: Uint8List.fromList(utf8.encode(csv)),
      fileName: 'thu_chi_${space.name}_$year.csv',
      mimeType: 'text/csv',
      subject: context.l10n.financeExportSubject(year),
    );
  }

  void _showAddBillDialog(FamilyHubState state, {RecurringBill? existing}) {
    final targetSpace = existing?.spaceOwner ?? state.activeSpace;
    if (targetSpace == AppSpace.clan || !state.canEditFinance(targetSpace)) {
      return;
    }
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final amtCtrl = TextEditingController(text: existing == null ? '' : '${existing.estimatedAmount}');
    int? dueDay = existing?.dueDayOfMonth;

    openFullScreenForm(
      context: context,
      title: existing == null ? context.l10n.financeBillAddTitle : context.l10n.financeBillEditTitle,
      accentColor: AppTheme.primaryAmberDark,
      onSave: (pageCtx, _) {
        final amt = parseMoney(amtCtrl.text);
        if (titleCtrl.text.trim().isEmpty || amt <= 0 || dueDay == null) {
          showHubSnackBar(
            pageCtx,
            context.l10n.financeBillMissingFields,
            icon: Icons.info_outline_rounded,
            accentColor: AppTheme.primaryAmber,
          );
          return false;
        }
        if (existing != null) {
          state.updateRecurringBill(existing.copyWith(
              title: titleCtrl.text.trim(), estimatedAmount: amt, dueDayOfMonth: dueDay));
          return true;
        }
        state.addRecurringBill(RecurringBill(
          id: state.newUniqueId('bill', state.recurringBills.map((b) => b.id)),
          title: titleCtrl.text.trim(),
          estimatedAmount: amt,
          dueDayOfMonth: dueDay!,
          spaceOwner: state.activeSpace,
        ));
        return true;
      },
      builder: (_, setFormState) => [
        HubFormSection(
          title: context.l10n.financeBillInfoSection,
          children: [
            TextField(
              controller: titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: context.l10n.financeBillName,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration:
                  InputDecoration(labelText: context.l10n.financeBillEstimateVnd),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubSelectField<int>(
              label: context.l10n.financeBillDueDayLabel,
              placeholder: context.l10n.commonChooseDay,
              helperText: context.l10n.financeBillDueHelper,
              value: dueDay,
              leadingIcon: Icons.calendar_today_rounded,
              searchable: false,
              options: List.generate(
                31,
                (i) => HubSelectOption(
                  value: i + 1,
                  label: context.l10n.financeBillDueDayOption((i + 1).toString().padLeft(2, '0')),
                ),
              ),
              onChanged: (v) {
                if (v != null) setFormState(() => dueDay = v);
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQuickLogCard(BuildContext context, FamilyHubState state) {
    return SoftSurfaceCard(
      padding: const EdgeInsets.fromLTRB(
        HubSpacing.md,
        HubSpacing.xs,
        HubSpacing.xs,
        HubSpacing.xs,
      ),
      borderRadius: HubRadius.pillAll,
      child: Row(
        children: [
          const Icon(Icons.bolt_rounded, color: AppTheme.primaryAmber, size: 22),
          const SizedBox(width: HubSpacing.xs),
          Expanded(
            child: TextField(
              controller: _quickLogCtrl,
              decoration: InputDecoration(
                filled: false,
                border: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
                labelText: context.l10n.financeQuickLogLabel,
                hintStyle: TextStyle(
                  fontFamily: AppTheme.fontFamily,
                  fontSize: HubFontSize.small,
                  color: AppTheme.muted(context),
                ),
              ),
              onSubmitted: (_) => _handleQuickLog(state),
            ),
          ),
          IconButton(
            tooltip: context.l10n.financeDetailedEntry,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.tune_rounded, size: 19, color: AppTheme.muted(context)),
            onPressed: () {
              final parsed = FamilyHubState.parseQuickExpense(_quickLogCtrl.text);
              final targetSpace = parsed != null &&
                      parsed.isFamily &&
                      state.canEditFinance(AppSpace.family)
                  ? AppSpace.family
                  : state.activeSpace;
              _showExpenseEditorDialog(
                state,
                existing: parsed == null
                    ? null
                    : ExpenseRecord(
                        id: state.newUniqueId(
                          'exp',
                          state.expenses.map((e) => e.id),
                        ),
                        title: parsed.description,
                        amount: parsed.amount,
                        category: 'Sinh hoạt', // l10n-ignore: saved value
                        isShared: targetSpace == AppSpace.family,
                        date: FamilyHubState.expenseDateStamp(),
                        spaceOwner: targetSpace,
                      ),
              );
            },
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(56, 44),
              padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md),
              shape: RoundedRectangleBorder(
                borderRadius: HubRadius.pillAll,
              ),
            ),
            onPressed: () => _handleQuickLog(state),
            child: Text(context.l10n.commonLog, style: const TextStyle(fontSize: HubFontSize.small)),
          ),
        ],
      ),
    );
  }

  void _onQuickTitleChanged(String text, AppSpace space) {
    if (_qeCategoryManual) return;
    final suggested = suggestFinanceCategory(text, space, income: _qeIncome);
    if (suggested != null && suggested != _qeCategory) {
      setState(() => _qeCategory = suggested);
    }
  }

  String _quickCategory(AppSpace space) {
    final options = financeCategoryOptions(space, income: _qeIncome);
    return options.any((o) => o.value == _qeCategory)
        ? _qeCategory!
        : options.first.value;
  }

  /// Giống ghi nhanh trên điện thoại: khoản chi ở sổ cá nhân có thể mặc định
  /// vào Quỹ chung; khoản thu vẫn ở sổ cá nhân.
  bool _quickRoutesToFamily(FamilyHubState state) =>
      !_qeIncome &&
      state.activeSpace == AppSpace.personal &&
      state.userProfile.defaultExpenseShared &&
      state.canEditFinance(AppSpace.family);

  void _submitQuickEntry(FamilyHubState state) {
    final amount = parseMoney(_qeAmountCtrl.text);
    final title = _qeTitleCtrl.text.trim();
    if (amount <= 0 || title.isEmpty) {
      showHubSnackBar(
        context,
        amount <= 0 ? context.l10n.financeEnterAmount : context.l10n.financeEnterDescription,
        icon: Icons.info_outline_rounded,
        accentColor: AppTheme.primaryAmber,
      );
      (amount <= 0 ? _qeAmountFocus : _qeTitleFocus).requestFocus();
      return;
    }
    final active = state.activeSpace;
    final chosen = _quickCategory(active);
    final space = _quickRoutesToFamily(state) ? AppSpace.family : active;
    // Danh mục theo sổ đích; nếu sổ đích không có thì lấy mục đầu tiên.
    final targetOptions = financeCategoryOptions(space, income: _qeIncome);
    final category = targetOptions.any((o) => o.value == chosen)
        ? chosen
        : targetOptions.first.value;
    final isFamily = space == AppSpace.family;
    final payer = active == AppSpace.family
        ? (_qePayer ?? state.actingDisplayName)
        : state.actingDisplayName;
    final created = ExpenseRecord(
      id: state.newUniqueId('exp', state.expenses.map((e) => e.id)),
      title: title,
      amount: amount,
      category: category,
      isShared: isFamily,
      isIncome: _qeIncome,
      date: FamilyHubState.expenseDateStamp(_qeDate),
      paidBy: isFamily ? payer : '',
      familyId: isFamily ? 'fam-100' : null,
      spaceOwner: space,
    );
    state.addExpense(created);
    HubHaptics.light();
    setState(() {
      _qeAmountCtrl.clear();
      _qeTitleCtrl.clear();
      _qeCategory = chosen;
    });
    _qeAmountFocus.requestFocus();
    showHubSnackBar(
      context,
      context.l10n.financeEntryLogged(title, formatVnd(amount)),
      icon: Icons.check_rounded,
      undoLabel: context.l10n.commonUndo,
      onUndo: () => state.removeExpense(created.id),
    );
  }

  Future<void> _pickQuickDate() async {
    final now = hubNow();
    final today = dateOnly(now);
    final picked = await showDatePicker(
      context: context,
      initialDate: _qeDate == null || _qeDate!.isAfter(today) ? today : _qeDate!,
      firstDate: DateTime(2000),
      lastDate: today,
    );
    if (picked != null && mounted) setState(() => _qeDate = picked);
  }

  Widget _buildQuickEntryRow(BuildContext context, FamilyHubState state) {
    final space = state.activeSpace;
    final isFamily = space == AppSpace.family;
    final options = financeCategoryOptions(space, income: _qeIncome);
    final category = _quickCategory(space);
    final now = hubNow();
    final picked = _qeDate;
    final isToday = picked == null ||
        isSameDay(picked, now);
    final payers = <String>{
      if (state.actingDisplayName.trim().isNotEmpty) state.actingDisplayName.trim(),
      if (isFamily)
        for (final c in state.memberCandidatesForSpace(AppSpace.family,
            includeClanRelatives: false))
          if (c.name.trim().isNotEmpty) c.name.trim(),
    }.toList();
    final payer = _qePayer ?? state.actingDisplayName.trim();

    Widget ordered(double order, Widget child) =>
        FocusTraversalOrder(order: NumericFocusOrder(order), child: child);
    InputDecoration deco(String label, {Widget? suffix}) => InputDecoration(
          labelText: label,
          isDense: true,
          suffixIcon: suffix,
        );
    Widget oneLine(String text) => Text(
          text,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
        );

    final toggle = ordered(
      1,
      SegmentedButton<bool>(
        segments: [
          ButtonSegment(
            value: false,
            label: Text(context.l10n.financeExpenseShort, maxLines: 1, softWrap: false),
          ),
          ButtonSegment(
            value: true,
            label: Text(context.l10n.financeIncomeShort, maxLines: 1, softWrap: false),
          ),
        ],
        selected: {_qeIncome},
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact),
        onSelectionChanged: (s) => setState(() {
          _qeIncome = s.first;
          final next = financeCategoryOptions(space, income: _qeIncome);
          if (!next.any((o) => o.value == _qeCategory)) {
            _qeCategoryManual = false;
            _qeCategory = suggestFinanceCategory(_qeTitleCtrl.text, space,
                    income: _qeIncome) ??
                next.first.value;
          }
        }),
      ),
    );
    final amountField = ordered(
      2,
      TextField(
        key: const ValueKey('fin-qe-amount'),
        controller: _qeAmountCtrl,
        focusNode: _qeAmountFocus,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        decoration: deco(context.l10n.commonAmount),
        onEditingComplete: () {},
        onSubmitted: (_) => _submitQuickEntry(state),
      ),
    );
    final titleField = ordered(
      3,
      TextField(
        key: const ValueKey('fin-qe-title'),
        controller: _qeTitleCtrl,
        focusNode: _qeTitleFocus,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        decoration: deco(context.l10n.financeDescription),
        onChanged: (v) => _onQuickTitleChanged(v, space),
        onEditingComplete: () {},
        onSubmitted: (_) => _submitQuickEntry(state),
      ),
    );
    final categoryField = ordered(
      4,
      InputDecorator(
        decoration: deco(context.l10n.financeCategory),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            key: const ValueKey('fin-qe-category'),
            value: category,
            isDense: true,
            isExpanded: true,
            items: [
              for (final o in options)
                DropdownMenuItem(value: o.value, child: oneLine(o.label)),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _qeCategory = v;
                _qeCategoryManual = true;
              });
            },
          ),
        ),
      ),
    );
    final dateField = ordered(
      5,
      InkWell(
        borderRadius: HubRadius.smAll,
        onTap: _pickQuickDate,
        child: InputDecorator(
          decoration: deco(
            context.l10n.commonDate,
            suffix: const Icon(Icons.calendar_today_rounded, size: 18),
          ),
          child: oneLine(
            isToday ? context.l10n.commonToday : FamilyHubState.expenseDateStamp(picked),
          ),
        ),
      ),
    );
    final payerField = ordered(
      6,
      InputDecorator(
        decoration: deco(_qeIncome ? context.l10n.financeWhoContributed : context.l10n.financeWhoSpent),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            key: const ValueKey('fin-qe-payer'),
            value: payers.contains(payer) ? payer : null,
            isDense: true,
            isExpanded: true,
            items: [
              for (final p in payers)
                DropdownMenuItem(value: p, child: oneLine(p)),
            ],
            onChanged: (v) => setState(() => _qePayer = v),
          ),
        ),
      ),
    );
    final submit = ordered(
      7,
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: AppTheme.primaryEmerald,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 44),
        ),
        onPressed: () => _submitQuickEntry(state),
        child: Text(context.l10n.commonLog, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );

    final routeHint = _quickRoutesToFamily(state)
        ? Text(
            context.l10n.financeRoutesToFamily,
            key: const ValueKey('fin-qe-route-hint'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: HubFontSize.caption,
              color: AppTheme.muted(context),
            ),
          )
        : null;

    const gap = SizedBox(width: HubSpacing.xs);
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.sm),
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isLargeText = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
            final compact = constraints.maxWidth < 420 || isLargeText;
            if (!compact && constraints.maxWidth >= (isFamily ? 960 : 820)) {
              return Row(
                children: [
                  toggle,
                  gap,
                  SizedBox(width: 120, child: amountField),
                  gap,
                  Expanded(child: titleField),
                  gap,
                  SizedBox(width: 168, child: categoryField),
                  gap,
                  SizedBox(width: 136, child: dateField),
                  if (isFamily) ...[gap, SizedBox(width: 190, child: payerField)],
                  if (routeHint != null) ...[gap, routeHint],
                  gap,
                  submit,
                ],
              );
            }
            if (compact) {
              final stackSecondary = isLargeText && constraints.maxWidth < 420;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      toggle,
                      gap,
                      Expanded(child: amountField),
                    ],
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  titleField,
                  const SizedBox(height: HubSpacing.xs),
                  if (isFamily && stackSecondary) ...[
                    categoryField,
                    const SizedBox(height: HubSpacing.xs),
                    payerField,
                  ] else if (isFamily)
                    Row(
                      children: [
                        Expanded(child: categoryField),
                        gap,
                        Expanded(child: payerField),
                      ],
                    )
                  else
                    categoryField,
                  if (routeHint != null) ...[
                    const SizedBox(height: HubSpacing.xs),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: routeHint,
                    ),
                  ],
                  const SizedBox(height: HubSpacing.xs),
                  Row(
                    children: [
                      Expanded(child: dateField),
                      gap,
                      submit,
                    ],
                  ),
                ],
              );
            }
            final firstRow = Row(
              children: [
                toggle,
                gap,
                SizedBox(width: 120, child: amountField),
                gap,
                Expanded(child: titleField),
              ],
            );
            // Cột hẹp (vd. Thu chi trong Sổ tay 1440 có khung phải): tách
            // Ngày + Ghi xuống dòng riêng để Danh mục / Ai chi không bị ép.
            if (isFamily && constraints.maxWidth < 560) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  firstRow,
                  const SizedBox(height: HubSpacing.xs),
                  Row(
                    children: [
                      Expanded(child: categoryField),
                      gap,
                      Expanded(child: payerField),
                    ],
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  Row(
                    children: [
                      Expanded(child: dateField),
                      if (routeHint != null) ...[gap, Flexible(child: routeHint)],
                      gap,
                      submit,
                    ],
                  ),
                ],
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                firstRow,
                const SizedBox(height: HubSpacing.xs),
                Row(
                  children: [
                    Expanded(child: categoryField),
                    gap,
                    SizedBox(width: 136, child: dateField),
                    if (isFamily) ...[gap, Expanded(child: payerField)],
                    if (routeHint != null) ...[gap, Flexible(child: routeHint)],
                    gap,
                    submit,
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildExpenseDetailCard(
    BuildContext context,
    FamilyHubState state,
    ExpenseRecord item,
    bool canEditFinance,
  ) {
    final iconColor = item.isIncome
        ? AppTheme.primaryEmerald
        : (item.isShared ? AppTheme.accentSky : AppTheme.primaryAmber);
    final iconData = item.isIncome
        ? Icons.savings_rounded
        : (item.isShared ? Icons.groups_rounded : Icons.lock_person_rounded);
    final scopeLabel = item.spaceOwner == AppSpace.clan
        ? context.l10n.financeScopeClan
        : (item.isShared ? context.l10n.financeScopeFamily : context.l10n.financeScopePersonal);

    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SoftIconBadge(icon: iconData, color: iconColor, size: 48),
              const SizedBox(width: HubSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontSize: HubFontSize.title,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      '${item.category} • ${item.date}',
                      style: TextStyle(
                        fontSize: HubFontSize.small,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.md),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(HubSpacing.md),
            decoration: BoxDecoration(
              color: AppTheme.subtleBg(context),
              borderRadius: HubRadius.smAll,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  item.isIncome ? context.l10n.financeIncome : context.l10n.financeExpense,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.inkSecondaryOf(context),
                  ),
                ),
                Text(
                  state.maskMoney(
                    '${item.isIncome ? "+" : "-"}${formatVnd(item.amount)}',
                  ),
                  style: TextStyle(
                    fontSize: HubFontSize.heading,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: item.isIncome
                        ? AppTheme.onTintEmerald(context)
                        : AppTheme.ink(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: HubSpacing.sm),
          Wrap(
            spacing: HubSpacing.xs,
            runSpacing: HubSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(
                label: scopeLabel,
                backgroundColor: item.isShared
                    ? AppTheme.tintSky(context)
                    : AppTheme.tintAmber(context),
                textColor: item.isShared
                    ? AppTheme.onTintSky(context)
                    : AppTheme.onTintAmber(context),
              ),
              if (item.paidBy.isNotEmpty)
                StatusPill(
                  label: item.isIncome ? context.l10n.financeContributorLine(item.paidBy) : context.l10n.financeSpenderLine(item.paidBy),
                  backgroundColor: AppTheme.surfaceSecondary(context),
                  textColor: AppTheme.inkSecondaryOf(context),
                ),
            ],
          ),
          if (item.note.isNotEmpty) ...[
            const SizedBox(height: HubSpacing.sm),
            Text(
              context.l10n.financeNoteLine(item.note),
              style: TextStyle(
                fontSize: HubFontSize.small,
                color: AppTheme.inkSecondaryOf(context),
                height: 1.45,
              ),
            ),
          ],
          if (canEditFinance) ...[
            const SizedBox(height: HubSpacing.md),
            if (state.canEditFinance(AppSpace.family) &&
                !item.isShared &&
                !item.isIncome &&
                item.spaceOwner == AppSpace.personal) ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: hubButtonLabel(context.l10n.financePromoteShort),
                  onPressed: () {
                    if (state.promoteExpenseToFamily(item.id)) {
                      HubHaptics.light();
                      showHubSnackBar(
                        context,
                        context.l10n.financePromoted(item.title),
                        icon: Icons.share_rounded,
                      );
                    }
                  },
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: hubButtonLabel(context.l10n.commonEdit),
                    onPressed: () => _showExpenseEditorDialog(state, existing: item),
                  ),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: OutlinedButton.icon(
                    style: hubDangerOutlinedStyle(context),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: hubButtonLabel(context.l10n.commonDelete),
                    onPressed: () async {
                      final confirmed = await confirmDeleteDialog(
                        context,
                        title: context.l10n.financeDeleteConfirmTitle,
                        message: context.l10n.financeDeleteConfirmMessage(item.title),
                        confirmLabel: context.l10n.commonDelete,
                      );
                      if (!confirmed || !mounted) return;
                      deleteWithUndo(
                        context,
                        state: state,
                        message: context.l10n.financeDeleted,
                        delete: () => state.removeExpense(item.id),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _resolveState(context);

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final space = state.activeSpace;
        final spaceExpenses =
            state.expensesInMonth(_month.year, _month.month, space: space);
        final spaceBills = state.billsForSpace(space);
        final summary =
            state.monthSummary(_month.year, _month.month, space: space);
        final prevMonth = DateTime(_month.year, _month.month - 1);
        final prev =
            state.monthSummary(prevMonth.year, prevMonth.month, space: space);
        final now = hubNow();
        final isThisMonth =
            _month.year == now.year && _month.month == now.month;
        final catBudgets = state.categoryBudgetsFor(space);
        final filtered = spaceExpenses.where((e) {
          if (_filter == 'SHARED') return e.isIncome;
          if (_filter == 'PERSONAL') return !e.isIncome;
          return true;
        }).toList();
        final searched = _searchQuery.isEmpty
            ? filtered
            : filtered.where((e) {
                final hay = normalizeVietnamese(
                    '${e.title} ${e.category} ${e.date} ${e.note}');
                return hay.contains(normalizeVietnamese(_searchQuery));
              }).toList();
        final visible = searched.take(_visibleCount).toList();
        final remaining = searched.length - visible.length;

        final incomeTotal = summary.income;
        final budget = incomeTotal > 0
            ? incomeTotal
            : state.spaceSettings(space).monthlyBudget.round();
        final spent = summary.spent;
        final balance = incomeTotal - spent;
        final spentRatio = budget <= 0 ? 0.0 : (spent / budget).clamp(0.0, 1.0);
        final spentPercent = (spentRatio * 100).round();
        final cardHeader = space == AppSpace.clan
            ? context.l10n.financeHeaderClan
            : (space == AppSpace.family
                ? context.l10n.financeHeaderFamily
                : context.l10n.financeHeaderPersonal);

        final categoryMap = {
          for (final c in catBudgets.keys) c: 0,
          ...summary.byCategory,
        };
        final totalAllSpent =
            categoryMap.values.fold<int>(0, (sum, v) => sum + v);
        final sortedCategories = categoryMap.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        final canEditFinance = state.canEditFinance(space);

        // Quick log pinned at the bottom on narrow phones; hidden while searching so the
        // results have the room.
        // Clan money goes through Quỹ họ (rounds, treasurer confirms), not
        // a second ledger here.
        final showQuickBar =
            canEditFinance && !_searchFocus.hasFocus && space != AppSpace.clan;

        List<Widget> buildSummaryAndBills(BuildContext ctx, {bool desktop = false}) => [
              if (!canEditFinance) ...[
                SoftSurfaceCard(
                  padding: const EdgeInsets.all(HubSpacing.sm),
                  color: AppTheme.tintAmber(ctx),
                  border: Border.all(
                    color: AppTheme.primaryAmber.withValues(alpha: 0.45),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.visibility_rounded,
                          size: 18, color: AppTheme.onTintAmber(ctx)),
                      const SizedBox(width: HubSpacing.xs),
                      Expanded(
                        child: Text(
                          context.l10n.financeOnlyManagers,
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.onTintAmber(ctx),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: HubSpacing.sm),
              ],
              if (space == AppSpace.clan) ...[
                Builder(builder: (_) {
                  final open =
                      state.fundCampaigns.where((c) => !c.closed).toList();
                  final waiting = state.canManageFund
                      ? state.pendingFundEntries.length
                      : 0;
                  return HubListGroup(children: [
                    HubListRow(
                      icon: Icons.volunteer_activism_outlined,
                      iconColor: AppTheme.primaryEmerald,
                      title: context.l10n.financeClanFundRounds,
                      subtitle: open.isEmpty
                          ? context.l10n.financeNoOpenRounds
                          : context.l10n.financeOpenRounds(open.length, open.map((c) => c.title).join(', ')),
                      meta: waiting > 0 ? context.l10n.financeWaitingConfirm(waiting) : null,
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => openClanFund(ctx),
                    ),
                  ]);
                }),
                const SizedBox(height: HubSpacing.xs),
                Text(
                  context.l10n.financeClanFundNote,
                  style: TextStyle(
                    fontSize: HubFontSize.caption,
                    color: AppTheme.muted(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.sm),
              ],
              if (!desktop) ...[
              _MonthBar(
                month: _month,
                canGoNext: !isThisMonth,
                compare: _compareLine(state, spent, prev.spent, prevMonth),
                onPrev: () => setState(() {
                  _month = DateTime(_month.year, _month.month - 1);
                  _visibleCount = 20;
                }),
                onNext: () => setState(() {
                  _month = DateTime(_month.year, _month.month + 1);
                  _visibleCount = 20;
                }),
              ),
              const SizedBox(height: HubSpacing.sm),
              ] else if (_compareLine(state, spent, prev.spent, prevMonth) != null) ...[
                Text(
                  _compareLine(state, spent, prev.spent, prevMonth)!,
                  style: HubText.caption(ctx),
                ),
                const SizedBox(height: HubSpacing.xs),
              ],
              // 1. PREMIUM BANKING-STYLE JADE BALANCE CARD
              RepaintBoundary(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: HubRadius.lgAll,
                    gradient: const LinearGradient(
                      colors: [
                        AppTheme.primaryDeepPine,
                        Color(0xFF0D4F4B),
                        AppTheme.primaryEmerald,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: AppTheme.coloredShadow(AppTheme.primaryDeepPine),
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
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                // Flexible: chữ to hoặc máy hẹp thì tiêu đề tự rút gọn.
                                Flexible(
                                  child: Text(
                                    cardHeader,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.78),
                                      fontSize: HubFontSize.caption,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.9,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: HubSpacing.xs),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: HubSpacing.xs,
                                    vertical: HubSpacing.xxs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    borderRadius: HubRadius.pillAll,
                                  ),
                                  child: Text(
                                    context.l10n.financeBudgetUsed(spentPercent),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: HubFontSize.caption,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: HubSpacing.xs),
                            Text(
                              state.maskMoney(
                                formatVnd(incomeTotal > 0 ? balance : spent),
                              ),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.8,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(height: HubSpacing.sm),
                            ClipRRect(
                              borderRadius: HubRadius.pillAll,
                              child: LinearProgressIndicator(
                                value: spentRatio,
                                minHeight: 7,
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.18),
                                valueColor: const AlwaysStoppedAnimation(
                                  Color(0xFFFBBF24),
                                ),
                              ),
                            ),
                            const SizedBox(height: HubSpacing.sm),
                            Row(
                              children: [
                                Expanded(
                                  child: _BalanceStat(
                                    label: incomeTotal > 0
                                        ? context.l10n.financeBudgetIncome
                                        : context.l10n.financeMonthlyLimit,
                                    value: state.maskMoney(
                                      '+${formatVnd(budget)}',
                                    ),
                                    color: const Color(0xFFA7F3D0),
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 28,
                                  color: Colors.white.withValues(alpha: 0.18),
                                ),
                                const SizedBox(width: HubSpacing.sm),
                                Expanded(
                                  child: _BalanceStat(
                                    label: isThisMonth
                                        ? context.l10n.financeSpentThisMonth
                                        : context.l10n.financeSpentMonthN(_month.month),
                                    value: state.maskMoney(
                                      '-${formatVnd(spent)}',
                                    ),
                                    color: const Color(0xFFFDE68A),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (!desktop) ...[
              const SizedBox(height: HubSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.bar_chart_rounded, size: 18),
                      label: hubButtonLabel(context.l10n.financeYearReport),
                      onPressed: () => _showYearReport(state, space, _month.year),
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.table_view_outlined, size: 18),
                      label: hubButtonLabel(context.l10n.financeExportExcel),
                      onPressed: () => _exportYear(state, space, _month.year),
                    ),
                  ),
                ],
              ),
              ],
              if (space == AppSpace.family)
                Builder(builder: (_) {
                  final byPerson = state.monthByPerson(_month.year, _month.month);
                  if (byPerson.isEmpty) return const SizedBox.shrink();
                  final entries = byPerson.entries.toList()
                    ..sort((a, b) => b.value.spent.compareTo(a.value.spent));
                  return Padding(
                    padding: const EdgeInsets.only(top: HubSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SectionHeader(title: context.l10n.financeWhoSpentMonth(_month.month)),
                        const SizedBox(height: HubSpacing.xs),
                        HubListGroup(children: [
                          for (final e in entries)
                            HubListRow(
                              icon: Icons.person_outline_rounded,
                              iconColor: AppTheme.primaryEmerald,
                              title: e.key,
                              subtitle: [
                                if (e.value.spent > 0)
                                  context.l10n.financeSpentAmount(state.maskedVnd(e.value.spent)),
                                if (e.value.income > 0)
                                  context.l10n.financeContributedAmount(state.maskedVnd(e.value.income)),
                              ].join(' · '),
                            ),
                        ]),
                      ],
                    ),
                  );
                }),
              // 3. CATEGORY SPENDING + BUDGETS (DEC-011)
              const SizedBox(height: HubSpacing.md),
              SectionHeader(
                title: context.l10n.financeByCategory,
                actionLabel: canEditFinance ? context.l10n.financeBudget : null,
                onAction: canEditFinance
                    ? () => _showCategoryBudgets(state, space)
                    : null,
              ),
              const SizedBox(height: HubSpacing.xs),
              SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                child: sortedCategories.isEmpty
                    ? Text(
                        context.l10n.financeNoExpenseMonth(_month.month),
                        style: HubText.bodySmall(ctx),
                      )
                    : Column(
                        children: [
                          for (final entry in sortedCategories.take(6))
                            _CategoryBar(
                              name: entry.key,
                              spent: entry.value,
                              budget: catBudgets[entry.key],
                              share: totalAllSpent == 0
                                  ? 0
                                  : entry.value / totalAllSpent,
                              mask: state.maskMoney,
                            ),
                        ],
                      ),
              ),
              // 4. RECURRING BILLS SECTION
              const SizedBox(height: HubSpacing.md),
              () {
                final canManageBills = canEditFinance && space != AppSpace.clan;
                return SectionHeader(
                  title: context.l10n.financeRecurringBills,
                  actionLabel: canManageBills
                      ? context.l10n.financeAddBillAction
                      : null,
                  onAction: canManageBills
                      ? () => _showAddBillDialog(state)
                      : null,
                );
              }(),
              const SizedBox(height: HubSpacing.xs),
              if (spaceBills.isEmpty)
                Text(
                  context.l10n.financeNoBills,
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    color: AppTheme.muted(ctx),
                  ),
                )
              else
                HubListGroup(children: [
                  for (final bill in spaceBills)
                    Builder(builder: (_) {
                      final paid =
                          isThisMonth ? bill.paidThisMonth : bill.paidIn(_month);
                      final due = clampedMonthDay(
                          _month.year, _month.month, bill.dueDayOfMonth);
                      final left =
                          daysBetween(now, due);
                      final late = isThisMonth && !paid && left < 0;
                      final last = bill.lastPaidAmount > 0
                          ? bill.lastPaidAmount
                          : bill.estimatedAmount;
                      return HubListRow(
                        icon: paid
                            ? Icons.check_circle_rounded
                            : Icons.receipt_long_rounded,
                        iconColor: paid
                            ? AppTheme.primaryEmerald
                            : (late
                                ? HubColors.danger(ctx).fg
                                : AppTheme.primaryAmber),
                        title: bill.title,
                        subtitle: paid
                            ? context.l10n.financeBillPaidLine(state.maskedVnd(last))
                            : (late
                                ? context.l10n.financeBillOverdueLine(-left, bill.dueDayOfMonth, state.maskedVnd(last))
                                : context.l10n.financeBillDueLine(bill.dueDayOfMonth, state.maskedVnd(last))),
                        trailing: canEditFinance && isThisMonth
                            ? HubRowAction(
                                label: paid ? context.l10n.financeBillUnpay : context.l10n.financeBillPay,
                                outlined: paid,
                                onPressed: () => paid
                                    ? state.toggleRecurringBillPaid(bill.id)
                                    : _payBill(state, bill),
                              )
                            : null,
                        onTap: () => _showBillDetail(state, bill),
                        swipeId: 'bill-${bill.id}',
                        swipeLeft: canEditFinance
                            ? hubSwipeDelete(
                                context,
                                state: state,
                                message: context.l10n.financeBillDeleted,
                                delete: () => state.removeRecurringBill(bill.id),
                              )
                            : null,
                      );
                    }),
                ]),
            ];

        List<Widget> buildTransactionsSection(BuildContext ctx) =>
            [
              SectionHeader(
                title: context.l10n.financeMonthListTitle(_month.month, filtered.length),
              ),
              const SizedBox(height: HubSpacing.xs),
              HubSegmentedBar<String>(
                value: _filter,
                onChanged: (next) => setState(() {
                  _filter = next;
                  _visibleCount = 20;
                }),
                items: [
                  (value: 'ALL', label: context.l10n.commonAll, icon: null),
                  (value: 'SHARED', label: context.l10n.financeIncome, icon: null),
                  (value: 'PERSONAL', label: context.l10n.financeExpense, icon: null),
                ],
              ),
              if (spaceExpenses.length >= 6) ...[
                const SizedBox(height: HubSpacing.xs),
                TextField(
                  focusNode: _searchFocus,
                  onTapOutside: (_) => _searchFocus.unfocus(),
                  onChanged: (q) => setState(() {
                    _searchQuery = q.trim();
                    _visibleCount = 20;
                  }),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    hintText: context.l10n.financeSearch,
                  ),
                ),
              ],
              const SizedBox(height: HubSpacing.sm),
              if (visible.isEmpty)
                HubEmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: context.l10n.financeNoMatch,
                  subtitle: context.l10n.financeNoMatchHint,
                )
              else
                Column(
                  children: [
                    SoftSurfaceCard(
                      padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
                      child: Column(
                        children: [
                          for (var i = 0; i < visible.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                indent: 68,
                                endIndent: 16,
                                color: AppTheme.divider(ctx),
                              ),
                            HubSwipeRow(
                              swipeId: 'expense-${visible[i].id}',
                              menuTitle: visible[i].title,
                              swipeLeft: state.canEditFinance(visible[i].spaceOwner)
                                  ? hubSwipeDelete(
                                      context,
                                      state: state,
                                      message: context.l10n.financeDeleted,
                                      delete: () => state.removeExpense(visible[i].id),
                                    )
                                  : null,
                              child: _TransactionRow(
                              item: visible[i],
                              displayAmount: state.maskMoney(
                                '${visible[i].isIncome ? "+" : "-"}${formatVnd(visible[i].amount)}',
                              ),
                              onTap: () =>
                                  _showExpenseDetailSheet(state, visible[i]),
                              onPromote: state.canEditFinance(AppSpace.family) &&
                                      visible[i].spaceOwner == AppSpace.personal
                                  ? () {
                                      if (state.promoteExpenseToFamily(
                                          visible[i].id)) {
                                        HubHaptics.light();
                                        showHubSnackBar(
                                          context,
                                          context.l10n
                                              .financePromoted(visible[i].title),
                                          icon: Icons.share_rounded,
                                        );
                                      }
                                    }
                                  : null,
                            ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (remaining > 0)
                      HubLoadMore(
                        remaining: remaining,
                        onPressed: () =>
                            setState(() => _visibleCount += kHubPageSize),
                      ),
                  ],
                ),
            ];

        return LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : HubLayoutScope.availableWidthOf(context);
            final isNarrowStandalone = !widget.embedded &&
                !context.hubUsesSplitView &&
                availableWidth < HubBreakpoints.expanded;

            if (isNarrowStandalone) {
              return Scaffold(
                backgroundColor: Colors.transparent,
                bottomNavigationBar: showQuickBar
                    ? SafeArea(
                        top: false,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            HubSpacing.md,
                            HubSpacing.xs,
                            HubSpacing.md,
                            HubSpacing.sm + MediaQuery.viewInsetsOf(context).bottom,
                          ),
                          child: _buildQuickLogCard(context, state),
                        ),
                      )
                    : null,
                body: ListView(
                  physics: AppTheme.scrollPhysics,
                  padding: hubPagePadding(context, top: 8, bottom: HubSpacing.lg),
                  children: [
                    ...buildSummaryAndBills(context),
                    const SizedBox(height: HubSpacing.md),
                    ...buildTransactionsSection(context),
                  ],
                ),
              );
            }

            // Máy tính (từ 840px, kể cả khi nhúng trong Sổ tay): thanh trên cùng,
            // cột giữa là danh sách có hàng nhập nhanh, khung phải tổng quan / chi tiết.
            final showPanel = HubLedgerLayout.showsPanel(availableWidth);
            final selected = showPanel
                ? spaceExpenses
                    .where((e) => e.id == _selectedExpenseId)
                    .firstOrNull
                : null;
            final canQuickEntry = canEditFinance && space != AppSpace.clan;
            final danger = HubColors.danger(context).fg;
            final incomeColor = AppTheme.onTintEmerald(context);
            void closeDetail() => setState(() => _selectedExpenseId = null);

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
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: context.l10n.commonPrevMonth,
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: () => setState(() {
                            _month = DateTime(_month.year, _month.month - 1);
                            _visibleCount = 20;
                          }),
                        ),
                        Text(
                          context.l10n.financeMonthYear(_month.month.toString().padLeft(2, '0'), _month.year),
                          maxLines: 1,
                          softWrap: false,
                          style: HubText.heading(context),
                        ),
                        IconButton(
                          tooltip: context.l10n.commonNextMonth,
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed: isThisMonth
                              ? null
                              : () => setState(() {
                                    _month = DateTime(_month.year, _month.month + 1);
                                    _visibleCount = 20;
                                  }),
                        ),
                      ],
                    ),
                    HubLedgerStat(
                      label: context.l10n.financeIncomeShort,
                      value: state.maskMoney('+${formatVnd(incomeTotal)}'),
                      color: incomeColor,
                    ),
                    HubLedgerStat(
                      label: context.l10n.financeExpenseShort,
                      value: state.maskMoney('-${formatVnd(spent)}'),
                      color: danger,
                    ),
                    HubLedgerStat(
                      label: context.l10n.financeRemaining,
                      value: balance < 0 ? '-${state.maskedVnd(-balance)}' : state.maskedVnd(balance),
                      color: balance < 0 ? danger : null,
                    ),
                  ],
                ),
                Wrap(
                  spacing: HubSpacing.xs,
                  runSpacing: HubSpacing.xs,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.bar_chart_rounded, size: 18),
                      label: hubButtonLabel(context.l10n.financeYearReport),
                      onPressed: () => _showYearReport(state, space, _month.year),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.table_view_outlined, size: 18),
                      label: hubButtonLabel(context.l10n.financeExportExcel),
                      onPressed: () => _exportYear(state, space, _month.year),
                    ),
                    if (canQuickEntry)
                      Tooltip(
                        message: context.l10n.financeDetailedEntry,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.primaryEmerald,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: hubButtonLabel(context.l10n.financeAddEntry),
                          onPressed: () => _showExpenseEditorDialog(state),
                        ),
                      ),
                  ],
                ),
              ],
            );

            final segmented = HubSegmentedBar<String>(
              value: _filter,
              onChanged: (next) => setState(() {
                _filter = next;
                _visibleCount = 20;
              }),
              items: [
                (value: 'ALL', label: context.l10n.commonAll, icon: null),
                (value: 'SHARED', label: context.l10n.financeIncome, icon: null),
                (value: 'PERSONAL', label: context.l10n.financeExpense, icon: null),
              ],
            );
            final search = TextField(
              focusNode: _searchFocus,
              onChanged: (q) => setState(() {
                _searchQuery = q.trim();
                _visibleCount = 20;
              }),
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search_rounded, size: 19),
                hintText: context.l10n.financeSearch,
              ),
            );
            final filterRow = LayoutBuilder(
              builder: (context, c) => c.maxWidth < 560
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [segmented, const SizedBox(height: HubSpacing.xs), search],
                    )
                  : Row(
                      children: [
                        SizedBox(width: 320, child: segmented),
                        const SizedBox(width: HubSpacing.sm),
                        Expanded(child: search),
                      ],
                    ),
            );

            final listView = ListView(
              key: const ValueKey('fin-tx-list'),
              physics: AppTheme.scrollPhysics,
              padding: const EdgeInsets.fromLTRB(
                HubSpacing.lg,
                0,
                HubSpacing.lg,
                HubSpacing.lg,
              ),
              children: [
                if (visible.isEmpty)
                  HubEmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: context.l10n.financeNoMatch,
                    subtitle: context.l10n.financeNoMatchHint,
                  )
                else
                  SoftSurfaceCard(
                    padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
                    child: Column(
                      children: [
                        for (var i = 0; i < visible.length; i++) ...[
                          if (i > 0)
                            Divider(height: 1, color: AppTheme.divider(context)),
                          _DesktopTransactionRow(
                            item: visible[i],
                            isSelected: selected?.id == visible[i].id,
                            displayAmount: state.maskMoney(
                              '${visible[i].isIncome ? "+" : "-"}${formatVnd(visible[i].amount)}',
                            ),
                            onTap: () {
                              if (!showPanel) {
                                _showExpenseDetailSheet(state, visible[i]);
                                return;
                              }
                              setState(() => _selectedExpenseId = visible[i].id);
                              _panelFocus.requestFocus();
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                if (remaining > 0)
                  HubLoadMore(
                    remaining: remaining,
                    onPressed: () => setState(() => _visibleCount += kHubPageSize),
                  ),
                if (!showPanel) ...[
                  const SizedBox(height: HubSpacing.lg),
                  ...buildSummaryAndBills(context, desktop: true),
                ],
              ],
            );

            final center = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    HubSpacing.lg,
                    HubSpacing.md,
                    HubSpacing.lg,
                    HubSpacing.sm,
                  ),
                  child: filterRow,
                ),
                if (canQuickEntry)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      HubSpacing.lg,
                      0,
                      HubSpacing.lg,
                      HubSpacing.sm,
                    ),
                    child: _buildQuickEntryRow(context, state),
                  ),
                Expanded(child: listView),
              ],
            );

            final panel = !showPanel
                ? null
                : Focus(
                    focusNode: _panelFocus,
                    child: selected == null
                        ? ListView(
                            physics: AppTheme.scrollPhysics,
                            padding: const EdgeInsets.all(HubSpacing.md),
                            children: buildSummaryAndBills(context, desktop: true),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              HubLedgerPanelHeader(
                                title: context.l10n.financeDetailTitle,
                                onClose: closeDetail,
                              ),
                              Expanded(
                                child: ListView(
                                  physics: AppTheme.scrollPhysics,
                                  padding: const EdgeInsets.fromLTRB(
                                    HubSpacing.md,
                                    HubSpacing.xs,
                                    HubSpacing.md,
                                    HubSpacing.lg,
                                  ),
                                  children: [
                                    _buildExpenseDetailCard(
                                      context,
                                      state,
                                      selected,
                                      canEditFinance,
                                    ),
                                  ],
                                ),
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
          },
        );
      },
    );
  }

  String? _compareLine(
      FamilyHubState state, int spent, int prevSpent, DateTime prevMonth) {
    if (prevSpent == 0) return null;
    final diff = spent - prevSpent;
    if (diff == 0) return context.l10n.financeCompareSame(prevMonth.month);
    final amount = state.maskedVnd(diff.abs());
    return diff > 0
        ? context.l10n.financeCompareMore(prevMonth.month, amount)
        : context.l10n.financeCompareLess(prevMonth.month, amount);
  }

  void _showCategoryBudgets(FamilyHubState state, AppSpace space) {
    if (!state.canEditFinance(space)) return;
    final categories = [
      for (final o in financeCategoryOptions(space, income: false)) o.value,
    ];
    final current = state.categoryBudgetsFor(space);
    final ctrls = {
      for (final c in {...categories, ...current.keys})
        c: TextEditingController(
            text: current[c] == null ? '' : '${current[c]}'),
    };
    openFullScreenForm(
      context: context,
      title: context.l10n.financeCategoryBudgets,
      saveLabel: context.l10n.commonSave,
      onSave: (pageCtx, _) {
        for (final e in ctrls.entries) {
          final v = parseMoney(e.value.text);
          if (v != (current[e.key] ?? 0)) {
            state.setCategoryBudget(e.key, v, space: space);
          }
        }
        return true;
      },
      builder: (ctx, setForm) => [
        HubFormSection(
          title: context.l10n.financeMonthlyMax,
          children: [
            Text(
              context.l10n.financeBudgetHint,
              style: HubText.caption(ctx),
            ),
            HubGap.sm,
            for (final e in ctrls.entries) ...[
              TextField(
                controller: e.value,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: e.key,
                  suffixText: vndSign,
                ),
              ),
              HubGap.sm,
            ],
          ],
        ),
      ],
    );
  }
}

/// Spent vs budget: green, amber from 80%, red when over (DEC-011).
enum BudgetLevel { ok, near, over }

BudgetLevel budgetLevel(int spent, int budget) {
  if (budget <= 0) return BudgetLevel.ok;
  if (spent > budget) return BudgetLevel.over;
  if (spent >= budget * 0.8) return BudgetLevel.near;
  return BudgetLevel.ok;
}

class _MonthBar extends StatelessWidget {
  final DateTime month;
  final bool canGoNext;
  final String? compare;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  const _MonthBar({
    required this.month,
    required this.canGoNext,
    required this.compare,
    required this.onPrev,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: context.l10n.commonPrevMonth,
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: onPrev,
        ),
        Expanded(
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(context.l10n.financeMonthYear('${month.month}', month.year),
                    style: HubText.heading(context)),
              ),
              if (compare != null)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(compare!, style: HubText.caption(context)),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: context.l10n.commonNextMonth,
          icon: const Icon(Icons.chevron_right_rounded),
          onPressed: canGoNext ? onNext : null,
        ),
      ],
    );
  }
}

class _CategoryBar extends StatelessWidget {
  final String name;
  final int spent;
  final int? budget;
  final double share;
  final String Function(String) mask;

  const _CategoryBar({
    required this.name,
    required this.spent,
    required this.budget,
    required this.share,
    required this.mask,
  });

  @override
  Widget build(BuildContext context) {
    final b = budget;
    final level = b == null ? null : budgetLevel(spent, b);
    final role = switch (level) {
      BudgetLevel.over => HubColors.danger(context),
      BudgetLevel.near => HubColors.warning(context),
      BudgetLevel.ok => HubColors.success(context),
      null => null,
    };
    final value = b == null || b == 0 ? share : (spent / b).clamp(0.0, 1.0);
    final right = b == null
        ? '${mask(formatVnd(spent))} (${(share * 100).round()}%)'
        : '${mask(formatVndDigits(spent))} / ${mask(formatVnd(b))}';
    return Padding(
      padding: const EdgeInsets.only(bottom: HubSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink(context),
                  ),
                ),
              ),
              Flexible(
                flex: 2,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    right,
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w700,
                      color: role?.fg ?? AppTheme.inkSecondaryOf(context),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.xxs),
          ClipRRect(
            borderRadius: HubRadius.pillAll,
            child: LinearProgressIndicator(
              value: value,
              minHeight: 6,
              backgroundColor: AppTheme.surfaceSecondary(context),
              valueColor: AlwaysStoppedAnimation(role?.fg ?? AppTheme.accentSky),
            ),
          ),
          if (level == BudgetLevel.over)
            Padding(
              padding: const EdgeInsets.only(top: HubSpacing.xxs),
              child: Text(
                context.l10n.financeOverBudget(mask(formatVnd(spent - b!))),
                style: HubText.caption(context).copyWith(color: role!.fg),
              ),
            ),
        ],
      ),
    );
  }
}

class _BalanceStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _BalanceStat({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: HubFontSize.caption,
            color: Colors.white.withValues(alpha: 0.72),
          ),
        ),
        const SizedBox(height: HubSpacing.xxs),
        Text(
          value,
          style: TextStyle(
            fontSize: HubFontSize.small,
            fontWeight: FontWeight.w700,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _TransactionRow extends StatelessWidget {
  final ExpenseRecord item;
  final String displayAmount;
  final VoidCallback onTap;
  final VoidCallback? onPromote;

  const _TransactionRow({
    required this.item,
    required this.displayAmount,
    required this.onTap,
    required this.onPromote,
  });

  @override
  Widget build(BuildContext context) {
    final iconColor = item.isIncome
        ? AppTheme.primaryEmerald
        : (item.isShared ? AppTheme.accentSky : AppTheme.primaryAmber);
    final iconData = item.isIncome
        ? Icons.savings_rounded
        : (item.isShared ? Icons.groups_rounded : Icons.lock_person_rounded);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(HubSpacing.md),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SoftIconBadge(icon: iconData, color: iconColor),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: HubFontSize.body,
                          height: 1.3,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.xxs),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${item.category} • ${item.date}',
                              style: TextStyle(
                                fontSize: HubFontSize.caption,
                                color: AppTheme.muted(context),
                              ),
                            ),
                          ),
                          const SizedBox(width: HubSpacing.xs),
                          Text(
                            displayAmount,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: HubFontSize.small,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: item.isIncome
                                  ? AppTheme.onTintEmerald(context)
                                  : AppTheme.ink(context),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (!item.isShared && !item.isIncome) ...[
              const SizedBox(height: HubSpacing.xs),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm, vertical: HubSpacing.xs),
                decoration: BoxDecoration(
                  color: AppTheme.tintAmber(context),
                  borderRadius: HubRadius.xsAll,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      context.l10n.financePrivateExpense,
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        color: AppTheme.onTintAmber(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (onPromote != null)
                      Semantics(
                        container: true,
                        button: true,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: onPromote,
                            child: Row(
                              children: [
                                Icon(Icons.share_rounded,
                                    size: 14, color: AppTheme.onTintEmerald(context)),
                                const SizedBox(width: HubSpacing.xxs),
                                Text(
                                  context.l10n.financePromoteShort,
                                  style: TextStyle(
                                    fontSize: HubFontSize.caption,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.onTintEmerald(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Categories for a space, for spending or for income.
List<HubSelectOption<String>> financeCategoryOptions(AppSpace space, {required bool income, AppLocalizations? l10n}) {
  final t = l10n ?? appL10n;
  HubSelectOption<String> o(String v, String sub, IconData icon, Color c) =>
      HubSelectOption(value: v, label: v, subtitle: sub, icon: icon, color: c);
  if (space == AppSpace.clan) {
    return income
        ? [
            o('Đóng góp theo đinh/hộ', t.financeCatDescClanPerHead, Icons.groups_outlined, AppTheme.primaryEmerald), // l10n-ignore: saved value
            o('Công đức', t.financeCatDescMerit, Icons.volunteer_activism_outlined, AppTheme.primaryAmber), // l10n-ignore: saved value
            o('Tài trợ', t.financeCatDescSponsor, Icons.handshake_outlined, AppTheme.accentSky), // l10n-ignore: saved value
            o('Thu khác', t.financeCatDescClanOtherIncome, Icons.add_card_outlined, AppTheme.inkMuted), // l10n-ignore: saved value
          ]
        : [
            o('Lễ giỗ & cúng tế', t.financeCatDescRites, Icons.local_fire_department_outlined, AppTheme.primaryAmberDark), // l10n-ignore: saved value
            o('Tu sửa từ đường', t.financeCatDescShrine, Icons.construction_outlined, AppTheme.loveRose), // l10n-ignore: saved value
            o('Khuyến học', t.financeCatDescStudyAward, Icons.emoji_events_outlined, AppTheme.primaryAmber), // l10n-ignore: saved value
            o('Hiếu hỉ', t.financeCatDescClanCeremony, Icons.favorite_outline_rounded, AppTheme.accentIndigo), // l10n-ignore: saved value
            o('Họp họ', t.financeCatDescClanMeeting, Icons.forum_outlined, AppTheme.accentSky), // l10n-ignore: saved value
            o('Chi khác', t.financeCatDescClanOtherExpense, Icons.more_horiz_rounded, AppTheme.inkMuted), // l10n-ignore: saved value
          ];
  }
  if (income) {
    return [
      o('Lương', t.financeCatDescSalary, Icons.work_outline_rounded, AppTheme.primaryEmeraldDark), // l10n-ignore: saved value
      if (space == AppSpace.family)
        o('Quỹ chung', t.financeCatDescSharedFund, Icons.groups_outlined, AppTheme.accentSky), // l10n-ignore: saved value
      o('Thưởng', t.financeCatDescBonus, Icons.card_giftcard_outlined, AppTheme.primaryAmber), // l10n-ignore: saved value
      o('Thu khác', t.financeCatDescOtherIncome, Icons.add_card_outlined, AppTheme.inkMuted), // l10n-ignore: saved value
    ];
  }
  return [
    o('Sinh hoạt', t.financeCatDescLiving, Icons.shopping_basket_outlined, AppTheme.primaryEmerald), // l10n-ignore: saved value
    o('Hóa đơn', t.financeCatDescBills, Icons.receipt_long_outlined, AppTheme.primaryAmberDark), // l10n-ignore: saved value
    o('Y tế', t.financeCatDescHealth, Icons.medical_services_outlined, AppTheme.loveRose), // l10n-ignore: saved value
    o('Học tập', t.financeCatDescStudy, Icons.school_outlined, AppTheme.accentIndigo), // l10n-ignore: saved value
    o('Mua sắm', t.financeCatDescShopping, Icons.shopping_bag_outlined, AppTheme.accentSky), // l10n-ignore: saved value
    o('Trả nợ', t.financeCatDescDebt, Icons.credit_card_outlined, AppTheme.inkMuted), // l10n-ignore: saved value
    o('Xe cộ', t.financeCatDescVehicle, Icons.directions_car_outlined, AppTheme.accentSky), // l10n-ignore: saved value
    if (space == AppSpace.family)
      o('Hiếu hỉ', t.financeCatDescCeremony, Icons.favorite_outline_rounded, AppTheme.primaryAmber), // l10n-ignore: saved value
    if (space == AppSpace.personal)
      o('Cá nhân', t.financeCatDescPersonal, Icons.person_outline_rounded, AppTheme.accentIndigo), // l10n-ignore: saved value
    o('Kế hoạch', t.financeCatDescPlan, Icons.flag_outlined, AppTheme.accentViolet), // l10n-ignore: saved value
    o('Chi khác', t.financeCatDescOtherExpense, Icons.more_horiz_rounded, AppTheme.inkMuted), // l10n-ignore: saved value
  ];
}

/// Một dòng giao dịch trên máy tính: ngày, nội dung, danh mục, người chi,
/// số tiền căn phải (chi đỏ, thu xanh), có hiệu ứng khi rê chuột.
class _DesktopTransactionRow extends StatelessWidget {
  final ExpenseRecord item;
  final String displayAmount;
  final bool isSelected;
  final VoidCallback onTap;

  const _DesktopTransactionRow({
    required this.item,
    required this.displayAmount,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final iconColor = item.isIncome
        ? AppTheme.primaryEmerald
        : (item.isShared ? AppTheme.accentSky : AppTheme.primaryAmber);
    final iconData = item.isIncome
        ? Icons.savings_rounded
        : (item.isShared ? Icons.groups_rounded : Icons.lock_person_rounded);
    final meta = [
      item.category,
      if (item.paidBy.isNotEmpty)
        item.isIncome ? context.l10n.financeContributorLine(item.paidBy) : context.l10n.financeSpenderLine(item.paidBy),
      if (!item.isShared && !item.isIncome && item.spaceOwner == AppSpace.family)
        context.l10n.financePrivate,
    ].join(' · ');
    return Material(
      color: isSelected
          ? AppTheme.tintSurface(context, iconColor)
          : Colors.transparent,
      child: HubClickable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: HubSpacing.md,
            vertical: HubSpacing.sm,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 84,
                child: Text(
                  item.date,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: HubFontSize.caption,
                    color: AppTheme.muted(context),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              SoftIconBadge(icon: iconData, color: iconColor, size: 34),
              const SizedBox(width: HubSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: HubFontSize.body,
                        color: AppTheme.ink(context),
                      ),
                    ),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: HubSpacing.sm),
              Text(
                displayAmount,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: HubFontSize.small,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: item.isIncome
                      ? AppTheme.onTintEmerald(context)
                      : HubColors.danger(context).fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Gợi ý danh mục theo nội dung (không dấu, khớp theo từ). Trả về null nếu
/// không đoán được hoặc danh mục không có trong không gian này.
String? suggestFinanceCategory(String title, AppSpace space, {required bool income}) {
  if (space == AppSpace.clan) return null;
  final words = normalizeVietnamese(title)
      .split(RegExp(r'[^a-z0-9]+'))
      .where((w) => w.isNotEmpty)
      .join(' ');
  if (words.isEmpty) return null;
  final padded = ' $words ';
  // Chỉ dùng cụm từ rõ nghĩa; tránh từ một âm tiết dễ nhầm (vở/vợ, chợ/cho,
  // quần/quán, áo, cá/cà, mạng, điện...).
  const expenseRules = <String, List<String>>{
    'Xe cộ': ['do xang', 'tien xang', 'sac xe', 'sac dien', 'gui xe', 'rua xe', 'bao duong', 'sua xe', 'thay dau', 'thue pin', 've xe'], // l10n-ignore: saved value
    'Hóa đơn': ['tien dien', 'hoa don dien', 'tien nuoc', 'internet', 'wifi', 'tien mang', 'cuoc mang', 'tien gas', 'truyen hinh', 'hoa don', 'phi dich vu', 'phi quan ly', 'cuoc dien thoai'], // l10n-ignore: saved value
    'Y tế': ['tien thuoc', 'mua thuoc', 'thuoc men', 'kham benh', 'di kham', 'benh vien', 'vien phi', 'nha khoa', 'bac si'], // l10n-ignore: saved value
    'Học tập': ['hoc phi', 'hoc them', 'tien hoc', 'sach vo', 'vo viet', 'sach giao khoa', 'dung cu hoc tap'], // l10n-ignore: saved value
    'Trả nợ': ['tra no', 'tra gop'], // l10n-ignore: saved value
    'Hiếu hỉ': ['dam cuoi', 'an cuoi', 'mung cuoi', 'dam gio', 'dam hieu', 'phung vieng', 'tham om'], // l10n-ignore: saved value
    'Mua sắm': ['quan ao', 'mua ao', 'giay dep', 'mua giay', 'my pham', 'tui xach'], // l10n-ignore: saved value
    'Sinh hoạt': ['di cho', 'sieu thi', 'an uong', 'do an', 'an sang', 'an trua', 'an toi', 'an quan', 'ca phe', 'tra sua', 'bim sua', 'sua bot', 'rau cu', 'thit', 'gao'], // l10n-ignore: saved value
  };
  const incomeRules = <String, List<String>>{
    'Lương': ['luong', 'tien luong'], // l10n-ignore: saved value
    'Thưởng': ['tien thuong', 'thuong tet', 'li xi'], // l10n-ignore: saved value
    'Quỹ chung': ['gop quy', 'quy chung'], // l10n-ignore: saved value
  };
  final allowed = {
    for (final o in financeCategoryOptions(space, income: income)) o.value,
  };
  for (final rule in (income ? incomeRules : expenseRules).entries) {
    if (!allowed.contains(rule.key)) continue;
    if (rule.value.any((kw) => padded.contains(' $kw '))) return rule.key;
  }
  return null;
}
