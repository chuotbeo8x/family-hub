import 'package:flutter/material.dart';
import '../../education/presentation/education_screens.dart';

import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../members/presentation/member_profile_screen.dart';
import 'health_study_forms.dart';
import '../../events/presentation/invitation_screens.dart';
import 'tasks_plans_views.dart';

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
    name.isEmpty ? 'Chưa chọn' : name,
    onTap: pid == null ? null : () => openMemberProfile(context, pid),
  );
}

void showMedicineDetail(
  BuildContext context,
  FamilyHubState state,
  MedicineDose dose,
) {
  showHubDetailSheet(
    context,
    icon: Icons.medication_rounded,
    accent: AppTheme.loveRose,
    title: dose.title,
    subtitle: dose.taken
        ? 'Đã uống${dose.takenAtLabel != null ? ' lúc ${dose.takenAtLabel}' : ''}'
        : 'Chưa uống hôm nay',
    tags: [dose.repeatLabel, dose.mealTiming],
    lines: [
      _personLine(context, state, Icons.person_outline_rounded, 'Người uống',
          dose.memberName),
      HubDetailLine(Icons.schedule_rounded, 'Giờ uống', dose.timeLabel),
      if (dose.dosage.isNotEmpty)
        HubDetailLine(Icons.medication_liquid_rounded, 'Liều dùng', dose.dosage),
      HubDetailLine(
        dose.alarmEnabled
            ? Icons.notifications_active_outlined
            : Icons.notifications_off_outlined,
        'Chuông nhắc',
        dose.alarmEnabled ? 'Đang bật' : 'Đang tắt',
      ),
    ],
    primaryLabel: dose.taken ? 'Đánh dấu chưa uống' : 'Đã uống',
    primaryIcon:
        dose.taken ? Icons.undo_rounded : Icons.check_circle_outline_rounded,
    onPrimary: () => state.toggleMedicineTaken(dose.alarmId),
    onEdit: () => showMedicineEditor(context, state, existing: dose),
    onDelete: () => deleteWithUndo(
      context,
      state: state,
      message: 'Đã xoá lịch thuốc.',
      delete: () => state.removeMedicineDose(dose.alarmId),
    ),
  );
}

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
    subtitle: shot.completed ? 'Đã tiêm' : 'Chưa tiêm',
    lines: [
      _personLine(context, state, Icons.person_outline_rounded, 'Người tiêm',
          shot.memberName),
      HubDetailLine(Icons.event_outlined, 'Ngày tiêm', shot.scheduledDate),
    ],
    note: shot.clinicNote,
    primaryLabel: shot.completed ? 'Đánh dấu chưa tiêm' : 'Đã tiêm',
    primaryIcon:
        shot.completed ? Icons.undo_rounded : Icons.check_circle_outline_rounded,
    onPrimary: () => state.toggleVaccine(shot.id),
    onEdit: () => showVaccineEditor(context, state, existing: shot),
    onDelete: () => deleteWithUndo(
      context,
      state: state,
      message: 'Đã xoá mũi tiêm.',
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
      _personLine(context, state, Icons.person_outline_rounded, 'Học sinh',
          exam.studentName),
      HubDetailLine(Icons.event_outlined, 'Ngày thi', exam.examDate),
    ],
    note: exam.notes,
    onEdit: () => showExamForm(context, existing: exam),
    onDelete: () => deleteWithUndo(
      context,
      state: state,
      message: 'Đã xoá lịch thi.',
      delete: () => state.removeExamSchedule(exam.id),
    ),
  );
}

void showTaskDetail(
  BuildContext context,
  FamilyHubState state,
  HouseholdTask task,
) {
  final now = DateTime.now();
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
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
  }
  final canEdit = state.canEditTask(task);
  showHubDetailSheet(
    context,
    icon: Icons.task_alt_rounded,
    accent: group == TaskGroup.overdue ? AppTheme.loveRose : AppTheme.accentTeal,
    title: task.title,
    subtitle: doneNow ? 'Đã xong' : (group == TaskGroup.overdue ? 'Quá hạn' : null),
    tags: [task.spaceOwner.shortLabel, task.category],
    lines: [
      HubDetailLine(
        Icons.person_outline_rounded,
        'Người làm',
        assignees.isEmpty ? 'Chưa giao' : assignees,
        onTap: firstPid == null
            ? null
            : () => openMemberProfile(context, firstPid),
      ),
      if (task.recurrence == 'Một lần')
        HubDetailLine(Icons.event_rounded, 'Hạn',
            task.hasDue ? '${task.dueDate}${task.dueTime != null ? ' lúc ${task.dueTime}' : ''}' : 'Không có hạn')
      else
        HubDetailLine(Icons.event_repeat_rounded, 'Lặp lại', task.scheduleSummary),
      if (task.remindBefore != null && task.dueTime != null)
        HubDetailLine(Icons.notifications_active_outlined, 'Nhắc',
            task.remindBefore == 0 ? 'Đúng giờ' : 'Trước ${remindLabel(task.remindBefore!)}'),
      if (task.createdByName.isNotEmpty)
        HubDetailLine(Icons.assignment_ind_outlined, 'Người giao', task.createdByName),
      for (final h in task.history.take(5))
        HubDetailLine(Icons.check_rounded, 'Đã làm', '${h.byName} · ${when(h.atIso)}'),
    ],
    note: task.note,
    primaryLabel: !state.canCompleteTask(task) ? null : (doneNow ? 'Đánh dấu chưa xong' : 'Đánh dấu xong'),
    primaryIcon: doneNow ? Icons.undo_rounded : Icons.check_circle_rounded,
    onPrimary: state.canCompleteTask(task) ? () => state.toggleTaskCompleted(task.id) : null,
    secondaryLabel: 'Mời tham gia',
    secondaryIcon: Icons.group_add_rounded,
    onSecondary: () => startInvitation(
      context,
      space: task.spaceOwner == AppSpace.clan ? AppSpace.clan : AppSpace.family,
      title: task.title,
      date: FamilyHubState.parseDdMmYyyy(task.dueDate),
    ),
    onEdit: canEdit ? () => openTaskForm(context, state, existing: task) : null,
    onDelete: !(canEdit && state.canDeleteRecords(task.spaceOwner))
        ? null
        : () => deleteWithUndo(
              context,
              state: state,
              message: 'Đã xoá việc.',
              delete: () => state.removeTask(task.id),
            ),
  );
}

/// "15 phút", "1 giờ", "1 ngày".
String remindLabel(int minutes) {
  if (minutes >= 1440 && minutes % 1440 == 0) return '${minutes ~/ 1440} ngày';
  if (minutes >= 60 && minutes % 60 == 0) return '${minutes ~/ 60} giờ';
  return '$minutes phút';
}
