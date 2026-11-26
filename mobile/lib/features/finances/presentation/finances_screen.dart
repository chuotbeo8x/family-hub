import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';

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
            'Chưa nhận diện được số tiền. Thử nhập: "mua sữa cho con 250k quỹ chung"',
          ),
        ),
      );
      return;
    }

    state.addExpense(ExpenseRecord(
      id: 'exp_${DateTime.now().millisecondsSinceEpoch}',
      title: parsed.description,
      amount: parsed.amount,
      category: parsed.isFamily ? 'Quỹ chung' : 'Cá nhân',
      isShared: parsed.isFamily,
      date: 'Vừa xong',
      familyId: parsed.isFamily ? 'fam-100' : null,
    ));
    _quickLogCtrl.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Đã ghi: ${parsed.description} (${_formatCurrency(parsed.amount)} đ)',
        ),
      ),
    );
  }

  void _showAddExpenseDialog(FamilyHubState state) {
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    String category = 'Sinh hoạt';
    bool isShared = state.activeSpace != AppSpace.personal;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Ghi Khoản Chi Mới'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nội dung (vd: Mua thuốc, Tiền điện)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Số tiền (VNĐ)'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Danh mục'),
                  items: const [
                    DropdownMenuItem(value: 'Sinh hoạt', child: Text('Sinh hoạt')),
                    DropdownMenuItem(value: 'Hóa đơn', child: Text('Hóa đơn định kỳ')),
                    DropdownMenuItem(value: 'Y tế', child: Text('Y tế & Thuốc')),
                    DropdownMenuItem(value: 'Dòng họ', child: Text('Đóng góp Dòng họ')),
                    DropdownMenuItem(value: 'Cá nhân', child: Text('Cá nhân')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlgState(() => category = v);
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Đưa vào Quỹ Chung Gia Đình'),
                  subtitle: const Text('Tắt = chỉ giữ riêng ở Sổ Cá Nhân'),
                  value: isShared,
                  onChanged: (v) => setDlgState(() => isShared = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () {
                final amt = int.tryParse(
                      amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                    ) ??
                    0;
                if (titleCtrl.text.trim().isNotEmpty && amt > 0) {
                  state.addExpense(ExpenseRecord(
                    id: 'exp_${DateTime.now().millisecondsSinceEpoch}',
                    title: titleCtrl.text.trim(),
                    amount: amt,
                    category: category,
                    isShared: isShared,
                    date: 'Vừa xong',
                    familyId: isShared ? 'fam-100' : null,
                  ));
                  Navigator.pop(ctx);
                }
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _resolveState(context);

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final filtered = state.expenses.where((e) {
          if (_filter == 'SHARED') return e.isShared;
          if (_filter == 'PERSONAL') return !e.isShared;
          return true;
        }).toList();

        final budget = state.sharedIncomeTotal;
        final spent = state.sharedExpenseTotal;
        final spentRatio = budget <= 0 ? 0.0 : (spent / budget).clamp(0.0, 1.0);
        final spentPercent = (spentRatio * 100).round();

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            elevation: 2,
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Ghi Chi Tiêu',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            backgroundColor: AppTheme.primaryEmeraldDark,
            foregroundColor: Colors.white,
            onPressed: () => _showAddExpenseDialog(state),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
            children: [
              // 1. PREMIUM BANKING-STYLE JADE BALANCE CARD
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                    colors: [
                      AppTheme.primaryDeepPine,
                      AppTheme.primaryEmeraldDark,
                      Color(0xFF0E7A5D),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: AppTheme.coloredShadow(AppTheme.primaryEmeraldDark),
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
                                'QUỸ CHUNG GIA ĐÌNH',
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
                            '${_formatCurrency(state.sharedBalance)} đ',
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
                                  label: 'Ngân sách',
                                  value: '+${_formatCurrency(budget)} đ',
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
                                  value: '-${_formatCurrency(spent)} đ',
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

              const SizedBox(height: 16),

              // 3. CUSTOM PILL SEGMENT SWITCHER
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceSubtle,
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
                      label: 'Quỹ chung',
                      active: _filter == 'SHARED',
                      onTap: () => setState(() => _filter = 'SHARED'),
                    ),
                    _FilterPill(
                      label: 'Cá nhân',
                      active: _filter == 'PERSONAL',
                      onTap: () => setState(() => _filter = 'PERSONAL'),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // 4. GROUPED INSET TRANSACTIONS CARD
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
                        formattedAmount: _formatCurrency(filtered[i].amount),
                        onPromote: () {
                          state.promoteExpenseToFamily(filtered[i].id);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text(
                                'Đã chuyển "${filtered[i].title}" vào Quỹ Chung (các mục riêng tư khác vẫn giữ kín)!',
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
  final String formattedAmount;
  final VoidCallback onPromote;

  const _TransactionRow({
    required this.item,
    required this.formattedAmount,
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

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            children: [
              SoftIconBadge(icon: iconData, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: AppTheme.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${item.category} • ${item.date} • ${item.isShared ? "Quỹ chung" : "Riêng tư"}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${item.isIncome ? "+" : "-"}$formattedAmount đ',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: item.isIncome
                      ? AppTheme.primaryEmeraldDark
                      : AppTheme.inkPrimary,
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
    );
  }
}
