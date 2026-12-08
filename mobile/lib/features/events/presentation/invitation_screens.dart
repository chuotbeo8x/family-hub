import 'package:flutter/material.dart';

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
String invitationStatusLine(FamilyHubState state, EventInvitation inv) {
  if (inv.locked) return 'Đã chốt số';
  if (state.isInvitationHost(inv)) {
    final answered = inv.inviteeIds.length - state.notAnsweredIds(inv).length;
    return '$answered/${inv.inviteeIds.length} đã trả lời';
  }
  final mine = state.myRsvpForEvent(inv.id);
  if (mine != null) return 'Bạn: ${mine.status.label}';
  if (inv.isPastDeadline(hubNow())) return 'Đã hết hạn trả lời';
  return inv.deadlineLabel.isEmpty
      ? 'Chưa trả lời'
      : 'Trả lời trước ${inv.deadlineLabel}';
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
      meta: invitationStatusLine(state, inv),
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
        title: const Text('Lời mời'),
      ),
        body: const HubEmptyState(
          icon: Icons.event_busy_rounded,
          title: 'Lời mời đã huỷ',
          subtitle: 'Người mời đã huỷ lời mời này.',
        ),
      );
    }
    final accent = invitationAccent(inv.space);
    final isHost = state.isInvitationHost(inv);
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
        title: const Text('Lời mời'),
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
                    isHost ? 'Bạn là người mời' : 'Người mời: ${inv.hostName}',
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
                        label: 'Đã chốt số',
                        icon: Icons.lock_rounded,
                        backgroundColor: HubColors.success(context).tint,
                        textColor: HubColors.success(context).onTint,
                      )
                    else if (inv.isPastDeadline(hubNow()))
                      StatusPill(
                        label: 'Đã hết hạn trả lời',
                        backgroundColor: AppTheme.subtleBg(context),
                        textColor: AppTheme.muted(context),
                      )
                    else if (inv.deadlineLabel.isNotEmpty)
                      StatusPill(
                        label: 'Trả lời trước ${inv.deadlineLabel}',
                        backgroundColor: AppTheme.tintSurface(context, accent),
                        textColor: AppTheme.accentText(context, accent),
                      ),
                    StatusPill(
                      label: inv.countsTables
                          ? '${inv.seatsPerTable} người/mâm'
                          : inv.kind.label,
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
                _Metric(value: '${summary.totalPeople}', label: 'Người đi'),
                _Metric(
                  value: '${summary.totalAdults} / ${summary.totalChildren}',
                  label: 'Lớn / Nhỏ',
                ),
                if (inv.countsTables)
                  _Metric(
                    value: '${summary.estimatedTables}',
                    label: 'Mâm',
                    accent: accent,
                  )
                else
                  _Metric(
                    value: '${notAnswered.length}',
                    label: 'Chưa trả lời',
                    accent: accent,
                  ),
              ],
            ),
          ),

          // ---- Who ----
          for (final (title, list) in [
            ('Đi', by(RsvpStatus.going)),
            ('Chưa chắc', by(RsvpStatus.maybe)),
            ('Không đi', by(RsvpStatus.declined)),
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
                            '${r.adultsCount} lớn, ${r.childrenCount} nhỏ',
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
              title: 'Chưa trả lời (${notAnswered.length})',
              child: HubListGroup(
                children: [
                  for (final pid in notAnswered)
                    _NotAnsweredRow(
                      invitation: inv,
                      personId: pid,
                      canNudge: isHost && !inv.locked,
                    ),
                ],
              ),
            ),

          // ---- Actions ----
          HubGap.lg,
          if (inv.messageId != null &&
              state.messageById(inv.messageId!) != null) ...[
            HubButton(
              label: 'Hỏi đáp trong chuỗi tin',
              icon: Icons.forum_outlined,
              kind: HubButtonKind.secondary,
              expand: true,
              onPressed: () => openThread(context, inv.messageId!),
            ),
            HubGap.xs,
          ],
          if (isHost) ...[
            HubButton(
              label: inv.locked ? 'Mở lại để sửa số' : 'Chốt số',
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
              label: inv.countsTables ? 'Gửi số cho bếp / nhà hàng' : 'Gửi danh sách số người',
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
                    label: hubButtonLabel('Sửa lời mời'),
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
                    label: hubButtonLabel('Huỷ lời mời'),
                    onPressed: () async {
                      final ok = await showHubDialog(
                        context: context,
                        title: 'Huỷ lời mời?',
                        message: 'Một tin báo huỷ sẽ gửi vào cuộc trò chuyện. Mọi người không trả lời được nữa.',
                        confirmLabel: 'Huỷ lời mời',
                        cancelLabel: 'Giữ lại',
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
                    'Nhà bạn: ${r.status.label}',
                    style: HubText.title(context)
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                  if (r.status == RsvpStatus.going || r.note.isNotEmpty)
                    Text(
                      [
                        if (r.status == RsvpStatus.going)
                          '${r.adultsCount} lớn, ${r.childrenCount} nhỏ',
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
                label: 'Sửa',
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
              ? 'Người mời đã chốt số.'
              : 'Đã hết hạn trả lời. Liên hệ người mời nếu cần.',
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

String _answerLabel(RsvpStatus s) => switch (s) {
      RsvpStatus.going => 'Đi',
      RsvpStatus.maybe => 'Chưa chắc',
      RsvpStatus.declined => 'Không đi',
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
                _answerLabel(status),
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
    final name = isMe ? 'Bạn' : state.personDisplayName(personId);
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
                  tooltip: 'Nhắc $name',
                  icon: const Icon(Icons.notifications_active_outlined),
                  onPressed: () {
                    if (state.remindInvitee(invitation, personId) != null) {
                      HubHaptics.light();
                      showHubSnackBar(context, 'Đã nhắn nhắc $name.',
                          icon: Icons.check_rounded);
                    }
                  },
                ),
                if (phone.isNotEmpty)
                  IconButton(
                    tooltip: 'Gọi $name',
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
                label: 'Nhà bạn',
                value: status,
                options: [
                  for (final s in RsvpStatus.values)
                    HubSelectOption(
                      value: s,
                      label: _answerLabel(s),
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
                        label: 'Người lớn',
                        value: adults,
                        min: 1,
                        onChanged: (v) => setSheet(() => adults = v),
                      ),
                    ),
                    HubGap.sm,
                    Expanded(
                      child: _Counter(
                        label: 'Trẻ em',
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
                decoration: const InputDecoration(labelText: 'Lời nhắn'),
              ),
              HubGap.md,
              HubButton(
                label: 'Gửi trả lời',
                icon: Icons.send_rounded,
                expand: true,
                size: HubButtonSize.lg,
                onPressed: () {
                  state.submitEventRsvp(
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
                  showHubSnackBar(context, 'Đã gửi trả lời.',
                      icon: Icons.event_available_rounded);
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
                tooltip: 'Bớt $label',
                icon: const Icon(Icons.remove_circle_outline_rounded),
                onPressed: value > min ? () => onChanged(value - 1) : null,
              ),
              Text('$value', style: HubText.heading(context)),
              IconButton(
                tooltip: 'Thêm $label',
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
      : _ddmmyyyy(existing!.deadline!);
  int seats = existing?.seatsPerTable ?? 6;
  var kind = existing?.kind ?? invitationKindFor(title);
  final noteCtrl = TextEditingController(text: existing?.note ?? '');

  openFullScreenForm(
    context: context,
    title: existing == null ? 'Mời mọi người' : 'Sửa lời mời',
    saveLabel: existing == null ? 'Gửi lời mời' : 'Lưu',
    accentColor: invitationAccent(space),
    onSave: (pageCtx, setFormState) {
      if (selected.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn ít nhất một người.');
        return false;
      }
      final dl = FamilyHubState.parseDdMmYyyy(deadline);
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
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) openInvitation(context, inv.id);
        });
      } else {
        state.updateInvitationWithNotice(existing.copyWith(
          inviteeIds: selected.toList(),
          deadlineIso: dl?.toIso8601String(),
          clearDeadline: dl == null,
          seatsPerTable: seats,
          kind: kind,
          note: noteCtrl.text.trim(),
        ));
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
            label: 'Hạn trả lời',
            value: deadline,
            allowClear: true,
            lastDate: eventDate,
            onChanged: (v) => setFormState(() => deadline = v),
          ),
          HubGap.sm,
          HubChoiceChips<InvitationKind>(
            label: 'Loại',
            value: kind,
            options: [
              for (final k in InvitationKind.values)
                HubSelectOption(value: k, label: k.label),
            ],
            onChanged: (v) => setFormState(() => kind = v),
          ),
          if (kind == InvitationKind.meal) ...[
            HubGap.sm,
            HubChoiceChips<int>(
              label: 'Số người một mâm',
              value: seats,
              options: const [
                HubSelectOption(value: 6, label: '6 người'),
                HubSelectOption(value: 8, label: '8 người'),
                HubSelectOption(value: 10, label: '10 người'),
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
            decoration: const InputDecoration(
              labelText: 'Lời nhắn',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Mời ai (${selected.length}/${candidates.length})',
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

String _ddmmyyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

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
  final titleCtrl = TextEditingController(text: title);
  var day = date ?? hubNow().add(const Duration(days: 7));
  return openFullScreenForm(
    context: context,
    title: 'Mời dự',
    saveLabel: 'Tiếp: chọn người mời',
    onSave: (pageCtx, _) {
      if (titleCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tên sự kiện.');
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
        title: 'Sự kiện',
        children: [
          TextField(
            controller: titleCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Tên sự kiện'),
          ),
          HubGap.sm,
          OutlinedButton.icon(
            icon: const Icon(Icons.event_outlined),
            label: Text('Ngày: ${FamilyHubState.invitationDateLabel(day)}'),
            onPressed: () async {
              final now = hubNow();
              final d = await showDatePicker(
                context: ctx,
                firstDate: DateTime(now.year, now.month, now.day),
                lastDate: DateTime(now.year + 3),
                initialDate: day.isBefore(now) ? now : day,
              );
              if (d != null) setForm(() => day = d);
            },
          ),
          HubGap.xs,
          Text('Sự kiện được thêm vào Lịch (${space.shortLabel}).',
              style: HubText.caption(ctx)),
        ],
      ),
    ],
  );
}
