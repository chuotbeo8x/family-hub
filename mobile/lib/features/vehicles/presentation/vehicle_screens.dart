import 'package:flutter/material.dart';

import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/utils/hub_clock.dart';

// Phương tiện: cars and motorbikes, petrol or electric. Each vehicle has a
// detail page with its dates (inspection, insurance, road fee, battery
// warranty or rent), the next services (by km or months, whichever comes
// first), what it cost this year and the log. Costs can go to Thu chi.

int _digits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
String _km(int km) => FamilyHubState.formatKm(km);
String _dmy(DateTime d) => FamilyHubState.formatDdMmYyyy(d);

IconData vehicleIcon(VehicleRecord v) => switch (v.kind) {
      'ecar' => Icons.electric_car_rounded,
      'moto' => Icons.two_wheeler_rounded,
      'emoto' => Icons.electric_moped_rounded,
      'ebike' => Icons.electric_bike_rounded,
      _ => Icons.directions_car_rounded,
    };

/// Colour for "days left": red when past, amber when close, green otherwise.
Color _dueColor(BuildContext context, int daysLeft, {int soon = 30}) => daysLeft < 0
    ? HubColors.danger(context).fg
    : daysLeft <= soon
        ? HubColors.warning(context).fg
        : HubColors.success(context).fg;

String _leftText(int daysLeft) => daysLeft < 0
    ? 'Quá ${-daysLeft} ngày'
    : daysLeft == 0
        ? 'Hôm nay'
        : 'Còn $daysLeft ngày';

// ===========================================================================
// LIST
// ===========================================================================

class VehiclesView extends StatefulWidget {
  final bool embedded;
  const VehiclesView({super.key, this.embedded = false});

  @override
  State<VehiclesView> createState() => _VehiclesViewState();
}

class _VehiclesViewState extends State<VehiclesView> {
  String? _selectedVehicleId;

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final list = state.vehiclesForSpace();
    final selectedVehicle =
        list.where((v) => v.id == _selectedVehicleId).firstOrNull ?? list.firstOrNull;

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
          floatingActionButton: showFab
              ? FloatingActionButton.extended(
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Thêm xe'),
                  onPressed: () => showVehicleForm(context),
                )
              : null,
          body: HubListDetail(
            forceSinglePane: widget.embedded,
            listBuilder: (listCtx, split) => ListView(
              padding: hubPagePadding(
                listCtx,
                top: 8,
                bottom: showFab ? HubSpacing.fabSafe : HubSpacing.xl,
                availableWidth: HubLayoutScope.availableWidthOf(listCtx),
              ),
              children: [
                if (showInlineAdd) ...[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: hubButtonLabel('Thêm xe'),
                      onPressed: () => showVehicleForm(listCtx),
                    ),
                  ),
                  HubGap.sm,
                ],
                VehicleDueSection(
                  onOpenVehicle: split ? (id) => setState(() => _selectedVehicleId = id) : null,
                ),
                SectionHeader(title: 'Phương tiện (${list.length})'),
                HubGap.xs,
                if (list.isEmpty)
                  const HubEmptyState(
                    icon: Icons.directions_car_outlined,
                    title: 'Chưa có xe nào',
                    subtitle: 'Thêm xe để được nhắc đăng kiểm, bảo hiểm, bảo dưỡng và tiền thuê pin.',
                  )
                else
                  HubListGroup(children: [
                    for (final v in list)
                      HubListRow(
                        icon: vehicleIcon(v),
                        iconColor: AppTheme.accentSky,
                        title: v.name,
                        subtitle: [
                          if (v.plate.isNotEmpty) v.plate,
                          v.kindInfo.label,
                          if (v.odometerKm > 0) '${_km(v.odometerKm)} km',
                        ].join(' · '),
                        meta: v.driver.isEmpty ? null : 'Người lái: ${v.driver}',
                        highlight: split && selectedVehicle?.id == v.id
                            ? HubColors.accent(listCtx, AppTheme.accentSky)
                            : null,
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: split && selectedVehicle?.id == v.id
                              ? HubColors.accent(listCtx, AppTheme.accentSky).fg
                              : null,
                        ),
                        onTap: split
                            ? () => setState(() => _selectedVehicleId = v.id)
                            : () => openVehicle(listCtx, v.id),
                      ),
                  ]),
              ],
            ),
            detailPane: isSplit
                ? (selectedVehicle == null
                    ? HubEmptyState(
                        icon: Icons.directions_car_outlined,
                        color: AppTheme.accentSky,
                        title: 'Chưa có xe nào',
                        subtitle: 'Thêm xe để được nhắc đăng kiểm, bảo hiểm, bảo dưỡng và tiền thuê pin.',
                        actionLabel: 'Thêm xe',
                        onAction: () => showVehicleForm(context),
                      )
                    : VehicleDetailBody(
                        key: ValueKey(selectedVehicle.id),
                        vehicleId: selectedVehicle.id,
                        embeddedInSplit: true,
                      ))
                : null,
          ),
        );
      },
    );
  }
}

