import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';

// Đợt 2 nấc 2c: Sổ khám bệnh, tồn thuốc, chỉ số ông bà (DEC-013);
// kiêng ăn & đi chợ từ thực đơn, lịch học thêm; hạn giấy tờ, bảo dưỡng
// theo km, gia dụng & thợ (DEC-014); Sổ Vàng Khuyến Học (DEC-016).

String _day(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

int _digits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

double? _num(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

Future<void> _pickPhoto(void Function(String) onPicked, ImageSource src) async {
  try {
    final x = await ImagePicker().pickImage(source: src, imageQuality: 80);
    if (x != null) onPicked(x.path);
  } catch (_) {}
}

Widget _photoButtons(void Function(String) onPicked) => Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Chụp'),
            onPressed: () => _pickPhoto(onPicked, ImageSource.camera),
          ),
        ),
        HubGap.xs,
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Chọn ảnh'),
            onPressed: () => _pickPhoto(onPicked, ImageSource.gallery),
          ),
        ),
      ],
    );

void _showPhoto(BuildContext context, String path) => showDialog<void>(
      context: context,
      builder: (_) => Dialog(child: Image.file(File(path))),
    );

Widget _datePickButton(BuildContext ctx, String label, DateTime? value,
        ValueChanged<DateTime> onPicked,
        {DateTime? first, DateTime? last}) =>
    OutlinedButton.icon(
      icon: const Icon(Icons.event_outlined),
      label: Text(value == null ? label : '$label: ${_day(value)}'),
      onPressed: () async {
        final now = DateTime.now();
        final d = await showDatePicker(
          context: ctx,
          firstDate: first ?? DateTime(now.year - 30),
          lastDate: last ?? DateTime(now.year + 30),
          initialDate: value ?? now,
        );
        if (d != null) onPicked(d);
      },
    );

// =========================================================================
// HEALTH (DEC-013)
// =========================================================================

/// Top of "Y tế & thuốc": pills running out, grandparents' readings,
/// the visit book.
class HealthExtrasSection extends StatelessWidget {
  const HealthExtrasSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final now = DateTime.now();
    final doses = state.medicinesForSpace();
    final people = state.vitalPeople;
    final visits = state.medicalVisits;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Chỉ số sức khoẻ',
          actionLabel: '+ Ghi chỉ số',
          onAction: () => showVitalForm(context),
        ),
        HubGap.xs,
        if (people.isEmpty)
          Text('Chưa ghi chỉ số nào. Ghi huyết áp, đường huyết, cân nặng của ông bà để cả nhà cùng theo dõi.',
              style: HubText.bodySmall(context))
        else
          HubListGroup(children: [
            for (final p in people) _VitalPersonRow(personId: p.personId, personName: p.personName),
          ]),
        HubGap.md,
        const SectionHeader(title: 'Thuốc còn lại'),
        HubGap.xs,
        if (doses.isEmpty)
          Text('Chưa có lịch uống thuốc.', style: HubText.bodySmall(context))
        else
          HubListGroup(children: [
            for (final d in doses)
              Builder(builder: (_) {
                final st = state.medicineStockFor(d.alarmId);
                final left = st?.daysLeft(now);
                final low = left != null && left <= medicineLowDays;
                final role = low ? HubColors.danger(context) : HubColors.success(context);
                return HubListRow(
                  icon: Icons.medication_outlined,
                  iconColor: st == null ? AppTheme.muted(context) : role.fg,
                  title: d.title,
                  subtitle: d.memberName,
                  meta: st == null
                      ? 'Chưa đếm thuốc'
                      : '${st.pillsNow(now)} viên · còn $left ngày${low ? ' · cần mua thêm' : ''}',
                  trailing: TextButton(
                    onPressed: () => showMedicineStockForm(context, d),
                    child: Text(st == null ? 'Đếm' : 'Đếm lại'),
                  ),
                );
              }),
          ]),
        HubGap.md,
        HubListGroup(children: [
          HubListRow(
            icon: Icons.local_hospital_outlined,
            iconColor: AppTheme.loveRose,
            title: 'Sổ khám bệnh',
            subtitle: visits.isEmpty
                ? 'Ghi lần khám, chẩn đoán và ảnh đơn thuốc'
                : 'Gần nhất: ${visits.first.personName} · ${visits.first.date}',
            meta: '${visits.length} lần khám',
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
                HubPageRoute<void>(builder: (_) => const MedicalVisitsScreen())),
          ),
        ]),
        HubGap.md,
      ],
    );
  }
}

