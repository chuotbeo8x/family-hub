part of '../app_state.dart';

/// Lịch thi và giấy khen: lọc theo không gian, thêm, sửa, xoá.
extension FamilyHubExams on FamilyHubState {
  List<ExamSchedule> get examSchedules => List.unmodifiable(_examSchedules);
  List<ExamSchedule> examsForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _examSchedules.where((e) => e.spaceOwner == target).toList();
  }

  List<ScholarshipAward> get scholarshipAwards =>
      List.unmodifiable(_scholarshipAwards);
  List<ScholarshipAward> scholarshipsForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _scholarshipAwards.where((a) => a.spaceOwner == target).toList();
  }

  void addExamSchedule(ExamSchedule exam) {
    if (!canEditStudy(exam.spaceOwner)) return;
    final next = exam.id.isEmpty
        ? ExamSchedule.fromJson({
            ...exam.toJson(),
            'id': _newUniqueId('ex', _examSchedules.map((e) => e.id)),
          })
        : exam;
    _examSchedules.insert(0, next);
    _commit();
  }

  void updateExamSchedule(ExamSchedule updated) {
    final idx = _examSchedules.indexWhere((e) => e.id == updated.id);
    if (idx == -1) return;
    if (!canEditStudy(_examSchedules[idx].spaceOwner) ||
        !canEditStudy(updated.spaceOwner)) {
      return;
    }
    _examSchedules[idx] = updated;
    _commit();
  }

  void removeExamSchedule(String id) {
    final idx = _examSchedules.indexWhere((e) => e.id == id);
    if (idx == -1 || !canEditStudy(_examSchedules[idx].spaceOwner)) return;
    _examSchedules.removeAt(idx);
    _commit();
  }

  /// The board writes straight onto the golden board (no submission).
  bool addScholarshipAward(ScholarshipAward award) {
    if (!canReviewScholarship) return false;
    if (award.studentName.trim().isEmpty || award.rewardAmount < 0) {
      return false;
    }
    final normIds = [
      for (final mid in award.memberIds)
        canonicalPersonIdOf(mid, space: AppSpace.clan),
    ].where((x) => x.isNotEmpty).toSet().toList();
    final normalized = award.copyWith(
      studentName: award.studentName.trim(),
      achievement: award.achievement.trim(),
      schoolYear: normalizeSchoolYear(award.schoolYear),
      memberIds: normIds,
    );
    final a = normalized.id.isEmpty
        ? ScholarshipAward.fromJson({
            ...normalized.toJson(),
            'id': _newUniqueId('aw', _scholarshipAwards.map((x) => x.id)),
            'spaceOwner': AppSpace.clan.name,
          })
        : (normalized.spaceOwner == AppSpace.clan
            ? normalized
            : ScholarshipAward.fromJson({
                ...normalized.toJson(),
                'spaceOwner': AppSpace.clan.name,
              }));
    _scholarshipAwards.insert(0, a);
    _commit();
    return true;
  }

  bool removeScholarshipAward(String id) {
    if (!canReviewScholarship) return false;
    final idx = _scholarshipAwards.indexWhere((x) => x.id == id);
    if (idx == -1) return false;
    // A reward already paid from the fund: take that spending back too.
    final a = _scholarshipAwards[idx];
    if (a.claimed && a.fundEntryId.isNotEmpty) {
      final target = fundEntryById(a.fundEntryId);
      if (target != null &&
          !target.isVoid &&
          !isFundEntryVoided(a.fundEntryId)) {
        final voided = _voidFundEntryInternal(
          a.fundEntryId,
          reason: appL10n.scholarAwardDelete(a.studentName),
          allowScholarship: true,
        );
        if (voided == null) return false;
      }
    }
    _scholarshipAwards.removeAt(idx);
    _commit();
    return true;
  }

  bool updateScholarshipAward(ScholarshipAward updated) {
    if (!canReviewScholarship) return false;
    final idx = _scholarshipAwards.indexWhere((a) => a.id == updated.id);
    if (idx == -1) return false;
    if (updated.studentName.trim().isEmpty || updated.rewardAmount < 0) {
      return false;
    }
    final existing = _scholarshipAwards[idx];
    final lockPaid = existing.claimed && existing.fundEntryId.isNotEmpty;
    final normIds = [
      for (final mid in updated.memberIds)
        canonicalPersonIdOf(mid, space: AppSpace.clan),
    ].where((x) => x.isNotEmpty).toSet().toList();
    final next = updated.copyWith(
      studentName: updated.studentName.trim(),
      achievement: updated.achievement.trim(),
      schoolYear: normalizeSchoolYear(updated.schoolYear),
      memberIds: normIds,
      rewardAmount: lockPaid ? existing.rewardAmount : updated.rewardAmount,
      claimed: lockPaid ? existing.claimed : updated.claimed,
      fundEntryId: lockPaid ? existing.fundEntryId : updated.fundEntryId,
    );
    _scholarshipAwards[idx] = next.spaceOwner == AppSpace.clan
        ? next
        : ScholarshipAward.fromJson({
            ...next.toJson(),
            'spaceOwner': AppSpace.clan.name,
          });
    _commit();
    return true;
  }
}
