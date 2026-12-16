import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/media/media_pick_helper.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_remote_image.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/utils/money_format.dart';
import '../../notebook/presentation/health_study_forms.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';

// Đợt 2 nấc 2c: Sổ khám bệnh, tồn thuốc, chỉ số ông bà (DEC-013);
// kiêng ăn & đi chợ từ thực đơn, lịch học thêm; hạn giấy tờ, bảo dưỡng
// theo km, gia dụng & thợ (DEC-014); Sổ Vàng Khuyến Học (DEC-016).

/// "2 viên", "1,5 viên": whole counts use the plural form.
String pillCountText(double v, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return v == v.roundToDouble() ? t.carePillCount(v.toInt()) : t.carePillsDecimal('$v');
}

double? _num(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

Future<void> _pickPhoto(
  BuildContext context,
  FamilyHubState state,
  String visitId,
  void Function(String) onPicked,
  ImageSource src,
) async {
  final ref = await MediaPickHelper.pickAndStageImage(
    context,
    state: state,
    source: src,
    spaceScope: 'family',
    spaceId: state.cloudFamilyId,
    category: 'medical',
    recordId: visitId,
    fieldName: 'prescriptionPhoto',
  );
  if (ref != null) onPicked(ref);
}

Widget _photoButtons(
  BuildContext context,
  FamilyHubState state,
  String visitId,
  void Function(String) onPicked,
) =>
    Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(context.l10n.commonTakePhoto),
            onPressed: () =>
                _pickPhoto(context, state, visitId, onPicked, ImageSource.camera),
          ),
        ),
        HubGap.xs,
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(context.l10n.commonChoosePhoto),
            onPressed: () =>
                _pickPhoto(context, state, visitId, onPicked, ImageSource.gallery),
          ),
        ),
      ],
    );

void _showPhoto(BuildContext context, String path) => showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        child: HubRemoteImage(
          pathOrRef: path,
          fit: BoxFit.contain,
          fallback: Padding(
            padding: const EdgeInsets.all(HubSpacing.lg),
            child: Text(context.l10n.commonCannotOpenImage),
          ),
        ),
      ),
    );

/// Chỉ số per person and the Sổ khám bệnh entry.
class VitalsAndVisitsSection extends StatelessWidget {
  const VitalsAndVisitsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final people = state.vitalPeople;
    final visits = state.medicalVisits;
    final canEdit = state.canEditHealth(AppSpace.family);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: context.l10n.careVitalsTitle,
          actionLabel: canEdit ? context.l10n.careAddVitalAction : null,
          onAction: canEdit ? () => showVitalForm(context) : null,
        ),
        HubGap.xs,
        if (people.isEmpty)
          Text(context.l10n.careVitalsEmpty,
              style: HubText.bodySmall(context))
        else
          HubListGroup(children: [
            for (final p in people) VitalPersonRow(personId: p.personId, personName: p.personName),
          ]),
        HubGap.md,
        HubListGroup(children: [
          HubListRow(
            icon: Icons.local_hospital_outlined,
            iconColor: AppTheme.loveRose,
            title: context.l10n.careVisitsTitle,
            subtitle: visits.isEmpty
                ? context.l10n.careVisitsHint
                : context.l10n.careVisitsLatest(visits.first.personName, visits.first.date),
            meta: context.l10n.careVisitCount(visits.length),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
                HubPageRoute<void>(builder: (_) => const MedicalVisitsScreen())),
          ),
        ]),
      ],
    );
  }
}

class VitalPersonRow extends StatelessWidget {
  final String personId;
  final String personName;
  const VitalPersonRow({super.key, required this.personId, required this.personName});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final parts = <String>[];
    String? warn;
    for (final k in vitalKinds) {
      final list = state.vitalsFor(personId, kind: k);
      if (list.isEmpty) continue;
      parts.add('${vitalKindLabel(k, context.l10n)} ${list.first.display}');
      warn ??= state.warningFor(list.first);
    }
    return HubListRow(
      icon: warn == null ? Icons.monitor_heart_outlined : Icons.warning_amber_rounded,
      iconColor: warn == null ? HubColors.success(context).fg : HubColors.danger(context).fg,
      title: personName,
      subtitle: parts.join(' · '),
      meta: warn,
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => Navigator.of(context).push(HubPageRoute<void>(
          builder: (_) => VitalsScreen(personId: personId, personName: personName))),
    );
  }
}

