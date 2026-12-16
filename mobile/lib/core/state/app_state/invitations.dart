part of '../app_state.dart';

/// Thiệp mời dự / ăn cỗ: tạo, gửi, trả lời, ước số mâm.
extension FamilyHubInvitations on FamilyHubState {
  // ---- Invitations (mời dự / ăn cỗ) ----
  List<EventInvitation> get invitations =>
      _invitations.where((i) => !i.cancelled).toList();

  EventInvitation? invitationById(String? id) {
    if (id == null) return null;
    for (final i in _invitations) {
      if (i.id == id) return i;
    }
    return null;
  }

  EventInvitation? invitationForEventKey(String key) {
    for (final i in _invitations) {
      if (i.eventKey == key && !i.cancelled) return i;
    }
    return null;
  }

  /// Key of one calendar occurrence an invitation can attach to.
  String invitationKeyForItem(UnifiedCalendarItem item) {
    if (item.sourceType == CalendarSourceType.event ||
        (item.sourceType == CalendarSourceType.anniversary &&
            item.id.startsWith('u_ev_'))) {
      for (final ev in _customEvents) {
        if (ev.id == item.sourceId) {
          return (ev.isLunarYearly || ev.repeatYearlySolar)
              ? '${ev.id}@${item.date.year}'
              : ev.id;
        }
      }
    }
    return item.id;
  }

  /// Clan invitations come from the clan board admins; anyone may invite
  /// the family.
  bool canInviteIn(AppSpace space) =>
      space == AppSpace.clan ? canManageMembers(AppSpace.clan) : true;

  /// People who can be invited from [space] (everyone but the host).
  List<SpaceMember> inviteCandidates(AppSpace space) {
    final me = actorPersonIdFor(space);
    final seen = <String>{};
    return [
      for (final m in spaceSettings(space).members)
        if (m.effectivePersonId != me && seen.add(m.effectivePersonId)) m,
    ];
  }

  bool isInvitationHost(EventInvitation inv) =>
      inv.hostPersonId == actorPersonIdFor(inv.space);

  bool canAnswerInvitation(EventInvitation inv, [DateTime? now]) =>
      !inv.locked && !inv.cancelled && !inv.isPastDeadline(now ?? hubNow());

  /// Invitations I host or am invited to, soonest first.
  List<EventInvitation> invitationsForMe() {
    final list = invitations.where((i) {
      final me = actorPersonIdFor(i.space);
      return i.hostPersonId == me || i.inviteeIds.contains(me);
    }).toList()
      ..sort((a, b) => a.eventDateIso.compareTo(b.eventDateIso));
    return list;
  }

  /// Invitations waiting for my answer.
  List<EventInvitation> pendingInvitationsForMe([DateTime? now]) {
    return invitationsForMe().where((i) {
      final me = actorPersonIdFor(i.space);
      return i.inviteeIds.contains(me) &&
          i.hostPersonId != me &&
          canAnswerInvitation(i, now) &&
          myRsvpForEvent(i.id, space: i.space) == null;
    }).toList();
  }

  List<String> notAnsweredIds(EventInvitation inv) {
    final answered = rsvpsForEvent(inv.id).map((r) => r.personId).toSet();
    return inv.inviteeIds.where((id) => !answered.contains(id)).toList();
  }

  /// Sends the invitation: saves it, posts it in the family chat or clan
  /// board (questions go in that message's thread) and notifies.
  EventInvitation createInvitation({
    required String eventKey,
    required String title,
    required DateTime eventDate,
    required AppSpace space,
    required List<String> inviteeIds,
    DateTime? deadline,
    int seatsPerTable = 6,
    InvitationKind? kind,
    String note = '',
  }) {
    final now = hubNow();
    final id = _newUniqueId('inv', _invitations.map((i) => i.id));
    final dateLabel = FamilyHubState.invitationDateLabel(eventDate);
    final deadlineIso = deadline == null
        ? null
        : dateOnly(deadline)
            .toIso8601String();
    var inv = EventInvitation(
      id: id,
      eventKey: eventKey,
      title: title.trim(),
      eventDateIso: eventDate.toIso8601String(),
      dateLabel: dateLabel,
      space: space,
      hostPersonId: actorPersonIdFor(space),
      hostName: actingDisplayName,
      inviteeIds: inviteeIds,
      deadlineIso: deadlineIso,
      seatsPerTable: seatsPerTable,
      kind: kind ?? invitationKindFor(title),
      note: note.trim(),
      createdAtIso: now.toIso8601String(),
    );
    final channel = space == AppSpace.clan
        ? MessageChannelType.clanBroadcast
        : MessageChannelType.familyChat;
    final text = StringBuffer(space == AppSpace.clan
        ? appL10n.invitationPostClan(inv.title, dateLabel)
        : appL10n.invitationPostFamily(inv.title, dateLabel));
    if (inv.note.isNotEmpty) text.write(' ${inv.note}');
    if (inv.deadlineLabel.isNotEmpty) {
      text.write(' ${appL10n.invitationPostDeadline(inv.deadlineLabel)}');
    }
    final msg = sendFamilyMessage(
      channel: channel,
      content: text.toString(),
      linkedEventId: id,
    );
    inv = inv.copyWith(messageId: msg?.id);
    _invitations.insert(0, inv);
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    _savedNotifications.insert(
      0,
      HubNotification(
        id: 'notif_inv_$id',
        space: space,
        priority: NotificationPriority.p1Action,
        category: NotificationCategory.message,
        title: appL10n.notifInvitationTitle(inv.hostName, inv.title),
        body: inv.deadlineLabel.isEmpty
            ? dateLabel
            : appL10n.notifInvitationBody(dateLabel, inv.deadlineLabel),
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifTimeToday('$hh:$mm'),
        actionType: NotificationActionType.openRsvp,
        actionTargetId: id,
        actionLabel: appL10n.msgReply,
      ),
    );
    _commit();
    return inv;
  }

