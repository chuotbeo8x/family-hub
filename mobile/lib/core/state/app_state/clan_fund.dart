part of '../app_state.dart';

/// Quỹ họ theo từng đợt: đợt đóng góp, khoản thu chi, xác nhận, nhắc hạn.
extension FamilyHubClanFund on FamilyHubState {
  FundAccount get fundAccount => _fundAccount;

  /// Treasurer and the control board: clan admins and editors.
  bool get canManageFund => hasClanDuty(ClanDuty.treasurer);

  /// Open campaigns first, newest first.
  List<FundCampaign> get fundCampaigns {
    final list = [..._fundCampaigns];
    list.sort((a, b) {
      if (a.closed != b.closed) return a.closed ? 1 : -1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  FundCampaign? fundCampaignById(String id) {
    for (final c in _fundCampaigns) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Ledger of a campaign, newest first. Nothing is ever removed.
  List<FundEntry> fundEntriesFor(String campaignId) {
    final list = _fundEntries.where((e) => e.campaignId == campaignId).toList()
      ..sort((a, b) => b.atIso.compareTo(a.atIso));
    return list;
  }

  FundEntry? fundEntryById(String id) {
    for (final e in _fundEntries) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// The void entry that cancels [id], if any.
  FundEntry? voidOfFundEntry(String id) {
    for (final e in _fundEntries) {
      if (e.isVoid && e.voidOf == id) return e;
    }
    return null;
  }

  bool isFundEntryVoided(String id) => voidOfFundEntry(id) != null;

  FundTotals fundTotals(String campaignId) {
    var collected = 0, spent = 0, pending = 0;
    final people = <String>{};
    for (final e in _fundEntries) {
      if (e.campaignId != campaignId || e.isVoid) continue;
      if (isFundEntryVoided(e.id)) continue;
      if (e.isIn && !e.confirmed) {
        pending += e.amount;
      } else if (e.isIn) {
        collected += e.amount;
        if (e.personId != FamilyHubState.fundCarryId) people.add(e.personId ?? e.personName);
      } else if (e.isOut) {
        spent += e.amount;
      }
    }
    return FundTotals(
        collected: collected,
        spent: spent,
        pending: pending,
        contributors: people.length);
  }

  /// Transfers waiting for the treasurer, across campaigns.
  List<FundEntry> get pendingFundEntries => _fundEntries
      .where((e) => e.isIn && !e.confirmed && !isFundEntryVoided(e.id))
      .toList();

  /// Outsiders see "Tên – Đã đóng"; the treasurer, the board and the
  /// contributor see the amount.
  bool canSeeFundAmount(FundCampaign c, [FundEntry? e]) {
    if (!c.hideAmounts || canManageFund) return true;
    if (e == null) return false;
    return e.personId != null && e.personId == actorPersonIdFor(AppSpace.clan);
  }

  String fundTransferMessage(FundCampaign c, String name) => '$name ${c.title}';

  String _newFundId(String prefix) => _newUniqueId(
        prefix,
        [
          for (final e in _fundEntries) e.id,
          for (final c in _fundCampaigns) c.id,
        ],
      );

  FundCampaign? createFundCampaign({
    required String title,
    int goal = 0,
    String deadline = '',
    String mode = 'free',
    int perUnit = 0,
    bool hideAmounts = true,
  }) {
    if (!canManageFund || title.trim().isEmpty) return null;
    final c = FundCampaign(
      id: _newFundId('fund'),
      title: title.trim(),
      goal: goal,
      deadline: deadline,
      mode: mode,
      perUnit: mode == 'free' ? 0 : perUnit,
      hideAmounts: hideAmounts,
      createdAt: hubNow().toIso8601String(),
    );
    _fundCampaigns.add(c);
    _commit();
    return c;
  }

  void updateFundCampaign(FundCampaign c) {
    if (!canManageFund) return;
    final i = _fundCampaigns.indexWhere((x) => x.id == c.id);
    if (i == -1) return;
    _fundCampaigns[i] = c;
    _commit();
  }

  void setFundAccount(FundAccount a) {
    if (!canManageFund) return;
    _fundAccount = a;
    _commit();
  }

  /// A contribution. Recorded by the treasurer it counts at once; sent by
  /// a relative after a transfer it waits for confirmation.
  /// Null when the amount is not above zero, the name is empty or the
  /// campaign is closed (đã đóng sổ).
  FundEntry? recordFundContribution({
    required String campaignId,
    required String personName,
    String? personId,
    required int amount,
    int units = 0,
    String note = '',
    bool byTransfer = false,
    DateTime? at,
  }) {
    if (!canManageFund &&
        currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.viewer) {
      return null;
    }
    final c = fundCampaignById(campaignId);
    if (c == null || c.closed || amount <= 0 || personName.trim().isEmpty)
      return null;
    final confirmed = canManageFund && !byTransfer;
    final e = FundEntry(
      id: _newFundId('fe'),
      campaignId: campaignId,
      kind: 'in',
      personName: personName.trim(),
      personId: personId,
      amount: amount,
      units: units,
      note: note.trim(),
      atIso: (at ?? hubNow()).toIso8601String(),
      confirmed: confirmed,
      confirmedBy: confirmed ? actingDisplayName : '',
      recordedBy: actingDisplayName,
    );
    _fundEntries.add(e);
    _commit();
    return e;
  }

  String nextFundEntryId() => _newFundId('fe');

  /// An expense paid from the campaign (treasurer only).
  FundEntry? recordFundExpense({
    String? id,
    required String campaignId,
    required String title,
    required int amount,
    String? receiptPath,
    DateTime? at,
  }) =>
      _recordFundExpenseInternal(
        id: id,
        campaignId: campaignId,
        title: title,
        amount: amount,
        receiptPath: receiptPath,
        at: at,
      );

  FundEntry? _recordFundExpenseInternal({
    String? id,
    required String campaignId,
    required String title,
    required int amount,
    String? receiptPath,
    DateTime? at,
    bool allowScholarship = false,
  }) {
    final c = fundCampaignById(campaignId);
    final canWrite =
        canManageFund || (allowScholarship && canReviewScholarship);
    if (!canWrite || amount <= 0 || c == null || c.closed) return null;
    final e = FundEntry(
      id: (id != null && id.isNotEmpty) ? id : _newFundId('fe'),
      campaignId: campaignId,
      kind: 'out',
      personName: actingDisplayName,
      amount: amount,
      note: title.trim(),
      atIso: (at ?? hubNow()).toIso8601String(),
      receiptPath: receiptPath,
      recordedBy: actingDisplayName,
    );
    _fundEntries.add(e);
    _commit();
    return e;
  }

  bool confirmFundEntry(String id) {
    if (!canManageFund) return false;
    final i = _fundEntries.indexWhere((e) => e.id == id);
    if (i == -1 || _fundEntries[i].confirmed) return false;
    _fundEntries[i] = _fundEntries[i].confirm(actingDisplayName);
    _commit();
    return true;
  }

  /// Cancels an entry with a void entry kept forever (no delete).
  FundEntry? voidFundEntry(String id, {required String reason}) =>
      _voidFundEntryInternal(id, reason: reason);

  FundEntry? _voidFundEntryInternal(
    String id, {
    required String reason,
    bool allowScholarship = false,
  }) {
    final canWrite =
        canManageFund || (allowScholarship && canReviewScholarship);
    if (!canWrite) return null;
    final target = fundEntryById(id);
    if (target == null || target.isVoid || isFundEntryVoided(id)) return null;
    if (!canManageFund && !target.isOut) return null;
    final e = FundEntry(
      id: _newFundId('fe'),
      campaignId: target.campaignId,
      kind: 'void',
      personName: actingDisplayName,
      amount: target.amount,
      note: reason.trim(),
      atIso: hubNow().toIso8601String(),
      voidOf: id,
      recordedBy: actingDisplayName,
    );
    _fundEntries.add(e);
    // Một lần chuyển số dư sang đợt khác ghi hai dòng (chi ở đợt cũ, thu ở
    // đợt mới). Huỷ một dòng thì huỷ luôn dòng kia, để hai sổ khớp nhau.
    if (canManageFund) {
      final partner = _carryPartnerOf(target);
      if (partner != null && !isFundEntryVoided(partner.id)) {
        _fundEntries.add(FundEntry(
          id: _newFundId('fe'),
          campaignId: partner.campaignId,
          kind: 'void',
          personName: actingDisplayName,
          amount: partner.amount,
          note: reason.trim(),
          atIso: e.atIso,
          voidOf: partner.id,
          recordedBy: actingDisplayName,
        ));
      }
    }
    _commit();
    return e;
  }

  /// The other half of a balance carried between campaigns: the carry-in
  /// entry and the carry-out entry share their time and amount.
  FundEntry? _carryPartnerOf(FundEntry entry) {
    final carryIn = entry.isIn && entry.personId == FamilyHubState.fundCarryId;
    if (!carryIn && !entry.isOut) return null;
    for (final o in _fundEntries) {
      if (o.id == entry.id ||
          o.campaignId == entry.campaignId ||
          o.atIso != entry.atIso ||
          o.amount != entry.amount) {
        continue;
      }
      final otherIn = o.isIn && o.personId == FamilyHubState.fundCarryId;
      if (carryIn ? o.isOut : otherIn) return o;
    }
    return null;
  }

  /// Treasurer did not see a transfer arrive: the pending entry is voided
  /// with the reason, and the sender is told in Hộp thư.
  bool rejectFundEntry(String id, {required String reason}) {
    final e = fundEntryById(id);
    if (e == null || !e.isIn || e.confirmed) return false;
    return voidFundEntry(id,
            reason: reason.trim().isEmpty ? appL10n.fundNotReceived : reason) !=
        null;
  }

  /// What the campaign should collect: per đinh × living đinh in the tree.
  /// Null when it cannot be known (per hộ or tuỳ tâm).
  int? fundExpected(FundCampaign c) {
    if (c.mode != 'dinh' || c.perUnit <= 0) return null;
    return c.perUnit * genealogy.dinhCount();
  }

  /// Đinh already paid for (sum of units on counted contributions).
  int fundUnitsPaid(String campaignId) {
    var n = 0;
    for (final e in _fundEntries) {
      if (e.campaignId != campaignId || !e.isIn || !e.confirmed) continue;
      if (e.personId == FamilyHubState.fundCarryId || isFundEntryVoided(e.id)) continue;
      n += e.units;
    }
    return n;
  }

  /// Did [personId] give to this campaign? Only what the treasurer has
  /// confirmed counts: a transfer the member only reported is not money in
  /// the fund yet, so the deadline reminder keeps running (Gói 3, L2).
  ///
  /// Cash the treasurer wrote down by hand carries only a name, so an entry
  /// with no person is matched on [name] too (accents and case ignored).
  bool hasGivenToFund(String campaignId, String personId, {String? name}) {
    final wanted = normalizeVietnamese(name ?? '');
    return _fundEntries.any((e) =>
        e.campaignId == campaignId &&
        e.isIn &&
        e.confirmed &&
        (e.personId == personId ||
            (wanted.isNotEmpty &&
                (e.personId == null || e.personId!.isEmpty) &&
                normalizeVietnamese(e.personName) == wanted)) &&
        !isFundEntryVoided(e.id));
  }

  /// Has [personId] reported a transfer to this campaign that the treasurer
  /// has not confirmed yet?
  bool hasPendingFundGift(String campaignId, String personId) =>
      _fundEntries.any((e) =>
          e.campaignId == campaignId &&
          e.isIn &&
          !e.confirmed &&
          e.personId == personId &&
          !isFundEntryVoided(e.id));

  /// Moves what is left of [fromId] into [toId]: an expense on one side,
  /// a counted contribution on the other, both in the ledgers.
  bool carryFundBalance(String fromId, String toId) {
    final from = fundCampaignById(fromId);
    final to = fundCampaignById(toId);
    if (!canManageFund ||
        from == null ||
        to == null ||
        fromId == toId ||
        to.closed) return false;
    final left = fundTotals(fromId).balance;
    if (left <= 0) return false;
    final now = hubNow();
    _fundEntries.add(FundEntry(
      id: _newFundId('fe'),
      campaignId: fromId,
      kind: 'out',
      personName: actingDisplayName,
      amount: left,
      note: appL10n.fundCarryOutNote(to.title),
      atIso: now.toIso8601String(),
      recordedBy: actingDisplayName,
    ));
    _fundEntries.add(FundEntry(
      id: _newFundId('fe'),
      campaignId: toId,
      kind: 'in',
      personName: appL10n.fundCarryInName(from.title),
      personId: FamilyHubState.fundCarryId,
      amount: left,
      atIso: now.toIso8601String(),
      confirmed: true,
      confirmedBy: actingDisplayName,
      recordedBy: actingDisplayName,
    ));
    _commit();
    return true;
  }

  /// Notes for Hộp thư: the sender hears back on a transfer; members who
  /// have not given yet hear of a deadline within 7 days.
  List<HubNotification> fundNotifications(DateTime now) {
    final out = <HubNotification>[];
    final me = actorPersonIdFor(AppSpace.clan);
    final today = dateOnly(now);
    for (final e in _fundEntries) {
      if (!e.isIn || me.isEmpty || e.personId != me) continue;
      final c = fundCampaignById(e.campaignId);
      if (c == null) continue;
      final v = voidOfFundEntry(e.id);
      if (v != null && !e.confirmed) {
        if (daysBetween(dateOnly(v.at), today) > 14) continue;
        out.add(HubNotification(
          id: 'live_fund_reject_${e.id}',
          space: AppSpace.clan,
          priority: NotificationPriority.p1Action,
          category: NotificationCategory.approval,
          title: appL10n.fundRejectTitle(formatVnd(e.amount)),
          body: '${c.title}: ${v.note}',
          createdAtIso: v.atIso,
          timeLabel: appL10n.fundCheckAgain,
        ));
      } else if (e.confirmed &&
          e.confirmedBy.isNotEmpty &&
          e.confirmedBy != e.recordedBy) {
        if (daysBetween(dateOnly(e.at), today) > 14) continue;
        out.add(HubNotification(
          id: 'live_fund_ok_${e.id}',
          space: AppSpace.clan,
          priority: NotificationPriority.p3Social,
          category: NotificationCategory.approval,
          title: appL10n.fundOkTitle(formatVnd(e.amount)),
          body: appL10n.fundOkBody(c.title, e.confirmedBy),
          createdAtIso: e.atIso,
          timeLabel: appL10n.fundRecorded,
        ));
      }
    }
    for (final c in _fundCampaigns) {
      if (c.closed || c.deadline.isEmpty || hasGivenToFund(c.id, me, name: actingDisplayName)) continue;
      final due = parseDdMmYyyy(c.deadline);
      if (due == null) continue;
      final left = daysBetween(today, due);
      if (left < 0 || left > 7) continue;
      final note = HubNotification(
        id: 'live_fund_due_${c.id}',
        space: AppSpace.clan,
        priority: NotificationPriority.p2Reminder,
        category: NotificationCategory.task,
        title: appL10n.fundDueTitle(c.title),
        body: left == 0
            ? appL10n.fundDueToday
            : appL10n.fundDueInDays(left, c.deadline),
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifDueDate(c.deadline),
      );
      // Đã báo chuyển khoản mà thủ quỹ chưa xác nhận: vẫn nhắc, kèm lời
      // cho biết khoản đó đang chờ, để không chuyển thêm lần nữa.
      out.add(hasPendingFundGift(c.id, me)
          ? note.copyWith(body: appL10n.fundDuePendingBody(c.deadline))
          : note);
    }
    return out;
  }
}
