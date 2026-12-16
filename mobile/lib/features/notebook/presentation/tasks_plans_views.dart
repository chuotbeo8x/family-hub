import 'package:flutter/material.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/utils/money_format.dart';
import '../../events/presentation/invitation_screens.dart';
import '../../members/presentation/member_profile_screen.dart';
import 'item_detail_sheets.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';

String _shortDate(String ddmmyyyy) {
  final d = parseDdMmYyyy(ddmmyyyy);
  if (d == null) return ddmmyyyy;
  return formatDdMm(d);
}

String _taskLockedHint(BuildContext context, HouseholdTask task, DateTime now) {
  final next = task.nextOccurrence(now, parseDdMmYyyy(task.dueDate));
  if (next != null) {
    return context.l10n.taskLockedUntilDueDate(_shortDate(formatDdMmYyyy(next)));
  }
  return context.l10n.taskLockedUntilDueHint;
}

List<HubSelectOption<int>> _lunarOptions(AppLocalizations t) => [
      HubSelectOption(value: 1, label: t.notebookLunarFirst),
      HubSelectOption(value: 8, label: t.notebookLunarDay(8)),
      HubSelectOption(value: 14, label: t.notebookLunarDay(14)),
      HubSelectOption(value: 15, label: t.notebookLunarFull),
      HubSelectOption(value: 23, label: t.notebookLunarDay(23)),
      HubSelectOption(value: 30, label: t.notebookMonthEnd),
    ];
