import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../today_summary.dart';
import '../../hub/presentation/clan_start.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/platform/platform_runtime.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/services/sos_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/seasonal_theme.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_components.dart';
import '../../calendar/presentation/calendar_item_detail_sheet.dart';
import '../../notebook/presentation/heritage_module_view.dart';
import '../../events/presentation/invitation_screens.dart';
import '../../genealogy/presentation/tomb_journey_screen.dart';
import '../../members/presentation/member_profile_screen.dart';
import '../../kitchen/presentation/kitchen_screens.dart';
import '../../tools/presentation/tools_screens.dart';
import '../../notebook/presentation/item_detail_sheets.dart';
import '../../notebook/presentation/tasks_plans_views.dart'
    show openPlanDetail, openTaskForm;
import '../../vehicles/presentation/vehicle_screens.dart' show openVehicle;
import '../../../core/utils/date_format.dart';

/// Tab 1: Hôm Nay — Xem tổng hợp tất cả không gian trong ngày (có bộ lọc nhanh).
/// Ngày lễ, mùng 1, rằm hay tiết khí: khung chào chỉ đổi màu lễ tới giờ này
/// (lúc thắp hương buổi sáng), sau đó về màu theo buổi.
const heroFestiveUntilHour = 10;

/// Khung chào trên Hôm nay có dùng màu ngày lễ không.
///
/// Ngày giỗ trong nhà không đổi màu nền: nền vẫn theo buổi như mọi ngày,
/// chỉ thêm khói hương cả ngày (xem [heroAmbientTheme]).
bool heroIsFestive({
  required List<VietnameseCalendarMarker> markers,
  required bool isAnniversaryToday,
  required int hour,
}) =>
    markers.isNotEmpty && hour < heroFestiveUntilHour;

/// Hiệu ứng động trên khung chào: mùa lễ nếu đang có; không thì ngày thắp
/// hương (giỗ trong nhà, mùng 1, rằm) lấy khói hương của theme Giỗ Tổ, cả
/// ngày, không theo giờ. Người dùng tắt hiệu ứng mùa lễ trong Cài đặt thì
/// không hiện.
HubSeasonalTheme? heroAmbientTheme({
  required HubSeasonalTheme season,
  required bool isAnniversaryToday,
  required bool effectsEnabled,
  List<VietnameseCalendarMarker> markers = const [],
}) {
  if (season.isActive) return season;
  final incenseDay = isAnniversaryToday ||
      markers.any((m) => m.kind == CulturalMarkerKind.fullOrNewMoon);
  if (incenseDay && effectsEnabled) {
    return SeasonalThemeResolver.ancestralHeritage;
  }
  return null;
}

class TodayScreen extends StatefulWidget {
  final ScrollController? scrollController;
  const TodayScreen({super.key, this.scrollController});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  AppSpace? _spaceFilter; // null = Tất cả không gian cho ngày hôm nay
  bool _onlyMyTasks = false;
  bool _refreshingCare = false;

  // Rebuilt when the width changes so the current card lines up with the
  // page margins and both neighbours peek in (see _carePager).
  PageController _carePageCtrl = PageController(viewportFraction: 0.96);
  int _carePageIdx = 0;
  final GlobalKey _todayScheduleKey = GlobalKey();

  @override
  void dispose() {
    _carePageCtrl.dispose();
    super.dispose();
  }

  Future<void> _dial(BuildContext context, String name, String phone) async {
    HubHaptics.light();
    if (!PlatformCapabilities.canCallPhoneDirect) {
      showHubSnackBar(
        context,
        PlatformCapabilities.directCallPhoneNotice(name, phone),
        icon: Icons.call_rounded,
      );
      return;
    }
    final launched = await NativeActionsService.dialPhone(phone);
    if (!context.mounted) return;
    if (!launched) {
      showHubSnackBar(
        context,
        context.l10n.commonPhoneNumberOf(name, phone),
        icon: Icons.call_rounded,
      );
    }
  }

