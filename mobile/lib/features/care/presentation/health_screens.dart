import 'package:flutter/material.dart';

import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/member_picker.dart';
import '../../notebook/presentation/health_study_forms.dart';
import '../../notebook/presentation/item_detail_sheets.dart' show showVaccineDetail;
import 'care_screens.dart';

// Sức khoẻ: hôm nay (thuốc theo buổi, quên uống), sắp tới (tiêm, tái
// khám), từng người trong nhà, thuốc đang dùng, tiêm chủng, chỉ số, sổ
// khám bệnh.

/// "Bé Bắp (18 tháng)" and "Bé Bắp" are the same person.
String _norm(String s) => s.replaceAll(RegExp(r'\s*\(.*?\)'), '').trim().toLowerCase();

String _cleanName(String s) => s.replaceAll(RegExp(r'\s*\(.*?\)'), '').trim();

String _shortDay(String ddmmyyyy) => ddmmyyyy.length >= 5 ? ddmmyyyy.substring(0, 5) : ddmmyyyy;

String _hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String _pills(double v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

/// Everyone with health records in [space], by name.
List<String> healthPeople(FamilyHubState state, AppSpace space) {
  final seen = <String, String>{};
  void add(String n) {
    if (n.trim().isNotEmpty) seen.putIfAbsent(_norm(n), () => _cleanName(n));
  }
  for (final d in state.medicinesForSpace(space)) {
    add(d.memberName);
  }
  for (final v in state.vaccinesForSpace(space)) {
    add(v.memberName);
  }
  if (space == AppSpace.family) {
    for (final v in state.medicalVisits) {
      add(v.personName);
    }
    for (final p in state.vitalPeople) {
      add(p.personName);
    }
  }
  return seen.values.toList();
}

/// Status of a dose today: taken (when, by whom), forgotten, or later.
({String text, Color? color}) _doseStatus(BuildContext context, FamilyHubState state, MedicineDose d, DateTime now) {
  if (d.takenOnDay(now)) {
    final by = d.takenBy.isNotEmpty && d.takenBy != d.memberName ? ' · ${d.takenBy} đánh dấu' : '';
    return (text: 'Đã uống ${d.takenAtLabel ?? ''}$by', color: HubColors.success(context).fg);
  }
  final minute = now.hour * 60 + now.minute;
  if (minute >= d.minuteOfDay + FamilyHubState.medMissedAfterMinutes) {
    return (text: 'Chưa uống, quá giờ', color: HubColors.danger(context).fg);
  }
  return (text: '', color: null);
}

class _DoseRow extends StatelessWidget {
  final MedicineDose dose;
  final DateTime now;
  final bool showPerson;
  const _DoseRow({required this.dose, required this.now, this.showPerson = true});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final st = _doseStatus(context, state, dose, now);
    final taken = dose.takenOnDay(now);
    return InkWell(
      onTap: () => showMedicineGroupDetail(context, state, dose),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(HubSpacing.xs, HubSpacing.xs, HubSpacing.md, HubSpacing.xs),
        child: Row(
          children: [
            Checkbox(
              activeColor: AppTheme.primaryEmerald,
              value: taken,
              onChanged: state.canMarkDose(dose)
                  ? (_) {
                      HubHaptics.light();
                      state.toggleMedicineTaken(dose.alarmId);
                    }
                  : null,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${dose.timeLabel}  ${dose.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: HubFontSize.body,
                      fontWeight: FontWeight.w700,
                      color: taken ? AppTheme.muted(context) : AppTheme.ink(context),
                    ),
                  ),
                  Text(
                    [
                      if (showPerson) dose.memberName,
                      '${_pills(dose.pillsPerDose)} viên',
                      dose.mealTiming,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
                  ),
                  if (st.text.isNotEmpty)
                    Text(
                      st.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: HubFontSize.caption, fontWeight: FontWeight.w700, color: st.color),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Today's doses grouped Sáng / Trưa / Chiều / Tối.
class TodayDosesCard extends StatelessWidget {
  final List<MedicineDose> doses;
  final bool showPerson;
  const TodayDosesCard({super.key, required this.doses, this.showPerson = true});

  @override
  Widget build(BuildContext context) {
    final now = hubNow();
    final parts = <String, List<MedicineDose>>{};
    for (final d in doses) {
      parts.putIfAbsent(d.partOfDay, () => []).add(d);
    }
    return SoftSurfaceCard(
      padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final e in parts.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.xs, HubSpacing.md, 0),
              child: Text(
                e.key,
                style: TextStyle(
                  fontSize: HubFontSize.caption,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.muted(context),
                ),
              ),
            ),
            for (final d in e.value) _DoseRow(dose: d, now: now, showPerson: showPerson),
          ],
        ],
      ),
    );
  }
}

class HealthView extends StatefulWidget {
  final bool embedded;
  const HealthView({super.key, this.embedded = false});

  @override
  State<HealthView> createState() => _HealthViewState();
}

class _HealthViewState extends State<HealthView> {
  String? _selectedPerson;

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final space = state.activeSpace == AppSpace.clan ? AppSpace.family : state.activeSpace;
    final now = hubNow();
    final today = state.dosesToday(space: space, now: now);
    final takenCount = today.where((d) => d.takenOnDay(now)).length;
    final upcoming = state.upcomingHealth(now: now, days: 30)
        .where((u) => u.space == space)
        .toList();
    final people = healthPeople(state, space);
    final selectedPerson = people
            .where((p) => _norm(p) == _norm(_selectedPerson ?? ''))
            .firstOrNull ??
        people.firstOrNull;
    final groups = state.medicineGroups(space).where((g) {
      final end = FamilyHubState.parseDdMmYyyy(g.first.endDate);
      return end == null || !end.isBefore(DateTime(now.year, now.month, now.day));
    }).toList();
    final canEdit = state.canEditHealth(space);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        final isWide = availableWidth >= HubBreakpoints.expanded;
        final isSplit = !widget.embedded && isWide;

        return HubListDetail(
          forceSinglePane: widget.embedded,
          listBuilder: (listCtx, split) => ListView(
            padding: hubPagePadding(
              listCtx,
              top: 8,
              bottom: 28,
              availableWidth: HubLayoutScope.availableWidthOf(listCtx),
            ),
            children: [
              SectionHeader(
                title: today.isEmpty ? 'Thuốc hôm nay' : 'Thuốc hôm nay ($takenCount/${today.length})',
                actionLabel: canEdit ? '+ Thêm thuốc' : null,
                onAction: canEdit ? () => showMedicineEditor(listCtx, state) : null,
              ),
              HubGap.xs,
              if (today.isEmpty)
                Text('Hôm nay không có thuốc phải uống.', style: HubText.bodySmall(listCtx))
              else
                TodayDosesCard(doses: today),
              if (upcoming.isNotEmpty) ...[
                HubGap.md,
                SectionHeader(title: 'Sắp tới (${upcoming.length})'),
                HubGap.xs,
                HubListGroup(children: [
                  for (final u in upcoming.take(6))
                    HubListRow(
                      icon: u.id.startsWith('vac_') ? Icons.vaccines_outlined : Icons.local_hospital_outlined,
                      iconColor: u.id.startsWith('vac_') ? AppTheme.primaryEmerald : AppTheme.loveRose,
                      title: u.title,
                      subtitle: u.body,
                    ),
                ]),
              ],
              if (people.isNotEmpty) ...[
                HubGap.md,
                const SectionHeader(title: 'Từng người'),
                HubGap.xs,
                HubListGroup(children: [
                  for (final p in people)
                    _PersonRow(
                      name: p,
                      space: space,
                      selected: split && selectedPerson != null && _norm(selectedPerson) == _norm(p),
                      onTapOverride: split ? () => setState(() => _selectedPerson = p) : null,
                    ),
                ]),
              ],
              HubGap.md,
              SectionHeader(title: 'Thuốc đang dùng (${groups.length})'),
              HubGap.xs,
              if (groups.isEmpty)
                Text('Chưa có thuốc nào.', style: HubText.bodySmall(listCtx))
              else
                HubListGroup(children: [for (final g in groups) MedicineGroupRow(group: g)]),
              HubGap.md,
              _VaccineSummary(
                space: space,
                onOpenPerson: split ? (name) => setState(() => _selectedPerson = name) : null,
              ),
              if (space == AppSpace.family) ...[
                HubGap.md,
                const VitalsAndVisitsSection(),
              ],
            ],
          ),
          detailPane: isSplit
              ? (selectedPerson == null
                  ? HubEmptyState(
                      icon: Icons.favorite_outline_rounded,
                      color: AppTheme.loveRose,
                      title: 'Chưa có hồ sơ sức khoẻ',
                      subtitle: canEdit
                          ? 'Thêm thuốc, mũi tiêm hoặc chỉ số để theo dõi sức khoẻ từng người.'
                          : 'Chưa có dữ liệu sức khoẻ trong không gian này.',
                      actionLabel: canEdit ? 'Thêm thuốc' : null,
                      onAction: canEdit ? () => showMedicineEditor(context, state) : null,
                    )
                  : PersonHealthBody(
                      key: ValueKey('${space.name}_$selectedPerson'),
                      name: selectedPerson,
                      space: space,
                      embeddedInSplit: true,
                    ))
              : null,
        );
      },
    );
  }
}

