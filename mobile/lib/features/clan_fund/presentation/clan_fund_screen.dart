import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/media/media_pick_helper.dart';
import '../../../core/media/media_refs.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/utils/vietqr.dart';
import '../../../core/widgets/usage_limit_sheet.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_remote_image.dart';
import '../../../core/widgets/hub_select.dart';
import '../../settings/presentation/clan_roles.dart';
import '../../../core/utils/hub_clock.dart';

// DEC-008: clan fund by campaign. Relatives scan a VietQR with the amount
// and message filled in; the treasurer confirms. Entries are never deleted:
// a mistake is cancelled by an adjustment that stays in the ledger.

Future<void> openClanFund(BuildContext context) => Navigator.of(context)
    .push(HubPageRoute<void>(builder: (_) => const ClanFundScreen()));

Future<void> openFundCampaign(BuildContext context, String id) =>
    Navigator.of(context).push(
        HubPageRoute<void>(builder: (_) => FundCampaignScreen(campaignId: id)));

String _vnd(int v) => '${formatVndDigits(v)} đ';

int _digits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

String _day(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

class ClanFundScreen extends StatefulWidget {
  const ClanFundScreen({super.key});

  @override
  State<ClanFundScreen> createState() => _ClanFundScreenState();
}

class _ClanFundScreenState extends State<ClanFundScreen> {
  String? _selectedCampaignId;

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final campaigns = state.fundCampaigns;
    final pending =
        state.canManageFund ? state.pendingFundEntries : const <FundEntry>[];
    final hasSelected = _selectedCampaignId != null &&
        campaigns.any((c) => c.id == _selectedCampaignId);
    final effectiveCampaignId = hasSelected
        ? _selectedCampaignId
        : (campaigns.isNotEmpty ? campaigns.first.id : null);
    final usesSplit = context.hubUsesSplitView;

    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        title: const Text('Quỹ họ theo đợt'),
        actions: [
          if (state.canManageFund)
            IconButton(
              tooltip: 'Tài khoản nhận tiền',
              icon: const Icon(Icons.account_balance_outlined),
              onPressed: () => showFundAccountForm(context),
            ),
        ],
      ),
      floatingActionButton: !usesSplit && state.canManageFund
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.add_rounded),
              label: const Text('Tạo đợt quỹ'),
              onPressed: () => showFundCampaignForm(context),
            )
          : null,
      body: HubListDetail(
        expandedListWidth: 360,
        largeListWidth: 420,
        listBuilder: (innerCtx, isSplit) => ListView(
          physics: AppTheme.scrollPhysics,
          padding: isSplit
              ? const EdgeInsets.fromLTRB(
                  HubSpacing.md,
                  8,
                  HubSpacing.md,
                  HubSpacing.xl,
                )
              : hubPagePadding(innerCtx, top: 8, bottom: HubSpacing.fabSafe),
          children: [
            const ClanModuleLockedBanner(moduleName: 'Quỹ họ'),
            ClanDutyHoldersLine(state: state, duty: ClanDuty.treasurer),
            const SizedBox(height: HubSpacing.sm),
            if (isSplit && state.canManageFund) ...[
              FilledButton.icon(
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Tạo đợt quỹ'),
                onPressed: () => showFundCampaignForm(innerCtx),
              ),
              HubGap.sm,
            ],
            if (state.canManageFund && !state.fundAccount.isSet) ...[
              SoftSurfaceCard(
                role: HubColors.warning(innerCtx),
                boxShadow: const [],
                padding: const EdgeInsets.all(HubSpacing.md),
                onTap: () => showFundAccountForm(innerCtx),
                child: Text(
                  'Chưa có tài khoản nhận tiền. Nhập để con cháu quét mã QR chuyển khoản.',
                  style: HubText.bodySmall(innerCtx)
                      .copyWith(color: HubColors.warning(innerCtx).onTint),
                ),
              ),
              HubGap.sm,
            ],
            if (pending.isNotEmpty) ...[
              SectionHeader(title: 'Chờ xác nhận (${pending.length})'),
              HubGap.xs,
              HubListGroup(children: [
                for (final e in pending)
                  _PendingRow(entry: e, showCampaign: true),
              ]),
              HubGap.md,
            ],
            if (campaigns.isEmpty)
              const HubEmptyState(
                icon: Icons.volunteer_activism_outlined,
                title: 'Chưa có đợt quỹ nào',
                subtitle:
                    'Mỗi dịp (Giỗ Tổ, Khuyến học, tu sửa nhà thờ họ) là một đợt riêng.',
              )
            else
              for (final c in campaigns) ...[
                _CampaignCard(
                  campaign: c,
                  selected: isSplit && c.id == effectiveCampaignId,
                  onTap: isSplit
                      ? () => setState(() => _selectedCampaignId = c.id)
                      : null,
                ),
                HubGap.sm,
              ],
          ],
        ),
        detailPane: effectiveCampaignId == null
            ? const HubEmptyState(
                icon: Icons.volunteer_activism_outlined,
                title: 'Chưa có đợt quỹ nào',
                subtitle:
                    'Mỗi dịp (Giỗ Tổ, Khuyến học, tu sửa nhà thờ họ) là một đợt riêng.',
              )
            : FundCampaignBody(
                key: ValueKey<String>(effectiveCampaignId),
                campaignId: effectiveCampaignId,
                embedded: true,
              ),
      ),
    );
  }
}

