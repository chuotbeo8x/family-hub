import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/api/api_client.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/media/media_compress_service.dart';
import '../../../core/media/media_pick_helper.dart';
import '../../../core/media/remote_image_fetcher.dart';
import '../../../core/widgets/app_pin_lock_message.dart';
import '../../../core/widgets/avatar_source_sheet.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../dev/presentation/design_gallery_screen.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/widgets/usage_limit_sheet.dart';
import '../../genealogy/data/genealogy_state.dart' show clanTraditionalTitles, clanTraditionalTitleLabel;
import '../../genealogy/presentation/branch_merge_screen.dart' show RecentMergesSection;
import '../../hub/presentation/clan_start.dart';
import '../../members/presentation/member_profile_screen.dart';
import '../../onboarding/presentation/account_identity_sheets.dart';
import '../../onboarding/presentation/sign_in_screen.dart';
import '../../../core/platform/platform_runtime.dart';
import '../../senior/presentation/sos_screen.dart';
import 'account_sync_section.dart';
import 'clan_cloud_section.dart';
import 'clan_roles.dart';
import 'family_invite_section.dart';
import 'space_leave_page.dart';
import '../../senior/presentation/emergency_card.dart';
import '../../../core/services/sos_service.dart';
import '../../../core/utils/hub_clock.dart';
import '../../genealogy/presentation/person_account_link.dart';

/// Unified 3-Tier Settings Center:
/// Tab 0: Cài đặt Ứng dụng (Device / App)
/// Tab 1: Cài đặt Cá nhân (Profile / Privacy / Emergency)
/// Tab 2: Cài đặt Không gian (Per-Space: Personal / Family / Clan)
class SettingsScreen extends StatefulWidget {
  final int initialTab;
  final AppSpace? initialSpace;