class _VitalPersonRow extends StatelessWidget {
  final String personId;
  final String personName;
  const _VitalPersonRow({required this.personId, required this.personName});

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
  final pillsCtrl = TextEditingController(text: st == null ? '' : '${st.pillsNow(DateTime.now())}');
  final perCtrl = TextEditingController(
      text: st == null ? '' : (st.perDay == st.perDay.roundToDouble() ? '${st.perDay.toInt()}' : '${st.perDay}'));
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
              decoration: const InputDecoration(labelText: 'Mỗi ngày uống', suffixText: 'viên'),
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
      appBar: AppBar(title: Text(widget.personName)),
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
            HubListGroup(children: [
              for (final r in list)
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
                HubListGroup(children: [
                  for (final v in visits)
                    HubListRow(
                      icon: Icons.local_hospital_outlined,
                      iconColor: AppTheme.loveRose,
                      title: '${v.personName} · ${v.date}',
                      subtitle: [if (v.diagnosis.isNotEmpty) v.diagnosis, if (v.place.isNotEmpty) v.place].join(' · '),
                      meta: [
                        if (v.prescriptionPhoto != null) 'có ảnh đơn thuốc',
                        if (v.nextVisit.isNotEmpty) 'tái khám ${v.nextVisit}',
                      ].join(' · '),
                      onTap: () => _visitDetail(context, state, v),
                    ),
                ]),
              ],
            ),
    );
  }

  void _visitDetail(BuildContext context, FamilyHubState state, MedicalVisit v) {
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
      ],
      note: v.note.isEmpty ? null : v.note,
      primaryLabel: v.prescriptionPhoto == null ? null : 'Xem ảnh đơn thuốc',
      primaryIcon: Icons.receipt_long_outlined,
      onPrimary: v.prescriptionPhoto == null ? null : () => _showPhoto(context, v.prescriptionPhoto!),
      onEdit: () => showMedicalVisitForm(context, existing: v),
      deleteLabel: 'Xoá lần khám',
      onDelete: () => deleteWithUndo(context,
          state: state, message: 'Đã xoá lần khám.', delete: () => state.removeMedicalVisit(v.id)),
    );
  }
}

Future<void> showMedicalVisitForm(BuildContext context, {MedicalVisit? existing}) {
  final state = FamilyHubScope.of(context);
  var ids = existing == null || existing.personId.isEmpty ? <String>[] : [existing.personId];
  var name = existing?.personName ?? '';
  DateTime? date = existing == null ? DateTime.now() : FamilyHubState.parseDdMmYyyy(existing.date);
  DateTime? next = existing == null ? null : FamilyHubState.parseDdMmYyyy(existing.nextVisit);
  String? photo = existing?.prescriptionPhoto;
  final placeCtrl = TextEditingController(text: existing?.place ?? '');
  final diagCtrl = TextEditingController(text: existing?.diagnosis ?? '');
  final noteCtrl = TextEditingController(text: existing?.note ?? '');
  return openFullScreenForm(
    context: context,
    title: existing == null ? 'Ghi lần khám' : 'Sửa lần khám',
    onSave: (pageCtx, _) {
      if (ids.isEmpty || date == null) {
        showHubSnackBar(pageCtx, 'Chọn người đi khám và ngày khám.');
        return false;
      }
      state.saveMedicalVisit(MedicalVisit(
        id: existing?.id ?? 'mv_${DateTime.now().microsecondsSinceEpoch}',
        personId: ids.first,
        personName: name,
        date: _day(date!),
        place: placeCtrl.text.trim(),
        diagnosis: diagCtrl.text.trim(),
        note: noteCtrl.text.trim(),
        prescriptionPhoto: photo,
        nextVisit: next == null ? '' : _day(next!),
      ));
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
          _datePickButton(ctx, 'Ngày khám', date, (d) => setForm(() => date = d)),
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
          _datePickButton(ctx, 'Hẹn tái khám', next, (d) => setForm(() => next = d)),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Ảnh đơn thuốc',
        children: [
          if (photo != null) ...[
            ClipRRect(
              borderRadius: HubRadius.mdAll,
              child: Image.file(File(photo!), height: 160, fit: BoxFit.cover),
            ),
            HubGap.xs,
          ],
          _photoButtons((p) => setForm(() => photo = p)),
        ],
      ),
    ],
  );
}

// =========================================================================
// MEALS (DEC-013)
// =========================================================================

