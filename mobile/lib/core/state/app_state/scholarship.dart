part of '../app_state.dart';

/// Khuyến học: đợt xét, tổng hợp, nộp hồ sơ.
extension FamilyHubScholarship on FamilyHubState {
  /// Newest school year first.
  List<ScholarshipRound> get scholarshipRounds => [..._scholarshipRounds]
    ..sort((a, b) => b.schoolYear.compareTo(a.schoolYear));

  ScholarshipRound? get openScholarshipRound =>
      scholarshipRounds.where((r) => !r.closed).firstOrNull;

  ScholarshipRound? scholarshipRoundById(String id) =>
      _scholarshipRounds.where((r) => r.id == id).firstOrNull;

  /// The round of an award: by id, else by school year (older saves).
  ScholarshipRound? roundOfAward(ScholarshipAward a) =>
      scholarshipRoundById(a.roundId) ??
      _scholarshipRounds.where((r) => r.schoolYear == a.schoolYear).firstOrNull;

  List<ScholarshipAward> awardsInRound(String roundId) => _scholarshipAwards
      .where((a) =>
          a.spaceOwner == AppSpace.clan && roundOfAward(a)?.id == roundId)
      .toList();

  /// Awards matching no round (school years without one).
  List<ScholarshipAward> get awardsWithoutRound => _scholarshipAwards
      .where((a) => a.spaceOwner == AppSpace.clan && roundOfAward(a) == null)
      .toList();

  ({int awarded, int waiting, int count}) scholarshipTotals(String roundId) {
    var awarded = 0, waiting = 0;
    final list = awardsInRound(roundId);
    for (final a in list) {
      if (a.claimed) {
        awarded += a.rewardAmount;
      } else {
        waiting += a.rewardAmount;
      }
    }
    return (awarded: awarded, waiting: waiting, count: list.length);
  }

  bool saveScholarshipRound(ScholarshipRound r) {
    if (!canReviewScholarship) return false;
    final round = r.id.isEmpty
        ? ScholarshipRound.fromJson({
            ...r.toJson(),
            'id': _newUniqueId('sr', _scholarshipRounds.map((x) => x.id)),
          })
        : r;
    final i = _scholarshipRounds.indexWhere((x) => x.id == round.id);
    if (i == -1) {
      _scholarshipRounds.add(round);
    } else {
      _scholarshipRounds[i] = round;
    }
    // Hồ sơ nộp trước khi có đợt (bản cũ cho nộp khi chưa mở đợt): còn chờ
    // và cùng năm học thì gắn vào đợt vừa mở để ban thấy trong đợt.
    if (!round.closed) {
      for (var k = 0; k < _scholarshipSubmissions.length; k++) {
        final sub = _scholarshipSubmissions[k];
        if (sub.roundId.isEmpty &&
            sub.status == 'pending' &&
            sub.schoolYear == round.schoolYear) {
          _scholarshipSubmissions[k] = sub.copyWith(roundId: round.id);
        }
      }
    }
    _commit();
    return true;
  }

  List<ScholarshipSubmission> get scholarshipSubmissions {
    final list = [..._scholarshipSubmissions]
      ..sort((a, b) => b.submittedAtIso.compareTo(a.submittedAtIso));
    return list;
  }

  List<ScholarshipSubmission> get pendingScholarships =>
      scholarshipSubmissions.where((s) => s.status == 'pending').toList();

  /// What the acting person sent (to follow and resubmit).
  List<ScholarshipSubmission> get myScholarshipSubmissions {
    final actor = actorPersonIdFor(AppSpace.clan);
    return scholarshipSubmissions
        .where((s) => s.submittedById.isNotEmpty
            ? s.submittedById == actor
            : s.submittedBy == actingDisplayName)
        .toList();
  }

  /// The scholarship board: clan admins and editors.
  bool get canReviewScholarship => hasClanDuty(ClanDuty.scholarship);

  /// Mở sẵn một đợt nhận hồ sơ (không cần quyền ban) cho test.
  @visibleForTesting
  void openScholarshipRoundForTest({String schoolYear = '2026-2027'}) {
    _scholarshipRounds.add(ScholarshipRound(
      id: _newUniqueId('sr', _scholarshipRounds.map((x) => x.id)),
      schoolYear: schoolYear,
    ));
    _commit();
  }

