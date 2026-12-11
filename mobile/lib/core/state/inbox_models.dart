import '../l10n/app_locale.dart';
import 'settings_models.dart';

/// Priority tiers for Family Hub Notifications & Action Inbox.
enum NotificationPriority {
  p0Emergency, // SOS 115, Break-Glass 48h (always bypasses Quiet Hours)
  p1Action,    // Overdue medicine, Pending Claim Approval, Overdue Bill
  p2Reminder,  // Upcoming Death Anniversary, Bills/Vehicle, Recurring Tasks
  p3Social,    // Love Messages, Heritage Articles, Scholarship, RSVP replies
}

extension NotificationPriorityX on NotificationPriority {
  int get sortWeight => index;

  String get label {
    switch (this) {
      case NotificationPriority.p0Emergency:
        return 'Khẩn cấp';
      case NotificationPriority.p1Action:
        return 'Cần xử lý';
      case NotificationPriority.p2Reminder:
        return 'Nhắc lịch';
      case NotificationPriority.p3Social:
        return 'Gắn kết';
    }
  }
}

enum NotificationCategory {
  medicine,
  anniversary,
  finance,
  task,
  care,
  approval,
  security,
  message,
}

extension NotificationCategoryX on NotificationCategory {
  String get label {
    switch (this) {
      case NotificationCategory.medicine:
        return 'Y tế & Thuốc';
      case NotificationCategory.anniversary:
        return 'Lịch & Giỗ chạp';
      case NotificationCategory.finance:
        return 'Tài chính';
      case NotificationCategory.task:
        return 'Việc nhà & Kế hoạch';
      case NotificationCategory.care:
        return 'Nhịp cầu yêu thương';
      case NotificationCategory.approval:
        return 'Duyệt & Thành viên';
      case NotificationCategory.security:
        return 'An toàn & Két giấy tờ';
      case NotificationCategory.message:
        return 'Tin nhắn & Hộp thư';
    }
  }
}

enum NotificationActionType {
  none,
  markMedicineTaken,
  markBillPaid,
  approveClaim,
  openRsvp,
  callPerson,
  cancelBreakGlass,
  openMessages,
  completeTask,
}

/// Checks whether [now] falls inside a Quiet Hours window (supports overnight spans like 22:00 -> 06:30).
bool isWithinQuietHours(DateTime now, String startHhMm, String endHhMm) {
  int parseMinutes(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return 0;
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    return h * 60 + m;
  }

  final current = now.hour * 60 + now.minute;
  final start = parseMinutes(startHhMm);
  final end = parseMinutes(endHhMm);
  if (start == end) return false;
  if (start > end) {
    return current >= start || current < end;
  }
  return current >= start && current < end;
}

/// Unified actionable notification record surfaced in the AppBar Bell Center.
class HubNotification {
  final String id;
  final AppSpace space;
  final NotificationPriority priority;
  final NotificationCategory category;
  final String title;
  final String body;
  final String createdAtIso;
  final String timeLabel;
  final bool isRead;
  final NotificationActionType actionType;
  final String? actionTargetId;
  final String? actionLabel;
  final String? secondaryPayload; // e.g., phone number for callPerson

  const HubNotification({
    required this.id,
    required this.space,
    required this.priority,
    required this.category,
    required this.title,
    required this.body,
    required this.createdAtIso,
    required this.timeLabel,
    this.isRead = false,
    this.actionType = NotificationActionType.none,
    this.actionTargetId,
    this.actionLabel,
    this.secondaryPayload,
  });

  HubNotification copyWith({
    bool? isRead,
    String? body,
  }) =>
      HubNotification(
        id: id,
        space: space,
        priority: priority,
        category: category,
        title: title,
        body: body ?? this.body,
        createdAtIso: createdAtIso,
        timeLabel: timeLabel,
        isRead: isRead ?? this.isRead,
        actionType: actionType,
        actionTargetId: actionTargetId,
        actionLabel: actionLabel,
        secondaryPayload: secondaryPayload,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'space': space.name,
        'priority': priority.name,
        'category': category.name,
        'title': title,
        'body': body,
        'createdAtIso': createdAtIso,
        'timeLabel': timeLabel,
        'isRead': isRead,
        'actionType': actionType.name,
        'actionTargetId': actionTargetId,
        'actionLabel': actionLabel,
        'secondaryPayload': secondaryPayload,
      };

