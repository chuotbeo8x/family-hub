import 'package:flutter/material.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_select.dart';
import '../../inbox/presentation/conversation_screens.dart';
import '../../members/presentation/member_profile_screen.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';

// Invitations (mời dự / ăn cỗ): the host sends one from a calendar event,
// invitees answer Đi / Chưa chắc / Không đi with head counts, the host sees
// who has not answered, nudges them, then locks the numbers.

Future<void> openInvitation(BuildContext context, String invitationId) {
  return openHubItemDetail<void>(
    context,
    (_) => InvitationScreen(invitationId: invitationId),
  );
}

Color invitationAccent(AppSpace space) =>
    space == AppSpace.clan ? AppTheme.primaryAmber : AppTheme.primaryEmerald;

/// Short status of an invitation for list rows.
String invitationStatusLine(
  FamilyHubState state,
  EventInvitation inv, [
  AppLocalizations? l10n,
]) {
  final t = l10n ?? appL10n;
  if (inv.locked) return t.invitationLocked;
  if (state.isInvitationHost(inv)) {
    final answered = inv.inviteeIds.length - state.notAnsweredIds(inv).length;
    return t.invitationAnsweredCount(answered, inv.inviteeIds.length);
  }
  final mine = state.myRsvpForEvent(inv.id);
  if (mine != null) return t.invitationYourStatus(mine.status.labelIn(t));
  if (inv.isPastDeadline(hubNow())) return t.invitationExpired;
  return inv.deadlineLabel.isEmpty
      ? t.invitationNotAnswered
      : t.invitationAnswerBy(inv.deadlineLabel);
}

/// One invitation as a list row (Hôm nay, Hộp thư, Lịch).
class InvitationRow extends StatelessWidget {
  final EventInvitation invitation;
  const InvitationRow({super.key, required this.invitation});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final inv = invitation;
    final pending = state.pendingInvitationsForMe().any((i) => i.id == inv.id);
    return HubListRow(
      icon: inv.space == AppSpace.clan
          ? Icons.temple_buddhist_rounded
          : Icons.dinner_dining_rounded,
      iconColor: invitationAccent(inv.space),
      title: inv.title,
      subtitle: inv.dateLabel,
      meta: invitationStatusLine(state, inv, context.l10n),
      unread: pending,
      onTap: () => openInvitation(context, inv.id),
      trailing: Padding(
        padding: const EdgeInsets.only(right: HubSpacing.xs, top: 6),
        child: Icon(Icons.chevron_right_rounded,
            color: AppTheme.muted(context)),
      ),
    );
  }
}

// ===========================================================================
// SCREEN
// ===========================================================================

class InvitationScreen extends StatelessWidget {
  final String invitationId;
  const InvitationScreen({super.key, required this.invitationId});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final inv = state.invitationById(invitationId);
    if (inv == null || inv.cancelled) {
      return Scaffold(
        appBar: AppBar(
        leading: hubDetailLeading(context),
        title: Text(context.l10n.invitationTitle),
      ),
        body: HubEmptyState(
          icon: Icons.event_busy_rounded,
          title: context.l10n.invitationCancelledTitle,
          subtitle: context.l10n.invitationCancelledHint,
        ),
      );
    }
    final l10n = context.l10n;
    final accent = invitationAccent(inv.space);
    final isHost = state.isInvitationHost(inv);
    final canManage = state.canManageInvitation(inv);
    final canAnswer = state.canAnswerInvitation(inv);
    final summary = state.rsvpSummaryForEvent(inv.id);
    final responses = state.rsvpsForEvent(inv.id);
    final mine = state.myRsvpForEvent(inv.id);
    final notAnswered = state.notAnsweredIds(inv);
    final invitedMe = inv.inviteeIds.contains(state.actorPersonIdFor(inv.space));

    List<EventRsvp> by(RsvpStatus s) =>
        responses.where((r) => r.status == s).toList();