  const SettingsScreen({
    super.key,
    this.initialTab = 0,
    this.initialSpace,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late int _selectedTab;
  late AppSpace _editingSpace;
  bool _spaceInitialized = false;
  late final TextEditingController _urlCtrl = TextEditingController();
  bool _urlInitialized = false;
  bool _checkingServer = false;
  String? _serverStatus;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, 2);
    _editingSpace = widget.initialSpace ?? AppSpace.family;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = FamilyHubScope.of(context);
    if (!_spaceInitialized) {
      _spaceInitialized = true;
      if (widget.initialSpace == null) {
        _editingSpace = state.activeSpace;
      }
    }
    if (!_urlInitialized) {
      _urlInitialized = true;
      _urlCtrl.text = state.backendUrl;
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _updateNotificationSetting(
    BuildContext context,
    FamilyHubState state,
    AppSettings next, {
    bool askPermissionIfTurningOn = false,
  }) async {
    state.updateAppSettings(next);
    if (state.isExploreMode || state.needsOnboarding) return;
    final cloud = CloudScope.maybeOf(context);
    final rawUid = cloud?.auth.currentUser?.uid ?? state.authAccount.cloudUid;
    final uid = (rawUid != null &&
            rawUid.isNotEmpty &&
            state.isAnyCloudBound &&
            !state.cloudSessionExpired)
        ? rawUid
        : null;
    final push = uid != null ? cloud?.push : null;
    if (askPermissionIfTurningOn) {
      bool granted;
      if (push != null && uid != null) {
        granted = await push.requestPermissionAndRegister(
          uid: uid,
          settings: next,
        );
        if (granted) {
          await state.requestNotificationPermissionIfNeeded();
        }
      } else {
        granted = await state.requestNotificationPermissionIfNeeded(
          force: true,
        );
      }
      if (!granted && context.mounted && isMobileNative) {
        showHubSnackBar(
          context,
          context.l10n.settingsNotifBlockedByOs,
          icon: Icons.notifications_off_rounded,
          actionLabel: isAndroidNative || SosService.debugTrackOpenSettings
              ? context.l10n.commonOpenSettings
              : null,
          onAction: isAndroidNative || SosService.debugTrackOpenSettings
              ? () => SosService.openAppSettings()
              : null,
        );
      }
      return;
    }
    if (push != null && uid != null) {
      await push.syncIfPermitted(uid: uid, settings: next);
    }
  }

  Widget _singleLineNotifText(String text, TextStyle style) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final dark = AppTheme.isDark(context);
    final usesSplit = context.hubUsesSplitView;
    final isMedium = context.isMediumOrWider && !usesSplit;
    final canEscPop = usesSplit && Navigator.of(context).canPop();

    PreferredSizeWidget? appBarBottom;
    if (!usesSplit) {
      final tabStrip = Container(
        key: const ValueKey('settings_tier_tab_bar'),
        padding: const EdgeInsets.all(HubSpacing.xxs),
        decoration: BoxDecoration(
          color: dark ? AppTheme.inkPrimary : AppTheme.surfaceSubtle,
          borderRadius: HubRadius.smAll,
        ),
        child: Row(
          children: [
            _tierTab(0, context.l10n.settingsTabApp, Icons.tune_rounded),
            _tierTab(1, context.l10n.commonPersonal, Icons.person_outline_rounded),
            _tierTab(2, context.l10n.settingsTabSpaces, Icons.workspaces_rounded),
          ],
        ),
      );
      appBarBottom = PreferredSize(
        preferredSize: const Size.fromHeight(54),
        child: isMedium
            ? HubContentFrame(
                maxWidth: HubSpacing.maxContentWidth,
                padding: const EdgeInsets.fromLTRB(
                    HubSpacing.md, 0, HubSpacing.md, HubSpacing.sm),
                child: tabStrip,
              )
            : Padding(
                padding: const EdgeInsets.fromLTRB(
                    HubSpacing.md, 0, HubSpacing.md, HubSpacing.sm),
                child: tabStrip,
              ),
      );
    }

    return HubEscShortcut(
      enabled: canEscPop,
      trapFocusScope: canEscPop,
      onEscape: () => Navigator.of(context).maybePop(),
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.settingsTitle),
          bottom: appBarBottom,
        ),
        body: usesSplit
            ? Column(
                children: [
                  Divider(height: 1, color: AppTheme.divider(context)),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        const navWidth = 240.0;
                        final available = constraints.hasBoundedWidth
                            ? constraints.maxWidth
                            : MediaQuery.sizeOf(context).width;
                        final detailWidth =
                            math.max(0.0, available - navWidth - 1.0);
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              width: navWidth,
                              child: _buildWideCategorySidebar(context, state),
                            ),
                            const VerticalDivider(width: 1, thickness: 1),
                            Expanded(
                              child: HubLayoutScope(
                                availableWidth: detailWidth,
                                child: Builder(
                                  builder: (detailCtx) => IndexedStack(
                                    index: _selectedTab,
                                    children: [
                                      _buildAppSettingsTab(detailCtx, state),
                                      _buildPersonalSettingsTab(
                                          detailCtx, state),
                                      _buildSpaceSettingsTab(detailCtx, state),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              )
            : IndexedStack(
                index: _selectedTab,
                children: [
                  _buildAppSettingsTab(context, state),
                  _buildPersonalSettingsTab(context, state),
                  _buildSpaceSettingsTab(context, state),
                ],
              ),
      ),
    );
  }

  Widget _buildWideCategorySidebar(BuildContext context, FamilyHubState state) {
    final dark = AppTheme.isDark(context);
    return Container(
      color: AppTheme.cardColor(context),
      child: SafeArea(
        right: false,
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(HubSpacing.sm),
          children: [
            _wideNavItem(0, context.l10n.settingsTabApp, Icons.tune_rounded, dark),
            const SizedBox(height: HubSpacing.xxs),
            _wideNavItem(1, context.l10n.commonPersonal, Icons.person_outline_rounded, dark),
            const SizedBox(height: HubSpacing.xxs),
            _wideNavItem(2, context.l10n.settingsTabSpaces, Icons.workspaces_rounded, dark),
            for (final sp in AppSpace.values)
              _wideSpaceSubItem(context, state, sp, dark),
          ],
        ),
      ),
    );
  }

  Widget _wideNavItem(int index, String label, IconData icon, bool dark) {
    final selected = _selectedTab == index;
    final activeFg = AppTheme.accentText(context, AppTheme.primaryEmerald);
    return HubClickable(
      borderRadius: HubRadius.smAll,
      onTap: () => setState(() => _selectedTab = index),
      child: AnimatedContainer(
        duration: HubMotion.fast,
        curve: HubMotion.curve,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(
          horizontal: HubSpacing.sm,
          vertical: HubSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryEmerald.withValues(alpha: dark ? 0.22 : 0.12)
              : Colors.transparent,
          borderRadius: HubRadius.smAll,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? activeFg : AppTheme.muted(context),
            ),
            const SizedBox(width: HubSpacing.sm),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? activeFg : AppTheme.ink(context),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _wideSpaceSubItem(
    BuildContext context,
    FamilyHubState state,
    AppSpace sp,
    bool dark,
  ) {
    final spCfg = state.spaceSettings(sp);
    final selected = _selectedTab == 2 && _editingSpace == sp;
    final activeFg = AppTheme.accentText(context, spCfg.accentColor);
    return Padding(
      padding: const EdgeInsets.only(left: HubSpacing.md, top: HubSpacing.xxs),
      child: HubClickable(
        borderRadius: HubRadius.smAll,
        onTap: () => setState(() {
          _selectedTab = 2;
          _editingSpace = sp;
        }),
        child: AnimatedContainer(
          duration: HubMotion.fast,
          curve: HubMotion.curve,
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(
            horizontal: HubSpacing.sm,
            vertical: HubSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: selected
                ? spCfg.accentColor.withValues(alpha: dark ? 0.24 : 0.14)
                : Colors.transparent,
            borderRadius: HubRadius.smAll,
          ),
          child: Row(
            children: [
              Icon(
                sp.icon,
                size: 18,
                color: selected ? activeFg : spCfg.accentColor,
              ),
              const SizedBox(width: HubSpacing.xs),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      context.l10n.settingsSpaceNamed(sp.labelIn(context.l10n)),
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: HubFontSize.small,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected
                            ? activeFg
                            : AppTheme.inkSecondaryOf(context),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tierTab(int index, String label, IconData icon) {
    final selected = _selectedTab == index;
    final dark = AppTheme.isDark(context);
    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: selected
              ? (dark ? AppTheme.inkBody : Colors.white)
              : Colors.transparent,
          borderRadius: HubRadius.xsAll,
          boxShadow: selected && !dark
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : const [],
        ),
        child: HubClickable(
          borderRadius: HubRadius.xsAll,
          onTap: () => setState(() => _selectedTab = index),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                vertical: HubSpacing.xs, horizontal: HubSpacing.xxs),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: selected
                        ? AppTheme.primaryEmerald
                        : AppTheme.muted(context),
                  ),
                  const SizedBox(width: HubSpacing.xxs),
                  Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected
                          ? AppTheme.ink(context)
                          : AppTheme.muted(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // TAB 0: APP / DEVICE SETTINGS
  // =========================================================================
  Widget _buildAppSettingsTab(BuildContext context, FamilyHubState state) {
    final cfg = state.appSettings;

    return ListView(
      padding: hubPagePadding(context, top: 8, bottom: 32),
      children: [
        SectionHeader(title: context.l10n.settingsDisplaySection),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.settingsAppearance,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: HubFontSize.small,
                  color: AppTheme.ink(context),
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              HubSegmentedBar<AppThemePreference>(
                items: [
                  (value: AppThemePreference.light, label: context.l10n.settingsThemeLight, icon: Icons.light_mode_rounded),
                  (value: AppThemePreference.dark, label: context.l10n.settingsThemeDark, icon: Icons.dark_mode_rounded),
                  (value: AppThemePreference.system, label: context.l10n.settingsThemeSystem, icon: Icons.brightness_auto_rounded),
                ],
                value: cfg.themePreference,
                onChanged: (v) => state.updateAppSettings(
                  cfg.copyWith(themePreference: v),
                ),
              ),
              const SizedBox(height: HubSpacing.md),
              Text(
                context.l10n.settingsTextSize,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: HubFontSize.small,
                  color: AppTheme.ink(context),
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              HubSegmentedBar<double>(
                items: [
                  (value: 0.92, label: context.l10n.settingsTextSmall, icon: null),
                  (value: 1.0, label: context.l10n.settingsTextMedium, icon: null),
                  (value: 1.12, label: context.l10n.settingsTextLarge, icon: null),
                ],
                value: cfg.textScale,
                onChanged: (v) =>
                    state.updateAppSettings(cfg.copyWith(textScale: v)),
              ),
              const SizedBox(height: HubSpacing.md),
              Text(
                context.l10n.settingsLanguage,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: HubFontSize.small,
                  color: AppTheme.ink(context),
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              // Mỗi máy chọn riêng, đổi là app đổi ngay (DEC-041).
              ValueListenableBuilder<AppLanguage>(
                valueListenable: appLanguage,
                builder: (context, language, _) =>
                    HubSegmentedBar<AppLanguage>(
                  items: [
                    (value: AppLanguage.vi, label: context.l10n.settingsLanguageVi, icon: null),
                    (value: AppLanguage.en, label: context.l10n.settingsLanguageEn, icon: null),
                    (value: AppLanguage.system, label: context.l10n.settingsLanguageSystem, icon: null),
                  ],
                  value: language,
                  onChanged: (v) => setAppLanguage(state.storage, v),
                ),
              ),
              const Divider(height: 24),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  context.l10n.settingsAutoSeasonal,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                value: cfg.autoSeasonalTheme,
                activeTrackColor: state.activeSeasonalTheme.isActive
                    ? state.activeSeasonalTheme
                        .primaryFor(Theme.of(context).brightness)
                    : AppTheme.primaryEmerald,
                onChanged: (v) {
                  HubHaptics.light();
                  state.updateAppSettings(cfg.copyWith(autoSeasonalTheme: v));
                },
              ),
              const SizedBox(height: HubSpacing.xs),
              HubSelectField<String>(
                label: context.l10n.settingsSeasonalTheme,
                sheetTitle: context.l10n.settingsChooseSeasonalTheme,
                value: cfg.seasonalThemeOverride,
                options: [
                  HubSelectOption<String>(
                    value: 'auto',
                    label: context.l10n.settingsSeasonalAuto,
                    icon: Icons.auto_awesome_rounded,
                    color: AppTheme.primaryEmerald,
                  ),
                  for (final s in SeasonalThemeResolver.allThemes)
                    HubSelectOption<String>(
                      value: s.id.name,
                      label: s.labelIn(context.l10n),
                      subtitle: s.greeting.isEmpty ? null : s.greetingIn(context.l10n),
                      icon: s.icon,
                      color: s.primaryLight,
                    ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  HubHaptics.selection();
                  state.updateAppSettings(
                    cfg.copyWith(seasonalThemeOverride: v),
                  );
                },
              ),
              const Divider(height: 24),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  context.l10n.settingsSeniorMode,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: Text(
                  PlatformCapabilities.canCallPhoneDirect
                      ? context.l10n.settingsSeniorModeCallHint
                      : context.l10n.settingsSeniorModeCardHint,
                  style: const TextStyle(fontSize: HubFontSize.caption),
                ),
                value: state.isSeniorMode,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) {
                  state.toggleSeniorMode(v);
                  if (v) Navigator.of(context).pop();
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  context.l10n.settingsAlwaysSeniorMode,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                value: cfg.launchInSeniorMode,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => state.updateAppSettings(
                  cfg.copyWith(launchInSeniorMode: v),
                ),
              ),
              const Divider(height: 20),
              HubSelectField<AppSpace>(
                label: context.l10n.settingsStartupSpace,
                sheetTitle: context.l10n.settingsOpenAppIn,
                placeholder: context.l10n.settingsRememberLast,
                value: cfg.defaultStartupSpace,
                allowClear: true,
                clearLabel: context.l10n.settingsRememberLast,
                options: [
                  HubSelectOption(
                    value: AppSpace.personal,
                    label: context.l10n.commonPersonal,
                    icon: Icons.person_rounded,
                    color: AppTheme.accentIndigo,
                  ),
                  HubSelectOption(
                    value: AppSpace.family,
                    label: context.l10n.commonFamily,
                    icon: Icons.home_rounded,
                    color: AppTheme.primaryEmerald,
                  ),
                  HubSelectOption(
                    value: AppSpace.clan,
                    label: context.l10n.commonClan,
                    icon: Icons.account_tree_rounded,
                    color: AppTheme.primaryAmber,
                  ),
                ],
                onChanged: (v) {
                  state.updateAppSettings(
                    v == null
                        ? cfg.copyWith(clearStartupSpace: true)
                        : cfg.copyWith(defaultStartupSpace: v),
                  );
                },
              ),
              const SizedBox(height: HubSpacing.xs),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.md),
        SectionHeader(title: context.l10n.settingsNotifSection),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md, vertical: HubSpacing.xs),
          child: Column(
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: _singleLineNotifText(
                  context.l10n.settingsNotifSos,
                  const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: _singleLineNotifText(
                  context.l10n.settingsAlwaysOn,
                  const TextStyle(fontSize: HubFontSize.caption),
                ),
                value: true,
                activeTrackColor: AppTheme.loveRoseDark,
                onChanged: null,
              ),
              const Divider(height: 12),
              if (PlatformCapabilities.canScheduleLocalAlarms)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: _singleLineNotifText(
                    context.l10n.settingsNotifMedicine,
                    const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                  ),
                  value: cfg.notifyMedicine,
                  activeTrackColor: AppTheme.primaryEmerald,
                  onChanged: (v) => unawaited(_updateNotificationSetting(
                    context,
                    state,
                    cfg.copyWith(notifyMedicine: v),
                    askPermissionIfTurningOn: v,
                  )),
                ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: _singleLineNotifText(
                  context.l10n.settingsNotifAnniversary,
                  const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                value: cfg.notifyAnniversary,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => unawaited(_updateNotificationSetting(
                  context,
                  state,
                  cfg.copyWith(notifyAnniversary: v),
                  askPermissionIfTurningOn: v,
                )),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: _singleLineNotifText(
                  context.l10n.settingsNotifBills,
                  const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                value: cfg.notifyBillsAndVehicles,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => unawaited(_updateNotificationSetting(
                  context,
                  state,
                  cfg.copyWith(notifyBillsAndVehicles: v),
                  askPermissionIfTurningOn: v,
                )),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: _singleLineNotifText(
                  context.l10n.settingsNotifCare,
                  const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                value: cfg.notifyCareCircle,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => unawaited(_updateNotificationSetting(
                  context,
                  state,
                  cfg.copyWith(notifyCareCircle: v),
                  askPermissionIfTurningOn: v,
                )),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: _singleLineNotifText(
                  context.l10n.settingsNotifMessages,
                  const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                value: cfg.notifyMessages,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => unawaited(_updateNotificationSetting(
                  context,
                  state,
                  cfg.copyWith(notifyMessages: v),
                  askPermissionIfTurningOn: v,
                )),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: _singleLineNotifText(
                  context.l10n.settingsNotifTasks,
                  const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                value: cfg.notifyTasks,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => unawaited(_updateNotificationSetting(
                  context,
                  state,
                  cfg.copyWith(notifyTasks: v),
                  askPermissionIfTurningOn: v,
                )),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: _singleLineNotifText(
                  context.l10n.settingsNotifEvents,
                  const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                value: cfg.notifyInvitations,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => unawaited(_updateNotificationSetting(
                  context,
                  state,
                  cfg.copyWith(notifyInvitations: v),
                  askPermissionIfTurningOn: v,
                )),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: _singleLineNotifText(
                  context.l10n.settingsNotifNewMembers,
                  const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                value: cfg.notifyMemberJoined,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => unawaited(_updateNotificationSetting(
                  context,
                  state,
                  cfg.copyWith(notifyMemberJoined: v),
                  askPermissionIfTurningOn: v,
                )),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: _singleLineNotifText(
                  context.l10n.settingsNotifPreview,
                  const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: _singleLineNotifText(
                  context.l10n.settingsNotifPreviewHint,
                  const TextStyle(fontSize: HubFontSize.caption),
                ),
                value: cfg.showDmPreviewOnLockScreen,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => unawaited(_updateNotificationSetting(
                  context,
                  state,
                  cfg.copyWith(showDmPreviewOnLockScreen: v),
                )),
              ),
              const Divider(height: 12),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: _singleLineNotifText(
                  context.l10n.settingsQuietHours,
                  const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: _singleLineNotifText(
                  context.l10n.settingsQuietHoursLine(cfg.quietStart, cfg.quietEnd),
                  const TextStyle(fontSize: HubFontSize.caption),
                ),
                value: cfg.quietHoursEnabled,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => unawaited(_updateNotificationSetting(
                  context,
                  state,
                  cfg.copyWith(quietHoursEnabled: v),
                )),
              ),
              if (PlatformCapabilities.canScheduleLocalAlarms) ...[
                const Divider(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: _singleLineNotifText(
                    context.l10n.settingsDailyDigest,
                    const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                  ),
                  subtitle: _singleLineNotifText(
                    context.l10n.settingsDigestAt(cfg.dailyDigestTime),
                    const TextStyle(fontSize: HubFontSize.caption),
                  ),
                  value: cfg.dailyDigestEnabled,
                  activeTrackColor: AppTheme.primaryEmerald,
                  onChanged: (v) => unawaited(_updateNotificationSetting(
                    context,
                    state,
                    cfg.copyWith(dailyDigestEnabled: v),
                    askPermissionIfTurningOn: v,
                  )),
                ),
                if (cfg.dailyDigestEnabled) ...[
                  const SizedBox(height: HubSpacing.xs),
                  HubChoiceChips<String>(
                    label: context.l10n.settingsDigestTime,
                    value: cfg.dailyDigestTime,
                    options: const [
                      HubSelectOption(value: '06:30', label: '06:30'),
                      HubSelectOption(value: '07:30', label: '07:30'),
                      HubSelectOption(value: '08:30', label: '08:30'),
                    ],
                    onChanged: (v) => unawaited(_updateNotificationSetting(
                      context,
                      state,
                      cfg.copyWith(dailyDigestTime: v),
                    )),
                  ),
                ],
                const SizedBox(height: HubSpacing.xs),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.notifications_active_rounded, size: 18),
                    label: hubButtonLabel(context.l10n.settingsSendTestNotif),
                    onPressed: () async {
                      if (!state.isExploreMode) {
                        final granted =
                            await state.requestNotificationPermissionIfNeeded(
                          force: true,
                        );
                        if (!granted && isMobileNative) {
                          if (!context.mounted) return;
                          showHubSnackBar(
                            context,
                            context.l10n.settingsNotifBlockedByOs,
                            icon: Icons.notifications_off_rounded,
                            actionLabel:
                                isAndroidNative || SosService.debugTrackOpenSettings
                                    ? context.l10n.commonOpenSettings
                                    : null,
                            onAction:
                                isAndroidNative || SosService.debugTrackOpenSettings
                                    ? () => SosService.openAppSettings()
                                    : null,
                          );
                          return;
                        }
                      }
                      final delivered = await state.sendTestNotification();
                      if (!context.mounted) return;
                      showHubSnackBar(
                        context,
                        delivered
                            ? context.l10n.settingsTestNotifSent
                            : context.l10n.settingsTestNotifQuiet,
                        icon: Icons.notifications_active_rounded,
                      );
                    },
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
              ] else ...[
                const Divider(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
                  child: Text(
                    PlatformCapabilities.localAlarmWebOnlyMessage,
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      color: AppTheme.muted(context),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.md),
        SectionHeader(title: context.l10n.settingsSecuritySection),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md, vertical: HubSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Device location (DEC-028): weather where you are and
              // distances to relatives; asked once on the Today screen.
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(context.l10n.settingsUseLocation,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                subtitle: Text(
                  context.l10n.settingsUseLocationHint,
                  style: TextStyle(fontSize: HubFontSize.caption),
                ),
                value: state.locationEnabled,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) async {
                  final outcome = await state.setLocationConsent(v);
                  if (!v || !context.mounted) return;
                  if (outcome == LocationPermissionOutcome.deniedForever) {
                    showHubSnackBar(
                      context,
                      context.l10n.todayLocationBlocked,
                      icon: Icons.location_off_rounded,
                      actionLabel:
                          isAndroidNative || SosService.debugTrackOpenSettings
                              ? context.l10n.commonOpenSettings
                              : null,
                      onAction:
                          isAndroidNative || SosService.debugTrackOpenSettings
                              ? () => SosService.openAppSettings()
                              : null,
                    );
                  } else if (outcome ==
                      LocationPermissionOutcome.serviceDisabled) {
                    showHubSnackBar(
                      context,
                      context.l10n.settingsTurnOnGps,
                      icon: Icons.location_off_rounded,
                    );
                  }
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(context.l10n.settingsShowPrivacyButton,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                subtitle: Text(
                  context.l10n.settingsShowPrivacyButtonHint,
                  style: TextStyle(fontSize: HubFontSize.caption),
                ),
                value: cfg.showPrivacyButtonOnAppBar,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => state.updateAppSettings(
                    cfg.copyWith(showPrivacyButtonOnAppBar: v)),
              ),
              const Divider(height: 14),
              if (PlatformCapabilities.canUseBiometrics)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.l10n.settingsBiometricUnlock,
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                  value: cfg.biometricVaultEnabled,
                  activeTrackColor: AppTheme.primaryEmerald,
                  onChanged: (v) async {
                    if (v && !state.needsInitialPinSetup) {
                      final ok = await verifySensitiveAccess(
                        context,
                        state,
                        title: context.l10n.settingsBiometricUnlock,
                        forcePrompt: true,
                      );
                      if (!ok || !context.mounted) return;
                    }
                    state.updateAppSettings(
                      state.appSettings.copyWith(biometricVaultEnabled: v),
                    );
                  },
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: HubSpacing.xs),
                  child: Text(
                    PlatformCapabilities.settingsDeviceOnlyMessage,
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      color: AppTheme.muted(context),
                    ),
                  ),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const SoftIconBadge(
                  icon: Icons.pin_rounded,
                  color: AppTheme.accentIndigo,
                  size: 40,
                ),
                title: Text(
                  cfg.vaultPinInitialized
                      ? context.l10n.settingsChangePin
                      : context.l10n.settingsSetPin,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: Text(
                  PlatformCapabilities.canAccessVault
                      ? (cfg.vaultPinInitialized
                          ? context.l10n.settingsPinForVaultNotes
                          : context.l10n.settingsNoPinVault)
                      : (cfg.vaultPinInitialized
                          ? context.l10n.settingsPinForNotes
                          : context.l10n.settingsNoPinNotes),
                  style: const TextStyle(fontSize: HubFontSize.caption),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _showChangePinDialog(context, state),
              ),
              const SizedBox(height: HubSpacing.xs),
              HubChoiceChips<int>(
                label: context.l10n.settingsAutoLockAfter,
                value: cfg.autoLockMinutes,
                options: [
                  HubSelectOption(value: 0, label: context.l10n.settingsImmediately),
                  HubSelectOption(value: 1, label: context.l10n.commonMinutesCount(1)),
                  HubSelectOption(value: 5, label: context.l10n.commonMinutesCount(5)),
                ],
                onChanged: (v) =>
                    state.updateAppSettings(cfg.copyWith(autoLockMinutes: v)),
              ),
              const SizedBox(height: HubSpacing.xs),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.md),
        SectionHeader(title: context.l10n.settingsDataSection),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const SoftIconBadge(
                    icon: Icons.save_rounded,
                    color: AppTheme.primaryEmerald,
                    size: 42,
                  ),
                  const SizedBox(width: HubSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.settingsDataOnDevice,
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                        ),
                        const SizedBox(height: HubSpacing.xxs),
                        Text(
                          PlatformCapabilities.canAccessVault
                              ? [
                                  context.l10n.settingsTransactionsCount(state.expenses.length),
                                  context.l10n.settingsDocumentsCount(state.vaultDocs.length),
                                  context.l10n.settingsTreeProfilesCount(state.genealogy.members.length),
                                  context.l10n.settingsNotesCount(state.sharedNotes.length),
                                ].join(' • ')
                              : [
                                  context.l10n.settingsTransactionsCount(state.expenses.length),
                                  context.l10n.settingsTreeProfilesCount(state.genealogy.members.length),
                                  context.l10n.settingsNotesCount(state.sharedNotes.length),
                                ].join(' • '),
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            color: AppTheme.muted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: HubSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      icon: const Icon(Icons.upload_file_rounded, size: 18),
                      label: hubButtonLabel(context.l10n.settingsExportBackup),
                      onPressed: () => _exportBackup(context, state),
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.restore_rounded, size: 18),
                      label: hubButtonLabel(context.l10n.settingsRestore),
                      onPressed: () => _showImportBackupDialog(context, state),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.sm),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm, vertical: HubSpacing.xxs),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: HubSpacing.xxs),
            shape: const Border(),
            title: Text(
              context.l10n.settingsAppInfo,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(HubSpacing.xxs, HubSpacing.xxs, HubSpacing.xxs, HubSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Server address and check: developer tools, debug only.
                    if (kDebugMode) ...[
                    TextField(
                      controller: _urlCtrl,
                      decoration: InputDecoration(
                        labelText: context.l10n.settingsBackendUrl,
                      ),
                      onSubmitted: (v) => state.setBackendUrl(v),
                    ),
                    const SizedBox(height: HubSpacing.xs),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: _checkingServer
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.cloud_sync_rounded, size: 18),
                        label: Text(context.l10n.settingsCheckConnection),
                        onPressed: _checkingServer
                            ? null
                            : () async {
                                state.setBackendUrl(_urlCtrl.text);
                                setState(() {
                                  _checkingServer = true;
                                  _serverStatus = null;
                                });
                                final client =
                                    ApiClient(baseUrl: state.backendUrl);
                                try {
                                  final res = await client.checkHealth();
                                  if (!mounted) return;
                                  setState(() {
                                    _serverStatus =
                                        context.l10n.settingsConnected('${res['status'] ?? 'OK'}');
                                  });
                                } catch (_) {
                                  if (!mounted) return;
                                  setState(() {
                                    _serverStatus =
                                        context.l10n.settingsCannotConnect;
                                  });
                                } finally {
                                  client.close();
                                  if (mounted) {
                                    setState(() => _checkingServer = false);
                                  }
                                }
                              },
                      ),
                    ),
                    if (_serverStatus != null) ...[
                      const SizedBox(height: HubSpacing.xs),
                      Text(
                        _serverStatus!,
                        style: const TextStyle(
                          fontSize: HubFontSize.caption,
                          color: AppTheme.primaryEmeraldDark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    ],
                    // Design gallery: debug builds only, never in release.
                    if (kDebugMode)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.palette_outlined),
                        title: Text(context.l10n.settingsDesignGallery),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(
                          HubPageRoute<void>(
                            builder: (_) => const DesignGalleryScreen(),
                          ),
                        ),
                      ),
                    const Divider(height: 22),
                    Text(
                      context.l10n.settingsAboutLine,
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        color: AppTheme.muted(context),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // =========================================================================
  // TAB 1: PERSONAL SETTINGS
  // =========================================================================
  Widget _buildPersonalSettingsTab(BuildContext context, FamilyHubState state) {
    final profile = state.userProfile;
    final members = state.genealogy.members;
    final aliveMembers = members.where((m) => m.isAlive).toList();
    // Đã vào họ trên mạng thì "mình" là người máy chủ gắn cho tài khoản.
    final myTreeId = state.isClanCloudBound
        ? state.myClanPersonId
        : profile.linkedGenealogyMemberId;
    final linkedExists = aliveMembers.any((m) => m.id == myTreeId);
    final pendingSelfClaim = !state.isClanCloudBound
        ? null
        : state.claimRequests
            .where((c) =>
                c.spaceType == AppSpace.clan &&
                c.status == ClaimRequestStatus.pending &&
                c.requesterAccountId == state.authAccount.cloudUid)
            .firstOrNull;

    return ListView(
      padding: hubPagePadding(context, top: 8, bottom: 32),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Row(
            children: [
              PersonMonogramAvatar(
                name: profile.fullName,
                avatarPath: profile.avatarPath,
                size: 58,
                startColor: AppTheme.accentIndigo,
                endColor: AppTheme.royalIndigo,
              ),
              const SizedBox(width: HubSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.fullName,
                      style: TextStyle(
                        fontSize: HubFontSize.title,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink(context),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    // Only what has been filled in; a new account shows a
                    // nudge instead of empty labels.
                    Builder(builder: (_) {
                      final line1 = [
                        if (profile.nickname.trim().isNotEmpty) profile.nickname.trim(),
                        if (profile.phone.trim().isNotEmpty) profile.phone.trim(),
                      ].join(' • ');
                      final line2 = [
                        if (profile.birthDate.trim().isNotEmpty) context.l10n.commonBornOn(profile.birthDate.trim()),
                        if (profile.bloodType.trim().isNotEmpty) context.l10n.settingsBloodTypeLine(profile.bloodType.trim()),
                      ].join(' • ');
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (line1.isNotEmpty)
                            Text(line1,
                                style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(context))),
                          const SizedBox(height: HubSpacing.xxs),
                          Text(
                            line2.isNotEmpty ? line2 : context.l10n.settingsProfileAddHint,
                            style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
                          ),
                        ],
                      );
                    }),
                  ],
                ),
              ),
              IconButton.filledTonal(
                icon: const Icon(Icons.edit_rounded, size: 18),
                tooltip: context.l10n.commonEditProfile,
                onPressed: () => _showEditProfileDialog(context, state),
              ),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.md),
        if (CloudScope.maybeOf(context) != null)
          const AccountSyncSection()
        else
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Row(
              children: [
                const SoftIconBadge(
                  icon: Icons.cloud_off_rounded,
                  color: AppTheme.accentIndigo,
                  size: 42,
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.accountTitle,
                        style: TextStyle(
                          fontSize: HubFontSize.body,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.xxs),
                      Text(
                        context.l10n.settingsOnlyThisDevice,
                        style: TextStyle(
                          fontSize: HubFontSize.caption,
                          color: AppTheme.muted(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: HubSpacing.md),
        SectionHeader(title: context.l10n.commonGenealogy),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (aliveMembers.isEmpty)
                Text(
                  context.l10n.settingsNoTreeMembers,
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    color: AppTheme.muted(context),
                  ),
                )
              else
                HubSelectField<String>(
                  label: context.l10n.settingsMeOnTree,
                  sheetTitle: context.l10n.settingsPickMeOnTree,
                  value: linkedExists ? myTreeId : null,
                  enableSearch: true,
                  searchHint: context.l10n.genealogySearchNameOrGeneration,
                  options: aliveMembers
                      .map((m) => HubSelectOption<String>(
                            value: m.id,
                            label: m.name,
                            subtitle:
                                '${m.relation} • ${context.l10n.commonGeneration(m.generation)} • ${m.branch}',
                            group: context.l10n.commonGeneration(m.generation),
                            icon: Icons.account_tree_rounded,
                          ))
                      .toList(),
                  onChanged: (v) async {
                    if (v == null) return;
                    // Đã vào họ trên mạng: máy chủ mới quyết ai là ai,
                    // nên gửi yêu cầu cho quản trị duyệt.
                    if (state.isClanCloudBound) {
                      if (await requestClaimTreePerson(context, state, v)) {
                        return;
                      }
                    }
                    state.linkMyGenealogyMember(v);
                  },
                ),
              if (pendingSelfClaim != null) ...[
                const SizedBox(height: HubSpacing.xs),
                Text(
                  context.l10n.settingsWaitingApproval(pendingSelfClaim.targetPersonName),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: HubFontSize.caption,
                    color: AppTheme.muted(context),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.md),
        SectionHeader(title: context.l10n.settingsPrivacySection),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md, vertical: HubSpacing.xs),
          child: Column(
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  context.l10n.settingsQuickExpenseToFamily,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: Text(
                  context.l10n.financeSaveToFamilyHint,
                  style: TextStyle(fontSize: HubFontSize.caption),
                ),
                value: profile.defaultExpenseShared,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => state.updateUserProfile(
                  profile.copyWith(defaultExpenseShared: v),
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  context.l10n.settingsClanSeePhone,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                value: profile.sharePhoneWithClan,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => state.updateUserProfile(
                  profile.copyWith(sharePhoneWithClan: v),
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  context.l10n.settingsShowBirthYearInBook,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                value: profile.shareBirthYearWithClan,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => state.updateUserProfile(
                  profile.copyWith(shareBirthYearWithClan: v),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.md),
        SectionHeader(title: context.l10n.settingsEmergencySection),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const SoftIconBadge(
                  icon: Icons.sos_rounded,
                  color: AppTheme.loveRose,
                  size: 42,
                ),
                title: const Text(
                  'SOS',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: Text(
                  state.sosContacts.isEmpty
                      ? context.l10n.settingsSosNoRecipients
                      : context.l10n.settingsSosSummary(
                          state.sosContacts.map((c) => c.name.split(' (').first).join(', '),
                          state.sosFirstCall.name.split(' (').first,
                        ),
                  style: const TextStyle(fontSize: HubFontSize.caption),
                ),
                trailing: const Icon(Icons.edit_rounded, size: 18),
                onTap: () => _showEditEmergencyDialog(context, state),
              ),
              if (PlatformCapabilities.canAccessVault &&
                  state.canManageVaultBreakGlass(AppSpace.family)) ...[
                const Divider(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const SoftIconBadge(
                    icon: Icons.verified_user_rounded,
                    color: AppTheme.accentSky,
                    size: 42,
                  ),
                  title: Text(
                    context.l10n.settingsVaultDelegate,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                  ),
                  subtitle: Text(
                    profile.breakGlassDelegateName.trim().isEmpty
                        ? context.l10n.settingsDelegateNoneWait(profile.breakGlassWaitHours)
                        : context.l10n.settingsDelegateWait(profile.breakGlassDelegateName, profile.breakGlassWaitHours),
                    style: const TextStyle(fontSize: HubFontSize.caption),
                  ),
                  trailing: const Icon(Icons.edit_rounded, size: 18),
                  onTap: () => _showEditEmergencyDialog(context, state),
                ),
              ],
            ],
          ),
        ),
        // Role switcher is a testing tool: debug builds only.
        if (kDebugMode) ...[
        const SizedBox(height: 20),
        SectionHeader(title: context.l10n.settingsViewAsMember),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SoftIconBadge(
                    icon: state.isPreviewingOtherMember
                        ? Icons.visibility_rounded
                        : Icons.workspace_premium_rounded,
                    color: state.isPreviewingOtherMember
                        ? AppTheme.primaryAmber
                        : AppTheme.primaryEmerald,
                    size: 42,
                  ),
                  const SizedBox(width: HubSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          state.actingDisplayName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: HubFontSize.body,
                          ),
                        ),
                        const SizedBox(height: HubSpacing.xxs),
                        Text(
                          state.isPreviewingOtherMember
                              ? context.l10n.settingsPreviewRoles(
                                  state.currentAccessLevel(AppSpace.family).shortLabelFor(AppSpace.family, context.l10n),
                                  state.currentAccessLevel(AppSpace.clan).shortLabelFor(AppSpace.clan, context.l10n),
                                )
                              : context.l10n.settingsMainAccount,
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            color: AppTheme.muted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (state.isPreviewingOtherMember)
                    TextButton(
                      onPressed: () => state.setActingMember(null),
                      child: Text(context.l10n.settingsDefault),
                    ),
                ],
              ),
              const SizedBox(height: HubSpacing.sm),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(context.l10n.settingsMainProfileChip(profile.fullName)),
                    selected: !state.isPreviewingOtherMember,
                    onSelected: (_) => state.setActingMember(null),
                  ),
                  for (final m in () {
                    final seen = <String>{};
                    final out = <SpaceMember>[];
                    for (final cand in [
                      ...state.spaceSettings(AppSpace.family).members,
                      ...state.spaceSettings(AppSpace.clan).members,
                    ]) {
                      if (cand.name.toLowerCase() ==
                          profile.fullName.toLowerCase()) {
                        continue;
                      }
                      final key = cand.effectivePersonId.isNotEmpty
                          ? cand.effectivePersonId
                          : cand.name.toLowerCase();
                      if (seen.add(key)) out.add(cand);
                    }
                    return out;
                  }())
                    ChoiceChip(
                      label: Text(
                          '${m.name} (${m.accessLevel.shortLabelFor(state.spaceSettings(AppSpace.clan).members.any((c) => c.id == m.id) ? AppSpace.clan : AppSpace.family)})'),
                      selected: state.actingMemberId == m.id,
                      onSelected: (_) => state.setActingMember(m.id),
                    ),
                ],
              ),
            ],
          ),
        ),
        ],
      ],
    );
  }

  // =========================================================================
  // TAB 2: PER-SPACE SETTINGS (Personal / Family / Clan)
  // =========================================================================
  /// "Rời hoặc xoá nhà / dòng họ": dòng chữ nhỏ ở cuối trang Không gian,
  /// chỉ khi đã vào nhà / họ trên máy chủ và phiên còn hạn (L-001).
  List<Widget> _spaceLeaveLink(BuildContext context, FamilyHubState state) {
    final cloud = CloudScope.maybeOf(context);
    if (cloud == null || state.cloudSessionExpired) return const [];
    if (cloud.auth.currentUser == null) return const [];
    if (_editingSpace == AppSpace.family && state.isCloudBound) {
      return [
        const SizedBox(height: HubSpacing.lg),
        SpaceLeaveLink(
          space: AppSpace.family,
          onTap: () => openFamilyLeavePage(context, cloud, state),
        ),
      ];
    }
    if (_editingSpace == AppSpace.clan &&
        state.isClanCloudBound &&
        cloud.clan != null) {
      return [
        const SizedBox(height: HubSpacing.lg),
        SpaceLeaveLink(
          space: AppSpace.clan,
          onTap: () => openClanLeavePage(context, cloud, state),
        ),
      ];
    }
    return const [];
  }

  Widget _buildSpaceSettingsTab(BuildContext context, FamilyHubState state) {
    final cfg = state.spaceSettings(_editingSpace);
    final canManageSpace = state.canManageSpace(_editingSpace);
    final canManageMembers = state.canManageMembers(_editingSpace);
    const palette = [
      0xFF059669, // Emerald
      0xFF0284C7, // Sky
      0xFFD97706, // Amber
      0xFF4F46E5, // Indigo
      0xFF7C3AED, // Violet
      0xFFE11D48, // Rose
    ];

    final list = ListView(
      padding: hubPagePadding(context, top: 8, bottom: 32),
      children: [
        if (_editingSpace == AppSpace.clan &&
            CloudScope.maybeOf(context)?.clan != null) ...[
          const ClanCloudSection(),
          const SizedBox(height: HubSpacing.md),
        ],
        if (_editingSpace == AppSpace.family &&
            CloudScope.maybeOf(context) != null)
          const FamilyInviteSection(),

        if (!canManageSpace) ...[
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            color: AppTheme.isDark(context)
                ? const Color(0xFF422006)
                : const Color(0xFFFFFBEB),
            border: Border.all(
              color: AppTheme.primaryAmber.withValues(alpha: 0.5),
            ),
            child: Row(
              children: [
                const Icon(Icons.shield_outlined,
                    color: AppTheme.primaryAmberDark, size: 22),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: Text(
                    context.l10n.settingsOnlyAdminChangesSpace(_editingSpace.labelIn(context.l10n)),
                    style: const TextStyle(
                      fontSize: HubFontSize.small,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryAmberDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: HubSpacing.sm),
        ],

        // No clan yet: only the two ways in (DEC-001).
        if (_editingSpace == AppSpace.clan && !state.hasClan) ...[
          const ClanStartPanel(),
        ] else ...[
        // 1. Space identity card
        SectionHeader(title: context.l10n.settingsSpaceInfo),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SoftIconBadge(
                    icon: _editingSpace.icon,
                    color: cfg.accentColor,
                    size: 46,
                  ),
                  const SizedBox(width: HubSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          state.spaceTitleFor(_editingSpace),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: HubFontSize.body,
                            color: AppTheme.ink(context),
                          ),
                        ),
                        const SizedBox(height: HubSpacing.xxs),
                        Text(
                          cfg.subtitle,
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            color: AppTheme.muted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (canManageSpace)
                    IconButton.filledTonal(tooltip: context.l10n.commonEdit, 
                      icon: const Icon(Icons.edit_rounded, size: 18),
                      onPressed: () =>
                          _showEditSpaceInfoDialog(context, state, cfg),
                    ),
                ],
              ),
              const SizedBox(height: HubSpacing.sm),
              Text(
                context.l10n.settingsSpaceColor,
                style: TextStyle(
                  fontSize: HubFontSize.caption,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.muted(context),
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              Row(
                children: palette.map((hex) {
                  final active = cfg.accentColorValue == hex;
                  return Padding(
                    padding: const EdgeInsets.only(right: HubSpacing.sm),
                    child: HubClickable(
                      borderRadius: HubRadius.pillAll,
                      onTap: canManageSpace
                          ? () => state.updateSpaceSettings(
                                cfg.copyWith(accentColorValue: hex),
                              )
                          : null,
                      child: Opacity(
                        opacity: canManageSpace ? 1.0 : 0.45,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: Color(hex),
                            shape: BoxShape.circle,
                            border: active
                                ? Border.all(
                                    color: AppTheme.ink(context), width: 2.5)
                                : null,
                          ),
                          child: active
                              ? const Icon(Icons.check_rounded,
                                  size: 16, color: Colors.white)
                              : null,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.md),

        // 3. Space Members & Access Hierarchy (for Family & Clan)
        if (_editingSpace != AppSpace.personal) ...[
          SectionHeader(
            title: _editingSpace == AppSpace.family
                ? context.l10n.settingsFamilyMembersCount(cfg.members.length)
                : context.l10n.settingsClanAccessCount(cfg.members.length),
            actionLabel: canManageMembers ? context.l10n.commonAddWithPlus : null,
            onAction: canManageMembers
                ? () => showSpaceMemberEditor(context, state, _editingSpace)
                : null,
          ),
          if (canManageMembers) ...[
            const SizedBox(height: HubSpacing.xs),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.qr_code_2_rounded, size: 17),
                  label: hubButtonLabel(context.l10n.settingsInviteQr),
                  onPressed: () => showCreateInviteSheet(
                    context,
                    state,
                    space: _editingSpace,
                  ),
                ),
                if (_editingSpace == AppSpace.family)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.elderly_rounded, size: 17),
                    label: hubButtonLabel(context.l10n.settingsPairSeniorDevice),
                    onPressed: () => showCreateInviteSheet(
                      context,
                      state,
                      space: _editingSpace,
                      seniorPairing: true,
                    ),
                  ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.how_to_reg_rounded, size: 17),
                  label: hubButtonLabel(
                    state.reviewableClaimRequests.isEmpty
                        ? context.l10n.settingsReviewMerge
                        : context.l10n.settingsReviewMergeCount(state.reviewableClaimRequests.length),
                  ),
                  onPressed: () => showClaimAndMergeSheet(
                    context,
                    state,
                    _editingSpace,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: HubSpacing.xs),
          SoftSurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
            child: cfg.members.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    child: Text(
                      context.l10n.settingsNoMembersYet,
                      style: TextStyle(color: AppTheme.muted(context)),
                    ),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < cfg.members.length; i++) ...[
                        if (i > 0) const Divider(height: 1, indent: 72),
                        Builder(builder: (_) {
                          final m = cfg.members[i];
                          final lvl = m.accessLevel;
                          final person = state.personForId(m.effectivePersonId);
                          final memberName =
                              (person != null && person.fullName.trim().isNotEmpty)
                                  ? person.fullName
                                  : m.name;
                          final memberPhone =
                              (person != null && person.phone.trim().isNotEmpty)
                                  ? person.phone
                                  : m.phone;
                          final relLabel = state.relativeRelationFor(
                            m.effectivePersonId,
                            fallback: m.relation,
                          );
                          final status = person?.lifecycleStatus ??
                              PersonLifecycleStatus.managed;
                          final levelLabel = lvl.shortLabelFor(_editingSpace);
                          final memberAvatar = _editingSpace == AppSpace.clan
                              ? (state.genealogy
                                      .findMember(m.effectivePersonId)
                                      ?.portraitPath ??
                                  m.avatarPath)
                              : (person?.avatarPath ?? m.avatarPath);
                          return HubMemberRow(
                            name: memberName,
                            avatarPath: memberAvatar,
                            relation: [
                              '$relLabel${m.note.isNotEmpty ? " · ${m.note}" : ""}',
                              if (memberPhone.isNotEmpty &&
                                  state.canSeeContactOf(m.effectivePersonId))
                                state.maskPhone(memberPhone),
                            ].join(' · '),
                            accessLabel: levelLabel,
                            accessColor: lvl.color,
                            extraStatus: [
                              if (state.traditionalTitleOf(
                                      m.effectivePersonId)
                                  .isNotEmpty)
                                clanTraditionalTitleLabel(
                                    state.traditionalTitleOf(m.effectivePersonId),
                                    context.l10n),
                              status.label,
                              // Skip a role that only repeats the access level
                              // ("Cần chăm sóc" next to "Chăm sóc").
                              if (m.role.isNotEmpty &&
                                  !m.role
                                      .toLowerCase()
                                      .contains(levelLabel.toLowerCase()))
                                m.role,
                              if (_editingSpace == AppSpace.clan)
                                for (final d in m.dutyList) d.label,
                            ],
                            isAdmin: lvl == SpaceAccessLevel.admin,
                            onTap: () => openMemberProfile(
                                  context,
                                  m.effectivePersonId,
                                ),
                            actions: [
                              canManageMembers &&
                                      (person?.canBeInvited ?? true)
                                  ? IconButton(
                                      tooltip: context.l10n.settingsInviteToClaim(memberName),
                                      icon: const Icon(Icons.qr_code_2_rounded,
                                          size: 20,
                                          color: AppTheme.accentIndigo),
                                      onPressed: () => showCreateInviteSheet(
                                        context,
                                        state,
                                        space: _editingSpace,
                                        directMember: m,
                                      ),
                                    )
                                  : null,
                              if (canManageMembers ||
                                  (state
                                          .actorPersonIdFor(_editingSpace)
                                          .isNotEmpty &&
                                      m.effectivePersonId ==
                                          state
                                              .actorPersonIdFor(_editingSpace)))
                                const Icon(Icons.chevron_right_rounded,
                                    size: 20, color: AppTheme.inkMuted),
                            ],
                          );
                        }),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: HubSpacing.md),
          if (_editingSpace == AppSpace.clan) ...[
            ClanDutiesSection(state: state),
            const SizedBox(height: HubSpacing.md),
            if (!state.isExploreMode &&
                state.canEditGenealogy &&
                state.missingClanTreeMembersCount > 0) ...[
              SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.account_tree_outlined,
                          color: AppTheme.primaryAmberDark,
                          size: 20,
                        ),
                        const SizedBox(width: HubSpacing.sm),
                        Expanded(
                          child: Text(
                            context.l10n.settingsMissingOnTreeNotice(
                              state.missingClanTreeMembersCount,
                            ),
                            style: const TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                        label: Text(context.l10n.settingsAddToTreeAction),
                        onPressed: () async {
                          final cid = state.cloudClanId;
                          if (cid != null &&
                              await stopIfOverLimit(
                                context,
                                (l) => l.checkClanPerson(cid),
                              )) {
                            return;
                          }
                          if (!context.mounted) return;
                          final added = state.syncMissingClanMembersToGenealogy();
                          if (added > 0) {
                            showHubSnackBar(
                              context,
                              context.l10n.genealogySyncedClanMembers(added),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: HubSpacing.md),
            ],
          ],
        ],

        // 2. Per-Space Module toggles (no technical CORE/OPTIONAL tags!)
        SectionHeader(
          title: context.l10n.settingsNotebookFeatures(_editingSpace.labelIn(context.l10n)),
        ),
        const SizedBox(height: HubSpacing.xxs),
        Text(
          PlatformCapabilities.canAccessVault
              ? context.l10n.settingsFinanceVaultAlwaysOn
              : context.l10n.settingsFinanceAlwaysOnWith(PlatformCapabilities.vaultWebOnlyMessage),
          style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
        ),
        const SizedBox(height: HubSpacing.sm),
        ...() {
          final grouped = <String, List<ModuleMeta>>{};
          for (final meta in FamilyHubState.modulesFor(_editingSpace)) {
            grouped.putIfAbsent(meta.groupTitle, () => []).add(meta);
          }
          return grouped.entries.map((entry) => Padding(
                padding: const EdgeInsets.only(bottom: HubSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: HubSpacing.xxs, bottom: HubSpacing.xs),
                      child: Text(
                        entry.key.toUpperCase(),
                        style: TextStyle(
                          fontSize: HubFontSize.caption,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          color: AppTheme.muted(context),
                        ),
                      ),
                    ),
                    SoftSurfaceCard(
                      padding: const EdgeInsets.symmetric(
                          horizontal: HubSpacing.md, vertical: HubSpacing.xs),
                      child: Column(
                        children: [
                          for (var i = 0; i < entry.value.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            Builder(builder: (_) {
                              final meta = entry.value[i];
                              final enabled = cfg.isModuleEnabled(meta.id);
                              return SwitchListTile.adaptive(
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 2),
                                secondary: SoftIconBadge(
                                  icon: meta.icon,
                                  color: enabled
                                      ? cfg.accentColor
                                      : AppTheme.inkMuted,
                                  size: 38,
                                ),
                                title: Text(
                                  FamilyHubState.moduleWording(meta, _editingSpace).title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: HubFontSize.small,
                                  ),
                                ),
                                subtitle: Text(
                                  FamilyHubState.moduleWording(meta, _editingSpace).subtitle,
                                  style: const TextStyle(fontSize: HubFontSize.caption),
                                ),
                                value: enabled,
                                activeTrackColor: cfg.accentColor,
                                onChanged: canManageSpace
                                    ? (v) => state.toggleModule(
                                        meta.id, v, _editingSpace)
                                    : null,
                              );
                            }),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ));
        }(),
        const SizedBox(height: HubSpacing.md),

        // 4. Space-specific operational preferences
        SectionHeader(
          title: _editingSpace == AppSpace.clan
              ? context.l10n.settingsClanSetup
              : context.l10n.settingsFamilySetup,
        ),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: _editingSpace == AppSpace.clan
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _kvRow(context.l10n.settingsBranch, cfg.clanBranch),
                    _kvRow(context.l10n.settingsClanHead, state.clanHeadDisplayName),
                    _kvRow(context.l10n.settingsHometownShrine, cfg.clanHometown),
                    _kvRow(context.l10n.settingsRemindBeforeAnniversary,
                        context.l10n.commonDaysCount(cfg.anniversaryRemindDaysBefore)),
                    const SizedBox(height: HubSpacing.sm),
                    // DEC-005: which side this clan is, and which giỗ to remind.
                    HubChoiceChips<String>(
                      label: context.l10n.settingsClanIsYour,
                      value: cfg.clanSide,
                      options: [
                        for (final side in clanSideKeys)
                          HubSelectOption(value: side, label: clanSideLabel(side, context.l10n)),
                      ],
                      onChanged: canManageSpace
                          ? (v) => state.updateSpaceSettings(
                                cfg.copyWith(clanSide: v),
                              )
                          : null,
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    if (canManageSpace)
                      HubSelectField<int>(
                        label: context.l10n.settingsRemindAnniversariesOf,
                        sheetTitle: context.l10n.settingsRemindAnniversariesWho,
                        value: cfg.anniversaryScope,
                        options: [
                          for (final scope in anniversaryScopes)
                            HubSelectOption(value: scope, label: anniversaryScopeLabel(scope, context.l10n)),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          state.updateSpaceSettings(
                              cfg.copyWith(anniversaryScope: v));
                        },
                      )
                    else
                      _kvRow(
                        context.l10n.settingsRemindAnniversariesOf,
                        anniversaryScopeLabel(cfg.anniversaryScope, context.l10n),
                      ),
                    _buildAnniversaryCustom(context, state, cfg),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        context.l10n.settingsHideDivorced,
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: HubFontSize.small),
                      ),
                      value: cfg.hideFormerSpouses,
                      activeTrackColor: cfg.accentColor,
                      onChanged: canManageSpace
                          ? (v) => state.updateSpaceSettings(
                              cfg.copyWith(hideFormerSpouses: v))
                          : null,
                    ),
                    const RecentMergesSection(),
                    const SizedBox(height: HubSpacing.xs),
                    Text(
                      context.l10n.settingsBookPrefaceLabel,
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.muted(context),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      cfg.genealogyBookPreface,
                      style: const TextStyle(
                        fontSize: HubFontSize.small,
                        fontStyle: FontStyle.italic,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        context.l10n.settingsRequireApproval,
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                      ),
                      value: cfg.requireApprovalForGenealogy,
                      activeTrackColor: cfg.accentColor,
                      onChanged: canManageSpace
                          ? (v) => state.updateSpaceSettings(
                                cfg.copyWith(requireApprovalForGenealogy: v),
                              )
                          : null,
                    ),
                    if (canManageSpace) ...[
                      const SizedBox(height: HubSpacing.xs),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.edit_note_rounded, size: 18),
                          label: Text(context.l10n.settingsEditClanInfo),
                          onPressed: () =>
                              _showEditSpaceInfoDialog(context, state, cfg),
                        ),
                      ),
                    ],
                  ],
                )
              : Column(
                  children: [
                    _kvRow(
                      context.l10n.settingsMonthlyBudget,
                      cfg.monthlyBudget <= 0
                          ? context.l10n.settingsNotSet
                          : context.l10n.settingsMillionVnd((cfg.monthlyBudget / 1000000).toStringAsFixed(1)),
                      singleLineValue: true,
                    ),
                    _kvRow(
                      context.l10n.settingsCutoffDay,
                      context.l10n.settingsDayOfMonth('${cfg.billingCutoffDay}'),
                      singleLineValue: true,
                    ),
                    if (_editingSpace == AppSpace.family)
                      _kvRow(
                        context.l10n.settingsCareCycle,
                        context.l10n.settingsEveryNDays(cfg.careCycleDays),
                        singleLineValue: true,
                      ),
                    if (canManageSpace) ...[
                      const SizedBox(height: HubSpacing.xs),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.tune_rounded, size: 18),
                          label: hubButtonLabel(context.l10n.settingsEditBudget),
                          onPressed: () =>
                              _showEditSpaceFinanceDialog(context, state, cfg),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
        ],
        ..._spaceLeaveLink(context, state),
      ],
    );
    if (context.hubUsesSplitView) {
      return list;
    }
    final spaceBarRow = Row(
      key: const ValueKey('settings_space_bottom_bar'),
      children: AppSpace.values.map((sp) {
        final selected = _editingSpace == sp;
        final spCfg = state.spaceSettings(sp);
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              right: sp != AppSpace.clan ? HubSpacing.xs : 0,
            ),
            child: HubClickable(
              borderRadius: HubRadius.smAll,
              onTap: () => setState(() => _editingSpace = sp),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: HubSpacing.sm),
                decoration: BoxDecoration(
                  color: selected
                      ? spCfg.accentColor
                      : AppTheme.cardColor(context),
                  borderRadius: HubRadius.smAll,
                  border: Border.all(
                    color: selected
                        ? spCfg.accentColor
                        : AppTheme.borderNeutral.withValues(alpha: 0.6),
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      sp.icon,
                      size: 18,
                      color: selected ? Colors.white : spCfg.accentColor,
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      sp.shortLabel,
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? Colors.white
                            : AppTheme.ink(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
    // Space switch pinned at the bottom, within thumb reach while scrolling.
    return Column(
      children: [
        Expanded(child: list),
        Material(
          color: AppTheme.cardColor(context),
          elevation: 6,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  HubSpacing.md, HubSpacing.sm, HubSpacing.md, HubSpacing.sm),
              child: context.isMediumOrWider
                  ? HubContentFrame(
                      maxWidth: HubSpacing.maxContentWidth,
                      child: spaceBarRow,
                    )
                  : spaceBarRow,
            ),
          ),
        ),
      ],
    );
  }

  /// Nếp giỗ của họ (DEC-036): tháng nhuận và ngày cúng. Quản trị và Ban lễ
  /// nghi đổi được; người khác chỉ xem.
  Widget _buildAnniversaryCustom(
    BuildContext context,
    FamilyHubState state,
    SpaceSettings cfg,
  ) {
    final l10n = context.l10n;
    final custom = cfg.anniversaryCustom;
    final canEdit = state.canEditAnniversaryCustom;
    final hint = TextStyle(
      fontSize: HubFontSize.caption,
      color: AppTheme.muted(context),
    );
    return Padding(
      padding: const EdgeInsets.only(top: HubSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.settingsAnnivCustomTitle,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: HubFontSize.small,
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
          if (canEdit) ...[
            HubSelectField<AnniversaryLeapRule>(
              label: l10n.settingsAnnivLeapLabel,
              sheetTitle: l10n.settingsAnnivLeapLabel,
              value: custom.leapRule,
              options: [
                for (final rule in AnniversaryLeapRule.values)
                  HubSelectOption(
                      value: rule, label: anniversaryLeapRuleLabel(rule, l10n)),
              ],
              onChanged: (v) {
                if (v == null) return;
                state.setAnniversaryCustom(leapRule: v);
              },
            ),
            const SizedBox(height: HubSpacing.sm),
            HubSelectField<AnniversaryObserve>(
              label: l10n.settingsAnnivObserveLabel,
              sheetTitle: l10n.settingsAnnivObserveLabel,
              value: custom.observe,
              options: [
                for (final observe in AnniversaryObserve.values)
                  HubSelectOption(
                      value: observe,
                      label: anniversaryObserveLabel(observe, l10n)),
              ],
              onChanged: (v) {
                if (v == null) return;
                state.setAnniversaryCustom(observe: v);
              },
            ),
          ] else ...[
            _kvRow(l10n.settingsAnnivLeapLabel,
                anniversaryLeapRuleLabel(custom.leapRule, l10n)),
            _kvRow(l10n.settingsAnnivObserveLabel,
                anniversaryObserveLabel(custom.observe, l10n)),
          ],
          const SizedBox(height: HubSpacing.xs),
          Text(l10n.settingsAnnivObserveHint, style: hint),
          if (!canEdit) Text(l10n.settingsAnnivCustomNoPermission, style: hint),
          const SizedBox(height: HubSpacing.sm),
        ],
      ),
    );
  }

  Widget _kvRow(String label, String value, {bool singleLineValue = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: HubSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: TextStyle(
                fontSize: HubFontSize.small,
                color: AppTheme.muted(context),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: singleLineValue ? 1 : null,
              softWrap: singleLineValue ? false : null,
              overflow: singleLineValue ? TextOverflow.ellipsis : null,
              style: TextStyle(
                fontSize: HubFontSize.small,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink(context),
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // FULL-SCREEN FORMS & ACTIONS
  // =========================================================================
  void _showChangePinDialog(BuildContext context, FamilyHubState state) {
    final needsInitial =
        state.needsInitialPinSetup || state.appSettings.vaultPin.isEmpty;
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool bypassOldViaBio = false;
    String? err;

    openFullScreenForm(
      context: context,
      title: needsInitial ? context.l10n.settingsSetPin : context.l10n.settingsChangePin,
      saveLabel: context.l10n.settingsSavePin,
      accentColor: AppTheme.accentIndigo,
      onSave: (pageCtx, setFormState) {
        if (!needsInitial && !bypassOldViaBio) {
          final lockMsg = appPinLockMessage(pageCtx, state);
          if (lockMsg != null) {
            setFormState(() => err = lockMsg);
            return false;
          }
        }
        if (!needsInitial &&
            !bypassOldViaBio &&
            !state.verifyAppPin(oldCtrl.text.trim())) {
          setFormState(() => err = context.l10n.settingsPinWrong);
          final nowLocked = appPinLockMessage(pageCtx, state);
          if (nowLocked != null) setFormState(() => err = nowLocked);
          return false;
        }
        final np = newCtrl.text.trim();
        if (np.length < 4 || np.length > 6 || !RegExp(r'^\d+$').hasMatch(np)) {
          setFormState(() => err = context.l10n.settingsPinLength);
          return false;
        }
        if (np != confirmCtrl.text.trim()) {
          setFormState(() => err = context.l10n.settingsPinMismatch);
          return false;
        }
        state.updateAppPin(np);
        showHubSnackBar(context, context.l10n.settingsPinSaved);
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: context.l10n.settingsSeparatePin,
          children: [
            Text(
              context.l10n.settingsSeparatePinHint,
              style: TextStyle(
                fontSize: HubFontSize.caption,
                color: AppTheme.muted(pageCtx),
                height: 1.4,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            if (!needsInitial && !bypassOldViaBio) ...[
              TextField(
                controller: oldCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: context.l10n.settingsCurrentPin,
                  prefixIcon: Icon(Icons.lock_outline_rounded),
                ),
              ),
              if (PlatformCapabilities.canUseBiometrics &&
                  state.appSettings.biometricVaultEnabled &&
                  state.appPinLockRemaining == Duration.zero) ...[
                const SizedBox(height: HubSpacing.xs),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    icon: const Icon(Icons.fingerprint_rounded, size: 17),
                    label: Text(context.l10n.settingsForgotPin),
                    onPressed: () async {
                      final hasBio =
                          await state.cryptoService.hasEnrolledBiometrics();
                      if (!pageCtx.mounted) return;
                      if (!hasBio) {
                        setFormState(() => err =
                            pageCtx.l10n.settingsNoBiometrics);
                        return;
                      }
                      final res =
                          await state.cryptoService.authenticateBiometric();
                      if (!pageCtx.mounted) return;
                      if (res.authenticated) {
                        setFormState(() {
                          bypassOldViaBio = true;
                          err = null;
                        });
                      } else {
                        setFormState(
                            () => err = pageCtx.l10n.settingsBiometricFailed);
                      }
                    },
                  ),
                ),
              ],
            ] else if (!needsInitial) ...[
              StatusPill(
                label: context.l10n.settingsBiometricOk,
                backgroundColor: HubColors.success(context).tint,
                textColor: HubColors.success(context).onTint,
                fontSize: HubFontSize.caption,
              ),
              const SizedBox(height: HubSpacing.sm),
            ],
            const SizedBox(height: HubSpacing.xs),
            TextField(
              controller: newCtrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: context.l10n.settingsNewPin,
                prefixIcon: Icon(Icons.pin_outlined),
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: confirmCtrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: context.l10n.settingsRepeatPin,
                prefixIcon: Icon(Icons.verified_user_outlined),
              ),
            ),
            if (err != null) ...[
              const SizedBox(height: HubSpacing.sm),
              Text(
                err!,
                style: const TextStyle(
                  color: AppTheme.loveRoseDark,
                  fontSize: HubFontSize.small,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Future<void> _exportBackup(BuildContext context, FamilyHubState state) async {
    var includeSensitive = false;
    if (!state.needsInitialPinSetup) {
      final ok = await verifySensitiveAccess(
        context,
        state,
        title: context.l10n.settingsExportBackup,
        forcePrompt: true,
      );
      if (!ok || !context.mounted) return;
      includeSensitive = PlatformCapabilities.canAccessVault;
    }
    final jsonStr = state.exportBackupJson(includeSensitive: includeSensitive);
    var copiedFallback = false;
    try {
      await NativeActionsService.shareBackupJsonFile(jsonStr);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: jsonStr));
      copiedFallback = true;
    }
    if (!context.mounted) return;
    if (copiedFallback) {
      showHubSnackBar(context, context.l10n.settingsBackupCopied);
    }
  }

  Future<void> _showImportBackupDialog(
      BuildContext context, FamilyHubState state) async {
    final vaultSyncEnabled =
        CloudScope.maybeOf(context)?.vaultSync?.isSyncEnabled ?? false;
    if (state.isAnyCloudBound || vaultSyncEnabled) {
      if (state.isAnyCloudBound &&
          _blockSampleWhileCloud(context, state,
              message: context.l10n.settingsSignOutBeforeRestore)) {
        return;
      }
      showHubSnackBar(
        context,
        context.l10n.settingsSignOutBeforeRestore,
        icon: Icons.info_outline_rounded,
        accentColor: AppTheme.primaryAmber,
      );
      return;
    }
    if (!state.needsInitialPinSetup) {
      final ok = await verifySensitiveAccess(
        context,
        state,
        title: context.l10n.settingsRestoreData,
        forcePrompt: true,
      );
      if (!ok || !context.mounted) return;
    }
    final ctrl = TextEditingController();
    openFullScreenForm(
      context: context,
      title: context.l10n.settingsRestoreData,
      saveLabel: context.l10n.settingsRestore,
      accentColor: AppTheme.primaryEmerald,
      extraBottomActions: (pageCtx, setFormState) => [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
          ),
          icon: const Icon(Icons.content_paste_rounded, size: 18),
          label: Text(context.l10n.settingsPasteFromClipboard),
          onPressed: () async {
            final data = await Clipboard.getData(Clipboard.kTextPlain);
            if (data?.text != null && data!.text!.isNotEmpty) {
              ctrl.text = data.text!;
            }
          },
        ),
      ],
      onSave: (pageCtx, setFormState) async {
        if (ctrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, context.l10n.settingsPasteBackupBelow);
          return false;
        }
        final go = await showHubDialog(
          context: pageCtx,
          title: context.l10n.settingsReplaceAllData,
          message: context.l10n.settingsReplaceAllDataMessage,
          confirmLabel: context.l10n.settingsRestore,
        );
        if (!go) return false;
        final snap = state.takeUndoSnapshot();
        final ok = state.importBackupJson(ctrl.text);
        if (!ok) {
          if (pageCtx.mounted) {
            showHubSnackBar(pageCtx,
                context.l10n.settingsBackupUnreadable);
          }
          return false;
        }
        final after = state.takeUndoSnapshot();
        if (context.mounted) {
          showHubSnackBar(context, context.l10n.settingsDataRestored,
              onUndo: () => state.restoreUndoSnapshot(snap, after: after));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: context.l10n.settingsBackupContent,
          children: [
            Text(
              context.l10n.settingsPasteEarlierBackup,
              style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(pageCtx)),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: ctrl,
              minLines: 10,
              maxLines: 18,
              decoration: const InputDecoration(
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Đang ở một nhà trên server: không cho dùng dữ liệu mẫu (dữ liệu mẫu
  /// không được lên server). Trả true khi đã chặn.
  bool _blockSampleWhileCloud(BuildContext context, FamilyHubState state,
      {String? message}) {
    if (!state.isAnyCloudBound) return false;
    showHubSnackBar(
      context,
      message ?? context.l10n.settingsSignOutBeforeSample,
      icon: Icons.info_outline_rounded,
      accentColor: AppTheme.primaryAmber,
    );
    return true;
  }

  /// Đổi ảnh đại diện của mình trong form hồ sơ: một sheet chung (L-003).
  Future<void> _changeMyAvatarInForm(
    BuildContext pageCtx,
    FamilyHubState state, {
    required bool hasAvatar,
    required ValueChanged<String?> onChanged,
  }) async {
    final choice = await pickAvatarSource(
      pageCtx,
      hasAvatar: hasAvatar,
      canUseAccountPhoto: state.canUseAccountPhoto,
    );
    if (choice == null || !pageCtx.mounted) return;
    if (choice == AvatarSourceChoice.remove) {
      onChanged(null);
      return;
    }
    Uint8List? bytes;
    if (choice == AvatarSourceChoice.accountPhoto) {
      final url = state.accountPhotoUrl;
      bytes = url == null ? null : await RemoteImageFetcher.fetch(url);
      if (bytes == null) {
        if (pageCtx.mounted) {
          showHubSnackBar(pageCtx, context.l10n.commonGooglePhotoFailed);
        }
        return;
      }
    } else {
      bytes = await MediaPickHelper.pickSingleBytes(
        choice == AvatarSourceChoice.camera
            ? ImageSource.camera
            : ImageSource.gallery,
      );
    }
    if (bytes == null || bytes.isEmpty || !pageCtx.mounted) return;
    final useFamilyCloud =
        state.isCloudBound && (state.cloudFamilyId?.isNotEmpty ?? false);
    final useClanCloud = !useFamilyCloud &&
        state.isClanCloudBound &&
        (state.cloudClanId?.isNotEmpty ?? false) &&
        state.myClanPersonId.isNotEmpty;
    final ref = await MediaPickHelper.stageBytes(
      pageCtx,
      state: state,
      rawBytes: bytes,
      spaceScope: useClanCloud ? 'clan' : 'family',
      spaceId: useFamilyCloud
          ? state.cloudFamilyId
          : (useClanCloud ? state.cloudClanId : null),
      category: useClanCloud ? 'genealogy' : 'avatars',
      recordId: useClanCloud
          ? state.myClanPersonId
          : (state.myPersonId.isNotEmpty ? state.myPersonId : 'self'),
      fieldName: useClanCloud ? 'portraitPath' : 'avatarPath',
      maxLongEdge: MediaCompressService.avatarMaxLongEdge,
    );
    if (ref != null) {
      onChanged(ref);
    } else if (pageCtx.mounted) {
      showHubSnackBar(pageCtx, context.l10n.settingsPhotoSaveFailed);
    }
  }

  void _showEditProfileDialog(BuildContext context, FamilyHubState state) {
    final p = state.userProfile;
    final selfPerson = state.personForId(state.myPersonId);
    final nameCtrl = TextEditingController(text: p.fullName);
    final nickCtrl = TextEditingController(text: p.nickname);
    final phoneCtrl = TextEditingController(text: p.phone);
    final emailCtrl = TextEditingController(text: p.email);
    final birthCtrl = TextEditingController(text: p.birthDate);
    final bloodCtrl = TextEditingController(text: p.bloodType);
    final medCtrl = TextEditingController(text: p.medicalNotes);
    PersonGender? gender = p.gender ?? selfPerson?.gender;
    if (gender == PersonGender.other) gender = null;
    String province =
        p.province.isNotEmpty ? p.province : (selfPerson?.province ?? '');
    String? avatarPath = p.avatarPath;
    final canEditAvatar = state.canEditMyAvatar;
    final isFirebaseSignedIn =
        CloudScope.maybeOf(context)?.auth.currentUser != null;

    openFullScreenForm(
      context: context,
      title: context.l10n.settingsPersonalProfile,
      saveLabel: context.l10n.genealogySaveProfile,
      accentColor: AppTheme.primaryEmerald,
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, pageCtx.l10n.genealogyEnterFullName);
          return false;
        }
        state.updateUserProfile(p.copyWith(
          fullName: nameCtrl.text.trim(),
          nickname: nickCtrl.text.trim(),
          gender: gender,
          clearGender: gender == null,
          phone: phoneCtrl.text.trim(),
          email: isFirebaseSignedIn ? p.email : emailCtrl.text.trim(),
          birthDate: birthCtrl.text.trim(),
          province: province.trim(),
          bloodType: bloodCtrl.text.trim(),
          medicalNotes: medCtrl.text.trim(),
          avatarPath: canEditAvatar ? avatarPath : p.avatarPath,
          clearAvatar: canEditAvatar && avatarPath == null,
        ));
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: pageCtx.l10n.settingsProfilePhoto,
          children: [
            Row(
              children: [
                EditableAvatar(
                  name: nameCtrl.text.trim().isNotEmpty
                      ? nameCtrl.text.trim()
                      : p.fullName,
                  avatarPath: avatarPath,
                  size: 64,
                  startColor: AppTheme.accentIndigo,
                  endColor: AppTheme.royalIndigo,
                  onTap: canEditAvatar
                      ? () => _changeMyAvatarInForm(
                            pageCtx,
                            state,
                            hasAvatar: avatarPath != null,
                            onChanged: (ref) =>
                                setFormState(() => avatarPath = ref),
                          )
                      : null,
                ),
                const SizedBox(width: HubSpacing.md),
                Expanded(
                  child: Text(
                    canEditAvatar
                        ? pageCtx.l10n.settingsPhotoHint
                        : pageCtx.l10n.settingsPhotoReadOnly,
                    style: HubText.caption(pageCtx),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: pageCtx.l10n.settingsBasicInfo,
          children: [
            TextField(
              controller: nameCtrl,
              onChanged: (_) => setFormState(() {}),
              decoration: InputDecoration(labelText: pageCtx.l10n.genealogyFullName),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: nickCtrl,
              decoration: InputDecoration(labelText: pageCtx.l10n.settingsHomeName),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubChoiceChips<PersonGender>(
              label: pageCtx.l10n.commonGender,
              value: gender,
              options: [
                HubSelectOption(value: PersonGender.male, label: pageCtx.l10n.commonMale),
                HubSelectOption(value: PersonGender.female, label: pageCtx.l10n.commonFemale),
              ],
              onChanged: (v) => setFormState(() => gender = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubDatePickerField(
              label: pageCtx.l10n.commonBirthDate,
              value: birthCtrl.text,
              firstDate: DateTime(1920),
              lastDate: hubNow(),
              allowClear: true,
              showQuickChips: false,
              onChanged: (v) => setFormState(() => birthCtrl.text = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: pageCtx.l10n.settingsContact,
          children: [
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: pageCtx.l10n.commonPhoneNumber),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: emailCtrl,
              enabled: !isFirebaseSignedIn,
              readOnly: isFirebaseSignedIn,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubProvincePicker(
              label: pageCtx.l10n.settingsProvince,
              value: province,
              onChanged: (v) => setFormState(() => province = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: pageCtx.l10n.settingsMedicalInfo,
          children: [
            TextField(
              controller: bloodCtrl,
              decoration: InputDecoration(labelText: pageCtx.l10n.commonBloodType),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: medCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: pageCtx.l10n.settingsMedicalNotes,
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showEditEmergencyDialog(BuildContext context, FamilyHubState state) {
    final p = state.userProfile;
    // Ordered SOS list (DEC-029): first is called by the countdown, all get
    // the text. Starts from what SOS uses today.
    final sosList = [
      for (final c in state.sosContacts)
        (name: c.name, phone: TextEditingController(text: c.phone)),
    ];
    String callFirst = p.sosCallFirst;
    final homeCtrl = TextEditingController(text: p.homeAddress);
    final bloodCtrl = TextEditingController(text: p.bloodType);
    final medicalCtrl = TextEditingController(text: p.medicalNotes);
    var cfg = state.appSettings;
    final canManageBreakGlass = PlatformCapabilities.canAccessVault &&
        state.canManageVaultBreakGlass(AppSpace.family);

    List<String> delegateIds = HubMemberPicker.resolveInitialIds(
      state,
      AppSpace.family,
      legacyName: p.breakGlassDelegateName,
    );
    String delegateName = p.breakGlassDelegateName;
    int waitHours = p.breakGlassWaitHours;

    openFullScreenForm(
      context: context,
      title: canManageBreakGlass
          ? context.l10n.settingsEmergencyAndVault
          : context.l10n.settingsEmergencyInfo,
      saveLabel: context.l10n.commonSave,
      accentColor: AppTheme.loveRose,
      onSave: (pageCtx, setFormState) {
        for (final c in sosList) {
          final problem = FamilyHubState.sosPhoneProblem(c.phone.text);
          if (problem != null) {
            showHubSnackBar(pageCtx, '${c.name}: $problem');
            return false;
          }
        }
        final seen = <String>{};
        final contacts = [
          for (final c in sosList)
            if (c.phone.text.trim().isNotEmpty &&
                seen.add(FamilyHubState.sosDialable(c.phone.text)))
              SosContact(name: c.name, phone: c.phone.text.trim()),
        ];
        state.updateUserProfile(p.copyWith(
          sosContacts: contacts,
          sosCallFirst: callFirst,
          homeAddress: homeCtrl.text.trim(),
          bloodType: bloodCtrl.text.trim(),
          medicalNotes: medicalCtrl.text.trim(),
          // Kept in step for older screens that show one contact.
          emergencyContactName: contacts.isNotEmpty ? contacts.first.name : '',
          emergencyContactPhone:
              contacts.isNotEmpty ? contacts.first.phone : '',
          breakGlassDelegateName: canManageBreakGlass
              ? delegateName.trim()
              : p.breakGlassDelegateName,
          breakGlassWaitHours:
              canManageBreakGlass ? waitHours : p.breakGlassWaitHours,
        ));
        state.updateAppSettings(state.appSettings.copyWith(
          showSosButton: cfg.showSosButton,
          cardShowMedical: cfg.cardShowMedical,
          cardShowMedicines: cfg.cardShowMedicines,
          cardShowAddress: cfg.cardShowAddress,
        ));
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'SOS',
          children: [
            for (var i = 0; i < sosList.length; i++) ...[
              Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: AppTheme.tintRose(pageCtx),
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.onTintRose(pageCtx),
                      ),
                    ),
                  ),
                  const SizedBox(width: HubSpacing.sm),
                  Expanded(
                    child: TextField(
                      controller: sosList[i].phone,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: sosList[i].name.split(' (').first,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.l10n.settingsMoveUp,
                    onPressed: i == 0
                        ? null
                        : () => setFormState(() {
                              final x = sosList.removeAt(i);
                              sosList.insert(i - 1, x);
                            }),
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                  IconButton(
                    tooltip: context.l10n.commonRemove,
                    onPressed: () =>
                        setFormState(() => sosList.removeAt(i)),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: HubSpacing.xs),
            ],
            if (sosList.length < 3)
              HubMemberPicker(
                state: state,
                space: AppSpace.family,
                label: sosList.isEmpty ? context.l10n.settingsSosRecipients : context.l10n.genealogyAddPerson,
                selectedIds: const [],
                onSelected: (picked) {
                  if (picked.isEmpty) return;
                  final c = picked.first;
                  setFormState(() => sosList.add((
                        name: c.relation.isNotEmpty
                            ? '${c.name} (${c.relation.split(' • ').first})'
                            : c.name,
                        phone: TextEditingController(text: c.phone),
                      )));
                },
              ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: homeCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: context.l10n.settingsHomeAddressFor115,
                hintText: context.l10n.settingsAddressHint,
              ),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(context.l10n.settingsShowSosButton),
              subtitle: Text(context.l10n.settingsShowSosButtonHint),
              value: cfg.showSosButton,
              onChanged: (v) => setFormState(() => cfg = cfg.copyWith(showSosButton: v)),
            ),
            const SizedBox(height: HubSpacing.sm),
            OutlinedButton.icon(
              icon: const Icon(Icons.play_circle_outline_rounded),
              label: Text(context.l10n.settingsTrySosScreen),
              onPressed: () => SosScreen.open(pageCtx, isTest: true),
            ),
            const SizedBox(height: HubSpacing.xs),
            Text(
              context.l10n.settingsPhoneSosTip,
              style: TextStyle(
                fontSize: HubFontSize.caption,
                color: AppTheme.muted(pageCtx),
              ),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: context.l10n.emergencyCardTitle,
          children: [
            Text(
              context.l10n.settingsEmergencyCardHint,
              style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(pageCtx)),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: bloodCtrl,
              decoration: InputDecoration(labelText: context.l10n.commonBloodType),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: medicalCtrl,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: context.l10n.settingsConditionsAllergies),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(context.l10n.settingsShowMedical),
              value: cfg.cardShowMedical,
              onChanged: (v) => setFormState(() => cfg = cfg.copyWith(cardShowMedical: v)),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(context.l10n.settingsShowMedicines),
              value: cfg.cardShowMedicines,
              onChanged: (v) => setFormState(() => cfg = cfg.copyWith(cardShowMedicines: v)),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(context.l10n.settingsShowAddress),
              value: cfg.cardShowAddress,
              onChanged: (v) => setFormState(() => cfg = cfg.copyWith(cardShowAddress: v)),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.medical_information_outlined),
              label: Text(context.l10n.settingsViewEmergencyCard),
              onPressed: () => openEmergencyCard(pageCtx),
            ),
          ],
        ),
        if (canManageBreakGlass) ...[
          const SizedBox(height: HubSpacing.md),
          HubFormSection(
            title: context.l10n.settingsVaultDelegateTitle,
            children: [
              HubMemberPicker(
                state: state,
                space: AppSpace.family,
                label: context.l10n.settingsDelegateRelative,
                selectedIds: delegateIds,
                fallbackSelectedText: delegateName,
                onSelected: (picked) {
                  setFormState(() {
                    delegateIds = picked.map((c) => c.id).toList();
                    if (picked.isNotEmpty) {
                      final c = picked.first;
                      delegateName = c.relation.isNotEmpty
                          ? '${c.name} (${c.relation.split(' • ').first})'
                          : c.name;
                    }
                  });
                },
              ),
              const SizedBox(height: HubSpacing.sm),
              HubChoiceChips<int>(
                label: context.l10n.settingsWaitBeforeOpen,
                value: waitHours,
                options: [
                  HubSelectOption(value: 24, label: context.l10n.commonHoursCount(24)),
                  HubSelectOption(value: 48, label: context.l10n.commonHoursCount(48)),
                  HubSelectOption(value: 72, label: context.l10n.commonHoursCount(72)),
                ],
                onChanged: (v) => setFormState(() => waitHours = v),
              ),
            ],
          ),
        ],
      ],
    );
  }

  void _showEditSpaceInfoDialog(
    BuildContext context,
    FamilyHubState state,
    SpaceSettings cfg,
  ) {
    if (!state.canManageSpace(cfg.space)) return;
    final nameCtrl = TextEditingController(text: cfg.name);
    final subCtrl = TextEditingController(text: cfg.subtitle);
    final branchCtrl = TextEditingController(text: cfg.clanBranch);
    final headCtrl = TextEditingController(text: cfg.clanHeadName);
    final homeCtrl = TextEditingController(text: cfg.clanHometown);
    final prefaceCtrl = TextEditingController(text: cfg.genealogyBookPreface);
    int remindDays = cfg.anniversaryRemindDaysBefore;

    openFullScreenForm(
      context: context,
      title: context.l10n.settingsSpaceInfoTitle(cfg.space.labelIn(context.l10n)),
      saveLabel: context.l10n.commonSave,
      accentColor: cfg.accentColor,
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, context.l10n.settingsEnterSpaceName);
          return false;
        }
        final newName = nameCtrl.text.trim();
        state.updateSpaceSettings(cfg.copyWith(
          name: newName,
          subtitle: subCtrl.text.trim(),
          clanBranch: branchCtrl.text.trim(),
          clanHeadName: headCtrl.text.trim(),
          clanHometown: homeCtrl.text.trim(),
          genealogyBookPreface: prefaceCtrl.text.trim(),
          anniversaryRemindDaysBefore: remindDays,
        ));
        final cloud = CloudScope.maybeOf(context);
        if (cloud != null && !state.isExploreMode) {
          if (cfg.space == AppSpace.family) {
            unawaited(cloud.family.updateFamilyName(newName));
          } else if (cfg.space == AppSpace.clan) {
            unawaited(cloud.clan?.updateClanName(newName));
          }
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: context.l10n.settingsSpaceNameIntro,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(labelText: context.l10n.settingsSpaceName),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: subCtrl,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: context.l10n.settingsShortDescription,
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        if (cfg.space == AppSpace.clan) ...[
          const SizedBox(height: HubSpacing.md),
          HubFormSection(
            title: context.l10n.settingsClanAndHall,
            children: [
              TextField(
                controller: branchCtrl,
                decoration: InputDecoration(labelText: context.l10n.settingsBranchField),
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: headCtrl,
                decoration: InputDecoration(labelText: context.l10n.settingsClanHead),
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: homeCtrl,
                minLines: 2,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: context.l10n.settingsHometownField,
                  hintText: context.l10n.settingsVillageHint,
                ),
              ),
              const SizedBox(height: HubSpacing.sm),
              HubChoiceChips<int>(
                label: context.l10n.settingsRemindBeforeAnniversary,
                value: remindDays,
                options: [
                  HubSelectOption(value: 1, label: context.l10n.settingsDaysBeforeCount(1)),
                  HubSelectOption(value: 3, label: context.l10n.settingsDaysBeforeCount(3)),
                  HubSelectOption(value: 7, label: context.l10n.settingsDaysBeforeCount(7)),
                ],
                onChanged: (v) => setFormState(() => remindDays = v),
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.md),
          HubFormSection(
            title: context.l10n.settingsBookPreface,
            children: [
              TextField(
                controller: prefaceCtrl,
                minLines: 5,
                maxLines: 10,
                decoration: const InputDecoration(
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  void _showEditSpaceFinanceDialog(
    BuildContext context,
    FamilyHubState state,
    SpaceSettings cfg,
  ) {
    if (!state.canManageSpace(cfg.space)) return;
    final budgetCtrl = TextEditingController(
      text: cfg.monthlyBudget <= 0
          ? ''
          : (cfg.monthlyBudget / 1000000).toStringAsFixed(1),
    );
    int cutoff = cfg.billingCutoffDay;
    int careDays = cfg.careCycleDays;

    openFullScreenForm(
      context: context,
      title: context.l10n.settingsBudgetAndCycle,
      saveLabel: context.l10n.commonSave,
      accentColor: cfg.accentColor,
      onSave: (pageCtx, setFormState) {
        final raw = budgetCtrl.text.trim().replaceAll(',', '.');
        final millions = raw.isEmpty ? 0.0 : (double.tryParse(raw) ?? 0.0);
        final nextBudget = millions <= 0
            ? 0.0
            : (millions * 1000000).clamp(500000, 999000000).toDouble();
        state.updateSpaceSettings(cfg.copyWith(
          monthlyBudget: nextBudget,
          billingCutoffDay: cutoff,
          careCycleDays: careDays,
        ));
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: context.l10n.settingsLimitAndCutoff,
          children: [
            TextField(
              controller: budgetCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: context.l10n.settingsMonthlyLimitField,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubChoiceChips<int>(
              label: context.l10n.settingsCutoffDay,
              value: cutoff,
              options: [
                HubSelectOption(value: 1, label: context.l10n.settingsDayOfMonth('01')),
                HubSelectOption(value: 15, label: context.l10n.settingsDayOfMonth('15')),
                HubSelectOption(value: 25, label: context.l10n.settingsDayOfMonth('25')),
              ],
              onChanged: (v) => setFormState(() => cutoff = v),
            ),
          ],
        ),
        if (cfg.space == AppSpace.family) ...[
          const SizedBox(height: HubSpacing.md),
          HubFormSection(
            title: context.l10n.todayCareTitle,
            children: [
              HubChoiceChips<int>(
                label: context.l10n.settingsCareAfter,
                value: careDays,
                options: [
                  HubSelectOption(value: 3, label: context.l10n.commonDaysCount(3)),
                  HubSelectOption(value: 5, label: context.l10n.commonDaysCount(5)),
                  HubSelectOption(value: 7, label: context.l10n.commonDaysCount(7)),
                ],
                onChanged: (v) => setFormState(() => careDays = v),
              ),
            ],
          ),
        ],
      ],
    );
  }

}

/// Add or edit a member of [space] (full-screen form).
void showSpaceMemberEditor(
  BuildContext context,
  FamilyHubState state,
  AppSpace space, {
  SpaceMember? existing,
}) {
  if (existing == null && !state.canManageMembers(space)) {
    showHubSnackBar(context, context.l10n.commonNoPermission);
    return;
  }
  final existingPerson =
      existing == null ? null : state.personForId(existing.effectivePersonId);
  String? linkedPersonId = existing?.personId;
  final nameCtrl = TextEditingController(
    text: (existingPerson != null && existingPerson.fullName.trim().isNotEmpty)
        ? existingPerson.fullName
        : (existing?.name ?? ''),
  );
  String relation =
      existing?.relation ?? RelationPresets.forSpace(space).first;
  final noteCtrl = TextEditingController(text: existing?.note ?? '');
  String province =
      (existingPerson != null && existingPerson.province.trim().isNotEmpty)
          ? existingPerson.province
          : (existing?.province ?? '');
  final birthDateCtrl = TextEditingController(
    text: (existingPerson != null &&
            (existingPerson.birthDate?.trim().isNotEmpty ?? false))
        ? existingPerson.birthDate!
        : (existing?.birthDate ?? ''),
  );
  final options = SpaceAccessLevelX.optionsFor(space);
  // Traditional title lives on the family-tree person (DEC-002).
  String clanTitle = existing == null
      ? ''
      : state.traditionalTitleOf(existing.effectivePersonId);
  SpaceAccessLevel accessLevel = existing != null &&
          options.contains(existing.accessLevel)
      ? existing.accessLevel
      : SpaceAccessLevel.member;
  final roleCtrl = TextEditingController(
    text: existing?.role ?? accessLevel.shortLabelFor(space),
  );
  final canSeeExistingPhone =
      existing == null || state.canSeeContactOf(existing.effectivePersonId);
  final phoneCtrl = TextEditingController(
    text: !canSeeExistingPhone
        ? ''
        : (existing != null &&
                existingPerson != null &&
                existingPerson.phone.trim().isNotEmpty)
            ? existingPerson.phone
            : (existing?.phone ?? ''),
  );
  // Duties grant clan rights; only admins hand them out (DEC-002).
  Set<ClanDuty> duties = {...?existing?.dutyList};
  final canAssign = state.canAssignRoles(space);
  final isCloudClanMember = space == AppSpace.clan &&
      state.isClanCloudBound &&
      existing != null &&
      existing.id.startsWith('cm_');
  final initialBranch = !isCloudClanMember
      ? ''
      : (existing.branchKey.isNotEmpty
          ? existing.branchKey
          : (state.clanBranchOf(existing.effectivePersonId).isNotEmpty
              ? state.clanBranchOf(existing.effectivePersonId)
              : (existing.id == 'cm_${state.authAccount.cloudUid}'
                  ? state.authAccount.cloudClanBranchKey
                  : '')));
  final branchCtrl = TextEditingController(text: initialBranch);
  // Người trên cây mà tài khoản này đang gắn (quản trị đổi được).
  final initialTreePersonId =
      isCloudClanMember ? existing.effectivePersonId : '';
  var treePersonId = initialTreePersonId;
  final canRemove = existing != null &&
      state.canManageMembers(space) &&
      state.canRemoveSpaceMember(space, existing.id);
  final existingSpacePids = state
      .spaceSettings(space)
      .members
      .map((m) => m.effectivePersonId)
      .toSet();
  final linkablePersons = state.allPersons
      .where((p) => p.isAlive && !existingSpacePids.contains(p.id))
      .toList();
  final newMemberId = existing?.id ??
      state.newUniqueId('mem', state.spaceSettings(space).members.map((m) => m.id));
  String? avatarPath = space == AppSpace.clan
      ? (existing == null
          ? null
          : (state.genealogy.findMember(existing.effectivePersonId)?.portraitPath ??
              existing.avatarPath))
      : (existingPerson?.avatarPath ?? existing?.avatarPath);
  final isSelfMember = existing != null &&
      ((state.myPersonId.isNotEmpty &&
              existing.effectivePersonId == state.myPersonId) ||
          (state.myClanPersonId.isNotEmpty &&
              existing.effectivePersonId == state.myClanPersonId));
  final canEditAvatar = !state.isSeniorAccount &&
      (state.canManageMembers(space) || isSelfMember) &&
      !(space == AppSpace.clan &&
          state.isClanCloudBound &&
          existing != null &&
          !state.canEditTreePerson(existing.effectivePersonId) &&
          !state.canSelfEditTreePerson(existing.effectivePersonId));

  openFullScreenForm(
    context: context,
    title: existing == null ? context.l10n.settingsAddMember : context.l10n.settingsEditMember,
    saveLabel: context.l10n.commonSave,
    accentColor: state.spaceSettings(space).accentColor,
    deleteLabel: context.l10n.settingsDeleteMember,
    onDelete: !canRemove
        ? null
        : () => state.removeSpaceMember(space, existing.id),
    onSave: (pageCtx, setFormState) async {
      if (nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.genealogyEnterMemberName);
        return false;
      }
      if (existing != null &&
          !state.canChangeMemberAccessLevel(
              space, existing.id, accessLevel)) {
        showHubSnackBar(pageCtx, pageCtx.l10n.settingsNeedAnotherAdmin);
        return false;
      }
      final resolvedRelation =
          relation.trim().isEmpty ? 'Thành viên' : relation.trim(); // l10n-ignore: saved value
      final resolvedRole = roleCtrl.text.trim().isEmpty
          ? accessLevel.shortLabelFor(space)
          : roleCtrl.text.trim();
      final bDate = birthDateCtrl.text.trim().isEmpty
          ? null
          : birthDateCtrl.text.trim();
      final nextName = nameCtrl.text.trim();
      final nextNote = noteCtrl.text.trim();
      final nextPhone = canSeeExistingPhone
          ? phoneCtrl.text.trim()
          : existing.phone;
      final nextDuties = [
        for (final d in ClanDuty.values)
          if (duties.contains(d)) d.name,
      ];
      final levelChanged = existing != null && accessLevel != existing.accessLevel;
      if (isCloudClanMember && canAssign) {
        final uid = existing.id.substring(3);
        final nextBranch = branchCtrl.text.trim();
        final branchChanged = nextBranch != initialBranch;
        final prevDuties = existing.dutyList.map((d) => d.name).toSet();
        final dutiesChanged = prevDuties.length != nextDuties.length ||
            !prevDuties.containsAll(nextDuties);
        final clan = (pageCtx.mounted ? CloudScope.maybeOf(pageCtx)?.clan : null) ??
            (context.mounted ? CloudScope.maybeOf(context)?.clan : null);
        if (treePersonId.isNotEmpty &&
            treePersonId != initialTreePersonId &&
            clan != null) {
          final linkCtx = pageCtx.mounted ? pageCtx : context;
          final ok = await linkClanAccountToPerson(
            linkCtx,
            state,
            uid: uid,
            oldPersonId: initialTreePersonId,
            personId: treePersonId,
          );
          if (!ok) return false;
        }
        if ((levelChanged || branchChanged || dutiesChanged) && clan != null) {
          try {
            if (levelChanged) {
              await clan.setMemberLevel(
                uid,
                FamilyHubState.cloudClanLevelOf(accessLevel),
                branchKey: nextBranch,
              );
            } else if (branchChanged) {
              await clan.setMemberBranch(uid, nextBranch);
            }
            if (dutiesChanged) {
              await clan.setMemberDuties(uid, nextDuties);
            }
          } catch (e) {
            if (pageCtx.mounted) {
              showHubSnackBar(pageCtx, cloudErrorMessage(e));
            }
            return false;
          }
        }
      }
      if (existing == null) {
        final added = state.addSpaceMember(
          space,
          SpaceMember(
            id: newMemberId,
            personId: linkedPersonId,
            name: nextName,
            relation: resolvedRelation,
            note: nextNote,
            role: resolvedRole,
            accessLevel: canAssign ? accessLevel : SpaceAccessLevel.member,
            duties: canAssign ? nextDuties : const [],
            phone: nextPhone,
            province: province,
            birthDate: bDate,
            avatarPath: avatarPath,
          ),
        );
        if (!added) {
          showHubSnackBar(pageCtx, pageCtx.l10n.commonNoPermission);
          return false;
        }
      } else if (!isCloudClanMember) {
        final saved = state.updateSpaceMember(
          space,
          existing.copyWith(
            personId: linkedPersonId ?? existing.personId,
            name: nextName,
            relation: resolvedRelation,
            note: nextNote,
            role: resolvedRole,
            accessLevel: canAssign ? accessLevel : existing.accessLevel,
            duties: canAssign ? nextDuties : existing.duties,
            phone: nextPhone,
            province: province,
            birthDate: bDate,
            clearBirthDate: bDate == null,
            avatarPath: canEditAvatar ? avatarPath : existing.avatarPath,
            clearAvatar: canEditAvatar && avatarPath == null,
          ),
        );
        if (!saved) {
          showHubSnackBar(pageCtx, pageCtx.l10n.commonNoPermission);
          return false;
        }
      } else {
        final localChanged = nextName != existing.name ||
            resolvedRelation != existing.relation ||
            nextNote != existing.note ||
            nextPhone != existing.phone ||
            province != existing.province ||
            bDate != existing.birthDate ||
            (canEditAvatar && avatarPath != existing.avatarPath) ||
            (!levelChanged && resolvedRole != existing.role) ||
            (linkedPersonId != null && linkedPersonId != existing.personId);
        if (localChanged) {
          final latest = state
                  .spaceSettings(space)
                  .members
                  .where((m) => m.id == existing.id)
                  .firstOrNull ??
              existing;
          final saved = state.updateSpaceMember(
            space,
            latest.copyWith(
              name: nextName,
              relation: resolvedRelation,
              note: nextNote,
              role: levelChanged ? latest.role : resolvedRole,
              phone: nextPhone,
              province: province,
              birthDate: bDate,
              clearBirthDate: bDate == null,
              avatarPath: canEditAvatar ? avatarPath : latest.avatarPath,
              clearAvatar: canEditAvatar && avatarPath == null,
            ),
          );
          if (!saved) {
            showHubSnackBar(pageCtx, pageCtx.l10n.commonNoPermission);
            return false;
          }
        }
      }
      if (space == AppSpace.clan && canAssign) {
        final pid = linkedPersonId ?? existing?.effectivePersonId ?? newMemberId;
        if (existing != null || clanTitle.isNotEmpty) {
          state.setTraditionalTitle(pid, clanTitle);
        }
      }
      return true;
    },
    builder: (pageCtx, setFormState) {
      final possibleDups = linkedPersonId != null
          ? const <PersonRecord>[]
          : state.findPotentialDuplicatePersons(
              name: nameCtrl.text.trim(),
              phone: phoneCtrl.text.trim(),
              excludePersonId: existing?.effectivePersonId,
            );
      return [
        if (existing == null && linkablePersons.isNotEmpty) ...[
          HubFormSection(
            title: pageCtx.l10n.settingsAlreadyOnTree,
            children: [
              HubSelectField<String>(
                label: pageCtx.l10n.settingsPickExistingRelative,
                placeholder: pageCtx.l10n.settingsCreateNewPerson,
                value: linkedPersonId,
                allowClear: true,
                clearLabel: pageCtx.l10n.settingsNewPerson,
                leadingIcon: Icons.link_rounded,
                options: linkablePersons
                    .map((p) {
                      final phoneHint = state.canSeeContactOf(p.id)
                          ? state.maskPhone(p.phone)
                          : '';
                      return HubSelectOption<String>(
                        value: p.id,
                        label: p.fullName,
                        subtitle: [
                          state.relativeRelationFor(p.id, fallback: pageCtx.l10n.commonRelative),
                          if (phoneHint.isNotEmpty) phoneHint,
                          p.lifecycleStatus.label,
                        ].join(' • '),
                      );
                    })
                    .toList(),
                onChanged: (v) => setFormState(() {
                  linkedPersonId = v;
                  final picked = state.personForId(v);
                  if (picked != null) {
                    nameCtrl.text = picked.fullName;
                    if (picked.phone.isNotEmpty &&
                        state.canSeeContactOf(picked.id)) {
                      phoneCtrl.text = picked.phone;
                    }
                    if (picked.province.isNotEmpty) province = picked.province;
                    if (picked.birthDate != null) {
                      birthDateCtrl.text = picked.birthDate!;
                    }
                    if (space == AppSpace.family && picked.avatarPath != null) {
                      avatarPath = picked.avatarPath;
                    }
                  }
                }),
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.md),
        ],
        HubFormSection(
          title: pageCtx.l10n.settingsMemberInfoTitle(space.labelIn(pageCtx.l10n)),
          children: [
            if (canEditAvatar) ...[
              Row(
                children: [
                  EditableAvatar(
                    name: nameCtrl.text.trim().isNotEmpty
                        ? nameCtrl.text.trim()
                        : 'TV',
                    avatarPath: avatarPath,
                    size: 52,
                    startColor: accessLevel.color,
                    endColor: accessLevel.color.withValues(alpha: 0.78),
                    onTap: () async {
                      final choice = await pickAvatarSource(
                        pageCtx,
                        hasAvatar: avatarPath != null,
                      );
                      if (choice == null || !pageCtx.mounted) return;
                      if (choice == AvatarSourceChoice.remove) {
                        setFormState(() => avatarPath = null);
                        return;
                      }
                      final isClan = space == AppSpace.clan;
                      final targetId = existing?.effectivePersonId ??
                          linkedPersonId ??
                          newMemberId;
                      final ref = await MediaPickHelper.pickAndStageImage(
                        pageCtx,
                        state: state,
                        source: choice == AvatarSourceChoice.camera
                            ? ImageSource.camera
                            : ImageSource.gallery,
                        spaceScope: isClan ? 'clan' : 'family',
                        spaceId: isClan ? state.cloudClanId : state.cloudFamilyId,
                        category: isClan ? 'genealogy' : 'avatars',
                        recordId: targetId,
                        fieldName: isClan ? 'portraitPath' : 'avatarPath',
                        maxLongEdge: MediaCompressService.avatarMaxLongEdge,
                      );
                      if (ref != null) setFormState(() => avatarPath = ref);
                    },
                  ),
                  const SizedBox(width: HubSpacing.sm),
                  Expanded(
                    child: Text(
                      pageCtx.l10n.settingsPhotoHint,
                      style: HubText.caption(pageCtx),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: HubSpacing.sm),
            ],
            TextField(
              controller: nameCtrl,
              onChanged: (_) => setFormState(() {}),
              decoration: InputDecoration(labelText: pageCtx.l10n.genealogyFullName),
            ),
            if (possibleDups.isNotEmpty) ...[
              const SizedBox(height: HubSpacing.xs),
              Container(
                padding: const EdgeInsets.all(HubSpacing.sm),
                decoration: BoxDecoration(
                  color: AppTheme.tintAmber(pageCtx),
                  borderRadius: HubRadius.smAll,
                  border: Border.all(
                    color: AppTheme.primaryAmber.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: AppTheme.onTintAmber(pageCtx),
                    ),
                    const SizedBox(width: HubSpacing.xs),
                    Expanded(
                      child: Text(
                        pageCtx.l10n.settingsPossibleDuplicate(possibleDups.first.fullName),
                        style: TextStyle(
                          fontSize: HubFontSize.caption,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.onTintAmber(pageCtx),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        final dup = possibleDups.first;
                        setFormState(() {
                          linkedPersonId = dup.id;
                          nameCtrl.text = dup.fullName;
                          if (dup.phone.isNotEmpty &&
                              state.canSeeContactOf(dup.id)) {
                            phoneCtrl.text = dup.phone;
                          }
                        });
                      },
                      child: Text(pageCtx.l10n.settingsLink),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: HubSpacing.sm),
            HubRelationPicker(
              space: space,
              initialValue: relation,
              onChanged: (v) => relation = v,
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: noteCtrl,
              decoration: InputDecoration(
                labelText: pageCtx.l10n.settingsHomeNameOptional,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            Row(
              children: [
                if (canSeeExistingPhone) ...[
                  Expanded(
                    child: TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      onChanged: (_) => setFormState(() {}),
                      decoration: InputDecoration(
                          labelText: pageCtx.l10n.settingsPhoneOptional),
                    ),
                  ),
                  const SizedBox(width: HubSpacing.sm),
                ],
                Expanded(
                  child: HubDatePickerField(
                    label: pageCtx.l10n.genealogyBirthday,
                    value: birthDateCtrl.text,
                    dayMonthOnly: true,
                    allowClear: true,
                    onChanged: (v) =>
                        setFormState(() => birthDateCtrl.text = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.sm),
            HubProvincePicker(
              value: province,
              label: pageCtx.l10n.settingsProvinceLiving,
              onChanged: (v) => setFormState(() => province = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: pageCtx.l10n.settingsAccessAndRole,
          children: [
            HubSelectField<SpaceAccessLevel>(
              label: pageCtx.l10n.settingsAccessInSpace,
              sheetTitle: pageCtx.l10n.settingsPickAccessLevel(space.labelIn(pageCtx.l10n)),
              value: accessLevel,
              enabled: canAssign,
              options: options
                  .map((lvl) => HubSelectOption<SpaceAccessLevel>(
                        value: lvl,
                        label: lvl.labelFor(space),
                        subtitle: lvl.descriptionFor(space),
                        icon: lvl.icon,
                        color: lvl.color,
                      ))
                  .toList(),
              onChanged: (v) {
                if (v == null) return;
                setFormState(() {
                  final prevShort = accessLevel.shortLabelFor(space);
                  accessLevel = v;
                  if (roleCtrl.text.trim().isEmpty ||
                      roleCtrl.text.trim() == prevShort) {
                    roleCtrl.text = v.shortLabelFor(space);
                  }
                });
              },
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: roleCtrl,
              decoration: InputDecoration(
                labelText: space == AppSpace.clan ? pageCtx.l10n.settingsRoleName : pageCtx.l10n.settingsResponsibility,
              ),
            ),
            if (isCloudClanMember) ...[
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: branchCtrl,
                enabled: canAssign,
                decoration: InputDecoration(
                  labelText: pageCtx.l10n.settingsBranchInCharge,
                ),
              ),
              if (state.genealogy.members.isNotEmpty) ...[
                const SizedBox(height: HubSpacing.sm),
                HubSelectField<String>(
                  label: pageCtx.l10n.settingsPersonOnTree,
                  sheetTitle: pageCtx.l10n.settingsWhoOnTree,
                  placeholder: pageCtx.l10n.settingsNotLinked,
                  helperText: canAssign
                      ? pageCtx.l10n.settingsOldProfileRemoved
                      : null,
                  value: state.genealogy.findMember(treePersonId) == null
                      ? null
                      : treePersonId,
                  enabled: canAssign,
                  enableSearch: true,
                  searchHint: pageCtx.l10n.genealogySearchNameOrGeneration,
                  options: [
                    for (final m in state.genealogy.members)
                      if (m.isAlive &&
                          (m.id == treePersonId ||
                              clanAccountForPerson(state, m.id) == null))
                        HubSelectOption<String>(
                          value: m.id,
                          label: m.name,
                          subtitle: '${pageCtx.l10n.commonGeneration(m.generation)}'
                              '${m.branch.isNotEmpty ? ' • ${m.branch}' : ''}',
                          group: pageCtx.l10n.commonGeneration(m.generation),
                          icon: Icons.account_tree_rounded,
                        ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setFormState(() => treePersonId = v);
                  },
                ),
              ],
            ],
            if (space == AppSpace.clan) ...[
              const SizedBox(height: HubSpacing.md),
              HubMultiChips<ClanDuty>(
                label: pageCtx.l10n.settingsDuties,
                values: duties,
                options: [
                  for (final d in ClanDuty.values)
                    HubSelectOption(value: d, label: d.label, icon: d.icon),
                ],
                onChanged: canAssign ? (v) => setFormState(() => duties = v) : null,
              ),
              const SizedBox(height: HubSpacing.xs),
              for (final d in ClanDuty.values.where(duties.contains))
                Padding(
                  padding: const EdgeInsets.only(bottom: HubSpacing.xxs),
                  child: Text(
                    '${d.labelIn(context.l10n)}: ${d.rightsIn(context.l10n)}',
                    style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
                  ),
                ),
              if (duties.isEmpty)
                Text(
                  pageCtx.l10n.settingsNoDuties,
                  style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
                ),
              const SizedBox(height: HubSpacing.sm),
              HubChoiceChips<String>(
                label: pageCtx.l10n.genealogyTraditionalTitle,
                value: clanTitle,
                options: [
                  HubSelectOption(value: '', label: pageCtx.l10n.commonNone),
                  for (final t in clanTraditionalTitles)
                    HubSelectOption(value: t, label: clanTraditionalTitleLabel(t, pageCtx.l10n)),
                ],
                onChanged:
                    canAssign ? (v) => setFormState(() => clanTitle = v) : null,
              ),
            ],
            if (!canAssign) ...[
              const SizedBox(height: HubSpacing.sm),
              Text(
                pageCtx.l10n.settingsOnlyAdminChangesAccess,
                style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
              ),
            ],
            if (existing != null &&
                state.canManageMembers(space) &&
                existing.accessLevel == SpaceAccessLevel.admin &&
                !state.canRemoveSpaceMember(space, existing.id)) ...[
              const SizedBox(height: HubSpacing.sm),
              Text(
                pageCtx.l10n.settingsSoleAdmin,
                style: TextStyle(
                  fontSize: HubFontSize.caption,
                  color: AppTheme.primaryAmberDark,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ];
    },
  );
}
