import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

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

// Đợt 2 nấc 2c: Sổ khám bệnh, tồn thuốc, chỉ số ông bà (DEC-013);
// kiêng ăn & đi chợ từ thực đơn, lịch học thêm; hạn giấy tờ, bảo dưỡng
// theo km, gia dụng & thợ (DEC-014); Sổ Vàng Khuyến Học (DEC-016).

String _day(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

int _digits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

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
            label: const Text('Chụp'),
            onPressed: () =>
                _pickPhoto(context, state, visitId, onPicked, ImageSource.camera),
          ),
        ),
        HubGap.xs,
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Chọn ảnh'),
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
          fallback: const Padding(
            padding: EdgeInsets.all(HubSpacing.lg),
            child: Text('Không mở được ảnh.'),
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
          title: 'Chỉ số sức khoẻ',
          actionLabel: canEdit ? '+ Ghi chỉ số' : null,
          onAction: canEdit ? () => showVitalForm(context) : null,
        ),
        HubGap.xs,
        if (people.isEmpty)
          Text('Chưa ghi chỉ số nào. Ghi huyết áp, đường huyết, cân nặng để cả nhà cùng theo dõi.',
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
            title: 'Sổ khám bệnh',
            subtitle: visits.isEmpty
                ? 'Ghi lần khám, chẩn đoán, ảnh đơn thuốc, hẹn tái khám'
                : 'Gần nhất: ${visits.first.personName} · ${visits.first.date}',
            meta: '${visits.length} lần khám',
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
    for (final k in vitalKindLabels.keys) {
      final list = state.vitalsFor(personId, kind: k);
      if (list.isEmpty) continue;
      parts.add('${vitalKindLabels[k]} ${list.first.display}');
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
    title: 'Đếm thuốc',
    onSave: (pageCtx, _) {
      final pills = _digits(pillsCtrl.text);
      final per = _num(perCtrl.text) ?? 0;
      if (pills <= 0 || per <= 0) {
        showHubSnackBar(pageCtx, 'Nhập số viên còn và số viên mỗi ngày.');
        return false;
      }
      state.setMedicineStock(d.alarmId, pills, per);
      return true;
    },
    builder: (ctx, setForm) {
      final pills = _digits(pillsCtrl.text);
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
              decoration: const InputDecoration(labelText: 'Số viên còn trong nhà', suffixText: 'viên'),
            ),
            HubGap.sm,
            TextField(
              controller: perCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setForm(() {}),
              decoration: const InputDecoration(
                labelText: 'Mỗi ngày uống',
                suffixText: 'viên',
                helperText: 'Tính sẵn theo giờ uống. Đánh dấu "Đã uống" thì số viên tự trừ.',
              ),
            ),
            if (pills > 0 && per > 0) ...[
              HubGap.sm,
              Text(
                  (pills / per).floor() <= medicineLowDays
                      ? 'Chỉ còn đủ ${(pills / per).floor()} ngày, nên mua thêm.'
                      : 'Đủ dùng ${(pills / per).floor()} ngày. Còn $medicineLowDays ngày thì app nhắc mua thêm.',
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
  var ids = personId == null ? <String>[] : [personId];
  var name = personName ?? '';
  var kind = 'bp';
  final v1 = TextEditingController();
  final v2 = TextEditingController();
  final noteCtrl = TextEditingController();
  return openFullScreenForm(
    context: context,
    title: 'Ghi chỉ số',
    onSave: (pageCtx, _) {
      final a = _num(v1.text);
      final b = _num(v2.text);
      if (ids.isEmpty || a == null || (kind == 'bp' && b == null)) {
        showHubSnackBar(pageCtx, 'Chọn người và nhập chỉ số.');
        return false;
      }
      final r = state.addVital(
          personId: ids.first, personName: name, kind: kind, value: a, value2: kind == 'bp' ? b : null, note: noteCtrl.text);
      final w = state.warningFor(r);
      showHubSnackBar(pageCtx,
          w == null ? 'Đã ghi ${r.display}.' : '$w. Đã báo cả nhà trong nhóm gia đình.',
          icon: w == null ? Icons.check_rounded : Icons.warning_amber_rounded);
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Chỉ số',
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.family,
            label: 'Của ai',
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
            label: 'Loại',
            value: kind,
            options: [
              for (final e in vitalKindLabels.entries) HubSelectOption(value: e.key, label: e.value),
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
                    decoration: const InputDecoration(labelText: 'Tâm thu (số trên)'),
                  ),
                ),
                HubGap.xs,
                Expanded(
                  child: TextField(
                    controller: v2,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Tâm trương (số dưới)'),
                  ),
                ),
              ],
            )
          else
            TextField(
              controller: v1,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: vitalKindLabels[kind],
                suffixText: vitalUnits[kind],
              ),
            ),
          HubGap.sm,
          TextField(
            controller: noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Ghi chú (sau ăn, mệt…)'),
          ),
          HubGap.xs,
          Text(
            'Ngưỡng báo: huyết áp từ 140/90 hoặc dưới 90/60; đường huyết từ 7,0 hoặc dưới 3,9 mmol/L; cân nặng đổi từ 3 kg.',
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
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        title: Text(widget.personName),
        actions: [
          IconButton(
            tooltip: 'Nhắc đo hằng ngày',
            icon: const Icon(Icons.alarm_add_rounded),
            onPressed: () async {
              final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 7, minute: 0));
              if (t == null || !context.mounted) return;
              final hhmm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
              state.addTask(HouseholdTask(
                id: 'task_vital_${hubNow().millisecondsSinceEpoch}',
                title: 'Đo ${vitalKindLabels[_kind]!.toLowerCase()} cho ${widget.personName}',
                assignee: 'Chưa giao',
                dueDate: _day(hubNow()),
                dueTime: hhmm,
                recurrence: 'Hằng ngày',
                remindBefore: 0,
                category: 'Việc nhà',
                spaceOwner: AppSpace.family,
              ));
              showHubSnackBar(context, 'Đã thêm việc đo lúc $hhmm hằng ngày, có chuông nhắc.');
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Ghi chỉ số'),
        onPressed: () => showVitalForm(context, personId: widget.personId, personName: widget.personName),
      ),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.fabSafe),
        children: [
          HubSegmentedBar<String>(
            value: _kind,
            items: [
              for (final e in vitalKindLabels.entries) (value: e.key, label: e.value, icon: null),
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
            Text('Chưa có số đo ${vitalKindLabels[_kind]!.toLowerCase()}.', style: HubText.bodySmall(context))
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
                    subtitle: '${_day(r.at)} ${r.at.hour.toString().padLeft(2, '0')}:${r.at.minute.toString().padLeft(2, '0')}'
                        '${r.note.isEmpty ? '' : ' · ${r.note}'}',
                    meta: w,
                    onTap: () => showHubDetailSheet(
                      context,
                      icon: Icons.monitor_heart_outlined,
                      accent: AppTheme.loveRose,
                      title: r.display,
                      subtitle: '${vitalKindLabels[r.kind]} · ${widget.personName}',
                      tags: [if (w != null) w],
                      lines: [HubDetailLine(Icons.event_outlined, 'Lúc đo', _day(r.at))],
                      note: r.note.isEmpty ? null : r.note,
                      deleteLabel: 'Xoá số đo',
                      onDelete: () => deleteWithUndo(context,
                          state: state, message: 'Đã xoá số đo.', delete: () => state.removeVital(r.id)),
                    ),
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
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: const Text('Sổ khám bệnh')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Ghi lần khám'),
        onPressed: () => showMedicalVisitForm(context),
      ),
      body: visits.isEmpty
          ? const HubEmptyState(
              icon: Icons.local_hospital_outlined,
              title: 'Chưa có lần khám nào',
              subtitle: 'Ghi lại để lần sau đi khám có đủ thông tin cho bác sĩ.',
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
        if (v.prescriptionPhoto != null) 'có ảnh đơn thuốc',
        if (v.nextVisit.isNotEmpty) 'tái khám ${v.nextVisit}',
      ].join(' · '),
      onTap: () => showMedicalVisitDetail(context, state, v),
    );
  }
}

void showMedicalVisitDetail(BuildContext context, FamilyHubState state, MedicalVisit v) {
  final canEdit = state.canEditHealth(AppSpace.family);
  final hasNext = FamilyHubState.parseDdMmYyyy(v.nextVisit) != null;
  showHubDetailSheet(
    context,
    icon: Icons.local_hospital_outlined,
    accent: AppTheme.loveRose,
    title: v.diagnosis.isEmpty ? 'Lần khám ${v.date}' : v.diagnosis,
    subtitle: v.personName,
    lines: [
      HubDetailLine(Icons.event_outlined, 'Ngày khám', v.date),
      if (v.place.isNotEmpty) HubDetailLine(Icons.place_outlined, 'Nơi khám', v.place),
      if (v.nextVisit.isNotEmpty) HubDetailLine(Icons.event_repeat_rounded, 'Tái khám', v.nextVisit),
      if (v.cost > 0) HubDetailLine(Icons.payments_outlined, 'Tiền khám', '${formatVndDigits(v.cost)} đ'),
      if (v.prescriptionPhoto != null)
        HubDetailLine(Icons.receipt_long_outlined, 'Đơn thuốc', 'Xem ảnh',
            onTap: () => _showPhoto(context, v.prescriptionPhoto!)),
    ],
    note: v.note.isEmpty ? null : v.note,
    primaryLabel: canEdit ? 'Thêm thuốc theo đơn này' : null,
    primaryIcon: Icons.medication_outlined,
    onPrimary: canEdit
        ? () => showMedicineEditor(
              context,
              state,
              memberIds: v.personId.isEmpty ? const [] : [v.personId],
              memberName: v.personName,
              note: 'Theo đơn khám ${v.date}',
            )
        : null,
    secondaryLabel: canEdit && hasNext ? 'Tạo việc đưa đi tái khám' : null,
    secondaryIcon: Icons.add_task_rounded,
    onSecondary: canEdit && hasNext
        ? () {
            state.addRevisitTask(v);
            showHubSnackBar(context, 'Đã tạo việc ngày ${v.nextVisit}. Giao người đưa đi trong mục Việc.');
          }
        : null,
    onEdit: canEdit ? () => showMedicalVisitForm(context, existing: v) : null,
    deleteLabel: 'Xoá lần khám',
    onDelete: canEdit
        ? () => deleteWithUndo(context,
            state: state, message: 'Đã xoá lần khám.', delete: () => state.removeMedicalVisit(v.id))
        : null,
  );
}

Future<void> showMedicalVisitForm(BuildContext context, {MedicalVisit? existing}) {
  final state = FamilyHubScope.of(context);
  final visitId = existing?.id ?? 'mv_${hubNow().microsecondsSinceEpoch}';
  var ids = existing == null || existing.personId.isEmpty ? <String>[] : [existing.personId];
  var name = existing?.personName ?? '';
  var date = existing?.date ?? _day(hubNow());
  var next = existing?.nextVisit ?? '';
  final costCtrl = TextEditingController(text: existing == null || existing.cost == 0 ? '' : '${existing.cost}');
  var toFinance = true;
  String? photo = existing?.prescriptionPhoto;
  final placeCtrl = TextEditingController(text: existing?.place ?? '');
  final diagCtrl = TextEditingController(text: existing?.diagnosis ?? '');
  final noteCtrl = TextEditingController(text: existing?.note ?? '');
  return openFullScreenForm(
    context: context,
    title: existing == null ? 'Ghi lần khám' : 'Sửa lần khám',
    onSave: (pageCtx, _) {
      if (ids.isEmpty || FamilyHubState.parseDdMmYyyy(date) == null) {
        showHubSnackBar(pageCtx, 'Chọn người đi khám và ngày khám.');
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
        cost: _digits(costCtrl.text),
      ), toFinance: toFinance);
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Lần khám',
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.family,
            label: 'Ai đi khám',
            includeClanRelatives: false,
            selectedIds: ids,
            fallbackSelectedText: name,
            onSelected: (picked) => setForm(() {
              ids = picked.map((c) => c.id).toList();
              name = picked.isEmpty ? '' : picked.first.name;
            }),
          ),
          HubGap.sm,
          HubDatePickerField(label: 'Ngày khám', value: date, onChanged: (v) => setForm(() => date = v)),
          HubGap.sm,
          TextField(
            controller: placeCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nơi khám'),
          ),
          HubGap.sm,
          TextField(
            controller: diagCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Chẩn đoán'),
          ),
          HubGap.sm,
          TextField(
            controller: noteCtrl,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Bác sĩ dặn'),
          ),
          HubGap.sm,
          HubDatePickerField(
            label: 'Hẹn tái khám',
            placeholder: 'Không hẹn',
            value: next,
            allowClear: true,
            onChanged: (v) => setForm(() => next = v),
          ),
          if (next.isNotEmpty) ...[
            HubGap.xxs,
            Text('App nhắc trước 3 ngày, có trên Lịch.', style: HubText.caption(ctx)),
          ],
          HubGap.sm,
          TextField(
            controller: costCtrl,
            keyboardType: TextInputType.number,
            onChanged: (_) => setForm(() {}),
            decoration: const InputDecoration(labelText: 'Tiền khám, thuốc (nếu có)', suffixText: 'đ'),
          ),
          if (_digits(costCtrl.text) > 0 && (existing == null || existing.cost != _digits(costCtrl.text)))
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ghi vào Thu chi (Y tế)'),
              value: toFinance,
              onChanged: (v) => setForm(() => toFinance = v),
            ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Ảnh đơn thuốc',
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
              child: hubButtonLabel('Bỏ ảnh'),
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
  var ids = personId == null ? <String>[] : [personId];
  var tags = [...(personId == null ? const <String>[] : state.dietTags[personId] ?? const <String>[])];
  final addCtrl = TextEditingController();
  const suggestions = ['Ăn nhạt', 'Kiêng mỡ', 'Kiêng đường', 'Ăn chay', 'Dị ứng tôm', 'Dị ứng sữa', 'Dị ứng lạc'];
  return openFullScreenForm(
    context: context,
    title: 'Kiêng ăn & dị ứng',
    onSave: (pageCtx, _) {
      if (ids.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn người.');
        return false;
      }
      state.setDietTags(ids.first, tags);
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Người',
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.family,
            label: 'Của ai',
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
        title: 'Thẻ',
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
              labelText: 'Thêm thẻ khác ("Dị ứng …", "Kiêng …")',
              suffixIcon: IconButton(
                tooltip: 'Thêm',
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
          Text('Thẻ "Dị ứng tôm" hay "Kiêng mỡ" sẽ báo khi món trong thực đơn có chữ đó.',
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
          SectionHeader(title: 'Giấy tờ sắp hết hạn (${list.length})'),
          HubGap.xs,
          HubListGroup(children: [
            for (final e in list)
              Builder(builder: (_) {
                final role = e.daysLeft <= 30 ? HubColors.danger(context) : HubColors.warning(context);
                return HubListRow(
                  icon: Icons.event_busy_outlined,
                  iconColor: role.fg,
                  title: e.doc.title,
                  subtitle: '${e.doc.type} · hạn ${e.doc.expiryDate}',
                  meta: e.daysLeft < 0 ? 'Đã hết hạn ${-e.daysLeft} ngày' : 'Còn ${e.daysLeft} ngày',
                );
              }),
          ]),
          HubGap.xxs,
          Text('Nhắc trước 90 và 30 ngày, có trên Lịch.', style: HubText.caption(context)),
        ],
      ),
    );
  }
}

// =========================================================================
// VEHICLE SERVICE BY KM (DEC-014)
// =========================================================================