class MealExtrasSection extends StatelessWidget {
  const MealExtrasSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final tags = state.dietTags;
    final conflicts = <String, List<String>>{
      for (final e in state.weeklyMeals.entries)
        if (state.dietConflicts(e.value).isNotEmpty) e.key: state.dietConflicts(e.value),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Kiêng ăn & dị ứng',
          actionLabel: 'Sửa',
          onAction: () => showDietTagsForm(context),
        ),
        HubGap.xs,
        if (tags.isEmpty)
          Text('Chưa ghi ai kiêng ăn hay dị ứng gì.', style: HubText.bodySmall(context))
        else
          HubListGroup(children: [
            for (final e in tags.entries)
              HubListRow(
                icon: Icons.no_food_outlined,
                iconColor: AppTheme.primaryAmber,
                title: state.spaceMemberNameById(e.key),
                subtitle: e.value.join(' · '),
                onTap: () => showDietTagsForm(context, personId: e.key),
              ),
          ]),
        if (conflicts.isNotEmpty) ...[
          HubGap.sm,
          SoftSurfaceCard(
            role: HubColors.warning(context),
            boxShadow: const [],
            padding: const EdgeInsets.all(HubSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final e in conflicts.entries)
                  Text('${e.key}: ${e.value.join('; ')}',
                      style: HubText.bodySmall(context).copyWith(color: HubColors.warning(context).onTint)),
              ],
            ),
          ),
        ],
        HubGap.sm,
        OutlinedButton.icon(
          icon: const Icon(Icons.add_shopping_cart_rounded),
          label: const Text('Đưa món một ngày sang đi chợ'),
          onPressed: () async {
            final days = state.weeklyMeals.keys.toList();
            final pick = await showHubSelectSheet<String>(
              context: context,
              title: 'Đi chợ cho ngày nào',
              selectedValue: null,
              options: [
                for (final d in days)
                  HubSelectOption(value: d, label: d, subtitle: state.weeklyMeals[d]),
              ],
            );
            if (pick?.value == null || !context.mounted) return;
            final n = state.pushMealToShopping(pick!.value!);
            showHubSnackBar(context,
                n == 0 ? 'Các món đã có trong danh sách đi chợ.' : 'Đã thêm $n món vào danh sách đi chợ.',
                icon: Icons.shopping_cart_outlined);
          },
        ),
        HubGap.md,
      ],
    );
  }
}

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
// EXTRA CLASSES (DEC-013)
// =========================================================================

class ClassScheduleSection extends StatelessWidget {
  const ClassScheduleSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final list = state.classSchedules;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Học thêm & đưa đón',
          actionLabel: '+ Lịch học',
          onAction: () => showClassForm(context),
        ),
        HubGap.xs,
        if (list.isEmpty)
          Text('Chưa có lịch học thêm.', style: HubText.bodySmall(context))
        else
          HubListGroup(children: [
            for (final c in list)
              HubListRow(
                icon: Icons.school_outlined,
                iconColor: AppTheme.accentIndigo,
                title: '${c.subject} · ${c.personName}',
                subtitle: '${c.daysLabel}${c.time.isEmpty ? '' : ' lúc ${c.time}'}${c.place.isEmpty ? '' : ' · ${c.place}'}',
                meta: c.driver.isEmpty ? null : 'Đưa đón: ${c.driver}',
                onTap: () => showHubDetailSheet(
                  context,
                  icon: Icons.school_outlined,
                  accent: AppTheme.accentIndigo,
                  title: c.subject,
                  subtitle: c.personName,
                  lines: [
                    HubDetailLine(Icons.repeat_rounded, 'Lặp', c.daysLabel),
                    if (c.time.isNotEmpty) HubDetailLine(Icons.schedule_rounded, 'Giờ', c.time),
                    if (c.place.isNotEmpty) HubDetailLine(Icons.place_outlined, 'Nơi học', c.place),
                    if (c.driver.isNotEmpty) HubDetailLine(Icons.directions_car_outlined, 'Đưa đón', c.driver),
                  ],
                  onEdit: () => showClassForm(context, existing: c),
                  deleteLabel: 'Xoá lịch học',
                  onDelete: () => deleteWithUndo(context,
                      state: state, message: 'Đã xoá lịch học.', delete: () => state.removeClassSchedule(c.id)),
                ),
              ),
          ]),
        HubGap.md,
      ],
    );
  }
}