/// Services and dates coming due for the vehicles of the current space.
class VehicleDueSection extends StatelessWidget {
  final ValueChanged<String>? onOpenVehicle;
  const VehicleDueSection({super.key, this.onOpenVehicle});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final space = state.activeSpace;
    final services = state.servicesDue.where((d) => d.vehicle.spaceOwner == space).toList();
    final dates = state.vehicleDeadlines(space: space);
    if (services.isEmpty && dates.isEmpty) return const SizedBox.shrink();
    void handleOpen(String id) {
      if (onOpenVehicle != null) {
        onOpenVehicle!(id);
      } else {
        openVehicle(context, id);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: HubSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: 'Sắp đến hạn (${services.length + dates.length})'),
          HubGap.xs,
          HubListGroup(children: [
            for (final d in dates)
              HubListRow(
                icon: Icons.event_busy_outlined,
                iconColor: _dueColor(context, d.daysLeft, soon: 7),
                title: '${d.what}: ${d.assetName}',
                subtitle: FamilyHubState.deadlineText(d),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => handleOpen(d.assetId),
              ),
            for (final d in services)
              HubListRow(
                icon: Icons.build_circle_outlined,
                iconColor: (d.kmLeft <= 0 || (d.daysLeft ?? 1) < 0)
                    ? HubColors.danger(context).fg
                    : HubColors.warning(context).fg,
                title: '${d.log.kind}: ${d.vehicle.name}',
                subtitle: FamilyHubState.serviceDueText(d.log, d.kmLeft, d.daysLeft),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => handleOpen(d.vehicle.id),
              ),
          ]),
        ],
      ),
    );
  }
}

// ===========================================================================
// DETAIL
// ===========================================================================

Future<void> openVehicle(BuildContext context, String id) =>
    openHubItemDetail<void>(context, (_) => VehicleDetailScreen(vehicleId: id));

class VehicleDetailScreen extends StatelessWidget {
  final String vehicleId;
  const VehicleDetailScreen({super.key, required this.vehicleId});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final v = state.vehicleById(vehicleId);
    if (v == null) {
      // Deleted from the edit form: go back to the list.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Navigator.of(context).maybePop();
      });
      return Scaffold(appBar: AppBar());
    }
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        leading: hubDetailLeading(context),
        title: Text(v.name),
        actions: [
          IconButton(
            tooltip: 'Sửa xe',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => showVehicleForm(context, existing: v),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_rounded),
        label: const Text('Ghi lại'),
        onPressed: () => showVehicleLogForm(context, v),
      ),
      body: VehicleDetailBody(vehicleId: vehicleId),
    );
  }
}

class VehicleDetailBody extends StatelessWidget {
  final String vehicleId;
  final bool embeddedInSplit;
  const VehicleDetailBody({
    super.key,
    required this.vehicleId,
    this.embeddedInSplit = false,
  });

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final v = state.vehicleById(vehicleId);
    if (v == null) {
      return const SizedBox.shrink();
    }
    final k = v.kindInfo;
    final today = hubNow();
    final logs = state.maintenanceFor(v.id);
    final next = state.nextServices(v.id);
    final yearCost = state.vehicleCostThisYear(v.id);

