import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/widgets/hub_components.dart';
import '../../members/presentation/member_profile_screen.dart';
import '../../events/presentation/invitation_screens.dart';

const double _kMaxChatWidth = 780.0;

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
  if (!context.hubUsesSplitView) {
    return Navigator.of(context).push(
      HubPageRoute<void>(builder: (_) => ThreadScreen(rootId: rootId)),
    );
  }
  return showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: HubBreakpoints.maxFormWidth,
    dialogMaxHeight: math.min(MediaQuery.sizeOf(context).height * 0.85, 720.0),
    builder: (ctx) => ThreadBody(
      rootId: rootId,
      embedded: true,
      onClose: () => Navigator.of(ctx).pop(),
    ),
  );
}

/// Picks a person, then opens the direct conversation with them.
Future<void> showNewDirectMessagePicker(
  BuildContext context, {
  ValueChanged<String>? onSelected,
}) async {
  final state = FamilyHubScope.of(context);
  final people = state.directMessageCandidates();
  final picked = await showHubAdaptiveSheet<String>(
    context: context,
    dialogMaxWidth: 480,
    builder: (sheetCtx) {
      final isDialog = sheetCtx.hubUsesDialogOverlay;
      final content = people.isEmpty
          ? HubEmptyState(
              icon: Icons.group_outlined,
              title: sheetCtx.l10n.msgNoMembers,
              subtitle: sheetCtx.l10n.msgNoMembersHint,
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
            );
      return SafeArea(
        top: !isDialog,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: isDialog
                ? double.infinity
                : MediaQuery.sizeOf(sheetCtx).height * 0.9,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isDialog) ...[
                HubGap.sm,
                const HubSheetHandle(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    HubSpacing.md,
                    HubSpacing.md,
                    HubSpacing.md,
                    HubSpacing.xs,
                  ),
                  child: Text(sheetCtx.l10n.msgDirectTo, style: HubText.heading(sheetCtx)),
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    HubSpacing.lg,
                    HubSpacing.md,
                    HubSpacing.xs,
                    HubSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          sheetCtx.l10n.msgDirectTo,
                          style: HubText.heading(sheetCtx),
                        ),
                      ),
                      const CloseButton(),
                    ],
                  ),
                ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    isDialog ? HubSpacing.lg : HubSpacing.md,
                    0,
                    isDialog ? HubSpacing.lg : HubSpacing.md,
                    HubSpacing.md,
                  ),
                  child: content,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
  if (picked == null || !context.mounted) return;
  if (onSelected != null) {
    onSelected(picked);
  } else {
    await openDirectConversation(context, picked);
  }
}

// ===========================================================================
// LIST
// ===========================================================================

/// The "Tin nhắn" tab: family channels first, then direct conversations.
class ConversationListView extends StatefulWidget {
  final String? initialConversationKey;

  const ConversationListView({super.key, this.initialConversationKey});

  @override
  State<ConversationListView> createState() => _ConversationListViewState();
}

class _ConversationListViewState extends State<ConversationListView> {
  String? _selectedKey;
  String? _activeThreadRootId;

  @override
  void initState() {
    super.initState();
    _selectedKey = widget.initialConversationKey;
  }

