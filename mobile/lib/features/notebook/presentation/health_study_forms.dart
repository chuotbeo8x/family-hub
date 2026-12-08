import 'package:flutter/material.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/utils/hub_clock.dart';

// Add / edit forms for health and study items, shared by Sổ tay, Hôm nay
// and the member profile.

void showVaccineEditor(
  BuildContext context,
  FamilyHubState state, {
  VaccineShot? existing,
  List<String> memberIds = const [],
  String memberName = '',
}) {
  final targetSpace = existing?.spaceOwner ?? (state.activeSpace == AppSpace.clan ? AppSpace.family : state.activeSpace);
  List<String> ids = existing == null
      ? [...memberIds]
      : HubMemberPicker.resolveInitialIds(state, targetSpace,
          existingIds: existing.memberIds, legacyName: existing.memberName);
  String name = existing?.memberName ?? memberName;
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  String date = existing?.scheduledDate ?? '';
  final noteCtrl = TextEditingController(text: existing?.clinicNote ?? '');

  openFullScreenForm(
    context: context,
    title: existing == null ? 'Thêm mũi tiêm' : 'Sửa mũi tiêm',
    saveLabel: 'Lưu',
    accentColor: AppTheme.primaryEmerald,
    deleteLabel: 'Xoá mũi tiêm này',
    onDelete: existing == null || !state.canEditHealth(targetSpace) ? null : () => state.removeVaccine(existing.id),
    onSave: (pageCtx, setFormState) {
      if (ids.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn người tiêm.');
        return false;
      }
      if (nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tên vắc-xin.');
        return false;
      }
      if (date.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn ngày tiêm.');
        return false;
      }
      final who = state.resolveMemberName(ids.first, name);
      if (existing == null) {
        state.addVaccine(VaccineShot(
          id: 'vac_${hubNow().millisecondsSinceEpoch}',
          memberName: who,
          memberIds: ids,
          name: nameCtrl.text.trim(),
          scheduledDate: date,
          clinicNote: noteCtrl.text.trim(),
          spaceOwner: targetSpace,
        ));
      } else {
        state.updateVaccine(existing.copyWith(
          memberName: who,
          memberIds: ids,
          name: nameCtrl.text.trim(),
          scheduledDate: date,
          clinicNote: noteCtrl.text.trim(),
        ));
      }
      return true;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: 'Mũi tiêm',
        children: [
          HubMemberPicker(
            state: state,
            space: targetSpace,
            label: 'Người tiêm',
            includeClanRelatives: false,
            selectedIds: ids,
            fallbackSelectedText: name,
            onSelected: (picked) => setFormState(() {
              ids = picked.map((c) => c.id).toList();
              name = picked.isEmpty ? '' : picked.first.name;
            }),
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: nameCtrl,
            decoration: const InputDecoration(labelText: 'Tên vắc-xin, mũi mấy'),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubDatePickerField(
            label: 'Ngày tiêm (đã tiêm hoặc hẹn)',
            value: date,
            onChanged: (v) => setFormState(() => date = v),
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: noteCtrl,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Nơi tiêm, ghi chú (nếu cần)'),
          ),
        ],
      ),
    ],
  );
}

const _medWeekdays = <HubSelectOption<int>>[
  HubSelectOption(value: 1, label: 'T2'),
  HubSelectOption(value: 2, label: 'T3'),
  HubSelectOption(value: 3, label: 'T4'),
  HubSelectOption(value: 4, label: 'T5'),
  HubSelectOption(value: 5, label: 'T6'),
  HubSelectOption(value: 6, label: 'T7'),
  HubSelectOption(value: 7, label: 'CN'),
];

