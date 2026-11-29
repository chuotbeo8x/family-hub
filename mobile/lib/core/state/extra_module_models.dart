import '../utils/lunar_calendar.dart';
import 'settings_models.dart';

AppSpace _parseSpaceSafe(dynamic raw, AppSpace fallback) {
  if (raw is String) {
    final lower = raw.toLowerCase();
    for (final s in AppSpace.values) {
      if (s.name == lower) return s;
    }
  }
  return fallback;
}

/// Việc nhà / Việc cần làm (hỗ trợ giao đúng nhiều thành viên theo ID, lặp theo thứ/theo giờ, tự reset chu kỳ & cô lập theo không gian).
class HouseholdTask {
  final String id;
  final String title;
  final String assignee;
  final List<String> assigneeIds;
  final String dueDate; // dd/mm/yyyy
  final String? dueTime; // HH:mm (tuỳ chọn)
  /// 'Một lần' | 'Theo giờ' | 'Hằng ngày' | 'Theo thứ' | 'Hằng tuần' | 'Hằng tháng'
  final String recurrence;
  /// Danh sách thứ trong tuần (1 = Thứ 2 ... 7 = Chủ nhật) khi recurrence == 'Theo thứ'.
  final List<int> repeatWeekdays;

  /// Lunar days of the month when recurrence == 'Theo ngày âm'
  /// (e.g. [1, 15] = Mùng 1 và Rằm) (DEC-012).
  final List<int> lunarDays;
  /// Khoảng lặp theo giờ (1, 2, 3, 4, 6, 8) khi recurrence == 'Theo giờ'.
  final int? repeatIntervalHours;
  final int activeStartHour; // Mặc định 07:00
  final int activeEndHour; // Mặc định 21:00
  final String category; // 'Việc nhà' | 'Cá nhân' | 'Việc họ' | 'Sửa chữa'
  final String note;
  final bool completed;
  final String? lastCompletedAt; // ISO-8601 timestamp để tự reset khi sang ngày/ca mới
  final AppSpace spaceOwner;

  const HouseholdTask({
    required this.id,
    required this.title,
    required this.assignee,
    this.assigneeIds = const [],
    required this.dueDate,
    this.dueTime,
    this.recurrence = 'Một lần',
    this.repeatWeekdays = const [],
    this.lunarDays = const [],
    this.repeatIntervalHours,
    this.activeStartHour = 7,
    this.activeEndHour = 21,
    this.category = 'Việc nhà',
    this.note = '',
    this.completed = false,
    this.lastCompletedAt,
    this.spaceOwner = AppSpace.family,
  });

  static String weekdayShortLabel(int weekday) {
    switch (weekday) {
      case DateTime.monday:
        return 'T2';
      case DateTime.tuesday:
        return 'T3';
      case DateTime.wednesday:
        return 'T4';
      case DateTime.thursday:
        return 'T5';
      case DateTime.friday:
        return 'T6';
      case DateTime.saturday:
        return 'T7';
      case DateTime.sunday:
        return 'CN';
      default:
        return 'T$weekday';
    }
  }

  /// Human-friendly recurrence & time badge (e.g. "T2, T4, T6 • 18:30", "Mỗi 2 giờ (07h–21h)").
  String get scheduleSummary {
    final timeSuffix =
        (dueTime != null && dueTime!.trim().isNotEmpty) ? ' • $dueTime' : '';
    if (recurrence == 'Theo giờ') {
      final h = repeatIntervalHours ?? 2;
      final start = activeStartHour.toString().padLeft(2, '0');
      final end = activeEndHour.toString().padLeft(2, '0');
      return 'Mỗi ${h}h (${start}h–${end}h)';
    }
    if (recurrence == 'Theo ngày âm') {
      final days = (lunarDays.isEmpty ? const [1, 15] : lunarDays).toList()
        ..sort();
      final label = days
          .map((d) => d == 1 ? 'Mùng 1' : (d == 15 ? 'Rằm' : '$d'))
          .join(', ');
      return '$label âm lịch$timeSuffix';
    }
    if (recurrence == 'Theo thứ' && repeatWeekdays.isNotEmpty) {
      final sorted = List<int>.from(repeatWeekdays)..sort();
      final daysLabel = sorted.map(weekdayShortLabel).join(', ');
      return '$daysLabel$timeSuffix';
    }
    return '$recurrence$timeSuffix';
  }

