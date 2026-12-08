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
import '../../../core/utils/hub_clock.dart';

// Gia dụng & thợ (DEC-014): each appliance has its warranty (reminded a
// month ahead), the trusted repairer one tap away, photos of the warranty
// card, a periodic care (vệ sinh điều hoà, thay lõi lọc…) and the repair
// history with what each one cost.

int _digits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
String _dmy(DateTime d) => FamilyHubState.formatDdMmYyyy(d);

DateTime _today() {
  final n = hubNow();
  return DateTime(n.year, n.month, n.day);
}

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
    final today = _today();
    final selectedAppliance =
        list.where((a) => a.id == _selectedApplianceId).firstOrNull ?? list.firstOrNull;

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
                  label: const Text('Thêm thiết bị'),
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
                      label: hubButtonLabel('Thêm thiết bị'),
                      onPressed: () => showApplianceForm(listCtx),
                    ),
                  ),
                  HubGap.sm,
                ],
                if (due.isNotEmpty) ...[
                  SectionHeader(title: 'Sắp đến hạn (${due.length})'),
                  HubGap.xs,
                  HubListGroup(children: [
                    for (final d in due)
                      HubListRow(
                        icon: d.what == 'Hết bảo hành'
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
                SectionHeader(title: 'Thiết bị (${list.length})'),
                HubGap.xs,
                if (list.isEmpty)
                  const HubEmptyState(
                    icon: Icons.kitchen_outlined,
                    title: 'Chưa có thiết bị nào',
                    subtitle: 'Thêm để nhớ hạn bảo hành, lịch vệ sinh và số thợ quen.',
                  )
                else
                  HubPaged<HomeAppliance>(
                    items: list,
                    builder: (context, visible) => HubListGroup(children: [
                      for (final a in visible)
                        Builder(builder: (_) {
                          final w = FamilyHubState.parseDdMmYyyy(a.warrantyUntil);
                          final inWarranty = w != null && !w.isBefore(today);
                          final isSelected = split && selectedAppliance?.id == a.id;
                          return HubListRow(
                            icon: Icons.kitchen_outlined,
                            iconColor: AppTheme.royalIndigo,
                            title: a.name,
                            subtitle: [
                              if (a.brand.isNotEmpty) a.brand,
                              if (w != null) inWarranty ? 'Bảo hành tới ${a.warrantyUntil}' : 'Hết bảo hành',
                            ].join(' · '),
                            meta: a.repairerName.isEmpty ? null : 'Thợ: ${a.repairerName}',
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
                        title: 'Chưa có thiết bị nào',
                        subtitle: 'Thêm để nhớ hạn bảo hành, lịch vệ sinh và số thợ quen.',
                        actionLabel: 'Thêm thiết bị',
                        onAction: () => showApplianceForm(context),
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
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        leading: hubDetailLeading(context),
        title: Text(a.name),
        actions: [
          IconButton(
            tooltip: 'Sửa thiết bị',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => showApplianceForm(context, existing: a),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.handyman_outlined),
        label: const Text('Ghi sửa chữa'),
        onPressed: () => showRepairForm(context, a),
      ),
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
    final today = _today();
    final w = FamilyHubState.parseDdMmYyyy(a.warrantyUntil);
    final wLeft = w?.difference(today).inDays;
    final care = state.nextCareDate(a);
    final careLeft = care?.difference(today).inDays;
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
                HubGap.sm,
                Wrap(
                  spacing: HubSpacing.xs,
                  runSpacing: HubSpacing.xs,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.handyman_outlined, size: 18),
                      label: hubButtonLabel('Ghi sửa chữa'),
                      onPressed: () => showRepairForm(context, a),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: hubButtonLabel('Sửa thiết bị'),
                      onPressed: () => showApplianceForm(context, existing: a),
                    ),
                  ],
                ),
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
              subtitle: a.boughtDate.isEmpty ? '' : 'Mua ngày ${a.boughtDate}',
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
            title: w == null ? 'Bảo hành: chưa nhập' : (wLeft! < 0 ? 'Hết bảo hành' : 'Bảo hành tới ${a.warrantyUntil}'),
            meta: wLeft == null || wLeft < 0 ? null : 'Còn $wLeft ngày',
          ),
          if (a.repairerName.isNotEmpty || a.repairerPhone.isNotEmpty)
            HubListRow(
              icon: Icons.engineering_outlined,
              iconColor: AppTheme.accentTeal,
              title: a.repairerName.isEmpty ? 'Thợ quen' : a.repairerName,
              subtitle: a.repairerPhone,
              trailing: a.repairerPhone.isEmpty ? null : _callButton(context, a.repairerPhone),
            ),
          HubListRow(
            icon: Icons.payments_outlined,
            iconColor: AppTheme.primaryEmerald,
            title: 'Đã tốn cho sửa chữa, bảo dưỡng',
            meta: state.maskMoney('${formatVndDigits(total)} đ'),
          ),
        ]),
        if (a.careEveryMonths > 0) ...[
          HubGap.md,
          const SectionHeader(title: 'Việc định kỳ'),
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
              title: '${a.careTask.isEmpty ? 'Bảo dưỡng' : a.careTask} mỗi ${a.careEveryMonths} tháng',
              subtitle: [
                if (a.lastCareDate.isNotEmpty) 'Lần trước ${a.lastCareDate}',
                if (care != null) 'lần tới ${_dmy(care)}',
              ].join(', '),
              trailing: TextButton(
                onPressed: () => showRepairForm(context, a, care: true),
                child: const Text('Đã làm'),
              ),
            ),
          ]),
        ],
        HubGap.md,
        SectionHeader(title: 'Phiếu bảo hành, hoá đơn (${a.photos.length})'),
        HubGap.xs,
        _PhotoStrip(appliance: a),
        if (a.note.isNotEmpty) ...[
          HubGap.md,
          const SectionHeader(title: 'Ghi chú'),
          HubGap.xs,
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Text(a.note, style: HubText.bodySmall(context)),
          ),
        ],
        HubGap.md,
        SectionHeader(title: 'Lịch sử (${repairs.length})'),
        HubGap.xs,
        if (repairs.isEmpty)
          Text('Chưa sửa lần nào.', style: HubText.bodySmall(context))
        else
          HubPaged<ApplianceRepair>(
            items: repairs,
            builder: (context, visible) => HubListGroup(children: [
              for (final r in visible)
                HubListRow(
                  icon: r.isCare ? Icons.cleaning_services_outlined : Icons.handyman_outlined,
                  iconColor: AppTheme.muted(context),
                  title: r.issue,
                  subtitle: [r.date, if (r.repairer.isNotEmpty) r.repairer].join(' · '),
                  meta: r.cost > 0 ? state.maskMoney('${formatVndDigits(r.cost)} đ') : null,
                  onTap: () => showHubDetailSheet(
                    context,
                    icon: r.isCare ? Icons.cleaning_services_outlined : Icons.handyman_outlined,
                    accent: AppTheme.royalIndigo,
                    title: r.issue,
                    subtitle: a.name,
                    lines: [
                      HubDetailLine(Icons.event_outlined, 'Ngày', r.date),
                      if (r.repairer.isNotEmpty) HubDetailLine(Icons.engineering_outlined, 'Ai làm', r.repairer),
                      if (r.cost > 0)
                        HubDetailLine(Icons.payments_outlined, 'Chi phí', state.maskMoney('${formatVndDigits(r.cost)} đ')),
                    ],
                    note: r.note.isEmpty ? null : r.note,
                    deleteLabel: 'Xoá khỏi lịch sử',
                    onDelete: () => deleteWithUndo(context,
                        state: state, message: 'Đã xoá.', delete: () => state.removeApplianceRepair(r.id)),
                  ),
                ),
            ]),
          ),
      ],
    );
  }
}

