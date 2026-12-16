import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/l10n/app_locale.dart';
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
import 'fund_summary_image.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';

// DEC-008: clan fund by campaign. Relatives scan a VietQR with the amount
// and message filled in; the treasurer confirms. Entries are never deleted:
// a mistake is cancelled by an adjustment that stays in the ledger.

Future<void> openClanFund(BuildContext context) => Navigator.of(context)
    .push(HubPageRoute<void>(builder: (_) => const ClanFundScreen()));

Future<void> openFundCampaign(BuildContext context, String id) =>
    Navigator.of(context).push(
        HubPageRoute<void>(builder: (_) => FundCampaignScreen(campaignId: id)));

/// The unit a campaign counts in (male heir or household).
String _unitName(AppLocalizations l10n, String mode) =>
    mode == 'dinh' ? l10n.clanFundUnitDinh : l10n.clanFundUnitHousehold;

String _unitCount(AppLocalizations l10n, String mode, int n) =>
    mode == 'dinh' ? l10n.genealogyDinhCount(n) : l10n.clanFundHouseholdCount(n);

/// How a campaign collects, in the device language ([fundModeLabels] keeps
/// the Vietnamese names for the PDF report).
String _modeLabel(AppLocalizations l10n, String mode) => switch (mode) {
      'household' => l10n.clanFundModeHousehold,
      'dinh' => l10n.clanFundModeDinh,
      _ => l10n.clanFundModeFree,
    };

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
        title: Text(context.l10n.clanFundTitleByCampaign),
        actions: [
          if (state.canManageFund)
            IconButton(
              tooltip: context.l10n.clanFundAccountTitle,
              icon: const Icon(Icons.account_balance_outlined),
              onPressed: () => showFundAccountForm(context),
            ),
        ],
      ),
      floatingActionButton: !usesSplit && state.canManageFund
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.add_rounded),
              label: Text(context.l10n.clanFundCreate),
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
            ClanModuleLockedBanner(moduleName: context.l10n.clanFundModuleName),
            ClanDutyHoldersLine(state: state, duty: ClanDuty.treasurer),
            const SizedBox(height: HubSpacing.sm),
            if (isSplit && state.canManageFund) ...[
              FilledButton.icon(
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(context.l10n.clanFundCreate),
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
                  context.l10n.clanFundNoAccount,
                  style: HubText.bodySmall(innerCtx)
                      .copyWith(color: HubColors.warning(innerCtx).onTint),
                ),
              ),
              HubGap.sm,
            ],
            if (pending.isNotEmpty) ...[
              SectionHeader(title: context.l10n.clanFundPendingHeading(pending.length)),
              HubGap.xs,
              HubListGroup(children: [
                for (final e in pending)
                  _PendingRow(entry: e, showCampaign: true),
              ]),
              HubGap.md,
            ],
            if (campaigns.isEmpty)
              HubEmptyState(
                icon: Icons.volunteer_activism_outlined,
                title: context.l10n.clanFundEmptyTitle,
                subtitle:
                    context.l10n.clanFundEmptyHint,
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
            ? HubEmptyState(
                icon: Icons.volunteer_activism_outlined,
                title: context.l10n.clanFundEmptyTitle,
                subtitle:
                    context.l10n.clanFundEmptyHint,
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
                  label: context.l10n.clanFundClosed,
                  backgroundColor: AppTheme.surfaceSecondary(context),
                  textColor: AppTheme.inkSecondaryOf(context),
                ),
            ],
          ),
          HubGap.xxs,
          Text(
            [
              _modeLabel(context.l10n, c.mode),
              if (c.mode != 'free' && c.perUnit > 0) '${formatVnd(c.perUnit)}/${_unitName(context.l10n, c.mode)}',
              if (c.deadline.isNotEmpty) context.l10n.clanFundDeadline(c.deadline),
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
                  ? '${context.l10n.clanFundCollectedOf(state.maskedVnd(t.collected))}'
                      '${c.goal > 0 ? ' / ${state.maskedVnd(c.goal)}' : ''}'
                      ' · ${context.l10n.commonPeopleCount(t.contributors)}'
                  : context.l10n.clanFundContributorsCount(t.contributors),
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
            tooltip: context.l10n.commonMore,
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
      label: Text(context.l10n.clanFundContribute),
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
                  label: context.l10n.clanFundClosed,
                  backgroundColor: AppTheme.surfaceSecondary(context),
                  textColor: AppTheme.inkSecondaryOf(context),
                ),
              ],
              IconButton(
                tooltip: context.l10n.commonMore,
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
                  _modeLabel(context.l10n, c.mode),
                  if (c.mode != 'free' && c.perUnit > 0)
                    '${formatVnd(c.perUnit)}/${_unitName(context.l10n, c.mode)}',
                  if (c.deadline.isNotEmpty) context.l10n.clanFundDeadline(c.deadline),
                ].join(' · '),
                style: HubText.caption(context),
              ),
              HubGap.sm,
              if (seeAll)
                Row(
                  children: [
                    _Stat(
                        label: context.l10n.clanFundCollected,
                        value: state.maskedVnd(t.collected)),
                    _Stat(
                        label: context.l10n.clanFundSpent, value: state.maskedVnd(t.spent)),
                    _Stat(
                        label: context.l10n.clanFundBalance,
                        value: state.maskedVnd(t.balance)),
                  ],
                )
              else
                Text(context.l10n.clanFundContributorsCount(t.contributors),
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
                Text(context.l10n.clanFundGoal(state.maskedVnd(c.goal)),
                    style: HubText.caption(context)),
              ],
              if (seeAll && state.fundExpected(c) != null) ...[
                HubGap.xs,
                Text(
                  '${context.l10n.clanFundExpected(state.maskedVnd(state.fundExpected(c)!))} '
                  '(${context.l10n.genealogyDinhCount(state.genealogy.dinhCount())}) · ${context.l10n.clanFundPaidFor(context.l10n.genealogyDinhCount(state.fundUnitsPaid(c.id)))}',
                  style: HubText.caption(context),
                ),
              ],
              if (!seeAll) ...[
                HubGap.xs,
                Text(context.l10n.clanFundAmountsHidden,
                    style: HubText.caption(context)),
              ],
            ],
          ),
        ),
        if (!c.closed &&
            (state.canManageFund ||
                state.currentAccessLevel(AppSpace.clan) !=
                    SpaceAccessLevel.viewer)) ...[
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
          SectionHeader(title: context.l10n.clanFundPendingHeading(pending.length)),
          HubGap.xs,
          HubListGroup(
              children: [for (final e in pending) _PendingRow(entry: e)]),
        ],
        HubGap.md,
        SectionHeader(title: context.l10n.clanFundLedgerHeading(ledger.length)),
        HubGap.xs,
        if (ledger.isEmpty)
          Text(context.l10n.clanFundNoEntries, style: HubText.bodySmall(context))
        else
          HubPaged<FundEntry>(
            items: ledger,
            builder: (context, visible) => HubListGroup(children: [
              for (final e in visible) _LedgerRow(campaign: c, entry: e),
            ]),
          ),
        HubGap.xs,
        Text(
            context.l10n.clanFundLedgerNote,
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
        HubSheetAction(
            'in', context.l10n.clanFundRecordCashIn, Icons.add_card_rounded),
        HubSheetAction('out', context.l10n.clanFundRecordExpense, Icons.receipt_long_rounded),
      ],
      if (state.canManageFund)
        HubSheetAction('edit', context.l10n.clanFundEdit, Icons.edit_outlined),
      if (state.canManageFund &&
          state.fundTotals(c.id).balance > 0 &&
          state.fundCampaigns.any((x) => x.id != c.id && !x.closed))
        HubSheetAction(
            'carry', context.l10n.clanFundCarry, Icons.move_down_rounded),
      HubSheetAction(
          'pdf', context.l10n.clanFundExportPdf, Icons.picture_as_pdf_outlined),
      if (state.canManageFund)
        HubSheetAction('image', context.l10n.fundSummaryMenu,
            Icons.image_outlined),
      if (state.canManageFund)
        HubSheetAction('close', c.closed ? context.l10n.clanFundReopen : context.l10n.clanFundCloseLedger,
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
    case 'image':
      await openFundSummaryImage(context, state, c);
    case 'edit':
      showFundCampaignForm(context, existing: c);
    case 'carry':
      final left = state.fundTotals(c.id).balance;
      final pick = await showHubSelectSheet<String>(
        context: context,
        title: context.l10n.clanFundCarryTitle(formatVnd(left)),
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
            context.l10n.clanFundCarried(formatVnd(left), state.fundCampaignById(to)!.title),
            icon: Icons.check_rounded);
      }
    case 'close':
      final waiting =
          state.pendingFundEntries.where((e) => e.campaignId == c.id).length;
      if (!c.closed && waiting > 0) {
        final go = await showHubDialog(
          context: context,
          title: context.l10n.clanFundStillPending(waiting),
          message:
              context.l10n.clanFundCloseWarning,
          confirmLabel: context.l10n.clanFundCloseAnyway,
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
      title: '${entry.personName} · ${state.maskedVnd(entry.amount)}',
      subtitle: [
        if (showCampaign && c != null) c.title,
        formatDdMmYyyy(entry.at),
        if (entry.note.isNotEmpty) entry.note,
      ].join(' · '),
      trailing: HubRowAction(
        label: context.l10n.commonConfirm,
        onPressed: () {
          state.confirmFundEntry(entry.id);
          showHubSnackBar(context, context.l10n.clanFundConfirmedOf(entry.personName),
              icon: Icons.check_rounded);
        },
      ),
      onTap: () async {
        final pick = await showHubActionSheet<String>(
          context: context,
          title: '${entry.personName} · ${formatVnd(entry.amount)}',
          actions: [
            HubSheetAction('ok', context.l10n.clanFundReceived, Icons.check_circle_outline_rounded),
            HubSheetAction('no', context.l10n.clanFundNotReceived, Icons.report_gmailerrorred_rounded),
          ],
        );
        if (!context.mounted) return;
        if (pick == 'ok') {
          state.confirmFundEntry(entry.id);
          showHubSnackBar(context, context.l10n.clanFundConfirmedOf(entry.personName), icon: Icons.check_rounded);
        } else if (pick == 'no') {
          state.rejectFundEntry(entry.id, reason: context.l10n.clanFundRejectNoMoney);
          showHubSnackBar(context, context.l10n.clanFundAskedRecheck(entry.personName), icon: Icons.info_outline_rounded);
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
      title = context.l10n.clanFundVoidOf(target == null ? '' : (target.isIn ? target.personName : target.note));
      amount = see ? state.maskedVnd(e.amount) : '';
      icon = Icons.undo_rounded;
      color = AppTheme.muted(context);
    } else if (e.isIn) {
      title = e.personName;
      amount = see ? '+${state.maskedVnd(e.amount)}' : context.l10n.clanFundPaid;
      icon = Icons.south_west_rounded;
      color = HubColors.success(context).fg;
    } else {
      title = e.note.isEmpty ? context.l10n.clanFundExpense : e.note;
      amount = see ? '-${state.maskedVnd(e.amount)}' : '';
      icon = Icons.north_east_rounded;
      color = AppTheme.primaryAmber;
    }
    return HubListRow(
      icon: icon,
      iconColor: color,
      title: title,
      subtitle: [
        formatDdMmYyyy(e.at),
        if (e.isIn && e.units > 0) _unitCount(context.l10n, campaign.mode, e.units),
        if (e.isVoid && e.note.isNotEmpty) e.note,
        if (voidEntry != null) context.l10n.clanFundVoided,
        if (e.receiptPath != null) context.l10n.clanFundHasReceipt,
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
      title: e.isVoid ? context.l10n.clanFundAdjustment : (e.isIn ? e.personName : (e.note.isEmpty ? context.l10n.clanFundExpense : e.note)),
      subtitle: e.isVoid ? context.l10n.clanFundAdjustmentHint : (e.isIn ? context.l10n.clanFundContribute : context.l10n.clanFundExpense),
      tags: [
        if (voidEntry != null) context.l10n.clanFundVoided,
        if (e.isIn && !e.confirmed) context.l10n.clanFundPending,
      ],
      lines: [
        if (see) HubDetailLine(Icons.payments_outlined, context.l10n.commonAmount, state.maskedVnd(e.amount)),
        HubDetailLine(Icons.event_outlined, context.l10n.commonDate, formatDdMmYyyy(e.at)),
        if (e.isIn && e.units > 0)
          HubDetailLine(Icons.groups_outlined, campaign.mode == 'dinh' ? context.l10n.genealogyDinh : context.l10n.clanFundHouseholdsLabel, '${e.units}'),
        if (e.confirmedBy.isNotEmpty) HubDetailLine(Icons.verified_outlined, context.l10n.clanFundConfirmedBy, e.confirmedBy),
        if (e.recordedBy.isNotEmpty) HubDetailLine(Icons.edit_note_rounded, context.l10n.clanFundRecordedBy, e.recordedBy),
        if (voidEntry != null)
          HubDetailLine(Icons.undo_rounded, context.l10n.clanFundVoidedOn(formatDdMmYyyy(voidEntry.at)),
              voidEntry.note.isEmpty ? voidEntry.personName : voidEntry.note),
      ],
      note: e.isIn && e.note.isNotEmpty ? e.note : null,
      primaryLabel: e.receiptPath != null ? context.l10n.clanFundViewReceipt : null,
      primaryIcon: Icons.image_outlined,
      onPrimary: e.receiptPath == null
          ? null
          : () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(
                  child: HubRemoteImage(
                    pathOrRef: e.receiptPath,
                    fit: BoxFit.contain,
                    fallback: Padding(
                      padding: const EdgeInsets.all(HubSpacing.lg),
                      child: Text(context.l10n.commonCannotOpenImage),
                    ),
                  ),
                ),
              ),
      deleteLabel: context.l10n.clanFundVoidEntry,
      onDelete: canVoid ? () => _askVoid(context, state) : null,
    );
  }

  Future<void> _askVoid(BuildContext context, FamilyHubState state) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.clanFundVoidTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.clanFundVoidExplain),
            HubGap.sm,
            TextField(
              controller: ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: context.l10n.clanFundVoidReason),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.l10n.commonKeep)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: HubColors.danger(ctx).fg),
            onPressed: () {
              if (ctrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: Text(context.l10n.clanFundVoidEntry),
          ),
        ],
      ),
    );
    if (ok == true) {
      state.voidFundEntry(entry.id, reason: ctrl.text);
      if (context.mounted) {
        showHubSnackBar(context, context.l10n.clanFundVoidDone, icon: Icons.undo_rounded);
      }
    }
  }
}

