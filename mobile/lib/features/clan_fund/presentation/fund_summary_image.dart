import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/cloud/cloud_scope.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/services/platform_file_share.dart';
import '../../../core/state/app_state.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/hub_components.dart';
import '../../onboarding/presentation/web_qr_login.dart' show isWebBuild;
import '../domain/fund_summary.dart';

// DEC-040: ảnh tóm tắt một đợt quỹ để thủ quỹ gửi vào nhóm của họ. Ảnh
// dựng ngay trên máy, không gửi lên máy chủ, không lưu lại trong app.

/// Gửi ảnh đi: điện thoại mở bảng chia sẻ, web tải tệp về.
typedef FundSummarySharer = Future<void> Function(
    Uint8List png, String fileName, String text);

Future<void> _shareWithPlatform(
        Uint8List png, String fileName, String text) =>
    PlatformFileShare.shareGeneratedFile(
      bytes: png,
      fileName: fileName,
      mimeType: 'image/png',
      subject: text,
      text: text,
    );

/// Mở màn xem trước ảnh tóm tắt của đợt [c].
Future<void> openFundSummaryImage(
  BuildContext context,
  FamilyHubState state,
  FundCampaign c,
) {
  final entries = state.fundEntriesFor(c.id);
  final summary = FundSummary.build(
    clanName: state.spaceTitleFor(AppSpace.clan),
    campaign: c,
    entries: entries,
    totals: state.fundTotals(c.id),
    voidedIds: {
      for (final e in entries)
        if (state.isFundEntryVoided(e.id)) e.id
    },
  );
  final clanSync = CloudScope.maybeOf(context)?.clanSync;
  final offline = clanSync?.status.value == SyncStatus.offline;
  return Navigator.of(context).push(HubPageRoute<void>(
    builder: (_) => FundSummaryScreen(
      summary: summary,
      madeAt: hubNow(),
      asOf: offline ? clanSync?.lastSyncedAt : null,
      fileName: 'tom_tat_quy_${c.id}.png',
    ),
  ));
}

class FundSummaryScreen extends StatefulWidget {
  final FundSummary summary;
  final DateTime madeAt;

  /// Lúc mất mạng: giờ số liệu được đồng bộ lần cuối.
  final DateTime? asOf;
  final String fileName;
  final bool? isWeb;
  final FundSummarySharer? sharer;

  const FundSummaryScreen({
    super.key,
    required this.summary,
    required this.madeAt,
    required this.fileName,
    this.asOf,
    this.isWeb,
    this.sharer,
  });

  @override
  State<FundSummaryScreen> createState() => _FundSummaryScreenState();
}

class _FundSummaryScreenState extends State<FundSummaryScreen> {
  final _boundary = GlobalKey();

  bool get _isWeb => widget.isWeb ?? isWebBuild;

  Future<Uint8List?> _capture() async {
    final render = _boundary.currentContext?.findRenderObject();
    if (render is! RenderRepaintBoundary) return null;
    final image = await render.toImage(pixelRatio: 3);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  Future<void> _share() async {
    final l10n = context.l10n;
    final text = l10n.fundSummaryShareText(widget.summary.campaignTitle);
    try {
      final png = await _capture();
      if (png == null) throw StateError('no image');
      await (widget.sharer ?? _shareWithPlatform)(png, widget.fileName, text);
    } catch (_) {
      if (!mounted) return;
      showHubSnackBar(context, l10n.fundSummaryFailed,
          icon: Icons.error_outline_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(title: Text(context.l10n.fundSummaryTitle)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(HubSpacing.md),
                child: Center(
                  child: RepaintBoundary(
                    key: _boundary,
                    child: FundSummaryCard(
                      summary: widget.summary,
                      madeAt: widget.madeAt,
                      asOf: widget.asOf,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(HubSpacing.md),
              child: HubButton(
                label: _isWeb
                    ? context.l10n.fundSummaryDownload
                    : context.l10n.fundSummaryShare,
                icon: _isWeb ? Icons.download_rounded : Icons.share_rounded,
                expand: true,
                onPressed: _share,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ảnh dọc chữ to. Luôn nền sáng, để ảnh giống nhau dù máy đang ở chế độ tối.
class FundSummaryCard extends StatelessWidget {
  final FundSummary summary;
  final DateTime madeAt;
  final DateTime? asOf;

  const FundSummaryCard({
    super.key,
    required this.summary,
    required this.madeAt,
    this.asOf,
  });

  static const width = 360.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final s = summary;
    const ink = AppTheme.inkPrimary;
    const muted = AppTheme.inkSecondary;
    const small = TextStyle(fontSize: 14, color: muted, height: 1.3);
    final asOf = this.asOf;
    return Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderNeutral),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(fontSize: 16, color: ink, height: 1.3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.clanName,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
            const SizedBox(height: 4),
            Text(
              l10n.fundSummaryCampaign(s.campaignTitle),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, color: ink),
            ),
            if (s.closed) ...[
              const SizedBox(height: 4),
              Text(l10n.fundSummaryClosed,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryAmberDark)),
            ],
            const SizedBox(height: 16),
            _BigFigure(
                label: l10n.fundSummaryCollected,
                amount: s.collected,
                color: AppTheme.primaryEmeraldDark),
            _BigFigure(
                label: l10n.fundSummarySpent,
                amount: s.spent,
                color: AppTheme.loveRoseDark),
            _BigFigure(
                label: l10n.fundSummaryBalance,
                amount: s.balance,
                color: ink),
            const SizedBox(height: 6),
            Text(l10n.fundSummaryContributors(s.contributors),
                style: const TextStyle(fontSize: 16, color: ink)),
            if (s.empty) ...[
              const SizedBox(height: 12),
              Text(l10n.fundSummaryEmpty, style: small),
            ] else ...[
              const SizedBox(height: 16),
              Text(l10n.fundSummaryTopExpenses,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700, color: ink)),
              const SizedBox(height: 6),
              if (s.topExpenses.isEmpty)
                Text(l10n.fundSummaryNoExpenses, style: small)
              else
                for (final e in s.topExpenses) _ExpenseLine(entry: e),
            ],
            const SizedBox(height: 16),
            const Divider(height: 1, color: AppTheme.surfaceSubtle),
            const SizedBox(height: 10),
            Text(l10n.fundSummaryConfirmed(s.confirmedIns, s.totalIns),
                style: small),
            if (asOf != null)
              Text(
                  l10n.fundSummaryAsOf(formatHhMm(asOf.hour, asOf.minute),
                      formatDdMmYyyy(asOf)),
                  style: small),
            Text(l10n.fundSummaryMadeOn(formatDdMmYyyy(madeAt)), style: small),
          ],
        ),
      ),
    );
  }
}

class _BigFigure extends StatelessWidget {
  final String label;
  final int amount;
  final Color color;
  const _BigFigure(
      {required this.label, required this.amount, required this.color});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 17, color: AppTheme.inkSecondary)),
            ),
            Flexible(
              flex: 2,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  formatVnd(amount),
                  style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: color,
                      fontFeatures: const [ui.FontFeature.tabularFigures()]),
                ),
              ),
            ),
          ],
        ),
      );
}

class _ExpenseLine extends StatelessWidget {
  final FundEntry entry;
  const _ExpenseLine({required this.entry});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16)),
                  Text(formatDdMmYyyy(entry.at),
                      style: const TextStyle(
                          fontSize: 13, color: AppTheme.inkMuted)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(formatVnd(entry.amount),
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700)),
          ],
        ),
      );
}
