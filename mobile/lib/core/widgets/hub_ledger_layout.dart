// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'hub_adaptive.dart';

/// Khung so sach tren may tinh (tu 840px): thanh tren cung, cot giua la danh sach
/// va khung phai co dinh (tong quan hoac chi tiet). Dung cho Thu chi va Vay no.
///
/// Khong dung [VerticalDivider] de khong lan voi khung chia 2 cot cua Sổ tay.
class HubLedgerLayout extends StatelessWidget {
  final Widget topBar;
  final Widget center;
  final Widget? panel;
  final double availableWidth;

  const HubLedgerLayout({
    super.key,
    required this.topBar,
    required this.center,
    required this.availableWidth,
    this.panel,
  });

  static const panelKey = ValueKey('hub-ledger-panel');

  /// Khung phai chi hien khi cot giua con du rong (it nhat ~340px).
  static bool showsPanel(double width) => width >= 700;

  /// 360px, hoac 320px khi vung chua hep hon 1000px.
  static double panelWidthFor(double width) => width < 1000 ? 320 : 360;

  @override
  Widget build(BuildContext context) {
    final divider = AppTheme.divider(context);
    final panelWidth = panelWidthFor(availableWidth);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: divider)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              HubSpacing.lg,
              HubSpacing.sm,
              HubSpacing.lg,
              HubSpacing.sm,
            ),
            child: topBar,
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: HubLayoutScope(
                  availableWidth: panel == null
                      ? availableWidth
                      : availableWidth - panelWidth,
                  child: center,
                ),
              ),
              if (panel != null)
                Container(
                  key: panelKey,
                  width: panelWidth,
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: divider)),
                  ),
                  child: HubLayoutScope(
                    availableWidth: panelWidth,
                    child: panel!,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// So tom tat tren thanh tren cung (nhan nho + so tien dam).
class HubLedgerStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const HubLedgerStat({
    super.key,
    required this.label,
    required this.value,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            fontSize: HubFontSize.caption,
            color: AppTheme.muted(context),
          ),
        ),
        Text(
          value,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            fontSize: HubFontSize.body,
            fontWeight: FontWeight.w800,
            color: color ?? AppTheme.ink(context),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// Dau khung phai khi dang xem chi tiet: tieu de + nut X (Dong).
class HubLedgerPanelHeader extends StatelessWidget {
  final String title;
  final VoidCallback onClose;

  const HubLedgerPanelHeader({
    super.key,
    required this.title,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        HubSpacing.md,
        HubSpacing.xs,
        HubSpacing.xs,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: HubText.title(context),
            ),
          ),
          IconButton(
            tooltip: 'Đóng',
            icon: const Icon(Icons.close_rounded),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