Future<void> showClassForm(BuildContext context, {ClassSchedule? existing}) {
  final state = FamilyHubScope.of(context);
  var ids = existing == null || existing.personId.isEmpty ? <String>[] : [existing.personId];
  var name = existing?.personName ?? '';
  final days = <int>{...?existing?.weekdays};
  TimeOfDay? time;
  if (existing != null && existing.time.contains(':')) {
    final p = existing.time.split(':');
    time = TimeOfDay(hour: int.tryParse(p[0]) ?? 0, minute: int.tryParse(p[1]) ?? 0);
  }
  final subjectCtrl = TextEditingController(text: existing?.subject ?? '');
  final placeCtrl = TextEditingController(text: existing?.place ?? '');
  final driverCtrl = TextEditingController(text: existing?.driver ?? '');
  const names = {1: 'T2', 2: 'T3', 3: 'T4', 4: 'T5', 5: 'T6', 6: 'T7', 7: 'CN'};
  return openFullScreenForm(
    context: context,
    title: existing == null ? 'Thêm lịch học' : 'Sửa lịch học',
    onSave: (pageCtx, _) {
      if (ids.isEmpty || subjectCtrl.text.trim().isEmpty || days.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn người học, môn và ít nhất một ngày.');
        return false;
      }
      state.saveClassSchedule(ClassSchedule(
        id: existing?.id ?? 'cls_${DateTime.now().microsecondsSinceEpoch}',
        personId: ids.first,
        personName: name,
        subject: subjectCtrl.text.trim(),
        weekdays: days.toList()..sort(),
        time: time == null
            ? ''
            : '${time!.hour.toString().padLeft(2, '0')}:${time!.minute.toString().padLeft(2, '0')}',
        place: placeCtrl.text.trim(),
        driver: driverCtrl.text.trim(),
      ));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Lịch học',
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.family,
            label: 'Ai đi học',
            includeClanRelatives: false,
            selectedIds: ids,
            fallbackSelectedText: name,
            onSelected: (picked) => setForm(() {
              ids = picked.map((c) => c.id).toList();
              name = picked.isEmpty ? '' : picked.first.name;
            }),
          ),
          HubGap.sm,
          TextField(
            controller: subjectCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Môn học'),
          ),
          HubGap.sm,
          Text('Các ngày trong tuần', style: HubText.caption(ctx)),
          HubGap.xxs,
          Wrap(
            spacing: HubSpacing.xs,
            runSpacing: HubSpacing.xs,
            children: [
              for (final e in names.entries)
                FilterChip(
                  label: Text(e.value),
                  selected: days.contains(e.key),
                  onSelected: (on) => setForm(() => on ? days.add(e.key) : days.remove(e.key)),
                ),
            ],
          ),
          HubGap.sm,
          OutlinedButton.icon(
            icon: const Icon(Icons.schedule_rounded),
            label: Text(time == null ? 'Chọn giờ học' : 'Giờ học: ${time!.format(ctx)}'),
            onPressed: () async {
              final t = await showTimePicker(context: ctx, initialTime: time ?? const TimeOfDay(hour: 17, minute: 30));
              if (t != null) setForm(() => time = t);
            },
          ),
          HubGap.sm,
          TextField(
            controller: placeCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nơi học'),
          ),
          HubGap.sm,
          TextField(
            controller: driverCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Ai đưa đón'),
          ),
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

class VehicleServiceSection extends StatelessWidget {
  const VehicleServiceSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final due = state.servicesDue;
    if (due.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: HubSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: 'Sắp tới mốc bảo dưỡng (${due.length})'),
          HubGap.xs,
          HubListGroup(children: [
            for (final d in due)
              HubListRow(
                icon: Icons.build_circle_outlined,
                iconColor: d.kmLeft <= 0 ? HubColors.danger(context).fg : HubColors.warning(context).fg,
                title: '${d.log.kind}: ${d.vehicle.name}',
                subtitle: d.kmLeft <= 0
                    ? 'Đã quá mốc ${FamilyHubState.formatKm(d.log.nextKm)} km'
                    : 'Còn ${FamilyHubState.formatKm(d.kmLeft)} km tới mốc ${FamilyHubState.formatKm(d.log.nextKm)} km',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openMaintenance(context, d.vehicle.id),
              ),
          ]),
        ],
      ),
    );
  }
}

Future<void> openMaintenance(BuildContext context, String vehicleId) => Navigator.of(context)
    .push(HubPageRoute<void>(builder: (_) => MaintenanceScreen(vehicleId: vehicleId)));