class _PersonRow extends StatelessWidget {
  final String name;
  final AppSpace space;
  final bool selected;
  final VoidCallback? onTapOverride;
  const _PersonRow({
    required this.name,
    required this.space,
    this.selected = false,
    this.onTapOverride,
  });

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final now = hubNow();
    final n = _norm(name);
    final meds = state.medicineGroups(space).where((g) => _norm(g.first.memberName) == n && g.first.activeOn(now)).length;
    final missed = state.missedDoses(now: now, space: space).where((d) => _norm(d.memberName) == n).length;
    final shots = state.vaccinesForSpace(space).where((v) => _norm(v.memberName) == n && !v.completed).length;
    String? warn;
    for (final a in state.vitalAlerts(now)) {
      if (_norm(a.reading.personName) == n) warn ??= a.warning;
    }
    final parts = [
      if (meds > 0) '$meds thuốc',
      if (shots > 0) '$shots mũi chưa tiêm',
      if (warn != null) warn,
    ];
    return HubListRow(
      icon: missed > 0 || warn != null ? Icons.error_outline_rounded : Icons.person_outline_rounded,
      iconColor: missed > 0 || warn != null ? HubColors.danger(context).fg : AppTheme.primaryEmerald,
      title: name,
      subtitle: missed > 0 ? '$missed lần chưa uống thuốc hôm nay' : (parts.isEmpty ? 'Xem hồ sơ sức khoẻ' : parts.join(' · ')),
      highlight: selected ? HubColors.accent(context, AppTheme.loveRose) : null,
      trailing: selected
          ? Icon(Icons.chevron_right_rounded, color: HubColors.accent(context, AppTheme.loveRose).fg)
          : const Icon(Icons.chevron_right_rounded),
      onTap: onTapOverride ??
          () => Navigator.of(context).push(
                HubPageRoute<void>(builder: (_) => PersonHealthScreen(name: name, space: space)),
              ),
    );
  }
}

