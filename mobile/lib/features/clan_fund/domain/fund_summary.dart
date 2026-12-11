import '../../../core/state/app_state.dart';

/// Số liệu cho ảnh tóm tắt một đợt quỹ (DEC-040). Cùng cách tính với bản
/// PDF: khoản thu chưa xác nhận và khoản đã huỷ không tính.
class FundSummary {
  final String clanName;
  final String campaignTitle;
  final int collected;
  final int spent;
  final int contributors;

  /// Tối đa [maxExpenses] khoản chi lớn nhất, lớn trước.
  final List<FundEntry> topExpenses;

  /// Khoản thu còn hiệu lực đã được thủ quỹ xác nhận / tất cả khoản thu
  /// còn hiệu lực (kể cả khoản chờ xác nhận).
  final int confirmedIns;
  final int totalIns;

  final bool closed;

  /// Đợt chưa có khoản thu chi nào còn hiệu lực.
  final bool empty;

  const FundSummary({
    required this.clanName,
    required this.campaignTitle,
    required this.collected,
    required this.spent,
    required this.contributors,
    required this.topExpenses,
    required this.confirmedIns,
    required this.totalIns,
    required this.closed,
    required this.empty,
  });

  static const maxExpenses = 5;

  int get balance => collected - spent;

  factory FundSummary.build({
    required String clanName,
    required FundCampaign campaign,
    required List<FundEntry> entries,
    required FundTotals totals,
    required Set<String> voidedIds,
  }) {
    final live = [
      for (final e in entries)
        if (!e.isVoid && !voidedIds.contains(e.id)) e
    ];
    final ins = live.where((e) => e.isIn).toList();
    final outs = live.where((e) => e.isOut).toList()
      ..sort((a, b) {
        final byAmount = b.amount.compareTo(a.amount);
        return byAmount != 0 ? byAmount : b.atIso.compareTo(a.atIso);
      });
    return FundSummary(
      clanName: clanName,
      campaignTitle: campaign.title,
      collected: totals.collected,
      spent: totals.spent,
      contributors: totals.contributors,
      topExpenses: outs.take(maxExpenses).toList(),
      confirmedIns: ins.where((e) => e.confirmed).length,
      totalIns: ins.length,
      closed: campaign.closed,
      empty: live.isEmpty,
    );
  }
}