class _CampaignCard extends StatelessWidget {
  final FundCampaign campaign;
  final bool selected;
  final VoidCallback? onTap;
  const _CampaignCard({
    required this.campaign,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final c = campaign;
    final t = state.fundTotals(c.id);
    final seeAmount = state.canSeeFundAmount(c);
    final ratio = c.goal <= 0 ? null : (t.collected / c.goal).clamp(0.0, 1.0);
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      color: selected
          ? AppTheme.tintSurface(context, AppTheme.primaryEmerald)
          : null,
      border: selected
          ? Border.all(color: AppTheme.primaryEmerald, width: 1.5)
          : null,
      onTap: onTap ?? () => openFundCampaign(context, c.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(c.title, style: HubText.title(context).copyWith(fontWeight: FontWeight.w700))),
              if (c.closed)
                StatusPill(
                  label: 'Đã đóng sổ',
                  backgroundColor: AppTheme.surfaceSecondary(context),
                  textColor: AppTheme.inkSecondaryOf(context),
                ),
            ],
          ),
          HubGap.xxs,
          Text(
            [
              c.modeLabel,
              if (c.mode != 'free' && c.perUnit > 0) '${_vnd(c.perUnit)}/${c.mode == 'dinh' ? 'đinh' : 'hộ'}',
              if (c.deadline.isNotEmpty) 'hạn ${c.deadline}',
            ].join(' · '),
            style: HubText.caption(context),
          ),
          HubGap.sm,
          if (ratio != null) ...[
            ClipRRect(
              borderRadius: HubRadius.pillAll,
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 7,
                backgroundColor: AppTheme.surfaceSecondary(context),
                valueColor: AlwaysStoppedAnimation(HubColors.success(context).fg),
              ),
            ),
            HubGap.xs,
          ],
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              seeAmount
                  ? 'Đã thu ${state.maskMoney(_vnd(t.collected))}'
                      '${c.goal > 0 ? ' / ${state.maskMoney(_vnd(c.goal))}' : ''}'
                      ' · ${t.contributors} người'
                  : '${t.contributors} người đã đóng góp',
              style: HubText.bodySmall(context).copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class FundCampaignScreen extends StatelessWidget {
  final String campaignId;
  const FundCampaignScreen({super.key, required this.campaignId});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final c = state.fundCampaignById(campaignId);
    if (c == null) {
      return Scaffold(appBar: AppBar(), body: const SizedBox.shrink());
    }
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        title: Text(c.title),
        actions: [
          IconButton(
            tooltip: 'Thêm',
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () => _showFundCampaignMenu(context, state, c),
          ),
        ],
      ),
      body: FundCampaignBody(campaignId: campaignId, embedded: false),
    );
  }
}

class FundCampaignBody extends StatelessWidget {
  final String campaignId;
  final bool embedded;
  const FundCampaignBody({
    super.key,
    required this.campaignId,
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final c = state.fundCampaignById(campaignId);
    if (c == null) {
      return const SizedBox.shrink();
    }
    final t = state.fundTotals(c.id);
    final entries = state.fundEntriesFor(c.id);
    final seeAll = state.canSeeFundAmount(c);
    final pending = entries
        .where((e) => e.isIn && !e.confirmed && !state.isFundEntryVoided(e.id))
        .toList();
    final ledger = entries
        .where(
            (e) => !(e.isIn && !e.confirmed && !state.isFundEntryVoided(e.id)))
        .toList();
    final contributeBtn = FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size(double.infinity, 52),
      ),
      icon: const Icon(Icons.qr_code_2_rounded),
      label: const Text('Đóng góp'),
      onPressed: () => showContributeForm(context, c),
    );