  @override
  void didUpdateWidget(covariant ConversationListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialConversationKey != null &&
        widget.initialConversationKey != oldWidget.initialConversationKey) {
      _selectedKey = widget.initialConversationKey;
      _activeThreadRootId = null;
    }
  }

  Widget _buildSplitDetail(BuildContext context, String? effectiveKey) {
    if (effectiveKey == null) {
      return HubEmptyState(
        icon: Icons.chat_bubble_outline_rounded,
        title: context.l10n.msgNoConversation,
        subtitle: context.l10n.msgNoConversationHint,
      );
    }

    void openThreadInSplit(String rootId) {
      if (MediaQuery.sizeOf(context).width >= HubBreakpoints.large) {
        setState(() => _activeThreadRootId = rootId);
      } else {
        showHubAdaptiveSheet<void>(
          context: context,
          dialogMaxWidth: HubBreakpoints.maxFormWidth,
          dialogMaxHeight:
              math.min(MediaQuery.sizeOf(context).height * 0.85, 720.0),
          builder: (dCtx) => ThreadBody(
            rootId: rootId,
            embedded: true,
            onClose: () => Navigator.of(dCtx).pop(),
          ),
        );
      }
    }

    final isLarge = MediaQuery.sizeOf(context).width >= HubBreakpoints.large;
    if (isLarge && _activeThreadRootId != null) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ConversationBody(
              conversationKey: effectiveKey,
              embedded: true,
              onOpenThread: openThreadInSplit,
            ),
          ),
          const VerticalDivider(width: 1, thickness: 1),
          SizedBox(
            width: 380,
            child: ThreadBody(
              rootId: _activeThreadRootId!,
              embedded: true,
              onClose: () => setState(() => _activeThreadRootId = null),
            ),
          ),
        ],
      );
    }

    if (!isLarge && _activeThreadRootId != null) {
      return ThreadBody(
        rootId: _activeThreadRootId!,
        embedded: true,
        onClose: () => setState(() => _activeThreadRootId = null),
      );
    }

    return ConversationBody(
      conversationKey: effectiveKey,
      embedded: true,
      onOpenThread: openThreadInSplit,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final conversations = state.messageConversations();
    final channels = conversations.where((c) => !c.isDirect).toList();
    final directs = conversations.where((c) => c.isDirect).toList();
    final hasSelected = _selectedKey != null &&
        (conversations.any((c) => c.key == _selectedKey) ||
            _selectedKey!.startsWith('dm:'));
    final effectiveKey = hasSelected
        ? _selectedKey
        : (conversations.isNotEmpty ? conversations.first.key : null);

    return HubListDetail(
      expandedListWidth: 320,
      largeListWidth: 360,
      onCloseDetail: _activeThreadRootId != null
          ? () => setState(() => _activeThreadRootId = null)
          : null,
      listBuilder: (innerCtx, isSplit) => ListView(
        physics: AppTheme.scrollPhysics,
        padding: isSplit
            ? const EdgeInsets.fromLTRB(
                HubSpacing.md,
                HubSpacing.xs,
                HubSpacing.md,
                HubSpacing.xl,
              )
            : hubPagePadding(innerCtx, top: 0, bottom: HubSpacing.xl),
        children: [
          HubListGroup(
            children: [
              for (final c in channels)
                _ConversationRow(
                  conversation: c,
                  selected: isSplit && c.key == effectiveKey,
                  onTap: isSplit
                      ? () => setState(() {
                            _selectedKey = c.key;
                            _activeThreadRootId = null;
                          })
                      : null,
                ),
            ],
          ),
          HubGap.lg,
          Row(
            children: [
              Expanded(
                child: Text(innerCtx.l10n.msgDirect, style: HubText.heading(innerCtx)),
              ),
              HubButton(
                label: innerCtx.l10n.msgNew,
                icon: Icons.edit_outlined,
                kind: HubButtonKind.text,
                onPressed: isSplit
                    ? () => showNewDirectMessagePicker(
                          context,
                          onSelected: (pid) => setState(() {
                            _selectedKey = state.directKeyWith(pid);
                            _activeThreadRootId = null;
                          }),
                        )
                    : () => showNewDirectMessagePicker(context),
              ),
            ],
          ),
          HubGap.xs,
          if (directs.isEmpty)
            SoftSurfaceCard(
              padding: const EdgeInsets.all(HubSpacing.md),
              child: Text(
                innerCtx.l10n.msgNoDirect,
                style: HubText.bodySmall(innerCtx)
                    .copyWith(color: AppTheme.muted(innerCtx)),
              ),
            )
          else
            HubListGroup(
              children: [
                for (final c in directs)
                  _ConversationRow(
                    conversation: c,
                    selected: isSplit && c.key == effectiveKey,
                    onTap: isSplit
                        ? () => setState(() {
                              _selectedKey = c.key;
                              _activeThreadRootId = null;
                            })
                        : null,
                  ),
              ],
            ),
        ],
      ),
      detailPane: _buildSplitDetail(context, effectiveKey),
    );
  }
}

class _ConversationRow extends StatelessWidget {
  final MessageConversation conversation;
  final bool selected;
  final VoidCallback? onTap;

