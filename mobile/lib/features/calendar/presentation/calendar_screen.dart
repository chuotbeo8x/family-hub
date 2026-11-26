import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';

/// Tab 2: Lịch (Calendar) — Spec Section 4.2
/// - Lịch Âm - Dương chuẩn thiên văn Hồ Ngọc Đức (GMT+7)
/// - Ngày hoàng đạo, ngày Rằm / Mùng 1, ngày Giỗ họ tự động quy đổi Âm -> Dương
/// - Vòng Quay Quan Tâm Tuần Này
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

  int _daysInMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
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

  void _showAddEventDialog(FamilyHubState state) {
    final titleCtrl = TextEditingController();
    final selectedSolar =
        SolarDate(day: _selectedDay, month: _currentMonth, year: _currentYear);
    final selectedLunar = VietnameseLunarCalendar.solarToLunar(selectedSolar);
    final lunarDayCtrl = TextEditingController(text: '${selectedLunar.day}');
    final lunarMonthCtrl = TextEditingController(text: '${selectedLunar.month}');
    final branchCtrl = TextEditingController(text: 'Chi 2');
    bool isAnniversary = true;
    bool isLeapMonth = selectedLunar.leap;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Thêm Ngày Giỗ Họ / Sự Kiện'),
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
                const SizedBox(height: 12),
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

                SolarDate targetSolar = selectedSolar;
                String lunarLabel = selectedLunar.fullLabel;
                if (isAnniversary) {
                  final lDay = int.tryParse(lunarDayCtrl.text.trim()) ?? selectedLunar.day;
                  final lMonth =
                      int.tryParse(lunarMonthCtrl.text.trim()) ?? selectedLunar.month;
                  targetSolar = VietnameseLunarCalendar.getDeathAnniversarySolar(
                    lDay,
                    lMonth,
                    isLeapMonth,
                    selectedLunar.year,
                  );
                  lunarLabel =
                      '$lDay/$lMonth${isLeapMonth ? " nhuận" : ""} Âm lịch • Dương: ${targetSolar.formatted}';
                }

                state.addCustomEvent(CustomCalendarEvent(
                  id: 'ev_${DateTime.now().millisecondsSinceEpoch}',
                  title: titleCtrl.text.trim(),
                  solarDate: targetSolar,
                  lunarLabel: lunarLabel,
                  isClanAnniversary: isAnniversary,
                  branch: branchCtrl.text.trim().isEmpty
                      ? 'Gia Đình'
                      : branchCtrl.text.trim(),
                ));

                setState(() {
                  _currentYear = targetSolar.year;
                  _currentMonth = targetSolar.month;
                  _selectedDay = targetSolar.day;
                });

                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Đã lưu sự kiện vào ngày Dương ${targetSolar.formatted}!',
                    ),
                  ),
                );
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
        final firstWeekdayOffset = DateTime(_currentYear, _currentMonth, 1).weekday - 1;
        final totalCells = firstWeekdayOffset + daysInMonth;

        final selectedSolar = SolarDate(
          day: _selectedDay,
          month: _currentMonth,
          year: _currentYear,
        );
        final selectedLunar = VietnameseLunarCalendar.solarToLunar(selectedSolar);
        final canChiYear = VietnameseLunarCalendar.getCanChiYear(selectedLunar.year);
        final auspiciousHours = VietnameseLunarCalendar.getAuspiciousHours(selectedSolar);
        final dayEvents = state.eventsForDate(selectedSolar);

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            // Month Navigation Header
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  tooltip: 'Tháng trước',
                  onPressed: () => _changeMonth(-1),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        'Tháng $_currentMonth / $_currentYear',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Tháng ${selectedLunar.month}${selectedLunar.leap ? " nhuận" : ""} Âm • Năm $canChiYear',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.primaryAmberDark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  tooltip: 'Tháng sau',
                  onPressed: () => _changeMonth(1),
                ),
                const SizedBox(width: 4),
                IconButton.filledTonal(
                  icon: const Icon(Icons.add),
                  tooltip: 'Thêm ngày giỗ / sự kiện',
                  onPressed: () => _showAddEventDialog(state),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Calendar Grid Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: const [
                        _WeekHeader('T2'),
                        _WeekHeader('T3'),
                        _WeekHeader('T4'),
                        _WeekHeader('T5'),
                        _WeekHeader('T6'),
                        _WeekHeader('T7'),
                        _WeekHeader('CN', isSunday: true),
                      ],
                    ),
                    const Divider(height: 16),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 7,
                        childAspectRatio: 0.86,
                        crossAxisSpacing: 4,
                        mainAxisSpacing: 4,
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

                        return InkWell(
                          onTap: () => setState(() => _selectedDay = day),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? AppTheme.primaryEmerald
                                  : (isAnniversary
                                      ? const Color(0xFFFEF3C7)
                                      : (isMoonDay
                                          ? const Color(0xFFFFF7ED)
                                          : Colors.white)),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected
                                    ? AppTheme.primaryEmeraldDark
                                    : (isAnniversary
                                        ? AppTheme.primaryAmber
                                        : const Color(0xFFE5E7EB)),
                                width: isSelected || isAnniversary ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '$day',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.bold,
                                    color: isSelected
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                                Text(
                                  cellLunar.day == 1
                                      ? '1/${cellLunar.month}'
                                      : '${cellLunar.day}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: isSelected
                                        ? const Color(0xFFD1FAE5)
                                        : (isMoonDay
                                            ? AppTheme.loveRose
                                            : AppTheme.primaryAmberDark),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (hasEvent)
                                  Container(
                                    margin: const EdgeInsets.only(top: 2),
                                    width: 5,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isSelected
                                          ? Colors.white
                                          : (isAnniversary
                                              ? AppTheme.loveRose
                                              : AppTheme.primaryEmerald),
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
            ),

            const SizedBox(height: 14),

            // Selected Day Lunar Detail Banner
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Dương lịch: ${selectedSolar.formatted} • ${selectedLunar.fullLabel}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: Color(0xFF78350F),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Giờ Hoàng đạo: $auspiciousHours',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Vòng Quay Quan Tâm Tuần Này (Spec 4.2)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F2),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFFECDD3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: const [
                      Icon(Icons.favorite, color: AppTheme.loveRose, size: 18),
                      SizedBox(width: 6),
                      Text(
                        'Vòng Quay Quan Tâm Tuần Này',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: Color(0xFF881337),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...state.careSuggestions.map((c) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '• ${c.personName}: ${c.reason}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF4C0519),
                            height: 1.35,
                          ),
                        ),
                      )),
                ],
              ),
            ),

            const SizedBox(height: 16),

            Text(
              'Sự Kiện Ngày ${selectedSolar.formatted}:',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),

            if (dayEvents.isNotEmpty)
              ...dayEvents.map((ev) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: Icon(
                          ev.isClanAnniversary
                              ? Icons.local_fire_department
                              : Icons.event_note,
                          color: ev.isClanAnniversary
                              ? AppTheme.primaryAmber
                              : AppTheme.primaryEmerald,
                        ),
                        title: Text(
                          ev.title,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(ev.lunarLabel),
                        trailing: Chip(
                          label: Text(
                            ev.branch,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                    ),
                  ))
            else
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(
                    child: Text(
                      'Không có ngày giỗ hay sự kiện nào trong ngày này.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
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
        fontWeight: FontWeight.bold,
        fontSize: 13,
        color: isSunday ? AppTheme.loveRose : const Color(0xFF475569),
      ),
    );
  }
}