/// Đóng góp: pick how many hộ/đinh (or type an amount), then scan the QR.
/// [cash] is the treasurer recording money handed over in person.
Future<void> showContributeForm(BuildContext context, FundCampaign c, {bool cash = false}) async {
  if (await stopIfClanModuleLocked(context, context.l10n.clanFundModuleName) ||
      !context.mounted) {
    return;
  }
  final state = FamilyHubScope.of(context);
  if (cash && !state.canManageFund) return;
  if (!state.canManageFund &&
      state.currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.viewer) {
    return;
  }
  final l10n = context.l10n;
  final nameCtrl = TextEditingController(text: cash ? '' : state.actingDisplayName);
  final amountCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  var units = 1;
  final perUnit = c.mode == 'free' ? 0 : c.perUnit;
  int amount() => perUnit > 0 ? units * perUnit : parseMoney(amountCtrl.text);

  return openFullScreenForm(
    context: context,
    title: cash ? l10n.clanFundRecordCashTitle : l10n.clanFundContributeTo(c.title),
    saveLabel: cash ? l10n.clanFundRecordToLedger : l10n.clanFundMakeQr,
    onSave: (pageCtx, _) async {
      final name = nameCtrl.text.trim();
      if (name.isEmpty || amount() <= 0) {
        showHubSnackBar(pageCtx, l10n.clanFundNeedNameAmount);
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
          showHubSnackBar(pageCtx, l10n.clanFundClosedNoMore);
          return false;
        }
        showHubSnackBar(pageCtx, l10n.clanFundRecordedOf(name), icon: Icons.check_rounded);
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
        title: cash ? l10n.clanFundWhoPaid : l10n.clanFundPayer,
        children: [
          TextField(
            controller: nameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: l10n.commonFullName),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: l10n.commonAmount,
        children: [
          if (perUnit > 0) ...[
            Text(l10n.clanFundPerUnitLine(_modeLabel(l10n, c.mode), formatVnd(perUnit), _unitName(l10n, c.mode)),
                style: HubText.bodySmall(ctx)),
            HubGap.xs,
            Row(
              children: [
                IconButton.outlined(
                  tooltip: l10n.commonFewer,
                  onPressed: units > 1 ? () => setForm(() => units--) : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                Expanded(
                  child: Center(
                    child: Text(_unitCount(l10n, c.mode, units),
                        style: HubText.heading(ctx)),
                  ),
                ),
                IconButton.outlined(
                  tooltip: l10n.commonMore,
                  onPressed: () => setForm(() => units++),
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            HubGap.xs,
            Text(l10n.clanFundTotal(formatVnd(amount())), style: HubText.title(ctx).copyWith(fontWeight: FontWeight.w700)),
          ] else
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setForm(() {}),
              decoration: InputDecoration(labelText: l10n.clanFundFreeAmount, suffixText: vndSign),
            ),
          if (cash) ...[
            HubGap.sm,
            TextField(
              controller: noteCtrl,
              decoration: InputDecoration(labelText: l10n.commonNote),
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
  final l10n = context.l10n;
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
                Text(l10n.clanFundScanToTransfer,
                    style: HubText.heading(ctx), textAlign: TextAlign.center),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.clanFundScanToTransfer,
                        style: HubText.heading(ctx),
                      ),
                    ),
                    const CloseButton(),
                  ],
                ),
              HubGap.sm,
              if (payload == null)
                Text(
                    l10n.clanFundNoAccountPayCash,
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
                        tooltip: l10n.clanFundCopyAccountNo,
                        icon: const Icon(Icons.copy_rounded),
                        onPressed: () => Clipboard.setData(
                            ClipboardData(text: acc.accountNo)),
                      )),
                  HubListRow(
                      icon: Icons.payments_outlined,
                      title: formatVnd(amount),
                      subtitle: l10n.commonAmount),
                  HubListRow(
                      icon: Icons.short_text_rounded,
                      title: message,
                      subtitle: l10n.clanFundTransferContent,
                      trailing: IconButton(
                        tooltip: l10n.clanFundCopyContent,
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
                      note: ctx.l10n.clanFundNoteQrTransfer,
                      byTransfer: true,
                    );
                    Navigator.pop(ctx);
                    showHubSnackBar(
                        context,
                        sent == null
                            ? l10n.clanFundClosedAskTreasurer
                            : l10n.clanFundTreasurerNotified,
                        icon: sent == null
                            ? Icons.info_outline_rounded
                            : Icons.check_rounded);
                  },
                  child: Text(l10n.clanFundIHaveTransferred),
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
  if (await stopIfClanModuleLocked(context, context.l10n.clanFundModuleName) ||
      !context.mounted) {
    return;
  }
  final state = FamilyHubScope.of(context);
  if (!state.canManageFund) return;
  final l10n = context.l10n;
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  final goalCtrl = TextEditingController(text: (existing?.goal ?? 0) > 0 ? '${existing!.goal}' : '');
  final perCtrl = TextEditingController(text: (existing?.perUnit ?? 0) > 0 ? '${existing!.perUnit}' : '');
  var mode = existing?.mode ?? 'household';
  var hide = existing?.hideAmounts ?? true;
  DateTime? deadline =
      existing == null || existing.deadline.isEmpty ? null : parseDdMmYyyy(existing.deadline);
  // Once money is in, the way of sharing stays as it was.
  final lockMode = existing != null && state.fundEntriesFor(existing.id).isNotEmpty;
  return openFullScreenForm(
    context: context,
    title: existing == null ? l10n.clanFundCreate : l10n.clanFundEdit,
    saveLabel: existing == null ? l10n.clanFundCreateShort : l10n.commonSave,
    onSave: (pageCtx, _) {
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, l10n.clanFundNeedTitle);
        return false;
      }
      if (mode != 'free' && parseMoney(perCtrl.text) <= 0) {
        showHubSnackBar(pageCtx, l10n.clanFundNeedPerUnit(_unitName(l10n, mode)));
        return false;
      }
      if (existing != null) {
        state.updateFundCampaign(existing.copyWith(
          title: titleCtrl.text.trim(),
          goal: parseMoney(goalCtrl.text),
          deadline: deadline == null ? '' : formatDdMmYyyy(deadline!),
          mode: mode,
          perUnit: mode == 'free' ? 0 : parseMoney(perCtrl.text),
          hideAmounts: hide,
        ));
        return true;
      }
      final c = state.createFundCampaign(
        title: titleCtrl.text,
        goal: parseMoney(goalCtrl.text),
        deadline: deadline == null ? '' : formatDdMmYyyy(deadline!),
        mode: mode,
        perUnit: parseMoney(perCtrl.text),
        hideAmounts: hide,
      );
      if (c == null) return false;
      Navigator.pop(pageCtx);
      openFundCampaign(context, c.id);
      return false;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: l10n.clanFundCampaignSection,
        children: [
          TextField(
            controller: titleCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l10n.clanFundCampaignName),
          ),
          HubGap.sm,
          if (!lockMode) HubChoiceChips<String>(
            label: l10n.clanFundHowToPay,
            value: mode,
            options: [
              for (final m in fundModeLabels.keys) HubSelectOption(value: m, label: _modeLabel(l10n, m)),
            ],
            onChanged: (v) => setForm(() => mode = v),
          ),
          if (mode != 'free') ...[
            HubGap.sm,
            TextField(
              controller: perCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: l10n.clanFundPerUnitPays(_unitName(l10n, mode)), suffixText: vndSign),
            ),
          ],
          HubGap.sm,
          TextField(
            controller: goalCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: l10n.clanFundGoalOptional, suffixText: vndSign),
          ),
          HubGap.sm,
          OutlinedButton.icon(
            icon: const Icon(Icons.event_outlined),
            label: Text(deadline == null ? l10n.clanFundPickDeadline : l10n.clanFundDeadlineOn(formatDdMmYyyy(deadline!))),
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
            title: Text(l10n.clanFundHideAmounts),
            subtitle: Text(l10n.clanFundHideAmountsHint),
          ),
        ],
      ),
    ],
  );
}

