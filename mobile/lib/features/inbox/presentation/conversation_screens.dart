import 'package:flutter/material.dart';

import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../members/presentation/member_profile_screen.dart';
import '../../events/presentation/invitation_screens.dart';

// Conversations: list → conversation (thread starters) → thread (replies).
// Everything is stored locally for now; each message already carries its
// conversation key, thread root and participants for syncing later.

Color conversationAccent(MessageChannelType channel) => switch (channel) {
      MessageChannelType.clanBroadcast => AppTheme.primaryAmber,
      MessageChannelType.seniorMailbox => AppTheme.loveRose,
      MessageChannelType.direct => AppTheme.accentIndigo,
      MessageChannelType.familyChat => AppTheme.primaryEmerald,
    };

IconData _channelIcon(MessageChannelType channel) => switch (channel) {
      MessageChannelType.clanBroadcast => Icons.campaign_rounded,
      MessageChannelType.seniorMailbox => Icons.favorite_rounded,
      MessageChannelType.direct => Icons.person_rounded,
      MessageChannelType.familyChat => Icons.home_rounded,
    };

/// Opens a conversation by key ('familyChat', 'dm:a|b'…).
Future<void> openConversation(BuildContext context, String key) {
  return Navigator.of(context).push(
    HubPageRoute<void>(builder: (_) => ConversationScreen(conversationKey: key)),
  );
}

/// Opens (or starts) the direct conversation with [personId].
Future<void> openDirectConversation(BuildContext context, String personId) {
  final state = FamilyHubScope.of(context);
  return openConversation(context, state.directKeyWith(personId));
}

Future<void> openThread(BuildContext context, String rootId) {
  return Navigator.of(context).push(
    HubPageRoute<void>(builder: (_) => ThreadScreen(rootId: rootId)),
  );
}

/// Picks a person, then opens the direct conversation with them.
Future<void> showNewDirectMessagePicker(BuildContext context) async {
  final state = FamilyHubScope.of(context);
  final people = state.directMessageCandidates();
  final picked = await showHubSheet<String>(
    context: context,
    title: 'Nhắn riêng cho',
    builder: (sheetCtx) => people.isEmpty
        ? const HubEmptyState(
            icon: Icons.group_outlined,
            title: 'Chưa có thành viên nào',
            subtitle: 'Mời người nhà trong Cài đặt.',
          )
        : HubListGroup(
            children: [
              for (final m in people)
                HubListRow(
                  leading: PersonMonogramAvatar(name: m.name, size: 36),
                  title: m.name,
                  subtitle: state.relativeRelationFor(
                    m.effectivePersonId,
                    fallback: m.relation,
                  ),
                  titleMaxLines: 1,
                  onTap: () => Navigator.pop(sheetCtx, m.effectivePersonId),
                ),
            ],
          ),
  );
  if (picked == null || !context.mounted) return;
  await openDirectConversation(context, picked);
}

// ===========================================================================
// LIST
// ===========================================================================

/// The "Tin nhắn" tab: family channels first, then direct conversations.
class ConversationListView extends StatelessWidget {
  const ConversationListView({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final conversations = state.messageConversations();
    final channels = conversations.where((c) => !c.isDirect).toList();
    final directs = conversations.where((c) => c.isDirect).toList();

    return ListView(
      physics: AppTheme.scrollPhysics,
      padding: const EdgeInsets.fromLTRB(
          HubSpacing.md, 0, HubSpacing.md, HubSpacing.xl),
      children: [
        HubListGroup(
          children: [for (final c in channels) _ConversationRow(conversation: c)],
        ),
        HubGap.lg,
        Row(
          children: [
            Expanded(
              child: Text('Nhắn riêng', style: HubText.heading(context)),
            ),
            HubButton(
              label: 'Tin nhắn mới',
              icon: Icons.edit_outlined,
              kind: HubButtonKind.text,
              onPressed: () => showNewDirectMessagePicker(context),
            ),
          ],
        ),
        HubGap.xs,
        if (directs.isEmpty)
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Text(
              'Chưa có tin nhắn riêng.',
              style: HubText.bodySmall(context)
                  .copyWith(color: AppTheme.muted(context)),
            ),
          )
        else
          HubListGroup(
            children: [
              for (final c in directs) _ConversationRow(conversation: c),
            ],
          ),
      ],
    );
  }
}