  Future<void> _refreshCareSignals(
    BuildContext context,
    FamilyHubState state, {
    bool showFeedback = true,
  }) async {
    if (_refreshingCare) return;
    setState(() => _refreshingCare = true);
    await state.refreshLocationAndWeather(requestPermissionIfNeeded: false);
    if (!mounted) return;
    setState(() => _refreshingCare = false);
    if (!context.mounted || !showFeedback) return;
    showHubSnackBar(
      context,
      context.l10n.todayWeatherUpdated,
      icon: Icons.my_location_rounded,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _requestLocationAndRefreshWeather(
    BuildContext context,
    FamilyHubState state,
  ) async {
    if (_refreshingCare) return;
    setState(() => _refreshingCare = true);
    final outcome = await state.setLocationConsent(true);
    if (!mounted) return;
    setState(() => _refreshingCare = false);
    if (!context.mounted) return;
    switch (outcome) {
      case LocationPermissionOutcome.granted:
        showHubSnackBar(
          context,
          state.hasHereWeather
              ? context.l10n.todayWeatherUpdated
              : context.l10n.todayLocationOnWeatherPending,
          icon: Icons.my_location_rounded,
          duration: const Duration(seconds: 2),
        );
      case LocationPermissionOutcome.deniedForever:
        showHubSnackBar(
          context,
          context.l10n.todayLocationBlocked,
          icon: Icons.location_off_rounded,
          actionLabel: isAndroidNative || SosService.debugTrackOpenSettings
              ? context.l10n.commonOpenSettings
              : null,
          onAction: isAndroidNative || SosService.debugTrackOpenSettings
              ? () => SosService.openAppSettings()
              : null,
        );
      case LocationPermissionOutcome.serviceDisabled:
        showHubSnackBar(
          context,
          context.l10n.todayLocationServiceOff,
          icon: Icons.location_off_rounded,
        );
      case LocationPermissionOutcome.denied:
        showHubSnackBar(
          context,
          context.l10n.todayLocationNotAllowed,
          icon: Icons.location_off_rounded,
          duration: const Duration(seconds: 2),
        );
      case LocationPermissionOutcome.unsupported:
        break;
    }
  }

  Color _careTagColor(String tag) {
    switch (tag) {
      case 'Thời tiết': // l10n-ignore: saved value
        return AppTheme.accentSky;
      case 'Giỗ chạp': // l10n-ignore: saved value
        return AppTheme.primaryAmberDark;
      case 'Ngày lễ': // l10n-ignore: saved value
        return AppTheme.loveRose;
      case 'Sinh nhật': // l10n-ignore: saved value
        return const Color(0xFF9333EA);
      case 'Sức khoẻ': // l10n-ignore: saved value
        return AppTheme.primaryEmeraldDark;
      case 'Ở xa': // l10n-ignore: saved value
        return AppTheme.accentIndigo;
      default:
        return AppTheme.loveRoseDark;
    }
  }

  void _showSendLoveMessageDialog(
    BuildContext context,
    FamilyHubState state,
    CareSuggestion suggestion,
  ) {
    // Để trống cho người gửi tự viết; câu gợi ý theo ngữ cảnh nằm dưới ô,
    // bấm vào mới điền (không điền sẵn hộ).
    final msgCtrl = TextEditingController();
    final hint = suggestion.suggestedMessage.trim();
    final displayPhone = state.maskPhone(suggestion.phone);
    openFullScreenForm(
      context: context,
      title: context.l10n.todayLoveMessageTitle,
      saveLabel: context.l10n.todayLoveMessageSave,
      accentColor: AppTheme.loveRose,
      extraBottomActions: (pageCtx, setFormState) => [
        if (suggestion.phone.isNotEmpty &&
            PlatformCapabilities.canCallPhoneDirect)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
            icon: const Icon(Icons.sms_outlined, size: 18),
            label: Text(context.l10n.todayLoveMessageSms(displayPhone)),
            onPressed: () async {
              if (msgCtrl.text.trim().isEmpty) return;
              state.sendLoveMessage(
                sender: state.userProfile.fullName,
                recipient: suggestion.personName,
                message: msgCtrl.text,
                suggestionId: suggestion.id,
              );
              Navigator.of(pageCtx).pop();
              await NativeActionsService.sendSms(
                  suggestion.phone, msgCtrl.text);
            },
          ),
      ],
      onSave: (pageCtx, setFormState) {
        if (msgCtrl.text.trim().isEmpty) {
          showHubSnackBar(
            pageCtx,
            context.l10n.todayLoveMessageEmpty,
            icon: Icons.info_outline_rounded,
            accentColor: const Color(0xFFFBBF24),
          );
          return false;
        }
        state.sendLoveMessage(
          sender: state.userProfile.fullName,
          recipient: suggestion.personName,
          message: msgCtrl.text,
          suggestionId: suggestion.id,
        );
        showHubSnackBar(
          context,
          context.l10n.todayLoveMessageSent(suggestion.personName),
          icon: Icons.favorite_rounded,
          accentColor: const Color(0xFFF43F5E),
        );
        return true;
      },
      builder: (pageCtx, setFormState) => [
        HubFormSection(
          title: context.l10n.todayLoveRecipient,
          children: [
            Row(
              children: [
                PersonMonogramAvatar(
                  name: suggestion.personName,
                  size: 44,
                  startColor: const Color(0xFFF43F5E),
                  endColor: AppTheme.loveRoseDark,
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        suggestion.personName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: HubFontSize.body,
                        ),
                      ),
                      const SizedBox(height: HubSpacing.xxs),
                      Text(
                        displayPhone.isNotEmpty
                            ? displayPhone
                            : suggestion.relation,
                        style: TextStyle(
                          fontSize: HubFontSize.small,
                          color: AppTheme.muted(pageCtx),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: HubSpacing.md),
        HubFormSection(
          title: context.l10n.todayLoveMessageContent,
          children: [
            TextField(
              controller: msgCtrl,
              minLines: 6,
              maxLines: 12,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                alignLabelWithHint: true,
                hintText: context.l10n.todayLoveMessageHint,
              ),
            ),
            if (hint.isNotEmpty) ...[
              const SizedBox(height: HubSpacing.sm),
              Text(context.l10n.todayLoveMessageSuggestion, style: HubText.caption(pageCtx)),
              const SizedBox(height: HubSpacing.xxs),
              HubClickable(
                borderRadius: HubRadius.mdAll,
                onTap: () {
                  msgCtrl.value = TextEditingValue(
                    text: hint,
                    selection: TextSelection.collapsed(offset: hint.length),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.all(HubSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppTheme.loveRose.withValues(alpha: 0.08),
                    borderRadius: HubRadius.mdAll,
                    border: Border.all(
                      color: AppTheme.loveRose.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.format_quote_rounded,
                        size: 20,
                        color: AppTheme.loveRoseDark,
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      Expanded(
                        child: Text(
                          hint,
                          style: const TextStyle(fontSize: HubFontSize.body),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  void _showCareManagerSheet(BuildContext context, FamilyHubState state) {
    showHubAdaptiveSheet<void>(
      context: context,
      isScrollControlled: true,
      dialogMaxWidth: HubBreakpoints.maxFormWidth,
      builder: (ctx) => AnimatedBuilder(
        animation: state,
        builder: (ctx, _) {
          final suggestions = state.careSuggestions;
          final bodyItems = <Widget>[
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: HubSpacing.xs),
                ),
                icon: const Icon(Icons.restore_rounded, size: 16),
                label: Text(context.l10n.todayCareShowHidden),
                onPressed: () {
                  HubHaptics.light();
                  state.unmuteAllCarePeople();
                  showHubSnackBar(
                    ctx,
                    context.l10n.todayCareShownAll,
                    icon: Icons.restore_rounded,
                  );
                },
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            if (suggestions.isEmpty)
              SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                child: Text(
                  context.l10n.todayCareAllRecent,
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    color: AppTheme.muted(ctx),
                    height: 1.45,
                  ),
                ),
              )
            else
              ...suggestions.map((c) {
                final tagColor = _careTagColor(c.contextTag);
                final displayPhone = state.maskPhone(c.phone);
                final distStr = (c.distanceKm != null && c.distanceKm! >= 30)
                    ? ' • ~${c.distanceKm!.round()} km'
                    : '';
                return Padding(
                  padding: const EdgeInsets.only(bottom: HubSpacing.sm),
                  child: SoftSurfaceCard(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            PersonMonogramAvatar(
                              name: c.personName,
                              size: 42,
                              startColor: const Color(0xFFF43F5E),
                              endColor: AppTheme.loveRoseDark,
                            ),
                            const SizedBox(width: HubSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    c.personName,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: HubFontSize.body,
                                      color: AppTheme.ink(ctx),
                                    ),
                                  ),
                                  const SizedBox(height: HubSpacing.xxs),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      StatusPill(
                                        label: careTagLabel(
                                            c.contextTag, context.l10n),
                                        backgroundColor:
                                            tagColor.withValues(alpha: 0.12),
                                        textColor: tagColor,
                                        fontSize: HubFontSize.caption,
                                      ),
                                      if (c.province.isNotEmpty)
                                        StatusPill(
                                          label: '${c.province}$distStr',
                                          backgroundColor:
                                              AppTheme.subtleBg(ctx),
                                          textColor: AppTheme.muted(ctx),
                                          fontSize: HubFontSize.caption,
                                        ),
                                      if (c.contacted)
                                        StatusPill(
                                          label: context.l10n.todayCareContacted,
                                          backgroundColor:
                                              HubColors.success(context).tint,
                                          textColor:
                                              HubColors.success(context).onTint,
                                          fontSize: HubFontSize.caption,
                                        ),
                                    ],
                                  ),
                                  if (displayPhone.isNotEmpty ||
                                      c.lastContactedAt != null) ...[
                                    const SizedBox(height: HubSpacing.xxs),
                                    Text(
                                      '${displayPhone.isNotEmpty ? displayPhone : c.relation}${c.lastContactedAt != null ? " • ${c.lastContactedAt}" : ""}',
                                      style: TextStyle(
                                        fontSize: HubFontSize.caption,
                                        color: AppTheme.muted(ctx),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: HubSpacing.xs),
                        Text(
                          c.reason,
                          style: TextStyle(
                            fontSize: HubFontSize.small,
                            color: AppTheme.ink(ctx),
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: HubSpacing.xs),
                        Row(
                          children: [
                            if (c.phone.isNotEmpty) ...[
                              Expanded(
                                child: OutlinedButton.icon(
                                  icon:
                                      const Icon(Icons.call_rounded, size: 16),
                                  label: hubButtonLabel(context.l10n.commonCall),
                                  onPressed: () {
                                    state.markCareContacted(c.personId);
                                    _dial(context, c.personName, c.phone);
                                  },
                                ),
                              ),
                              const SizedBox(width: HubSpacing.xs),
                            ],
                            Expanded(
                              child: FilledButton.tonalIcon(
                                icon: const Icon(Icons.mail_outline_rounded,
                                    size: 16),
                                label: hubButtonLabel(context.l10n.todayCareSendMessage),
                                onPressed: () =>
                                    _showSendLoveMessageDialog(ctx, state, c),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: HubSpacing.xs),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            ActionChip(
                              avatar: const Icon(Icons.check_rounded,
                                  size: 15, color: AppTheme.primaryEmerald),
                              label: Text(context.l10n.todayCareVisitedShort,
                                  style:
                                      TextStyle(fontSize: HubFontSize.caption)),
                              onPressed: () {
                                HubHaptics.light();
                                state.markCareContacted(c.personId);
                              },
                            ),
                            ActionChip(
                              avatar:
                                  const Icon(Icons.snooze_rounded, size: 15),
                              label: Text(context.l10n.todayCareSnoozeShort,
                                  style:
                                      TextStyle(fontSize: HubFontSize.caption)),
                              onPressed: () {
                                HubHaptics.selection();
                                state.snoozeCarePerson(c.personId);
                                showHubSnackBar(
                                  context,
                                  context.l10n.todayCareSnoozed(c.personName),
                                  icon: Icons.snooze_rounded,
                                  onUndo: () =>
                                      state.unsnoozeCarePerson(c.personId),
                                );
                              },
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.visibility_off_outlined,
                                  size: 15),
                              label: Text(context.l10n.todayCareHidePerson,
                                  style:
                                      TextStyle(fontSize: HubFontSize.caption)),
                              onPressed: () {
                                HubHaptics.selection();
                                state.muteCarePerson(c.personId);
                                showHubSnackBar(
                                  context,
                                  context.l10n.todayCareHidden(c.personName),
                                  icon: Icons.visibility_off_outlined,
                                  onUndo: () =>
                                      state.unmuteCarePerson(c.personId),
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
            const SizedBox(height: HubSpacing.md),
            Text(
              context.l10n.todayLoveHistoryTitle,
              style: const TextStyle(
                  fontSize: HubFontSize.body, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: HubSpacing.xs),
            ...state.loveMessages.map((m) => Padding(
                  padding: const EdgeInsets.only(bottom: HubSpacing.xs),
                  child: SoftSurfaceCard(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.l10n.todayLoveHistoryTo(m.recipient, m.timestampLabel),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: HubFontSize.caption,
                                  color: AppTheme.loveRoseDark,
                                ),
                              ),
                              const SizedBox(height: HubSpacing.xxs),
                              Text(
                                '"${m.message}"',
                                style: const TextStyle(
                                  fontSize: HubFontSize.small,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (state.canDeleteLoveMessage(m))
                          IconButton(
                            tooltip: context.l10n.todayLoveDeleteTooltip,
                            icon: const Icon(Icons.close_rounded,
                                size: 18, color: AppTheme.inkMuted),
                            onPressed: () async {
                              deleteWithUndo(
                                ctx,
                                state: state,
                                message: context.l10n.todayLoveDeleted,
                                delete: () => state.deleteLoveMessage(m.id),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                )),
          ];

          if (ctx.hubUsesDialogOverlay) {
            return SizedBox(
              height: math.min(MediaQuery.sizeOf(ctx).height * 0.78, 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      20,
                      HubSpacing.md,
                      HubSpacing.sm,
                      HubSpacing.xs,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.l10n.todayCareTitle,
                            style: TextStyle(
                              fontSize: HubFontSize.heading,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(ctx),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: context.l10n.commonClose,
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      physics: AppTheme.scrollPhysics,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      children: bodyItems,
                    ),
                  ),
                ],
              ),
            );
          }

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.82,
            maxChildSize: 0.94,
            builder: (ctx, scrollCtrl) => ListView(
              controller: scrollCtrl,
              physics: AppTheme.scrollPhysics,
              padding: const EdgeInsets.fromLTRB(20, HubSpacing.md, 20, 28),
              children: [
                const HubSheetHandle(),
                const SizedBox(height: HubSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.todayCareTitle,
                            style: TextStyle(
                              fontSize: HubFontSize.heading,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(ctx),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: HubSpacing.xs),
                ...bodyItems,
              ],
            ),
          );
        },
      ),
    );
  }

  void _showTodayMedicinesSheet(
    BuildContext context,
    FamilyHubState state,
    List<MedicineDose> doses,
  ) {
    showHubAdaptiveSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.cardColor(context),
      dialogMaxWidth: HubBreakpoints.maxFormWidth,
      builder: (ctx) => AnimatedBuilder(
        animation: state,
        builder: (ctx, _) {
          final liveDoses = state.dosesToday(space: _spaceFilter);
          final isDialog = ctx.hubUsesDialogOverlay;
          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                isDialog ? HubSpacing.md : HubSpacing.sm,
                20,
                HubSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!isDialog) ...[
                    const HubSheetHandle(),
                    const SizedBox(height: HubSpacing.sm),
                  ],
                  Row(
                    children: [
                      const SoftIconBadge(
                        icon: Icons.medication_rounded,
                        color: AppTheme.primaryEmerald,
                        size: 42,
                      ),
                      const SizedBox(width: HubSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.l10n.todayMedicinesTitle,
                              style: TextStyle(
                                fontSize: HubFontSize.title,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink(ctx),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isDialog)
                        IconButton(
                          tooltip: context.l10n.commonClose,
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                    ],
                  ),
                  const SizedBox(height: HubSpacing.sm),
                  if (liveDoses.isEmpty)
                    SoftSurfaceCard(
                      padding: const EdgeInsets.all(HubSpacing.md),
                      child: Text(
                        context.l10n.todayMedicinesEmpty,
                        style: TextStyle(color: AppTheme.muted(ctx)),
                      ),
                    )
                  else
                    for (final d in liveDoses) ...[
                      Builder(builder: (itemCtx) {
                        final taken = state.isDoseTakenOn(d);
                        final canMark = state.canMarkDose(d);
                        final canEditAlarm = state.canEditHealth(d.spaceOwner);
                        return SoftSurfaceCard(
                          padding: const EdgeInsets.fromLTRB(HubSpacing.sm,
                              HubSpacing.sm, HubSpacing.xs, HubSpacing.sm),
                          onTap: () {
                            Navigator.pop(ctx);
                            showMedicineDetail(context, state, d);
                          },
                          child: Row(
                            children: [
                              Checkbox(
                                activeColor: AppTheme.primaryEmerald,
                                value: taken,
                                onChanged: canMark
                                    ? (_) {
                                        HubHaptics.light();
                                        state.toggleMedicineTaken(d.alarmId);
                                      }
                                    : null,
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${d.title} (${d.memberName})',
                                      style: TextStyle(
                                        fontSize: HubFontSize.small,
                                        fontWeight: FontWeight.w700,
                                        decoration: taken
                                            ? TextDecoration.lineThrough
                                            : null,
                                        color: AppTheme.ink(ctx),
                                      ),
                                    ),
                                    const SizedBox(height: HubSpacing.xxs),
                                    Text(
                                      '${d.scheduleSummary} • ${d.dosage}',
                                      style: TextStyle(
                                        fontSize: HubFontSize.caption,
                                        color: AppTheme.muted(ctx),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (PlatformCapabilities.canScheduleLocalAlarms &&
                                  canEditAlarm)
                                IconButton(
                                  tooltip: d.alarmEnabled
                                      ? context.l10n.todayMedicineAlarmOff
                                      : context.l10n.todayMedicineAlarmOn,
                                  icon: Icon(
                                    d.alarmEnabled
                                        ? Icons.notifications_active_rounded
                                        : Icons.notifications_off_outlined,
                                    size: 20,
                                    color: d.alarmEnabled
                                        ? AppTheme.primaryEmerald
                                        : AppTheme.muted(ctx),
                                  ),
                                  onPressed: () {
                                    HubHaptics.selection();
                                    state.toggleMedicineAlarmEnabled(d.alarmId);
                                  },
                                ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: HubSpacing.xs),
                    ],
                  const SizedBox(height: HubSpacing.xs),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.medical_services_outlined, size: 18),
                    label: Text(context.l10n.todayOpenHealthNotebook),
                    onPressed: () {
                      Navigator.pop(ctx);
                      state.setTabIndex(2);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildUnifiedRow(
    BuildContext context,
    FamilyHubState state,
    UnifiedCalendarItem item, {
    bool showDate = false,
  }) {
    final spColor = state.spaceSettings(item.space).accentColor;
    final typeColor = item.sourceType.color;
    return InkWell(
      onTap: () {
        HubHaptics.selection();
        showUnifiedCalendarItemDetailSheet(
          context,
          state,
          item,
          onJumpToDateOnCalendar: () => state.openCalendarWithIntent(
            focusDate: item.date,
            spaceFilter: _spaceFilter,
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: HubSpacing.md, vertical: HubSpacing.sm),
        child: Row(
          children: [
            SoftIconBadge(
              icon: item.sourceType.icon,
              color: typeColor,
              size: 38,
            ),
            const SizedBox(width: HubSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (!item.isCommon) ...[
                        StatusPill(
                          label: item.space.shortLabel,
                          backgroundColor: spColor.withValues(alpha: 0.12),
                          textColor: spColor,
                          fontSize: HubFontSize.caption,
                        ),
                        const SizedBox(width: HubSpacing.xs),
                      ],
                      if (showDate)
                        Text(
                          '${item.date.day}/${item.date.month}',
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            fontWeight: FontWeight.w700,
                            color: typeColor,
                          ),
                        )
                      else
                        Flexible(
                          child: Text(
                            item.familySide == null
                                ? item.sourceType.label
                                : '${item.sourceType.label} · ${clanSideLabel(item.familySide, context.l10n)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: HubFontSize.caption,
                              fontWeight: FontWeight.w700,
                              color: typeColor,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Text(
                    item.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: HubFontSize.body,
                      height: 1.3,
                      color: AppTheme.ink(context),
                      decoration:
                          item.isCompleted ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (item.subtitle.isNotEmpty) ...[
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      item.amountVnd != null
                          ? state.maskMoney(item.subtitle)
                          : item.subtitle,
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                size: 18, color: AppTheme.inkMuted),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final now = hubNow();
    final todaySolar = SolarDate.fromDateTime(now);
    final todayLunar = VietnameseLunarCalendar.solarToLunar(todaySolar);
    final weekday = weekdayName(now.weekday, context.l10n);
    final canChi = VietnameseLunarCalendar.getCanChiYear(todayLunar.year);
    final auspicious = VietnameseLunarCalendar.getAuspiciousHours(todaySolar);
    final solarTerm = VietnameseLunarCalendar.getSolarTerm(todaySolar);
    final culturalMarkers =
        VietnameseLunarCalendar.getCulturalMarkersForDate(now);
    final primaryMarker =
        culturalMarkers.isNotEmpty ? culturalMarkers.first : null;
    final matchingHeritage = primaryMarker?.heritageKeyword != null
        ? state.prayerForOccasion(primaryMarker!.heritageKeyword!)
        : null;

    final filteredCare = _spaceFilter == null
        ? state.careSuggestions
        : state.careForSpace(_spaceFilter);
    final filteredMeds = state.dosesToday(space: _spaceFilter);
    final todayAll = state.todayUnifiedItems(spaceFilter: _spaceFilter);
    // Tasks and plan steps have their own sections on Today, so the
    // schedule list shows everything else (events, bills, anniversaries…).
    final todaySchedule = todayAll
        .where((i) =>
            i.sourceType != CalendarSourceType.task &&
            !i.id.startsWith('u_pstep_'))
        .toList();
    // Overdue one-time tasks first, then by time.
    final rawTodayTasks = state.todayTasks(spaceFilter: _spaceFilter)
      ..sort((a, b) {
        final la = state.taskGroup(a, now) == TaskGroup.overdue ? 0 : 1;
        final lb = state.taskGroup(b, now) == TaskGroup.overdue ? 0 : 1;
        if (la != lb) return la - lb;
        return (a.dueTime ?? '99').compareTo(b.dueTime ?? '99');
      });
    final stepsDue = state.planStepsDue(spaceFilter: _spaceFilter, now: now);
    final myTasksList = rawTodayTasks
        .where((t) => state.isTaskAssignedToActingMember(t))
        .toList();
    final todayTasksList = _onlyMyTasks ? myTasksList : rawTodayTasks;
    final upcomingSchedule =
        state.upcomingUnifiedItems(days: 7, spaceFilter: _spaceFilter);

    final nextAnniversary =
        (_spaceFilter == null || _spaceFilter == AppSpace.clan)
            ? state.getNextAnniversary(now)
            : null;
    final totalMeds = filteredMeds.length;
    final takenMeds =
        filteredMeds.where((d) => state.isDoseTakenOn(d, now)).length;
    final pendingCare = filteredCare.where((c) => !c.contacted).length;
    final pendingCount = (totalMeds - takenMeds) +
        pendingCare +
        todayAll.where((i) => isActionableCalendarItem(i) && !i.isCompleted).length;

    final careCards = filteredCare.take(5).toList();
    if (_carePageIdx >= careCards.length && careCards.isNotEmpty) {
      _carePageIdx = 0;
    }

    // Dynamic Hero Theme (Event / Weather / Time of Day)
    // Chỉ dùng thời tiết thật từ vị trí máy (không dùng vị trí/thời tiết giả từ hồ sơ).
    final userWeather = state.hasHereWeather ? state.hereWeather : null;
    final weatherPlace = state.hasHereWeather ? (state.hereProvince ?? '') : '';
    final canRequestWeatherLocation = isMobileNative ||
        LocationWeatherService.debugRequestPermissionOverride != null;
    final isAnnivToday =
        nextAnniversary != null && nextAnniversary.daysUntil == 0;
    final isFestive = heroIsFestive(
      markers: culturalMarkers,
      isAnniversaryToday: isAnnivToday,
      hour: now.hour,
    );
    final isSevereWeather = userWeather != null && userWeather.isSevere;
    final season = state.activeSeasonalTheme;
    final heroAmbient = heroAmbientTheme(
      season: season,
      isAnniversaryToday: isAnnivToday,
      markers: culturalMarkers,
      effectsEnabled: state.appSettings.autoSeasonalTheme &&
          state.appSettings.seasonalThemeOverride == 'auto',
    );
    final List<Color> heroGradient = season.isActive
        ? season.heroGradient
        : (isFestive
            ? const [
                Color(0xFF7C2D12),
                AppTheme.primaryAmberDark,
                Color(0xFF9F1239)
              ]
            : (isSevereWeather
                ? const [
                    AppTheme.primaryDeepPine,
                    Color(0xFF1E3A5F),
                    AppTheme.inkBody
                  ]
                : (now.hour >= 5 && now.hour < 12
                    ? const [
                        Color(0xFF064E3B),
                        AppTheme.primaryEmeraldDark,
                        AppTheme.accentSky
                      ]
                    : (now.hour >= 12 && now.hour < 18
                        ? const [
                            AppTheme.primaryDeepPine,
                            AppTheme.royalIndigo,
                            AppTheme.accentSky
                          ]
                        : const [
                            AppTheme.primaryDeepPine,
                            AppTheme.inkPrimary,
                            Color(0xFF0F5E59)
                          ]))));
    final timeGreeting = now.hour < 11
        ? context.l10n.todayGreetingMorning
        : (now.hour < 14
            ? context.l10n.todayGreetingNoon
            : (now.hour < 18 ? context.l10n.todayGreetingAfternoon : context.l10n.todayGreetingEvening));
    final IconData weatherIcon = userWeather == null
        ? Icons.my_location_rounded
        : weatherIconFor(userWeather.weatherCode,
            night: now.hour < 6 || now.hour >= 18);

    final urgent = state
        .urgentNow(space: _spaceFilter, now: now)
        .where(
          (u) => PlatformCapabilities.canAccessVault || u.kind != 'doc',
        )
        .toList();
    final pendingInvitations = state.pendingInvitationsForMe();
    final showKitchen = (_spaceFilter == null ||
            _spaceFilter == AppSpace.family) &&
        (state.isModuleEnabled(OptionalModule.mealPlan, AppSpace.family) ||
            state.isModuleEnabled(OptionalModule.shopping, AppSpace.family));

    Widget buildHeroBanner() => RepaintBoundary(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            decoration: BoxDecoration(
              borderRadius: HubRadius.lgAll,
              gradient: LinearGradient(
                colors: heroGradient,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: AppTheme.coloredShadow(heroGradient.first),
            ),
            child: ClipRRect(
              borderRadius: HubRadius.lgAll,
              child: Stack(
                children: [
                  // Static pattern on its own layer: painted once, not on
                  // every frame of the seasonal animation.
                  const Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: HeritagePatternPainter(),
                      ),
                    ),
                  ),
                  if (heroAmbient != null)
                    Positioned.fill(
                      child: SeasonalAmbientLayer(theme: heroAmbient),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Row 1: Weather Pill (left) <-> Pending Tasks Pill (right)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            if (userWeather != null ||
                                canRequestWeatherLocation) ...[
                              Flexible(
                                child: Semantics(
                                  container: true,
                                  button: true,
                                  child: MouseRegion(
                                    cursor: SystemMouseCursors.click,
                                    child: GestureDetector(
                                      key: const ValueKey(
                                          'today_hero_weather_pill'),
                                      onTap: userWeather != null
                                          ? () => _refreshCareSignals(
                                              context, state)
                                          : () =>
                                              _requestLocationAndRefreshWeather(
                                                context,
                                                state,
                                              ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white
                                              .withValues(alpha: 0.16),
                                          borderRadius: HubRadius.pillAll,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              weatherIcon,
                                              size: 14,
                                              color: const Color(0xFFFDE68A),
                                            ),
                                            const SizedBox(width: 5),
                                            Flexible(
                                              child: Text(
                                                userWeather != null
                                                    ? '${userWeather.tempC.round()}°C • $weatherPlace'
                                                    : context.l10n.todayTapToUpdateWeather,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.white,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ] else
                              const SizedBox.shrink(),
                            Semantics(
                              container: true,
                              button: true,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  onTap: () {
                                    final targetCtx =
                                        _todayScheduleKey.currentContext;
                                    if (targetCtx != null) {
                                      Scrollable.ensureVisible(
                                        targetCtx,
                                        duration:
                                            const Duration(milliseconds: 300),
                                        curve: Curves.easeOutCubic,
                                      );
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFBBF24),
                                      borderRadius: HubRadius.pillAll,
                                    ),
                                    child: Text(
                                      context.l10n.todayPendingTasks(pendingCount),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF451A03),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Row 2: Personal Greeting (dedicated full line)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '$timeGreeting, ${state.greetingName}',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withValues(alpha: 0.90),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),

                        // Row 3: Solar Date (Full-width focal point)
                        Text(
                          '$weekday, ${todaySolar.formatted}',
                          style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                            height: 1.2,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 5),

                        // Row 4: Lunar Date right beneath Solar Date (Full-width, NO ellipsis truncation!)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                (todayLunar.leap ? context.l10n.todayLunarLineLeap : context.l10n.todayLunarLine)('${todayLunar.day}', '${todayLunar.month}', canChi, solarTerm),
                                softWrap: true,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  height: 1.35,
                                  color: Color(0xFFFDE68A),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Divider(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                        const SizedBox(height: 10),

                        // Row 5: Auspicious Hours (dedicated full line, no truncation)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(
                                Icons.auto_awesome_rounded,
                                size: 14,
                                color: Colors.white.withValues(alpha: 0.82),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                context.l10n.todayAuspiciousHours(auspicious),
                                softWrap: true,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.35,
                                  color: Colors.white.withValues(alpha: 0.90),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),

                        // Row 6: Dynamic Contextual Banner (Cultural Event > Seasonal Greeting > Severe Weather)
                        if (primaryMarker != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: HubRadius.smAll,
                              border: Border.all(
                                color: const Color(0xFFFDE68A)
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.celebration_rounded,
                                    size: 17, color: Color(0xFFFDE68A)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        primaryMarker.title,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                      if (primaryMarker.subtitle.isNotEmpty)
                                        Text(
                                          primaryMarker.subtitle,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: Colors.white
                                                .withValues(alpha: 0.85),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (matchingHeritage != null)
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      foregroundColor: const Color(0xFFFDE68A),
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8),
                                    ),
                                    onPressed: () =>
                                        HeritageModuleView.openArticleReader(
                                      context,
                                      state,
                                      matchingHeritage,
                                    ),
                                    child: Text(
                                      context.l10n.todayPrayerTexts,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                  )
                                else if (primaryMarker.isTombSweepingOccasion)
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      foregroundColor: const Color(0xFFFDE68A),
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8),
                                    ),
                                    onPressed: () => openTombJourney(context),
                                    child: Text(
                                      context.l10n.todayTombVisit,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ] else if (season.isActive &&
                            season.greeting.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: HubRadius.smAll,
                              border: Border.all(
                                color: const Color(0xFFFDE68A)
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(season.icon,
                                    size: 16, color: const Color(0xFFFDE68A)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    season.greetingIn(context.l10n),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else if (isSevereWeather) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.13),
                              borderRadius: HubRadius.smAll,
                            ),
                            child: Row(
                              children: [
                                Icon(weatherIcon,
                                    size: 16, color: const Color(0xFFFDE68A)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    context.l10n.todayWeatherCareNote(weatherPlace, userWeather.conditionLabelFor(context.l10n)),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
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
          ),
        );

    Widget buildUrgentSection() {
      IconData icon(String k) => switch (k) {
            'dose' => Icons.medication_rounded,
            'bill' => Icons.receipt_long_rounded,
            'fee' => Icons.school_outlined,
            'loan' => Icons.account_balance_outlined,
            'doc' => Icons.event_busy_outlined,
            'asset' => Icons.directions_car_outlined,
            'pstep' => Icons.checklist_rounded,
            _ => Icons.task_alt_rounded,
          };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: context.l10n.todayUrgentTitle('${urgent.length}')),
          HubGap.xs,
          HubListGroup(children: [
            for (final u in urgent.take(6))
              HubListRow(
                icon: icon(u.kind),
                iconColor: HubColors.danger(context).fg,
                title: u.title,
                subtitle: u.detail,
                trailing: switch (u.kind) {
                  'dose' => () {
                    final alarmId = int.tryParse(u.id);
                    final dose = alarmId == null
                        ? null
                        : state.medicineDoses
                            .where((d) => d.alarmId == alarmId)
                            .firstOrNull;
                    if (dose == null ||
                        !state.canMarkDose(dose) ||
                        state.isDoseTakenOn(dose, now)) {
                      return const Icon(Icons.chevron_right_rounded);
                    }
                    return HubRowAction(
                      label: context.l10n.commonMarkTaken,
                      onPressed: () {
                        final latest = state.medicineDoses
                            .where((d) => d.alarmId == dose.alarmId)
                            .firstOrNull;
                        if (latest == null ||
                            state.isDoseTakenOn(latest, hubNow())) {
                          return;
                        }
                        state.toggleMedicineTaken(latest.alarmId);
                      },
                    );
                  }(),
                  'task' => () {
                    final task =
                        state.tasks.where((t) => t.id == u.id).firstOrNull;
                    if (task == null ||
                        !state.canCompleteTask(task, now: now)) {
                      return const Icon(Icons.chevron_right_rounded);
                    }
                    return HubRowAction(
                      label: context.l10n.commonDone,
                      onPressed: () => state.toggleTaskCompleted(u.id),
                    );
                  }(),
                  'bill' => HubRowAction(
                      label: context.l10n.commonPaid,
                      onPressed: () => state.toggleRecurringBillPaid(u.id),
                    ),
                  'fee' => () {
                    final fee = state
                        .schoolFeesFor()
                        .where((f) => f.id == u.id)
                        .firstOrNull;
                    if (fee == null || !state.canPaySchoolFee(fee)) {
                      return const Icon(Icons.chevron_right_rounded);
                    }
                    return HubRowAction(
                      label: context.l10n.commonPaid,
                      onPressed: () {
                        state.paySchoolFee(u.id);
                        showHubSnackBar(
                          context,
                          context.l10n.eduAddedToMoney(fee.title),
                          icon: Icons.check_rounded,
                          onUndo: () => state.undoSchoolFee(u.id),
                        );
                      },
                    );
                  }(),
                  _ => const Icon(Icons.chevron_right_rounded),
                },
                onTap: switch (u.kind) {
                  'pstep' => () => openPlanDetail(context, state, u.id),
                  'asset' => () => openVehicle(context, u.id),
                  'task' => () {
                      final t =
                          state.tasks.where((x) => x.id == u.id).firstOrNull;
                      if (t != null) showTaskDetail(context, state, t);
                    },
                  _ => null,
                },
              ),
          ]),
          if (urgent.length > 6)
            Padding(
              padding: const EdgeInsets.only(top: HubSpacing.xxs),
              child: Text(
                context.l10n.todayUrgentMore('${urgent.length - 6}'),
                style: TextStyle(
                  fontSize: HubFontSize.caption,
                  color: AppTheme.muted(context),
                ),
              ),
            ),
        ],
      );
    }

    Widget buildInvitationsSection() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(title: context.l10n.todayInvitationsTitle),
            HubGap.xs,
            HubListGroup(
              children: [
                for (final inv in pendingInvitations)
                  InvitationRow(invitation: inv),
              ],
            ),
          ],
        );

    Widget buildQuickGlanceRow() => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SoftSurfaceCard(
                  padding: const EdgeInsets.all(HubSpacing.md),
                  onTap: () {
                    HubHaptics.selection();
                    _showTodayMedicinesSheet(context, state, filteredMeds);
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const SoftIconBadge(
                            icon: Icons.medication_rounded,
                            color: AppTheme.primaryEmerald,
                            size: 36,
                          ),
                          Text(
                            '$takenMeds/$totalMeds',
                            style: TextStyle(
                              fontSize: HubFontSize.title,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.onTintEmerald(context),
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: HubSpacing.sm),
                      Text(
                        context.l10n.todayTakeMedicine,
                        style: TextStyle(
                          fontSize: HubFontSize.small,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      const SizedBox(height: HubSpacing.xs),
                      ClipRRect(
                        borderRadius: HubRadius.pillAll,
                        child: LinearProgressIndicator(
                          value: totalMeds == 0 ? 0 : takenMeds / totalMeds,
                          minHeight: 6,
                          backgroundColor: AppTheme.surfaceSecondary(context),
                          valueColor: const AlwaysStoppedAnimation(
                            AppTheme.primaryEmerald,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Giỗ tile only when there is a giỗ to show or a clan to look at.
              if (nextAnniversary != null || state.hasClan) ...[
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: SoftSurfaceCard(
                    padding: const EdgeInsets.all(HubSpacing.md),
                    onTap: () {
                      HubHaptics.selection();
                      if (nextAnniversary == null) {
                        state.openCalendarWithIntent(
                            spaceFilter: AppSpace.clan);
                        return;
                      }
                      final dt = nextAnniversary.solarDate.toDateTime();
                      final annivItem = UnifiedCalendarItem(
                        id: 'u_anniv_${VietnameseLunarCalendar.anniversaryOccurrenceKey(nextAnniversary.member.id, nextAnniversary.occurrence)}',
                        sourceId: nextAnniversary.member.id,
                        sourceType: CalendarSourceType.anniversary,
                        space: AppSpace.clan,
                        date: dt,
                        title: state.anniversaryTitle(
                            nextAnniversary.member, nextAnniversary.occurrence),
                        subtitle: [
                          state.anniversaryNote(nextAnniversary.member,
                              nextAnniversary.occurrence),
                          nextAnniversary.member.biography.isNotEmpty
                              ? nextAnniversary.member.biography
                              : nextAnniversary.member.branch,
                        ].whereType<String>().join(' • '),
                        lunarLabel:
                            '${nextAnniversary.member.deathAnniversaryLunar} • ${daysLeftLabel(nextAnniversary.daysUntil, context.l10n)}',
                        heritageKeyword: 'Giỗ', // l10n-ignore: saved value
                        burialMemberId: nextAnniversary.member.id,
                      );
                      showUnifiedCalendarItemDetailSheet(
                        context,
                        state,
                        annivItem,
                        onJumpToDateOnCalendar: () =>
                            state.openCalendarWithIntent(
                          focusDate: dt,
                          spaceFilter: AppSpace.clan,
                        ),
                      );
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const SoftIconBadge(
                              icon: Icons.local_fire_department_rounded,
                              color: AppTheme.primaryAmber,
                              size: 36,
                            ),
                            if (nextAnniversary != null)
                              Flexible(
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                      left: HubSpacing.xs),
                                  child: StatusPill(
                                    label: nextAnniversary.daysUntil == 0
                                        ? context.l10n.commonToday
                                        : '${daysLeftLabel(nextAnniversary.daysUntil, context.l10n)}',
                                    backgroundColor:
                                        AppTheme.tintAmber(context),
                                    textColor: AppTheme.onTintAmber(context),
                                    fontSize: HubFontSize.caption,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: HubSpacing.sm),
                        Text(
                          nextAnniversary != null
                              ? (nextAnniversary.occurrence.isEve
                                  ? context.l10n.commonAnniversaryEveShort(
                                      nextAnniversary.member.relation)
                                  : context.l10n.commonAnniversaryShort(
                                      nextAnniversary.member.relation))
                              : context.l10n.todayClanAnniversaries,
                          style: TextStyle(
                            fontSize: HubFontSize.small,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.ink(context),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: HubSpacing.xxs),
                        Text(
                          nextAnniversary != null
                              ? '${nextAnniversary.member.deathAnniversaryLunar} • ${nextAnniversary.solarDate.formatted}'
                              : context.l10n.todayViewWeek,
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            color: AppTheme.muted(context),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );

    Widget buildTodayTasksSection({required bool showAddButton}) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              title:
                  context.l10n.todayTasksTitle('${todayTasksList.where((t) => !t.isCompletedAt(now)).length}'),
              actionLabel: showAddButton &&
                      state.canAddTaskIn(state.activeSpace) &&
                      (_spaceFilter == null ||
                          _spaceFilter == state.activeSpace)
                  ? context.l10n.todayAddTask
                  : null,
              onAction: showAddButton &&
                      state.canAddTaskIn(state.activeSpace) &&
                      (_spaceFilter == null ||
                          _spaceFilter == state.activeSpace)
                  ? () => openTaskForm(context, state)
                  : null,
            ),
            const SizedBox(height: HubSpacing.xs),
            Row(
              children: [
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(context.l10n.todayFilterAll('${rawTodayTasks.length}')),
                  selected: !_onlyMyTasks,
                  onSelected: (_) {
                    HubHaptics.selection();
                    setState(() => _onlyMyTasks = false);
                  },
                ),
                const SizedBox(width: HubSpacing.xs),
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(
                    Icons.person_pin_rounded,
                    size: 15,
                    color: _onlyMyTasks ? Colors.white : AppTheme.accentTeal,
                  ),
                  label: Text(context.l10n.todayFilterMine('${myTasksList.length}')),
                  selected: _onlyMyTasks,
                  onSelected: (_) {
                    HubHaptics.selection();
                    setState(() => _onlyMyTasks = true);
                  },
                ),
              ],
            ),
            if (_onlyMyTasks) ...[
              const SizedBox(height: HubSpacing.xxs),
              Text(
                context.l10n.todayTasksOf(state.actingDisplayName),
                style: TextStyle(
                  fontSize: HubFontSize.caption,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.muted(context),
                ),
              ),
            ],
            const SizedBox(height: HubSpacing.xs),
            if (todayTasksList.isEmpty)
              SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                child: Text(
                  context.l10n.todayNoTasksFor(state.actingDisplayName),
                  style: TextStyle(
                      fontSize: HubFontSize.small,
                      color: AppTheme.muted(context)),
                ),
              )
            else
              SoftSurfaceCard(
                padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
                child: Column(
                  children: [
                    for (var i = 0; i < todayTasksList.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: 56,
                          endIndent: 16,
                          color: AppTheme.divider(context),
                        ),
                      Builder(builder: (_) {
                        final task = todayTasksList[i];
                        final doneNow = task.isCompletedAt(now);
                        final late =
                            state.taskGroup(task, now) == TaskGroup.overdue;
                        final spColor =
                            state.spaceSettings(task.spaceOwner).accentColor;
                        final assigneeLabel = state.resolveMemberNames(
                          task.assigneeIds,
                          task.assignee,
                        );
                        return InkWell(
                          onTap: () {
                            HubHaptics.selection();
                            showTaskDetail(context, state, task);
                          },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(HubSpacing.xs,
                                HubSpacing.sm, HubSpacing.md, HubSpacing.sm),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Checkbox(
                                  visualDensity: VisualDensity.compact,
                                  activeColor: AppTheme.accentTeal,
                                  value: doneNow,
                                  onChanged: !state.canCompleteTask(task, now: now)
                                      ? null
                                      : (_) {
                                          HubHaptics.light();
                                          state.toggleTaskCompleted(task.id);
                                        },
                                ),
                                const SizedBox(width: HubSpacing.xxs),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              task.title,
                                              style: TextStyle(
                                                fontSize: HubFontSize.body,
                                                fontWeight: FontWeight.w700,
                                                height: 1.3,
                                                decoration: doneNow
                                                    ? TextDecoration.lineThrough
                                                    : null,
                                                color: doneNow
                                                    ? AppTheme.muted(context)
                                                    : AppTheme.ink(context),
                                              ),
                                            ),
                                          ),
                                          if (late) ...[
                                            const SizedBox(width: HubSpacing.xs),
                                            StatusPill.role(
                                              label: context.l10n.commonOverdue,
                                              role: HubColors.danger(context),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: HubSpacing.xxs),
                                      Text.rich(
                                        TextSpan(children: [
                                          TextSpan(
                                            text: task.spaceOwner.shortLabel,
                                            style: TextStyle(
                                              color: AppTheme.accentText(
                                                  context, spColor),
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          if (late)
                                            TextSpan(
                                              text: () {
                                                final parsedDue =
                                                    parseDdMmYyyy(task.dueDate);
                                                final shortDate =
                                                    parsedDue != null
                                                        ? formatDdMm(parsedDue)
                                                        : task.dueDate;
                                                final hasTime = task.dueTime !=
                                                        null &&
                                                    task.dueTime!
                                                        .trim()
                                                        .isNotEmpty;
                                                return ' · ${hasTime ? context.l10n.notebookOverdueOnAt(shortDate, task.dueTime!) : context.l10n.todayOverdue(shortDate)}';
                                              }(),
                                              style: const TextStyle(
                                                color: AppTheme.loveRose,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          TextSpan(
                                            text: late
                                                ? ' · $assigneeLabel'
                                                : ' · $assigneeLabel · ${task.scheduleSummary}',
                                          ),
                                        ]),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: HubFontSize.caption,
                                          color: AppTheme.muted(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(Icons.chevron_right_rounded,
                                    size: 18, color: AppTheme.muted(context)),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
          ],
        );

    Widget buildMedicinesSection() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              title: context.l10n.todayMedicineReminderTitle,
              trailing: StatusPill(
                label: context.l10n.todayMedicinesTaken('$takenMeds', '$totalMeds'),
                backgroundColor: AppTheme.tintEmerald(context),
                textColor: AppTheme.onTintEmerald(context),
                fontSize: HubFontSize.caption,
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            SoftSurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
              child: Column(
                children: [
                  for (var i = 0; i < filteredMeds.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 68,
                        endIndent: 16,
                        color: AppTheme.divider(context),
                      ),
                    _MedicineRow(
                      dose: filteredMeds[i],
                      taken: state.isDoseTakenOn(filteredMeds[i], now),
                      takenAtLabel:
                          state.doseTakenAtLabelOn(filteredMeds[i], now) ?? '',
                      onTapDetail: () =>
                          showMedicineDetail(context, state, filteredMeds[i]),
                      onToggle: state.canMarkDose(filteredMeds[i])
                          ? () {
                              HubHaptics.light();
                              state.toggleMedicineTaken(filteredMeds[i].alarmId);
                            }
                          : null,
                    ),
                  ],
                ],
              ),
            ),
          ],
        );

    Widget buildTodayScheduleSection() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KeyedSubtree(
              key: _todayScheduleKey,
              child: SectionHeader(
                title: context.l10n.todayScheduleTitle('${todaySchedule.length}'),
                actionLabel: context.l10n.todayViewSchedule,
                onAction: () => state.openCalendarWithIntent(
                  focusDate: now,
                  spaceFilter: _spaceFilter,
                ),
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            if (todaySchedule.isEmpty)
              SoftSurfaceCard(
                padding: const EdgeInsets.all(HubSpacing.md),
                child: Row(
                  children: [
                    const SoftIconBadge(
                      icon: Icons.check_circle_outline_rounded,
                      color: AppTheme.primaryEmerald,
                      size: 38,
                    ),
                    const SizedBox(width: HubSpacing.sm),
                    Expanded(
                      child: Text(
                        emptyTodayMessage(upcomingSchedule),
                        style: TextStyle(
                          fontSize: HubFontSize.small,
                          color: AppTheme.muted(context),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              SoftSurfaceCard(
                padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
                child: Column(
                  children: [
                    for (var i = 0; i < todaySchedule.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: 64,
                          endIndent: 16,
                          color: AppTheme.divider(context),
                        ),
                      _buildUnifiedRow(context, state, todaySchedule[i]),
                    ],
                  ],
                ),
              ),
          ],
        );

    Widget buildPlanStepsSection() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(title: context.l10n.todayPlanStepsTitle('${stepsDue.length}')),
            const SizedBox(height: HubSpacing.xs),
            SoftSurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
              child: Column(
                children: [
                  for (var i = 0; i < stepsDue.length && i < 5; i++) ...[
                    if (i > 0)
                      Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                          color: AppTheme.divider(context)),
                    Builder(builder: (_) {
                      final (plan, step) = stepsDue[i];
                      final due = parseDdMmYyyy(step.dueDate)!;
                      final late =
                          due.isBefore(dateOnly(now));
                      final who = state.resolveMemberName(
                          step.assigneeId, step.assignee);
                      final stepDue = parseDdMmYyyy(step.dueDate);
                      final stepDueLabel = stepDue != null
                          ? formatDdMm(stepDue)
                          : step.dueDate;
                      return HubListRow(
                        icon: Icons.checklist_rounded,
                        iconColor: AppTheme.accentViolet,
                        title: step.title,
                        subtitle: [
                          plan.title,
                          if (who.isNotEmpty) who,
                          late
                              ? context.l10n.todayOverdue(stepDueLabel)
                              : context.l10n.commonToday,
                        ].join(' · '),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (late) ...[
                              StatusPill.role(
                                label: context.l10n.commonOverdue,
                                role: HubColors.danger(context),
                              ),
                              const SizedBox(width: HubSpacing.xs),
                            ],
                            Icon(Icons.chevron_right_rounded,
                                size: 18, color: AppTheme.muted(context)),
                          ],
                        ),
                        onTap: () => openPlanDetail(context, state, plan.id),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ],
        );

    Widget buildUpcomingSection() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              title: context.l10n.todayNext7Days('${upcomingSchedule.length}'),
              actionLabel: context.l10n.commonViewAll,
              onAction: () => state.openCalendarWithIntent(
                focusDate: now,
                scrollToWeekSummary: true,
                spaceFilter: _spaceFilter,
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            SoftSurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
              child: Column(
                children: [
                  for (var i = 0; i < upcomingSchedule.take(4).length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 64,
                        endIndent: 16,
                        color: AppTheme.divider(context),
                      ),
                    _buildUnifiedRow(context, state, upcomingSchedule[i],
                        showDate: true),
                  ],
                ],
              ),
            ),
          ],
        );

    Widget buildCareSectionHeader() => SectionHeader(
          title: context.l10n.todayCareTitle,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.onTintEmerald(context),
                  padding:
                      const EdgeInsets.symmetric(horizontal: HubSpacing.xs),
                  textStyle: const TextStyle(
                    fontFamily: AppTheme.fontFamily,
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: () => _showCareManagerSheet(context, state),
                child: Text(context.l10n.todayViewAllCount('${filteredCare.length}')),
              ),
            ],
          ),
        );

    Widget buildEmptyCareCard() => SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          onTap: () => _showCareManagerSheet(context, state),
          child: Row(
            children: [
              const SoftIconBadge(
                icon: Icons.favorite_rounded,
                color: AppTheme.loveRose,
                size: 40,
              ),
              const SizedBox(width: HubSpacing.sm),
              Expanded(
                child: Text(
                  context.l10n.todayCareAllRecent,
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    color: AppTheme.muted(context),
                  ),
                ),
              ),
            ],
          ),
        );

    Widget buildCareCard(
      CareSuggestion c, {
      required bool compactButtons,
      required bool stretchReason,
    }) {
      final tagColor = _careTagColor(c.contextTag);
      final reasonText = Text(
        c.reason,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: HubFontSize.small,
          color: AppTheme.muted(context),
          height: 1.4,
        ),
      );
      return SoftSurfaceCard(
        padding: const EdgeInsets.all(HubSpacing.md),
        onTap: () => c.personId.isEmpty
            ? _showCareManagerSheet(context, state)
            : openMemberProfile(context, c.personId),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PersonMonogramAvatar(
                  name: c.personName,
                  size: 44,
                  startColor: const Color(0xFFF43F5E),
                  endColor: AppTheme.loveRoseDark,
                  badgeIcon: Icons.favorite_rounded,
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.personName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: HubFontSize.body,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      HubGap.xxs,
                      Text(
                        [
                          careTagLabel(c.contextTag, context.l10n),
                          if (c.distanceKm != null && c.distanceKm! >= 30)
                            context.l10n.todayDistanceKm('${c.distanceKm!.round()}'),
                          if (c.contacted) context.l10n.todayCalled,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: HubFontSize.small,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.accentText(context, tagColor),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.commonMoreOptions,
                  icon: Icon(Icons.more_vert_rounded,
                      color: AppTheme.muted(context)),
                  onPressed: () async {
                    final v = await showHubActionSheet<int>(
                      context: context,
                      title: c.personName,
                      actions: [
                        HubSheetAction(0, context.l10n.todayCareVisited,
                            Icons.check_circle_outline_rounded),
                        HubSheetAction(
                            1, context.l10n.todayCareRemindIn3Days, Icons.snooze_rounded),
                      ],
                    );
                    if (v == null || !context.mounted) return;
                    if (v == 0) {
                      HubHaptics.light();
                      state.markCareContacted(c.personId);
                      return;
                    }
                    HubHaptics.selection();
                    state.snoozeCarePerson(c.personId);
                    showHubSnackBar(
                      context,
                      context.l10n.todayCareWillRemind(c.personName),
                      icon: Icons.snooze_rounded,
                      onUndo: () => state.unsnoozeCarePerson(c.personId),
                    );
                  },
                ),
              ],
            ),
            HubGap.xs,
            if (stretchReason) Expanded(child: reasonText) else reasonText,
            if (!stretchReason) HubGap.sm,
            Row(
              children: [
                if (c.phone.isNotEmpty) ...[
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.loveRose,
                        foregroundColor: Colors.white,
                        minimumSize: Size(44, compactButtons ? 42 : 48),
                        padding: compactButtons
                            ? const EdgeInsets.symmetric(horizontal: 10)
                            : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: HubRadius.smAll,
                        ),
                      ),
                      icon: const Icon(Icons.call_rounded, size: 17),
                      label: hubButtonLabel(context.l10n.commonCall),
                      onPressed: () {
                        state.markCareContacted(c.personId);
                        _dial(context, c.personName, c.phone);
                      },
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                ],
                Expanded(
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(44, 42),
                      padding: compactButtons
                          ? const EdgeInsets.symmetric(horizontal: 10)
                          : null,
                      shape: RoundedRectangleBorder(
                        borderRadius: HubRadius.smAll,
                      ),
                    ),
                    icon: const Icon(Icons.mail_outline_rounded, size: 17),
                    label: hubButtonLabel(context.l10n.todayTextMessage),
                    onPressed: () =>
                        _showSendLoveMessageDialog(context, state, c),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    Widget buildWideCareGrid() {
      if (careCards.isEmpty) return buildEmptyCareCard();
      return LayoutBuilder(
        builder: (context, colBox) {
          if (colBox.maxWidth >= 480) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < careCards.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: HubSpacing.sm),
                  SizedBox(
                    height: 224,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: buildCareCard(
                            careCards[i],
                            compactButtons: true,
                            stretchReason: true,
                          ),
                        ),
                        const SizedBox(width: HubSpacing.sm),
                        Expanded(
                          child: i + 1 < careCards.length
                              ? buildCareCard(
                                  careCards[i + 1],
                                  compactButtons: true,
                                  stretchReason: true,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < careCards.length; i++) ...[
                if (i > 0) const SizedBox(height: HubSpacing.sm),
                buildCareCard(
                  careCards[i],
                  compactButtons: true,
                  stretchReason: false,
                ),
              ],
            ],
          );
        },
      );
    }

    Widget buildKitchenSection() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              title: context.l10n.todayKitchenTitle,
              actionLabel: context.l10n.todayWeeklyMenu,
              onAction: () => openKitchenPage(context),
            ),
            const SizedBox(height: HubSpacing.xs),
            const TodayKitchenCard(),
          ],
        );

    Widget buildToolsSection() => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(title: context.l10n.todayToolsTitle),
            const SizedBox(height: HubSpacing.xs),
            const ToolsSection(),
          ],
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        final isWideGrid = context.hubUsesSplitView && availableWidth >= 760;

        return RefreshIndicator(
          color: season.isActive
              ? season.primaryFor(Theme.of(context).brightness)
              : AppTheme.primaryEmerald,
          onRefresh: () async {
            HubHaptics.light();
            await _refreshCareSignals(context, state, showFeedback: false);
          },
          child: isWideGrid
              ? ListView(
                  controller: widget.scrollController,
                  physics: AppTheme.scrollPhysics,
                  padding: hubPagePadding(
                    context,
                    top: HubSpacing.xs,
                    availableWidth: availableWidth,
                    maxWidth: HubBreakpoints.maxWideContentWidth,
                  ),
                  children: [
                    Column(
                      key: const Key('today-wide-body'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _buildWideSpaceFilter(context, state),
                        ),
                        if (_spaceFilter == AppSpace.clan &&
                            !state.hasClan) ...[
                          const SizedBox(height: HubSpacing.sm),
                          const ClanStartPanel(),
                        ],
                        const SizedBox(height: HubSpacing.sm),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 13,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  buildHeroBanner(),
                                  if (urgent.isNotEmpty) ...[
                                    const SizedBox(height: HubSpacing.lg),
                                    buildUrgentSection(),
                                  ],
                                  if (rawTodayTasks.isNotEmpty) ...[
                                    const SizedBox(height: HubSpacing.lg),
                                    buildTodayTasksSection(showAddButton: true),
                                  ],
                                  const SizedBox(height: HubSpacing.lg),
                                  buildCareSectionHeader(),
                                  HubGap.xs,
                                  buildWideCareGrid(),
                                ],
                              ),
                            ),
                            const SizedBox(width: HubSpacing.lg),
                            Expanded(
                              flex: 10,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  buildQuickGlanceRow(),
                                  if (pendingInvitations.isNotEmpty) ...[
                                    const SizedBox(height: HubSpacing.lg),
                                    buildInvitationsSection(),
                                  ],
                                  if (filteredMeds.isNotEmpty) ...[
                                    const SizedBox(height: HubSpacing.lg),
                                    buildMedicinesSection(),
                                  ],
                                  const SizedBox(height: HubSpacing.lg),
                                  buildTodayScheduleSection(),
                                  if (stepsDue.isNotEmpty) ...[
                                    const SizedBox(height: HubSpacing.lg),
                                    buildPlanStepsSection(),
                                  ],
                                  if (upcomingSchedule.isNotEmpty) ...[
                                    const SizedBox(height: HubSpacing.lg),
                                    buildUpcomingSection(),
                                  ],
                                  if (showKitchen) ...[
                                    const SizedBox(height: HubSpacing.lg),
                                    buildKitchenSection(),
                                  ],
                                  const SizedBox(height: HubSpacing.lg),
                                  buildToolsSection(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                )
              : ListView(
                  controller: widget.scrollController,
                  physics: AppTheme.scrollPhysics,
                  padding: hubPagePadding(
                    context,
                    top: HubSpacing.xxs,
                    availableWidth: availableWidth,
                  ),
                  children: [
                    // 0. ALL-SPACES QUICK FILTER ([All icon] | Cá nhân | Gia đình | Dòng họ)
                    if (context.hubUsesSplitView)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _buildWideSpaceFilter(context, state),
                      )
                    else
                      HubSpaceFilterBar(
                        state: state,
                        selectedSpace: _spaceFilter,
                        allTooltip: context.l10n.todayAllSpacesTooltip,
                        onChanged: (sp) => setState(() => _spaceFilter = sp),
                      ),
                    if (_spaceFilter == AppSpace.clan && !state.hasClan) ...[
                      const SizedBox(height: HubSpacing.sm),
                      const ClanStartPanel(),
                    ],
                    const SizedBox(height: HubSpacing.sm),

                    // 1. DYNAMIC LIVING HERO BANNER — OPTION A LAYOUT + SEASONAL AMBIENT LAYER
                    buildHeroBanner(),

                    HubGap.lg,

                    // Late things first: forgotten doses, overdue tasks, bills…
                    if (urgent.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: HubSpacing.lg),
                        child: buildUrgentSection(),
                      ),

                    // Invitations waiting for my answer (giỗ, cơm cuối tuần…).
                    if (pendingInvitations.isNotEmpty) ...[
                      buildInvitationsSection(),
                      HubGap.lg,
                    ],

                    // 3. QUICK GLANCE 2-UP TILES (Direct Deep-Link into Today Medicines & Anniversary Detail!)
                    buildQuickGlanceRow(),

                    // 4B. VIỆC CẦN LÀM HÔM NAY (Rõ ràng Tất cả vs Của tôi + tách chạm Checkbox / Xem chi tiết)
                    if (rawTodayTasks.isNotEmpty) ...[
                      const SizedBox(height: HubSpacing.lg),
                      buildTodayTasksSection(showAddButton: false),
                    ],

                    // 5. CỮ THUỐC HÔM NAY (All spaces or filtered)
                    if (filteredMeds.isNotEmpty) ...[
                      const SizedBox(height: HubSpacing.lg),
                      buildMedicinesSection(),
                    ],

                    // 4. LỊCH & VIỆC HÔM NAY TỪ TẤT CẢ KHÔNG GIAN
                    const SizedBox(height: HubSpacing.lg),
                    buildTodayScheduleSection(),

                    // Steps of running plans due today or late.
                    if (stepsDue.isNotEmpty) ...[
                      const SizedBox(height: HubSpacing.lg),
                      buildPlanStepsSection(),
                    ],

                    if (upcomingSchedule.isNotEmpty) ...[
                      const SizedBox(height: HubSpacing.lg),
                      buildUpcomingSection(),
                    ],

                    // 2. NHỊP CẦU YÊU THƯƠNG
                    buildCareSectionHeader(),
                    HubGap.xs,
                    if (careCards.isEmpty)
                      buildEmptyCareCard()
                    else ...[
                      // Full-bleed carousel: breaks out of the page padding so cards slide
                      // edge to edge; the current card keeps the page margins and the
                      // neighbours peek in on both sides.
                      LayoutBuilder(builder: (context, box) {
                        const bleed = HubSpacing.md;
                        const gap = HubSpacing.xs;
                        final viewport = box.maxWidth + bleed * 2;
                        final fraction = (box.maxWidth + gap) / viewport;
                        if ((_carePageCtrl.viewportFraction - fraction).abs() >
                            0.001) {
                          final old = _carePageCtrl;
                          _carePageCtrl = PageController(
                            viewportFraction: fraction,
                            initialPage: _carePageIdx,
                          );
                          WidgetsBinding.instance
                              .addPostFrameCallback((_) => old.dispose());
                        }
                        return SizedBox(
                          height: 248,
                          child: OverflowBox(
                            minWidth: viewport,
                            maxWidth: viewport,
                            child: PageView.builder(
                              controller: _carePageCtrl,
                              itemCount: careCards.length,
                              onPageChanged: (idx) =>
                                  setState(() => _carePageIdx = idx),
                              itemBuilder: (ctx, idx) {
                                return Padding(
                                  padding: const EdgeInsets.only(
                                      left: gap / 2,
                                      right: gap / 2,
                                      bottom: HubSpacing.xxs),
                                  child: buildCareCard(
                                    careCards[idx],
                                    compactButtons: false,
                                    stretchReason: true,
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                      }),
                      if (careCards.length > 1) ...[
                        const SizedBox(height: HubSpacing.xs),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(careCards.length, (i) {
                            final active = i == _carePageIdx;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              margin: const EdgeInsets.symmetric(
                                  horizontal: HubSpacing.xxs),
                              width: active ? 18 : 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: active
                                    ? AppTheme.loveRose
                                    : AppTheme.muted(context)
                                        .withValues(alpha: 0.3),
                                borderRadius: HubRadius.pillAll,
                              ),
                            );
                          }),
                        ),
                      ],
                    ],

                    const SizedBox(height: HubSpacing.md),

                    // 6. TONIGHT'S DINNER & SHARED SHOPPING LIST (visible in All or Family)
                    if (showKitchen) ...[
                      const SizedBox(height: HubSpacing.lg),
                      buildKitchenSection(),
                    ],

                    // TIỆN ÍCH: mini apps, the same whatever the space filter.
                    const SizedBox(height: HubSpacing.lg),
                    buildToolsSection(),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildWideSpaceFilter(BuildContext context, FamilyHubState state) {
    return HubWideSpaceFilterBar(
      state: state,
      selectedSpace: _spaceFilter,
      label: context.l10n.todayFilterLabel,
      allTooltip: context.l10n.todayAllSpacesTooltip,
      onChanged: (sp) => setState(() => _spaceFilter = sp),
    );
  }
}

class _MedicineRow extends StatelessWidget {
  final MedicineDose dose;
  final bool taken;
  final String takenAtLabel;
  final VoidCallback onTapDetail;
  final VoidCallback? onToggle;

  const _MedicineRow({
    required this.dose,
    required this.taken,
    required this.takenAtLabel,
    required this.onTapDetail,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTapDetail,
      child: Padding(
        padding: const EdgeInsets.all(HubSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SoftIconBadge(
              icon: taken
                  ? Icons.check_circle_rounded
                  : Icons.medication_rounded,
              color: taken ? AppTheme.primaryEmerald : AppTheme.loveRose,
            ),
            const SizedBox(width: HubSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Full-width medicine title, never truncated
                  Text(
                    '${dose.title} • ${dose.timeLabel}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: HubFontSize.body,
                      height: 1.3,
                      color: AppTheme.ink(context),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          taken
                              ? context.l10n.todayMedicineTakenAt(takenAtLabel)
                              : '${dose.memberName} • ${dose.dosage}',
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            color: taken
                                ? AppTheme.onTintEmerald(context)
                                : AppTheme.muted(context),
                          ),
                        ),
                      ),
                      if (onToggle != null) ...[
                        const SizedBox(width: HubSpacing.xs),
                        // Cùng kiểu nút với việc cần làm: chưa uống thì nút
                        // nhạt "Đã uống"; uống rồi thì nút viền để hoàn tác.
                        HubRowAction(
                          label: taken
                              ? context.l10n.commonUndo
                              : context.l10n.commonMarkTaken,
                          outlined: taken,
                          onPressed: onToggle!,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Icon for a WMO weather code, by day or night.
IconData weatherIconFor(int code, {bool night = false}) {
  if (code >= 95) return Icons.thunderstorm_rounded;
  if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) {
    return Icons.water_drop_rounded;
  }
  if ((code >= 71 && code <= 77) || code == 85 || code == 86) {
    return Icons.ac_unit_rounded;
  }
  if (code == 45 || code == 48) return Icons.foggy;
  if (code == 3) return Icons.cloud_rounded;
  if (code == 1 || code == 2) {
    return night ? Icons.nights_stay_rounded : Icons.wb_cloudy_rounded;
  }
  return night ? Icons.bedtime_rounded : Icons.wb_sunny_rounded;
}
