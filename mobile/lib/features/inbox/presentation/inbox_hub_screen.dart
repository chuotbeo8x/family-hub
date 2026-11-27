import 'package:flutter/material.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_select.dart';

/// Unified Notification Center, Structured 3-Channel Messaging, and Action/RSVP Inbox (v12).
/// Opened from the AppBar Bell + Badge icon so Bottom Navigation stays clean at 4 tabs.
class InboxHubScreen extends StatefulWidget {
  final int initialTab; // 0 = Thông báo, 1 = Tin nhắn, 2 = Cần duyệt & RSVP
  final MessageChannelType initialChannel;

  const InboxHubScreen({
    super.key,
    this.initialTab = 0,
    this.initialChannel = MessageChannelType.familyChat,
  });

  @override
  State<InboxHubScreen> createState() => _InboxHubScreenState();
}

class _InboxHubScreenState extends State<InboxHubScreen> {
  late int _activeTab = widget.initialTab;
  late MessageChannelType _activeChannel = widget.initialChannel;

  // Notification filters
  AppSpace? _notifSpaceFilter;
  String _notifModeFilter = 'all'; // 'all' | 'unread' | 'action'
  int _visibleNotifLimit = 20;
  int _visibleMsgLimit = 20;

  // Message composer state
  final _msgCtrl = TextEditingController();
  FamilyMessage? _replyingTo;
  bool _pinOnSend = false;

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final unreadNotifs = state.unreadNotificationCount;
    final unreadMsgs = state.unreadMessagesCount();
    final pendingApprovals = state.pendingClaimRequests.length +
        (state.emergencyGrant.isValidAt(DateTime.now()) ? 1 : 0);

    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        title: const Text(
          'Hộp Thư & Thông Báo',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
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
                  'Đã đánh dấu đọc toàn bộ thông báo.',
                  icon: Icons.done_all_rounded,
                );
              },
            ),
          if (_activeTab == 1 && unreadMsgs > 0)
            TextButton.icon(
              icon: const Icon(Icons.mark_chat_read_rounded, size: 18),
              label: const Text('Đã xem'),
              onPressed: () {
                HubHaptics.light();
                state.markChannelMessagesRead(_activeChannel);
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: HubSegmentedBar<int>(
              value: _activeTab,
              items: [
                (
                  value: 0,
                  label: unreadNotifs > 0
                      ? 'Thông báo ($unreadNotifs)'
                      : 'Thông báo',
                  icon: Icons.notifications_rounded,
                ),
                (
                  value: 1,
                  label:
                      unreadMsgs > 0 ? 'Tin nhắn ($unreadMsgs)' : 'Tin nhắn',
                  icon: Icons.forum_rounded,
                ),
                (
                  value: 2,
                  label: pendingApprovals > 0
                      ? 'Duyệt & RSVP ($pendingApprovals)'
                      : 'Duyệt & RSVP',
                  icon: Icons.fact_check_rounded,
                ),
              ],
              onChanged: (idx) {
                setState(() => _activeTab = idx);
                if (idx == 1) {
                  state.markChannelMessagesRead(_activeChannel);
                }
              },
            ),
          ),
          Expanded(
            child: switch (_activeTab) {
              0 => _buildNotificationsTab(context, state),
              1 => _buildMessagesTab(context, state),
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

    return ListView(
      physics: AppTheme.scrollPhysics,
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
      children: [
        if (state.isCurrentlyInQuietHours) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppTheme.tintIndigo(context),
              borderRadius: HubRadius.smAll,
              border: Border.all(
                color: AppTheme.accentIndigo.withValues(alpha: 0.28),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.bedtime_rounded,
                  size: 18,
                  color: AppTheme.onTintIndigo(context),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Đang trong Giờ yên tĩnh (${state.appSettings.quietStart}–${state.appSettings.quietEnd}). Chỉ cảnh báo Khẩn cấp P0 phát chuông ngay.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.onTintIndigo(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        HubSpaceFilterBar(
          state: state,
          selectedSpace: _notifSpaceFilter,
          allTooltip: 'Tất cả không gian',
          onChanged: (sp) => setState(() {
            _notifSpaceFilter = sp;
            _visibleNotifLimit = 20;
          }),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: const Text('Tất cả'),
              selected: _notifModeFilter == 'all',
              onSelected: (_) => setState(() {
                _notifModeFilter = 'all';
                _visibleNotifLimit = 20;
              }),
            ),
            ChoiceChip(
              label: Text('Chưa đọc (${state.unreadNotificationCount})'),
              selected: _notifModeFilter == 'unread',
              onSelected: (_) => setState(() {
                _notifModeFilter = 'unread';
                _visibleNotifLimit = 20;
              }),
            ),
            ChoiceChip(
              label: const Text('Khẩn cấp & Cần xử lý'),
              selected: _notifModeFilter == 'action',
              onSelected: (_) => setState(() {
                _notifModeFilter = 'action';
                _visibleNotifLimit = 20;
              }),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const HubEmptyState(
            icon: Icons.notifications_none_rounded,
            title: 'Mọi thứ đều đã gọn gàng',
            subtitle:
                'Không có thông báo mới nào trong bộ lọc này. Bạn sẽ nhận được nhắc nhở khi có lịch giỗ, thuốc, hóa đơn hoặc tin nhắn mới.',
          )
        else ...[
          for (final item in items.take(_visibleNotifLimit)) ...[
            _buildNotificationCard(context, state, item),
            const SizedBox(height: 10),
          ],
          if (items.length > _visibleNotifLimit)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.expand_more_rounded),
                label: Text(
                  'Xem thêm thông báo (còn ${items.length - _visibleNotifLimit})',
                ),
                onPressed: () => setState(() => _visibleNotifLimit += 20),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildNotificationCard(
    BuildContext context,
    FamilyHubState state,
    HubNotification item,
  ) {
    final (Color accent, IconData icon) = switch (item.priority) {
      NotificationPriority.p0Emergency => (
          AppTheme.loveRose,
          Icons.warning_amber_rounded
        ),
      NotificationPriority.p1Action => (
          AppTheme.primaryAmber,
          Icons.notification_important_rounded
        ),
      NotificationPriority.p2Reminder => (
          AppTheme.primaryEmerald,
          Icons.event_note_rounded
        ),
      NotificationPriority.p3Social => (
          AppTheme.accentIndigo,
          Icons.mark_chat_unread_rounded
        ),
    };

    return SoftSurfaceCard(
      padding: const EdgeInsets.all(14),
      color: item.isRead
          ? AppTheme.cardColor(context)
          : AppTheme.tintSurface(context, accent),
      border: Border.all(
        color: item.priority == NotificationPriority.p0Emergency
            ? AppTheme.loveRose
            : (item.isRead
                ? AppTheme.border(context)
                : accent.withValues(alpha: 0.35)),
        width: item.priority == NotificationPriority.p0Emergency ? 1.6 : 1,
      ),
      onTap: () {
        if (!item.isRead) state.markNotificationRead(item.id);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SoftIconBadge(icon: icon, color: accent, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        StatusPill(
                          label: item.priority.label,
                          backgroundColor: accent.withValues(alpha: 0.14),
                          textColor: accent,
                          fontSize: 10.5,
                        ),
                        const SizedBox(width: 6),
                        StatusPill(
                          label: item.space.shortLabel,
                          backgroundColor: AppTheme.subtleBg(context),
                          textColor: AppTheme.muted(context),
                          fontSize: 10.5,
                        ),
                        const Spacer(),
                        if (!item.isRead)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink(context),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.body,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: AppTheme.inkSecondaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${item.category.label} • ${item.timeLabel}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (item.actionType != NotificationActionType.none &&
                  item.actionLabel != null)
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent.withValues(alpha: 0.14),
                    foregroundColor: AppTheme.isDark(context)
                        ? accent.withValues(alpha: 0.95)
                        : accent,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () => _executeNotificationAction(context, state, item),
                  child: Text(
                    item.actionLabel!,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              const Spacer(),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: AppTheme.muted(context),
                ),
                onPressed: () {
                  state.snoozeNotification(item.id, const Duration(minutes: 30));
                  showHubSnackBar(
                    context,
                    'Đã tạm hoãn thông báo 30 phút.',
                    icon: Icons.snooze_rounded,
                  );
                },
                child: const Text('Hoãn 30p'),
              ),
              IconButton(
                tooltip: 'Ẩn thông báo',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close_rounded,
                    size: 18, color: AppTheme.muted(context)),
                onPressed: () => state.archiveNotification(item.id),
              ),
            ],
          ),
        ],
      ),
    );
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
              'Đã xác nhận uống thuốc & tắt chuông nhắc!',
              icon: Icons.medication_rounded,
            );
          }
        }
      case NotificationActionType.markBillPaid:
        if (item.actionTargetId != null) {
          state.toggleRecurringBillPaid(item.actionTargetId!);
          showHubSnackBar(
            context,
            'Đã đánh dấu thanh toán hóa đơn & ghi vào Thu Chi!',
            icon: Icons.receipt_long_rounded,
          );
        }
      case NotificationActionType.completeTask:
        if (item.actionTargetId != null) {
          state.toggleTaskCompleted(item.actionTargetId!);
          showHubSnackBar(
            context,
            'Đã đánh dấu hoàn thành công việc!',
            icon: Icons.task_alt_rounded,
          );
        }
      case NotificationActionType.approveClaim:
        if (item.actionTargetId != null) {
          state.approveClaimRequest(item.actionTargetId!);
          showHubSnackBar(
            context,
            'Đã duyệt liên kết hồ sơ thành viên!',
            icon: Icons.verified_user_rounded,
          );
        }
      case NotificationActionType.cancelBreakGlass:
        state.configureEmergencyBreakGlass(
          grantedToName: state.emergencyGrant.grantedToName,
          grantedToRelation: state.emergencyGrant.grantedToRelation,
          active: false,
          duration: const Duration(hours: 48),
        );
        showHubSnackBar(
          context,
          'Đã thu hồi ủy quyền mở Két khẩn cấp ngay lập tức!',
          icon: Icons.shield_rounded,
        );
      case NotificationActionType.openRsvp:
        setState(() => _activeTab = 2);
      case NotificationActionType.openMessages:
        final ch = MessageChannelType.values.firstWhere(
          (c) => c.name == item.actionTargetId,
          orElse: () => MessageChannelType.familyChat,
        );
        setState(() {
          _activeChannel = ch;
          _activeTab = 1;
        });
        state.markChannelMessagesRead(ch);
      case NotificationActionType.callPerson:
        if (item.secondaryPayload != null && item.secondaryPayload!.isNotEmpty) {
          await NativeActionsService.dialPhone(item.secondaryPayload!);
        }
      case NotificationActionType.none:
        break;
    }
  }

  // =========================================================================
  // TAB 1: STRUCTURED 3-CHANNEL MESSAGING
  // =========================================================================
  Widget _buildMessagesTab(BuildContext context, FamilyHubState state) {
    final messages = state.messagesForChannel(_activeChannel);
    final canPost = state.canPostToChannel(_activeChannel);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HubSegmentedBar<MessageChannelType>(
                value: _activeChannel,
                activeAccent: _activeChannel == MessageChannelType.clanBroadcast
                    ? AppTheme.primaryAmber
                    : (_activeChannel == MessageChannelType.seniorMailbox
                        ? AppTheme.loveRose
                        : AppTheme.primaryEmerald),
                items: [
                  for (final ch in MessageChannelType.values)
                    (
                      value: ch,
                      label: state.unreadMessagesCount(ch) > 0
                          ? '${ch.shortLabel} (${state.unreadMessagesCount(ch)})'
                          : ch.shortLabel,
                      icon: null,
                    ),
                ],
                onChanged: (ch) {
                  setState(() {
                    _activeChannel = ch;
                    _replyingTo = null;
                    _visibleMsgLimit = 20;
                  });
                  state.markChannelMessagesRead(ch);
                },
              ),
              const SizedBox(height: 6),
              Text(
                _activeChannel.description,
                style: TextStyle(fontSize: 12, color: AppTheme.muted(context)),
              ),
            ],
          ),
        ),
        Expanded(
          child: messages.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: HubEmptyState(
                    icon: Icons.chat_bubble_outline_rounded,
                    title: 'Chưa có tin nhắn trong ${_activeChannel.shortLabel}',
                    subtitle: _activeChannel == MessageChannelType.seniorMailbox
                        ? 'Hãy gửi một lời chúc hoặc dặn dò uống thuốc để hiển thị chữ lớn trên máy Ông/Bà.'
                        : 'Bắt đầu nhắn tin có ngữ cảnh — không lo trôi thông tin quan trọng.',
                  ),
                )
              : Builder(builder: (_) {
                  final visibleMsgs = messages.take(_visibleMsgLimit).toList();
                  final hasMore = messages.length > visibleMsgs.length;
                  return ListView.separated(
                    physics: AppTheme.scrollPhysics,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: visibleMsgs.length + (hasMore ? 1 : 0),
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (ctx, i) {
                      if (i == visibleMsgs.length) {
                        return OutlinedButton.icon(
                          icon: const Icon(Icons.expand_more_rounded),
                          label: Text(
                            'Xem thêm tin nhắn cũ (còn ${messages.length - visibleMsgs.length})',
                          ),
                          onPressed: () =>
                              setState(() => _visibleMsgLimit += 20),
                        );
                      }
                      return _buildMessageCard(ctx, state, visibleMsgs[i]);
                    },
                  );
                }),
        ),
        _buildMessageComposer(context, state, canPost),
      ],
    );
  }

  Widget _buildMessageCard(
    BuildContext context,
    FamilyHubState state,
    FamilyMessage msg,
  ) {
    final actor = state.currentActorPersonId;
    final isClan = msg.channel == MessageChannelType.clanBroadcast;
    final isSenior = msg.channel == MessageChannelType.seniorMailbox;
    final accent = isClan
        ? AppTheme.primaryAmber
        : (isSenior ? AppTheme.loveRose : AppTheme.primaryEmerald);
    final hasExpenseHint =
        msg.detectedExpenseAmount != null && msg.detectedExpenseAmount! > 0;

    return SoftSurfaceCard(
      padding: const EdgeInsets.all(14),
      border: msg.isPinned
          ? Border.all(color: accent.withValues(alpha: 0.55), width: 1.5)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PersonMonogramAvatar(
                name: msg.senderName,
                size: 36,
                startColor: accent,
                endColor: accent.withValues(alpha: 0.72),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            msg.senderName,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(context),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (msg.isPinned) ...[
                          const SizedBox(width: 6),
                          Icon(Icons.push_pin_rounded, size: 14, color: accent),
                        ],
                      ],
                    ),
                    Text(
                      'Tới ${msg.recipientName} • ${msg.timeLabel}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_horiz_rounded,
                    size: 20, color: AppTheme.muted(context)),
                onSelected: (act) async {
                  if (act == 'reply') {
                    setState(() => _replyingTo = msg);
                  } else if (act == 'pin') {
                    state.togglePinFamilyMessage(msg.id);
                  } else if (act == 'task') {
                    if (state.convertMessageToTask(msg.id)) {
                      showHubSnackBar(
                        context,
                        'Đã tạo Việc cần làm từ tin nhắn!',
                        icon: Icons.task_alt_rounded,
                      );
                    }
                  } else if (act == 'share') {
                    await NativeActionsService.shareTextContent(
                      subject: '${msg.channel.shortLabel} — ${msg.senderName}',
                      text:
                          '[Family Hub • ${msg.channel.shortLabel}]\n${msg.senderName}: ${msg.content}',
                    );
                  } else if (act == 'delete') {
                    final ok = await confirmDeleteDialog(
                      context,
                      title: 'Xóa tin nhắn này?',
                      message: 'Tin nhắn sẽ bị xóa khỏi kênh ${_activeChannel.shortLabel}.',
                    );
                    if (ok) state.deleteFamilyMessage(msg.id);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'reply',
                    child: Text('Trả lời trích dẫn'),
                  ),
                  PopupMenuItem(
                    value: 'pin',
                    child: Text(msg.isPinned ? 'Bỏ ghim tin' : 'Ghim tin quan trọng'),
                  ),
                  if (!msg.convertedToTask)
                    const PopupMenuItem(
                      value: 'task',
                      child: Text('Tạo Việc nhà từ tin này'),
                    ),
                  const PopupMenuItem(
                    value: 'share',
                    child: Text('Chuyển tiếp sang Zalo / SMS'),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Xóa tin nhắn',
                        style: TextStyle(color: AppTheme.loveRose)),
                  ),
                ],
              ),
            ],
          ),
          if (msg.replyPreviewText != null && msg.replyPreviewText!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.subtleBg(context),
                borderRadius: HubRadius.xsAll,
                border: Border(left: BorderSide(color: accent, width: 3)),
              ),
              child: Text(
                msg.replyPreviewText!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: AppTheme.muted(context),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            msg.content,
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: AppTheme.ink(context),
            ),
          ),

          // Smart Action Chips (Expense Quick-Log / RSVP / Task)
          if (hasExpenseHint || msg.linkedEventId != null || msg.convertedToTask) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (hasExpenseHint)
                  ActionChip(
                    avatar: Icon(
                      msg.convertedToExpense
                          ? Icons.check_circle_rounded
                          : Icons.account_balance_wallet_rounded,
                      size: 16,
                      color: AppTheme.primaryEmerald,
                    ),
                    label: Text(
                      msg.convertedToExpense
                          ? 'Đã ghi Thu Chi ✓'
                          : 'Ghi Thu Chi (${(msg.detectedExpenseAmount! / 1000).round()}k)',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: msg.convertedToExpense
                        ? null
                        : () {
                            if (state.convertMessageToExpense(msg.id)) {
                              HubHaptics.medium();
                              showHubSnackBar(
                                context,
                                'Đã ghi khoản "${msg.detectedExpenseTitle}" vào Thu Chi!',
                                icon: Icons.check_circle_rounded,
                              );
                            }
                          },
                  ),
                if (msg.linkedEventId != null)
                  ActionChip(
                    avatar: const Icon(
                      Icons.event_available_rounded,
                      size: 16,
                      color: AppTheme.primaryAmber,
                    ),
                    label: const Text(
                      'Mở xác nhận RSVP mâm cỗ',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    onPressed: () => setState(() => _activeTab = 2),
                  ),
                if (msg.convertedToTask)
                  const StatusPill(
                    label: 'Đã tạo Việc nhà ✓',
                    backgroundColor: Color(0xFFD1FAE5),
                    textColor: AppTheme.primaryEmeraldDark,
                    fontSize: 11,
                  ),
              ],
            ),
          ],

          const SizedBox(height: 10),
          // Reactions + Read Receipt Footer
          Row(
            children: [
              for (final emoji in const ['❤️', '👍', '🙏']) ...[
                Builder(builder: (_) {
                  final voters = msg.reactions[emoji] ?? const [];
                  final active = voters.contains(actor);
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      borderRadius: HubRadius.pillAll,
                      onTap: () {
                        HubHaptics.selection();
                        state.toggleReactionOnMessage(msg.id, emoji);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: active
                              ? AppTheme.tintSurface(context, accent)
                              : AppTheme.subtleBg(context),
                          borderRadius: HubRadius.pillAll,
                          border: Border.all(
                            color: active
                                ? accent.withValues(alpha: 0.45)
                                : Colors.transparent,
                          ),
                        ),
                        child: Text(
                          voters.isEmpty ? emoji : '$emoji ${voters.length}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
              const Spacer(),
              Icon(Icons.done_all_rounded,
                  size: 14, color: AppTheme.muted(context)),
              const SizedBox(width: 4),
              Text(
                '${msg.readByPersonIds.length} đã xem',
                style: TextStyle(fontSize: 11.5, color: AppTheme.muted(context)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMessageComposer(
    BuildContext context,
    FamilyHubState state,
    bool canPost,
  ) {
    if (!canPost) {
      return SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: AppTheme.cardColor(context),
            border: Border(top: BorderSide(color: AppTheme.divider(context))),
          ),
          child: Row(
            children: [
              const Icon(Icons.campaign_rounded,
                  size: 18, color: AppTheme.primaryAmber),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Bảng tin Dòng họ chỉ dành cho Trưởng họ & Ban quản trị đăng tin chính thức (tránh loãng tin). Bạn có thể thả cảm xúc hoặc xác nhận RSVP.',
                  style: TextStyle(fontSize: 12, color: AppTheme.muted(context)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        decoration: BoxDecoration(
          color: AppTheme.cardColor(context),
          border: Border(top: BorderSide(color: AppTheme.divider(context))),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_replyingTo != null)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.subtleBg(context),
                  borderRadius: HubRadius.xsAll,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Đang trả lời ${_replyingTo!.senderName}: "${_replyingTo!.content}"',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.muted(context),
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon: const Icon(Icons.close_rounded, size: 16),
                      onPressed: () => setState(() => _replyingTo = null),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                if (_activeChannel == MessageChannelType.clanBroadcast)
                  IconButton(
                    tooltip: 'Ghim thông báo',
                    icon: Icon(
                      _pinOnSend
                          ? Icons.push_pin_rounded
                          : Icons.push_pin_outlined,
                      color: _pinOnSend
                          ? AppTheme.primaryAmber
                          : AppTheme.muted(context),
                    ),
                    onPressed: () => setState(() => _pinOnSend = !_pinOnSend),
                  ),
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    minLines: 1,
                    maxLines: 3,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: switch (_activeChannel) {
                        MessageChannelType.familyChat =>
                          'Nhắn cả nhà (VD: Mua sữa 350k quỹ chung)...',
                        MessageChannelType.clanBroadcast =>
                          'Đăng thông báo chính thức tới Đại Tộc...',
                        MessageChannelType.seniorMailbox =>
                          'Gửi lời chúc / dặn uống thuốc cho Ông Bà...',
                      },
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: AppTheme.primaryEmerald,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.send_rounded, size: 20),
                  onPressed: () {
                    final sent = state.sendFamilyMessage(
                      channel: _activeChannel,
                      content: _msgCtrl.text,
                      replyToMessageId: _replyingTo?.id,
                      replyPreviewText: _replyingTo != null
                          ? '${_replyingTo!.senderName}: ${_replyingTo!.content}'
                          : null,
                      pinImmediately: _pinOnSend,
                    );
                    if (sent == null) return;
                    HubHaptics.light();
                    _msgCtrl.clear();
                    setState(() {
                      _replyingTo = null;
                      _pinOnSend = false;
                    });
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // TAB 2: ACTIONABLE APPROVALS, BREAK-GLASS & EVENT RSVP (BANQUET TABLES)
  // =========================================================================
  Widget _buildApprovalsAndRsvpTab(BuildContext context, FamilyHubState state) {
    final pendingClaims = state.pendingClaimRequests;
    final breakGlassActive = state.emergencyGrant.isValidAt(DateTime.now());
    final activeInvites = state.spaceInvites
        .where((i) => i.isValidAt(DateTime.now()))
        .toList();

    final rsvpTargets = [
      (
        id: 'ev_1',
        title: 'Họp trù bị & Lễ Giỗ Tổ Đại Tộc',
        subtitle: 'Nhà thờ Tổ Đông Sơn • Chốt số mâm cỗ (6 người/mâm)',
        space: AppSpace.clan,
      ),
      (
        id: 'ev_2',
        title: 'Bữa cơm cuối tuần mời Ông Bà sang chơi',
        subtitle: '11:30 Chủ Nhật • Chuẩn bị lẩu gà lá é',
        space: AppSpace.family,
      ),
    ];

    return ListView(
      physics: AppTheme.scrollPhysics,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        if (breakGlassActive) ...[
          SoftSurfaceCard(
            padding: const EdgeInsets.all(16),
            color: AppTheme.tintRose(context),
            border: Border.all(color: AppTheme.loveRose, width: 1.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: AppTheme.loveRose, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Ủy quyền mở Két khẩn cấp (Break-Glass) đang bật',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.onTintRose(context),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Người được ủy quyền: ${state.emergencyGrant.grantedToName}. Nếu bạn không yêu cầu, hãy bấm thu hồi ngay.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.inkSecondaryOf(context),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.loveRose,
                  ),
                  icon: const Icon(Icons.shield_rounded, size: 18),
                  label: const Text('Thu hồi quyền mở két ngay'),
                  onPressed: () {
                    state.configureEmergencyBreakGlass(
                      grantedToName: state.emergencyGrant.grantedToName,
                      grantedToRelation: state.emergencyGrant.grantedToRelation,
                      active: false,
                      duration: const Duration(hours: 48),
                    );
                    showHubSnackBar(
                      context,
                      'Đã thu hồi quyền mở Két khẩn cấp!',
                      icon: Icons.verified_user_rounded,
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Section 1: Pending Profile Claim Approvals
        SectionHeader(
          title: 'Duyệt nhận hồ sơ thành viên (${pendingClaims.length})',
        ),
        const SizedBox(height: 8),
        if (pendingClaims.isEmpty)
          SoftSurfaceCard(
            padding: const EdgeInsets.all(14),
            child: Text(
              'Hiện không có yêu cầu nhận hồ sơ nào chờ duyệt.',
              style: TextStyle(fontSize: 13, color: AppTheme.muted(context)),
            ),
          )
        else
          for (final req in pendingClaims) ...[
            SoftSurfaceCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${req.requesterName} xin nhận hồ sơ "${req.targetPersonName}"',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${req.matchReason}${req.requesterPhone.isNotEmpty ? ' • SĐT: ${req.requesterPhone}' : ''}',
                    style:
                        TextStyle(fontSize: 12.5, color: AppTheme.muted(context)),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => state.rejectClaimRequest(req.id),
                          child: const Text('Từ chối'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.primaryEmeraldDark,
                          ),
                          onPressed: () {
                            state.approveClaimRequest(req.id);
                            HubHaptics.medium();
                            showHubSnackBar(
                              context,
                              'Đã duyệt liên kết hồ sơ "${req.targetPersonName}"!',
                              icon: Icons.verified_user_rounded,
                            );
                          },
                          child: const Text('Duyệt ngay'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],

        const SizedBox(height: 16),
        // Section 2: Event RSVP & Banquet Table Estimator
        const SectionHeader(title: 'Xác nhận tham dự (RSVP) & Tính Mâm Cỗ'),
        const SizedBox(height: 8),
        for (final target in rsvpTargets) ...[
          _buildRsvpEventCard(
            context,
            state,
            eventId: target.id,
            title: target.title,
            subtitle: target.subtitle,
            space: target.space,
          ),
          const SizedBox(height: 12),
        ],

        if (activeInvites.isNotEmpty) ...[
          const SizedBox(height: 6),
          SectionHeader(
            title: 'Mã mời đang hoạt động (${activeInvites.length})',
          ),
          const SizedBox(height: 8),
          for (final inv in activeInvites.take(5)) ...[
            SoftSurfaceCard(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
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
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          inv.code,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            letterSpacing: 1.2,
                            color: AppTheme.ink(context),
                          ),
                        ),
                        Text(
                          '${inv.spaceName} • ${inv.targetPersonName ?? 'Mã nhóm (${inv.usedCount}/${inv.maxUses})'}',
                          style: TextStyle(
                            fontSize: 12,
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
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }

  Widget _buildRsvpEventCard(
    BuildContext context,
    FamilyHubState state, {
    required String eventId,
    required String title,
    required String subtitle,
    required AppSpace space,
  }) {
    final summary = state.rsvpSummaryForEvent(eventId);
    final responses = state.rsvpsForEvent(eventId);
    final myRsvp = state.myRsvpForEvent(eventId);
    final accent =
        space == AppSpace.clan ? AppTheme.primaryAmber : AppTheme.primaryEmerald;

    return SoftSurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SoftIconBadge(
                icon: space == AppSpace.clan
                    ? Icons.temple_buddhist_rounded
                    : Icons.dinner_dining_rounded,
                color: accent,
                size: 42,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.tintSurface(context, accent),
              borderRadius: HubRadius.smAll,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _metricCol(context, '${summary.totalPeople}', 'Tổng khách'),
                _metricCol(context, '${summary.totalAdults}L / ${summary.totalChildren}N', 'Lớn / Nhỏ'),
                _metricCol(
                  context,
                  '${summary.estimatedTables} mâm',
                  'Dự kiến (6/mâm)',
                  highlight: accent,
                ),
              ],
            ),
          ),
          if (responses.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final r in responses)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Icon(
                      r.status == RsvpStatus.going
                          ? Icons.check_circle_rounded
                          : (r.status == RsvpStatus.maybe
                              ? Icons.help_outline_rounded
                              : Icons.cancel_outlined),
                      size: 15,
                      color: r.status == RsvpStatus.going
                          ? AppTheme.primaryEmerald
                          : (r.status == RsvpStatus.maybe
                              ? AppTheme.primaryAmber
                              : AppTheme.inkMuted),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${r.personName}: ${r.status.label}${r.status == RsvpStatus.going ? ' (${r.adultsCount} lớn, ${r.childrenCount} nhỏ)' : ''}${r.note.isNotEmpty ? ' • ${r.note}' : ''}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.inkSecondaryOf(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              icon: Icon(
                myRsvp == null ? Icons.how_to_reg_rounded : Icons.edit_rounded,
                size: 17,
              ),
              label: Text(
                myRsvp == null
                    ? 'Xác nhận tham dự của nhà mình'
                    : 'Sửa xác nhận (${myRsvp.status.label})',
              ),
              onPressed: () => _showRsvpDialog(
                context,
                state,
                eventId: eventId,
                eventTitle: title,
                space: space,
                existing: myRsvp,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricCol(
    BuildContext context,
    String value,
    String label, {
    Color? highlight,
  }) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: highlight ?? AppTheme.ink(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: AppTheme.muted(context)),
        ),
      ],
    );
  }

  Future<void> _showRsvpDialog(
    BuildContext context,
    FamilyHubState state, {
    required String eventId,
    required String eventTitle,
    required AppSpace space,
    EventRsvp? existing,
  }) async {
    var status = existing?.status ?? RsvpStatus.going;
    var adults = existing?.adultsCount ?? 2;
    var children = existing?.childrenCount ?? 1;
    final noteCtrl = TextEditingController(text: existing?.note ?? '');

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.cardColor(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const HubSheetHandle(),
                const SizedBox(height: 14),
                Text(
                  'Xác nhận tham dự: $eventTitle',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: 14),
                HubChoiceChips<RsvpStatus>(
                  label: 'Trạng thái tham dự',
                  value: status,
                  options: const [
                    HubSelectOption(
                      value: RsvpStatus.going,
                      label: 'Tham dự',
                      icon: Icons.check_circle_rounded,
                    ),
                    HubSelectOption(
                      value: RsvpStatus.maybe,
                      label: 'Chưa chắc',
                      icon: Icons.help_outline_rounded,
                    ),
                    HubSelectOption(
                      value: RsvpStatus.declined,
                      label: 'Bận / Gửi lễ',
                      icon: Icons.cancel_outlined,
                    ),
                  ],
                  onChanged: (v) => setSheetState(() => status = v),
                ),
                if (status == RsvpStatus.going) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _counterBox(
                          ctx,
                          label: 'Người lớn',
                          value: adults,
                          onChanged: (v) => setSheetState(() => adults = v),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _counterBox(
                          ctx,
                          label: 'Trẻ em',
                          value: children,
                          onChanged: (v) => setSheetState(() => children = v),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Ghi chú (VD: Về từ sáng sớm, mang hoa quả...)',
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primaryEmeraldDark,
                    minimumSize: const Size(double.infinity, 50),
                  ),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Lưu xác nhận RSVP'),
                  onPressed: () {
                    state.submitEventRsvp(
                      eventId: eventId,
                      eventTitle: eventTitle,
                      space: space,
                      status: status,
                      adultsCount: adults,
                      childrenCount: children,
                      note: noteCtrl.text,
                    );
                    HubHaptics.medium();
                    Navigator.of(ctx).pop();
                    showHubSnackBar(
                      context,
                      'Đã cập nhật xác nhận tham dự & tự động tính lại số mâm cỗ!',
                      icon: Icons.event_available_rounded,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    noteCtrl.dispose();
  }

  Widget _counterBox(
    BuildContext context, {
    required String label,
    required int value,
    required ValueChanged<int> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.subtleBg(context),
        borderRadius: HubRadius.smAll,
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.muted(context),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.remove_circle_outline_rounded),
                onPressed: value > 0 ? () => onChanged(value - 1) : null,
              ),
              Text(
                '$value',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink(context),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.add_circle_outline_rounded),
                onPressed: value < 20 ? () => onChanged(value + 1) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
