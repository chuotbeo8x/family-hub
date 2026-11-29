import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/utils/money_format.dart';
import '../../events/presentation/invitation_screens.dart';
import 'item_detail_sheets.dart';


String _formatDdMmYyyy(DateTime dt) =>
    '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

const _taskWeekdayLabels = <(int, String)>[
  (1, 'T2'),
  (2, 'T3'),
  (3, 'T4'),
  (4, 'T5'),
  (5, 'T6'),
  (6, 'T7'),
  (7, 'CN'),
];

/// Add or edit a household task (full-screen form).
void openTaskForm(
  BuildContext context,
  FamilyHubState state, {
  HouseholdTask? existing,
}) {
  final targetSpace = existing?.spaceOwner ?? state.activeSpace;
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  List<String> selectedAssigneeIds = HubMemberPicker.resolveInitialIds(
    state,
    targetSpace,
    existingIds: existing?.assigneeIds ?? const [],
    legacyName: existing?.assignee ?? state.actingDisplayName,
  );
  String assigneeText = existing != null
      ? state.resolveMemberNames(existing.assigneeIds, existing.assignee)
      : state.actingDisplayName;
  final noteCtrl = TextEditingController(text: existing?.note ?? '');
  DateTime pickedDate = (existing != null
          ? FamilyHubState.parseDdMmYyyy(existing.dueDate)
          : null) ??
      DateTime.now();
  String? dueTime = existing?.dueTime;
  String recurrence = existing?.recurrence ?? 'Một lần';
  if (recurrence == 'Hằng tuần') recurrence = 'Theo thứ';
  List<int> lunarDays = existing != null && existing.lunarDays.isNotEmpty
      ? List<int>.from(existing.lunarDays)
      : [1, 15];
  List<int> repeatWeekdays = existing != null && existing.repeatWeekdays.isNotEmpty
      ? List<int>.from(existing.repeatWeekdays)
      : <int>[pickedDate.weekday];
  int repeatIntervalHours = existing?.repeatIntervalHours ?? 2;
  int activeStartHour = existing?.activeStartHour ?? 7;
  int activeEndHour = existing?.activeEndHour ?? 21;

  String category = existing?.category ??
      (targetSpace == AppSpace.clan
          ? 'Việc họ'
          : (targetSpace == AppSpace.personal ? 'Cá nhân' : 'Việc nhà'));

  openFullScreenForm(
    context: context,
    title: existing == null ? 'Thêm việc cần làm' : 'Chỉnh sửa công việc',
    saveLabel: 'Lưu',
    accentColor: AppTheme.accentTeal,
    deleteLabel: 'Xóa công việc này',
    onDelete: (existing == null || !state.canDeleteRecords(targetSpace))
        ? null
        : () => state.removeTask(existing.id),
    onSave: (pageCtx, setFormState) {
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tên công việc.');
        return false;
      }
      final normalizedWeekdays = recurrence == 'Theo thứ'
          ? (repeatWeekdays.isEmpty
              ? <int>[pickedDate.weekday]
              : (List<int>.from(repeatWeekdays)..sort()))
          : const <int>[];
      final dueStr = _formatDdMmYyyy(pickedDate);
      final resolvedAssignee = selectedAssigneeIds.isNotEmpty
          ? state.resolveMemberNames(selectedAssigneeIds, assigneeText)
          : (assigneeText.trim().isEmpty ? 'Chưa giao' : assigneeText.trim());
      if (existing == null) {
        state.addTask(HouseholdTask(
          id: 'task_${DateTime.now().millisecondsSinceEpoch}',
          title: titleCtrl.text.trim(),
          assignee: resolvedAssignee,
          assigneeIds: selectedAssigneeIds,
          dueDate: dueStr,
          dueTime: dueTime,
          recurrence: recurrence,
          repeatWeekdays: normalizedWeekdays,
          lunarDays: recurrence == 'Theo ngày âm' ? lunarDays : const [],
          repeatIntervalHours:
              recurrence == 'Theo giờ' ? repeatIntervalHours : null,
          activeStartHour: activeStartHour,
          activeEndHour: activeEndHour,
          category: category,
          note: noteCtrl.text.trim(),
          spaceOwner: state.activeSpace,
        ));
      } else {
        state.updateTask(existing.copyWith(
          title: titleCtrl.text.trim(),
          assignee: resolvedAssignee,
          assigneeIds: selectedAssigneeIds,
          dueDate: dueStr,
          dueTime: dueTime,
          clearDueTime: dueTime == null,
          recurrence: recurrence,
          repeatWeekdays: normalizedWeekdays,
          lunarDays: recurrence == 'Theo ngày âm' ? lunarDays : const [],
          repeatIntervalHours:
              recurrence == 'Theo giờ' ? repeatIntervalHours : null,
          clearRepeatInterval: recurrence != 'Theo giờ',
          activeStartHour: activeStartHour,
          activeEndHour: activeEndHour,
          category: category,
          note: noteCtrl.text.trim(),
        ));
      }
      return true;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: 'Nội dung công việc',
        children: [
          TextField(
            controller: titleCtrl,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Tên việc cần làm',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubMemberPicker(
            state: state,
            space: targetSpace,
            label: 'Người phụ trách',
            multiSelect: true,
            allowClear: true,
            selectedIds: selectedAssigneeIds,
            fallbackSelectedText: assigneeText,
            onSelected: (picked) {
              setFormState(() {
                selectedAssigneeIds = picked.map((c) => c.id).toList();
                assigneeText = picked.map((c) => c.name).join(', ');
              });
            },
          ),
          const SizedBox(height: HubSpacing.sm),
          HubChoiceChips<String>(
            label: 'Nhóm việc',
            value: category,
            options: const [
              HubSelectOption(value: 'Việc nhà', label: 'Việc nhà'),
              HubSelectOption(value: 'Cá nhân', label: 'Cá nhân'),
              HubSelectOption(value: 'Việc họ', label: 'Việc dòng họ'),
              HubSelectOption(value: 'Sửa chữa', label: 'Sửa chữa / Bảo trì'),
            ],
            onChanged: (v) => setFormState(() => category = v),
          ),
        ],
      ),
      const SizedBox(height: HubSpacing.md),
      HubFormSection(
        title: 'Thời gian & Lặp lại',
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const SoftIconBadge(
              icon: Icons.calendar_today_rounded,
              color: AppTheme.accentTeal,
            ),
            title: const Text(
              'Hạn',
              style: TextStyle(fontSize: HubFontSize.small, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              _formatDdMmYyyy(pickedDate),
              style: const TextStyle(
                fontSize: HubFontSize.body,
                fontWeight: FontWeight.w700,
              ),
            ),
            trailing: TextButton(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: pageCtx,
                  initialDate: pickedDate,
                  firstDate: DateTime(2024),
                  lastDate: DateTime(2035),
                );
                if (picked != null) {
                  setFormState(() => pickedDate = picked);
                }
              },
              child: const Text('Chọn ngày'),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const SoftIconBadge(
              icon: Icons.schedule_rounded,
              color: AppTheme.accentIndigo,
            ),
            title: const Text(
              'Giờ (tuỳ chọn)',
              style: TextStyle(fontSize: HubFontSize.small, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              dueTime ?? 'Chưa chọn',
              style: TextStyle(
                fontSize: HubFontSize.body,
                fontWeight:
                    dueTime != null ? FontWeight.w700 : FontWeight.w500,
                color: dueTime != null
                    ? AppTheme.ink(pageCtx)
                    : AppTheme.muted(pageCtx),
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dueTime != null)
                  IconButton(
                    tooltip: 'Xóa giờ',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setFormState(() => dueTime = null),
                  ),
                TextButton(
                  onPressed: () async {
                    TimeOfDay initial = const TimeOfDay(hour: 8, minute: 0);
                    if (dueTime != null && dueTime!.contains(':')) {
                      final parts = dueTime!.split(':');
                      final h = int.tryParse(parts[0]);
                      final m = int.tryParse(parts[1]);
                      if (h != null && m != null) {
                        initial = TimeOfDay(hour: h, minute: m);
                      }
                    }
                    final picked = await showTimePicker(
                      context: pageCtx,
                      initialTime: initial,
                    );
                    if (picked != null) {
                      setFormState(() {
                        dueTime =
                            '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                      });
                    }
                  },
                  child: const Text('Chọn giờ'),
                ),
              ],
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
          HubChoiceChips<String>(
            label: 'Chế độ lặp lại',
            value: recurrence,
            options: const [
              HubSelectOption(value: 'Một lần', label: 'Một lần'),
              HubSelectOption(value: 'Theo giờ', label: 'Theo giờ'),
              HubSelectOption(value: 'Hằng ngày', label: 'Hằng ngày'),
              HubSelectOption(value: 'Theo thứ', label: 'Theo thứ'),
              HubSelectOption(value: 'Hằng tháng', label: 'Hằng tháng'),
              HubSelectOption(value: 'Theo ngày âm', label: 'Theo ngày âm'),
            ],
            onChanged: (v) => setFormState(() => recurrence = v),
          ),
          if (recurrence == 'Theo ngày âm') ...[
            const SizedBox(height: HubSpacing.sm),
            Text('Ngày âm trong tháng', style: HubText.label(pageCtx)),
            const SizedBox(height: HubSpacing.xs),
            Wrap(
              spacing: HubSpacing.xs,
              runSpacing: HubSpacing.xs,
              children: [
                for (final d in const [1, 8, 14, 15, 23, 30])
                  FilterChip(
                    label: Text(d == 1
                        ? 'Mùng 1'
                        : (d == 15 ? 'Rằm' : (d == 30 ? 'Cuối tháng' : 'Ngày $d'))),
                    selected: lunarDays.contains(d),
                    onSelected: (on) => setFormState(() {
                      if (on) {
                        lunarDays.add(d);
                      } else if (lunarDays.length > 1) {
                        lunarDays.remove(d);
                      }
                    }),
                  ),
              ],
            ),
          ],
          if (recurrence == 'Theo thứ') ...[
            const SizedBox(height: HubSpacing.sm),
            Text(
              'Lặp vào',
              style: TextStyle(
                fontSize: HubFontSize.caption,
                fontWeight: FontWeight.w700,
                color: AppTheme.muted(pageCtx),
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _taskWeekdayLabels.map((entry) {
                final dayVal = entry.$1;
                final dayText = entry.$2;
                final selected = repeatWeekdays.contains(dayVal);
                return GestureDetector(
                  onTap: () {
                    setFormState(() {
                      if (selected) {
                        if (repeatWeekdays.length > 1) {
                          repeatWeekdays.remove(dayVal);
                        }
                      } else {
                        repeatWeekdays.add(dayVal);
                      }
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? AppTheme.accentTeal
                          : AppTheme.subtleBg(pageCtx),
                      border: Border.all(
                        color: selected
                            ? AppTheme.accentTeal
                            : AppTheme.borderNeutral,
                      ),
                    ),
                    child: Text(
                      dayText,
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? Colors.white
                            : AppTheme.ink(pageCtx),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: HubSpacing.xs),
            Wrap(
              spacing: 6,
              children: [
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label: const Text('T2–T6', style: TextStyle(fontSize: HubFontSize.caption)),
                  onPressed: () =>
                      setFormState(() => repeatWeekdays = [1, 2, 3, 4, 5]),
                ),
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label:
                      const Text('Cuối tuần', style: TextStyle(fontSize: HubFontSize.caption)),
                  onPressed: () =>
                      setFormState(() => repeatWeekdays = [6, 7]),
                ),
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  label:
                      const Text('T2, T4, T6', style: TextStyle(fontSize: HubFontSize.caption)),
                  onPressed: () =>
                      setFormState(() => repeatWeekdays = [1, 3, 5]),
                ),
              ],
            ),
          ],
          if (recurrence == 'Theo giờ') ...[
            const SizedBox(height: HubSpacing.sm),
            HubChoiceChips<int>(
              label: 'Khoảng cách lặp lại',
              value: repeatIntervalHours,
              options: const [
                HubSelectOption(value: 1, label: 'Mỗi 1 giờ'),
                HubSelectOption(value: 2, label: 'Mỗi 2 giờ'),
                HubSelectOption(value: 3, label: 'Mỗi 3 giờ'),
                HubSelectOption(value: 4, label: 'Mỗi 4 giờ'),
                HubSelectOption(value: 6, label: 'Mỗi 6 giờ'),
                HubSelectOption(value: 8, label: 'Mỗi 8 giờ'),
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
                    options: List.generate(
                      24,
                      (h) => HubSelectOption(
                        value: h,
                        label: '${h.toString().padLeft(2, '0')}:00',
                      ),
                    ),
                    onChanged: (v) {
                      if (v != null) {
                        setFormState(() {
                          activeStartHour = v;
                          if (activeEndHour <= activeStartHour) {
                            activeEndHour = (activeStartHour + 1).clamp(1, 23);
                          }
                        });
                      }
                    },
                  ),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: HubSelectField<int>(
                    label: 'Đến giờ',
                    sheetTitle: 'Chọn giờ kết thúc',
                    value: activeEndHour,
                    options: List.generate(
                      24,
                      (h) => HubSelectOption(
                        value: h,
                        label: '${h.toString().padLeft(2, '0')}:00',
                      ),
                    ),
                    onChanged: (v) {
                      if (v != null) {
                        setFormState(() => activeEndHour = v);
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: noteCtrl,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Ghi chú',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    ],
  );
}

// =============================================================================
// 1. VIỆC NHÀ & VIỆC CẦN LÀM
// =============================================================================
class TasksModuleView extends StatefulWidget {
  final FamilyHubState state;
  const TasksModuleView({super.key, required this.state});

  @override
  State<TasksModuleView> createState() => _TasksModuleViewState();
}

class _TasksModuleViewState extends State<TasksModuleView> {
  String _filter = 'pending'; // 'pending' | 'done' | 'all'
  bool _onlyMine = false;



  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final now = DateTime.now();
    final all = state.tasksForSpace();
    final filtered = all.where((t) {
      if (_onlyMine && !state.isTaskAssignedToActingMember(t)) return false;
      final doneNow = t.isCompletedAt(now);
      if (_filter == 'pending') return !doneNow;
      if (_filter == 'done') return doneNow;
      return true;
    }).toList();

    // Counts follow the "mine" switch so the numbers match the list.
    final scope = _onlyMine
        ? all.where((t) => state.isTaskAssignedToActingMember(t)).toList()
        : all;
    final pendingCount = scope.where((t) => !t.isCompletedAt(now)).length;
    final doneCount = scope.length - pendingCount;
    final myCount =
        all.where((t) => state.isTaskAssignedToActingMember(t)).length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_task_rounded),
        label: const Text('Thêm việc'),
        onPressed: () => openTaskForm(context, widget.state),
      ),
      body: ListView(
        padding: hubPagePadding(context, top: 12, bottom: HubSpacing.fabSafe),
        children: [
          HubSegmentedBar<String>(
            value: _filter,
            onChanged: (v) => setState(() => _filter = v),
            items: [
              (value: 'pending', label: 'Chưa xong ($pendingCount)', icon: null),
              (value: 'done', label: 'Đã xong ($doneCount)', icon: null),
              (value: 'all', label: 'Tất cả (${scope.length})', icon: null),
            ],
          ),
          SwitchListTile.adaptive(
            contentPadding: const EdgeInsets.symmetric(horizontal: HubSpacing.xxs),
            dense: true,
            value: _onlyMine,
            onChanged: (v) => setState(() => _onlyMine = v),
            title: Text('Chỉ việc của ${state.actingDisplayName} ($myCount)'),
          ),
          const SizedBox(height: HubSpacing.sm),
          if (filtered.isEmpty)
            SoftSurfaceCard(
              padding: const EdgeInsets.all(20),
              child: Text(
                _onlyMine
                    ? 'Không có việc của ${state.actingDisplayName}.'
                    : (_filter == 'pending'
                        ? 'Xong hết việc rồi.'
                        : 'Chưa có việc.'),
                style: TextStyle(color: AppTheme.muted(context)),
              ),
            )
          else
            HubPaged<HouseholdTask>(
              items: filtered,
              resetKey: '$_filter$_onlyMine',
              builder: (context, visible) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
            ...visible.map((task) {
              final doneNow = task.isCompletedAt(now);
              final assigneeLabel =
                  state.resolveMemberNames(task.assigneeIds, task.assignee);
              return Padding(
                padding: const EdgeInsets.only(bottom: HubSpacing.sm),
                child: SoftSurfaceCard(
                  padding: const EdgeInsets.all(HubSpacing.md),
                  onTap: () => showTaskDetail(context, state, task),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Checkbox(
                          visualDensity: VisualDensity.compact,
                          activeColor: AppTheme.accentTeal,
                          value: doneNow,
                          onChanged: (_) =>
                              state.toggleTaskCompleted(task.id),
                        ),
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Full-width, never truncated title
                            Text(
                              task.title,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: HubFontSize.body,
                                height: 1.35,
                                decoration: doneNow
                                    ? TextDecoration.lineThrough
                                    : null,
                                color: doneNow
                                    ? AppTheme.muted(context)
                                    : AppTheme.ink(context),
                              ),
                            ),
                            const SizedBox(height: HubSpacing.xxs),
                            // One info line instead of three pills that wrap.
                            Text.rich(
                              TextSpan(children: [
                                TextSpan(
                                  text: assigneeLabel,
                                  style: TextStyle(
                                    color: AppTheme.accentText(
                                        context, AppTheme.accentTealDark),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                TextSpan(
                                    text:
                                        ' · ${task.scheduleSummary} · Hạn ${task.dueDate}'),
                              ]),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: HubFontSize.caption,
                                color: AppTheme.muted(context),
                              ),
                            ),
                            if (task.note.isNotEmpty) ...[
                              const SizedBox(height: HubSpacing.xs),
                              Text(
                                task.note,
                                style: TextStyle(
                                  fontSize: HubFontSize.small,
                                  height: 1.4,
                                  color: AppTheme.muted(context),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// =============================================================================
// 2. KẾ HOẠCH & DỰ ÁN (FULL DETAIL PAGE + STEP CHECKLIST + BUDGET)
// =============================================================================
class PlansModuleView extends StatelessWidget {
  final FamilyHubState state;
  const PlansModuleView({super.key, required this.state});

  static void openPlanEditor(
    BuildContext context,
    FamilyHubState state, {
    FamilyPlan? existing,
  }) {
    final targetSpace = existing?.spaceOwner ?? state.activeSpace;
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    List<String> leaderIds = HubMemberPicker.resolveInitialIds(
      state,
      targetSpace,
      existingIds:
          existing?.leaderId != null ? [existing!.leaderId!] : const [],
      legacyName: existing?.leader ?? state.actingDisplayName,
    );
    String leaderText = existing != null
        ? state.resolveMemberName(existing.leaderId, existing.leader)
        : state.actingDisplayName;
    final budgetCtrl = TextEditingController(
      text: existing != null && existing.budgetVnd > 0
          ? '${existing.budgetVnd}'
          : '',
    );
    final spentCtrl = TextEditingController(
      text: existing != null && existing.spentVnd > 0
          ? '${existing.spentVnd}'
          : '',
    );
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    DateTime startDate = (existing != null
            ? FamilyHubState.parseDdMmYyyy(existing.startDate)
            : null) ??
        DateTime.now();
    DateTime endDate = (existing != null
            ? FamilyHubState.parseDdMmYyyy(existing.endDate)
            : null) ??
        DateTime.now().add(const Duration(days: 30));

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Tạo kế hoạch mới' : 'Chỉnh sửa kế hoạch',
      saveLabel: 'Lưu',
      accentColor: AppTheme.accentViolet,
      deleteLabel: 'Xóa kế hoạch này',
      onDelete: (existing == null || !state.canDeleteRecords(targetSpace))
          ? null
          : () => state.removePlan(existing.id),
      onSave: (pageCtx, setFormState) {
        if (titleCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Nhập tên kế hoạch.');
          return false;
        }
        final budget = int.tryParse(
              budgetCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
            ) ??
            0;
        final spent = int.tryParse(
              spentCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
            ) ??
            0;
        final chosenLeaderId = leaderIds.isNotEmpty ? leaderIds.first : null;
        final resolvedLeader = chosenLeaderId != null
            ? state.resolveMemberName(chosenLeaderId, leaderText)
            : (leaderText.trim().isEmpty
                ? state.actingDisplayName
                : leaderText.trim());
        if (existing == null) {
          state.addPlan(FamilyPlan(
            id: 'plan_${DateTime.now().millisecondsSinceEpoch}',
            title: titleCtrl.text.trim(),
            startDate: _formatDdMmYyyy(startDate),
            endDate: _formatDdMmYyyy(endDate),
            leader: resolvedLeader,
            leaderId: chosenLeaderId,
            budgetVnd: budget,
            spentVnd: spent,
            note: noteCtrl.text.trim(),
            spaceOwner: state.activeSpace,
          ));
        } else {
          state.updatePlan(existing.copyWith(
            title: titleCtrl.text.trim(),
            startDate: _formatDdMmYyyy(startDate),
            endDate: _formatDdMmYyyy(endDate),
            leader: resolvedLeader,
            leaderId: chosenLeaderId,
            budgetVnd: budget,
            spentVnd: spent,
            note: noteCtrl.text.trim(),
          ));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin kế hoạch',
          children: [
            TextField(
              controller: titleCtrl,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Tên kế hoạch',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubMemberPicker(
              state: state,
              space: targetSpace,
              label: 'Người phụ trách chính',
              selectedIds: leaderIds,
              fallbackSelectedText: leaderText,
              onSelected: (picked) {
                setFormState(() {
                  leaderIds = picked.map((c) => c.id).toList();
                  leaderText = picked.isEmpty ? '' : picked.first.name;
                });
              },
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Thời gian & Dự trù ngân sách',
          children: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.play_arrow_rounded, size: 17),
                    label: FittedBox(fit: BoxFit.scaleDown, child: Text('Từ ${_formatDdMmYyyy(startDate)}', maxLines: 1)),
                    onPressed: () async {
                      final p = await showDatePicker(
                        context: pageCtx,
                        initialDate: startDate,
                        firstDate: DateTime(2024),
                        lastDate: DateTime(2035),
                      );
                      if (p != null) setFormState(() => startDate = p);
                    },
                  ),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.flag_rounded, size: 17),
                    label: FittedBox(fit: BoxFit.scaleDown, child: Text('Đến ${_formatDdMmYyyy(endDate)}', maxLines: 1)),
                    onPressed: () async {
                      final p = await showDatePicker(
                        context: pageCtx,
                        initialDate:
                            endDate.isBefore(startDate) ? startDate : endDate,
                        firstDate: DateTime(2024),
                        lastDate: DateTime(2035),
                      );
                      if (p != null) setFormState(() => endDate = p);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: budgetCtrl,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Dự trù (VNĐ)'),
                  ),
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: TextField(
                    controller: spentCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Đã chi (VNĐ)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: noteCtrl,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Ghi chú',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _openPlanDetail(BuildContext context, FamilyPlan plan) {
    HubHaptics.selection();
    Navigator.of(context).push(
      HubPageRoute<void>(
        builder: (_) => _PlanDetailPage(state: state, planId: plan.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plans = state.plansForSpace();
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tạo kế hoạch'),
        onPressed: () => openPlanEditor(context, state),
      ),
      body: ListView(
        padding: hubPagePadding(context, top: 12, bottom: HubSpacing.fabSafe),
        children: [
          // Ready-made checklists (DEC-012), only those for this space.
          if (planTemplatesFor(state.activeSpace).isNotEmpty)
          Text('Dùng mẫu có sẵn', style: HubText.label(context)),
          const SizedBox(height: HubSpacing.xs),
          Wrap(
            spacing: HubSpacing.xs,
            runSpacing: HubSpacing.xs,
            children: [
              for (final t in planTemplatesFor(state.activeSpace))
                ActionChip(
                  avatar: Icon(
                    switch (t.id) {
                      'gio' => Icons.local_fire_department_outlined,
                      'tet' => Icons.celebration_outlined,
                      'dulich' || 'dulich1' => Icons.luggage_outlined,
                      'gioto' => Icons.temple_buddhist_outlined,
                      'tamo' => Icons.local_florist_outlined,
                      'tusua' => Icons.construction_rounded,
                      'khuyenhoc' => Icons.emoji_events_outlined,
                      _ => Icons.local_hospital_outlined,
                    },
                    size: 18,
                  ),
                  label: Text(t.title),
                  onPressed: () {
                    final plan = state.createPlanFromTemplate(t);
                    _openPlanDetail(context, plan);
                  },
                ),
            ],
          ),
          const SizedBox(height: HubSpacing.md),
          if (plans.isEmpty)
            SoftSurfaceCard(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Chưa có kế hoạch.',
                style: TextStyle(color: AppTheme.muted(context)),
              ),
            )
          else
            ...plans.map((plan) {
              final pct = (plan.progress * 100).round();
              final leaderName =
                  state.resolveMemberName(plan.leaderId, plan.leader);
              return Padding(
                padding: const EdgeInsets.only(bottom: HubSpacing.sm),
                child: SoftSurfaceCard(
                  padding: const EdgeInsets.all(HubSpacing.md),
                  onTap: () => _openPlanDetail(context, plan),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Full-width, never truncated title
                      Text(
                        plan.title,
                        style: TextStyle(
                          fontSize: HubFontSize.body,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.xs),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          StatusPill(
                            label: '${plan.startDate} – ${plan.endDate}',
                            backgroundColor: HubColors.accent(context, HubColors.accent(context, AppTheme.accentViolet).onTint).tint,
                            textColor: HubColors.accent(context, AppTheme.accentViolet).onTint,
                            fontSize: HubFontSize.caption,
                          ),
                          StatusPill(
                            label: 'Phụ trách: $leaderName',
                            backgroundColor: AppTheme.subtleBg(context),
                            textColor: AppTheme.muted(context),
                            icon: Icons.person_rounded,
                            fontSize: HubFontSize.caption,
                          ),
                        ],
                      ),
                      const SizedBox(height: HubSpacing.sm),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Xong ${plan.completedSteps}/${plan.steps.length} việc',
                            style: TextStyle(
                              fontSize: HubFontSize.caption,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(context),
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
                          valueColor: const AlwaysStoppedAnimation(
                              AppTheme.accentViolet),
                        ),
                      ),
                      if (plan.budgetVnd > 0) ...[
                        const SizedBox(height: HubSpacing.xs),
                        Text(
                          'Ngân sách: ${state.maskMoney('${formatVndDigits(plan.spentVnd)} đ')} / ${state.maskMoney('${formatVndDigits(plan.budgetVnd)} đ')}',
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.muted(context),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _PlanDetailPage extends StatelessWidget {
  final FamilyHubState state;
  final String planId;

  const _PlanDetailPage({required this.state, required this.planId});

  void _openAddStepForm(BuildContext context, FamilyPlan plan) {
    final titleCtrl = TextEditingController();
    List<String> stepAssigneeIds = HubMemberPicker.resolveInitialIds(
      state,
      plan.spaceOwner,
      existingIds: plan.leaderId != null ? [plan.leaderId!] : const [],
      legacyName: plan.leader,
    );
    String stepAssigneeText =
        state.resolveMemberName(plan.leaderId, plan.leader);
    openFullScreenForm(
      context: context,
      title: 'Thêm đầu việc vào kế hoạch',
      saveLabel: 'Thêm bước',
      accentColor: AppTheme.accentViolet,
      onSave: (pageCtx, _) {
        if (titleCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Nhập nội dung đầu việc.');
          return false;
        }
        final chosenId =
            stepAssigneeIds.isNotEmpty ? stepAssigneeIds.first : null;
        final resolvedName = chosenId != null
            ? state.resolveMemberName(chosenId, stepAssigneeText)
            : stepAssigneeText.trim();
        state.addPlanStep(
          plan.id,
          PlanStep(
            id: 'ps_${DateTime.now().millisecondsSinceEpoch}',
            title: titleCtrl.text.trim(),
            assignee: resolvedName,
            assigneeId: chosenId,
          ),
        );
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Chi tiết đầu việc',
          children: [
            TextField(
              controller: titleCtrl,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Việc cần chuẩn bị',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubMemberPicker(
              state: state,
              space: plan.spaceOwner,
              label: 'Người phụ trách',
              allowClear: true,
              selectedIds: stepAssigneeIds,
              fallbackSelectedText: stepAssigneeText,
              onSelected: (picked) {
                setFormState(() {
                  stepAssigneeIds = picked.map((c) => c.id).toList();
                  stepAssigneeText = picked.isEmpty ? '' : picked.first.name;
                });
              },
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final match = state.plans.where((p) => p.id == planId).toList();
        if (match.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: const Text('Chi tiết kế hoạch')),
            body: const Center(child: Text('Kế hoạch đã được xóa.')),
          );
        }
        final plan = match.first;
        final pct = (plan.progress * 100).round();
        final leaderName = state.resolveMemberName(plan.leaderId, plan.leader);
        final canDelete = state.canDeleteRecords(plan.spaceOwner);

        return Scaffold(
          appBar: AppBar(
            title: const Text('Chi tiết kế hoạch'),
            actions: [
              IconButton(
                tooltip: 'Chỉnh sửa',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => PlansModuleView.openPlanEditor(
                    context, state,
                    existing: plan),
              ),
              if (canDelete)
                IconButton(
                  tooltip: 'Xóa kế hoạch',
                  icon: const Icon(Icons.delete_outline_rounded,
                      color: AppTheme.inkMuted),
                  onPressed: () async {
                    deleteWithUndo(
                      context,
                      state: state,
                      message: 'Đã xoá kế hoạch.',
                      delete: () => state.removePlan(plan.id),
                    );
                    if (context.mounted) Navigator.of(context).pop();
                  },
                ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            icon: const Icon(Icons.add_rounded),
            label: const Text('Thêm đầu việc'),
            onPressed: () => _openAddStepForm(context, plan),
          ),
          body: ListView(
            padding: hubPagePadding(context, top: 12, bottom: HubSpacing.fabSafe),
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
                    const SizedBox(height: HubSpacing.xs),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        StatusPill(
                          label: '${plan.startDate} – ${plan.endDate}',
                          backgroundColor: HubColors.accent(context, HubColors.accent(context, AppTheme.accentViolet).onTint).tint,
                          textColor: HubColors.accent(context, AppTheme.accentViolet).onTint,
                        ),
                        StatusPill(
                          label: 'Phụ trách: $leaderName',
                          backgroundColor: AppTheme.subtleBg(context),
                          textColor: AppTheme.muted(context),
                          icon: Icons.person_rounded,
                        ),
                      ],
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.group_add_rounded, size: 18),
                      label: hubButtonLabel('Mời mọi người dự'),
                      onPressed: () => startInvitation(
                        context,
                        space: plan.spaceOwner == AppSpace.clan
                            ? AppSpace.clan
                            : AppSpace.family,
                        title: plan.title,
                        date: FamilyHubState.parseDdMmYyyy(plan.endDate) ??
                            FamilyHubState.parseDdMmYyyy(plan.startDate),
                        note: plan.note,
                      ),
                    ),
                    if (plan.note.isNotEmpty) ...[
                      const SizedBox(height: HubSpacing.sm),
                      Text(
                        plan.note,
                        style: TextStyle(
                          fontSize: HubFontSize.small,
                          height: 1.5,
                          color: AppTheme.muted(context),
                        ),
                      ),
                    ],
                    const SizedBox(height: HubSpacing.sm),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Xong ${plan.completedSteps}/${plan.steps.length} việc',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '$pct%',
                          style: const TextStyle(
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
                        minHeight: 8,
                        backgroundColor: AppTheme.subtleBg(context),
                        valueColor: const AlwaysStoppedAnimation(
                            AppTheme.accentViolet),
                      ),
                    ),
                    if (plan.budgetVnd > 0) ...[
                      const Divider(height: 22),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Dự trù: ${state.maskMoney('${formatVndDigits(plan.budgetVnd)} đ')}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'Đã chi: ${state.maskMoney('${formatVndDigits(plan.spentVnd)} đ')}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryEmeraldDark,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: HubSpacing.md),
              const SectionHeader(title: 'Các việc cần làm'),
              const SizedBox(height: HubSpacing.xs),
              if (plan.steps.isEmpty)
                SoftSurfaceCard(
                  padding: const EdgeInsets.all(HubSpacing.md),
                  child: Text(
                    'Chưa có việc nào.',
                    style: TextStyle(color: AppTheme.muted(context)),
                  ),
                )
              else
                ...plan.steps.map((step) {
                  final stepAssignee =
                      state.resolveMemberName(step.assigneeId, step.assignee);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: HubSpacing.xs),
                    child: SoftSurfaceCard(
                      padding: const EdgeInsets.fromLTRB(HubSpacing.xs, HubSpacing.sm, HubSpacing.xs, HubSpacing.sm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Checkbox(
                            activeColor: AppTheme.accentViolet,
                            value: step.done,
                            onChanged: (_) =>
                                state.togglePlanStep(plan.id, step.id),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: HubSpacing.xs),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    step.title,
                                    style: TextStyle(
                                      fontSize: HubFontSize.body,
                                      fontWeight: FontWeight.w700,
                                      height: 1.35,
                                      decoration: step.done
                                          ? TextDecoration.lineThrough
                                          : null,
                                      color: step.done
                                          ? AppTheme.muted(context)
                                          : AppTheme.ink(context),
                                    ),
                                  ),
                                  if (stepAssignee.isNotEmpty) ...[
                                    const SizedBox(height: HubSpacing.xxs),
                                    Text(
                                      'Phụ trách: $stepAssignee',
                                      style: TextStyle(
                                        fontSize: HubFontSize.caption,
                                        color: AppTheme.muted(context),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (canDelete)
                            IconButton(tooltip: 'Xoá đầu việc', 
                              icon: const Icon(Icons.delete_outline_rounded,
                                  size: 20, color: AppTheme.inkMuted),
                              onPressed: () async {
                                deleteWithUndo(
                                  context,
                                  state: state,
                                  message: 'Đã xoá đầu việc.',
                                  delete: () => state.removePlanStep(plan.id, step.id),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}
