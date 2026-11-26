import 'package:flutter/material.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../notebook/presentation/heritage_module_view.dart';

/// Tab 2: Lịch Âm–Dương Hợp Nhất — Mặc định hiển thị theo Tuần (Week View)
/// với tùy chọn mở rộng Tháng, bộ lọc theo Không gian & Chủ đề, tự động tổng hợp
/// mọi ngày giỗ, rằm/mùng 1, 24 tiết khí, lễ kỷ niệm, hóa đơn, trả góp, tiêm chủng, lịch thi, đăng kiểm xe và sự kiện.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _selectedDate;
  late DateTime _focusedMonth;
  bool _isWeekView = true; // Default: Week view as requested
  AppSpace? _spaceFilter; // null = Tất cả không gian
  CalendarSourceType? _typeFilter; // null = Tất cả loại

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _focusedMonth = DateTime(now.year, now.month, 1);
  }

  DateTime _startOfWeek(DateTime d) {
    final diff = d.weekday - DateTime.monday;
    return DateTime(d.year, d.month, d.day).subtract(Duration(days: diff));
  }

  void _shiftWeek(int deltaWeeks) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: deltaWeeks * 7));
      _focusedMonth = DateTime(_selectedDate.year, _selectedDate.month, 1);
    });
  }

  void _shiftMonth(int deltaMonths) {
    setState(() {
      _focusedMonth =
          DateTime(_focusedMonth.year, _focusedMonth.month + deltaMonths, 1);
      final maxDay =
          DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
      _selectedDate = DateTime(
        _focusedMonth.year,
        _focusedMonth.month,
        _selectedDate.day.clamp(1, maxDay),
      );
    });
  }

  void _jumpToToday() {
    final now = DateTime.now();
    setState(() {
      _selectedDate = DateTime(now.year, now.month, now.day);
      _focusedMonth = DateTime(now.year, now.month, 1);
    });
  }

  String _formatMoney(double v) {
    final s = v.round().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return '${buf}đ';
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final selectedSolar = SolarDate(
      day: _selectedDate.day,
      month: _selectedDate.month,
      year: _selectedDate.year,
    );
    final selectedLunar = VietnameseLunarCalendar.solarToLunar(selectedSolar);
    final selectedSolarTerm = VietnameseLunarCalendar.getSolarTerm(selectedSolar);

    final weekStart = _startOfWeek(_selectedDate);
    final weekEnd = weekStart.add(const Duration(days: 6));

    final dayItems = state.unifiedEventsForDate(
      _selectedDate,
      spaceFilter: _spaceFilter,
      typeFilter: _typeFilter,
    );
    final weekItems = state.unifiedEventsInRange(
      weekStart,
      weekEnd,
      spaceFilter: _spaceFilter,
      typeFilter: _typeFilter,
    );

    final nextAnniv = state.getNextAnniversary(DateTime.now());

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'calendar_add_event',
        backgroundColor: AppTheme.primaryEmerald,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm lịch'),
        onPressed: () => _showAddOrEditEventDialog(context, state),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 92),
        children: [
          // 1. Space Filter Bar ([All icon] | Cá nhân | Gia đình | Dòng họ)
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _spaceChip(null, 'Tất cả không gian', Icons.apps_rounded,
                    AppTheme.primaryDeepPine,
                    iconOnly: true),
                const SizedBox(width: 8),
                ...AppSpace.values.map((sp) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _spaceChip(
                        sp,
                        sp.shortLabel,
                        sp.icon,
                        state.spaceSettings(sp).accentColor,
                      ),
                    )),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 2. Week / Month Calendar Card
          SoftSurfaceCard(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              children: [
                // Header: Month/Week range + Today + Week/Month switch
                Row(
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () =>
                          _isWeekView ? _shiftWeek(-1) : _shiftMonth(-1),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            _isWeekView
                                ? 'Tuần ${weekStart.day}/${weekStart.month} – ${weekEnd.day}/${weekEnd.month}/${weekEnd.year}'
                                : 'Tháng ${_focusedMonth.month} / ${_focusedMonth.year}',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.ink(context),
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Âm lịch: ${selectedLunar.fullLabel} • Tiết $selectedSolarTerm',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryAmberDark,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () =>
                          _isWeekView ? _shiftWeek(1) : _shiftMonth(1),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.today_rounded, size: 15),
                      label: const Text('Hôm nay',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700)),
                      onPressed: _jumpToToday,
                    ),
                    SegmentedButton<bool>(
                      style: ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      segments: const [
                        ButtonSegment(value: true, label: Text('Tuần')),
                        ButtonSegment(value: false, label: Text('Tháng')),
                      ],
                      selected: {_isWeekView},
                      onSelectionChanged: (s) =>
                          setState(() => _isWeekView = s.first),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Weekday headers
                const Row(
                  children: [
                    _WeekdayLabel('T2'),
                    _WeekdayLabel('T3'),
                    _WeekdayLabel('T4'),
                    _WeekdayLabel('T5'),
                    _WeekdayLabel('T6'),
                    _WeekdayLabel('T7', isWeekend: true),
                    _WeekdayLabel('CN', isWeekend: true),
                  ],
                ),
                const SizedBox(height: 8),

                // Calendar grid: Week (7 cells tall & clear) or Month
                if (_isWeekView)
                  _buildWeekStrip(context, state, weekStart)
                else
                  _buildMonthGrid(context, state),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 3. Category Filter Chips
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _typeChip(null, 'Tất cả lịch'),
                const SizedBox(width: 6),
                ...CalendarSourceType.values.map((t) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _typeChip(t, t.label),
                    )),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 4. Selected Day Agenda
          SectionHeader(
            title:
                'Ngày ${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year} (${dayItems.length})',
            trailing: Text(
              selectedLunar.shortLabel,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.primaryAmberDark,
              ),
            ),
          ),
          const SizedBox(height: 10),

          if (dayItems.isEmpty)
            SoftSurfaceCard(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  const SoftIconBadge(
                    icon: Icons.event_available_rounded,
                    color: AppTheme.primaryEmerald,
                    size: 42,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Không có lịch nào trong ngày này',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: AppTheme.ink(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Nhấn "+ Thêm lịch" để tạo sự kiện hoặc bấm sang các ngày có chấm màu trong tuần.',
                          style: TextStyle(
                              fontSize: 12.5, color: AppTheme.muted(context)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else
            ...dayItems.map((item) => _buildCalendarItemCard(
                  context,
                  state,
                  item,
                  showDateBadge: false,
                )),

          // 5. Full Week Overview List (so user sees entire week at a glance!)
          const SizedBox(height: 18),
          SectionHeader(
            title:
                'Tổng hợp trong tuần (${weekStart.day}/${weekStart.month} – ${weekEnd.day}/${weekEnd.month})',
            trailing: StatusPill(
              label: '${weekItems.length} mục',
              backgroundColor: const Color(0xFFE0F2FE),
              textColor: const Color(0xFF0369A1),
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 10),
          if (weekItems.isEmpty)
            SoftSurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Tuần này chưa có mốc lịch nào theo bộ lọc hiện tại.',
                style:
                    TextStyle(fontSize: 13, color: AppTheme.muted(context)),
              ),
            )
          else
            ...weekItems.map((item) => _buildCalendarItemCard(
                  context,
                  state,
                  item,
                  showDateBadge: true,
                )),

          // 6. Next Clan Anniversary Banner (when viewing All or Clan)
          if (nextAnniv != null &&
              (_spaceFilter == null || _spaceFilter == AppSpace.clan) &&
              (_typeFilter == null ||
                  _typeFilter == CalendarSourceType.anniversary)) ...[
            const SizedBox(height: 16),
            SoftSurfaceCard(
              padding: const EdgeInsets.all(16),
              color: AppTheme.isDark(context)
                  ? const Color(0xFF292524)
                  : const Color(0xFFFFFBEB),
              border: Border.all(
                  color: AppTheme.primaryAmber.withValues(alpha: 0.4)),
              onTap: () {
                final dt = nextAnniv.solarDate.toDateTime();
                setState(() {
                  _selectedDate = dt;
                  _focusedMonth = DateTime(dt.year, dt.month, 1);
                });
              },
              child: Row(
                children: [
                  const SoftIconBadge(
                    icon: Icons.local_fire_department_rounded,
                    color: AppTheme.primaryAmberDark,
                    size: 44,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'NGÀY GIỖ SẮP TỚI',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: AppTheme.primaryAmberDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Giỗ ${nextAnniv.member.relation} (${nextAnniv.member.name})',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                            color: AppTheme.ink(context),
                          ),
                        ),
                        Text(
                          '${nextAnniv.solarDate.formatted} (Âm ${nextAnniv.member.deathAnniversaryLunar}) • Còn ${nextAnniv.daysUntil} ngày',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.muted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded,
                      color: AppTheme.primaryAmberDark),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWeekStrip(
    BuildContext context,
    FamilyHubState state,
    DateTime weekStart,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return Row(
      children: List.generate(7, (idx) {
        final day = weekStart.add(Duration(days: idx));
        final solar = SolarDate(day: day.day, month: day.month, year: day.year);
        final lunar = VietnameseLunarCalendar.solarToLunar(solar);
        final selected = day.year == _selectedDate.year &&
            day.month == _selectedDate.month &&
            day.day == _selectedDate.day;
        final isToday = day.year == today.year &&
            day.month == today.month &&
            day.day == today.day;
        final items = state.unifiedEventsForDate(
          day,
          spaceFilter: _spaceFilter,
          typeFilter: _typeFilter,
        );
        final dotSpaces = items.map((e) => e.space).toSet().take(3).toList();

        return Expanded(
          child: GestureDetector(
            onTap: () => setState(() {
              _selectedDate = day;
              _focusedMonth = DateTime(day.year, day.month, 1);
            }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: selected
                    ? AppTheme.primaryEmerald
                    : (isToday
                        ? AppTheme.primaryEmerald.withValues(alpha: 0.12)
                        : Colors.transparent),
                borderRadius: BorderRadius.circular(14),
                border: isToday && !selected
                    ? Border.all(color: AppTheme.primaryEmerald, width: 1.3)
                    : null,
              ),
              child: Column(
                children: [
                  Text(
                    '${day.day}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: selected
                          ? Colors.white
                          : (day.weekday >= 6
                              ? AppTheme.loveRoseDark
                              : AppTheme.ink(context)),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    lunar.day == 1 ? '${lunar.day}/${lunar.month}' : '${lunar.day}',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: lunar.day == 1 || lunar.day == 15
                          ? FontWeight.w800
                          : FontWeight.w500,
                      color: selected
                          ? Colors.white.withValues(alpha: 0.9)
                          : (lunar.day == 1 || lunar.day == 15
                              ? AppTheme.primaryAmberDark
                              : AppTheme.muted(context)),
                    ),
                  ),
                  const SizedBox(height: 5),
                  SizedBox(
                    height: 6,
                    child: dotSpaces.isEmpty
                        ? null
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: dotSpaces
                                .map((sp) => Container(
                                      width: 5,
                                      height: 5,
                                      margin: const EdgeInsets.symmetric(
                                          horizontal: 1),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: selected
                                            ? Colors.white
                                            : state
                                                .spaceSettings(sp)
                                                .accentColor,
                                      ),
                                    ))
                                .toList(),
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildMonthGrid(BuildContext context, FamilyHubState state) {
    final firstDay = _focusedMonth;
    final daysInMonth = DateTime(firstDay.year, firstDay.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday - DateTime.monday;
    final totalCells = leadingBlanks + daysInMonth;
    final rows = (totalCells / 7).ceil();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return Column(
      children: List.generate(rows, (r) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: List.generate(7, (c) {
              final cellIndex = r * 7 + c;
              final dayNum = cellIndex - leadingBlanks + 1;
              if (dayNum < 1 || dayNum > daysInMonth) {
                return const Expanded(child: SizedBox(height: 46));
              }
              final day = DateTime(firstDay.year, firstDay.month, dayNum);
              final solar =
                  SolarDate(day: day.day, month: day.month, year: day.year);
              final lunar = VietnameseLunarCalendar.solarToLunar(solar);
              final selected = day.year == _selectedDate.year &&
                  day.month == _selectedDate.month &&
                  day.day == _selectedDate.day;
              final isToday = day.year == today.year &&
                  day.month == today.month &&
                  day.day == today.day;
              final items = state.unifiedEventsForDate(
                day,
                spaceFilter: _spaceFilter,
                typeFilter: _typeFilter,
              );
              final dotSpaces =
                  items.map((e) => e.space).toSet().take(3).toList();

              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _selectedDate = day),
                  child: Container(
                    height: 48,
                    margin: const EdgeInsets.all(1.5),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppTheme.primaryEmerald
                          : (isToday
                              ? AppTheme.primaryEmerald.withValues(alpha: 0.12)
                              : Colors.transparent),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$dayNum',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? Colors.white
                                : AppTheme.ink(context),
                          ),
                        ),
                        Text(
                          lunar.day == 1
                              ? '${lunar.day}/${lunar.month}'
                              : '${lunar.day}',
                          style: TextStyle(
                            fontSize: 9.5,
                            color: selected
                                ? Colors.white70
                                : AppTheme.muted(context),
                          ),
                        ),
                        if (dotSpaces.isNotEmpty)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: dotSpaces
                                .map((sp) => Container(
                                      width: 4,
                                      height: 4,
                                      margin: const EdgeInsets.symmetric(
                                          horizontal: 1),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: selected
                                            ? Colors.white
                                            : state
                                                .spaceSettings(sp)
                                                .accentColor,
                                      ),
                                    ))
                                .toList(),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        );
      }),
    );
  }

  Widget _spaceChip(
    AppSpace? space,
    String label,
    IconData icon,
    Color color, {
    bool iconOnly = false,
  }) {
    final selected = _spaceFilter == space;
    final chip = GestureDetector(
      onTap: () => setState(() => _spaceFilter = space),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(horizontal: iconOnly ? 11 : 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color : AppTheme.cardColor(context),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: selected
                ? color
                : AppTheme.borderNeutral.withValues(alpha: 0.7),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: iconOnly ? 17 : 15,
                color: selected ? Colors.white : color),
            if (!iconOnly) ...[
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppTheme.ink(context),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return iconOnly ? Tooltip(message: label, child: chip) : chip;
  }

  Widget _typeChip(CalendarSourceType? type, String label) {
    final selected = _typeFilter == type;
    final color = type?.color ?? AppTheme.primaryDeepPine;
    return GestureDetector(
      onTap: () => setState(() => _typeFilter = type),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 11),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.16)
              : AppTheme.cardColor(context),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: selected
                ? color
                : AppTheme.borderNeutral.withValues(alpha: 0.5),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? color : AppTheme.muted(context),
          ),
        ),
      ),
    );
  }

  Widget _buildCalendarItemCard(
    BuildContext context,
    FamilyHubState state,
    UnifiedCalendarItem item, {
    required bool showDateBadge,
  }) {
    final spaceColor = state.spaceSettings(item.space).accentColor;
    final typeColor = item.sourceType.color;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftSurfaceCard(
        padding: const EdgeInsets.all(14),
        onTap: () => _showItemDetailSheet(context, state, item),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showDateBadge)
              Container(
                width: 44,
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(
                      '${item.date.day}',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: typeColor,
                      ),
                    ),
                    Text(
                      'Th${item.date.month}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: typeColor,
                      ),
                    ),
                  ],
                ),
              )
            else
              SoftIconBadge(
                icon: item.sourceType.icon,
                color: typeColor,
                size: 42,
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      StatusPill(
                        label: item.space.shortLabel,
                        backgroundColor: spaceColor.withValues(alpha: 0.12),
                        textColor: spaceColor,
                        fontSize: 10.5,
                      ),
                      const SizedBox(width: 6),
                      StatusPill(
                        label: item.sourceType.label,
                        backgroundColor: typeColor.withValues(alpha: 0.12),
                        textColor: typeColor,
                        fontSize: 10.5,
                      ),
                      if (item.isCompleted) ...[
                        const SizedBox(width: 6),
                        const Icon(Icons.check_circle_rounded,
                            size: 16, color: AppTheme.primaryEmerald),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      height: 1.3,
                      color: AppTheme.ink(context),
                      decoration: item.isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  if (item.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      item.amountVnd != null
                          ? state.maskMoney(item.subtitle)
                          : item.subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                  if (item.lunarLabel != null || item.amountVnd != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (item.lunarLabel != null) item.lunarLabel!,
                        if (item.amountVnd != null)
                          state.maskMoney(_formatMoney(item.amountVnd!)),
                      ].join(' • '),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: typeColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                size: 20, color: AppTheme.inkMuted),
          ],
        ),
      ),
    );
  }

  void _showItemDetailSheet(
    BuildContext context,
    FamilyHubState state,
    UnifiedCalendarItem item,
  ) {
    final isCustom = item.id.startsWith('u_ev_');
    final isBill = item.id.startsWith('u_bill_');
    final isLoan = item.id.startsWith('u_loan_');
    final isVaccine = item.id.startsWith('u_vac_');
    final isVehicleInsp = item.id.startsWith('u_veh_insp_');
    final isTask = item.id.startsWith('u_task_');
    final isAnnivOrMoon = item.sourceType == CalendarSourceType.anniversary;
    final prayers = isAnnivOrMoon ? state.allPrayerArticles() : const <HeritageArticle>[];
    final matchedHeritage = item.heritageKeyword != null
        ? state.findHeritageArticleForKeyword(item.heritageKeyword!)
        : (isAnnivOrMoon && prayers.isNotEmpty
            ? (item.id.startsWith('u_moon_')
                ? prayers.firstWhere(
                    (p) => p.title.toLowerCase().contains('rằm'),
                    orElse: () => prayers.first,
                  )
                : prayers.first)
            : null);
    final burialMember = item.burialMemberId != null
        ? state.genealogy.findMember(item.burialMemberId!)
        : null;
    final hasBurialRoute = burialMember != null && burialMember.hasBurialInfo;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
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
            const SizedBox(height: 16),
            Row(
              children: [
                StatusPill(
                  label: item.space.shortLabel,
                  backgroundColor: state
                      .spaceSettings(item.space)
                      .accentColor
                      .withValues(alpha: 0.14),
                  textColor: state.spaceSettings(item.space).accentColor,
                ),
                const SizedBox(width: 8),
                StatusPill(
                  label: item.sourceType.label,
                  backgroundColor:
                      item.sourceType.color.withValues(alpha: 0.14),
                  textColor: item.sourceType.color,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              item.title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.ink(context),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Ngày ${item.date.day}/${item.date.month}/${item.date.year}'
              '${item.lunarLabel != null ? " • ${item.lunarLabel}" : ""}',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.primaryAmberDark,
              ),
            ),
            if (item.amountVnd != null) ...[
              const SizedBox(height: 6),
              Text(
                'Số tiền dự kiến: ${state.maskMoney(_formatMoney(item.amountVnd!))}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primaryEmeraldDark,
                ),
              ),
            ],
            if (item.subtitle.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                item.amountVnd != null
                    ? state.maskMoney(item.subtitle)
                    : item.subtitle,
                style: TextStyle(
                  fontSize: 14,
                  color: AppTheme.muted(context),
                  height: 1.45,
                ),
              ),
            ],
            if (hasBurialRoute) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.subtleBg(ctx),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.location_on_rounded,
                        size: 20, color: AppTheme.primaryEmeraldDark),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            burialMember.burialPlace.isNotEmpty
                                ? burialMember.burialPlace
                                : 'Vị trí mộ phần đã lưu',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(ctx),
                            ),
                          ),
                          if (burialMember.burialNote.isNotEmpty)
                            Text(
                              burialMember.burialNote,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.muted(ctx),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isTask)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accentTeal,
                    ),
                    icon: Icon(item.isCompleted
                        ? Icons.undo_rounded
                        : Icons.check_circle_rounded),
                    label: Text(item.isCompleted
                        ? 'Đánh dấu chưa xong'
                        : 'Đánh dấu đã hoàn thành'),
                    onPressed: () {
                      state.toggleTaskCompleted(item.sourceId);
                      Navigator.pop(ctx);
                    },
                  ),
                if (isBill)
                  FilledButton.icon(
                    icon: Icon(item.isCompleted
                        ? Icons.undo_rounded
                        : Icons.check_circle_rounded),
                    label: Text(item.isCompleted
                        ? 'Đánh dấu chưa trả'
                        : 'Đánh dấu đã trả'),
                    onPressed: () {
                      state.toggleRecurringBillPaid(item.sourceId);
                      Navigator.pop(ctx);
                    },
                  ),
                if (isLoan)
                  FilledButton.icon(
                    icon: const Icon(Icons.check_circle_rounded),
                    label: Text(item.isCompleted
                        ? 'Hoàn tác kỳ này'
                        : 'Xác nhận đã đóng kỳ này'),
                    onPressed: () {
                      state.toggleLoanPaid(item.sourceId);
                      Navigator.pop(ctx);
                    },
                  ),
                if (isVaccine)
                  FilledButton.icon(
                    icon: const Icon(Icons.vaccines_rounded),
                    label: Text(item.isCompleted
                        ? 'Đánh dấu chưa tiêm'
                        : 'Đánh dấu đã tiêm'),
                    onPressed: () {
                      state.toggleVaccine(item.sourceId);
                      Navigator.pop(ctx);
                    },
                  ),
                if (isVehicleInsp)
                  FilledButton.icon(
                    icon: const Icon(Icons.event_available_rounded),
                    label: Text(item.isCompleted
                        ? 'Hủy trạng thái đã đặt lịch'
                        : 'Đánh dấu đã đặt lịch đăng kiểm'),
                    onPressed: () {
                      state.toggleInspectionBooked(item.sourceId);
                      Navigator.pop(ctx);
                    },
                  ),
                if (isCustom)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.edit_rounded, size: 18),
                          label: const Text('Sửa'),
                          onPressed: () {
                            final ev = state.customEvents
                                .firstWhere((e) => e.id == item.sourceId);
                            Navigator.pop(ctx);
                            _showAddOrEditEventDialog(context, state,
                                existing: ev);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.loveRose),
                          icon: const Icon(Icons.delete_rounded, size: 18),
                          label: const Text('Xóa'),
                          onPressed: () async {
                            final ok = await confirmDeleteDialog(
                              ctx,
                              title: 'Xóa sự kiện này?',
                              message:
                                  'Bạn chắc chắn muốn xóa sự kiện "${item.title}" khỏi lịch?',
                            );
                            if (!ok) return;
                            state.removeCustomEvent(item.sourceId);
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                        ),
                      ),
                    ],
                  ),
                if (hasBurialRoute) ...[
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryEmerald,
                    ),
                    icon: const Icon(Icons.directions_rounded, size: 18),
                    label: const Text('Chỉ đường ra mộ (Google Maps)'),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await NativeActionsService.openGoogleMapsNavigation(
                        lat: burialMember.burialLat,
                        lng: burialMember.burialLng,
                        queryLabel: burialMember.burialPlace,
                      );
                    },
                  ),
                  if (matchedHeritage != null && !isCustom)
                    const SizedBox(height: 8),
                ],
                if (matchedHeritage != null && !isCustom)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFB45309),
                    ),
                    icon: const Icon(Icons.auto_stories_rounded, size: 18),
                    label: Text('Đọc Văn khấn: ${matchedHeritage.title}',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    onPressed: () {
                      Navigator.pop(ctx);
                      HeritageModuleView.openArticleReader(
                        context,
                        state,
                        matchedHeritage,
                        initialFontSize: 18,
                      );
                    },
                  ),
                if (item.isTombSweepingOccasion && !hasBurialRoute) ...[
                  if (matchedHeritage != null) const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.location_on_outlined, size: 18),
                    label: const Text('Xem danh sách Mộ phần trên Gia phả'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      state.setSpace(AppSpace.clan);
                      state.setTabIndex(3);
                    },
                  ),
                ],
                if (!isTask &&
                    !isBill &&
                    !isLoan &&
                    !isVaccine &&
                    !isVehicleInsp &&
                    !isCustom &&
                    !hasBurialRoute &&
                    matchedHeritage == null &&
                    !item.isTombSweepingOccasion)
                  FilledButton.tonal(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Đóng'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showAddOrEditEventDialog(
    BuildContext context,
    FamilyHubState state, {
    CustomCalendarEvent? existing,
  }) {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    DateTime pickedDate =
        existing != null ? existing.solarDate.toDateTime() : _selectedDate;
    AppSpace chosenSpace =
        existing?.spaceOwner ?? _spaceFilter ?? state.activeSpace;
    bool isAnniv = existing?.isClanAnniversary ?? false;

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm Sự Kiện Mới' : 'Chỉnh Sửa Sự Kiện',
      deleteLabel: existing != null ? 'Xóa sự kiện này' : null,
      onDelete: existing != null
          ? () => state.removeCustomEvent(existing.id)
          : null,
      onSave: (pageCtx, _) {
        if (titleCtrl.text.trim().isEmpty) {
          ScaffoldMessenger.of(pageCtx).showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('Vui lòng nhập tên sự kiện.'),
            ),
          );
          return false;
        }
        final solar = SolarDate(
          day: pickedDate.day,
          month: pickedDate.month,
          year: pickedDate.year,
        );
        final lunar = VietnameseLunarCalendar.solarToLunar(solar);
        if (existing == null) {
          state.addCustomEvent(CustomCalendarEvent(
            id: 'ev_${DateTime.now().millisecondsSinceEpoch}',
            title: titleCtrl.text.trim(),
            solarDate: solar,
            lunarLabel: lunar.shortLabel,
            isClanAnniversary: chosenSpace == AppSpace.clan && isAnniv,
            branch: chosenSpace.shortLabel,
            note: noteCtrl.text.trim(),
            spaceOwner: chosenSpace,
          ));
        } else {
          state.updateCustomEvent(existing.copyWith(
            title: titleCtrl.text.trim(),
            solarDate: solar,
            lunarLabel: lunar.shortLabel,
            isClanAnniversary: chosenSpace == AppSpace.clan && isAnniv,
            branch: chosenSpace.shortLabel,
            note: noteCtrl.text.trim(),
            spaceOwner: chosenSpace,
          ));
        }
        setState(() {
          _selectedDate = pickedDate;
          _focusedMonth = DateTime(pickedDate.year, pickedDate.month, 1);
        });
        return true;
      },
      builder: (pageCtx, setFormState) {
        final previewLunar = VietnameseLunarCalendar.solarToLunar(
          SolarDate(
            day: pickedDate.day,
            month: pickedDate.month,
            year: pickedDate.year,
          ),
        );
        return [
          HubFormSection(
            title: 'Thông tin sự kiện',
            children: [
              TextField(
                controller: titleCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Tên sự kiện *',
                  hintText: 'VD: Sinh nhật bố, Họp họ đầu năm...',
                ),
              ),
              const SizedBox(height: 14),
              HubChoiceChips<AppSpace>(
                label: 'Thuộc không gian',
                value: chosenSpace,
                options: AppSpace.values
                    .map((sp) => HubSelectOption(
                          value: sp,
                          label: sp.shortLabel,
                          icon: sp.icon,
                          color: state.spaceSettings(sp).accentColor,
                        ))
                    .toList(),
                onChanged: (v) => setFormState(() => chosenSpace = v),
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const SoftIconBadge(
                  icon: Icons.calendar_today_rounded,
                  color: AppTheme.primaryEmerald,
                  size: 40,
                ),
                title: Text(
                  '${pickedDate.day}/${pickedDate.month}/${pickedDate.year}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text('Âm lịch: ${previewLunar.fullLabel}'),
                trailing: const StatusPill(
                  label: 'Đổi ngày',
                  backgroundColor: Color(0xFFD1FAE5),
                  textColor: AppTheme.primaryEmeraldDark,
                ),
                onTap: () async {
                  final d = await showDatePicker(
                    context: pageCtx,
                    initialDate: pickedDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (d != null) setFormState(() => pickedDate = d);
                },
              ),
              if (chosenSpace == AppSpace.clan)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Đánh dấu là ngày Giỗ chạp'),
                  value: isAnniv,
                  onChanged: (v) => setFormState(() => isAnniv = v),
                ),
            ],
          ),
          const SizedBox(height: 14),
          HubFormSection(
            title: 'Chi tiết & Địa điểm',
            children: [
              TextField(
                controller: noteCtrl,
                maxLines: 5,
                minLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Ghi chú / Địa điểm / Giờ tổ chức',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ];
      },
    );
  }
}

class _WeekdayLabel extends StatelessWidget {
  final String text;
  final bool isWeekend;

  const _WeekdayLabel(this.text, {this.isWeekend = false});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Center(
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: isWeekend ? AppTheme.loveRoseDark : AppTheme.muted(context),
          ),
        ),
      ),
    );
  }
}
