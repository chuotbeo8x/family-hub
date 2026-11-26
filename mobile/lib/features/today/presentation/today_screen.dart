import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';

/// Tab 1: Today (Hành Động Hôm Nay) — Spec Section 4.1
/// - Banner Lịch Âm-Dương chuẩn Hồ Ngọc Đức + Giờ Hoàng đạo
/// - Thẻ CORE: Nhịp Cầu Yêu Thương (luôn bật ở mọi không gian)
/// - Nhắc việc gấp: Uống thuốc 1-chạm, Giỗ họ sắp tới, Hạn đăng kiểm xe
/// - Bữa tối hôm nay & Danh sách đi chợ đồng bộ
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
        title: Text('Gửi Lời Yêu Thương tới ${suggestion.personName}'),
        content: TextField(
          controller: msgCtrl,
          maxLines: 4,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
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
            icon: const Icon(Icons.send, size: 18),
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
                    content: Text(
                      'Đã gửi lời yêu thương tới ${suggestion.personName} (đã đồng bộ Hộp thư Người Cao Tuổi)!',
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
            labelText: 'Tên thực phẩm / đồ dùng',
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
        title: const Text('Cập Nhật Bữa Tối Hôm Nay'),
        content: TextField(
          controller: ctrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Thực đơn bữa tối',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) {
                state.updateTonightDinner(ctrl.text, planner: 'Đã cập nhật vừa xong');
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
    final pendingMeds = state.medicineDoses.where((d) => !d.taken).length;
    final pendingCare = state.careSuggestions.where((c) => !c.contacted).length;
    final pendingCount = pendingMeds + pendingCare + (nextAnniversary != null ? 1 : 0);

    final primaryCare = state.careSuggestions.first;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        // 1. Banner Lịch Âm - Dương chuẩn Hồ Ngọc Đức
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppTheme.primaryEmeraldDark, AppTheme.primaryEmerald],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryEmerald.withValues(alpha: 0.22),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'HÔM NAY • ${state.spaceHubNavLabel.toUpperCase()}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFA7F3D0),
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$weekday, ${todaySolar.formatted}',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${todayLunar.day}/${todayLunar.month}${todayLunar.leap ? " nhuận" : ""} Âm lịch (Năm $canChi)',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Giờ Hoàng đạo: $auspicious',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFFD1FAE5),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFBBF24),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$pendingCount việc cần nhớ',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF451A03),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // 2. THẺ CORE: NHỊP CẦU YÊU THƯƠNG (Luôn bật ở mọi không gian)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFFF1F2), Color(0xFFFDF2F8)],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFFDA4AF), width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: const [
                      Icon(Icons.favorite, color: AppTheme.loveRose, size: 22),
                      SizedBox(width: 8),
                      Text(
                        'NHỊP CẦU YÊU THƯƠNG',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          color: Color(0xFF881337),
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: primaryCare.contacted
                          ? const Color(0xFFD1FAE5)
                          : const Color(0xFFFECDD3),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      primaryCare.contacted ? 'Đã hỏi thăm ✓' : 'CORE • Gợi ý hôm nay',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: primaryCare.contacted
                            ? const Color(0xFF065F46)
                            : const Color(0xFF9F1239),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                primaryCare.reason,
                style: const TextStyle(
                  fontSize: 14.5,
                  color: Color(0xFF4C0519),
                  height: 1.45,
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
                      ),
                      icon: const Icon(Icons.call, size: 18),
                      label: const Text('Gọi Ngay'),
                      onPressed: () {
                        state.markCareContacted(primaryCare.id);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Đang kết nối cuộc gọi cho ${primaryCare.personName} (${primaryCare.phone})...',
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF9F1239),
                        side: const BorderSide(color: Color(0xFFFDA4AF)),
                        backgroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.mail_outline, size: 18),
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

        const SizedBox(height: 18),

        // 3. VIỆC CẦN XỬ LÝ NGAY
        const Text(
          'Việc Cần Xử Lý Ngay',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),

        // Uống thuốc 1-chạm (đồng bộ LocalAlarmService & Senior Mode)
        ...state.medicineDoses.map((dose) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: dose.taken
                              ? const Color(0xFFD1FAE5)
                              : const Color(0xFFFFF1F2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          dose.taken ? Icons.check_circle : Icons.medication,
                          color: dose.taken
                              ? AppTheme.primaryEmerald
                              : AppTheme.loveRose,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${dose.title} (${dose.timeLabel}) • ${dose.memberName}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              dose.taken
                                  ? 'Đã uống lúc ${dose.takenAtLabel ?? ""} (Đã tắt chuông báo)'
                                  : dose.dosage,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: dose.taken
                                    ? AppTheme.primaryEmeraldDark
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: dose.taken
                              ? AppTheme.primaryEmerald
                              : AppTheme.loveRose,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          minimumSize: const Size(48, 42),
                        ),
                        onPressed: () => state.toggleMedicineTaken(dose.alarmId),
                        child: Text(
                          dose.taken ? '✓ Xong' : 'Đã uống',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )),

        // Giỗ họ sắp tới (tính động bằng thuật toán Hồ Ngọc Đức)
        if (nextAnniversary != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: Color(0xFFFCD34D)),
              ),
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.local_fire_department,
                    color: AppTheme.primaryAmber,
                  ),
                ),
                title: Text(
                  'Giỗ ${nextAnniversary.member.relation} (${nextAnniversary.member.name})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                subtitle: Text(
                  '${nextAnniversary.member.deathAnniversaryLunar} • Dương lịch: ${nextAnniversary.solarDate.formatted}',
                  style: const TextStyle(fontSize: 12.5),
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    nextAnniversary.daysUntil == 0
                        ? 'Hôm nay'
                        : 'Còn ${nextAnniversary.daysUntil} ngày',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryAmberDark,
                    ),
                  ),
                ),
                onTap: () => state.setTabIndex(1),
              ),
            ),
          ),

        // Hạn đăng kiểm xe (hiển thị khi mô-đun Xe Cộ bật)
        if (state.isModuleEnabled(OptionalModule.vehicles) &&
            state.vehicles.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.directions_car, color: Color(0xFF0284C7)),
                ),
                title: Text(
                  'Hạn đăng kiểm ${state.vehicles.first.name} (${state.vehicles.first.plate})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                subtitle: Text(
                  'Hạn: ${state.vehicles.first.inspectionDue} • ${state.vehicles.first.inspectionBooked ? "Đã đặt lịch ✓" : "Chưa đặt lịch"}',
                  style: const TextStyle(fontSize: 12.5),
                ),
                trailing: TextButton(
                  onPressed: () => state.setTabIndex(2),
                  child: const Text('Chi tiết'),
                ),
              ),
            ),
          ),

        // 4. BỮA TỐI HÔM NAY & DANH SÁCH ĐI CHỢ ĐỒNG BỘ
        if (state.isModuleEnabled(OptionalModule.mealPlan)) ...[
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: const [
                          Icon(Icons.restaurant_menu,
                              color: AppTheme.primaryEmerald, size: 22),
                          SizedBox(width: 8),
                          Text(
                            'Bữa Tối Hôm Nay',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15.5,
                            ),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: () => _showEditDinnerDialog(context, state),
                        child: Text(
                          state.dinnerPlanner,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      state.tonightDinner,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF064E3B),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Danh sách đi chợ đồng bộ:',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Thêm món'),
                        onPressed: () => _showAddShoppingDialog(context, state),
                      ),
                    ],
                  ),
                  ...state.shoppingList.map((item) => CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: AppTheme.primaryEmerald,
                        value: item.bought,
                        onChanged: (_) => state.toggleShoppingItem(item.id),
                        title: Text(
                          item.bought && item.boughtBy != null
                              ? '${item.name} (${item.boughtBy})'
                              : item.name,
                          style: TextStyle(
                            fontSize: 14,
                            decoration:
                                item.bought ? TextDecoration.lineThrough : null,
                            color: item.bought
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF1F2937),
                          ),
                        ),
                      )),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
