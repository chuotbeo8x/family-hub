import 'package:flutter/material.dart';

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
  const FinancesScreen({super.key, required this.isSeniorMode});

  @override
  State<FinancesScreen> createState() => _FinancesScreenState();
}

class _FinancesScreenState extends State<FinancesScreen> {
  String _filter = 'ALL'; // 'ALL', 'SHARED', 'PERSONAL'

  final List<Expense> _expenses = [
    const Expense(id: '1', title: 'Đi chợ & Bỉm sữa', amount: 520000, category: 'Sinh hoạt', isShared: true, date: 'Hôm nay'),
    const Expense(id: '2', title: 'Tiền điện & Nước tháng 11', amount: 1450000, category: 'Hóa đơn', isShared: true, date: 'Hôm qua'),
    const Expense(id: '3', title: 'Cafe sáng gặp bạn bè', amount: 45000, category: 'Cá nhân', isShared: false, date: '24/11'),
    const Expense(id: '4', title: 'Đóng Quỹ Khuyến Học dòng họ', amount: 1000000, category: 'Dòng họ', isShared: true, date: '20/11'),
  ];

  void _showAddExpenseDialog() {
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    bool isShared = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Ghi Khoản Chi Mới'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Nội dung (ví dụ: Mua thuốc, Tiền điện)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Số tiền (VNĐ)'),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                title: const Text('Đưa vào Quỹ Chung Gia Đình'),
                value: isShared,
                onChanged: (v) => setDlgState(() => isShared = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            FilledButton(
              onPressed: () {
                final amt = int.tryParse(amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
                if (titleCtrl.text.isNotEmpty && amt > 0) {
                  setState(() {
                    _expenses.insert(
                      0,
                      Expense(
                        id: DateTime.now().millisecondsSinceEpoch.toString(),
                        title: titleCtrl.text.trim(),
                        amount: amt,
                        category: 'Khác',
                        isShared: isShared,
                        date: 'Vừa xong',
                      ),
                    );
                  });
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
    final filtered = _expenses.where((e) {
      if (_filter == 'SHARED') return e.isShared;
      if (_filter == 'PERSONAL') return !e.isShared;
      return true;
    }).toList();

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Ghi Chi Tiêu'),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        onPressed: _showAddExpenseDialog,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Total Balance Card
          Card(
            color: const Color(0xFF1B5E20),
            child: Padding(
              padding: const EdgeInsets.all(20),
              children: [
                const Text('Số Dư Quỹ Chung Gia Đình', style: TextStyle(color: Colors.white70, fontSize: 14)),
                const SizedBox(height: 6),
                const Text('18,500,000 đ', style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text('Thu tháng: +12,000,000 đ', style: TextStyle(color: Color(0xFF86EFAC), fontSize: 13)),
                    Text('Chi tháng: -4,500,000 đ', style: TextStyle(color: Color(0xFFFCA5A5), fontSize: 13)),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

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

          const SizedBox(height: 16),

          // Expense items list
          ...filtered.map((item) => Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: item.isShared ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                    child: Icon(
                      item.isShared ? Icons.groups : Icons.person,
                      color: item.isShared ? const Color(0xFF166534) : const Color(0xFF92400E),
                    ),
                  ),
                  title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${item.category} • ${item.date}'),
                  trailing: Text(
                    '-${_formatCurrency(item.amount)} đ',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.redAccent),
                  ),
                ),
              )),
          const SizedBox(height: 60),
        ],
      ),
    );
  }

  String _formatCurrency(int amount) {
    return amount.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );
  }
}