/// Add or edit a household task (full-screen form).
void openTaskForm(
  BuildContext context,
  FamilyHubState state, {
  HouseholdTask? existing,
}) {
  final targetSpace = existing?.spaceOwner ?? state.activeSpace;
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  // Nobody is pre-assigned: the person picks.
  List<String> assigneeIds = existing == null
      ? <String>[]
      : HubMemberPicker.resolveInitialIds(
          state,
          targetSpace,
          existingIds: existing.assigneeIds,
          legacyName: existing.assignee,
        );
  String assigneeText = existing == null
      ? ''
      : state.resolveMemberNames(existing.assigneeIds, existing.assignee);
  final noteCtrl = TextEditingController(text: existing?.note ?? '');
  String dueDate = existing?.dueDate ?? '';
  String dueTime = existing?.dueTime ?? '';
  String recurrence = existing?.recurrence ?? 'Một lần'; // l10n-ignore: saved value
  if (recurrence == 'Hằng tuần') recurrence = 'Theo thứ'; // l10n-ignore: saved value
  Set<int> lunarDays = {...?existing?.lunarDays};
  Set<int> weekdays = {...?existing?.repeatWeekdays};
  if (recurrence == 'Theo thứ' && weekdays.isEmpty) { // l10n-ignore: saved value
    final d = parseDdMmYyyy(dueDate);
    if (d != null) weekdays = {d.weekday};
  }
  int repeatIntervalHours = existing?.repeatIntervalHours ?? 2;
  int activeStartHour = existing?.activeStartHour ?? 7;
  int activeEndHour = existing?.activeEndHour ?? 21;
  int remind = existing?.remindBefore ?? -1; // -1: no reminder

  final categories = [
    ...taskCategoriesFor(targetSpace),
    if (existing != null && !taskCategoriesFor(targetSpace).contains(existing.category)) existing.category,
  ];
  String category = existing?.category ?? categories.first;

  openFullScreenForm(
    context: context,
    title: existing == null ? context.l10n.notebookAddTask : context.l10n.notebookEditTask,
    saveLabel: context.l10n.commonSave,
    accentColor: AppTheme.accentTeal,
    deleteLabel: context.l10n.notebookDeleteThisTask,
    onDelete: (existing == null || !state.canDeleteRecords(targetSpace) || !state.canEditTask(existing))
        ? null
        : () => state.removeTask(existing.id),
    onSave: (pageCtx, setFormState) {
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookEnterTaskName);
        return false;
      }
      if (recurrence == 'Hằng tháng' && dueDate.isEmpty) { // l10n-ignore: saved value
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookPickMonthlyStart);
        return false;
      }
      if (recurrence == 'Theo thứ' && weekdays.isEmpty) { // l10n-ignore: saved value
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookPickWeekday);
        return false;
      }
      if (recurrence == 'Theo ngày âm' && lunarDays.isEmpty) { // l10n-ignore: saved value
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookPickLunarDay);
        return false;
      }
      final time = (recurrence == 'Theo giờ' || dueTime.isEmpty) ? null : dueTime; // l10n-ignore: saved value
      final savedDueDate = (recurrence == 'Một lần' && dueDate.isEmpty && time != null) // l10n-ignore: saved value
          ? formatDdMmYyyy(hubNow())
          : dueDate;
      final remindBefore = time == null || remind < 0 ? null : remind;
      final assignee = assigneeIds.isNotEmpty
          ? state.resolveMemberNames(assigneeIds, assigneeText)
          : 'Chưa giao'; // l10n-ignore: saved value
      final wd = recurrence == 'Theo thứ' ? (weekdays.toList()..sort()) : const <int>[]; // l10n-ignore: saved value
      final ld = recurrence == 'Theo ngày âm' ? (lunarDays.toList()..sort()) : const <int>[]; // l10n-ignore: saved value
      if (existing == null) {
        state.addTask(HouseholdTask(
          id: state.newUniqueId('task', state.tasks.map((t) => t.id)),
          title: titleCtrl.text.trim(),
          assignee: assignee,
          assigneeIds: assigneeIds,
          dueDate: savedDueDate,
          dueTime: time,
          recurrence: recurrence,
          repeatWeekdays: wd,
          lunarDays: ld,
          repeatIntervalHours: recurrence == 'Theo giờ' ? repeatIntervalHours : null, // l10n-ignore: saved value
          activeStartHour: activeStartHour,
          activeEndHour: activeEndHour,
          category: category,
          note: noteCtrl.text.trim(),
          spaceOwner: targetSpace,
          remindBefore: remindBefore,
        ));
      } else {
        state.updateTask(existing.copyWith(
          title: titleCtrl.text.trim(),
          assignee: assignee,
          assigneeIds: assigneeIds,
          dueDate: savedDueDate,
          dueTime: time,
          clearDueTime: time == null,
          recurrence: recurrence,
          repeatWeekdays: wd,
          lunarDays: ld,
          repeatIntervalHours: recurrence == 'Theo giờ' ? repeatIntervalHours : null, // l10n-ignore: saved value
          clearRepeatInterval: recurrence != 'Theo giờ', // l10n-ignore: saved value
          activeStartHour: activeStartHour,
          activeEndHour: activeEndHour,
          category: category,
          note: noteCtrl.text.trim(),
          remindBefore: remindBefore,
          clearRemind: remindBefore == null,
        ));
      }
      return true;
    },
    builder: (pageCtx, setFormState) {
      final hours = List.generate(
        24,
        (h) => HubSelectOption(value: h, label: '${h.toString().padLeft(2, '0')}:00'),
      );
      return [
        HubFormSection(
          title: pageCtx.l10n.applianceCareTask,
          children: [
            TextField(
              controller: titleCtrl,
              minLines: 1,
              maxLines: 4,
              decoration: InputDecoration(labelText: pageCtx.l10n.notebookTaskName),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubMemberPicker(
              state: state,
              space: targetSpace,
              label: pageCtx.l10n.notebookAssignee,
              multiSelect: true,
              allowClear: true,
              selectedIds: assigneeIds,
              fallbackSelectedText: assigneeText,
              onSelected: (picked) => setFormState(() {
                assigneeIds = picked.map((c) => c.id).toList();
                assigneeText = picked.map((c) => c.name).join(', ');
              }),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubChoiceChips<String>(
              label: pageCtx.l10n.notebookTaskGroup,
              value: category,
              options: [for (final c in categories) HubSelectOption(value: c, label: c)],
              onChanged: (v) => setFormState(() => category = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: pageCtx.l10n.notebookWhen,
          children: [
            HubChoiceChips<String>(
              label: pageCtx.l10n.eduRepeat,
              value: recurrence,
              options: [
                for (final r in kTaskRecurrences)
                  HubSelectOption(value: r, label: taskRecurrenceLabel(r, pageCtx.l10n)),
              ],
              onChanged: (v) => setFormState(() => recurrence = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            if (recurrence == 'Một lần') // l10n-ignore: saved value
              HubDatePickerField(
                label: pageCtx.l10n.financeBillDue,
                placeholder: pageCtx.l10n.commonNoDue,
                value: dueDate,
                allowClear: true,
                onChanged: (v) => setFormState(() => dueDate = v),
              ),
            if (recurrence == 'Hằng tháng') // l10n-ignore: saved value
              HubDatePickerField(
                label: pageCtx.l10n.notebookStartFrom,
                value: dueDate,
                onChanged: (v) => setFormState(() => dueDate = v),
              ),
            if (recurrence == 'Hằng tháng' && (parseDdMmYyyy(dueDate)?.day ?? 0) > 28) ...[ // l10n-ignore: saved value
              const SizedBox(height: HubSpacing.xxs),
              Text(
                pageCtx.l10n.notebookMonthEndHint,
                style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(pageCtx)),
              ),
            ],
            if (recurrence == 'Theo thứ') // l10n-ignore: saved value
              HubMultiChips<int>(
                label: pageCtx.l10n.notebookOnWeekdays,
                values: weekdays,
                options: weekdayShortOptions(pageCtx.l10n),
                oneRow: true,
                onChanged: (v) => setFormState(() => weekdays = v),
              ),
            if (recurrence == 'Theo ngày âm') // l10n-ignore: saved value
              HubMultiChips<int>(
                label: pageCtx.l10n.notebookLunarDaysField,
                values: lunarDays,
                options: _lunarOptions(pageCtx.l10n),
                onChanged: (v) => setFormState(() => lunarDays = v),
              ),
            if (recurrence == 'Theo giờ') ...[ // l10n-ignore: saved value
              HubChoiceChips<int>(
                label: pageCtx.l10n.notebookEvery,
                value: repeatIntervalHours,
                options: [
                  HubSelectOption(value: 1, label: pageCtx.l10n.commonHoursCount(1)),
                  HubSelectOption(value: 2, label: pageCtx.l10n.commonHoursCount(2)),
                  HubSelectOption(value: 3, label: pageCtx.l10n.commonHoursCount(3)),
                  HubSelectOption(value: 4, label: pageCtx.l10n.commonHoursCount(4)),
                  HubSelectOption(value: 6, label: pageCtx.l10n.commonHoursCount(6)),
                  HubSelectOption(value: 8, label: pageCtx.l10n.commonHoursCount(8)),
                ],
                onChanged: (v) => setFormState(() => repeatIntervalHours = v),
              ),
              const SizedBox(height: HubSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: HubSelectField<int>(
                      label: pageCtx.l10n.calendarFromTime,
                      sheetTitle: pageCtx.l10n.notebookPickStartTime,
                      value: activeStartHour,
                      options: hours,
                      onChanged: (v) {
                        if (v == null) return;
                        setFormState(() {
                          activeStartHour = v;
                          if (activeEndHour <= activeStartHour) {
                            activeEndHour = (activeStartHour + 1).clamp(1, 23);
                          }
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: HubSelectField<int>(
                      label: pageCtx.l10n.calendarToTime,
                      sheetTitle: pageCtx.l10n.notebookPickEndTime,
                      value: activeEndHour,
                      options: hours,
                      onChanged: (v) {
                        if (v != null) setFormState(() => activeEndHour = v);
                      },
                    ),
                  ),
                ],
              ),
            ],
            if (recurrence != 'Theo giờ') ...[ // l10n-ignore: saved value
              const SizedBox(height: HubSpacing.sm),
              HubTimePickerField(
                label: pageCtx.l10n.notebookTimeOptional,
                value: dueTime,
                allowClear: true,
                showQuickPresets: false,
                onChanged: (v) => setFormState(() {
                  final wasEmpty = dueTime.isEmpty;
                  dueTime = v;
                  if (v.isNotEmpty) {
                    if (recurrence == 'Một lần' && dueDate.isEmpty) { // l10n-ignore: saved value
                      dueDate = formatDdMmYyyy(hubNow());
                    }
                    if (existing == null && wasEmpty && remind < 0) {
                      remind = 0;
                    }
                  }
                }),
              ),
              if (dueTime.isNotEmpty) ...[
                const SizedBox(height: HubSpacing.sm),
                HubChoiceChips<int>(
                  label: pageCtx.l10n.commonRemind,
                  value: remind,
                  options: [
                    HubSelectOption(value: -1, label: pageCtx.l10n.calendarNoReminder),
                    HubSelectOption(value: 0, label: pageCtx.l10n.commonOnTime),
                    HubSelectOption(value: 15, label: pageCtx.l10n.commonRemindBeforeDuration(pageCtx.l10n.commonMinutesCount(15))),
                    HubSelectOption(value: 60, label: pageCtx.l10n.commonRemindBeforeDuration(pageCtx.l10n.commonHoursCount(1))),
                  ],
                  onChanged: (v) => setFormState(() => remind = v),
                ),
              ],
            ],
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: pageCtx.l10n.commonNote,
          children: [
            TextField(
              controller: noteCtrl,
              minLines: 2,
              maxLines: 6,
              decoration: InputDecoration(labelText: pageCtx.l10n.commonNoteOptional),
            ),
          ],
        ),
      ];
    },
  );
}

// =============================================================================
// 1. VIỆC
// =============================================================================
class TasksModuleView extends StatefulWidget {
  final FamilyHubState state;
  final bool embedded;
  const TasksModuleView({
    super.key,
    required this.state,
    this.embedded = false,
  });

  @override
  State<TasksModuleView> createState() => _TasksModuleViewState();
}

class _TasksModuleViewState extends State<TasksModuleView> {
  bool _onlyMine = false;
  bool _showDone = false;
  String? _selectedTaskId;

  Widget _buildTaskDetailPane(
    BuildContext context,
    FamilyHubState state,
    HouseholdTask? task,
    DateTime now,
    bool canAdd,
  ) {
    if (task == null) {
      return HubEmptyState(
        icon: Icons.task_alt_rounded,
        color: AppTheme.accentTeal,
        title: _onlyMine ? context.l10n.notebookNoTasksOf(state.actingDisplayName) : context.l10n.notebookNoTasksYet,
        subtitle: canAdd
            ? context.l10n.notebookAddOrPickTask
            : context.l10n.notebookPickTaskHint,
        actionLabel: canAdd ? context.l10n.notebookAddTask : null,
        onAction: canAdd ? () => openTaskForm(context, state) : null,
      );
    }

    final doneNow = task.isCompletedAt(now);
    final group = state.taskGroup(task, now);
    final assignees = state.resolveMemberNames(task.assigneeIds, task.assignee);
    final firstAssigneeId = task.assigneeIds.isEmpty ? null : task.assigneeIds.first;
    final firstPid = firstAssigneeId == null
        ? state.personIdForName(task.assignee)
        : (state.spaceMemberForPerson(firstAssigneeId)?.effectivePersonId ??
            state.personIdForName(assignees));
    final canEdit = state.canEditTask(task);
    final canComplete = state.canCompleteTask(task, now: now);
    final lockedUntilDue = state.isTaskLockedUntilDueDate(task, now: now);
    final canDelete = canEdit && state.canDeleteRecords(task.spaceOwner);
    final statusRole = doneNow
        ? HubColors.success(context)
        : (group == TaskGroup.overdue
            ? HubColors.danger(context)
            : HubColors.accent(context, AppTheme.accentTeal));
    final statusLabel = doneNow
        ? context.l10n.commonCompleted
        : (group == TaskGroup.overdue ? context.l10n.commonOverdue : context.l10n.commonInProgress);

    String whenHistory(String iso) {
      final d = DateTime.tryParse(iso);
      if (d == null) return '';
      return '${formatDdMm(d)} ${formatHhMm(d.hour, d.minute)}';
    }

    final lines = <HubDetailLine>[
      HubDetailLine(
        Icons.person_outline_rounded,
        context.l10n.notebookOwner,
        assignees.isEmpty ? context.l10n.commonUnassigned : assignees,
        onTap: firstPid == null ? null : () => openMemberProfile(context, firstPid),
      ),
      if (task.recurrence == 'Một lần') // l10n-ignore: saved value
        HubDetailLine(
          Icons.event_rounded,
          context.l10n.financeBillDue,
          task.hasDue
              ? (task.dueTime != null ? context.l10n.notebookDueAt(task.dueDate, task.dueTime!) : task.dueDate)
              : context.l10n.commonNoDue,
        )
      else
        HubDetailLine(Icons.event_repeat_rounded, context.l10n.eduRepeat, task.scheduleSummary),
      if (task.remindBefore != null && task.dueTime != null)
        HubDetailLine(
          Icons.notifications_active_outlined,
          context.l10n.commonRemind,
          task.remindBefore == 0 ? context.l10n.commonOnTime : context.l10n.commonRemindBeforeDuration(remindLabel(task.remindBefore!, context.l10n)),
        ),
      if (task.createdByName.isNotEmpty)
        HubDetailLine(Icons.assignment_ind_outlined, context.l10n.notebookAssigner, task.createdByName),
      for (final h in task.history.take(5))
        HubDetailLine(Icons.check_rounded, context.l10n.applianceDidIt, '${h.byName} · ${whenHistory(h.atIso)}'),
    ];

    return ListView(
      padding: hubPagePadding(
        context,
        top: HubSpacing.lg,
        bottom: HubSpacing.xl,
        availableWidth: HubLayoutScope.availableWidthOf(context),
      ),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SoftIconBadge(
                    icon: Icons.task_alt_rounded,
                    color: group == TaskGroup.overdue ? AppTheme.loveRose : AppTheme.accentTeal,
                    size: 44,
                  ),
                  HubGap.sm,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(task.title, style: HubText.heading(context)),
                        HubGap.xs,
                        Wrap(
                          spacing: HubSpacing.xs,
                          runSpacing: HubSpacing.xs,
                          children: [
                            StatusPill.role(label: statusLabel, role: statusRole),
                            StatusPill(
                              label: task.spaceOwner.shortLabel,
                              backgroundColor: AppTheme.tintSurface(context, AppTheme.accentTeal),
                              textColor: AppTheme.accentText(context, AppTheme.accentTeal),
                            ),
                            StatusPill(
                              label: task.category,
                              backgroundColor: AppTheme.subtleBg(context),
                              textColor: AppTheme.inkSecondaryOf(context),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              for (final line in lines)
                InkWell(
                  onTap: line.onTap,
                  borderRadius: HubRadius.xsAll,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
                    child: Row(
                      children: [
                        Icon(line.icon, size: 20, color: AppTheme.muted(context)),
                        HubGap.sm,
                        SizedBox(
                          width: 112,
                          child: Text(line.label, style: HubText.caption(context)),
                        ),
                        Expanded(
                          child: Text(
                            line.value,
                            style: HubText.bodySmall(context).copyWith(
                              fontWeight: FontWeight.w600,
                              color: line.onTap != null
                                  ? AppTheme.accentText(context, Theme.of(context).colorScheme.primary)
                                  : AppTheme.ink(context),
                            ),
                          ),
                        ),
                        if (line.onTap != null)
                          Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.muted(context)),
                      ],
                    ),
                  ),
                ),
              if (task.note.trim().isNotEmpty) ...[
                HubGap.sm,
                Container(
                  padding: const EdgeInsets.all(HubSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppTheme.subtleBg(context),
                    borderRadius: HubRadius.smAll,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.l10n.commonNote, style: HubText.caption(context)),
                      HubGap.xxs,
                      Text(
                        task.note.trim(),
                        style: HubText.bodySmall(context).copyWith(
                          color: AppTheme.ink(context),
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        HubGap.md,
        if (canComplete) ...[
          HubButton(
            label: doneNow ? context.l10n.calendarMarkNotDone : context.l10n.commonMarkDone,
            icon: doneNow ? Icons.undo_rounded : Icons.check_circle_rounded,
            expand: true,
            size: HubButtonSize.lg,
            onPressed: () => state.toggleTaskCompleted(task.id),
          ),
          HubGap.sm,
        ] else if (lockedUntilDue && state.hasTaskCompletionPermission(task)) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(HubSpacing.sm),
            decoration: BoxDecoration(
              color: AppTheme.subtleBg(context),
              borderRadius: HubRadius.smAll,
            ),
            child: Row(
              children: [
                Icon(Icons.lock_outline_rounded, size: 18, color: AppTheme.muted(context)),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: Text(
                    _taskLockedHint(context, task, now),
                    style: HubText.bodySmall(context).copyWith(color: AppTheme.muted(context)),
                  ),
                ),
              ],
            ),
          ),
          HubGap.sm,
        ],
        Wrap(
          spacing: HubSpacing.xs,
          runSpacing: HubSpacing.xs,
          children: [
            if (state.canInviteIn(task.spaceOwner == AppSpace.clan
                    ? AppSpace.clan
                    : AppSpace.family) &&
                (task.spaceOwner != AppSpace.clan || state.hasClan))
              OutlinedButton.icon(
                icon: const Icon(Icons.group_add_rounded, size: 18),
                label: hubButtonLabel(context.l10n.commonInviteJoin),
                onPressed: () => startInvitation(
                  context,
                  space: task.spaceOwner == AppSpace.clan
                      ? AppSpace.clan
                      : AppSpace.family,
                  title: task.title,
                  date: parseDdMmYyyy(task.dueDate),
                ),
              ),
            if (canEdit)
              OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: hubButtonLabel(context.l10n.commonEdit),
                onPressed: () => openTaskForm(context, state, existing: task),
              ),
            if (canDelete)
              OutlinedButton.icon(
                style: hubDangerOutlinedStyle(context),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: hubButtonLabel(context.l10n.commonDelete),
                onPressed: () async {
                  final confirmed = await confirmDeleteDialog(
                    context,
                    title: context.l10n.notebookDeleteTaskQ,
                    message: context.l10n.notebookDeleteTaskMsg(task.title),
                    confirmLabel: context.l10n.commonDelete,
                  );
                  if (!confirmed || !context.mounted) return;
                  deleteWithUndo(
                    context,
                    state: state,
                    message: context.l10n.notebookTaskDeleted,
                    delete: () => state.removeTask(task.id),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final now = hubNow();
        final all = state.tasksForSpace();
        final scope = _onlyMine ? all.where(state.isTaskAssignedToActingMember).toList() : all;
        final groups = state.groupTasks(scope, now);
        final myCount = all.where(state.isTaskAssignedToActingMember).length;
        final open = scope.length - groups[TaskGroup.done]!.length;
        final canAdd = state.canAddTaskIn(state.activeSpace);
        final done = groups[TaskGroup.done]!;
        final openTasks = <HouseholdTask>[
          ...groups[TaskGroup.overdue]!,
          ...groups[TaskGroup.today]!,
          ...groups[TaskGroup.upcoming]!,
          ...groups[TaskGroup.noDue]!,
        ];
        final selectedTask = scope.where((t) => t.id == _selectedTaskId).firstOrNull ??
            openTasks.firstOrNull ??
            done.firstOrNull;

        return LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : HubLayoutScope.availableWidthOf(context);
            final isWide = availableWidth >= HubBreakpoints.expanded;
            final isSplit = !widget.embedded && isWide;
            final showFab = !widget.embedded && !isWide;
            final showInlineAdd = widget.embedded || isWide;

            Widget section(TaskGroup g, {bool paged = false}) {
              final list = groups[g]!;
              if (list.isEmpty) return const SizedBox.shrink();
              Widget cards(List<HouseholdTask> v) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final t in v)
                        _TaskCard(
                          state: state,
                          task: t,
                          group: g,
                          now: now,
                          selected: isSplit && selectedTask?.id == t.id,
                          onTapOverride: isSplit
                              ? () => setState(() => _selectedTaskId = t.id)
                              : null,
                        ),
                    ],
                  );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: HubSpacing.sm, bottom: HubSpacing.xs),
                    child: Text(
                      '${g.label} (${list.length})',
                      style: TextStyle(
                        fontSize: HubFontSize.small,
                        fontWeight: FontWeight.w700,
                        color: g == TaskGroup.overdue ? AppTheme.loveRose : AppTheme.muted(context),
                      ),
                    ),
                  ),
                  if (paged)
                    HubPaged<HouseholdTask>(items: list, resetKey: '$g$_onlyMine', builder: (_, v) => cards(v))
                  else
                    cards(list),
                ],
              );
            }

            return Scaffold(
              backgroundColor: Colors.transparent,
              floatingActionButton: showFab && canAdd
                  ? FloatingActionButton.extended(
                      icon: const Icon(Icons.add_task_rounded),
                      label: Text(context.l10n.notebookAddTask),
                      onPressed: () => openTaskForm(context, state),
                    )
                  : null,
              body: HubListDetail(
                forceSinglePane: widget.embedded,
                listBuilder: (listCtx, split) {
                  final listWidth = HubLayoutScope.availableWidthOf(listCtx);
                  final switchTile = SwitchListTile.adaptive(
                    contentPadding: const EdgeInsets.symmetric(horizontal: HubSpacing.xxs),
                    dense: true,
                    value: _onlyMine,
                    onChanged: (v) => setState(() => _onlyMine = v),
                    title: Text(context.l10n.notebookOnlyMine(state.actingDisplayName, myCount)),
                  );
                  return ListView(
                    padding: hubPagePadding(
                      listCtx,
                      top: 4,
                      bottom: showFab ? HubSpacing.fabSafe : HubSpacing.xl,
                      availableWidth: listWidth,
                    ),
                    children: [
                      if (!showInlineAdd || !canAdd)
                        switchTile
                      else if (listWidth >= 480)
                        Padding(
                          padding: const EdgeInsets.only(top: HubSpacing.xs, bottom: HubSpacing.xxs),
                          child: Row(
                            children: [
                              Expanded(child: switchTile),
                              const SizedBox(width: HubSpacing.sm),
                              FilledButton.icon(
                                icon: const Icon(Icons.add_task_rounded, size: 18),
                                label: hubButtonLabel(context.l10n.notebookAddTask),
                                onPressed: () => openTaskForm(listCtx, state),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        Padding(
                          padding: const EdgeInsets.only(top: HubSpacing.xs, bottom: HubSpacing.xxs),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              icon: const Icon(Icons.add_task_rounded, size: 18),
                              label: hubButtonLabel(context.l10n.notebookAddTask),
                              onPressed: () => openTaskForm(listCtx, state),
                            ),
                          ),
                        ),
                        switchTile,
                      ],
                      if (open == 0)
                        SoftSurfaceCard(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            scope.isEmpty
                                ? (_onlyMine ? context.l10n.notebookNoTasksOfShort(state.actingDisplayName) : context.l10n.notebookNoTasks)
                                : context.l10n.notebookAllDone,
                            style: TextStyle(color: AppTheme.muted(listCtx)),
                          ),
                        ),
                      section(TaskGroup.overdue),
                      section(TaskGroup.today),
                      section(TaskGroup.upcoming, paged: true),
                      section(TaskGroup.noDue, paged: true),
                      if (done.isNotEmpty) ...[
                        const SizedBox(height: HubSpacing.sm),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            icon: Icon(_showDone ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                            label: Text(_showDone ? context.l10n.notebookHideDone : context.l10n.notebookShowDone(done.length)),
                            onPressed: () => setState(() => _showDone = !_showDone),
                          ),
                        ),
                        if (_showDone) section(TaskGroup.done, paged: true),
                      ],
                    ],
                  );
                },
                detailPane: isSplit
                    ? Builder(
                        builder: (detailCtx) =>
                            _buildTaskDetailPane(detailCtx, state, selectedTask, now, canAdd),
                      )
                    : null,
              ),
            );
          },
        );
      },
    );
  }
}

class _TaskCard extends StatelessWidget {
  final FamilyHubState state;
  final HouseholdTask task;
  final TaskGroup group;
  final DateTime now;
  final bool selected;
  final VoidCallback? onTapOverride;
  const _TaskCard({
    required this.state,
    required this.task,
    required this.group,
    required this.now,
    this.selected = false,
    this.onTapOverride,
  });

  @override
  Widget build(BuildContext context) {
    final doneNow = group == TaskGroup.done;
    final late = group == TaskGroup.overdue;
    final assignee = state.resolveMemberNames(task.assigneeIds, task.assignee);
    final due = parseDdMmYyyy(task.dueDate);
    final l10n = context.l10n;
    final String when;
    if (task.recurrence == 'Một lần') { // l10n-ignore: saved value
      final date = _shortDate(task.dueDate);
      final time = task.dueTime;
      when = !task.hasDue
          ? l10n.commonNoDue
          : time != null
              ? (late ? l10n.notebookOverdueOnAt(date, time) : l10n.notebookDueOnAt(date, time))
              : (late ? l10n.notebookOverdueOn(date) : l10n.notebookDueOn(date));
    } else if (group == TaskGroup.upcoming) {
      final next = task.nextOccurrence(now, due);
      when = '${task.scheduleSummary}${next != null ? ' · ${l10n.notebookNextOn(_shortDate(formatDdMmYyyy(next)))}' : ''}';
    } else {
      when = task.scheduleSummary;
    }
    final lastDone =
        task.history.isNotEmpty && doneNow ? ' · ${l10n.notebookDoneByName(task.history.first.byName)}' : '';
    final lockedUntilDue = state.isTaskLockedUntilDueDate(task, now: now);
    final canTick = state.canCompleteTask(task, now: now);
    final canDelete = state.canEditTask(task) && state.canDeleteRecords(task.spaceOwner);
    final lockedHint = _taskLockedHint(context, task, now);
    return Padding(
      padding: const EdgeInsets.only(bottom: HubSpacing.sm),
      child: HubSwipeRow(
        swipeId: 'task-${task.id}',
        menuTitle: task.title,
        swipeRight: canTick
            ? HubRowSwipe(
                label: doneNow ? l10n.rowSwipeUndone : l10n.rowSwipeDone,
                icon: doneNow ? Icons.undo_rounded : Icons.check_circle_rounded,
                onAction: () => state.toggleTaskCompleted(task.id),
              )
            : null,
        swipeLeft: canDelete
            ? hubSwipeDelete(
                context,
                state: state,
                message: l10n.notebookTaskDeleted,
                delete: () => state.removeTask(task.id),
              )
            : null,
        child: SoftSurfaceCard(
        padding: const EdgeInsets.fromLTRB(HubSpacing.xs, HubSpacing.sm, HubSpacing.md, HubSpacing.sm),
        color: selected ? AppTheme.tintSurface(context, AppTheme.accentTeal) : null,
        border: selected
            ? Border.all(color: AppTheme.accentTeal.withValues(alpha: 0.75), width: 1.5)
            : (late
                ? Border.all(
                    color: HubColors.danger(context).fg.withValues(alpha: 0.35),
                    width: 1,
                  )
                : null),
        onTap: onTapOverride ?? () => showTaskDetail(context, state, task),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (lockedUntilDue && !doneNow && state.hasTaskCompletionPermission(task))
              Tooltip(
                message: lockedHint,
                child: InkWell(
                  borderRadius: HubRadius.smAll,
                  onTap: () => showHubSnackBar(
                    context,
                    lockedHint,
                    icon: Icons.lock_outline_rounded,
                  ),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Center(
                      child: Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ),
                ),
              )
            else
              Checkbox(
                visualDensity: VisualDensity.compact,
                activeColor: AppTheme.accentTeal,
                value: doneNow,
                onChanged: canTick ? (_) => state.toggleTaskCompleted(task.id) : null,
              ),
            const SizedBox(width: HubSpacing.xxs),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: HubSpacing.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            task.title,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: HubFontSize.body,
                              height: 1.35,
                              decoration: doneNow ? TextDecoration.lineThrough : null,
                              color: doneNow ? AppTheme.muted(context) : AppTheme.ink(context),
                            ),
                          ),
                        ),
                        if (late) ...[
                          const SizedBox(width: HubSpacing.xs),
                          StatusPill.role(
                            label: l10n.commonOverdue,
                            role: HubColors.danger(context),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(
                          text: assignee,
                          style: TextStyle(
                            color: AppTheme.accentText(context, AppTheme.accentTealDark),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const TextSpan(text: ' · '),
                        TextSpan(
                          text: when,
                          style: late
                              ? const TextStyle(color: AppTheme.loveRose, fontWeight: FontWeight.w700)
                              : null,
                        ),
                        if (lastDone.isNotEmpty) TextSpan(text: lastDone),
                      ]),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

// =============================================================================
// 2. KẾ HOẠCH
// =============================================================================
IconData _templateIcon(String id) => switch (id) {
      'gio' => Icons.local_fire_department_outlined,
      'tet' => Icons.celebration_outlined,
      'dulich' || 'dulich1' => Icons.luggage_outlined,
      'gioto' => Icons.temple_buddhist_outlined,
      'tamo' => Icons.local_florist_outlined,
      'tusua' => Icons.construction_rounded,
      'khuyenhoc' => Icons.emoji_events_outlined,
      _ => Icons.local_hospital_outlined,
    };

class PlansModuleView extends StatefulWidget {
  final FamilyHubState state;
  final bool embedded;
  const PlansModuleView({
    super.key,
    required this.state,
    this.embedded = false,
  });

  static void openPlanEditor(
    BuildContext context,
    FamilyHubState state, {
    FamilyPlan? existing,
  }) {
    final targetSpace = existing?.spaceOwner ?? state.activeSpace;
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    List<String> leaderIds = existing == null
        ? <String>[]
        : HubMemberPicker.resolveInitialIds(
            state,
            targetSpace,
            existingIds: existing.leaderId != null ? [existing.leaderId!] : const [],
            legacyName: existing.leader,
          );
    String leaderText = existing == null
        ? ''
        : state.resolveMemberName(existing.leaderId, existing.leader);
    final budgetCtrl = TextEditingController(
      text: existing != null && existing.budgetVnd > 0 ? '${existing.budgetVnd}' : '',
    );
    final spentCtrl = TextEditingController(
      text: existing != null && existing.spentVnd > 0 ? '${existing.spentVnd}' : '',
    );
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    String startDate = existing?.startDate ?? '';
    String endDate = existing?.endDate ?? '';

    openFullScreenForm(
      context: context,
      title: existing == null ? context.l10n.notebookCreatePlan : context.l10n.notebookEditPlan,
      saveLabel: context.l10n.commonSave,
      accentColor: AppTheme.accentViolet,
      deleteLabel: context.l10n.notebookDeletePlan,
      onDelete: (existing == null || !state.canDeleteRecords(targetSpace) || !state.canEditPlan(existing))
          ? null
          : () => state.removePlan(existing.id),
      onSave: (pageCtx, setFormState) {
        if (titleCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, pageCtx.l10n.notebookEnterPlanName);
          return false;
        }
        if (startDate.isEmpty) {
          showHubSnackBar(pageCtx, pageCtx.l10n.notebookPickStartDate);
          return false;
        }
        final s0 = parseDdMmYyyy(startDate);
        final e0 = parseDdMmYyyy(endDate);
        if (s0 != null && e0 != null && e0.isBefore(s0)) {
          showHubSnackBar(pageCtx, pageCtx.l10n.calendarEndDateBeforeStart);
          return false;
        }
        final leaderId = leaderIds.isNotEmpty ? leaderIds.first : null;
        final leader = leaderId != null
            ? state.resolveMemberName(leaderId, leaderText)
            : leaderText.trim();
        if (existing == null) {
          state.addPlan(FamilyPlan(
            id: state.newUniqueId('plan', state.plans.map((p) => p.id)),
            title: titleCtrl.text.trim(),
            startDate: startDate,
            endDate: endDate,
            leader: leader,
            leaderId: leaderId,
            budgetVnd: parseMoney(budgetCtrl.text),
            note: noteCtrl.text.trim(),
            spaceOwner: targetSpace,
          ));
        } else {
          state.updatePlan(existing.copyWith(
            title: titleCtrl.text.trim(),
            startDate: startDate,
            endDate: endDate,
            leader: leader,
            leaderId: leaderId,
            clearLeader: leaderId == null && leader.isEmpty,
            budgetVnd: parseMoney(budgetCtrl.text),
            spentVnd: parseMoney(spentCtrl.text),
            note: noteCtrl.text.trim(),
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: pageCtx.l10n.notebookPlan,
          children: [
            TextField(
              controller: titleCtrl,
              minLines: 1,
              maxLines: 3,
              decoration: InputDecoration(labelText: pageCtx.l10n.notebookPlanName),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubMemberPicker(
              state: state,
              space: targetSpace,
              label: pageCtx.l10n.notebookPlanLeader,
              allowClear: true,
              selectedIds: leaderIds,
              fallbackSelectedText: leaderText,
              onSelected: (picked) => setFormState(() {
                leaderIds = picked.map((c) => c.id).toList();
                leaderText = picked.isEmpty ? '' : picked.first.name;
              }),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: pageCtx.l10n.notebookTimeAndMoney,
          children: [
            Row(
              children: [
                Expanded(
                  child: HubDatePickerField(
                    label: pageCtx.l10n.commonStart,
                    value: startDate,
                    onChanged: (v) => setFormState(() => startDate = v),
                  ),
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: HubDatePickerField(
                    label: pageCtx.l10n.notebookEventDate,
                    placeholder: pageCtx.l10n.notebookNotSet,
                    value: endDate,
                    allowClear: true,
                    onChanged: (v) => setFormState(() => endDate = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: budgetCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: pageCtx.l10n.notebookBudgetOptional, suffixText: vndSign),
            ),
            if (existing != null) ...[
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: spentCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: pageCtx.l10n.clanFundSpent,
                  suffixText: vndSign,
                  helperText: pageCtx.l10n.notebookSpentHelper,
                ),
              ),
            ],
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: noteCtrl,
              minLines: 2,
              maxLines: 8,
              decoration: InputDecoration(labelText: pageCtx.l10n.commonNoteOptional),
            ),
          ],
        ),
      ],
    );
  }

  @override
  State<PlansModuleView> createState() => _PlansModuleViewState();
}

void _openPlanDetail(BuildContext context, FamilyHubState state, FamilyPlan plan) =>
    openPlanDetail(context, state, plan.id);

/// Opens a plan's page (from Hôm nay, Lịch…).
void openPlanDetail(BuildContext context, FamilyHubState state, String planId) {
  HubHaptics.selection();
  openHubItemDetail<void>(
    context,
    (_) => _PlanDetailPage(state: state, planId: planId),
  );
}

class _PlansModuleViewState extends State<PlansModuleView> {
  bool _showFinished = false;
  String? _selectedPlanId;

  Future<void> _pickTemplate({required bool isSplit}) async {
    final state = widget.state;
    final templates = planTemplatesFor(state.activeSpace, context.l10n);
    final pick = await showHubSelectSheet<String>(
      context: context,
      title: context.l10n.notebookFromTemplate,
      selectedValue: null,
      searchable: false,
      options: [
        for (final t in templates)
          HubSelectOption(
            value: t.id,
            label: t.title,
            subtitle: context.l10n.notebookTemplateSteps(t.steps.length),
            icon: _templateIcon(t.id),
          ),
      ],
    );
    if (pick?.value == null || !mounted) return;
    final plan = state.createPlanFromTemplate(templates.firstWhere((t) => t.id == pick!.value));
    if (isSplit) {
      setState(() => _selectedPlanId = plan.id);
    } else {
      _openPlanDetail(context, state, plan);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final now = hubNow();
        final plans = state.plansForSpace();
        final running = plans.where((p) => !state.isPlanFinished(p, now)).toList();
        final finished = plans.where((p) => state.isPlanFinished(p, now)).toList();
        final canAdd = state.canAddTaskIn(state.activeSpace);
        final hasTemplates = planTemplatesFor(state.activeSpace, context.l10n).isNotEmpty;
        final selectedPlan = plans.where((p) => p.id == _selectedPlanId).firstOrNull ??
            (running.isNotEmpty ? running.first : finished.firstOrNull);

        return LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : HubLayoutScope.availableWidthOf(context);
            final isWide = availableWidth >= HubBreakpoints.expanded;
            final isSplit = !widget.embedded && isWide;
            final showFab = !widget.embedded && !isWide;
            final showInlineAdd = widget.embedded || isWide;

            return Scaffold(
              backgroundColor: Colors.transparent,
              floatingActionButton: showFab && canAdd
                  ? FloatingActionButton.extended(
                      icon: const Icon(Icons.add_rounded),
                      label: Text(context.l10n.notebookCreatePlan),
                      onPressed: () => PlansModuleView.openPlanEditor(context, state),
                    )
                  : null,
              body: HubListDetail(
                forceSinglePane: widget.embedded,
                listBuilder: (listCtx, split) => ListView(
                  padding: hubPagePadding(
                    listCtx,
                    top: 12,
                    bottom: showFab ? HubSpacing.fabSafe : HubSpacing.xl,
                    availableWidth: HubLayoutScope.availableWidthOf(listCtx),
                  ),
                  children: [
                    if (canAdd) ...[
                      if (showInlineAdd) ...[
                        Wrap(
                          spacing: HubSpacing.xs,
                          runSpacing: HubSpacing.xs,
                          children: [
                            FilledButton.icon(
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: hubButtonLabel(context.l10n.notebookCreatePlan),
                              onPressed: () => PlansModuleView.openPlanEditor(listCtx, state),
                            ),
                            if (hasTemplates)
                              OutlinedButton.icon(
                                icon: const Icon(Icons.checklist_rounded, size: 18),
                                label: hubButtonLabel(context.l10n.notebookFromReadyTemplate),
                                onPressed: () => _pickTemplate(isSplit: split),
                              ),
                          ],
                        ),
                        const SizedBox(height: HubSpacing.md),
                      ] else if (hasTemplates) ...[
                        OutlinedButton.icon(
                          icon: const Icon(Icons.checklist_rounded, size: 18),
                          label: hubButtonLabel(context.l10n.notebookFromReadyTemplate),
                          onPressed: () => _pickTemplate(isSplit: false),
                        ),
                        const SizedBox(height: HubSpacing.md),
                      ],
                    ],
                    if (running.isEmpty)
                      SoftSurfaceCard(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          finished.isEmpty ? context.l10n.notebookNoPlansShort : context.l10n.notebookNoActivePlans,
                          style: TextStyle(color: AppTheme.muted(listCtx)),
                        ),
                      )
                    else
                      for (final p in running)
                        _PlanCard(
                          state: state,
                          plan: p,
                          now: now,
                          selected: split && selectedPlan?.id == p.id,
                          onTapOverride: split
                              ? () => setState(() => _selectedPlanId = p.id)
                              : null,
                        ),
                    if (finished.isNotEmpty) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          icon: Icon(_showFinished ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                          label: Text(_showFinished ? context.l10n.notebookHideDonePlans : context.l10n.notebookShowDonePlans(finished.length)),
                          onPressed: () => setState(() => _showFinished = !_showFinished),
                        ),
                      ),
                      if (_showFinished)
                        for (final p in finished)
                          _PlanCard(
                            state: state,
                            plan: p,
                            now: now,
                            selected: split && selectedPlan?.id == p.id,
                            onTapOverride: split
                                ? () => setState(() => _selectedPlanId = p.id)
                                : null,
                          ),
                    ],
                  ],
                ),
                detailPane: isSplit
                    ? (selectedPlan == null
                        ? HubEmptyState(
                            icon: Icons.flag_rounded,
                            color: AppTheme.accentViolet,
                            title: context.l10n.notebookNoPlans,
                            subtitle: canAdd
                                ? context.l10n.notebookNoPlansHint
                                : context.l10n.notebookNoPlansInSpace,
                            actionLabel: canAdd ? context.l10n.notebookCreatePlan : null,
                            onAction: canAdd
                                ? () => PlansModuleView.openPlanEditor(context, state)
                                : null,
                          )
                        : PlanDetailBody(
                            key: ValueKey(selectedPlan.id),
                            state: state,
                            planId: selectedPlan.id,
                            embeddedInSplit: true,
                          ))
                    : null,
              ),
            );
          },
        );
      },
    );
  }
}

String _planDates(FamilyPlan p) =>
    p.endDate.isEmpty ? appL10n.notebookFromDate(p.startDate) : '${p.startDate} – ${p.endDate}';

int _lateSteps(FamilyPlan p, DateTime now) {
  final today = dateOnly(now);
  return p.steps.where((s) {
    final d = parseDdMmYyyy(s.dueDate);
    return !s.done && d != null && d.isBefore(today);
  }).length;
}

class _PlanCard extends StatelessWidget {
  final FamilyHubState state;
  final FamilyPlan plan;
  final DateTime now;
  final bool selected;
  final VoidCallback? onTapOverride;
  const _PlanCard({
    required this.state,
    required this.plan,
    required this.now,
    this.selected = false,
    this.onTapOverride,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (plan.progress * 100).round();
    final leader = state.resolveMemberName(plan.leaderId, plan.leader);
    final late = plan.closed ? 0 : _lateSteps(plan, now);
    return Padding(
      padding: const EdgeInsets.only(bottom: HubSpacing.sm),
      child: SoftSurfaceCard(
        padding: const EdgeInsets.all(HubSpacing.md),
        color: selected ? AppTheme.tintSurface(context, AppTheme.accentViolet) : null,
        border: selected
            ? Border.all(color: AppTheme.accentViolet.withValues(alpha: 0.75), width: 1.5)
            : null,
        onTap: onTapOverride ?? () => _openPlanDetail(context, state, plan),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              plan.title,
              style: TextStyle(
                fontSize: HubFontSize.body,
                fontWeight: FontWeight.w700,
                height: 1.35,
                color: AppTheme.ink(context),
              ),
            ),
            const SizedBox(height: HubSpacing.xxs),
            Text(
              [_planDates(plan), if (leader.isNotEmpty) context.l10n.notebookLead(leader)].join(' · '),
              style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
            ),
            const SizedBox(height: HubSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${context.l10n.notebookStepsDone(plan.completedSteps, plan.steps.length)}${late > 0 ? ' · ${context.l10n.notebookStepsLate(late)}' : ''}',
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w700,
                      color: late > 0 ? AppTheme.loveRose : AppTheme.ink(context),
                    ),
                  ),
                ),
                Text(
                  '$pct%',
                  style: const TextStyle(
                    fontSize: HubFontSize.caption,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.accentViolet,
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: LinearProgressIndicator(
                value: plan.progress,
                minHeight: 7,
                backgroundColor: AppTheme.subtleBg(context),
                valueColor: const AlwaysStoppedAnimation(AppTheme.accentViolet),
              ),
            ),
            if (plan.budgetVnd > 0 || plan.spentVnd > 0) ...[
              const SizedBox(height: HubSpacing.xs),
              Text(
                plan.budgetVnd > 0
                    ? context.l10n.notebookSpentOfBudget(
                        state.maskedVnd(plan.spentVnd), state.maskedVnd(plan.budgetVnd))
                    : context.l10n.notebookSpentAmount(state.maskedVnd(plan.spentVnd)),
                style: TextStyle(
                  fontSize: HubFontSize.caption,
                  fontWeight: FontWeight.w600,
                  color: plan.budgetVnd > 0 && plan.spentVnd > plan.budgetVnd
                      ? AppTheme.loveRose
                      : AppTheme.muted(context),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Add or edit a step of a plan.
void _openStepForm(BuildContext context, FamilyHubState state, FamilyPlan plan, {PlanStep? existing}) {
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  final noteCtrl = TextEditingController(text: existing?.note ?? '');
  List<String> ids = existing == null
      ? <String>[]
      : HubMemberPicker.resolveInitialIds(
          state,
          plan.spaceOwner,
          existingIds:
              existing.assigneeId != null ? [existing.assigneeId!] : const [],
          legacyName: existing.assignee,
        );
  String text = existing == null
      ? ''
      : state.resolveMemberName(existing.assigneeId, existing.assignee);
  String due = existing?.dueDate ?? '';
  openFullScreenForm(
    context: context,
    title: existing == null ? context.l10n.notebookAddStepToPlan : context.l10n.notebookEditTask,
    saveLabel: context.l10n.commonSave,
    accentColor: AppTheme.accentViolet,
    deleteLabel: context.l10n.notebookDeleteThisTask,
    onDelete: (existing == null ||
            !state.canEditPlan(plan) ||
            !state.canDeleteRecords(plan.spaceOwner))
        ? null
        : () => state.removePlanStep(plan.id, existing.id),
    onSave: (pageCtx, _) {
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookEnterStep);
        return false;
      }
      final id = ids.isNotEmpty ? ids.first : null;
      final name =
          id != null ? state.resolveMemberName(id, text) : text.trim();
      if (existing == null) {
        state.addPlanStep(
          plan.id,
          PlanStep(
            id: 'ps_${hubNow().millisecondsSinceEpoch}',
            title: titleCtrl.text.trim(),
            assignee: name,
            assigneeId: id,
            dueDate: due,
            note: noteCtrl.text.trim(),
          ),
        );
      } else {
        state.updatePlanStep(
          plan.id,
          existing.copyWith(
            title: titleCtrl.text.trim(),
            assignee: name,
            assigneeId: id,
            clearAssignee: id == null && name.isEmpty,
            dueDate: due,
            note: noteCtrl.text.trim(),
          ),
        );
      }
      return true;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: pageCtx.l10n.applianceCareTask,
        children: [
          TextField(
            controller: titleCtrl,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(labelText: pageCtx.l10n.applianceCareTask),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubMemberPicker(
            state: state,
            space: plan.spaceOwner,
            label: pageCtx.l10n.notebookAssignee,
            allowClear: true,
            selectedIds: ids,
            fallbackSelectedText: text,
            onSelected: (picked) => setFormState(() {
              ids = picked.map((c) => c.id).toList();
              text = picked.isEmpty ? '' : picked.first.name;
            }),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubDatePickerField(
            label: pageCtx.l10n.financeBillDue,
            placeholder: pageCtx.l10n.commonNoDue,
            value: due,
            allowClear: true,
            onChanged: (v) => setFormState(() => due = v),
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: noteCtrl,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(labelText: pageCtx.l10n.commonNoteOptional),
          ),
        ],
      ),
    ],
  );
}

/// Money spent for a plan: Thu chi, or a Quỹ họ round for clan plans.
void _openPlanExpenseForm(BuildContext context, FamilyHubState state, FamilyPlan plan) {
  final amountCtrl = TextEditingController();
  final titleCtrl = TextEditingController();
  final clan = plan.spaceOwner == AppSpace.clan;
  final rounds = state.fundCampaigns.where((c) => !c.closed).toList();
  String? campaignId = rounds.length == 1 ? rounds.first.id : null;
  openFullScreenForm(
    context: context,
    title: context.l10n.notebookRecordPlanSpend,
    saveLabel: context.l10n.notebookRecordSpend,
    accentColor: AppTheme.accentViolet,
    onSave: (pageCtx, _) {
      final amount = parseMoney(amountCtrl.text);
      if (amount <= 0) {
        showHubSnackBar(pageCtx, pageCtx.l10n.financeEnterAmount);
        return false;
      }
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookEnterSpentOn);
        return false;
      }
      if (clan && campaignId == null) {
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookPickFundRound);
        return false;
      }
      final ok = state.recordPlanExpense(plan.id, amount: amount, title: titleCtrl.text, campaignId: campaignId);
      if (!ok) showHubSnackBar(pageCtx, pageCtx.l10n.notebookSpendFailed);
      return ok;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: plan.title,
        children: [
          TextField(
            controller: titleCtrl,
            decoration: InputDecoration(labelText: pageCtx.l10n.clanFundSpentOn),
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: amountCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: pageCtx.l10n.commonAmount, suffixText: vndSign),
          ),
          const SizedBox(height: HubSpacing.sm),
          if (clan)
            HubSelectField<String>(
              label: pageCtx.l10n.notebookSpendFromFund,
              sheetTitle: pageCtx.l10n.notebookPickClanFundRound,
              value: campaignId,
              searchable: false,
              options: [for (final c in rounds) HubSelectOption(value: c.id, label: c.title)],
              onChanged: (v) => setFormState(() => campaignId = v),
            )
          else
            Text(
              pageCtx.l10n.notebookSpendHint,
              style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(pageCtx)),
            ),
        ],
      ),
    ],
  );
}

class _PlanDetailPage extends StatefulWidget {
  final FamilyHubState state;
  final String planId;
  const _PlanDetailPage({required this.state, required this.planId});

  @override
  State<_PlanDetailPage> createState() => _PlanDetailPageState();
}

class _PlanDetailPageState extends State<_PlanDetailPage> {
  bool _sorting = false;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final match = state.plans.where((p) => p.id == widget.planId).toList();
        if (match.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: Text(context.l10n.notebookPlan)),
            body: Center(child: Text(context.l10n.notebookPlanDeleted)),
          );
        }
        final plan = match.first;
        final canEdit = state.canEditPlan(plan);

        return Scaffold(
          appBar: AppBar(
            leading: hubDetailLeading(context),
            title: Text(context.l10n.notebookPlan),
            actions: [
              if (canEdit && plan.steps.length > 1)
                IconButton(
                  tooltip: _sorting ? context.l10n.notebookDoneSorting : context.l10n.notebookSortTasks,
                  icon: Icon(_sorting ? Icons.check_rounded : Icons.swap_vert_rounded),
                  onPressed: () => setState(() => _sorting = !_sorting),
                ),
              if (canEdit)
                IconButton(
                  tooltip: context.l10n.notebookEditPlan,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => PlansModuleView.openPlanEditor(context, state, existing: plan),
                ),
            ],
          ),
          floatingActionButton: canEdit && !plan.closed
              ? FloatingActionButton.extended(
                  icon: const Icon(Icons.add_rounded),
                  label: Text(context.l10n.notebookAddTask),
                  onPressed: () => _openStepForm(context, state, plan),
                )
              : null,
          body: PlanDetailBody(
            state: state,
            planId: widget.planId,
            embeddedInSplit: false,
            sorting: _sorting,
          ),
        );
      },
    );
  }
}

