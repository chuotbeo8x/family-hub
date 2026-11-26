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

/// Việc nhà / Việc cần làm (hỗ trợ giao đúng nhiều thành viên theo ID, chu kỳ lặp & cô lập theo không gian).
class HouseholdTask {
  final String id;
  final String title;
  final String assignee;
  final List<String> assigneeIds;
  final String dueDate; // dd/mm/yyyy
  final String recurrence; // 'Một lần' | 'Hằng ngày' | 'Hằng tuần' | 'Hằng tháng'
  final String category; // 'Việc nhà' | 'Cá nhân' | 'Việc họ' | 'Sửa chữa'
  final String note;
  final bool completed;
  final AppSpace spaceOwner;

  const HouseholdTask({
    required this.id,
    required this.title,
    required this.assignee,
    this.assigneeIds = const [],
    required this.dueDate,
    this.recurrence = 'Một lần',
    this.category = 'Việc nhà',
    this.note = '',
    this.completed = false,
    this.spaceOwner = AppSpace.family,
  });

  HouseholdTask copyWith({
    String? title,
    String? assignee,
    List<String>? assigneeIds,
    String? dueDate,
    String? recurrence,
    String? category,
    String? note,
    bool? completed,
    AppSpace? spaceOwner,
  }) =>
      HouseholdTask(
        id: id,
        title: title ?? this.title,
        assignee: assignee ?? this.assignee,
        assigneeIds: assigneeIds ?? List<String>.from(this.assigneeIds),
        dueDate: dueDate ?? this.dueDate,
        recurrence: recurrence ?? this.recurrence,
        category: category ?? this.category,
        note: note ?? this.note,
        completed: completed ?? this.completed,
        spaceOwner: spaceOwner ?? this.spaceOwner,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'assignee': assignee,
        'assigneeIds': assigneeIds,
        'dueDate': dueDate,
        'recurrence': recurrence,
        'category': category,
        'note': note,
        'completed': completed,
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
        recurrence: j['recurrence'] as String? ?? 'Một lần',
        category: j['category'] as String? ?? 'Việc nhà',
        note: j['note'] as String? ?? '',
        completed: j['completed'] as bool? ?? false,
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
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category,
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
      );
}