Future<void> showMedicineStockForm(BuildContext context, MedicineDose d) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditHealth(d.spaceOwner)) return Future.value();
  final st = state.medicineStockFor(d.alarmId);
  final pillsCtrl = TextEditingController(text: st == null ? '' : '${state.medPillsNow(d.groupKey)}');
  final planned = state.medPerDay(d.groupKey);
  final perCtrl = TextEditingController(
      text: () {
        final v = st?.perDay ?? planned;
        if (v <= 0) return '';
        return v == v.roundToDouble() ? '${v.toInt()}' : '$v';
      }());
  return openFullScreenForm(
    context: context,
    title: context.l10n.careCountPills,
    onSave: (pageCtx, _) {
      final pills = parseDigits(pillsCtrl.text);
      final per = _num(perCtrl.text) ?? 0;
      if (pills <= 0 || per <= 0) {
        showHubSnackBar(pageCtx, pageCtx.l10n.careStockMissing);
        return false;
      }
      state.setMedicineStock(d.alarmId, pills, per);
      return true;
    },
    builder: (ctx, setForm) {
      final pills = parseDigits(pillsCtrl.text);
      final per = _num(perCtrl.text) ?? 0;
      return [
        HubFormSection(
          title: d.title,
          children: [
            Text(d.memberName, style: HubText.bodySmall(ctx)),
            HubGap.sm,
            TextField(
              controller: pillsCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setForm(() {}),
              decoration: InputDecoration(labelText: ctx.l10n.carePillsAtHome, suffixText: ctx.l10n.carePillUnit),
            ),
            HubGap.sm,
            TextField(
              controller: perCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setForm(() {}),
              decoration: InputDecoration(
                labelText: ctx.l10n.carePerDay,
                suffixText: ctx.l10n.carePillUnit,
                helperText: ctx.l10n.careStockHelper,
              ),
            ),
            if (pills > 0 && per > 0) ...[
              HubGap.sm,
              Text(
                  (pills / per).floor() <= medicineLowDays
                      ? ctx.l10n.careStockLow((pills / per).floor())
                      : ctx.l10n.careStockEnough((pills / per).floor(), medicineLowDays),
                  style: HubText.bodySmall(ctx).copyWith(fontWeight: FontWeight.w600)),
            ],
          ],
        ),
      ];
    },
  );
}

/// Ghi chỉ số: who, which kind, the value(s).
Future<void> showVitalForm(BuildContext context, {String? personId, String? personName}) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditHealth(AppSpace.family)) return Future.value();
  var ids = personId == null ? <String>[] : [personId];
  var name = personName ?? '';
  var kind = 'bp';
  final v1 = TextEditingController();
  final v2 = TextEditingController();
  final noteCtrl = TextEditingController();
  return openFullScreenForm(
    context: context,
    title: context.l10n.careAddVital,
    onSave: (pageCtx, _) {
      final a = _num(v1.text);
      final b = _num(v2.text);
      if (ids.isEmpty || a == null || (kind == 'bp' && b == null)) {
        showHubSnackBar(pageCtx, pageCtx.l10n.careVitalMissing);
        return false;
      }
      final r = state.addVital(
          personId: ids.first, personName: name, kind: kind, value: a, value2: kind == 'bp' ? b : null, note: noteCtrl.text);
      if (r == null) return false;
      final w = state.warningFor(r);
      showHubSnackBar(pageCtx,
          w == null ? pageCtx.l10n.careVitalSaved(r.display) : pageCtx.l10n.careVitalWarnedFamily(w),
          icon: w == null ? Icons.check_rounded : Icons.warning_amber_rounded);
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.careVitalsSection,
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.family,
            label: ctx.l10n.careWhose,
            includeClanRelatives: false,
            selectedIds: ids,
            fallbackSelectedText: name,
            onSelected: (picked) => setForm(() {
              ids = picked.map((c) => c.id).toList();
              name = picked.isEmpty ? '' : picked.first.name;
            }),
          ),
          HubGap.sm,
          HubChoiceChips<String>(
            label: ctx.l10n.commonKind,
            value: kind,
            options: [
              for (final k in vitalKinds) HubSelectOption(value: k, label: vitalKindLabel(k, ctx.l10n)),
            ],
            onChanged: (v) => setForm(() => kind = v),
          ),
          HubGap.sm,
          if (kind == 'bp')
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: v1,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: ctx.l10n.careSystolic),
                  ),
                ),
                HubGap.xs,
                Expanded(
                  child: TextField(
                    controller: v2,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: ctx.l10n.careDiastolic),
                  ),
                ),
              ],
            )
          else
            TextField(
              controller: v1,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: vitalKindLabel(kind, ctx.l10n),
                suffixText: vitalUnits[kind],
              ),
            ),
          HubGap.sm,
          TextField(
            controller: noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.l10n.careVitalNoteLabel),
          ),
          HubGap.xs,
          Text(
            ctx.l10n.careVitalThresholds,
            style: HubText.caption(ctx),
          ),
        ],
      ),
    ],
  );
}

