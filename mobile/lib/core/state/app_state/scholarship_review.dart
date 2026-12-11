part of '../app_state.dart';

/// Khuyến học: duyệt hồ sơ, rút hồ sơ, trao thưởng, ghi lễ trao.
extension FamilyHubScholarshipReview on FamilyHubState {
  /// Approve puts the student on the golden board with [reward];
  /// reject keeps the reason. Either way the sender is told.
  bool reviewScholarship(String id,
      {required bool approve, int reward = 0, String note = ''}) {
    if (!canReviewScholarship) return false;
    final i = _scholarshipSubmissions.indexWhere((x) => x.id == id);
    if (i == -1 || _scholarshipSubmissions[i].status != 'pending') return false;
    final sub = _scholarshipSubmissions[i];
    _scholarshipSubmissions[i] =
        sub.withStatus(approve ? 'approved' : 'rejected', note.trim());
    final awardId = 'aw_${sub.id}';
    if (approve) {
      _scholarshipAwards.insert(
        0,
        ScholarshipAward(
          id: awardId,
          studentName: sub.studentName,
          achievement: sub.achievement,
          schoolYear: sub.schoolYear,
          rewardAmount: reward,
          claimed: false,
          spaceOwner: AppSpace.clan,
          memberIds: sub.personId.isEmpty ? const [] : [sub.personId],
          roundId: sub.roundId,
          category: sub.category,
          photoPath: sub.photoPath,
        ),
      );
      final srcPhoto = sub.photoPath;
      final media = mediaService;
      final cid = cloudClanId;
      if (srcPhoto != null &&
          srcPhoto.trim().isNotEmpty &&
          media != null &&
          isClanCloudBound &&
          cid != null &&
          cid.isNotEmpty &&
          !isExploreMode) {
        unawaited(_copyScholarshipPhotoToAward(
          awardId: awardId,
          sourceRef: srcPhoto,
          clanId: cid,
          media: media,
        ));
      }
    }
    final now = hubNow();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    _savedNotifications.insert(
      0,
      HubNotification(
        id: 'notif_sch_${sub.id}_${now.microsecondsSinceEpoch}',
        space: AppSpace.clan,
        priority: approve
            ? NotificationPriority.p3Social
            : NotificationPriority.p2Reminder,
        category: NotificationCategory.approval,
        title: approve
            ? appL10n.scholarApprovedTitle(sub.studentName)
            : appL10n.scholarReturnedTitle(sub.studentName),
        body: approve
            ? (reward > 0
                ? appL10n.scholarApprovedReward(sub.title, formatVnd(reward))
                : sub.title)
            : (note.trim().isEmpty
                ? appL10n.scholarReturnedBody
                : appL10n.scholarReturnedBodyReason(note.trim())),
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifTimeToday('$hh:$mm'),
      ),
    );
    _commit();
    return true;
  }

  Future<void> _copyScholarshipPhotoToAward({
    required String awardId,
    required String sourceRef,
    required String clanId,
    required CloudMediaService media,
  }) async {
    try {
      final copiedRef = await media.copyOrReuploadRef(
        sourceRef,
        targetSpaceScope: 'clan',
        targetSpaceId: clanId,
        targetCategory: 'scholarship',
        targetRecordId: awardId,
        fieldName: 'photoPath',
        isExploreMode: isExploreMode,
      );
      if (copiedRef == sourceRef) return;
      final idx = _scholarshipAwards.indexWhere((a) => a.id == awardId);
      if (idx == -1) return;
      if (_scholarshipAwards[idx].photoPath != sourceRef) return;
      _scholarshipAwards[idx] =
          _scholarshipAwards[idx].copyWith(photoPath: copiedRef);
      _commit();
    } catch (_) {}
  }

