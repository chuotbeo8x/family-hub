import 'package:flutter/material.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';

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
  if (!state.canEditHealth(targetSpace)) return;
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
    title: existing == null ? context.l10n.notebookAddVaccine : context.l10n.notebookEditVaccine,
    saveLabel: context.l10n.commonSave,
    accentColor: AppTheme.primaryEmerald,
    deleteLabel: context.l10n.notebookDeleteVaccine,
    onDelete: existing == null || !state.canEditHealth(targetSpace) ? null : () => state.removeVaccine(existing.id),
    onSave: (pageCtx, setFormState) {
      if (ids.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookPickVaccinee);
        return false;
      }
      if (nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookEnterVaccineName);
        return false;
      }
      if (date.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookPickVaccineDate);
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
        title: pageCtx.l10n.notebookVaccineDose,
        children: [
          HubMemberPicker(
            state: state,
            space: targetSpace,
            label: pageCtx.l10n.notebookVaccinee,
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
            decoration: InputDecoration(labelText: pageCtx.l10n.notebookVaccineNameField),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubDatePickerField(
            label: pageCtx.l10n.notebookVaccineDateField,
            value: date,
            onChanged: (v) => setFormState(() => date = v),
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: noteCtrl,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(labelText: pageCtx.l10n.notebookVaccinePlaceField),
          ),
        ],
      ),
    ],
  );
}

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
  if (!state.canEditHealth(targetSpace)) return;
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
  String mealTiming = existing?.mealTiming ?? 'Sau ăn'; // l10n-ignore: saved value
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
    title: existing == null ? context.l10n.healthAddMed : context.l10n.notebookEditMed,
    saveLabel: context.l10n.commonSave,
    accentColor: AppTheme.loveRose,
    deleteLabel: context.l10n.notebookDeleteMed,
    onDelete: existing == null || !state.canEditHealth(targetSpace)
        ? null
        : () => state.removeMedicine(existing.groupKey),
    onSave: (pageCtx, setFormState) async {
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookEnterMedName);
        return false;
      }
      if (ids.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookPickMedTaker);
        return false;
      }
      final clean = times.where((t) => t.trim().isNotEmpty).toList();
      if (clean.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookPickMedTime);
        return false;
      }
      if (!everyDay && days.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookPickMedDays);
        return false;
      }
      final s0 = parseDdMmYyyy(startDate);
      final e0 = parseDdMmYyyy(endDate);
      if (s0 != null && e0 != null && e0.isBefore(s0)) {
        showHubSnackBar(pageCtx, pageCtx.l10n.notebookMedEndAfterStart);
        return false;
      }
      final parsedPills = double.tryParse(pillsCtrl.text.replaceAll(',', '.'));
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
        pillsPerDose: (parsedPills != null && parsedPills > 0) ? parsedPills : 1,
      );
      return true;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: pageCtx.l10n.healthMeds,
        children: [
          TextField(
            controller: titleCtrl,
            decoration: InputDecoration(labelText: pageCtx.l10n.notebookMedName),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubMemberPicker(
            state: state,
            space: targetSpace,
            label: pageCtx.l10n.notebookMedTaker,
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
                  decoration: InputDecoration(labelText: pageCtx.l10n.healthPerDose, suffixText: pageCtx.l10n.carePillUnit),
                ),
              ),
              const SizedBox(width: HubSpacing.sm),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: dosageCtrl,
                  decoration: InputDecoration(labelText: pageCtx.l10n.notebookDoseNote),
                ),
              ),
            ],
          ),
        ],
      ),
      const SizedBox(height: HubSpacing.md),
      HubFormSection(
        title: pageCtx.l10n.healthTimes,
        children: [
          for (var i = 0; i < times.length; i++) ...[
            Row(
              children: [
                Expanded(
                  child: HubTimePickerField(
                    label: pageCtx.l10n.notebookDoseTimeN(i + 1),
                    value: times[i],
                    showQuickPresets: false,
                    onChanged: (v) => setFormState(() => times[i] = v),
                  ),
                ),
                if (times.length > 1)
                  IconButton(
                    tooltip: pageCtx.l10n.notebookRemoveTime,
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
                label: Text(pageCtx.l10n.notebookAddMedTime),
                onPressed: () => setFormState(() => times.add('')),
              ),
            ),
          const SizedBox(height: HubSpacing.xs),
          HubChoiceChips<String>(
            label: pageCtx.l10n.notebookTakeWhen,
            value: mealTiming,
            options: [
              for (final m in kMealTimings)
                HubSelectOption(value: m, label: mealTimingLabel(m, pageCtx.l10n)),
            ],
            onChanged: (v) => setFormState(() => mealTiming = v),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubChoiceChips<bool>(
            label: pageCtx.l10n.notebookMedDays,
            value: everyDay,
            options: [
              HubSelectOption(value: true, label: pageCtx.l10n.commonRepeatDaily),
              HubSelectOption(value: false, label: pageCtx.l10n.notebookSomeDays),
            ],
            onChanged: (v) => setFormState(() => everyDay = v),
          ),
          if (!everyDay) ...[
            const SizedBox(height: HubSpacing.sm),
            HubMultiChips<int>(
              label: '',
              values: days,
              options: weekdayShortOptions(pageCtx.l10n),
              oneRow: true,
              onChanged: (v) => setFormState(() => days = v),
            ),
          ],
          const SizedBox(height: HubSpacing.sm),
          HubDatePickerField(
            label: pageCtx.l10n.commonStart,
            placeholder: pageCtx.l10n.notebookFromToday,
            value: startDate,
            allowClear: true,
            onChanged: (v) => setFormState(() => startDate = v),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubDatePickerField(
            label: pageCtx.l10n.notebookTakeUntil,
            placeholder: pageCtx.l10n.healthLongTerm,
            value: endDate,
            allowClear: true,
            onChanged: (v) => setFormState(() => endDate = v),
          ),
          const SizedBox(height: HubSpacing.xs),
          if (PlatformCapabilities.canScheduleLocalAlarms)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(pageCtx.l10n.notebookDeviceAlarm),
              subtitle: Text(
                alarmEnabled
                    ? pageCtx.l10n.notebookAlarmOnHint
                    : pageCtx.l10n.notebookAlarmOffHint,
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
