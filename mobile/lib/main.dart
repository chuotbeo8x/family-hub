import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';
import 'features/genealogy/presentation/genealogy_dual_view.dart';

void main() {
  runApp(const FamilyHubApp());
}

class FamilyHubApp extends StatefulWidget {
  const FamilyHubApp({super.key});

  @override
  State<FamilyHubApp> createState() => _FamilyHubAppState();
}

class _FamilyHubAppState extends State<FamilyHubApp> {
  bool _isSeniorMode = false;
  int _currentIndex = 0;

  void _toggleSeniorMode() {
    setState(() {
      _isSeniorMode = !_isSeniorMode;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Family Hub',
      debugShowCheckedModeBanner: false,
      theme: _isSeniorMode ? AppTheme.seniorTheme : AppTheme.lightTheme,
      home: Scaffold(
        appBar: AppBar(
          title: Text(
            _isSeniorMode ? 'Chế Độ Người Cao Tuổi' : 'Family Hub & Phả Hệ',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          actions: [
            Container(
              margin: const EdgeInsets.only(right: 12),
              child: FilterChip(
                label: Text(
                  _isSeniorMode ? 'Người Cao Tuổi: BẬT' : 'Chế độ người già',
                  style: TextStyle(
                    fontSize: _isSeniorMode ? 14 : 12,
                    fontWeight: FontWeight.bold,
                    color: _isSeniorMode ? Colors.white : const Color(0xFF1B5E20),
                  ),
                ),
                selected: _isSeniorMode,
                selectedColor: const Color(0xFF1B5E20),
                backgroundColor: const Color(0xFFE8F5E9),
                onSelected: (_) => _toggleSeniorMode(),
              ),
            ),
          ],
        ),
        body: IndexedStack(
          index: _currentIndex,
          children: [
            TodayDashboardView(isSeniorMode: _isSeniorMode),
            CalendarEventsView(isSeniorMode: _isSeniorMode),
            FamilyHubNotebookView(isSeniorMode: _isSeniorMode),
            const GenealogyDualView(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.today), label: 'Hôm nay'),
            NavigationDestination(icon: Icon(Icons.calendar_month), label: 'Lịch & Giỗ'),
            NavigationDestination(icon: Icon(Icons.menu_book), label: 'Sổ tay'),
            NavigationDestination(icon: Icon(Icons.account_tree), label: 'Phả hệ'),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// 1. TODAY DASHBOARD
// -------------------------------------------------------------
class TodayDashboardView extends StatelessWidget {
  final bool isSeniorMode;
  const TodayDashboardView({super.key, required this.isSeniorMode});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // SOS Emergency Alert Banner (Senior Mode Prominent)
        if (isSeniorMode) ...[
          Card(
            color: const Color(0xFFFEE2E2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFFDC2626), width: 2),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              children: [
                Row(
                  children: const [
                    Icon(Icons.emergency, color: Color(0xFFDC2626), size: 36),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'BÁO ĐỘNG KHẨN CẤP (SOS)',
                        style: TextStyle(
                          color: Color(0xFF991B1B),
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Bấm nút dưới đây để tự động gọi người giám hộ và gửi tọa độ GPS cấp cứu:',
                  style: TextStyle(fontSize: 16, color: Color(0xFF7F1D1D)),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.phone_in_talk, size: 26),
                    label: const Text('GỌI CẤP CỨU / CON CHÁU', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Đang kích hoạt quy trình SOS và định vị khẩn cấp!')),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Nhịp Cầu Yêu Thương (Core Touchpoint Card)
        Card(
          color: const Color(0xFFFEF3C7),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFF59E0B), width: 1.2),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            children: [
              Row(
                children: const [
                  Icon(Icons.favorite, color: Color(0xFFD97706), size: 28),
                  SizedBox(width: 10),
                  Text(
                    'Nhịp Cầu Yêu Thương (Core)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF92400E)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Hôm nay là tròn 1 tuần chưa liên lạc với Bác Trưởng Chi 2. Hãy gửi một lời hỏi thăm sức khỏe!',
                style: TextStyle(fontSize: 15, color: Color(0xFF78350F), height: 1.4),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.call, size: 20),
                    label: const Text('Gọi Điện'),
                    onPressed: () {},
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.chat_bubble_outline, size: 20),
                    label: const Text('Nhắn Tin'),
                    onPressed: () {},
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Nhắc Uống Thuốc (1-Tap Medication Check)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: const [
                      Icon(Icons.medication, color: Color(0xFF10B981), size: 26),
                      SizedBox(width: 10),
                      Text('Thuốc Uống Sáng (08:00)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ],
                  ),
                  const Chip(
                    label: Text('Chưa uống', style: TextStyle(fontSize: 12, color: Colors.amber)),
                    backgroundColor: Color(0xFFFFFBEB),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text('1 viên Amlodipine 5mg (Huyết áp) - Uống sau ăn', style: TextStyle(fontSize: 14, color: Colors.black87)),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1B5E20)),
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Xác nhận: Đã Uống Thuốc'),
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Đã ghi nhận cữ thuốc sáng thành công!')),
                    );
                  },
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Lịch Giỗ Họ Sắp Tới
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: const [
                  Icon(Icons.event, color: Color(0xFFB78103)),
                  SizedBox(width: 10),
                  Text('Lịch Giỗ Sắp Tới (Âm Lịch)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                ],
              ),
              const Divider(height: 20),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFFFEF3C7),
                  child: const Text('15/8', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF92400E))),
                ),
                title: const Text('Giỗ Cụ Tổ Chi 2 (Nguyễn Bá)', style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('Dương lịch: 25/09/2026 (còn 12 ngày)'),
                trailing: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// -------------------------------------------------------------
// 2. CALENDAR & DEATH ANNIVERSARIES VIEW
// -------------------------------------------------------------
class CalendarEventsView extends StatelessWidget {
  final bool isSeniorMode;
  const CalendarEventsView({super.key, required this.isSeniorMode});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: const Color(0xFFF0FDF4),
          child: Padding(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Hôm nay (Dương lịch & Âm lịch)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF166534))),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: const [
                      Text('26/11/2026', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                      Text('Dương lịch', style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                  const SizedBox(height: 30, child: VerticalDivider()),
                  Column(
                    children: const [
                      Text('18/10 Âm Lịch', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFFB78103))),
                      Text('Năm Bính Ngọ', style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text('Danh Sách Ngày Giỗ Họ Năm Nay', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        const SizedBox(height: 8),
        _buildAnniversaryTile('Cụ Tổ Đời 3 - Nguyễn Khắc', 'Ngày 03/03 Âm lịch', 'Dương lịch: 19/04/2026', 'Chi 1'),
        _buildAnniversaryTile('Cụ Bà Thứ Trưởng', 'Ngày 15/05 Âm lịch', 'Dương lịch: 29/06/2026', 'Chi 2'),
        _buildAnniversaryTile('Cụ Trưởng Chi 2', 'Ngày 15/08 Âm lịch', 'Dương lịch: 25/09/2026', 'Chi 2'),
      ],
    );
  }

  Widget _buildAnniversaryTile(String name, String lunarDate, String solarDate, String branch) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const Icon(Icons.candle, color: Color(0xFFB78103)),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('$lunarDate • $solarDate'),
        trailing: Chip(label: Text(branch, style: const TextStyle(fontSize: 12))),
      ),
    );
  }
}

// -------------------------------------------------------------
// 3. NOTEBOOK, FINANCES & VAULT VIEW
// -------------------------------------------------------------
class FamilyHubNotebookView extends StatelessWidget {
  final bool isSeniorMode;
  const FamilyHubNotebookView({super.key, required this.isSeniorMode});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Quỹ Chung Gia Đình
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

        // Két Giấy Tờ AES-256
        Card(
          child: ListTile(
            leading: const Icon(Icons.lock, color: Color(0xFF2563EB)),
            title: const Text('Két Giấy Tờ Bảo Mật (AES-256)', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Đã mã hóa 6 tài liệu: Sổ đỏ, CCCD, BHYT, Đăng ký xe'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () {},
          ),
        ),

        const SizedBox(height: 16),

        // Các Module Gia Đình Đang Bật (Dynamic Modularity)
        const Text('Các Tiện Ích Đang Bật (Tổ Ấm)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: const [
            Chip(avatar: Icon(Icons.directions_car, size: 18), label: Text('Xe cộ & Đăng kiểm')),
            Chip(avatar: Icon(Icons.child_friendly, size: 18), label: Text('Tiêm chủng trẻ nhỏ')),
            Chip(avatar: Icon(Icons.school, size: 18), label: Text('Khuyến học')),
            Chip(avatar: Icon(Icons.restaurant, size: 18), label: Text('Thực đơn tuần')),
          ],
        ),
      ],
    );
  }
}
