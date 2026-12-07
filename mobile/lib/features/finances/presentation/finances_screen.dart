import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../../core/services/platform_file_share.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/utils/money_format.dart';
import '../../clan_fund/presentation/clan_fund_screen.dart';
import '../../../core/utils/hub_clock.dart';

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
    super.dispose();
  }

  void _handleQuickLog(FamilyHubState state) {
    final parsed = FamilyHubState.parseQuickExpense(_quickLogCtrl.text);
    if (parsed == null) {
      showHubSnackBar(
        context,
        'Thiếu số tiền, ví dụ "sữa 250k".',
        icon: Icons.bolt_rounded,
        accentColor: AppTheme.primaryAmber,
      );
      return;
    }

    final targetSpace = parsed.isFamily
        ? AppSpace.family
        : (state.activeSpace == AppSpace.clan
            ? AppSpace.clan
            : (state.userProfile.defaultExpenseShared
                ? AppSpace.family
                : state.activeSpace));

    final created = ExpenseRecord(
      id: state.newUniqueId('exp', state.expenses.map((e) => e.id)),
      title: parsed.description,
      amount: parsed.amount,
      category: targetSpace == AppSpace.clan
          ? 'Lễ giỗ & cúng tế'
          : 'Sinh hoạt',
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
      'Đã ghi chi ${parsed.description} (${formatVndDigits(parsed.amount)} đ)',
      icon: Icons.bolt_rounded,
      undoLabel: 'Sửa chi tiết',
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
                        tooltip: 'Đóng',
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
                        item.isIncome ? 'Khoản Thu / Ngân sách' : 'Khoản chi',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppTheme.inkSecondaryOf(ctx),
                        ),
                      ),
                      Text(
                        state.maskMoney(
                          '${item.isIncome ? "+" : "-"}${formatVndDigits(item.amount)} đ',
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
                      'Phạm vi hiển thị: ',
                      style: TextStyle(
                        fontSize: HubFontSize.small,
                        color: AppTheme.muted(ctx),
                      ),
                    ),
                    StatusPill(
                      label: item.spaceOwner == AppSpace.clan
                          ? 'Quỹ dòng họ'
                          : (item.isShared
                              ? 'Quỹ chung Gia đình'
                              : 'Chỉ riêng Sổ Cá nhân'),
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
                    'Ghi chú: ${item.note}',
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      color: AppTheme.inkSecondaryOf(ctx),
                      height: 1.45,
                    ),
                  ),
                ],
                const SizedBox(height: HubSpacing.md),
                if (canEditFinance &&
                    !item.isShared &&
                    !item.isIncome &&
                    item.spaceOwner != AppSpace.clan) ...[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: const Text('Đưa vào Quỹ Chung Gia Đình'),
                      onPressed: () {
                        state.promoteExpenseToFamily(item.id);
                        Navigator.pop(ctx);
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
                          label: hubButtonLabel('Chỉnh sửa'),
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
                          label: hubButtonLabel('Xóa'),
                          onPressed: () async {
                            deleteWithUndo(
                              ctx,
                              state: state,
                              message: 'Đã xoá giao dịch.',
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
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final amountCtrl = TextEditingController(
      text: existing != null ? '${existing.amount}' : '',
    );
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    bool isIncome = existing?.isIncome ?? false;
    final editSpace = existing?.spaceOwner ?? state.activeSpace;
    List<HubSelectOption<String>> optionsNow() =>
        financeCategoryOptions(editSpace, income: isIncome);
    String category = existing != null &&
            optionsNow().any((o) => o.value == existing.category)
        ? existing.category
        : optionsNow().first.value;
    bool isShared =
        existing?.isShared ?? (state.activeSpace != AppSpace.personal);
    String date = existing == null
        ? FamilyHubState.expenseDateStamp()
        : FamilyHubState.expenseDateStamp(FamilyHubState.parseExpenseDate(existing.date));
    List<String> payerIds = const [];
    String payer = existing?.paidBy ?? (editSpace == AppSpace.family ? state.actingDisplayName : '');

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm thu / chi' : 'Chỉnh sửa giao dịch',
      accentColor: AppTheme.primaryEmeraldDark,
      deleteLabel: existing != null ? 'Xóa giao dịch này' : null,
      onDelete:
          existing != null ? () => state.removeExpense(existing.id) : null,
      onSave: (pageCtx, _) {
        final amt = int.tryParse(
              amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
            ) ??
            0;
        if (titleCtrl.text.trim().isEmpty || amt <= 0) {
          showHubSnackBar(pageCtx, 'Nhập nội dung và số tiền.');
          return false;
        }

        if (existing == null) {
          final targetSpace = state.activeSpace == AppSpace.clan
              ? AppSpace.clan
              : (isShared ? AppSpace.family : AppSpace.personal);
          state.addExpense(ExpenseRecord(
            id: state.newUniqueId('exp', state.expenses.map((e) => e.id)),
            title: titleCtrl.text.trim(),
            amount: amt,
            category: category,
            isShared: targetSpace == AppSpace.family,
            isIncome: isIncome,
            date: date,
            note: noteCtrl.text.trim(),
            familyId: targetSpace == AppSpace.family ? 'fam-100' : null,
            spaceOwner: targetSpace,
            paidBy: targetSpace == AppSpace.family ? payer : '',
          ));
        } else {
          state.updateExpense(existing.copyWith(
            title: titleCtrl.text.trim(),
            amount: amt,
            category: category,
            isShared: isShared,
            isIncome: isIncome,
            date: date,
            note: noteCtrl.text.trim(),
            familyId: isShared ? 'fam-100' : null,
            paidBy: isShared ? payer : '',
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Loại & Số tiền',
          children: [
            HubSegmentedBar<bool>(
              items: const [
                (value: false, label: 'Khoản chi', icon: null),
                (value: true, label: 'Khoản thu', icon: null),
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
              decoration: const InputDecoration(
                labelText: 'Số tiền (VNĐ)',
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nội dung',
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubSelectField<String>(
              label: 'Danh mục',
              sheetTitle: 'Chọn danh mục Thu / Chi',
              value: category,
              options: optionsNow(),
              onChanged: (v) {
                if (v != null) setFormState(() => category = v);
              },
            ),
            const SizedBox(height: HubSpacing.sm),
            HubDatePickerField(
              label: 'Ngày',
              value: date,
              showQuickChips: true,
              onChanged: (v) => setFormState(() => date = v),
            ),
            if (isShared && state.activeSpace == AppSpace.family) ...[
              const SizedBox(height: HubSpacing.sm),
              HubMemberPicker(
                state: state,
                space: AppSpace.family,
                label: isIncome ? 'Ai góp / ai nhận' : 'Ai chi',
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
          title: 'Ghi chú & Quyền chia sẻ',
          children: [
            TextField(
              controller: noteCtrl,
              maxLines: 4,
              minLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Ghi chú',
                alignLabelWithHint: true,
              ),
            ),
            if (state.activeSpace != AppSpace.clan) ...[
              const SizedBox(height: HubSpacing.xs),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Lưu vào Quỹ Chung Gia Đình'),
                subtitle: const Text('Tắt thì lưu vào sổ cá nhân'),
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
      title: 'Đóng ${bill.title}',
      saveLabel: 'Đã đóng',
      accentColor: AppTheme.primaryEmeraldDark,
      onSave: (pageCtx, _) {
        final amt = int.tryParse(ctrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
        if (amt <= 0) {
          showHubSnackBar(pageCtx, 'Nhập số tiền đã đóng.');
          return false;
        }
        state.toggleRecurringBillPaid(bill.id, amount: amt);
        return true;
      },
      builder: (pageCtx, _) => [
        HubFormSection(
          title: 'Tháng ${hubNow().month}',
          children: [
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Số tiền tháng này', suffixText: 'đ'),
            ),
            const SizedBox(height: HubSpacing.xs),
            Text('Ghi vào Thu chi, nhóm "Hoá đơn". Tháng sau app nhắc lại trước 3 ngày.',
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
      subtitle: bill.paidThisMonth ? 'Đã đóng tháng này' : 'Chưa đóng tháng này',
      lines: [
        HubDetailLine(Icons.event_rounded, 'Hạn', 'Ngày ${bill.dueDayOfMonth} hằng tháng'),
        HubDetailLine(Icons.payments_outlined, 'Ước tính', '${formatVndDigits(bill.estimatedAmount)} đ'),
        if (bill.lastPaidAmount > 0)
          HubDetailLine(Icons.history_rounded, 'Lần đóng gần nhất', '${formatVndDigits(bill.lastPaidAmount)} đ'),
      ],
      onEdit: canEdit ? () => _showAddBillDialog(state, existing: bill) : null,
      onDelete: canEdit
          ? () => deleteWithUndo(context,
              state: state, message: 'Đã xoá hoá đơn.', delete: () => state.removeRecurringBill(bill.id))
          : null,
    );
  }

  void _showYearReport(FamilyHubState state, AppSpace space, int year) {
    final r = state.yearReport(year, space: space);
    final cats = r.byCategory.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    String money(int v) => state.maskMoney('${formatVndDigits(v)} đ');
    showHubDetailSheet(
      context,
      icon: Icons.bar_chart_rounded,
      accent: AppTheme.primaryEmerald,
      title: 'Năm $year',
      subtitle: 'Thu ${money(r.income)} · Chi ${money(r.spent)} · Còn ${money(r.income - r.spent)}',
      lines: [
        for (var m = 0; m < 12; m++)
          if (r.months[m].income > 0 || r.months[m].spent > 0)
            HubDetailLine(Icons.calendar_month_outlined, 'Tháng ${m + 1}',
                'Thu ${money(r.months[m].income)} · Chi ${money(r.months[m].spent)}'),
        for (final c in cats.take(8))
          HubDetailLine(Icons.category_outlined, c.key,
              '${money(c.value)} (${r.spent == 0 ? 0 : (c.value * 100 / r.spent).round()}%)'),
      ],
    );
  }

  Future<void> _exportYear(FamilyHubState state, AppSpace space, int year) async {
    final csv = state.expensesCsv(year, space: space);
    await PlatformFileShare.shareGeneratedFile(
      bytes: Uint8List.fromList(utf8.encode(csv)),
      fileName: 'thu_chi_${space.name}_$year.csv',
      mimeType: 'text/csv',
      subject: 'Thu chi năm $year (mở bằng Excel)',
    );
  }

  void _showAddBillDialog(FamilyHubState state, {RecurringBill? existing}) {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final amtCtrl = TextEditingController(text: existing == null ? '' : '${existing.estimatedAmount}');
    int? dueDay = existing?.dueDayOfMonth;

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm hoá đơn định kỳ' : 'Sửa hoá đơn',
      accentColor: AppTheme.primaryAmberDark,
      onSave: (pageCtx, _) {
        final amt = int.tryParse(
              amtCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
            ) ??
            0;
        if (titleCtrl.text.trim().isEmpty || amt <= 0 || dueDay == null) {
          showHubSnackBar(
            pageCtx,
            'Nhập tên hoá đơn, số tiền ước tính và ngày đóng.',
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
          id: 'bill_${hubNow().millisecondsSinceEpoch}',
          title: titleCtrl.text.trim(),
          estimatedAmount: amt,
          dueDayOfMonth: dueDay!,
          spaceOwner: state.activeSpace,
        ));
        return true;
      },
      builder: (_, setFormState) => [
        HubFormSection(
          title: 'Thông tin hóa đơn hàng tháng',
          children: [
            TextField(
              controller: titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Tên hóa đơn',
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration:
                  const InputDecoration(labelText: 'Số tiền ước tính (VNĐ)'),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubSelectField<int>(
              label: 'Ngày đóng hằng tháng',
              placeholder: 'Chọn ngày',
              helperText: 'Hạn đóng hiện trong Lịch, nhắc trước 3 ngày',
              value: dueDay,
              leadingIcon: Icons.calendar_today_rounded,
              searchable: false,
              options: List.generate(
                31,
                (i) => HubSelectOption(
                  value: i + 1,
                  label: 'Ngày ${(i + 1).toString().padLeft(2, '0')} hàng tháng',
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
                labelText: 'Ghi nhanh khoản chi',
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
            tooltip: 'Thu / chi chi tiết',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.tune_rounded, size: 19, color: AppTheme.muted(context)),
            onPressed: () {
              final parsed = FamilyHubState.parseQuickExpense(_quickLogCtrl.text);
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
                        category: 'Sinh hoạt',
                        isShared:
                            parsed.isFamily || state.activeSpace == AppSpace.family,
                        date: FamilyHubState.expenseDateStamp(),
                        spaceOwner: state.activeSpace,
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
            child: const Text('Ghi', style: TextStyle(fontSize: HubFontSize.small)),
          ),
        ],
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
        ? 'Quỹ dòng họ'
        : (item.isShared ? 'Quỹ chung Gia đình' : 'Chỉ riêng Sổ Cá nhân');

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
                  item.isIncome ? 'Khoản thu' : 'Khoản chi',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.inkSecondaryOf(context),
                  ),
                ),
                Text(
                  state.maskMoney(
                    '${item.isIncome ? "+" : "-"}${formatVndDigits(item.amount)} đ',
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
                  label: '${item.isIncome ? "Người góp" : "Người chi"}: ${item.paidBy}',
                  backgroundColor: AppTheme.surfaceSecondary(context),
                  textColor: AppTheme.inkSecondaryOf(context),
                ),
            ],
          ),
          if (item.note.isNotEmpty) ...[
            const SizedBox(height: HubSpacing.sm),
            Text(
              'Ghi chú: ${item.note}',
              style: TextStyle(
                fontSize: HubFontSize.small,
                color: AppTheme.inkSecondaryOf(context),
                height: 1.45,
              ),
            ),
          ],
          if (canEditFinance) ...[
            const SizedBox(height: HubSpacing.md),
            if (!item.isShared &&
                !item.isIncome &&
                item.spaceOwner != AppSpace.clan) ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: hubButtonLabel('Đưa vào Quỹ chung'),
                  onPressed: () {
                    HubHaptics.light();
                    state.promoteExpenseToFamily(item.id);
                    showHubSnackBar(
                      context,
                      'Đã chuyển "${item.title}" vào Quỹ Chung.',
                      icon: Icons.share_rounded,
                    );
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
                    label: hubButtonLabel('Sửa'),
                    onPressed: () => _showExpenseEditorDialog(state, existing: item),
                  ),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: OutlinedButton.icon(
                    style: hubDangerOutlinedStyle(context),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: hubButtonLabel('Xoá'),
                    onPressed: () async {
                      final confirmed = await confirmDeleteDialog(
                        context,
                        title: 'Xoá giao dịch?',
                        message: 'Xoá "${item.title}" khỏi sổ thu chi.',
                        confirmLabel: 'Xoá',
                      );
                      if (!confirmed || !mounted) return;
                      deleteWithUndo(
                        context,
                        state: state,
                        message: 'Đã xoá giao dịch.',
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
        final selectedExpense =
            visible.where((e) => e.id == _selectedExpenseId).firstOrNull ??
                visible.firstOrNull;

        final incomeTotal = summary.income;
        final budget = incomeTotal > 0
            ? incomeTotal
            : state.spaceSettings(space).monthlyBudget.round();
        final spent = summary.spent;
        final balance = incomeTotal - spent;
        final spentRatio = budget <= 0 ? 0.0 : (spent / budget).clamp(0.0, 1.0);
        final spentPercent = (spentRatio * 100).round();
        final cardHeader = space == AppSpace.clan
            ? 'QUỸ DÒNG HỌ'
            : (space == AppSpace.family
                ? 'QUỸ CHUNG GIA ĐÌNH'
                : 'SỔ THU CHI CÁ NHÂN');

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
        final showInlineQuickBar = canEditFinance && space != AppSpace.clan;

        List<Widget> buildSummaryAndBills(BuildContext ctx) => [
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
                          'Chỉ quản trị viên hoặc thủ quỹ được thêm, sửa thu chi.',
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
                      title: 'Quỹ họ theo đợt',
                      subtitle: open.isEmpty
                          ? 'Chưa có đợt nào đang thu'
                          : '${open.length} đợt đang thu: ${open.map((c) => c.title).join(', ')}',
                      meta: waiting > 0 ? '$waiting khoản chờ xác nhận' : null,
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => openClanFund(ctx),
                    ),
                  ]);
                }),
                const SizedBox(height: HubSpacing.xs),
                Text(
                  'Tiền của họ thu, chi qua Quỹ họ theo từng đợt, thủ quỹ xác nhận. Dưới đây là các khoản ghi trước đây.',
                  style: TextStyle(
                    fontSize: HubFontSize.caption,
                    color: AppTheme.muted(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.sm),
              ],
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
                                Text(
                                  cardHeader,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.78),
                                    fontSize: HubFontSize.caption,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.9,
                                  ),
                                ),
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
                                    'Đã dùng $spentPercent%',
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
                                '${formatVndDigits(incomeTotal > 0 ? balance : spent)} đ',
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
                                        ? 'Ngân sách / Thu'
                                        : 'Hạn mức tháng',
                                    value: state.maskMoney(
                                      '+${formatVndDigits(budget)} đ',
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
                                        ? 'Đã chi tháng này'
                                        : 'Đã chi tháng ${_month.month}',
                                    value: state.maskMoney(
                                      '-${formatVndDigits(spent)} đ',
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
              const SizedBox(height: HubSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.bar_chart_rounded, size: 18),
                      label: hubButtonLabel('Báo cáo năm'),
                      onPressed: () => _showYearReport(state, space, _month.year),
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.table_view_outlined, size: 18),
                      label: hubButtonLabel('Xuất Excel'),
                      onPressed: () => _exportYear(state, space, _month.year),
                    ),
                  ),
                ],
              ),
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
                        SectionHeader(title: 'Ai chi, ai góp tháng ${_month.month}'),
                        const SizedBox(height: HubSpacing.xs),
                        HubListGroup(children: [
                          for (final e in entries)
                            HubListRow(
                              icon: Icons.person_outline_rounded,
                              iconColor: AppTheme.primaryEmerald,
                              title: e.key,
                              subtitle: [
                                if (e.value.spent > 0)
                                  'Chi ${state.maskMoney('${formatVndDigits(e.value.spent)} đ')}',
                                if (e.value.income > 0)
                                  'Góp ${state.maskMoney('${formatVndDigits(e.value.income)} đ')}',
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
                title: 'Chi theo danh mục',
                actionLabel: canEditFinance ? 'Ngân sách' : null,
                onAction: canEditFinance
                    ? () => _showCategoryBudgets(state, space)
                    : null,
              ),
              const SizedBox(height: HubSpacing.xs),
              SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                child: sortedCategories.isEmpty
                    ? Text(
                        'Tháng ${_month.month} chưa có khoản chi.',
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
              SectionHeader(
                title: 'Hóa đơn định kỳ hàng tháng',
                actionLabel: '+ Hóa đơn',
                onAction: () => _showAddBillDialog(state),
              ),
              const SizedBox(height: HubSpacing.xs),
              if (spaceBills.isEmpty)
                Text(
                  'Chưa có hoá đơn định kỳ (điện, nước, mạng, học phí…).',
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    color: AppTheme.muted(ctx),
                  ),
                )
              else
                HubListGroup(children: [
                  for (final bill in spaceBills)
                    Builder(builder: (_) {
                      final paid = bill.paidThisMonth;
                      final due = clampedMonthDay(
                          now.year, now.month, bill.dueDayOfMonth);
                      final left =
                          due.difference(DateTime(now.year, now.month, now.day)).inDays;
                      final late = !paid && left < 0;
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
                            ? 'Đã đóng tháng này · ${state.maskMoney('${formatVndDigits(last)} đ')}'
                            : (late
                                ? 'Quá hạn ${-left} ngày (ngày ${bill.dueDayOfMonth}) · khoảng ${state.maskMoney('${formatVndDigits(last)} đ')}'
                                : 'Hạn ngày ${bill.dueDayOfMonth} · khoảng ${state.maskMoney('${formatVndDigits(last)} đ')}'),
                        trailing: canEditFinance && isThisMonth
                            ? HubRowAction(
                                label: paid ? 'Bỏ đóng' : 'Đóng',
                                outlined: paid,
                                onPressed: () => paid
                                    ? state.toggleRecurringBillPaid(bill.id)
                                    : _payBill(state, bill),
                              )
                            : null,
                        onTap: () => _showBillDetail(state, bill),
                      );
                    }),
                ]),
            ];

        List<Widget> buildTransactionsSection(
          BuildContext ctx, {
          required bool selectInPlace,
        }) =>
            [
              SectionHeader(
                title: 'Thu chi tháng ${_month.month} (${filtered.length})',
              ),
              const SizedBox(height: HubSpacing.xs),
              HubSegmentedBar<String>(
                value: _filter,
                onChanged: (next) => setState(() {
                  _filter = next;
                  _visibleCount = 20;
                }),
                items: const [
                  (value: 'ALL', label: 'Tất cả', icon: null),
                  (value: 'SHARED', label: 'Khoản thu', icon: null),
                  (value: 'PERSONAL', label: 'Khoản chi', icon: null),
                ],
              ),
              if (selectInPlace || spaceExpenses.length >= 6) ...[
                const SizedBox(height: HubSpacing.xs),
                TextField(
                  focusNode: _searchFocus,
                  onTapOutside: (_) => _searchFocus.unfocus(),
                  onChanged: (q) => setState(() {
                    _searchQuery = q.trim();
                    _visibleCount = 20;
                  }),
                  decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search_rounded, size: 19),
                    hintText: 'Tìm giao dịch',
                  ),
                ),
              ],
              const SizedBox(height: HubSpacing.sm),
              if (visible.isEmpty)
                const HubEmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'Không có giao dịch phù hợp',
                  subtitle: 'Thử đổi bộ lọc hoặc xem tháng khác.',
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
                            _TransactionRow(
                              item: visible[i],
                              isSelected: selectInPlace &&
                                  selectedExpense?.id == visible[i].id,
                              displayAmount: state.maskMoney(
                                '${visible[i].isIncome ? "+" : "-"}${formatVndDigits(visible[i].amount)} đ',
                              ),
                              onTap: selectInPlace
                                  ? () => setState(
                                        () => _selectedExpenseId = visible[i].id,
                                      )
                                  : () =>
                                      _showExpenseDetailSheet(state, visible[i]),
                              onPromote: () {
                                HubHaptics.light();
                                state.promoteExpenseToFamily(visible[i].id);
                                showHubSnackBar(
                                  context,
                                  'Đã chuyển "${visible[i].title}" vào Quỹ Chung.',
                                  icon: Icons.share_rounded,
                                );
                              },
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
                    ...buildTransactionsSection(context, selectInPlace: false),
                  ],
                ),
              );
            }

            if (widget.embedded) {
              return Scaffold(
                backgroundColor: Colors.transparent,
                body: ListView(
                  physics: AppTheme.scrollPhysics,
                  padding: hubPagePadding(
                    context,
                    top: 8,
                    bottom: HubSpacing.lg,
                    availableWidth: availableWidth,
                  ),
                  children: [
                    if (showInlineQuickBar) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: _buildQuickLogCard(context, state),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.sm),
                    ],
                    ...buildSummaryAndBills(context),
                    const SizedBox(height: HubSpacing.md),
                    ...buildTransactionsSection(context, selectInPlace: false),
                  ],
                ),
              );
            }

            return Scaffold(
              backgroundColor: Colors.transparent,
              body: HubListDetail(
                expandedListWidth: 380,
                largeListWidth: 420,
                listBuilder: (listCtx, isSplit) => ListView(
                  physics: AppTheme.scrollPhysics,
                  padding: hubPagePadding(
                    listCtx,
                    top: 8,
                    bottom: HubSpacing.lg,
                    availableWidth: HubLayoutScope.availableWidthOf(listCtx),
                  ),
                  children: [
                    if (showInlineQuickBar) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: _buildQuickLogCard(listCtx, state),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.sm),
                    ],
                    ...buildSummaryAndBills(listCtx),
                    if (!isSplit) ...[
                      const SizedBox(height: HubSpacing.md),
                      ...buildTransactionsSection(listCtx, selectInPlace: false),
                    ],
                  ],
                ),
                detailPane: Builder(
                  builder: (detailCtx) => ListView(
                    physics: AppTheme.scrollPhysics,
                    padding: hubPagePadding(
                      detailCtx,
                      top: 8,
                      bottom: HubSpacing.lg,
                      availableWidth: HubLayoutScope.availableWidthOf(detailCtx),
                    ),
                    children: [
                      if (selectedExpense != null) ...[
                        _buildExpenseDetailCard(
                          detailCtx,
                          state,
                          selectedExpense,
                          canEditFinance,
                        ),
                        const SizedBox(height: HubSpacing.md),
                      ],
                      ...buildTransactionsSection(detailCtx, selectInPlace: true),
                    ],
                  ),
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
    if (diff == 0) return 'Chi bằng tháng ${prevMonth.month}';
    final amount = state.maskMoney('${formatVndDigits(diff.abs())} đ');
    return diff > 0
        ? 'Chi nhiều hơn tháng ${prevMonth.month}: $amount'
        : 'Chi ít hơn tháng ${prevMonth.month}: $amount';
  }

  void _showCategoryBudgets(FamilyHubState state, AppSpace space) {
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
      title: 'Ngân sách theo danh mục',
      saveLabel: 'Lưu',
      onSave: (pageCtx, _) {
        for (final e in ctrls.entries) {
          final v = int.tryParse(e.value.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
          if (v != (current[e.key] ?? 0)) {
            state.setCategoryBudget(e.key, v, space: space);
          }
        }
        return true;
      },
      builder: (ctx, setForm) => [
        HubFormSection(
          title: 'Mỗi tháng chi tối đa',
          children: [
            Text(
              'Để trống nếu không cần giới hạn. Thanh chuyển vàng khi tiêu tới 80%, đỏ khi vượt.',
              style: HubText.caption(ctx),
            ),
            HubGap.sm,
            for (final e in ctrls.entries) ...[
              TextField(
                controller: e.value,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: e.key,
                  suffixText: 'đ',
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
          tooltip: 'Tháng trước',
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: onPrev,
        ),
        Expanded(
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Tháng ${month.month}/${month.year}',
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
          tooltip: 'Tháng sau',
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
        ? '${mask('${formatVndDigits(spent)} đ')} (${(share * 100).round()}%)'
        : '${mask(formatVndDigits(spent))} / ${mask('${formatVndDigits(b)} đ')}';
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
                'Vượt ${mask('${formatVndDigits(spent - b!)} đ')}',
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
  final VoidCallback onPromote;
  final bool isSelected;

  const _TransactionRow({
    required this.item,
    required this.displayAmount,
    required this.onTap,
    required this.onPromote,
    this.isSelected = false,
  });

  @override
  Widget build(BuildContext context) {
    final iconColor = item.isIncome
        ? AppTheme.primaryEmerald
        : (item.isShared ? AppTheme.accentSky : AppTheme.primaryAmber);
    final iconData = item.isIncome
        ? Icons.savings_rounded
        : (item.isShared ? Icons.groups_rounded : Icons.lock_person_rounded);

    final row = InkWell(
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
                      'Khoản chi riêng tư',
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        color: AppTheme.onTintAmber(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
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
                                'Đưa vào Quỹ chung',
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

    if (!isSelected) return row;
    return Material(
      color: AppTheme.tintSurface(context, iconColor),
      child: row,
    );
  }
}

/// Categories for a space, for spending or for income.
List<HubSelectOption<String>> financeCategoryOptions(AppSpace space, {required bool income}) {
  HubSelectOption<String> o(String v, String sub, IconData icon, Color c) =>
      HubSelectOption(value: v, label: v, subtitle: sub, icon: icon, color: c);
  if (space == AppSpace.clan) {
    return income
        ? [
            o('Đóng góp theo đinh/hộ', 'Các hộ, các đinh đóng theo đợt', Icons.groups_outlined, AppTheme.primaryEmerald),
            o('Công đức', 'Con cháu công đức, cúng dường', Icons.volunteer_activism_outlined, AppTheme.primaryAmber),
            o('Tài trợ', 'Ủng hộ riêng cho một việc', Icons.handshake_outlined, AppTheme.accentSky),
            o('Thu khác', 'Khoản thu khác của họ', Icons.add_card_outlined, AppTheme.inkMuted),
          ]
        : [
            o('Lễ giỗ & cúng tế', 'Mâm cỗ, lễ vật, hương hoa', Icons.local_fire_department_outlined, AppTheme.primaryAmberDark),
            o('Tu sửa từ đường', 'Nhà thờ tổ, mộ phần', Icons.construction_outlined, AppTheme.loveRose),
            o('Khuyến học', 'Phần thưởng, giấy khen', Icons.emoji_events_outlined, AppTheme.primaryAmber),
            o('Hiếu hỉ', 'Thăm hỏi, phúng viếng, mừng', Icons.favorite_outline_rounded, AppTheme.accentIndigo),
            o('Họp họ', 'Nước, thuê bàn ghế, in ấn', Icons.forum_outlined, AppTheme.accentSky),
            o('Chi khác', 'Khoản chi khác của họ', Icons.more_horiz_rounded, AppTheme.inkMuted),
          ];
  }
  if (income) {
    return [
      o('Lương', 'Lương, thu nhập chính', Icons.work_outline_rounded, AppTheme.primaryEmeraldDark),
      if (space == AppSpace.family)
        o('Quỹ chung', 'Vợ chồng, con cái góp quỹ chung', Icons.groups_outlined, AppTheme.accentSky),
      o('Thưởng', 'Thưởng, quà, lì xì', Icons.card_giftcard_outlined, AppTheme.primaryAmber),
      o('Thu khác', 'Bán đồ, cho thuê, lãi…', Icons.add_card_outlined, AppTheme.inkMuted),
    ];
  }
  return [
    o('Sinh hoạt', 'Chợ, ăn uống, mua sắm hằng ngày', Icons.shopping_basket_outlined, AppTheme.primaryEmerald),
    o('Hóa đơn', 'Điện, nước, internet, phí dịch vụ', Icons.receipt_long_outlined, AppTheme.primaryAmberDark),
    o('Y tế', 'Thuốc men, khám bệnh', Icons.medical_services_outlined, AppTheme.loveRose),
    o('Học tập', 'Học phí, sách vở, học thêm', Icons.school_outlined, AppTheme.accentIndigo),
    o('Mua sắm', 'Quần áo, đồ dùng', Icons.shopping_bag_outlined, AppTheme.accentSky),
    o('Trả nợ', 'Kỳ vay, trả góp', Icons.credit_card_outlined, AppTheme.inkMuted),
    o('Xe cộ', 'Xăng, sạc điện, thuê pin, bảo dưỡng, gửi xe', Icons.directions_car_outlined, AppTheme.accentSky),
    if (space == AppSpace.family)
      o('Hiếu hỉ', 'Đám cưới, đám giỗ, thăm hỏi', Icons.favorite_outline_rounded, AppTheme.primaryAmber),
    if (space == AppSpace.personal)
      o('Cá nhân', 'Sở thích, chi riêng', Icons.person_outline_rounded, AppTheme.accentIndigo),
    o('Kế hoạch', 'Du lịch, sửa nhà, việc lớn có kế hoạch', Icons.flag_outlined, AppTheme.accentViolet),
    o('Chi khác', 'Khoản chi khác', Icons.more_horiz_rounded, AppTheme.inkMuted),
  ];
}