class _ConversationRow extends StatelessWidget {
  final MessageConversation conversation;
  const _ConversationRow({required this.conversation});

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    final last = c.lastMessage;
    final accent = conversationAccent(c.channel);
    final preview = last == null
        ? 'Chưa có tin nhắn'
        : '${last.senderName.split(' ').last}: ${last.content}';
    return HubListRow(
      leading: c.isDirect
          ? PersonMonogramAvatar(
              name: c.title,
              size: 36,
              startColor: accent,
              endColor: accent.withValues(alpha: 0.72),
            )
          : SoftIconBadge(icon: _channelIcon(c.channel), color: accent, size: 36),
      title: c.title,
      titleMaxLines: 1,
      subtitle: preview,
      unread: c.unreadCount > 0,
      trailing: Padding(
        padding: const EdgeInsets.only(right: HubSpacing.sm, top: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (last != null)
              Text(_shortTime(last), style: HubText.caption(context)),
            if (c.unreadCount > 0) ...[
              HubGap.xxs,
              _CountBadge(count: c.unreadCount),
            ],
          ],
        ),
      ),
      onTap: () => openConversation(context, c.key),
    );
  }
}

class _CountBadge extends StatelessWidget {
  final int count;
  const _CountBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: AppTheme.loveRose,
        borderRadius: HubRadius.pillAll,
      ),
      child: Text(
        '$count',
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontSize: HubFontSize.caption,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Short time for the conversation list: "09:15" today, "Hôm qua",
/// "03/12" this year, "03/12/2025" before.
String _shortTime(FamilyMessage m) {
  final label = FamilyHubState.messageTimeLabel(m);
  if (label.startsWith('Hôm nay, ')) return label.substring(9);
  if (label.startsWith('Hôm qua')) return 'Hôm qua';
  final comma = label.indexOf(',');
  return comma == -1 ? label : label.substring(0, comma);
}

// ===========================================================================
// CONVERSATION
// ===========================================================================

class ConversationScreen extends StatefulWidget {
  final String conversationKey;
  const ConversationScreen({super.key, required this.conversationKey});

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  bool _markedRead = false;

  /// Newest messages shown; older ones come in pages from the top.
  int _shown = kHubPageSize;

  void _markRead(FamilyHubState state) {
    if (_markedRead) return;
    _markedRead = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) state.markConversationRead(widget.conversationKey);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    _markRead(state);
    final key = widget.conversationKey;
    final channel = state.channelForConversation(key);
    final accent = conversationAccent(channel);
    final peer = state.peerOfConversation(key);
    final peerMember = peer == null ? null : state.spaceMemberForPerson(peer);
    final roots = state.threadRoots(key);
    final pinned = state.pinnedMessages(key);
    final canStart = state.canStartThreadIn(key);

    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: peer == null
              ? null
              : () => openMemberProfile(context, peer),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  state.conversationTitle(key),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: HubText.title(context)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
                if (peer != null)
                  Text(
                    state.relativeRelationFor(peer,
                        fallback: peerMember?.relation ?? 'Thành viên'),
                    style: HubText.caption(context),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Tìm trong tin nhắn',
            icon: const Icon(Icons.search_rounded),
            onPressed: () => _showSearch(context, state, key),
          ),
          if (peerMember != null && peerMember.phone.isNotEmpty)
            IconButton(
              tooltip: 'Gọi ${peerMember.name}',
              icon: const Icon(Icons.call_rounded),
              onPressed: () {
                if (!PlatformCapabilities.canCallPhoneDirect) {
                  showHubSnackBar(
                    context,
                    PlatformCapabilities.directCallPhoneNotice(
                      peerMember.name,
                      peerMember.phone,
                    ),
                    icon: Icons.call_rounded,
                  );
                  return;
                }
                NativeActionsService.dialPhone(peerMember.phone);
              },
            ),
          if (peer != null)
            IconButton(
              tooltip: 'Xem hồ sơ',
              icon: const Icon(Icons.person_outline_rounded),
              onPressed: () => openMemberProfile(context, peer),
            ),
        ],
      ),
      body: Column(
        children: [
          if (pinned.isNotEmpty)
            _PinnedBar(messages: pinned, accent: accent),
          Expanded(
            child: roots.isEmpty
                ? HubEmptyState(
                    icon: Icons.chat_bubble_outline_rounded,
                    title: 'Chưa có tin nhắn',
                    subtitle: peer != null
                        ? 'Gửi lời hỏi thăm ${state.conversationTitle(key)}.'
                        : 'Gửi tin đầu tiên.',
                  )
                : ListView.separated(
                    reverse: true,
                    physics: AppTheme.scrollPhysics,
                    padding: const EdgeInsets.fromLTRB(
                        HubSpacing.md, HubSpacing.sm, HubSpacing.md, HubSpacing.md),
                    itemCount: roots.length > _shown ? _shown + 1 : roots.length,
                    separatorBuilder: (_, __) => HubGap.sm,
                    itemBuilder: (ctx, i) {
                      // Reversed list: the last item sits on top.
                      if (i == _shown) {
                        return Center(
                          child: TextButton.icon(
                            icon: const Icon(Icons.expand_less_rounded, size: 18),
                            label: Text('Xem tin cũ hơn (còn ${roots.length - _shown})'),
                            onPressed: () {
                              HubHaptics.selection();
                              setState(() => _shown += kHubPageSize);
                            },
                          ),
                        );
                      }
                      final msg = roots[roots.length - 1 - i];
                      return MessageCard(
                        message: msg,
                        accent: accent,
                        showThreadSummary: true,
                      );
                    },
                  ),
          ),
          if (canStart)
            MessageComposer(
              hint: switch (channel) {
                MessageChannelType.familyChat => 'Nhắn cả nhà',
                MessageChannelType.clanBroadcast => 'Đăng tin cho dòng họ',
                MessageChannelType.seniorMailbox => 'Nhắn ông bà',
                MessageChannelType.direct =>
                  'Nhắn ${state.conversationTitle(key)}',
              },
              accent: accent,
              allowPin: channel == MessageChannelType.clanBroadcast,
              onInvite: () => startInvitation(context,
                  space: channel == MessageChannelType.clanBroadcast
                      ? AppSpace.clan
                      : AppSpace.family),
              onSend: (text, pin) => state.sendToConversation(
                key,
                content: text,
                pinImmediately: pin,
              ),
            )
          else
            const _ReadOnlyNote(
              text: 'Chỉ trưởng họ và ban quản trị được đăng tin mới.',
            ),
        ],
      ),
    );
  }
}