    Widget dateRow(String label, String raw, IconData icon, {String? action, VoidCallback? onAction}) {
      final d = FamilyHubState.parseDdMmYyyy(raw);
      final left = d?.difference(DateTime(today.year, today.month, today.day)).inDays;
      return HubListRow(
        icon: icon,
        iconColor: left == null ? AppTheme.muted(context) : _dueColor(context, left),
        title: label,
        subtitle: d == null ? 'Chưa nhập' : raw,
        meta: left == null ? null : _leftText(left),
        trailing: action == null
            ? null
            : TextButton(onPressed: onAction, child: Text(action)),
      );
    }

    final rentDue = state.batteryRentDue(v);
    return ListView(
      physics: AppTheme.scrollPhysics,
      padding: hubPagePadding(
        context,
        top: embeddedInSplit ? HubSpacing.lg : 8,
        bottom: embeddedInSplit ? HubSpacing.xl : HubSpacing.fabSafe,
        availableWidth: HubLayoutScope.availableWidthOf(context),
      ),
      children: [
        if (embeddedInSplit) ...[
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SoftIconBadge(icon: vehicleIcon(v), color: AppTheme.accentSky, size: 42),
                    HubGap.sm,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(v.name, style: HubText.heading(context)),
                          if (v.plate.isNotEmpty)
                            Text(v.plate, style: HubText.caption(context)),
                        ],
                      ),
                    ),
                  ],
                ),
                HubGap.sm,
                Wrap(
                  spacing: HubSpacing.xs,
                  runSpacing: HubSpacing.xs,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: hubButtonLabel('Ghi lại'),
                      onPressed: () => showVehicleLogForm(context, v),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: hubButtonLabel('Sửa xe'),
                      onPressed: () => showVehicleForm(context, existing: v),
                    ),
                  ],
                ),
              ],
            ),
          ),
          HubGap.md,
        ],
        HubListGroup(children: [
          HubListRow(
            icon: vehicleIcon(v),
            iconColor: AppTheme.accentSky,
            title: [k.label, if (v.plate.isNotEmpty) v.plate].join(' · '),
            subtitle: v.driver.isEmpty ? 'Chưa chọn người lái' : 'Người lái: ${v.driver}',
          ),
          HubListRow(
            icon: Icons.speed_rounded,
            iconColor: AppTheme.accentIndigo,
            title: v.odometerKm > 0 ? 'Đã đi ${_km(v.odometerKm)} km' : 'Chưa nhập số km',
            trailing: TextButton(
              onPressed: () => _editOdo(context, state, v),
              child: const Text('Cập nhật'),
            ),
          ),
          HubListRow(
            icon: Icons.payments_outlined,
            iconColor: AppTheme.primaryEmerald,
            title: 'Chi phí năm ${today.year}',
            subtitle: 'Bảo dưỡng, sửa chữa, đăng kiểm${k.electric ? ', sạc, thuê pin' : ''}',
            meta: state.maskMoney('${formatVndDigits(yearCost)} đ'),
          ),
        ]),
        HubGap.md,
        const SectionHeader(title: 'Hạn giấy tờ'),
        HubGap.xs,
        HubListGroup(children: [
          if (k.isCar)
            dateRow('Đăng kiểm', v.inspectionDue, Icons.fact_check_outlined,
                action: 'Đã đi', onAction: () => showInspectionForm(context, v)),
          if (k.isCar) dateRow('Phí đường bộ', v.roadFeeDue, Icons.add_road_rounded),
          dateRow('Bảo hiểm', v.insuranceDue, Icons.verified_user_outlined),
        ]),
        if (k.electric) ...[
          HubGap.md,
          const SectionHeader(title: 'Pin'),
          HubGap.xs,
          HubListGroup(children: [
            if (v.rentsBattery)
              HubListRow(
                icon: Icons.battery_charging_full_rounded,
                iconColor: rentDue == null
                    ? AppTheme.muted(context)
                    : _dueColor(context, rentDue.difference(DateTime(today.year, today.month, today.day)).inDays, soon: 5),
                title: 'Thuê pin ${state.maskMoney('${formatVndDigits(v.batteryRent)} đ')}/tháng',
                subtitle: rentDue == null ? '' : 'Hạn đóng ${_dmy(rentDue)} (ngày ${v.batteryRentDay} hằng tháng)',
                trailing: TextButton(
                  onPressed: () => _payRent(context, state, v),
                  child: const Text('Đã đóng'),
                ),
              )
            else
              dateRow('Bảo hành pin', v.batteryWarrantyUntil, Icons.battery_full_rounded),
            if (!v.rentsBattery && v.batteryWarrantyKm > 0)
              HubListRow(
                icon: Icons.route_outlined,
                iconColor: v.odometerKm >= v.batteryWarrantyKm
                    ? HubColors.danger(context).fg
                    : HubColors.success(context).fg,
                title: 'Bảo hành pin tới ${_km(v.batteryWarrantyKm)} km',
                meta: v.odometerKm >= v.batteryWarrantyKm
                    ? 'Đã quá'
                    : 'Còn ${_km(v.batteryWarrantyKm - v.odometerKm)} km',
              ),
            HubListRow(
              icon: Icons.battery_std_rounded,
              iconColor: v.batteryHealth == 0
                  ? AppTheme.muted(context)
                  : v.batteryHealth < 70
                      ? HubColors.danger(context).fg
                      : v.batteryHealth < 80
                          ? HubColors.warning(context).fg
                          : HubColors.success(context).fg,
              title: v.batteryHealth == 0 ? 'Tình trạng pin: chưa ghi' : 'Tình trạng pin ${v.batteryHealth}%',
              subtitle: v.batteryCheckedDate.isEmpty ? '' : 'Ghi ngày ${v.batteryCheckedDate}',
              meta: v.batteryHealth > 0 && v.batteryHealth < 70 ? 'Nên kiểm tra thay pin' : null,
              trailing: TextButton(
                onPressed: () => _editBatteryHealth(context, state, v),
                child: const Text('Ghi'),
              ),
            ),
          ]),
        ],
        if (next.isNotEmpty) ...[
          HubGap.md,
          const SectionHeader(title: 'Bảo dưỡng lần tới'),
          HubGap.xs,
          HubListGroup(children: [
            for (final n in next)
              HubListRow(
                icon: Icons.flag_outlined,
                iconColor: (n.kmLeft <= 0 || (n.daysLeft ?? 1) < 0)
                    ? HubColors.danger(context).fg
                    : (n.kmLeft <= maintenanceSoonKm || (n.daysLeft ?? 999) <= maintenanceSoonDays)
                        ? HubColors.warning(context).fg
                        : HubColors.success(context).fg,
                title: n.log.kind,
                subtitle: [
                  if (n.log.nextKm > 0) 'Mốc ${_km(n.log.nextKm)} km',
                  if (n.log.nextDate.isNotEmpty) 'hoặc ${n.log.nextDate}',
                ].join(' ').replaceFirst(RegExp(r'^hoặc '), 'Ngày '),
                meta: FamilyHubState.serviceDueText(n.log, n.kmLeft, n.daysLeft),
              ),
          ]),
        ],
        HubGap.md,
        SectionHeader(title: 'Nhật ký (${logs.length})'),
        HubGap.xs,
        if (logs.isEmpty)
          Text('Chưa ghi lần nào.', style: HubText.bodySmall(context))
        else
          HubPaged<MaintenanceLog>(
            items: logs,
            builder: (context, visible) => HubListGroup(children: [
              for (final m in visible)
                HubListRow(
                  icon: switch (m.kind) {
                    'Đăng kiểm' => Icons.fact_check_outlined,
                    'Sạc điện' => Icons.ev_station_rounded,
                    'Thuê pin' => Icons.battery_charging_full_rounded,
                    'Sửa chữa' => Icons.handyman_outlined,
                    _ => Icons.build_outlined,
                  },
                  iconColor: AppTheme.muted(context),
                  title: m.kind,
                  subtitle: [
                    m.date,
                    if (m.km > 0 && m.isService) '${_km(m.km)} km',
                    if (m.note.isNotEmpty) m.note,
                  ].join(' · '),
                  meta: m.cost > 0 ? state.maskMoney('${formatVndDigits(m.cost)} đ') : null,
                  onTap: () => _logDetail(context, state, v, m),
                ),
            ]),
          ),
      ],
    );
  }

  void _logDetail(BuildContext context, FamilyHubState state, VehicleRecord v, MaintenanceLog m) {
    showHubDetailSheet(
      context,
      icon: Icons.build_outlined,
      accent: AppTheme.accentIndigo,
      title: m.kind,
      subtitle: v.name,
      lines: [
        HubDetailLine(Icons.event_outlined, 'Ngày', m.date),
        if (m.km > 0) HubDetailLine(Icons.speed_rounded, 'Ở mốc', '${_km(m.km)} km'),
        if (m.nextKm > 0) HubDetailLine(Icons.flag_outlined, 'Lần tới', '${_km(m.nextKm)} km'),
        if (m.nextDate.isNotEmpty) HubDetailLine(Icons.event_repeat_outlined, 'Hoặc ngày', m.nextDate),
        if (m.cost > 0)
          HubDetailLine(Icons.payments_outlined, 'Chi phí', state.maskMoney('${formatVndDigits(m.cost)} đ')),
      ],
      note: m.note.isEmpty ? null : m.note,
      deleteLabel: 'Xoá khỏi nhật ký',
      onDelete: () => deleteWithUndo(context,
          state: state, message: 'Đã xoá.', delete: () => state.removeMaintenance(m.id)),
    );
  }

  Future<void> _editOdo(BuildContext context, FamilyHubState state, VehicleRecord v) async {
    final ctrl = TextEditingController(text: v.odometerKm > 0 ? '${v.odometerKm}' : '');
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
    final km = _digits(ctrl.text);
    if (ok != true || km <= 0 || !context.mounted) return;
    final warn = state.odometerCheck(v.id, km);
    if (warn != null &&
        !await showHubDialog(
            context: context, title: 'Số km có đúng không?', message: warn, confirmLabel: 'Vẫn lưu')) {
      return;
    }
    state.setOdometer(v.id, km);
  }

  Future<void> _editBatteryHealth(BuildContext context, FamilyHubState state, VehicleRecord v) async {
    final ctrl = TextEditingController(text: v.batteryHealth > 0 ? '${v.batteryHealth}' : '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tình trạng pin'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            suffixText: '%',
            helperText: 'Xem trên màn hình xe hoặc phiếu kiểm tra của hãng.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lưu')),
        ],
      ),
    );
    final p = _digits(ctrl.text);
    if (ok == true && p > 0 && p <= 100) state.setBatteryHealth(v.id, p);
  }

  Future<void> _payRent(BuildContext context, FamilyHubState state, VehicleRecord v) async {
    var toFinance = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Đã đóng tiền thuê pin'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Builder(builder: (_) {
                final due = state.batteryRentDue(v);
                return Text('${formatVndDigits(v.batteryRent)} đ cho ${v.name}'
                    '${due == null ? '' : ', tháng ${due.month}/${due.year}'}.');
              }),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: toFinance,
                onChanged: (x) => setD(() => toFinance = x),
                title: const Text('Ghi vào Thu chi'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xong')),
          ],
        ),
      ),
    );
    if (ok == true) {
      final month = state.payBatteryRent(v.id, toFinance: toFinance);
      if (context.mounted && month != null) {
        showHubSnackBar(context, 'Đã ghi tiền thuê pin tháng $month.');
      }
    }
  }
}