    return ListView(
      physics: AppTheme.scrollPhysics,
      padding: hubPagePadding(context, top: 8, bottom: HubSpacing.xl),
      children: [
        if (embedded) ...[
          Row(
            children: [
              Expanded(
                child: Text(c.title, style: HubText.heading(context)),
              ),
              if (c.closed) ...[
                HubGap.xs,
                StatusPill(
                  label: 'Đã đóng sổ',
                  backgroundColor: AppTheme.surfaceSecondary(context),
                  textColor: AppTheme.inkSecondaryOf(context),
                ),
              ],
              IconButton(
                tooltip: 'Thêm',
                icon: const Icon(Icons.more_vert_rounded),
                onPressed: () => _showFundCampaignMenu(context, state, c),
              ),
            ],
          ),
          HubGap.sm,
        ],
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  c.modeLabel,
                  if (c.mode != 'free' && c.perUnit > 0)
                    '${_vnd(c.perUnit)}/${c.mode == 'dinh' ? 'đinh' : 'hộ'}',
                  if (c.deadline.isNotEmpty) 'hạn ${c.deadline}',
                ].join(' · '),
                style: HubText.caption(context),
              ),
              HubGap.sm,
              if (seeAll)
                Row(
                  children: [
                    _Stat(
                        label: 'Đã thu',
                        value: state.maskMoney(_vnd(t.collected))),
                    _Stat(
                        label: 'Đã chi', value: state.maskMoney(_vnd(t.spent))),
                    _Stat(
                        label: 'Còn lại',
                        value: state.maskMoney(_vnd(t.balance))),
                  ],
                )
              else
                Text('${t.contributors} người đã đóng góp',
                    style: HubText.heading(context)),
              if (c.goal > 0 && seeAll) ...[
                HubGap.sm,
                ClipRRect(
                  borderRadius: HubRadius.pillAll,
                  child: LinearProgressIndicator(
                    value: (t.collected / c.goal).clamp(0.0, 1.0),
                    minHeight: 7,
                    backgroundColor: AppTheme.surfaceSecondary(context),
                    valueColor:
                        AlwaysStoppedAnimation(HubColors.success(context).fg),
                  ),
                ),
                HubGap.xxs,
                Text('Mục tiêu ${state.maskMoney(_vnd(c.goal))}',
                    style: HubText.caption(context)),
              ],
              if (seeAll && state.fundExpected(c) != null) ...[
                HubGap.xs,
                Text(
                  'Dự kiến ${state.maskMoney(_vnd(state.fundExpected(c)!))} '
                  '(${state.genealogy.dinhCount()} đinh) · đã đóng cho ${state.fundUnitsPaid(c.id)} đinh',
                  style: HubText.caption(context),
                ),
              ],
              if (!seeAll) ...[
                HubGap.xs,
                Text('Số tiền chỉ thủ quỹ và ban kiểm soát xem được.',
                    style: HubText.caption(context)),
              ],
            ],
          ),
        ),
        if (!c.closed) ...[
          HubGap.sm,
          if (context.hubUsesSplitView)
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: contributeBtn,
              ),
            )
          else
            contributeBtn,
        ],
        if (state.canManageFund && pending.isNotEmpty) ...[
          HubGap.md,
          SectionHeader(title: 'Chờ xác nhận (${pending.length})'),
          HubGap.xs,
          HubListGroup(
              children: [for (final e in pending) _PendingRow(entry: e)]),
        ],
        HubGap.md,
        SectionHeader(title: 'Sổ cái (${ledger.length})'),
        HubGap.xs,
        if (ledger.isEmpty)
          Text('Chưa có khoản nào.', style: HubText.bodySmall(context))
        else
          HubPaged<FundEntry>(
            items: ledger,
            builder: (context, visible) => HubListGroup(children: [
              for (final e in visible) _LedgerRow(campaign: c, entry: e),
            ]),
          ),
        HubGap.xs,
        Text(
            'Sổ cái không xoá. Ghi nhầm thì huỷ bằng bút toán điều chỉnh, vẫn lưu lại.',
            style: HubText.caption(context)),
      ],
    );
  }
}

Future<void> _showFundCampaignMenu(
  BuildContext context,
  FamilyHubState state,
  FundCampaign c,
) async {
  final pick = await showHubActionSheet<String>(
    context: context,
    title: c.title,
    actions: [
      if (state.canManageFund && !c.closed) ...[
        const HubSheetAction(
            'in', 'Ghi khoản thu tiền mặt', Icons.add_card_rounded),
        const HubSheetAction('out', 'Ghi khoản chi', Icons.receipt_long_rounded),
      ],
      if (state.canManageFund)
        const HubSheetAction('edit', 'Sửa đợt quỹ', Icons.edit_outlined),
      if (state.canManageFund &&
          state.fundTotals(c.id).balance > 0 &&
          state.fundCampaigns.any((x) => x.id != c.id && !x.closed))
        const HubSheetAction(
            'carry', 'Chuyển số dư sang đợt khác', Icons.move_down_rounded),
      const HubSheetAction(
          'pdf', 'Xuất báo cáo PDF', Icons.picture_as_pdf_outlined),
      if (state.canManageFund)
        HubSheetAction('close', c.closed ? 'Mở lại đợt' : 'Đóng sổ đợt này',
            Icons.lock_outline_rounded),
    ],
  );
  if (!context.mounted) return;
  switch (pick) {
    case 'in':
      showContributeForm(context, c, cash: true);
    case 'out':
      showFundExpenseForm(context, c);
    case 'pdf':
      final entries = state.fundEntriesFor(c.id);
      await NativeActionsService.generateAndShareFundReportPdf(
        clanName: state.spaceTitleFor(AppSpace.clan),
        campaign: c,
        entries: entries,
        totals: state.fundTotals(c.id),
        voidedIds: {
          for (final e in entries)
            if (state.isFundEntryVoided(e.id)) e.id
        },
        showAmounts: state.canSeeFundAmount(c),
      );
    case 'edit':
      showFundCampaignForm(context, existing: c);
    case 'carry':
      final left = state.fundTotals(c.id).balance;
      final pick = await showHubSelectSheet<String>(
        context: context,
        title: 'Chuyển ${_vnd(left)} sang đợt',
        options: [
          for (final x in state.fundCampaigns)
            if (x.id != c.id && !x.closed)
              HubSelectOption(value: x.id, label: x.title),
        ],
        selectedValue: null,
      );
      final to = pick?.value;
      if (to == null || !context.mounted) return;
      if (state.carryFundBalance(c.id, to)) {
        showHubSnackBar(
            context,
            'Đã chuyển ${_vnd(left)} sang đợt ${state.fundCampaignById(to)!.title}.',
            icon: Icons.check_rounded);
      }
    case 'close':
      final waiting =
          state.pendingFundEntries.where((e) => e.campaignId == c.id).length;
      if (!c.closed && waiting > 0) {
        final go = await showHubDialog(
          context: context,
          title: 'Còn $waiting khoản chờ xác nhận',
          message:
              'Đóng sổ thì không ghi thêm được. Các khoản chờ vẫn xác nhận được sau.',
          confirmLabel: 'Vẫn đóng sổ',
        );
        if (!go || !context.mounted) return;
      }
      state.updateFundCampaign(c.copyWith(closed: !c.closed));
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: HubText.caption(context)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: HubText.title(context).copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ],
        ),
      );
}

