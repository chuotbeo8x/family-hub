part of '../app_state.dart';

/// One SOS press, kept on the senior's phone so family can review what
/// happened (DEC-029).
class SosLogEntry {
  final String atIso;
  final String summary;
  final bool isTest;
  const SosLogEntry({
    required this.atIso,
    required this.summary,
    this.isTest = false,
  });

  Map<String, dynamic> toJson() =>
      {'atIso': atIso, 'summary': summary, 'isTest': isTest};
  factory SosLogEntry.fromJson(Map<String, dynamic> j) => SosLogEntry(
        atIso: j['atIso'] as String? ?? hubNow().toIso8601String(),
        summary: j['summary'] as String? ?? '',
        isTest: j['isTest'] as bool? ?? false,
      );
}

class LoveMessage {
  final String id;
  final String sender;
  final String recipient;
  final String message;
  final String timestampLabel;

  const LoveMessage({
    required this.id,
    required this.sender,
    required this.recipient,
    required this.message,
    required this.timestampLabel,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'sender': sender,
        'recipient': recipient,
        'message': message,
        'timestampLabel': timestampLabel,
      };

  factory LoveMessage.fromJson(Map<String, dynamic> j) => LoveMessage(
        id: j['id'] as String,
        sender: j['sender'] as String,
        recipient: j['recipient'] as String,
        message: j['message'] as String,
        timestampLabel: j['timestampLabel'] as String,
      );
}

/// Words to show for a saved care tag. The tag itself stays Vietnamese
/// because it is saved and picks the tag colour.
String careTagLabel(String tag, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (tag) {
    'Hỏi thăm' => t.careTagCheckIn, // l10n-ignore: saved tag
    'Thời tiết' => t.careTagWeather, // l10n-ignore: saved tag
    'Sinh nhật' => t.careTagBirthday, // l10n-ignore: saved tag
    'Giỗ chạp' => t.careTagAnniversary, // l10n-ignore: saved tag
    'Ngày lễ' => t.careTagHoliday, // l10n-ignore: saved tag
    'Học tập' => t.careTagStudy, // l10n-ignore: saved tag
    'Sức khoẻ' => t.careTagHealth, // l10n-ignore: saved tag
    'Ở xa' => t.careTagFar, // l10n-ignore: saved tag
    'Gần quê' => t.careTagNearHome, // l10n-ignore: saved tag
    'Đã hỏi thăm' => t.careTagContacted, // l10n-ignore: saved tag
    _ => tag,
  };
}

class CareSuggestion {
  final String id;
  final String personId;
  final String personName;
  final String relation;
  final String phone;
  final String province;
  final String reason;
  final String suggestedMessage;
  final String contextTag;
  final int priorityScore;
  final double? distanceKm;
  final bool contacted;
  final String? lastContactedAt;
  final AppSpace spaceOwner;

  const CareSuggestion({
    required this.id,
    this.personId = '',
    required this.personName,
    this.relation = '',
    required this.phone,
    this.province = '',
    required this.reason,
    required this.suggestedMessage,
    this.contextTag = 'Hỏi thăm', // l10n-ignore: saved tag, shown through careTagLabel
    this.priorityScore = 50,
    this.distanceKm,
    this.contacted = false,
    this.lastContactedAt,
    this.spaceOwner = AppSpace.family,
  });

  CareSuggestion copyWith({
    String? personId,
    String? personName,
    String? relation,
    String? phone,
    String? province,
    String? reason,
    String? suggestedMessage,
    String? contextTag,
    int? priorityScore,
    double? distanceKm,
    bool? contacted,
    String? lastContactedAt,
    AppSpace? spaceOwner,
  }) =>
      CareSuggestion(
        id: id,
        personId: personId ?? this.personId,
        personName: personName ?? this.personName,
        relation: relation ?? this.relation,
        phone: phone ?? this.phone,
        province: province ?? this.province,
        reason: reason ?? this.reason,
        suggestedMessage: suggestedMessage ?? this.suggestedMessage,
        contextTag: contextTag ?? this.contextTag,
        priorityScore: priorityScore ?? this.priorityScore,
        distanceKm: distanceKm ?? this.distanceKm,
        contacted: contacted ?? this.contacted,
        lastContactedAt: lastContactedAt ?? this.lastContactedAt,
        spaceOwner: spaceOwner ?? this.spaceOwner,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'personId': personId,
        'personName': personName,
        'relation': relation,
        'phone': phone,
        'province': province,
        'reason': reason,
        'suggestedMessage': suggestedMessage,
        'contextTag': contextTag,
        'priorityScore': priorityScore,
        'distanceKm': distanceKm,
        'contacted': contacted,
        'lastContactedAt': lastContactedAt,
        'spaceOwner': spaceOwner.name,
      };