  /// Checks whether this task occurs on [date] given its recurrence rule.
  bool occursOnDate(DateTime date, DateTime? parsedDueDate) {
    if (recurrence == 'Hằng ngày' || recurrence == 'Theo giờ') return true;
    if (recurrence == 'Theo ngày âm') {
      final l = VietnameseLunarCalendar.solarToLunar(SolarDate.fromDateTime(date));
      final days = lunarDays.isEmpty ? const [1, 15] : lunarDays;
      // Day 30 in a 29-day month falls on the 29th.
      if (days.contains(l.day)) return true;
      if (days.contains(30) && l.day == 29) {
        final next = VietnameseLunarCalendar.solarToLunar(
            SolarDate.fromDateTime(date.add(const Duration(days: 1))));
        return next.day == 1;
      }
      return false;
    }
    if (recurrence == 'Theo thứ') {
      if (repeatWeekdays.isNotEmpty) {
        return repeatWeekdays.contains(date.weekday);
      }
      return parsedDueDate != null && parsedDueDate.weekday == date.weekday;
    }
    if (parsedDueDate == null) return false;
    if (recurrence == 'Hằng tuần') return parsedDueDate.weekday == date.weekday;
    if (recurrence == 'Hằng tháng') return parsedDueDate.day == date.day;
    return parsedDueDate.year == date.year &&
        parsedDueDate.month == date.month &&
        parsedDueDate.day == date.day;
  }

  /// Returns true if the task is completed for the CURRENT period (auto-resets on new day / next hourly slot).
  bool isCompletedAt([DateTime? reference]) {
    if (!completed) return false;
    if (recurrence == 'Một lần') return true;
    final last =
        lastCompletedAt != null ? DateTime.tryParse(lastCompletedAt!) : null;
    if (last == null) return completed;
    final now = reference ?? DateTime.now();
    if (recurrence == 'Theo giờ') {
      final hrs = repeatIntervalHours ?? 2;
      return now.difference(last).inMinutes < hrs * 60;
    }
    return last.year == now.year &&
        last.month == now.month &&
        last.day == now.day;
  }

  HouseholdTask copyWith({
    String? title,
    String? assignee,
    List<String>? assigneeIds,
    String? dueDate,
    String? dueTime,
    bool clearDueTime = false,
    String? recurrence,
    List<int>? repeatWeekdays,
    List<int>? lunarDays,
    int? repeatIntervalHours,
    bool clearRepeatInterval = false,
    int? activeStartHour,
    int? activeEndHour,
    String? category,
    String? note,
    bool? completed,
    String? lastCompletedAt,
    bool clearLastCompletedAt = false,
    AppSpace? spaceOwner,
  }) =>
      HouseholdTask(
        id: id,
        title: title ?? this.title,
        assignee: assignee ?? this.assignee,
        assigneeIds: assigneeIds ?? List<String>.from(this.assigneeIds),
        dueDate: dueDate ?? this.dueDate,
        dueTime: clearDueTime ? null : (dueTime ?? this.dueTime),
        recurrence: recurrence ?? this.recurrence,
        repeatWeekdays:
            repeatWeekdays ?? List<int>.from(this.repeatWeekdays),
        lunarDays: lunarDays ?? List<int>.from(this.lunarDays),
        repeatIntervalHours: clearRepeatInterval
            ? null
            : (repeatIntervalHours ?? this.repeatIntervalHours),
        activeStartHour: activeStartHour ?? this.activeStartHour,
        activeEndHour: activeEndHour ?? this.activeEndHour,
        category: category ?? this.category,
        note: note ?? this.note,
        completed: completed ?? this.completed,
        lastCompletedAt: clearLastCompletedAt
            ? null
            : (lastCompletedAt ?? this.lastCompletedAt),
        spaceOwner: spaceOwner ?? this.spaceOwner,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'assignee': assignee,
        'assigneeIds': assigneeIds,
        'dueDate': dueDate,
        'dueTime': dueTime,
        'recurrence': recurrence,
        'repeatWeekdays': repeatWeekdays,
        if (lunarDays.isNotEmpty) 'lunarDays': lunarDays,
        'repeatIntervalHours': repeatIntervalHours,
        'activeStartHour': activeStartHour,
        'activeEndHour': activeEndHour,
        'category': category,
        'note': note,
        'completed': completed,
        'lastCompletedAt': lastCompletedAt,
        'spaceOwner': spaceOwner.name,
      };