class _PinnedBar extends StatelessWidget {
  final List<FamilyMessage> messages;
  final Color accent;
  const _PinnedBar({required this.messages, required this.accent});

  @override
  Widget build(BuildContext context) {
    final first = messages.first;
    return Material(
      color: AppTheme.tintSurface(context, accent),
      child: InkWell(
        onTap: () => openThread(context, first.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: HubSpacing.md, vertical: HubSpacing.sm),
          child: Row(
            children: [
              Icon(Icons.push_pin_rounded,
                  size: 16, color: AppTheme.accentText(context, accent)),
              HubGap.xs,
              Expanded(
                child: Text(
                  first.content,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: HubText.bodySmall(context).copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink(context),
                  ),
                ),
              ),
              if (messages.length > 1) ...[
                HubGap.xs,
                Text('+${messages.length - 1}', style: HubText.caption(context)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReadOnlyNote extends StatelessWidget {
  final String text;
  const _ReadOnlyNote({required this.text});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
            horizontal: HubSpacing.md, vertical: HubSpacing.sm),
        decoration: BoxDecoration(
          color: AppTheme.cardColor(context),
          border: Border(top: BorderSide(color: AppTheme.divider(context))),
        ),
        child: Text(
          text,
          style: HubText.caption(context),
        ),
      ),
    );
  }
}

// ===========================================================================
// THREAD
// ===========================================================================

class ThreadScreen extends StatefulWidget {
  final String rootId;
  const ThreadScreen({super.key, required this.rootId});

  @override
  State<ThreadScreen> createState() => _ThreadScreenState();
}

class _ThreadScreenState extends State<ThreadScreen> {
  bool _markedRead = false;

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final root = state.messageById(widget.rootId);
    if (root == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const HubEmptyState(
          icon: Icons.chat_bubble_outline_rounded,
          title: 'Tin nhắn đã bị xoá',
          subtitle: 'Quay lại để xem các tin khác.',
        ),
      );
    }
    if (!_markedRead) {
      _markedRead = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) state.markThreadRead(widget.rootId);
      });
    }
    final accent = conversationAccent(root.channel);
    final replies = state.threadReplies(root.id);

    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Chuỗi trả lời',
              style:
                  HubText.title(context).copyWith(fontWeight: FontWeight.w700),
            ),
            Text(
              state.conversationTitle(root.conversationKey),
              style: HubText.caption(context),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              physics: AppTheme.scrollPhysics,
              padding: const EdgeInsets.fromLTRB(
                  HubSpacing.md, HubSpacing.sm, HubSpacing.md, HubSpacing.md),
              children: [
                MessageCard(message: root, accent: accent, inThread: true),
                HubGap.md,
                Row(
                  children: [
                    Text(
                      replies.isEmpty
                          ? 'Chưa có trả lời'
                          : '${replies.length} trả lời',
                      style: HubText.label(context)
                          .copyWith(color: AppTheme.muted(context)),
                    ),
                    HubGap.xs,
                    Expanded(child: Divider(color: AppTheme.divider(context))),
                  ],
                ),
                HubGap.sm,
                for (final r in replies) ...[
                  MessageCard(
                    message: r,
                    accent: accent,
                    inThread: true,
                    compact: true,
                  ),
                  HubGap.xs,
                ],
              ],
            ),
          ),
          MessageComposer(
            hint: 'Trả lời ${root.senderName.split(' ').last}',
            accent: accent,
            onSend: (text, _) => state.sendToConversation(
              root.conversationKey,
              content: text,
              threadRootId: root.id,
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// MESSAGE CARD & COMPOSER
// ===========================================================================

class MessageCard extends StatelessWidget {
  final FamilyMessage message;
  final Color accent;

  /// Shows the "n trả lời" line that opens the thread.
  final bool showThreadSummary;

  /// Inside a thread screen: no "Trả lời" action to open the same thread.
  final bool inThread;

  /// Smaller card for replies.
  final bool compact;

  const MessageCard({
    super.key,
    required this.message,
    required this.accent,
    this.showThreadSummary = false,
    this.inThread = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final msg = message;
    final actor = state.actorPersonIdFor(msg.channel.space);
    final isMine = msg.senderPersonId == actor;
    final hasExpenseHint =
        msg.detectedExpenseAmount != null && msg.detectedExpenseAmount! > 0;
    final replies =
        showThreadSummary ? state.threadReplies(msg.id) : const <FamilyMessage>[];
    final unreadReplies = showThreadSummary ? state.unreadInThread(msg.id) : 0;

    return SoftSurfaceCard(
      padding: EdgeInsets.all(compact ? HubSpacing.sm : HubSpacing.md),
      border: msg.isPinned && !msg.isThreadReply
          ? Border.all(color: accent.withValues(alpha: 0.55), width: 1.5)
          : null,
      onTap: showThreadSummary ? () => openThread(context, msg.id) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                borderRadius: HubRadius.pillAll,
                onTap: isMine
                    ? null
                    : () => openMemberProfile(context, msg.senderPersonId),
                child: PersonMonogramAvatar(
                  name: msg.senderName,
                  size: compact ? 30 : 36,
                  startColor: accent,
                  endColor: accent.withValues(alpha: 0.72),
                ),
              ),
              HubGap.xs,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            isMine ? 'Bạn' : msg.senderName,
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(context),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (msg.isPinned && !msg.isThreadReply) ...[
                          HubGap.xs,
                          Icon(Icons.push_pin_rounded, size: 14, color: accent),
                        ],
                      ],
                    ),
                    Text(
                      FamilyHubState.messageTimeLabel(msg),
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Thêm lựa chọn',
                icon: Icon(Icons.more_horiz_rounded,
                    size: 20, color: AppTheme.muted(context)),
                onPressed: () => _showActions(context, state),
              ),
            ],
          ),
          // Old quote-style replies saved before threads existed.
          if (msg.replyPreviewText != null &&
              msg.replyPreviewText!.isNotEmpty &&
              !msg.isThreadReply) ...[
            HubGap.xs,
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: HubSpacing.sm, vertical: HubSpacing.xs),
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
                  fontSize: HubFontSize.caption,
                  fontStyle: FontStyle.italic,
                  color: AppTheme.muted(context),
                ),
              ),
            ),
          ],
          HubGap.xs,
          Text(
            msg.content,
            style: TextStyle(
              fontSize: HubFontSize.small,
              height: 1.45,
              color: AppTheme.ink(context),
            ),
          ),
          if (hasExpenseHint ||
              state.invitationById(msg.linkedEventId) != null ||
              msg.convertedToTask) ...[
            HubGap.xs,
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
                          ? 'Đã ghi Thu Chi'
                          : 'Ghi Thu Chi (${(msg.detectedExpenseAmount! / 1000).round()}k)',
                      style: const TextStyle(
                        fontSize: HubFontSize.caption,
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
                                'Đã ghi khoản "${msg.detectedExpenseTitle}" vào Thu Chi.',
                                icon: Icons.check_circle_rounded,
                              );
                            }
                          },
                  ),
                if (state.invitationById(msg.linkedEventId) != null)
                  Builder(builder: (_) {
                    final inv = state.invitationById(msg.linkedEventId)!;
                    final pending = state
                        .pendingInvitationsForMe()
                        .any((i) => i.id == inv.id);
                    return ActionChip(
                      avatar: Icon(
                        pending
                            ? Icons.event_available_rounded
                            : Icons.groups_rounded,
                        size: 16,
                        color: AppTheme.primaryAmber,
                      ),
                      label: Text(
                        pending
                            ? 'Trả lời lời mời'
                            : 'Lời mời · ${invitationStatusLine(state, inv)}',
                        style: const TextStyle(
                            fontSize: HubFontSize.caption,
                            fontWeight: FontWeight.w700),
                      ),
                      onPressed: () => openInvitation(context, inv.id),
                    );
                  }),
                if (msg.convertedToTask)
                  StatusPill(
                    label: 'Đã tạo Việc nhà',
                    backgroundColor: HubColors.success(context).tint,
                    textColor: HubColors.success(context).onTint,
                    fontSize: HubFontSize.caption,
                  ),
              ],
            ),
          ],
          HubGap.xs,
          Row(
            children: [
              for (final (emoji, icon, label) in const [
                ('❤️', Icons.favorite_rounded, 'Thương'),
                ('👍', Icons.thumb_up_rounded, 'Thích'),
                ('🙏', Icons.volunteer_activism_rounded, 'Cảm ơn'),
              ])
                _ReactionButton(
                  icon: icon,
                  label: label,
                  voters: msg.reactions[emoji] ?? const [],
                  active: (msg.reactions[emoji] ?? const []).contains(actor),
                  accent: accent,
                  onTap: () {
                    HubHaptics.selection();
                    state.toggleReactionOnMessage(msg.id, emoji);
                  },
                ),
              const Spacer(),
              if (!compact) ...[
                Icon(Icons.done_all_rounded,
                    size: 14, color: AppTheme.muted(context)),
                const SizedBox(width: HubSpacing.xxs),
                Text(
                  '${msg.readByPersonIds.length} đã xem',
                  style: TextStyle(
                      fontSize: HubFontSize.caption,
                      color: AppTheme.muted(context)),
                ),
              ],
            ],
          ),
          if (showThreadSummary) ...[
            HubGap.xs,
            _ThreadSummary(
              replies: replies,
              unread: unreadReplies,
              accent: accent,
              onTap: () => openThread(context, msg.id),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showActions(BuildContext context, FamilyHubState state) async {
    final msg = message;
    final act = await showHubActionSheet<String>(
      context: context,
      title: msg.senderName,
      actions: [
        if (!inThread)
          const HubSheetAction('reply', 'Trả lời', Icons.reply_rounded),
        if (!msg.isThreadReply)
          HubSheetAction('pin', msg.isPinned ? 'Bỏ ghim tin' : 'Ghim tin',
              Icons.push_pin_outlined),
        if (!msg.convertedToTask)
          const HubSheetAction(
              'task', 'Tạo việc nhà từ tin này', Icons.task_alt_rounded),
        const HubSheetAction(
            'share', 'Chuyển tiếp sang Zalo / SMS', Icons.share_rounded),
        if (state.canDeleteMessage(msg))
          HubSheetAction('delete',
              !msg.isThreadReply && state.threadReplies(msg.id).isNotEmpty
                  ? 'Xoá tin nhắn và ${state.threadReplies(msg.id).length} trả lời'
                  : 'Xoá tin nhắn',
              Icons.delete_outline_rounded,
              danger: true),
      ],
    );
    if (act == null || !context.mounted) return;
    switch (act) {
      case 'reply':
        await openThread(context, msg.threadRootId ?? msg.id);
      case 'pin':
        state.togglePinFamilyMessage(msg.id);
      case 'task':
        if (state.convertMessageToTask(msg.id)) {
          showHubSnackBar(context, 'Đã thêm vào Việc.',
              icon: Icons.task_alt_rounded);
        }
      case 'share':
        await NativeActionsService.shareTextContent(
          subject: '${state.conversationTitle(msg.conversationKey)} — ${msg.senderName}',
          text: '${msg.senderName}: ${msg.content}',
        );
      case 'delete':
        deleteWithUndo(
          context,
          state: state,
          message: 'Đã xoá tin nhắn.',
          delete: () => state.deleteFamilyMessage(msg.id),
        );
    }
  }
}

class _ReactionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final List<String> voters;
  final bool active;
  final Color accent;
  final VoidCallback onTap;

  const _ReactionButton({
    required this.icon,
    required this.label,
    required this.voters,
    required this.active,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: HubSpacing.xs),
      child: InkWell(
        borderRadius: HubRadius.pillAll,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
              horizontal: HubSpacing.xs, vertical: HubSpacing.xxs),
          decoration: BoxDecoration(
            color: active
                ? AppTheme.tintSurface(context, accent)
                : AppTheme.subtleBg(context),
            borderRadius: HubRadius.pillAll,
          ),
          child: Semantics(
            label: voters.isEmpty ? label : '$label, ${voters.length} người',
            selected: active,
            excludeSemantics: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon,
                    size: 16,
                    color: active
                        ? AppTheme.accentText(context, accent)
                        : AppTheme.muted(context)),
                if (voters.isNotEmpty) ...[
                  const SizedBox(width: HubSpacing.xxs),
                  Text(
                    '${voters.length}',
                    style: const TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "2 trả lời · 08:30" with the repliers' initials; "Trả lời" when empty.
class _ThreadSummary extends StatelessWidget {
  final List<FamilyMessage> replies;
  final int unread;
  final Color accent;
  final VoidCallback onTap;

  const _ThreadSummary({
    required this.replies,
    required this.unread,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.accentText(context, accent);
    if (replies.isEmpty) {
      return InkWell(
        borderRadius: HubRadius.xsAll,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.reply_rounded, size: 16, color: color),
              HubGap.xxs,
              Text(
                'Trả lời',
                style: HubText.label(context).copyWith(color: color),
              ),
            ],
          ),
        ),
      );
    }
    final senders = <String>[];
    for (final r in replies.reversed) {
      if (!senders.contains(r.senderName)) senders.add(r.senderName);
      if (senders.length == 3) break;
    }
    return InkWell(
      borderRadius: HubRadius.xsAll,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: HubSpacing.xs, vertical: HubSpacing.xs),
        decoration: BoxDecoration(
          color: AppTheme.subtleBg(context),
          borderRadius: HubRadius.xsAll,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 18.0 + 14.0 * (senders.length - 1),
              height: 22,
              child: Stack(
                children: [
                  for (var i = 0; i < senders.length; i++)
                    Positioned(
                      left: 14.0 * i,
                      child: PersonMonogramAvatar(
                        name: senders[i],
                        size: 22,
                        startColor: accent,
                        endColor: accent.withValues(alpha: 0.72),
                        ringColor: AppTheme.cardColor(context),
                      ),
                    ),
                ],
              ),
            ),
            HubGap.xs,
            Text(
              '${replies.length} trả lời',
              style: HubText.label(context).copyWith(color: color),
            ),
            HubGap.xs,
            Expanded(
              child: Text(
                unread > 0 ? '$unread mới' : _shortTime(replies.last),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: HubText.caption(context).copyWith(
                  color: unread > 0 ? AppTheme.loveRose : null,
                  fontWeight: unread > 0 ? FontWeight.w700 : null,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                size: 18, color: AppTheme.muted(context)),
          ],
        ),
      ),
    );
  }
}

