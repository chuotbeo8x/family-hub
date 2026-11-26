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
      theme: _isSeniorMode ? AppTheme.seniorTheme : AppTheme.lightTheme,
      home: Scaffold(
        appBar: AppBar(
          title: Text(_isSeniorMode ? 'Sổ Tay Gia Đình (Người Cao Tuổi)' : 'Family Hub & Phả Hệ'),
          actions: [
            IconButton(
              icon: Icon(_isSeniorMode ? Icons.elderly : Icons.person),
              tooltip: 'Chế độ người cao tuổi',
              onPressed: _toggleSeniorMode,
            ),
          ],
        ),
        body: IndexedStack(
          index: _currentIndex,
          children: const [
            TodayDashboardView(),
            CalendarEventsView(),
            FamilyHubNotebookView(),
            GenealogyDualView(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.today), label: 'Hôm nay'),
            NavigationDestination(icon: Icon(Icons.calendar_month), label: 'Lịch & Giỗ'),
            NavigationDestination(icon: Icon(Icons.book), label: 'Sổ tay'),
            NavigationDestination(icon: Icon(Icons.account_tree), label: 'Phả hệ'),
          ],
        ),
      ),
    );
  }
}

class TodayDashboardView extends StatelessWidget {
  const TodayDashboardView({super.key});
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: const Color(0xFFFEF3C7),
          child: Padding(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: const [
                  Icon(Icons.favorite, color: Color(0xFFD97706)),
                  SizedBox(width: 8),
                  Text(
                    'Nhịp Cầu Yêu Thương (Core)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ],
              ),
              const SizedBox(width: 8, height: 8),
              const Text('Hôm nay hãy gọi điện hỏi thăm Bác Trưởng Chi 2!'),
            ],
          ),
        ),
      ],
    );
  }
}

class CalendarEventsView extends StatelessWidget {
  const CalendarEventsView({super.key});
  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Lịch Âm Dương & Lịch Giỗ Dòng Họ'));
  }
}

class FamilyHubNotebookView extends StatelessWidget {
  const FamilyHubNotebookView({super.key});
  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Sổ Tay & Két Tài Liệu AES-256'));
  }
}