class _PendingRow extends StatelessWidget {
  final FundEntry entry;
  final bool showCampaign;
  const _PendingRow({required this.entry, this.showCampaign = false});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final c = state.fundCampaignById(entry.campaignId);
    return HubListRow(
      icon: Icons.hourglass_top_rounded,
      iconColor: HubColors.warning(context).fg,
      title: '${entry.personName} · ${state.maskMoney(_vnd(entry.amount))}',
      subtitle: [
        if (showCampaign && c != null) c.title,
        _day(entry.at),
        if (entry.note.isNotEmpty) entry.note,
      ].join(' · '),
      trailing: HubRowAction(
        label: 'Xác nhận',
        onPressed: () {
          state.confirmFundEntry(entry.id);
          showHubSnackBar(context, 'Đã xác nhận khoản của ${entry.personName}.',
              icon: Icons.check_rounded);
        },
      ),
      onTap: () async {
        final pick = await showHubActionSheet<String>(
          context: context,
          title: '${entry.personName} · ${_vnd(entry.amount)}',
          actions: const [
            HubSheetAction('ok', 'Đã nhận được tiền', Icons.check_circle_outline_rounded),
            HubSheetAction('no', 'Chưa thấy tiền về', Icons.report_gmailerrorred_rounded),
          ],
        );
        if (!context.mounted) return;
        if (pick == 'ok') {
          state.confirmFundEntry(entry.id);
          showHubSnackBar(context, 'Đã xác nhận khoản của ${entry.personName}.', icon: Icons.check_rounded);
        } else if (pick == 'no') {
          state.rejectFundEntry(entry.id, reason: 'Thủ quỹ chưa thấy tiền về tài khoản');
          showHubSnackBar(context, 'Đã báo ${entry.personName} kiểm tra lại.', icon: Icons.info_outline_rounded);
        }
      },
    );
  }
}

