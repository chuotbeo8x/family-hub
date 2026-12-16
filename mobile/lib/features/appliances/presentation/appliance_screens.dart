import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/media/media_pick_helper.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_remote_image.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';

// Gia dụng & thợ (DEC-014): each appliance has its warranty (reminded a
// month ahead), the trusted repairer one tap away, photos of the warranty
// card, a periodic care (vệ sinh điều hoà, thay lõi lọc…) and the repair
// history with what each one cost.

class AppliancesView extends StatefulWidget {
  final bool embedded;
  const AppliancesView({super.key, this.embedded = false});

  @override
  State<AppliancesView> createState() => _AppliancesViewState();
}

class _AppliancesViewState extends State<AppliancesView> {
  String? _selectedApplianceId;

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final list = state.appliances;
    final due = state.applianceDeadlines();
    final today = hubToday();
    final selectedAppliance =
        list.where((a) => a.id == _selectedApplianceId).firstOrNull ?? list.firstOrNull;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        final canEdit = state.canEditAssets(AppSpace.family);
        final isWide = availableWidth >= HubBreakpoints.expanded;
        final isSplit = !widget.embedded && isWide;
        final showFab = canEdit && !widget.embedded && !isWide;
        final showInlineAdd = canEdit && (widget.embedded || isWide);

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: showFab
              ? FloatingActionButton.extended(
                  icon: const Icon(Icons.add_rounded),
                  label: Text(context.l10n.applianceAdd),
                  onPressed: () => showApplianceForm(context),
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
                      label: hubButtonLabel(listCtx.l10n.applianceAdd),
                      onPressed: () => showApplianceForm(listCtx),
                    ),
                  ),
                  HubGap.sm,
                ],
                if (due.isNotEmpty) ...[
                  SectionHeader(title: listCtx.l10n.commonDueSoonCount(due.length)),
                  HubGap.xs,
                  HubListGroup(children: [
                    for (final d in due)
                      HubListRow(
                        icon: d.kind == 'warranty'
                            ? Icons.verified_user_outlined
                            : Icons.cleaning_services_outlined,
                        iconColor: d.daysLeft < 0
                            ? HubColors.danger(listCtx).fg
                            : HubColors.warning(listCtx).fg,
                        title: '${d.what}: ${d.assetName}',
                        subtitle: FamilyHubState.deadlineText(d),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: split
                            ? () => setState(() => _selectedApplianceId = d.assetId)
                            : () => openAppliance(listCtx, d.assetId),
                      ),
                  ]),
                  HubGap.md,
                ],
                SectionHeader(title: listCtx.l10n.applianceListTitle(list.length)),
                HubGap.xs,
                if (list.isEmpty)
                  HubEmptyState(
                    icon: Icons.kitchen_outlined,
                    title: listCtx.l10n.applianceNone,
                    subtitle: listCtx.l10n.applianceNoneHint,
                  )
                else
                  HubPaged<HomeAppliance>(
                    items: list,
                    builder: (context, visible) => HubListGroup(children: [
                      for (final a in visible)
                        Builder(builder: (_) {
                          final w = parseDdMmYyyy(a.warrantyUntil);
                          final inWarranty = w != null && !w.isBefore(today);
                          final isSelected = split && selectedAppliance?.id == a.id;
                          return HubListRow(
                            icon: Icons.kitchen_outlined,
                            iconColor: AppTheme.royalIndigo,
                            title: a.name,
                            subtitle: [
                              if (a.brand.isNotEmpty) a.brand,
                              if (w != null)
                                inWarranty
                                    ? context.l10n.applianceWarrantyUntil(a.warrantyUntil)
                                    : context.l10n.applianceWarrantyEnded,
                            ].join(' · '),
                            meta: a.repairerName.isEmpty ? null : context.l10n.applianceRepairerLine(a.repairerName),
                            highlight: isSelected
                                ? HubColors.accent(context, AppTheme.royalIndigo)
                                : null,
                            trailing: a.repairerPhone.isEmpty
                                ? (split ? const Icon(Icons.chevron_right_rounded) : null)
                                : _callButton(context, a.repairerPhone),
                            onTap: split
                                ? () => setState(() => _selectedApplianceId = a.id)
                                : () => openAppliance(context, a.id),
                          );
                        }),
                    ]),
                  ),
              ],
            ),
            detailPane: isSplit
                ? (selectedAppliance == null
                    ? HubEmptyState(
                        icon: Icons.kitchen_outlined,
                        color: AppTheme.royalIndigo,
                        title: context.l10n.applianceNone,
                        subtitle: context.l10n.applianceNoneHint,
                        actionLabel: canEdit ? context.l10n.applianceAdd : null,
                        onAction:
                            canEdit ? () => showApplianceForm(context) : null,
                      )
                    : ApplianceDetailBody(
                        key: ValueKey(selectedAppliance.id),
                        applianceId: selectedAppliance.id,
                        embeddedInSplit: true,
                      ))
                : null,
          ),
        );
      },
    );
  }
}

