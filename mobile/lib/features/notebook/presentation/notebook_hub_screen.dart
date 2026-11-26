import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../finances/presentation/finances_screen.dart';
import '../../vault/presentation/vault_screen.dart';

/// Shows the Module Configuration BottomSheet (Core locked ON, Optional toggled instantaneously).
void showModuleConfigSheet(BuildContext context, FamilyHubState state) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return AnimatedBuilder(
        animation: state,
        builder: (ctx, _) {
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.78,
            maxChildSize: 0.92,
            minChildSize: 0.45,
            builder: (ctx, scrollCtrl) {
              return ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.all(20),
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Quản Lý Mô-Đun Gia Đình',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Mô-Đun Cốt Lõi (Core — Luôn Bật)',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF9F1239),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _coreLockedTile(
                    icon: Icons.favorite,
                    color: AppTheme.loveRose,
                    title: 'Nhịp Cầu Yêu Thương & Vòng Tròn Gắn Kết',
                    subtitle: 'Linh hồn hệ thống: Nhắc hỏi thăm bố mẹ, gửi tin yêu thương',
                  ),
                  _coreLockedTile(
                    icon: Icons.account_balance_wallet,
                    color: AppTheme.primaryEmerald,
                    title: 'Thu Chi & Hóa Đơn Định Kỳ',
                    subtitle: 'Tách biệt Sổ Cá Nhân & Quỹ Chung Gia Đình',
                  ),
                  _coreLockedTile(
                    icon: Icons.security,
                    color: const Color(0xFF2563EB),
                    title: 'Két Giấy Tờ AES-256 & Break-Glass',
                    subtitle: 'Mã hóa giấy tờ quan trọng và ủy quyền khẩn cấp',
                  ),
                  _coreLockedTile(
                    icon: Icons.account_tree,
                    color: AppTheme.primaryAmber,
                    title: 'Cây Phả Hệ Dual-View & Lịch Giỗ Âm Lịch',
                    subtitle: 'Thuật toán thiên văn Hồ Ngọc Đức (GMT+7)',
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Mô-Đun Mở Rộng (Tùy Chọn Bật / Tắt)',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryEmeraldDark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...FamilyHubState.optionalModulesMeta.map((meta) {
                    final enabled = state.isModuleEnabled(meta.id);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: SwitchListTile(
                        secondary: Icon(meta.icon, color: AppTheme.primaryEmerald),
                        title: Text(
                          meta.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          meta.subtitle,
                          style: const TextStyle(fontSize: 12),
                        ),
                        value: enabled,
                        activeThumbColor: AppTheme.primaryEmerald,
                        onChanged: (val) => state.toggleModule(meta.id, val),
                      ),
                    );
                  }),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Hoàn Tất'),
                  ),
                ],
              );
            },
          );
        },
      );
    },
  );
}

Widget _coreLockedTile({
  required IconData icon,
  required Color color,
  required String title,
  required String subtitle,
}) {
  return Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF1F2),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFFECDD3)),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
        const Chip(
          label: Text(
            'Khóa Bật',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
          backgroundColor: Color(0xFFFECDD3),
        ),
      ],
    ),
  );
}

/// Tab 3: Sổ Tay (Vận Hành Toàn Diện) — Spec Section 4.3 & Section 5
class NotebookHubScreen extends StatefulWidget {
  const NotebookHubScreen({super.key});

  @override
  State<NotebookHubScreen> createState() => _NotebookHubScreenState();
}