/// One medicine: name, person, times, pills left.
class MedicineGroupRow extends StatelessWidget {
  final List<MedicineDose> group;
  final bool showPerson;
  const MedicineGroupRow({super.key, required this.group, this.showPerson = true});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final d = group.first;
    final now = hubNow();
    final hasStock = state.medicineStockForGroup(d.groupKey) != null;
    final left = state.medDaysLeft(d.groupKey, now);
    final low = hasStock && left <= medicineLowDays;
    final ended = !d.activeOn(now) && (FamilyHubState.parseDdMmYyyy(d.endDate)?.isBefore(now) ?? false);
    return HubListRow(
      icon: Icons.medication_outlined,
      iconColor: low ? HubColors.danger(context).fg : AppTheme.loveRose,
      title: d.title,
      subtitle: [
        if (showPerson) d.memberName,
        group.map((x) => x.timeLabel).join(', '),
        if (d.endDate.isNotEmpty) ended ? 'đã uống xong' : 'đến ${_shortDay(d.endDate)}',
      ].join(' · '),
      meta: !hasStock
          ? 'Chưa đếm thuốc'
          : '${state.medPillsNow(d.groupKey, now)} viên, đủ $left ngày${low ? ', cần mua thêm' : ''}',
      trailing: d.alarmEnabled
          ? const Icon(Icons.chevron_right_rounded)
          : Icon(Icons.notifications_off_outlined, size: 18, color: AppTheme.muted(context)),
      onTap: () => showMedicineGroupDetail(context, state, d),
    );
  }
}