  factory CareSuggestion.fromJson(Map<String, dynamic> j) => CareSuggestion(
        id: j['id'] as String,
        personId: j['personId'] as String? ?? '',
        personName: j['personName'] as String,
        relation: j['relation'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        province: j['province'] as String? ?? '',
        reason: j['reason'] as String,
        suggestedMessage: j['suggestedMessage'] as String,
        contextTag: j['contextTag'] as String? ?? 'Hỏi thăm', // l10n-ignore: saved tag
        priorityScore: (j['priorityScore'] as num?)?.toInt() ?? 50,
        distanceKm: (j['distanceKm'] as num?)?.toDouble(),
        contacted: j['contacted'] as bool? ?? false,
        lastContactedAt: j['lastContactedAt'] as String?,
        spaceOwner: parseAppSpace(j['spaceOwner'], AppSpace.family),
      );
}

class MedicineDose {
  final int alarmId;
  final String title;
  final String timeLabel;
  final String dosage;
  final String memberName;

  /// Who this is for, as member ids from the picker (names are a fallback
  /// for items saved before ids were kept).
  final List<String> memberIds;

  /// Seed data only: taken today when the app starts.
  final bool _seedTaken;

  /// Day (yyyy-mm-dd) the dose was last taken: "taken" holds only for
  /// that day, so every morning it starts again.
  final String takenOn;
  final String? takenAtLabel;
  final String takenBy;
  final AppSpace spaceOwner;
  final bool alarmEnabled;
  final String mealTiming; // 'Trước ăn' | 'Sau ăn' | 'Trước khi ngủ' | 'Bất kỳ'
  final List<int> repeatDays; // 1=T2..7=CN, empty = Hằng ngày

  /// Doses of one medicine at several times share a group.
  final String groupId;

  /// dd/mm/yyyy, '' = no limit (a 7-day course ends by itself).
  final String startDate;
  final String endDate;

  /// Pills each time, taken off the count when ticked.
  final double pillsPerDose;

  const MedicineDose({
    required this.alarmId,
    required this.title,
    required this.timeLabel,
    required this.dosage,
    required this.memberName,
    bool taken = false,
    this.takenOn = '',
    this.takenAtLabel,
    this.takenBy = '',
    this.spaceOwner = AppSpace.family,
    this.alarmEnabled = true,
    this.mealTiming = 'Sau ăn',
    this.repeatDays = const [],
    this.memberIds = const [],
    this.groupId = '',
    this.startDate = '',
    this.endDate = '',
    this.pillsPerDose = 1,
  }) : _seedTaken = taken;

  static String dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Taken today (or on [on]).
  bool takenOnDay(DateTime on) => takenOn.isNotEmpty
      ? takenOn == dayKey(on)
      : (_seedTaken && isSameDay(on, hubNow()));

  bool get taken => takenOnDay(hubNow());

  String get groupKey => groupId.isEmpty ? 'a$alarmId' : groupId;

  /// Due on [day]: inside its course and on one of its weekdays.
  bool activeOn(DateTime day) {
    final d = dateOnly(day);
    DateTime? p(String s) {
      final parts = s.split('/');
      if (parts.length != 3) return null;
      final dd = int.tryParse(parts[0]),
          mm = int.tryParse(parts[1]),
          yy = int.tryParse(parts[2]);
      return dd == null || mm == null || yy == null
          ? null
          : DateTime(yy, mm, dd);
    }

    final st = p(startDate), en = p(endDate);
    if (st != null && d.isBefore(st)) return false;
    if (en != null && d.isAfter(en)) return false;
    return repeatDays.isEmpty || repeatDays.contains(d.weekday);
  }