Future<void> openAppliance(BuildContext context, String id) =>
    openHubItemDetail<void>(context, (_) => ApplianceDetailScreen(applianceId: id));

class ApplianceDetailScreen extends StatelessWidget {
  final String applianceId;
  const ApplianceDetailScreen({super.key, required this.applianceId});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final a = state.applianceById(applianceId);
    if (a == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Navigator.of(context).maybePop();
      });
      return Scaffold(appBar: AppBar());
    }
    final canEdit = state.canEditAssets(AppSpace.family);
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        leading: hubDetailLeading(context),
        title: Text(a.name),
        actions: [
          if (canEdit)
            IconButton(
              tooltip: context.l10n.applianceEdit,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => showApplianceForm(context, existing: a),
            ),
        ],
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.handyman_outlined),
              label: Text(context.l10n.applianceLogRepair),
              onPressed: () => showRepairForm(context, a),
            )
          : null,
      body: ApplianceDetailBody(applianceId: applianceId),
    );
  }
}

class ApplianceDetailBody extends StatelessWidget {
  final String applianceId;
  final bool embeddedInSplit;
  const ApplianceDetailBody({
    super.key,
    required this.applianceId,
    this.embeddedInSplit = false,
  });

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final a = state.applianceById(applianceId);
    if (a == null) {
      return const SizedBox.shrink();
    }
    final canEdit = state.canEditAssets(AppSpace.family);
    final canFinance = state.canEditFinance(AppSpace.family);
    final today = hubToday();
    final w = parseDdMmYyyy(a.warrantyUntil);
    final wLeft = w == null ? null : daysBetween(today, w);
    final care = state.nextCareDate(a);
    final careLeft = care == null ? null : daysBetween(today, care);
    final repairs = state.repairsFor(a.id);
    final total = state.applianceCostTotal(a.id);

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
                    const SoftIconBadge(icon: Icons.kitchen_outlined, color: AppTheme.royalIndigo, size: 42),
                    HubGap.sm,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(a.name, style: HubText.heading(context)),
                          if (a.brand.isNotEmpty)
                            Text(a.brand, style: HubText.caption(context)),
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
                        icon: const Icon(Icons.handyman_outlined, size: 18),
                        label: hubButtonLabel(context.l10n.applianceLogRepair),
                        onPressed: () => showRepairForm(context, a),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: hubButtonLabel(context.l10n.applianceEdit),
                        onPressed: () => showApplianceForm(context, existing: a),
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
          if (a.brand.isNotEmpty || a.boughtDate.isNotEmpty)
            HubListRow(
              icon: Icons.kitchen_outlined,
              iconColor: AppTheme.royalIndigo,
              title: a.brand.isEmpty ? a.name : a.brand,
              subtitle: a.boughtDate.isEmpty ? '' : context.l10n.applianceBoughtOn(a.boughtDate),
            ),
          HubListRow(
            icon: Icons.verified_user_outlined,
            iconColor: wLeft == null
                ? AppTheme.muted(context)
                : wLeft < 0
                    ? AppTheme.muted(context)
                    : wLeft <= 30
                        ? HubColors.warning(context).fg
                        : HubColors.success(context).fg,
            title: w == null
                ? context.l10n.applianceNoWarranty
                : (wLeft! < 0
                    ? context.l10n.applianceWarrantyEnded
                    : context.l10n.applianceWarrantyUntil(a.warrantyUntil)),
            meta: wLeft == null || wLeft < 0 ? null : context.l10n.commonDaysLeft(wLeft),
          ),
          if (a.repairerName.isNotEmpty || a.repairerPhone.isNotEmpty)
            HubListRow(
              icon: Icons.engineering_outlined,
              iconColor: AppTheme.accentTeal,
              title: a.repairerName.isEmpty ? context.l10n.applianceRepairer : a.repairerName,
              subtitle: a.repairerPhone,
              trailing: a.repairerPhone.isEmpty ? null : _callButton(context, a.repairerPhone),
            ),
          HubListRow(
            icon: Icons.payments_outlined,
            iconColor: AppTheme.primaryEmerald,
            title: context.l10n.applianceSpent,
            meta: state.maskedVnd(total),
          ),
        ]),
        if (a.careEveryMonths > 0) ...[
          HubGap.md,
          SectionHeader(title: context.l10n.applianceRegularCare),
          HubGap.xs,
          HubListGroup(children: [
            HubListRow(
              icon: Icons.cleaning_services_outlined,
              iconColor: careLeft == null
                  ? AppTheme.muted(context)
                  : careLeft < 0
                      ? HubColors.danger(context).fg
                      : careLeft <= 7
                          ? HubColors.warning(context).fg
                          : HubColors.success(context).fg,
              title: context.l10n.applianceCareEvery(
                  a.careTask.isEmpty ? context.l10n.applianceDefaultCare : a.careTask, a.careEveryMonths),
              subtitle: [
                if (a.lastCareDate.isNotEmpty) context.l10n.applianceLastCare(a.lastCareDate),
                if (care != null) context.l10n.applianceNextCare(formatDdMmYyyy(care)),
              ].join(', '),
              trailing: canEdit
                  ? TextButton(
                      onPressed: () => showRepairForm(context, a, care: true),
                      child: Text(context.l10n.applianceDidIt),
                    )
                  : null,
            ),
          ]),
        ],
        HubGap.md,
        SectionHeader(title: context.l10n.appliancePhotos(a.photos.length)),
        HubGap.xs,
        _PhotoStrip(appliance: a),
        if (a.note.isNotEmpty) ...[
          HubGap.md,
          SectionHeader(title: context.l10n.commonNote),
          HubGap.xs,
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Text(a.note, style: HubText.bodySmall(context)),
          ),
        ],
        HubGap.md,
        SectionHeader(title: context.l10n.applianceHistory(repairs.length)),
        HubGap.xs,
        if (repairs.isEmpty)
          Text(context.l10n.applianceNoRepairs, style: HubText.bodySmall(context))
        else
          HubPaged<ApplianceRepair>(
            items: repairs,
            builder: (context, visible) => HubListGroup(children: [
              for (final r in visible)
                Builder(builder: (_) {
                  final canDeleteRepair =
                      canEdit && (r.expenseId == null || canFinance);
                  return HubListRow(
                    icon: r.isCare ? Icons.cleaning_services_outlined : Icons.handyman_outlined,
                    iconColor: AppTheme.muted(context),
                    title: r.issue,
                    subtitle: [r.date, if (r.repairer.isNotEmpty) r.repairer].join(' · '),
                    meta: r.cost > 0 ? state.maskedVnd(r.cost) : null,
                    onTap: () => showHubDetailSheet(
                      context,
                      icon: r.isCare ? Icons.cleaning_services_outlined : Icons.handyman_outlined,
                      accent: AppTheme.royalIndigo,
                      title: r.issue,
                      subtitle: a.name,
                      lines: [
                        HubDetailLine(Icons.event_outlined, context.l10n.commonDate, r.date),
                        if (r.repairer.isNotEmpty)
                          HubDetailLine(Icons.engineering_outlined, context.l10n.applianceWho, r.repairer),
                        if (r.cost > 0)
                          HubDetailLine(Icons.payments_outlined, context.l10n.commonCost, state.maskedVnd(r.cost)),
                      ],
                      note: r.note.isEmpty ? null : r.note,
                      deleteLabel: context.l10n.commonRemoveFromHistory,
                      onDelete: canDeleteRepair
                          ? () => deleteWithUndo(context,
                              state: state, message: context.l10n.commonDeleted, delete: () => state.removeApplianceRepair(r.id))
                          : null,
                    ),
                    swipeId: 'repair-${r.id}',
                    swipeLeft: canDeleteRepair
                        ? hubSwipeDelete(
                            context,
                            state: state,
                            message: context.l10n.commonDeleted,
                            delete: () => state.removeApplianceRepair(r.id),
                          )
                        : null,
                  );
                }),
            ]),
          ),
      ],
    );
  }
}

