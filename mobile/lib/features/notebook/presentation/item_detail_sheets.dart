import 'package:flutter/material.dart';
import '../../care/presentation/health_screens.dart' show showMedicineGroupDetail;
import '../../education/presentation/education_screens.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../members/presentation/member_profile_screen.dart';
import 'health_study_forms.dart';
import '../../events/presentation/invitation_screens.dart';
import 'tasks_plans_views.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';

// Tapping an item opens its detail first; Sửa / Xoá live inside.
// Shared by Sổ tay, Hôm nay and the member profile.

/// "Người uống" line that opens the person's profile when we know them.
HubDetailLine _personLine(
  BuildContext context,
  FamilyHubState state,
  IconData icon,
  String label,
  String name,
) {
  final pid = state.personIdForName(name);
  return HubDetailLine(
    icon,
    label,
    name.isEmpty ? context.l10n.commonNotChosen : name,
    onTap: pid == null ? null : () => openMemberProfile(context, pid),
  );
}

void showMedicineDetail(
  BuildContext context,
  FamilyHubState state,
  MedicineDose dose,
) =>
    showMedicineGroupDetail(context, state, dose);

void showVaccineDetail(
  BuildContext context,
  FamilyHubState state,
  VaccineShot shot,
) {
  showHubDetailSheet(
    context,
    icon: Icons.vaccines_rounded,
    accent: AppTheme.primaryEmerald,
    title: shot.name,
    subtitle: shot.completed ? context.l10n.notebookVaccinated : context.l10n.notebookNotVaccinated,
    lines: [
      _personLine(context, state, Icons.person_outline_rounded, context.l10n.notebookVaccinee,
          shot.memberName),
      HubDetailLine(Icons.event_outlined, context.l10n.notebookVaccineDate, shot.scheduledDate),
    ],
    note: shot.clinicNote,
    primaryLabel: shot.completed ? context.l10n.calendarMarkNotVaccinated : context.l10n.notebookVaccinated,
    primaryIcon:
        shot.completed ? Icons.undo_rounded : Icons.check_circle_outline_rounded,
    onPrimary: state.canEditHealth(shot.spaceOwner) ? () => state.toggleVaccine(shot.id) : null,
    onEdit: state.canEditHealth(shot.spaceOwner) ? () => showVaccineEditor(context, state, existing: shot) : null,
    onDelete: !state.canEditHealth(shot.spaceOwner)
        ? null
        : () => deleteWithUndo(
              context,
              state: state,
              message: context.l10n.notebookVaccineDeleted,
              delete: () => state.removeVaccine(shot.id),
            ),
  );
}

void showExamDetail(
  BuildContext context,
  FamilyHubState state,
  ExamSchedule exam,
) {
  showHubDetailSheet(
    context,
    icon: Icons.school_rounded,
    accent: AppTheme.accentIndigo,
    title: exam.title,
    lines: [
      _personLine(context, state, Icons.person_outline_rounded, context.l10n.notebookStudent,
          exam.studentName),
      HubDetailLine(Icons.event_outlined, context.l10n.eduExamDate, exam.examDate),
    ],
    note: exam.notes,
    onEdit: () => showExamForm(context, existing: exam),
    onDelete: () => deleteWithUndo(
      context,
      state: state,
      message: context.l10n.notebookExamDeleted,
      delete: () => state.removeExamSchedule(exam.id),
    ),
  );
}