class MessageComposer extends StatefulWidget {
  final String hint;
  final Color accent;
  final bool allowPin;

  /// Returns the sent message, or null when nothing was sent.
  final FamilyMessage? Function(String text, bool pin) onSend;

  /// Shows a "Mời dự" button that starts an invitation.
  final VoidCallback? onInvite;

  const MessageComposer({
    super.key,
    required this.hint,
    required this.accent,
    required this.onSend,
    this.allowPin = false,
    this.onInvite,
  });

  @override
  State<MessageComposer> createState() => _MessageComposerState();
}

class _MessageComposerState extends State<MessageComposer> {
  final _ctrl = TextEditingController();
  bool _pin = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _send() {
    final sent = widget.onSend(_ctrl.text, _pin);
    if (sent == null) return;
    HubHaptics.light();
    _ctrl.clear();
    setState(() => _pin = false);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
            HubSpacing.md, HubSpacing.xs, HubSpacing.md, HubSpacing.sm),
        decoration: BoxDecoration(
          color: AppTheme.cardColor(context),
          border: Border(top: BorderSide(color: AppTheme.divider(context))),
        ),
        child: Row(
          children: [
            if (widget.onInvite != null)
              IconButton(
                tooltip: 'Mời dự sự kiện',
                icon: Icon(Icons.event_available_rounded, color: widget.accent),
                onPressed: widget.onInvite,
              ),
            if (widget.allowPin)
              IconButton(
                tooltip: 'Ghim tin',
                icon: Icon(
                  _pin ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                  color: _pin ? widget.accent : AppTheme.muted(context),
                ),
                onPressed: () => setState(() => _pin = !_pin),
              ),
            Expanded(
              child: TextField(
                controller: _ctrl,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: widget.hint,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: HubSpacing.md, vertical: HubSpacing.sm),
                ),
              ),
            ),
            HubGap.xs,
            IconButton.filled(
              tooltip: 'Gửi',
              icon: const Icon(Icons.send_rounded, size: 20),
              onPressed: _send,
            ),
          ],
        ),
      ),
    );
  }
}


