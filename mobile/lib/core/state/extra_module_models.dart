import '../l10n/app_locale.dart';
import '../utils/lunar_calendar.dart';
import 'settings_models.dart';
import '../utils/hub_clock.dart';
import '../utils/date_format.dart';

/// One "done" tick of a task: who and when (shared chores).
class TaskDone {
  final String byId;
  final String byName;
  final String atIso;
  const TaskDone({required this.byId, required this.byName, required this.atIso});

  Map<String, dynamic> toJson() => {'byId': byId, 'byName': byName, 'atIso': atIso};
  factory TaskDone.fromJson(Map<String, dynamic> j) => TaskDone(
        byId: j['byId'] as String? ?? '',
        byName: j['byName'] as String? ?? '',
        atIso: j['atIso'] as String? ?? '',
      );
}

/// Same day of month in [year]/[month], kept inside short months
/// (31 → 30 in April, 28/29 in February).
DateTime clampedMonthDay(int year, int month, int day) {
  final last = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, day > last ? last : day);
}

enum TaskGroup { overdue, today, upcoming, noDue, done }

extension TaskGroupX on TaskGroup {
  String get label => labelIn();

  String labelIn([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    return switch (this) {
      TaskGroup.overdue => t.commonOverdue,
      TaskGroup.today => t.commonToday,
      TaskGroup.upcoming => t.taskGroupUpcoming,
      TaskGroup.noDue => t.commonNoDue,
      TaskGroup.done => t.taskGroupDone,
    };
  }
}

/// Task categories offered in a space.
List<String> taskCategoriesFor(AppSpace space) => switch (space) {
      AppSpace.personal => const ['Cá nhân', 'Công việc', 'Sửa chữa'], // l10n-ignore: saved value
      AppSpace.family => const ['Việc nhà', 'Con cái', 'Sửa chữa', 'Mua sắm'], // l10n-ignore: saved value
      AppSpace.clan => const ['Việc họ', 'Lễ nghi', 'Từ đường'], // l10n-ignore: saved value
    };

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

  /// Minutes before [dueTime] to remind (null: no reminder).
  final int? remindBefore;

  /// Who ticked it done and when, newest first (kept short).
  final List<TaskDone> history;

  /// Who created / assigned it.
  final String createdById;
  final String createdByName;

  const HouseholdTask({
    required this.id,
    required this.title,
    required this.assignee,
    this.assigneeIds = const [],
    required this.dueDate,
    this.dueTime,
    this.recurrence = 'Một lần', // l10n-ignore: saved value
    this.repeatWeekdays = const [],
    this.lunarDays = const [],
    this.repeatIntervalHours,
    this.activeStartHour = 7,
    this.activeEndHour = 21,
    this.category = 'Việc nhà', // l10n-ignore: saved value
    this.note = '',
    this.completed = false,
    this.lastCompletedAt,
    this.spaceOwner = AppSpace.family,
    this.remindBefore,
    this.history = const [],
    this.createdById = '',
    this.createdByName = '',
  });

  /// A one-time task may have no due date ("khi nào rảnh").
  bool get hasDue => dueDate.trim().isNotEmpty;

  /// One-time task still not done whose day has passed, or whose due time
  /// today has passed (a task with no time is late from the next day).
  bool isOverdueAt(DateTime now, DateTime? parsedDue) {
    if (recurrence != 'Một lần' || parsedDue == null || completed) return false; // l10n-ignore: saved value
    final day = dateOnly(parsedDue);
    if (day.isBefore(dateOnly(now))) return true;
    if (!isSameDay(day, now)) return false;
    final time = parseHhMm(dueTime);
    if (time == null) return false;
    return now.isAfter(
        DateTime(day.year, day.month, day.day, time.hour, time.minute));
  }

