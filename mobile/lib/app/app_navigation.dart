part of '../main.dart';

/// Logo ở đầu thanh bên màn rộng: đúng cụm logo ở màn bắt đầu (biểu tượng +
/// chữ Gia Ký kèm khẩu hiệu, cùng tỉ lệ), tô dải màu như màn mở app.
class _SidebarBrand extends StatelessWidget {
  const _SidebarBrand();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.l10n.onboardingAppLabel,
      child: ExcludeSemantics(
        child: Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: AppTheme.brandGradient.createShader,
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Tỉ lệ 30 : 26 như màn bắt đầu, phóng to 1,6 lần.
                  Image(
                    image: AssetImage('assets/brand/giaky_mark_white.png'),
                    height: 48,
                    filterQuality: FilterQuality.medium,
                  ),
                  SizedBox(width: 13),
                  Image(
                    image: AssetImage('assets/brand/giaky_wordmark_white.png'),
                    height: 42,
                    filterQuality: FilterQuality.medium,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WideNavigationSidebar extends StatelessWidget {
  final double width;
  final FamilyHubState state;
  final Color accentColor;
  final IconData spaceIcon;
  final int currentIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onOpenSpacePicker;
  final VoidCallback onOpenInbox;
  final VoidCallback onOpenSettings;
  final VoidCallback onTogglePrivacy;

  const _WideNavigationSidebar({
    required this.width,
    required this.state,
    required this.accentColor,
    required this.spaceIcon,
    required this.currentIndex,
    required this.onTabSelected,
    required this.onOpenSpacePicker,
    required this.onOpenInbox,
    required this.onOpenSettings,
    required this.onTogglePrivacy,
  });

  Color _readableAccent(bool dark, Color color) {
    if (!dark) return color;
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness(hsl.lightness.clamp(0.62, 0.78)).toColor();
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final season = state.activeSeasonalTheme;
    final activeFg = _readableAccent(dark, accentColor);
    final unread = state.totalUnreadInboxCount;
    final showPrivacyBtn = state.appSettings.showPrivacyButtonOnAppBar;
    final privacyOn = state.isPrivacyMode;
    final showSosBtn = state.appSettings.showSosButton;
    final items = [
      (
        icon: Icons.wb_sunny_rounded,
        outline: Icons.wb_sunny_outlined,
        label: context.l10n.commonToday,
      ),
      (
        icon: Icons.calendar_month_rounded,
        outline: Icons.calendar_month_outlined,
        label: context.l10n.navCalendar,
      ),
      (
        icon: Icons.auto_stories_rounded,
        outline: Icons.auto_stories_outlined,
        label: context.l10n.navNotebook,
      ),
      (
        icon: spaceIcon,
        outline: spaceIcon,
        label: state.spaceHubNavLabel,
      ),
    ];

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        border: Border(
          right: BorderSide(color: AppTheme.divider(context), width: 0.8),
        ),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                HubSpacing.sm,
                HubSpacing.md,
                HubSpacing.sm,
                HubSpacing.xs,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(
                      HubSpacing.xs,
                      HubSpacing.xxs,
                      HubSpacing.xs,
                      0,
                    ),
                    child: _SidebarBrand(),
                  ),
                  const SizedBox(height: HubSpacing.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: HubSpacing.xxs,
                    ),
                    child: Text(
                      context.l10n.navActiveSpace,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Container(
                    padding: const EdgeInsets.all(HubSpacing.xs),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceSecondary(context),
                      borderRadius: HubRadius.mdAll,
                      border: Border.all(
                        color: season.isActive
                            ? accentColor.withValues(alpha: dark ? 0.35 : 0.25)
                            : AppTheme.border(context),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HubClickable(
                          borderRadius: HubRadius.smAll,
                          onTap: onOpenSpacePicker,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: HubSpacing.xxs,
                              vertical: HubSpacing.xxs,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: accentColor.withValues(
                                      alpha: dark ? 0.22 : 0.14,
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    spaceIcon,
                                    color: activeFg,
                                    size: 16,
                                  ),
                                ),
                                const SizedBox(width: HubSpacing.xs),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        state.spaceTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: HubFontSize.small,
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.ink(context),
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                      Text(
                                        state.activeSpace.shortLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: HubFontSize.caption,
                                          fontWeight: FontWeight.w600,
                                          color: activeFg,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.unfold_more_rounded,
                                  size: 18,
                                  color: AppTheme.muted(context),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: HubSpacing.sm,
                  vertical: HubSpacing.xs,
                ),
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(height: HubSpacing.xxs),
                    _buildNavItem(context, i, items[i], dark, activeFg),
                  ],
                ],
              ),
            ),
            Divider(height: 1, thickness: 0.8, color: AppTheme.divider(context)),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                HubSpacing.sm,
                HubSpacing.xs,
                HubSpacing.sm,
                HubSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: context.l10n.navInboxTooltip,
                    child: HubClickable(
                      borderRadius: HubRadius.smAll,
                      onTap: onOpenInbox,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: HubSpacing.sm,
                          vertical: HubSpacing.xs,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              unread > 0
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_outlined,
                              size: 20,
                              color:
                                  unread > 0 ? activeFg : AppTheme.ink(context),
                            ),
                            const SizedBox(width: HubSpacing.sm),
                            Expanded(
                              child: Text(
                                context.l10n.navInbox,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: HubFontSize.small,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.ink(context),
                                ),
                              ),
                            ),
                            if (unread > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: HubSpacing.xs,
                                  vertical: 2,
                                ),
                                constraints: const BoxConstraints(minWidth: 22),
                                decoration: BoxDecoration(
                                  color: AppTheme.loveRose,
                                  borderRadius: HubRadius.pillAll,
                                ),
                                child: Text(
                                  unread > 99 ? '99+' : '$unread',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: HubFontSize.caption,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Tooltip(
                    message: context.l10n.settingsTitle,
                    child: HubClickable(
                      borderRadius: HubRadius.smAll,
                      onTap: onOpenSettings,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: HubSpacing.sm,
                          vertical: HubSpacing.xs,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.settings_rounded,
                              size: 20,
                              color: AppTheme.ink(context),
                            ),
                            const SizedBox(width: HubSpacing.sm),
                            Expanded(
                              child: Text(
                                context.l10n.settingsTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: HubFontSize.small,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.ink(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (showPrivacyBtn) ...[
                    const SizedBox(height: HubSpacing.xxs),
                    Tooltip(
                      message: privacyOn
                          ? context.l10n.privacyTurnOff
                          : context.l10n.privacyHideAmounts,
                      child: HubClickable(
                        borderRadius: HubRadius.smAll,
                        onTap: onTogglePrivacy,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: HubSpacing.sm,
                            vertical: HubSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: privacyOn
                                ? AppTheme.tintAmber(context)
                                : Colors.transparent,
                            borderRadius: HubRadius.smAll,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                privacyOn
                                    ? Icons.visibility_off_rounded
                                    : Icons.visibility_outlined,
                                size: 20,
                                color: privacyOn
                                    ? AppTheme.onTintAmber(context)
                                    : AppTheme.muted(context),
                              ),
                              const SizedBox(width: HubSpacing.sm),
                              Expanded(
                                child: Text(
                                  privacyOn ? context.l10n.privacyHiding : context.l10n.privacyHideShort,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: HubFontSize.small,
                                    fontWeight: FontWeight.w600,
                                    color: privacyOn
                                        ? AppTheme.onTintAmber(context)
                                        : AppTheme.ink(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (showSosBtn) ...[
                    const SizedBox(height: HubSpacing.xs),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: HubSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          const SosHeaderButton(),
                          const SizedBox(width: HubSpacing.xs),
                          Expanded(
                            child: Text(
                              context.l10n.sosHoldToCall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: HubFontSize.caption,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.muted(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(
    BuildContext context,
    int idx,
    ({IconData icon, IconData outline, String label}) item,
    bool dark,
    Color activeFg,
  ) {
    final active = idx == currentIndex;
    return HubClickable(
      borderRadius: HubRadius.smAll,
      onTap: () => onTabSelected(idx),
      child: AnimatedContainer(
        duration: HubMotion.normal,
        curve: Curves.easeOutCubic,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(
          horizontal: HubSpacing.sm,
          vertical: HubSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: active
              ? accentColor.withValues(alpha: dark ? 0.22 : 0.12)
              : Colors.transparent,
          borderRadius: HubRadius.smAll,
        ),
        child: Row(
          children: [
            Icon(
              active ? item.icon : item.outline,
              size: 22,
              color: active ? activeFg : AppTheme.muted(context),
            ),
            const SizedBox(width: HubSpacing.sm),
            Expanded(
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: active ? activeFg : AppTheme.ink(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderIconPill extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final Color color;
  final Color bgColor;
  final VoidCallback onTap;

  const _HeaderIconPill({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.bgColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bgColor,
        shape: const CircleBorder(),
        elevation: 0,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.border(context)),
              boxShadow: dark ? const [] : AppTheme.softShadow,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
        ),
      ),
    );
  }
}

class _RefinedBottomDock extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final String spaceLabel;
  final IconData spaceIcon;
  final Color accentColor;

  const _RefinedBottomDock({
    required this.currentIndex,
    required this.onSelected,
    required this.spaceLabel,
    required this.spaceIcon,
    required this.accentColor,
    this.vertical = false,
  });

  /// Side-rail layout for wide screens.
  final bool vertical;

  Color _readableAccent(bool dark) {
    if (!dark) return accentColor;
    // Lift dark-mode icon/text luminance while preserving space hue
    final hsl = HSLColor.fromColor(accentColor);
    return hsl.withLightness(hsl.lightness.clamp(0.62, 0.78)).toColor();
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final activeFg = _readableAccent(dark);
    final items = [
      (icon: Icons.wb_sunny_rounded, outline: Icons.wb_sunny_outlined, label: context.l10n.commonToday),
      (icon: Icons.calendar_month_rounded, outline: Icons.calendar_month_outlined, label: context.l10n.navCalendar),
      (icon: Icons.auto_stories_rounded, outline: Icons.auto_stories_outlined, label: context.l10n.navNotebook),
      (icon: spaceIcon, outline: spaceIcon, label: spaceLabel),
    ];

    Widget tile(int idx) {
      final item = items[idx];
      final active = idx == currentIndex;
      return InkWell(
        onTap: () => onSelected(idx),
        borderRadius: HubRadius.smAll,
        child: AnimatedContainer(
          duration: HubMotion.normal,
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
          decoration: BoxDecoration(
            color: active
                ? accentColor.withValues(alpha: dark ? 0.22 : 0.12)
                : Colors.transparent,
            borderRadius: HubRadius.smAll,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                active ? item.icon : item.outline,
                size: 24,
                color: active ? activeFg : AppTheme.muted(context),
              ),
              HubGap.xxs,
              Text(
                item.label,
                style: TextStyle(
                  fontSize: vertical ? 13 : HubFontSize.caption,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: active ? activeFg : AppTheme.muted(context),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );
    }

    if (vertical) {
      return Container(
        width: 96,
        decoration: BoxDecoration(
          color: AppTheme.cardColor(context),
          border: Border(
            right: BorderSide(color: AppTheme.divider(context), width: 0.8),
          ),
        ),
        child: SafeArea(
          right: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: HubSpacing.xs,
              vertical: HubSpacing.md,
            ),
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) HubGap.xs,
                  tile(i),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        border: Border(
          top: BorderSide(
            color: AppTheme.divider(context),
            width: 0.8,
          ),
        ),
        boxShadow: dark
            ? const []
            : [
                BoxShadow(
                  color: AppTheme.primaryDeepPine.withValues(alpha: 0.05),
                  blurRadius: 20,
                  offset: const Offset(0, -4),
                ),
              ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: HubSpacing.sm,
            vertical: HubSpacing.xs,
          ),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++) Expanded(child: tile(i)),
            ],
          ),
        ),
      ),
    );
  }
}
