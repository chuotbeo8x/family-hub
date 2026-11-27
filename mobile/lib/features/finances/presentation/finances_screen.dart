import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/utils/money_format.dart';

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
  const FinancesScreen({super.key, this.isSeniorMode = false});

  @override
  State<FinancesScreen> createState() => _FinancesScreenState();
}

class _FinancesScreenState extends State<FinancesScreen> {
  String _filter = 'ALL'; // 'ALL', 'SHARED', 'PERSONAL'
  int _visibleCount = 20;
  String _searchQuery = '';
  final TextEditingController _quickLogCtrl = TextEditingController();
  late final FamilyHubState _fallbackState = FamilyHubState();

  FamilyHubState _resolveState(BuildContext context) {
    return FamilyHubScope.maybeOf(context) ?? _fallbackState;
  }

  @override
  void dispose() {
    _quickLogCtrl.dispose();
    super.dispose();
  }

  void _handleQuickLog(FamilyHubState state) {
    final parsed = FamilyHubState.parseQuickExpense(_quickLogCtrl.text);
    if (parsed == null) {
      showHubSnackBar(
        context,
        'Chưa nhận diện được số tiền. Thử nhập: "mua sữa cho con 250k"',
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
      id: 'exp_${DateTime.now().millisecondsSinceEpoch}',
      title: parsed.description,
      amount: parsed.amount,
      category: targetSpace == AppSpace.clan
          ? 'Quỹ họ'
          : (targetSpace == AppSpace.family ? 'Sinh hoạt' : 'Cá nhân'),
      isShared: targetSpace == AppSpace.family,
      date: 'Vừa xong',
      note: 'Ghi chi nhanh (${targetSpace.shortLabel})',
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
              const SizedBox(height: HubSpacing.md),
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
                      item.isIncome ? 'Khoản Thu / Ngân sách' : 'Khoản Chi',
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
                    style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(ctx)),
                  ),
                  StatusPill(
                    label: item.isShared
                        ? 'Quỹ chung Gia đình'
                        : 'Chỉ riêng Sổ Cá nhân',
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
              if (!item.isShared && !item.isIncome) ...[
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
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Chỉnh sửa'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showExpenseEditorDialog(state, existing: item);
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
      ),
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
    const categoryOptions = <HubSelectOption<String>>[
      HubSelectOption(
        value: 'Sinh hoạt',
        label: 'Sinh hoạt',
        subtitle: 'Chợ, ăn uống, mua sắm hằng ngày',
        icon: Icons.shopping_basket_outlined,
        color: AppTheme.primaryEmerald,
      ),
      HubSelectOption(
        value: 'Hóa đơn',
        label: 'Hóa đơn',
        subtitle: 'Điện, nước, internet, phí dịch vụ',
        icon: Icons.receipt_long_outlined,
        color: AppTheme.primaryAmberDark,
      ),
      HubSelectOption(
        value: 'Y tế',
        label: 'Y tế',
        subtitle: 'Thuốc men, khám bệnh, chăm sóc sức khỏe',
        icon: Icons.medical_services_outlined,
        color: AppTheme.loveRose,
      ),
      HubSelectOption(
        value: 'Dòng họ',
        label: 'Dòng họ',
        subtitle: 'Giỗ chạp, quỹ họ, khuyến học',
        icon: Icons.account_tree_outlined,
        color: AppTheme.primaryAmber,
      ),
      HubSelectOption(
        value: 'Cá nhân',
        label: 'Cá nhân',
        subtitle: 'Chi tiêu riêng tư, học tập, sở thích',
        icon: Icons.person_outline_rounded,
        color: AppTheme.accentIndigo,
      ),
      HubSelectOption(
        value: 'Ngân sách',
        label: 'Ngân sách',
        subtitle: 'Lương, thưởng, nguồn thu nhập',
        icon: Icons.savings_outlined,
        color: AppTheme.primaryEmeraldDark,
      ),
      HubSelectOption(
        value: 'Quỹ chung',
        label: 'Quỹ chung',
        subtitle: 'Đóng góp quỹ chung vợ chồng / gia đình',
        icon: Icons.groups_outlined,
        color: AppTheme.accentSky,
      ),
    ];
    String category = existing != null &&
            categoryOptions.any((o) => o.value == existing.category)
        ? existing.category
        : 'Sinh hoạt';
    bool isIncome = existing?.isIncome ?? false;
    bool isShared =
        existing?.isShared ?? (state.activeSpace != AppSpace.personal);

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Ghi Thu / Chi Mới' : 'Chỉnh Sửa Giao Dịch',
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
          showHubSnackBar(pageCtx, 'Vui lòng nhập nội dung và số tiền hợp lệ.');
          return false;
        }

        if (existing == null) {
          final targetSpace = state.activeSpace == AppSpace.clan
              ? AppSpace.clan
              : (isShared ? AppSpace.family : AppSpace.personal);
          state.addExpense(ExpenseRecord(
            id: 'exp_${DateTime.now().millisecondsSinceEpoch}',
            title: titleCtrl.text.trim(),
            amount: amt,
            category: category,
            isShared: targetSpace == AppSpace.family,
            isIncome: isIncome,
            date: 'Hôm nay',
            note: noteCtrl.text.trim(),
            familyId: targetSpace == AppSpace.family ? 'fam-100' : null,
            spaceOwner: targetSpace,
          ));
        } else {
          state.updateExpense(existing.copyWith(
            title: titleCtrl.text.trim(),
            amount: amt,
            category: category,
            isShared: isShared,
            isIncome: isIncome,
            note: noteCtrl.text.trim(),
            familyId: isShared ? 'fam-100' : null,
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Loại & Số tiền',
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Khoản chi')),
                ButtonSegment(value: true, label: Text('Khoản thu')),
              ],
              selected: {isIncome},
              onSelectionChanged: (s) =>
                  setFormState(() => isIncome = s.first),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: HubFontSize.heading, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(
                labelText: 'Số tiền (VNĐ)',
                hintText: 'VD: 250000',
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nội dung',
                hintText: 'VD: Đi chợ tuần, Đóng tiền điện...',
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubSelectField<String>(
              label: 'Danh mục',
              sheetTitle: 'Chọn danh mục Thu / Chi',
              value: category,
              options: categoryOptions,
              onChanged: (v) {
                if (v != null) setFormState(() => category = v);
              },
            ),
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
                labelText: 'Ghi chú chi tiết',
                alignLabelWithHint: true,
              ),
            ),
            if (state.activeSpace != AppSpace.clan) ...[
              const SizedBox(height: HubSpacing.xs),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Lưu vào Quỹ Chung Gia Đình'),
                subtitle: const Text('Tắt = chỉ giữ riêng trong Sổ Cá Nhân'),
                value: isShared,
                onChanged: (v) => setFormState(() => isShared = v),
              ),
            ],
          ],
        ),
      ],
    );
  }

  void _showAddBillDialog(FamilyHubState state) {
    final titleCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    int dueDay = 15;

    openFullScreenForm(
      context: context,
      title: 'Thêm hóa đơn định kỳ',
      accentColor: AppTheme.primaryAmberDark,
      onSave: (pageCtx, _) {
        final amt = int.tryParse(
              amtCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
            ) ??
            0;
        if (titleCtrl.text.trim().isEmpty || amt <= 0) {
          showHubSnackBar(
            pageCtx,
            'Vui lòng nhập tên hóa đơn và số tiền ước tính.',
            icon: Icons.info_outline_rounded,
            accentColor: AppTheme.primaryAmber,
          );
          return false;
        }
        state.addRecurringBill(RecurringBill(
          id: 'bill_${DateTime.now().millisecondsSinceEpoch}',
          title: titleCtrl.text.trim(),
          estimatedAmount: amt,
          dueDayOfMonth: dueDay,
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
                hintText: 'VD: Tiền điện EVN, Internet, Phí chung cư...',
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
              label: 'Ngày đến hạn hàng tháng',
              helperText: 'Hạn trả sẽ hiện trong Lịch',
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

  @override
  Widget build(BuildContext context) {
    final state = _resolveState(context);

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final space = state.activeSpace;
        final spaceExpenses = state.expensesForSpace(space);
        final spaceBills = state.billsForSpace(space);
        final filtered = spaceExpenses.where((e) {
          if (_filter == 'SHARED') return e.isIncome;
          if (_filter == 'PERSONAL') return !e.isIncome;
          return true;
        }).toList();

        final incomeTotal = state.incomeTotalForSpace(space);
        final budget = incomeTotal > 0
            ? incomeTotal
            : state.spaceSettings(space).monthlyBudget.round();
        final spent = state.expenseTotalForSpace(space);
        final balance = state.balanceForSpace(space);
        final spentRatio = budget <= 0 ? 0.0 : (spent / budget).clamp(0.0, 1.0);
        final spentPercent = (spentRatio * 100).round();
        final cardHeader = space == AppSpace.clan
            ? 'QUỸ DÒNG HỌ'
            : (space == AppSpace.family
                ? 'QUỸ CHUNG GIA ĐÌNH'
                : 'SỔ THU CHI CÁ NHÂN');

        final categoryMap = state.expenseByCategoryForSpace(space);
        final totalAllSpent =
            categoryMap.values.fold<int>(0, (sum, v) => sum + v);
        final sortedCategories = categoryMap.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        final canEditFinance = state.canEditFinance(space);

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: canEditFinance
              ? FloatingActionButton.extended(
                  elevation: 2,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text(
                    'Thu / Chi chi tiết',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onPressed: () => _showExpenseEditorDialog(state),
                )
              : null,
          body: ListView(
            physics: AppTheme.scrollPhysics,
            padding: hubPagePadding(context, top: 8, bottom: HubSpacing.fabSafe),
            children: [
              if (!canEditFinance) ...[
                SoftSurfaceCard(
                  padding: const EdgeInsets.all(HubSpacing.sm),
                  color: AppTheme.tintAmber(context),
                  border: Border.all(
                    color: AppTheme.primaryAmber.withValues(alpha: 0.45),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.visibility_rounded,
                          size: 18, color: AppTheme.onTintAmber(context)),
                      const SizedBox(width: HubSpacing.xs),
                      Expanded(
                        child: Text(
                          'Chế độ chỉ xem sổ quỹ (${state.currentAccessLevel(space).shortLabelFor(space)}). Chỉ Quản trị / Thủ quỹ mới có thể thêm hoặc sửa thu chi.',
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.onTintAmber(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: HubSpacing.sm),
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
                                backgroundColor: Colors.white.withValues(alpha: 0.18),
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
                                    label: 'Đã chi tháng này',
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

              // 2. FLOATING CAPSULE QUICK-EXPENSE BAR (Ghi chi nhanh 1 dòng vs Form Thu/Chi chi tiết)
              SoftSurfaceCard(
                padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.xs, HubSpacing.xs, HubSpacing.xs),
                borderRadius: HubRadius.pillAll,
                child: Row(
                  children: [
                    const Icon(Icons.bolt_rounded,
                        color: AppTheme.primaryAmber, size: 22),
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
                          hintText: 'Ví dụ: mua sữa 250k',
                          hintStyle: TextStyle(fontFamily: AppTheme.fontFamily,
                            fontSize: HubFontSize.small,
                            color: AppTheme.muted(context),
                          ),
                        ),
                        onSubmitted: (_) => _handleQuickLog(state),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Mở Form Thu / Chi chi tiết',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.tune_rounded,
                          size: 19, color: AppTheme.muted(context)),
                      onPressed: () {
                        final parsed =
                            FamilyHubState.parseQuickExpense(_quickLogCtrl.text);
                        _showExpenseEditorDialog(
                          state,
                          existing: parsed == null
                              ? null
                              : ExpenseRecord(
                                  id: 'exp_${DateTime.now().millisecondsSinceEpoch}',
                                  title: parsed.description,
                                  amount: parsed.amount,
                                  category: 'Sinh hoạt',
                                  isShared: parsed.isFamily ||
                                      state.activeSpace == AppSpace.family,
                                  date: 'Hôm nay',
                                  spaceOwner: state.activeSpace,
                                ),
                        );
                      },
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.primaryEmeraldDark,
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
              ),
              const SizedBox(height: HubSpacing.xs),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: HubSpacing.xxs),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Ghi khoản thu hoặc chọn danh mục: bấm "Thu / Chi chi tiết".',
                        style: TextStyle(
                          fontSize: HubFontSize.caption,
                          color: AppTheme.muted(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 3. CATEGORY SPENDING BREAKDOWN BAR
              if (sortedCategories.isNotEmpty) ...[
                const SizedBox(height: HubSpacing.sm),
                SoftSurfaceCard(
                  padding: const EdgeInsets.all(HubSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Phân bổ chi tiêu theo danh mục',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: HubFontSize.small,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.sm),
                      ...sortedCategories.take(4).map((entry) {
                        final pct = totalAllSpent == 0
                            ? 0.0
                            : entry.value / totalAllSpent;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: HubSpacing.sm),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    entry.key,
                                    style: TextStyle(
                                      fontSize: HubFontSize.small,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.ink(context),
                                    ),
                                  ),
                                  Text(
                                    '${state.maskMoney('${formatVndDigits(entry.value)} đ')} (${(pct * 100).round()}%)',
                                    style: TextStyle(
                                      fontSize: HubFontSize.caption,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.inkSecondaryOf(context),
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: HubSpacing.xxs),
                              ClipRRect(
                                borderRadius: HubRadius.pillAll,
                                child: LinearProgressIndicator(
                                  value: pct,
                                  minHeight: 6,
                                  backgroundColor: AppTheme.surfaceSecondary(context),
                                  valueColor: const AlwaysStoppedAnimation(
                                    AppTheme.accentSky,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],

              // 4. RECURRING BILLS SECTION
              const SizedBox(height: HubSpacing.md),
              SectionHeader(
                title: 'Hóa đơn định kỳ hàng tháng',
                actionLabel: '+ Hóa đơn',
                onAction: () => _showAddBillDialog(state),
              ),
              const SizedBox(height: HubSpacing.xs),
              SoftSurfaceCard(
                padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
                child: spaceBills.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(HubSpacing.md),
                        child: Text(
                          'Chưa có hóa đơn định kỳ nào trong không gian này.',
                          style: TextStyle(color: AppTheme.muted(context)),
                        ),
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < spaceBills.length; i++) ...[
                            if (i > 0)
                              const Divider(
                                height: 1,
                                indent: 64,
                                endIndent: 16,
                                color: AppTheme.borderNeutral,
                              ),
                            Builder(builder: (_) {
                              final bill = spaceBills[i];
                              return Padding(
                                padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.sm, HubSpacing.sm, HubSpacing.sm),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SoftIconBadge(
                                      icon: bill.paidThisMonth
                                          ? Icons.check_circle_rounded
                                          : Icons.receipt_long_rounded,
                                      color: bill.paidThisMonth
                                          ? AppTheme.primaryEmerald
                                          : AppTheme.primaryAmber,
                                      size: 40,
                                    ),
                                    const SizedBox(width: HubSpacing.sm),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            bill.title,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: HubFontSize.body,
                                              height: 1.3,
                                              color: AppTheme.ink(context),
                                            ),
                                          ),
                                          const SizedBox(height: HubSpacing.xs),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  'Hạn ngày ${bill.dueDayOfMonth} • ~${state.maskMoney('${formatVndDigits(bill.estimatedAmount)} đ')}',
                                                  style: TextStyle(
                                                    fontSize: HubFontSize.caption,
                                                    color: AppTheme.muted(context),
                                                  ),
                                                ),
                                              ),
                                              GestureDetector(
                                                onTap: () => state
                                                    .toggleRecurringBillPaid(
                                                        bill.id),
                                                child: StatusPill(
                                                  label: bill.paidThisMonth
                                                      ? 'Đã đóng'
                                                      : 'Đóng ngay',
                                                  backgroundColor:
                                                      bill.paidThisMonth
                                                          ? HubColors.success(context).tint
                                                          : HubColors.warning(context).tint,
                                                  textColor: bill.paidThisMonth
                                                      ? HubColors.success(context).onTint
                                                      : HubColors.warning(context).onTint,
                                                  fontSize: HubFontSize.caption,
                                                ),
                                              ),
                                              IconButton(tooltip: 'Xoá hoá đơn', 
                                                visualDensity:
                                                    VisualDensity.compact,
                                                icon: const Icon(
                                                    Icons.delete_outline_rounded,
                                                    size: 18,
                                                    color: AppTheme.loveRose),
                                                onPressed: () async {
                                                  deleteWithUndo(
                                                    context,
                                                    state: state,
                                                    message: 'Đã xoá hoá đơn.',
                                                    delete: () => state.removeRecurringBill( bill.id),
                                                  );
                                                },
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ],
                      ),
              ),

              const SizedBox(height: HubSpacing.md),

              // 5. CUSTOM PILL SEGMENT SWITCHER + SEARCH + WINDOWED PAGINATION (20/page)
              SectionHeader(
                title: 'Lịch Sử Thu Chi (${filtered.length})',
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
              if (spaceExpenses.length >= 6) ...[
                const SizedBox(height: HubSpacing.xs),
                TextField(
                  onChanged: (q) => setState(() {
                    _searchQuery = q.trim();
                    _visibleCount = 20;
                  }),
                  decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search_rounded, size: 19),
                    hintText: 'Tìm giao dịch theo tên, danh mục, tháng...',
                  ),
                ),
              ],

              const SizedBox(height: HubSpacing.sm),

              Builder(builder: (_) {
                final searched = _searchQuery.isEmpty
                    ? filtered
                    : filtered.where((e) {
                        final hay = normalizeVietnamese(
                            '${e.title} ${e.category} ${e.date} ${e.note}');
                        return hay.contains(normalizeVietnamese(_searchQuery));
                      }).toList();
                final visible = searched.take(_visibleCount).toList();
                final remaining = searched.length - visible.length;

                if (visible.isEmpty) {
                  return const HubEmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'Không có giao dịch phù hợp',
                    subtitle: 'Thử đổi bộ lọc hoặc bấm "+ Thu / Chi chi tiết" để thêm mới.',
                  );
                }
                return Column(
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
                                color: AppTheme.divider(context),
                              ),
                            _TransactionRow(
                              item: visible[i],
                              displayAmount: state.maskMoney(
                                '${visible[i].isIncome ? "+" : "-"}${formatVndDigits(visible[i].amount)} đ',
                              ),
                              onTap: () =>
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
                    if (remaining > 0) ...[
                      const SizedBox(height: HubSpacing.xs),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.expand_more_rounded, size: 18),
                        label: Text(
                          'Xem thêm (${remaining > 20 ? 20 : remaining} / còn $remaining giao dịch)',
                        ),
                        onPressed: () {
                          HubHaptics.selection();
                          setState(() => _visibleCount += 20);
                        },
                      ),
                    ],
                  ],
                );
              }),
            ],
          ),
        );
      },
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
                      'Khoản chi riêng tư',
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        color: AppTheme.onTintAmber(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    GestureDetector(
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