  /// Whether this task may be marked completed at [now] (or for a specific
  /// calendar occurrence [onDate]). Future / not-yet-due tasks are locked
  /// until their due day; overdue, no-due, and already-completed tasks remain
  /// toggleable (except future calendar dates or non-today recurring dates).
  bool canToggleCompletedAt(
    DateTime now,
    DateTime? parsedDue, {
    DateTime? onDate,
  }) {
    final today = dateOnly(now);
    if (onDate != null) {
      final occDay = dateOnly(onDate);
      if (occDay.isAfter(today)) return false;
      if (recurrence != 'Một lần' && !isSameDay(occDay, today)) { // l10n-ignore: saved value
        return false;
      }
    }
    if (isCompletedAt(now)) return true;
    if (recurrence == 'Một lần') { // l10n-ignore: saved value
      return parsedDue == null || !dateOnly(parsedDue).isAfter(today);
    }
    if ((recurrence == 'Hằng tháng' || recurrence == 'Hằng tuần') && // l10n-ignore: saved value
        parsedDue != null &&
        dateOnly(parsedDue).isAfter(today)) {
      return false;
    }
    return occursOnDate(today, parsedDue);
  }

  /// Next day (from [from], inclusive) the task comes up, within ~2 months.
  DateTime? nextOccurrence(DateTime from, DateTime? parsedDue) {
    final start = dateOnly(from);
    if (recurrence == 'Một lần') return parsedDue; // l10n-ignore: saved value
    var scanStart = start;
    if ((recurrence == 'Hằng tháng' || recurrence == 'Hằng tuần') && // l10n-ignore: saved value
        parsedDue != null &&
        dateOnly(parsedDue).isAfter(start)) {
      scanStart = dateOnly(parsedDue);
    }
    for (var i = 0; i <= 62; i++) {
      final d = DateTime(scanStart.year, scanStart.month, scanStart.day + i);
      if (occursOnDate(d, parsedDue)) return d;
    }
    return null;
  }

  /// Where the task sits in the list on [now].
  TaskGroup groupAt(DateTime now, DateTime? parsedDue) {
    if (isCompletedAt(now)) return TaskGroup.done;
    if (isOverdueAt(now, parsedDue)) return TaskGroup.overdue;
    if (recurrence == 'Một lần' && parsedDue == null) return TaskGroup.noDue; // l10n-ignore: saved value
    if (occursOnDate(now, parsedDue)) return TaskGroup.today;
    return TaskGroup.upcoming;
  }

  static String weekdayShortLabel(int weekday) => weekdayShortName(weekday);

  /// Human-friendly recurrence & time badge (e.g. "T2, T4, T6 • 18:30", "Mỗi 2 giờ (07h–21h)").
  String get scheduleSummary {
    final timeSuffix =
        (dueTime != null && dueTime!.trim().isNotEmpty) ? ' • $dueTime' : '';
    if (recurrence == 'Theo giờ') { // l10n-ignore: saved value
      final h = repeatIntervalHours ?? 2;
      final start = activeStartHour.toString().padLeft(2, '0');
      final end = activeEndHour.toString().padLeft(2, '0');
      return appL10n.taskEveryHours(h, start, end);
    }
    if (recurrence == 'Theo ngày âm') { // l10n-ignore: saved value
      final days = (lunarDays.isEmpty ? const [1, 15] : lunarDays).toList()
        ..sort();
      final label = days
          .map((d) => d == 1
              ? appL10n.notebookLunarFirst
              : (d == 15 ? appL10n.notebookLunarFull : '$d'))
          .join(', ');
      return '${appL10n.taskLunarDays(label)}$timeSuffix';
    }
    if (recurrence == 'Theo thứ' && repeatWeekdays.isNotEmpty) { // l10n-ignore: saved value
      final sorted = List<int>.from(repeatWeekdays)..sort();
      final daysLabel = sorted.map(weekdayShortLabel).join(', ');
      return '$daysLabel$timeSuffix';
    }
    return '$recurrence$timeSuffix';
  }