// ===========================================================================
// FORMS
// ===========================================================================

/// Add or edit a vehicle. Nothing is filled in for a new one.
Future<void> showVehicleForm(BuildContext context, {VehicleRecord? existing}) {
  final state = FamilyHubScope.of(context);
  final space = existing?.spaceOwner ?? state.activeSpace;
  var kind = existing?.kind ?? '';
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final plateCtrl = TextEditingController(text: existing?.plate ?? '');
  final odoCtrl = TextEditingController(
      text: existing == null || existing.odometerKm == 0 ? '' : '${existing.odometerKm}');
  var driverIds = <String>[if (existing?.driverId != null) existing!.driverId!];
  var driverName = existing?.driver ?? '';
  var insp = existing?.inspectionDue ?? '';
  var road = existing?.roadFeeDue ?? '';
  var ins = existing?.insuranceDue ?? '';
  var rents = (existing?.batteryRent ?? 0) > 0;
  final rentCtrl = TextEditingController(
      text: (existing?.batteryRent ?? 0) > 0 ? '${existing!.batteryRent}' : '');
  var rentDay = existing?.batteryRentDay ?? 1;
  var warranty = existing?.batteryWarrantyUntil ?? '';
  final warrantyKmCtrl = TextEditingController(
      text: (existing?.batteryWarrantyKm ?? 0) > 0 ? '${existing!.batteryWarrantyKm}' : '');
  final noteCtrl = TextEditingController(text: existing?.maintenanceNote ?? '');

  return openFullScreenForm(
    context: context,
    title: existing == null ? 'Thêm xe' : 'Sửa xe',
    accentColor: AppTheme.accentSky,
    deleteLabel: 'Xoá xe này',
    onDelete: existing == null ? null : () => state.removeVehicle(existing.id),
    onSave: (pageCtx, _) {
      final k = vehicleKindOf(kind);
      if (kind.isEmpty || nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn loại xe và nhập tên xe.');
        return false;
      }
      if (k.needsPlate && plateCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập biển số.');
        return false;
      }
      final dup = state.vehicleWithPlate(plateCtrl.text, exceptId: existing?.id);
      if (dup != null) {
        showHubSnackBar(pageCtx, 'Biển số này đã có ở xe "${dup.name}".');
        return false;
      }
      final rent = k.electric && rents ? _digits(rentCtrl.text) : 0;
      if (k.electric && rents && rent <= 0) {
        showHubSnackBar(pageCtx, 'Nhập tiền thuê pin mỗi tháng.');
        return false;
      }
      final v = VehicleRecord(
        id: existing?.id ?? 'veh_${hubNow().microsecondsSinceEpoch}',
        name: nameCtrl.text.trim(),
        plate: plateCtrl.text.trim(),
        driver: driverIds.isEmpty ? '' : state.resolveMemberName(driverIds.first, driverName),
        driverId: driverIds.isEmpty ? null : driverIds.first,
        odometerKm: _digits(odoCtrl.text),
        inspectionDue: k.isCar ? insp : '',
        inspectionBooked: k.isCar && insp == existing?.inspectionDue && (existing?.inspectionBooked ?? false),
        roadFeeDue: k.isCar ? road : '',
        insuranceDue: ins,
        maintenanceNote: noteCtrl.text.trim(),
        spaceOwner: space,
        kind: kind,
        batteryRent: rent,
        batteryRentDay: rentDay,
        batteryRentPaidMonth: existing?.batteryRentPaidMonth ?? '',
        batteryWarrantyUntil: k.electric && rent == 0 ? warranty : '',
        batteryWarrantyKm: k.electric && rent == 0 ? _digits(warrantyKmCtrl.text) : 0,
        batteryHealth: existing?.batteryHealth ?? 0,
        batteryCheckedDate: existing?.batteryCheckedDate ?? '',
      );
      if (existing == null) {
        state.addVehicle(v);
      } else {
        state.updateVehicle(v);
      }
      return true;
    },
    builder: (ctx, setForm) {
      final k = kind.isEmpty ? null : vehicleKindOf(kind);
      return [
        HubFormSection(
          title: 'Xe',
          children: [
            HubChoiceChips<String>(
              label: 'Loại xe',
              value: kind,
              options: [for (final x in vehicleKinds) HubSelectOption(value: x.id, label: x.label)],
              onChanged: (x) => setForm(() => kind = x),
            ),
            HubGap.sm,
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Tên xe'),
            ),
            HubGap.sm,
            TextField(
              controller: plateCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: k != null && !k.needsPlate ? 'Biển số (nếu có)' : 'Biển số',
              ),
            ),
            HubGap.sm,
            HubMemberPicker(
              state: state,
              space: space,
              label: 'Người lái chính',
              selectedIds: driverIds,
              fallbackSelectedText: driverName,
              onSelected: (picked) => setForm(() {
                driverIds = picked.map((c) => c.id).toList();
                driverName = picked.isEmpty ? '' : picked.first.name;
              }),
            ),
            HubGap.sm,
            TextField(
              controller: odoCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Số km đã đi', suffixText: 'km'),
            ),
          ],
        ),
        if (k != null) ...[
          HubGap.md,
          HubFormSection(
            title: 'Hạn giấy tờ',
            children: [
              if (k.isCar) ...[
                HubDatePickerField(
                  label: 'Hạn đăng kiểm',
                  value: insp,
                  allowClear: true,
                  onChanged: (x) => setForm(() => insp = x),
                ),
                HubGap.sm,
                HubDatePickerField(
                  label: 'Hạn phí đường bộ',
                  value: road,
                  allowClear: true,
                  onChanged: (x) => setForm(() => road = x),
                ),
                HubGap.sm,
              ],
              HubDatePickerField(
                label: 'Hạn bảo hiểm',
                value: ins,
                allowClear: true,
                onChanged: (x) => setForm(() => ins = x),
              ),
            ],
          ),
          if (k.electric) ...[
            HubGap.md,
            HubFormSection(
              title: 'Pin',
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: rents,
                  onChanged: (x) => setForm(() => rents = x),
                  title: const Text('Thuê pin'),
                  subtitle: const Text('Trả tiền thuê pin hằng tháng cho hãng'),
                ),
                if (rents) ...[
                  TextField(
                    controller: rentCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Tiền thuê mỗi tháng', suffixText: 'đ'),
                  ),
                  HubGap.sm,
                  DropdownButtonFormField<int>(
                    initialValue: rentDay,
                    decoration: const InputDecoration(labelText: 'Đóng vào ngày'),
                    items: [
                      for (var d = 1; d <= 28; d++) DropdownMenuItem(value: d, child: Text('Ngày $d hằng tháng')),
                    ],
                    onChanged: (x) => setForm(() => rentDay = x ?? 1),
                  ),
                ] else ...[
                  HubDatePickerField(
                    label: 'Bảo hành pin tới ngày',
                    value: warranty,
                    allowClear: true,
                    onChanged: (x) => setForm(() => warranty = x),
                  ),
                  HubGap.sm,
                  TextField(
                    controller: warrantyKmCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Hoặc tới số km',
                      suffixText: 'km',
                      helperText: 'Hết bảo hành khi tới ngày hoặc số km, cái nào đến trước.',
                    ),
                  ),
                ],
              ],
            ),
          ],
          HubGap.md,
          HubFormSection(
            title: 'Ghi chú',
            children: [
              TextField(
                controller: noteCtrl,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Gara quen, lưu ý khi bảo dưỡng',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ],
      ];
    },
  );
}