/// Small call icon at the end of a row (no filled circle).
IconButton _callButton(BuildContext context, String phone) => IconButton(
      tooltip: context.l10n.applianceCallRepairer,
      visualDensity: VisualDensity.compact,
      color: AppTheme.accentText(context, AppTheme.primaryEmerald),
      icon: const Icon(Icons.call_rounded, size: 20),
      onPressed: () {
        if (!PlatformCapabilities.canCallPhoneDirect) {
          showHubSnackBar(
            context,
            PlatformCapabilities.directCallPhoneNotice('', phone),
            icon: Icons.call_rounded,
          );
          return;
        }
        NativeActionsService.dialPhone(phone);
      },
    );

class _PhotoStrip extends StatelessWidget {
  final HomeAppliance appliance;
  const _PhotoStrip({required this.appliance});

  Future<void> _add(BuildContext context, ImageSource src) async {
    final state = FamilyHubScope.of(context);
    if (!state.canEditAssets(AppSpace.family)) return;
    final ref = await MediaPickHelper.pickAndStageImage(
      context,
      state: state,
      source: src,
      spaceScope: 'family',
      spaceId: state.cloudFamilyId,
      category: 'appliances',
      recordId: appliance.id,
      fieldName: 'photos',
    );
    if (ref == null) return;
    state.saveAppliance(appliance.copyWith(photos: [...appliance.photos, ref]));
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final canEdit = state.canEditAssets(AppSpace.family);
    return SizedBox(
      height: 96,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final p in appliance.photos)
            Padding(
              padding: const EdgeInsets.only(right: HubSpacing.xs),
              child: InkWell(
                borderRadius: HubRadius.smAll,
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => Dialog(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: HubRemoteImage(
                            pathOrRef: p,
                            fit: BoxFit.contain,
                            fallback: Padding(
                              padding: const EdgeInsets.all(HubSpacing.lg),
                              child: Text(ctx.l10n.commonCannotOpenImage),
                            ),
                          ),
                        ),
                        if (canEdit)
                          TextButton.icon(
                            style: TextButton.styleFrom(foregroundColor: HubColors.danger(ctx).fg),
                            icon: const Icon(Icons.delete_outline_rounded),
                            label: Text(ctx.l10n.applianceDeletePhoto),
                            onPressed: () {
                              state.saveAppliance(appliance.copyWith(
                                  photos: [...appliance.photos]..remove(p)));
                              Navigator.pop(ctx);
                            },
                          ),
                      ],
                    ),
                  ),
                ),
                child: HubRemoteImage(
                  pathOrRef: p,
                  width: 96,
                  height: 96,
                  fit: BoxFit.cover,
                  borderRadius: HubRadius.smAll,
                  fallback: Container(
                    width: 96,
                    height: 96,
                    color: AppTheme.subtleBg(context),
                    child: const Icon(Icons.broken_image_outlined),
                  ),
                ),
              ),
            ),
          if (canEdit) ...[
            _AddTile(icon: Icons.photo_camera_outlined, label: context.l10n.commonTakePhoto, onTap: () => _add(context, ImageSource.camera)),
            HubGap.xs,
            _AddTile(icon: Icons.photo_library_outlined, label: context.l10n.commonChoosePhoto, onTap: () => _add(context, ImageSource.gallery)),
          ],
        ],
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _AddTile({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: HubRadius.smAll,
        onTap: onTap,
        child: Container(
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            color: AppTheme.subtleBg(context),
            borderRadius: HubRadius.smAll,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: AppTheme.muted(context)),
              HubGap.xxs,
              Text(label, style: HubText.caption(context)),
            ],
          ),
        ),
      );
}