class _LedgerRow extends StatelessWidget {
  final FundCampaign campaign;
  final FundEntry entry;
  const _LedgerRow({required this.campaign, required this.entry});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final e = entry;
    final voidEntry = state.voidOfFundEntry(e.id);
    final see = state.canSeeFundAmount(campaign, e);
    final target = e.isVoid ? state.fundEntryById(e.voidOf ?? '') : null;
    final String title;
    final String amount;
    final IconData icon;
    final Color color;
    if (e.isVoid) {
      title = 'Huỷ: ${target == null ? '' : (target.isIn ? target.personName : target.note)}';
      amount = see ? state.maskMoney(_vnd(e.amount)) : '';
      icon = Icons.undo_rounded;
      color = AppTheme.muted(context);
    } else if (e.isIn) {
      title = e.personName;
      amount = see ? '+${state.maskMoney(_vnd(e.amount))}' : 'Đã đóng';
      icon = Icons.south_west_rounded;
      color = HubColors.success(context).fg;
    } else {
      title = e.note.isEmpty ? 'Khoản chi' : e.note;
      amount = see ? '-${state.maskMoney(_vnd(e.amount))}' : '';
      icon = Icons.north_east_rounded;
      color = AppTheme.primaryAmber;
    }
    return HubListRow(
      icon: icon,
      iconColor: color,
      title: title,
      subtitle: [
        _day(e.at),
        if (e.isIn && e.units > 0) '${e.units} ${campaign.mode == 'dinh' ? 'đinh' : 'hộ'}',
        if (e.isVoid && e.note.isNotEmpty) e.note,
        if (voidEntry != null) 'Đã huỷ',
        if (e.receiptPath != null) 'có ảnh hoá đơn',
      ].join(' · '),
      trailing: amount.isEmpty
          ? null
          : Text(
              amount,
              style: HubText.bodySmall(context).copyWith(
                fontWeight: FontWeight.w700,
                decoration: voidEntry != null ? TextDecoration.lineThrough : null,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
      onTap: () => _detail(context, state, voidEntry, see),
    );
  }

  void _detail(BuildContext context, FamilyHubState state, FundEntry? voidEntry, bool see) {
    final e = entry;
    final canVoid = state.canManageFund && !e.isVoid && voidEntry == null;
    showHubDetailSheet(
      context,
      icon: e.isVoid
          ? Icons.undo_rounded
          : (e.isIn ? Icons.volunteer_activism_outlined : Icons.receipt_long_rounded),
      accent: e.isOut ? AppTheme.primaryAmber : AppTheme.primaryEmerald,
      title: e.isVoid ? 'Bút toán điều chỉnh' : (e.isIn ? e.personName : (e.note.isEmpty ? 'Khoản chi' : e.note)),
      subtitle: e.isVoid ? 'Huỷ một khoản ghi nhầm' : (e.isIn ? 'Đóng góp' : 'Khoản chi'),
      tags: [
        if (voidEntry != null) 'Đã huỷ',
        if (e.isIn && !e.confirmed) 'Chờ xác nhận',
      ],
      lines: [
        if (see) HubDetailLine(Icons.payments_outlined, 'Số tiền', state.maskMoney(_vnd(e.amount))),
        HubDetailLine(Icons.event_outlined, 'Ngày', _day(e.at)),
        if (e.isIn && e.units > 0)
          HubDetailLine(Icons.groups_outlined, campaign.mode == 'dinh' ? 'Số đinh' : 'Số hộ', '${e.units}'),
        if (e.confirmedBy.isNotEmpty) HubDetailLine(Icons.verified_outlined, 'Xác nhận', e.confirmedBy),
        if (e.recordedBy.isNotEmpty) HubDetailLine(Icons.edit_note_rounded, 'Người ghi', e.recordedBy),
        if (voidEntry != null)
          HubDetailLine(Icons.undo_rounded, 'Huỷ ngày ${_day(voidEntry.at)}',
              voidEntry.note.isEmpty ? voidEntry.personName : voidEntry.note),
      ],
      note: e.isIn && e.note.isNotEmpty ? e.note : null,
      primaryLabel: e.receiptPath != null ? 'Xem ảnh hoá đơn' : null,
      primaryIcon: Icons.image_outlined,
      onPrimary: e.receiptPath == null
          ? null
          : () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(
                  child: HubRemoteImage(
                    pathOrRef: e.receiptPath,
                    fit: BoxFit.contain,
                    fallback: const Padding(
                      padding: EdgeInsets.all(HubSpacing.lg),
                      child: Text('Không mở được ảnh.'),
                    ),
                  ),
                ),
              ),
      deleteLabel: 'Huỷ bút toán',
      onDelete: canVoid ? () => _askVoid(context, state) : null,
    );
  }

  Future<void> _askVoid(BuildContext context, FamilyHubState state) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Huỷ bút toán này?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Khoản gốc vẫn nằm trong sổ, kèm dòng huỷ và lý do.'),
            HubGap.sm,
            TextField(
              controller: ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Lý do huỷ'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Giữ lại')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: HubColors.danger(ctx).fg),
            onPressed: () {
              if (ctrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('Huỷ bút toán'),
          ),
        ],
      ),
    );
    if (ok == true) {
      state.voidFundEntry(entry.id, reason: ctrl.text);
      if (context.mounted) {
        showHubSnackBar(context, 'Đã ghi bút toán điều chỉnh.', icon: Icons.undo_rounded);
      }
    }
  }
}