class VitalsScreen extends StatefulWidget {
  final String personId;
  final String personName;
  const VitalsScreen({super.key, required this.personId, required this.personName});

  @override
  State<VitalsScreen> createState() => _VitalsScreenState();
}

class _VitalsScreenState extends State<VitalsScreen> {
  String _kind = 'bp';

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final list = state.vitalsFor(widget.personId, kind: _kind);
    final canEdit = state.canEditHealth(AppSpace.family);
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        title: Text(widget.personName),
        actions: [
          if (canEdit && state.canAddTaskIn(AppSpace.family))
            IconButton(
              tooltip: context.l10n.careDailyReminder,
              icon: const Icon(Icons.alarm_add_rounded),
              onPressed: () async {
                final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 7, minute: 0));
                if (t == null || !context.mounted) return;
                final hhmm = formatHhMm(t.hour, t.minute);
                state.addTask(HouseholdTask(
                  id: 'task_vital_${hubNow().millisecondsSinceEpoch}',
                  title: context.l10n.careMeasureTaskTitle(vitalKindLabel(_kind, context.l10n).toLowerCase(), widget.personName),
                  assignee: 'Chưa giao', // l10n-ignore: saved value
                  dueDate: formatDdMmYyyy(hubNow()),
                  dueTime: hhmm,
                  recurrence: 'Hằng ngày', // l10n-ignore: saved value
                  remindBefore: 0,
                  category: 'Việc nhà', // l10n-ignore: saved value
                  spaceOwner: AppSpace.family,
                ));
                showHubSnackBar(context, context.l10n.careDailyReminderAdded(hhmm));
              },
            ),
        ],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.add_rounded),
              label: Text(context.l10n.careAddVital),
              onPressed: () => showVitalForm(context, personId: widget.personId, personName: widget.personName),
            )
          : null,
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.fabSafe),
        children: [
          HubSegmentedBar<String>(
            value: _kind,
            items: [
              for (final k in vitalKinds) (value: k, label: vitalKindLabel(k, context.l10n), icon: null),
            ],
            onChanged: (v) => setState(() => _kind = v),
          ),
          HubGap.sm,
          if (list.length >= 2)
            SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
              child: SizedBox(
                height: 140,
                child: CustomPaint(
                  painter: _VitalChartPainter(
                    readings: list.reversed.take(14).toList(),
                    line: AppTheme.primaryEmerald,
                    line2: AppTheme.accentSky,
                    grid: AppTheme.divider(context),
                  ),
                ),
              ),
            ),
          HubGap.sm,
          if (list.isEmpty)
            Text(context.l10n.careNoReadings(vitalKindLabel(_kind, context.l10n).toLowerCase()), style: HubText.bodySmall(context))
          else
            HubPaged<VitalReading>(
              items: list,
              resetKey: _kind,
              builder: (context, visible) => HubListGroup(children: [
              for (final r in visible)
                Builder(builder: (_) {
                  final w = state.warningFor(r);
                  return HubListRow(
                    icon: w == null ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded,
                    iconColor: w == null ? HubColors.success(context).fg : HubColors.danger(context).fg,
                    title: r.display,
                    subtitle: '${formatDdMmYyyy(r.at)} ${formatHhMm(r.at.hour, r.at.minute)}'
                        '${r.note.isEmpty ? '' : ' · ${r.note}'}',
                    meta: w,
                    onTap: () => showHubDetailSheet(
                      context,
                      icon: Icons.monitor_heart_outlined,
                      accent: AppTheme.loveRose,
                      title: r.display,
                      subtitle: '${vitalKindLabel(r.kind, context.l10n)} · ${widget.personName}',
                      tags: [if (w != null) w],
                      lines: [HubDetailLine(Icons.event_outlined, context.l10n.careMeasuredAt, formatDdMmYyyy(r.at))],
                      note: r.note.isEmpty ? null : r.note,
                      deleteLabel: context.l10n.careDeleteReading,
                      onDelete: canEdit
                          ? () => deleteWithUndo(context,
                              state: state, message: context.l10n.careReadingDeleted, delete: () => state.removeVital(r.id))
                          : null,
                    ),
                    swipeId: 'vital-${r.id}',
                    swipeLeft: canEdit
                        ? hubSwipeDelete(
                            context,
                            state: state,
                            message: context.l10n.careReadingDeleted,
                            delete: () => state.removeVital(r.id),
                          )
                        : null,
                  );
                }),
              ]),
            ),
        ],
      ),
    );
  }
}