class MaintenanceScreen extends StatelessWidget {
  final String vehicleId;
  const MaintenanceScreen({super.key, required this.vehicleId});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final v = state.vehiclesForSpace(AppSpace.family).followedBy(state.vehiclesForSpace(AppSpace.personal))
        .where((x) => x.id == vehicleId)
        .firstOrNull;
    if (v == null) return Scaffold(appBar: AppBar(), body: const SizedBox.shrink());
    final logs = state.maintenanceFor(vehicleId);
    final next = state.nextServices(vehicleId);
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: Text(v.name)),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Ghi bảo dưỡng'),
        onPressed: () => showMaintenanceForm(context, v),
      ),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.fabSafe),
        children: [
          HubListGroup(children: [
            HubListRow(
              icon: Icons.speed_rounded,
              iconColor: AppTheme.accentIndigo,
              title: 'ODO ${FamilyHubState.formatKm(v.odometerKm)} km',
              subtitle: '${v.plate} · ${v.driver}',
              trailing: TextButton(
                onPressed: () => _editOdo(context, state, v),
                child: const Text('Cập nhật'),
              ),
            ),
          ]),
          if (next.isNotEmpty) ...[
            HubGap.md,
            const SectionHeader(title: 'Lần tới'),
            HubGap.xs,
            HubListGroup(children: [
              for (final n in next)
                HubListRow(
                  icon: Icons.flag_outlined,
                  iconColor: n.kmLeft <= maintenanceSoonKm ? HubColors.warning(context).fg : HubColors.success(context).fg,
                  title: n.log.kind,
                  subtitle: 'Mốc ${FamilyHubState.formatKm(n.log.nextKm)} km',
                  meta: n.kmLeft <= 0 ? 'Đã quá mốc' : 'Còn ${FamilyHubState.formatKm(n.kmLeft)} km',
                ),
            ]),
          ],
          HubGap.md,
          SectionHeader(title: 'Nhật ký (${logs.length})'),
          HubGap.xs,
          if (logs.isEmpty)
            Text('Chưa ghi lần bảo dưỡng nào.', style: HubText.bodySmall(context))
          else
            HubListGroup(children: [
              for (final m in logs)
                HubListRow(
                  icon: Icons.build_outlined,
                  iconColor: AppTheme.muted(context),
                  title: '${m.kind} · ${FamilyHubState.formatKm(m.km)} km',
                  subtitle: [m.date, if (m.cost > 0) '${formatVndDigits(m.cost)} đ', if (m.note.isNotEmpty) m.note].join(' · '),
                  onTap: () => showHubDetailSheet(
                    context,
                    icon: Icons.build_outlined,
                    accent: AppTheme.accentIndigo,
                    title: m.kind,
                    subtitle: v.name,
                    lines: [
                      HubDetailLine(Icons.speed_rounded, 'Ở mốc', '${FamilyHubState.formatKm(m.km)} km'),
                      HubDetailLine(Icons.event_outlined, 'Ngày', m.date),
                      if (m.nextKm > 0) HubDetailLine(Icons.flag_outlined, 'Lần tới', '${FamilyHubState.formatKm(m.nextKm)} km'),
                      if (m.cost > 0) HubDetailLine(Icons.payments_outlined, 'Chi phí', state.maskMoney('${formatVndDigits(m.cost)} đ')),
                    ],
                    note: m.note.isEmpty ? null : m.note,
                    deleteLabel: 'Xoá lần bảo dưỡng',
                    onDelete: () => deleteWithUndo(context,
                        state: state, message: 'Đã xoá.', delete: () => state.removeMaintenance(m.id)),
                  ),
                ),
            ]),
        ],
      ),
    );
  }

  Future<void> _editOdo(BuildContext context, FamilyHubState state, VehicleRecord v) async {
    final ctrl = TextEditingController(text: '${v.odometerKm}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Số km trên đồng hồ'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(suffixText: 'km'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lưu')),
        ],
      ),
    );
    if (ok == true && _digits(ctrl.text) > 0) state.setOdometer(v.id, _digits(ctrl.text));
  }
}