/// Add or edit a medicine: one or more times a day, a course with an end
/// day, pills each time (taken off the count when ticked).
void showMedicineEditor(
  BuildContext context,
  FamilyHubState state, {
  MedicineDose? existing,
  List<String> memberIds = const [],
  String memberName = '',
  String note = '',
}) {
  final group = existing == null
      ? const <MedicineDose>[]
      : state.medicineDoses.where((d) => d.groupKey == existing.groupKey).toList();
  final targetSpace = existing?.spaceOwner ?? (state.activeSpace == AppSpace.clan ? AppSpace.family : state.activeSpace);
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  final dosageCtrl = TextEditingController(text: existing?.dosage ?? note);
  final pillsCtrl = TextEditingController(
    text: existing == null
        ? ''
        : (existing.pillsPerDose == existing.pillsPerDose.roundToDouble()
            ? '${existing.pillsPerDose.toInt()}'
            : '${existing.pillsPerDose}'),
  );
  List<String> times = [for (final d in group) d.timeLabel];
  if (times.isEmpty) times = [''];
  String mealTiming = existing?.mealTiming ?? 'Sau ăn';
  bool alarmEnabled = existing?.alarmEnabled ?? true;
  bool everyDay = existing == null || existing.repeatDays.isEmpty;
  Set<int> days = {...?existing?.repeatDays};
  String startDate = existing?.startDate ?? '';
  String endDate = existing?.endDate ?? '';
  List<String> ids = existing == null
      ? [...memberIds]
      : HubMemberPicker.resolveInitialIds(state, targetSpace,
          existingIds: existing.memberIds, legacyName: existing.memberName);
  String name = existing?.memberName ?? memberName;

  openFullScreenForm(
    context: context,
    title: existing == null ? 'Thêm thuốc' : 'Sửa thuốc',
    saveLabel: 'Lưu',
    accentColor: AppTheme.loveRose,
    deleteLabel: 'Xoá thuốc này',
    onDelete: existing == null || !state.canEditHealth(targetSpace)
        ? null
        : () => state.removeMedicine(existing.groupKey),
    onSave: (pageCtx, setFormState) async {
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tên thuốc.');
        return false;
      }
      if (ids.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn người uống.');
        return false;
      }
      final clean = times.where((t) => t.trim().isNotEmpty).toList();
      if (clean.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn giờ uống.');
        return false;
      }
      if (!everyDay && days.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn ngày uống trong tuần.');
        return false;
      }
      final s0 = FamilyHubState.parseDdMmYyyy(startDate);
      final e0 = FamilyHubState.parseDdMmYyyy(endDate);
      if (s0 != null && e0 != null && e0.isBefore(s0)) {
        showHubSnackBar(pageCtx, 'Ngày uống xong phải sau ngày bắt đầu.');
        return false;
      }
      await state.saveMedicine(
        groupKey: existing?.groupKey,
        title: titleCtrl.text,
        times: clean,
        dosage: dosageCtrl.text,
        memberName: state.resolveMemberName(ids.first, name),
        memberIds: ids,
        spaceOwner: targetSpace,
        alarmEnabled: alarmEnabled,
        mealTiming: mealTiming,
        repeatDays: everyDay ? const [] : (days.toList()..sort()),
        startDate: startDate,
        endDate: endDate,
        pillsPerDose: double.tryParse(pillsCtrl.text.replaceAll(',', '.')) ?? 1,
      );
      return true;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: 'Thuốc',
        children: [
          TextField(
            controller: titleCtrl,
            decoration: const InputDecoration(labelText: 'Tên thuốc'),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubMemberPicker(
            state: state,
            space: targetSpace,
            label: 'Người uống',
            includeClanRelatives: false,
            selectedIds: ids,
            fallbackSelectedText: name,
            onSelected: (picked) => setFormState(() {
              ids = picked.map((c) => c.id).toList();
              name = picked.isEmpty ? '' : picked.first.name;
            }),
          ),
          const SizedBox(height: HubSpacing.sm),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: pillsCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Mỗi lần', suffixText: 'viên'),
                ),
              ),
              const SizedBox(width: HubSpacing.sm),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: dosageCtrl,
                  decoration: const InputDecoration(labelText: 'Ghi chú liều (nếu cần)'),
                ),
              ),
            ],
          ),
        ],
      ),
      const SizedBox(height: HubSpacing.md),
      HubFormSection(
        title: 'Giờ uống',
        children: [
          for (var i = 0; i < times.length; i++) ...[
            Row(
              children: [
                Expanded(
                  child: HubTimePickerField(
                    label: 'Lần ${i + 1}',
                    value: times[i],
                    showQuickPresets: false,
                    onChanged: (v) => setFormState(() => times[i] = v),
                  ),
                ),
                if (times.length > 1)
                  IconButton(
                    tooltip: 'Bỏ giờ này',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setFormState(() => times.removeAt(i)),
                  ),
              ],
            ),
            const SizedBox(height: HubSpacing.xs),
          ],
          if (times.length < 6)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Thêm giờ uống'),
                onPressed: () => setFormState(() => times.add('')),
              ),
            ),
          const SizedBox(height: HubSpacing.xs),
          HubChoiceChips<String>(
            label: 'Uống lúc',
            value: mealTiming,
            options: const [
              HubSelectOption(value: 'Trước ăn', label: 'Trước ăn'),
              HubSelectOption(value: 'Sau ăn', label: 'Sau ăn'),
              HubSelectOption(value: 'Trước ngủ', label: 'Trước ngủ'),
              HubSelectOption(value: 'Bất kỳ', label: 'Lúc nào cũng được'),
            ],
            onChanged: (v) => setFormState(() => mealTiming = v),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubChoiceChips<bool>(
            label: 'Ngày uống',
            value: everyDay,
            options: const [
              HubSelectOption(value: true, label: 'Hằng ngày'),
              HubSelectOption(value: false, label: 'Một số ngày'),
            ],
            onChanged: (v) => setFormState(() => everyDay = v),
          ),
          if (!everyDay) ...[
            const SizedBox(height: HubSpacing.sm),
            HubMultiChips<int>(
              label: '',
              values: days,
              options: _medWeekdays,
              oneRow: true,
              onChanged: (v) => setFormState(() => days = v),
            ),
          ],
          const SizedBox(height: HubSpacing.sm),
          HubDatePickerField(
            label: 'Bắt đầu',
            placeholder: 'Từ hôm nay',
            value: startDate,
            allowClear: true,
            onChanged: (v) => setFormState(() => startDate = v),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubDatePickerField(
            label: 'Uống đến ngày',
            placeholder: 'Dùng lâu dài',
            value: endDate,
            allowClear: true,
            onChanged: (v) => setFormState(() => endDate = v),
          ),
          const SizedBox(height: HubSpacing.xs),
          if (PlatformCapabilities.canScheduleLocalAlarms)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Chuông nhắc trên máy'),
              subtitle: Text(
                alarmEnabled
                    ? 'Kêu đúng giờ mỗi ngày uống.'
                    : 'Chỉ nhắc trong app.',
                style: TextStyle(
                  fontSize: HubFontSize.caption,
                  color: AppTheme.muted(pageCtx),
                ),
              ),
              value: alarmEnabled,
              onChanged: (v) => setFormState(() => alarmEnabled = v),
            )
          else
            Text(
              PlatformCapabilities.localAlarmWebOnlyMessage,
              style: TextStyle(
                fontSize: HubFontSize.caption,
                color: AppTheme.muted(pageCtx),
              ),
            ),
        ],
      ),
    ],
  );
}