/// Small call icon at the end of a row (no filled circle).
IconButton _callButton(BuildContext context, String phone) => IconButton(
      tooltip: 'Gọi thợ',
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
                            fallback: const Padding(
                              padding: EdgeInsets.all(HubSpacing.lg),
                              child: Text('Không mở được ảnh.'),
                            ),
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: HubColors.danger(ctx).fg),
                          icon: const Icon(Icons.delete_outline_rounded),
                          label: const Text('Xoá ảnh'),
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
          _AddTile(icon: Icons.photo_camera_outlined, label: 'Chụp', onTap: () => _add(context, ImageSource.camera)),
          HubGap.xs,
          _AddTile(icon: Icons.photo_library_outlined, label: 'Chọn ảnh', onTap: () => _add(context, ImageSource.gallery)),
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
  final issueCtrl = TextEditingController(text: care ? (a.careTask.isEmpty ? 'Bảo dưỡng' : a.careTask) : '');
  final whoCtrl = TextEditingController(text: a.repairerName);
  final costCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  var date = _dmy(hubNow());
  var toFinance = true;
  return openFullScreenForm(
    context: context,
    title: care ? 'Đã làm việc định kỳ' : 'Ghi sửa chữa',
    onSave: (pageCtx, _) {
      if (issueCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, care ? 'Nhập việc đã làm.' : 'Nhập hỏng gì.');
        return false;
      }
      state.addApplianceRepair(
        applianceId: a.id,
        issue: issueCtrl.text.trim(),
        repairer: whoCtrl.text.trim(),
        cost: _digits(costCtrl.text),
        note: noteCtrl.text.trim(),
        at: FamilyHubState.parseDdMmYyyy(date),
        isCare: care,
        toFinance: toFinance,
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
            decoration: InputDecoration(labelText: care ? 'Việc đã làm' : 'Hỏng gì, sửa gì'),
          ),
          HubGap.sm,
          HubDatePickerField(
            label: 'Ngày',
            value: date,
            lastDate: hubNow(),
            onChanged: (x) => setForm(() => date = x),
          ),
          HubGap.sm,
          TextField(
            controller: whoCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Ai làm'),
          ),
          HubGap.sm,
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
          ),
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

