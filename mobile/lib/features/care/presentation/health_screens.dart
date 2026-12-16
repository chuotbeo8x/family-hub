import 'package:flutter/material.dart';

import '../../../core/l10n/app_locale.dart';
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
import '../../../core/utils/date_format.dart';

// Sức khoẻ: hôm nay (thuốc theo buổi, quên uống), sắp tới (tiêm, tái
// khám), từng người trong nhà, thuốc đang dùng, tiêm chủng, chỉ số, sổ
// khám bệnh.

/// "Bé Bắp (18 tháng)" and "Bé Bắp" are the same person.
String _norm(String s) => s.replaceAll(RegExp(r'\s*\(.*?\)'), '').trim().toLowerCase();

String _cleanName(String s) => s.replaceAll(RegExp(r'\s*\(.*?\)'), '').trim();

String _shortDay(String ddmmyyyy) => ddmmyyyy.length >= 5 ? ddmmyyyy.substring(0, 5) : ddmmyyyy;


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
  if (state.isDoseTakenOn(d, now)) {
    final l10n = context.l10n;
    final byName = state.doseTakenByOn(d, now);
    final atLabel = state.doseTakenAtLabelOn(d, now) ?? '';
    final by = byName.isNotEmpty && byName != d.memberName ? ' · ${l10n.healthMarkedBy(byName)}' : '';
    return (text: '${l10n.healthTakenAt(atLabel).trim()}$by', color: HubColors.success(context).fg);
  }
  final minute = now.hour * 60 + now.minute;
  if (minute >= d.minuteOfDay + FamilyHubState.medMissedAfterMinutes) {
    return (text: context.l10n.healthDoseOverdue, color: HubColors.danger(context).fg);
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
    final taken = state.isDoseTakenOn(dose, now);
    return HubSwipeRow(
      swipeId: 'dose-${dose.alarmId}',
      menuTitle: dose.title,
      swipeRight: state.canMarkDose(dose)
          ? HubRowSwipe(
              label: taken ? context.l10n.healthMarkNotTaken : context.l10n.commonMarkTaken,
              icon: taken ? Icons.undo_rounded : Icons.check_circle_outline_rounded,
              onAction: () => state.toggleMedicineTaken(dose.alarmId),
            )
          : null,
      child: _doseRowBody(context, state, st, taken),
    );
  }

  Widget _doseRowBody(BuildContext context, FamilyHubState state, ({String text, Color? color}) st, bool taken) {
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
                      pillCountText(dose.pillsPerDose, context.l10n),
                      mealTimingLabel(dose.mealTiming, context.l10n),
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
    final takenCount = today.where((d) => state.isDoseTakenOn(d, now)).length;
    final upcoming = state.upcomingHealth(now: now, days: 30)
        .where((u) => u.space == space)
        .toList();
    final people = healthPeople(state, space);
    final selectedPerson = people
            .where((p) => _norm(p) == _norm(_selectedPerson ?? ''))
            .firstOrNull ??
        people.firstOrNull;
    final groups = state.medicineGroups(space).where((g) {
      final end = parseDdMmYyyy(g.first.endDate);
      return end == null || !end.isBefore(dateOnly(now));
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
                title: today.isEmpty
                    ? listCtx.l10n.healthTodayMeds
                    : listCtx.l10n.healthTodayMedsCount(takenCount, today.length),
                actionLabel: canEdit ? listCtx.l10n.healthAddMedAction : null,
                onAction: canEdit ? () => showMedicineEditor(listCtx, state) : null,
              ),
              HubGap.xs,
              if (today.isEmpty)
                Text(listCtx.l10n.healthNoMedsToday, style: HubText.bodySmall(listCtx))
              else
                TodayDosesCard(doses: today),
              if (upcoming.isNotEmpty) ...[
                HubGap.md,
                SectionHeader(title: listCtx.l10n.healthUpcomingCount(upcoming.length)),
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
                SectionHeader(title: listCtx.l10n.healthByPerson),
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
              SectionHeader(title: listCtx.l10n.healthCurrentMeds(groups.length)),
              HubGap.xs,
              if (groups.isEmpty)
                Text(listCtx.l10n.healthNoMeds, style: HubText.bodySmall(listCtx))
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
                      title: context.l10n.healthNoRecordTitle,
                      subtitle: canEdit ? context.l10n.healthNoRecordHint : context.l10n.healthNoRecordData,
                      actionLabel: canEdit ? context.l10n.healthAddMed : null,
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
      if (meds > 0) context.l10n.healthMedCount(meds),
      if (shots > 0) context.l10n.healthShotsDue(shots),
      if (warn != null) warn,
    ];
    return HubListRow(
      icon: missed > 0 || warn != null ? Icons.error_outline_rounded : Icons.person_outline_rounded,
      iconColor: missed > 0 || warn != null ? HubColors.danger(context).fg : AppTheme.primaryEmerald,
      title: name,
      subtitle: missed > 0
          ? context.l10n.healthMissedToday(missed)
          : (parts.isEmpty ? context.l10n.healthViewRecord : parts.join(' · ')),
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
    final end = parseDdMmYyyy(d.endDate);
    final ended = end != null && end.isBefore(dateOnly(now));
    return HubListRow(
      icon: Icons.medication_outlined,
      iconColor: low ? HubColors.danger(context).fg : AppTheme.loveRose,
      title: d.title,
      subtitle: [
        if (showPerson) d.memberName,
        group.map((x) => x.timeLabel).join(', '),
        if (d.endDate.isNotEmpty) ended ? context.l10n.healthCourseDone : context.l10n.healthUntil(_shortDay(d.endDate)),
      ].join(' · '),
      meta: !hasStock
          ? context.l10n.healthNotCounted
          : (low ? context.l10n.healthStockLineLow : context.l10n.healthStockLine)(
              left, context.l10n.carePillCount(state.medPillsNow(d.groupKey, now))),
      trailing: d.alarmEnabled
          ? const Icon(Icons.chevron_right_rounded)
          : Icon(Icons.notifications_off_outlined, size: 18, color: AppTheme.muted(context)),
      onTap: () => showMedicineGroupDetail(context, state, d),
      swipeId: 'med-${d.groupKey}',
      swipeLeft: state.canEditHealth(d.spaceOwner)
          ? hubSwipeDelete(
              context,
              state: state,
              message: context.l10n.healthMedDeleted,
              delete: () => state.removeMedicine(d.groupKey),
            )
          : null,
    );
  }
}

/// Detail of a medicine: times, course, pills left, the last 7 days.
void showMedicineGroupDetail(BuildContext context, FamilyHubState state, MedicineDose dose) {
  showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: 520,
    sheetMaxWidth: HubBreakpoints.maxFormWidth,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => AnimatedBuilder(
      animation: state,
      builder: (liveCtx, _) {
        final group = state.medicineDoses
            .where((d) => d.groupKey == dose.groupKey)
            .toList()
          ..sort((a, b) => a.minuteOfDay.compareTo(b.minuteOfDay));
        final current = group.where((d) => d.alarmId == dose.alarmId).firstOrNull ??
            group.firstOrNull;
        if (current == null) return const SizedBox.shrink();
        final now = hubNow();
        final adh = state.medAdherence(current.groupKey, now: now);
        final log = state.medLogFor(current.groupKey, now: now);
        final hasStock = state.medicineStockForGroup(current.groupKey) != null;
        final canEdit = state.canEditHealth(current.spaceOwner);
        final canMark = state.canMarkDose(current);
        final dueToday = current.activeOn(now);
        final taken = state.isDoseTakenOn(current, now);
        final takenAtLabel = state.doseTakenAtLabelOn(current, now);
        String fmtLog(MedTake m) {
          final at = DateTime.tryParse(m.atIso) ?? now;
          return '${formatDdMm(at)} ${formatHhMm(at.hour, at.minute)}'
              '${m.byName.isNotEmpty ? ' · ${m.byName}' : ''}';
        }
        final l10n = liveCtx.l10n;
        return HubDetailSheetContent(
          icon: Icons.medication_rounded,
          accent: AppTheme.loveRose,
          title: current.title,
          subtitle: dueToday
              ? l10n.healthDoseLine(
                  current.memberName,
                  current.timeLabel,
                  !taken
                      ? l10n.healthStatusNotTaken
                      : (takenAtLabel != null
                          ? l10n.healthStatusTakenAt(takenAtLabel)
                          : l10n.healthStatusTaken),
                )
              : current.memberName,
          tags: [
            current.repeatLabel,
            mealTimingLabel(current.mealTiming, l10n),
            if (!current.alarmEnabled) l10n.healthAlarmOff,
          ],
          lines: [
            HubDetailLine(Icons.schedule_rounded, l10n.healthTimes,
                group.map((d) => d.timeLabel).join(', ')),
            HubDetailLine(
                Icons.medication_liquid_rounded,
                l10n.healthPerDose,
                '${pillCountText(current.pillsPerDose, l10n)}'
                '${current.dosage.isNotEmpty ? ' · ${current.dosage}' : ''}'),
            HubDetailLine(
              Icons.date_range_rounded,
              l10n.healthCourse,
              current.endDate.isEmpty
                  ? (current.startDate.isEmpty
                      ? l10n.healthLongTerm
                      : l10n.healthFrom(current.startDate))
                  : (current.startDate.isEmpty
                      ? l10n.healthUntil(current.endDate)
                      : l10n.healthRange(current.startDate, current.endDate)),
            ),
            HubDetailLine(
              Icons.inventory_2_outlined,
              l10n.healthAtHome,
              hasStock
                  ? l10n.healthStockLine(
                      state.medDaysLeft(current.groupKey, now),
                      l10n.carePillCount(state.medPillsNow(current.groupKey, now)))
                  : l10n.healthNotCountedShort,
            ),
            if (adh.due > 0)
              HubDetailLine(Icons.fact_check_outlined, l10n.healthLast7Days,
                  l10n.healthAdherence(adh.taken, adh.due)),
            for (final m in log.take(5))
              HubDetailLine(Icons.check_rounded, l10n.commonMarkTaken, fmtLog(m)),
          ],
          // Due today: tick this time from here; otherwise the count comes first.
          primaryLabel: dueToday && canMark
              ? (taken ? l10n.healthMarkNotTaken : l10n.commonMarkTaken)
              : (canEdit ? (hasStock ? l10n.healthRecount : l10n.careCountPills) : null),
          primaryIcon: dueToday && canMark
              ? (taken ? Icons.undo_rounded : Icons.check_circle_outline_rounded)
              : Icons.inventory_2_outlined,
          onPrimary: dueToday && canMark
              ? () => state.toggleMedicineTaken(current.alarmId)
              : (canEdit ? () => showMedicineStockForm(context, current) : null),
          secondaryLabel: dueToday && canEdit
              ? (hasStock ? l10n.healthRecount : l10n.careCountPills)
              : null,
          secondaryIcon: Icons.inventory_2_outlined,
          onSecondary: dueToday && canEdit
              ? () => showMedicineStockForm(context, current)
              : null,
          onEdit: canEdit
              ? () => showMedicineEditor(context, state, existing: current)
              : null,
          onDelete: canEdit
              ? () => deleteWithUndo(
                    context,
                    state: state,
                    message: l10n.healthMedDeleted,
                    delete: () => state.removeMedicine(current.groupKey),
                  )
              : null,
        );
      },
    ),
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
          title: context.l10n.healthVaccines,
          actionLabel: canEdit ? context.l10n.healthAddShotAction : null,
          onAction: canEdit ? () => showVaccineEditor(context, state) : null,
        ),
        HubGap.xs,
        if (byPerson.isEmpty)
          Text(context.l10n.healthNoShotsYet, style: HubText.bodySmall(context))
        else
          HubListGroup(children: [
            for (final e in byPerson.entries)
              Builder(builder: (_) {
                final done = e.value.where((v) => v.completed).length;
                final next = (e.value.where((v) => !v.completed).toList()
                      ..sort((a, b) => (parseDdMmYyyy(a.scheduledDate) ?? DateTime(9999))
                          .compareTo(parseDdMmYyyy(b.scheduledDate) ?? DateTime(9999))))
                    .firstOrNull;
                return HubListRow(
                  icon: Icons.vaccines_outlined,
                  iconColor: AppTheme.primaryEmerald,
                  title: e.key,
                  subtitle: context.l10n.healthShotsDone(done, e.value.length),
                  meta: next == null
                      ? context.l10n.healthAllShotsDone
                      : context.l10n.healthNextShot(next.name, _shortDay(next.scheduledDate)),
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
              label: Text(context.l10n.healthAddChildSchedule),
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
  if (!state.canEditHealth(AppSpace.family)) return;
  var ids = [...memberIds];
  var name = memberName;
  var birth = '';
  var pastGiven = true;
  String birthOf(String id) {
    final p = state.personForId(id) ?? state.personForId(state.spaceMemberForPerson(id)?.effectivePersonId);
    final b = p?.birthDate ?? '';
    return parseDdMmYyyy(b) == null ? '' : b;
  }
  if (ids.isNotEmpty) birth = birthOf(ids.first);
  openFullScreenForm(
    context: context,
    title: context.l10n.healthChildSchedule,
    saveLabel: context.l10n.healthAddShots,
    accentColor: AppTheme.primaryEmerald,
    onSave: (pageCtx, _) {
      final b = parseDdMmYyyy(birth);
      if (ids.isEmpty || b == null) {
        showHubSnackBar(pageCtx, pageCtx.l10n.healthPickChild);
        return false;
      }
      final n = state.addVaccineSeries(
        memberName: state.resolveMemberName(ids.first, name),
        memberIds: ids,
        birth: b,
        pastGiven: pastGiven,
      );
      showHubSnackBar(pageCtx, n == 0 ? pageCtx.l10n.healthChildHasAll : pageCtx.l10n.healthShotsAdded(n));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.healthChild,
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.family,
            label: ctx.l10n.healthChild,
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
            label: ctx.l10n.commonBirthDate,
            value: birth,
            onChanged: (v) => setForm(() => birth = v),
          ),
          HubGap.xs,
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(ctx.l10n.healthPastGiven),
            subtitle: Text(ctx.l10n.healthPastGivenHint, style: HubText.caption(ctx)),
            value: pastGiven,
            onChanged: (v) => setForm(() => pastGiven = v),
          ),
          HubGap.xs,
          Text(
            ctx.l10n.healthScheduleNote(childVaccineSchedule.length),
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
      ..sort((a, b) => (parseDdMmYyyy(a.scheduledDate) ?? DateTime(9999))
          .compareTo(parseDdMmYyyy(b.scheduledDate) ?? DateTime(9999)));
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
      if (groups.isNotEmpty) context.l10n.healthMedKinds(groups.length),
      if (shots.isNotEmpty) context.l10n.healthShotCount(shots.length),
      if (visits.isNotEmpty) context.l10n.careVisitCount(visits.length),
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
                        summaryParts.isEmpty ? context.l10n.healthRecord : summaryParts.join(' · '),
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
          SectionHeader(title: context.l10n.healthTodayMeds),
          HubGap.xs,
          TodayDosesCard(doses: today, showPerson: false),
          HubGap.md,
        ],
        SectionHeader(
          title: context.l10n.healthMeds,
          actionLabel: canEdit ? context.l10n.commonAddWithPlus : null,
          onAction: canEdit ? () => showMedicineEditor(context, state, memberIds: ids, memberName: name) : null,
        ),
        HubGap.xs,
        if (groups.isEmpty)
          Text(context.l10n.healthNoMedsShort, style: HubText.bodySmall(context))
        else
          HubListGroup(children: [for (final g in groups) MedicineGroupRow(group: g, showPerson: false)]),
        if (vitalPerson != null) ...[
          HubGap.md,
          SectionHeader(title: context.l10n.careVitalsSection),
          HubGap.xs,
          HubListGroup(children: [VitalPersonRow(personId: vitalPerson.personId, personName: vitalPerson.personName)]),
        ],
        if (space == AppSpace.family) ...[
          HubGap.md,
          SectionHeader(
            title: context.l10n.healthVisitsCount(visits.length),
            actionLabel: canEdit ? context.l10n.healthAddLogAction : null,
            onAction: canEdit
                ? () => showMedicalVisitForm(
                      context,
                      personId: personId,
                      personName: name,
                    )
                : null,
          ),
          HubGap.xs,
          if (visits.isEmpty)
            Text(context.l10n.careNoVisitsYet, style: HubText.bodySmall(context))
          else
            HubListGroup(children: [for (final v in visits.take(5)) MedicalVisitRow(visit: v)]),
        ],
        HubGap.md,
        SectionHeader(
          title: context.l10n.healthVaccines,
          actionLabel: canEdit ? context.l10n.commonAddWithPlus : null,
          onAction: canEdit ? () => showVaccineEditor(context, state, memberIds: ids, memberName: name) : null,
        ),
        HubGap.xs,
        if (shots.isEmpty)
          Text(context.l10n.healthNoShots, style: HubText.bodySmall(context))
        else
          HubListGroup(children: [
            for (final v in shots)
              HubListRow(
                icon: v.completed ? Icons.check_circle_rounded : Icons.vaccines_outlined,
                iconColor: v.completed ? HubColors.success(context).fg : AppTheme.primaryEmerald,
                title: v.name,
                subtitle: v.completed ? context.l10n.commonVaccinatedOn(v.scheduledDate) : context.l10n.healthScheduledOn(v.scheduledDate),
                onTap: () => showVaccineDetail(context, state, v),
              ),
          ]),
        HubGap.md,
        SectionHeader(
          title: context.l10n.commonDietTitle,
          actionLabel: canEdit && personId != null ? context.l10n.commonEdit : null,
          onAction: canEdit && personId != null ? () => showDietTagsForm(context, personId: personId) : null,
        ),
        HubGap.xs,
        Text(tags.isEmpty ? context.l10n.healthNotNoted : tags.join(', '), style: HubText.bodySmall(context)),
      ],
    );
  }
}
