import 'package:flutter/material.dart';

import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';

// Phương tiện: cars and motorbikes, petrol or electric. Each vehicle has a
// detail page with its dates (inspection, insurance, road fee, battery
// warranty or rent), the next services (by km or months, whichever comes
// first), what it cost this year and the log. Costs can go to Thu chi.

String _km(int km) => FamilyHubState.formatKm(km);
/// "At 12,000 km or 01/06/2027", or only one of the two.
String _nextLine(AppLocalizations t, MaintenanceLog log) {
  final km = log.nextKm > 0 ? _km(log.nextKm) : '';
  if (km.isNotEmpty && log.nextDate.isNotEmpty) return t.vehicleNextAtKmOrDate(km, log.nextDate);
  if (km.isNotEmpty) return t.vehicleNextAtKm(km);
  if (log.nextDate.isNotEmpty) return t.commonDateLine(log.nextDate);
  return '';
}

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

String _leftText(AppLocalizations t, int daysLeft) => daysLeft < 0
    ? t.commonDaysOverdue(-daysLeft)
    : daysLeft == 0
        ? t.commonToday
        : t.commonDaysLeft(daysLeft);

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
        final canEdit = state.canEditAssets(state.activeSpace);
        final isWide = availableWidth >= HubBreakpoints.expanded;
        final isSplit = !widget.embedded && isWide;
        final showFab = canEdit && !widget.embedded && !isWide;
        final showInlineAdd = canEdit && (widget.embedded || isWide);

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: showFab
              ? FloatingActionButton.extended(
                  icon: const Icon(Icons.add_rounded),
                  label: Text(context.l10n.vehicleAdd),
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
                      label: hubButtonLabel(listCtx.l10n.vehicleAdd),
                      onPressed: () => showVehicleForm(listCtx),
                    ),
                  ),
                  HubGap.sm,
                ],
                VehicleDueSection(
                  onOpenVehicle: split ? (id) => setState(() => _selectedVehicleId = id) : null,
                ),
                SectionHeader(title: listCtx.l10n.vehicleListTitle(list.length)),
                HubGap.xs,
                if (list.isEmpty)
                  HubEmptyState(
                    icon: Icons.directions_car_outlined,
                    title: listCtx.l10n.vehicleEmptyTitle,
                    subtitle: listCtx.l10n.vehicleEmptyHint,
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
                        meta: v.driver.isEmpty ? null : listCtx.l10n.vehicleDriverLine(v.driver),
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
                        title: context.l10n.vehicleEmptyTitle,
                        subtitle: context.l10n.vehicleEmptyHint,
                        actionLabel: canEdit ? context.l10n.vehicleAdd : null,
                        onAction:
                            canEdit ? () => showVehicleForm(context) : null,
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
          SectionHeader(title: context.l10n.commonDueSoonCount(services.length + dates.length)),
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
                title: '${vehicleServiceLabel(d.log.kind, context.l10n)}: ${d.vehicle.name}',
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
    final canEdit = state.canEditAssets(v.spaceOwner);
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        leading: hubDetailLeading(context),
        title: Text(v.name),
        actions: [
          if (canEdit)
            IconButton(
              tooltip: context.l10n.vehicleEdit,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => showVehicleForm(context, existing: v),
            ),
        ],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.add_rounded),
              label: Text(context.l10n.vehicleLogAction),
              onPressed: () => showVehicleLogForm(context, v),
            )
          : null,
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
    final canEdit = state.canEditAssets(v.spaceOwner);
    final canFinance = state.canEditFinance(v.spaceOwner);
    final k = v.kindInfo;
    final today = hubNow();
    final logs = state.maintenanceFor(v.id);
    final next = state.nextServices(v.id);
    final yearCost = state.vehicleCostThisYear(v.id);

    Widget dateRow(String label, String raw, IconData icon, {String? action, VoidCallback? onAction}) {
      final d = parseDdMmYyyy(raw);
      final left = d == null ? null : daysBetween(today, d);
      return HubListRow(
        icon: icon,
        iconColor: left == null ? AppTheme.muted(context) : _dueColor(context, left),
        title: label,
        subtitle: d == null ? context.l10n.vehicleNotSet : raw,
        meta: left == null ? null : _leftText(context.l10n, left),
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
                if (canEdit) ...[
                  HubGap.sm,
                  Wrap(
                    spacing: HubSpacing.xs,
                    runSpacing: HubSpacing.xs,
                    children: [
                      FilledButton.icon(
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: hubButtonLabel(context.l10n.vehicleLogAction),
                        onPressed: () => showVehicleLogForm(context, v),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: hubButtonLabel(context.l10n.vehicleEdit),
                        onPressed: () => showVehicleForm(context, existing: v),
                      ),
                    ],
                  ),
                ],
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
            subtitle: v.driver.isEmpty ? context.l10n.vehicleNoDriver : context.l10n.vehicleDriverLine(v.driver),
          ),
          HubListRow(
            icon: Icons.speed_rounded,
            iconColor: AppTheme.accentIndigo,
            title: v.odometerKm > 0 ? context.l10n.vehicleDriven(_km(v.odometerKm)) : context.l10n.vehicleNoOdometer,
            trailing: canEdit
                ? TextButton(
                    onPressed: () => _editOdo(context, state, v),
                    child: Text(context.l10n.commonUpdate),
                  )
                : null,
          ),
          HubListRow(
            icon: Icons.payments_outlined,
            iconColor: AppTheme.primaryEmerald,
            title: context.l10n.vehicleYearCost('${today.year}'),
            subtitle: k.electric ? context.l10n.vehicleYearCostHintElectric : context.l10n.vehicleYearCostHint,
            meta: state.maskedVnd(yearCost),
          ),
        ]),
        HubGap.md,
        SectionHeader(title: context.l10n.vehiclePapers),
        HubGap.xs,
        HubListGroup(children: [
          if (k.isCar)
            dateRow(
              context.l10n.vehicleInspection,
              v.inspectionDue,
              Icons.fact_check_outlined,
              action: canEdit ? context.l10n.vehicleInspectionDoneAction : null,
              onAction: canEdit ? () => showInspectionForm(context, v) : null,
            ),
          if (k.isCar) dateRow(context.l10n.vehicleRoadFee, v.roadFeeDue, Icons.add_road_rounded),
          dateRow(context.l10n.vehicleInsurance, v.insuranceDue, Icons.verified_user_outlined),
        ]),
        if (k.electric) ...[
          HubGap.md,
          SectionHeader(title: context.l10n.vehicleBattery),
          HubGap.xs,
          HubListGroup(children: [
            if (v.rentsBattery) ...[
              Builder(builder: (ctx) {
                final canPay = state.canPayBatteryRent(v, now: today);
                final isLockedThisMonth =
                    canFinance && state.isBatteryRentPaidForMonth(v, now: today);
                final unlockDate = rentDue ?? DateTime(today.year, today.month + 1, 1);
                final lockMsg = ctx.l10n.taskLockedUntilDueDate(
                  formatDdMm(DateTime(unlockDate.year, unlockDate.month, 1)),
                );
                return HubListRow(
                  icon: Icons.battery_charging_full_rounded,
                  iconColor: rentDue == null
                      ? AppTheme.muted(ctx)
                      : _dueColor(ctx, daysBetween(today, rentDue), soon: 5),
                  title: ctx.l10n.vehicleBatteryRentLine(state.maskedVnd(v.batteryRent)),
                  subtitle: rentDue == null
                      ? ''
                      : ctx.l10n.vehicleRentDueLine(formatDdMmYyyy(rentDue), '${v.batteryRentDay}'),
                  trailing: canPay
                      ? TextButton(
                          onPressed: () => _payRent(ctx, state, v),
                          child: Text(ctx.l10n.commonPaid),
                        )
                      : isLockedThisMonth
                          ? Tooltip(
                              message: lockMsg,
                              child: IconButton(
                                icon: Icon(
                                  Icons.lock_outline_rounded,
                                  size: 18,
                                  color: AppTheme.muted(ctx),
                                ),
                                onPressed: () => showHubSnackBar(
                                  ctx,
                                  lockMsg,
                                  icon: Icons.lock_outline_rounded,
                                ),
                              ),
                            )
                          : null,
                );
              }),
            ] else
              dateRow(context.l10n.vehicleBatteryWarranty, v.batteryWarrantyUntil, Icons.battery_full_rounded),
            if (!v.rentsBattery && v.batteryWarrantyKm > 0)
              HubListRow(
                icon: Icons.route_outlined,
                iconColor: v.odometerKm >= v.batteryWarrantyKm
                    ? HubColors.danger(context).fg
                    : HubColors.success(context).fg,
                title: context.l10n.vehicleBatteryWarrantyKm(_km(v.batteryWarrantyKm)),
                meta: v.odometerKm >= v.batteryWarrantyKm
                    ? context.l10n.vehiclePassed
                    : context.l10n.vehicleKmLeft(_km(v.batteryWarrantyKm - v.odometerKm)),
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
              title: v.batteryHealth == 0
                  ? context.l10n.vehicleBatteryHealthUnset
                  : context.l10n.vehicleBatteryHealthLine('${v.batteryHealth}'),
              subtitle: v.batteryCheckedDate.isEmpty ? '' : context.l10n.vehicleRecordedOn(v.batteryCheckedDate),
              meta: v.batteryHealth > 0 && v.batteryHealth < 70 ? context.l10n.vehicleCheckBattery : null,
              trailing: canEdit
                  ? TextButton(
                      onPressed: () => _editBatteryHealth(context, state, v),
                      child: Text(context.l10n.commonLog),
                    )
                  : null,
            ),
          ]),
        ],
        if (next.isNotEmpty) ...[
          HubGap.md,
          SectionHeader(title: context.l10n.vehicleNextService),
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
                title: vehicleServiceLabel(n.log.kind, context.l10n),
                subtitle: _nextLine(context.l10n, n.log),
                meta: FamilyHubState.serviceDueText(n.log, n.kmLeft, n.daysLeft),
              ),
          ]),
        ],
        HubGap.md,
        SectionHeader(title: context.l10n.vehicleLogTitle(logs.length)),
        HubGap.xs,
        if (logs.isEmpty)
          Text(context.l10n.vehicleLogEmpty, style: HubText.bodySmall(context))
        else
          HubPaged<MaintenanceLog>(
            items: logs,
            builder: (context, visible) => HubListGroup(children: [
                  for (final m in visible)
                    Builder(builder: (_) {
                      final canDeleteLog =
                          canEdit && (m.expenseId == null || canFinance);
                      return HubListRow(
                        icon: switch (m.kind) {
                          'Đăng kiểm' => Icons.fact_check_outlined, // l10n-ignore: saved value
                          'Sạc điện' => Icons.ev_station_rounded, // l10n-ignore: saved value
                          'Thuê pin' => Icons.battery_charging_full_rounded, // l10n-ignore: saved value
                          'Sửa chữa' => Icons.handyman_outlined, // l10n-ignore: saved value
                          _ => Icons.build_outlined,
                        },
                        iconColor: AppTheme.muted(context),
                        title: vehicleServiceLabel(m.kind, context.l10n),
                        subtitle: [
                          m.date,
                          if (m.km > 0 && m.isService) '${_km(m.km)} km',
                          if (m.note.isNotEmpty) m.note,
                        ].join(' · '),
                        meta: m.cost > 0 ? state.maskedVnd(m.cost) : null,
                        onTap: () => _logDetail(
                          context,
                          state,
                          v,
                          m,
                          canDelete: canDeleteLog,
                        ),
                        swipeId: 'maint-${m.id}',
                        swipeLeft: canDeleteLog
                            ? hubSwipeDelete(
                                context,
                                state: state,
                                message: context.l10n.commonDeleted,
                                delete: () => state.removeMaintenance(m.id),
                              )
                            : null,
                      );
                    }),
                ]),
              ),
          ],
        );
  }

  void _logDetail(
    BuildContext context,
    FamilyHubState state,
    VehicleRecord v,
    MaintenanceLog m, {
    required bool canDelete,
  }) {
    final t = context.l10n;
    showHubDetailSheet(
      context,
      icon: Icons.build_outlined,
      accent: AppTheme.accentIndigo,
      title: vehicleServiceLabel(m.kind, context.l10n),
      subtitle: v.name,
      lines: [
        HubDetailLine(Icons.event_outlined, t.commonDate, m.date),
        if (m.km > 0) HubDetailLine(Icons.speed_rounded, t.vehicleAtKm, '${_km(m.km)} km'),
        if (m.nextKm > 0) HubDetailLine(Icons.flag_outlined, t.vehicleNextTime, '${_km(m.nextKm)} km'),
        if (m.nextDate.isNotEmpty) HubDetailLine(Icons.event_repeat_outlined, t.vehicleOrDate, m.nextDate),
        if (m.cost > 0)
          HubDetailLine(Icons.payments_outlined, t.commonCost, state.maskedVnd(m.cost)),
      ],
      note: m.note.isEmpty ? null : m.note,
      deleteLabel: t.vehicleRemoveFromLog,
      onDelete: canDelete
          ? () => deleteWithUndo(context,
              state: state, message: t.commonDeleted, delete: () => state.removeMaintenance(m.id))
          : null,
    );
  }

  Future<void> _editOdo(BuildContext context, FamilyHubState state, VehicleRecord v) async {
    if (!state.canEditAssets(v.spaceOwner)) return;
    final ctrl = TextEditingController(text: v.odometerKm > 0 ? '${v.odometerKm}' : '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.vehicleOdometerTitle),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(suffixText: 'km'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.l10n.commonCancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.l10n.commonSave)),
        ],
      ),
    );
    final km = parseDigits(ctrl.text);
    if (ok != true || km <= 0 || !context.mounted) return;
    final warn = state.odometerCheck(v.id, km);
    if (warn != null &&
        !await showHubDialog(
            context: context,
            title: context.l10n.vehicleOdometerCheckTitle,
            message: warn,
            confirmLabel: context.l10n.vehicleSaveAnyway)) {
      return;
    }
    state.setOdometer(v.id, km);
  }

  Future<void> _editBatteryHealth(BuildContext context, FamilyHubState state, VehicleRecord v) async {
    if (!state.canEditAssets(v.spaceOwner)) return;
    final ctrl = TextEditingController(text: v.batteryHealth > 0 ? '${v.batteryHealth}' : '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.vehicleBatteryHealth),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            suffixText: '%',
            helperText: context.l10n.vehicleBatteryHealthHint,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.l10n.commonCancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.l10n.commonSave)),
        ],
      ),
    );
    final p = parseDigits(ctrl.text);
    if (ok == true && p > 0 && p <= 100) state.setBatteryHealth(v.id, p);
  }

  Future<void> _payRent(BuildContext context, FamilyHubState state, VehicleRecord v) async {
    if (!state.canPayBatteryRent(v)) return;
    var toFinance = state.canEditFinance(v.spaceOwner);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(ctx.l10n.vehicleRentPaidTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Builder(builder: (_) {
                final due = state.batteryRentDue(v);
                final amount = formatVnd(v.batteryRent);
                return Text(due == null
                    ? ctx.l10n.vehicleRentPaidFor(amount, v.name)
                    : ctx.l10n.vehicleRentPaidForMonth(amount, v.name, '${due.month}/${due.year}'));
              }),
              if (state.canEditFinance(v.spaceOwner))
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: toFinance,
                  onChanged: (x) => setD(() => toFinance = x),
                  title: Text(ctx.l10n.commonLogToMoney),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.l10n.commonCancel)),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.l10n.commonDone)),
          ],
        ),
      ),
    );
    if (ok == true) {
      final month = state.payBatteryRent(v.id, toFinance: toFinance);
      if (context.mounted && month != null) {
        showHubSnackBar(context, context.l10n.vehicleRentLogged(month));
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
  if (!state.canEditAssets(space)) return Future.value();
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

  final t = context.l10n;
  return openFullScreenForm(
    context: context,
    title: existing == null ? t.vehicleAdd : t.vehicleEdit,
    accentColor: AppTheme.accentSky,
    deleteLabel: t.vehicleDelete,
    onDelete: existing == null ? null : () => state.removeVehicle(existing.id),
    onSave: (pageCtx, _) {
      final k = vehicleKindOf(kind);
      if (kind.isEmpty || nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, t.vehicleNeedKindAndName);
        return false;
      }
      if (k.needsPlate && plateCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, t.vehicleNeedPlate);
        return false;
      }
      final dup = state.vehicleWithPlate(plateCtrl.text, exceptId: existing?.id);
      if (dup != null) {
        showHubSnackBar(pageCtx, t.vehiclePlateTaken(dup.name));
        return false;
      }
      final rent = k.electric && rents ? parseMoney(rentCtrl.text) : 0;
      if (k.electric && rents && rent <= 0) {
        showHubSnackBar(pageCtx, t.vehicleNeedRent);
        return false;
      }
      final v = VehicleRecord(
        id: existing?.id ??
            state.newUniqueId('veh', state.vehicles.map((x) => x.id)),
        name: nameCtrl.text.trim(),
        plate: plateCtrl.text.trim(),
        driver: driverIds.isEmpty ? '' : state.resolveMemberName(driverIds.first, driverName),
        driverId: driverIds.isEmpty ? null : driverIds.first,
        odometerKm: parseDigits(odoCtrl.text),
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
        batteryWarrantyKm: k.electric && rent == 0 ? parseDigits(warrantyKmCtrl.text) : 0,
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
          title: t.vehicleSection,
          children: [
            HubChoiceChips<String>(
              label: t.vehicleKind,
              value: kind,
              options: [for (final x in vehicleKinds) HubSelectOption(value: x.id, label: x.label)],
              onChanged: (x) => setForm(() => kind = x),
            ),
            HubGap.sm,
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: t.vehicleName),
            ),
            HubGap.sm,
            TextField(
              controller: plateCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: k != null && !k.needsPlate ? t.vehiclePlateOptional : t.vehiclePlate,
              ),
            ),
            HubGap.sm,
            HubMemberPicker(
              state: state,
              space: space,
              label: t.vehicleMainDriver,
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
              decoration: InputDecoration(labelText: t.vehicleOdometerField, suffixText: 'km'),
            ),
          ],
        ),
        if (k != null) ...[
          HubGap.md,
          HubFormSection(
            title: t.vehiclePapers,
            children: [
              if (k.isCar) ...[
                HubDatePickerField(
                  label: t.vehicleInspectionDue,
                  value: insp,
                  allowClear: true,
                  onChanged: (x) => setForm(() => insp = x),
                ),
                HubGap.sm,
                HubDatePickerField(
                  label: t.vehicleRoadFeeDue,
                  value: road,
                  allowClear: true,
                  onChanged: (x) => setForm(() => road = x),
                ),
                HubGap.sm,
              ],
              HubDatePickerField(
                label: t.vehicleInsuranceDue,
                value: ins,
                allowClear: true,
                onChanged: (x) => setForm(() => ins = x),
              ),
            ],
          ),
          if (k.electric) ...[
            HubGap.md,
            HubFormSection(
              title: t.vehicleBattery,
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: rents,
                  onChanged: (x) => setForm(() => rents = x),
                  title: Text(t.vehicleRentsBattery),
                  subtitle: Text(t.vehicleRentsBatteryHint),
                ),
                if (rents) ...[
                  TextField(
                    controller: rentCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: t.vehicleRentPerMonth, suffixText: vndSign),
                  ),
                  HubGap.sm,
                  DropdownButtonFormField<int>(
                    initialValue: rentDay,
                    decoration: InputDecoration(labelText: t.vehicleRentDay),
                    items: [
                      for (var d = 1; d <= 28; d++) DropdownMenuItem(value: d, child: Text(t.financeBillDueDay(d))),
                    ],
                    onChanged: (x) => setForm(() => rentDay = x ?? 1),
                  ),
                ] else ...[
                  HubDatePickerField(
                    label: t.vehicleWarrantyUntil,
                    value: warranty,
                    allowClear: true,
                    onChanged: (x) => setForm(() => warranty = x),
                  ),
                  HubGap.sm,
                  TextField(
                    controller: warrantyKmCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: t.vehicleWarrantyKmField,
                      suffixText: 'km',
                      helperText: t.vehicleWarrantyHint,
                    ),
                  ),
                ],
              ],
            ),
          ],
          HubGap.md,
          HubFormSection(
            title: t.commonNote,
            children: [
              TextField(
                controller: noteCtrl,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: t.vehicleNoteHint,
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
  if (!state.canEditAssets(v.spaceOwner)) return Future.value();
  final canFinance = state.canEditFinance(v.spaceOwner);
  final k = v.kindInfo;
  final kinds = [
    ...k.services.keys,
    'Sửa chữa', // l10n-ignore: saved value
    if (k.electric) 'Sạc điện', // l10n-ignore: saved value
  ];
  var kind = kinds.first;
  final kmCtrl = TextEditingController(text: v.odometerKm > 0 ? '${v.odometerKm}' : '');
  final nextCtrl = TextEditingController();
  final costCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  var toFinance = canFinance;
  final t = context.l10n;
  return openFullScreenForm(
    context: context,
    title: t.vehicleLogAction,
    onSave: (pageCtx, _) async {
      final km = kind == 'Sạc điện' ? 0 : parseDigits(kmCtrl.text); // l10n-ignore: saved value
      final cost = parseMoney(costCtrl.text);
      if (kind == 'Sạc điện' && cost <= 0) { // l10n-ignore: saved value
        showHubSnackBar(pageCtx, t.vehicleNeedChargeCost);
        return false;
      }
      final gap = k.services[kind];
      if (gap != null && gap.km > 0 && km <= 0) {
        showHubSnackBar(pageCtx, t.vehicleNeedKmAtService);
        return false;
      }
      final next0 = parseDigits(nextCtrl.text);
      if (next0 > 0 && next0 <= km) {
        showHubSnackBar(pageCtx, t.vehicleNextMustBeHigher);
        return false;
      }
      final warn = state.odometerCheck(v.id, km);
      if (warn != null &&
          !await showHubDialog(
              context: pageCtx,
              title: t.vehicleOdometerCheckTitle,
              message: warn,
              confirmLabel: t.vehicleSaveAnyway)) {
        return false;
      }
      final next = parseDigits(nextCtrl.text);
      state.addMaintenance(
        vehicleId: v.id,
        kind: kind,
        km: km,
        nextKm: next > 0 ? next : null,
        cost: cost,
        note: noteCtrl.text.trim(),
        toFinance: canFinance && toFinance,
      );
      return true;
    },
    builder: (ctx, setForm) {
      final km = parseDigits(kmCtrl.text);
      final gap = k.services[kind];
      final isService = gap != null;
      return [
        HubFormSection(
          title: v.name,
          children: [
            HubChoiceChips<String>(
              label: t.vehicleWhatJob,
              value: kind,
              options: [for (final x in kinds) HubSelectOption(value: x, label: vehicleServiceLabel(x, t))],
              onChanged: (x) => setForm(() => kind = x),
            ),
            HubGap.sm,
            if (kind != 'Sạc điện') ...[ // l10n-ignore: saved value
              TextField(
                controller: kmCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => setForm(() {}),
                decoration: InputDecoration(labelText: t.vehicleKmAtService, suffixText: 'km'),
              ),
              HubGap.sm,
            ],
            if (isService && gap.km > 0) ...[
              TextField(
                controller: nextCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: t.vehicleNextKmField,
                  suffixText: 'km',
                  helperText: km <= 0
                      ? null
                      : gap.months > 0
                          ? t.vehicleNextAutoOrMonths(_km(km + gap.km), gap.months)
                          : t.vehicleNextAuto(_km(km + gap.km)),
                ),
              ),
              HubGap.sm,
            ],
            if (isService && gap.km == 0 && gap.months > 0) ...[
              Text(t.vehicleNextInMonths(gap.months), style: HubText.caption(ctx)),
              HubGap.sm,
            ],
            TextField(
              controller: costCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: t.commonCost, suffixText: vndSign),
            ),
            if (canFinance)
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: toFinance,
                onChanged: (x) => setForm(() => toFinance = x),
                title: Text(t.commonLogToMoney),
                subtitle: Text(t.vehicleToCategory(vehicleExpenseCategory)),
              ),
            TextField(
              controller: noteCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: t.vehicleLogNoteHint),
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
  if (!state.canEditAssets(v.spaceOwner)) return Future.value();
  final canFinance = state.canEditFinance(v.spaceOwner);
  var next = '';
  final costCtrl = TextEditingController();
  var toFinance = canFinance;
  final t = context.l10n;
  return openFullScreenForm(
    context: context,
    title: t.vehicleInspectionDoneTitle,
    onSave: (pageCtx, _) {
      final d = parseDdMmYyyy(next);
      if (d == null) {
        showHubSnackBar(pageCtx, t.vehicleNeedNewInspection);
        return false;
      }
      state.recordInspection(
        v.id,
        nextDue: d,
        cost: parseMoney(costCtrl.text),
        toFinance: canFinance && toFinance,
      );
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: v.name,
        children: [
          HubDatePickerField(
            label: t.vehicleNewInspectionDue,
            value: next,
            firstDate: hubNow(),
            onChanged: (x) => setForm(() => next = x),
          ),
          HubGap.sm,
          TextField(
            controller: costCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: t.vehicleInspectionFee, suffixText: vndSign),
          ),
          if (canFinance)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: toFinance,
              onChanged: (x) => setForm(() => toFinance = x),
              title: Text(t.commonLogToMoney),
            ),
        ],
      ),
    ],
  );
}
