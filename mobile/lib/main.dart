import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/notifications/local_alarm_service.dart';
import 'core/state/app_state.dart';
import 'core/storage/local_database.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/hub_components.dart';
import 'features/calendar/presentation/calendar_screen.dart';
import 'features/hub/presentation/space_hub_screen.dart';
import 'features/notebook/presentation/notebook_hub_screen.dart';
import 'features/senior/presentation/senior_dashboard_screen.dart';
import 'features/today/presentation/today_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );
  final state = FamilyHubState(
    storage: SqliteKeyValueStore(),
    alarmService: NativeLocalAlarmService(),
  );
  await state.loadFromStorage();
  runApp(FamilyHubApp(initialState: state));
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
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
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
              const SizedBox(height: 18),
              const Text(
                'Chuyển Không Gian',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Dữ liệu Cá nhân & Gia đình luôn được cách ly bảo mật khỏi Dòng họ',
                style: TextStyle(fontSize: 13, color: AppTheme.inkMuted),
              ),
              const SizedBox(height: 16),
              _spaceOption(
                ctx,
                state: state,
                space: AppSpace.personal,
                icon: Icons.person_rounded,
                color: AppTheme.primaryEmerald,
                title: 'Sổ Cá Nhân (Nguyễn Hùng)',
                subtitle: 'Thu chi riêng, sức khỏe cá nhân, két riêng tư',
                tag: 'Riêng tư',
              ),
              const SizedBox(height: 10),
              _spaceOption(
                ctx,
                state: state,
                space: AppSpace.family,
                icon: Icons.home_rounded,
                color: const Color(0xFF0284C7),
                title: 'Tổ Ấm Nhỏ (Hùng & Mai)',
                subtitle: 'Nhịp Cầu Yêu Thương, quỹ chung, giấy tờ nhà',
                tag: 'Gia đình',
              ),
              const SizedBox(height: 10),
              _spaceOption(
                ctx,
                state: state,
                space: AppSpace.clan,
                icon: Icons.account_tree_rounded,
                color: AppTheme.primaryAmber,
                title: 'Đại Tộc Nguyễn Văn (Chi 2)',
                subtitle: 'Cây phả hệ Dual-View, lịch giỗ họ, Quỹ Khuyến Học',
                tag: 'Dòng họ',
              ),
            ],
          ),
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
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(14),
      color: selected ? const Color(0xFFF0FDF8) : Colors.white,
      border: Border.all(
        color: selected ? AppTheme.primaryEmerald : AppTheme.borderNeutral,
        width: selected ? 1.8 : 1,
      ),
      boxShadow: selected ? AppTheme.softShadow : const [],
      onTap: () {
        state.setSpace(space);
        Navigator.pop(ctx);
      },
      child: Row(
        children: [
          SoftIconBadge(icon: icon, color: color, size: 46),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppTheme.inkPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 12.5, color: AppTheme.inkMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          selected
              ? const Icon(Icons.check_circle_rounded,
                  color: AppTheme.primaryEmerald, size: 24)
              : StatusPill(
                  label: tag,
                  backgroundColor: color.withValues(alpha: 0.1),
                  textColor: color,
                  fontSize: 11,
                ),
        ],
      ),
    );
  }

  IconData _spaceIcon(AppSpace space) {
    switch (space) {
      case AppSpace.personal:
        return Icons.person_rounded;
      case AppSpace.family:
        return Icons.home_rounded;
      case AppSpace.clan:
        return Icons.account_tree_rounded;
    }
  }

  Color _spaceAccent(AppSpace space) {
    switch (space) {
      case AppSpace.personal:
        return AppTheme.accentIndigo;
      case AppSpace.family:
        return AppTheme.accentSky;
      case AppSpace.clan:
        return AppTheme.primaryAmber;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);

    // Chế Độ Người Cao Tuổi (Spec Section 6)
    if (state.isSeniorMode) {
      return Scaffold(
        backgroundColor: const Color(0xFFEEF2F6),
        appBar: AppBar(
          toolbarHeight: 70,
          backgroundColor: const Color(0xFFEEF2F6),
          titleSpacing: 18,
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'CHẾ ĐỘ NGƯỜI CAO TUỔI',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.royalIndigo,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Sổ Tay Gia Đình',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.inkPrimary,
                ),
              ),
            ],
          ),
          actions: [
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Material(
                  color: AppTheme.inkPrimary,
                  borderRadius: BorderRadius.circular(100),
                  child: InkWell(
                    onTap: () => state.toggleSeniorMode(false),
                    borderRadius: BorderRadius.circular(100),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Text(
                        'Về Chế Độ Thường',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: const SeniorDashboardScreen(),
      );
    }

    // Giao diện chuẩn 4 Tab với Top Space Pill & Custom Elevated Bottom Dock
    final accent = _spaceAccent(state.activeSpace);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: 16,
        title: GestureDetector(
          onTap: () => _showSpacePicker(context, state),
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(100),
              border: Border.all(
                color: const Color(0xFF0F172A).withValues(alpha: 0.06),
              ),
              boxShadow: AppTheme.softShadow,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_spaceIcon(state.activeSpace), color: accent, size: 18),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    state.spaceTitle,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.inkPrimary,
                      letterSpacing: -0.2,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: AppTheme.inkMuted,
                ),
              ],
            ),
          ),
        ),
        actions: [
          _HeaderIconPill(
            tooltip: 'Quản lý mô-đun',
            icon: Icons.tune_rounded,
            color: AppTheme.inkPrimary,
            bgColor: Colors.white,
            onTap: () => showModuleConfigSheet(context, state),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: _HeaderIconPill(
              tooltip: 'Chế độ Người Cao Tuổi',
              icon: Icons.visibility_rounded,
              color: Colors.white,
              bgColor: AppTheme.inkPrimary,
              onTap: () => state.toggleSeniorMode(true),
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
      bottomNavigationBar: _RefinedBottomDock(
        currentIndex: state.currentTabIndex,
        onSelected: state.setTabIndex,
        spaceLabel: state.spaceHubNavLabel,
        spaceIcon: _spaceIcon(state.activeSpace),
      ),
    );
  }
}

