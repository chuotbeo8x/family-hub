import 'package:flutter/material.dart';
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

String _fmt(DateTime dt) =>
    '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

String _shortDate(String ddmmyyyy) {
  final d = FamilyHubState.parseDdMmYyyy(ddmmyyyy);
  if (d == null) return ddmmyyyy;
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
}

const _weekdayOptions = <HubSelectOption<int>>[
  HubSelectOption(value: 1, label: 'T2'),
  HubSelectOption(value: 2, label: 'T3'),
  HubSelectOption(value: 3, label: 'T4'),
  HubSelectOption(value: 4, label: 'T5'),
  HubSelectOption(value: 5, label: 'T6'),
  HubSelectOption(value: 6, label: 'T7'),
  HubSelectOption(value: 7, label: 'CN'),
];

const _lunarOptions = <HubSelectOption<int>>[
  HubSelectOption(value: 1, label: 'Mùng 1'),
  HubSelectOption(value: 8, label: 'Ngày 8'),
  HubSelectOption(value: 14, label: 'Ngày 14'),
  HubSelectOption(value: 15, label: 'Rằm'),
  HubSelectOption(value: 23, label: 'Ngày 23'),
  HubSelectOption(value: 30, label: 'Cuối tháng'),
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
  String recurrence = existing?.recurrence ?? 'Một lần';
  if (recurrence == 'Hằng tuần') recurrence = 'Theo thứ';
  Set<int> lunarDays = {...?existing?.lunarDays};
  Set<int> weekdays = {...?existing?.repeatWeekdays};
  if (recurrence == 'Theo thứ' && weekdays.isEmpty) {
    final d = FamilyHubState.parseDdMmYyyy(dueDate);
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
    title: existing == null ? 'Thêm việc' : 'Sửa việc',
    saveLabel: 'Lưu',
    accentColor: AppTheme.accentTeal,
    deleteLabel: 'Xoá việc này',
    onDelete: (existing == null || !state.canDeleteRecords(targetSpace) || !state.canEditTask(existing))
        ? null
        : () => state.removeTask(existing.id),
    onSave: (pageCtx, setFormState) {
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tên việc.');
        return false;
      }
      if (recurrence == 'Hằng tháng' && dueDate.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn ngày bắt đầu để biết làm vào ngày mấy hằng tháng.');
        return false;
      }
      if (recurrence == 'Theo thứ' && weekdays.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn ít nhất một thứ trong tuần.');
        return false;
      }
      if (recurrence == 'Theo ngày âm' && lunarDays.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn ít nhất một ngày âm.');
        return false;
      }
      final time = (recurrence == 'Theo giờ' || dueTime.isEmpty) ? null : dueTime;
      final remindBefore = time == null || remind < 0 ? null : remind;
      final assignee = assigneeIds.isNotEmpty
          ? state.resolveMemberNames(assigneeIds, assigneeText)
          : 'Chưa giao';
      final wd = recurrence == 'Theo thứ' ? (weekdays.toList()..sort()) : const <int>[];
      final ld = recurrence == 'Theo ngày âm' ? (lunarDays.toList()..sort()) : const <int>[];
      if (existing == null) {
        state.addTask(HouseholdTask(
          id: state.newUniqueId('task', state.tasks.map((t) => t.id)),
          title: titleCtrl.text.trim(),
          assignee: assignee,
          assigneeIds: assigneeIds,
          dueDate: dueDate,
          dueTime: time,
          recurrence: recurrence,
          repeatWeekdays: wd,
          lunarDays: ld,
          repeatIntervalHours: recurrence == 'Theo giờ' ? repeatIntervalHours : null,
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
          dueDate: dueDate,
          dueTime: time,
          clearDueTime: time == null,
          recurrence: recurrence,
          repeatWeekdays: wd,
          lunarDays: ld,
          repeatIntervalHours: recurrence == 'Theo giờ' ? repeatIntervalHours : null,
          clearRepeatInterval: recurrence != 'Theo giờ',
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
          title: 'Việc cần làm',
          children: [
            TextField(
              controller: titleCtrl,
              minLines: 1,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Tên việc'),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubMemberPicker(
              state: state,
              space: targetSpace,
              label: 'Người làm',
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
              label: 'Nhóm việc',
              value: category,
              options: [for (final c in categories) HubSelectOption(value: c, label: c)],
              onChanged: (v) => setFormState(() => category = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Khi nào làm',
          children: [
            HubChoiceChips<String>(
              label: 'Lặp lại',
              value: recurrence,
              options: const [
                HubSelectOption(value: 'Một lần', label: 'Một lần'),
                HubSelectOption(value: 'Hằng ngày', label: 'Hằng ngày'),
                HubSelectOption(value: 'Theo thứ', label: 'Theo thứ'),
                HubSelectOption(value: 'Hằng tháng', label: 'Hằng tháng'),
                HubSelectOption(value: 'Theo ngày âm', label: 'Theo ngày âm'),
                HubSelectOption(value: 'Theo giờ', label: 'Theo giờ'),
              ],
              onChanged: (v) => setFormState(() => recurrence = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            if (recurrence == 'Một lần')
              HubDatePickerField(
                label: 'Hạn',
                placeholder: 'Không có hạn',
                value: dueDate,
                allowClear: true,
                onChanged: (v) => setFormState(() => dueDate = v),
              ),
            if (recurrence == 'Hằng tháng')
              HubDatePickerField(
                label: 'Bắt đầu từ ngày',
                value: dueDate,
                onChanged: (v) => setFormState(() => dueDate = v),
              ),
            if (recurrence == 'Hằng tháng' && (FamilyHubState.parseDdMmYyyy(dueDate)?.day ?? 0) > 28) ...[
              const SizedBox(height: HubSpacing.xxs),
              Text(
                'Tháng nào không có ngày này thì làm vào ngày cuối tháng.',
                style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(pageCtx)),
              ),
            ],
            if (recurrence == 'Theo thứ')
              HubMultiChips<int>(
                label: 'Vào thứ',
                values: weekdays,
                options: _weekdayOptions,
                oneRow: true,
                onChanged: (v) => setFormState(() => weekdays = v),
              ),
            if (recurrence == 'Theo ngày âm')
              HubMultiChips<int>(
                label: 'Ngày âm trong tháng',
                values: lunarDays,
                options: _lunarOptions,
                onChanged: (v) => setFormState(() => lunarDays = v),
              ),
            if (recurrence == 'Theo giờ') ...[
              HubChoiceChips<int>(
                label: 'Cách nhau',
                value: repeatIntervalHours,
                options: const [
                  HubSelectOption(value: 1, label: '1 giờ'),
                  HubSelectOption(value: 2, label: '2 giờ'),
                  HubSelectOption(value: 3, label: '3 giờ'),
                  HubSelectOption(value: 4, label: '4 giờ'),
                  HubSelectOption(value: 6, label: '6 giờ'),
                  HubSelectOption(value: 8, label: '8 giờ'),
                ],
                onChanged: (v) => setFormState(() => repeatIntervalHours = v),
              ),
              const SizedBox(height: HubSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: HubSelectField<int>(
                      label: 'Từ giờ',
                      sheetTitle: 'Chọn giờ bắt đầu',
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
                      label: 'Đến giờ',
                      sheetTitle: 'Chọn giờ kết thúc',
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
            if (recurrence != 'Theo giờ') ...[
              const SizedBox(height: HubSpacing.sm),
              HubTimePickerField(
                label: 'Giờ (nếu cần)',
                value: dueTime,
                allowClear: true,
                showQuickPresets: false,
                onChanged: (v) => setFormState(() => dueTime = v),
              ),
              if (dueTime.isNotEmpty) ...[
                const SizedBox(height: HubSpacing.sm),
                HubChoiceChips<int>(
                  label: 'Nhắc',
                  value: remind,
                  options: const [
                    HubSelectOption(value: -1, label: 'Không nhắc'),
                    HubSelectOption(value: 0, label: 'Đúng giờ'),
                    HubSelectOption(value: 15, label: 'Trước 15 phút'),
                    HubSelectOption(value: 60, label: 'Trước 1 giờ'),
                  ],
                  onChanged: (v) => setFormState(() => remind = v),
                ),
              ],
            ],
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Ghi chú',
          children: [
            TextField(
              controller: noteCtrl,
              minLines: 2,
              maxLines: 6,
              decoration: const InputDecoration(labelText: 'Ghi chú (nếu cần)'),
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
        title: _onlyMine ? 'Không có việc nào của ${state.actingDisplayName}' : 'Chưa có việc nào',
        subtitle: canAdd
            ? 'Thêm việc mới hoặc chọn một việc ở danh sách bên trái.'
            : 'Chọn một việc ở danh sách bên trái để xem chi tiết.',
        actionLabel: canAdd ? 'Thêm việc' : null,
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
    final canComplete = state.canCompleteTask(task);
    final canDelete = canEdit && state.canDeleteRecords(task.spaceOwner);
    final statusRole = doneNow
        ? HubColors.success(context)
        : (group == TaskGroup.overdue
            ? HubColors.danger(context)
            : HubColors.accent(context, AppTheme.accentTeal));
    final statusLabel = doneNow
        ? 'Hoàn thành'
        : (group == TaskGroup.overdue ? 'Quá hạn' : 'Đang làm');

    String whenHistory(String iso) {
      final d = DateTime.tryParse(iso);
      if (d == null) return '';
      String two(int v) => v.toString().padLeft(2, '0');
      return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
    }

    final lines = <HubDetailLine>[
      HubDetailLine(
        Icons.person_outline_rounded,
        'Người phụ trách',
        assignees.isEmpty ? 'Chưa giao' : assignees,
        onTap: firstPid == null ? null : () => openMemberProfile(context, firstPid),
      ),
      if (task.recurrence == 'Một lần')
        HubDetailLine(
          Icons.event_rounded,
          'Hạn',
          task.hasDue
              ? '${task.dueDate}${task.dueTime != null ? ' lúc ${task.dueTime}' : ''}'
              : 'Không có hạn',
        )
      else
        HubDetailLine(Icons.event_repeat_rounded, 'Lặp lại', task.scheduleSummary),
      if (task.remindBefore != null && task.dueTime != null)
        HubDetailLine(
          Icons.notifications_active_outlined,
          'Nhắc',
          task.remindBefore == 0 ? 'Đúng giờ' : 'Trước ${remindLabel(task.remindBefore!)}',
        ),
      if (task.createdByName.isNotEmpty)
        HubDetailLine(Icons.assignment_ind_outlined, 'Người giao', task.createdByName),
      for (final h in task.history.take(5))
        HubDetailLine(Icons.check_rounded, 'Đã làm', '${h.byName} · ${whenHistory(h.atIso)}'),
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
                      Text('Ghi chú', style: HubText.caption(context)),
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
            label: doneNow ? 'Đánh dấu chưa xong' : 'Đánh dấu xong',
            icon: doneNow ? Icons.undo_rounded : Icons.check_circle_rounded,
            expand: true,
            size: HubButtonSize.lg,
            onPressed: () => state.toggleTaskCompleted(task.id),
          ),
          HubGap.sm,
        ],
        Wrap(
          spacing: HubSpacing.xs,
          runSpacing: HubSpacing.xs,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.group_add_rounded, size: 18),
              label: hubButtonLabel('Mời tham gia'),
              onPressed: () => startInvitation(
                context,
                space: task.spaceOwner == AppSpace.clan ? AppSpace.clan : AppSpace.family,
                title: task.title,
                date: FamilyHubState.parseDdMmYyyy(task.dueDate),
              ),
            ),
            if (canEdit)
              OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: hubButtonLabel('Sửa'),
                onPressed: () => openTaskForm(context, state, existing: task),
              ),
            if (canDelete)
              OutlinedButton.icon(
                style: hubDangerOutlinedStyle(context),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: hubButtonLabel('Xoá'),
                onPressed: () async {
                  final confirmed = await confirmDeleteDialog(
                    context,
                    title: 'Xoá việc này?',
                    message: 'Xoá "${task.title}" khỏi danh sách việc.',
                    confirmLabel: 'Xoá',
                  );
                  if (!confirmed || !context.mounted) return;
                  deleteWithUndo(
                    context,
                    state: state,
                    message: 'Đã xoá việc.',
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
                      label: const Text('Thêm việc'),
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
                    title: Text('Chỉ việc của ${state.actingDisplayName} ($myCount)'),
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
                                label: hubButtonLabel('Thêm việc'),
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
                              label: hubButtonLabel('Thêm việc'),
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
                                ? (_onlyMine ? 'Không có việc của ${state.actingDisplayName}.' : 'Chưa có việc.')
                                : 'Xong hết việc rồi.',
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
                            label: Text(_showDone ? 'Ẩn việc đã xong' : 'Xem việc đã xong (${done.length})'),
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
    final due = FamilyHubState.parseDdMmYyyy(task.dueDate);
    final String when;
    if (task.recurrence == 'Một lần') {
      when = !task.hasDue
          ? 'Không có hạn'
          : '${late ? 'Quá hạn' : 'Hạn'} ${_shortDate(task.dueDate)}${task.dueTime != null ? ' lúc ${task.dueTime}' : ''}';
    } else if (group == TaskGroup.upcoming) {
      final next = task.nextOccurrence(now, due);
      when = '${task.scheduleSummary}${next != null ? ' · lần tới ${_shortDate(_fmt(next))}' : ''}';
    } else {
      when = task.scheduleSummary;
    }
    final lastDone = task.history.isNotEmpty && doneNow ? ' · ${task.history.first.byName} làm' : '';
    final canTick = state.canCompleteTask(task);
    return Padding(
      padding: const EdgeInsets.only(bottom: HubSpacing.sm),
      child: SoftSurfaceCard(
        padding: const EdgeInsets.fromLTRB(HubSpacing.xs, HubSpacing.sm, HubSpacing.md, HubSpacing.sm),
        color: selected ? AppTheme.tintSurface(context, AppTheme.accentTeal) : null,
        border: selected
            ? Border.all(color: AppTheme.accentTeal.withValues(alpha: 0.75), width: 1.5)
            : null,
        onTap: onTapOverride ?? () => showTaskDetail(context, state, task),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
                    Text(
                      task.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: HubFontSize.body,
                        height: 1.35,
                        decoration: doneNow ? TextDecoration.lineThrough : null,
                        color: doneNow ? AppTheme.muted(context) : AppTheme.ink(context),
                      ),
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
    List<String> leaderIds = existing?.leaderId != null ? [existing!.leaderId!] : <String>[];
    String leaderText = existing == null ? '' : state.resolveMemberName(existing.leaderId, existing.leader);
    final budgetCtrl = TextEditingController(
      text: existing != null && existing.budgetVnd > 0 ? '${existing.budgetVnd}' : '',
    );
    final spentCtrl = TextEditingController(
      text: existing != null && existing.spentVnd > 0 ? '${existing.spentVnd}' : '',
    );
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    String startDate = existing?.startDate ?? '';
    String endDate = existing?.endDate ?? '';
    int money(TextEditingController c) => int.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Tạo kế hoạch' : 'Sửa kế hoạch',
      saveLabel: 'Lưu',
      accentColor: AppTheme.accentViolet,
      deleteLabel: 'Xoá kế hoạch này',
      onDelete: (existing == null || !state.canDeleteRecords(targetSpace) || !state.canEditPlan(existing))
          ? null
          : () => state.removePlan(existing.id),
      onSave: (pageCtx, setFormState) {
        if (titleCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Nhập tên kế hoạch.');
          return false;
        }
        if (startDate.isEmpty) {
          showHubSnackBar(pageCtx, 'Chọn ngày bắt đầu.');
          return false;
        }
        final s0 = FamilyHubState.parseDdMmYyyy(startDate);
        final e0 = FamilyHubState.parseDdMmYyyy(endDate);
        if (s0 != null && e0 != null && e0.isBefore(s0)) {
          showHubSnackBar(pageCtx, 'Ngày kết thúc phải sau ngày bắt đầu.');
          return false;
        }
        final leaderId = leaderIds.isNotEmpty ? leaderIds.first : null;
        final leader = leaderId != null ? state.resolveMemberName(leaderId, leaderText) : '';
        if (existing == null) {
          state.addPlan(FamilyPlan(
            id: state.newUniqueId('plan', state.plans.map((p) => p.id)),
            title: titleCtrl.text.trim(),
            startDate: startDate,
            endDate: endDate,
            leader: leader,
            leaderId: leaderId,
            budgetVnd: money(budgetCtrl),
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
            clearLeader: leaderId == null,
            budgetVnd: money(budgetCtrl),
            spentVnd: money(spentCtrl),
            note: noteCtrl.text.trim(),
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Kế hoạch',
          children: [
            TextField(
              controller: titleCtrl,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Tên kế hoạch'),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubMemberPicker(
              state: state,
              space: targetSpace,
              label: 'Người lo chính',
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
          title: 'Thời gian và tiền',
          children: [
            Row(
              children: [
                Expanded(
                  child: HubDatePickerField(
                    label: 'Bắt đầu',
                    value: startDate,
                    onChanged: (v) => setFormState(() => startDate = v),
                  ),
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: HubDatePickerField(
                    label: 'Ngày diễn ra',
                    placeholder: 'Chưa định',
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
              decoration: const InputDecoration(labelText: 'Dự trù (nếu có)', suffixText: 'đ'),
            ),
            if (existing != null) ...[
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: spentCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Đã chi',
                  suffixText: 'đ',
                  helperText: 'Tự cộng khi bấm "Ghi chi". Chỉ sửa tay khi cần chỉnh lại.',
                ),
              ),
            ],
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: noteCtrl,
              minLines: 2,
              maxLines: 8,
              decoration: const InputDecoration(labelText: 'Ghi chú (nếu cần)'),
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
    final templates = planTemplatesFor(state.activeSpace);
    final pick = await showHubSelectSheet<String>(
      context: context,
      title: 'Tạo từ mẫu',
      selectedValue: null,
      searchable: false,
      options: [
        for (final t in templates)
          HubSelectOption(
            value: t.id,
            label: t.title,
            subtitle: '${t.steps.length} việc, có sẵn hạn từng việc',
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
        final hasTemplates = planTemplatesFor(state.activeSpace).isNotEmpty;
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
                      label: const Text('Tạo kế hoạch'),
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
                              label: hubButtonLabel('Tạo kế hoạch'),
                              onPressed: () => PlansModuleView.openPlanEditor(listCtx, state),
                            ),
                            if (hasTemplates)
                              OutlinedButton.icon(
                                icon: const Icon(Icons.checklist_rounded, size: 18),
                                label: hubButtonLabel('Tạo từ mẫu có sẵn'),
                                onPressed: () => _pickTemplate(isSplit: split),
                              ),
                          ],
                        ),
                        const SizedBox(height: HubSpacing.md),
                      ] else if (hasTemplates) ...[
                        OutlinedButton.icon(
                          icon: const Icon(Icons.checklist_rounded, size: 18),
                          label: hubButtonLabel('Tạo từ mẫu có sẵn'),
                          onPressed: () => _pickTemplate(isSplit: false),
                        ),
                        const SizedBox(height: HubSpacing.md),
                      ],
                    ],
                    if (running.isEmpty)
                      SoftSurfaceCard(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          finished.isEmpty ? 'Chưa có kế hoạch.' : 'Không có kế hoạch nào đang làm.',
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
                          label: Text(_showFinished ? 'Ẩn kế hoạch đã xong' : 'Kế hoạch đã xong (${finished.length})'),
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
                            title: 'Chưa có kế hoạch nào',
                            subtitle: canAdd
                                ? 'Tạo kế hoạch mới hoặc bắt đầu từ mẫu có sẵn.'
                                : 'Chưa có kế hoạch nào trong không gian này.',
                            actionLabel: canAdd ? 'Tạo kế hoạch' : null,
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
    p.endDate.isEmpty ? 'Từ ${p.startDate}' : '${p.startDate} – ${p.endDate}';

int _lateSteps(FamilyPlan p, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return p.steps.where((s) {
    final d = FamilyHubState.parseDdMmYyyy(s.dueDate);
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
              [_planDates(plan), if (leader.isNotEmpty) 'Lo chính: $leader'].join(' · '),
              style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
            ),
            const SizedBox(height: HubSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Xong ${plan.completedSteps}/${plan.steps.length} việc${late > 0 ? ' · $late việc quá hạn' : ''}',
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
                    ? 'Đã chi ${state.maskMoney('${formatVndDigits(plan.spentVnd)} đ')} / dự trù ${state.maskMoney('${formatVndDigits(plan.budgetVnd)} đ')}'
                    : 'Đã chi ${state.maskMoney('${formatVndDigits(plan.spentVnd)} đ')}',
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
  List<String> ids = existing?.assigneeId != null ? [existing!.assigneeId!] : <String>[];
  String text = existing == null ? '' : state.resolveMemberName(existing.assigneeId, existing.assignee);
  String due = existing?.dueDate ?? '';
  openFullScreenForm(
    context: context,
    title: existing == null ? 'Thêm việc vào kế hoạch' : 'Sửa việc',
    saveLabel: 'Lưu',
    accentColor: AppTheme.accentViolet,
    deleteLabel: 'Xoá việc này',
    onDelete: existing == null || !state.canEditPlan(plan)
        ? null
        : () => state.removePlanStep(plan.id, existing.id),
    onSave: (pageCtx, _) {
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập việc cần làm.');
        return false;
      }
      final id = ids.isNotEmpty ? ids.first : null;
      final name = id != null ? state.resolveMemberName(id, text) : '';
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
            clearAssignee: id == null,
            dueDate: due,
            note: noteCtrl.text.trim(),
          ),
        );
      }
      return true;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: 'Việc cần làm',
        children: [
          TextField(
            controller: titleCtrl,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Việc cần làm'),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubMemberPicker(
            state: state,
            space: plan.spaceOwner,
            label: 'Người làm',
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
            label: 'Hạn',
            placeholder: 'Không có hạn',
            value: due,
            allowClear: true,
            onChanged: (v) => setFormState(() => due = v),
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: noteCtrl,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Ghi chú (nếu cần)'),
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
    title: 'Ghi chi cho kế hoạch',
    saveLabel: 'Ghi chi',
    accentColor: AppTheme.accentViolet,
    onSave: (pageCtx, _) {
      final amount = int.tryParse(amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      if (amount <= 0) {
        showHubSnackBar(pageCtx, 'Nhập số tiền.');
        return false;
      }
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập chi cho việc gì.');
        return false;
      }
      if (clan && campaignId == null) {
        showHubSnackBar(pageCtx, 'Chọn đợt quỹ để chi.');
        return false;
      }
      final ok = state.recordPlanExpense(plan.id, amount: amount, title: titleCtrl.text, campaignId: campaignId);
      if (!ok) showHubSnackBar(pageCtx, 'Chưa ghi được khoản chi.');
      return ok;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: plan.title,
        children: [
          TextField(
            controller: titleCtrl,
            decoration: const InputDecoration(labelText: 'Chi cho việc gì'),
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: amountCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Số tiền', suffixText: 'đ'),
          ),
          const SizedBox(height: HubSpacing.sm),
          if (clan)
            HubSelectField<String>(
              label: 'Chi từ đợt quỹ',
              sheetTitle: 'Chọn đợt quỹ họ',
              value: campaignId,
              searchable: false,
              options: [for (final c in rounds) HubSelectOption(value: c.id, label: c.title)],
              onChanged: (v) => setFormState(() => campaignId = v),
            )
          else
            Text(
              'Khoản chi được ghi vào Thu chi (nhóm "Kế hoạch") và cộng vào "Đã chi" của kế hoạch.',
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
            appBar: AppBar(title: const Text('Kế hoạch')),
            body: const Center(child: Text('Kế hoạch đã được xoá.')),
          );
        }
        final plan = match.first;
        final canEdit = state.canEditPlan(plan);

        return Scaffold(
          appBar: AppBar(
            leading: hubDetailLeading(context),
            title: const Text('Kế hoạch'),
            actions: [
              if (canEdit && plan.steps.length > 1)
                IconButton(
                  tooltip: _sorting ? 'Xong sắp xếp' : 'Sắp xếp việc',
                  icon: Icon(_sorting ? Icons.check_rounded : Icons.swap_vert_rounded),
                  onPressed: () => setState(() => _sorting = !_sorting),
                ),
              if (canEdit)
                IconButton(
                  tooltip: 'Sửa kế hoạch',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => PlansModuleView.openPlanEditor(context, state, existing: plan),
                ),
            ],
          ),
          floatingActionButton: canEdit && !plan.closed
              ? FloatingActionButton.extended(
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Thêm việc'),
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
      subtitle: step.done ? 'Đã xong' : null,
      tags: [plan.title],
      lines: [
        HubDetailLine(Icons.person_outline_rounded, 'Người làm', who.isEmpty ? 'Chưa giao' : who),
        HubDetailLine(Icons.event_rounded, 'Hạn', step.dueDate.isEmpty ? 'Không có hạn' : step.dueDate),
      ],
      note: step.note,
      primaryLabel: canEdit ? (step.done ? 'Đánh dấu chưa xong' : 'Đánh dấu xong') : null,
      primaryIcon: step.done ? Icons.undo_rounded : Icons.check_circle_rounded,
      onPrimary: canEdit ? () => state.togglePlanStep(plan.id, step.id) : null,
      onEdit: canEdit ? () => _openStepForm(context, state, plan, existing: step) : null,
      onDelete: canEdit
          ? () => deleteWithUndo(
                context,
                state: state,
                message: 'Đã xoá việc.',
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
          return const Center(child: Text('Kế hoạch đã được xoá.'));
        }
        final plan = match.first;
        final now = hubNow();
        final today = DateTime(now.year, now.month, now.day);
        final pct = (plan.progress * 100).round();
        final leader = state.resolveMemberName(plan.leaderId, plan.leader);
        final canEdit = state.canEditPlan(plan);
        final canSpend = canEdit && (plan.spaceOwner != AppSpace.clan || state.canManageFund);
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
                      if (leader.isNotEmpty) 'Lo chính: $leader',
                      if (plan.closed) 'Đã xong',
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
                          'Xong ${plan.completedSteps}/${plan.steps.length} việc',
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
                                ? 'Dự trù ${state.maskMoney('${formatVndDigits(plan.budgetVnd)} đ')}'
                                : 'Chưa dự trù',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          'Đã chi ${state.maskMoney('${formatVndDigits(plan.spentVnd)} đ')}',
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
                          label: hubButtonLabel('Ghi chi'),
                          onPressed: () => _openPlanExpenseForm(context, state, plan),
                        ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.group_add_rounded, size: 18),
                        label: hubButtonLabel('Mời dự'),
                        onPressed: () => startInvitation(
                          context,
                          space: plan.spaceOwner == AppSpace.clan ? AppSpace.clan : AppSpace.family,
                          title: plan.title,
                          date: FamilyHubState.parseDdMmYyyy(plan.endDate) ??
                              FamilyHubState.parseDdMmYyyy(plan.startDate),
                          note: plan.note,
                        ),
                      ),
                      if (canEdit)
                        OutlinedButton.icon(
                          icon: Icon(plan.closed ? Icons.replay_rounded : Icons.flag_circle_outlined, size: 18),
                          label: hubButtonLabel(plan.closed ? 'Mở lại' : 'Đánh dấu đã xong'),
                          onPressed: () => state.setPlanClosed(plan.id, !plan.closed),
                        ),
                      if (widget.embeddedInSplit && canEdit)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: hubButtonLabel('Sửa'),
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
                      isSorting ? 'Sắp xếp việc' : 'Các việc cần làm',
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
                      tooltip: isSorting ? 'Xong sắp xếp' : 'Sắp xếp việc',
                      icon: Icon(isSorting ? Icons.check_rounded : Icons.swap_vert_rounded),
                      onPressed: () => setState(() => _localSorting = !_localSorting),
                    ),
                  if (canEdit && !plan.closed)
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: hubButtonLabel('Thêm bước'),
                      onPressed: () => _openStepForm(context, state, plan),
                    ),
                ],
              )
            else
              SectionHeader(title: isSorting ? 'Sắp xếp việc' : 'Các việc cần làm'),
            const SizedBox(height: HubSpacing.xs),
            if (plan.steps.isEmpty)
              SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                child: Text('Chưa có việc nào.', style: TextStyle(color: AppTheme.muted(context))),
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
    final due = FamilyHubState.parseDdMmYyyy(step.dueDate);
    final late = !step.done && due != null && due.isBefore(today);
    final info = [
      if (step.dueDate.isNotEmpty) '${late ? 'Quá hạn' : 'Hạn'} ${_shortDate(step.dueDate)}',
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
                    Text(
                      step.title,
                      style: TextStyle(
                        fontSize: HubFontSize.body,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                        decoration: step.done ? TextDecoration.lineThrough : null,
                        color: step.done ? AppTheme.muted(context) : AppTheme.ink(context),
                      ),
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
                tooltip: 'Lên trên',
                icon: const Icon(Icons.arrow_upward_rounded, size: 20),
                onPressed: i == 0 ? null : () => state.movePlanStep(plan.id, step.id, -1),
              ),
              IconButton(
                tooltip: 'Xuống dưới',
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