  /// Checks whether this task occurs on [date] given its recurrence rule.
  bool occursOnDate(DateTime date, DateTime? parsedDueDate) {
    if (recurrence == 'Hằng ngày' || recurrence == 'Theo giờ') return true; // l10n-ignore: saved value
    if (recurrence == 'Theo ngày âm') { // l10n-ignore: saved value
      final l = VietnameseLunarCalendar.solarToLunar(SolarDate.fromDateTime(date));
      final days = lunarDays.isEmpty ? const [1, 15] : lunarDays;
      // Day 30 in a 29-day month falls on the 29th.
      if (days.contains(l.day)) return true;
      if (days.contains(30) && l.day == 29) {
        final next = VietnameseLunarCalendar.solarToLunar(
            SolarDate.fromDateTime(DateTime(date.year, date.month, date.day + 1)));
        return next.day == 1;
      }
      return false;
    }
    if (recurrence == 'Theo thứ') { // l10n-ignore: saved value
      if (repeatWeekdays.isNotEmpty) {
        return repeatWeekdays.contains(date.weekday);
      }
      if (parsedDueDate == null ||
          dateOnly(date).isBefore(dateOnly(parsedDueDate))) {
        return false;
      }
      return parsedDueDate.weekday == date.weekday;
    }
    if (parsedDueDate == null) return false;
    if (recurrence == 'Hằng tuần') { // l10n-ignore: saved value
      if (dateOnly(date).isBefore(dateOnly(parsedDueDate))) return false;
      return parsedDueDate.weekday == date.weekday;
    }
    if (recurrence == 'Hằng tháng') { // l10n-ignore: saved value
      if (dateOnly(date).isBefore(dateOnly(parsedDueDate))) return false;
      return clampedMonthDay(date.year, date.month, parsedDueDate.day).day == date.day;
    }
    return isSameDay(parsedDueDate, date);
  }

  /// Returns true if the task is completed for the CURRENT period (auto-resets on new day / next hourly slot).
  bool isCompletedAt([DateTime? reference]) {
    if (!completed) return false;
    if (recurrence == 'Một lần') return true; // l10n-ignore: saved value
    final last =
        lastCompletedAt != null ? DateTime.tryParse(lastCompletedAt!) : null;
    if (last == null) return completed;
    final now = reference ?? hubNow();
    if (recurrence == 'Theo giờ') { // l10n-ignore: saved value
      final hrs = repeatIntervalHours ?? 2;
      final diff = now.difference(last).inMinutes;
      return isSameDay(last, now) && diff >= 0 && diff < hrs * 60;
    }
    return isSameDay(last, now);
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
    int? remindBefore,
    bool clearRemind = false,
    List<TaskDone>? history,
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
        remindBefore: clearRemind ? null : (remindBefore ?? this.remindBefore),
        history: history ?? this.history,
        createdById: createdById,
        createdByName: createdByName,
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
        if (remindBefore != null) 'remindBefore': remindBefore,
        if (history.isNotEmpty) 'history': history.map((h) => h.toJson()).toList(),
        if (createdById.isNotEmpty) 'createdById': createdById,
        if (createdByName.isNotEmpty) 'createdByName': createdByName,
      };