/// A repair, or the periodic care when [care] is true.
Future<void> showRepairForm(BuildContext context, HomeAppliance a, {bool care = false}) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditAssets(AppSpace.family)) return Future.value();
  final canFinance = state.canEditFinance(AppSpace.family);
  final issueCtrl =
      TextEditingController(text: care ? (a.careTask.isEmpty ? context.l10n.applianceDefaultCare : a.careTask) : '');
  final whoCtrl = TextEditingController(text: a.repairerName);
  final costCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  var date = formatDdMmYyyy(hubNow());
  var toFinance = canFinance;
  return openFullScreenForm(
    context: context,
    title: care ? context.l10n.applianceCareDone : context.l10n.applianceLogRepair,
    onSave: (pageCtx, _) {
      if (issueCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, care ? pageCtx.l10n.applianceNeedCareTask : pageCtx.l10n.applianceNeedIssue);
        return false;
      }
      state.addApplianceRepair(
        applianceId: a.id,
        issue: issueCtrl.text.trim(),
        repairer: whoCtrl.text.trim(),
        cost: parseMoney(costCtrl.text),
        note: noteCtrl.text.trim(),
        at: parseDdMmYyyy(date),
        isCare: care,
        toFinance: canFinance && toFinance,
      );
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: a.name,
        children: [
          TextField(
            controller: issueCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: care ? ctx.l10n.applianceTaskDone : ctx.l10n.applianceIssue),
          ),
          HubGap.sm,
          HubDatePickerField(
            label: ctx.l10n.commonDate,
            value: date,
            lastDate: hubNow(),
            onChanged: (x) => setForm(() => date = x),
          ),
          HubGap.sm,
          TextField(
            controller: whoCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: ctx.l10n.applianceWho),
          ),
          HubGap.sm,
          TextField(
            controller: costCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: ctx.l10n.commonCost, suffixText: vndSign),
          ),
          if (canFinance)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: toFinance,
              onChanged: (x) => setForm(() => toFinance = x),
              title: Text(ctx.l10n.commonLogToMoney),
            ),
          TextField(
            controller: noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.l10n.commonNote),
          ),
        ],
      ),
    ],
  );
}