Future<void> showApplianceForm(BuildContext context, {HomeAppliance? existing}) {
  final state = FamilyHubScope.of(context);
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
    title: existing == null ? 'Thêm thiết bị' : 'Sửa thiết bị',
    deleteLabel: 'Xoá thiết bị',
    onDelete: existing == null ? null : () => state.removeAppliance(existing.id),
    onSave: (pageCtx, _) {
      if (nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tên thiết bị.');
        return false;
      }
      final b = FamilyHubState.parseDdMmYyyy(bought);
      final w = FamilyHubState.parseDdMmYyyy(warranty);
      if (b != null && w != null && w.isBefore(b)) {
        showHubSnackBar(pageCtx, 'Ngày hết bảo hành phải sau ngày mua.');
        return false;
      }
      if (careMonths > 0 && careCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập việc định kỳ, ví dụ vệ sinh hay thay lõi lọc.');
        return false;
      }
      state.saveAppliance(HomeAppliance(
        id: existing?.id ?? 'ap_${hubNow().microsecondsSinceEpoch}',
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
          HubDatePickerField(
            label: 'Ngày mua',
            value: bought,
            allowClear: true,
            lastDate: hubNow(),
            onChanged: (x) => setForm(() => bought = x),
          ),
          HubGap.sm,
          HubDatePickerField(
            label: 'Bảo hành tới',
            value: warranty,
            allowClear: true,
            onChanged: (x) => setForm(() => warranty = x),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Việc định kỳ',
        children: [
          HubChoiceChips<int>(
            label: 'Bao lâu một lần',
            value: careMonths,
            options: const [
              HubSelectOption(value: 0, label: 'Không có'),
              HubSelectOption(value: 3, label: '3 tháng'),
              HubSelectOption(value: 6, label: '6 tháng'),
              HubSelectOption(value: 12, label: '1 năm'),
            ],
            onChanged: (x) => setForm(() => careMonths = x),
          ),
          if (careMonths > 0) ...[
            HubGap.sm,
            TextField(
              controller: careCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Việc cần làm'),
            ),
          ],
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Thợ quen',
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
