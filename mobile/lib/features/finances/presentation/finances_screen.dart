import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';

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
          content: Text(
            'Chưa nhận diện được số tiền. Thử nhập: "mua sua cho con 250k quy chung"',
          ),
        ),
      );
      return;
    }

    state.addExpense(ExpenseRecord(
      id: 'exp_${DateTime.now().millisecondsSinceEpoch}',
      title: parsed.description,
      amount: parsed.amount,
      category: parsed.isFamily ? 'Quỹ chung (Quick-Log)' : 'Cá nhân (Quick-Log)',
      isShared: parsed.isFamily,
      date: 'Vừa xong',
      familyId: parsed.isFamily ? 'fam-100' : null,
    ));
    _quickLogCtrl.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Đã ghi: ${parsed.description} (${_formatCurrency(parsed.amount)} đ • ${parsed.isFamily ? "Quỹ chung" : "Cá nhân"})',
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

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            icon: const Icon(Icons.add),
            label: const Text('Ghi Chi Tiêu'),
            backgroundColor: AppTheme.primaryEmerald,
            foregroundColor: Colors.white,
            onPressed: () => _showAddExpenseDialog(state),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 84),
            children: [
              // Dynamic Total Balance Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppTheme.primaryEmeraldDark, AppTheme.primaryEmerald],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Số Dư Quỹ Chung Gia Đình',
                      style: TextStyle(color: Color(0xFFD1FAE5), fontSize: 13.5),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${_formatCurrency(state.sharedBalance)} đ',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Thu/Ngân sách: +${_formatCurrency(state.sharedIncomeTotal)} đ',
                          style: const TextStyle(
                            color: Color(0xFF86EFAC),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Đã chi: -${_formatCurrency(state.sharedExpenseTotal)} đ',
                          style: const TextStyle(
                            color: Color(0xFFFECACA),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Quick-Log Bar (Telegram-style natural language input)
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.bolt, color: AppTheme.primaryAmber),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _quickLogCtrl,
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            isDense: true,
                            hintText: 'Ghi nhanh: "mua sữa 250k quỹ chung"',
                            hintStyle: TextStyle(fontSize: 13),
                          ),
                          onSubmitted: (_) => _handleQuickLog(state),
                        ),
                      ),
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onPressed: () => _handleQuickLog(state),
                        child: const Text('Ghi'),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Filter Segmented Buttons
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'ALL', label: Text('Tất cả')),
                  ButtonSegment(value: 'SHARED', label: Text('Quỹ chung')),
                  ButtonSegment(value: 'PERSONAL', label: Text('Cá nhân')),
                ],
                selected: {_filter},
                onSelectionChanged: (set) => setState(() => _filter = set.first),
              ),

              const SizedBox(height: 14),

              // Expense items list with Promote-to-Family action on personal items
              ...filtered.map((item) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: item.isIncome
                                      ? const Color(0xFFD1FAE5)
                                      : (item.isShared
                                          ? const Color(0xFFE0F2FE)
                                          : const Color(0xFFFEF3C7)),
                                  child: Icon(
                                    item.isIncome
                                        ? Icons.savings
                                        : (item.isShared
                                            ? Icons.groups
                                            : Icons.lock_person),
                                    color: item.isIncome
                                        ? AppTheme.primaryEmeraldDark
                                        : (item.isShared
                                            ? const Color(0xFF0369A1)
                                            : AppTheme.primaryAmberDark),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.title,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14.5,
                                        ),
                                      ),
                                      Text(
                                        '${item.category} • ${item.date} • ${item.isShared ? "Quỹ chung" : "Riêng tư"}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${item.isIncome ? "+" : "-"}${_formatCurrency(item.amount)} đ',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14.5,
                                    color: item.isIncome
                                        ? AppTheme.primaryEmeraldDark
                                        : AppTheme.loveRose,
                                  ),
                                ),
                              ],
                            ),
                            if (!item.isShared && !item.isIncome) ...[
                              const Divider(height: 16),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Chỉ mình bạn thấy khoản chi này',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                  TextButton.icon(
                                    icon: const Icon(Icons.share, size: 16),
                                    label: const Text('Đưa vào Quỹ chung'),
                                    onPressed: () {
                                      state.promoteExpenseToFamily(item.id);
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Đã chia sẻ "${item.title}" vào Quỹ Chung (các mục riêng tư khác vẫn được bảo mật)!',
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  )),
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
