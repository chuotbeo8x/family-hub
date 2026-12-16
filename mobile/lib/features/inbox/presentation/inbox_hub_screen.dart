import 'package:flutter/material.dart';
import '../../scholarship/presentation/scholarship_screens.dart';
import '../../../core/cloud/cloud_scope.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../events/presentation/invitation_screens.dart';
import 'conversation_screens.dart';
import '../../clan_fund/presentation/clan_fund_screen.dart';
import '../../onboarding/presentation/sign_in_screen.dart';
import 'notification_grouping.dart';
import '../../../core/utils/hub_clock.dart';
import '../../genealogy/presentation/person_account_link.dart';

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
  String? _selectedNotifId;
  String? _requestedConversationKey;

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final usesSplit = context.hubUsesSplitView;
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
        title: Text(
          context.l10n.inboxTitle,
          style: const TextStyle(fontSize: HubFontSize.title, fontWeight: FontWeight.w700),
        ),
        actions: [
          if (_activeTab == 0 && unreadNotifs > 0)
            TextButton.icon(
              icon: const Icon(Icons.done_all_rounded, size: 18),
              label: Text(context.l10n.inboxReadAll),
              onPressed: () {
                HubHaptics.light();
                state.markAllNotificationsRead();
                showHubSnackBar(
                  context,
                  context.l10n.inboxAllRead,
                  icon: Icons.done_all_rounded,
                );
              },
            ),
          if (_activeTab == 0 && state.computeInboxNotifications().isNotEmpty)
            PopupMenuButton<String>(
              tooltip: context.l10n.inboxCleanUp,
              icon: const Icon(Icons.cleaning_services_outlined, size: 20),
              onSelected: (action) async {
                if (action == 'clear_read') {
                  HubHaptics.light();
                  final n = state.clearReadNotifications();
                  if (!context.mounted) return;
                  showHubSnackBar(
                    context,
                    n > 0
                        ? context.l10n.inboxClearedRead(n)
                        : context.l10n.inboxNothingToClear,
                    icon: Icons.cleaning_services_outlined,
                  );
                } else if (action == 'clear_all') {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(ctx.l10n.inboxClearAllConfirm),
                      content: Text(ctx.l10n.inboxClearAllMessage),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: Text(ctx.l10n.commonCancel),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text(ctx.l10n.inboxClearAllButton),
                        ),
                      ],
                    ),
                  );
                  if (ok != true || !context.mounted) return;
                  HubHaptics.medium();
                  final n = state.clearAllNotifications();
                  if (!context.mounted) return;
                  showHubSnackBar(
                    context,
                    context.l10n.inboxClearedAll(n),
                    icon: Icons.delete_sweep_rounded,
                  );
                }
              },
              itemBuilder: (menuCtx) => [
                PopupMenuItem(
                  value: 'clear_read',
                  child: Row(
                    children: [
                      const Icon(Icons.mark_email_read_outlined, size: 18),
                      const SizedBox(width: 10),
                      Text(menuCtx.l10n.inboxClearRead),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'clear_all',
                  child: Row(
                    children: [
                      const Icon(Icons.delete_sweep_outlined, size: 18),
                      const SizedBox(width: 10),
                      Text(menuCtx.l10n.inboxClearAll),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          HubContentFrame(
            maxWidth: HubSpacing.maxContentWidth,
            padding: const EdgeInsets.fromLTRB(
              HubSpacing.md,
              HubSpacing.xxs,
              HubSpacing.md,
              HubSpacing.sm,
            ),
            // No icons here: with unread counts, icon + text gets cut off
            // on phones ('Thông báo…').
            child: HubSegmentedBar<int>(
              value: _activeTab,
              items: [
                (
                  value: 0,
                  label: unreadNotifs > 0
                      ? context.l10n.inboxTabNotificationsCount(unreadNotifs)
                      : context.l10n.inboxTabNotifications,
                  icon: null,
                ),
                (
                  value: 1,
                  label:
                      unreadMsgs > 0
                          ? context.l10n.inboxTabMessagesCount(unreadMsgs)
                          : context.l10n.inboxTabMessages,
                  icon: null,
                ),
                (
                  value: 2,
                  label: pendingApprovals > 0
                      ? context.l10n.inboxTabApprovalsCount(pendingApprovals)
                      : context.l10n.inboxTabApprovals,
                  icon: null,
                ),
              ],
              onChanged: (idx) => setState(() {
                _activeTab = idx;
                if (idx != 1) _requestedConversationKey = null;
              }),
            ),
          ),
          if (usesSplit) Divider(height: 1, color: AppTheme.divider(context)),
          Expanded(
            child: switch (_activeTab) {
              0 => _buildNotificationsTab(context, state),
              1 => ConversationListView(
                  initialConversationKey: _requestedConversationKey,
                ),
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

    final controls = _buildNotificationControls(context, state, unread: unread);
    if (!context.hubUsesSplitView) {
      return ListView(
        physics: AppTheme.scrollPhysics,
        padding: hubPagePadding(context, top: 2, bottom: 28),
        children: [
          ...controls,
          if (items.isEmpty) ...[
            HubGap.md,
            _buildNotificationEmptyState(filtered),
          ] else
            for (final entry in sections.entries)
              ..._buildNotificationSection(
                context,
                state,
                entry.key,
                entry.value,
              ),
        ],
      );
    }

    HubNotification? selectedNotif;
    if (_selectedNotifId != null) {
      for (final n in items) {
        if (n.id == _selectedNotifId) {
          selectedNotif = n;
          break;
        }
      }
    }
    selectedNotif ??= items.isNotEmpty ? items.first : null;

    return HubListDetail(
      expandedListWidth: 380,
      largeListWidth: 440,
      onCloseDetail: _selectedNotifId != null
          ? () => setState(() => _selectedNotifId = null)
          : null,
      listBuilder: (listCtx, isSplit) => ListView(
        physics: AppTheme.scrollPhysics,
        padding: const EdgeInsets.fromLTRB(
          HubSpacing.md,
          2,
          HubSpacing.md,
          28,
        ),
        children: [
          ..._buildNotificationControls(listCtx, state, unread: unread),
          if (items.isEmpty) ...[
            HubGap.md,
            _buildNotificationEmptyState(filtered),
          ] else
            for (final entry in sections.entries)
              ..._buildNotificationSection(
                listCtx,
                state,
                entry.key,
                entry.value,
                isSplit: isSplit,
                selectedId: selectedNotif?.id,
              ),
        ],
      ),
      detailPane: _buildNotificationDetailPane(context, state, selectedNotif),
    );
  }

  List<Widget> _buildNotificationControls(
    BuildContext context,
    FamilyHubState state, {
    required int unread,
  }) =>
      [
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
                    context.l10n.inboxQuietHours(
                      state.appSettings.quietStart,
                      state.appSettings.quietEnd,
                    ),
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
          allTooltip: context.l10n.commonAllSpaces,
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
            (value: 'all', label: context.l10n.commonAll, icon: null),
            (
              value: 'unread',
              label: unread > 0
                  ? context.l10n.inboxUnreadCount(unread)
                  : context.l10n.inboxUnread,
              icon: null,
            ),
            (value: 'action', label: context.l10n.inboxToDo, icon: null),
          ],
          onChanged: (v) => setState(() {
            _notifModeFilter = v;
            _visibleNotifLimit = 20;
          }),
        ),
      ];

  Widget _buildNotificationEmptyState(bool filtered) {
    return HubEmptyState(
      icon: Icons.notifications_none_rounded,
      title: context.l10n.inboxEmptyTitle,
      subtitle: filtered
          ? context.l10n.inboxEmptyFiltered
          : context.l10n.inboxEmpty,
      actionLabel: filtered ? context.l10n.commonViewAll : null,
      onAction: filtered
          ? () => setState(() {
                _notifSpaceFilter = null;
                _notifModeFilter = 'all';
              })
          : null,
    );
  }

  List<Widget> _buildNotificationSection(
    BuildContext context,
    FamilyHubState state,
    NotificationSection section,
    List<HubNotification> list, {
    bool isSplit = false,
    String? selectedId,
  }) {
    final isRead = section == NotificationSection.read;
    final collapsed = isRead && !_showReadNotifs;
    final shown = isRead ? list.take(_visibleNotifLimit).toList() : list;
    final entries = groupNotifications(shown);

    return [
      HubGap.lg,
      SectionHeader(
        title: '${section.titleIn(context.l10n)} (${list.length})',
        actionLabel: isRead
            ? (collapsed ? context.l10n.inboxShow : context.l10n.commonCollapse)
            : (list.any((n) => !n.isRead) ? context.l10n.inboxReadAll : null),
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
                SingleNotification(:final item) => _buildNotificationRow(
                    context,
                    state,
                    item,
                    isSplit: isSplit,
                    selected: isSplit && item.id == selectedId,
                  ),
                NotificationGroup() => _buildNotificationGroupRow(
                    context,
                    state,
                    section,
                    entry,
                    isSplit: isSplit,
                    selectedId: selectedId,
                  ),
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

  bool _canRunNotificationAction(FamilyHubState state, HubNotification item) {
    final now = hubNow();
    switch (item.actionType) {
      case NotificationActionType.none:
        return false;
      case NotificationActionType.completeTask:
        final id = item.actionTargetId;
        if (id == null) return false;
        final task = state.tasks.where((t) => t.id == id).firstOrNull;
        return task != null &&
            !task.isCompletedAt(now) &&
            state.canCompleteTask(task, now: now);
      case NotificationActionType.markMedicineTaken:
        final alarmId = int.tryParse(item.actionTargetId ?? '');
        if (alarmId == null) return false;
        final dose =
            state.medicineDoses.where((d) => d.alarmId == alarmId).firstOrNull;
        return dose != null &&
            state.canMarkDose(dose) &&
            dose.activeOn(now) &&
            !state.isDoseTakenOn(dose, now);
      case NotificationActionType.markBillPaid:
        final id = item.actionTargetId;
        if (id == null) return false;
        final bill = state.recurringBills.where((b) => b.id == id).firstOrNull;
        return bill != null &&
            state.canEditFinance(bill.spaceOwner) &&
            !bill.paidIn(now);
      case NotificationActionType.approveClaim:
        final reqId = item.actionTargetId;
        return reqId != null &&
            state.reviewableClaimRequests.any((c) => c.id == reqId);
      case NotificationActionType.cancelBreakGlass:
        return state.emergencyGrant.isValidAt(now) &&
            state.canManageVaultBreakGlass(AppSpace.family);
      case NotificationActionType.openRsvp:
      case NotificationActionType.openMessages:
      case NotificationActionType.callPerson:
        return true;
    }
  }

  /// One compact notification line: icon · title/details · one action · ⋮.
  Widget _buildNotificationRow(
    BuildContext context,
    FamilyHubState state,
    HubNotification item, {
    bool nested = false,
    bool isSplit = false,
    bool selected = false,
  }) {
    final (icon, color) = notificationVisual(item.category);
    // Only emergencies get a coloured background; urgency of everything
    // else is shown by its section.
    final emergency =
        item.priority == NotificationPriority.p0Emergency && !item.isRead;
    final action = _canRunNotificationAction(state, item)
        ? item.actionType.shortLabelIn(context.l10n)
        : null;
    final role = HubColors.accent(context, color);

    return HubListRow(
      icon: icon,
      iconColor: color,
      nested: nested,
      title: shortNotificationTitle(item),
      subtitle: item.body,
      meta: notificationMetaLine(item, context.l10n),
      unread: !item.isRead,
      highlight: emergency
          ? HubColors.danger(context)
          : (selected ? role : null),
      swipeId: 'notif-${item.id}',
      swipeLeft: HubRowSwipe(
        label: context.l10n.rowSwipeHide,
        icon: Icons.visibility_off_outlined,
        danger: true,
        onAction: () => _hideNotification(context, state, item),
      ),
      swipeRight: item.isRead
          ? null
          : HubRowSwipe(
              label: context.l10n.rowSwipeRead,
              icon: Icons.done_rounded,
              onAction: () => state.markNotificationRead(item.id),
            ),
      onLongPress: () => _showNotificationMenu(context, state, item),
      onTap: isSplit
          ? () {
              setState(() => _selectedNotifId = item.id);
              if (!item.isRead) state.markNotificationRead(item.id);
            }
          : () => _openNotification(context, state, item),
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
            tooltip: context.l10n.commonMoreOptions,
            icon: Icon(Icons.more_vert_rounded, color: AppTheme.muted(context)),
            onPressed: () => _showNotificationMenu(context, state, item),
          ),
        ],
      ),
    );
  }

  Future<void> _showNotificationMenu(
    BuildContext context,
    FamilyHubState state,
    HubNotification item,
  ) async {
    final choice = await showHubActionSheet<String>(
      context: context,
      title: shortNotificationTitle(item),
      actions: [
        HubSheetAction('snooze', context.l10n.inboxSnooze30, Icons.snooze_rounded),
        HubSheetAction('hide', context.l10n.inboxHide, Icons.visibility_off_outlined),
        if (state.muteLabelFor(item.category) != null)
          HubSheetAction('mute', state.muteLabelFor(item.category)!, Icons.notifications_off_outlined),
      ],
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'mute') {
      _muteNotification(context, state, item);
      return;
    }
    if (choice == 'snooze') {
      _snoozeNotification(context, state, item);
      return;
    }
    _hideNotification(context, state, item);
  }

  void _snoozeNotification(
    BuildContext context,
    FamilyHubState state,
    HubNotification item,
  ) {
    state.snoozeNotification(item.id, const Duration(minutes: 30));
    showHubSnackBar(
      context,
      context.l10n.inboxSnoozed,
      icon: Icons.snooze_rounded,
    );
  }

  void _hideNotification(
    BuildContext context,
    FamilyHubState state,
    HubNotification item,
  ) {
    deleteWithUndo(
      context,
      state: state,
      message: context.l10n.inboxHidden,
      delete: () => state.archiveNotification(item.id),
    );
  }

  void _muteNotification(
    BuildContext context,
    FamilyHubState state,
    HubNotification item,
  ) {
    state.muteNotificationCategory(item.category);
    showHubSnackBar(
      context,
      context.l10n.inboxMuted,
      icon: Icons.notifications_off_outlined,
      undoLabel: context.l10n.inboxUnmute,
      onUndo: () => state.muteNotificationCategory(item.category, mute: false),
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
      context.l10n.inboxReadCount(ids.length),
      icon: Icons.done_all_rounded,
      onUndo: () => state.markNotificationsUnread(ids),
    );
  }

  Widget _buildNotificationGroupRow(
    BuildContext context,
    FamilyHubState state,
    NotificationSection section,
    NotificationGroup group, {
    bool isSplit = false,
    String? selectedId,
  }) {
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
                        group.titleIn(context.l10n),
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
                      label: context.l10n.inboxReadAll,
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
                    semanticLabel: expanded
                        ? context.l10n.commonCollapse
                        : context.l10n.inboxExpand,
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
            _buildNotificationRow(
              context,
              state,
              item,
              nested: true,
              isSplit: isSplit,
              selected: isSplit && item.id == selectedId,
            ),
          ],
      ],
    );
  }

  String _detailBodyFor(FamilyHubState state, HubNotification item) {
    final body = item.body.trim();
    if (!item.id.startsWith('sos_')) return body;
    SosLogEntry? matched;
    for (final entry in state.sosLog) {
      if ('sos_${entry.atIso}' == item.id) {
        matched = entry;
        break;
      }
    }
    matched ??= state.sosLog.firstOrNull;
    if (matched != null && matched.summary.trim().isNotEmpty) {
      return matched.summary.trim();
    }
    return body.isNotEmpty ? body : context.l10n.inboxSosRecorded;
  }

  String _messageKeyFor(HubNotification item) {
    final target = item.actionTargetId?.trim() ?? '';
    if (target.isEmpty || item.actionType == NotificationActionType.openRsvp) {
      return item.space == AppSpace.clan
          ? MessageChannelType.clanBroadcast.name
          : MessageChannelType.familyChat.name;
    }
    return target;
  }

  String? _destinationLabelFor(FamilyHubState state, HubNotification item) {
    switch (item.category) {
      case NotificationCategory.message:
        if (item.actionType == NotificationActionType.openRsvp) {
          return context.l10n.inboxOpenApprovals;
        }
        if (item.actionType == NotificationActionType.openMessages) return null;
        return context.l10n.inboxOpenMessages;
      case NotificationCategory.approval:
        if (item.id.startsWith('live_scholar_')) {
          return context.l10n.scholarModuleName;
        }
        return context.l10n.inboxOpenApprovals;
      case NotificationCategory.anniversary:
        return context.l10n.inboxOpenCalendar;
      case NotificationCategory.medicine:
        return context.l10n.inboxOpenHealth;
      case NotificationCategory.finance:
        if (item.id.startsWith('live_loan_')) {
          return context.l10n.notebookModuleLoans;
        }
        if (item.id.startsWith('live_fund_')) {
          return context.l10n.inboxOpenFund;
        }
        return context.l10n.inboxOpenFinance;
      case NotificationCategory.task:
        if (item.id.startsWith('live_pstep_')) {
          return context.l10n.notebookPlan;
        }
        if (item.id.startsWith('live_event_')) {
          return context.l10n.inboxOpenCalendar;
        }
        if (item.id.startsWith('live_service_') ||
            item.id.startsWith('live_asset_')) {
          return context.l10n.notebookModuleVehicles;
        }
        if (item.id.startsWith('live_study_')) {
          return context.l10n.memberProfileStudy;
        }
        if (item.id.startsWith('live_scholar_')) {
          return context.l10n.scholarModuleName;
        }
        return context.l10n.inboxOpenTasks;
      case NotificationCategory.security:
        if (item.id == 'live_break_glass') {
          if (PlatformCapabilities.canAccessVault &&
              state.canManageVaultBreakGlass(AppSpace.family)) {
            return context.l10n.inboxOpenApprovals;
          }
          if (!PlatformCapabilities.canAccessVault) return context.l10n.inboxOpenVault;
          return null;
        }
        if (item.id.startsWith('live_docexp_')) return context.l10n.inboxOpenVault;
        if (item.id.startsWith('live_asset_')) return context.l10n.inboxOpenAppliances;
        return null;
      case NotificationCategory.care:
        if (item.id.startsWith('live_vital_')) {
          return context.l10n.inboxOpenHealth;
        }
        return null;
    }
  }

  void _navigateNotificationDestination(
    BuildContext context,
    FamilyHubState state,
    HubNotification item,
  ) {
    if (!item.isRead) state.markNotificationRead(item.id);
    switch (item.category) {
      case NotificationCategory.message:
        if (item.actionType == NotificationActionType.openRsvp) {
          if (state.invitationById(item.actionTargetId) != null) {
            openInvitation(context, item.actionTargetId!);
          } else {
            setState(() => _activeTab = 2);
          }
          return;
        }
        final targetKey = _messageKeyFor(item);
        if (context.hubUsesSplitView) {
          setState(() {
            _requestedConversationKey = targetKey;
            _activeTab = 1;
          });
        } else {
          openConversation(context, targetKey);
        }
      case NotificationCategory.approval:
        if (item.id.startsWith('live_scholar_')) {
          _openModule(context, state, 'scholarship', item);
        } else {
          setState(() => _activeTab = 2);
        }
      case NotificationCategory.anniversary:
        Navigator.of(context).maybePop();
        state.openCalendarWithIntent(
          focusDate: hubNow(),
          spaceFilter: AppSpace.clan,
        );
      case NotificationCategory.medicine:
        _openModule(context, state, 'health', item);
      case NotificationCategory.finance:
        _openModule(
          context,
          state,
          item.id.startsWith('live_loan_') ? 'loans' : 'finance',
          item,
        );
      case NotificationCategory.task:
        if (item.id.startsWith('live_pstep_')) {
          _openModule(context, state, 'plans', item);
        } else if (item.id.startsWith('live_event_')) {
          Navigator.of(context).maybePop();
          state.openCalendarWithIntent(
            focusDate: hubNow(),
            spaceFilter: item.space,
          );
        } else if (item.id.startsWith('live_service_') ||
            item.id.startsWith('live_asset_')) {
          _openModule(context, state, 'vehicles', item);
        } else if (item.id.startsWith('live_study_')) {
          _openModule(context, state, 'education', item);
        } else if (item.id.startsWith('live_scholar_')) {
          _openModule(context, state, 'scholarship', item);
        } else {
          _openModule(context, state, 'tasks', item);
        }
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
        }
      case NotificationCategory.care:
        if (item.id.startsWith('live_vital_')) {
          _openModule(context, state, 'health', item);
        }
    }
  }

  Widget _buildNotificationDetailPane(
    BuildContext context,
    FamilyHubState state,
    HubNotification? item,
  ) {
    if (item == null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(HubSpacing.lg),
        child: HubContentFrame(
          maxWidth: HubSpacing.maxContentWidth,
          child: HubEmptyState(
            icon: Icons.notifications_none_rounded,
            title: context.l10n.inboxNoSelection,
            subtitle: context.l10n.inboxNoSelectionHint,
          ),
        ),
      );
    }

    final (icon, color) = notificationVisual(item.category);
    final titleText =
        item.title.trim().isNotEmpty ? item.title : shortNotificationTitle(item);
    final metaText = notificationMetaLine(item);
    final isEmergency = item.priority == NotificationPriority.p0Emergency;
    final detailBody = _detailBodyFor(state, item);
    final actionLabel = _canRunNotificationAction(state, item)
        ? item.actionType.shortLabelIn(context.l10n)
        : null;
    final destLabel = _destinationLabelFor(state, item);
    final muteLabel = state.muteLabelFor(item.category);

    return SingleChildScrollView(
      physics: AppTheme.scrollPhysics,
      child: HubContentFrame(
        maxWidth: HubSpacing.maxContentWidth,
        padding: const EdgeInsets.all(HubSpacing.lg),
        child: SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SoftIconBadge(icon: icon, color: color, size: 44),
                  HubGap.sm,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titleText,
                          style: HubText.title(context).copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        HubGap.xxs,
                        Text(
                          metaText,
                          style: HubText.caption(context),
                        ),
                      ],
                    ),
                  ),
                  if (isEmergency || !item.isRead) ...[
                    HubGap.xs,
                    Wrap(
                      spacing: HubSpacing.xxs,
                      runSpacing: HubSpacing.xxs,
                      children: [
                        if (isEmergency)
                          StatusPill.role(
                            label: context.l10n.inboxEmergency,
                            role: HubColors.danger(context),
                          ),
                        if (!item.isRead)
                          StatusPill.role(
                            label: context.l10n.inboxUnread,
                            role: HubColors.accent(context, color),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
              HubGap.md,
              Divider(height: 1, color: AppTheme.divider(context)),
              HubGap.md,
              if (item.id.startsWith('sos_') &&
                  item.timeLabel.trim().isNotEmpty) ...[
                Text(
                  context.l10n.inboxTimeLine(item.timeLabel.trim()),
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.muted(context),
                  ),
                ),
                HubGap.xs,
              ],
              if (detailBody.isNotEmpty)
                Text(
                  detailBody,
                  style: TextStyle(
                    fontSize: HubFontSize.body,
                    height: 1.5,
                    color: AppTheme.ink(context),
                  ),
                ),
              HubGap.lg,
              Wrap(
                spacing: HubSpacing.xs,
                runSpacing: HubSpacing.xs,
                children: [
                  if (actionLabel != null)
                    HubButton(
                      label: actionLabel,
                      size: HubButtonSize.sm,
                      onPressed: () =>
                          _executeNotificationAction(context, state, item),
                    ),
                  if (destLabel != null)
                    HubButton(
                      label: destLabel,
                      kind: HubButtonKind.secondary,
                      size: HubButtonSize.sm,
                      onPressed: () =>
                          _navigateNotificationDestination(context, state, item),
                    ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.snooze_rounded, size: 18),
                    label: Text(context.l10n.inboxSnooze30),
                    onPressed: () => _snoozeNotification(context, state, item),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.visibility_off_outlined, size: 18),
                    label: Text(context.l10n.inboxHide),
                    onPressed: () => _hideNotification(context, state, item),
                  ),
                  if (muteLabel != null)
                    TextButton.icon(
                      icon: const Icon(Icons.notifications_off_outlined, size: 18),
                      label: Text(muteLabel),
                      onPressed: () => _muteNotification(context, state, item),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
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
        if (item.actionType == NotificationActionType.openRsvp) {
          if (state.invitationById(item.actionTargetId) != null) {
            openInvitation(context, item.actionTargetId!);
          } else {
            setState(() => _activeTab = 2);
          }
          return;
        }
        setState(() => _activeTab = 1);
      case NotificationCategory.approval:
        if (item.id.startsWith('live_scholar_')) {
          _openModule(context, state, 'scholarship', item);
        } else {
          setState(() => _activeTab = 2);
        }
      case NotificationCategory.anniversary:
        Navigator.of(context).maybePop();
        state.openCalendarWithIntent(
          focusDate: hubNow(),
          spaceFilter: AppSpace.clan,
        );
      case NotificationCategory.medicine:
        _openModule(context, state, 'health', item);
      case NotificationCategory.finance:
        _openModule(
          context,
          state,
          item.id.startsWith('live_loan_') ? 'loans' : 'finance',
          item,
        );
      case NotificationCategory.task:
        if (item.id.startsWith('live_pstep_')) {
          _openModule(context, state, 'plans', item);
        } else if (item.id.startsWith('live_event_')) {
          Navigator.of(context).maybePop();
          state.openCalendarWithIntent(
            focusDate: hubNow(),
            spaceFilter: item.space,
          );
        } else if (item.id.startsWith('live_service_') ||
            item.id.startsWith('live_asset_')) {
          _openModule(context, state, 'vehicles', item);
        } else if (item.id.startsWith('live_study_')) {
          _openModule(context, state, 'education', item);
        } else if (item.id.startsWith('live_scholar_')) {
          _openModule(context, state, 'scholarship', item);
        } else {
          _openModule(context, state, 'tasks', item);
        }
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
      case NotificationCategory.care:
        if (item.id.startsWith('live_vital_')) {
          _openModule(context, state, 'health', item);
        }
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
              : (isSos
                  ? ctx.l10n.inboxSosDetail
                  : ctx.l10n.inboxSecurityDetail),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (timeLine.isNotEmpty) ...[
              Text(
                ctx.l10n.inboxTimeLine(timeLine),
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
                      ? ctx.l10n.inboxSosRecorded
                      : ctx.l10n.inboxNoticeRecorded),
              style: const TextStyle(fontSize: HubFontSize.body, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(ctx.l10n.commonClose),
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
    switch (item.actionType) {
      case NotificationActionType.markMedicineTaken:
        final alarmId = int.tryParse(item.actionTargetId ?? '');
        if (alarmId == null) return;
        final dose = state.medicineDoses
            .where((d) => d.alarmId == alarmId)
            .firstOrNull;
        if (dose == null || !state.canMarkDose(dose)) return;
        final now = hubNow();
        if (!state.isDoseTakenOn(dose, now)) {
          if (!dose.activeOn(now)) return;
          await state.toggleMedicineTaken(alarmId, now: now);
          final updated = state.medicineDoses
              .where((d) => d.alarmId == alarmId)
              .firstOrNull;
          if (updated == null || !state.isDoseTakenOn(updated, now)) return;
        }
        state.markNotificationRead(item.id);
        if (context.mounted) {
          showHubSnackBar(
            context,
            context.l10n.inboxMedicineTaken,
            icon: Icons.medication_rounded,
          );
        }
      case NotificationActionType.markBillPaid:
        final billId = item.actionTargetId;
        if (billId == null) return;
        final bill = state.recurringBills
            .where((b) => b.id == billId)
            .firstOrNull;
        if (bill == null || !state.canEditFinance(bill.spaceOwner)) return;
        final now = hubNow();
        if (!bill.paidIn(now)) {
          state.toggleRecurringBillPaid(bill.id, now: now);
          final updated = state.recurringBills
              .where((b) => b.id == billId)
              .firstOrNull;
          if (updated == null || !updated.paidIn(now)) return;
        }
        state.markNotificationRead(item.id);
        showHubSnackBar(
          context,
          context.l10n.inboxBillPaid,
          icon: Icons.receipt_long_rounded,
        );
      case NotificationActionType.completeTask:
        final taskId = item.actionTargetId;
        if (taskId == null) return;
        final matches = state.tasks.where((t) => t.id == taskId);
        if (matches.isEmpty) return;
        final task = matches.first;
        if (!state.canCompleteTask(task)) {
          if (state.isTaskLockedUntilDueDate(task)) {
            showHubSnackBar(
              context,
              context.l10n.taskLockedUntilDueHint,
              icon: Icons.lock_outline_rounded,
            );
          }
          return;
        }
        final now = hubNow();
        if (!task.isCompletedAt(now)) {
          state.toggleTaskCompleted(taskId);
          final updated = state.tasks.where((t) => t.id == taskId).firstOrNull;
          if (updated == null || !updated.isCompletedAt(now)) return;
        }
        state.markNotificationRead(item.id);
        showHubSnackBar(
          context,
          context.l10n.inboxTaskDone,
          icon: Icons.task_alt_rounded,
        );
      case NotificationActionType.approveClaim:
        final reqId = item.actionTargetId;
        if (reqId != null) {
          final req =
              state.claimRequests.where((c) => c.id == reqId).firstOrNull;
          state.approveClaimRequest(reqId);
          final approved = state.claimRequests.any(
            (c) => c.id == reqId && c.status == ClaimRequestStatus.approved,
          );
          if (!approved) return;
          if (req != null &&
              req.spaceType == AppSpace.clan &&
              req.requesterAccountId.isNotEmpty &&
              state.isClanCloudBound &&
              state.canAssignRoles(AppSpace.clan)) {
            final clan = CloudScope.maybeOf(context)?.clan;
            if (clan != null) {
              final oldPid = clanPersonIdOfAccount(
                  state, req.requesterAccountId);
              try {
                await clan.setMemberPersonId(
                  req.requesterAccountId,
                  req.targetPersonId,
                );
                dropStrayOldPerson(state, oldPid, req.targetPersonId);
              } catch (e) {
                if (context.mounted) {
                  showHubSnackBar(context, cloudErrorMessage(e));
                }
                return;
              }
            }
          }
          state.markNotificationRead(item.id);
          if (context.mounted) {
            showHubSnackBar(
              context,
              context.l10n.inboxApproved,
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
        if (ok) {
          state.markNotificationRead(item.id);
        }
        showHubSnackBar(
          context,
          ok
              ? context.l10n.inboxVaultRevoked
              : context.l10n.inboxVaultRevokeAdminOnly,
          icon: ok ? Icons.shield_rounded : Icons.lock_rounded,
        );
      case NotificationActionType.openRsvp:
        state.markNotificationRead(item.id);
        if (state.invitationById(item.actionTargetId) != null) {
          await openInvitation(context, item.actionTargetId!);
        } else {
          setState(() => _activeTab = 2);
        }
      case NotificationActionType.openMessages:
        state.markNotificationRead(item.id);
        final targetKey = (item.actionTargetId ?? '').isEmpty
            ? MessageChannelType.familyChat.name
            : item.actionTargetId!;
        if (context.hubUsesSplitView) {
          setState(() {
            _requestedConversationKey = targetKey;
            _activeTab = 1;
          });
        } else {
          await openConversation(context, targetKey);
        }
      case NotificationActionType.callPerson:
        if (item.secondaryPayload != null && item.secondaryPayload!.isNotEmpty) {
          state.markNotificationRead(item.id);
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
        state.markNotificationRead(item.id);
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
        .where(
          (i) =>
              i.isValidAt(hubNow()) && state.canManageMembers(i.spaceType),
        )
        .toList();

    final myInvitations = state.invitationsForMe();

    final approvalWidgets = <Widget>[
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
                      context.l10n.inboxVaultOpenWarning,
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
                context.l10n.inboxVaultOpenBy(state.emergencyGrant.grantedToName),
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
                label: Text(context.l10n.inboxVaultRevokeNow),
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
                        ? context.l10n.inboxVaultRevoked
                        : context.l10n.inboxVaultRevokeAdminOnly,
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
        title: context.l10n.inboxClaimsTitle(pendingClaims.length),
      ),
      const SizedBox(height: HubSpacing.xs),
      if (pendingClaims.isEmpty)
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Text(
            context.l10n.inboxNoClaims,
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
                  context.l10n.inboxClaimLine(req.requesterName, req.targetPersonName),
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(context),
                  ),
                ),
                const SizedBox(height: HubSpacing.xxs),
                Text(
                  '${req.matchReason}${req.requesterPhone.isNotEmpty ? context.l10n.inboxPhoneSuffix(req.requesterPhone) : ''}',
                  style: TextStyle(
                      fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
                ),
                const SizedBox(height: HubSpacing.xs),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    HubRowAction(
                      outlined: true,
                      label: context.l10n.commonReject,
                      onPressed: () => state.rejectClaimRequest(req.id),
                    ),
                    const SizedBox(width: HubSpacing.xs),
                    HubRowAction(
                      label: context.l10n.commonApprove,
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
                            final oldPid = clanPersonIdOfAccount(
                                state, req.requesterAccountId);
                            try {
                              await clan.setMemberPersonId(
                                req.requesterAccountId,
                                req.targetPersonId,
                              );
                              dropStrayOldPerson(state, oldPid, req.targetPersonId);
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
                            context.l10n.inboxClaimApproved(req.targetPersonName),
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
        SectionHeader(
          title: context.l10n.inboxScholarshipPending(state.pendingScholarships.length),
        ),
        const SizedBox(height: HubSpacing.xs),
        HubListGroup(children: [
          for (final sub in state.pendingScholarships)
            ScholarshipReviewRow(submission: sub),
        ]),
      ],
      if (state.canManageFund && state.pendingFundEntries.isNotEmpty) ...[
        const SizedBox(height: HubSpacing.md),
        SectionHeader(
          title: context.l10n.inboxFundPending(state.pendingFundEntries.length),
          actionLabel: context.l10n.inboxOpenFund,
          onAction: () => openClanFund(context),
        ),
        const SizedBox(height: HubSpacing.xs),
        HubListGroup(children: [
          for (final e in state.pendingFundEntries)
            HubListRow(
              icon: Icons.hourglass_top_rounded,
              iconColor: HubColors.warning(context).fg,
              title: '${e.personName} · ${state.maskedVnd(e.amount)}',
              subtitle: state.fundCampaignById(e.campaignId)?.title,
              trailing: HubRowAction(
                label: context.l10n.commonConfirm,
                onPressed: () {
                  state.confirmFundEntry(e.id);
                  showHubSnackBar(
                    context,
                    context.l10n.inboxFundConfirmed(e.personName),
                    icon: Icons.check_rounded,
                  );
                },
              ),
            ),
        ]),
      ],
      if (state.reviewableTreeChanges.isNotEmpty) ...[
        const SizedBox(height: HubSpacing.md),
        SectionHeader(
          title: context.l10n.inboxTreeChangesTitle(state.reviewableTreeChanges.length),
        ),
        const SizedBox(height: HubSpacing.xs),
        for (final r in state.reviewableTreeChanges) ...[
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.inboxTreeChangeLine(
                    r.requesterName,
                    r.kindLabelIn(context.l10n),
                    r.personName,
                  ),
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
                      color: AppTheme.inkSecondaryOf(context),
                    ),
                  ),
                ],
                const SizedBox(height: HubSpacing.xs),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    HubRowAction(
                      outlined: true,
                      label: context.l10n.commonReject,
                      onPressed: () =>
                          state.resolveTreeChange(r.id, approve: false),
                    ),
                    const SizedBox(width: HubSpacing.xs),
                    HubRowAction(
                      label: r.kind == 'remove'
                          ? context.l10n.inboxApproveRemove
                          : context.l10n.inboxMarkFixed,
                      onPressed: () {
                        state.resolveTreeChange(r.id, approve: true);
                        showHubSnackBar(
                          context,
                          r.kind == 'remove'
                              ? context.l10n.inboxRemovedFromTree(r.personName)
                              : context.l10n.inboxMarkedFixed,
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
    ];

    final inviteWidgets = <Widget>[
      // Section 2: invitations I host or am invited to
      SectionHeader(title: context.l10n.inboxInvitationsTitle(myInvitations.length)),
      const SizedBox(height: HubSpacing.xs),
      if (myInvitations.isEmpty)
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Text(
            context.l10n.inboxNoInvitations,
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
          title: context.l10n.inboxActiveCodes(activeInvites.length),
        ),
        const SizedBox(height: HubSpacing.xs),
        for (final inv in activeInvites.take(5)) ...[
          SoftSurfaceCard(
            padding: const EdgeInsets.fromLTRB(
              HubSpacing.md,
              HubSpacing.sm,
              HubSpacing.xs,
              HubSpacing.sm,
            ),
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
                        '${inv.spaceName} • ${inv.targetPersonName ?? context.l10n.inboxGroupCode(inv.usedCount, inv.maxUses)}',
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
                  child: Text(
                    context.l10n.commonRevoke,
                    style: const TextStyle(color: AppTheme.loveRose),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
        ],
      ],
    ];

    if (!context.hubUsesSplitView) {
      return ListView(
        physics: AppTheme.scrollPhysics,
        padding: hubPagePadding(context, top: 4, bottom: 28),
        children: [
          ...approvalWidgets,
          const SizedBox(height: HubSpacing.md),
          ...inviteWidgets,
        ],
      );
    }

    // Màn rộng: hai cột ngang hàng (Cần duyệt | Lời mời) trong khung giữa.
    // Bấm một mục thì mở hộp chi tiết giữa màn như mọi nơi khác.
    return SingleChildScrollView(
      physics: AppTheme.scrollPhysics,
      padding: const EdgeInsets.fromLTRB(
        HubSpacing.lg,
        HubSpacing.xs,
        HubSpacing.lg,
        28,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: approvalWidgets,
                ),
              ),
              const SizedBox(width: HubSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: inviteWidgets,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

}