  void updateInvitation(EventInvitation updated) {
    final idx = _invitations.indexWhere((i) => i.id == updated.id);
    if (idx == -1) return;
    _invitations[idx] = updated;
    _commit();
  }

  void setInvitationLocked(String id, bool locked) {
    final inv = invitationById(id);
    if (inv == null) return;
    updateInvitation(inv.copyWith(locked: locked));
  }

  /// Cancels and tells everyone in the invitation's thread; the "Trả lời"
  /// notification goes away.
  void cancelInvitation(String id, {String reason = ''}) {
    final inv = invitationById(id);
    if (inv == null || inv.cancelled) return;
    _savedNotifications.removeWhere((n) => n.id == 'notif_inv_$id');
    final why = reason.trim().isEmpty ? '' : ' ${reason.trim()}';
    final text = '${appL10n.invitationCancelPost(inv.title, inv.dateLabel)}$why';
    if (inv.messageId != null && messageById(inv.messageId!) != null) {
      sendFamilyMessage(
        channel: inv.space == AppSpace.clan
            ? MessageChannelType.clanBroadcast
            : MessageChannelType.familyChat,
        content: text,
        threadRootId: inv.messageId,
      );
    } else {
      sendFamilyMessage(
        channel: inv.space == AppSpace.clan
            ? MessageChannelType.clanBroadcast
            : MessageChannelType.familyChat,
        content: text,
      );
    }
    updateInvitation(inv.copyWith(cancelled: true));
  }

  /// Changing the date or the deadline posts a note in the invitation's
  /// thread so people who already answered see it.
  void updateInvitationWithNotice(EventInvitation updated) {
    final old = invitationById(updated.id);
    updateInvitation(updated);
    if (old == null ||
        old.messageId == null ||
        messageById(old.messageId!) == null) return;
    final changes = <String>[
      if (old.deadlineLabel != updated.deadlineLabel)
        updated.deadlineLabel.isEmpty
            ? appL10n.invitationChangeNoDeadline
            : appL10n.invitationChangeDeadline(updated.deadlineLabel),
      if (old.note != updated.note && updated.note.isNotEmpty) updated.note,
    ];
    if (changes.isEmpty) return;
    sendFamilyMessage(
      channel: old.space == AppSpace.clan
          ? MessageChannelType.clanBroadcast
          : MessageChannelType.familyChat,
      content: appL10n.invitationUpdatePost(updated.title, changes.join('; ')),
      threadRootId: old.messageId,
    );
  }

  /// Private nudge to someone who has not answered yet.
  FamilyMessage? remindInvitee(EventInvitation inv, String personId) {
    return sendToConversation(
      directKeyWith(personId),
      content: inv.deadlineLabel.isEmpty
          ? appL10n.invitationRemindPost(inv.title, inv.dateLabel)
          : appL10n.invitationRemindPostDeadline(
              inv.title, inv.dateLabel, inv.deadlineLabel),
    );
  }

  /// Plain-text summary to send to the kitchen or restaurant.
  String invitationSummaryText(EventInvitation inv) {
    final sum = rsvpSummaryForEvent(inv.id);
    final b = StringBuffer()
      ..writeln(inv.title)
      ..writeln(inv.dateLabel)
      ..writeln(appL10n.invitationSummaryPeople(sum.totalAdults, sum.totalChildren))
      ..writeln(inv.countsTables
          ? appL10n.invitationSummaryTables(
              sum.totalPeople, sum.estimatedTables, inv.seatsPerTable)
          : appL10n.invitationSummaryTotal(sum.totalPeople));
    if (inv.note.isNotEmpty) b.writeln(inv.note);
    return b.toString().trim();
  }

  EventRsvp? myRsvpForEvent(String eventId, {AppSpace? space}) {
    final targetSpace = space ?? invitationById(eventId)?.space ?? _activeSpace;
    final actor = actorPersonIdFor(targetSpace);
    for (final r in _eventRsvps) {
      if (r.eventId == eventId && r.personId == actor) return r;
    }
    return null;
  }

  void submitEventRsvp({
    required String eventId,
    required String eventTitle,
    required AppSpace space,
    required RsvpStatus status,
    int adultsCount = 1,
    int childrenCount = 0,
    String note = '',
  }) {
    final inv = invitationById(eventId);
    if (inv != null && !canAnswerInvitation(inv)) return;
    final actorId = actorPersonIdFor(space);
    final actorName = actingDisplayName;
    final nowIso = hubNow().toIso8601String();
    final idx = _eventRsvps.indexWhere(
      (r) => r.eventId == eventId && r.personId == actorId,
    );
    final record = EventRsvp(
      id: idx != -1
          ? _eventRsvps[idx].id
          : _newUniqueId('rsvp', _eventRsvps.map((r) => r.id)),
      eventId: eventId,
      eventTitle: eventTitle,
      space: space,
      personId: actorId,
      personName: actorName,
      status: status,
      // "Đi" counts at least the person answering.
      adultsCount: status == RsvpStatus.going
          ? (adultsCount < 0 ? 0 : adultsCount) +
              ((adultsCount <= 0 && childrenCount <= 0) ? 1 : 0)
          : 0,
      childrenCount: status == RsvpStatus.going
          ? (childrenCount < 0 ? 0 : childrenCount)
          : 0,
      note: note.trim(),
      updatedAtIso: nowIso,
    );
    if (idx != -1) {
      _eventRsvps[idx] = record;
    } else {
      _eventRsvps.insert(0, record);
    }
    _commit();
  }
}