/// Detail of a medicine: times, course, pills left, the last 7 days.
void showMedicineGroupDetail(BuildContext context, FamilyHubState state, MedicineDose dose) {
  final group = state.medicineDoses.where((d) => d.groupKey == dose.groupKey).toList()
    ..sort((a, b) => a.minuteOfDay.compareTo(b.minuteOfDay));
  final now = hubNow();
  final adh = state.medAdherence(dose.groupKey, now: now);
  final log = state.medLogFor(dose.groupKey, now: now);
  final hasStock = state.medicineStockForGroup(dose.groupKey) != null;
  final canEdit = state.canEditHealth(dose.spaceOwner);
  final dueToday = dose.activeOn(now);
  String fmtLog(MedTake m) {
    final at = DateTime.tryParse(m.atIso) ?? now;
    return '${at.day.toString().padLeft(2, '0')}/${at.month.toString().padLeft(2, '0')} ${_hhmm(at)}'
        '${m.byName.isNotEmpty ? ' · ${m.byName}' : ''}';
  }
  showHubDetailSheet(
    context,
    icon: Icons.medication_rounded,
    accent: AppTheme.loveRose,
    title: dose.title,
    subtitle: dueToday
        ? '${dose.memberName} · lần ${dose.timeLabel}: ${dose.takenOnDay(now) ? 'đã uống${dose.takenAtLabel != null ? ' ${dose.takenAtLabel}' : ''}' : 'chưa uống'}'
        : dose.memberName,
    tags: [dose.repeatLabel, dose.mealTiming, if (!dose.alarmEnabled) 'Tắt chuông'],
    lines: [
      HubDetailLine(Icons.schedule_rounded, 'Giờ uống', group.map((d) => d.timeLabel).join(', ')),
      HubDetailLine(Icons.medication_liquid_rounded, 'Mỗi lần',
          '${_pills(dose.pillsPerDose)} viên${dose.dosage.isNotEmpty ? ' · ${dose.dosage}' : ''}'),
      HubDetailLine(
        Icons.date_range_rounded,
        'Đợt thuốc',
        dose.endDate.isEmpty
            ? (dose.startDate.isEmpty ? 'Dùng lâu dài' : 'Từ ${dose.startDate}')
            : '${dose.startDate.isEmpty ? '' : '${dose.startDate} – '}đến ${dose.endDate}',
      ),
      HubDetailLine(
        Icons.inventory_2_outlined,
        'Còn trong nhà',
        hasStock
            ? '${state.medPillsNow(dose.groupKey, now)} viên, đủ ${state.medDaysLeft(dose.groupKey, now)} ngày'
            : 'Chưa đếm',
      ),
      if (adh.due > 0)
        HubDetailLine(Icons.fact_check_outlined, '7 ngày qua', 'Uống ${adh.taken}/${adh.due} lần'),
      for (final m in log.take(5)) HubDetailLine(Icons.check_rounded, 'Đã uống', fmtLog(m)),
    ],
    // Due today: tick this time from here; otherwise the count comes first.
    primaryLabel: dueToday && state.canMarkDose(dose)
        ? (dose.takenOnDay(now) ? 'Đánh dấu chưa uống' : 'Đã uống')
        : (canEdit ? (hasStock ? 'Đếm lại thuốc' : 'Đếm thuốc') : null),
    primaryIcon: dueToday ? (dose.takenOnDay(now) ? Icons.undo_rounded : Icons.check_circle_outline_rounded) : Icons.inventory_2_outlined,
    onPrimary: dueToday && state.canMarkDose(dose)
        ? () => state.toggleMedicineTaken(dose.alarmId)
        : (canEdit ? () => showMedicineStockForm(context, dose) : null),
    secondaryLabel: dueToday && canEdit ? (hasStock ? 'Đếm lại thuốc' : 'Đếm thuốc') : null,
    secondaryIcon: Icons.inventory_2_outlined,
    onSecondary: dueToday && canEdit ? () => showMedicineStockForm(context, dose) : null,
    onEdit: canEdit ? () => showMedicineEditor(context, state, existing: dose) : null,
    onDelete: canEdit
        ? () => deleteWithUndo(
              context,
              state: state,
              message: 'Đã xoá thuốc.',
              delete: () => state.removeMedicine(dose.groupKey),
            )
        : null,
  );
}