  factory HouseholdTask.fromJson(Map<String, dynamic> j) => HouseholdTask(
        id: j['id'] as String,
        title: j['title'] as String,
        assignee: j['assignee'] as String? ?? 'Chưa giao', // l10n-ignore: saved value
        assigneeIds: (j['assigneeIds'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        dueDate: j['dueDate'] as String? ?? '',
        dueTime: j['dueTime'] as String?,
        recurrence: j['recurrence'] as String? ?? 'Một lần', // l10n-ignore: saved value
        repeatWeekdays: (j['repeatWeekdays'] as List<dynamic>? ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        lunarDays: (j['lunarDays'] as List<dynamic>? ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        repeatIntervalHours: (j['repeatIntervalHours'] as num?)?.toInt(),
        activeStartHour: (j['activeStartHour'] as num?)?.toInt() ?? 7,
        activeEndHour: (j['activeEndHour'] as num?)?.toInt() ?? 21,
        category: j['category'] as String? ?? 'Việc nhà', // l10n-ignore: saved value
        note: j['note'] as String? ?? '',
        completed: j['completed'] as bool? ?? false,
        lastCompletedAt: j['lastCompletedAt'] as String?,
        spaceOwner: parseAppSpace(j['spaceOwner'], AppSpace.family),
        remindBefore: (j['remindBefore'] as num?)?.toInt(),
        history: (j['history'] as List<dynamic>? ?? const [])
            .map((e) => TaskDone.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        createdById: j['createdById'] as String? ?? '',
        createdByName: j['createdByName'] as String? ?? '',
      );
}

/// Một đầu việc con bên trong Kế hoạch.
class PlanStep {
  final String id;
  final String title;
  final String assignee;
  final String? assigneeId;
  final bool done;
  final String dueDate; // dd/mm/yyyy or ''
  final String note;

  const PlanStep({
    required this.id,
    required this.title,
    this.assignee = '',
    this.assigneeId,
    this.done = false,
    this.dueDate = '',
    this.note = '',
  });

  PlanStep copyWith({
    String? title,
    String? assignee,
    String? assigneeId,
    bool clearAssignee = false,
    bool? done,
    String? dueDate,
    String? note,
  }) =>
      PlanStep(
        id: id,
        title: title ?? this.title,
        assignee: clearAssignee ? '' : (assignee ?? this.assignee),
        assigneeId: clearAssignee ? null : (assigneeId ?? this.assigneeId),
        done: done ?? this.done,
        dueDate: dueDate ?? this.dueDate,
        note: note ?? this.note,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'assignee': assignee,
        'assigneeId': assigneeId,
        'done': done,
        if (dueDate.isNotEmpty) 'dueDate': dueDate,
        if (note.isNotEmpty) 'note': note,
      };

  factory PlanStep.fromJson(Map<String, dynamic> j) => PlanStep(
        id: j['id'] as String,
        title: j['title'] as String,
        assignee: j['assignee'] as String? ?? '',
        assigneeId: j['assigneeId'] as String?,
        done: j['done'] as bool? ?? false,
        dueDate: j['dueDate'] as String? ?? '',
        note: j['note'] as String? ?? '',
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

  /// Marked finished by hand ("Đã xong").
  final bool closed;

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
    this.closed = false,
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
    bool? closed,
    bool clearLeader = false,
  }) =>
      FamilyPlan(
        id: id,
        title: title ?? this.title,
        startDate: startDate ?? this.startDate,
        endDate: endDate ?? this.endDate,
        leader: leader ?? this.leader,
        leaderId: clearLeader ? null : (leaderId ?? this.leaderId),
        budgetVnd: budgetVnd ?? this.budgetVnd,
        spentVnd: spentVnd ?? this.spentVnd,
        note: note ?? this.note,
        steps: steps ?? List<PlanStep>.from(this.steps),
        spaceOwner: spaceOwner ?? this.spaceOwner,
        closed: closed ?? this.closed,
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
        if (closed) 'closed': true,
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
        spaceOwner: parseAppSpace(j['spaceOwner'], AppSpace.family),
        closed: j['closed'] as bool? ?? false,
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
  /// First photo (older saves had only this one).
  final String? imagePath;

  /// All photos, in order (scanned pages of an old book, several pictures).
  final List<String> imagePaths;
  final AppSpace spaceOwner;

  /// Photos to show: [imagePaths], or the single old [imagePath].
  List<String> get photos =>
      imagePaths.isNotEmpty ? imagePaths : [if (imagePath != null) imagePath!];

  /// Occasions this prayer is assigned to (văn khấn only): a kind such as
  /// 'Giỗ' or 'Rằm' (see [prayerOccasionLabels]), or one event:
  /// 'anniv:<memberId>' for one person's giỗ, 'event:<eventId>'.
  final List<String> occasions;

  /// Who last changed the article (shown under the author).
  final String editedBy;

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
    this.imagePaths = const [],
    this.spaceOwner = AppSpace.clan,
    this.occasions = const [],
    this.editedBy = '',
  });

  HeritageArticle copyWith({
    String? title,
    String? category,
    String? author,
    String? authorId,
    bool clearAuthorId = false,
    String? summary,
    String? content,
    String? updatedAt,
    bool? pinned,
    String? imagePath,
    bool clearImage = false,
    List<String>? imagePaths,
    AppSpace? spaceOwner,
    List<String>? occasions,
    String? editedBy,
  }) =>
      HeritageArticle(
        editedBy: editedBy ?? this.editedBy,
        id: id,
        title: title ?? this.title,
        category: category ?? this.category,
        author: author ?? this.author,
        authorId: clearAuthorId ? null : (authorId ?? this.authorId),
        summary: summary ?? this.summary,
        content: content ?? this.content,
        updatedAt: updatedAt ?? this.updatedAt,
        pinned: pinned ?? this.pinned,
        imagePath: clearImage ? null : (imagePath ?? this.imagePath),
        imagePaths: clearImage ? const [] : (imagePaths ?? this.imagePaths),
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
        if (imagePaths.isNotEmpty) 'imagePaths': imagePaths,
        'spaceOwner': spaceOwner.name,
        if (editedBy.isNotEmpty) 'editedBy': editedBy,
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
        imagePaths: [
          for (final p in (j['imagePaths'] as List? ?? const [])) p.toString()
        ],
        spaceOwner: parseAppSpace(j['spaceOwner'], AppSpace.clan),
        occasions: [
          for (final o in (j['occasions'] as List? ?? const [])) o.toString()
        ],
        editedBy: j['editedBy'] as String? ?? '',
      );
}

/// Kinds of occasion a văn khấn can be assigned to. The calendar's
/// markers carry the same keys.
/// Keys are saved; labels follow the app language.
Map<String, String> get prayerOccasionLabels => {
      'Giỗ': appL10n.prayerOccasionAnniversary, // l10n-ignore: saved value
      'Rằm': appL10n.prayerOccasionFullMoon, // l10n-ignore: saved value
      'Tết': appL10n.prayerOccasionTet, // l10n-ignore: saved value
      'Giao Thừa': appL10n.prayerOccasionNewYearEve, // l10n-ignore: saved value
      'Ông Táo': appL10n.prayerOccasionKitchenGods, // l10n-ignore: saved value
    };

/// Các kiểu lặp của việc nhà, lưu bằng chữ tiếng Việt nên giữ nguyên.
const kTaskRecurrences = [
  'Một lần', // l10n-ignore: saved value
  'Hằng ngày', // l10n-ignore: saved value
  'Theo thứ', // l10n-ignore: saved value
  'Hằng tháng', // l10n-ignore: saved value
  'Theo ngày âm', // l10n-ignore: saved value
  'Theo giờ', // l10n-ignore: saved value
];

/// Chữ hiển thị cho kiểu lặp đã lưu của việc nhà; giá trị lạ trả về nguyên văn.
String taskRecurrenceLabel(String value, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (value) {
    'Một lần' => t.commonRepeatOnce, // l10n-ignore: saved value
    'Hằng ngày' => t.commonRepeatDaily, // l10n-ignore: saved value
    'Theo thứ' || 'Hằng tuần' => t.commonRepeatByWeekday, // l10n-ignore: saved value
    'Hằng tháng' => t.commonRepeatMonthly, // l10n-ignore: saved value
    'Theo ngày âm' => t.commonRepeatLunar, // l10n-ignore: saved value
    'Theo giờ' => t.commonRepeatHourly, // l10n-ignore: saved value
    _ => value,
  };
}

/// Family ways categories, saved in Vietnamese. Show them with
/// [heritageCategoryLabel]; an unknown value is shown as saved.
const kHeritageCategories = ['Văn cúng', 'Gia phong', 'Kinh nghiệm', 'Ký ức']; // l10n-ignore: saved value

String heritageCategoryLabel(String value, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (value) {
    'Văn cúng' => t.heritageCatPrayer, // l10n-ignore: saved value
    'Gia phong' => t.heritageCatFamilyRules, // l10n-ignore: saved value
    'Kinh nghiệm' => t.heritageCatKnowHow, // l10n-ignore: saved value
    'Ký ức' => t.heritageCatMemories, // l10n-ignore: saved value
    _ => value,
  };
}