  factory HubNotification.fromJson(Map<String, dynamic> j) => HubNotification(
        id: j['id'] as String,
        space: AppSpace.values.firstWhere(
          (s) => s.name == j['space'],
          orElse: () => AppSpace.family,
        ),
        priority: NotificationPriority.values.firstWhere(
          (p) => p.name == j['priority'],
          orElse: () => NotificationPriority.p2Reminder,
        ),
        category: NotificationCategory.values.firstWhere(
          (c) => c.name == j['category'],
          orElse: () => NotificationCategory.message,
        ),
        title: j['title'] as String? ?? '',
        body: j['body'] as String? ?? '',
        createdAtIso: j['createdAtIso'] as String? ?? '',
        timeLabel: j['timeLabel'] as String? ?? 'Vừa xong',
        isRead: j['isRead'] as bool? ?? false,
        actionType: NotificationActionType.values.firstWhere(
          (a) => a.name == j['actionType'],
          orElse: () => NotificationActionType.none,
        ),
        actionTargetId: j['actionTargetId'] as String?,
        actionLabel: j['actionLabel'] as String?,
        secondaryPayload: j['secondaryPayload'] as String?,
      );
}

/// 3 structured communication channels (avoiding chaotic Zalo-style spam).
enum MessageChannelType {
  familyChat,    // Tổ ấm: nhắn nhanh + Smart Expense/Task Action Chips
  clanBroadcast, // Dòng họ: Thông báo chính thức của Trưởng họ + Xác nhận đã xem + RSVP
  seniorMailbox, // Ông/Bà: Hộp thư 2 chiều chữ lớn + nút phản hồi 1 chạm
  direct, // Nhắn riêng giữa hai người (participantIds)
}

extension MessageChannelTypeX on MessageChannelType {
  String get shortLabel {
    switch (this) {
      case MessageChannelType.familyChat:
        return 'Gia đình';
      case MessageChannelType.clanBroadcast:
        return 'Bảng tin Họ';
      case MessageChannelType.seniorMailbox:
        return 'Thư Ông/Bà';
      case MessageChannelType.direct:
        return 'Nhắn riêng';
    }
  }

  String get description {
    switch (this) {
      case MessageChannelType.familyChat:
        return 'Trao đổi trong tổ ấm • Gợi ý ghi Thu Chi & Việc nhà 1 chạm';
      case MessageChannelType.clanBroadcast:
        return 'Thông báo chính thức từ ban quản trị dòng họ';
      case MessageChannelType.seniorMailbox:
        return 'Lời chúc & hỏi thăm 2 chiều hiển thị chữ lớn trên máy Ông/Bà';
      case MessageChannelType.direct:
        return 'Tin nhắn riêng giữa hai người';
    }
  }

  AppSpace get space =>
      this == MessageChannelType.clanBroadcast ? AppSpace.clan : AppSpace.family;
}

/// Structured message supporting pins, replies, read receipts, reactions, and smart action chips.
class FamilyMessage {
  final String id;
  final MessageChannelType channel;
  final String senderPersonId;
  final String senderName;
  final String recipientName;
  final String content;
  final String createdAtIso;
  final String timeLabel;
  final bool isPinned;
  final List<String> readByPersonIds;
  final Map<String, List<String>> reactions; // emoji -> list of personIds
  final String? replyToMessageId;
  final String? replyPreviewText;
  final String? linkedEventId;
  final double? detectedExpenseAmount;
  final String? detectedExpenseTitle;
  final bool convertedToExpense;
  final bool convertedToTask;

  /// First message of the thread this one replies in; null for a thread root.
  final String? threadRootId;

  /// The two people of a [MessageChannelType.direct] conversation.
  final List<String> participantIds;

  const FamilyMessage({
    required this.id,
    required this.channel,
    required this.senderPersonId,
    required this.senderName,
    this.recipientName = 'Cả nhà',
    required this.content,
    required this.createdAtIso,
    required this.timeLabel,
    this.isPinned = false,
    this.readByPersonIds = const [],
    this.reactions = const {},
    this.replyToMessageId,
    this.replyPreviewText,
    this.linkedEventId,
    this.detectedExpenseAmount,
    this.detectedExpenseTitle,
    this.convertedToExpense = false,
    this.convertedToTask = false,
    this.threadRootId,
    this.participantIds = const [],
  });

  bool get isThreadReply => threadRootId != null;

  /// Conversation this message belongs to: the channel name, or
  /// `dm:<personA>|<personB>` (sorted ids) for a direct conversation.
  String get conversationKey => channel == MessageChannelType.direct
      ? directConversationKey(participantIds.first, participantIds.last)
      : channel.name;

