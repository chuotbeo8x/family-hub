import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../finances/presentation/finances_screen.dart';
import '../../vault/presentation/vault_screen.dart';

/// Shows the Module Configuration BottomSheet (Core locked ON, Optional toggled instantaneously).
void showModuleConfigSheet(BuildContext context, FamilyHubState state) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      return AnimatedBuilder(
        animation: state,
        builder: (ctx, _) {
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.8,
            maxChildSize: 0.94,
            minChildSize: 0.5,
            builder: (ctx, scrollCtrl) {
              return ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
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
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Quản Lý Mô-Đun',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'MÔ-ĐUN CỐT LÕI (LUÔN BẬT)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                      color: AppTheme.loveRoseDark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _coreLockedTile(
                    icon: Icons.favorite_rounded,
                    color: AppTheme.loveRose,
                    title: 'Nhịp Cầu Yêu Thương',
                    subtitle: 'Linh hồn hệ thống: Nhắc hỏi thăm & gửi tin yêu thương',
                  ),
                  _coreLockedTile(
                    icon: Icons.account_balance_wallet_rounded,
                    color: AppTheme.primaryEmerald,
                    title: 'Thu Chi & Hóa Đơn Định Kỳ',
                    subtitle: 'Tách biệt Sổ Cá Nhân & Quỹ Chung Gia Đình',
                  ),
                  _coreLockedTile(
                    icon: Icons.shield_rounded,
                    color: const Color(0xFF2563EB),
                    title: 'Két Giấy Tờ AES-256 & Break-Glass',
                    subtitle: 'Mã hóa giấy tờ quan trọng và ủy quyền khẩn cấp',
                  ),
                  _coreLockedTile(
                    icon: Icons.account_tree_rounded,
                    color: AppTheme.primaryAmber,
                    title: 'Cây Phả Hệ Dual-View & Lịch Giỗ',
                    subtitle: 'Thuật toán thiên văn Hồ Ngọc Đức (GMT+7)',
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'MÔ-ĐUN MỞ RỘNG (BẬT / TẮT LINH HOẠT)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                      color: AppTheme.primaryEmeraldDark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...FamilyHubState.optionalModulesMeta.map((meta) {
                    final enabled = state.isModuleEnabled(meta.id);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SoftSurfaceCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        boxShadow: const [],
                        color: AppTheme.warmIvoryBg,
                        child: Row(
                          children: [
                            SoftIconBadge(
                              icon: meta.icon,
                              color: AppTheme.primaryEmerald,
                              backgroundColor: Colors.white,
                              size: 40,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    meta.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  Text(
                                    meta.subtitle,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.inkMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: enabled,
                              activeThumbColor: AppTheme.primaryEmerald,
                              onChanged: (val) => state.toggleModule(meta.id, val),
                            ),
                          ],
                        ),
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
      color: const Color(0xFFF1F5F9),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        SoftIconBadge(
          icon: icon,
          color: color,
          backgroundColor: Colors.white,
          size: 38,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 11.5, color: AppTheme.inkMuted),
              ),
            ],
          ),
        ),
        const StatusPill(
          label: 'Core',
          backgroundColor: Color(0xFFFFE4E6),
          textColor: AppTheme.loveRoseDark,
          fontSize: 10.5,
        ),
      ],
    ),
  );
}

