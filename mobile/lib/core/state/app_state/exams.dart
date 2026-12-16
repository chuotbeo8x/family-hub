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
    final a = award.id.isEmpty
        ? ScholarshipAward.fromJson({
            ...award.toJson(),
            'id': _newUniqueId('aw', _scholarshipAwards.map((x) => x.id)),
          })
        : award;
    _scholarshipAwards.insert(0, a);
    _commit();
    return true;
  }

  bool removeScholarshipAward(String id) {
    if (!canReviewScholarship) return false;
    // A reward already paid from the fund: take that spending back too.
    final a = _scholarshipAwards.where((x) => x.id == id).firstOrNull;
    if (a != null && a.claimed && a.fundEntryId.isNotEmpty) {
      voidFundEntry(a.fundEntryId, reason: appL10n.scholarAwardDelete(a.studentName));
    }
    _scholarshipAwards.removeWhere((a) => a.id == id);
    _commit();
    return true;
  }

  bool updateScholarshipAward(ScholarshipAward updated) {
    if (!canReviewScholarship) return false;
    final idx = _scholarshipAwards.indexWhere((a) => a.id == updated.id);
    if (idx == -1) return false;
    _scholarshipAwards[idx] = updated;
    _commit();
    return true;
  }
}
