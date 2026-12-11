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
import '../../../core/platform/platform_capabilities.dart';
import '../../dev/presentation/design_gallery_screen.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../genealogy/data/genealogy_state.dart' show clanTraditionalTitles;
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
    if (!_spaceInitialized) {
      _spaceInitialized = true;
      if (widget.initialSpace == null) {
        _editingSpace = FamilyHubScope.of(context).activeSpace;
      }
    }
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
          'Hệ điều hành đang tắt thông báo của Gia Ký. Mở Cài đặt để bật lại.',
          icon: Icons.notifications_off_rounded,
          actionLabel: isAndroidNative || SosService.debugTrackOpenSettings
              ? 'Mở cài đặt'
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
            _tierTab(0, 'Ứng dụng', Icons.tune_rounded),
            _tierTab(1, 'Cá nhân', Icons.person_outline_rounded),
            _tierTab(2, 'Không gian', Icons.workspaces_rounded),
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
          title: const Text('Cài đặt'),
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
            _wideNavItem(0, 'Ứng dụng', Icons.tune_rounded, dark),
            const SizedBox(height: HubSpacing.xxs),
            _wideNavItem(1, 'Cá nhân', Icons.person_outline_rounded, dark),
            const SizedBox(height: HubSpacing.xxs),
            _wideNavItem(2, 'Không gian', Icons.workspaces_rounded, dark),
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
                      'Không gian ${sp.shortLabel}',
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
    final urlCtrl = TextEditingController(text: state.backendUrl);

    return ListView(
      padding: hubPagePadding(context, top: 8, bottom: 32),
      children: [
        const SectionHeader(title: 'Hiển thị & Trợ năng'),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Giao diện màn hình',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: HubFontSize.small,
                  color: AppTheme.ink(context),
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              HubSegmentedBar<AppThemePreference>(
                items: const [
                  (value: AppThemePreference.light, label: 'Sáng', icon: Icons.light_mode_rounded),
                  (value: AppThemePreference.dark, label: 'Tối', icon: Icons.dark_mode_rounded),
                  (value: AppThemePreference.system, label: 'Tự động', icon: Icons.brightness_auto_rounded),
                ],
                value: cfg.themePreference,
                onChanged: (v) => state.updateAppSettings(
                  cfg.copyWith(themePreference: v),
                ),
              ),
              const SizedBox(height: HubSpacing.md),
              Text(
                'Cỡ chữ hiển thị',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: HubFontSize.small,
                  color: AppTheme.ink(context),
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
              HubSegmentedBar<double>(
                items: const [
                  (value: 0.92, label: 'Gọn', icon: null),
                  (value: 1.0, label: 'Vừa', icon: null),
                  (value: 1.12, label: 'Lớn', icon: null),
                ],
                value: cfg.textScale,
                onChanged: (v) =>
                    state.updateAppSettings(cfg.copyWith(textScale: v)),
              ),
              const Divider(height: 24),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Giao diện tự động theo mùa lễ',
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
                label: 'Chủ đề lễ hội',
                sheetTitle: 'Chọn giao diện mùa lễ hội',
                value: cfg.seasonalThemeOverride,
                options: [
                  const HubSelectOption<String>(
                    value: 'auto',
                    label: 'Tự động theo lịch hôm nay',
                    icon: Icons.auto_awesome_rounded,
                    color: AppTheme.primaryEmerald,
                  ),
                  for (final s in SeasonalThemeResolver.allThemes)
                    HubSelectOption<String>(
                      value: s.id.name,
                      label: s.label,
                      subtitle: s.greeting.isEmpty ? null : s.greeting,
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
                title: const Text(
                  'Chế độ Người cao tuổi',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: Text(
                  PlatformCapabilities.canCallPhoneDirect
                      ? 'Chữ lớn, nút gọi nhanh và SOS'
                      : 'Chữ lớn, Thẻ khẩn cấp và liên hệ',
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
                title: const Text(
                  'Luôn mở chế độ Người cao tuổi',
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
                label: 'Không gian khi mở ứng dụng',
                sheetTitle: 'Mở ứng dụng ở',
                placeholder: 'Nhớ lần cuối',
                value: cfg.defaultStartupSpace,
                allowClear: true,
                clearLabel: 'Nhớ lần cuối',
                options: const [
                  HubSelectOption(
                    value: AppSpace.personal,
                    label: 'Cá nhân',
                    icon: Icons.person_rounded,
                    color: AppTheme.accentIndigo,
                  ),
                  HubSelectOption(
                    value: AppSpace.family,
                    label: 'Gia đình',
                    icon: Icons.home_rounded,
                    color: AppTheme.primaryEmerald,
                  ),
                  HubSelectOption(
                    value: AppSpace.clan,
                    label: 'Dòng họ',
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
        const SectionHeader(title: 'Thông báo & nhắc'),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md, vertical: HubSpacing.xs),
          child: Column(
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: _singleLineNotifText(
                  'Cảnh báo khẩn cấp (SOS)',
                  const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: _singleLineNotifText(
                  'Luôn bật, không thể tắt',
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
                    'Nhắc uống thuốc đúng giờ',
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
                  'Nhắc ngày giỗ & ngày lễ Âm lịch',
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
                  'Nhắc hạn hóa đơn, trả góp & đăng kiểm xe',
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
                  'Nhắc hỏi thăm người thân',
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
                  'Tin nhắn gia đình và dòng họ',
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
                  'Nhắc việc nhà và giao việc',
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
                  'Lời mời và sự kiện',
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
                  'Thành viên mới vào nhà hoặc họ',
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
                  'Hiện nội dung tin nhắn riêng ở màn hình khoá',
                  const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: _singleLineNotifText(
                  'Tắt để chỉ hiện tên người gửi khi máy khoá',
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
                  'Giờ yên lặng ban đêm',
                  const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: _singleLineNotifText(
                  '${cfg.quietStart} – ${cfg.quietEnd} · SOS vẫn báo',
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
                    'Gom các nhắc thành một bản tin',
                    const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                  ),
                  subtitle: _singleLineNotifText(
                    'Gửi một lần lúc ${cfg.dailyDigestTime}',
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
                    label: 'Khung giờ nhận bản tin sáng',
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
                    label: hubButtonLabel('Gửi thử thông báo'),
                    onPressed: () async {
                      final delivered = await state.sendTestNotification();
                      if (!context.mounted) return;
                      showHubSnackBar(
                        context,
                        delivered
                            ? 'Đã gửi thông báo thử.'
                            : 'Đang trong giờ yên tĩnh, sẽ gửi vào sáng mai.',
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
        const SectionHeader(title: 'Bảo mật và riêng tư'),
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
                title: const Text('Dùng vị trí',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                subtitle: const Text(
                  'Thời tiết nơi đang ở, khoảng cách tới người thân',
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
                      'Quyền vị trí đang bị chặn. Mở Cài đặt để bật.',
                      icon: Icons.location_off_rounded,
                      actionLabel:
                          isAndroidNative || SosService.debugTrackOpenSettings
                              ? 'Mở cài đặt'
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
                      'Hãy bật dịch vụ vị trí (GPS) trên máy để dùng vị trí.',
                      icon: Icons.location_off_rounded,
                    );
                  }
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hiện nút ẩn số tiền',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                subtitle: const Text(
                  'Nút con mắt trên cùng, che số tiền và số điện thoại',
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
                  title: const Text('Mở khoá bằng vân tay, khuôn mặt',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                  value: cfg.biometricVaultEnabled,
                  activeTrackColor: AppTheme.primaryEmerald,
                  onChanged: (v) => state.updateAppSettings(
                      cfg.copyWith(biometricVaultEnabled: v)),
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
                      ? 'Đổi mã PIN'
                      : 'Đặt mã PIN',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: Text(
                  PlatformCapabilities.canAccessVault
                      ? (cfg.vaultPinInitialized
                          ? 'Để mở Két giấy tờ và ghi chú riêng tư'
                          : 'Chưa đặt mã PIN riêng cho Két giấy tờ')
                      : (cfg.vaultPinInitialized
                          ? 'Để mở ghi chú riêng tư'
                          : 'Chưa đặt mã PIN riêng cho ghi chú riêng tư'),
                  style: const TextStyle(fontSize: HubFontSize.caption),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _showChangePinDialog(context, state),
              ),
              const SizedBox(height: HubSpacing.xs),
              HubChoiceChips<int>(
                label: 'Tự khoá sau',
                value: cfg.autoLockMinutes,
                options: const [
                  HubSelectOption(value: 0, label: 'Ngay lập tức'),
                  HubSelectOption(value: 1, label: '1 phút'),
                  HubSelectOption(value: 5, label: '5 phút'),
                ],
                onChanged: (v) =>
                    state.updateAppSettings(cfg.copyWith(autoLockMinutes: v)),
              ),
              const SizedBox(height: HubSpacing.xs),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.md),
        const SectionHeader(title: 'Dữ liệu & Sao lưu'),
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
                        const Text(
                          'Dữ liệu lưu trên máy này',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                        ),
                        const SizedBox(height: HubSpacing.xxs),
                        Text(
                          PlatformCapabilities.canAccessVault
                              ? '${state.expenses.length} giao dịch • ${state.vaultDocs.length} giấy tờ • ${state.genealogy.members.length} hồ sơ gia phả • ${state.sharedNotes.length} ghi chú'
                              : '${state.expenses.length} giao dịch • ${state.genealogy.members.length} hồ sơ gia phả • ${state.sharedNotes.length} ghi chú',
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
                      label: hubButtonLabel('Xuất sao lưu'),
                      onPressed: () => _exportBackup(context, state),
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.restore_rounded, size: 18),
                      label: hubButtonLabel('Khôi phục'),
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
            title: const Text(
              'Thông tin ứng dụng',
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
                      controller: urlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Địa chỉ lưu trữ chung (tuỳ chọn)',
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
                        label: const Text('Kiểm tra kết nối'),
                        onPressed: _checkingServer
                            ? null
                            : () async {
                                state.setBackendUrl(urlCtrl.text);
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
                                        'Kết nối được (${res['status'] ?? 'OK'})';
                                  });
                                } catch (_) {
                                  if (!mounted) return;
                                  setState(() {
                                    _serverStatus =
                                        'Chưa kết nối được.';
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
                        title: const Text('Bộ sưu tập giao diện'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(
                          HubPageRoute<void>(
                            builder: (_) => const DesignGalleryScreen(),
                          ),
                        ),
                      ),
                    const Divider(height: 22),
                    Text(
                      'Gia Ký 1.0 · Âm lịch theo cách tính của Hồ Ngọc Đức',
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
    // Đã vào họ trên mạng thì "mình" là người máy chủ gắn cho tài khoản.
    final myTreeId = state.isClanCloudBound
        ? state.myClanPersonId
        : profile.linkedGenealogyMemberId;
    final linkedExists = members.any((m) => m.id == myTreeId);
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
                        if (profile.birthDate.trim().isNotEmpty) 'Sinh ${profile.birthDate.trim()}',
                        if (profile.bloodType.trim().isNotEmpty) 'Nhóm máu ${profile.bloodType.trim()}',
                      ].join(' • ');
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (line1.isNotEmpty)
                            Text(line1,
                                style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(context))),
                          const SizedBox(height: HubSpacing.xxs),
                          Text(
                            line2.isNotEmpty ? line2 : 'Bấm bút để thêm ngày sinh, số điện thoại',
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
                tooltip: 'Sửa hồ sơ',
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
                        'Tài khoản',
                        style: TextStyle(
                          fontSize: HubFontSize.body,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.xxs),
                      Text(
                        'Chỉ trên máy này',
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
        const SectionHeader(title: 'Gia phả'),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (members.isEmpty)
                Text(
                  'Chưa có thành viên trên cây gia phả.',
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    color: AppTheme.muted(context),
                  ),
                )
              else
                HubSelectField<String>(
                  label: 'Tôi trên cây gia phả',
                  sheetTitle: 'Chọn bạn trên gia phả',
                  value: linkedExists ? myTreeId : null,
                  enableSearch: true,
                  searchHint: 'Tìm tên hoặc đời...',
                  options: members
                      .map((m) => HubSelectOption<String>(
                            value: m.id,
                            label: m.name,
                            subtitle:
                                '${m.relation} • Đời ${m.generation} • ${m.branch}',
                            group: 'Đời ${m.generation}',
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
                  'Đang chờ quản trị duyệt: ${pendingSelfClaim.targetPersonName}',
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
        const SectionHeader(title: 'Quyền riêng tư'),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md, vertical: HubSpacing.xs),
          child: Column(
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Ghi nhanh chi tiêu vào Quỹ Gia Đình',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: const Text(
                  'Tắt thì lưu vào sổ cá nhân',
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
                title: const Text(
                  'Cho phép thành viên Dòng họ xem SĐT',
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
                title: const Text(
                  'Hiển thị năm sinh trong Sách Gia Phả',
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
        const SectionHeader(title: 'Liên hệ khẩn cấp & Uỷ quyền'),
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
                      ? 'Chưa có người nhận · sẽ gọi 115'
                      : '${state.sosContacts.map((c) => c.name.split(' (').first).join(', ')} · gọi ${state.sosFirstCall.name.split(' (').first} trước',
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
                  title: const Text(
                    'Người thân được uỷ quyền mở Két giấy tờ',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                  ),
                  subtitle: Text(
                    profile.breakGlassDelegateName.trim().isEmpty
                        ? 'Chưa chọn · chờ ${profile.breakGlassWaitHours} giờ'
                        : '${profile.breakGlassDelegateName} · chờ ${profile.breakGlassWaitHours} giờ',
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
        const SectionHeader(title: 'Xem như thành viên'),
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
                              ? 'Gia đình: ${state.currentAccessLevel(AppSpace.family).shortLabelFor(AppSpace.family)} • Dòng họ: ${state.currentAccessLevel(AppSpace.clan).shortLabelFor(AppSpace.clan)}'
                              : 'Tài khoản chính',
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
                      child: const Text('Mặc định'),
                    ),
                ],
              ),
              const SizedBox(height: HubSpacing.sm),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text('${profile.fullName} (Chính)'),
                    selected: !state.isPreviewingOtherMember,
                    onSelected: (_) => state.setActingMember(null),
                  ),
                  for (final m in [
                    ...state.spaceSettings(AppSpace.family).members,
                    ...state.spaceSettings(AppSpace.clan).members,
                  ].where((m) =>
                      m.name.toLowerCase() != profile.fullName.toLowerCase()))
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
                    'Chỉ quản trị được đổi cài đặt ${_editingSpace.shortLabel}.',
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
        const SectionHeader(title: 'Thông tin không gian'),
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
                    IconButton.filledTonal(tooltip: 'Sửa', 
                      icon: const Icon(Icons.edit_rounded, size: 18),
                      onPressed: () =>
                          _showEditSpaceInfoDialog(context, state, cfg),
                    ),
                ],
              ),
              const SizedBox(height: HubSpacing.sm),
              Text(
                'Màu nhận diện không gian',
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
                ? 'Thành viên trong Gia đình (${cfg.members.length})'
                : 'Phân cấp Quản trị Dòng họ (${cfg.members.length})',
            actionLabel: canManageMembers ? '+ Thêm' : null,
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
                  label: hubButtonLabel('Mời / QR'),
                  onPressed: () => showCreateInviteSheet(
                    context,
                    state,
                    space: _editingSpace,
                  ),
                ),
                if (_editingSpace == AppSpace.family)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.elderly_rounded, size: 17),
                    label: hubButtonLabel('Ghép máy Ông/Bà'),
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
                        ? 'Duyệt & Gộp hồ sơ'
                        : 'Duyệt & Gộp (${state.reviewableClaimRequests.length})',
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
                      'Chưa có ai. Bấm "Thêm" để mời người thân.',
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
                                state.traditionalTitleOf(m.effectivePersonId),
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
                                      tooltip: 'Mời $memberName nhận hồ sơ',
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
          ],
        ],

        // 2. Per-Space Module toggles (no technical CORE/OPTIONAL tags!)
        SectionHeader(
          title: 'Tính năng trên Sổ tay (${_editingSpace.shortLabel})',
        ),
        const SizedBox(height: HubSpacing.xxs),
        Text(
          PlatformCapabilities.canAccessVault
              ? 'Thu chi và Két giấy tờ luôn bật.'
              : 'Thu chi luôn bật. ${PlatformCapabilities.vaultWebOnlyMessage}.',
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
              ? 'Thiết lập Dòng họ & Sách Gia Phả'
              : 'Thiết lập Tài chính & nhắc',
        ),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: _editingSpace == AppSpace.clan
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _kvRow('Chi / Cành', cfg.clanBranch),
                    _kvRow('Trưởng họ', state.clanHeadDisplayName),
                    _kvRow('Quê quán / Nhà thờ', cfg.clanHometown),
                    _kvRow('Nhắc trước ngày giỗ',
                        '${cfg.anniversaryRemindDaysBefore} ngày'),
                    const SizedBox(height: HubSpacing.sm),
                    // DEC-005: which side this clan is, and which giỗ to remind.
                    HubChoiceChips<String>(
                      label: 'Với bạn, dòng họ này là',
                      value: cfg.clanSide,
                      options: [
                        for (final e in clanSideLabels.entries)
                          HubSelectOption(value: e.key, label: e.value),
                      ],
                      onChanged: (v) =>
                          state.updateSpaceSettings(cfg.copyWith(clanSide: v)),
                    ),
                    const SizedBox(height: HubSpacing.sm),
                    HubSelectField<int>(
                      label: 'Nhắc giỗ của',
                      sheetTitle: 'Nhắc giỗ của ai',
                      value: cfg.anniversaryScope,
                      options: [
                        for (final e in anniversaryScopeLabels.entries)
                          HubSelectOption(value: e.key, label: e.value),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        state.updateSpaceSettings(
                            cfg.copyWith(anniversaryScope: v));
                      },
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Ẩn vợ/chồng đã ly hôn trên cây',
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: HubFontSize.small),
                      ),
                      value: cfg.hideFormerSpouses,
                      activeTrackColor: cfg.accentColor,
                      onChanged: (v) => state.updateSpaceSettings(
                          cfg.copyWith(hideFormerSpouses: v)),
                    ),
                    const RecentMergesSection(),
                    const SizedBox(height: HubSpacing.xs),
                    Text(
                      'Lời tựa Sách gia phả:',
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
                      title: const Text(
                        'Yêu cầu quản trị duyệt khi thêm thành viên',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                      ),
                      value: cfg.requireApprovalForGenealogy,
                      activeTrackColor: cfg.accentColor,
                      onChanged: (v) => state.updateSpaceSettings(
                        cfg.copyWith(requireApprovalForGenealogy: v),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xs),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.edit_note_rounded, size: 18),
                        label: const Text('Sửa thông tin dòng họ'),
                        onPressed: () =>
                            _showEditSpaceInfoDialog(context, state, cfg),
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    _kvRow(
                      'Hạn mức ngân sách tháng',
                      cfg.monthlyBudget <= 0
                          ? 'Chưa đặt'
                          : '${(cfg.monthlyBudget / 1000000).toStringAsFixed(1)} triệu đ',
                      singleLineValue: true,
                    ),
                    _kvRow(
                      'Ngày chốt sổ hàng tháng',
                      'Ngày ${cfg.billingCutoffDay}',
                      singleLineValue: true,
                    ),
                    if (_editingSpace == AppSpace.family)
                      _kvRow(
                        'Chu kỳ nhắc hỏi thăm người thân',
                        'Mỗi ${cfg.careCycleDays} ngày',
                        singleLineValue: true,
                      ),
                    const SizedBox(height: HubSpacing.xs),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.tune_rounded, size: 18),
                        label: hubButtonLabel('Sửa ngân sách và lịch nhắc'),
                        onPressed: () =>
                            _showEditSpaceFinanceDialog(context, state, cfg),
                      ),
                    ),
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
      title: needsInitial ? 'Đặt mã PIN' : 'Đổi mã PIN',
      saveLabel: 'Lưu PIN',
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
          setFormState(() => err = 'Mã PIN hiện tại không đúng.');
          final nowLocked = appPinLockMessage(pageCtx, state);
          if (nowLocked != null) setFormState(() => err = nowLocked);
          return false;
        }
        final np = newCtrl.text.trim();
        if (np.length < 4 || np.length > 6 || !RegExp(r'^\d+$').hasMatch(np)) {
          setFormState(() => err = 'Mã PIN mới cần gồm 4 đến 6 chữ số.');
          return false;
        }
        if (np != confirmCtrl.text.trim()) {
          setFormState(() => err = 'Nhập lại mã PIN mới chưa khớp.');
          return false;
        }
        state.updateAppPin(np);
        showHubSnackBar(context, 'Đã lưu mã PIN.');
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Đặt mã PIN riêng',
          children: [
            Text(
              'Khác mã mở khoá điện thoại.',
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
                decoration: const InputDecoration(
                  labelText: 'Mã PIN hiện tại',
                  prefixIcon: Icon(Icons.lock_outline_rounded),
                ),
              ),
              if (PlatformCapabilities.canUseBiometrics) ...[
                const SizedBox(height: HubSpacing.xs),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    icon: const Icon(Icons.fingerprint_rounded, size: 17),
                    label: const Text('Quên PIN? Dùng vân tay hoặc khuôn mặt'),
                    onPressed: () async {
                      final hasBio =
                          await state.cryptoService.hasEnrolledBiometrics();
                      if (!hasBio) {
                        setFormState(() => err =
                            'Máy chưa cài vân tay hoặc khuôn mặt.');
                        return;
                      }
                      final res =
                          await state.cryptoService.authenticateBiometric();
                      if (res.authenticated) {
                        setFormState(() {
                          bypassOldViaBio = true;
                          err = null;
                        });
                      } else {
                        setFormState(
                            () => err = 'Vân tay hoặc khuôn mặt chưa khớp.');
                      }
                    },
                  ),
                ),
              ],
            ] else if (!needsInitial) ...[
              StatusPill(
                label: 'Đã nhận vân tay hoặc khuôn mặt. Nhập mã PIN mới bên dưới.',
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
              decoration: const InputDecoration(
                labelText: 'Mã PIN mới (4–6 chữ số)',
                prefixIcon: Icon(Icons.pin_outlined),
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: confirmCtrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Nhập lại PIN mới',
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
    final jsonStr = state.exportBackupJson();
    await Clipboard.setData(ClipboardData(text: jsonStr));
    try {
      await NativeActionsService.shareBackupJsonFile(jsonStr);
    } catch (_) {
      // Fallback already copied to clipboard
    }
    if (!context.mounted) return;
    showHubSnackBar(context, 'Đã tạo bản sao lưu và sao chép.');
  }

  void _showImportBackupDialog(BuildContext context, FamilyHubState state) {
    if (_blockSampleWhileCloud(context, state,
        message: 'Đăng xuất trước khi khôi phục bản sao lưu.')) {
      return;
    }
    final ctrl = TextEditingController();
    openFullScreenForm(
      context: context,
      title: 'Khôi phục dữ liệu',
      saveLabel: 'Khôi phục',
      accentColor: AppTheme.primaryEmerald,
      extraBottomActions: (pageCtx, setFormState) => [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
          ),
          icon: const Icon(Icons.content_paste_rounded, size: 18),
          label: const Text('Dán từ bộ nhớ tạm'),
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
          showHubSnackBar(pageCtx, 'Dán nội dung bản sao lưu vào ô bên dưới.');
          return false;
        }
        final go = await showHubDialog(
          context: pageCtx,
          title: 'Thay toàn bộ dữ liệu?',
          message: 'Dữ liệu đang có trên máy sẽ được thay bằng bản sao lưu này.',
          confirmLabel: 'Khôi phục',
        );
        if (!go) return false;
        final snap = state.takeUndoSnapshot();
        final ok = state.importBackupJson(ctrl.text);
        if (!ok) {
          if (pageCtx.mounted) {
            showHubSnackBar(pageCtx,
                'Không đọc được bản sao lưu này. Dữ liệu trên máy vẫn giữ nguyên.');
          }
          return false;
        }
        final after = state.takeUndoSnapshot();
        if (context.mounted) {
          showHubSnackBar(context, 'Đã khôi phục dữ liệu.',
              onUndo: () => state.restoreUndoSnapshot(snap, after: after));
        }
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Nội dung bản sao lưu',
          children: [
            Text(
              'Dán bản sao lưu đã tạo trước đó.',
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
      {String message = 'Đăng xuất trước khi dùng dữ liệu mẫu.'}) {
    if (!state.isAnyCloudBound) return false;
    showHubSnackBar(
      context,
      message,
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
          showHubSnackBar(pageCtx, 'Chưa tải được ảnh Google. Thử lại sau.');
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
      showHubSnackBar(pageCtx, 'Chưa lưu được ảnh. Thử lại sau.');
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
      title: 'Hồ sơ cá nhân',
      saveLabel: 'Lưu hồ sơ',
      accentColor: AppTheme.primaryEmerald,
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Nhập họ và tên.');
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
          title: 'Ảnh đại diện',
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
                        ? 'Bấm vào ảnh để chụp, chọn ảnh khác hoặc xoá.'
                        : 'Chỉ xem ảnh đại diện trên tài khoản này.',
                    style: HubText.caption(pageCtx),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Thông tin cơ bản',
          children: [
            TextField(
              controller: nameCtrl,
              onChanged: (_) => setFormState(() {}),
              decoration: const InputDecoration(labelText: 'Họ và tên'),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: nickCtrl,
              decoration: const InputDecoration(labelText: 'Tên gọi trong nhà'),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubChoiceChips<PersonGender>(
              label: 'Giới tính',
              value: gender,
              options: const [
                HubSelectOption(value: PersonGender.male, label: 'Nam'),
                HubSelectOption(value: PersonGender.female, label: 'Nữ'),
              ],
              onChanged: (v) => setFormState(() => gender = v),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubDatePickerField(
              label: 'Ngày sinh',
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
          title: 'Liên hệ',
          children: [
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại'),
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
              label: 'Tỉnh, thành phố',
              value: province,
              onChanged: (v) => setFormState(() => province = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Thông tin y tế cá nhân',
          children: [
            TextField(
              controller: bloodCtrl,
              decoration: const InputDecoration(labelText: 'Nhóm máu'),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: medCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Lưu ý y tế / tiền sử dị ứng',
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
          ? 'Khẩn cấp & Uỷ quyền Két'
          : 'Thông tin khẩn cấp',
      saveLabel: 'Lưu',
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
          emergencyContactName:
              contacts.isNotEmpty ? contacts.first.name : p.emergencyContactName,
          emergencyContactPhone: contacts.isNotEmpty
              ? contacts.first.phone
              : p.emergencyContactPhone,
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
                    tooltip: 'Lên trước',
                    onPressed: i == 0
                        ? null
                        : () => setFormState(() {
                              final x = sosList.removeAt(i);
                              sosList.insert(i - 1, x);
                            }),
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                  IconButton(
                    tooltip: 'Bỏ',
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
                label: sosList.isEmpty ? 'Người nhận SOS' : 'Thêm người',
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
              decoration: const InputDecoration(
                labelText: 'Địa chỉ nhà (đọc cho 115)',
                hintText: 'Số nhà, đường hoặc thôn, xã/phường, tỉnh/thành phố',
              ),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hiện nút SOS trên thanh trên cùng'),
              subtitle: const Text('Giữ nút khoảng 1 giây để mở màn Khẩn cấp. Chế độ Người cao tuổi luôn có nút SOS.'),
              value: cfg.showSosButton,
              onChanged: (v) => setFormState(() => cfg = cfg.copyWith(showSosButton: v)),
            ),
            const SizedBox(height: HubSpacing.sm),
            OutlinedButton.icon(
              icon: const Icon(Icons.play_circle_outline_rounded),
              label: const Text('Thử màn Khẩn cấp (không gửi hay gọi ai)'),
              onPressed: () => SosScreen.open(pageCtx, isTest: true),
            ),
            const SizedBox(height: HubSpacing.xs),
            Text(
              'Nên bật thêm SOS của điện thoại: bấm nút nguồn 5 lần (Cài đặt điện thoại > An toàn và khẩn cấp).',
              style: TextStyle(
                fontSize: HubFontSize.caption,
                color: AppTheme.muted(pageCtx),
              ),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Thẻ khẩn cấp',
          children: [
            Text(
              'Hiện trên màn SOS để người giúp và 115 biết cần lưu ý gì, báo cho ai.',
              style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(pageCtx)),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: bloodCtrl,
              decoration: const InputDecoration(labelText: 'Nhóm máu'),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: medicalCtrl,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Bệnh nền, dị ứng thuốc'),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hiện nhóm máu, bệnh, dị ứng'),
              value: cfg.cardShowMedical,
              onChanged: (v) => setFormState(() => cfg = cfg.copyWith(cardShowMedical: v)),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hiện thuốc đang dùng'),
              value: cfg.cardShowMedicines,
              onChanged: (v) => setFormState(() => cfg = cfg.copyWith(cardShowMedicines: v)),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hiện địa chỉ nhà'),
              value: cfg.cardShowAddress,
              onChanged: (v) => setFormState(() => cfg = cfg.copyWith(cardShowAddress: v)),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.medical_information_outlined),
              label: const Text('Xem thẻ khẩn cấp'),
              onPressed: () => openEmergencyCard(pageCtx),
            ),
          ],
        ),
        if (canManageBreakGlass) ...[
          const SizedBox(height: HubSpacing.md),
          HubFormSection(
            title: 'Uỷ quyền mở Két giấy tờ khi khẩn cấp',
            children: [
              HubMemberPicker(
                state: state,
                space: AppSpace.family,
                label: 'Người thân được uỷ quyền',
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
                label: 'Chờ trước khi mở',
                value: waitHours,
                options: const [
                  HubSelectOption(value: 24, label: '24 giờ'),
                  HubSelectOption(value: 48, label: '48 giờ'),
                  HubSelectOption(value: 72, label: '72 giờ'),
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
    final nameCtrl = TextEditingController(text: cfg.name);
    final subCtrl = TextEditingController(text: cfg.subtitle);
    final branchCtrl = TextEditingController(text: cfg.clanBranch);
    final headCtrl = TextEditingController(text: cfg.clanHeadName);
    final homeCtrl = TextEditingController(text: cfg.clanHometown);
    final prefaceCtrl = TextEditingController(text: cfg.genealogyBookPreface);
    int remindDays = cfg.anniversaryRemindDaysBefore;

    openFullScreenForm(
      context: context,
      title: 'Thông tin ${cfg.space.shortLabel}',
      saveLabel: 'Lưu',
      accentColor: cfg.accentColor,
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Nhập tên không gian.');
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
          title: 'Tên & Giới thiệu không gian',
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Tên không gian'),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: subCtrl,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Mô tả ngắn',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        if (cfg.space == AppSpace.clan) ...[
          const SizedBox(height: HubSpacing.md),
          HubFormSection(
            title: 'Thông tin Dòng họ & Nhà thờ tổ',
            children: [
              TextField(
                controller: branchCtrl,
                decoration: const InputDecoration(labelText: 'Chi / cành'),
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: headCtrl,
                decoration: const InputDecoration(labelText: 'Trưởng họ'),
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: homeCtrl,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Quê quán / Địa chỉ Nhà thờ tổ',
                  hintText: 'Thôn/xóm, xã/phường, tỉnh/thành phố',
                ),
              ),
              const SizedBox(height: HubSpacing.sm),
              HubChoiceChips<int>(
                label: 'Nhắc trước ngày giỗ',
                value: remindDays,
                options: const [
                  HubSelectOption(value: 1, label: 'Trước 1 ngày'),
                  HubSelectOption(value: 3, label: 'Trước 3 ngày'),
                  HubSelectOption(value: 7, label: 'Trước 7 ngày'),
                ],
                onChanged: (v) => setFormState(() => remindDays = v),
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.md),
          HubFormSection(
            title: 'Lời tựa Sách Gia Phả',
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
    final budgetCtrl = TextEditingController(
      text: cfg.monthlyBudget <= 0
          ? ''
          : (cfg.monthlyBudget / 1000000).toStringAsFixed(1),
    );
    int cutoff = cfg.billingCutoffDay;
    int careDays = cfg.careCycleDays;

    openFullScreenForm(
      context: context,
      title: 'Ngân sách & Chu kỳ nhắc',
      saveLabel: 'Lưu',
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
          title: 'Hạn mức & Chốt sổ chi tiêu',
          children: [
            TextField(
              controller: budgetCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Hạn mức chi tiêu tháng (triệu đ)',
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubChoiceChips<int>(
              label: 'Ngày chốt sổ hàng tháng',
              value: cutoff,
              options: const [
                HubSelectOption(value: 1, label: 'Ngày 01'),
                HubSelectOption(value: 15, label: 'Ngày 15'),
                HubSelectOption(value: 25, label: 'Ngày 25'),
              ],
              onChanged: (v) => setFormState(() => cutoff = v),
            ),
          ],
        ),
        if (cfg.space == AppSpace.family) ...[
          const SizedBox(height: HubSpacing.md),
          HubFormSection(
            title: 'Nhịp cầu yêu thương',
            children: [
              HubChoiceChips<int>(
                label: 'Nhắc hỏi thăm người thân sau',
                value: careDays,
                options: const [
                  HubSelectOption(value: 3, label: '3 ngày'),
                  HubSelectOption(value: 5, label: '5 ngày'),
                  HubSelectOption(value: 7, label: '7 ngày'),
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
  final phoneCtrl = TextEditingController(
    text: (existing != null &&
            state.canSeeContactOf(existing.effectivePersonId) &&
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
  final newMemberId = existing?.id ?? 'mem_${hubNow().millisecondsSinceEpoch}';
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
    title: existing == null ? 'Thêm thành viên' : 'Sửa thành viên',
    saveLabel: 'Lưu',
    accentColor: state.spaceSettings(space).accentColor,
    deleteLabel: 'Xoá thành viên này',
    onDelete: !canRemove
        ? null
        : () => state.removeSpaceMember(space, existing.id),
    onSave: (pageCtx, setFormState) async {
      if (nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập họ và tên thành viên.');
        return false;
      }
      if (existing != null &&
          !state.canChangeMemberAccessLevel(
              space, existing.id, accessLevel)) {
        showHubSnackBar(pageCtx, 'Cần thêm một người quản trị trước khi hạ quyền người này.');
        return false;
      }
      final resolvedRelation =
          relation.trim().isEmpty ? 'Thành viên' : relation.trim();
      final resolvedRole = roleCtrl.text.trim().isEmpty
          ? accessLevel.shortLabelFor(space)
          : roleCtrl.text.trim();
      final bDate = birthDateCtrl.text.trim().isEmpty
          ? null
          : birthDateCtrl.text.trim();
      final nextName = nameCtrl.text.trim();
      final nextNote = noteCtrl.text.trim();
      final nextPhone = phoneCtrl.text.trim();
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
        state.addSpaceMember(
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
      } else if (!isCloudClanMember) {
        state.updateSpaceMember(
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
          state.updateSpaceMember(
            space,
            existing.copyWith(
              personId: linkedPersonId ?? existing.personId,
              name: nextName,
              relation: resolvedRelation,
              note: nextNote,
              role: levelChanged ? existing.role : resolvedRole,
              accessLevel: existing.accessLevel,
              duties: existing.duties,
              phone: nextPhone,
              province: province,
              birthDate: bDate,
              clearBirthDate: bDate == null,
              avatarPath: canEditAvatar ? avatarPath : existing.avatarPath,
              clearAvatar: canEditAvatar && avatarPath == null,
            ),
          );
        }
      }
      if (space == AppSpace.clan && canAssign) {
        final pid = linkedPersonId ?? existing?.effectivePersonId;
        if (pid != null) state.setTraditionalTitle(pid, clanTitle);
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
            title: 'Người đã có trong gia phả',
            children: [
              HubSelectField<String>(
                label: 'Chọn người thân đã có',
                placeholder: 'Tạo người mới',
                value: linkedPersonId,
                allowClear: true,
                clearLabel: 'Người mới',
                leadingIcon: Icons.link_rounded,
                options: linkablePersons
                    .map((p) => HubSelectOption<String>(
                          value: p.id,
                          label: p.fullName,
                          subtitle: [
                            state.relativeRelationFor(p.id, fallback: 'Người thân'),
                            if (p.phone.isNotEmpty) p.phone,
                            p.lifecycleStatus.label,
                          ].join(' • '),
                        ))
                    .toList(),
                onChanged: (v) => setFormState(() {
                  linkedPersonId = v;
                  final picked = state.personForId(v);
                  if (picked != null) {
                    nameCtrl.text = picked.fullName;
                    if (picked.phone.isNotEmpty) phoneCtrl.text = picked.phone;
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
          title: 'Thông tin thành viên (${space.shortLabel})',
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
                      'Bấm vào ảnh để chụp, chọn ảnh khác hoặc xoá.',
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
              decoration: const InputDecoration(labelText: 'Họ và tên'),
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
                        'Đã có "${possibleDups.first.fullName}". Có phải cùng một người?',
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
                          if (dup.phone.isNotEmpty) phoneCtrl.text = dup.phone;
                        });
                      },
                      child: const Text('Liên kết'),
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
              decoration: const InputDecoration(
                labelText: 'Tên gọi ở nhà (tuỳ chọn)',
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    onChanged: (_) => setFormState(() {}),
                    decoration: const InputDecoration(
                        labelText: 'Số điện thoại (tuỳ chọn)'),
                  ),
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: HubDatePickerField(
                    label: 'Sinh nhật',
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
              label: 'Tỉnh / Thành phố đang sống',
              onChanged: (v) => setFormState(() => province = v),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Phân cấp quản trị & Vai trò',
          children: [
            HubSelectField<SpaceAccessLevel>(
              label: 'Cấp quyền trong không gian',
              sheetTitle: 'Chọn cấp quyền (${space.shortLabel})',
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
                labelText: space == AppSpace.clan ? 'Tên gọi vai trò' : 'Việc phụ trách',
              ),
            ),
            if (isCloudClanMember) ...[
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: branchCtrl,
                enabled: canAssign,
                decoration: const InputDecoration(
                  labelText: 'Chi phụ trách',
                ),
              ),
              if (state.genealogy.members.isNotEmpty) ...[
                const SizedBox(height: HubSpacing.sm),
                HubSelectField<String>(
                  label: 'Người trên cây',
                  sheetTitle: 'Tài khoản này là ai trên cây',
                  placeholder: 'Chưa gắn',
                  helperText: canAssign
                      ? 'Hồ sơ cũ nếu đứng lẻ sẽ được xoá khỏi cây.'
                      : null,
                  value: state.genealogy.findMember(treePersonId) == null
                      ? null
                      : treePersonId,
                  enabled: canAssign,
                  enableSearch: true,
                  searchHint: 'Tìm tên hoặc đời...',
                  options: [
                    for (final m in state.genealogy.members)
                      if (m.isAlive &&
                          (m.id == treePersonId ||
                              clanAccountForPerson(state, m.id) == null))
                        HubSelectOption<String>(
                          value: m.id,
                          label: m.name,
                          subtitle: 'Đời ${m.generation}'
                              '${m.branch.isNotEmpty ? ' • ${m.branch}' : ''}',
                          group: 'Đời ${m.generation}',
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
                label: 'Nhiệm vụ',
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
                    '${d.label}: ${d.rights}',
                    style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
                  ),
                ),
              if (duties.isEmpty)
                Text(
                  'Chưa giao nhiệm vụ nào.',
                  style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
                ),
              const SizedBox(height: HubSpacing.sm),
              HubChoiceChips<String>(
                label: 'Chức danh trong họ',
                value: clanTitle,
                options: [
                  const HubSelectOption(value: '', label: 'Không có'),
                  for (final t in clanTraditionalTitles)
                    HubSelectOption(value: t, label: t),
                ],
                onChanged:
                    canAssign ? (v) => setFormState(() => clanTitle = v) : null,
              ),
            ],
            if (!canAssign) ...[
              const SizedBox(height: HubSpacing.sm),
              Text(
                'Chỉ quản trị được đổi cấp quyền và giao nhiệm vụ.',
                style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
              ),
            ],
            if (existing != null &&
                state.canManageMembers(space) &&
                existing.accessLevel == SpaceAccessLevel.admin &&
                !state.canRemoveSpaceMember(space, existing.id)) ...[
              const SizedBox(height: HubSpacing.sm),
              Text(
                'Đây là người quản trị duy nhất. Thêm người quản trị khác trước khi xoá hoặc hạ quyền.',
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
