import 'package:flutter/material.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_components.dart';

/// Tab 2: Lịch Vạn Niên & Giỗ Chạp — Full CRUD, Event Detail Sheet, Today Jump & Filters.
class CalendarScreen extends StatefulWidget {
  final bool isSeniorMode;
  const CalendarScreen({super.key, this.isSeniorMode = false});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late int _currentYear;
  late int _currentMonth;
  late int _selectedDay;
  String _eventFilter = 'ALL'; // 'ALL', 'ANNIVERSARY', 'OTHER'
  late final FamilyHubState _fallbackState = FamilyHubState();

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _currentYear = now.year;
    _currentMonth = now.month;
    _selectedDay = now.day;
  }

  FamilyHubState _resolveState(BuildContext context) {
    return FamilyHubScope.maybeOf(context) ?? _fallbackState;
  }

  int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  void _jumpToToday() {
    final now = DateTime.now();
    setState(() {
      _currentYear = now.year;
      _currentMonth = now.month;
      _selectedDay = now.day;
    });
  }

  void _changeMonth(int delta) {
    setState(() {
      var m = _currentMonth + delta;
      var y = _currentYear;
      if (m < 1) {
        m = 12;
        y -= 1;
      } else if (m > 12) {
        m = 1;
        y += 1;
      }
      _currentYear = y;
      _currentMonth = m;
      final maxDays = _daysInMonth(y, m);
      if (_selectedDay > maxDays) _selectedDay = maxDays;
    });
  }

  void _showEventDetailSheet(
    FamilyHubState state,
    CustomCalendarEvent ev,
  ) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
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
                  SoftIconBadge(
                    icon: ev.isClanAnniversary
                        ? Icons.local_fire_department_rounded
                        : Icons.event_note_rounded,
                    color: ev.isClanAnniversary
                        ? AppTheme.primaryAmber
                        : AppTheme.accentIndigo,
                    size: 46,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ev.title,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        StatusPill(
                          label: ev.branch,
                          backgroundColor: ev.isClanAnniversary
                              ? const Color(0xFFFEF3C7)
                              : const Color(0xFFEEF2FF),
                          textColor: ev.isClanAnniversary
                              ? AppTheme.primaryAmberDark
                              : AppTheme.accentIndigo,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 26, color: AppTheme.borderNeutral),
              _detailLine(
                Icons.calendar_today_rounded,
                'Ngày Dương lịch',
                ev.solarDate.formatted,
              ),
              const SizedBox(height: 10),
              _detailLine(
                Icons.nights_stay_rounded,
                'Thông tin Âm lịch',
                ev.lunarLabel,
              ),
              if (ev.note.isNotEmpty) ...[
                const SizedBox(height: 10),
                _detailLine(Icons.notes_rounded, 'Ghi chú', ev.note),
              ],
              const SizedBox(height: 18),
              if (ev.isEditable)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Sửa sự kiện'),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showEventEditorDialog(state, existing: ev);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.loveRose,
                        ),
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        label: const Text('Xóa'),
                        onPressed: () {
                          state.removeCustomEvent(ev.id);
                          Navigator.pop(ctx);
                        },
                      ),
                    ),
                  ],
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonal(
                    onPressed: () {
                      Navigator.pop(ctx);
                      if (ev.isClanAnniversary) {
                        state.setSpace(AppSpace.clan);
                        state.setTabIndex(3);
                      }
                    },
                    child: Text(
                      ev.isClanAnniversary
                          ? 'Mở Cây Phả Hệ để chỉnh sửa hồ sơ Cụ'
                          : 'Đóng',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailLine(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppTheme.inkMuted),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.inkMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.inkPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showEventEditorDialog(
    FamilyHubState state, {
    CustomCalendarEvent? existing,
  }) {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final baseSolar = existing?.solarDate ??
        SolarDate(day: _selectedDay, month: _currentMonth, year: _currentYear);
    final baseLunar = VietnameseLunarCalendar.solarToLunar(baseSolar);
    final lunarDayCtrl = TextEditingController(text: '${baseLunar.day}');
    final lunarMonthCtrl = TextEditingController(text: '${baseLunar.month}');
    final branchCtrl = TextEditingController(text: existing?.branch ?? 'Chi 2');
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    bool isAnniversary = existing?.isClanAnniversary ?? true;
    bool isLeapMonth = baseLunar.leap;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(existing == null
              ? 'Thêm Ngày Giỗ / Sự Kiện'
              : 'Sửa Ngày Giỗ / Sự Kiện'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tên ngày giỗ / sự kiện *',
                  ),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tính theo ngày Âm lịch (Giỗ họ)'),
                  value: isAnniversary,
                  onChanged: (v) => setDlgState(() => isAnniversary = v),
                ),
                if (isAnniversary) ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: lunarDayCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Ngày Âm'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: lunarMonthCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Tháng Âm'),
                        ),
                      ),
                    ],
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Tháng nhuận Âm lịch'),
                    value: isLeapMonth,
                    onChanged: (v) => setDlgState(() => isLeapMonth = v ?? false),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: branchCtrl,
                  decoration: const InputDecoration(labelText: 'Chi họ / Phân loại'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Ghi chú chi tiết'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;

                SolarDate targetSolar = baseSolar;
                String lunarLabel = baseLunar.fullLabel;
                if (isAnniversary) {
                  final lDay =
                      int.tryParse(lunarDayCtrl.text.trim()) ?? baseLunar.day;
                  final lMonth =
                      int.tryParse(lunarMonthCtrl.text.trim()) ?? baseLunar.month;
                  targetSolar = VietnameseLunarCalendar.getDeathAnniversarySolar(
                    lDay,
                    lMonth,
                    isLeapMonth,
                    baseLunar.year,
                  );
                  lunarLabel =
                      '$lDay/$lMonth${isLeapMonth ? " nhuận" : ""} Âm lịch • Dương: ${targetSolar.formatted}';
                }

                if (existing == null) {
                  state.addCustomEvent(CustomCalendarEvent(
                    id: 'ev_${DateTime.now().millisecondsSinceEpoch}',
                    title: titleCtrl.text.trim(),
                    solarDate: targetSolar,
                    lunarLabel: lunarLabel,
                    isClanAnniversary: isAnniversary,
                    branch: branchCtrl.text.trim().isEmpty
                        ? 'Gia Đình'
                        : branchCtrl.text.trim(),
                    note: noteCtrl.text.trim(),
                  ));
                } else {
                  state.updateCustomEvent(existing.copyWith(
                    title: titleCtrl.text.trim(),
                    solarDate: targetSolar,
                    lunarLabel: lunarLabel,
                    isClanAnniversary: isAnniversary,
                    branch: branchCtrl.text.trim().isEmpty
                        ? 'Gia Đình'
                        : branchCtrl.text.trim(),
                    note: noteCtrl.text.trim(),
                  ));
                }

                setState(() {
                  _currentYear = targetSolar.year;
                  _currentMonth = targetSolar.month;
                  _selectedDay = targetSolar.day;
                });

                Navigator.pop(ctx);
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _resolveState(context);

    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final daysInMonth = _daysInMonth(_currentYear, _currentMonth);
        final firstWeekdayOffset =
            DateTime(_currentYear, _currentMonth, 1).weekday - 1;
        final totalCells = firstWeekdayOffset + daysInMonth;

        final selectedSolar = SolarDate(
          day: _selectedDay,
          month: _currentMonth,
          year: _currentYear,
        );
        final selectedLunar = VietnameseLunarCalendar.solarToLunar(selectedSolar);
        final canChiYear = VietnameseLunarCalendar.getCanChiYear(selectedLunar.year);
        final auspiciousHours =
            VietnameseLunarCalendar.getAuspiciousHours(selectedSolar);
        final allDayEvents = state.eventsForDate(selectedSolar);
        final dayEvents = allDayEvents.where((ev) {
          if (_eventFilter == 'ANNIVERSARY') return ev.isClanAnniversary;
          if (_eventFilter == 'OTHER') return !ev.isClanAnniversary;
          return true;
        }).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            // 1. AIRY BORDERLESS CALENDAR CARD
            SoftSurfaceCard(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                children: [
                  Row(
                    children: [
                      _MonthArrowButton(
                        icon: Icons.chevron_left_rounded,
                        onTap: () => _changeMonth(-1),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              'Tháng $_currentMonth, $_currentYear',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                color: AppTheme.inkPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Tháng ${selectedLunar.month}${selectedLunar.leap ? " nhuận" : ""} ÂL • $canChiYear',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primaryAmberDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _MonthArrowButton(
                        icon: Icons.chevron_right_rounded,
                        onTap: () => _changeMonth(1),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: _jumpToToday,
                        child: const StatusPill(
                          label: 'Hôm nay',
                          backgroundColor: AppTheme.surfaceSubtle,
                          textColor: AppTheme.inkPrimary,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Material(
                        color: AppTheme.primaryEmerald,
                        shape: const CircleBorder(),
                        child: InkWell(
                          onTap: () => _showEventEditorDialog(state),
                          customBorder: const CircleBorder(),
                          child: const SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(Icons.add_rounded,
                                color: Colors.white, size: 20),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _WeekHeader('T2'),
                      _WeekHeader('T3'),
                      _WeekHeader('T4'),
                      _WeekHeader('T5'),
                      _WeekHeader('T6'),
                      _WeekHeader('T7'),
                      _WeekHeader('CN', isSunday: true),
                    ],
                  ),
                  const SizedBox(height: 10),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                      childAspectRatio: 0.85,
                      crossAxisSpacing: 4,
                      mainAxisSpacing: 6,
                    ),
                    itemCount: totalCells,
                    itemBuilder: (context, index) {
                      if (index < firstWeekdayOffset) {
                        return const SizedBox.shrink();
                      }
                      final day = index - firstWeekdayOffset + 1;
                      final cellSolar = SolarDate(
                        day: day,
                        month: _currentMonth,
                        year: _currentYear,
                      );
                      final cellLunar =
                          VietnameseLunarCalendar.solarToLunar(cellSolar);
                      final events = state.eventsForDate(cellSolar);
                      final isSelected = day == _selectedDay;
                      final isAnniversary =
                          events.any((e) => e.isClanAnniversary);
                      final isMoonDay =
                          VietnameseLunarCalendar.isFullOrNewMoon(cellLunar);
                      final hasEvent = events.isNotEmpty;

                      return GestureDetector(
                        onTap: () => setState(() => _selectedDay = day),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppTheme.inkPrimary
                                : (isAnniversary
                                    ? const Color(0xFFFEF3C7)
                                    : Colors.transparent),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '$day',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: isSelected || isAnniversary
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                  color: isSelected
                                      ? Colors.white
                                      : (isAnniversary
                                          ? AppTheme.primaryAmberDark
                                          : AppTheme.inkPrimary),
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                cellLunar.day == 1
                                    ? '1/${cellLunar.month}'
                                    : '${cellLunar.day}',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: isMoonDay || isAnniversary
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: isSelected
                                      ? const Color(0xFFFDE68A)
                                      : (isMoonDay
                                          ? AppTheme.loveRose
                                          : AppTheme.inkMuted),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Container(
                                width: 4.5,
                                height: 4.5,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: !hasEvent
                                      ? Colors.transparent
                                      : (isSelected
                                          ? const Color(0xFF34D399)
                                          : (isAnniversary
                                              ? AppTheme.loveRose
                                              : AppTheme.accentIndigo)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // 2. SELECTED LUNAR DAY HERO STRIP
            SoftSurfaceCard(
              padding: const EdgeInsets.all(16),
              gradient: const LinearGradient(
                colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: AppTheme.coloredShadow(const Color(0xFF0F172A)),
              child: Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFBBF24).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: const Color(0xFFFBBF24).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${selectedLunar.day}',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFFBBF24),
                            height: 1.0,
                          ),
                        ),
                        Text(
                          'Thg ${selectedLunar.month}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFFDE68A),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dương lịch ${selectedSolar.formatted} • $canChiYear',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Giờ Hoàng đạo: $auspiciousHours',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.white.withValues(alpha: 0.78),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // 3. FILTER & EVENTS LIST (Tap any event for full detail + Edit/Delete)
            SectionHeader(
              title: 'Sự Kiện Ngày ${selectedSolar.formatted}',
              actionLabel: '+ Thêm',
              onAction: () => _showEventEditorDialog(state),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _calFilterChip('Tất cả', 'ALL'),
                const SizedBox(width: 8),
                _calFilterChip('Giỗ họ', 'ANNIVERSARY'),
                const SizedBox(width: 8),
                _calFilterChip('Gia đình & Khác', 'OTHER'),
              ],
            ),
            const SizedBox(height: 10),

            if (dayEvents.isNotEmpty)
              ...dayEvents.map((ev) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SoftSurfaceCard(
                      padding: const EdgeInsets.all(14),
                      onTap: () => _showEventDetailSheet(state, ev),
                      child: Row(
                        children: [
                          Container(
                            width: 4,
                            height: 44,
                            decoration: BoxDecoration(
                              color: ev.isClanAnniversary
                                  ? AppTheme.primaryAmber
                                  : AppTheme.accentIndigo,
                              borderRadius: BorderRadius.circular(100),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ev.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14.5,
                                    color: AppTheme.inkPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  ev.lunarLabel,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppTheme.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          StatusPill(
                            label: ev.branch,
                            backgroundColor: ev.isClanAnniversary
                                ? const Color(0xFFFEF3C7)
                                : const Color(0xFFEEF2FF),
                            textColor: ev.isClanAnniversary
                                ? AppTheme.primaryAmberDark
                                : AppTheme.accentIndigo,
                            fontSize: 11,
                          ),
                        ],
                      ),
                    ),
                  ))
            else
              SoftSurfaceCard(
                padding: const EdgeInsets.all(20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(Icons.event_available_rounded,
                        size: 20, color: AppTheme.inkMuted),
                    SizedBox(width: 8),
                    Text(
                      'Ngày bình an, không có lịch giỗ hay sự kiện.',
                      style: TextStyle(color: AppTheme.inkMuted, fontSize: 13.5),
                    ),
                  ],
                ),
              ),

            const SizedBox(height: 20),

            // 4. VÒNG QUAY QUAN TÂM TUẦN NÀY (Tap to dial directly)
            const SectionHeader(title: 'Vòng Quay Quan Tâm Tuần Này'),
            const SizedBox(height: 10),
            SoftSurfaceCard(
              padding: const EdgeInsets.all(16),
              color: Colors.white,
              child: Column(
                children: [
                  for (var i = 0; i < state.careSuggestions.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 20, color: Color(0xFFE2E8F0)),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PersonMonogramAvatar(
                          name: state.careSuggestions[i].personName,
                          size: 38,
                          startColor: const Color(0xFFF43F5E),
                          endColor: AppTheme.loveRoseDark,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                state.careSuggestions[i].personName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: AppTheme.inkPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                state.careSuggestions[i].reason,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.inkSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.call_rounded,
                              color: AppTheme.primaryEmerald, size: 20),
                          onPressed: () {
                            final c = state.careSuggestions[i];
                            state.markCareContacted(c.id);
                            NativeActionsService.dialPhone(c.phone);
                          },
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _calFilterChip(String label, String value) {
    final active = _eventFilter == value;
    return GestureDetector(
      onTap: () => setState(() => _eventFilter = value),
      child: StatusPill(
        label: label,
        backgroundColor: active ? AppTheme.inkPrimary : Colors.white,
        textColor: active ? Colors.white : AppTheme.inkSecondary,
        fontSize: 11.5,
      ),
    );
  }
}

class _MonthArrowButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _MonthArrowButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surfaceSubtle,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(icon, size: 22, color: AppTheme.inkPrimary),
        ),
      ),
    );
  }
}

class _WeekHeader extends StatelessWidget {
  final String title;
  final bool isSunday;
  const _WeekHeader(this.title, {this.isSunday = false});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 12,
        color: isSunday ? AppTheme.loveRose : AppTheme.inkMuted,
      ),
    );
  }
}
