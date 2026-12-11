part of '../app_state.dart';

class ExamSchedule {
  final String id;
  final String studentName;

  /// Who this is for, as member ids from the picker (names are a fallback
  /// for items saved before ids were kept).
  final List<String> memberIds;
  final String title;
  final String examDate;
  final String notes;
  final AppSpace spaceOwner;

  /// "07:30" or ''.
  final String time;
  final String subject;

  /// Score or comment once the exam is over ('' = not entered).
  final String result;

  const ExamSchedule({
    required this.id,
    required this.studentName,
    required this.title,
    required this.examDate,
    this.notes = '',
    this.spaceOwner = AppSpace.family,
    this.memberIds = const [],
    this.time = '',
    this.subject = '',
    this.result = '',
  });

  ExamSchedule copyWith({
    String? studentName,
    String? title,
    String? examDate,
    String? notes,
    AppSpace? spaceOwner,
    List<String>? memberIds,
    String? time,
    String? subject,
    String? result,
  }) =>
      ExamSchedule(
        memberIds: memberIds ?? this.memberIds,
        id: id,
        studentName: studentName ?? this.studentName,
        title: title ?? this.title,
        examDate: examDate ?? this.examDate,
        notes: notes ?? this.notes,
        spaceOwner: spaceOwner ?? this.spaceOwner,
        time: time ?? this.time,
        subject: subject ?? this.subject,
        result: result ?? this.result,
      );

  Map<String, dynamic> toJson() => {
        'memberIds': memberIds,
        'id': id,
        'studentName': studentName,
        'title': title,
        'examDate': examDate,
        'notes': notes,
        'spaceOwner': spaceOwner.name,
        'time': time,
        'subject': subject,
        'result': result,
      };

  factory ExamSchedule.fromJson(Map<String, dynamic> j) => ExamSchedule(
        memberIds: (j['memberIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        id: j['id'] as String,
        studentName: j['studentName'] as String? ?? '',
        title: j['title'] as String? ?? '',
        examDate: j['examDate'] as String? ?? '',
        notes: j['notes'] as String? ?? '',
        spaceOwner: _parseSpace(j['spaceOwner'], AppSpace.family),
        time: j['time'] as String? ?? '',
        subject: j['subject'] as String? ?? '',
        result: j['result'] as String? ?? '',
      );
}

class ScholarshipAward {
  final String id;
  final String studentName;

  /// Who this is for, as member ids from the picker (names are a fallback
  /// for items saved before ids were kept).
  final List<String> memberIds;

  /// Details (subject, school…); the kind is in [category].
  final String achievement;
  final String schoolYear;
  final int rewardAmount;

  /// The reward has been handed over.
  final bool claimed;
  final AppSpace spaceOwner;
  final String roundId;
  final String category;
  final String? photoPath;

  /// The clan fund expense written when it was handed over.
  final String fundEntryId;

  const ScholarshipAward({
    required this.id,
    required this.studentName,
    required this.achievement,
    required this.schoolYear,
    required this.rewardAmount,
    this.claimed = true,
    this.spaceOwner = AppSpace.clan,
    this.memberIds = const [],
    this.roundId = '',
    this.category = '',
    this.photoPath,
    this.fundEntryId = '',
  });

  String get title => titleIn();

  String titleIn([AppLocalizations? l10n]) {
    final c = scholarshipCategoryLabel(category, l10n);
    if (c.isEmpty || category == 'khac') return achievement;
    return achievement.isEmpty ? c : '$c · $achievement';
  }

  ScholarshipAward copyWith({
    String? studentName,
    List<String>? memberIds,
    String? achievement,
    int? rewardAmount,
    bool? claimed,
    String? roundId,
    String? schoolYear,
    String? category,
    String? photoPath,
    bool clearPhoto = false,
    String? fundEntryId,
  }) =>
      ScholarshipAward(
        id: id,
        studentName: studentName ?? this.studentName,
        memberIds: memberIds ?? this.memberIds,
        achievement: achievement ?? this.achievement,
        schoolYear: schoolYear ?? this.schoolYear,
        rewardAmount: rewardAmount ?? this.rewardAmount,
        claimed: claimed ?? this.claimed,
        spaceOwner: spaceOwner,
        roundId: roundId ?? this.roundId,
        category: category ?? this.category,
        photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
        fundEntryId: fundEntryId ?? this.fundEntryId,
      );

  Map<String, dynamic> toJson() => {
        'memberIds': memberIds,
        'id': id,
        'studentName': studentName,
        'achievement': achievement,
        'schoolYear': schoolYear,
        'rewardAmount': rewardAmount,
        'claimed': claimed,
        'spaceOwner': spaceOwner.name,
        'roundId': roundId,
        'category': category,
        'photoPath': photoPath,
        'fundEntryId': fundEntryId,
      };

  factory ScholarshipAward.fromJson(Map<String, dynamic> j) => ScholarshipAward(
        memberIds: (j['memberIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        id: j['id'] as String,
        studentName: j['studentName'] as String? ?? '',
        achievement: j['achievement'] as String? ?? '',
        schoolYear: normalizeSchoolYear(j['schoolYear'] as String? ?? ''),
        rewardAmount: (j['rewardAmount'] as num?)?.toInt() ?? 0,
        claimed: j['claimed'] as bool? ?? true,
        spaceOwner: _parseSpace(j['spaceOwner'], AppSpace.clan),
        roundId: j['roundId'] as String? ?? '',
        category: j['category'] as String? ?? '',
        photoPath: j['photoPath'] as String?,
        fundEntryId: j['fundEntryId'] as String? ?? '',
      );
}
