part of '../app_state.dart';

class CalendarNavIntent {
  final DateTime? focusDate;
  final bool scrollToWeekSummary;
  final AppSpace? spaceFilter;
  final int nonce;

  const CalendarNavIntent({
    this.focusDate,
    this.scrollToWeekSummary = false,
    this.spaceFilter,
    required this.nonce,
  });
}

class CustomCalendarEvent {
  final String id;
  final String title;
  final SolarDate solarDate;
  final String lunarLabel;
  final bool isClanAnniversary;
  final String branch;
  final String note;
  final bool isEditable;
  final AppSpace spaceOwner;

  /// Picked on the lunar calendar (day/month kept as chosen).
  final int? lunarDay;
  final int? lunarMonth;
  final bool lunarLeap;

  /// Comes back every year on the same lunar day (giỗ, mừng thọ…).
  final bool repeatYearlyLunar;

  /// Comes back every year on the same solar day (sinh nhật, ngày cưới).
  final bool repeatYearlySolar;

  /// 'HH:mm' or '' (all day).
  final String startTime;
  final String endTime;
  final String place;

  /// Last day of a multi-day event (null: one day).
  final SolarDate? endDate;

  /// Minutes before the start to remind (null: no reminder). All-day
  /// events count from 08:00.
  final int? remindBefore;

  /// Who takes part (member ids and names).
  final List<String> attendeeIds;
  final List<String> attendeeNames;

  const CustomCalendarEvent({
    required this.id,
    required this.title,
    required this.solarDate,
    required this.lunarLabel,
    this.isClanAnniversary = false,
    this.branch = 'Gia Đình', // l10n-ignore: saved value
    this.note = '',
    this.isEditable = true,
    AppSpace? spaceOwner,
    this.lunarDay,
    this.lunarMonth,
    this.lunarLeap = false,
    this.repeatYearlyLunar = false,
    this.repeatYearlySolar = false,
    this.startTime = '',
    this.endTime = '',
    this.place = '',
    this.endDate,
    this.remindBefore,
    this.attendeeIds = const [],
    this.attendeeNames = const [],
  }) : spaceOwner =
            spaceOwner ?? (isClanAnniversary ? AppSpace.clan : AppSpace.family);

  bool get isLunarYearly =>
      repeatYearlyLunar && lunarDay != null && lunarMonth != null;

  /// "08:00–10:30", "08:00" or '' (cả ngày).
  String get timeLabel => startTime.isEmpty
      ? ''
      : (endTime.isEmpty ? startTime : '$startTime–$endTime');

  /// Whether the event falls on [date] (yearly lunar events every year
  /// from their first year on).
  bool occursOn(SolarDate date) {
    final d = date.toDateTime();
    final start = solarDate.toDateTime();
    if (repeatYearlySolar && !isLunarYearly) {
      if (d.isBefore(start)) return false;
      // 29/02 falls on 28/02 in other years.
      final day = solarDate.month == 2 &&
              solarDate.day == 29 &&
              DateTime(d.year, 3, 0).day == 28
          ? 28
          : solarDate.day;
      return d.month == solarDate.month && d.day == day;
    }
    if (!isLunarYearly) {
      if (endDate != null) {
        final end = endDate!.toDateTime();
        return !d.isBefore(start) && !d.isAfter(end);
      }
      return solarDate == date;
    }
    if (date.toDateTime().isBefore(solarDate.toDateTime())) return false;
    final lunarYear = VietnameseLunarCalendar.solarToLunar(date).year;
    final s = lunarToSolarSafe(LunarDate(
      day: lunarDay!,
      month: lunarMonth!,
      year: lunarYear,
      leap: lunarLeap && lunarYearHasLeapMonth(lunarYear, lunarMonth!),
    ));
    return s == date;
  }

  /// Label for one occurrence: "10/10 âm lịch" for yearly lunar events, in
  /// the app's language.
  String lunarLabelOn(SolarDate date) => isLunarYearly
      ? (lunarLeap
          ? appL10n.calendarLunarYearlyLabelLeap('$lunarDay/$lunarMonth')
          : appL10n.calendarLunarYearlyLabel('$lunarDay/$lunarMonth'))
      : lunarLabel;

