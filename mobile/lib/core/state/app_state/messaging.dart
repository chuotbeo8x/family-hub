part of '../app_state.dart';

/// Tin nhắn ba kênh, cuộc trò chuyện, chuỗi trả lời, tra việc của từng người và ước số mâm cỗ.
extension FamilyHubMessaging on FamilyHubState {
  // ---- Structured 3-Channel Messaging ----
  List<FamilyMessage> messagesForChannel(MessageChannelType channel) {
    final list = _familyMessages.where((m) => m.channel == channel).toList();
    list.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.createdAtIso.compareTo(a.createdAtIso);
    });
    return list;
  }

  bool canPostToChannel(MessageChannelType channel) {
    if (channel == MessageChannelType.clanBroadcast) {
      return canManageMembers(AppSpace.clan);
    }
    return true;
  }

  // ---- Conversations & threads ----
  // Data stays local for now; every message carries its conversation key,
  // thread root and participants so it can be synced as-is later.

  /// The space member (any space) whose person is [personId].
  SpaceMember? spaceMemberForPerson(String personId) {
    for (final space in [AppSpace.family, AppSpace.clan, AppSpace.personal]) {
      for (final m in spaceSettings(space).members) {
        if (m.effectivePersonId == personId || m.id == personId) return m;
      }
    }
    return null;
  }

  /// Display name of a person from members, profiles or the family tree.
  String personDisplayName(String personId, {String? fallback}) {
    final mem = spaceMemberForPerson(personId);
    if (mem != null) return mem.name;
    final person = personForId(personId);
    if (person != null && person.fullName.isNotEmpty) return person.fullName;
    final gm = genealogy.findMember(personId);
    if (gm != null) return gm.name;
    if (personId == currentActorPersonId ||
        personId == actorPersonIdFor(AppSpace.family) ||
        personId == actorPersonIdFor(AppSpace.clan)) {
      return actingDisplayName;
    }
    return fallback ?? appL10n.roleMember;
  }

  /// Every name a person goes by (member names in each space, profile,
  /// family tree) — items store names, so this links them to the person.
  Set<String> _namesOfPerson(String personId) {
    final names = <String>{};
    for (final space in AppSpace.values) {
      for (final m in spaceSettings(space).members) {
        if (m.effectivePersonId == personId || m.id == personId) {
          names.add(m.name.trim().toLowerCase());
        }
      }
    }
    final person = personForId(personId);
    if (person != null && person.fullName.isNotEmpty) {
      names.add(person.fullName.trim().toLowerCase());
    }
    final gm = genealogy.findMember(personId);
    if (gm != null) names.add(gm.name.trim().toLowerCase());
    names.remove('');
    // Items often say "Mẹ Hoa", "Bố Dũng": relation + given name.
    final relation = relativeRelationFor(
      personId,
      fallback: spaceMemberForPerson(personId)?.relation ?? '',
    ).toLowerCase();
    if (relation.isNotEmpty && relation != 'bản thân') {
      for (final n in names.toList()) {
        final given = n.split(' ').last;
        if (given.length > 1) names.add('$relation $given');
      }
    }
    return names;
  }

  /// Whether a picker id (space member id, 'gen_<id>', 'self', person id)
  /// points at [personId].
  bool _idRefersToPerson(String id, String personId) {
    if (id == personId) return true;
    if (id == 'self') {
      return personId == currentActorPersonId ||
          personId == actorPersonIdFor(AppSpace.family) ||
          personId == actorPersonIdFor(AppSpace.clan);
    }
    if (id.startsWith('gen_')) return id.substring(4) == personId;
    return _findSpaceMemberById(id)?.effectivePersonId == personId;
  }

  /// Ids first; the stored name only when the item has no ids.
  bool _itemIsFor(
      List<String> ids, String name, String personId, Set<String> names) {
    if (ids.isNotEmpty) return ids.any((id) => _idRefersToPerson(id, personId));
    return _storedNameIsPerson(name, names);
  }

  bool _storedNameIsPerson(String stored, Set<String> names) {
    final s = stored.trim().toLowerCase();
    if (s.isEmpty) return false;
    return names.any((n) => s == n || s.contains(n));
  }

  /// Person behind a stored name ("Bé Bắp (18T)" → p_bap), if any.
  String? personIdForName(String name) {
    final s = name.trim().toLowerCase();
    if (s.isEmpty) return null;
    for (final space in [AppSpace.family, AppSpace.clan, AppSpace.personal]) {
      for (final m in spaceSettings(space).members) {
        final n = m.name.trim().toLowerCase();
        if (n.isNotEmpty && (s == n || s.contains(n))) {
          return m.effectivePersonId;
        }
      }
    }
    return null;
  }

  List<MedicineDose> medicinesForPerson(String personId) {
    final names = _namesOfPerson(personId);
    return _medicineDoses
        .where((d) => _itemIsFor(d.memberIds, d.memberName, personId, names))
        .toList();
  }

  List<VaccineShot> vaccinesForPerson(String personId) {
    final names = _namesOfPerson(personId);
    return _vaccines
        .where((v) => _itemIsFor(v.memberIds, v.memberName, personId, names))
        .toList();
  }

  List<ExamSchedule> examsForPerson(String personId) {
    final names = _namesOfPerson(personId);
    return _examSchedules
        .where((e) => _itemIsFor(e.memberIds, e.studentName, personId, names))
        .toList();
  }

  List<ScholarshipAward> scholarshipsForPerson(String personId) {
    final names = _namesOfPerson(personId);
    return _scholarshipAwards
        .where((a) => _itemIsFor(a.memberIds, a.studentName, personId, names))
        .toList();
  }

  /// Open tasks assigned to the person (by member id or stored name).
  List<HouseholdTask> openTasksForPerson(String personId) {
    final names = _namesOfPerson(personId);
    final now = hubNow();
    return _tasks.where((t) {
      if (t.isCompletedAt(now)) return false;
      return _itemIsFor(t.assigneeIds, t.assignee, personId, names);
    }).toList();
  }

  String directKeyWith(String peerPersonId) => directConversationKey(
      actorPersonIdFor(MessageChannelType.direct.space), peerPersonId);

  bool _visibleToActor(FamilyMessage m) =>
      m.channel != MessageChannelType.direct ||
      m.participantIds
          .contains(actorPersonIdFor(MessageChannelType.direct.space));

  FamilyMessage? messageById(String id) {
    for (final m in _familyMessages) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Channel of a conversation key ('familyChat', 'dm:a|b'…).
  MessageChannelType channelForConversation(String key) => key.startsWith('dm:')
      ? MessageChannelType.direct
      : MessageChannelType.values.firstWhere(
          (c) => c.name == key,
          orElse: () => MessageChannelType.familyChat,
        );

  /// The other person of a direct conversation key, or null.
  String? peerOfConversation(String key) {
    if (!key.startsWith('dm:')) return null;
    final ids = key.substring(3).split('|');
    final me = actorPersonIdFor(MessageChannelType.direct.space);
    return ids.firstWhere((id) => id != me, orElse: () => ids.last);
  }

  String conversationTitle(String key) {
    final peer = peerOfConversation(key);
    if (peer != null) return personDisplayName(peer);
    return switch (channelForConversation(key)) {
      MessageChannelType.familyChat => appL10n.msgConversationFamily,
      MessageChannelType.clanBroadcast => appL10n.msgConversationClanBoard,
      MessageChannelType.seniorMailbox => appL10n.msgConversationSeniorMailbox,
      MessageChannelType.direct => appL10n.msgDirect,
    };
  }

  List<FamilyMessage> _messagesInConversation(String key) => _familyMessages
      .where((m) => m.conversationKey == key && _visibleToActor(m))
      .toList();

  /// Thread starters of a conversation, oldest first (chat order).
  List<FamilyMessage> threadRoots(String key) {
    final list =
        _messagesInConversation(key).where((m) => !m.isThreadReply).toList();
    list.sort((a, b) => a.createdAtIso.compareTo(b.createdAtIso));
    return list;
  }

  /// Replies in the thread started by [rootId], oldest first.
  List<FamilyMessage> threadReplies(String rootId) {
    final list =
        _familyMessages.where((m) => m.threadRootId == rootId).toList();
    list.sort((a, b) => a.createdAtIso.compareTo(b.createdAtIso));
    return list;
  }

  List<FamilyMessage> pinnedMessages(String key) =>
      threadRoots(key).where((m) => m.isPinned).toList().reversed.toList();

  int unreadInConversation(String key) {
    final actor = actorPersonIdFor(channelForConversation(key).space);
    return _messagesInConversation(key).where((m) => !m.isReadBy(actor)).length;
  }

  int unreadInThread(String rootId) {
    final root = messageById(rootId);
    final actor = root != null
        ? actorPersonIdFor(root.channel.space)
        : currentActorPersonId;
    return threadReplies(rootId).where((m) => !m.isReadBy(actor)).length;
  }

  /// Conversation list: the family channels, then direct chats; each
  /// group ordered by latest activity.
  List<MessageConversation> messageConversations() {
    MessageConversation build(String key, MessageChannelType ch) {
      final all = _messagesInConversation(key)
        ..sort((a, b) => b.createdAtIso.compareTo(a.createdAtIso));
      return MessageConversation(
        key: key,
        channel: ch,
        title: conversationTitle(key),
        peerPersonId: peerOfConversation(key),
        lastMessage: all.isEmpty ? null : all.first,
        unreadCount: unreadInConversation(key),
      );
    }

    final channels = [
      for (final ch in [
        MessageChannelType.familyChat,
        MessageChannelType.seniorMailbox,
        if (hasClan) MessageChannelType.clanBroadcast,
      ])
        build(ch.name, ch),
    ];
    final dmKeys = <String>{
      for (final m in _familyMessages)
        if (m.channel == MessageChannelType.direct && _visibleToActor(m))
          m.conversationKey,
    };
    final dms = [
      for (final k in dmKeys) build(k, MessageChannelType.direct),
    ]..sort((a, b) => (b.lastMessage?.createdAtIso ?? '')
        .compareTo(a.lastMessage?.createdAtIso ?? ''));
    return [...channels, ...dms];
  }

  /// People the actor can start a direct conversation with.
  List<SpaceMember> directMessageCandidates() {
    final fmSelfPid = (_actingMemberId == null || isAnyCloudBound)
        ? spaceSettings(AppSpace.family)
            .members
            .where((m) => m.id == 'fm_self')
            .firstOrNull
            ?.effectivePersonId
        : null;
    final selfIds = <String>{
      actorPersonIdFor(AppSpace.family),
      actorPersonIdFor(AppSpace.clan),
      currentActorPersonId,
      if (_actingMemberId == null || isAnyCloudBound) ...[
        if (myPersonId.isNotEmpty) myPersonId,
        if (myClanPersonId.isNotEmpty) myClanPersonId,
        if (fmSelfPid != null && fmSelfPid.isNotEmpty) fmSelfPid,
      ],
    }..remove('');
    final seen = <String>{};
    final out = <SpaceMember>[];
    for (final space in [AppSpace.family, AppSpace.clan]) {
      for (final m in spaceSettings(space).members) {
        final pid = m.effectivePersonId;
        if (selfIds.contains(pid) || !seen.add(pid)) continue;
        out.add(m);
      }
    }
    return out;
  }

  /// Only clan admins start posts on the clan board; anyone may reply.
  bool canStartThreadIn(String key) =>
      canPostToChannel(channelForConversation(key));

  void markConversationRead(String key) {
    final actor = actorPersonIdFor(channelForConversation(key).space);
    var changed = false;
    for (var i = 0; i < _familyMessages.length; i++) {
      final m = _familyMessages[i];
      // Replies are read when their thread is opened.
      if (m.conversationKey == key &&
          !m.isThreadReply &&
          _visibleToActor(m) &&
          !m.isReadBy(actor)) {
        _familyMessages[i] =
            m.copyWith(readByPersonIds: [...m.readByPersonIds, actor]);
        changed = true;
      }
    }
    if (changed) _commit();
  }

  void markThreadRead(String rootId) {
    final root = messageById(rootId);
    final actor = root != null
        ? actorPersonIdFor(root.channel.space)
        : currentActorPersonId;
    var changed = false;
    for (var i = 0; i < _familyMessages.length; i++) {
      final m = _familyMessages[i];
      if ((m.id == rootId || m.threadRootId == rootId) && !m.isReadBy(actor)) {
        _familyMessages[i] =
            m.copyWith(readByPersonIds: [...m.readByPersonIds, actor]);
        changed = true;
      }
    }
    if (changed) _commit();
  }

  /// Sends into a conversation key; [threadRootId] posts a reply in that
  /// thread instead of a new message.
  FamilyMessage? sendToConversation(
    String key, {
    required String content,
    String? threadRootId,
    bool pinImmediately = false,
  }) {
    final peer = peerOfConversation(key);
    return sendFamilyMessage(
      channel: channelForConversation(key),
      content: content,
      directPeerId: peer,
      recipientName: peer == null ? null : personDisplayName(peer),
      threadRootId: threadRootId,
      pinImmediately: pinImmediately,
    );
  }

  FamilyMessage? sendFamilyMessage({
    required MessageChannelType channel,
    required String content,
    String? recipientName,
    String? replyToMessageId,
    String? replyPreviewText,
    String? linkedEventId,
    bool pinImmediately = false,
    String? threadRootId,
    String? directPeerId,
  }) {
    final clean = content.trim();
    if (clean.isEmpty) return null;
    final now = hubNow();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final actorId = actorPersonIdFor(channel.space);
    final actorName = actingDisplayName;

    // Smart Expense Hint detection for Family Chat!
    final parsed = channel == MessageChannelType.familyChat
        ? FamilyHubState.parseQuickExpense(clean)
        : null;

    // Replies always attach to the thread's first message.
    String? rootId = threadRootId;
    if (rootId == null && replyToMessageId != null) {
      final target = messageById(replyToMessageId);
      rootId = target?.threadRootId ?? target?.id;
    } else if (rootId != null) {
      rootId = messageById(rootId)?.threadRootId ?? rootId;
    }
    final participants =
        channel == MessageChannelType.direct && directPeerId != null
            ? ([actorId, directPeerId]..sort())
            : const <String>[];
    if (channel == MessageChannelType.direct &&
        (participants.isEmpty || directPeerId == actorId)) {
      return null;
    }
    // Only the clan board admins start posts there; anyone may reply.
    if (rootId == null && !canPostToChannel(channel)) return null;

    final msg = FamilyMessage(
      id: _newUniqueId('fmsg', _familyMessages.map((m) => m.id)),
      channel: channel,
      threadRootId: rootId,
      participantIds: participants,
      senderPersonId: actorId,
      senderName: actorName,
      recipientName: recipientName ??
          (channel == MessageChannelType.clanBroadcast
              ? appL10n.msgRecipientWholeClan
              : (channel == MessageChannelType.seniorMailbox
                  ? appL10n.msgRecipientGrandparents
                  : appL10n.msgConversationFamily)),
      content: clean,
      createdAtIso: now.toIso8601String(),
      timeLabel: appL10n.notifTimeToday('$hh:$mm'),
      isPinned: pinImmediately,
      readByPersonIds: [actorId],
      replyToMessageId: replyToMessageId,
      replyPreviewText: replyPreviewText,
      linkedEventId: linkedEventId,
      detectedExpenseAmount: parsed != null ? parsed.amount.toDouble() : null,
      detectedExpenseTitle: parsed?.description,
    );
    _familyMessages.insert(0, msg);

    // Keep Senior Mode LoveMessage synced
    if (channel == MessageChannelType.seniorMailbox && rootId == null) {
      _loveMessages.insert(
        0,
        LoveMessage(
          id: msg.id,
          sender: actorName,
          recipient: msg.recipientName,
          message: clean,
          timestampLabel: msg.timeLabel,
        ),
      );
    }
    _commit();
    return msg;
  }

  /// One-tap reply from Senior Mode without typing on tiny keyboards.
  void sendSeniorQuickReply(String replyText) {
    final now = hubNow();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final actorId = actorPersonIdFor(AppSpace.family);
    final famMember = actingMemberForSpace(AppSpace.family);
    final senderName = famMember != null && famMember.name.trim().isNotEmpty
        ? famMember.name.trim()
        : actingDisplayName;
    final msg = FamilyMessage(
      id: _newUniqueId('sreply', _familyMessages.map((m) => m.id)),
      channel: MessageChannelType.seniorMailbox,
      senderPersonId: actorId,
      senderName: senderName,
      recipientName: appL10n.msgRecipientDescendants,
      content: replyText,
      createdAtIso: now.toIso8601String(),
      timeLabel: appL10n.notifTimeToday('$hh:$mm'),
      readByPersonIds: [actorId],
    );
    _familyMessages.insert(0, msg);
    _loveMessages.insert(
      0,
      LoveMessage(
        id: msg.id,
        sender: senderName,
        recipient: msg.recipientName,
        message: replyText,
        timestampLabel: msg.timeLabel,
      ),
    );
    _savedNotifications.insert(
      0,
      HubNotification(
        id: 'notif_senior_reply_${now.microsecondsSinceEpoch}',
        space: AppSpace.family,
        priority: NotificationPriority.p3Social,
        category: NotificationCategory.message,
        title: appL10n.notifQuickReplyFrom(senderName),
        body: replyText,
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifTimeToday('$hh:$mm'),
        actionType: NotificationActionType.openMessages,
        actionTargetId: 'seniorMailbox',
        actionLabel: appL10n.notifOpenMailbox,
      ),
    );
    _commit();
  }

  void markChannelMessagesRead(MessageChannelType channel) {
    final actor = actorPersonIdFor(channel.space);
    var changed = false;
    for (var i = 0; i < _familyMessages.length; i++) {
      final m = _familyMessages[i];
      if (m.channel == channel && !m.isReadBy(actor)) {
        _familyMessages[i] =
            m.copyWith(readByPersonIds: [...m.readByPersonIds, actor]);
        changed = true;
      }
    }
    if (changed) _commit();
  }

  void togglePinFamilyMessage(String messageId) {
    final idx = _familyMessages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return;
    _familyMessages[idx] =
        _familyMessages[idx].copyWith(isPinned: !_familyMessages[idx].isPinned);
    _commit();
  }

  void toggleReactionOnMessage(String messageId, String emoji) {
    final idx = _familyMessages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return;
    final msg = _familyMessages[idx];
    final actor = actorPersonIdFor(msg.channel.space);
    final nextMap = <String, List<String>>{
      for (final e in msg.reactions.entries) e.key: List<String>.from(e.value),
    };
    final list = nextMap.putIfAbsent(emoji, () => <String>[]);
    if (list.contains(actor)) {
      list.remove(actor);
      if (list.isEmpty) nextMap.remove(emoji);
    } else {
      list.add(actor);
    }
    _familyMessages[idx] = msg.copyWith(reactions: nextMap);
    _commit();
  }

  /// Your own messages; on the clan board the admins may also remove any.
  bool canDeleteMessage(FamilyMessage m) =>
      m.senderPersonId == actorPersonIdFor(m.channel.space) ||
      (m.channel == MessageChannelType.clanBroadcast &&
          canManageMembers(AppSpace.clan));

  /// Deletes a message (only if [canDeleteMessage]); a thread's first
  /// message takes its replies with it.
  bool deleteFamilyMessage(String messageId) {
    final m = messageById(messageId);
    if (m != null && !canDeleteMessage(m)) return false;
    final loveId =
        messageId.startsWith('msg_') ? messageId.substring(4) : messageId;
    _familyMessages
        .removeWhere((x) => x.id == messageId || x.threadRootId == messageId);
    _loveMessages.removeWhere((x) => x.id == messageId || x.id == loveId);
    _commit();
    return true;
  }

  bool convertMessageToExpense(String messageId) {
    final idx = _familyMessages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return false;
    final msg = _familyMessages[idx];
    if (msg.convertedToExpense || msg.detectedExpenseAmount == null) {
      return false;
    }
    addExpense(ExpenseRecord(
      id: _newUniqueId('exp_msg', _expenses.map((e) => e.id)),
      title: msg.detectedExpenseTitle ?? msg.content,
      amount: msg.detectedExpenseAmount!.round(),
      category: 'Mua sắm',
      isShared: true,
      date: FamilyHubState.expenseDateStamp(),
      note: appL10n.msgExpenseNoteAuto(msg.senderName),
      familyId: 'fam-100',
      spaceOwner: msg.channel.space,
    ));
    _familyMessages[idx] = msg.copyWith(convertedToExpense: true);
    _commit();
    return true;
  }

  bool convertMessageToTask(String messageId) {
    final idx = _familyMessages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return false;
    final msg = _familyMessages[idx];
    if (msg.convertedToTask) return false;
    addTask(HouseholdTask(
      id: _newUniqueId('task_msg', _tasks.map((t) => t.id)),
      title: msg.content.length > 72
          ? '${msg.content.substring(0, 72)}...'
          : msg.content,
      assignee: actingDisplayName,
      assigneeIds: [actingMemberForSpace(msg.channel.space)?.id ?? 'self'],
      dueDate: formatDdMmYyyy(hubNow()),
      recurrence: 'Một lần',
      category: msg.channel == MessageChannelType.clanBroadcast
          ? 'Việc họ'
          : 'Việc nhà',
      note: appL10n.msgTaskNoteFrom(msg.senderName),
      spaceOwner: msg.channel.space,
    ));
    _familyMessages[idx] = msg.copyWith(convertedToTask: true);
    _commit();
    return true;
  }

  // ---- Event RSVP & Banquet Table Estimator ----
  List<EventRsvp> get allEventRsvps => List.unmodifiable(_eventRsvps);

  List<EventRsvp> rsvpsForEvent(String eventId) =>
      _eventRsvps.where((r) => r.eventId == eventId).toList();

  RsvpSummary rsvpSummaryForEvent(String eventId, {int? seatsPerTable}) =>
      RsvpSummary.fromResponses(
        eventId,
        _eventRsvps,
        seatsPerTable:
            seatsPerTable ?? invitationById(eventId)?.seatsPerTable ?? 6,
      );
}
