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
                        color: const Color(0xFFD6D3CD),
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
      color: const Color(0xFFFFF5F6),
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

/// Tab 3: Sổ Tay (Vận Hành Toàn Diện) — Sleek horizontal pill tabs & polished module views.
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
                      Icon(Icons.tune_rounded,
                          size: 15, color: AppTheme.inkPrimary),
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

        // Sleek horizontal animated pill switcher with distinct per-module accent colors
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
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        const SectionHeader(title: 'Khoản Vay & Trả Góp Định Kỳ'),
        const SizedBox(height: 12),
        ...state.loans.map((loan) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(18),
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
                          textColor: const Color(0xFF4338CA),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Dư nợ còn lại: ${_fmt(loan.remainingAmount)} đ',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.loveRoseDark,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Gốc + Lãi tháng này: ${_fmt(loan.monthlyPayment)} đ • Hạn ${loan.dueDate}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: loan.paidThisMonth
                              ? AppTheme.primaryEmerald
                              : const Color(0xFF3730A3),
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
            )),
      ],
    );
  }

  Widget _buildHealthView(FamilyHubState state) {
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
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sổ Tiêm Chủng Bé Bắp',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        '18 tháng • 11.8 kg • 84 cm',
                        style: TextStyle(fontSize: 12.5, color: AppTheme.inkMuted),
                      ),
                    ],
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
              const SizedBox(height: 10),
              ...state.vaccines.map((shot) => CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: AppTheme.primaryEmerald,
                    value: shot.completed,
                    onChanged: (_) => state.toggleVaccine(shot.id),
                    title: Text(
                      shot.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        decoration:
                            shot.completed ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    subtitle: Text(
                      'Lịch tiêm: ${shot.scheduledDate}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  )),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionHeader(title: 'Tủ Thuốc & Nhắc Uống Thuốc'),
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

  Widget _buildEducationView(FamilyHubState state) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: const [
              SoftIconBadge(
                icon: Icons.school_rounded,
                color: AppTheme.primaryEmerald,
                size: 46,
              ),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lịch thi Học kỳ I — Nguyễn Minh An',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Lớp 7 • Bắt đầu 18/12/2026 • Đã đồng bộ nhắc ôn tập',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.inkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionHeader(title: 'Quỹ Khuyến Học & Sổ Vàng Dòng Họ'),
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
                  ],
                ),
              ),
            )),
      ],
    );
  }

  Widget _buildVehiclesView(BuildContext context, FamilyHubState state) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        const SectionHeader(title: 'Phương Tiện & Đăng Kiểm'),
        const SizedBox(height: 12),
        ...state.vehicles.map((v) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(16),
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
                            border: Border.all(color: AppTheme.borderNeutral),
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
                          onPressed: () {
                            state.toggleInspectionBooked(v.id);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                behavior: SnackBarBehavior.floating,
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
            )),
      ],
    );
  }

  Widget _buildNotesView(BuildContext context, FamilyHubState state) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.note_add_rounded),
        label: const Text('Thêm Ghi Chú'),
        backgroundColor: AppTheme.primaryEmeraldDark,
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
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 84),
        children: [
          const SectionHeader(title: 'Ghi Chú Dùng Chung'),
          const SizedBox(height: 12),
          ...state.sharedNotes.map((note) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftSurfaceCard(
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
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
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
                      ),
                    ],
                  ),
                ),
              )),
        ],
      ),
    );
  }

  Widget _buildMealsView(FamilyHubState state) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        const SectionHeader(title: 'Thực Đơn Tuần Này'),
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
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFD1FAE5),
                      child: Text(
                        entry.key
                            .replaceFirst('Thứ ', 'T')
                            .replaceFirst('Chủ Nhật', 'CN'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          color: AppTheme.primaryEmeraldDark,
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
                    trailing: TextButton(
                      child: const Text('Tối nay'),
                      onPressed: () {
                        state.updateTonightDinner(
                          entry.value,
                          planner: 'Chọn từ Thực đơn tuần',
                        );
                      },
                    ),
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
