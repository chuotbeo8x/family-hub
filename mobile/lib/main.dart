import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';
import 'features/genealogy/presentation/genealogy_dual_view.dart';
import 'features/calendar/presentation/calendar_screen.dart';
import 'features/finances/presentation/finances_screen.dart';
import 'features/vault/presentation/vault_screen.dart';
import 'features/senior/presentation/senior_dashboard_screen.dart';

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
            _isSeniorMode
                ? const SeniorDashboardScreen()
                : TodayGeneralDashboard(isSeniorMode: _isSeniorMode),
            CalendarScreen(isSeniorMode: _isSeniorMode),
            const NotebookAndVaultHub(),
            const GenealogyDualView(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.today), label: 'Hôm nay'),
            NavigationDestination(icon: Icon(Icons.calendar_month), label: 'Lịch & Giỗ'),
            NavigationDestination(icon: Icon(Icons.menu_book), label: 'Sổ tay & Két'),
            NavigationDestination(icon: Icon(Icons.account_tree), label: 'Phả hệ'),
          ],
        ),
      ),
    );
  }
}

class TodayGeneralDashboard extends StatelessWidget {
  final bool isSeniorMode;
  const TodayGeneralDashboard({super.key, required this.isSeniorMode});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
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
                    label: Text('Đã nhắc', style: TextStyle(fontSize: 12, color: Colors.green)),
                    backgroundColor: Color(0xFFDCFCE7),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text('1 viên Amlodipine 5mg (Huyết áp) - Uống sau ăn', style: TextStyle(fontSize: 14)),
            ],
          ),
        ),
      ],
    );
  }
}

class NotebookAndVaultHub extends StatefulWidget {
  const NotebookAndVaultHub({super.key});

  @override
  State<NotebookAndVaultHub> createState() => _NotebookAndVaultHubState();
}

class _NotebookAndVaultHubState extends State<NotebookAndVaultHub> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          controller: _tabController,
          labelColor: const Color(0xFF1B5E20),
          indicatorColor: const Color(0xFF1B5E20),
          tabs: const [
            Tab(icon: Icon(Icons.account_balance_wallet), text: 'Thu Chi Gia Đình'),
            Tab(icon: Icon(Icons.enhanced_encryption), text: 'Két Giấy Tờ (AES-256)'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: const [
              FinancesScreen(isSeniorMode: false),
              VaultScreen(),
            ],
          ),
        ),
      ],
    );
  }
}