class _VaccineSummary extends StatelessWidget {
  final AppSpace space;
  final ValueChanged<String>? onOpenPerson;
  const _VaccineSummary({required this.space, this.onOpenPerson});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final shots = state.vaccinesForSpace(space);
    final byPerson = <String, List<VaccineShot>>{};
    for (final v in shots) {
      byPerson.putIfAbsent(_cleanName(v.memberName), () => []).add(v);
    }
    final canEdit = state.canEditHealth(space);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Tiêm chủng',
          actionLabel: canEdit ? '+ Thêm mũi' : null,
          onAction: canEdit ? () => showVaccineEditor(context, state) : null,
        ),
        HubGap.xs,
        if (byPerson.isEmpty)
          Text('Chưa có mũi tiêm nào.', style: HubText.bodySmall(context))
        else
          HubListGroup(children: [
            for (final e in byPerson.entries)
              Builder(builder: (_) {
                final done = e.value.where((v) => v.completed).length;
                final next = (e.value.where((v) => !v.completed).toList()
                      ..sort((a, b) => (FamilyHubState.parseDdMmYyyy(a.scheduledDate) ?? DateTime(9999))
                          .compareTo(FamilyHubState.parseDdMmYyyy(b.scheduledDate) ?? DateTime(9999))))
                    .firstOrNull;
                return HubListRow(
                  icon: Icons.vaccines_outlined,
                  iconColor: AppTheme.primaryEmerald,
                  title: e.key,
                  subtitle: 'Đã tiêm $done/${e.value.length} mũi',
                  meta: next == null ? 'Đã tiêm đủ' : 'Mũi tới: ${next.name} · ${_shortDay(next.scheduledDate)}',
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    if (onOpenPerson != null) {
                      onOpenPerson!(e.key);
                    } else {
                      Navigator.of(context).push(
                        HubPageRoute<void>(builder: (_) => PersonHealthScreen(name: e.key, space: space)),
                      );
                    }
                  },
                );
              }),
          ]),
        if (canEdit) ...[
          HubGap.xs,
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.child_care_rounded, size: 18),
              label: const Text('Thêm lịch tiêm cho trẻ'),
              onPressed: () => showVaccineSeriesForm(context),
            ),
          ),
        ],
      ],
    );
  }
}

