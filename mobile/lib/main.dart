import 'package:flutter/material.dart';
import 'core/state/app_state.dart';
import 'core/theme/app_theme.dart';
import 'features/calendar/presentation/calendar_screen.dart';
import 'features/hub/presentation/space_hub_screen.dart';
import 'features/notebook/presentation/notebook_hub_screen.dart';
import 'features/senior/presentation/senior_dashboard_screen.dart';
import 'features/today/presentation/today_screen.dart';

void main() {
  runApp(const FamilyHubApp());
}

class FamilyHubApp extends StatefulWidget {
  final FamilyHubState? initialState;
  const FamilyHubApp({super.key, this.initialState});

  @override
  State<FamilyHubApp> createState() => _FamilyHubAppState();
}

class _FamilyHubAppState extends State<FamilyHubApp> {
  late final FamilyHubState _state = widget.initialState ?? FamilyHubState();

  @override
  void dispose() {
    if (widget.initialState == null) {
      _state.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FamilyHubScope(
      state: _state,
      child: AnimatedBuilder(
        animation: _state,
        builder: (context, _) {
          return MaterialApp(
            title: 'Family Hub & Clan OS',
            debugShowCheckedModeBanner: false,
            theme: _state.isSeniorMode ? AppTheme.seniorTheme : AppTheme.lightTheme,
            home: const _FamilyHubShell(),
          );
        },
      ),
    );
  }
}

class _FamilyHubShell extends StatelessWidget {
  const _FamilyHubShell();

  void _showSpacePicker(BuildContext context, FamilyHubState state) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Chuyển Đổi Không Gian',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _spaceOption(
              ctx,
              state: state,
              space: AppSpace.personal,
              icon: Icons.person,
              color: AppTheme.primaryEmerald,
              title: 'Sổ Cá Nhân (Nguyễn Hùng)',
              subtitle: 'Thu chi riêng tư, Sức khỏe riêng, Két giấy tờ',
              tag: 'Cá nhân',
            ),
            _spaceOption(
              ctx,
              state: state,
              space: AppSpace.family,
              icon: Icons.home,
              color: const Color(0xFF0284C7),
              title: 'Tổ Ấm Nhỏ (Hùng & Mai)',
              subtitle: 'Nhịp Cầu Yêu Thương, Quỹ chung, Két giấy tờ nhà',
              tag: 'Gia đình',
            ),
            _spaceOption(
              ctx,
              state: state,
              space: AppSpace.clan,
              icon: Icons.account_tree,
              color: AppTheme.primaryAmber,
              title: 'Đại Tộc Nguyễn Văn (Chi 2)',
              subtitle: 'Cây phả hệ Dual-View, Lịch giỗ họ, Quỹ Khuyến Học',
              tag: 'Dòng họ',
            ),
          ],
        ),
      ),
    );
  }

  Widget _spaceOption(
    BuildContext ctx, {
    required FamilyHubState state,
    required AppSpace space,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required String tag,
  }) {
    final selected = state.activeSpace == space;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: selected ? const Color(0xFFECFDF5) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? AppTheme.primaryEmerald : AppTheme.borderNeutral,
          width: selected ? 1.8 : 1,
        ),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.14),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: Chip(
          label: Text(tag, style: const TextStyle(fontSize: 11)),
        ),
        onTap: () {
          state.setSpace(space);
          Navigator.pop(ctx);
        },
      ),
    );
  }

  IconData _spaceIcon(AppSpace space) {
    switch (space) {
      case AppSpace.personal:
        return Icons.person;
      case AppSpace.family:
        return Icons.home;
      case AppSpace.clan:
        return Icons.account_tree;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);

    // Chế độ Người Cao Tuổi (Spec Section 6): Giao diện riêng tối giản, chữ to, tương phản cao
    if (state.isSeniorMode) {
      return Scaffold(
        appBar: AppBar(
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'CHẾ ĐỘ DỄ NHÌN',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.primaryAmberDark,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Sổ Tay Gia Đình & Dòng Họ',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 44),
                ),
                onPressed: () => state.toggleSeniorMode(false),
                child: const Text(
                  'Về Chế Độ Thường',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
        body: const SeniorDashboardScreen(),
      );
    }

    // Giao diện chuẩn 4 Nhóm Điều Hướng (Spec Section 4)
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: InkWell(
          onTap: () => _showSpacePicker(context, state),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _spaceIcon(state.activeSpace),
                  color: AppTheme.primaryEmerald,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'KHÔNG GIAN ĐANG XEM',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              state.spaceTitle,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Icon(Icons.keyboard_arrow_down, size: 20),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Quản lý mô-đun',
            icon: const Icon(Icons.tune),
            onPressed: () => showModuleConfigSheet(context, state),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton.filledTonal(
              tooltip: 'Chế độ Người Cao Tuổi',
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFFFEF3C7),
                foregroundColor: AppTheme.primaryAmberDark,
              ),
              icon: const Icon(Icons.visibility),
              onPressed: () => state.toggleSeniorMode(true),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: state.currentTabIndex,
        children: const [
          TodayScreen(),
          CalendarScreen(isSeniorMode: false),
          NotebookHubScreen(),
          SpaceHubScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: state.currentTabIndex,
        onDestinationSelected: state.setTabIndex,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.today_outlined),
            selectedIcon: Icon(Icons.today),
            label: 'Today',
          ),
          const NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Lịch',
          ),
          const NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'Sổ Tay',
          ),
          NavigationDestination(
            icon: Icon(_spaceIcon(state.activeSpace)),
            label: state.spaceHubNavLabel,
          ),
        ],
      ),
    );
  }
}
