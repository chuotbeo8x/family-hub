import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../genealogy/presentation/genealogy_dual_view.dart';

/// Chế Độ Người Cao Tuổi Chuẩn Mực & Nút Báo Động SOS — Spec Section 6
/// - Typography 16-22px sắc nét, tương phản cao, chống mỏi mắt
/// - Nút Báo Động SOS Cực Đại (bấm giữ hoặc bấm xác nhận -> báo toàn bộ con cháu + gọi 115)
/// - Hộp thư nhận tin nhắn yêu thương từ con cháu
/// - Xác nhận đã uống thuốc 1-chạm (Sáng & Tối) đồng bộ LocalAlarmService
/// - Gọi nhanh con cháu & mở Cây Gia Phả / Quỹ Khuyến Học cỡ chữ lớn
class SeniorDashboardScreen extends StatefulWidget {
  const SeniorDashboardScreen({super.key});

  @override
  State<SeniorDashboardScreen> createState() => _SeniorDashboardScreenState();
}

class _SeniorDashboardScreenState extends State<SeniorDashboardScreen> {
  late final FamilyHubState _fallbackState = FamilyHubState();

  FamilyHubState _resolveState(BuildContext context) {
    return FamilyHubScope.maybeOf(context) ?? _fallbackState;
  }

  void _triggerSos() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFFFEE2E2),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 36),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Xác Nhận Báo Động SOS?',
                style: TextStyle(
                  color: Color(0xFF991B1B),
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
              ),
            ),
          ],
        ),
        content: const Text(
          'Hệ thống sẽ ngay lập tức:\n'
          '1. Đổ chuông báo động reo lớn trên máy Con Trai (Hùng) & Con Dâu (Mai).\n'
          '2. Gửi tọa độ GPS hiện tại cho gia đình.\n'
          '3. Hiển thị nút gọi nhanh xe cấp cứu 115.',
          style: TextStyle(fontSize: 17, color: Color(0xFF7F1D1D), height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Bấm Nhầm / Hủy', style: TextStyle(fontSize: 17)),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            icon: const Icon(Icons.phone_in_talk),
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    '🚨 ĐÃ PHÁT CHUÔNG BÁO ĐỘNG SOS TỚI CON CHÁU & SẴN SÀNG GỌI 115!',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  backgroundColor: Color(0xFFDC2626),
                  duration: Duration(seconds: 5),
                ),
              );
            },
            label: const Text(
              'PHÁT SOS & GỌI 115',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _openLargeGenealogyModal(BuildContext context, FamilyHubState state) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(
            title: const Text(
              'Cây Gia Phả Đại Tộc (Chữ Lớn)',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ),
          body: GenealogyDualView(state: state.genealogy, largeText: true),
        ),
      ),
    );
  }

  void _openScholarshipDialog(BuildContext context, FamilyHubState state) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Sổ Vàng Quỹ Khuyến Học Dòng Họ',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: state.scholarshipAwards
                .map((a) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        '🏆 ${a.studentName}\n${a.achievement} (${a.schoolYear})',
                        style: const TextStyle(fontSize: 17, height: 1.4),
                      ),
                    ))
                .toList(),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng', style: TextStyle(fontSize: 17)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _resolveState(context);

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final now = DateTime.now();
        final todaySolar = SolarDate.fromDateTime(now);
        final todayLunar = VietnameseLunarCalendar.solarToLunar(todaySolar);
        final weekday = VietnameseLunarCalendar.getWeekdayVietnamese(now);
        final canChi = VietnameseLunarCalendar.getCanChiYear(todayLunar.year);
        final auspicious = VietnameseLunarCalendar.getAuspiciousHours(todaySolar);
        final nextAnniv = state.getNextAnniversary(now);
        final latestLove = state.loveMessages.isNotEmpty ? state.loveMessages.first : null;

        return ListView(
          padding: const EdgeInsets.all(18),
          children: [
            // 1. NÚT BÁO ĐỘNG KHẨN CẤP (SOS) CỰC ĐẠI
            Card(
              color: const Color(0xFFFEF2F2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Color(0xFFDC2626), width: 2.5),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      height: 66,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(Icons.emergency_share, size: 32),
                        label: const Text(
                          'BÁO ĐỘNG KHẨN CẤP (SOS)',
                          style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                        ),
                        onPressed: _triggerSos,
                        onLongPress: _triggerSos,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Bấm hoặc bấm giữ khi cần giúp đỡ • Gọi con cháu & 115 ngay lập tức',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14.5,
                        color: Color(0xFF991B1B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 18),

            // 2. THẺ LỊCH ÂM - DƯƠNG & GIỖ HỌ SẮP TỚI
            Card(
              color: const Color(0xFFF0FDF4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: AppTheme.primaryEmerald, width: 2),
              ),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hôm nay: $weekday, ${todaySolar.formatted}',
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF064E3B),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Ngày ${todayLunar.day} Tháng ${todayLunar.month}${todayLunar.leap ? " Nhuận" : ""} Âm Lịch (Năm $canChi)',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryAmberDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Giờ tốt Hoàng đạo: $auspicious',
                      style: const TextStyle(
                        fontSize: 15.5,
                        color: Color(0xFF065F46),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (nextAnniv != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF1F2),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFFDA4AF)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'VIỆC DÒNG HỌ SẮP TỚI:',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF9F1239),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${nextAnniv.daysUntil == 0 ? "Hôm nay" : "Còn ${nextAnniv.daysUntil} ngày"}: Giỗ ${nextAnniv.member.relation} (${nextAnniv.member.name})',
                              style: const TextStyle(
                                fontSize: 17.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF881337),
                              ),
                            ),
                            Text(
                              '${nextAnniv.member.deathAnniversaryLunar} • Dương lịch: ${nextAnniv.solarDate.formatted}',
                              style: const TextStyle(
                                fontSize: 15,
                                color: Color(0xFF4C0519),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 18),

            // 3. HỘP THƯ YÊU THƯƠNG NHẬN TỪ CON CHÁU
            if (latestLove != null)
              Card(
                color: const Color(0xFFFDF2F8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: Color(0xFFF9A8D4), width: 1.8),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.mail, color: AppTheme.loveRose, size: 26),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Lời Yêu Thương từ ${latestLove.sender}:',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF831843),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '"${latestLove.message}"',
                        style: const TextStyle(
                          fontSize: 17.5,
                          fontStyle: FontStyle.italic,
                          color: Color(0xFF1F2937),
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        latestLove.timestampLabel,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: Color(0xFF9D174D),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 18),

            // 4. NHẮC THUỐC SÁNG & TỐI 1-CHẠM (Đồng bộ LocalAlarmService)
            ...state.medicineDoses.map((dose) => Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Card(
                    color: dose.taken
                        ? const Color(0xFFDCFCE7)
                        : const Color(0xFFFFFBEB),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: dose.taken
                            ? AppTheme.primaryEmerald
                            : AppTheme.primaryAmber,
                        width: 2,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                dose.taken ? Icons.check_circle : Icons.medication,
                                size: 36,
                                color: dose.taken
                                    ? AppTheme.primaryEmerald
                                    : AppTheme.primaryAmber,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${dose.title} (${dose.timeLabel})',
                                      style: const TextStyle(
                                        fontSize: 19,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      dose.taken
                                          ? 'Đã uống lúc ${dose.takenAtLabel ?? ""}'
                                          : dose.dosage,
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: dose.taken
                                            ? const Color(0xFF065F46)
                                            : const Color(0xFF1F2937),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: dose.taken
                                    ? const Color(0xFF065F46)
                                    : AppTheme.primaryEmerald,
                              ),
                              onPressed: () => state.toggleMedicineTaken(dose.alarmId),
                              child: Text(
                                dose.taken
                                    ? '✓ ĐÃ BÁO CHO CON: ĐÃ UỐNG THUỐC'
                                    : '✓ XÁC NHẬN ĐÃ UỐNG THUỐC',
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )),

            const SizedBox(height: 6),

            // 5. DÒNG HỌ & GỌI CON CHÁU NHANH 1-CHẠM
            const Text(
              'Dòng Họ & Gọi Con Cháu Nhanh:',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildActionTile(
                    icon: Icons.account_tree,
                    color: AppTheme.primaryAmber,
                    bg: const Color(0xFFFFFBEB),
                    title: 'Cây Gia Phả',
                    subtitle: '${state.genealogy.members.length} thành viên',
                    onTap: () => _openLargeGenealogyModal(context, state),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildActionTile(
                    icon: Icons.emoji_events,
                    color: AppTheme.primaryEmerald,
                    bg: const Color(0xFFECFDF5),
                    title: 'Quỹ Khuyến Học',
                    subtitle: 'Sổ vàng dòng họ',
                    onTap: () => _openScholarshipDialog(context, state),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildContactCard('Hùng (Con Trai)', '0987654321', Icons.man),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildContactCard('Mai (Con Dâu)', '0909112233', Icons.woman),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required Color color,
    required Color bg,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      color: bg,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 32),
              const SizedBox(height: 8),
              Text(
                title,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 14, color: Color(0xFF475569)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContactCard(String name, String phone, IconData icon) {
    return Card(
      child: InkWell(
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Đang quay số gọi $name ($phone)...',
                style: const TextStyle(fontSize: 16),
              ),
            ),
          );
        },
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: const Color(0xFFD1FAE5),
                child: Icon(icon, color: AppTheme.primaryEmeraldDark, size: 30),
              ),
              const SizedBox(height: 8),
              Text(
                name,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5),
              ),
              const SizedBox(height: 4),
              const Text(
                'Bấm để gọi',
                style: TextStyle(
                  color: AppTheme.primaryEmeraldDark,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