Future<void> showFundExpenseForm(BuildContext context, FundCampaign c) async {
  if (await stopIfClanModuleLocked(context, context.l10n.clanFundModuleName) ||
      !context.mounted) {
    return;
  }
  final state = FamilyHubScope.of(context);
  if (!state.canManageFund) return;
  final l10n = context.l10n;
  final entryId = state.nextFundEntryId();
  final titleCtrl = TextEditingController();
  final amountCtrl = TextEditingController();
  String? receipt;
  return openFullScreenForm(
    context: context,
    title: l10n.clanFundRecordExpense,
    saveLabel: l10n.clanFundRecordToLedger,
    onSave: (pageCtx, _) async {
      final amount = parseMoney(amountCtrl.text);
      if (titleCtrl.text.trim().isEmpty || amount <= 0) {
        showHubSnackBar(pageCtx, l10n.clanFundNeedNoteAmount);
        return false;
      }
      final left = state.fundTotals(c.id).balance;
      if (amount > left) {
        final go = await showHubDialog(
          context: pageCtx,
          title: l10n.clanFundOverspendTitle,
          message: l10n.clanFundOverspendMessage(formatVnd(left < 0 ? 0 : left), formatVnd(amount)),
          confirmLabel: l10n.clanFundRecordAnyway,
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
        showHubSnackBar(pageCtx, l10n.clanFundClosedNoMore);
        return false;
      }
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: l10n.clanFundExpense,
        children: [
          TextField(
            controller: titleCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l10n.clanFundSpentOn),
          ),
          HubGap.sm,
          TextField(
            controller: amountCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: l10n.commonAmount, suffixText: vndSign),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: l10n.clanFundReceiptPhoto,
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
              child: hubButtonLabel(l10n.commonRemovePhoto),
            ),
            HubGap.xs,
          ],
          Row(
            children: [
              for (final (src, label, icon) in [
                (ImageSource.camera, l10n.commonTakePhoto, Icons.photo_camera_outlined),
                (ImageSource.gallery, l10n.commonChoosePhoto, Icons.photo_library_outlined),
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
  if (await stopIfClanModuleLocked(context, context.l10n.clanFundModuleName) ||
      !context.mounted) {
    return;
  }
  final state = FamilyHubScope.of(context);
  if (!state.canManageFund) return;
  final l10n = context.l10n;
  final cur = state.fundAccount;
  var bin = cur.bankBin.isEmpty ? null : cur.bankBin;
  final noCtrl = TextEditingController(text: cur.accountNo);
  final nameCtrl = TextEditingController(text: cur.accountName);
  return openFullScreenForm(
    context: context,
    title: l10n.clanFundAccountTitle,
    onSave: (pageCtx, _) {
      if (bin == null || noCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, l10n.clanFundNeedBankAccount);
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
        title: l10n.clanFundTreasurerAccount,
        children: [
          HubSelectField<String>(
            label: l10n.clanFundBank,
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
            decoration: InputDecoration(labelText: l10n.clanFundAccountNo),
          ),
          HubGap.sm,
          TextField(
            controller: nameCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(labelText: l10n.clanFundAccountName),
          ),
          HubGap.xs,
          Text(l10n.clanFundVietQrNote,
              style: HubText.caption(ctx)),
        ],
      ),
    ],
  );
}