/// Đóng góp: pick how many hộ/đinh (or type an amount), then scan the QR.
/// [cash] is the treasurer recording money handed over in person.
Future<void> showContributeForm(BuildContext context, FundCampaign c, {bool cash = false}) async {
  if (await stopIfClanModuleLocked(context, 'Quỹ họ') ||
      !context.mounted) {
    return;
  }
  final state = FamilyHubScope.of(context);
  final nameCtrl = TextEditingController(text: cash ? '' : state.actingDisplayName);
  final amountCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  var units = 1;
  final perUnit = c.mode == 'free' ? 0 : c.perUnit;
  int amount() => perUnit > 0 ? units * perUnit : _digits(amountCtrl.text);

  return openFullScreenForm(
    context: context,
    title: cash ? 'Ghi khoản thu' : 'Đóng góp ${c.title}',
    saveLabel: cash ? 'Ghi vào sổ' : 'Tạo mã QR',
    onSave: (pageCtx, _) async {
      final name = nameCtrl.text.trim();
      if (name.isEmpty || amount() <= 0) {
        showHubSnackBar(pageCtx, 'Nhập tên và số tiền.');
        return false;
      }
      if (cash) {
        final e = state.recordFundContribution(
          campaignId: c.id,
          personName: name,
          amount: amount(),
          units: perUnit > 0 ? units : 0,
          note: noteCtrl.text,
        );
        if (e == null) {
          showHubSnackBar(pageCtx, 'Đợt này đã đóng sổ, không ghi thêm được.');
          return false;
        }
        showHubSnackBar(pageCtx, 'Đã ghi khoản của $name.', icon: Icons.check_rounded);
        return true;
      }
      Navigator.pop(pageCtx);
      if (context.mounted) {
        await showFundQrSheet(context, c,
            personName: name, amount: amount(), units: perUnit > 0 ? units : 0);
      }
      return false;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: cash ? 'Ai đóng' : 'Người đóng',
        children: [
          TextField(
            controller: nameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Họ tên'),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Số tiền',
        children: [
          if (perUnit > 0) ...[
            Text('${c.modeLabel}: ${_vnd(perUnit)} mỗi ${c.mode == 'dinh' ? 'đinh' : 'hộ'}',
                style: HubText.bodySmall(ctx)),
            HubGap.xs,
            Row(
              children: [
                IconButton.outlined(
                  tooltip: 'Bớt',
                  onPressed: units > 1 ? () => setForm(() => units--) : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                Expanded(
                  child: Center(
                    child: Text('$units ${c.mode == 'dinh' ? 'đinh' : 'hộ'}',
                        style: HubText.heading(ctx)),
                  ),
                ),
                IconButton.outlined(
                  tooltip: 'Thêm',
                  onPressed: () => setForm(() => units++),
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            HubGap.xs,
            Text('Tổng: ${_vnd(amount())}', style: HubText.title(ctx).copyWith(fontWeight: FontWeight.w700)),
          ] else
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setForm(() {}),
              decoration: const InputDecoration(labelText: 'Số tiền tuỳ tâm', suffixText: 'đ'),
            ),
          if (cash) ...[
            HubGap.sm,
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'Ghi chú'),
            ),
          ],
        ],
      ),
    ],
  );
}

/// The VietQR to scan, then "Tôi đã chuyển" sends it to the treasurer.
Future<void> showFundQrSheet(
  BuildContext context,
  FundCampaign c, {
  required String personName,
  required int amount,
  int units = 0,
}) {
  final state = FamilyHubScope.of(context);
  final acc = state.fundAccount;
  final message = vietQrMessage(state.fundTransferMessage(c, personName));
  final payload = acc.isSet
      ? buildVietQr(bin: acc.bankBin, accountNo: acc.accountNo, amount: amount, message: message)
      : null;
  return showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: 460,
    builder: (ctx) {
      final isDialog = ctx.hubUsesDialogOverlay;
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            HubSpacing.md, HubSpacing.sm, HubSpacing.md, HubSpacing.lg),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isDialog) ...[
                const HubSheetHandle(),
                HubGap.sm,
                Text('Quét mã để chuyển khoản',
                    style: HubText.heading(ctx), textAlign: TextAlign.center),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Quét mã để chuyển khoản',
                        style: HubText.heading(ctx),
                      ),
                    ),
                    const CloseButton(),
                  ],
                ),
              HubGap.sm,
              if (payload == null)
                Text(
                    'Thủ quỹ chưa nhập tài khoản nhận tiền. Đóng tiền mặt cho thủ quỹ nhé.',
                    style: HubText.bodySmall(ctx),
                    textAlign: TextAlign.center)
              else ...[
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(HubSpacing.sm),
                    decoration: BoxDecoration(
                        color: Colors.white, borderRadius: HubRadius.mdAll),
                    child: QrImageView(
                        data: payload, size: 220, backgroundColor: Colors.white),
                  ),
                ),
                HubGap.sm,
                HubListGroup(children: [
                  HubListRow(
                      icon: Icons.account_balance_outlined,
                      title: bankNameForBin(acc.bankBin),
                      subtitle: '${acc.accountNo} · ${acc.accountName}',
                      trailing: IconButton(
                        tooltip: 'Chép số tài khoản',
                        icon: const Icon(Icons.copy_rounded),
                        onPressed: () => Clipboard.setData(
                            ClipboardData(text: acc.accountNo)),
                      )),
                  HubListRow(
                      icon: Icons.payments_outlined,
                      title: _vnd(amount),
                      subtitle: 'Số tiền'),
                  HubListRow(
                      icon: Icons.short_text_rounded,
                      title: message,
                      subtitle: 'Nội dung chuyển khoản',
                      trailing: IconButton(
                        tooltip: 'Chép nội dung',
                        icon: const Icon(Icons.copy_rounded),
                        onPressed: () =>
                            Clipboard.setData(ClipboardData(text: message)),
                      )),
                ]),
                HubGap.md,
                FilledButton(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50)),
                  onPressed: () {
                    final sent = state.recordFundContribution(
                      campaignId: c.id,
                      personName: personName,
                      personId: state.actorPersonIdFor(AppSpace.clan),
                      amount: amount,
                      units: units,
                      note: 'Chuyển khoản qua mã QR',
                      byTransfer: true,
                    );
                    Navigator.pop(ctx);
                    showHubSnackBar(
                        context,
                        sent == null
                            ? 'Đợt này đã đóng sổ. Hỏi thủ quỹ trước khi chuyển.'
                            : 'Đã báo thủ quỹ. Khoản này vào sổ khi thủ quỹ xác nhận.',
                        icon: sent == null
                            ? Icons.info_outline_rounded
                            : Icons.check_rounded);
                  },
                  child: const Text('Tôi đã chuyển khoản'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

Future<void> showFundCampaignForm(BuildContext context, {FundCampaign? existing}) async {
  if (await stopIfClanModuleLocked(context, 'Quỹ họ') ||
      !context.mounted) {
    return;
  }
  final state = FamilyHubScope.of(context);
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  final goalCtrl = TextEditingController(text: (existing?.goal ?? 0) > 0 ? '${existing!.goal}' : '');
  final perCtrl = TextEditingController(text: (existing?.perUnit ?? 0) > 0 ? '${existing!.perUnit}' : '');
  var mode = existing?.mode ?? 'household';
  var hide = existing?.hideAmounts ?? true;
  DateTime? deadline =
      existing == null || existing.deadline.isEmpty ? null : FamilyHubState.parseDdMmYyyy(existing.deadline);
  // Once money is in, the way of sharing stays as it was.
  final lockMode = existing != null && state.fundEntriesFor(existing.id).isNotEmpty;
  return openFullScreenForm(
    context: context,
    title: existing == null ? 'Tạo đợt quỹ' : 'Sửa đợt quỹ',
    saveLabel: existing == null ? 'Tạo đợt' : 'Lưu',
    onSave: (pageCtx, _) {
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tên đợt quỹ.');
        return false;
      }
      if (mode != 'free' && _digits(perCtrl.text) <= 0) {
        showHubSnackBar(pageCtx, 'Nhập số tiền mỗi ${mode == 'dinh' ? 'đinh' : 'hộ'}.');
        return false;
      }
      if (existing != null) {
        state.updateFundCampaign(existing.copyWith(
          title: titleCtrl.text.trim(),
          goal: _digits(goalCtrl.text),
          deadline: deadline == null ? '' : _day(deadline!),
          mode: mode,
          perUnit: mode == 'free' ? 0 : _digits(perCtrl.text),
          hideAmounts: hide,
        ));
        return true;
      }
      final c = state.createFundCampaign(
        title: titleCtrl.text,
        goal: _digits(goalCtrl.text),
        deadline: deadline == null ? '' : _day(deadline!),
        mode: mode,
        perUnit: _digits(perCtrl.text),
        hideAmounts: hide,
      );
      Navigator.pop(pageCtx);
      openFundCampaign(context, c.id);
      return false;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Đợt quỹ',
        children: [
          TextField(
            controller: titleCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Tên đợt (Giỗ Tổ, Khuyến học…)'),
          ),
          HubGap.sm,
          if (!lockMode) HubChoiceChips<String>(
            label: 'Cách đóng',
            value: mode,
            options: [
              for (final e in fundModeLabels.entries) HubSelectOption(value: e.key, label: e.value),
            ],
            onChanged: (v) => setForm(() => mode = v),
          ),
          if (mode != 'free') ...[
            HubGap.sm,
            TextField(
              controller: perCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: 'Mỗi ${mode == 'dinh' ? 'đinh' : 'hộ'} đóng', suffixText: 'đ'),
            ),
          ],
          HubGap.sm,
          TextField(
            controller: goalCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Mục tiêu (không bắt buộc)', suffixText: 'đ'),
          ),
          HubGap.sm,
          OutlinedButton.icon(
            icon: const Icon(Icons.event_outlined),
            label: Text(deadline == null ? 'Chọn hạn chót' : 'Hạn chót ${_day(deadline!)}'),
            onPressed: () async {
              final now = hubNow();
              final d = await showDatePicker(
                context: ctx,
                firstDate: now,
                lastDate: DateTime(now.year + 3),
                initialDate: deadline ?? now.add(const Duration(days: 30)),
              );
              if (d != null) setForm(() => deadline = d);
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: hide,
            onChanged: (v) => setForm(() => hide = v),
            title: const Text('Ẩn số tiền với người ngoài'),
            subtitle: const Text('Chỉ hiện "Tên – Đã đóng". Thủ quỹ và ban kiểm soát vẫn thấy đủ.'),
          ),
        ],
      ),
    ],
  );
}

