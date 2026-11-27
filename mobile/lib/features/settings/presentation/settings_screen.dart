import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/api/api_client.dart';
import '../../dev/presentation/design_gallery_screen.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../onboarding/presentation/account_identity_sheets.dart';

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
    if (widget.initialSpace == null) {
      _editingSpace = FamilyHubScope.of(context).activeSpace;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final dark = AppTheme.isDark(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cài đặt'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(54),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(HubSpacing.md, 0, HubSpacing.md, HubSpacing.sm),
            child: Container(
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
            ),
          ),
        ),
      ),
      body: IndexedStack(
        index: _selectedTab,
        children: [
          _buildAppSettingsTab(context, state),
          _buildPersonalSettingsTab(context, state),
          _buildSpaceSettingsTab(context, state),
        ],
      ),
    );
  }

  Widget _tierTab(int index, String label, IconData icon) {
    final selected = _selectedTab == index;
    final dark = AppTheme.isDark(context);
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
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
          child: Row(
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
              SegmentedButton<AppThemePreference>(
                segments: const [
                  ButtonSegment(
                    value: AppThemePreference.light,
                    label: Text('Sáng'),
                    icon: Icon(Icons.light_mode_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: AppThemePreference.dark,
                    label: Text('Tối'),
                    icon: Icon(Icons.dark_mode_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: AppThemePreference.system,
                    label: Text('Tự động'),
                    icon: Icon(Icons.brightness_auto_rounded, size: 16),
                  ),
                ],
                selected: {cfg.themePreference},
                onSelectionChanged: (s) {
                  state.updateAppSettings(
                    cfg.copyWith(themePreference: s.first),
                  );
                },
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
              SegmentedButton<double>(
                segments: const [
                  ButtonSegment(value: 0.92, label: Text('Gọn')),
                  ButtonSegment(value: 1.0, label: Text('Vừa')),
                  ButtonSegment(value: 1.12, label: Text('Lớn')),
                ],
                selected: {cfg.textScale},
                onSelectionChanged: (s) {
                  state.updateAppSettings(cfg.copyWith(textScale: s.first));
                },
              ),
              const Divider(height: 24),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Giao diện tự động theo mùa lễ',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: const Text(
                  'Tự đổi màu nhấn & hiệu ứng sinh động dịp Tết, Năm Mới, Noel, 14/2, Trung Thu, Vu Lan, Sinh nhật...',
                  style: TextStyle(fontSize: HubFontSize.caption),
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
                label: 'Chủ đề lễ hội / Xem thử nhanh',
                sheetTitle: 'Chọn giao diện mùa lễ hội',
                value: cfg.seasonalThemeOverride,
                options: [
                  const HubSelectOption<String>(
                    value: 'auto',
                    label: 'Tự động theo lịch hôm nay',
                    subtitle: 'Tự nhận diện cả Âm lịch & Dương lịch',
                    icon: Icons.auto_awesome_rounded,
                    color: AppTheme.primaryEmerald,
                  ),
                  for (final s in SeasonalThemeResolver.allThemes)
                    HubSelectOption<String>(
                      value: s.id.name,
                      label: s.label,
                      subtitle: s.greeting.isEmpty
                          ? 'Giữ phong cách thanh lịch mặc định'
                          : s.greeting,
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
                subtitle: const Text(
                  'Chữ lớn, tương phản cao, nút gọi nhanh & SOS 115',
                  style: TextStyle(fontSize: HubFontSize.caption),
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
                  'Mở chế độ Người cao tuổi khi khởi động',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: const Text(
                  'Phù hợp khi cài ứng dụng trên điện thoại của ông bà',
                  style: TextStyle(fontSize: HubFontSize.caption),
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
                sheetTitle: 'Chọn không gian mặc định khi mở app',
                placeholder: 'Nhớ lần cuối',
                value: cfg.defaultStartupSpace,
                allowClear: true,
                clearLabel: 'Nhớ lần cuối',
                options: const [
                  HubSelectOption(
                    value: AppSpace.personal,
                    label: 'Cá nhân',
                    subtitle: 'Mở thẳng không gian riêng tư của bạn',
                    icon: Icons.person_rounded,
                    color: AppTheme.accentIndigo,
                  ),
                  HubSelectOption(
                    value: AppSpace.family,
                    label: 'Gia đình',
                    subtitle: 'Mở không gian sinh hoạt chung của gia đình',
                    icon: Icons.home_rounded,
                    color: AppTheme.primaryEmerald,
                  ),
                  HubSelectOption(
                    value: AppSpace.clan,
                    label: 'Dòng họ',
                    subtitle: 'Mở Gia phả & việc họ',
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
        const SectionHeader(title: 'Thông báo & Nhắc nhở'),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md, vertical: HubSpacing.xs),
          child: Column(
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Nhắc uống thuốc đúng giờ',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                value: cfg.notifyMedicine,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) =>
                    state.updateAppSettings(cfg.copyWith(notifyMedicine: v)),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Nhắc ngày giỗ & ngày lễ Âm lịch',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                value: cfg.notifyAnniversary,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) =>
                    state.updateAppSettings(cfg.copyWith(notifyAnniversary: v)),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Nhắc hạn hóa đơn, trả góp & đăng kiểm xe',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                value: cfg.notifyBillsAndVehicles,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => state.updateAppSettings(
                    cfg.copyWith(notifyBillsAndVehicles: v)),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Nhắc hỏi thăm người thân (Nhịp Cầu Yêu Thương)',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                value: cfg.notifyCareCircle,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) =>
                    state.updateAppSettings(cfg.copyWith(notifyCareCircle: v)),
              ),
              const Divider(height: 12),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Giờ yên lặng ban đêm',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                subtitle: Text(
                  '${cfg.quietStart} – ${cfg.quietEnd} (cảnh báo Khẩn cấp SOS & Break-Glass luôn xuyên qua)',
                  style: const TextStyle(fontSize: HubFontSize.caption),
                ),
                value: cfg.quietHoursEnabled,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) =>
                    state.updateAppSettings(cfg.copyWith(quietHoursEnabled: v)),
              ),
              const Divider(height: 12),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Bản tin tóm tắt buổi sáng (Daily Digest)',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                subtitle: Text(
                  'Gom các nhắc nhở thường trong ngày gửi gọn 1 lần lúc ${cfg.dailyDigestTime}',
                  style: const TextStyle(fontSize: HubFontSize.caption),
                ),
                value: cfg.dailyDigestEnabled,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) =>
                    state.updateAppSettings(cfg.copyWith(dailyDigestEnabled: v)),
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
                  onChanged: (v) => state
                      .updateAppSettings(cfg.copyWith(dailyDigestTime: v)),
                ),
              ],
              const SizedBox(height: HubSpacing.xs),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.notifications_active_rounded, size: 18),
                  label: const Text('Gửi thông báo kiểm tra ngay'),
                  onPressed: () async {
                    final delivered = await state.sendTestNotification();
                    if (!context.mounted) return;
                    showHubSnackBar(
                      context,
                      delivered
                          ? 'Đã gửi thông báo thử & lưu vào Trung tâm Hộp thư.'
                          : 'Đang trong Giờ yên tĩnh — đã lưu vào Hộp thư để gửi vào sáng mai.',
                      icon: Icons.notifications_active_rounded,
                    );
                  },
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.md),
        const SectionHeader(title: 'Bảo mật, Riêng tư & Két Giấy Tờ'),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md, vertical: HubSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hiện nút Chế độ riêng tư trên thanh trên cùng',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                subtitle: const Text(
                  'Chạm biểu tượng con mắt để tạm che số tiền & SĐT khi ở nơi đông người',
                  style: TextStyle(fontSize: HubFontSize.caption),
                ),
                value: cfg.showPrivacyButtonOnAppBar,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => state.updateAppSettings(
                    cfg.copyWith(showPrivacyButtonOnAppBar: v)),
              ),
              const Divider(height: 14),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Mở khóa nhanh bằng Vân tay / Khuôn mặt',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small)),
                subtitle: const Text(
                  'Chỉ dùng sinh trắc học thật trên máy — không dùng mã PIN mở khóa màn hình',
                  style: TextStyle(fontSize: HubFontSize.caption),
                ),
                value: cfg.biometricVaultEnabled,
                activeTrackColor: AppTheme.primaryEmerald,
                onChanged: (v) => state.updateAppSettings(
                    cfg.copyWith(biometricVaultEnabled: v)),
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
                      ? 'Đổi mã PIN riêng của Family Hub'
                      : 'Thiết lập mã PIN riêng của Family Hub',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: Text(
                  cfg.vaultPinInitialized
                      ? 'Dùng chung cho Két Giấy Tờ & Ghi chú nhạy cảm (độc lập với khóa máy)'
                      : 'PIN mặc định đang là 1234 — chạm để đổi sang mã PIN riêng của bạn',
                  style: const TextStyle(fontSize: HubFontSize.caption),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _showChangePinDialog(context, state),
              ),
              const SizedBox(height: HubSpacing.xs),
              HubChoiceChips<int>(
                label: 'Tự khóa sau',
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
                          'Dữ liệu đang lưu an toàn trên thiết bị',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                        ),
                        const SizedBox(height: HubSpacing.xxs),
                        Text(
                          '${state.expenses.length} giao dịch • ${state.vaultDocs.length} giấy tờ • ${state.genealogy.members.length} hồ sơ gia phả • ${state.sharedNotes.length} ghi chú',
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
                      label: const Text('Xuất sao lưu'),
                      onPressed: () => _exportBackup(context, state),
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.restore_rounded, size: 18),
                      label: const Text('Khôi phục'),
                      onPressed: () => _showImportBackupDialog(context, state),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: HubSpacing.xs),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.loveRoseDark,
                  ),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Đặt lại dữ liệu mặc định ban đầu'),
                  onPressed: () => _confirmResetData(context, state),
                ),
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
              'Nâng cao & Giới thiệu',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
            ),
            subtitle: const Text(
              'Lưu trữ chung & thông tin ứng dụng',
              style: TextStyle(fontSize: HubFontSize.caption),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(HubSpacing.xxs, HubSpacing.xxs, HubSpacing.xxs, HubSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: urlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Địa chỉ lưu trữ chung (tùy chọn)',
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
                                try {
                                  final client =
                                      ApiClient(baseUrl: state.backendUrl);
                                  final res = await client.checkHealth();
                                  if (!mounted) return;
                                  setState(() {
                                    _serverStatus =
                                        'Đã kết nối máy chủ thành công (${res['status'] ?? 'OK'})';
                                  });
                                } catch (_) {
                                  if (!mounted) return;
                                  setState(() {
                                    _serverStatus =
                                        'Chưa kết nối. Dữ liệu vẫn lưu đầy đủ trên máy này.';
                                  });
                                } finally {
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
                      'Family Hub v1.0 • Lịch Âm–Dương tính theo lịch thiên văn Hồ Ngọc Đức (múi giờ Việt Nam GMT+7).',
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
    final linkedExists =
        members.any((m) => m.id == profile.linkedGenealogyMemberId);

    return ListView(
      padding: hubPagePadding(context, top: 8, bottom: 32),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Row(
            children: [
              PersonMonogramAvatar(
                name: profile.fullName,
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
                    Text(
                      '${profile.nickname} • ${profile.phone}',
                      style: TextStyle(
                        fontSize: HubFontSize.small,
                        color: AppTheme.muted(context),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      'Sinh: ${profile.birthDate} • Nhóm máu: ${profile.bloodType}',
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        color: AppTheme.muted(context),
                      ),
                    ),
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
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SoftIconBadge(
                    icon: state.authAccount.isCloudSignedIn
                        ? Icons.verified_user_rounded
                        : Icons.cloud_off_rounded,
                    color: state.authAccount.isCloudSignedIn
                        ? AppTheme.primaryEmerald
                        : AppTheme.accentIndigo,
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
                          state.authAccount.provider.label,
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            color: AppTheme.muted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  PersonLifecycleBadge(
                    status: state.authAccount.isCloudSignedIn
                        ? PersonLifecycleStatus.claimed
                        : PersonLifecycleStatus.managed,
                  ),
                ],
              ),
              const SizedBox(height: HubSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      icon: const Icon(Icons.manage_accounts_rounded, size: 18),
                      label: Text(
                        state.authAccount.isCloudSignedIn
                            ? 'Quản lý tài khoản'
                            : 'Đăng nhập SĐT / Google',
                      ),
                      onPressed: () => showAccountAuthSheet(context, state),
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.explore_outlined, size: 17),
                    label: const Text('Bắt đầu lại'),
                    onPressed: () async {
                      final ok = await confirmDeleteDialog(
                        context,
                        title: 'Mở lại màn hình chào?',
                        message:
                            'Bạn có thể tạo mới Gia đình thật, nhập mã mời hoặc ghép máy cho Ông/Bà.',
                        confirmLabel: 'Mở màn hình chào',
                      );
                      if (ok && context.mounted) {
                        Navigator.of(context).pop();
                        state.restartOnboarding();
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.md),
        const SectionHeader(title: 'Liên kết trên Gia Phả'),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Hồ sơ của tôi trên Cây Gia Phả',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
              ),
              const SizedBox(height: HubSpacing.xxs),
              Text(
                'Chọn vị trí của bạn để Sơ đồ Họ hàng luôn lấy bạn làm trung tâm xưng hô.',
                style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
              ),
              const SizedBox(height: HubSpacing.xs),
              HubSelectField<String>(
                label: 'Hồ sơ trên Cây Gia Phả',
                sheetTitle: 'Chọn hồ sơ của bạn trên Gia Phả',
                value: linkedExists
                    ? profile.linkedGenealogyMemberId
                    : (members.isNotEmpty ? members.first.id : null),
                enableSearch: true,
                searchHint: 'Tìm tên hoặc đời...',
                options: members
                    .map((m) => HubSelectOption<String>(
                          value: m.id,
                          label: m.name,
                          subtitle: '${m.relation} • Đời ${m.generation} • ${m.branch}',
                          group: 'Đời ${m.generation}',
                          icon: Icons.account_tree_rounded,
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    state.updateUserProfile(
                      profile.copyWith(linkedGenealogyMemberId: v),
                    );
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: HubSpacing.md),
        const SectionHeader(title: 'Quyền riêng tư mặc định'),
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
                  'Nếu tắt, khoản ghi nhanh luôn lưu riêng trong Sổ Cá Nhân',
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
        const SectionHeader(title: 'Liên hệ khẩn cấp & Ủy quyền'),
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
                  'Người nhận tin SOS khẩn cấp',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: Text(
                  '${profile.emergencyContactName} • ${profile.emergencyContactPhone}',
                  style: const TextStyle(fontSize: HubFontSize.caption),
                ),
                trailing: const Icon(Icons.edit_rounded, size: 18),
                onTap: () => _showEditEmergencyDialog(context, state),
              ),
              const Divider(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const SoftIconBadge(
                  icon: Icons.verified_user_rounded,
                  color: AppTheme.accentSky,
                  size: 42,
                ),
                title: const Text(
                  'Người thân được ủy quyền mở Két giấy tờ',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
                ),
                subtitle: Text(
                  '${profile.breakGlassDelegateName} • Thời hạn xác nhận ${profile.breakGlassWaitHours} giờ',
                  style: const TextStyle(fontSize: HubFontSize.caption),
                ),
                trailing: const Icon(Icons.edit_rounded, size: 18),
                onTap: () => _showEditEmergencyDialog(context, state),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        const SectionHeader(title: 'Xem như thành viên'),
        const SizedBox(height: HubSpacing.xs),
        Text(
          'Chuyển nhanh vai trò để kiểm tra quyền truy cập của từng cấp thành viên và bộ lọc "Việc của tôi".',
          style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
        ),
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
                              : 'Tài khoản chính (Quản trị đầy đủ)',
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
    );
  }

  // =========================================================================
  // TAB 2: PER-SPACE SETTINGS (Personal / Family / Clan)
  // =========================================================================
  Widget _buildSpaceSettingsTab(BuildContext context, FamilyHubState state) {
    final cfg = state.spaceSettings(_editingSpace);
    final canManageSpace = state.canManageSpace(_editingSpace);
    final canManageMembers = state.canManageMembers(_editingSpace);
    final currentLevel = state.currentAccessLevel(_editingSpace);
    const palette = [
      0xFF059669, // Emerald
      0xFF0284C7, // Sky
      0xFFD97706, // Amber
      0xFF4F46E5, // Indigo
      0xFF7C3AED, // Violet
      0xFFE11D48, // Rose
    ];

    return ListView(
      padding: hubPagePadding(context, top: 8, bottom: 32),
      children: [
        // Space selector pills
        Row(
          children: AppSpace.values.map((sp) {
            final selected = _editingSpace == sp;
            final spCfg = state.spaceSettings(sp);
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: sp != AppSpace.clan ? HubSpacing.xs : 0,
                ),
                child: GestureDetector(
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
        ),
        const SizedBox(height: HubSpacing.md),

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
                    'Bạn đang ở cấp "${currentLevel.labelFor(_editingSpace)}". Chỉ Quản trị viên mới có thể thay đổi cài đặt không gian ${_editingSpace.shortLabel}.',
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
                    child: GestureDetector(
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

        // 2. Per-Space Module toggles (no technical CORE/OPTIONAL tags!)
        SectionHeader(
          title: 'Tính năng trên Sổ tay (${_editingSpace.shortLabel})',
        ),
        const SizedBox(height: HubSpacing.xxs),
        Text(
          'Bật hoặc tắt các mô-đun con theo từng nhóm cho không gian này. Thu & Chi và Két Giấy Tờ luôn sẵn sàng khi bạn cần.',
          style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
        ),
        const SizedBox(height: HubSpacing.sm),
        ...() {
          final grouped = <String, List<ModuleMeta>>{};
          for (final meta in FamilyHubState.optionalModulesMeta) {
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
                                  meta.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: HubFontSize.small,
                                  ),
                                ),
                                subtitle: Text(
                                  meta.subtitle,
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

        // 3. Space Members & Access Hierarchy (for Family & Clan)
        if (_editingSpace != AppSpace.personal) ...[
          SectionHeader(
            title: _editingSpace == AppSpace.family
                ? 'Thành viên trong Gia đình (${cfg.members.length})'
                : 'Phân cấp Quản trị Dòng họ (${cfg.members.length})',
            actionLabel: canManageMembers ? '+ Thêm' : null,
            onAction: canManageMembers
                ? () => _showSpaceMemberDialog(context, state, _editingSpace)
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
                  label: const Text('Mời / QR'),
                  onPressed: () => showCreateInviteSheet(
                    context,
                    state,
                    space: _editingSpace,
                  ),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.elderly_rounded, size: 17),
                  label: const Text('Ghép máy Ông/Bà'),
                  onPressed: () => showCreateInviteSheet(
                    context,
                    state,
                    space: _editingSpace,
                    seniorPairing: true,
                  ),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.how_to_reg_rounded, size: 17),
                  label: Text(
                    state.pendingClaimRequests.isEmpty
                        ? 'Duyệt & Gộp hồ sơ'
                        : 'Duyệt & Gộp (${state.pendingClaimRequests.length})',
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
                      'Chưa có thành viên nào. Nhấn "+ Thêm" để mời người thân.',
                      style: TextStyle(color: AppTheme.muted(context)),
                    ),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < cfg.members.length; i++) ...[
                        if (i > 0) const Divider(height: 1, indent: 64),
                        Builder(builder: (_) {
                          final m = cfg.members[i];
                          final lvl = m.accessLevel;
                          final person = state.personForId(m.effectivePersonId);
                          final relLabel = state.relativeRelationFor(
                            m.effectivePersonId,
                            fallback: m.relation,
                          );
                          final status = person?.lifecycleStatus ??
                              PersonLifecycleStatus.managed;
                          return InkWell(
                            onTap: canManageMembers
                                ? () => _showSpaceMemberDialog(
                                      context,
                                      state,
                                      _editingSpace,
                                      existing: m,
                                    )
                                : null,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: HubSpacing.md, vertical: HubSpacing.sm),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  PersonMonogramAvatar(
                                    name: m.name,
                                    size: 40,
                                    startColor: lvl.color,
                                    endColor: lvl.color.withValues(alpha: 0.78),
                                    badgeIcon: lvl == SpaceAccessLevel.admin
                                        ? Icons.workspace_premium_rounded
                                        : null,
                                  ),
                                  const SizedBox(width: HubSpacing.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          m.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: HubFontSize.body,
                                          ),
                                        ),
                                        const SizedBox(height: HubSpacing.xxs),
                                        Text(
                                          '$relLabel${m.note.isNotEmpty ? " (${m.note})" : ""}${m.phone.isNotEmpty ? " • ${state.maskPhone(m.phone)}" : ""}${m.province.isNotEmpty ? " • ${m.province}" : ""}',
                                          style: TextStyle(
                                            fontSize: HubFontSize.caption,
                                            color: AppTheme.muted(context),
                                          ),
                                        ),
                                        const SizedBox(height: HubSpacing.xs),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            StatusPill(
                                              label: lvl.shortLabelFor(
                                                  _editingSpace),
                                              icon: lvl.icon,
                                              backgroundColor: lvl.color
                                                  .withValues(alpha: 0.12),
                                              textColor: lvl.color,
                                              fontSize: HubFontSize.caption,
                                            ),
                                            PersonLifecycleBadge(status: status),
                                            if (m.role.isNotEmpty &&
                                                m.role.toLowerCase() !=
                                                    lvl
                                                        .shortLabelFor(
                                                            _editingSpace)
                                                        .toLowerCase())
                                              StatusPill(
                                                label: m.role,
                                                backgroundColor:
                                                    AppTheme.subtleBg(context),
                                                textColor:
                                                    AppTheme.muted(context),
                                                fontSize: HubFontSize.caption,
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (canManageMembers &&
                                      (person?.canBeInvited ?? true))
                                    IconButton(
                                      tooltip: 'Mời ${m.name} nhận hồ sơ',
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(
                                        Icons.send_rounded,
                                        size: 18,
                                        color: AppTheme.primaryEmerald,
                                      ),
                                      onPressed: () => showCreateInviteSheet(
                                        context,
                                        state,
                                        space: _editingSpace,
                                        directMember: m,
                                      ),
                                    ),
                                  if (canManageMembers)
                                    const Padding(
                                      padding: EdgeInsets.only(top: HubSpacing.sm),
                                      child: Icon(Icons.chevron_right_rounded,
                                          size: 18, color: AppTheme.inkMuted),
                                    ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: HubSpacing.md),
        ],

        // 4. Space-specific operational preferences
        SectionHeader(
          title: _editingSpace == AppSpace.clan
              ? 'Thiết lập Dòng họ & Sách Gia Phả'
              : 'Thiết lập Tài chính & Nhắc nhở',
        ),
        const SizedBox(height: HubSpacing.xs),
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: _editingSpace == AppSpace.clan
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _kvRow('Chi / Cành', cfg.clanBranch),
                    _kvRow('Trưởng họ', cfg.clanHeadName),
                    _kvRow('Quê quán / Nhà thờ', cfg.clanHometown),
                    _kvRow('Nhắc trước ngày giỗ',
                        '${cfg.anniversaryRemindDaysBefore} ngày'),
                    const SizedBox(height: HubSpacing.xs),
                    Text(
                      'Lời tựa Sách Gia Phả PDF:',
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
                        'Yêu cầu Trưởng họ duyệt khi thêm thành viên',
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
                        label: const Text('Chỉnh sửa thông tin Đại tộc & Lời tựa'),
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
                      '${(cfg.monthlyBudget / 1000000).toStringAsFixed(1)} triệu đ',
                    ),
                    _kvRow('Ngày chốt sổ hàng tháng',
                        'Ngày ${cfg.billingCutoffDay}'),
                    if (_editingSpace == AppSpace.family)
                      _kvRow('Chu kỳ nhắc hỏi thăm người thân',
                          'Mỗi ${cfg.careCycleDays} ngày'),
                    const SizedBox(height: HubSpacing.xs),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.tune_rounded, size: 18),
                        label: const Text('Chỉnh sửa ngân sách & chu kỳ nhắc'),
                        onPressed: () =>
                            _showEditSpaceFinanceDialog(context, state, cfg),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _kvRow(String label, String value) {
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
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool bypassOldViaBio = false;
    String? err;

    openFullScreenForm(
      context: context,
      title: state.appSettings.vaultPinInitialized
          ? 'Đổi mã PIN Family Hub'
          : 'Thiết lập mã PIN Family Hub',
      saveLabel: 'Lưu PIN',
      accentColor: AppTheme.accentIndigo,
      onSave: (pageCtx, setFormState) {
        if (!bypassOldViaBio && !state.verifyAppPin(oldCtrl.text.trim())) {
          setFormState(() => err = 'Mã PIN hiện tại không đúng.');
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
        showHubSnackBar(context, 'Đã lưu mã PIN bảo mật riêng của Family Hub.');
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Đặt mã PIN riêng',
          children: [
            Text(
              'Mã PIN này hoàn toàn độc lập với mã mở khóa màn hình điện thoại và được mã hóa bảo vệ Két Giấy Tờ cùng Ghi chú nhạy cảm.',
              style: TextStyle(
                fontSize: HubFontSize.caption,
                color: AppTheme.muted(pageCtx),
                height: 1.4,
              ),
            ),
            const SizedBox(height: HubSpacing.sm),
            if (!bypassOldViaBio) ...[
              TextField(
                controller: oldCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: state.appSettings.vaultPinInitialized
                      ? 'Mã PIN hiện tại'
                      : 'Mã PIN hiện tại (mặc định: 1234)',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                ),
              ),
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
                          'Thiết bị chưa đăng ký vân tay/khuôn mặt để đặt lại PIN.');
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
            ] else ...[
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
    showHubSnackBar(context, 'Đã xuất file sao lưu và sao chép vào bộ nhớ tạm.');
  }

  void _showImportBackupDialog(BuildContext context, FamilyHubState state) {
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
      onSave: (pageCtx, setFormState) {
        final ok = state.importBackupJson(ctrl.text);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              ok
                  ? 'Khôi phục dữ liệu thành công.'
                  : 'Nội dung bản sao lưu không hợp lệ.',
            ),
          ),
        );
        return ok;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Nội dung bản sao lưu',
          children: [
            Text(
              'Dán toàn bộ nội dung bản sao lưu đã xuất trước đó để khôi phục dữ liệu của bạn.',
              style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(pageCtx)),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: ctrl,
              minLines: 10,
              maxLines: 18,
              decoration: const InputDecoration(
                hintText: 'Dán nội dung bản sao lưu tại đây...',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _confirmResetData(BuildContext context, FamilyHubState state) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đặt lại dữ liệu mặc định?'),
        content: const Text(
          'Toàn bộ thay đổi hiện tại sẽ được đưa về dữ liệu mẫu ban đầu. Hãy xuất sao lưu trước nếu cần giữ lại.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.loveRose),
            onPressed: () async {
              await state.resetToDefaultData();
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              if (!context.mounted) return;
              showHubSnackBar(context, 'Đã đặt lại dữ liệu ban đầu.');
            },
            child: const Text('Đặt lại'),
          ),
        ],
      ),
    );
  }

  void _showEditProfileDialog(BuildContext context, FamilyHubState state) {
    final p = state.userProfile;
    final nameCtrl = TextEditingController(text: p.fullName);
    final nickCtrl = TextEditingController(text: p.nickname);
    final phoneCtrl = TextEditingController(text: p.phone);
    final emailCtrl = TextEditingController(text: p.email);
    final birthCtrl = TextEditingController(text: p.birthDate);
    final bloodCtrl = TextEditingController(text: p.bloodType);
    final medCtrl = TextEditingController(text: p.medicalNotes);

    openFullScreenForm(
      context: context,
      title: 'Hồ sơ cá nhân',
      saveLabel: 'Lưu hồ sơ',
      accentColor: AppTheme.primaryEmerald,
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Vui lòng nhập họ và tên.');
          return false;
        }
        state.updateUserProfile(p.copyWith(
          fullName: nameCtrl.text.trim(),
          nickname: nickCtrl.text.trim(),
          phone: phoneCtrl.text.trim(),
          email: emailCtrl.text.trim(),
          birthDate: birthCtrl.text.trim(),
          bloodType: bloodCtrl.text.trim(),
          medicalNotes: medCtrl.text.trim(),
        ));
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Thông tin cơ bản',
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Họ và tên'),
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: nickCtrl,
              decoration: const InputDecoration(labelText: 'Tên gọi trong nhà'),
            ),
            const SizedBox(height: HubSpacing.sm),
            HubDatePickerField(
              label: 'Ngày sinh',
              value: birthCtrl.text,
              firstDate: DateTime(1920),
              lastDate: DateTime.now(),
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
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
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
    List<String> sosIds = HubMemberPicker.resolveInitialIds(
      state,
      AppSpace.family,
      legacyName: p.emergencyContactName,
    );
    String sosName = p.emergencyContactName;
    final sosPhoneCtrl = TextEditingController(text: p.emergencyContactPhone);

    List<String> delegateIds = HubMemberPicker.resolveInitialIds(
      state,
      AppSpace.family,
      legacyName: p.breakGlassDelegateName,
    );
    String delegateName = p.breakGlassDelegateName;
    int waitHours = p.breakGlassWaitHours;

    openFullScreenForm(
      context: context,
      title: 'Khẩn cấp & Ủy quyền Két',
      saveLabel: 'Lưu',
      accentColor: AppTheme.loveRose,
      onSave: (pageCtx, setFormState) {
        state.updateUserProfile(p.copyWith(
          emergencyContactName: sosName.trim(),
          emergencyContactPhone: sosPhoneCtrl.text.trim(),
          breakGlassDelegateName: delegateName.trim(),
          breakGlassWaitHours: waitHours,
        ));
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: 'Liên hệ khẩn cấp (SOS)',
          children: [
            HubMemberPicker(
              state: state,
              space: AppSpace.family,
              label: 'Người nhận tin SOS',
              helperText: 'Chọn thành viên sẽ tự động điền SĐT và mối quan hệ.',
              selectedIds: sosIds,
              fallbackSelectedText: sosName,
              onSelected: (picked) {
                setFormState(() {
                  sosIds = picked.map((c) => c.id).toList();
                  if (picked.isNotEmpty) {
                    final c = picked.first;
                    sosName = c.relation.isNotEmpty
                        ? '${c.name} (${c.relation.split(' • ').first})'
                        : c.name;
                    if (c.phone.isNotEmpty) {
                      sosPhoneCtrl.text = c.phone;
                    }
                  }
                });
              },
            ),
            const SizedBox(height: HubSpacing.sm),
            TextField(
              controller: sosPhoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'SĐT khẩn cấp'),
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: 'Ủy quyền mở Két Giấy Tờ khi khẩn cấp',
          children: [
            HubMemberPicker(
              state: state,
              space: AppSpace.family,
              label: 'Người thân được ủy quyền',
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
              label: 'Thời gian chờ xác nhận trước khi mở khóa',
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
          showHubSnackBar(pageCtx, 'Vui lòng nhập tên không gian.');
          return false;
        }
        state.updateSpaceSettings(cfg.copyWith(
          name: nameCtrl.text.trim(),
          subtitle: subCtrl.text.trim(),
          clanBranch: branchCtrl.text.trim(),
          clanHeadName: headCtrl.text.trim(),
          clanHometown: homeCtrl.text.trim(),
          genealogyBookPreface: prefaceCtrl.text.trim(),
          anniversaryRemindDaysBefore: remindDays,
        ));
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
                  hintText: 'Nhập lời tựa in trên trang đầu Sách Gia Phả...',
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
        text: (cfg.monthlyBudget / 1000000).toStringAsFixed(1));
    int cutoff = cfg.billingCutoffDay;
    int careDays = cfg.careCycleDays;

    openFullScreenForm(
      context: context,
      title: 'Ngân sách & Chu kỳ nhắc',
      saveLabel: 'Lưu',
      accentColor: cfg.accentColor,
      onSave: (pageCtx, setFormState) {
        final millions =
            double.tryParse(budgetCtrl.text.replaceAll(',', '.')) ?? 15;
        state.updateSpaceSettings(cfg.copyWith(
          monthlyBudget: (millions * 1000000).clamp(500000, 999000000),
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
                label: 'Chu kỳ nhắc gọi hỏi thăm người thân',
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

  void _showSpaceMemberDialog(
    BuildContext context,
    FamilyHubState state,
    AppSpace space, {
    SpaceMember? existing,
  }) {
    String? linkedPersonId = existing?.personId;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    String relation =
        existing?.relation ?? RelationPresets.forSpace(space).first;
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    String province = existing?.province ?? '';
    final birthDateCtrl = TextEditingController(text: existing?.birthDate ?? '');
    final options = SpaceAccessLevelX.optionsFor(space);
    SpaceAccessLevel accessLevel = existing != null &&
            options.contains(existing.accessLevel)
        ? existing.accessLevel
        : SpaceAccessLevel.member;
    final roleCtrl = TextEditingController(
      text: existing?.role ?? accessLevel.shortLabelFor(space),
    );
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final canRemove = existing != null &&
        state.canRemoveSpaceMember(space, existing.id);
    final existingSpacePids = state
        .spaceSettings(space)
        .members
        .map((m) => m.effectivePersonId)
        .toSet();
    final linkablePersons = state.allPersons
        .where((p) => p.isAlive && !existingSpacePids.contains(p.id))
        .toList();

    openFullScreenForm(
      context: context,
      title: existing == null ? 'Thêm thành viên' : 'Sửa thành viên',
      saveLabel: 'Lưu',
      accentColor: state.spaceSettings(space).accentColor,
      deleteLabel: 'Xóa thành viên này',
      onDelete: !canRemove
          ? null
          : () => state.removeSpaceMember(space, existing.id),
      onSave: (pageCtx, setFormState) {
        if (nameCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, 'Vui lòng nhập họ và tên thành viên.');
          return false;
        }
        if (existing != null &&
            !state.canChangeMemberAccessLevel(
                space, existing.id, accessLevel)) {
          showHubSnackBar(pageCtx, 'Không thể hạ quyền Quản trị viên cuối cùng. Hãy phân quyền Quản trị cho thành viên khác trước.');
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
        if (existing == null) {
          state.addSpaceMember(
            space,
            SpaceMember(
              id: 'mem_${DateTime.now().millisecondsSinceEpoch}',
              personId: linkedPersonId,
              name: nameCtrl.text.trim(),
              relation: resolvedRelation,
              note: noteCtrl.text.trim(),
              role: resolvedRole,
              accessLevel: accessLevel,
              phone: phoneCtrl.text.trim(),
              province: province,
              birthDate: bDate,
            ),
          );
        } else {
          state.updateSpaceMember(
            space,
            existing.copyWith(
              personId: linkedPersonId ?? existing.personId,
              name: nameCtrl.text.trim(),
              relation: resolvedRelation,
              note: noteCtrl.text.trim(),
              role: resolvedRole,
              accessLevel: accessLevel,
              phone: phoneCtrl.text.trim(),
              province: province,
              birthDate: bDate,
              clearBirthDate: bDate == null,
            ),
          );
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
              title: 'Liên kết hồ sơ đã có (tránh tạo trùng)',
              children: [
                HubSelectField<String>(
                  label: 'Chọn người thân từ Gia phả / Không gian khác',
                  placeholder: 'Tạo hồ sơ hoàn toàn mới',
                  value: linkedPersonId,
                  allowClear: true,
                  clearLabel: 'Không liên kết (tạo hồ sơ mới)',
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
                          'Phát hiện hồ sơ tương tự: "${possibleDups.first.fullName}". Bạn có thể chọn liên kết để tránh trùng lặp.',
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
                  labelText: 'Tên thân mật / Ghi chú ngắn (tùy chọn)',
                  hintText: 'VD: Bé Bắp (18 tháng), Chi 2...',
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
                          labelText: 'Số điện thoại (tùy chọn)'),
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
                decoration: const InputDecoration(
                  labelText: 'Chức danh hiển thị (VD: Thủ quỹ họ, Thư ký...)',
                ),
              ),
              if (existing != null && !canRemove) ...[
                const SizedBox(height: HubSpacing.sm),
                Text(
                  'Đây là Quản trị viên duy nhất của không gian ${space.shortLabel}, nên không thể xóa hoặc hạ quyền trước khi chỉ định Quản trị viên khác.',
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
}