class _VitalChartPainter extends CustomPainter {
  final List<VitalReading> readings;
  final Color line;
  final Color line2;
  final Color grid;
  _VitalChartPainter({required this.readings, required this.line, required this.line2, required this.grid});

  @override
  void paint(Canvas canvas, Size size) {
    if (readings.length < 2) return;
    final values = [
      for (final r in readings) r.value,
      for (final r in readings) if (r.value2 != null) r.value2!,
    ];
    var lo = values.reduce((a, b) => a < b ? a : b);
    var hi = values.reduce((a, b) => a > b ? a : b);
    if (hi - lo < 1) {
      hi += 1;
      lo -= 1;
    }
    final pad = (hi - lo) * 0.15;
    lo -= pad;
    hi += pad;
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    Offset at(int i, double v) => Offset(
          size.width * i / (readings.length - 1),
          size.height * (1 - (v - lo) / (hi - lo)),
        );
    void draw(double Function(VitalReading) pick, Color c, {bool Function(VitalReading)? has}) {
      final p = Paint()
        ..color = c
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke;
      final path = Path();
      var started = false;
      for (var i = 0; i < readings.length; i++) {
        if (has != null && !has(readings[i])) continue;
        final o = at(i, pick(readings[i]));
        started ? path.lineTo(o.dx, o.dy) : path.moveTo(o.dx, o.dy);
        started = true;
        canvas.drawCircle(o, 3.5, Paint()..color = c);
      }
      canvas.drawPath(path, p);
    }

    draw((r) => r.value, line);
    if (readings.any((r) => r.value2 != null)) {
      draw((r) => r.value2 ?? 0, line2, has: (r) => r.value2 != null);
    }
  }

  @override
  bool shouldRepaint(covariant _VitalChartPainter old) => old.readings != readings;
}

class MedicalVisitsScreen extends StatelessWidget {
  const MedicalVisitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final visits = state.medicalVisits;
    final canEdit = state.canEditHealth(AppSpace.family);
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: Text(context.l10n.careVisitsTitle)),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.add_rounded),
              label: Text(context.l10n.careAddVisit),
              onPressed: () => showMedicalVisitForm(context),
            )
          : null,
      body: visits.isEmpty
          ? HubEmptyState(
              icon: Icons.local_hospital_outlined,
              title: context.l10n.careNoVisitsTitle,
              subtitle: context.l10n.careNoVisitsHint,
            )
          : ListView(
              physics: AppTheme.scrollPhysics,
              padding: hubPagePadding(context, top: 8, bottom: HubSpacing.fabSafe),
              children: [
                HubPaged<MedicalVisit>(
                  items: visits,
                  builder: (context, visible) => HubListGroup(children: [
                    for (final v in visible) MedicalVisitRow(visit: v),
                  ]),
                ),
              ],
            ),
    );
  }

}

