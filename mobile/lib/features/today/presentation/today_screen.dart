import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_components.dart';

/// Tab 1: Today (Hành Động Hôm Nay) — Editorial Warm Porcelain & Heritage Jade design.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  void _showSendLoveMessageDialog(
    BuildContext context,
    FamilyHubState state,
    CareSuggestion suggestion,
  ) {
    final msgCtrl = TextEditingController(text: suggestion.suggestedMessage);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Gửi Lời Yêu Thương\ntới ${suggestion.personName}'),
        content: TextField(
          controller: msgCtrl,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: 'Nhập lời hỏi thăm ân cần...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.loveRose),
            icon: const Icon(Icons.send_rounded, size: 18),
            label: const Text('Gửi Ngay'),
            onPressed: () {
              if (msgCtrl.text.trim().isNotEmpty) {
                state.sendLoveMessage(
                  sender: 'Con Trai (Nguyễn Hùng)',
                  recipient: suggestion.personName,
                  message: msgCtrl.text,
                  suggestionId: suggestion.id,
                );
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    content: Text(
                      'Đã gửi lời yêu thương tới ${suggestion.personName}!',
                    ),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  void _showAddShoppingDialog(BuildContext context, FamilyHubState state) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Thêm Món Cần Mua'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Ví dụ: 500g sườn non, 1 bó hành lá',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                state.addShoppingItem(ctrl.text);
                Navigator.pop(ctx);
              }
            },
            child: const Text('Thêm'),
          ),
        ],
      ),
    );
  }

  void _showEditDinnerDialog(BuildContext context, FamilyHubState state) {
    final ctrl = TextEditingController(text: state.tonightDinner);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bữa Tối Hôm Nay'),
        content: TextField(
          controller: ctrl,
          maxLines: 2,
          decoration: const InputDecoration(hintText: 'Nhập thực đơn tối nay...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                state.updateTonightDinner(ctrl.text, planner: 'Vừa cập nhật');
                Navigator.pop(ctx);
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final now = DateTime.now();
    final todaySolar = SolarDate.fromDateTime(now);
    final todayLunar = VietnameseLunarCalendar.solarToLunar(todaySolar);
    final weekday = VietnameseLunarCalendar.getWeekdayVietnamese(now);
    final canChi = VietnameseLunarCalendar.getCanChiYear(todayLunar.year);
    final auspicious = VietnameseLunarCalendar.getAuspiciousHours(todaySolar);

    final nextAnniversary = state.getNextAnniversary(now);
    final totalMeds = state.medicineDoses.length;
    final takenMeds = state.medicineDoses.where((d) => d.taken).length;
    final pendingCare = state.careSuggestions.where((c) => !c.contacted).length;
    final pendingCount =
        (totalMeds - takenMeds) + pendingCare + (nextAnniversary != null ? 1 : 0);

    final primaryCare = state.careSuggestions.first;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        // 1. HERO HERITAGE BANNER (Deep Jade + Geometric Lunar Watermark)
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
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.nights_stay_rounded,
                                size: 13,
                                color: Color(0xFFFDE68A),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '${todayLunar.day}/${todayLunar.month}${todayLunar.leap ? " nhuận" : ""} ÂL • $canChi',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFBBF24),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(
                            '$pendingCount việc hôm nay',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF451A03),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '$weekday, ${todaySolar.formatted}',
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 14,
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Giờ Hoàng đạo: $auspicious',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.white.withValues(alpha: 0.85),
                              fontWeight: FontWeight.w500,
                            ),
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

        const SizedBox(height: 16),

        // 2. CORE MODULE: NHỊP CẦU YÊU THƯƠNG (Warm Silk Blush Editorial Card)
        SoftSurfaceCard(
          padding: const EdgeInsets.all(18),
          gradient: const LinearGradient(
            colors: [Color(0xFFFFF5F7), Color(0xFFFFFBF7)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: AppTheme.loveRose.withValues(alpha: 0.16),
            width: 1,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  PersonMonogramAvatar(
                    name: primaryCare.personName,
                    size: 46,
                    startColor: const Color(0xFFF43F5E),
                    endColor: AppTheme.loveRoseDark,
                    badgeIcon: Icons.favorite_rounded,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'NHỊP CẦU YÊU THƯƠNG',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.7,
                            color: AppTheme.loveRoseDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          primaryCare.personName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.inkPrimary,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusPill(
                    label: primaryCare.contacted ? 'Đã kết nối ✓' : 'Gợi ý',
                    backgroundColor: primaryCare.contacted
                        ? const Color(0xFFD1FAE5)
                        : const Color(0xFFFFE4E6),
                    textColor: primaryCare.contacted
                        ? AppTheme.primaryEmeraldDark
                        : AppTheme.loveRoseDark,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                primaryCare.reason,
                style: const TextStyle(
                  fontSize: 14.5,
                  color: Color(0xFF3F1D28),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.loveRose,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(48, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.call_rounded, size: 18),
                      label: const Text('Gọi Ngay'),
                      onPressed: () {
                        state.markCareContacted(primaryCare.id);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                              'Đang gọi ${primaryCare.personName} (${primaryCare.phone})...',
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppTheme.loveRoseDark,
                        minimumSize: const Size(48, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: AppTheme.loveRose.withValues(alpha: 0.25),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.mail_outline_rounded, size: 18),
                      label: const Text('Gửi Lời Chúc'),
                      onPressed: () =>
                          _showSendLoveMessageDialog(context, state, primaryCare),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 3. QUICK GLANCE 2-UP TILES (Medicine Progress + Next Clan Anniversary)
        Row(
          children: [
            Expanded(
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(15),
                onTap: () => state.setTabIndex(2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SoftIconBadge(
                          icon: Icons.medication_rounded,
                          color: AppTheme.primaryEmerald,
                          size: 36,
                        ),
                        Text(
                          '$takenMeds/$totalMeds',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primaryEmeraldDark,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Uống thuốc hôm nay',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(100),
                      child: LinearProgressIndicator(
                        value: totalMeds == 0 ? 0 : takenMeds / totalMeds,
                        minHeight: 6,
                        backgroundColor: AppTheme.surfaceSubtle,
                        valueColor: const AlwaysStoppedAnimation(
                          AppTheme.primaryEmerald,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SoftSurfaceCard(
                padding: const EdgeInsets.all(15),
                color: const Color(0xFFFFFCF5),
                onTap: () => state.setTabIndex(1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const SoftIconBadge(
                          icon: Icons.local_fire_department_rounded,
                          color: AppTheme.primaryAmber,
                          size: 36,
                        ),
                        if (nextAnniversary != null)
                          StatusPill(
                            label: nextAnniversary.daysUntil == 0
                                ? 'Hôm nay'
                                : 'Còn ${nextAnniversary.daysUntil} ngày',
                            backgroundColor: const Color(0xFFFEF3C7),
                            textColor: AppTheme.primaryAmberDark,
                            fontSize: 11,
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      nextAnniversary != null
                          ? 'Giỗ ${nextAnniversary.member.relation}'
                          : 'Lịch giỗ họ',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.inkPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      nextAnniversary != null
                          ? '${nextAnniversary.member.deathAnniversaryLunar} • ${nextAnniversary.solarDate.formatted}'
                          : 'Chưa có lịch giỗ sắp tới',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.inkMuted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 22),

        // 4. GROUPED INSET ACTION LIST (Medicines & Vehicle Reminder)
        const SectionHeader(title: 'Việc Cần Xử Lý Ngay'),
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
                _MedicineRow(
                  dose: state.medicineDoses[i],
                  onToggle: () =>
                      state.toggleMedicineTaken(state.medicineDoses[i].alarmId),
                ),
              ],
              if (state.isModuleEnabled(OptionalModule.vehicles) &&
                  state.vehicles.isNotEmpty) ...[
                const Divider(
                  height: 1,
                  indent: 68,
                  endIndent: 16,
                  color: AppTheme.borderNeutral,
                ),
                InkWell(
                  onTap: () => state.setTabIndex(2),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        const SoftIconBadge(
                          icon: Icons.directions_car_rounded,
                          color: Color(0xFF0284C7),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Đăng kiểm ${state.vehicles.first.name}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                  color: AppTheme.inkPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Biển ${state.vehicles.first.plate} • Hạn ${state.vehicles.first.inspectionDue}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppTheme.inkMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),

        // 5. TONIGHT'S DINNER & SHARED SHOPPING LIST
        if (state.isModuleEnabled(OptionalModule.mealPlan)) ...[
          const SizedBox(height: 22),
          SectionHeader(
            title: 'Bếp Nhà & Đi Chợ',
            actionLabel: 'Đổi thực đơn',
            onAction: () => _showEditDinnerDialog(context, state),
          ),
          const SizedBox(height: 10),
          SoftSurfaceCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF8),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const SoftIconBadge(
                        icon: Icons.restaurant_menu_rounded,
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
                              state.dinnerPlanner.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: AppTheme.primaryEmeraldDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              state.tonightDinner,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.inkPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Đi chợ cùng nhau (${state.shoppingList.where((s) => s.bought).length}/${state.shoppingList.length})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: AppTheme.inkSecondary,
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _showAddShoppingDialog(context, state),
                      child: const StatusPill(
                        label: 'Thêm món',
                        icon: Icons.add_rounded,
                        backgroundColor: AppTheme.surfaceSubtle,
                        textColor: AppTheme.inkPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...state.shoppingList.map((item) => InkWell(
                      onTap: () => state.toggleShoppingItem(item.id),
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: item.bought
                                    ? AppTheme.primaryEmerald
                                    : Colors.transparent,
                                border: Border.all(
                                  color: item.bought
                                      ? AppTheme.primaryEmerald
                                      : const Color(0xFFCBD5E1),
                                  width: 1.8,
                                ),
                              ),
                              child: item.bought
                                  ? const Icon(
                                      Icons.check_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.bought && item.boughtBy != null
                                    ? '${item.name} • ${item.boughtBy}'
                                    : item.name,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: item.bought
                                      ? FontWeight.w400
                                      : FontWeight.w600,
                                  decoration: item.bought
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: item.bought
                                      ? AppTheme.inkMuted
                                      : AppTheme.inkPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _MedicineRow extends StatelessWidget {
  final MedicineDose dose;
  final VoidCallback onToggle;

  const _MedicineRow({required this.dose, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          SoftIconBadge(
            icon: dose.taken
                ? Icons.check_circle_rounded
                : Icons.medication_rounded,
            color: dose.taken ? AppTheme.primaryEmerald : AppTheme.loveRose,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${dose.title} • ${dose.timeLabel}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    color: AppTheme.inkPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  dose.taken
                      ? 'Đã uống lúc ${dose.takenAtLabel ?? ""} • Đã tắt chuông'
                      : '${dose.memberName} • ${dose.dosage}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: dose.taken
                        ? AppTheme.primaryEmeraldDark
                        : AppTheme.inkMuted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: onToggle,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: dose.taken
                    ? const Color(0xFFD1FAE5)
                    : AppTheme.loveRose,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Text(
                dose.taken ? '✓ Xong' : 'Đã uống',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: dose.taken ? AppTheme.primaryEmeraldDark : Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