  bool isReadBy(String personId) =>
      senderPersonId == personId || readByPersonIds.contains(personId);

  FamilyMessage copyWith({
    bool? isPinned,
    List<String>? readByPersonIds,
    Map<String, List<String>>? reactions,
    bool? convertedToExpense,
    bool? convertedToTask,
    String? threadRootId,
  }) =>
      FamilyMessage(
        id: id,
        channel: channel,
        senderPersonId: senderPersonId,
        senderName: senderName,
        recipientName: recipientName,
        content: content,
        createdAtIso: createdAtIso,
        timeLabel: timeLabel,
        isPinned: isPinned ?? this.isPinned,
        readByPersonIds: readByPersonIds ?? this.readByPersonIds,
        reactions: reactions ?? this.reactions,
        replyToMessageId: replyToMessageId,
        replyPreviewText: replyPreviewText,
        linkedEventId: linkedEventId,
        detectedExpenseAmount: detectedExpenseAmount,
        detectedExpenseTitle: detectedExpenseTitle,
        convertedToExpense: convertedToExpense ?? this.convertedToExpense,
        convertedToTask: convertedToTask ?? this.convertedToTask,
        threadRootId: threadRootId ?? this.threadRootId,
        participantIds: participantIds,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'channel': channel.name,
        'senderPersonId': senderPersonId,
        'senderName': senderName,
        'recipientName': recipientName,
        'content': content,
        'createdAtIso': createdAtIso,
        'timeLabel': timeLabel,
        'isPinned': isPinned,
        'readByPersonIds': readByPersonIds,
        'reactions': reactions,
        'replyToMessageId': replyToMessageId,
        'replyPreviewText': replyPreviewText,
        'linkedEventId': linkedEventId,
        'detectedExpenseAmount': detectedExpenseAmount,
        'detectedExpenseTitle': detectedExpenseTitle,
        'convertedToExpense': convertedToExpense,
        'convertedToTask': convertedToTask,
        if (threadRootId != null) 'threadRootId': threadRootId,
        if (participantIds.isNotEmpty) 'participantIds': participantIds,
      };