class MedicalVisitRow extends StatelessWidget {
  final MedicalVisit visit;
  const MedicalVisitRow({super.key, required this.visit});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final v = visit;
    return HubListRow(
      icon: Icons.local_hospital_outlined,
      iconColor: AppTheme.loveRose,
      title: '${v.personName} · ${v.date}',
      subtitle: [if (v.diagnosis.isNotEmpty) v.diagnosis, if (v.place.isNotEmpty) v.place].join(' · '),
      meta: [
        if (v.prescriptionPhoto != null) context.l10n.careHasPrescriptionPhoto,
        if (v.nextVisit.isNotEmpty) context.l10n.careRevisitOn(v.nextVisit),
      ].join(' · '),
      onTap: () => showMedicalVisitDetail(context, state, v),
      swipeId: 'visit-${v.id}',
      swipeLeft: state.canEditHealth(AppSpace.family)
          ? hubSwipeDelete(
              context,
              state: state,
              message: context.l10n.careVisitDeleted,
              delete: () => state.removeMedicalVisit(v.id),
            )
          : null,
    );
  }
}

void showMedicalVisitDetail(BuildContext context, FamilyHubState state, MedicalVisit v) {
  showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: 520,
    sheetMaxWidth: HubBreakpoints.maxFormWidth,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => AnimatedBuilder(
      animation: state,
      builder: (liveCtx, _) {
        final current =
            state.medicalVisits.where((x) => x.id == v.id).firstOrNull;
        if (current == null) return const SizedBox.shrink();
        final l10n = liveCtx.l10n;
        final canEdit = state.canEditHealth(AppSpace.family);
        final canTask = canEdit && state.canAddTaskIn(AppSpace.family);
        final hasNext = parseDdMmYyyy(current.nextVisit) != null;
        return HubDetailSheetContent(
          icon: Icons.local_hospital_outlined,
          accent: AppTheme.loveRose,
          title: current.diagnosis.isEmpty
              ? l10n.careVisitOn(current.date)
              : current.diagnosis,
          subtitle: current.personName,
          lines: [
            HubDetailLine(Icons.event_outlined, l10n.careVisitDate, current.date),
            if (current.place.isNotEmpty)
              HubDetailLine(Icons.place_outlined, l10n.carePlace, current.place),
            if (current.nextVisit.isNotEmpty)
              HubDetailLine(Icons.event_repeat_rounded, l10n.careRevisit, current.nextVisit),
            if (current.cost > 0)
              HubDetailLine(Icons.payments_outlined, l10n.careVisitCost, formatVnd(current.cost)),
            if (current.prescriptionPhoto != null)
              HubDetailLine(
                Icons.receipt_long_outlined,
                l10n.carePrescription,
                l10n.commonViewPhoto,
                onTap: () => _showPhoto(context, current.prescriptionPhoto!),
              ),
          ],
          note: current.note.isEmpty ? null : current.note,
          primaryLabel: canEdit ? l10n.careAddMedsFromVisit : null,
          primaryIcon: Icons.medication_outlined,
          onPrimary: canEdit
              ? () => showMedicineEditor(
                    context,
                    state,
                    memberIds: current.personId.isEmpty ? const [] : [current.personId],
                    memberName: current.personName,
                    note: l10n.careNoteFromVisit(current.date),
                  )
              : null,
          secondaryLabel: canTask && hasNext ? l10n.careCreateRevisitTask : null,
          secondaryIcon: Icons.add_task_rounded,
          onSecondary: canTask && hasNext
              ? () {
                  final created = state.addRevisitTask(current);
                  if (created != null) {
                    showHubSnackBar(
                      context,
                      context.l10n.careRevisitTaskCreated(current.nextVisit),
                    );
                  }
                }
              : null,
          onEdit: canEdit
              ? () => showMedicalVisitForm(context, existing: current)
              : null,
          deleteLabel: l10n.careDeleteVisit,
          onDelete: canEdit
              ? () => deleteWithUndo(
                    context,
                    state: state,
                    message: l10n.careVisitDeleted,
                    delete: () => state.removeMedicalVisit(current.id),
                  )
              : null,
        );
      },
    ),
  );
}