  const _ConversationRow({
    required this.conversation,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    final last = c.lastMessage;
    final accent = conversationAccent(c.channel);
    final preview = last == null
        ? context.l10n.msgNoMessages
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
      highlight: selected ? HubColors.accent(context, accent) : null,
      trailing: Padding(
        padding: const EdgeInsets.only(right: HubSpacing.sm, top: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (last != null)
              Text(_shortTime(context, last), style: HubText.caption(context)),
            if (c.unreadCount > 0) ...[
              HubGap.xxs,
              _CountBadge(count: c.unreadCount),
            ],
          ],
        ),
      ),
      onTap: onTap ?? () => openConversation(context, c.key),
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

/// Short time for the conversation list: "09:15" today, localized yesterday,
/// "03/12" this year, "03/12/2025" before.
String _shortTime(BuildContext context, FamilyMessage m) {
  final at = DateTime.tryParse(m.createdAtIso);
  if (at == null) {
    final label = FamilyHubState.messageTimeLabel(m);
    final comma = label.indexOf(',');
    return comma == -1 ? label : label.substring(0, comma);
  }
  final t = hubNow();
  final days = daysBetween(at, t);
  if (days == 0) return formatHhMm(at.hour, at.minute);
  if (days == 1) {
    return context.l10n.notifTimeYesterday('').replaceAll(',', '').trim();
  }
  if (at.year == t.year) return formatDdMm(at);
  return formatDdMmYyyy(at);
}

// ===========================================================================
// CONVERSATION
// ===========================================================================

void _dialPeer(BuildContext context, SpaceMember peerMember) {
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
}

class ConversationScreen extends StatelessWidget {
  final String conversationKey;
  const ConversationScreen({super.key, required this.conversationKey});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final peer = state.peerOfConversation(conversationKey);
    final peerMember = peer == null ? null : state.spaceMemberForPerson(peer);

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
                  state.conversationTitle(conversationKey),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: HubText.title(context)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
                if (peer != null)
                  Text(
                    state.relativeRelationFor(
                      peer,
                      fallback: peerMember?.relation ?? context.l10n.roleMember,
                    ),
                    style: HubText.caption(context),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: context.l10n.msgSearch,
            icon: const Icon(Icons.search_rounded),
            onPressed: () => _showSearch(context, state, conversationKey),
          ),
          if (peerMember != null && peerMember.phone.isNotEmpty)
            IconButton(
              tooltip: context.l10n.commonCallPerson(peerMember.name),
              icon: const Icon(Icons.call_rounded),
              onPressed: () => _dialPeer(context, peerMember),
            ),
          if (peer != null)
            IconButton(
              tooltip: context.l10n.commonViewProfile,
              icon: const Icon(Icons.person_outline_rounded),
              onPressed: () => openMemberProfile(context, peer),
            ),
        ],
      ),
      body: ConversationBody(conversationKey: conversationKey),
    );
  }
}

class ConversationBody extends StatefulWidget {
  final String conversationKey;
  final bool embedded;
  final ValueChanged<String>? onOpenThread;

  const ConversationBody({
    super.key,
    required this.conversationKey,
    this.embedded = false,
    this.onOpenThread,
  });

  @override
  State<ConversationBody> createState() => _ConversationBodyState();
}

class _ConversationBodyState extends State<ConversationBody> {
  bool _markingRead = false;

  /// Newest messages shown; older ones come in pages from the top.
  int _shown = kHubPageSize;