Future<void> showApplianceForm(BuildContext context, {HomeAppliance? existing}) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditAssets(AppSpace.family)) return Future.value();
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final brandCtrl = TextEditingController(text: existing?.brand ?? '');
  final repName = TextEditingController(text: existing?.repairerName ?? '');
  final repPhone = TextEditingController(text: existing?.repairerPhone ?? '');
  final noteCtrl = TextEditingController(text: existing?.note ?? '');
  final careCtrl = TextEditingController(text: existing?.careTask ?? '');
  var bought = existing?.boughtDate ?? '';
  var warranty = existing?.warrantyUntil ?? '';
  var careMonths = existing?.careEveryMonths ?? 0;
  return openFullScreenForm(
    context: context,
    title: existing == null ? context.l10n.applianceAdd : context.l10n.applianceEdit,
    deleteLabel: context.l10n.applianceDelete,
    onDelete: existing == null ? null : () => state.removeAppliance(existing.id),
    onSave: (pageCtx, _) {
      if (nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.applianceNeedName);
        return false;
      }
      final b = parseDdMmYyyy(bought);
      final w = parseDdMmYyyy(warranty);
      if (b != null && w != null && w.isBefore(b)) {
        showHubSnackBar(pageCtx, pageCtx.l10n.applianceWarrantyBeforeBought);
        return false;
      }
      if (careMonths > 0 && careCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.applianceNeedCare);
        return false;
      }
      state.saveAppliance(HomeAppliance(
        id: existing?.id ??
            state.newUniqueId('ap', state.appliances.map((x) => x.id)),
        name: nameCtrl.text.trim(),
        brand: brandCtrl.text.trim(),
        boughtDate: bought,
        warrantyUntil: warranty,
        repairerName: repName.text.trim(),
        repairerPhone: repPhone.text.trim(),
        note: noteCtrl.text.trim(),
        photos: existing?.photos ?? const [],
        careEveryMonths: careMonths,
        careTask: careMonths > 0 ? careCtrl.text.trim() : '',
        lastCareDate: existing?.lastCareDate ?? '',
      ));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.applianceSection,
        children: [
          TextField(
            controller: nameCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.l10n.applianceName),
          ),
          HubGap.sm,
          TextField(
            controller: brandCtrl,
            decoration: InputDecoration(labelText: ctx.l10n.applianceBrand),
          ),
          HubGap.sm,
          HubDatePickerField(
            label: ctx.l10n.applianceBoughtDate,
            value: bought,
            allowClear: true,
            lastDate: hubNow(),
            onChanged: (x) => setForm(() => bought = x),
          ),
          HubGap.sm,
          HubDatePickerField(
            label: ctx.l10n.applianceWarrantyField,
            value: warranty,
            allowClear: true,
            onChanged: (x) => setForm(() => warranty = x),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: ctx.l10n.applianceRegularCare,
        children: [
          HubChoiceChips<int>(
            label: ctx.l10n.applianceHowOften,
            value: careMonths,
            options: [
              HubSelectOption(value: 0, label: ctx.l10n.commonNone),
              HubSelectOption(value: 3, label: ctx.l10n.applianceEveryMonths(3)),
              HubSelectOption(value: 6, label: ctx.l10n.applianceEveryMonths(6)),
              HubSelectOption(value: 12, label: ctx.l10n.applianceOneYear),
            ],
            onChanged: (x) => setForm(() => careMonths = x),
          ),
          if (careMonths > 0) ...[
            HubGap.sm,
            TextField(
              controller: careCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: ctx.l10n.applianceCareTask),
            ),
          ],
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: ctx.l10n.applianceRepairer,
        children: [
          TextField(
            controller: repName,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: ctx.l10n.applianceRepairerName),
          ),
          HubGap.sm,
          TextField(
            controller: repPhone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: ctx.l10n.commonPhoneNumber),
          ),
          HubGap.sm,
          TextField(
            controller: noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.l10n.commonNote),
          ),
        ],
      ),
    ],
  );
}