void showTaskDetail(
  BuildContext context,
  FamilyHubState state,
  HouseholdTask task,
) {
  final now = hubNow();
  final doneNow = task.isCompletedAt(now);
  final group = state.taskGroup(task, now);
  final assignees = state.resolveMemberNames(task.assigneeIds, task.assignee);
  final firstAssigneeId =
      task.assigneeIds.isEmpty ? null : task.assigneeIds.first;
  final firstPid = firstAssigneeId == null
      ? state.personIdForName(task.assignee)
      : (state.spaceMemberForPerson(firstAssigneeId)?.effectivePersonId ??
          state.personIdForName(assignees));
  String when(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return '';
    return '${formatDdMm(d)} ${formatHhMm(d.hour, d.minute)}';
  }
  final canEdit = state.canEditTask(task);
  final canComplete = state.canCompleteTask(task, now: now);
  final lockedUntilDue = state.isTaskLockedUntilDueDate(task, now: now);
  final nextDue = task.nextOccurrence(now, parseDdMmYyyy(task.dueDate));
  showHubDetailSheet(
    context,
    icon: Icons.task_alt_rounded,
    accent: group == TaskGroup.overdue ? AppTheme.loveRose : AppTheme.accentTeal,
    title: task.title,
    subtitle: doneNow ? context.l10n.adminDone : (group == TaskGroup.overdue ? context.l10n.commonOverdue : null),
    tags: [
      if (group == TaskGroup.overdue) context.l10n.commonOverdue,
      task.spaceOwner.shortLabel,
      task.category,
    ],
    lines: [
      HubDetailLine(
        Icons.person_outline_rounded,
        context.l10n.notebookAssignee,
        assignees.isEmpty ? context.l10n.commonUnassigned : assignees,
        onTap: firstPid == null
            ? null
            : () => openMemberProfile(context, firstPid),
      ),
      if (task.recurrence == 'Một lần') // l10n-ignore: saved value
        HubDetailLine(Icons.event_rounded, context.l10n.financeBillDue,
            task.hasDue
                ? (task.dueTime != null ? context.l10n.notebookDueAt(task.dueDate, task.dueTime!) : task.dueDate)
                : context.l10n.commonNoDue)
      else
        HubDetailLine(Icons.event_repeat_rounded, context.l10n.eduRepeat, task.scheduleSummary),
      if (task.remindBefore != null && task.dueTime != null)
        HubDetailLine(Icons.notifications_active_outlined, context.l10n.commonRemind,
            task.remindBefore == 0 ? context.l10n.commonOnTime : context.l10n.commonRemindBeforeDuration(remindLabel(task.remindBefore!, context.l10n))),
      if (!canComplete &&
          lockedUntilDue &&
          state.hasTaskCompletionPermission(task))
        HubDetailLine(
          Icons.lock_outline_rounded,
          context.l10n.taskGroupUpcoming,
          nextDue != null
              ? context.l10n.taskLockedUntilDueDate(formatDdMm(nextDue))
              : context.l10n.taskLockedUntilDueHint,
        ),
      if (task.createdByName.isNotEmpty)
        HubDetailLine(Icons.assignment_ind_outlined, context.l10n.notebookAssigner, task.createdByName),
      for (final h in task.history.take(5))
        HubDetailLine(Icons.check_rounded, context.l10n.applianceDidIt, '${h.byName} · ${when(h.atIso)}'),
    ],
    note: task.note,
    primaryLabel: !canComplete ? null : (doneNow ? context.l10n.calendarMarkNotDone : context.l10n.commonMarkDone),
    primaryIcon: doneNow ? Icons.undo_rounded : Icons.check_circle_rounded,
    onPrimary: canComplete ? () => state.toggleTaskCompleted(task.id) : null,
    secondaryLabel: context.l10n.commonInviteJoin,
    secondaryIcon: Icons.group_add_rounded,
    onSecondary: () => startInvitation(
      context,
      space: task.spaceOwner == AppSpace.clan ? AppSpace.clan : AppSpace.family,
      title: task.title,
      date: parseDdMmYyyy(task.dueDate),
    ),
    onEdit: canEdit ? () => openTaskForm(context, state, existing: task) : null,
    onDelete: !(canEdit && state.canDeleteRecords(task.spaceOwner))
        ? null
        : () => deleteWithUndo(
              context,
              state: state,
              message: context.l10n.notebookTaskDeleted,
              delete: () => state.removeTask(task.id),
            ),
  );
}

/// "15 phút", "1 giờ", "1 ngày".
String remindLabel(int minutes, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  if (minutes >= 1440 && minutes % 1440 == 0) return t.commonDaysCount(minutes ~/ 1440);
  if (minutes >= 60 && minutes % 60 == 0) return t.commonHoursCount(minutes ~/ 60);
  return t.commonMinutesCount(minutes);
}