    return Scaffold(
      backgroundColor: AppTheme.canvasColor(context),
      appBar: AppBar(
        leading: hubDetailLeading(context),
        title: Text(context.l10n.invitationTitle),
      ),
      body: ListView(
        physics: AppTheme.scrollPhysics,
        padding: const EdgeInsets.fromLTRB(
            HubSpacing.md, HubSpacing.xs, HubSpacing.md, HubSpacing.xl),
        children: [
          // ---- Event ----
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SoftIconBadge(
                      icon: switch (inv.kind) {
                        InvitationKind.meal => inv.space == AppSpace.clan
                            ? Icons.temple_buddhist_rounded
                            : Icons.dinner_dining_rounded,
                        InvitationKind.meeting => Icons.groups_rounded,
                        InvitationKind.other => Icons.event_rounded,
                      },
                      color: accent,
                      size: 48,
                    ),
                    HubGap.sm,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(inv.title, style: HubText.heading(context)),
                          HubGap.xxs,
                          Text(
                            inv.dateLabel,
                            style: HubText.bodySmall(context).copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.accentText(context, accent),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                HubGap.sm,
                InkWell(
                  onTap: isHost
                      ? null
                      : () => openMemberProfile(context, inv.hostPersonId),
                  child: Text(
                    isHost ? l10n.invitationYouAreHost : l10n.invitationHostLine(inv.hostName),
                    style: HubText.bodySmall(context)
                        .copyWith(color: AppTheme.inkSecondaryOf(context)),
                  ),
                ),
                if (inv.note.isNotEmpty) ...[
                  HubGap.xs,
                  Text(
                    inv.note,
                    style: HubText.bodySmall(context)
                        .copyWith(color: AppTheme.ink(context), height: 1.45),
                  ),
                ],
                HubGap.sm,
                Wrap(
                  spacing: HubSpacing.xs,
                  runSpacing: HubSpacing.xs,
                  children: [
                    if (inv.locked)
                      StatusPill(
                        label: l10n.invitationLocked,
                        icon: Icons.lock_rounded,
                        backgroundColor: HubColors.success(context).tint,
                        textColor: HubColors.success(context).onTint,
                      )
                    else if (inv.isPastDeadline(hubNow()))
                      StatusPill(
                        label: l10n.invitationExpired,
                        backgroundColor: AppTheme.subtleBg(context),
                        textColor: AppTheme.muted(context),
                      )
                    else if (inv.deadlineLabel.isNotEmpty)
                      StatusPill(
                        label: l10n.invitationAnswerBy(inv.deadlineLabel),
                        backgroundColor: AppTheme.tintSurface(context, accent),
                        textColor: AppTheme.accentText(context, accent),
                      ),
                    StatusPill(
                      label: inv.countsTables
                          ? l10n.invitationSeatsPerTable(inv.seatsPerTable)
                          : inv.kind.labelIn(l10n),
                      backgroundColor: AppTheme.subtleBg(context),
                      textColor: AppTheme.muted(context),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ---- My answer ----
          if (invitedMe && !isHost) ...[
            HubGap.md,
            _MyAnswer(invitation: inv, mine: mine, canAnswer: canAnswer),
          ],

          // ---- Numbers ----
          HubGap.md,
          Container(
            padding: const EdgeInsets.all(HubSpacing.md),
            decoration: BoxDecoration(
              color: AppTheme.tintSurface(context, accent),
              borderRadius: HubRadius.mdAll,
            ),
            child: Row(
              children: [
                _Metric(value: '${summary.totalPeople}', label: l10n.invitationPeopleGoing),
                _Metric(
                  value: '${summary.totalAdults} / ${summary.totalChildren}',
                  label: l10n.invitationAdultsChildren,
                ),
                if (inv.countsTables)
                  _Metric(
                    value: '${summary.estimatedTables}',
                    label: l10n.invitationTables,
                    accent: accent,
                  )
                else
                  _Metric(
                    value: '${notAnswered.length}',
                    label: l10n.invitationNotAnswered,
                    accent: accent,
                  ),
              ],
            ),
          ),

          // ---- Who ----
          for (final (title, list) in [
            (l10n.invitationGoing, by(RsvpStatus.going)),
            (l10n.invitationMaybe, by(RsvpStatus.maybe)),
            (l10n.invitationDeclined, by(RsvpStatus.declined)),
          ])
            if (list.isNotEmpty)
              HubSection(
                title: '$title (${list.length})',
                child: HubListGroup(
                  children: [
                    for (final r in list)
                      HubListRow(
                        leading: PersonMonogramAvatar(
                            name: r.personName, size: 36),
                        title: r.personName,
                        subtitle: [
                          if (r.status == RsvpStatus.going)
                            l10n.invitationHeadcount(r.adultsCount, r.childrenCount),
                          if (r.note.isNotEmpty) r.note,
                        ].join(' · '),
                        titleMaxLines: 1,
                        onTap: () => openMemberProfile(context, r.personId),
                      ),
                  ],
                ),
              ),
          if (notAnswered.isNotEmpty)
            HubSection(
              title: l10n.invitationNotAnsweredCount(notAnswered.length),
              child: HubListGroup(
                children: [
                  for (final pid in notAnswered)
                    _NotAnsweredRow(
                      invitation: inv,
                      personId: pid,
                      canNudge: canManage && !inv.locked && !inv.cancelled,
                    ),
                ],
              ),
            ),

          // ---- Actions ----
          HubGap.lg,
          if (inv.messageId != null &&
              state.messageById(inv.messageId!) != null) ...[
            HubButton(
              label: l10n.invitationThread,
              icon: Icons.forum_outlined,
              kind: HubButtonKind.secondary,
              expand: true,
              onPressed: () => openThread(context, inv.messageId!),
            ),
            HubGap.xs,
          ],
          if (canManage) ...[
            HubButton(
              label: inv.locked ? l10n.invitationReopen : l10n.invitationLock,
              icon: inv.locked ? Icons.lock_open_rounded : Icons.lock_rounded,
              kind: inv.locked ? HubButtonKind.secondary : HubButtonKind.primary,
              expand: true,
              onPressed: () {
                HubHaptics.medium();
                state.setInvitationLocked(inv.id, !inv.locked);
              },
            ),
            HubGap.xs,
            HubButton(
              label: inv.countsTables
                  ? l10n.invitationShareKitchen
                  : l10n.invitationShareList,
              icon: Icons.share_rounded,
              kind: HubButtonKind.secondary,
              expand: true,
              onPressed: () => NativeActionsService.shareTextContent(
                subject: inv.title,
                text: state.invitationSummaryText(inv),
              ),
            ),
            HubGap.xs,
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: hubButtonLabel(l10n.invitationEdit),
                    onPressed: () => showInvitationForm(
                      context,
                      eventKey: inv.eventKey,
                      title: inv.title,
                      eventDate: inv.eventDate ?? hubNow(),
                      space: inv.space,
                      existing: inv,
                    ),
                  ),
                ),
                HubGap.xs,
                Expanded(
                  child: OutlinedButton.icon(
                    style: hubDangerOutlinedStyle(context),
                    icon: const Icon(Icons.event_busy_rounded, size: 18),
                    label: hubButtonLabel(l10n.invitationCancel),
                    onPressed: () async {
                      final ok = await showHubDialog(
                        context: context,
                        title: l10n.invitationCancelConfirm,
                        message: l10n.invitationCancelMessage,
                        confirmLabel: l10n.invitationCancel,
                        cancelLabel: l10n.commonKeep,
                        danger: true,
                      );
                      if (!ok) return;
                      state.cancelInvitation(inv.id);
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String value;
  final String label;
  final Color? accent;
  const _Metric({required this.value, required this.label, this.accent});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: HubText.heading(context).copyWith(
              fontWeight: FontWeight.w800,
              color: accent == null
                  ? AppTheme.ink(context)
                  : AppTheme.accentText(context, accent!),
            ),
          ),
          HubGap.xxs,
          Text(label, style: HubText.caption(context)),
        ],
      ),
    );
  }
}

class _MyAnswer extends StatelessWidget {
  final EventInvitation invitation;
  final EventRsvp? mine;
  final bool canAnswer;

  const _MyAnswer({
    required this.invitation,
    required this.mine,
    required this.canAnswer,
  });

  @override
  Widget build(BuildContext context) {
    final r = mine;
    if (r != null) {
      return SoftSurfaceCard(
        padding: const EdgeInsets.all(HubSpacing.md),
        child: Row(
          children: [
            Icon(_statusIcon(r.status),
                color: _statusColor(context, r.status), size: 28),
            HubGap.sm,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.invitationHouseholdStatus(r.status.labelIn(context.l10n)),
                    style: HubText.title(context)
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                  if (r.status == RsvpStatus.going || r.note.isNotEmpty)
                    Text(
                      [
                        if (r.status == RsvpStatus.going)
                          context.l10n.invitationHeadcount(r.adultsCount, r.childrenCount),
                        if (r.note.isNotEmpty) r.note,
                      ].join(' · '),
                      style: HubText.bodySmall(context)
                          .copyWith(color: AppTheme.muted(context)),
                    ),
                ],
              ),
            ),
            if (canAnswer)
              HubButton(
                label: context.l10n.commonEdit,
                kind: HubButtonKind.text,
                onPressed: () =>
                    showRsvpSheet(context, invitation, initial: r.status),
              ),
          ],
        ),
      );
    }
    if (!canAnswer) {
      return SoftSurfaceCard(
        padding: const EdgeInsets.all(HubSpacing.md),
        child: Text(
          invitation.locked
              ? context.l10n.invitationLockedByHost
              : context.l10n.invitationExpiredContact,
          style: HubText.bodySmall(context)
              .copyWith(color: AppTheme.muted(context)),
        ),
      );
    }
    return Row(
      children: [
        for (final s in RsvpStatus.values) ...[
          if (s != RsvpStatus.going) HubGap.xs,
          Expanded(
            child: _AnswerButton(
              status: s,
              onTap: () => showRsvpSheet(context, invitation, initial: s),
            ),
          ),
        ],
      ],
    );
  }
}

IconData _statusIcon(RsvpStatus s) => switch (s) {
      RsvpStatus.going => Icons.check_circle_rounded,
      RsvpStatus.maybe => Icons.help_outline_rounded,
      RsvpStatus.declined => Icons.cancel_outlined,
    };

Color _statusColor(BuildContext context, RsvpStatus s) => switch (s) {
      RsvpStatus.going => HubColors.success(context).fg,
      RsvpStatus.maybe => AppTheme.primaryAmber,
      RsvpStatus.declined => AppTheme.muted(context),
    };

String _answerLabel(RsvpStatus s, AppLocalizations l10n) => switch (s) {
      RsvpStatus.going => l10n.invitationGoing,
      RsvpStatus.maybe => l10n.invitationMaybe,
      RsvpStatus.declined => l10n.invitationDeclined,
    };

class _AnswerButton extends StatelessWidget {
  final RsvpStatus status;
  final VoidCallback onTap;
  const _AnswerButton({required this.status, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(context, status);
    return Material(
      color: AppTheme.cardColor(context),
      borderRadius: HubRadius.mdAll,
      child: InkWell(
        borderRadius: HubRadius.mdAll,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: HubSpacing.md),
          decoration: BoxDecoration(
            borderRadius: HubRadius.mdAll,
            border: Border.all(color: AppTheme.divider(context)),
          ),
          child: Column(
            children: [
              Icon(_statusIcon(status), color: color, size: 28),
              HubGap.xxs,
              Text(
                _answerLabel(status, context.l10n),
                maxLines: 1,
                style: HubText.label(context)
                    .copyWith(color: AppTheme.ink(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotAnsweredRow extends StatelessWidget {
  final EventInvitation invitation;
  final String personId;
  final bool canNudge;

  const _NotAnsweredRow({
    required this.invitation,
    required this.personId,
    required this.canNudge,
  });

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final isMe = personId == state.actorPersonIdFor(invitation.space);
    final name = isMe ? context.l10n.commonYou : state.personDisplayName(personId);
    final phone = state.spaceMemberForPerson(personId)?.phone ?? '';
    return HubListRow(
      leading: PersonMonogramAvatar(
        name: name,
        size: 36,
        startColor: AppTheme.inkMuted,
        endColor: AppTheme.inkMuted.withValues(alpha: 0.7),
      ),
      title: name,
      titleMaxLines: 1,
      onTap: () => openMemberProfile(context, personId),
      trailing: canNudge
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: context.l10n.invitationRemind(name),
                  icon: const Icon(Icons.notifications_active_outlined),
                  onPressed: () {
                    if (state.remindInvitee(invitation, personId) != null) {
                      HubHaptics.light();
                      showHubSnackBar(context, context.l10n.invitationReminded(name),
                          icon: Icons.check_rounded);
                    }
                  },
                ),
                if (phone.isNotEmpty)
                  IconButton(
                    tooltip: context.l10n.commonCallPerson(name),
                    icon: const Icon(Icons.call_outlined),
                    onPressed: () {
                      if (!PlatformCapabilities.canCallPhoneDirect) {
                        showHubSnackBar(
                          context,
                          PlatformCapabilities.directCallPhoneNotice(
                            name,
                            phone,
                          ),
                          icon: Icons.call_rounded,
                        );
                        return;
                      }
                      NativeActionsService.dialPhone(phone);
                    },
                  ),
              ],
            )
          : null,
    );
  }
}

// ===========================================================================
// ANSWER SHEET
// ===========================================================================

Future<void> showRsvpSheet(
  BuildContext context,
  EventInvitation inv, {
  RsvpStatus? initial,
}) async {
  final state = FamilyHubScope.of(context);
  if (!state.canAnswerInvitation(inv)) {
    showHubSnackBar(
      context,
      inv.locked
          ? context.l10n.invitationLockedByHost
          : (inv.isPastDeadline(hubNow())
              ? context.l10n.invitationExpiredContact
              : context.l10n.commonNoPermission),
    );
    return;
  }
  final existing = state.myRsvpForEvent(inv.id);
  var status = initial ?? existing?.status ?? RsvpStatus.going;
  var adults = (existing?.adultsCount ?? 0) > 0 ? existing!.adultsCount : 1;
  var children = existing?.childrenCount ?? 0;
  final noteCtrl = TextEditingController(text: existing?.note ?? '');

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => Padding(
        padding: EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.sm,
            HubSpacing.md, MediaQuery.viewInsetsOf(ctx).bottom + HubSpacing.md),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HubSheetHandle(),
              HubGap.sm,
              Text(inv.title, style: HubText.heading(ctx)),
              Text(inv.dateLabel, style: HubText.caption(ctx)),
              HubGap.sm,
              HubChoiceChips<RsvpStatus>(
                label: context.l10n.invitationHousehold,
                value: status,
                options: [
                  for (final s in RsvpStatus.values)
                    HubSelectOption(
                      value: s,
                      label: _answerLabel(s, context.l10n),
                      icon: _statusIcon(s),
                    ),
                ],
                onChanged: (v) => setSheet(() => status = v),
              ),
              if (status == RsvpStatus.going) ...[
                HubGap.sm,
                Row(
                  children: [
                    Expanded(
                      child: _Counter(
                        label: context.l10n.invitationAdults,
                        value: adults,
                        min: 1,
                        onChanged: (v) => setSheet(() => adults = v),
                      ),
                    ),
                    HubGap.sm,
                    Expanded(
                      child: _Counter(
                        label: context.l10n.invitationChildren,
                        value: children,
                        onChanged: (v) => setSheet(() => children = v),
                      ),
                    ),
                  ],
                ),
              ],
              HubGap.sm,
              TextField(
                controller: noteCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: context.l10n.invitationNote),
              ),
              HubGap.md,
              HubButton(
                label: context.l10n.invitationSendAnswer,
                icon: Icons.send_rounded,
                expand: true,
                size: HubButtonSize.lg,
                onPressed: () {
                  final ok = state.submitEventRsvp(
                    eventId: inv.id,
                    eventTitle: inv.title,
                    space: inv.space,
                    status: status,
                    adultsCount: adults,
                    childrenCount: children,
                    note: noteCtrl.text,
                  );
                  HubHaptics.medium();
                  Navigator.pop(ctx);
                  if (ok) {
                    showHubSnackBar(context, context.l10n.invitationAnswerSent,
                        icon: Icons.event_available_rounded);
                  } else {
                    showHubSnackBar(
                      context,
                      inv.locked
                          ? context.l10n.invitationLockedByHost
                          : (inv.isPastDeadline(hubNow())
                              ? context.l10n.invitationExpiredContact
                              : context.l10n.commonNoPermission),
                    );
                  }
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

class _Counter extends StatelessWidget {
  final String label;
  final int value;
  final int min;
  final ValueChanged<int> onChanged;

  const _Counter({
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: HubSpacing.xs, vertical: HubSpacing.xs),
      decoration: BoxDecoration(
        color: AppTheme.subtleBg(context),
        borderRadius: HubRadius.smAll,
      ),
      child: Column(
        children: [
          Text(label, style: HubText.label(context)),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: context.l10n.invitationDecrease(label),
                icon: const Icon(Icons.remove_circle_outline_rounded),
                onPressed: value > min ? () => onChanged(value - 1) : null,
              ),
              Text('$value', style: HubText.heading(context)),
              IconButton(
                tooltip: context.l10n.invitationIncrease(label),
                icon: const Icon(Icons.add_circle_outline_rounded),
                onPressed: () => onChanged(value + 1),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// FORM
// ===========================================================================

/// Create or edit the invitation for one calendar occurrence.
void showInvitationForm(
  BuildContext context, {
  required String eventKey,
  required String title,
  required DateTime eventDate,
  required AppSpace space,
  EventInvitation? existing,
}) {
  final state = FamilyHubScope.of(context);
  if (existing == null && !state.canInviteIn(space)) {
    showHubSnackBar(context, context.l10n.commonNoPermission);
    return;
  }
  if (existing != null && !state.canManageInvitation(existing)) {
    showHubSnackBar(context, context.l10n.commonNoPermission);
    return;
  }
  final candidates = state.inviteCandidates(space);
  // Default invitees: for a clan, follow the giỗ scope (DEC-005): my branch
  // unless the clan reminds the whole clan; otherwise everyone.
  Iterable<String> defaults = candidates.map((m) => m.effectivePersonId);
  if (space == AppSpace.clan &&
      state.spaceSettings(AppSpace.clan).anniversaryScope < 3) {
    final myBranch = state.genealogy.egoMember?.branch;
    final sameBranch = candidates
        .where((m) =>
            state.genealogy.findMember(m.effectivePersonId)?.branch ==
            myBranch)
        .map((m) => m.effectivePersonId)
        .toList();
    if (sameBranch.isNotEmpty) defaults = sameBranch;
  }
  final selected = <String>{...(existing?.inviteeIds ?? defaults)};
  String deadline = existing?.deadline == null
      ? ''
      : formatDdMmYyyy(existing!.deadline!);
  int seats = existing?.seatsPerTable ?? 6;
  var kind = existing?.kind ?? invitationKindFor(title);
  final noteCtrl = TextEditingController(text: existing?.note ?? '');

  openFullScreenForm(
    context: context,
    title: existing == null
        ? context.l10n.invitationInvitePeople
        : context.l10n.invitationEdit,
    saveLabel: existing == null
        ? context.l10n.invitationSend
        : context.l10n.commonSave,
    accentColor: invitationAccent(space),
    onSave: (pageCtx, setFormState) {
      if (selected.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.invitationPickSomeone);
        return false;
      }
      final dl = parseDdMmYyyy(deadline);
      if (existing == null) {
        final inv = state.createInvitation(
          eventKey: eventKey,
          title: title,
          eventDate: eventDate,
          space: space,
          inviteeIds: selected.toList(),
          deadline: dl,
          seatsPerTable: seats,
          kind: kind,
          note: noteCtrl.text,
        );
        if (inv == null) {
          showHubSnackBar(pageCtx, pageCtx.l10n.commonNoPermission);
          return false;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) openInvitation(context, inv.id);
        });
      } else {
        final ok = state.updateInvitationWithNotice(existing.copyWith(
          inviteeIds: selected.toList(),
          deadlineIso: dl?.toIso8601String(),
          clearDeadline: dl == null,
          seatsPerTable: seats,
          kind: kind,
          note: noteCtrl.text.trim(),
        ));
        if (!ok) {
          showHubSnackBar(pageCtx, pageCtx.l10n.commonNoPermission);
          return false;
        }
      }
      return true;
    },
    builder: (pageCtx, setFormState) => [
      HubFormSection(
        title: title,
        children: [
          Text(FamilyHubState.invitationDateLabel(eventDate),
              style: HubText.bodySmall(pageCtx)),
          HubGap.md,
          HubDatePickerField(
            label: pageCtx.l10n.invitationDeadline,
            value: deadline,
            allowClear: true,
            lastDate: eventDate,
            onChanged: (v) => setFormState(() => deadline = v),
          ),
          HubGap.sm,
          HubChoiceChips<InvitationKind>(
            label: pageCtx.l10n.commonKind,
            value: kind,
            options: [
              for (final k in InvitationKind.values)
                HubSelectOption(value: k, label: k.labelIn(pageCtx.l10n)),
            ],
            onChanged: (v) => setFormState(() => kind = v),
          ),
          if (kind == InvitationKind.meal) ...[
            HubGap.sm,
            HubChoiceChips<int>(
              label: pageCtx.l10n.invitationSeatsLabel,
              value: seats,
              options: [
                for (final n in const [6, 8, 10])
                  HubSelectOption(
                    value: n,
                    label: pageCtx.l10n.commonPeopleCount(n),
                  ),
              ],
              onChanged: (v) => setFormState(() => seats = v),
            ),
          ],
          HubGap.sm,
          TextField(
            controller: noteCtrl,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: pageCtx.l10n.invitationNote,
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: pageCtx.l10n.invitationWhoCount(selected.length, candidates.length),
        children: [
          for (final m in candidates)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: selected.contains(m.effectivePersonId),
              title: Text(m.name),
              subtitle: Text(state.relativeRelationFor(m.effectivePersonId,
                  fallback: m.relation)),
              onChanged: (v) => setFormState(() {
                if (v == true) {
                  selected.add(m.effectivePersonId);
                } else {
                  selected.remove(m.effectivePersonId);
                }
              }),
            ),
        ],
      ),
    ],
  );
}


/// "Mời dự" from anywhere (tin nhắn, kế hoạch, việc): name and date of the
/// event, then the usual invitation form. The event lands in the calendar.
Future<void> startInvitation(
  BuildContext context, {
  required AppSpace space,
  String title = '',
  DateTime? date,
  String note = '',
}) {
  final state = FamilyHubScope.of(context);
  if (!state.canInviteIn(space) || !state.canAddCustomEventIn(space)) {
    showHubSnackBar(context, context.l10n.commonNoPermission);
    return Future<void>.value();
  }
  final titleCtrl = TextEditingController(text: title);
  var day = date ?? hubNow().add(const Duration(days: 7));
  return openFullScreenForm(
    context: context,
    title: context.l10n.invitationStart,
    saveLabel: context.l10n.invitationNextPickPeople,
    onSave: (pageCtx, _) {
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.invitationEnterEventName);
        return false;
      }
      final solar = SolarDate.fromDateTime(day);
      final ev = CustomCalendarEvent(
        id: state.newUniqueId('ev_inv', state.customEvents.map((e) => e.id)),
        title: titleCtrl.text.trim(),
        solarDate: solar,
        lunarLabel: VietnameseLunarCalendar.solarToLunar(solar).shortLabel,
        branch: space.shortLabel,
        note: note,
        spaceOwner: space,
      );
      state.addCustomEvent(ev);
      Navigator.pop(pageCtx);
      showInvitationForm(context,
          eventKey: ev.id, title: ev.title, eventDate: day, space: space);
      return false;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.invitationEventSection,
        children: [
          TextField(
            controller: titleCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.l10n.commonEventName),
          ),
          HubGap.sm,
          OutlinedButton.icon(
            icon: const Icon(Icons.event_outlined),
            label: Text(ctx.l10n.invitationDateLine(
                FamilyHubState.invitationDateLabel(day))),
            onPressed: () async {
              final now = hubNow();
              final d = await showDatePicker(
                context: ctx,
                firstDate: dateOnly(now),
                lastDate: DateTime(now.year + 3),
                initialDate: day.isBefore(now) ? now : day,
              );
              if (d != null) setForm(() => day = d);
            },
          ),
          HubGap.xs,
          Text(ctx.l10n.invitationAddedToCalendar(space.labelIn(ctx.l10n)),
              style: HubText.caption(ctx)),
        ],
      ),
    ],
  );
}