  /// Minutes after midnight of [timeLabel].
  int get minuteOfDay {
    final parts = timeLabel.split(':');
    final h = int.tryParse(parts.first) ?? 8;
    final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return h * 60 + m;
  }

  /// Sáng / Trưa / Chiều / Tối from the time.
  String get partOfDay {
    final m = minuteOfDay;
    if (m < 11 * 60) return appL10n.medPartOfDayMorning;
    if (m < 14 * 60) return appL10n.medPartOfDayNoon;
    if (m < 18 * 60) return appL10n.medPartOfDayAfternoon;
    return appL10n.medPartOfDayEvening;
  }

  String get repeatLabel {
    if (repeatDays.isEmpty || repeatDays.length == 7) {
      return appL10n.commonRepeatDaily;
    }
    final sorted = List<int>.from(repeatDays)..sort();
    return sorted.map((d) => weekdayShortName(d)).join(', ');
  }

  String get scheduleSummary =>
      '$timeLabel • $repeatLabel • ${mealTimingLabel(mealTiming)}';

  /// The day it was taken, seed flag turned into today's date.
  String get _storedTakenOn =>
      takenOn.isNotEmpty ? takenOn : (_seedTaken ? dayKey(hubNow()) : '');

  MedicineDose copyWith({
    String? title,
    String? timeLabel,
    String? dosage,
    String? memberName,
    bool? taken,
    String? takenAtLabel,
    bool clearTakenAt = false,
    String? takenOn,
    String? takenBy,
    AppSpace? spaceOwner,
    bool? alarmEnabled,
    String? mealTiming,
    List<int>? repeatDays,
    List<String>? memberIds,
    String? groupId,
    String? startDate,
    String? endDate,
    double? pillsPerDose,
  }) =>
      MedicineDose(
        memberIds: memberIds ?? this.memberIds,
        groupId: groupId ?? this.groupId,
        startDate: startDate ?? this.startDate,
        endDate: endDate ?? this.endDate,
        pillsPerDose: pillsPerDose ?? this.pillsPerDose,
        takenOn: takenOn ??
            (taken == null ? _storedTakenOn : (taken ? dayKey(hubNow()) : '')),
        takenBy: takenBy ?? this.takenBy,
        alarmId: alarmId,
        title: title ?? this.title,
        timeLabel: timeLabel ?? this.timeLabel,
        dosage: dosage ?? this.dosage,
        memberName: memberName ?? this.memberName,
        takenAtLabel: clearTakenAt ? null : (takenAtLabel ?? this.takenAtLabel),
        spaceOwner: spaceOwner ?? this.spaceOwner,
        alarmEnabled: alarmEnabled ?? this.alarmEnabled,
        mealTiming: mealTiming ?? this.mealTiming,
        repeatDays: repeatDays ?? this.repeatDays,
      );

  Map<String, dynamic> toJson() => {
        'memberIds': memberIds,
        'alarmId': alarmId,
        'title': title,
        'timeLabel': timeLabel,
        'dosage': dosage,
        'memberName': memberName,
        'takenOn': _storedTakenOn,
        'takenAtLabel': takenAtLabel,
        if (takenBy.isNotEmpty) 'takenBy': takenBy,
        if (groupId.isNotEmpty) 'groupId': groupId,
        if (startDate.isNotEmpty) 'startDate': startDate,
        if (endDate.isNotEmpty) 'endDate': endDate,
        if (pillsPerDose != 1) 'pillsPerDose': pillsPerDose,
        'spaceOwner': spaceOwner.name,
        'alarmEnabled': alarmEnabled,
        'mealTiming': mealTiming,
        'repeatDays': repeatDays,
      };

