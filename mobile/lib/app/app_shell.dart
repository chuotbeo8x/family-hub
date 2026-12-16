part of '../main.dart';

class _FamilyHubShell extends StatefulWidget {
  const _FamilyHubShell();

  @override
  State<_FamilyHubShell> createState() => _FamilyHubShellState();
}

class _FamilyHubShellState extends State<_FamilyHubShell> {
  final ScrollController _todayScroll = ScrollController();
  final ScrollController _calendarScroll = ScrollController();
  final ScrollController _notebookScroll = ScrollController();
  final ScrollController _spaceScroll = ScrollController();

  @override
  void dispose() {
    _todayScroll.dispose();
    _calendarScroll.dispose();
    _notebookScroll.dispose();
    _spaceScroll.dispose();
    super.dispose();
  }

  ScrollController _controllerForTab(int idx) {
    switch (idx) {
      case 0:
        return _todayScroll;
      case 1:
        return _calendarScroll;
      case 2:
        return _notebookScroll;
      default:
        return _spaceScroll;
    }
  }

  void _handleTabSelected(FamilyHubState state, int idx) {
    HubHaptics.selection();
    if (state.currentTabIndex == idx) {
      final controller = _controllerForTab(idx);
      if (controller.hasClients && controller.offset > 0) {
        controller.animateTo(
          0,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      }
      return;
    }
    state.setTabIndex(idx);
  }

  void _openSettings(BuildContext context, int initialTab, {AppSpace? space}) {
    HubHaptics.selection();
    Navigator.of(context).push(
      HubPageRoute<void>(
        builder: (_) => SettingsScreen(
          initialTab: initialTab,
          initialSpace: space,
        ),
      ),
    );
  }

  void _showSpacePicker(BuildContext context, FamilyHubState state) {
    HubHaptics.selection();
    showHubAdaptiveSheet<void>(
      context: context,
      dialogMaxWidth: 480,
      sheetMaxWidth: HubBreakpoints.maxFormWidth,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final isDialog = ctx.hubUsesDialogOverlay;
        return SafeArea(
          top: !isDialog,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              isDialog ? HubSpacing.md : HubSpacing.sm,
              20,
              HubSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isDialog) ...[
                  const HubSheetHandle(),
                  const SizedBox(height: HubSpacing.md),
                  Text(
                    ctx.l10n.spaceSwitchTitle,
                    style: const TextStyle(
                      fontSize: HubFontSize.heading,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                ] else
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          ctx.l10n.spaceSwitchTitle,
                          style: const TextStyle(
                            fontSize: HubFontSize.heading,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      const Spacer(),
                      const CloseButton(),
                    ],
                  ),
                const SizedBox(height: HubSpacing.xxs),
                Text(
                  ctx.l10n.spaceSwitchHint,
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    color: AppTheme.muted(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.md),
              for (final sp in AppSpace.values) ...[
                for (final inst in state.spacesOfType(sp)) ...[
                  _spaceInstanceOption(
                    ctx,
                    parentContext: context,
                    state: state,
                    instance: inst,
                  ),
                  const SizedBox(height: HubSpacing.xs),
                ],
              ],
              if (!state.hasClan) ...[
                SoftSurfaceCard(
                  padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.sm, HubSpacing.xs, HubSpacing.sm),
                  border: Border.all(color: AppTheme.border(ctx)),
                  boxShadow: const [],
                  onTap: () {
                    Navigator.pop(ctx);
                    showClanStartSheet(context);
                  },
                  child: Row(
                    children: [
                      SoftIconBadge(icon: AppSpace.clan.icon, color: AppSpace.clan.defaultColor, size: 44),
                      const SizedBox(width: HubSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(ctx.l10n.commonClan, style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.body, color: AppTheme.ink(ctx))),
                            Text(ctx.l10n.spaceNoClanYet, style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(ctx))),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: AppTheme.muted(ctx)),
                    ],
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
              ],
              const SizedBox(height: HubSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.add_home_work_rounded, size: 18),
                      label: hubButtonLabel(ctx.l10n.spaceCreateNew),
                      onPressed: () {
                        Navigator.pop(ctx);
                        showCreateSpaceSheet(context, state);
                      },
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                      label: hubButtonLabel(ctx.l10n.onboardingEnterCodeTitle),
                      onPressed: () {
                        Navigator.pop(ctx);
                        showRedeemInviteSheet(context, state);
                      },
                    ),
                  ),
                ],
              ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _spaceInstanceOption(
    BuildContext ctx, {
    required BuildContext parentContext,
    required FamilyHubState state,
    required SpaceInstance instance,
  }) {
    final space = instance.type;
    final selected = state.activeSpace == space &&
        state.activeSpaceInstanceId(space) == instance.id;
    final cfg = instance.settings;
    final color = cfg.accentColor;
    final displayTitle = (space == AppSpace.personal && cfg.name == 'Sổ Cá Nhân') // l10n-ignore: saved default name
        ? ctx.l10n.spacePersonalBookNamed(state.userProfile.fullName)
        : (space == AppSpace.clan && cfg.clanBranch.isNotEmpty)
            ? '${cfg.name} (${cfg.clanBranch})'
            : cfg.name;

    Future<bool> switchToInstance() async {
      if (space == AppSpace.family &&
          state.isCloudBound &&
          !state.isExploreMode &&
          instance.id != state.cloudFamilyId) {
        final cloud = CloudScope.maybeOf(parentContext);
        final user = cloud?.auth.currentUser;
        if (cloud == null || user == null || state.cloudSessionExpired) {
          if (parentContext.mounted) {
            showHubSnackBar(
              parentContext,
              parentContext.l10n.spaceSessionExpiredFamily,
              icon: Icons.info_outline_rounded,
              accentColor: AppTheme.primaryAmber,
            );
          }
          return false;
        }
        try {
          // Đổi màn ngay; phần với máy chủ chạy nền, có thanh mảnh trên
          // cùng nội dung (SpaceSwitchingBar).
          await cloud.family.switchFamily(user, instance.id);
          return true;
        } catch (e) {
          if (parentContext.mounted) {
            showHubSnackBar(
              parentContext,
              parentContext.l10n.spaceSwitchFailed(
                  cloudErrorMessage(e, parentContext.l10n)),
              icon: Icons.info_outline_rounded,
              accentColor: AppTheme.primaryAmber,
            );
          }
          return false;
        }
      }
      state.selectSpaceInstance(instance.id);
      return true;
    }

    return SoftSurfaceCard(
      padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.sm, HubSpacing.xs, HubSpacing.sm),
      color: selected
          ? AppTheme.tintSurface(ctx, color)
          : AppTheme.cardColor(ctx),
      border: Border.all(
        color: selected ? Colors.transparent : AppTheme.border(ctx),
      ),
      boxShadow: selected && !AppTheme.isDark(ctx) ? AppTheme.softShadow : const [],
      onTap: () async {
        HubHaptics.selection();
        Navigator.pop(ctx);
        await switchToInstance();
      },
      child: Row(
        children: [
          SoftIconBadge(icon: space.icon, color: color, size: 44),
          const SizedBox(width: HubSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayTitle,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: HubFontSize.body,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.xxs),
                Text(
                  '${space.shortLabel} • ${cfg.subtitle}',
                  style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(ctx)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (selected)
            Padding(
              padding: const EdgeInsets.only(right: HubSpacing.xxs),
              child: Icon(Icons.check_circle_rounded, color: color, size: 22),
            ),
          IconButton(
            tooltip: ctx.l10n.spaceSettingsFor(space.shortLabel),
            icon: Icon(Icons.settings_outlined,
                size: 20, color: AppTheme.muted(ctx)),
            onPressed: () async {
              HubHaptics.selection();
              Navigator.pop(ctx);
              final switched = await switchToInstance();
              if (switched && parentContext.mounted) {
                _openSettings(parentContext, 2, space: space);
              }
            },
          ),
        ],
      ),
    );
  }

  IconData _spaceIcon(AppSpace space) {
    switch (space) {
      case AppSpace.personal:
        return Icons.person_rounded;
      case AppSpace.family:
        return Icons.home_rounded;
      case AppSpace.clan:
        return Icons.account_tree_rounded;
    }
  }

  Widget _buildSessionExpiredBanner(
    BuildContext context,
    CloudServices cloud,
    FamilyHubState state,
  ) =>
      SessionExpiredBanner(cloud: cloud, state: state);

  void _openInbox(BuildContext context) {
    HubHaptics.selection();
    Navigator.of(context).push(
      HubPageRoute<void>(
        builder: (_) => const InboxHubScreen(),
      ),
    );
  }

  void _togglePrivacyMode(BuildContext context, FamilyHubState state) {
    HubHaptics.light();
    final next = !state.isPrivacyMode;
    state.togglePrivacyMode(next);
    showHubSnackBar(
      context,
      next
          ? context.l10n.privacyHiddenSnack
          : context.l10n.privacyShownSnack,
      icon: next ? Icons.visibility_off_rounded : Icons.visibility_rounded,
      accentColor: next ? const Color(0xFFFBBF24) : const Color(0xFF34D399),
      duration: const Duration(seconds: 2),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final cloud = CloudScope.maybeOf(context);

    if (state.needsOnboarding) {
      return const OnboardingScreen();
    }

    // Chế Độ Người Cao Tuổi (Spec Section 6)
    if (state.isSeniorMode) {
      Future<void> confirmExitSeniorMode() async {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              ctx.l10n.seniorExitTitle,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            content: Text(
              ctx.l10n.seniorExitBody,
              style: const TextStyle(fontSize: HubFontSize.body, height: 1.45),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(
                  ctx.l10n.commonStay,
                  style: const TextStyle(fontSize: HubFontSize.body),
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(
                  ctx.l10n.seniorExitButton,
                  style: const TextStyle(fontSize: HubFontSize.body),
                ),
              ),
            ],
          ),
        );
        if (confirm == true) {
          state.toggleSeniorMode(false);
        }
      }

      final isWideSenior = context.hubUsesSplitView;
      final titleColumn = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              context.l10n.seniorModeBadge,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontSize: HubFontSize.caption,
                color: AppTheme.royalIndigo,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: HubSpacing.xxs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              context.l10n.notebookFamilyTitle,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontSize: HubFontSize.heading,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
            ),
          ),
        ],
      );

      final exitLabel = Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: HubSpacing.md,
          vertical: HubSpacing.sm,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isWideSenior
                ? 280
                : MediaQuery.sizeOf(context).width * 0.48,
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(
              fontSize: HubFontSize.small,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
            child: hubButtonLabel(context.l10n.seniorExitButton),
          ),
        ),
      );

      final exitPillButton = Material(
        color: AppTheme.inkPrimary,
        borderRadius: HubRadius.pillAll,
        child: isWideSenior
            ? HubClickable(
                borderRadius: HubRadius.pillAll,
                hoverColor: Colors.white.withValues(alpha: 0.14),
                onTap: confirmExitSeniorMode,
                child: exitLabel,
              )
            : InkWell(
                onTap: confirmExitSeniorMode,
                borderRadius: HubRadius.pillAll,
                child: exitLabel,
              ),
      );

      final seasonalBannerRow = Row(
        children: [
          Icon(
            state.activeSeasonalTheme.icon,
            color: const Color(0xFFFEF08A),
            size: 20,
          ),
          const SizedBox(width: HubSpacing.xs),
          Expanded(
            child: Text(
              state.activeSeasonalTheme.greetingIn(context.l10n),
              style: const TextStyle(
                fontSize: HubFontSize.body,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      );

      return Scaffold(
        backgroundColor: const Color(0xFFEEF2F6),
        appBar: isWideSenior
            ? AppBar(
                toolbarHeight: 70,
                backgroundColor: const Color(0xFFEEF2F6),
                automaticallyImplyLeading: false,
                titleSpacing: 0,
                title: HubContentFrame(
                  maxWidth: HubSpacing.maxContentWidth,
                  padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md),
                  child: Row(
                    children: [
                      Flexible(child: titleColumn),
                      const Spacer(),
                      exitPillButton,
                    ],
                  ),
                ),
              )
            : AppBar(
                toolbarHeight: 70,
                backgroundColor: const Color(0xFFEEF2F6),
                titleSpacing: 18,
                title: titleColumn,
                actions: [
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(right: HubSpacing.md),
                      child: exitPillButton,
                    ),
                  ),
                ],
              ),
        body: Column(
          children: [
            if (state.activeSeasonalTheme.isActive &&
                state.activeSeasonalTheme.greeting.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: HubSpacing.md,
                  vertical: HubSpacing.sm,
                ),
                color: state.activeSeasonalTheme.primaryLight,
                child: isWideSenior
                    ? HubContentFrame(
                        maxWidth: HubSpacing.maxContentWidth,
                        child: seasonalBannerRow,
                      )
                    : seasonalBannerRow,
              ),
            if (state.cloudSessionExpired && cloud != null)
              _buildSessionExpiredBanner(context, cloud, state),
            const Expanded(child: SeniorDashboardScreen()),
          ],
        ),
      );
    }

    // Giao diện chuẩn 4 Tab với Top Space Pill & Bottom Dock thích ứng Sáng/Tối + Mùa Lễ Hội
    final season = state.activeSeasonalTheme;
    final dark = AppTheme.isDark(context);
    final accent = season.isActive
        ? season.primaryFor(dark ? Brightness.dark : Brightness.light)
        : state.spaceSettings().accentColor;
    final showPrivacyBtn = state.appSettings.showPrivacyButtonOnAppBar;
    final privacyOn = state.isPrivacyMode;
    final windowClass = context.hubWindowClass;
    final isCompact = windowClass == HubWindowClass.compact;
    final isMedium = windowClass == HubWindowClass.medium;
    final isExpandedOrLarge =
        windowClass == HubWindowClass.expanded ||
        windowClass == HubWindowClass.large;
    final sidebarWidth = windowClass == HubWindowClass.large
        ? HubBreakpoints.largeSidebarWidth
        : HubBreakpoints.expandedSidebarWidth;

    final appBar = isExpandedOrLarge
        ? null
        : AppBar(
            toolbarHeight: 64,
            titleSpacing: 16,
            // Let the pills' soft shadows spill below the bar instead of being
            // cut on a hard line.
            clipBehavior: Clip.none,
            title: Semantics(
              container: true,
              button: true,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => _showSpacePicker(context, state),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(
                      HubSpacing.xs,
                      HubSpacing.xs,
                      HubSpacing.sm,
                      HubSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.cardColor(context),
                      borderRadius: HubRadius.pillAll,
                      border: Border.all(
                        color: season.isActive
                            ? accent.withValues(alpha: dark ? 0.35 : 0.25)
                            : AppTheme.border(context),
                      ),
                      boxShadow: dark ? const [] : AppTheme.softShadow,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: HubMotion.normal,
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: dark ? 0.22 : 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            _spaceIcon(state.activeSpace),
                            color: accent,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: HubSpacing.xs),
                        Flexible(
                          child: Text(
                            state.spaceTitle,
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(context),
                              letterSpacing: -0.2,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: HubSpacing.xxs),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: AppTheme.muted(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            actions: [
              if (state.appSettings.showSosButton) ...[
                const SosHeaderButton(),
                const SizedBox(width: HubSpacing.xs),
              ],
              if (showPrivacyBtn) ...[
                _HeaderIconPill(
                  tooltip: privacyOn
                      ? context.l10n.privacyTurnOff
                      : context.l10n.privacyHideAmounts,
                  icon: privacyOn
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_outlined,
                  color: privacyOn
                      ? AppTheme.onTintAmber(context)
                      : AppTheme.muted(context),
                  bgColor: privacyOn
                      ? AppTheme.tintAmber(context)
                      : AppTheme.cardColor(context),
                  onTap: () => _togglePrivacyMode(context, state),
                ),
                const SizedBox(width: HubSpacing.xs),
              ],
              Builder(builder: (ctx) {
                final unread = state.totalUnreadInboxCount;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _HeaderIconPill(
                      tooltip: context.l10n.navInboxTooltip,
                      icon: unread > 0
                          ? Icons.notifications_active_rounded
                          : Icons.notifications_outlined,
                      color: unread > 0 ? accent : AppTheme.ink(context),
                      bgColor: AppTheme.cardColor(context),
                      onTap: () => _openInbox(context),
                    ),
                    if (unread > 0)
                      Positioned(
                        top: -3,
                        right: -3,
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: HubSpacing.xxs, vertical: 1.5),
                            constraints: const BoxConstraints(minWidth: 18),
                            decoration: BoxDecoration(
                              color: AppTheme.loveRose,
                              borderRadius: HubRadius.pillAll,
                              border: Border.all(
                                color: AppTheme.canvasColor(context),
                                width: 1.5,
                              ),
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
                        ),
                      ),
                  ],
                );
              }),
              const SizedBox(width: HubSpacing.xs),
              Padding(
                padding: const EdgeInsets.only(right: HubSpacing.md),
                child: _HeaderIconPill(
                  tooltip: context.l10n.settingsTitle,
                  icon: Icons.settings_rounded,
                  color: AppTheme.ink(context),
                  bgColor: AppTheme.cardColor(context),
                  onTap: () => _openSettings(context, 0),
                ),
              ),
            ],
          );

    final body = Column(
      children: [
        // Seasonal accent line sits in its own gap so it never presses
        // against the space pill above or the filter chips below.
        if (season.isActive)
          Padding(
            padding: const EdgeInsets.only(top: HubSpacing.xs),
            child: Container(
              height: 2,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: season.heroGradient),
              ),
            ),
          ),
        // Default breathing room between the app bar and each tab's first row.
        const SizedBox(height: HubSpacing.sm),
        if (state.isExploreMode)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
                horizontal: HubSpacing.md, vertical: HubSpacing.xs),
            color: AppTheme.tintEmerald(context),
            child: Row(
              children: [
                Icon(
                  Icons.explore_rounded,
                  size: 15,
                  color: AppTheme.onTintEmerald(context),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: Text(
                    context.l10n.trialBanner,
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.onTintEmerald(context),
                    ),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding:
                        const EdgeInsets.symmetric(horizontal: HubSpacing.sm),
                    minimumSize: const Size(0, 28),
                    textStyle: const TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () async {
                    HubHaptics.selection();
                    await state.exitExploreMode();
                  },
                  child: hubButtonLabel(context.l10n.accountExitTrial),
                ),
              ],
            ),
          ),
        // No banner when privacy mode is on: the eye button in the app bar
        // already switches to a crossed-out eye on a tinted background.
        if (state.cloudSessionExpired && cloud != null)
          _buildSessionExpiredBanner(context, cloud, state),
        if (state.isPreviewingOtherMember)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
                horizontal: HubSpacing.md, vertical: HubSpacing.xs),
            color: AppTheme.tintAmber(context),
            child: Row(
              children: [
                Icon(
                  Icons.visibility_rounded,
                  size: 16,
                  color: AppTheme.onTintAmber(context),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: Text(
                    context.l10n.actingAs(state.actingDisplayName),
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.onTintAmber(context),
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding:
                        const EdgeInsets.symmetric(horizontal: HubSpacing.xs),
                    minimumSize: const Size(0, 28),
                  ),
                  onPressed: () => state.setActingMember(null),
                  child: Text(context.l10n.commonExit),
                ),
              ],
            ),
          ),
        Expanded(
          child: TweenAnimationBuilder<double>(
            key: ValueKey<int>(state.currentTabIndex),
            tween: Tween<double>(begin: 0.88, end: 1.0),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            builder: (context, opacity, child) => Opacity(
              opacity: opacity,
              child: child,
            ),
            child: IndexedStack(
              index: state.currentTabIndex,
              children: [
                TodayScreen(scrollController: _todayScroll),
                CalendarScreen(scrollController: _calendarScroll),
                NotebookHubScreen(scrollController: _notebookScroll),
                SpaceHubScreen(scrollController: _spaceScroll),
              ],
            ),
          ),
        ),
      ],
    );

    final cloudForBar = CloudScope.maybeOf(context);
    final bodyWithBar = cloudForBar == null
        ? body
        : Stack(
            children: [
              Positioned.fill(child: body),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SpaceSwitchingBar(
                  family: cloudForBar.family,
                  familyName: state.spaceSettings(AppSpace.family).name,
                ),
              ),
            ],
          );
    return HubAdaptiveScaffold(
      appBar: appBar,
      body: bodyWithBar,
      bottomNavigationBar: isCompact
          ? _RefinedBottomDock(
              currentIndex: state.currentTabIndex,
              onSelected: (idx) => _handleTabSelected(state, idx),
              spaceLabel: state.spaceHubNavLabel,
              spaceIcon: _spaceIcon(state.activeSpace),
              accentColor: accent,
              vertical: false,
            )
          : null,
      compactRail: isMedium
          ? _RefinedBottomDock(
              currentIndex: state.currentTabIndex,
              onSelected: (idx) => _handleTabSelected(state, idx),
              spaceLabel: state.spaceHubNavLabel,
              spaceIcon: _spaceIcon(state.activeSpace),
              accentColor: accent,
              vertical: true,
            )
          : null,
      expandedSidebar: isExpandedOrLarge
          ? _WideNavigationSidebar(
              width: sidebarWidth,
              state: state,
              accentColor: accent,
              spaceIcon: _spaceIcon(state.activeSpace),
              currentIndex: state.currentTabIndex,
              onTabSelected: (idx) => _handleTabSelected(state, idx),
              onOpenSpacePicker: () => _showSpacePicker(context, state),
              onOpenInbox: () => _openInbox(context),
              onOpenSettings: () => _openSettings(context, 0),
              onTogglePrivacy: () => _togglePrivacyMode(context, state),
            )
          : null,
    );
  }
}