class PlanDetailBody extends StatefulWidget {
  final FamilyHubState state;
  final String planId;
  final bool embeddedInSplit;
  final bool sorting;

  const PlanDetailBody({
    super.key,
    required this.state,
    required this.planId,
    this.embeddedInSplit = false,
    this.sorting = false,
  });

  @override
  State<PlanDetailBody> createState() => _PlanDetailBodyState();
}

class _PlanDetailBodyState extends State<PlanDetailBody> {
  bool _localSorting = false;

  @override
  void didUpdateWidget(covariant PlanDetailBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.planId != widget.planId) {
      _localSorting = false;
    }
  }

  void _showStep(FamilyPlan plan, PlanStep step) {
    final state = widget.state;
    final who = state.resolveMemberName(step.assigneeId, step.assignee);
    final canEdit = state.canEditPlan(plan);
    showHubDetailSheet(
      context,
      icon: Icons.checklist_rounded,
      accent: AppTheme.accentViolet,
      title: step.title,
      subtitle: step.done ? context.l10n.adminDone : null,
      tags: [plan.title],
      lines: [
        HubDetailLine(Icons.person_outline_rounded, context.l10n.notebookAssignee, who.isEmpty ? context.l10n.commonUnassigned : who),
        HubDetailLine(Icons.event_rounded, context.l10n.financeBillDue, step.dueDate.isEmpty ? context.l10n.commonNoDue : step.dueDate),
      ],
      note: step.note,
      primaryLabel: canEdit ? (step.done ? context.l10n.calendarMarkNotDone : context.l10n.commonMarkDone) : null,
      primaryIcon: step.done ? Icons.undo_rounded : Icons.check_circle_rounded,
      onPrimary: canEdit ? () => state.togglePlanStep(plan.id, step.id) : null,
      onEdit: canEdit ? () => _openStepForm(context, state, plan, existing: step) : null,
      onDelete: (canEdit && state.canDeleteRecords(plan.spaceOwner))
          ? () => deleteWithUndo(
                context,
                state: state,
                message: context.l10n.notebookTaskDeleted,
                delete: () => state.removePlanStep(plan.id, step.id),
              )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final match = state.plans.where((p) => p.id == widget.planId).toList();
        if (match.isEmpty) {
          return Center(child: Text(context.l10n.notebookPlanDeleted));
        }
        final plan = match.first;
        final now = hubNow();
        final today = dateOnly(now);
        final pct = (plan.progress * 100).round();
        final leader = state.resolveMemberName(plan.leaderId, plan.leader);
        final canEdit = state.canEditPlan(plan);
        final canSpend = canEdit &&
            (plan.spaceOwner == AppSpace.clan
                ? state.canManageFund
                : state.canEditFinance(plan.spaceOwner));
        final inviteSpace =
            plan.spaceOwner == AppSpace.clan ? AppSpace.clan : AppSpace.family;
        final canInvite = state.canInviteIn(inviteSpace) &&
            (inviteSpace != AppSpace.clan || state.hasClan);
        final isSorting = widget.embeddedInSplit ? _localSorting : widget.sorting;

        return ListView(
          padding: hubPagePadding(
            context,
            top: widget.embeddedInSplit ? HubSpacing.lg : 12,
            bottom: widget.embeddedInSplit ? HubSpacing.xl : HubSpacing.fabSafe,
            availableWidth: HubLayoutScope.availableWidthOf(context),
          ),
          children: [
            SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plan.title,
                    style: TextStyle(
                      fontSize: HubFontSize.heading,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                      color: AppTheme.ink(context),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Text(
                    [
                      _planDates(plan),
                      if (leader.isNotEmpty) context.l10n.notebookLead(leader),
                      if (plan.closed) context.l10n.adminDone,
                    ].join(' · '),
                    style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(context)),
                  ),
                  if (plan.note.isNotEmpty) ...[
                    const SizedBox(height: HubSpacing.sm),
                    Text(
                      plan.note,
                      style: TextStyle(fontSize: HubFontSize.small, height: 1.5, color: AppTheme.muted(context)),
                    ),
                  ],
                  const SizedBox(height: HubSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.l10n.notebookStepsDone(plan.completedSteps, plan.steps.length),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        '$pct%',
                        style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.accentViolet),
                      ),
                    ],
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(100),
                    child: LinearProgressIndicator(
                      value: plan.progress,
                      minHeight: 8,
                      backgroundColor: AppTheme.subtleBg(context),
                      valueColor: const AlwaysStoppedAnimation(AppTheme.accentViolet),
                    ),
                  ),
                  if (plan.budgetVnd > 0 || plan.spentVnd > 0) ...[
                    const Divider(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            plan.budgetVnd > 0
                                ? context.l10n.notebookBudgetAmount(state.maskedVnd(plan.budgetVnd))
                                : context.l10n.notebookNoBudget,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          context.l10n.notebookSpentAmount(state.maskedVnd(plan.spentVnd)),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: plan.budgetVnd > 0 && plan.spentVnd > plan.budgetVnd
                                ? AppTheme.loveRose
                                : AppTheme.primaryEmeraldDark,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: HubSpacing.sm),
                  Wrap(
                    spacing: HubSpacing.xs,
                    runSpacing: HubSpacing.xs,
                    children: [
                      if (canSpend && !plan.closed)
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.payments_outlined, size: 18),
                          label: hubButtonLabel(context.l10n.notebookRecordSpend),
                          onPressed: () => _openPlanExpenseForm(context, state, plan),
                        ),
                      if (canInvite)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.group_add_rounded, size: 18),
                          label: hubButtonLabel(context.l10n.invitationStart),
                          onPressed: () => startInvitation(
                            context,
                            space: inviteSpace,
                            title: plan.title,
                            date: parseDdMmYyyy(plan.endDate) ??
                                parseDdMmYyyy(plan.startDate),
                            note: plan.note,
                          ),
                        ),
                      if (canEdit)
                        OutlinedButton.icon(
                          icon: Icon(plan.closed ? Icons.replay_rounded : Icons.flag_circle_outlined, size: 18),
                          label: hubButtonLabel(plan.closed ? context.l10n.commonReopen : context.l10n.notebookMarkFinished),
                          onPressed: () => state.setPlanClosed(plan.id, !plan.closed),
                        ),
                      if (widget.embeddedInSplit && canEdit)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: hubButtonLabel(context.l10n.commonEdit),
                          onPressed: () => PlansModuleView.openPlanEditor(context, state, existing: plan),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: HubSpacing.md),
            if (widget.embeddedInSplit)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isSorting ? context.l10n.notebookSortTasks : context.l10n.notebookTodoList,
                      style: TextStyle(
                        fontSize: HubFontSize.body,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: AppTheme.ink(context),
                      ),
                    ),
                  ),
                  if (canEdit && plan.steps.length > 1)
                    IconButton(
                      tooltip: isSorting ? context.l10n.notebookDoneSorting : context.l10n.notebookSortTasks,
                      icon: Icon(isSorting ? Icons.check_rounded : Icons.swap_vert_rounded),
                      onPressed: () => setState(() => _localSorting = !_localSorting),
                    ),
                  if (canEdit && !plan.closed)
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: hubButtonLabel(context.l10n.notebookAddStep),
                      onPressed: () => _openStepForm(context, state, plan),
                    ),
                ],
              )
            else
              SectionHeader(title: isSorting ? context.l10n.notebookSortTasks : context.l10n.notebookTodoList),
            const SizedBox(height: HubSpacing.xs),
            if (plan.steps.isEmpty)
              SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                child: Text(context.l10n.notebookNoTasksDot, style: TextStyle(color: AppTheme.muted(context))),
              )
            else
              for (var i = 0; i < plan.steps.length; i++)
                _stepRow(context, plan, plan.steps[i], i, today, canEdit, isSorting),
          ],
        );
      },
    );
  }

  Widget _stepRow(
    BuildContext context,
    FamilyPlan plan,
    PlanStep step,
    int i,
    DateTime today,
    bool canEdit,
    bool sorting,
  ) {
    final state = widget.state;
    final who = state.resolveMemberName(step.assigneeId, step.assignee);
    final due = parseDdMmYyyy(step.dueDate);
    final late = !step.done && due != null && due.isBefore(today);
    final info = [
      if (step.dueDate.isNotEmpty) late ? context.l10n.notebookOverdueOn(_shortDate(step.dueDate)) : context.l10n.notebookDueOn(_shortDate(step.dueDate)),
      if (who.isNotEmpty) who,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: HubSpacing.xs),
      child: SoftSurfaceCard(
        padding: const EdgeInsets.fromLTRB(HubSpacing.xs, HubSpacing.sm, HubSpacing.md, HubSpacing.sm),
        onTap: sorting ? null : () => _showStep(plan, step),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!sorting)
              Checkbox(
                activeColor: AppTheme.accentViolet,
                value: step.done,
                onChanged: canEdit ? (_) => state.togglePlanStep(plan.id, step.id) : null,
              ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: HubSpacing.xs, left: sorting ? HubSpacing.sm : 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            step.title,
                            style: TextStyle(
                              fontSize: HubFontSize.body,
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                              decoration: step.done ? TextDecoration.lineThrough : null,
                              color: step.done ? AppTheme.muted(context) : AppTheme.ink(context),
                            ),
                          ),
                        ),
                        if (late) ...[
                          const SizedBox(width: HubSpacing.xs),
                          StatusPill.role(
                            label: context.l10n.commonOverdue,
                            role: HubColors.danger(context),
                          ),
                        ],
                      ],
                    ),
                    if (info.isNotEmpty) ...[
                      const SizedBox(height: HubSpacing.xxs),
                      Text(
                        info,
                        style: TextStyle(
                          fontSize: HubFontSize.caption,
                          fontWeight: late ? FontWeight.w700 : FontWeight.w400,
                          color: late ? AppTheme.loveRose : AppTheme.muted(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (sorting) ...[
              IconButton(
                tooltip: context.l10n.commonMoveUp,
                icon: const Icon(Icons.arrow_upward_rounded, size: 20),
                onPressed: i == 0 ? null : () => state.movePlanStep(plan.id, step.id, -1),
              ),
              IconButton(
                tooltip: context.l10n.commonMoveDown,
                icon: const Icon(Icons.arrow_downward_rounded, size: 20),
                onPressed: i == plan.steps.length - 1 ? null : () => state.movePlanStep(plan.id, step.id, 1),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
