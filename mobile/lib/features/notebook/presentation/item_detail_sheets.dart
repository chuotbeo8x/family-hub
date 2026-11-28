import 'package:flutter/material.dart';

import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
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
    onEdit: () => showExamEditor(context, state, existing: exam),
    onDelete: () => deleteWithUndo(
      context,
      state: state,
      message: 'Đã xoá lịch thi.',
      delete: () => state.removeExamSchedule(exam.id),
    ),
  );
}

void showScholarshipDetail(
  BuildContext context,
  FamilyHubState state,
  ScholarshipAward award,
) {
  showHubDetailSheet(
    context,
    icon: Icons.workspace_premium_rounded,
    accent: AppTheme.primaryAmber,
    title: award.studentName,
    subtitle: award.achievement,
    lines: [
      _personLine(context, state, Icons.person_outline_rounded, 'Người nhận',
          award.studentName),
      if (award.schoolYear.isNotEmpty)
        HubDetailLine(Icons.calendar_month_outlined, 'Năm học', award.schoolYear),
      if (award.rewardAmount > 0)
        HubDetailLine(Icons.payments_outlined, 'Mức thưởng',
            '${formatVndDigits(award.rewardAmount)} đ'),
    ],
    onEdit: () => showScholarshipEditor(context, state, existing: award),
    onDelete: () => deleteWithUndo(
      context,
      state: state,
      message: 'Đã xoá khỏi sổ vàng.',
      delete: () => state.removeScholarshipAward(award.id),
    ),
  );
}

void showTaskDetail(
  BuildContext context,
  FamilyHubState state,
  HouseholdTask task,
) {
  final doneNow = task.isCompletedAt(DateTime.now());
  final assignees = state.resolveMemberNames(task.assigneeIds, task.assignee);
  final firstAssigneeId =
      task.assigneeIds.isEmpty ? null : task.assigneeIds.first;
  final firstPid = firstAssigneeId == null
      ? state.personIdForName(task.assignee)
      : (state.spaceMemberForPerson(firstAssigneeId)?.effectivePersonId ??
          state.personIdForName(assignees));
  showHubDetailSheet(
    context,
    icon: Icons.task_alt_rounded,
    accent: AppTheme.accentTeal,
    title: task.title,
    subtitle: doneNow ? 'Đã xong' : null,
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
      HubDetailLine(Icons.event_repeat_rounded, 'Lịch', task.scheduleSummary),
    ],
    note: task.note,
    primaryLabel: doneNow ? 'Đánh dấu chưa xong' : 'Đánh dấu xong',
    primaryIcon: doneNow ? Icons.undo_rounded : Icons.check_circle_rounded,
    onPrimary: () => state.toggleTaskCompleted(task.id),
    secondaryLabel: 'Mời tham gia',
    secondaryIcon: Icons.group_add_rounded,
    onSecondary: () => startInvitation(
      context,
      space: task.spaceOwner == AppSpace.clan ? AppSpace.clan : AppSpace.family,
      title: task.title,
      date: FamilyHubState.parseDdMmYyyy(task.dueDate),
    ),
    onEdit: () => openTaskForm(context, state, existing: task),
    onDelete: () => deleteWithUndo(
      context,
      state: state,
      message: 'Đã xoá việc.',
      delete: () => state.removeTask(task.id),
    ),
  );
}