/// Adds the childhood shots from a birth date.
void showVaccineSeriesForm(BuildContext context, {List<String> memberIds = const [], String memberName = ''}) {
  final state = FamilyHubScope.of(context);
  var ids = [...memberIds];
  var name = memberName;
  var birth = '';
  var pastGiven = true;
  String birthOf(String id) {
    final p = state.personForId(id) ?? state.personForId(state.spaceMemberForPerson(id)?.effectivePersonId);
    final b = p?.birthDate ?? '';
    return FamilyHubState.parseDdMmYyyy(b) == null ? '' : b;
  }
  if (ids.isNotEmpty) birth = birthOf(ids.first);
  openFullScreenForm(
    context: context,
    title: 'Lịch tiêm cho trẻ',
    saveLabel: 'Thêm các mũi',
    accentColor: AppTheme.primaryEmerald,
    onSave: (pageCtx, _) {
      final b = FamilyHubState.parseDdMmYyyy(birth);
      if (ids.isEmpty || b == null) {
        showHubSnackBar(pageCtx, 'Chọn bé và ngày sinh.');
        return false;
      }
      final n = state.addVaccineSeries(
        memberName: state.resolveMemberName(ids.first, name),
        memberIds: ids,
        birth: b,
        pastGiven: pastGiven,
      );
      showHubSnackBar(pageCtx, n == 0 ? 'Bé đã có đủ các mũi này.' : 'Đã thêm $n mũi tiêm.');
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Bé',
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.family,
            label: 'Bé',
            includeClanRelatives: false,
            selectedIds: ids,
            fallbackSelectedText: name,
            onSelected: (picked) => setForm(() {
              ids = picked.map((c) => c.id).toList();
              name = picked.isEmpty ? '' : picked.first.name;
              if (ids.isNotEmpty && birth.isEmpty) birth = birthOf(ids.first);
            }),
          ),
          HubGap.sm,
          HubDatePickerField(
            label: 'Ngày sinh',
            value: birth,
            onChanged: (v) => setForm(() => birth = v),
          ),
          HubGap.xs,
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Mũi trước hôm nay coi như đã tiêm'),
            subtitle: Text('Tắt nếu bé còn thiếu mũi cũ.', style: HubText.caption(ctx)),
            value: pastGiven,
            onChanged: (v) => setForm(() => pastGiven = v),
          ),
          HubGap.xs,
          Text(
            '${childVaccineSchedule.length} mũi theo lịch tiêm chủng mở rộng và các mũi thường tiêm thêm, ngày tính theo tháng tuổi. Lịch chỉ để tham khảo, hỏi lại trạm y tế hoặc nơi tiêm.',
            style: HubText.caption(ctx),
          ),
        ],
      ),
    ],
  );
}

/// Everything about one person's health.
class PersonHealthScreen extends StatelessWidget {
  final String name;
  final AppSpace space;
  const PersonHealthScreen({super.key, required this.name, required this.space});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: Text(name)),
      body: PersonHealthBody(name: name, space: space),
    );
  }
}

class PersonHealthBody extends StatelessWidget {
  final String name;
  final AppSpace space;
  final bool embeddedInSplit;
  const PersonHealthBody({
    super.key,
    required this.name,
    required this.space,
    this.embeddedInSplit = false,
  });

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final n = _norm(name);
    final now = hubNow();
    final today = state.dosesToday(space: space, now: now).where((d) => _norm(d.memberName) == n).toList();
    final groups = state.medicineGroups(space).where((g) => _norm(g.first.memberName) == n).toList();
    final shots = state.vaccinesForSpace(space).where((v) => _norm(v.memberName) == n).toList()
      ..sort((a, b) => (FamilyHubState.parseDdMmYyyy(a.scheduledDate) ?? DateTime(9999))
          .compareTo(FamilyHubState.parseDdMmYyyy(b.scheduledDate) ?? DateTime(9999)));
    final visits = space == AppSpace.family
        ? state.medicalVisits.where((v) => _norm(v.personName) == n).toList()
        : const <MedicalVisit>[];
    final vitalPerson = state.vitalPeople.where((p) => _norm(p.personName) == n).firstOrNull;
    final firstMemberId = groups.isNotEmpty && groups.first.first.memberIds.isNotEmpty
        ? groups.first.first.memberIds.first
        : (shots.isNotEmpty && shots.first.memberIds.isNotEmpty ? shots.first.memberIds.first : null);
    final personId = vitalPerson?.personId ?? (visits.isNotEmpty ? visits.first.personId : firstMemberId);
    final tags = personId == null ? const <String>[] : (state.dietTags[personId] ?? const <String>[]);
    final canEdit = state.canEditHealth(space);
    final ids = firstMemberId == null ? const <String>[] : [firstMemberId];
    final summaryParts = [
      if (groups.isNotEmpty) '${groups.length} loại thuốc',
      if (shots.isNotEmpty) '${shots.length} mũi tiêm',
      if (visits.isNotEmpty) '${visits.length} lần khám',
    ];