  @override
  void didUpdateWidget(covariant ConversationBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationKey != widget.conversationKey) {
      _markingRead = false;
      _shown = kHubPageSize;
    }
  }

  void _markRead(FamilyHubState state) {
    final key = widget.conversationKey;
    if (_markingRead || state.unreadInConversation(key) == 0) return;
    _markingRead = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _markingRead = false;
      if (mounted && widget.conversationKey == key) {
        state.markConversationRead(key);
      }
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
    final title = state.conversationTitle(key);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        final isCapped = availableWidth > _kMaxChatWidth;
        final hPad = math.max(
          HubSpacing.md,
          (availableWidth - _kMaxChatWidth) / 2,
        );

        final inviteSpace = channel == MessageChannelType.clanBroadcast
            ? AppSpace.clan
            : AppSpace.family;
        final composer = canStart
            ? MessageComposer(
                hint: switch (channel) {
                  MessageChannelType.familyChat => context.l10n.msgHintFamily,
                  MessageChannelType.clanBroadcast => context.l10n.msgHintClan,
                  MessageChannelType.seniorMailbox => context.l10n.msgHintSenior,
                  MessageChannelType.direct => context.l10n.msgHintDirect(title),
                },
                accent: accent,
                allowPin: channel == MessageChannelType.clanBroadcast,
                showTopBorder: !isCapped,
                onInvite: state.canInviteIn(inviteSpace)
                    ? () => startInvitation(context, space: inviteSpace)
                    : null,
                onSend: (text, pin) => state.sendToConversation(
                  key,
                  content: text,
                  pinImmediately: pin,
                ),
              )
            : null;

        return Column(
          children: [
            if (widget.embedded)
              Container(
                padding: const EdgeInsets.fromLTRB(
                  HubSpacing.md,
                  HubSpacing.xs,
                  HubSpacing.xs,
                  HubSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.cardColor(context),
                  border: Border(
                    bottom: BorderSide(color: AppTheme.divider(context)),
                  ),
                ),
                child: Row(
                  children: [
                    if (peer != null)
                      PersonMonogramAvatar(
                        name: title,
                        size: 36,
                        startColor: accent,
                        endColor: accent.withValues(alpha: 0.72),
                      )
                    else
                      SoftIconBadge(
                        icon: _channelIcon(channel),
                        color: accent,
                        size: 36,
                      ),
                    HubGap.sm,
                    Expanded(
                      child: InkWell(
                        borderRadius: HubRadius.xsAll,
                        onTap: peer == null
                            ? null
                            : () => openMemberProfile(context, peer),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: HubText.title(context)
                                    .copyWith(fontWeight: FontWeight.w700),
                              ),
                              if (peer != null)
                                Text(
                                  state.relativeRelationFor(
                                    peer,
                                    fallback:
                                        peerMember?.relation ?? context.l10n.roleMember,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: HubText.caption(context),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: context.l10n.msgSearch,
                      icon: const Icon(Icons.search_rounded),
                      onPressed: () => _showSearch(
                        context,
                        state,
                        key,
                        onOpenThread: widget.onOpenThread,
                      ),
                    ),
                    if (peerMember != null && peerMember.phone.isNotEmpty)
                      IconButton(
                        tooltip: context.l10n.commonCallPerson(peerMember.name),
                        icon: const Icon(Icons.call_rounded),
                        onPressed: () => _dialPeer(context, peerMember),
                      ),
                    if (peer != null)
                      IconButton(
                        tooltip: context.l10n.commonViewProfile,
                        icon: const Icon(Icons.person_outline_rounded),
                        onPressed: () => openMemberProfile(context, peer),
                      ),
                  ],
                ),
              ),
            if (pinned.isNotEmpty)
              _PinnedBar(
                messages: pinned,
                accent: accent,
                maxContentWidth: isCapped ? _kMaxChatWidth : null,
                onOpenThread: widget.onOpenThread,
              ),
            Expanded(
              child: roots.isEmpty
                  ? HubEmptyState(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: context.l10n.msgNoMessages,
                      subtitle: peer != null
                          ? context.l10n.msgSayHello(title)
                          : context.l10n.msgSendFirst,
                    )
                  : ListView.separated(
                      reverse: true,
                      physics: AppTheme.scrollPhysics,
                      padding: EdgeInsets.fromLTRB(
                        hPad,
                        HubSpacing.sm,
                        hPad,
                        HubSpacing.md,
                      ),
                      itemCount:
                          roots.length > _shown ? _shown + 1 : roots.length,
                      separatorBuilder: (_, __) => HubGap.sm,
                      itemBuilder: (ctx, i) {
                        // Reversed list: the last item sits on top.
                        if (i == _shown) {
                          return Center(
                            child: TextButton.icon(
                              icon: const Icon(
                                Icons.expand_less_rounded,
                                size: 18,
                              ),
                              label: Text(
                                context.l10n.msgOlder(roots.length - _shown),
                              ),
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
                          onOpenThread: widget.onOpenThread,
                        );
                      },
                    ),
            ),
            if (composer != null)
              if (!isCapped)
                composer
              else
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppTheme.cardColor(context),
                    border: Border(
                      top: BorderSide(color: AppTheme.divider(context)),
                    ),
                  ),
                  child: HubContentFrame(
                    maxWidth: _kMaxChatWidth,
                    child: composer,
                  ),
                )
            else
              _ReadOnlyNote(
                text: context.l10n.msgClanPostAdminOnly,
                maxContentWidth: isCapped ? _kMaxChatWidth : null,
              ),
          ],
        );
      },
    );
  }
}