  CustomCalendarEvent copyWith({
    String? title,
    SolarDate? solarDate,
    String? lunarLabel,
    bool? isClanAnniversary,
    String? branch,
    String? note,
    AppSpace? spaceOwner,
    int? lunarDay,
    int? lunarMonth,
    bool? lunarLeap,
    bool? repeatYearlyLunar,
    bool clearLunar = false,
    bool? repeatYearlySolar,
    String? startTime,
    String? endTime,
    String? place,
    SolarDate? endDate,
    bool clearEndDate = false,
    int? remindBefore,
    bool clearRemind = false,
    List<String>? attendeeIds,
    List<String>? attendeeNames,
  }) =>
      CustomCalendarEvent(
        repeatYearlySolar: repeatYearlySolar ?? this.repeatYearlySolar,
        startTime: startTime ?? this.startTime,
        endTime: endTime ?? this.endTime,
        place: place ?? this.place,
        endDate: clearEndDate ? null : (endDate ?? this.endDate),
        remindBefore: clearRemind ? null : (remindBefore ?? this.remindBefore),
        attendeeIds: attendeeIds ?? this.attendeeIds,
        attendeeNames: attendeeNames ?? this.attendeeNames,
        id: id,
        title: title ?? this.title,
        solarDate: solarDate ?? this.solarDate,
        lunarLabel: lunarLabel ?? this.lunarLabel,
        isClanAnniversary: isClanAnniversary ?? this.isClanAnniversary,
        branch: branch ?? this.branch,
        note: note ?? this.note,
        isEditable: isEditable,
        spaceOwner: spaceOwner ?? this.spaceOwner,
        lunarDay: clearLunar ? null : (lunarDay ?? this.lunarDay),
        lunarMonth: clearLunar ? null : (lunarMonth ?? this.lunarMonth),
        lunarLeap: clearLunar ? false : (lunarLeap ?? this.lunarLeap),
        repeatYearlyLunar: repeatYearlyLunar ?? this.repeatYearlyLunar,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'day': solarDate.day,
        'month': solarDate.month,
        'year': solarDate.year,
        'lunarLabel': lunarLabel,
        'isClanAnniversary': isClanAnniversary,
        'branch': branch,
        'note': note,
        'spaceOwner': spaceOwner.name,
        if (lunarDay != null) 'lunarDay': lunarDay,
        if (lunarMonth != null) 'lunarMonth': lunarMonth,
        if (lunarLeap) 'lunarLeap': true,
        if (repeatYearlyLunar) 'repeatYearlyLunar': true,
        if (repeatYearlySolar) 'repeatYearlySolar': true,
        if (startTime.isNotEmpty) 'startTime': startTime,
        if (endTime.isNotEmpty) 'endTime': endTime,
        if (place.isNotEmpty) 'place': place,
        if (endDate != null)
          'endDate': '${endDate!.day}/${endDate!.month}/${endDate!.year}',
        if (remindBefore != null) 'remindBefore': remindBefore,
        if (attendeeIds.isNotEmpty) 'attendeeIds': attendeeIds,
        if (attendeeNames.isNotEmpty) 'attendeeNames': attendeeNames,
      };

  factory CustomCalendarEvent.fromJson(Map<String, dynamic> j) {
    final isClan = j['isClanAnniversary'] as bool? ?? false;
    return CustomCalendarEvent(
      id: j['id'] as String,
      title: j['title'] as String,
      solarDate: SolarDate(
        day: (j['day'] as num).toInt(),
        month: (j['month'] as num).toInt(),
        year: (j['year'] as num).toInt(),
      ),
      lunarLabel: j['lunarLabel'] as String,
      isClanAnniversary: isClan,
      branch: j['branch'] as String? ?? 'Gia Đình', // l10n-ignore: saved value
      note: j['note'] as String? ?? '',
      spaceOwner: parseAppSpace(
        j['spaceOwner'],
        isClan ? AppSpace.clan : AppSpace.family,
      ),
      lunarDay: (j['lunarDay'] as num?)?.toInt(),
      lunarMonth: (j['lunarMonth'] as num?)?.toInt(),
      lunarLeap: j['lunarLeap'] as bool? ?? false,
      repeatYearlyLunar: j['repeatYearlyLunar'] as bool? ?? false,
      repeatYearlySolar: j['repeatYearlySolar'] as bool? ?? false,
      startTime: j['startTime'] as String? ?? '',
      endTime: j['endTime'] as String? ?? '',
      place: j['place'] as String? ?? '',
      endDate: () {
        final parts = (j['endDate'] as String? ?? '').split('/');
        if (parts.length != 3) return null;
        return SolarDate(
            day: int.parse(parts[0]),
            month: int.parse(parts[1]),
            year: int.parse(parts[2]));
      }(),
      remindBefore: (j['remindBefore'] as num?)?.toInt(),
      attendeeIds: (j['attendeeIds'] as List<dynamic>? ?? const [])
          .map((e) => '$e')
          .toList(),
      attendeeNames: (j['attendeeNames'] as List<dynamic>? ?? const [])
          .map((e) => '$e')
          .toList(),
    );
  }
}