Future<void> showMaintenanceForm(BuildContext context, VehicleRecord v) {
  final state = FamilyHubScope.of(context);
  var kind = maintenanceKinds.keys.first;
  final kmCtrl = TextEditingController(text: '${v.odometerKm}');
  final nextCtrl = TextEditingController();
  final costCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  return openFullScreenForm(
    context: context,
    title: 'Ghi bảo dưỡng',
    onSave: (pageCtx, _) {
      final km = _digits(kmCtrl.text);
      if (km <= 0) {
        showHubSnackBar(pageCtx, 'Nhập số km lúc bảo dưỡng.');
        return false;
      }
      final next = _digits(nextCtrl.text);
      state.addMaintenance(
        vehicleId: v.id,
        kind: kind,
        km: km,
        nextKm: next > 0 ? next : null,
        cost: _digits(costCtrl.text),
        note: noteCtrl.text,
      );
      return true;
    },
    builder: (ctx, setForm) {
      final km = _digits(kmCtrl.text);
      final gap = maintenanceKinds[kind] ?? 0;
      return [
        HubFormSection(
          title: v.name,
          children: [
            HubChoiceChips<String>(
              label: 'Việc làm',
              value: kind,
              options: [for (final k in maintenanceKinds.keys) HubSelectOption(value: k, label: k)],
              onChanged: (x) => setForm(() => kind = x),
            ),
            HubGap.sm,
            TextField(
              controller: kmCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setForm(() {}),
              decoration: const InputDecoration(labelText: 'Số km lúc làm', suffixText: 'km'),
            ),
            HubGap.sm,
            TextField(
              controller: nextCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Lần tới ở km',
                suffixText: 'km',
                helperText: km > 0 && gap > 0 ? 'Để trống: tự đặt ${FamilyHubState.formatKm(km + gap)} km' : null,
              ),
            ),
            HubGap.sm,
            TextField(
              controller: costCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Chi phí', suffixText: 'đ'),
            ),
            HubGap.sm,
            TextField(
              controller: noteCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Ghi chú (làm ở đâu…)'),
            ),
          ],
        ),
      ];
    },
  );
}

// =========================================================================
// APPLIANCES & REPAIRERS (DEC-014)
// =========================================================================

class AppliancesView extends StatelessWidget {
  const AppliancesView({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final list = state.appliances;
    final today = DateTime.now();
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm thiết bị'),
        onPressed: () => showApplianceForm(context),
      ),
      body: ListView(
        padding: hubPagePadding(context, top: 8, bottom: HubSpacing.fabSafe),
        children: [
          const SectionHeader(title: 'Gia dụng & thợ ruột'),
          HubGap.xs,
          if (list.isEmpty)
            Text('Chưa có thiết bị nào.', style: HubText.bodySmall(context))
          else
            HubListGroup(children: [
              for (final a in list)
                Builder(builder: (_) {
                  final w = FamilyHubState.parseDdMmYyyy(a.warrantyUntil);
                  final inWarranty = w != null && !w.isBefore(today);
                  return HubListRow(
                    icon: Icons.kitchen_outlined,
                    iconColor: AppTheme.royalIndigo,
                    title: a.name,
                    subtitle: [
                      if (a.brand.isNotEmpty) a.brand,
                      if (w != null) inWarranty ? 'Bảo hành tới ${a.warrantyUntil}' : 'Hết bảo hành',
                    ].join(' · '),
                    meta: a.repairerName.isEmpty ? null : 'Thợ: ${a.repairerName}',
                    trailing: a.repairerPhone.isEmpty
                        ? null
                        : IconButton.filledTonal(
                            tooltip: 'Gọi thợ',
                            icon: const Icon(Icons.call_rounded),
                            onPressed: () => NativeActionsService.dialPhone(a.repairerPhone),
                          ),
                    onTap: () => showHubDetailSheet(
                      context,
                      icon: Icons.kitchen_outlined,
                      accent: AppTheme.royalIndigo,
                      title: a.name,
                      subtitle: a.brand,
                      tags: [if (w != null) inWarranty ? 'Còn bảo hành' : 'Hết bảo hành'],
                      lines: [
                        if (a.boughtDate.isNotEmpty) HubDetailLine(Icons.shopping_bag_outlined, 'Mua ngày', a.boughtDate),
                        if (a.warrantyUntil.isNotEmpty) HubDetailLine(Icons.verified_user_outlined, 'Bảo hành tới', a.warrantyUntil),
                        if (a.repairerName.isNotEmpty) HubDetailLine(Icons.handyman_outlined, 'Thợ ruột', a.repairerName),
                        if (a.repairerPhone.isNotEmpty) HubDetailLine(Icons.phone_outlined, 'Số thợ', a.repairerPhone),
                      ],
                      note: a.note.isEmpty ? null : a.note,
                      primaryLabel: a.repairerPhone.isEmpty ? null : 'Gọi thợ',
                      primaryIcon: Icons.call_rounded,
                      onPrimary: a.repairerPhone.isEmpty ? null : () => NativeActionsService.dialPhone(a.repairerPhone),
                      onEdit: () => showApplianceForm(context, existing: a),
                      deleteLabel: 'Xoá thiết bị',
                      onDelete: () => deleteWithUndo(context,
                          state: state, message: 'Đã xoá thiết bị.', delete: () => state.removeAppliance(a.id)),
                    ),
                  );
                }),
            ]),
        ],
      ),
    );
  }
}

