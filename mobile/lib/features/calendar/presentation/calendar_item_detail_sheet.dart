import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/material.dart';
import '../../vehicles/presentation/vehicle_screens.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../events/presentation/invitation_screens.dart';
import '../../notebook/presentation/heritage_module_view.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/utils/hub_clock.dart';


/// Shared Material 3 Bottom Sheet displaying full details & 1-tap actions for any
/// [UnifiedCalendarItem] — used identically by both TodayScreen and CalendarScreen.
void showUnifiedCalendarItemDetailSheet(
  BuildContext context,
  FamilyHubState state,
  UnifiedCalendarItem item, {
  void Function(CustomCalendarEvent event)? onEditCustomEvent,
  VoidCallback? onJumpToDateOnCalendar,
}) {
  final isCustom = item.id.startsWith('u_ev_');
  final isBill = item.id.startsWith('u_bill_');
  final isLoan = item.id.startsWith('u_loan_');
  final isVaccine = item.id.startsWith('u_vac_');
  final isVehicleInsp = item.id.startsWith('u_veh_');
  final isTask = item.id.startsWith('u_task_');
  // Where a văn khấn could be assigned from here: this exact event, else
  // its kind of occasion.
  final occasionKey = FamilyHubState.specificOccasionKey(item) ??
      item.heritageKeyword ??
      (item.sourceType == CalendarSourceType.anniversary ? 'Giỗ' : null);
  final matchedHeritage = state.prayerForCalendarItem(item);
  final burialMember = item.burialMemberId != null
      ? state.genealogy.findMember(item.burialMemberId!)
      : null;
  final hasBurialRoute = burialMember != null && burialMember.hasBurialInfo;
  // Invitations attach to custom events and family-tree giỗ, one per
  // occurrence.
  final customEv = isCustom ? state.customEvents.where((e) => e.id == item.sourceId).firstOrNull : null;
  final inviteKey = state.invitationKeyForItem(item);
  final invitation = state.invitationForEventKey(inviteKey);
  final now = hubNow();
  final isUpcoming = !item.date
      .isBefore(DateTime(now.year, now.month, now.day));
  final canStartInvite = invitation == null &&
      isUpcoming &&
      (isCustom || item.id.startsWith('u_anniv_')) &&
      item.space != AppSpace.personal &&
      state.canInviteIn(item.space);

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.cardColor(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, HubSpacing.md, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const HubSheetHandle(),
            const SizedBox(height: HubSpacing.md),
            Row(
              children: [
                if (!item.isCommon) ...[
                  StatusPill(
                    label: item.space.shortLabel,
                    backgroundColor: state
                        .spaceSettings(item.space)
                        .accentColor
                        .withValues(alpha: 0.14),
                    textColor: state.spaceSettings(item.space).accentColor,
                  ),
                  const SizedBox(width: HubSpacing.xs),
                ],
                StatusPill(
                  label: item.sourceType.label,
                  backgroundColor:
                      item.sourceType.color.withValues(alpha: 0.14),
                  textColor: item.sourceType.color,
                ),
              ],
            ),
            const SizedBox(height: HubSpacing.sm),
            Text(
              item.title,
              style: TextStyle(
                fontSize: HubFontSize.title,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink(ctx),
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
            Text(
              'Ngày ${item.date.day}/${item.date.month}/${item.date.year}'
              '${item.lunarLabel != null ? " • ${item.lunarLabel}" : ""}',
              style: TextStyle(
                fontSize: HubFontSize.small,
                fontWeight: FontWeight.w700,
                color: AppTheme.onTintAmber(ctx),
              ),
            ),
            if (customEv != null && customEv.place.isNotEmpty) ...[
              const SizedBox(height: HubSpacing.xs),
              InkWell(
                onTap: () => launchUrl(
                  Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(customEv.place)}'),
                  mode: LaunchMode.externalApplication,
                ),
                child: Row(
                  children: [
                    Icon(Icons.place_outlined, size: 18, color: AppTheme.muted(ctx)),
                    const SizedBox(width: HubSpacing.xxs),
                    Expanded(
                      child: Text(customEv.place,
                          style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.ink(ctx))),
                    ),
                    Text('Chỉ đường',
                        style: TextStyle(fontSize: HubFontSize.small, fontWeight: FontWeight.w700, color: AppTheme.primaryEmerald)),
                  ],
                ),
              ),
            ],
            if (customEv != null && customEv.attendeeNames.isNotEmpty) ...[
              const SizedBox(height: HubSpacing.xs),
              Text('Người dự: ${customEv.attendeeNames.join(', ')}',
                  style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.ink(ctx))),
            ],
            if (customEv != null && customEv.remindBefore != null) ...[
              const SizedBox(height: HubSpacing.xxs),
              Text(
                'Nhắc trước ${customEv.remindBefore! >= 1440 ? '${customEv.remindBefore! ~/ 1440} ngày' : '${customEv.remindBefore! ~/ 60} giờ'}',
                style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(ctx)),
              ),
            ],
            if (item.amountVnd != null) ...[
              const SizedBox(height: HubSpacing.xs),
              Text(
                'Số tiền dự kiến: ${state.maskMoney(formatVnd(item.amountVnd!))}',
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.onTintEmerald(ctx),
                ),
              ),
            ],
            if (item.subtitle.isNotEmpty) ...[
              const SizedBox(height: HubSpacing.xs),
              Text(
                item.amountVnd != null
                    ? state.maskMoney(item.subtitle)
                    : item.subtitle,
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  color: AppTheme.muted(ctx),
                  height: 1.45,
                ),
              ),
            ],
            if (hasBurialRoute) ...[
              const SizedBox(height: HubSpacing.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(HubSpacing.sm),
                decoration: BoxDecoration(
                  color: AppTheme.subtleBg(ctx),
                  borderRadius: HubRadius.smAll,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.location_on_rounded,
                      size: 20,
                      color: AppTheme.onTintEmerald(ctx),
                    ),
                    const SizedBox(width: HubSpacing.xs),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            burialMember.burialPlace.isNotEmpty
                                ? burialMember.burialPlace
                                : 'Vị trí mộ phần đã lưu',
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(ctx),
                            ),
                          ),
                          if (burialMember.burialNote.isNotEmpty)
                            Text(
                              burialMember.burialNote,
                              style: TextStyle(
                                fontSize: HubFontSize.caption,
                                color: AppTheme.muted(ctx),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: HubSpacing.md),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isTask)
                  FilledButton.icon(
                    icon: Icon(item.isCompleted
                        ? Icons.undo_rounded
                        : Icons.check_circle_rounded),
                    label: Text(item.isCompleted
                        ? 'Đánh dấu chưa xong'
                        : 'Đánh dấu đã hoàn thành'),
                    onPressed: () {
                      HubHaptics.light();
                      state.toggleTaskCompleted(item.sourceId);
                      Navigator.pop(ctx);
                    },
                  ),
                if (isBill)
                  FilledButton.icon(
                    icon: Icon(item.isCompleted
                        ? Icons.undo_rounded
                        : Icons.check_circle_rounded),
                    label: Text(item.isCompleted
                        ? 'Đánh dấu chưa trả'
                        : 'Đánh dấu đã trả'),
                    onPressed: () {
                      HubHaptics.light();
                      state.toggleRecurringBillPaid(item.sourceId);
                      Navigator.pop(ctx);
                    },
                  ),
                if (isLoan)
                  FilledButton.icon(
                    icon: const Icon(Icons.check_circle_rounded),
                    label: Text(item.isCompleted
                        ? 'Hoàn tác kỳ này'
                        : 'Xác nhận đã đóng kỳ này'),
                    onPressed: () {
                      HubHaptics.light();
                      state.toggleLoanPaid(item.sourceId);
                      Navigator.pop(ctx);
                    },
                  ),
                if (isVaccine)
                  FilledButton.icon(
                    icon: const Icon(Icons.vaccines_rounded),
                    label: Text(item.isCompleted
                        ? 'Đánh dấu chưa tiêm'
                        : 'Đánh dấu đã tiêm'),
                    onPressed: () {
                      HubHaptics.light();
                      state.toggleVaccine(item.sourceId);
                      Navigator.pop(ctx);
                    },
                  ),
                if (isVehicleInsp)
                  FilledButton.icon(
                    icon: const Icon(Icons.directions_car_outlined),
                    label: const Text('Xem xe'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      openVehicle(context, item.sourceId);
                    },
                  ),
                if (hasBurialRoute) ...[
                  const SizedBox(height: HubSpacing.xs),
                  FilledButton.icon(
                    icon: const Icon(Icons.directions_rounded, size: 19),
                    label: const Text('Chỉ đường tới mộ'),
                    onPressed: () async {
                      await NativeActionsService.openGoogleMapsNavigation(
                        lat: burialMember.burialLat,
                        lng: burialMember.burialLng,
                        queryLabel: burialMember.burialPlace,
                      );
                    },
                  ),
                ],
                if (matchedHeritage == null &&
                    occasionKey != null &&
                    FamilyHubState.isRitualCalendarItem(item) &&
                    state.allPrayerArticles().isNotEmpty) ...[
                  const SizedBox(height: HubSpacing.xs),
                  TextButton.icon(
                    icon: const Icon(Icons.auto_stories_outlined, size: 19),
                    label: const Text('Gán văn khấn cho dịp này'),
                    onPressed: () async {
                      final pick = await showHubSelectSheet<String>(
                        context: ctx,
                        title: 'Chọn bài văn khấn',
                        selectedValue: null,
                        options: [
                          for (final a in state.allPrayerArticles())
                            HubSelectOption(
                              value: a.id,
                              label: a.title,
                              subtitle: a.occasions.isEmpty
                                  ? null
                                  : 'Đang dùng cho: ${a.occasions.map(state.occasionLabel).join(', ')}',
                            ),
                        ],
                      );
                      final id = pick?.value;
                      if (id == null) return;
                      state.assignPrayer(id, occasionKey);
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        showHubSnackBar(context,
                            'Đã gán văn khấn cho ${state.occasionLabel(occasionKey)}.',
                            icon: Icons.check_rounded);
                      }
                    },
                  ),
                ],
                if (matchedHeritage != null) ...[
                  const SizedBox(height: HubSpacing.xs),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.auto_stories_rounded, size: 19),
                    label: const Text('Đọc văn khấn'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      HeritageModuleView.openArticleReader(
                        context,
                        state,
                        matchedHeritage,
                      );
                    },
                  ),
                ],
                if (invitation != null) ...[
                  const SizedBox(height: HubSpacing.xs),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.groups_rounded, size: 19),
                    label: Text(
                      'Lời mời · ${invitationStatusLine(state, invitation)}',
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      openInvitation(context, invitation.id);
                    },
                  ),
                ] else if (canStartInvite) ...[
                  const SizedBox(height: HubSpacing.xs),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.group_add_rounded, size: 19),
                    label: const Text('Mời mọi người'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      showInvitationForm(
                        context,
                        eventKey: inviteKey,
                        title: item.title,
                        eventDate: item.date,
                        space: item.space,
                      );
                    },
                  ),
                ],
                if (isCustom && onEditCustomEvent != null) ...[
                  const SizedBox(height: HubSpacing.xs),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.edit_rounded, size: 18),
                          label: hubButtonLabel('Sửa'),
                          onPressed: () {
                            final found = state.customEvents
                                .where((e) => e.id == item.sourceId)
                                .toList();
                            Navigator.pop(ctx);
                            if (found.isNotEmpty) {
                              onEditCustomEvent(found.first);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: hubDangerOutlinedStyle(ctx),
                          icon: const Icon(Icons.delete_rounded, size: 18),
                          label: hubButtonLabel('Xóa'),
                          onPressed: () async {
                            deleteWithUndo(
                              ctx,
                              state: state,
                              message: 'Đã xoá lịch.',
                              delete: () => state.removeCustomEvent(item.sourceId),
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
                if (onJumpToDateOnCalendar != null) ...[
                  const SizedBox(height: HubSpacing.xs),
                  TextButton.icon(
                    icon: const Icon(Icons.calendar_month_rounded, size: 18),
                    label: const Text('Xem ngày này trên Lịch tuần'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      onJumpToDateOnCalendar();
                    },
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