class _HeaderIconPill extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final Color color;
  final Color bgColor;
  final VoidCallback onTap;

  const _HeaderIconPill({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.bgColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bgColor,
        shape: const CircleBorder(),
        elevation: 0,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: AppTheme.softShadow,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
        ),
      ),
    );
  }
}

class _RefinedBottomDock extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final String spaceLabel;
  final IconData spaceIcon;

  const _RefinedBottomDock({
    required this.currentIndex,
    required this.onSelected,
    required this.spaceLabel,
    required this.spaceIcon,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      (icon: Icons.wb_sunny_rounded, outline: Icons.wb_sunny_outlined, label: 'Today'),
      (icon: Icons.calendar_month_rounded, outline: Icons.calendar_month_outlined, label: 'Lịch'),
      (icon: Icons.auto_stories_rounded, outline: Icons.auto_stories_outlined, label: 'Sổ Tay'),
      (icon: spaceIcon, outline: spaceIcon, label: spaceLabel),
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          top: BorderSide(color: AppTheme.borderNeutral, width: 0.8),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: List.generate(items.length, (idx) {
              final item = items[idx];
              final active = idx == currentIndex;
              return Expanded(
                child: InkWell(
                  onTap: () => onSelected(idx),
                  borderRadius: BorderRadius.circular(16),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: active
                          ? AppTheme.primaryEmerald.withValues(alpha: 0.11)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          active ? item.icon : item.outline,
                          size: 22,
                          color: active
                              ? AppTheme.primaryEmeraldDark
                              : AppTheme.inkMuted,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                            color: active
                                ? AppTheme.primaryEmeraldDark
                                : AppTheme.inkMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