/// Search the messages of a conversation; a result opens its thread.
void _showSearch(BuildContext context, FamilyHubState state, String key) {
  var query = '';
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.cardColor(context),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final results = state.searchConversation(key, query);
        return Padding(
          padding: EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.sm, HubSpacing.md,
              HubSpacing.md + MediaQuery.viewInsetsOf(ctx).bottom),
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.7,
            child: Column(
              children: [
                const HubSheetHandle(),
                const SizedBox(height: HubSpacing.sm),
                TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    labelText: 'Tìm chữ trong tin nhắn',
                  ),
                  onChanged: (v) => setSheet(() => query = v),
                ),
                const SizedBox(height: HubSpacing.sm),
                Expanded(
                  child: query.trim().isEmpty
                      ? const SizedBox.shrink()
                      : (results.isEmpty
                          ? Text('Không thấy tin nào có chữ này.', style: HubText.bodySmall(ctx))
                          : ListView(
                              children: [
                                HubListGroup(children: [
                                  for (final m in results.take(50))
                                    HubListRow(
                                      icon: m.isPinned ? Icons.push_pin_rounded : Icons.chat_bubble_outline_rounded,
                                      iconColor: AppTheme.primaryEmerald,
                                      title: m.content,
                                      titleMaxLines: 2,
                                      subtitle: '${m.senderName} · ${FamilyHubState.messageTimeLabel(m)}',
                                      onTap: () {
                                        Navigator.pop(ctx);
                                        Navigator.of(context).push(HubPageRoute<void>(
                                          builder: (_) => ThreadScreen(rootId: m.threadRootId ?? m.id),
                                        ));
                                      },
                                    ),
                                ]),
                              ],
                            )),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