class _NotebookHubScreenState extends State<NotebookHubScreen> {
  String _selectedSubTab = 'finance';

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);

    final tabs = <({String id, String label, IconData icon})>[
      (id: 'finance', label: 'Thu Chi', icon: Icons.account_balance_wallet),
      (id: 'vault', label: 'Két AES-256', icon: Icons.security),
      if (state.isModuleEnabled(OptionalModule.loans))
        (id: 'loans', label: 'Vay & Nợ', icon: Icons.credit_card),
      if (state.isModuleEnabled(OptionalModule.health))
        (id: 'health', label: 'Y Tế & Tiêm', icon: Icons.medical_services),
      if (state.isModuleEnabled(OptionalModule.education))
        (id: 'education', label: 'Học Tập', icon: Icons.school),
      if (state.isModuleEnabled(OptionalModule.vehicles))
        (id: 'vehicles', label: 'Xe Cộ', icon: Icons.directions_car),
      if (state.isModuleEnabled(OptionalModule.notes))
        (id: 'notes', label: 'Ghi Chú', icon: Icons.sticky_note_2),
      if (state.isModuleEnabled(OptionalModule.mealPlan))
        (id: 'meals', label: 'Thực Đơn', icon: Icons.restaurant_menu),
    ];

    if (!tabs.any((t) => t.id == _selectedSubTab)) {
      _selectedSubTab = 'finance';
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sổ Tay Vận Hành Gia Đình',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Mô-đun cốt lõi & tiện ích mở rộng',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                icon: const Icon(Icons.tune, size: 18),
                label: const Text('Quản lý mô-đun', style: TextStyle(fontSize: 12.5)),
                onPressed: () => showModuleConfigSheet(context, state),
              ),
            ],
          ),
        ),

        // Horizontal sub-module selector
        SizedBox(
          height: 46,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: tabs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (ctx, idx) {
              final tab = tabs[idx];
              final selected = tab.id == _selectedSubTab;
              return ChoiceChip(
                avatar: Icon(
                  tab.icon,
                  size: 16,
                  color: selected ? Colors.white : AppTheme.primaryEmeraldDark,
                ),
                label: Text(tab.label),
                selected: selected,
                selectedColor: AppTheme.primaryEmerald,
                labelStyle: TextStyle(
                  color: selected ? Colors.white : const Color(0xFF1F2937),
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                ),
                onSelected: (_) => setState(() => _selectedSubTab = tab.id),
              );
            },
          ),
        ),

        const SizedBox(height: 6),

        Expanded(
          child: _buildSelectedModuleBody(context, state),
        ),
      ],
    );
  }

  Widget _buildSelectedModuleBody(BuildContext context, FamilyHubState state) {
    switch (_selectedSubTab) {
      case 'finance':
        return const FinancesScreen(isSeniorMode: false);
      case 'vault':
        return const VaultScreen();
      case 'loans':
        return _buildLoansView(state);
      case 'health':
        return _buildHealthView(state);
      case 'education':
        return _buildEducationView(state);
      case 'vehicles':
        return _buildVehiclesView(context, state);
      case 'notes':
        return _buildNotesView(context, state);
      case 'meals':
        return _buildMealsView(state);
      default:
        return const FinancesScreen(isSeniorMode: false);
    }
  }

  Widget _buildLoansView(FamilyHubState state) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Quản Lý Khoản Vay & Trả Góp Định Kỳ',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        ...state.loans.map((loan) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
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
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          Chip(
                            label: Text(
                              loan.lender,
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Dư nợ còn lại: ${_fmt(loan.remainingAmount)} đ',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.loveRose,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Gốc + Lãi tháng này: ${_fmt(loan.monthlyPayment)} đ • Hạn nộp: ${loan.dueDate}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: loan.paidThisMonth
                                ? AppTheme.primaryEmerald
                                : const Color(0xFF4338CA),
                          ),
                          icon: Icon(
                            loan.paidThisMonth ? Icons.check_circle : Icons.payments,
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
              ),
            )),
      ],
    );
  }

  Widget _buildHealthView(FamilyHubState state) {
    final completedShots = state.vaccines.where((v) => v.completed).length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Sổ Tiêm Chủng Bé Bắp (18 tháng)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    Chip(
                      label: Text(
                        '$completedShots/${state.vaccines.length} mũi',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      backgroundColor: const Color(0xFFD1FAE5),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Cân nặng: 11.8 kg • Chiều cao: 84 cm',
                  style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                ),
                const Divider(height: 20),
                ...state.vaccines.map((shot) => CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: AppTheme.primaryEmerald,
                      value: shot.completed,
                      onChanged: (_) => state.toggleVaccine(shot.id),
                      title: Text(
                        shot.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          decoration:
                              shot.completed ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      subtitle: Text('Lịch tiêm: ${shot.scheduledDate}'),
                    )),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Tủ Thuốc & Nhắc Uống Thuốc Gia Đình',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...state.medicineDoses.map((dose) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: Icon(
                    dose.taken ? Icons.check_circle : Icons.medication,
                    color: dose.taken ? AppTheme.primaryEmerald : AppTheme.loveRose,
                  ),
                  title: Text(
                    '${dose.title} (${dose.timeLabel})',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text('${dose.memberName} • ${dose.dosage}'),
                  trailing: Switch(
                    value: dose.taken,
                    activeThumbColor: AppTheme.primaryEmerald,
                    onChanged: (_) => state.toggleMedicineTaken(dose.alarmId),
                  ),
                ),
              ),
            )),
      ],
    );
  }

  Widget _buildEducationView(FamilyHubState state) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'Học Tập & Lịch Thi Con Cái',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
                ),
                SizedBox(height: 10),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.event, color: AppTheme.primaryEmerald),
                  title: Text(
                    'Lịch thi Học kỳ I — Cháu Nguyễn Minh An (Lớp 7)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  subtitle: Text('Bắt đầu từ 18/12/2026 • Đã đồng bộ nhắc ôn tập'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Kết Nối Quỹ Khuyến Học & Sổ Vàng Dòng Họ',
          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...state.scholarshipAwards.map((award) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                color: const Color(0xFFFFFBEB),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: Color(0xFFFCD34D)),
                ),
                child: ListTile(
                  leading: const Icon(
                    Icons.emoji_events,
                    color: AppTheme.primaryAmber,
                    size: 32,
                  ),
                  title: Text(
                    award.studentName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${award.achievement} (${award.schoolYear})\nPhần thưởng Quỹ Khuyến Học: ${_fmt(award.rewardAmount)} đ',
                  ),
                  isThreeLine: true,
                ),
              ),
            )),
      ],
    );
  }

  Widget _buildVehiclesView(BuildContext context, FamilyHubState state) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Phương Tiện Xe Cộ & Hạn Đăng Kiểm',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        ...state.vehicles.map((v) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.directions_car,
                              color: Color(0xFF0284C7), size: 28),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${v.name} (${v.plate})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  'Người lái chính: ${v.driver} • ODO: ${_fmt(v.odometerKm)} km',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Hạn đăng kiểm: ${v.inspectionDue}',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              Text(
                                'Hạn bảo hiểm TNDS: ${v.insuranceDue}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                          FilledButton.tonal(
                            onPressed: () {
                              state.toggleInspectionBooked(v.id);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    v.inspectionBooked
                                        ? 'Đã hủy lịch đăng kiểm ${v.plate}'
                                        : 'Đã đặt lịch đăng kiểm cho ${v.plate}!',
                                  ),
                                ),
                              );
                            },
                            child: Text(v.inspectionBooked ? 'Đã đặt ✓' : 'Đặt lịch'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            )),
      ],
    );
  }

  Widget _buildNotesView(BuildContext context, FamilyHubState state) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.note_add),
        label: const Text('Thêm Ghi Chú'),
        backgroundColor: AppTheme.primaryEmerald,
        foregroundColor: Colors.white,
        onPressed: () {
          final titleCtrl = TextEditingController();
          final bodyCtrl = TextEditingController();
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Thêm Ghi Chú Dùng Chung'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Tiêu đề'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: bodyCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Nội dung'),
                  ),
                ],
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
                FilledButton(
                  onPressed: () {
                    state.addSharedNote(titleCtrl.text, bodyCtrl.text);
                    Navigator.pop(ctx);
                  },
                  child: const Text('Lưu'),
                ),
              ],
            ),
          );
        },
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 84),
        children: [
          const Text(
            'Ghi Chú Dùng Chung Trong Gia Đình',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          ...state.sharedNotes.map((note) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                note.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            Text(
                              note.updatedBy,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 16),
                        Text(
                          note.content,
                          style: const TextStyle(fontSize: 13.5, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ),
              )),
        ],
      ),
    );
  }

  Widget _buildMealsView(FamilyHubState state) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Kế Hoạch Thực Đơn Tuần Này',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        ...state.weeklyMeals.entries.map((entry) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFFD1FAE5),
                    child: Text(
                      entry.key.replaceFirst('Thứ ', 'T').replaceFirst('Chủ Nhật', 'CN'),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: AppTheme.primaryEmeraldDark,
                      ),
                    ),
                  ),
                  title: Text(
                    entry.key,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(entry.value),
                  trailing: TextButton(
                    child: const Text('Chọn tối nay'),
                    onPressed: () {
                      state.updateTonightDinner(
                        entry.value,
                        planner: 'Chọn từ Thực đơn tuần',
                      );
                    },
                  ),
                ),
              ),
            )),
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
