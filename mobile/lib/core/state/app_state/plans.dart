part of '../app_state.dart';

/// Kế hoạch và dự án: tạo, chia việc, tiến độ.
extension FamilyHubPlans on FamilyHubState {
  List<FamilyPlan> get plans => List.unmodifiable(_plans);

  List<FamilyPlan> plansForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return _plans.where((p) => p.spaceOwner == target).toList();
  }

  void addPlan(FamilyPlan plan) {
    final p = plan.id.isEmpty
        ? FamilyPlan.fromJson({
            ...plan.toJson(),
            'id': _newUniqueId('plan', _plans.map((x) => x.id)),
          })
        : plan;
    _plans.insert(0, p);
    _commit();
  }

  FamilyPlan createPlanFromTemplate(PlanTemplate t, {DateTime? from}) {
    final now = from ?? hubNow();
    var start = DateTime(now.year, now.month, now.day);
    var end = start.add(Duration(days: t.days));
    var title = t.title;
    if (t.id == 'gio') {
      final next = getNextAnniversary(now);
      if (next != null) {
        end = next.solarDate.toDateTime();
        final s0 = end.subtract(Duration(days: t.days));
        start = s0.isBefore(start) ? start : s0;
        title = appL10n.planTplGioTitleFor(
            next.member.relation, next.member.name);
      }
    }
    String fmt(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    final planId = _newUniqueId('plan_${t.id}', _plans.map((p) => p.id));
    final stepSuffix = planId.substring('plan_${t.id}_'.length);
    final plan = FamilyPlan(
      id: planId,
      title: title,
      startDate: fmt(start),
      endDate: fmt(end),
      leader: '',
      steps: [
        for (var i = 0; i < t.steps.length; i++)
          PlanStep(
            id: 'st_${stepSuffix}_$i',
            title: t.steps[i],
            dueDate: fmt(FamilyHubState._templateStepDue(t, i, start, end)),
          ),
      ],
      spaceOwner:
          _activeSpace == AppSpace.personal ? AppSpace.family : _activeSpace,
    );
    addPlan(plan);
    return plan;
  }

  void updatePlan(FamilyPlan updated) {
    final idx = _plans.indexWhere((p) => p.id == updated.id);
    if (idx != -1) {
      _plans[idx] = updated;
      _commit();
    }
  }

  void removePlan(String id) {
    _plans.removeWhere((p) => p.id == id);
    _commit();
  }

  /// Plan steps due today or overdue, not done, of plans still running.
  List<(FamilyPlan, PlanStep)> planStepsDue(
      {AppSpace? spaceFilter, DateTime? now}) {
    final t0 = now ?? hubNow();
    final today = DateTime(t0.year, t0.month, t0.day);
    final out = <(FamilyPlan, PlanStep)>[];
    for (final p in _plans) {
      if (p.closed || (spaceFilter != null && p.spaceOwner != spaceFilter))
        continue;
      for (final st in p.steps) {
        final d = FamilyHubState.parseDdMmYyyy(st.dueDate);
        if (!st.done && d != null && !d.isAfter(today)) out.add((p, st));
      }
    }
    out.sort((a, b) =>
        FamilyHubState.parseDdMmYyyy(a.$2.dueDate)!.compareTo(FamilyHubState.parseDdMmYyyy(b.$2.dueDate)!));
    return out;
  }

  /// Plans still running vs finished (closed by hand, or past their end
  /// with every step done).
  bool isPlanFinished(FamilyPlan p, [DateTime? now]) {
    if (p.closed) return true;
    final t0 = now ?? hubNow();
    final end = FamilyHubState.parseDdMmYyyy(p.endDate);
    return end != null &&
        end.isBefore(DateTime(t0.year, t0.month, t0.day)) &&
        p.steps.isNotEmpty &&
        p.completedSteps == p.steps.length;
  }

  bool canEditPlan(FamilyPlan p) => canAddTaskIn(p.spaceOwner);

  void setPlanClosed(String planId, bool closed) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1 || !canEditPlan(_plans[idx])) return;
    _plans[idx] = _plans[idx].copyWith(closed: closed);
    _commit();
  }

  void updatePlanStep(String planId, PlanStep step) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1) return;
    final plan = _plans[idx];
    _plans[idx] = plan.copyWith(
        steps: [for (final s in plan.steps) s.id == step.id ? step : s]);
    _commit();
  }

  /// Moves a step up (-1) or down (+1).
  void movePlanStep(String planId, String stepId, int delta) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1) return;
    final steps = [..._plans[idx].steps];
    final i = steps.indexWhere((s) => s.id == stepId);
    final j = i + delta;
    if (i == -1 || j < 0 || j >= steps.length) return;
    final tmp = steps[i];
    steps[i] = steps[j];
    steps[j] = tmp;
    _plans[idx] = _plans[idx].copyWith(steps: steps);
    _commit();
  }

  /// Spends money for a plan: written to Thu chi (family/personal) or to
  /// a Quỹ họ round (clan, treasurer only), and added to "Đã chi".
  bool recordPlanExpense(String planId,
      {required int amount, required String title, String? campaignId}) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1 || amount <= 0) return false;
    final plan = _plans[idx];
    final label =
        title.trim().isEmpty ? plan.title : '${title.trim()} (${plan.title})';
    if (plan.spaceOwner == AppSpace.clan) {
      if (campaignId == null) return false;
      final e = recordFundExpense(
          campaignId: campaignId, title: label, amount: amount);
      if (e == null) return false;
    } else {
      final now = hubNow();
      addExpense(ExpenseRecord(
        id: _newUniqueId('exp_plan', _expenses.map((e) => e.id)),
        title: label,
        amount: amount,
        category: 'Kế hoạch',
        isShared: plan.spaceOwner == AppSpace.family,
        date:
            '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}',
        spaceOwner: plan.spaceOwner,
      ));
    }
    final i2 = _plans.indexWhere((p) => p.id == planId);
    _plans[i2] = _plans[i2].copyWith(spentVnd: _plans[i2].spentVnd + amount);
    _commit();
    return true;
  }

  void togglePlanStep(String planId, String stepId) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1) return;
    final plan = _plans[idx];
    final nextSteps = plan.steps
        .map((s) => s.id == stepId ? s.copyWith(done: !s.done) : s)
        .toList();
    _plans[idx] = plan.copyWith(steps: nextSteps);
    _commit();
  }

  void addPlanStep(String planId, PlanStep step) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1) return;
    final plan = _plans[idx];
    _plans[idx] = plan.copyWith(steps: [...plan.steps, step]);
    _commit();
  }

  void removePlanStep(String planId, String stepId) {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx == -1) return;
    final plan = _plans[idx];
    _plans[idx] = plan.copyWith(
      steps: plan.steps.where((s) => s.id != stepId).toList(),
    );
    _commit();
  }
}
