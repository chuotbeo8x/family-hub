part of '../main.dart';

class SessionExpiredBanner extends StatelessWidget {
  final CloudServices cloud;
  final FamilyHubState state;

  const SessionExpiredBanner({
    super.key,
    required this.cloud,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final text = Text(
      context.l10n.accountSessionExpired,
      style: TextStyle(
        fontSize: HubFontSize.caption,
        fontWeight: FontWeight.w700,
        color: AppTheme.onTintAmber(context),
      ),
    );
    final button = FilledButton(
      style: FilledButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm),
        minimumSize: const Size(0, 32),
      ),
      onPressed: () => reSignInExpiredSession(context, cloud, state),
      child: hubButtonLabel(context.l10n.accountSignInAgain),
    );
    final scaled =
        MediaQuery.textScalerOf(context).scale(HubFontSize.small) > 18;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: HubSpacing.md,
        vertical: HubSpacing.xs,
      ),
      color: AppTheme.tintAmber(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (scaled && constraints.maxWidth < HubBreakpoints.medium) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.lock_clock_rounded,
                      size: 16,
                      color: AppTheme.onTintAmber(context),
                    ),
                    const SizedBox(width: HubSpacing.xs),
                    Expanded(child: text),
                  ],
                ),
                const SizedBox(height: HubSpacing.xs),
                button,
              ],
            );
          }
          return Row(
            children: [
              Icon(
                Icons.lock_clock_rounded,
                size: 16,
                color: AppTheme.onTintAmber(context),
              ),
              const SizedBox(width: HubSpacing.xs),
              Expanded(child: text),
              const SizedBox(width: HubSpacing.xs),
              button,
            ],
          );
        },
      ),
    );
  }
}
