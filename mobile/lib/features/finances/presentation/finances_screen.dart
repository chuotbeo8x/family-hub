import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';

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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Chưa nhận diện được số tiền. Thử nhập: "mua sữa cho con 250k"',
          ),
        ),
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

    state.addExpense(ExpenseRecord(
      id: 'exp_${DateTime.now().millisecondsSinceEpoch}',
      title: parsed.description,
      amount: parsed.amount,
      category: targetSpace == AppSpace.clan
          ? 'Quỹ họ'
          : (targetSpace == AppSpace.family ? 'Sinh hoạt' : 'Cá nhân'),
      isShared: targetSpace == AppSpace.family,
      date: 'Vừa xong',
      note: 'Ghi nhanh (${targetSpace.shortLabel})',
      familyId: targetSpace == AppSpace.family ? 'fam-100' : null,
      spaceOwner: targetSpace,
    ));
    _quickLogCtrl.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Đã ghi vào ${targetSpace.shortLabel}: ${parsed.description} (${_formatCurrency(parsed.amount)} đ)',
        ),
      ),
    );
  }

  void _showExpenseDetailSheet(FamilyHubState state, ExpenseRecord item) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
              ),
              const SizedBox(height: 16),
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
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${item.category} • ${item.date}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      item.isIncome ? 'Khoản Thu / Ngân sách' : 'Khoản Chi',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppTheme.inkSecondary,
                      ),
                    ),
                    Text(
                      state.maskMoney(
                        '${item.isIncome ? "+" : "-"}${_formatCurrency(item.amount)} đ',
                      ),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: item.isIncome
                            ? AppTheme.primaryEmeraldDark
                            : AppTheme.inkPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text(
                    'Phạm vi hiển thị: ',
                    style: TextStyle(fontSize: 13, color: AppTheme.inkMuted),
                  ),
                  StatusPill(
                    label: item.isShared
                        ? 'Quỹ chung Gia đình'
                        : 'Chỉ riêng Sổ Cá nhân',
                    backgroundColor: item.isShared
                        ? const Color(0xFFE0F2FE)
                        : const Color(0xFFFEF3C7),
                    textColor: item.isShared
                        ? const Color(0xFF0369A1)
                        : AppTheme.primaryAmberDark,
                  ),
                ],
              ),
              if (item.note.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Ghi chú: ${item.note}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppTheme.inkSecondary,
                    height: 1.45,
                  ),
                ),
              ],
              const SizedBox(height: 18),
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
                const SizedBox(height: 10),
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
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.loveRose,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa'),
                      onPressed: () async {
                        final ok = await confirmDeleteDialog(
                          ctx,
                          title: 'Xóa giao dịch này?',
                          message:
                              'Bạn chắc chắn muốn xóa giao dịch "${item.title}"?',
                        );
                        if (!ok) return;
                        state.removeExpense(item.id);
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
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập nội dung và số tiền hợp lệ.'),
            ),
          );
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
                ButtonSegment(value: false, label: Text('Khoản Chi')),
                ButtonSegment(value: true, label: Text('Khoản Thu')),
              ],
              selected: {isIncome},
              onSelectionChanged: (s) =>
                  setFormState(() => isIncome = s.first),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              decoration: const InputDecoration(
                labelText: 'Số tiền (VNĐ) *',
                hintText: 'VD: 250000',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nội dung *',
                hintText: 'VD: Đi chợ tuần, Đóng tiền điện...',
              ),
            ),
            const SizedBox(height: 14),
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
        const SizedBox(height: 14),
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
              const SizedBox(height: 8),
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
    final dayCtrl = TextEditingController(text: '15');

    openFullScreenForm(
      context: context,
      title: 'Thêm Hóa Đơn Định Kỳ',
      accentColor: AppTheme.primaryAmberDark,
      onSave: (pageCtx, _) {
        final amt = int.tryParse(
              amtCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
            ) ??
            0;
        final due = (int.tryParse(dayCtrl.text.trim()) ?? 15).clamp(1, 31);
        if (titleCtrl.text.trim().isEmpty || amt <= 0) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập tên hóa đơn và số tiền ước tính.'),
            ),
          );
          return false;
        }
        state.addRecurringBill(RecurringBill(
          id: 'bill_${DateTime.now().millisecondsSinceEpoch}',
          title: titleCtrl.text.trim(),
          estimatedAmount: amt,
          dueDayOfMonth: due,
          spaceOwner: state.activeSpace,
        ));
        return true;
      },
      builder: (_, __) => [
        HubFormSection(
          title: 'Thông tin hóa đơn hàng tháng',
          children: [
            TextField(
              controller: titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Tên hóa đơn *',
                hintText: 'VD: Tiền điện EVN, Internet, Phí chung cư...',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration:
                  const InputDecoration(labelText: 'Số tiền ước tính (VNĐ) *'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: dayCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Ngày đến hạn hàng tháng (1–31)',
                helperText: 'Sẽ tự động hiển thị nhắc hạn trên Tab Lịch',
              ),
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
                    'Ghi Thu / Chi',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  backgroundColor: AppTheme.primaryEmeraldDark,
                  foregroundColor: Colors.white,
                  onPressed: () => _showExpenseEditorDialog(state),
                )
              : null,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
            children: [
              if (!canEditFinance) ...[
                SoftSurfaceCard(
                  padding: const EdgeInsets.all(12),
                  color: AppTheme.isDark(context)
                      ? const Color(0xFF422006)
                      : const Color(0xFFFFFBEB),
                  border: Border.all(
                    color: AppTheme.primaryAmber.withValues(alpha: 0.45),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.visibility_rounded,
                          size: 18, color: AppTheme.primaryAmberDark),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Chế độ chỉ xem sổ quỹ (${state.currentAccessLevel(space).shortLabelFor(space)}). Chỉ Quản trị / Thủ quỹ mới có thể thêm hoặc sửa thu chi.',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.primaryAmberDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              // 1. PREMIUM BANKING-STYLE JADE BALANCE CARD
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFF0F172A),
                      Color(0xFF0D4F4B),
                      AppTheme.primaryEmerald,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: AppTheme.coloredShadow(const Color(0xFF0F172A)),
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
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                cardHeader,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.78),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.9,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(100),
                                ),
                                child: Text(
                                  'Đã dùng $spentPercent%',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            state.maskMoney(
                              '${_formatCurrency(incomeTotal > 0 ? balance : spent)} đ',
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.8,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(height: 14),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(100),
                            child: LinearProgressIndicator(
                              value: spentRatio,
                              minHeight: 7,
                              backgroundColor: Colors.white.withValues(alpha: 0.18),
                              valueColor: const AlwaysStoppedAnimation(
                                Color(0xFFFBBF24),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: _BalanceStat(
                                  label: incomeTotal > 0
                                      ? 'Ngân sách / Thu'
                                      : 'Hạn mức tháng',
                                  value: state.maskMoney(
                                    '+${_formatCurrency(budget)} đ',
                                  ),
                                  color: const Color(0xFFA7F3D0),
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 28,
                                color: Colors.white.withValues(alpha: 0.18),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: _BalanceStat(
                                  label: 'Đã chi tháng này',
                                  value: state.maskMoney(
                                    '-${_formatCurrency(spent)} đ',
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

              const SizedBox(height: 14),

              // 2. FLOATING CAPSULE QUICK-LOG BAR
              SoftSurfaceCard(
                padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                borderRadius: BorderRadius.circular(100),
                child: Row(
                  children: [
                    const Icon(Icons.bolt_rounded,
                        color: AppTheme.primaryAmber, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _quickLogCtrl,
                        decoration: const InputDecoration(
                          filled: false,
                          border: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 10),
                          hintText: 'Ghi nhanh: "mua sữa 250k quỹ chung"',
                          hintStyle: TextStyle(
                            fontSize: 13.5,
                            color: AppTheme.inkMuted,
                          ),
                        ),
                        onSubmitted: (_) => _handleQuickLog(state),
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.primaryEmerald,
                        minimumSize: const Size(48, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(100),
                        ),
                      ),
                      onPressed: () => _handleQuickLog(state),
                      child: const Text('Ghi', style: TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
              ),

              // 3. CATEGORY SPENDING BREAKDOWN BAR
              if (sortedCategories.isNotEmpty) ...[
                const SizedBox(height: 14),
                SoftSurfaceCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Phân Bổ Chi Tiêu Theo Danh Mục',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: AppTheme.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...sortedCategories.take(4).map((entry) {
                        final pct = totalAllSpent == 0
                            ? 0.0
                            : entry.value / totalAllSpent;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    entry.key,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${state.maskMoney('${_formatCurrency(entry.value)} đ')} (${(pct * 100).round()}%)',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.inkSecondary,
                                      fontFeatures: [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(100),
                                child: LinearProgressIndicator(
                                  value: pct,
                                  minHeight: 6,
                                  backgroundColor: AppTheme.surfaceSubtle,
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
              const SizedBox(height: 18),
              SectionHeader(
                title: 'Hóa Đơn Định Kỳ Hàng Tháng',
                actionLabel: '+ Hóa đơn',
                onAction: () => _showAddBillDialog(state),
              ),
              const SizedBox(height: 10),
              SoftSurfaceCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: spaceBills.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(16),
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
                                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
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
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            bill.title,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 15,
                                              height: 1.3,
                                              color: AppTheme.ink(context),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  'Hạn ngày ${bill.dueDayOfMonth} • ~${state.maskMoney('${_formatCurrency(bill.estimatedAmount)} đ')}',
                                                  style: TextStyle(
                                                    fontSize: 12.5,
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
                                                      ? 'Đã đóng ✓'
                                                      : 'Đóng ngay',
                                                  backgroundColor:
                                                      bill.paidThisMonth
                                                          ? const Color(0xFFD1FAE5)
                                                          : const Color(0xFFFEF3C7),
                                                  textColor: bill.paidThisMonth
                                                      ? AppTheme.primaryEmeraldDark
                                                      : AppTheme.primaryAmberDark,
                                                  fontSize: 11,
                                                ),
                                              ),
                                              IconButton(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                icon: const Icon(
                                                    Icons.delete_outline_rounded,
                                                    size: 18,
                                                    color: AppTheme.loveRose),
                                                onPressed: () async {
                                                  final ok =
                                                      await confirmDeleteDialog(
                                                    context,
                                                    title: 'Xóa hóa đơn định kỳ?',
                                                    message:
                                                        'Bạn chắc chắn muốn xóa hóa đơn "${bill.title}"?',
                                                  );
                                                  if (ok) {
                                                    state.removeRecurringBill(
                                                        bill.id);
                                                  }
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

              const SizedBox(height: 18),

              // 5. CUSTOM PILL SEGMENT SWITCHER + TRANSACTIONS
              const SectionHeader(title: 'Lịch Sử Thu Chi'),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppTheme.isDark(context)
                      ? const Color(0xFF1E293B)
                      : AppTheme.surfaceSubtle,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    _FilterPill(
                      label: 'Tất cả',
                      active: _filter == 'ALL',
                      onTap: () => setState(() => _filter = 'ALL'),
                    ),
                    _FilterPill(
                      label: 'Khoản thu',
                      active: _filter == 'SHARED',
                      onTap: () => setState(() => _filter = 'SHARED'),
                    ),
                    _FilterPill(
                      label: 'Khoản chi',
                      active: _filter == 'PERSONAL',
                      onTap: () => setState(() => _filter = 'PERSONAL'),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              SoftSurfaceCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    for (var i = 0; i < filtered.length; i++) ...[
                      if (i > 0)
                        const Divider(
                          height: 1,
                          indent: 68,
                          endIndent: 16,
                          color: AppTheme.borderNeutral,
                        ),
                      _TransactionRow(
                        item: filtered[i],
                        displayAmount: state.maskMoney(
                          '${filtered[i].isIncome ? "+" : "-"}${_formatCurrency(filtered[i].amount)} đ',
                        ),
                        onTap: () => _showExpenseDetailSheet(state, filtered[i]),
                        onPromote: () {
                          state.promoteExpenseToFamily(filtered[i].id);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text(
                                'Đã chuyển "${filtered[i].title}" vào Quỹ Chung!',
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _formatCurrency(int amount) {
    final negative = amount < 0;
    final digits = amount.abs().toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
        );
    return negative ? '-$digits' : digits;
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
            fontSize: 11.5,
            color: Colors.white.withValues(alpha: 0.72),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: active ? AppTheme.softShadow : const [],
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: active ? AppTheme.inkPrimary : AppTheme.inkMuted,
            ),
          ),
        ),
      ),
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
        : (item.isShared ? const Color(0xFF0284C7) : AppTheme.primaryAmber);
    final iconData = item.isIncome
        ? Icons.savings_rounded
        : (item.isShared ? Icons.groups_rounded : Icons.lock_person_rounded);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SoftIconBadge(icon: iconData, color: iconColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          height: 1.3,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${item.category} • ${item.date}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.muted(context),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            displayAmount,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: item.isIncome
                                  ? AppTheme.primaryEmeraldDark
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
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Khoản chi riêng tư',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.primaryAmberDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    GestureDetector(
                      onTap: onPromote,
                      child: const Row(
                        children: [
                          Icon(Icons.share_rounded,
                              size: 14, color: AppTheme.primaryEmeraldDark),
                          SizedBox(width: 4),
                          Text(
                            'Đưa vào Quỹ chung',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryEmeraldDark,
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