  factory HouseholdTask.fromJson(Map<String, dynamic> j) => HouseholdTask(
        id: j['id'] as String,
        title: j['title'] as String,
        assignee: j['assignee'] as String? ?? 'Chưa giao',
        assigneeIds: (j['assigneeIds'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        dueDate: j['dueDate'] as String? ?? '',
        dueTime: j['dueTime'] as String?,
        recurrence: j['recurrence'] as String? ?? 'Một lần',
        repeatWeekdays: (j['repeatWeekdays'] as List<dynamic>? ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        lunarDays: (j['lunarDays'] as List<dynamic>? ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        repeatIntervalHours: (j['repeatIntervalHours'] as num?)?.toInt(),
        activeStartHour: (j['activeStartHour'] as num?)?.toInt() ?? 7,
        activeEndHour: (j['activeEndHour'] as num?)?.toInt() ?? 21,
        category: j['category'] as String? ?? 'Việc nhà',
        note: j['note'] as String? ?? '',
        completed: j['completed'] as bool? ?? false,
        lastCompletedAt: j['lastCompletedAt'] as String?,
        spaceOwner: _parseSpaceSafe(j['spaceOwner'], AppSpace.family),
      );
}

/// Một đầu việc con bên trong Kế hoạch.
class PlanStep {
  final String id;
  final String title;
  final String assignee;
  final String? assigneeId;
  final bool done;

  const PlanStep({
    required this.id,
    required this.title,
    this.assignee = '',
    this.assigneeId,
    this.done = false,
  });

  PlanStep copyWith({
    String? title,
    String? assignee,
    String? assigneeId,
    bool? done,
  }) =>
      PlanStep(
        id: id,
        title: title ?? this.title,
        assignee: assignee ?? this.assignee,
        assigneeId: assigneeId ?? this.assigneeId,
        done: done ?? this.done,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'assignee': assignee,
        'assigneeId': assigneeId,
        'done': done,
      };

  factory PlanStep.fromJson(Map<String, dynamic> j) => PlanStep(
        id: j['id'] as String,
        title: j['title'] as String,
        assignee: j['assignee'] as String? ?? '',
        assigneeId: j['assigneeId'] as String?,
        done: j['done'] as bool? ?? false,
      );
}

/// Kế hoạch dài ngày (du lịch, sửa nhà, tổ chức Giỗ Tổ, mục tiêu năm...).
class FamilyPlan {
  final String id;
  final String title;
  final String startDate; // dd/mm/yyyy
  final String endDate; // dd/mm/yyyy
  final String leader;
  final String? leaderId;
  final int budgetVnd;
  final int spentVnd;
  final String note;
  final List<PlanStep> steps;
  final AppSpace spaceOwner;

  const FamilyPlan({
    required this.id,
    required this.title,
    required this.startDate,
    required this.endDate,
    required this.leader,
    this.leaderId,
    this.budgetVnd = 0,
    this.spentVnd = 0,
    this.note = '',
    this.steps = const [],
    this.spaceOwner = AppSpace.family,
  });

  int get completedSteps => steps.where((s) => s.done).length;

  double get progress =>
      steps.isEmpty ? 0.0 : (completedSteps / steps.length).clamp(0.0, 1.0);

  FamilyPlan copyWith({
    String? title,
    String? startDate,
    String? endDate,
    String? leader,
    String? leaderId,
    int? budgetVnd,
    int? spentVnd,
    String? note,
    List<PlanStep>? steps,
    AppSpace? spaceOwner,
  }) =>
      FamilyPlan(
        id: id,
        title: title ?? this.title,
        startDate: startDate ?? this.startDate,
        endDate: endDate ?? this.endDate,
        leader: leader ?? this.leader,
        leaderId: leaderId ?? this.leaderId,
        budgetVnd: budgetVnd ?? this.budgetVnd,
        spentVnd: spentVnd ?? this.spentVnd,
        note: note ?? this.note,
        steps: steps ?? List<PlanStep>.from(this.steps),
        spaceOwner: spaceOwner ?? this.spaceOwner,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'startDate': startDate,
        'endDate': endDate,
        'leader': leader,
        'leaderId': leaderId,
        'budgetVnd': budgetVnd,
        'spentVnd': spentVnd,
        'note': note,
        'steps': steps.map((s) => s.toJson()).toList(),
        'spaceOwner': spaceOwner.name,
      };

  factory FamilyPlan.fromJson(Map<String, dynamic> j) => FamilyPlan(
        id: j['id'] as String,
        title: j['title'] as String,
        startDate: j['startDate'] as String? ?? '',
        endDate: j['endDate'] as String? ?? '',
        leader: j['leader'] as String? ?? '',
        leaderId: j['leaderId'] as String?,
        budgetVnd: (j['budgetVnd'] as num?)?.toInt() ?? 0,
        spentVnd: (j['spentVnd'] as num?)?.toInt() ?? 0,
        note: j['note'] as String? ?? '',
        steps: (j['steps'] as List<dynamic>? ?? const [])
            .map((e) => PlanStep.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        spaceOwner: _parseSpaceSafe(j['spaceOwner'], AppSpace.family),
      );
}

/// Bài viết Nếp Nhà (Văn cúng, Gia phong, Kinh nghiệm, Ký ức lưu truyền).
class HeritageArticle {
  final String id;
  final String title;
  final String category; // 'Văn cúng' | 'Gia phong' | 'Kinh nghiệm' | 'Ký ức'
  final String author;
  final String? authorId;
  final String summary;
  final String content;
  final String updatedAt;
  final bool pinned;
  final String? imagePath;
  final AppSpace spaceOwner;

  /// Occasions this prayer is assigned to (văn khấn only): a kind such as
  /// 'Giỗ' or 'Rằm' (see [prayerOccasionLabels]), or one event:
  /// 'anniv:<memberId>' for one person's giỗ, 'event:<eventId>'.
  final List<String> occasions;

  const HeritageArticle({
    required this.id,
    required this.title,
    required this.category,
    required this.author,
    this.authorId,
    required this.summary,
    required this.content,
    required this.updatedAt,
    this.pinned = false,
    this.imagePath,
    this.spaceOwner = AppSpace.clan,
    this.occasions = const [],
  });

  HeritageArticle copyWith({
    String? title,
    String? category,
    String? author,
    String? authorId,
    String? summary,
    String? content,
    String? updatedAt,
    bool? pinned,
    String? imagePath,
    bool clearImage = false,
    AppSpace? spaceOwner,
    List<String>? occasions,
  }) =>
      HeritageArticle(
        id: id,
        title: title ?? this.title,
        category: category ?? this.category,
        author: author ?? this.author,
        authorId: authorId ?? this.authorId,
        summary: summary ?? this.summary,
        content: content ?? this.content,
        updatedAt: updatedAt ?? this.updatedAt,
        pinned: pinned ?? this.pinned,
        imagePath: clearImage ? null : (imagePath ?? this.imagePath),
        spaceOwner: spaceOwner ?? this.spaceOwner,
        occasions: occasions ?? this.occasions,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category,
        'occasions': occasions,
        'author': author,
        'authorId': authorId,
        'summary': summary,
        'content': content,
        'updatedAt': updatedAt,
        'pinned': pinned,
        'imagePath': imagePath,
        'spaceOwner': spaceOwner.name,
      };

  factory HeritageArticle.fromJson(Map<String, dynamic> j) => HeritageArticle(
        id: j['id'] as String,
        title: j['title'] as String,
        category: j['category'] as String? ?? 'Gia phong',
        author: j['author'] as String? ?? '',
        authorId: j['authorId'] as String?,
        summary: j['summary'] as String? ?? '',
        content: j['content'] as String? ?? '',
        updatedAt: j['updatedAt'] as String? ?? '',
        pinned: j['pinned'] as bool? ?? false,
        imagePath: j['imagePath'] as String?,
        spaceOwner: _parseSpaceSafe(j['spaceOwner'], AppSpace.clan),
        occasions: [
          for (final o in (j['occasions'] as List? ?? const [])) o.toString()
        ],
      );
}

/// Kinds of occasion a văn khấn can be assigned to. The calendar's
/// markers carry the same keys.
const prayerOccasionLabels = <String, String>{
  'Giỗ': 'Ngày giỗ, tảo mộ',
  'Rằm': 'Rằm, Mùng 1 và lễ trong năm',
  'Tết': 'Tết Nguyên Đán',
  'Giao Thừa': 'Giao thừa',
  'Ông Táo': 'Ông Công Ông Táo',
};