Future<void> showMedicalVisitForm(
  BuildContext context, {
  MedicalVisit? existing,
  String? personId,
  String? personName,
}) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditHealth(AppSpace.family)) return Future.value();
  final visitId = existing?.id ?? 'mv_${hubNow().microsecondsSinceEpoch}';
  var ids = existing != null
      ? (existing.personId.isEmpty ? <String>[] : [existing.personId])
      : (personId == null || personId.isEmpty ? <String>[] : [personId]);
  var name = existing?.personName ?? personName ?? '';
  var date = existing?.date ?? formatDdMmYyyy(hubNow());
  var next = existing?.nextVisit ?? '';
  final costCtrl = TextEditingController(text: existing == null || existing.cost == 0 ? '' : '${existing.cost}');
  final canFinance = state.canEditFinance(AppSpace.family);
  var toFinance = canFinance;
  String? photo = existing?.prescriptionPhoto;
  final placeCtrl = TextEditingController(text: existing?.place ?? '');
  final diagCtrl = TextEditingController(text: existing?.diagnosis ?? '');
  final noteCtrl = TextEditingController(text: existing?.note ?? '');
  return openFullScreenForm(
    context: context,
    title: existing == null ? context.l10n.careAddVisit : context.l10n.careEditVisit,
    onSave: (pageCtx, _) {
      if (ids.isEmpty || parseDdMmYyyy(date) == null) {
        showHubSnackBar(pageCtx, pageCtx.l10n.careVisitMissing);
        return false;
      }
      state.saveMedicalVisit(MedicalVisit(
        id: visitId,
        personId: ids.first,
        personName: name,
        date: date,
        place: placeCtrl.text.trim(),
        diagnosis: diagCtrl.text.trim(),
        note: noteCtrl.text.trim(),
        prescriptionPhoto: photo,
        nextVisit: next,
        cost: parseMoney(costCtrl.text),
      ), toFinance: canFinance && toFinance);
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.careVisitSection,
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.family,
            label: ctx.l10n.careWhoVisited,
            includeClanRelatives: false,
            selectedIds: ids,
            fallbackSelectedText: name,
            onSelected: (picked) => setForm(() {
              ids = picked.map((c) => c.id).toList();
              name = picked.isEmpty ? '' : picked.first.name;
            }),
          ),
          HubGap.sm,
          HubDatePickerField(label: ctx.l10n.careVisitDate, value: date, onChanged: (v) => setForm(() => date = v)),
          HubGap.sm,
          TextField(
            controller: placeCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.l10n.carePlace),
          ),
          HubGap.sm,
          TextField(
            controller: diagCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.l10n.careDiagnosis),
          ),
          HubGap.sm,
          TextField(
            controller: noteCtrl,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.l10n.careDoctorNotes),
          ),
          HubGap.sm,
          HubDatePickerField(
            label: ctx.l10n.careRevisitDate,
            placeholder: ctx.l10n.careNoRevisit,
            value: next,
            allowClear: true,
            onChanged: (v) => setForm(() => next = v),
          ),
          if (next.isNotEmpty) ...[
            HubGap.xxs,
            Text(ctx.l10n.careRevisitHint, style: HubText.caption(ctx)),
          ],
          HubGap.sm,
          TextField(
            controller: costCtrl,
            keyboardType: TextInputType.number,
            onChanged: (_) => setForm(() {}),
            decoration: InputDecoration(labelText: ctx.l10n.careCostLabel, suffixText: vndSign),
          ),
          if (canFinance &&
              parseMoney(costCtrl.text) > 0 &&
              (existing == null || existing.cost != parseMoney(costCtrl.text)))
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(ctx.l10n.careLogToMoney),
              value: toFinance,
              onChanged: (v) => setForm(() => toFinance = v),
            ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: ctx.l10n.carePrescriptionPhoto,
        children: [
          if (photo != null) ...[
            HubRemoteImage(
              pathOrRef: photo,
              height: 160,
              fit: BoxFit.cover,
              borderRadius: HubRadius.mdAll,
            ),
            TextButton(
              onPressed: () => setForm(() => photo = null),
              child: hubButtonLabel(ctx.l10n.commonRemovePhoto),
            ),
            HubGap.xs,
          ],
          _photoButtons(ctx, state, visitId, (p) => setForm(() => photo = p)),
        ],
      ),
    ],
  );
}