    return ListView(
      physics: AppTheme.scrollPhysics,
      padding: hubPagePadding(
        context,
        top: embeddedInSplit ? HubSpacing.lg : 8,
        bottom: embeddedInSplit ? HubSpacing.xl : 32,
        availableWidth: HubLayoutScope.availableWidthOf(context),
      ),
      children: [
        if (embeddedInSplit) ...[
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Row(
              children: [
                PersonMonogramAvatar(name: name, size: 44),
                HubGap.sm,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: HubText.heading(context)),
                      HubGap.xxs,
                      Text(
                        summaryParts.isEmpty ? 'Hồ sơ sức khoẻ' : summaryParts.join(' · '),
                        style: HubText.caption(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          HubGap.md,
        ],
        if (today.isNotEmpty) ...[
          const SectionHeader(title: 'Thuốc hôm nay'),
          HubGap.xs,
          TodayDosesCard(doses: today, showPerson: false),
          HubGap.md,
        ],
        SectionHeader(
          title: 'Thuốc',
          actionLabel: canEdit ? '+ Thêm' : null,
          onAction: canEdit ? () => showMedicineEditor(context, state, memberIds: ids, memberName: name) : null,
        ),
        HubGap.xs,
        if (groups.isEmpty)
          Text('Chưa có thuốc.', style: HubText.bodySmall(context))
        else
          HubListGroup(children: [for (final g in groups) MedicineGroupRow(group: g, showPerson: false)]),
        if (vitalPerson != null) ...[
          HubGap.md,
          const SectionHeader(title: 'Chỉ số'),
          HubGap.xs,
          HubListGroup(children: [VitalPersonRow(personId: vitalPerson.personId, personName: vitalPerson.personName)]),
        ],
        if (space == AppSpace.family) ...[
          HubGap.md,
          SectionHeader(
            title: 'Lần khám (${visits.length})',
            actionLabel: canEdit ? '+ Ghi' : null,
            onAction: canEdit ? () => showMedicalVisitForm(context) : null,
          ),
          HubGap.xs,
          if (visits.isEmpty)
            Text('Chưa có lần khám nào.', style: HubText.bodySmall(context))
          else
            HubListGroup(children: [for (final v in visits.take(5)) MedicalVisitRow(visit: v)]),
        ],
        HubGap.md,
        SectionHeader(
          title: 'Tiêm chủng',
          actionLabel: canEdit ? '+ Thêm' : null,
          onAction: canEdit ? () => showVaccineEditor(context, state, memberIds: ids, memberName: name) : null,
        ),
        HubGap.xs,
        if (shots.isEmpty)
          Text('Chưa có mũi tiêm.', style: HubText.bodySmall(context))
        else
          HubListGroup(children: [
            for (final v in shots)
              HubListRow(
                icon: v.completed ? Icons.check_circle_rounded : Icons.vaccines_outlined,
                iconColor: v.completed ? HubColors.success(context).fg : AppTheme.primaryEmerald,
                title: v.name,
                subtitle: v.completed ? 'Đã tiêm · ${v.scheduledDate}' : 'Hẹn ${v.scheduledDate}',
                onTap: () => showVaccineDetail(context, state, v),
              ),
          ]),
        HubGap.md,
        SectionHeader(
          title: 'Kiêng ăn và dị ứng',
          actionLabel: canEdit && personId != null ? 'Sửa' : null,
          onAction: canEdit && personId != null ? () => showDietTagsForm(context, personId: personId) : null,
        ),
        HubGap.xs,
        Text(tags.isEmpty ? 'Chưa ghi.' : tags.join(', '), style: HubText.bodySmall(context)),
      ],
    );
  }
}
