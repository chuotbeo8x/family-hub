import 'package:flutter/material.dart';
import '../../scholarship/presentation/scholarship_screens.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../events/presentation/invitation_screens.dart';
import 'conversation_screens.dart';
import '../../clan_fund/presentation/clan_fund_screen.dart';
import '../../onboarding/presentation/sign_in_screen.dart';
import '../../../core/utils/money_format.dart';
import 'notification_grouping.dart';
import '../../../core/utils/hub_clock.dart';

/// Unified Notification Center, Structured 3-Channel Messaging, and Action/RSVP Inbox (v12).
/// Opened from the AppBar Bell + Badge icon so Bottom Navigation stays clean at 4 tabs.
class InboxHubScreen extends StatefulWidget {
  final int initialTab; // 0 = Thông báo, 1 = Tin nhắn, 2 = Cần duyệt & RSVP

  const InboxHubScreen({
    super.key,
    this.initialTab = 0,
  });

  @override
  State<InboxHubScreen> createState() => _InboxHubScreenState();
}

class _InboxHubScreenState extends State<InboxHubScreen> {
  late int _activeTab = widget.initialTab;

  // Notification filters
  AppSpace? _notifSpaceFilter;
  String _notifModeFilter = 'all'; // 'all' | 'unread' | 'action'
  int _visibleNotifLimit = 20;
  bool _showReadNotifs = false;
  final Set<String> _expandedNotifGroups = {};

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final unreadNotifs = state.unreadNotificationCount;
    final unreadMsgs = state.unreadMessagesCount();
    final pendingApprovals = state.reviewableClaimRequests.length +
        (PlatformCapabilities.canAccessVault &&
                state.canManageVaultBreakGlass(AppSpace.family) &&
                state.emergencyGrant.isValidAt(hubNow())
            ? 1
            : 0) +
        state.reviewableTreeChanges.length +
        (state.canManageFund ? state.pendingFundEntries.length : 0) +
        (state.canReviewScholarship ? state.pendingScholarships.length : 0);

    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        title: const Text(
          'Hộp thư & thông báo',
          style: TextStyle(fontSize: HubFontSize.title, fontWeight: FontWeight.w700),
        ),
        actions: [
          if (_activeTab == 0 && unreadNotifs > 0)
            TextButton.icon(
              icon: const Icon(Icons.done_all_rounded, size: 18),
              label: const Text('Đọc hết'),
              onPressed: () {
                HubHaptics.light();
                state.markAllNotificationsRead();
                showHubSnackBar(
                  context,
                  'Đã đọc hết.',
                  icon: Icons.done_all_rounded,
                );
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.xxs, HubSpacing.md, HubSpacing.sm),
            // No icons here: with unread counts, icon + text gets cut off
            // on phones ('Thông báo…').
            child: HubSegmentedBar<int>(
              value: _activeTab,
              items: [
                (
                  value: 0,
                  label: unreadNotifs > 0
                      ? 'Thông báo ($unreadNotifs)'
                      : 'Thông báo',
                  icon: null,
                ),
                (
                  value: 1,
                  label:
                      unreadMsgs > 0 ? 'Tin nhắn ($unreadMsgs)' : 'Tin nhắn',
                  icon: null,
                ),
                (
                  value: 2,
                  label: pendingApprovals > 0
                      ? 'Cần duyệt ($pendingApprovals)'
                      : 'Cần duyệt',
                  icon: null,
                ),
              ],
              onChanged: (idx) => setState(() => _activeTab = idx),
            ),
          ),
          Expanded(
            child: switch (_activeTab) {
              0 => _buildNotificationsTab(context, state),
              1 => const ConversationListView(),
              _ => _buildApprovalsAndRsvpTab(context, state),
            },
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // TAB 0: ACTIONABLE NOTIFICATIONS
  // =========================================================================
  Widget _buildNotificationsTab(BuildContext context, FamilyHubState state) {
    final items = state.computeInboxNotifications(
      spaceFilter: _notifSpaceFilter,
      unreadOnly: _notifModeFilter == 'unread',
      actionableOnly: _notifModeFilter == 'action',
    );
    final sections = splitIntoSections(items);
    final filtered = _notifSpaceFilter != null || _notifModeFilter != 'all';
    final unread = state.unreadNotificationCount;

    return ListView(
      physics: AppTheme.scrollPhysics,
      padding: hubPagePadding(context, top: 2, bottom: 28),
      children: [
        if (state.isCurrentlyInQuietHours) ...[
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: HubSpacing.md,
              vertical: HubSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: AppTheme.tintIndigo(context),
              borderRadius: HubRadius.smAll,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.bedtime_rounded,
                  size: 20,
                  color: AppTheme.onTintIndigo(context),
                ),
                HubGap.xs,
                Expanded(
                  child: Text(
                    'Giờ yên tĩnh ${state.appSettings.quietStart}–${state.appSettings.quietEnd}, chỉ SOS đổ chuông.',
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      color: AppTheme.onTintIndigo(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
          HubGap.sm,
        ],
        // Kept exactly as before (DEC-025).
        HubSpaceFilterBar(
          state: state,
          selectedSpace: _notifSpaceFilter,
          allTooltip: 'Tất cả không gian',
          onChanged: (sp) => setState(() {
            _notifSpaceFilter = sp;
            _visibleNotifLimit = 20;
          }),
        ),
        HubGap.xs,
        // One row instead of three chips that wrapped onto two lines.
        HubSegmentedBar<String>(
          value: _notifModeFilter,
          items: [
            (value: 'all', label: 'Tất cả', icon: null),
            (
              value: 'unread',
              label: unread > 0 ? 'Chưa đọc $unread' : 'Chưa đọc',
              icon: null,
            ),
            (value: 'action', label: 'Cần làm', icon: null),
          ],
          onChanged: (v) => setState(() {
            _notifModeFilter = v;
            _visibleNotifLimit = 20;
          }),
        ),
        if (items.isEmpty) ...[
          HubGap.md,
          HubEmptyState(
            icon: Icons.notifications_none_rounded,
            title: 'Không có thông báo nào',
            subtitle: filtered
                ? 'Chọn "Tất cả" để xem mọi thông báo.'
                : 'Chưa có thông báo.',
            actionLabel: filtered ? 'Xem tất cả' : null,
            onAction: filtered
                ? () => setState(() {
                      _notifSpaceFilter = null;
                      _notifModeFilter = 'all';
                    })
                : null,
          ),
        ] else
          for (final entry in sections.entries)
            ..._buildNotificationSection(context, state, entry.key, entry.value),
      ],
    );
  }

  List<Widget> _buildNotificationSection(
    BuildContext context,
    FamilyHubState state,
    NotificationSection section,
    List<HubNotification> list,
  ) {
    final isRead = section == NotificationSection.read;
    final collapsed = isRead && !_showReadNotifs;
    final shown = isRead ? list.take(_visibleNotifLimit).toList() : list;
    final entries = groupNotifications(shown);

    return [
      HubGap.lg,
      SectionHeader(
        title: '${section.title} (${list.length})',
        actionLabel: isRead
            ? (collapsed ? 'Hiện' : 'Thu gọn')
            : (list.any((n) => !n.isRead) ? 'Đọc hết' : null),
        onAction: isRead
            ? () => setState(() => _showReadNotifs = !_showReadNotifs)
            : () => _readBatch(context, state, list),
      ),
      if (!collapsed) ...[
        HubGap.xs,
        HubListGroup(
          children: [
            for (final entry in entries)
              switch (entry) {
                SingleNotification(:final item) =>
                  _buildNotificationRow(context, state, item),
                NotificationGroup() =>
                  _buildNotificationGroupRow(context, state, section, entry),
              },
          ],
        ),
        if (isRead && list.length > _visibleNotifLimit)
          HubLoadMore(
            remaining: list.length - _visibleNotifLimit,
            onPressed: () => setState(() => _visibleNotifLimit += kHubPageSize),
          ),
      ],
    ];
  }

  /// One compact notification line: icon · title/details · one action · ⋮.
  Widget _buildNotificationRow(
    BuildContext context,
    FamilyHubState state,
    HubNotification item, {
    bool nested = false,
  }) {
    final (icon, color) = notificationVisual(item.category);
    // Only emergencies get a coloured background; urgency of everything
    // else is shown by its section.
    final emergency =
        item.priority == NotificationPriority.p0Emergency && !item.isRead;
    final action = item.actionType.shortLabel;
    final role = HubColors.accent(context, color);

    return HubListRow(
      icon: icon,
      iconColor: color,
      nested: nested,
      title: shortNotificationTitle(item),
      subtitle: item.body,
      meta: notificationMetaLine(item),
      unread: !item.isRead,
      highlight: emergency ? HubColors.danger(context) : null,
      onTap: () => _openNotification(context, state, item),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (action != null)
            HubRowAction(
              label: action,
              background: role.tint,
              foreground: role.onTint,
              onPressed: () => _executeNotificationAction(context, state, item),
            ),
          IconButton(
            tooltip: 'Thêm lựa chọn',
            icon: Icon(Icons.more_vert_rounded, color: AppTheme.muted(context)),
            onPressed: () async {
              final choice = await showHubActionSheet<String>(
                context: context,
                title: shortNotificationTitle(item),
                actions: [
                  const HubSheetAction('snooze', 'Nhắc lại sau 30 phút', Icons.snooze_rounded),
                  const HubSheetAction('hide', 'Ẩn thông báo', Icons.visibility_off_outlined),
                  if (state.muteLabelFor(item.category) != null)
                    HubSheetAction('mute', state.muteLabelFor(item.category)!, Icons.notifications_off_outlined),
                ],
              );
              if (choice == null || !context.mounted) return;
              if (choice == 'mute') {
                state.muteNotificationCategory(item.category);
                showHubSnackBar(
                  context,
                  'Đã tắt loại nhắc này. Bật lại trong Cài đặt, mục Thông báo.',
                  icon: Icons.notifications_off_outlined,
                  undoLabel: 'Bật lại',
                  onUndo: () => state.muteNotificationCategory(item.category, mute: false),
                );
                return;
              }
              if (choice == 'snooze') {
                state.snoozeNotification(item.id, const Duration(minutes: 30));
                showHubSnackBar(
                  context,
                  'Sẽ nhắc lại sau 30 phút.',
                  icon: Icons.snooze_rounded,
                );
                return;
              }
              deleteWithUndo(
                context,
                state: state,
                message: 'Đã ẩn thông báo.',
                delete: () => state.archiveNotification(item.id),
              );
            },
          ),
        ],
      ),
    );
  }

  /// "Uống thuốc · 3 cữ" — one line that opens to show each item.
  /// Marks every unread note in [items] (a group or a section) as read,
  /// with a way back.
  void _readBatch(
    BuildContext context,
    FamilyHubState state,
    List<HubNotification> items,
  ) {
    final ids = [for (final n in items) if (!n.isRead) n.id];
    if (ids.isEmpty) return;
    HubHaptics.light();
    state.markNotificationsRead(ids);
    showHubSnackBar(
      context,
      'Đã đọc ${ids.length} nhắc.',
      icon: Icons.done_all_rounded,
      onUndo: () => state.markNotificationsUnread(ids),
    );
  }

  Widget _buildNotificationGroupRow(
    BuildContext context,
    FamilyHubState state,
    NotificationSection section,
    NotificationGroup group,
  ) {
    final key = '${section.name}_${group.category.name}';
    final expanded = _expandedNotifGroups.contains(key);
    final (icon, color) = notificationVisual(group.category);
    final preview = group.items.map(shortNotificationTitle).join(', ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => setState(() {
            if (!_expandedNotifGroups.remove(key)) _expandedNotifGroups.add(key);
          }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              HubSpacing.md,
              HubSpacing.sm,
              HubSpacing.xs,
              HubSpacing.sm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SoftIconBadge(icon: icon, color: color, size: 36),
                HubGap.sm,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.title,
                        style: TextStyle(
                          fontSize: HubFontSize.body,
                          fontWeight: group.unreadCount > 0
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      HubGap.xxs,
                      Text(
                        preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: HubFontSize.small,
                          color: AppTheme.inkSecondaryOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
                if (group.unreadCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: HubSpacing.xxs),
                    child: HubRowAction(
                      label: 'Đọc hết',
                      outlined: true,
                      onPressed: () =>
                          _readBatch(context, state, group.items),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(HubSpacing.xs),
                  child: Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    semanticLabel: expanded ? 'Thu gọn' : 'Mở ra',
                    color: AppTheme.muted(context),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (expanded)
          for (final item in group.items) ...[
            Divider(height: 1, indent: 64, color: AppTheme.divider(context)),
            _buildNotificationRow(context, state, item, nested: true),
          ],
      ],
    );
  }

  /// Tapping a line marks it read and, where the app already has a place for
  /// it, opens that place.
  void _openNotification(
    BuildContext context,
    FamilyHubState state,
    HubNotification item,
  ) {
    if (!item.isRead) state.markNotificationRead(item.id);
    switch (item.category) {
      case NotificationCategory.message:
        setState(() => _activeTab = 1);
      case NotificationCategory.approval:
        setState(() => _activeTab = 2);
      case NotificationCategory.anniversary:
        Navigator.of(context).maybePop();
        state.openCalendarWithIntent(focusDate: hubNow());
      case NotificationCategory.medicine:
        _openModule(context, state, 'health', item);
      case NotificationCategory.finance:
        _openModule(context, state, 'finance', item);
      case NotificationCategory.task:
        _openModule(context, state, 'tasks', item);
      case NotificationCategory.security:
        if (item.id == 'live_break_glass') {
          if (PlatformCapabilities.canAccessVault &&
              state.canManageVaultBreakGlass(AppSpace.family)) {
            setState(() => _activeTab = 2);
          } else if (!PlatformCapabilities.canAccessVault) {
            _openModule(context, state, 'vault', item);
          }
        } else if (item.id.startsWith('live_docexp_')) {
          _openModule(context, state, 'vault', item);
        } else if (item.id.startsWith('live_asset_')) {
          _openModule(context, state, 'appliances', item);
        } else {
          _showSecuritySosDialog(context, state, item);
        }
      default:
        break;
    }
  }

  void _showSecuritySosDialog(
    BuildContext context,
    FamilyHubState state,
    HubNotification item,
  ) {
    final isSos = item.id.startsWith('sos_');
    SosLogEntry? matched;
    if (isSos) {
      for (final entry in state.sosLog) {
        if ('sos_${entry.atIso}' == item.id) {
          matched = entry;
          break;
        }
      }
      matched ??= state.sosLog.firstOrNull;
    }
    final detail = (matched != null && matched.summary.trim().isNotEmpty)
        ? matched.summary.trim()
        : item.body.trim();
    final timeLine = item.timeLabel.trim();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          item.title.trim().isNotEmpty
              ? item.title
              : (isSos ? 'Chi tiết cảnh báo SOS' : 'Chi tiết thông báo bảo mật'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (timeLine.isNotEmpty) ...[
              Text(
                'Thời gian: $timeLine',
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.muted(ctx),
                ),
              ),
              const SizedBox(height: HubSpacing.xs),
            ],
            Text(
              detail.isNotEmpty
                  ? detail
                  : (isSos
                      ? 'Đã ghi nhận cảnh báo khẩn cấp.'
                      : 'Đã ghi nhận thông báo.'),
              style: const TextStyle(fontSize: HubFontSize.body, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  /// Closes the inbox and opens a Sổ tay module in the notification's space.
  void _openModule(
    BuildContext context,
    FamilyHubState state,
    String moduleId,
    HubNotification item,
  ) {
    Navigator.of(context).maybePop();
    state.openNotebookModule(moduleId, space: item.space);
  }

  Future<void> _executeNotificationAction(
    BuildContext context,
    FamilyHubState state,
    HubNotification item,
  ) async {
    HubHaptics.light();
    state.markNotificationRead(item.id);
    switch (item.actionType) {
      case NotificationActionType.markMedicineTaken:
        final alarmId = int.tryParse(item.actionTargetId ?? '');
        if (alarmId != null) {
          await state.toggleMedicineTaken(alarmId);
          if (context.mounted) {
            showHubSnackBar(
              context,
              'Đã uống thuốc.',
              icon: Icons.medication_rounded,
            );
          }
        }
      case NotificationActionType.markBillPaid:
        if (item.actionTargetId != null) {
          state.toggleRecurringBillPaid(item.actionTargetId!);
          showHubSnackBar(
            context,
            'Đã trả, đã ghi vào Thu chi.',
            icon: Icons.receipt_long_rounded,
          );
        }
      case NotificationActionType.completeTask:
        if (item.actionTargetId != null) {
          state.toggleTaskCompleted(item.actionTargetId!);
          showHubSnackBar(
            context,
            'Đã xong việc.',
            icon: Icons.task_alt_rounded,
          );
        }
      case NotificationActionType.approveClaim:
        final reqId = item.actionTargetId;
        if (reqId != null) {
          final req =
              state.claimRequests.where((c) => c.id == reqId).firstOrNull;
          state.approveClaimRequest(reqId);
          final approved = state.claimRequests.any(
            (c) => c.id == reqId && c.status == ClaimRequestStatus.approved,
          );
          if (approved &&
              req != null &&
              req.spaceType == AppSpace.clan &&
              req.requesterAccountId.isNotEmpty &&
              state.isClanCloudBound &&
              state.canAssignRoles(AppSpace.clan)) {
            final clan = CloudScope.maybeOf(context)?.clan;
            if (clan != null) {
              try {
                await clan.setMemberPersonId(
                  req.requesterAccountId,
                  req.targetPersonId,
                );
              } catch (e) {
                if (context.mounted) {
                  showHubSnackBar(context, cloudErrorMessage(e));
                }
                return;
              }
            }
          }
          if (context.mounted) {
            showHubSnackBar(
              context,
              'Đã duyệt.',
              icon: Icons.verified_user_rounded,
            );
          }
        }
      case NotificationActionType.cancelBreakGlass:
        final ok = state.configureEmergencyBreakGlass(
          grantedToName: state.emergencyGrant.grantedToName,
          grantedToRelation: state.emergencyGrant.grantedToRelation,
          active: false,
          duration: const Duration(hours: 48),
        );
        showHubSnackBar(
          context,
          ok
              ? 'Đã thu hồi quyền mở Két.'
              : 'Chỉ quản trị viên mới được thu hồi mở két khẩn cấp.',
          icon: ok ? Icons.shield_rounded : Icons.lock_rounded,
        );
      case NotificationActionType.openRsvp:
        if (state.invitationById(item.actionTargetId) != null) {
          await openInvitation(context, item.actionTargetId!);
        } else {
          setState(() => _activeTab = 2);
        }
      case NotificationActionType.openMessages:
        await openConversation(
          context,
          (item.actionTargetId ?? '').isEmpty
              ? MessageChannelType.familyChat.name
              : item.actionTargetId!,
        );
      case NotificationActionType.callPerson:
        if (item.secondaryPayload != null && item.secondaryPayload!.isNotEmpty) {
          if (!PlatformCapabilities.canCallPhoneDirect) {
            if (context.mounted) {
              showHubSnackBar(
                context,
                PlatformCapabilities.directCallPhoneNotice(
                  '',
                  item.secondaryPayload!,
                ),
                icon: Icons.call_rounded,
              );
            }
          } else {
            await NativeActionsService.dialPhone(item.secondaryPayload!);
          }
        }
      case NotificationActionType.none:
        break;
    }
  }

  // =========================================================================
  // TAB 1: STRUCTURED 3-CHANNEL MESSAGING
  // =========================================================================
  // =========================================================================
  // TAB 2: ACTIONABLE APPROVALS, BREAK-GLASS & EVENT RSVP (BANQUET TABLES)
  // =========================================================================
  Widget _buildApprovalsAndRsvpTab(BuildContext context, FamilyHubState state) {
    final pendingClaims = state.reviewableClaimRequests;
    final breakGlassActive = PlatformCapabilities.canAccessVault &&
        state.canManageVaultBreakGlass(AppSpace.family) &&
        state.emergencyGrant.isValidAt(hubNow());
    final activeInvites = state.spaceInvites
        .where((i) => i.isValidAt(hubNow()))
        .toList();

    final myInvitations = state.invitationsForMe();

    return ListView(
      physics: AppTheme.scrollPhysics,
      padding: hubPagePadding(context, top: 4, bottom: 28),
      children: [
        if (breakGlassActive) ...[
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            color: AppTheme.tintRose(context),
            border: Border.all(color: AppTheme.loveRose, width: 1.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: AppTheme.loveRose, size: 22),
                    const SizedBox(width: HubSpacing.xs),
                    Expanded(
                      child: Text(
                        'Đang cho người thân mở Két',
                        style: TextStyle(
                          fontSize: HubFontSize.small,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.onTintRose(context),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: HubSpacing.xs),
                Text(
                  '${state.emergencyGrant.grantedToName} đang mở được. Không phải bạn cho phép? Thu hồi ngay.',
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    color: AppTheme.inkSecondaryOf(context),
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.loveRose,
                  ),
                  icon: const Icon(Icons.shield_rounded, size: 18),
                  label: const Text('Thu hồi quyền mở két ngay'),
                  onPressed: () {
                    final ok = state.configureEmergencyBreakGlass(
                      grantedToName: state.emergencyGrant.grantedToName,
                      grantedToRelation: state.emergencyGrant.grantedToRelation,
                      active: false,
                      duration: const Duration(hours: 48),
                    );
                    showHubSnackBar(
                      context,
                      ok
                          ? 'Đã thu hồi quyền mở Két.'
                          : 'Chỉ quản trị viên mới được thu hồi mở két khẩn cấp.',
                      icon: ok
                          ? Icons.verified_user_rounded
                          : Icons.lock_rounded,
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: HubSpacing.md),
        ],

        // Section 1: Pending Profile Claim Approvals
        SectionHeader(
          title: 'Duyệt nhận hồ sơ thành viên (${pendingClaims.length})',
        ),
        const SizedBox(height: HubSpacing.xs),
        if (pendingClaims.isEmpty)
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Text(
              'Không có ai chờ duyệt.',
              style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(context)),
            ),
          )
        else
          for (final req in pendingClaims) ...[
            SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${req.requesterName} xin nhận hồ sơ "${req.targetPersonName}"',
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink(context),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Text(
                    '${req.matchReason}${req.requesterPhone.isNotEmpty ? ' • SĐT: ${req.requesterPhone}' : ''}',
                    style:
                        TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      HubRowAction(
                        outlined: true,
                        label: 'Từ chối',
                        onPressed: () => state.rejectClaimRequest(req.id),
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      HubRowAction(
                          label: 'Duyệt',
                          onPressed: () async {
                            state.approveClaimRequest(req.id);
                            HubHaptics.medium();
                            final approved = state.claimRequests.any(
                              (c) =>
                                  c.id == req.id &&
                                  c.status == ClaimRequestStatus.approved,
                            );
                            if (approved &&
                                req.spaceType == AppSpace.clan &&
                                req.requesterAccountId.isNotEmpty &&
                                state.isClanCloudBound &&
                                state.canAssignRoles(AppSpace.clan)) {
                              final clan = CloudScope.maybeOf(context)?.clan;
                              if (clan != null) {
                                try {
                                  await clan.setMemberPersonId(
                                    req.requesterAccountId,
                                    req.targetPersonId,
                                  );
                                } catch (e) {
                                  if (context.mounted) {
                                    showHubSnackBar(
                                      context,
                                      cloudErrorMessage(e),
                                    );
                                  }
                                  return;
                                }
                              }
                            }
                            if (context.mounted) {
                              showHubSnackBar(
                                context,
                                'Đã duyệt "${req.targetPersonName}".',
                                icon: Icons.verified_user_rounded,
                              );
                            }
                          },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
          ],

        if (state.canReviewScholarship && state.pendingScholarships.isNotEmpty) ...[
          const SizedBox(height: HubSpacing.md),
          SectionHeader(title: 'Khuyến học chờ duyệt (${state.pendingScholarships.length})'),
          const SizedBox(height: HubSpacing.xs),
          HubListGroup(children: [
            for (final sub in state.pendingScholarships) ScholarshipReviewRow(submission: sub),
          ]),
        ],
        if (state.canManageFund && state.pendingFundEntries.isNotEmpty) ...[
          const SizedBox(height: HubSpacing.md),
          SectionHeader(
            title: 'Quỹ họ chờ xác nhận (${state.pendingFundEntries.length})',
            actionLabel: 'Mở quỹ',
            onAction: () => openClanFund(context),
          ),
          const SizedBox(height: HubSpacing.xs),
          HubListGroup(children: [
            for (final e in state.pendingFundEntries)
              HubListRow(
                icon: Icons.hourglass_top_rounded,
                iconColor: HubColors.warning(context).fg,
                title: '${e.personName} · ${state.maskMoney('${formatVndDigits(e.amount)} đ')}',
                subtitle: state.fundCampaignById(e.campaignId)?.title,
                trailing: HubRowAction(
                  label: 'Xác nhận',
                  onPressed: () {
                    state.confirmFundEntry(e.id);
                    showHubSnackBar(context, 'Đã xác nhận khoản của ${e.personName}.',
                        icon: Icons.check_rounded);
                  },
                ),
              ),
          ]),
        ],
        if (state.reviewableTreeChanges.isNotEmpty) ...[
          const SizedBox(height: HubSpacing.md),
          SectionHeader(
            title: 'Đề nghị sửa gia phả (${state.reviewableTreeChanges.length})',
          ),
          const SizedBox(height: HubSpacing.xs),
          for (final r in state.reviewableTreeChanges) ...[
            SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${r.requesterName}: ${r.kindLabel} "${r.personName}"',
                    style: TextStyle(
                      fontSize: HubFontSize.small,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink(context),
                    ),
                  ),
                  if (r.note.isNotEmpty) ...[
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      r.note,
                      style: TextStyle(
                          fontSize: HubFontSize.small,
                          color: AppTheme.inkSecondaryOf(context)),
                    ),
                  ],
                  const SizedBox(height: HubSpacing.xs),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      HubRowAction(
                        outlined: true,
                        label: 'Từ chối',
                        onPressed: () =>
                            state.resolveTreeChange(r.id, approve: false),
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      HubRowAction(
                          label: r.kind == 'remove' ? 'Duyệt xoá' : 'Đã sửa',
                          onPressed: () {
                            state.resolveTreeChange(r.id, approve: true);
                            showHubSnackBar(
                              context,
                              r.kind == 'remove'
                                  ? 'Đã xoá "${r.personName}" khỏi gia phả.'
                                  : 'Đã đánh dấu xong. Sửa trên cây nếu cần.',
                              icon: Icons.check_rounded,
                            );
                          },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
          ],
        ],
        const SizedBox(height: HubSpacing.md),
        // Section 2: invitations I host or am invited to
        SectionHeader(title: 'Lời mời (${myInvitations.length})'),
        const SizedBox(height: HubSpacing.xs),
        if (myInvitations.isEmpty)
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Text(
              'Chưa có lời mời nào. Mời mọi người từ một sự kiện trong Lịch.',
              style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.muted(context)),
            ),
          )
        else
          HubListGroup(
            children: [
              for (final inv in myInvitations) InvitationRow(invitation: inv),
            ],
          ),
        const SizedBox(height: HubSpacing.md),

        if (activeInvites.isNotEmpty) ...[
          const SizedBox(height: HubSpacing.xs),
          SectionHeader(
            title: 'Mã mời đang hoạt động (${activeInvites.length})',
          ),
          const SizedBox(height: HubSpacing.xs),
          for (final inv in activeInvites.take(5)) ...[
            SoftSurfaceCard(
              padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.sm, HubSpacing.xs, HubSpacing.sm),
              child: Row(
                children: [
                  SoftIconBadge(
                    icon: inv.isSeniorPairing
                        ? Icons.elderly_rounded
                        : Icons.qr_code_2_rounded,
                    color: inv.isSeniorPairing
                        ? AppTheme.primaryAmber
                        : AppTheme.primaryEmerald,
                    size: 38,
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          inv.code,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: HubFontSize.body,
                            letterSpacing: 1.2,
                            color: AppTheme.ink(context),
                          ),
                        ),
                        Text(
                          '${inv.spaceName} • ${inv.targetPersonName ?? 'Mã nhóm (${inv.usedCount}/${inv.maxUses})'}',
                          style: TextStyle(
                            fontSize: HubFontSize.caption,
                            color: AppTheme.muted(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => state.revokeSpaceInvite(inv.id),
                    child: const Text(
                      'Thu hồi',
                      style: TextStyle(color: AppTheme.loveRose),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: HubSpacing.xs),
          ],
        ],
      ],
    );
  }

}
