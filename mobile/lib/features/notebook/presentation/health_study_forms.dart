import 'package:flutter/material.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';

// Add / edit forms for health and study items, shared by Sổ tay, Hôm nay
// and the member profile.

void showVaccineEditor(
  BuildContext context,
  FamilyHubState state, {
  VaccineShot? existing,
}) {
  final targetSpace = existing?.spaceOwner ?? state.activeSpace;
  List<String> memberIds = HubMemberPicker.resolveInitialIds(
    state,
    targetSpace,
    legacyName: existing?.memberName ?? 'Bé Bắp',
  );
  String memberName = existing?.memberName ?? 'Bé Bắp';
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final dateCtrl =
      TextEditingController(text: existing?.scheduledDate ?? '15/12/2026');
  final noteCtrl = TextEditingController(text: existing?.clinicNote ?? '');

  openFullScreenForm(
    context: context,
    title: existing == null ? 'Thêm mũi tiêm chủng' : 'Chi tiết mũi tiêm',
    saveLabel: 'Lưu',
    accentColor: AppTheme.primaryEmerald,
    deleteLabel: 'Xóa mũi tiêm này',
    onDelete:
        existing == null ? null : () => state.removeVaccine(existing.id),
    onSave: (pageCtx, setFormState) {
      if (nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tên vắc-xin.');
        return false;
      }
      final resolvedMember = memberIds.isNotEmpty
          ? state.resolveMemberName(memberIds.first, memberName)
          : (memberName.trim().isEmpty
              ? state.actingDisplayName
              : memberName.trim());
      if (existing == null) {
        state.addVaccine(VaccineShot(
          id: 'vac_${DateTime.now().millisecondsSinceEpoch}',
          memberName: resolvedMember,
          memberIds: memberIds,
          name: nameCtrl.text.trim(),
          scheduledDate: dateCtrl.text.trim(),
          clinicNote: noteCtrl.text.trim(),
          spaceOwner: state.activeSpace,
        ));
      } else {
        state.updateVaccine(existing.copyWith(
          memberName: resolvedMember,
          memberIds: memberIds,
          name: nameCtrl.text.trim(),
          scheduledDate: dateCtrl.text.trim(),
          clinicNote: noteCtrl.text.trim(),
        ));
      }
      return true;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: 'Thông tin mũi tiêm',
        children: [
          HubMemberPicker(
            state: state,
            space: targetSpace,
            label: 'Thành viên tiêm chủng',
            selectedIds: memberIds,
            fallbackSelectedText: memberName,
            onSelected: (picked) {
              setFormState(() {
                memberIds = picked.map((c) => c.id).toList();
                memberName = picked.isEmpty ? '' : picked.first.name;
              });
            },
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: nameCtrl,
            decoration: const InputDecoration(labelText: 'Tên vắc-xin'),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubDatePickerField(
            label: 'Ngày tiêm / Dự kiến',
            value: dateCtrl.text,
            showQuickChips: true,
            onChanged: (v) => setFormState(() => dateCtrl.text = v),
          ),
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

void showMedicineEditor(
  BuildContext context,
  FamilyHubState state, {
  MedicineDose? existing,
}) {
  final targetSpace = existing?.spaceOwner ?? state.activeSpace;
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  String timeLabel = existing?.timeLabel ?? '08:00';
  final dosageCtrl = TextEditingController(text: existing?.dosage ?? '');
  String mealTiming = existing?.mealTiming ?? 'Sau ăn';
  bool alarmEnabled = existing?.alarmEnabled ?? true;
  List<int> repeatDays = List<int>.from(existing?.repeatDays ?? const []);
  List<String> memberIds = HubMemberPicker.resolveInitialIds(
    state,
    targetSpace,
    legacyName: existing?.memberName ?? 'Nguyễn Minh Tuấn',
  );
  String memberName = existing?.memberName ?? 'Ông Nội';

  const dayLabels = <(int, String)>[
    (1, 'T2'),
    (2, 'T3'),
    (3, 'T4'),
    (4, 'T5'),
    (5, 'T6'),
    (6, 'T7'),
    (7, 'CN'),
  ];

  openFullScreenForm(
    context: context,
    title: existing == null ? 'Thêm lịch uống thuốc' : 'Sửa lịch uống thuốc',
    saveLabel: alarmEnabled ? 'Lưu & Đặt chuông' : 'Lưu lịch uống',
    accentColor: AppTheme.loveRose,
    deleteLabel: 'Xóa cữ thuốc này',
    onDelete: existing == null
        ? null
        : () => state.removeMedicineDose(existing.alarmId),
    onSave: (pageCtx, setFormState) async {
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tên cữ thuốc.');
        return false;
      }
      final resolvedMember = memberIds.isNotEmpty
          ? state.resolveMemberName(memberIds.first, memberName)
          : (memberName.trim().isEmpty
              ? state.actingDisplayName
              : memberName.trim());
      final normalizedDays = repeatDays.length == 7
          ? <int>[]
          : (List<int>.from(repeatDays)..sort());
      if (existing == null) {
        await state.addMedicineDose(
          title: titleCtrl.text,
          timeLabel: timeLabel,
          dosage: dosageCtrl.text,
          memberName: resolvedMember,
          memberIds: memberIds,
          alarmEnabled: alarmEnabled,
          mealTiming: mealTiming,
          repeatDays: normalizedDays,
        );
      } else {
        await state.updateMedicineDose(existing.copyWith(
          title: titleCtrl.text.trim(),
          timeLabel: timeLabel.trim(),
          dosage: dosageCtrl.text.trim(),
          memberName: resolvedMember,
          memberIds: memberIds,
          alarmEnabled: alarmEnabled,
          mealTiming: mealTiming,
          repeatDays: normalizedDays,
        ));
      }
      return true;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: 'Thông tin cữ thuốc',
        children: [
          TextField(
            controller: titleCtrl,
            decoration: const InputDecoration(
              labelText: 'Tên cữ thuốc',
            ),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubTimePickerField(
            label: 'Giờ nhắc uống thuốc',
            value: timeLabel,
            presets: const [
              (label: 'Sáng 07:00', time: '07:00'),
              (label: 'Sáng 08:00', time: '08:00'),
              (label: 'Trưa 12:30', time: '12:30'),
              (label: 'Chiều 18:00', time: '18:00'),
              (label: 'Tối 21:00', time: '21:00'),
            ],
            onChanged: (v) => setFormState(() => timeLabel = v),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubMemberPicker(
            state: state,
            space: targetSpace,
            label: 'Người uống thuốc',
            selectedIds: memberIds,
            fallbackSelectedText: memberName,
            onSelected: (picked) {
              setFormState(() {
                memberIds = picked.map((c) => c.id).toList();
                memberName = picked.isEmpty ? '' : picked.first.name;
              });
            },
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: dosageCtrl,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Liều dùng',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
      const SizedBox(height: HubSpacing.md),
      HubFormSection(
        title: 'Thời điểm & Lịch nhắc chuông',
        children: [
          HubChoiceChips<String>(
            label: 'Thời điểm uống',
            value: mealTiming,
            accentColor: AppTheme.loveRose,
            options: const [
              HubSelectOption(value: 'Trước ăn', label: 'Trước ăn'),
              HubSelectOption(value: 'Sau ăn', label: 'Sau ăn'),
              HubSelectOption(value: 'Trước ngủ', label: 'Trước ngủ'),
              HubSelectOption(value: 'Bất kỳ', label: 'Bất kỳ'),
            ],
            onChanged: (v) => setFormState(() => mealTiming = v),
          ),
          const SizedBox(height: HubSpacing.sm),
          Text(
            'Lặp lại các ngày trong tuần',
            style: TextStyle(
              fontSize: HubFontSize.caption,
              fontWeight: FontWeight.w700,
              color: AppTheme.muted(pageCtx),
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              FilterChip(
                label: const Text('Hằng ngày'),
                selected: repeatDays.isEmpty,
                selectedColor: AppTheme.loveRose.withValues(alpha: 0.16),
                onSelected: (_) => setFormState(() => repeatDays = []),
              ),
              for (final (dayNum, dayText) in dayLabels)
                FilterChip(
                  label: Text(dayText),
                  selected: repeatDays.contains(dayNum),
                  selectedColor: AppTheme.loveRose.withValues(alpha: 0.16),
                  onSelected: (sel) {
                    setFormState(() {
                      if (sel) {
                        if (!repeatDays.contains(dayNum)) {
                          repeatDays.add(dayNum);
                        }
                      } else {
                        repeatDays.remove(dayNum);
                      }
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: HubSpacing.xs),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            activeTrackColor: AppTheme.loveRose,
            title: const Text(
              'Bật chuông nhắc uống thuốc',
              style: TextStyle(fontSize: HubFontSize.small, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              alarmEnabled
                  ? 'Chuông lúc $timeLabel, ${repeatDays.isEmpty ? 'hằng ngày' : 'theo ngày đã chọn'}'
                  : 'Đang tắt chuông',
              style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(pageCtx)),
            ),
            value: alarmEnabled,
            onChanged: (v) => setFormState(() => alarmEnabled = v),
          ),
        ],
      ),
    ],
  );
}

void showExamEditor(
  BuildContext context,
  FamilyHubState state, {
  ExamSchedule? existing,
}) {
  final targetSpace = existing?.spaceOwner ?? state.activeSpace;
  List<String> studentIds = HubMemberPicker.resolveInitialIds(
    state,
    targetSpace,
    legacyName: existing?.studentName ?? 'Nguyễn Minh An',
  );
  String studentName = existing?.studentName ?? 'Nguyễn Minh An';
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  final dateCtrl =
      TextEditingController(text: existing?.examDate ?? '18/12/2026');
  final notesCtrl = TextEditingController(text: existing?.notes ?? '');

  openFullScreenForm(
    context: context,
    title: existing == null ? 'Thêm lịch thi / học tập' : 'Sửa lịch thi',
    saveLabel: 'Lưu',
    accentColor: AppTheme.primaryAmber,
    deleteLabel: 'Xóa lịch thi này',
    onDelete: existing == null
        ? null
        : () => state.removeExamSchedule(existing.id),
    onSave: (pageCtx, setFormState) {
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tên kỳ thi hoặc môn học.');
        return false;
      }
      final resolvedStudent = studentIds.isNotEmpty
          ? state.resolveMemberName(studentIds.first, studentName)
          : (studentName.trim().isEmpty
              ? state.actingDisplayName
              : studentName.trim());
      if (existing == null) {
        state.addExamSchedule(ExamSchedule(
          id: 'ex_${DateTime.now().millisecondsSinceEpoch}',
          studentName: resolvedStudent,
          memberIds: studentIds,
          title: titleCtrl.text.trim(),
          examDate: dateCtrl.text.trim(),
          notes: notesCtrl.text.trim(),
          spaceOwner: state.activeSpace,
        ));
      } else {
        state.updateExamSchedule(existing.copyWith(
          studentName: resolvedStudent,
          memberIds: studentIds,
          title: titleCtrl.text.trim(),
          examDate: dateCtrl.text.trim(),
          notes: notesCtrl.text.trim(),
        ));
      }
      return true;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: 'Thông tin kỳ thi',
        children: [
          HubMemberPicker(
            state: state,
            space: targetSpace,
            label: 'Con / Thành viên học tập',
            selectedIds: studentIds,
            fallbackSelectedText: studentName,
            onSelected: (picked) {
              setFormState(() {
                studentIds = picked.map((c) => c.id).toList();
                studentName = picked.isEmpty ? '' : picked.first.name;
              });
            },
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: titleCtrl,
            decoration:
                const InputDecoration(labelText: 'Kỳ thi / Môn học'),
          ),
          const SizedBox(height: HubSpacing.sm),
          HubDatePickerField(
            label: 'Ngày thi',
            value: dateCtrl.text,
            showQuickChips: true,
            onChanged: (v) => setFormState(() => dateCtrl.text = v),
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: notesCtrl,
            minLines: 4,
            maxLines: 8,
            decoration: const InputDecoration(
              labelText: 'Nội dung ôn tập / dặn dò',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    ],
  );
}

void showScholarshipEditor(
  BuildContext context,
  FamilyHubState state, {
  ScholarshipAward? existing,
}) {
  final space = existing?.spaceOwner ?? state.activeSpace;
  List<String> studentIds = existing == null
      ? []
      : HubMemberPicker.resolveInitialIds(
          state,
          space,
          legacyName: existing.studentName,
        );
  String studentName = existing?.studentName ?? '';
  final achCtrl = TextEditingController(text: existing?.achievement ?? '');
  final yearCtrl = TextEditingController(text: existing?.schoolYear ?? '');
  final amtCtrl = TextEditingController(
    text: existing == null || existing.rewardAmount == 0
        ? ''
        : '${existing.rewardAmount}',
  );

  openFullScreenForm(
    context: context,
    title: existing == null ? 'Đề xuất Quỹ Khuyến Học' : 'Sửa khuyến học',
    saveLabel: 'Lưu sổ vàng',
    accentColor: AppTheme.primaryAmber,
    deleteLabel: 'Xóa khỏi sổ vàng',
    onDelete: existing == null
        ? null
        : () => state.removeScholarshipAward(existing.id),
    onSave: (pageCtx, setFormState) {
      final resolvedName = studentIds.isNotEmpty
          ? state.resolveMemberName(studentIds.first, studentName)
          : studentName.trim();
      if (resolvedName.isEmpty || achCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn thành viên và nhập thành tích đạt được.');
        return false;
      }
      final amt = int.tryParse(
            amtCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
          ) ??
          0;
      final award = ScholarshipAward(
        id: existing?.id ?? 'sch_${DateTime.now().millisecondsSinceEpoch}',
        studentName: resolvedName,
        memberIds: studentIds,
        achievement: achCtrl.text.trim(),
        schoolYear: yearCtrl.text.trim(),
        rewardAmount: amt,
        claimed: existing?.claimed ?? true,
        spaceOwner: space,
      );
      if (existing == null) {
        state.addScholarshipAward(award);
      } else {
        state.updateScholarshipAward(award);
      }
      return true;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: 'Thông tin vinh danh Sổ Vàng',
        children: [
          HubMemberPicker(
            state: state,
            space: space,
            label: 'Cháu / Thành viên được vinh danh',
            selectedIds: studentIds,
            fallbackSelectedText: studentName,
            onSelected: (picked) {
              setFormState(() {
                studentIds = picked.map((c) => c.id).toList();
                studentName = picked.isEmpty ? '' : picked.first.name;
              });
            },
          ),
          const SizedBox(height: HubSpacing.sm),
          TextField(
            controller: achCtrl,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Thành tích đạt được',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: HubSpacing.sm),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: yearCtrl,
                  decoration: const InputDecoration(labelText: 'Năm học'),
                ),
              ),
              const SizedBox(width: HubSpacing.sm),
              Expanded(
                child: TextField(
                  controller: amtCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Mức thưởng (VNĐ)'),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