  /// Thêm thẳng một hồ sơ (dữ liệu bản cũ chưa gắn đợt) cho test.
  @visibleForTesting
  void addScholarshipSubmissionForTest(ScholarshipSubmission sub) {
    _scholarshipSubmissions.add(sub);
    _commit();
  }

  /// Vì sao chưa nộp thành tích được lúc này: chưa mở đợt, hoặc đợt đã hết
  /// hạn nộp. Null khi đang nhận hồ sơ.
  String? scholarshipSubmitClosedReason({DateTime? now}) {
    final round = openScholarshipRound;
    if (round == null) return appL10n.scholarNoRoundThisYear;
    final d = now ?? hubNow();
    final due = FamilyHubState.parseDdMmYyyy(round.deadline);
    if (due != null && DateTime(d.year, d.month, d.day).isAfter(due)) {
      return appL10n.scholarRoundClosed(round.schoolYear, round.deadline);
    }
    return null;
  }

  /// Why a submission cannot be sent now, or null when it can: the open
  /// round's deadline has passed, or the same person already has this
  /// achievement waiting or approved in the round.
  String? scholarshipBlockReason({
    required String studentName,
    String personId = '',
    String category = '',
    DateTime? now,
  }) {
    if (studentName.trim().isEmpty) return appL10n.scholarPickPerson;
    // Chỉ nhận hồ sơ khi có đợt đang mở và còn hạn.
    final closed = scholarshipSubmitClosedReason(now: now);
    if (closed != null) return closed;
    final round = openScholarshipRound!;
    final year = round.schoolYear;
    final same = _scholarshipSubmissions.any((x) =>
        x.status != 'rejected' &&
        (personId.isNotEmpty
            ? x.personId == personId
            : x.studentName == studentName.trim()) &&
        x.category == category &&
        (x.roundId == round.id ||
            (x.roundId.isEmpty && x.schoolYear == year)));
    if (same)
      return appL10n.scholarAlreadySubmitted(studentName.trim());
    return null;
  }

  String nextScholarshipSubmissionId() {
    final uid = _authAccount.cloudUid?.trim() ?? '';
    final prefix = (isClanCloudBound && uid.isNotEmpty) ? 'sub_$uid' : 'ss';
    return _newUniqueId(prefix, _scholarshipSubmissions.map((s) => s.id));
  }

  /// Null when [scholarshipBlockReason] says no.
  ScholarshipSubmission? submitScholarship({
    String? id,
    required String studentName,
    String personId = '',
    required String achievement,
    String schoolYear = '',
    String category = '',
    String? photoPath,
  }) {
    if (scholarshipBlockReason(
            studentName: studentName, personId: personId, category: category) !=
        null) {
      return null;
    }
    final round = openScholarshipRound;
    final sub = ScholarshipSubmission(
      id: (id != null && id.isNotEmpty) ? id : nextScholarshipSubmissionId(),
      studentName: studentName.trim(),
      personId: personId,
      achievement: achievement.trim(),
      schoolYear: schoolYear.trim().isNotEmpty
          ? normalizeSchoolYear(schoolYear)
          : (round?.schoolYear ?? schoolYearOf(hubNow())),
      photoPath: photoPath,
      submittedBy: actingDisplayName,
      submittedById: actorPersonIdFor(AppSpace.clan),
      submittedAtIso: hubNow().toIso8601String(),
      category: category,
      roundId: round?.id ?? '',
    );
    _scholarshipSubmissions.add(sub);
    _commit();
    return sub;
  }

  /// A returned submission, fixed and sent again by whoever sent it.
  bool resubmitScholarship(String id,
      {required String achievement,
      required String category,
      String? photoPath}) {
    final i = _scholarshipSubmissions.indexWhere((x) => x.id == id);
    if (i == -1) return false;
    final sub = _scholarshipSubmissions[i];
    if (sub.status != 'rejected' ||
        !myScholarshipSubmissions.any((x) => x.id == id)) {
      return false;
    }
    // The round has been closed: too late to send again.
    if (scholarshipRoundById(sub.roundId)?.closed ?? false) return false;
    _scholarshipSubmissions[i] = sub.copyWith(
      achievement: achievement.trim(),
      category: category,
      photoPath: photoPath,
      clearPhoto: photoPath == null,
      status: 'pending',
      reviewNote: '',
      submittedAtIso: hubNow().toIso8601String(),
    );
    _commit();
    return true;
  }
}
