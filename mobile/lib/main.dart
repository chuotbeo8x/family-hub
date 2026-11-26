import 'dart:async';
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
import 'features/settings/presentation/settings_screen.dart';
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
  void initState() {
    super.initState();
    unawaited(_state.refreshLocationAndWeather());
  }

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
          final textScale = _state.appSettings.textScale;
          return MaterialApp(
            title: 'Family Hub',
            debugShowCheckedModeBanner: false,
            themeAnimationDuration: Duration.zero,
            theme:
                _state.isSeniorMode ? AppTheme.seniorTheme : AppTheme.lightTheme,
            darkTheme:
                _state.isSeniorMode ? AppTheme.seniorTheme : AppTheme.darkTheme,
            themeMode: _state.isSeniorMode
                ? ThemeMode.light
                : _state.appSettings.flutterThemeMode,
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: mq.copyWith(
                  textScaler: TextScaler.linear(textScale),
                ),
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: const _FamilyHubShell(),
          );
        },
      ),
    );
  }
}

class _FamilyHubShell extends StatelessWidget {
  const _FamilyHubShell();

  void _openSettings(BuildContext context, int initialTab, {AppSpace? space}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          initialTab: initialTab,
          initialSpace: space,
        ),
      ),
    );
  }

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
                    color: const Color(0xFFCBD5E1),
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
              Text(
                'Sổ Tay & Hồ Sơ hiển thị tách biệt theo từng không gian. Hôm Nay và Lịch hỗ trợ xem tổng hợp.',
                style: TextStyle(fontSize: 13, color: AppTheme.muted(context)),
              ),
              const SizedBox(height: 16),
              for (final sp in AppSpace.values) ...[
                _spaceOption(
                  ctx,
                  parentContext: context,
                  state: state,
                  space: sp,
                ),
                if (sp != AppSpace.clan) const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _spaceOption(
    BuildContext ctx, {
    required BuildContext parentContext,
    required FamilyHubState state,
    required AppSpace space,
  }) {
    final selected = state.activeSpace == space;
    final cfg = state.spaceSettings(space);
    final color = cfg.accentColor;

    return SoftSurfaceCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      color: selected
          ? color.withValues(alpha: AppTheme.isDark(ctx) ? 0.18 : 0.08)
          : AppTheme.cardColor(ctx),
      border: Border.all(
        color: selected ? color : AppTheme.borderNeutral.withValues(alpha: 0.7),
        width: selected ? 1.8 : 1,
      ),
      boxShadow: selected && !AppTheme.isDark(ctx) ? AppTheme.softShadow : const [],
      onTap: () {
        state.setSpace(space);
        Navigator.pop(ctx);
      },
      child: Row(
        children: [
          SoftIconBadge(icon: space.icon, color: color, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  state.spaceTitleFor(space),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  cfg.subtitle,
                  style: TextStyle(fontSize: 12.5, color: AppTheme.muted(ctx)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (selected)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Icon(Icons.check_circle_rounded, color: color, size: 22),
            ),
          IconButton(
            tooltip: 'Cài đặt ${space.shortLabel}',
            icon: Icon(Icons.settings_outlined,
                size: 20, color: AppTheme.muted(ctx)),
            onPressed: () {
              Navigator.pop(ctx);
              _openSettings(parentContext, 2, space: space);
            },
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
                    onTap: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text(
                            'Về Chế Độ Thường?',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          content: const Text(
                            'Chuyển sang giao diện đầy đủ 4 tab cho con cháu quản lý sổ tay, lịch và tài chính.',
                            style: TextStyle(fontSize: 16, height: 1.45),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Ở lại',
                                  style: TextStyle(fontSize: 16)),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Về Chế Độ Thường',
                                  style: TextStyle(fontSize: 16)),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        state.toggleSeniorMode(false);
                      }
                    },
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

    // Giao diện chuẩn 4 Tab với Top Space Pill & Bottom Dock thích ứng Sáng/Tối
    final accent = state.spaceSettings().accentColor;
    final dark = AppTheme.isDark(context);
    final showPrivacyBtn = state.appSettings.showPrivacyButtonOnAppBar;
    final privacyOn = state.isPrivacyMode;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: 16,
        title: GestureDetector(
          onTap: () => _showSpacePicker(context, state),
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
            decoration: BoxDecoration(
              color: AppTheme.cardColor(context),
              borderRadius: BorderRadius.circular(100),
              border: Border.all(
                color: dark
                    ? const Color(0xFF334155)
                    : const Color(0xFF0F172A).withValues(alpha: 0.06),
              ),
              boxShadow: dark ? const [] : AppTheme.softShadow,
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
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink(context),
                      letterSpacing: -0.2,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: AppTheme.muted(context),
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (showPrivacyBtn) ...[
            _HeaderIconPill(
              tooltip: privacyOn
                  ? 'Tắt chế độ riêng tư'
                  : 'Bật chế độ riêng tư (ẩn số tiền & SĐT)',
              icon: privacyOn
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_outlined,
              color: privacyOn
                  ? (dark ? const Color(0xFFFBBF24) : AppTheme.primaryAmberDark)
                  : AppTheme.muted(context),
              bgColor: privacyOn
                  ? AppTheme.primaryAmber
                      .withValues(alpha: dark ? 0.22 : 0.15)
                  : AppTheme.cardColor(context),
              onTap: () {
                final next = !privacyOn;
                state.togglePrivacyMode(next);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      behavior: SnackBarBehavior.floating,
                      duration: const Duration(seconds: 2),
                      content: Text(
                        next
                            ? 'Đã bật Chế độ Riêng tư — tạm ẩn số tiền & SĐT.'
                            : 'Đã tắt Chế độ Riêng tư — hiển thị đầy đủ thông tin.',
                      ),
                    ),
                  );
              },
            ),
            const SizedBox(width: 8),
          ],
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: _HeaderIconPill(
              tooltip: 'Cài đặt',
              icon: Icons.settings_rounded,
              color: AppTheme.ink(context),
              bgColor: AppTheme.cardColor(context),
              onTap: () => _openSettings(context, 0),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (privacyOn)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              color: dark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
              child: Row(
                children: [
                  Icon(
                    Icons.visibility_off_rounded,
                    size: 15,
                    color: dark
                        ? const Color(0xFFFBBF24)
                        : AppTheme.primaryAmberDark,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Chế độ Riêng tư đang bật — đang che số tiền & số điện thoại',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.ink(context),
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 26),
                    ),
                    onPressed: () => state.togglePrivacyMode(false),
                    child: const Text('Hiện lại'),
                  ),
                ],
              ),
            ),
          if (state.isPreviewingOtherMember)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              color: dark ? const Color(0xFF422006) : const Color(0xFFFEF3C7),
              child: Row(
                children: [
                  const Icon(
                    Icons.visibility_rounded,
                    size: 16,
                    color: AppTheme.primaryAmberDark,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Đang xem dưới vai trò: ${state.actingDisplayName} (${state.currentAccessLevel().shortLabelFor(state.activeSpace)})',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryAmberDark,
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 28),
                    ),
                    onPressed: () => state.setActingMember(null),
                    child: const Text('Thoát'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: IndexedStack(
              index: state.currentTabIndex,
              children: const [
                TodayScreen(),
                CalendarScreen(),
                NotebookHubScreen(),
                SpaceHubScreen(),
              ],
            ),
          ),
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
    final dark = AppTheme.isDark(context);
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
              border: Border.all(
                color: dark
                    ? const Color(0xFF334155)
                    : const Color(0xFF0F172A).withValues(alpha: 0.06),
              ),
              boxShadow: dark ? const [] : AppTheme.softShadow,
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
    final dark = AppTheme.isDark(context);
    final items = [
      (icon: Icons.wb_sunny_rounded, outline: Icons.wb_sunny_outlined, label: 'Hôm Nay'),
      (icon: Icons.calendar_month_rounded, outline: Icons.calendar_month_outlined, label: 'Lịch'),
      (icon: Icons.auto_stories_rounded, outline: Icons.auto_stories_outlined, label: 'Sổ Tay'),
      (icon: spaceIcon, outline: spaceIcon, label: spaceLabel),
    ];

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        border: Border(
          top: BorderSide(
            color: dark ? const Color(0xFF334155) : AppTheme.borderNeutral,
            width: 0.8,
          ),
        ),
        boxShadow: dark
            ? const []
            : [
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
              final activeColor =
                  dark ? const Color(0xFF34D399) : AppTheme.primaryEmeraldDark;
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
                          ? AppTheme.primaryEmerald.withValues(alpha: 0.13)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          active ? item.icon : item.outline,
                          size: 22,
                          color: active ? activeColor : AppTheme.muted(context),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                            color: active ? activeColor : AppTheme.muted(context),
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