Future<void> showApplianceForm(BuildContext context, {HomeAppliance? existing}) {
  final state = FamilyHubScope.of(context);
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final brandCtrl = TextEditingController(text: existing?.brand ?? '');
  final repName = TextEditingController(text: existing?.repairerName ?? '');
  final repPhone = TextEditingController(text: existing?.repairerPhone ?? '');
  final noteCtrl = TextEditingController(text: existing?.note ?? '');
  DateTime? bought = existing == null ? null : FamilyHubState.parseDdMmYyyy(existing.boughtDate);
  DateTime? warranty = existing == null ? null : FamilyHubState.parseDdMmYyyy(existing.warrantyUntil);
  return openFullScreenForm(
    context: context,
    title: existing == null ? 'Thêm thiết bị' : 'Sửa thiết bị',
    onSave: (pageCtx, _) {
      if (nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tên thiết bị.');
        return false;
      }
      state.saveAppliance(HomeAppliance(
        id: existing?.id ?? 'ap_${DateTime.now().microsecondsSinceEpoch}',
        name: nameCtrl.text.trim(),
        brand: brandCtrl.text.trim(),
        boughtDate: bought == null ? '' : _day(bought!),
        warrantyUntil: warranty == null ? '' : _day(warranty!),
        repairerName: repName.text.trim(),
        repairerPhone: repPhone.text.trim(),
        note: noteCtrl.text.trim(),
      ));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Thiết bị',
        children: [
          TextField(
            controller: nameCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Tên thiết bị'),
          ),
          HubGap.sm,
          TextField(
            controller: brandCtrl,
            decoration: const InputDecoration(labelText: 'Hãng, đời máy'),
          ),
          HubGap.sm,
          _datePickButton(ctx, 'Ngày mua', bought, (d) => setForm(() => bought = d)),
          HubGap.sm,
          _datePickButton(ctx, 'Bảo hành tới', warranty, (d) => setForm(() => warranty = d)),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Thợ ruột',
        children: [
          TextField(
            controller: repName,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Tên thợ'),
          ),
          HubGap.sm,
          TextField(
            controller: repPhone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Số điện thoại'),
          ),
          HubGap.sm,
          TextField(
            controller: noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Ghi chú'),
          ),
        ],
      ),
    ],
  );
}

// =========================================================================
// SỔ VÀNG KHUYẾN HỌC (DEC-016 part 2)
// =========================================================================

class ScholarshipSubmissionsSection extends StatelessWidget {
  const ScholarshipSubmissionsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final pending = state.canReviewScholarship ? state.pendingScholarships : const <ScholarshipSubmission>[];
    final mine = state.scholarshipSubmissions
        .where((s) => s.submittedBy == state.actingDisplayName && (s.status != 'pending' || !state.canReviewScholarship))
        .take(5)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 50)),
          icon: const Icon(Icons.workspace_premium_outlined),
          label: const Text('Nộp giấy khen của con'),
          onPressed: () => showScholarshipSubmitForm(context),
        ),
        if (pending.isNotEmpty) ...[
          HubGap.md,
          SectionHeader(title: 'Chờ ban khuyến học duyệt (${pending.length})'),
          HubGap.xs,
          HubListGroup(children: [for (final s in pending) ScholarshipReviewRow(submission: s)]),
        ],
        if (mine.isNotEmpty) ...[
          HubGap.md,
          const SectionHeader(title: 'Hồ sơ đã nộp'),
          HubGap.xs,
          HubListGroup(children: [
            for (final s in mine)
              HubListRow(
                icon: switch (s.status) {
                  'approved' => Icons.emoji_events_rounded,
                  'rejected' => Icons.info_outline_rounded,
                  _ => Icons.hourglass_top_rounded,
                },
                iconColor: switch (s.status) {
                  'approved' => HubColors.success(context).fg,
                  'rejected' => HubColors.danger(context).fg,
                  _ => HubColors.warning(context).fg,
                },
                title: '${s.studentName} · ${s.achievement}',
                subtitle: switch (s.status) {
                  'approved' => 'Đã lên Bảng vàng',
                  'rejected' => 'Chưa duyệt${s.reviewNote.isEmpty ? '' : ': ${s.reviewNote}'}',
                  _ => 'Đang chờ duyệt',
                },
              ),
          ]),
        ],
        HubGap.md,
      ],
    );
  }
}

class ScholarshipReviewRow extends StatelessWidget {
  final ScholarshipSubmission submission;
  const ScholarshipReviewRow({super.key, required this.submission});

