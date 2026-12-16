part of '../app_state.dart';

/// Bảng việc gấp trên Hôm nay và giấy tờ sắp hết hạn.
extension FamilyHubUrgent on FamilyHubState {
  // --- Hạn giấy tờ
  /// Papers expiring within 90 days (or already expired), soonest first.
  /// Things already late, for the "Cần làm ngay" box on Hôm nay:
  /// forgotten doses, overdue tasks, plan steps, bills, installments,
  /// expired papers. [space] null = every space.
  List<({String kind, String id, String title, String detail})> urgentNow(
      {AppSpace? space, DateTime? now}) {
    final t = now ?? hubNow();
    bool inSpace(AppSpace s) => space == null || s == space;
    final out = <({String kind, String id, String title, String detail})>[];
    for (final d in missedDoses(now: t)) {
      if (!inSpace(d.spaceOwner)) continue;
      out.add((
        kind: 'dose',
        id: '${d.alarmId}',
        title: appL10n.urgentDoseTitle(d.memberName, d.title),
        detail: appL10n.urgentDoseDetail(d.timeLabel)
      ));
    }
    for (final task in overdueTasks(now: t)) {
      if (!inSpace(task.spaceOwner)) continue;
      final due = parseDdMmYyyy(task.dueDate);
      final dueLabel = due != null ? formatDdMm(due) : task.dueDate;
      out.add((
        kind: 'task',
        id: task.id,
        title: task.title,
        detail: appL10n.urgentOverdueOn(
            dueLabel, resolveMemberNames(task.assigneeIds, task.assignee))
      ));
    }
    final today = dateOnly(t);
    for (final (plan, step) in planStepsDue(now: t)) {
      if (!inSpace(plan.spaceOwner)) continue;
      final d = parseDdMmYyyy(step.dueDate)!;
      if (!d.isBefore(today)) continue;
      out.add((
        kind: 'pstep',
        id: plan.id,
        title: step.title,
        detail: appL10n.urgentOverdueOn(formatDdMm(d), plan.title)
      ));
    }
    for (final b in billsDue(now: t, days: -1)) {
      if (!inSpace(b.bill.spaceOwner)) continue;
      out.add((
        kind: 'bill',
        id: b.bill.id,
        title: appL10n.urgentNotPaid(b.bill.title),
        detail: appL10n.notifOverdueDays(-b.daysLeft)
      ));
    }
    if (inSpace(AppSpace.family)) {
      for (final f in _schoolFees.where((f) => !f.paid)) {
        final d = parseDdMmYyyy(f.dueDate);
        if (d == null || !d.isBefore(today)) continue;
        out.add((
          kind: 'fee',
          id: f.id,
          title: appL10n.urgentNotPaid(f.title),
          detail: appL10n.urgentOverdueDaysWho(
              daysBetween(d, today), spaceMemberNameById(f.personId)),
        ));
      }
    }
    for (final l in loansDue(now: t, days: -1)) {
      if (!inSpace(l.loan.spaceOwner)) continue;
      out.add((
        kind: 'loan',
        id: l.loan.id,
        title: l.loan.isLend
            ? appL10n.urgentLendNotPaid(l.loan.lender)
            : appL10n.urgentLoanNotPaid(l.loan.title),
        detail: appL10n.notifOverdueDays(-l.daysLeft)
      ));
    }
    // Driving with an expired inspection or insurance gets fined.
    for (final d in vehicleDeadlines(now: t)) {
      if (d.daysLeft >= 0 || !inSpace(d.space)) continue;
      out.add((
        kind: 'asset',
        id: d.assetId,
        title: '${d.what}: ${d.assetName}',
        detail: FamilyHubState.deadlineText(d)
      ));
    }
    if (PlatformCapabilities.canAccessVault) {
      for (final e in expiringDocs(t, space)) {
        if (e.daysLeft >= 0) continue;
        out.add((
          kind: 'doc',
          id: e.doc.id,
          title: appL10n.urgentDocExpired(e.doc.title),
          detail: appL10n.urgentDocExpiredOn(e.doc.expiryDate)
        ));
      }
    }
    return out;
  }

  List<({VaultDocument doc, int daysLeft})> expiringDocs(
      [DateTime? now, AppSpace? space]) {
    final at = now ?? hubNow();
    final today = dateOnly(at);
    final out = <({VaultDocument doc, int daysLeft})>[];
    for (final d in _vaultDocs) {
      final docSpace = ownerCodeToSpace(d.spaceOwner);
      if (space != null && docSpace != space) continue;
      if (!canAccessSharedVault(docSpace)) continue;
      final exp = parseDdMmYyyy(d.expiryDate);
      if (exp == null) continue;
      final left = daysBetween(today, exp);
      if (left <= docExpiryRemindDays.first) out.add((doc: d, daysLeft: left));
    }
    out.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    return out;
  }
}