  factory FamilyMessage.fromJson(Map<String, dynamic> j) {
    final rawReactions = j['reactions'] as Map<String, dynamic>?;
    final parsedReactions = <String, List<String>>{};
    if (rawReactions != null) {
      for (final entry in rawReactions.entries) {
        parsedReactions[entry.key] = (entry.value as List<dynamic>)
            .map((e) => e.toString())
            .toList();
      }
    }
    return FamilyMessage(
      id: j['id'] as String,
      channel: MessageChannelType.values.firstWhere(
        (c) => c.name == j['channel'],
        orElse: () => MessageChannelType.familyChat,
      ),
      senderPersonId: j['senderPersonId'] as String? ?? '',
      senderName: j['senderName'] as String? ?? '',
      recipientName: j['recipientName'] as String? ?? 'Cả nhà',
      content: j['content'] as String? ?? '',
      createdAtIso: j['createdAtIso'] as String? ?? '',
      timeLabel: j['timeLabel'] as String? ?? 'Vừa xong',
      isPinned: j['isPinned'] as bool? ?? false,
      readByPersonIds: (j['readByPersonIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      reactions: parsedReactions,
      replyToMessageId: j['replyToMessageId'] as String?,
      replyPreviewText: j['replyPreviewText'] as String?,
      linkedEventId: j['linkedEventId'] as String?,
      detectedExpenseAmount: (j['detectedExpenseAmount'] as num?)?.toDouble(),
      detectedExpenseTitle: j['detectedExpenseTitle'] as String?,
      convertedToExpense: j['convertedToExpense'] as bool? ?? false,
      convertedToTask: j['convertedToTask'] as bool? ?? false,
      threadRootId: j['threadRootId'] as String?,
      participantIds: (j['participantIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

/// Stable key of the direct conversation between two people.
String directConversationKey(String a, String b) {
  final ids = [a, b]..sort();
  return 'dm:${ids.join('|')}';
}

/// One row of the conversation list: a family channel or a direct chat.
class MessageConversation {
  final String key;
  final MessageChannelType channel;
  final String title;

  /// The other person of a direct conversation.
  final String? peerPersonId;
  final FamilyMessage? lastMessage;
  final int unreadCount;

  const MessageConversation({
    required this.key,
    required this.channel,
    required this.title,
    this.peerPersonId,
    this.lastMessage,
    this.unreadCount = 0,
  });

  bool get isDirect => channel == MessageChannelType.direct;
}

enum RsvpStatus {
  going,
  maybe,
  declined,
}

extension RsvpStatusX on RsvpStatus {
  /// Answer in the default language, for stored data and code with no
  /// `context`. Screens use [labelIn] with `context.l10n`.
  String get label => labelIn();

  String labelIn([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    return switch (this) {
      RsvpStatus.going => t.rsvpGoing,
      RsvpStatus.maybe => t.invitationMaybe,
      RsvpStatus.declined => t.rsvpDeclined,
    };
  }
}

/// Attendance & banquet table-count response for Clan Anniversaries & Family Gatherings.
class EventRsvp {
  final String id;
  final String eventId;
  final String eventTitle;
  final AppSpace space;
  final String personId;
  final String personName;
  final RsvpStatus status;
  final int adultsCount;
  final int childrenCount;
  final String note;
  final String updatedAtIso;

  const EventRsvp({
    required this.id,
    required this.eventId,
    required this.eventTitle,
    required this.space,
    required this.personId,
    required this.personName,
    required this.status,
    this.adultsCount = 1,
    this.childrenCount = 0,
    this.note = '',
    required this.updatedAtIso,
  });

  int get totalGuests => status == RsvpStatus.going ? (adultsCount + childrenCount) : 0;

  Map<String, dynamic> toJson() => {
        'id': id,
        'eventId': eventId,
        'eventTitle': eventTitle,
        'space': space.name,
        'personId': personId,
        'personName': personName,
        'status': status.name,
        'adultsCount': adultsCount,
        'childrenCount': childrenCount,
        'note': note,
        'updatedAtIso': updatedAtIso,
      };

  factory EventRsvp.fromJson(Map<String, dynamic> j) => EventRsvp(
        id: j['id'] as String,
        eventId: j['eventId'] as String,
        eventTitle: j['eventTitle'] as String? ?? '',
        space: AppSpace.values.firstWhere(
          (s) => s.name == j['space'],
          orElse: () => AppSpace.clan,
        ),
        personId: j['personId'] as String,
        personName: j['personName'] as String? ?? '',
        status: RsvpStatus.values.firstWhere(
          (s) => s.name == j['status'],
          orElse: () => RsvpStatus.going,
        ),
        adultsCount: (j['adultsCount'] as num?)?.toInt() ?? 1,
        childrenCount: (j['childrenCount'] as num?)?.toInt() ?? 0,
        note: j['note'] as String? ?? '',
        updatedAtIso: j['updatedAtIso'] as String? ?? '',
      );
}

class RsvpSummary {
  final String eventId;
  final int goingResponses;
  final int maybeResponses;
  final int declinedResponses;
  final int totalAdults;
  final int totalChildren;
  final int totalPeople;
  final int estimatedTables; // 6 guests per traditional Vietnamese banquet table

  const RsvpSummary({
    required this.eventId,
    required this.goingResponses,
    required this.maybeResponses,
    required this.declinedResponses,
    required this.totalAdults,
    required this.totalChildren,
    required this.totalPeople,
    required this.estimatedTables,
  });

  factory RsvpSummary.fromResponses(
    String eventId,
    List<EventRsvp> responses, {
    int seatsPerTable = 6,
  }) {
    var going = 0;
    var maybe = 0;
    var declined = 0;
    var adults = 0;
    var children = 0;
    for (final r in responses) {
      if (r.eventId != eventId) continue;
      switch (r.status) {
        case RsvpStatus.going:
          going++;
          adults += r.adultsCount < 0 ? 0 : r.adultsCount;
          children += r.childrenCount < 0 ? 0 : r.childrenCount;
        case RsvpStatus.maybe:
          maybe++;
        case RsvpStatus.declined:
          declined++;
      }
    }
    final total = adults + children;
    final perTable = seatsPerTable <= 0 ? 6 : seatsPerTable;
    final tables = total == 0 ? 0 : ((total + perTable - 1) ~/ perTable);
    return RsvpSummary(
      eventId: eventId,
      goingResponses: going,
      maybeResponses: maybe,
      declinedResponses: declined,
      totalAdults: adults,
      totalChildren: children,
      totalPeople: total,
      estimatedTables: tables,
    );
  }
}

/// What the gathering is: only a meal counts tables (mâm).
enum InvitationKind { meal, meeting, other }

extension InvitationKindX on InvitationKind {
  String get label => labelIn();

  String labelIn([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    return switch (this) {
      InvitationKind.meal => t.invitationKindMeal,
      InvitationKind.meeting => t.invitationKindMeeting,
      InvitationKind.other => t.invitationKindOther,
    };
  }
}

/// Best guess from the event name; the host can change it.
InvitationKind invitationKindFor(String title) {
  final t = ' ${title.toLowerCase()} ';
  bool has(List<String> words) => words.any((w) =>
      RegExp('(^|[^\\p{L}])${RegExp.escape(w)}(\$|[^\\p{L}])', unicode: true)
          .hasMatch(t));
  if (has(['họp', 'tảo mộ', 'thanh minh', 'hội nghị'])) return InvitationKind.meeting;
  if (has(['giỗ', 'cỗ', 'tiệc', 'cưới', 'ăn hỏi', 'đầy tháng', 'thôi nôi', 'thọ',
    'tết', 'liên hoan', 'cơm', 'tân gia', 'sinh nhật', 'nhậu', 'lẩu'])) {
    return InvitationKind.meal;
  }
  return InvitationKind.other;
}

/// The event has a rite (cúng, lễ gia tiên), so a văn khấn fits it.
bool isRitualTitle(String title) {
  final t = ' ${title.toLowerCase().replaceAll('lễ hội', '')} ';
  return [
    'giỗ', 'cúng', 'lễ', 'rằm', 'mùng 1', 'mồng 1', 'mùng một', 'mồng một',
    'tảo mộ', 'thanh minh', 'tất niên', 'giao thừa', 'ông công', 'ông táo',
    'động thổ', 'nhập trạch', 'tân gia', 'khai trương', 'đầy tháng', 'thôi nôi',
    'đầy năm', 'cưới', 'ăn hỏi', 'dạm ngõ', 'mừng thọ', 'thượng thọ', 'cầu an',
    'vu lan',
  ].any((w) => RegExp('(^|[^\\p{L}\\d])${RegExp.escape(w)}(\$|[^\\p{L}\\d])', unicode: true)
      .hasMatch(t));
}

/// An invitation to an event (giỗ, cơm cuối tuần, mừng thọ…). Answers are
/// [EventRsvp]s whose `eventId` is this invitation's [id].
class EventInvitation {
  final String id;

  /// Which calendar occurrence it is for: a custom event id, `evId@year`
  /// for a yearly lunar event, or the family-tree giỗ item id.
  final String eventKey;
  final String title;
  final String eventDateIso;
  final String dateLabel;
  final AppSpace space;
  final String hostPersonId;
  final String hostName;
  final List<String> inviteeIds;
  final String? deadlineIso;
  final int seatsPerTable;
  final InvitationKind kind;
  final String note;
  final bool locked;
  final bool cancelled;
  final String? messageId;
  final String createdAtIso;

  const EventInvitation({
    required this.id,
    required this.eventKey,
    required this.title,
    required this.eventDateIso,
    required this.dateLabel,
    required this.space,
    required this.hostPersonId,
    required this.hostName,
    required this.inviteeIds,
    this.deadlineIso,
    this.seatsPerTable = 6,
    this.kind = InvitationKind.meal,
    this.note = '',
    this.locked = false,
    this.cancelled = false,
    this.messageId,
    required this.createdAtIso,
  });

  DateTime? get deadline =>
      deadlineIso == null ? null : DateTime.tryParse(deadlineIso!);

  DateTime? get eventDate => DateTime.tryParse(eventDateIso);

  bool get countsTables => kind == InvitationKind.meal;

  String get deadlineLabel {
    final d = deadline;
    if (d == null) return '';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  /// Past the reply-by day (the whole day still counts).
  bool isPastDeadline(DateTime now) {
    final d = deadline;
    if (d == null) return false;
    final today = DateTime(now.year, now.month, now.day);
    return today.isAfter(DateTime(d.year, d.month, d.day));
  }

  EventInvitation copyWith({
    String? title,
    String? eventDateIso,
    String? dateLabel,
    List<String>? inviteeIds,
    String? deadlineIso,
    bool clearDeadline = false,
    int? seatsPerTable,
    InvitationKind? kind,
    String? note,
    bool? locked,
    bool? cancelled,
    String? messageId,
  }) =>
      EventInvitation(
        id: id,
        eventKey: eventKey,
        title: title ?? this.title,
        eventDateIso: eventDateIso ?? this.eventDateIso,
        dateLabel: dateLabel ?? this.dateLabel,
        space: space,
        hostPersonId: hostPersonId,
        hostName: hostName,
        inviteeIds: inviteeIds ?? this.inviteeIds,
        deadlineIso: clearDeadline ? null : (deadlineIso ?? this.deadlineIso),
        seatsPerTable: seatsPerTable ?? this.seatsPerTable,
        kind: kind ?? this.kind,
        note: note ?? this.note,
        locked: locked ?? this.locked,
        cancelled: cancelled ?? this.cancelled,
        messageId: messageId ?? this.messageId,
        createdAtIso: createdAtIso,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'eventKey': eventKey,
        'title': title,
        'eventDateIso': eventDateIso,
        'dateLabel': dateLabel,
        'space': space.name,
        'hostPersonId': hostPersonId,
        'hostName': hostName,
        'inviteeIds': inviteeIds,
        'deadlineIso': deadlineIso,
        'seatsPerTable': seatsPerTable,
        'kind': kind.name,
        'note': note,
        'locked': locked,
        'cancelled': cancelled,
        'messageId': messageId,
        'createdAtIso': createdAtIso,
      };

  factory EventInvitation.fromJson(Map<String, dynamic> j) => EventInvitation(
        id: j['id'] as String,
        eventKey: j['eventKey'] as String? ?? '',
        title: j['title'] as String? ?? '',
        eventDateIso: j['eventDateIso'] as String? ?? '',
        dateLabel: j['dateLabel'] as String? ?? '',
        space: AppSpace.values.firstWhere(
          (s) => s.name == j['space'],
          orElse: () => AppSpace.family,
        ),
        hostPersonId: j['hostPersonId'] as String? ?? '',
        hostName: j['hostName'] as String? ?? '',
        inviteeIds: (j['inviteeIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        deadlineIso: j['deadlineIso'] as String?,
        seatsPerTable: (j['seatsPerTable'] as num?)?.toInt() ?? 6,
        // Older invitations were all meals.
        kind: InvitationKind.values.firstWhere((k) => k.name == j['kind'],
            orElse: () => InvitationKind.meal),
        note: j['note'] as String? ?? '',
        locked: j['locked'] as bool? ?? false,
        cancelled: j['cancelled'] as bool? ?? false,
        messageId: j['messageId'] as String?,
        createdAtIso: j['createdAtIso'] as String? ?? '',
      );
}

/// A member's request to change the family tree structure (wrong parent,
/// wrong generation, remove someone). Admins approve it (DEC-006).
class TreeChangeRequest {
  final String id;
  final String personId;
  final String personName;
  final String requesterId;
  final String requesterName;

  /// 'structure' (cha/mẹ, vai vế) | 'remove' | 'other'
  final String kind;
  final String note;
  final String status; // 'pending' | 'approved' | 'rejected'
  final String createdAtIso;

  const TreeChangeRequest({
    required this.id,
    required this.personId,
    required this.personName,
    required this.requesterId,
    required this.requesterName,
    required this.kind,
    this.note = '',
    this.status = 'pending',
    required this.createdAtIso,
  });

  String get kindLabel => switch (kind) {
        'structure' => 'Sửa cha/mẹ hoặc vai vế',
        'remove' => 'Xoá khỏi gia phả',
        _ => 'Sửa thông tin khác',
      };

  TreeChangeRequest copyWith({String? status}) => TreeChangeRequest(
        id: id,
        personId: personId,
        personName: personName,
        requesterId: requesterId,
        requesterName: requesterName,
        kind: kind,
        note: note,
        status: status ?? this.status,
        createdAtIso: createdAtIso,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'personId': personId,
        'personName': personName,
        'requesterId': requesterId,
        'requesterName': requesterName,
        'kind': kind,
        'note': note,
        'status': status,
        'createdAtIso': createdAtIso,
      };

  factory TreeChangeRequest.fromJson(Map<String, dynamic> j) =>
      TreeChangeRequest(
        id: j['id'] as String,
        personId: j['personId'] as String? ?? '',
        personName: j['personName'] as String? ?? '',
        requesterId: j['requesterId'] as String? ?? '',
        requesterName: j['requesterName'] as String? ?? '',
        kind: j['kind'] as String? ?? 'other',
        note: j['note'] as String? ?? '',
        status: j['status'] as String? ?? 'pending',
        createdAtIso: j['createdAtIso'] as String? ?? '',
      );
}