  factory MedicineDose.fromJson(Map<String, dynamic> j) => MedicineDose(
        memberIds: (j['memberIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        alarmId: (j['alarmId'] as num).toInt(),
        title: j['title'] as String,
        timeLabel: j['timeLabel'] as String,
        dosage: j['dosage'] as String,
        memberName: j['memberName'] as String,
        // Older saves kept a bare "taken" flag that never reset: ignored.
        takenOn: j['takenOn'] as String? ?? '',
        takenAtLabel: j['takenAtLabel'] as String?,
        takenBy: j['takenBy'] as String? ?? '',
        groupId: j['groupId'] as String? ?? '',
        startDate: j['startDate'] as String? ?? '',
        endDate: j['endDate'] as String? ?? '',
        pillsPerDose: (j['pillsPerDose'] as num?)?.toDouble() ?? 1,
        spaceOwner: parseAppSpace(j['spaceOwner'], AppSpace.family),
        alarmEnabled: j['alarmEnabled'] as bool? ?? true,
        mealTiming: j['mealTiming'] as String? ?? 'Sau ăn',
        repeatDays: (j['repeatDays'] as List<dynamic>?)
                ?.map((e) => (e as num).toInt())
                .toList() ??
            const [],
      );
}

class VaccineShot {
  final String id;
  final String memberName;

  /// Who this is for, as member ids from the picker (names are a fallback
  /// for items saved before ids were kept).
  final List<String> memberIds;
  final String name;
  final String scheduledDate;
  final String clinicNote;
  final bool completed;
  final AppSpace spaceOwner;

  const VaccineShot({
    required this.id,
    this.memberName = 'Bé Bắp (18T)',
    required this.name,
    required this.scheduledDate,
    this.clinicNote = '',
    this.completed = false,
    this.spaceOwner = AppSpace.family,
    this.memberIds = const [],
  });

  VaccineShot copyWith({
    String? memberName,
    String? name,
    String? scheduledDate,
    String? clinicNote,
    bool? completed,
    AppSpace? spaceOwner,
    List<String>? memberIds,
  }) =>
      VaccineShot(
        memberIds: memberIds ?? this.memberIds,
        id: id,
        memberName: memberName ?? this.memberName,
        name: name ?? this.name,
        scheduledDate: scheduledDate ?? this.scheduledDate,
        clinicNote: clinicNote ?? this.clinicNote,
        completed: completed ?? this.completed,
        spaceOwner: spaceOwner ?? this.spaceOwner,
      );

  Map<String, dynamic> toJson() => {
        'memberIds': memberIds,
        'id': id,
        'memberName': memberName,
        'name': name,
        'scheduledDate': scheduledDate,
        'clinicNote': clinicNote,
        'completed': completed,
        'spaceOwner': spaceOwner.name,
      };

  factory VaccineShot.fromJson(Map<String, dynamic> j) => VaccineShot(
        memberIds: (j['memberIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        id: j['id'] as String,
        memberName: j['memberName'] as String? ?? 'Bé Bắp (18T)',
        name: j['name'] as String,
        scheduledDate: j['scheduledDate'] as String,
        clinicNote: j['clinicNote'] as String? ?? '',
        completed: j['completed'] as bool? ?? false,
        spaceOwner: parseAppSpace(j['spaceOwner'], AppSpace.family),
      );
}

class SeniorContact {
  final String id;
  final String name;
  final String relation;
  final String phone;

  /// Times called from the senior screen (most called first).
  final int callCount;

  const SeniorContact({
    required this.id,
    required this.name,
    required this.relation,
    required this.phone,
    this.callCount = 0,
  });

  SeniorContact copyWith(
          {String? name, String? relation, String? phone, int? callCount}) =>
      SeniorContact(
        id: id,
        name: name ?? this.name,
        relation: relation ?? this.relation,
        phone: phone ?? this.phone,
        callCount: callCount ?? this.callCount,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'relation': relation,
        'phone': phone,
        if (callCount > 0) 'callCount': callCount,
      };

  factory SeniorContact.fromJson(Map<String, dynamic> j) => SeniorContact(
        id: j['id'] as String,
        name: j['name'] as String,
        relation: j['relation'] as String,
        phone: j['phone'] as String,
        callCount: (j['callCount'] as num?)?.toInt() ?? 0,
      );
}