  @override
  Widget build(BuildContext context) {
    final s = submission;
    return HubListRow(
      icon: Icons.workspace_premium_outlined,
      iconColor: AppTheme.primaryAmber,
      title: '${s.studentName} · ${s.achievement}',
      subtitle: '${s.schoolYear} · ${s.submittedBy} gửi',
      meta: s.photoPath == null ? 'Chưa có ảnh giấy khen' : 'Có ảnh giấy khen',
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => showScholarshipReview(context, s),
    );
  }
}

Future<void> showScholarshipReview(BuildContext context, ScholarshipSubmission s) {
  final state = FamilyHubScope.of(context);
  final rewardCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  return openFullScreenForm(
    context: context,
    title: 'Duyệt khuyến học',
    saveLabel: 'Duyệt, lên Bảng vàng',
    extraBottomActions: (pageCtx, _) => [
      OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: HubColors.danger(pageCtx).fg,
          side: BorderSide(color: HubColors.danger(pageCtx).fg),
          minimumSize: const Size(double.infinity, 48),
        ),
        onPressed: () {
          if (noteCtrl.text.trim().isEmpty) {
            showHubSnackBar(pageCtx, 'Ghi lý do để phụ huynh bổ sung.');
            return;
          }
          state.reviewScholarship(s.id, approve: false, note: noteCtrl.text);
          Navigator.pop(pageCtx);
        },
        child: const Text('Chưa duyệt, trả lại'),
      ),
    ],
    onSave: (pageCtx, _) {
      state.reviewScholarship(s.id, approve: true, reward: _digits(rewardCtrl.text), note: noteCtrl.text);
      showHubSnackBar(pageCtx, '${s.studentName} đã lên Bảng vàng.', icon: Icons.emoji_events_rounded);
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: s.studentName,
        children: [
          Text(s.achievement, style: HubText.title(ctx).copyWith(fontWeight: FontWeight.w700)),
          Text('${s.schoolYear} · ${s.submittedBy} gửi', style: HubText.caption(ctx)),
          if (s.photoPath != null) ...[
            HubGap.sm,
            GestureDetector(
              onTap: () => _showPhoto(ctx, s.photoPath!),
              child: ClipRRect(
                borderRadius: HubRadius.mdAll,
                child: Image.file(File(s.photoPath!), height: 180, fit: BoxFit.cover),
              ),
            ),
          ],
          HubGap.sm,
          TextField(
            controller: rewardCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Phần thưởng (không bắt buộc)', suffixText: 'đ'),
          ),
          HubGap.sm,
          TextField(
            controller: noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Lời nhắn / lý do'),
          ),
        ],
      ),
    ],
  );
}

Future<void> showScholarshipSubmitForm(BuildContext context) {
  final state = FamilyHubScope.of(context);
  var ids = <String>[];
  var name = '';
  String? photo;
  final achCtrl = TextEditingController();
  final now = DateTime.now();
  final startYear = now.month >= 9 ? now.year : now.year - 1;
  final yearCtrl = TextEditingController(text: '$startYear-${startYear + 1}');
  return openFullScreenForm(
    context: context,
    title: 'Nộp giấy khen',
    saveLabel: 'Gửi ban khuyến học',
    onSave: (pageCtx, _) {
      if (ids.isEmpty || achCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn cháu và ghi thành tích.');
        return false;
      }
      state.submitScholarship(
        studentName: name,
        personId: ids.first,
        achievement: achCtrl.text,
        schoolYear: yearCtrl.text,
        photoPath: photo,
      );
      showHubSnackBar(pageCtx, 'Đã gửi. Ban khuyến học duyệt xong sẽ lên Bảng vàng.', icon: Icons.check_rounded);
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Thành tích',
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.clan,
            label: 'Cháu nào',
            selectedIds: ids,
            onSelected: (picked) => setForm(() {
              ids = picked.map((c) => c.id).toList();
              name = picked.isEmpty ? '' : picked.first.name;
            }),
          ),
          HubGap.sm,
          TextField(
            controller: achCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Thành tích'),
          ),
          HubGap.sm,
          TextField(
            controller: yearCtrl,
            decoration: const InputDecoration(labelText: 'Năm học'),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Ảnh giấy khen',
        children: [
          if (photo != null) ...[
            ClipRRect(
              borderRadius: HubRadius.mdAll,
              child: Image.file(File(photo!), height: 160, fit: BoxFit.cover),
            ),
            HubGap.xs,
          ],
          _photoButtons((p) => setForm(() => photo = p)),
        ],
      ),
    ],
  );
}
