import 'package:flutter/material.dart';

class CalendarEvent {
  final String title;
  final String dateDisplay;
  final bool isClanAnniversary;
  final String branch;

  const CalendarEvent({
    required this.title,
    required this.dateDisplay,
    this.isClanAnniversary = false,
    this.branch = 'Chi 2',
  });
}

class CalendarScreen extends StatefulWidget {
  final bool isSeniorMode;
  const CalendarScreen({super.key, required this.isSeniorMode});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  int _selectedDay = 26;
  int _currentMonth = 11;
  int _currentYear = 2026;

  final Map<int, List<CalendarEvent>> _events = {
    15: [
      const CalendarEvent(
        title: 'Rằm Tháng 10 Âm Lịch (Lễ Tạ Ơn)',
        dateDisplay: '15/10 Âm lịch',
        isClanAnniversary: false,
      ),
    ],
    25: [
      const CalendarEvent(
        title: 'Giỗ Cụ Tổ Chi 2 (Nguyễn Bá Thứ)',
        dateDisplay: '15/08 Âm lịch',
        isClanAnniversary: true,
        branch: 'Chi 2',
      ),
    ],
    26: [
      const CalendarEvent(
        title: 'Họp trù bị Ban Trị Sự Dòng Họ',
        dateDisplay: '18/10 Âm lịch - 19:30',
        isClanAnniversary: false,
        branch: 'Đại Tôn',
      ),
    ],
  };

  void _showAddEventDialog() {
    final titleCtrl = TextEditingController();
    final lunarDateCtrl = TextEditingController(text: '15/08 Âm');
    bool isAnniversary = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Thêm Ngày Giỗ Họ / Sự Kiện'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Tên ngày giỗ / sự kiện'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: lunarDateCtrl,
                decoration: const InputDecoration(labelText: 'Ngày Âm lịch (ví dụ: 15/08)'),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                title: const Text('Là ngày Giỗ họ chính thức'),
                value: isAnniversary,
                onChanged: (v) => setDlgState(() => isAnniversary = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            FilledButton(
              onPressed: () {
                if (titleCtrl.text.isNotEmpty) {
                  setState(() {
                    final list = _events[_selectedDay] ?? [];
                    list.add(CalendarEvent(
                      title: titleCtrl.text.trim(),
                      dateDisplay: lunarDateCtrl.text.trim(),
                      isClanAnniversary: isAnniversary,
                    ));
                    _events[_selectedDay] = list;
                  });
                  Navigator.pop(ctx);
                }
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Month Navigation Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Tháng $_currentMonth / $_currentYear (Năm Bính Ngọ)',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            IconButton.filledTonal(
              icon: const Icon(Icons.add),
              tooltip: 'Thêm ngày giỗ',
              onPressed: _showAddEventDialog,
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 7-day Weekday Header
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

        // Calendar Day Grid (Sample Month Matrix)
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            childAspectRatio: 0.95,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
          ),
          itemCount: 30,
          itemBuilder: (context, index) {
            final day = index + 1;
            final isSelected = day == _selectedDay;
            final hasEvent = _events.containsKey(day);
            final isAnniversary = _events[day]?.any((e) => e.isClanAnniversary) ?? false;
            final lunarDay = (day % 29) + 1;

            return InkWell(
              onTap: () => setState(() => _selectedDay = day),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF1B5E20)
                      : (isAnniversary ? const Color(0xFFFEF3C7) : Colors.white),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF0F3D12)
                        : (isAnniversary ? const Color(0xFFF59E0B) : const Color(0xFFE2E8F0)),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$day',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isSelected ? Colors.white : Colors.black87,
                      ),
                    ),
                    Text(
                      '$lunarDay',
                      style: TextStyle(
                        fontSize: 10,
                        color: isSelected ? Colors.white70 : const Color(0xFFB78103),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (hasEvent)
                      Container(
                        margin: const EdgeInsets.only(top: 2),
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected ? Colors.white : (isAnniversary ? Colors.red : Colors.green),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),

        const SizedBox(height: 20),

        // Events on selected day
        Text(
          'Sự Kiện Ngày $_selectedDay/$_currentMonth/$_currentYear:',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),

        if (_events.containsKey(_selectedDay))
          ..._events[_selectedDay]!.map((ev) => Card(
                child: ListTile(
                  leading: Icon(
                    ev.isClanAnniversary ? Icons.candle : Icons.event_note,
                    color: ev.isClanAnniversary ? const Color(0xFFB78103) : const Color(0xFF10B981),
                  ),
                  title: Text(ev.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(ev.dateDisplay),
                  trailing: Chip(label: Text(ev.branch, style: const TextStyle(fontSize: 11))),
                ),
              ))
        else
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: Text('Không có ngày giỗ hay sự kiện nào trong ngày này.', style: TextStyle(color: Colors.grey)),
              ),
            ),
          ),
      ],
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
        color: isSunday ? Colors.red : Colors.grey.shade700,
      ),
    );
  }
}