Future<void> showFundExpenseForm(BuildContext context, FundCampaign c) async {
  if (await stopIfClanModuleLocked(context, 'Quỹ họ') ||
      !context.mounted) {
    return;
  }
  final state = FamilyHubScope.of(context);
  final entryId = state.nextFundEntryId();
  final titleCtrl = TextEditingController();
  final amountCtrl = TextEditingController();
  String? receipt;
  return openFullScreenForm(
    context: context,
    title: 'Ghi khoản chi',
    saveLabel: 'Ghi vào sổ',
    onSave: (pageCtx, _) async {
      final amount = _digits(amountCtrl.text);
      if (titleCtrl.text.trim().isEmpty || amount <= 0) {
        showHubSnackBar(pageCtx, 'Nhập nội dung và số tiền.');
        return false;
      }
      final left = state.fundTotals(c.id).balance;
      if (amount > left) {
        final go = await showHubDialog(
          context: pageCtx,
          title: 'Chi vượt số còn lại?',
          message: 'Đợt này còn ${_vnd(left < 0 ? 0 : left)}, khoản chi ${_vnd(amount)}. '
              'Số còn lại sẽ âm, cần thu thêm để bù.',
          confirmLabel: 'Vẫn ghi',
        );
        if (!go) return false;
      }
      var resolvedReceipt = receipt;
      if (resolvedReceipt != null &&
          resolvedReceipt.trim().isNotEmpty &&
          isLocalCacheRef(resolvedReceipt) &&
          state.isClanCloudBound &&
          state.cloudClanId != null &&
          !state.isExploreMode) {
        try {
          resolvedReceipt =
              await MediaPickHelper.resolveMedia(pageCtx, state)
                  .copyOrReuploadRef(
            resolvedReceipt,
            targetSpaceScope: 'clan',
            targetSpaceId: state.cloudClanId!,
            targetCategory: 'fund',
            targetRecordId: entryId,
            fieldName: 'receiptPath',
            isExploreMode: state.isExploreMode,
          );
        } catch (_) {}
      }
      if (!pageCtx.mounted) return false;
      final e = state.recordFundExpense(
          id: entryId,
          campaignId: c.id,
          title: titleCtrl.text,
          amount: amount,
          receiptPath: resolvedReceipt);
      if (e == null) {
        showHubSnackBar(pageCtx, 'Đợt này đã đóng sổ, không ghi thêm được.');
        return false;
      }
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Khoản chi',
        children: [
          TextField(
            controller: titleCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Chi cho việc gì'),
          ),
          HubGap.sm,
          TextField(
            controller: amountCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Số tiền', suffixText: 'đ'),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Ảnh hoá đơn',
        children: [
          if (receipt != null) ...[
            HubRemoteImage(
              pathOrRef: receipt,
              height: 160,
              fit: BoxFit.cover,
              borderRadius: HubRadius.mdAll,
            ),
            TextButton(
              onPressed: () => setForm(() => receipt = null),
              child: hubButtonLabel('Bỏ ảnh'),
            ),
            HubGap.xs,
          ],
          Row(
            children: [
              for (final (src, label, icon) in const [
                (ImageSource.camera, 'Chụp', Icons.photo_camera_outlined),
                (ImageSource.gallery, 'Chọn ảnh', Icons.photo_library_outlined),
              ]) ...[
                if (src == ImageSource.gallery) HubGap.xs,
                Expanded(
                  child: OutlinedButton.icon(
                    icon: Icon(icon),
                    label: Text(label),
                    onPressed: () async {
                      final ref = await MediaPickHelper.pickAndStageImage(
                        ctx,
                        state: state,
                        source: src,
                        spaceScope: 'clan',
                        spaceId: state.cloudClanId,
                        category: 'fund',
                        recordId: entryId,
                        fieldName: 'receiptPath',
                      );
                      if (ref != null) setForm(() => receipt = ref);
                    },
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    ],
  );
}

Future<void> showFundAccountForm(BuildContext context) async {
  if (await stopIfClanModuleLocked(context, 'Quỹ họ') ||
      !context.mounted) {
    return;
  }
  final state = FamilyHubScope.of(context);
  final cur = state.fundAccount;
  var bin = cur.bankBin.isEmpty ? null : cur.bankBin;
  final noCtrl = TextEditingController(text: cur.accountNo);
  final nameCtrl = TextEditingController(text: cur.accountName);
  return openFullScreenForm(
    context: context,
    title: 'Tài khoản nhận tiền',
    onSave: (pageCtx, _) {
      if (bin == null || noCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn ngân hàng và nhập số tài khoản.');
        return false;
      }
      state.setFundAccount(FundAccount(
        bankBin: bin!,
        accountNo: noCtrl.text.replaceAll(' ', ''),
        accountName: vietQrMessage(nameCtrl.text),
      ));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Tài khoản của thủ quỹ',
        children: [
          HubSelectField<String>(
            label: 'Ngân hàng',
            value: bin,
            options: [
              for (final b in vietQrBanks) HubSelectOption(value: b.bin, label: b.name),
            ],
            onChanged: (v) => setForm(() => bin = v),
          ),
          HubGap.sm,
          TextField(
            controller: noCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Số tài khoản'),
          ),
          HubGap.sm,
          TextField(
            controller: nameCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Tên chủ tài khoản'),
          ),
          HubGap.xs,
          Text('Mã QR theo chuẩn VietQR của Napas, quét được bằng mọi app ngân hàng.',
              style: HubText.caption(ctx)),
        ],
      ),
    ],
  );
}
