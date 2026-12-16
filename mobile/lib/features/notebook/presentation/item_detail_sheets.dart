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
  showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: 520,
    sheetMaxWidth: HubBreakpoints.maxFormWidth,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetCtx) => AnimatedBuilder(
      animation: state,
      builder: (liveCtx, _) {
        final current =
            state.vaccines.where((v) => v.id == shot.id).firstOrNull;
        if (current == null) return const SizedBox.shrink();
        final now = hubNow();
        final canToggle = state.canToggleVaccine(current, now: now);
        final lockedUntilDue =
            state.isVaccineLockedUntilDueDate(current, now: now);
        final due = parseDdMmYyyy(current.scheduledDate);
        final canEdit = state.canEditHealth(current.spaceOwner);
        return HubDetailSheetContent(
          icon: Icons.vaccines_rounded,
          accent: AppTheme.primaryEmerald,
          title: current.name,
          subtitle: current.completed
              ? liveCtx.l10n.notebookVaccinated
              : liveCtx.l10n.notebookNotVaccinated,
          lines: [
            _personLine(
              context,
              state,
              Icons.person_outline_rounded,
              liveCtx.l10n.notebookVaccinee,
              current.memberName,
            ),
            HubDetailLine(
              Icons.event_outlined,
              liveCtx.l10n.notebookVaccineDate,
              current.scheduledDate,
            ),
            if (!canToggle && lockedUntilDue && canEdit)
              HubDetailLine(
                Icons.lock_outline_rounded,
                liveCtx.l10n.taskGroupUpcoming,
                due != null
                    ? liveCtx.l10n.taskLockedUntilDueDate(formatDdMm(due))
                    : liveCtx.l10n.taskLockedUntilDueHint,
              ),
          ],
          note: current.clinicNote,
          primaryLabel: !canToggle
              ? null
              : (current.completed
                  ? liveCtx.l10n.calendarMarkNotVaccinated
                  : liveCtx.l10n.notebookVaccinated),
          primaryIcon: current.completed
              ? Icons.undo_rounded
              : Icons.check_circle_outline_rounded,
          onPrimary: canToggle
              ? () => state.toggleVaccine(current.id, now: hubNow())
              : null,
          onEdit: canEdit
              ? () => showVaccineEditor(context, state, existing: current)
              : null,
          onDelete: !canEdit
              ? null
              : () => deleteWithUndo(
                    context,
                    state: state,
                    message: context.l10n.notebookVaccineDeleted,
                    delete: () => state.removeVaccine(current.id),
                  ),
        );
      },
    ),
  );
}

void showExamDetail(
  BuildContext context,
  FamilyHubState state,
  ExamSchedule exam,
) {
  final canEdit = state.canEditStudy(exam.spaceOwner);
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
    onEdit: canEdit ? () => showExamForm(context, existing: exam) : null,
    onDelete: canEdit
        ? () => deleteWithUndo(
              context,
              state: state,
              message: context.l10n.notebookExamDeleted,
              delete: () => state.removeExamSchedule(exam.id),
            )
        : null,
  );
}