class _PinnedBar extends StatelessWidget {
  final List<FamilyMessage> messages;
  final Color accent;
  final double? maxContentWidth;
  final ValueChanged<String>? onOpenThread;

  const _PinnedBar({
    required this.messages,
    required this.accent,
    this.maxContentWidth,
    this.onOpenThread,
  });

  @override
  Widget build(BuildContext context) {
    final first = messages.first;
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: HubSpacing.md,
        vertical: HubSpacing.sm,
      ),
      child: Row(
        children: [
          Icon(
            Icons.push_pin_rounded,
            size: 16,
            color: AppTheme.accentText(context, accent),
          ),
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
    );
    return Material(
      color: AppTheme.tintSurface(context, accent),
      child: InkWell(
        onTap: () => onOpenThread != null
            ? onOpenThread!(first.id)
            : openThread(context, first.id),
        child: maxContentWidth != null
            ? HubContentFrame(maxWidth: maxContentWidth!, child: content)
            : content,
      ),
    );
  }
}

class _ReadOnlyNote extends StatelessWidget {
  final String text;
  final double? maxContentWidth;

  const _ReadOnlyNote({required this.text, this.maxContentWidth});

  @override
  Widget build(BuildContext context) {
    final inner = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: HubSpacing.md,
        vertical: HubSpacing.sm,
      ),
      child: Text(
        text,
        style: HubText.caption(context),
      ),
    );
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppTheme.cardColor(context),
          border: Border(top: BorderSide(color: AppTheme.divider(context))),
        ),
        child: maxContentWidth != null
            ? HubContentFrame(maxWidth: maxContentWidth!, child: inner)
            : inner,
      ),
    );
  }
}

// ===========================================================================
// THREAD
// ===========================================================================

class ThreadScreen extends StatelessWidget {
  final String rootId;
  const ThreadScreen({super.key, required this.rootId});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final root = state.messageById(rootId);
    if (root == null) {
      return Scaffold(
        appBar: AppBar(),
        body: ThreadBody(rootId: rootId),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.msgThread,
              style: HubText.title(context).copyWith(fontWeight: FontWeight.w700),
            ),
            Text(
              state.conversationTitle(root.conversationKey),
              style: HubText.caption(context),
            ),
          ],
        ),
      ),
      body: ThreadBody(rootId: rootId),
    );
  }
}

class ThreadBody extends StatefulWidget {
  final String rootId;
  final bool embedded;
  final VoidCallback? onClose;

  const ThreadBody({
    super.key,
    required this.rootId,
    this.embedded = false,
    this.onClose,
  });

  @override
  State<ThreadBody> createState() => _ThreadBodyState();
}

class _ThreadBodyState extends State<ThreadBody> {
  bool _markingRead = false;