/// Tab 3: Sổ Tay (Vận Hành Toàn Diện) — Full CRUD + Detail Views for all 8 Modules.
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

    final tabs = <({String id, String label, IconData icon, Color color})>[
      (
        id: 'finance',
        label: 'Thu Chi',
        icon: Icons.account_balance_wallet_rounded,
        color: AppTheme.primaryEmeraldDark,
      ),
      (
        id: 'vault',
        label: 'Két AES-256',
        icon: Icons.shield_rounded,
        color: AppTheme.inkPrimary,
      ),
      if (state.isModuleEnabled(OptionalModule.loans))
        (
          id: 'loans',
          label: 'Vay & Nợ',
          icon: Icons.credit_card_rounded,
          color: AppTheme.accentIndigo,
        ),
      if (state.isModuleEnabled(OptionalModule.health))
        (
          id: 'health',
          label: 'Y Tế',
          icon: Icons.medical_services_rounded,
          color: AppTheme.loveRose,
        ),
      if (state.isModuleEnabled(OptionalModule.education))
        (
          id: 'education',
          label: 'Học Tập',
          icon: Icons.school_rounded,
          color: AppTheme.primaryAmberDark,
        ),
      if (state.isModuleEnabled(OptionalModule.vehicles))
        (
          id: 'vehicles',
          label: 'Xe Cộ',
          icon: Icons.directions_car_rounded,
          color: AppTheme.accentSky,
        ),
      if (state.isModuleEnabled(OptionalModule.notes))
        (
          id: 'notes',
          label: 'Ghi Chú',
          icon: Icons.sticky_note_2_rounded,
          color: AppTheme.accentViolet,
        ),
      if (state.isModuleEnabled(OptionalModule.mealPlan))
        (
          id: 'meals',
          label: 'Thực Đơn',
          icon: Icons.restaurant_menu_rounded,
          color: AppTheme.accentTeal,
        ),
    ];

    if (!tabs.any((t) => t.id == _selectedSubTab)) {
      _selectedSubTab = 'finance';
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Sổ Tay Gia Đình',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: AppTheme.inkPrimary,
                ),
              ),
              GestureDetector(
                onTap: () => showModuleConfigSheet(context, state),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(100),
                    boxShadow: AppTheme.softShadow,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.tune_rounded, size: 15, color: AppTheme.inkPrimary),
                      SizedBox(width: 6),
                      Text(
                        'Quản lý mô-đun',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.inkPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // Horizontal per-module pill switcher
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: tabs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (ctx, idx) {
              final tab = tabs[idx];
              final selected = tab.id == _selectedSubTab;
              return GestureDetector(
                onTap: () => setState(() => _selectedSubTab = tab.id),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: selected ? tab.color : Colors.white,
                    borderRadius: BorderRadius.circular(100),
                    boxShadow: selected
                        ? AppTheme.coloredShadow(tab.color)
                        : AppTheme.softShadow,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        tab.icon,
                        size: 16,
                        color: selected ? Colors.white : tab.color,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        tab.label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : AppTheme.inkPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 8),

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
      default:
        return const FinancesScreen(isSeniorMode: false);
    }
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
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                loan.title,
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              StatusPill(
                label: loan.lender,
                backgroundColor: const Color(0xFFEEF2FF),
                textColor: AppTheme.accentIndigo,
              ),
              const SizedBox(height: 14),
              Text(
                'Dư nợ hiện tại: ${_fmt(loan.remainingAmount)} đ',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.loveRoseDark,
                ),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: LinearProgressIndicator(
                  value: paidPct,
                  minHeight: 8,
                  backgroundColor: AppTheme.surfaceSubtle,
                  valueColor:
                      const AlwaysStoppedAnimation(AppTheme.accentIndigo),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Đã trả ${(paidPct * 100).round()}% • Gốc+Lãi/tháng: ${_fmt(loan.monthlyPayment)} đ • Ước tính còn ~$monthsLeft kỳ • Hạn: ${loan.dueDate}',
                style: const TextStyle(fontSize: 12.5, color: AppTheme.inkMuted),
              ),
              if (loan.note.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Ghi chú: ${loan.note}',
                  style: const TextStyle(fontSize: 13.5, height: 1.45),
                ),
              ],
              const SizedBox(height: 18),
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
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.loveRose,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa'),
                      onPressed: () {
                        state.removeLoan(loan.id);
                        Navigator.pop(ctx);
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

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Thêm Khoản Vay / Trả Góp' : 'Sửa Khoản Vay'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Tên khoản vay *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: lenderCtrl,
                decoration: const InputDecoration(labelText: 'Ngân hàng / Bên cho vay'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: remCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Dư nợ còn lại (VNĐ) *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: payCtrl,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Gốc + Lãi hàng tháng (VNĐ) *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dueCtrl,
                decoration: const InputDecoration(labelText: 'Ngày đến hạn'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Ghi chú / Lãi suất'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () {
              final rem = int.tryParse(
                    remCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                  ) ??
                  0;
              final pay = int.tryParse(
                    payCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                  ) ??
                  0;
              if (titleCtrl.text.trim().isEmpty || rem <= 0) return;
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
              Navigator.pop(ctx);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  Widget _buildLoansView(BuildContext context, FamilyHubState state) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm Khoản Vay'),
        backgroundColor: AppTheme.accentIndigo,
        foregroundColor: Colors.white,
        onPressed: () => _showLoanEditorDialog(context, state),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 84),
        children: [
          const SectionHeader(title: 'Khoản Vay & Trả Góp (Chạm Xem Chi Tiết)'),
          const SizedBox(height: 12),
          ...state.loans.map((loan) {
            final orig = loan.originalAmount > 0
                ? loan.originalAmount
                : loan.remainingAmount;
            final paidPct = orig <= 0
                ? 0.0
                : ((orig - loan.remainingAmount) / orig).clamp(0.0, 1.0);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(18),
                onTap: () => _showLoanDetailSheet(context, state, loan),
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
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                              color: AppTheme.inkPrimary,
                            ),
                          ),
                        ),
                        StatusPill(
                          label: loan.lender,
                          backgroundColor: const Color(0xFFEEF2FF),
                          textColor: AppTheme.accentIndigo,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Dư nợ: ${_fmt(loan.remainingAmount)} đ',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.loveRoseDark,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(100),
                      child: LinearProgressIndicator(
                        value: paidPct,
                        minHeight: 6,
                        backgroundColor: AppTheme.surfaceSubtle,
                        valueColor:
                            const AlwaysStoppedAnimation(AppTheme.accentIndigo),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Gốc + Lãi: ${_fmt(loan.monthlyPayment)} đ/tháng • Hạn ${loan.dueDate}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 12),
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
                              ? 'Đã thanh toán kỳ này ✓'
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
    final memberCtrl =
        TextEditingController(text: existing?.memberName ?? 'Bé Bắp (18 tháng)');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final dateCtrl =
        TextEditingController(text: existing?.scheduledDate ?? '15/12/2026');
    final noteCtrl = TextEditingController(text: existing?.clinicNote ?? '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Thêm Mũi Tiêm Chủng' : 'Chi Tiết / Sửa Mũi Tiêm'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: memberCtrl,
                decoration: const InputDecoration(labelText: 'Thành viên'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Tên vắc-xin *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dateCtrl,
                decoration: const InputDecoration(labelText: 'Ngày tiêm / Dự kiến'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Phòng tiêm / Phản ứng sau tiêm'),
              ),
            ],
          ),
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () {
                state.removeVaccine(existing.id);
                Navigator.pop(ctx);
              },
              child: const Text('Xóa', style: TextStyle(color: AppTheme.loveRose)),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.trim().isEmpty) return;
              if (existing == null) {
                state.addVaccine(VaccineShot(
                  id: 'vac_${DateTime.now().millisecondsSinceEpoch}',
                  memberName: memberCtrl.text.trim(),
                  name: nameCtrl.text.trim(),
                  scheduledDate: dateCtrl.text.trim(),
                  clinicNote: noteCtrl.text.trim(),
                ));
              } else {
                state.updateVaccine(existing.copyWith(
                  memberName: memberCtrl.text.trim(),
                  name: nameCtrl.text.trim(),
                  scheduledDate: dateCtrl.text.trim(),
                  clinicNote: noteCtrl.text.trim(),
                ));
              }
              Navigator.pop(ctx);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  void _showMedicineEditorDialog(
    BuildContext context,
    FamilyHubState state, {
    MedicineDose? existing,
  }) {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final timeCtrl = TextEditingController(text: existing?.timeLabel ?? '08:00');
    final dosageCtrl = TextEditingController(text: existing?.dosage ?? '');
    final memberCtrl =
        TextEditingController(text: existing?.memberName ?? 'Ông Nội');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Thêm Lịch Uống Thuốc' : 'Sửa Lịch Uống Thuốc'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Tên cữ thuốc *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: timeCtrl,
                decoration: const InputDecoration(labelText: 'Giờ nhắc (HH:mm) *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: memberCtrl,
                decoration: const InputDecoration(labelText: 'Người uống'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dosageCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Liều dùng & Hướng dẫn'),
              ),
            ],
          ),
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () async {
                await state.removeMedicineDose(existing.alarmId);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Xóa', style: TextStyle(color: AppTheme.loveRose)),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () async {
              if (titleCtrl.text.trim().isEmpty) return;
              if (existing == null) {
                await state.addMedicineDose(
                  title: titleCtrl.text,
                  timeLabel: timeCtrl.text,
                  dosage: dosageCtrl.text,
                  memberName: memberCtrl.text,
                );
              } else {
                await state.updateMedicineDose(existing.copyWith(
                  title: titleCtrl.text.trim(),
                  timeLabel: timeCtrl.text.trim(),
                  dosage: dosageCtrl.text.trim(),
                  memberName: memberCtrl.text.trim(),
                ));
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Lưu & Đặt Chuông'),
          ),
        ],
      ),
    );
  }

  Widget _buildHealthView(BuildContext context, FamilyHubState state) {
    final completedShots = state.vaccines.where((v) => v.completed).length;
    final ratio =
        state.vaccines.isEmpty ? 0.0 : completedShots / state.vaccines.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sổ Tiêm Chủng Gia Đình',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          'Bé Bắp • 11.8 kg • 84 cm (Chạm mũi tiêm để sửa)',
                          style: TextStyle(fontSize: 12, color: AppTheme.inkMuted),
                        ),
                      ],
                    ),
                  ),
                  StatusPill(
                    label: '$completedShots/${state.vaccines.length} mũi',
                    backgroundColor: const Color(0xFFD1FAE5),
                    textColor: AppTheme.primaryEmeraldDark,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 7,
                  backgroundColor: AppTheme.surfaceSubtle,
                  valueColor:
                      const AlwaysStoppedAnimation(AppTheme.primaryEmerald),
                ),
              ),
              const SizedBox(height: 8),
              ...state.vaccines.map((shot) => ListTile(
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
                        fontSize: 14,
                        decoration:
                            shot.completed ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    subtitle: Text(
                      '${shot.memberName} • ${shot.scheduledDate}${shot.clinicNote.isNotEmpty ? "\n${shot.clinicNote}" : ""}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.edit_outlined,
                        size: 18, color: AppTheme.inkMuted),
                    onTap: () =>
                        _showVaccineDetailOrEditor(context, state, existing: shot),
                  )),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Thêm Mũi Tiêm Mới'),
                  onPressed: () => _showVaccineDetailOrEditor(context, state),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        SectionHeader(
          title: 'Tủ Thuốc & Chuông Báo',
          actionLabel: '+ Thêm thuốc',
          onAction: () => _showMedicineEditorDialog(context, state),
        ),
        const SizedBox(height: 10),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (var i = 0; i < state.medicineDoses.length; i++) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    indent: 68,
                    endIndent: 16,
                    color: AppTheme.borderNeutral,
                  ),
                ListTile(
                  onTap: () => _showMedicineEditorDialog(
                    context,
                    state,
                    existing: state.medicineDoses[i],
                  ),
                  leading: SoftIconBadge(
                    icon: state.medicineDoses[i].taken
                        ? Icons.check_circle_rounded
                        : Icons.medication_rounded,
                    color: state.medicineDoses[i].taken
                        ? AppTheme.primaryEmerald
                        : AppTheme.loveRose,
                  ),
                  title: Text(
                    '${state.medicineDoses[i].title} (${state.medicineDoses[i].timeLabel})',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  subtitle: Text(
                    '${state.medicineDoses[i].memberName} • ${state.medicineDoses[i].dosage}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Switch(
                    value: state.medicineDoses[i].taken,
                    activeThumbColor: AppTheme.primaryEmerald,
                    onChanged: (_) =>
                        state.toggleMedicineTaken(state.medicineDoses[i].alarmId),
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
    final studentCtrl = TextEditingController(
      text: existing?.studentName ?? 'Nguyễn Minh An (Lớp 7)',
    );
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final dateCtrl =
        TextEditingController(text: existing?.examDate ?? '18/12/2026');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Thêm Lịch Thi / Học Tập' : 'Sửa Lịch Thi'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: studentCtrl,
                decoration: const InputDecoration(labelText: 'Tên con / lớp'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Kỳ thi / Môn học *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: dateCtrl,
                decoration: const InputDecoration(labelText: 'Ngày thi'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Nội dung ôn tập'),
              ),
            ],
          ),
        ),
        actions: [
          if (existing != null)
            TextButton(
              onPressed: () {
                state.removeExamSchedule(existing.id);
                Navigator.pop(ctx);
              },
              child: const Text('Xóa', style: TextStyle(color: AppTheme.loveRose)),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () {
              if (titleCtrl.text.trim().isEmpty) return;
              if (existing == null) {
                state.addExamSchedule(ExamSchedule(
                  id: 'ex_${DateTime.now().millisecondsSinceEpoch}',
                  studentName: studentCtrl.text.trim(),
                  title: titleCtrl.text.trim(),
                  examDate: dateCtrl.text.trim(),
                  notes: notesCtrl.text.trim(),
                ));
              } else {
                state.updateExamSchedule(existing.copyWith(
                  studentName: studentCtrl.text.trim(),
                  title: titleCtrl.text.trim(),
                  examDate: dateCtrl.text.trim(),
                  notes: notesCtrl.text.trim(),
                ));
              }
              Navigator.pop(ctx);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  void _showAddScholarshipDialog(BuildContext context, FamilyHubState state) {
    final nameCtrl = TextEditingController();
    final achCtrl = TextEditingController();
    final yearCtrl = TextEditingController(text: '2026 - 2027');
    final amtCtrl = TextEditingController(text: '500000');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đề Xuất Khen Thưởng Quỹ Khuyến Học'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Họ tên cháu / chi họ *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: achCtrl,
                decoration: const InputDecoration(labelText: 'Thành tích đạt được *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: yearCtrl,
                decoration: const InputDecoration(labelText: 'Năm học'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amtCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Mức thưởng (VNĐ)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.trim().isEmpty || achCtrl.text.trim().isEmpty) {
                return;
              }
              final amt = int.tryParse(
                    amtCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                  ) ??
                  500000;
              state.addScholarshipAward(ScholarshipAward(
                id: 'sch_${DateTime.now().millisecondsSinceEpoch}',
                studentName: nameCtrl.text.trim(),
                achievement: achCtrl.text.trim(),
                schoolYear: yearCtrl.text.trim(),
                rewardAmount: amt,
              ));
              Navigator.pop(ctx);
            },
            child: const Text('Lưu Sổ Vàng'),
          ),
        ],
      ),
    );
  }

  Widget _buildEducationView(BuildContext context, FamilyHubState state) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        SectionHeader(
          title: 'Lịch Thi & Học Tập Con Cái',
          actionLabel: '+ Lịch thi',
          onAction: () => _showExamEditorDialog(context, state),
        ),
        const SizedBox(height: 10),
        ...state.examSchedules.map((ex) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(16),
                onTap: () => _showExamEditorDialog(context, state, existing: ex),
                child: Row(
                  children: [
                    const SoftIconBadge(
                      icon: Icons.school_rounded,
                      color: AppTheme.primaryEmerald,
                      size: 46,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ex.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          Text(
                            '${ex.studentName} • Ngày thi: ${ex.examDate}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.inkMuted,
                            ),
                          ),
                          if (ex.notes.isNotEmpty)
                            Text(
                              ex.notes,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.inkSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Icon(Icons.edit_outlined,
                        size: 18, color: AppTheme.inkMuted),
                  ],
                ),
              ),
            )),
        const SizedBox(height: 14),
        SectionHeader(
          title: 'Quỹ Khuyến Học & Sổ Vàng Dòng Họ',
          actionLabel: '+ Khen thưởng',
          onAction: () => _showAddScholarshipDialog(context, state),
        ),
        const SizedBox(height: 10),
        ...state.scholarshipAwards.map((award) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(16),
                color: Colors.white,
                child: Row(
                  children: [
                    const SoftIconBadge(
                      icon: Icons.emoji_events_rounded,
                      color: AppTheme.primaryAmber,
                      size: 46,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            award.studentName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${award.achievement} (${award.schoolYear})',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          StatusPill(
                            label: 'Thưởng Quỹ Họ: ${_fmt(award.rewardAmount)} đ',
                            backgroundColor: const Color(0xFFFEF3C7),
                            textColor: AppTheme.primaryAmberDark,
                            fontSize: 11,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded,
                          size: 18, color: AppTheme.inkMuted),
                      onPressed: () => state.removeScholarshipAward(award.id),
                    ),
                  ],
                ),
              ),
            )),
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
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${v.name} (${v.plate})',
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Người lái chính: ${v.driver} • ODO: ${_fmt(v.odometerKm)} km',
                style: const TextStyle(fontSize: 13.5, color: AppTheme.inkMuted),
              ),
              const Divider(height: 24, color: AppTheme.borderNeutral),
              Text('• Hạn đăng kiểm: ${v.inspectionDue}',
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text('• Hạn bảo hiểm TNDS: ${v.insuranceDue}',
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
              if (v.maintenanceNote.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Nhật ký bảo dưỡng: ${v.maintenanceNote}',
                    style: const TextStyle(fontSize: 13.5),
                  ),
                ),
              ],
              const SizedBox(height: 18),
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
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.loveRose,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa xe'),
                      onPressed: () {
                        state.removeVehicle(v.id);
                        Navigator.pop(ctx);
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
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final plateCtrl = TextEditingController(text: existing?.plate ?? '');
    final driverCtrl = TextEditingController(text: existing?.driver ?? 'Bố Hùng');
    final odoCtrl = TextEditingController(
      text: existing != null ? '${existing.odometerKm}' : '0',
    );
    final inspCtrl =
        TextEditingController(text: existing?.inspectionDue ?? '16/12/2026');
    final insCtrl =
        TextEditingController(text: existing?.insuranceDue ?? '01/03/2027');
    final maintCtrl =
        TextEditingController(text: existing?.maintenanceNote ?? '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Thêm Phương Tiện' : 'Cập Nhật Xe'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Tên xe *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: plateCtrl,
                decoration: const InputDecoration(labelText: 'Biển số *'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: driverCtrl,
                      decoration: const InputDecoration(labelText: 'Người lái'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: odoCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'ODO (km)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: inspCtrl,
                decoration: const InputDecoration(labelText: 'Hạn đăng kiểm'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: insCtrl,
                decoration: const InputDecoration(labelText: 'Hạn bảo hiểm TNDS'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: maintCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Ghi chú thay dầu / bảo dưỡng'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.trim().isEmpty || plateCtrl.text.trim().isEmpty) {
                return;
              }
              final odo = int.tryParse(
                    odoCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                  ) ??
                  0;
              if (existing == null) {
                state.addVehicle(VehicleRecord(
                  id: 'veh_${DateTime.now().millisecondsSinceEpoch}',
                  name: nameCtrl.text.trim(),
                  plate: plateCtrl.text.trim(),
                  driver: driverCtrl.text.trim(),
                  odometerKm: odo,
                  inspectionDue: inspCtrl.text.trim(),
                  insuranceDue: insCtrl.text.trim(),
                  maintenanceNote: maintCtrl.text.trim(),
                ));
              } else {
                state.updateVehicle(existing.copyWith(
                  name: nameCtrl.text.trim(),
                  plate: plateCtrl.text.trim(),
                  driver: driverCtrl.text.trim(),
                  odometerKm: odo,
                  inspectionDue: inspCtrl.text.trim(),
                  insuranceDue: insCtrl.text.trim(),
                  maintenanceNote: maintCtrl.text.trim(),
                ));
              }
              Navigator.pop(ctx);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  Widget _buildVehiclesView(BuildContext context, FamilyHubState state) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm Xe'),
        backgroundColor: AppTheme.accentSky,
        foregroundColor: Colors.white,
        onPressed: () => _showVehicleEditorDialog(context, state),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 84),
        children: [
          const SectionHeader(title: 'Phương Tiện & Đăng Kiểm (Chạm Xem Chi Tiết)'),
          const SizedBox(height: 12),
          ...state.vehicles.map((v) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SoftSurfaceCard(
                  padding: const EdgeInsets.all(16),
                  onTap: () => _showVehicleDetailSheet(context, state, v),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const SoftIconBadge(
                            icon: Icons.directions_car_rounded,
                            color: Color(0xFF0284C7),
                            size: 46,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  v.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15.5,
                                  ),
                                ),
                                Text(
                                  '${v.driver} • ODO ${_fmt(v.odometerKm)} km',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppTheme.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceSubtle,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              v.plate,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                                letterSpacing: 0.4,
                              ),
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
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                'Bảo hiểm TNDS: ${v.insuranceDue}',
                                style: const TextStyle(
                                  fontSize: 12,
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
                            child: Text(v.inspectionBooked ? 'Đã đặt ✓' : 'Đặt lịch'),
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

  // ==================== 5. SHARED NOTES (SPACE ISOLATED + PIN + FULL CRUD) ====================
  void _showNoteDetailSheet(
    BuildContext context,
    FamilyHubState state,
    SharedNote note,
  ) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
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
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      note.pinned
                          ? Icons.push_pin_rounded
                          : Icons.push_pin_outlined,
                      color: note.pinned ? AppTheme.accentViolet : AppTheme.inkMuted,
                    ),
                    onPressed: () {
                      state.togglePinNote(note.id);
                      Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
              Text(
                '${note.updatedBy} • ${note.spaceOwner == "PERSONAL" ? "Riêng tư Cá nhân" : "Dùng chung Gia đình"}',
                style: const TextStyle(fontSize: 12.5, color: AppTheme.inkMuted),
              ),
              const Divider(height: 22, color: AppTheme.borderNeutral),
              Text(
                note.content,
                style: const TextStyle(fontSize: 14.5, height: 1.55),
              ),
              const SizedBox(height: 18),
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
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.loveRose,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa'),
                      onPressed: () {
                        state.removeSharedNote(note.id);
                        Navigator.pop(ctx);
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

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(existing == null ? 'Thêm Ghi Chú' : 'Sửa Ghi Chú'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Tiêu đề *'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: spaceOwner,
                  decoration: const InputDecoration(labelText: 'Không gian'),
                  items: const [
                    DropdownMenuItem(value: 'FAMILY', child: Text('Dùng chung Gia đình')),
                    DropdownMenuItem(value: 'PERSONAL', child: Text('Riêng tư Cá nhân')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDlgState(() => spaceOwner = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Nội dung *'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            FilledButton(
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty || bodyCtrl.text.trim().isEmpty) {
                  return;
                }
                if (existing == null) {
                  state.addSharedNote(
                    titleCtrl.text,
                    bodyCtrl.text,
                    spaceOwner: spaceOwner,
                  );
                } else {
                  state.updateSharedNote(existing.copyWith(
                    title: titleCtrl.text.trim(),
                    content: bodyCtrl.text.trim(),
                    spaceOwner: spaceOwner,
                  ));
                }
                Navigator.pop(ctx);
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotesView(BuildContext context, FamilyHubState state) {
    final notes = state.visibleNotes;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.note_add_rounded),
        label: const Text('Thêm Ghi Chú'),
        backgroundColor: AppTheme.accentViolet,
        foregroundColor: Colors.white,
        onPressed: () => _showNoteEditorDialog(context, state),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 84),
        children: [
          SectionHeader(
            title: state.activeSpace == AppSpace.personal
                ? 'Ghi Chú Riêng Tư (Cá Nhân)'
                : 'Ghi Chú Dùng Chung (Gia Đình)',
          ),
          const SizedBox(height: 12),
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
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SoftSurfaceCard(
                    padding: const EdgeInsets.all(16),
                    onTap: () => _showNoteDetailSheet(context, state, note),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  if (note.pinned) ...[
                                    const Icon(Icons.push_pin_rounded,
                                        size: 16, color: AppTheme.accentViolet),
                                    const SizedBox(width: 6),
                                  ],
                                  Expanded(
                                    child: Text(
                                      note.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(
                              label: note.updatedBy,
                              backgroundColor: AppTheme.surfaceSubtle,
                              textColor: AppTheme.inkSecondary,
                              fontSize: 11,
                            ),
                          ],
                        ),
                        const Divider(height: 18, color: AppTheme.borderNeutral),
                        Text(
                          note.content,
                          style: const TextStyle(
                            fontSize: 13.5,
                            height: 1.55,
                            color: AppTheme.inkSecondary,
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
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Thực Đơn $dayKey'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Món ăn trong ngày'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          OutlinedButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                state.updateWeeklyMeal(dayKey, ctrl.text);
                state.updateTonightDinner(ctrl.text, planner: 'Chọn từ $dayKey');
                Navigator.pop(ctx);
              }
            },
            child: const Text('Đặt Tối Nay'),
          ),
          FilledButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                state.updateWeeklyMeal(dayKey, ctrl.text);
                Navigator.pop(ctx);
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  Widget _buildMealsView(BuildContext context, FamilyHubState state) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        const SectionHeader(title: 'Thực Đơn Tuần (Chạm Để Sửa Món)'),
        const SizedBox(height: 12),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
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
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          color: AppTheme.accentTeal,
                        ),
                      ),
                    ),
                    title: Text(
                      entry.key,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      entry.value,
                      style: const TextStyle(fontSize: 12.5),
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

  String _fmt(int amount) {
    return amount.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
        );
  }
}