void showTaskDetail(
  BuildContext context,
  FamilyHubState state,
  HouseholdTask task,
) {
  String when(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return '';
    return '${formatDdMm(d)} ${formatHhMm(d.hour, d.minute)}';
  }

  showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: 520,
    sheetMaxWidth: HubBreakpoints.maxFormWidth,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetCtx) => AnimatedBuilder(
      animation: state,
      builder: (liveCtx, _) {
        final current =
            state.tasks.where((t) => t.id == task.id).firstOrNull;
        if (current == null) return const SizedBox.shrink();
        final now = hubNow();
        final doneNow = current.isCompletedAt(now);
        final group = state.taskGroup(current, now);
        final assignees =
            state.resolveMemberNames(current.assigneeIds, current.assignee);
        final firstAssigneeId =
            current.assigneeIds.isEmpty ? null : current.assigneeIds.first;
        final firstPid = firstAssigneeId == null
            ? state.personIdForName(current.assignee)
            : (state.spaceMemberForPerson(firstAssigneeId)?.effectivePersonId ??
                state.personIdForName(assignees));
        final canEdit = state.canEditTask(current);
        final canComplete = state.canCompleteTask(current, now: now);
        final lockedUntilDue =
            state.isTaskLockedUntilDueDate(current, now: now);
        final nextDue =
            current.nextOccurrence(now, parseDdMmYyyy(current.dueDate));
        return HubDetailSheetContent(
          icon: Icons.task_alt_rounded,
          accent: group == TaskGroup.overdue
              ? AppTheme.loveRose
              : AppTheme.accentTeal,
          title: current.title,
          subtitle: doneNow
              ? liveCtx.l10n.adminDone
              : (group == TaskGroup.overdue ? liveCtx.l10n.commonOverdue : null),
          tags: [
            if (group == TaskGroup.overdue) liveCtx.l10n.commonOverdue,
            current.spaceOwner.shortLabel,
            current.category,
          ],
          lines: [
            HubDetailLine(
              Icons.person_outline_rounded,
              liveCtx.l10n.notebookAssignee,
              assignees.isEmpty ? liveCtx.l10n.commonUnassigned : assignees,
              onTap: firstPid == null
                  ? null
                  : () => openMemberProfile(context, firstPid),
            ),
            if (current.recurrence == 'Một lần') // l10n-ignore: saved value
              HubDetailLine(
                Icons.event_rounded,
                liveCtx.l10n.financeBillDue,
                current.hasDue
                    ? (current.dueTime != null
                        ? liveCtx.l10n.notebookDueAt(
                            current.dueDate, current.dueTime!)
                        : current.dueDate)
                    : liveCtx.l10n.commonNoDue,
              )
            else
              HubDetailLine(
                Icons.event_repeat_rounded,
                liveCtx.l10n.eduRepeat,
                current.scheduleSummary,
              ),
            if (current.remindBefore != null && current.dueTime != null)
              HubDetailLine(
                Icons.notifications_active_outlined,
                liveCtx.l10n.commonRemind,
                current.remindBefore == 0
                    ? liveCtx.l10n.commonOnTime
                    : liveCtx.l10n.commonRemindBeforeDuration(
                        remindLabel(current.remindBefore!, liveCtx.l10n)),
              ),
            if (!canComplete &&
                lockedUntilDue &&
                state.hasTaskCompletionPermission(current))
              HubDetailLine(
                Icons.lock_outline_rounded,
                liveCtx.l10n.taskGroupUpcoming,
                nextDue != null
                    ? liveCtx.l10n.taskLockedUntilDueDate(formatDdMm(nextDue))
                    : liveCtx.l10n.taskLockedUntilDueHint,
              ),
            if (current.createdByName.isNotEmpty)
              HubDetailLine(
                Icons.assignment_ind_outlined,
                liveCtx.l10n.notebookAssigner,
                current.createdByName,
              ),
            for (final h in current.history.take(5))
              HubDetailLine(
                Icons.check_rounded,
                liveCtx.l10n.applianceDidIt,
                '${h.byName} · ${when(h.atIso)}',
              ),
          ],
          note: current.note,
          primaryLabel: !canComplete
              ? null
              : (doneNow
                  ? liveCtx.l10n.calendarMarkNotDone
                  : liveCtx.l10n.commonMarkDone),
          primaryIcon:
              doneNow ? Icons.undo_rounded : Icons.check_circle_rounded,
          onPrimary: canComplete
              ? () => state.toggleTaskCompleted(current.id, now: hubNow())
              : null,
          secondaryLabel: () {
            final inviteSpace = current.spaceOwner == AppSpace.clan
                ? AppSpace.clan
                : AppSpace.family;
            return (state.canInviteIn(inviteSpace) &&
                    (inviteSpace != AppSpace.clan || state.hasClan))
                ? liveCtx.l10n.commonInviteJoin
                : null;
          }(),
          secondaryIcon: Icons.group_add_rounded,
          onSecondary: () {
            final inviteSpace = current.spaceOwner == AppSpace.clan
                ? AppSpace.clan
                : AppSpace.family;
            if (!state.canInviteIn(inviteSpace) ||
                (inviteSpace == AppSpace.clan && !state.hasClan)) {
              return null;
            }
            return () => startInvitation(
                  context,
                  space: inviteSpace,
                  title: current.title,
                  date: parseDdMmYyyy(current.dueDate),
                );
          }(),
          onEdit: canEdit
              ? () => openTaskForm(context, state, existing: current)
              : null,
          onDelete: !(canEdit && state.canDeleteRecords(current.spaceOwner))
              ? null
              : () => deleteWithUndo(
                    context,
                    state: state,
                    message: context.l10n.notebookTaskDeleted,
                    delete: () => state.removeTask(current.id),
                  ),
        );
      },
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