  @override
  void didUpdateWidget(covariant ThreadBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rootId != oldWidget.rootId) {
      _markingRead = false;
    }
  }

  Widget _buildEmbeddedHeader(BuildContext context, String? subtitle) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        HubSpacing.md,
        HubSpacing.xs,
        HubSpacing.xs,
        HubSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        border: Border(bottom: BorderSide(color: AppTheme.divider(context))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.msgThread,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: HubText.title(context)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
                if (subtitle != null)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: HubText.caption(context),
                  ),
              ],
            ),
          ),
          if (widget.onClose != null)
            IconButton(
              tooltip: context.l10n.commonClose,
              icon: const Icon(Icons.close_rounded),
              onPressed: widget.onClose,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final root = state.messageById(widget.rootId);
    if (root == null || !state.canViewMessage(root)) {
      final empty = HubEmptyState(
        icon: Icons.chat_bubble_outline_rounded,
        title: context.l10n.msgDeleted,
        subtitle: context.l10n.msgDeletedHint,
      );
      if (!widget.embedded) return empty;
      return Column(
        children: [
          _buildEmbeddedHeader(context, null),
          Expanded(child: empty),
        ],
      );
    }

    final id = widget.rootId;
    if (!_markingRead && state.unreadInThread(id) > 0) {
      _markingRead = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _markingRead = false;
        if (mounted && widget.rootId == id) state.markThreadRead(id);
      });
    }
    final accent = conversationAccent(root.channel);
    final replies = state.threadReplies(root.id);
    final conversationTitle = state.conversationTitle(root.conversationKey);
    final canReply = state.canReplyToMessage(root);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        final isCapped = availableWidth > _kMaxChatWidth;
        final hPad = math.max(
          HubSpacing.md,
          (availableWidth - _kMaxChatWidth) / 2,
        );

        final composer = canReply
            ? MessageComposer(
                hint: context.l10n.msgReplyTo(root.senderName.split(' ').last),
                accent: accent,
                showTopBorder: !isCapped,
                onSend: (text, _) => state.sendToConversation(
                  root.conversationKey,
                  content: text,
                  threadRootId: root.id,
                ),
              )
            : null;

        return Column(
          children: [
            if (widget.embedded)
              _buildEmbeddedHeader(context, conversationTitle),
            Expanded(
              child: ListView(
                physics: AppTheme.scrollPhysics,
                padding: EdgeInsets.fromLTRB(
                  hPad,
                  HubSpacing.sm,
                  hPad,
                  HubSpacing.md,
                ),
                children: [
                  MessageCard(message: root, accent: accent, inThread: true),
                  HubGap.md,
                  Row(
                    children: [
                      Text(
                        replies.isEmpty
                            ? context.l10n.msgNoReplies
                            : context.l10n.msgReplyCount(replies.length),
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
            if (composer != null) ...[
              if (!isCapped)
                composer
              else
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppTheme.cardColor(context),
                    border: Border(
                      top: BorderSide(color: AppTheme.divider(context)),
                    ),
                  ),
                  child: HubContentFrame(
                    maxWidth: _kMaxChatWidth,
                    child: composer,
                  ),
                ),
            ],
          ],
        );
      },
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

  final ValueChanged<String>? onOpenThread;

  const MessageCard({
    super.key,
    required this.message,
    required this.accent,
    this.showThreadSummary = false,
    this.inThread = false,
    this.compact = false,
    this.onOpenThread,
  });

  void _openMessageThread(BuildContext context, String rootId) {
    if (onOpenThread != null) {
      onOpenThread!(rootId);
    } else {
      openThread(context, rootId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final msg = message;
    final actor = state.actorPersonIdFor(msg.channel.space);
    final isMine = msg.senderPersonId == actor;
    final hasExpenseHint =
        msg.detectedExpenseAmount != null && msg.detectedExpenseAmount! > 0;
    final showExpenseAction = hasExpenseHint &&
        (msg.convertedToExpense || state.canEditFinance(msg.channel.space));
    final canReact = state.canReactToMessage(msg);
    final replies =
        showThreadSummary ? state.threadReplies(msg.id) : const <FamilyMessage>[];
    final unreadReplies = showThreadSummary ? state.unreadInThread(msg.id) : 0;

    return SoftSurfaceCard(
      padding: EdgeInsets.all(compact ? HubSpacing.sm : HubSpacing.md),
      border: msg.isPinned && !msg.isThreadReply
          ? Border.all(color: accent.withValues(alpha: 0.55), width: 1.5)
          : null,
      onTap: showThreadSummary
          ? () => _openMessageThread(context, msg.id)
          : null,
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
                            isMine ? context.l10n.commonYou : msg.senderName,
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
                tooltip: context.l10n.commonMoreOptions,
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
          if (showExpenseAction ||
              state.invitationById(msg.linkedEventId) != null ||
              msg.convertedToTask) ...[
            HubGap.xs,
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (showExpenseAction)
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
                          ? context.l10n.msgExpenseLogged
                          : context.l10n.msgLogExpense(
                              (msg.detectedExpenseAmount! / 1000).round()),
                      style: const TextStyle(
                        fontSize: HubFontSize.caption,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: (msg.convertedToExpense ||
                            !state.canEditFinance(msg.channel.space))
                        ? null
                        : () {
                            if (state.convertMessageToExpense(msg.id)) {
                              HubHaptics.medium();
                              showHubSnackBar(
                                context,
                                context.l10n.msgExpenseLoggedNamed(msg.detectedExpenseTitle ?? ''),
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
                            ? context.l10n.msgAnswerInvitation
                            : context.l10n.commonInvitationLine(
                                invitationStatusLine(state, inv, context.l10n)),
                        style: const TextStyle(
                            fontSize: HubFontSize.caption,
                            fontWeight: FontWeight.w700),
                      ),
                      onPressed: () => openInvitation(context, inv.id),
                    );
                  }),
                if (msg.convertedToTask)
                  StatusPill(
                    label: context.l10n.msgTaskCreated,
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
              for (final (emoji, icon, label) in [
                ('❤️', Icons.favorite_rounded, context.l10n.msgReactLove),
                ('👍', Icons.thumb_up_rounded, context.l10n.msgReactLike),
                ('🙏', Icons.volunteer_activism_rounded, context.l10n.msgReactThanks),
              ])
                _ReactionButton(
                  icon: icon,
                  label: label,
                  voters: msg.reactions[emoji] ?? const [],
                  active: (msg.reactions[emoji] ?? const []).contains(actor),
                  accent: accent,
                  onTap: canReact
                      ? () {
                          HubHaptics.selection();
                          state.toggleReactionOnMessage(msg.id, emoji);
                        }
                      : null,
                ),
              const Spacer(),
              if (!compact) ...[
                Icon(Icons.done_all_rounded,
                    size: 14, color: AppTheme.muted(context)),
                const SizedBox(width: HubSpacing.xxs),
                Text(
                  context.l10n.msgSeenCount(msg.readByPersonIds.length),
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
              onTap: () => _openMessageThread(context, msg.id),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showActions(BuildContext context, FamilyHubState state) async {
    final msg = message;
    final replyTargetId =
        (msg.threadRootId != null && state.messageById(msg.threadRootId!) != null)
            ? msg.threadRootId!
            : msg.id;
    final replyRoot = state.messageById(replyTargetId) ?? msg;
    final act = await showHubActionSheet<String>(
      context: context,
      title: msg.senderName,
      actions: [
        if (!inThread && state.canReplyToMessage(replyRoot))
          HubSheetAction('reply', context.l10n.msgReply, Icons.reply_rounded),
        if (state.canPinMessage(msg))
          HubSheetAction('pin',
              msg.isPinned ? context.l10n.msgUnpin : context.l10n.msgPin,
              Icons.push_pin_outlined),
        if (!msg.convertedToTask &&
            !state.isSeniorAccount &&
            state.canAddTaskIn(msg.channel.space))
          HubSheetAction(
              'task', context.l10n.msgMakeTask, Icons.task_alt_rounded),
        HubSheetAction(
            'share', context.l10n.msgShare, Icons.share_rounded),
        if (state.canDeleteMessage(msg))
          HubSheetAction('delete',
              !msg.isThreadReply && state.threadReplies(msg.id).isNotEmpty
                  ? context.l10n.msgDeleteWithReplies(state.threadReplies(msg.id).length)
                  : context.l10n.msgDelete,
              Icons.delete_outline_rounded,
              danger: true),
      ],
    );
    if (act == null || !context.mounted) return;
    switch (act) {
      case 'reply':
        _openMessageThread(context, replyTargetId);
      case 'pin':
        state.togglePinFamilyMessage(msg.id);
      case 'task':
        if (state.convertMessageToTask(msg.id)) {
          showHubSnackBar(context, context.l10n.msgAddedToTasks,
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
          message: context.l10n.msgDeletedSnack,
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
  final VoidCallback? onTap;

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
            label: voters.isEmpty
                ? label
                : context.l10n.msgReactionVoters(label, voters.length),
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
                context.l10n.msgReply,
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
              context.l10n.msgReplyCount(replies.length),
              style: HubText.label(context).copyWith(color: color),
            ),
            HubGap.xs,
            Expanded(
              child: Text(
                unread > 0
                    ? context.l10n.msgNewCount(unread)
                    : _shortTime(context, replies.last),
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
  final bool showTopBorder;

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
    this.showTopBorder = true,
    this.onInvite,
  });

  @override
  State<MessageComposer> createState() => _MessageComposerState();
}

class _MessageComposerState extends State<MessageComposer> {
  final _ctrl = TextEditingController();
  final _focusNode = FocusNode();
  bool _pin = false;

  @override
  void initState() {
    super.initState();
    _focusNode.onKeyEvent = _handleKeyEvent;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if ((event is! KeyDownEvent && event is! KeyRepeatEvent) ||
        (event.logicalKey != LogicalKeyboardKey.enter &&
            event.logicalKey != LogicalKeyboardKey.numpadEnter)) {
      return KeyEventResult.ignored;
    }
    final sendOnEnter = kIsWeb ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        (mounted && MediaQuery.sizeOf(context).width >= HubBreakpoints.expanded);
    if (!sendOnEnter) {
      return KeyEventResult.ignored;
    }
    final hardware = HardwareKeyboard.instance;
    if (hardware.isShiftPressed ||
        hardware.isControlPressed ||
        hardware.isAltPressed ||
        hardware.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final composing = _ctrl.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyRepeatEvent) {
      return KeyEventResult.handled;
    }
    _send();
    return KeyEventResult.handled;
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
          HubSpacing.md,
          HubSpacing.xs,
          HubSpacing.md,
          HubSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: AppTheme.cardColor(context),
          border: widget.showTopBorder
              ? Border(top: BorderSide(color: AppTheme.divider(context)))
              : null,
        ),
        child: Row(
          children: [
            if (widget.onInvite != null)
              IconButton(
                tooltip: context.l10n.msgInviteToEvent,
                icon: Icon(Icons.event_available_rounded, color: widget.accent),
                onPressed: widget.onInvite,
              ),
            if (widget.allowPin)
              IconButton(
                tooltip: context.l10n.msgPin,
                icon: Icon(
                  _pin ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                  color: _pin ? widget.accent : AppTheme.muted(context),
                ),
                onPressed: () => setState(() => _pin = !_pin),
              ),
            Expanded(
              child: TextField(
                controller: _ctrl,
                focusNode: _focusNode,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: widget.hint,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: HubSpacing.md,
                    vertical: HubSpacing.sm,
                  ),
                ),
              ),
            ),
            HubGap.xs,
            IconButton.filled(
              tooltip: context.l10n.commonSend,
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
void _showSearch(
  BuildContext context,
  FamilyHubState state,
  String key, {
  ValueChanged<String>? onOpenThread,
}) {
  var query = '';
  showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: HubBreakpoints.maxFormWidth,
    dialogMaxHeight: math.min(MediaQuery.sizeOf(context).height * 0.85, 720.0),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final isDialog = ctx.hubUsesDialogOverlay;
        final results = state.searchConversation(key, query);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            HubSpacing.md,
            isDialog ? HubSpacing.md : HubSpacing.sm,
            HubSpacing.md,
            HubSpacing.md + (isDialog ? 0 : MediaQuery.viewInsetsOf(ctx).bottom),
          ),
          child: SizedBox(
            height: isDialog
                ? math.min(MediaQuery.sizeOf(ctx).height * 0.65, 560.0)
                : MediaQuery.sizeOf(ctx).height * 0.7,
            child: Column(
              children: [
                if (!isDialog) ...[
                  const HubSheetHandle(),
                  const SizedBox(height: HubSpacing.sm),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          ctx.l10n.msgSearch,
                          style: HubText.heading(ctx),
                        ),
                      ),
                      const CloseButton(),
                    ],
                  ),
                  const SizedBox(height: HubSpacing.xs),
                ],
                TextField(
                  autofocus: true,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    labelText: ctx.l10n.msgSearchLabel,
                  ),
                  onChanged: (v) => setSheet(() => query = v),
                ),
                const SizedBox(height: HubSpacing.sm),
                Expanded(
                  child: query.trim().isEmpty
                      ? const SizedBox.shrink()
                      : (results.isEmpty
                          ? Text(
                              ctx.l10n.msgSearchNone,
                              style: HubText.bodySmall(ctx),
                            )
                          : ListView(
                              children: [
                                HubListGroup(children: [
                                  for (final m in results.take(50))
                                    HubListRow(
                                      icon: m.isPinned
                                          ? Icons.push_pin_rounded
                                          : Icons.chat_bubble_outline_rounded,
                                      iconColor: AppTheme.primaryEmerald,
                                      title: m.content,
                                      titleMaxLines: 2,
                                      subtitle:
                                          '${m.senderName} · ${FamilyHubState.messageTimeLabel(m)}',
                                      onTap: () {
                                        Navigator.pop(ctx);
                                        final rootId = m.threadRootId ?? m.id;
                                        if (onOpenThread != null) {
                                          onOpenThread(rootId);
                                        } else {
                                          openThread(context, rootId);
                                        }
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