/// Log a service, a repair or (electric) a charge.
Future<void> showVehicleLogForm(BuildContext context, VehicleRecord v) {
  final state = FamilyHubScope.of(context);
  final k = v.kindInfo;
  final kinds = [
    ...k.services.keys,
    'Sửa chữa',
    if (k.electric) 'Sạc điện',
  ];
  var kind = kinds.first;
  final kmCtrl = TextEditingController(text: v.odometerKm > 0 ? '${v.odometerKm}' : '');
  final nextCtrl = TextEditingController();
  final costCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  var toFinance = true;
  return openFullScreenForm(
    context: context,
    title: 'Ghi lại',
    onSave: (pageCtx, _) async {
      final km = kind == 'Sạc điện' ? 0 : _digits(kmCtrl.text);
      final cost = _digits(costCtrl.text);
      if (kind == 'Sạc điện' && cost <= 0) {
        showHubSnackBar(pageCtx, 'Nhập số tiền sạc.');
        return false;
      }
      final gap = k.services[kind];
      if (gap != null && gap.km > 0 && km <= 0) {
        showHubSnackBar(pageCtx, 'Nhập số km lúc làm, để biết lần tới.');
        return false;
      }
      final next0 = _digits(nextCtrl.text);
      if (next0 > 0 && next0 <= km) {
        showHubSnackBar(pageCtx, 'Mốc lần tới phải lớn hơn số km lúc làm.');
        return false;
      }
      final warn = state.odometerCheck(v.id, km);
      if (warn != null &&
          !await showHubDialog(
              context: pageCtx, title: 'Số km có đúng không?', message: warn, confirmLabel: 'Vẫn lưu')) {
        return false;
      }
      final next = _digits(nextCtrl.text);
      state.addMaintenance(
        vehicleId: v.id,
        kind: kind,
        km: km,
        nextKm: next > 0 ? next : null,
        cost: cost,
        note: noteCtrl.text.trim(),
        toFinance: toFinance,
      );
      return true;
    },
    builder: (ctx, setForm) {
      final km = _digits(kmCtrl.text);
      final gap = k.services[kind];
      final isService = gap != null;
      return [
        HubFormSection(
          title: v.name,
          children: [
            HubChoiceChips<String>(
              label: 'Việc gì',
              value: kind,
              options: [for (final x in kinds) HubSelectOption(value: x, label: x)],
              onChanged: (x) => setForm(() => kind = x),
            ),
            HubGap.sm,
            if (kind != 'Sạc điện') ...[
              TextField(
                controller: kmCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => setForm(() {}),
                decoration: const InputDecoration(labelText: 'Số km lúc làm', suffixText: 'km'),
              ),
              HubGap.sm,
            ],
            if (isService && gap.km > 0) ...[
              TextField(
                controller: nextCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Lần tới ở km',
                  suffixText: 'km',
                  helperText: km > 0
                      ? 'Để trống: tự đặt ${_km(km + gap.km)} km'
                          '${gap.months > 0 ? ' hoặc sau ${gap.months} tháng' : ''}'
                      : null,
                ),
              ),
              HubGap.sm,
            ],
            if (isService && gap.km == 0 && gap.months > 0) ...[
              Text('Lần tới: sau ${gap.months} tháng.', style: HubText.caption(ctx)),
              HubGap.sm,
            ],
            TextField(
              controller: costCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Chi phí', suffixText: 'đ'),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: toFinance,
              onChanged: (x) => setForm(() => toFinance = x),
              title: const Text('Ghi vào Thu chi'),
              subtitle: const Text('Vào mục "Xe cộ"'),
            ),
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

/// A finished inspection: the new due date replaces the old one.
Future<void> showInspectionForm(BuildContext context, VehicleRecord v) {
  final state = FamilyHubScope.of(context);
  var next = '';
  final costCtrl = TextEditingController();
  var toFinance = true;
  return openFullScreenForm(
    context: context,
    title: 'Đã đi đăng kiểm',
    onSave: (pageCtx, _) {
      final d = FamilyHubState.parseDdMmYyyy(next);
      if (d == null) {
        showHubSnackBar(pageCtx, 'Chọn hạn đăng kiểm mới (ghi trên tem).');
        return false;
      }
      state.recordInspection(v.id, nextDue: d, cost: _digits(costCtrl.text), toFinance: toFinance);
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: v.name,
        children: [
          HubDatePickerField(
            label: 'Hạn đăng kiểm mới',
            value: next,
            firstDate: hubNow(),
            onChanged: (x) => setForm(() => next = x),
          ),
          HubGap.sm,
          TextField(
            controller: costCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Phí đăng kiểm', suffixText: 'đ'),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: toFinance,
            onChanged: (x) => setForm(() => toFinance = x),
            title: const Text('Ghi vào Thu chi'),
          ),
        ],
      ),
    ],
  );
}