// =========================================================================
// MEALS (DEC-013)
// =========================================================================

Future<void> showDietTagsForm(BuildContext context, {String? personId}) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditHealth(AppSpace.family)) return Future.value();
  var ids = personId == null ? <String>[] : [personId];
  var tags = [...(personId == null ? const <String>[] : state.dietTags[personId] ?? const <String>[])];
  final addCtrl = TextEditingController();
  const suggestions = ['Ăn nhạt', 'Kiêng mỡ', 'Kiêng đường', 'Ăn chay', 'Dị ứng tôm', 'Dị ứng sữa', 'Dị ứng lạc']; // l10n-ignore: saved tags matched against dish names
  return openFullScreenForm(
    context: context,
    title: context.l10n.commonDietTitle,
    onSave: (pageCtx, _) {
      if (ids.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.carePickPerson);
        return false;
      }
      state.setDietTags(ids.first, tags);
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.careDietPerson,
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.family,
            label: ctx.l10n.careWhose,
            includeClanRelatives: false,
            selectedIds: ids,
            onSelected: (picked) => setForm(() {
              ids = picked.map((c) => c.id).toList();
              tags = [...(ids.isEmpty ? const <String>[] : state.dietTags[ids.first] ?? const <String>[])];
            }),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: ctx.l10n.careDietTags,
        children: [
          Wrap(
            spacing: HubSpacing.xs,
            runSpacing: HubSpacing.xs,
            children: [
              for (final t in {...suggestions, ...tags})
                FilterChip(
                  label: Text(t),
                  selected: tags.contains(t),
                  onSelected: (on) => setForm(() => on ? tags.add(t) : tags.remove(t)),
                ),
            ],
          ),
          HubGap.sm,
          TextField(
            controller: addCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: ctx.l10n.careAddTagLabel,
              suffixIcon: IconButton(
                tooltip: ctx.l10n.commonAdd,
                icon: const Icon(Icons.add_rounded),
                onPressed: () => setForm(() {
                  final t = addCtrl.text.trim();
                  if (t.isNotEmpty && !tags.contains(t)) tags.add(t);
                  addCtrl.clear();
                }),
              ),
            ),
          ),
          HubGap.xs,
          Text(ctx.l10n.careDietHint,
              style: HubText.caption(ctx)),
        ],
      ),
    ],
  );
}

// =========================================================================
// PAPERS EXPIRING (DEC-014)
// =========================================================================

class ExpiringDocsSection extends StatelessWidget {
  const ExpiringDocsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final list = state.expiringDocs();
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: HubSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: context.l10n.careExpiringDocs(list.length)),
          HubGap.xs,
          HubListGroup(children: [
            for (final e in list)
              Builder(builder: (_) {
                final role = e.daysLeft <= 30 ? HubColors.danger(context) : HubColors.warning(context);
                return HubListRow(
                  icon: Icons.event_busy_outlined,
                  iconColor: role.fg,
                  title: e.doc.title,
                  subtitle: '${e.doc.type} · ${context.l10n.careExpiresOn(e.doc.expiryDate)}',
                  meta: e.daysLeft < 0 ? context.l10n.careExpiredDaysAgo(-e.daysLeft) : context.l10n.commonDaysLeft(e.daysLeft),
                );
              }),
          ]),
          HubGap.xxs,
          Text(context.l10n.careExpiryHint, style: HubText.caption(context)),
        ],
      ),
    );
  }
}

// =========================================================================
// VEHICLE SERVICE BY KM (DEC-014)
// =========================================================================