  /// The sender takes back a submission not yet reviewed.
  bool withdrawScholarship(String id) {
    final sub = _scholarshipSubmissions.where((x) => x.id == id).firstOrNull;
    if (sub == null ||
        sub.status != 'pending' ||
        !myScholarshipSubmissions.any((x) => x.id == id)) {
      return false;
    }
    _scholarshipSubmissions.removeWhere((x) => x.id == id);
    _commit();
    return true;
  }

  /// Why the reward cannot be handed over through the fund now.
  String? awardBlockReason(ScholarshipAward a) {
    final campaign = fundCampaignById(roundOfAward(a)?.fundCampaignId ?? '');
    if (campaign == null || a.rewardAmount <= 0) return null;
    if (campaign.closed)
      return appL10n.scholarFundClosed(campaign.title);
    return null;
  }

  /// "Lễ trao thưởng" within 3 days, for the family of each student still
  /// to be awarded.
  List<HubNotification> scholarshipCeremonyNotes(DateTime now) {
    final out = <HubNotification>[];
    final me = actorPersonIdFor(AppSpace.clan);
    final today = DateTime(now.year, now.month, now.day);
    for (final r in _scholarshipRounds) {
      final day = FamilyHubState.parseDdMmYyyy(r.awardDate);
      if (day == null) continue;
      final left = day.difference(today).inDays;
      if (left < 0 || left > 3) continue;
      final mine = awardsInRound(r.id).where((a) {
        if (a.claimed) return false;
        if (a.memberIds.contains(me)) return true;
        final sub = _scholarshipSubmissions
            .where((x) => 'aw_${x.id}' == a.id)
            .firstOrNull;
        return sub != null && sub.submittedById == me;
      }).toList();
      if (mine.isEmpty) continue;
      out.add(HubNotification(
        id: 'live_scholar_day_${r.id}',
        space: AppSpace.clan,
        priority: NotificationPriority.p2Reminder,
        category: NotificationCategory.task,
        title: left == 0
            ? appL10n.scholarCeremonyToday
            : appL10n.scholarCeremonyInDays(left),
        body: appL10n.scholarCeremonyBody(
            mine.map((a) => a.studentName).toSet().join(', '), r.awardDate),
        createdAtIso: now.toIso8601String(),
        timeLabel: r.awardDate,
      ));
    }
    return out;
  }

  /// Hands the reward over: logged as an expense of the round's fund
  /// campaign (when it has one), so the clan fund balance follows.
  bool markScholarshipAwarded(String id) {
    if (!canReviewScholarship) return false;
    final i = _scholarshipAwards.indexWhere((a) => a.id == id);
    if (i == -1 || _scholarshipAwards[i].claimed) return false;
    final a = _scholarshipAwards[i];
    if (awardBlockReason(a) != null) return false;
    final campaign = roundOfAward(a)?.fundCampaignId ?? '';
    var entryId = '';
    if (campaign.isNotEmpty &&
        a.rewardAmount > 0 &&
        fundCampaignById(campaign) != null) {
      entryId = recordFundExpense(
            campaignId: campaign,
            title: appL10n.scholarAwardExpense(a.studentName, a.title),
            amount: a.rewardAmount,
          )?.id ??
          '';
    }
    _scholarshipAwards[i] = a.copyWith(claimed: true, fundEntryId: entryId);
    _commit();
    return true;
  }

  /// Undoes [markScholarshipAwarded]; the fund expense is cancelled with
  /// an adjusting entry (the ledger never deletes).
  bool undoScholarshipAwarded(String id) {
    if (!canReviewScholarship) return false;
    final i = _scholarshipAwards.indexWhere((a) => a.id == id);
    if (i == -1 || !_scholarshipAwards[i].claimed) return false;
    final a = _scholarshipAwards[i];
    if (a.fundEntryId.isNotEmpty) {
      voidFundEntry(a.fundEntryId,
          reason: appL10n.scholarAwardUndo(a.studentName));
    }
    _scholarshipAwards[i] = a.copyWith(claimed: false, fundEntryId: '');
    _commit();
    return true;
  }
}
