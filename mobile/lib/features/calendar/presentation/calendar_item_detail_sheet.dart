import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/material.dart';
import '../../vehicles/presentation/vehicle_screens.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/hub_components.dart';
import '../../events/presentation/invitation_screens.dart';
import '../../notebook/presentation/heritage_module_view.dart';
import '../../notebook/presentation/tasks_plans_views.dart' show openPlanDetail;
import '../../../core/widgets/hub_select.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/vn_time.dart';


/// Shared Material 3 Adaptive Sheet / Supporting-Pane Body displaying full
/// details & 1-tap actions for any [UnifiedCalendarItem].
void showUnifiedCalendarItemDetailSheet(
  BuildContext context,
  FamilyHubState state,
  UnifiedCalendarItem item, {
  void Function(CustomCalendarEvent event)? onEditCustomEvent,
  VoidCallback? onJumpToDateOnCalendar,
}) {
  showHubAdaptiveSheet<void>(
    context: context,
    dialogMaxWidth: HubBreakpoints.maxFormWidth,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, HubSpacing.md, 20, 28),
        child: AnimatedBuilder(
          animation: state,
          builder: (_, __) => UnifiedCalendarItemDetailBody(
            state: state,
            item: item,
            embedded: false,
            onEditCustomEvent: onEditCustomEvent,
            onJumpToDateOnCalendar: onJumpToDateOnCalendar,
            onClose: () => Navigator.of(ctx).pop(),
            parentContext: context,
          ),
        ),
      ),
    ),
  );
}

class UnifiedCalendarItemDetailBody extends StatelessWidget {
  final FamilyHubState state;
  final UnifiedCalendarItem item;
  final bool embedded;
  final void Function(CustomCalendarEvent event)? onEditCustomEvent;
  final VoidCallback? onJumpToDateOnCalendar;
  final VoidCallback? onClose;
  final BuildContext? parentContext;

  const UnifiedCalendarItemDetailBody({
    super.key,
    required this.state,
    required this.item,
    this.embedded = false,
    this.onEditCustomEvent,
    this.onJumpToDateOnCalendar,
    this.onClose,
    this.parentContext,
  });

  @override
  Widget build(BuildContext context) {
    final hostContext =
        (!embedded && parentContext != null && parentContext!.mounted)
            ? parentContext!
            : context;
    final currentItem = state
            .unifiedEventsForDate(item.date)
            .where((e) => e.id == item.id)
            .firstOrNull ??
        item;
    final isCustom = currentItem.id.startsWith('u_ev_');
    final isBill = currentItem.id.startsWith('u_bill_');
    final isLoan = currentItem.id.startsWith('u_loan_');
    final isVaccine = currentItem.id.startsWith('u_vac_');
    final isVehicleInsp = currentItem.id.startsWith('u_veh_');
    final isTask = currentItem.id.startsWith('u_task_');
    final isPlanStep = currentItem.id.startsWith('u_pstep_');
    final isPlanBound = currentItem.id.startsWith('u_plan_start_') ||
        currentItem.id.startsWith('u_plan_end_');
    // Where a văn khấn could be assigned from here: this exact event, else
    // its kind of occasion.
    final occasionKey = FamilyHubState.specificOccasionKey(currentItem) ??
        currentItem.heritageKeyword ??
        (currentItem.sourceType == CalendarSourceType.anniversary ? 'Giỗ' : null); // l10n-ignore: saved value
    final matchedHeritage = state.prayerForCalendarItem(currentItem);
    final burialMember = currentItem.burialMemberId != null
        ? state.genealogy.findMember(currentItem.burialMemberId!)
        : null;
    final hasBurialRoute = burialMember != null && burialMember.hasBurialInfo;
    // Invitations attach to custom events and family-tree giỗ, one per
    // occurrence.
    final customEv = isCustom
        ? state.customEvents
            .where((e) => e.id == currentItem.sourceId)
            .firstOrNull
        : null;
    final inviteKey = state.invitationKeyForItem(currentItem);
    final invitation = state.invitationForEventKey(inviteKey);
    final now = hubNow();
    final isUpcoming = !currentItem.date.isBefore(dateOnly(now));
    final task = isTask
        ? state.tasks.where((t) => t.id == currentItem.sourceId).firstOrNull
        : null;
    final taskDone = isTask
        ? (task?.isCompletedAt(
                isSameDay(currentItem.date, now) ? now : currentItem.date) ??
            currentItem.isCompleted)
        : currentItem.isCompleted;
    final canToggleTask = isTask &&
        task != null &&
        state.canCompleteTask(task, now: now, onDate: currentItem.date);
    final taskLockedUntilDue = isTask &&
        task != null &&
        state.hasTaskCompletionPermission(task) &&
        state.isTaskLockedUntilDueDate(task, now: now, onDate: currentItem.date);
    final bill = isBill
        ? state.recurringBills
            .where((b) => b.id == currentItem.sourceId)
            .firstOrNull
        : null;
    final billPaid = bill?.paidIn(currentItem.date) ?? currentItem.isCompleted;
    final canToggleBill = isBill &&
        bill != null &&
        state.canToggleBillOnDate(bill, currentItem.date, now: now);
    final billLocked = isBill &&
        bill != null &&
        state.canEditFinance(bill.spaceOwner) &&
        state.isBillLockedForDate(bill, currentItem.date, now: now);
    final loan = isLoan
        ? state.loans.where((l) => l.id == currentItem.sourceId).firstOrNull
        : null;
    final loanPaid = loan != null
        ? state.isLoanPaidOnDate(loan, currentItem.date, now: now)
        : currentItem.isCompleted;
    final canToggleLoan = isLoan &&
        loan != null &&
        state.canToggleLoan(loan, now: now, onDate: currentItem.date);
    final loanLocked = isLoan &&
        loan != null &&
        state.canEditFinance(loan.spaceOwner) &&
        state.isLoanLockedForDate(loan, now: now, onDate: currentItem.date);
    final vaccine = isVaccine
        ? state.vaccines.where((v) => v.id == currentItem.sourceId).firstOrNull
        : null;
    final vaccineDone = vaccine?.completed ?? currentItem.isCompleted;
    final canToggleVaccine = isVaccine &&
        vaccine != null &&
        state.canToggleVaccine(vaccine, now: now);
    final vaccineLocked = isVaccine &&
        vaccine != null &&
        state.canEditHealth(vaccine.spaceOwner) &&
        state.isVaccineLockedUntilDueDate(vaccine, now: now);
    final plan = (isPlanStep || isPlanBound)
        ? state.plans.where((p) => p.id == currentItem.sourceId).firstOrNull
        : null;
    final stepId =
        isPlanStep ? currentItem.id.substring('u_pstep_'.length) : null;
    final planStep = (plan != null && stepId != null)
        ? plan.steps.where((s) => s.id == stepId).firstOrNull
        : null;
    final stepDone = planStep?.done ?? currentItem.isCompleted;
    final canTogglePlanStep = isPlanStep &&
        plan != null &&
        planStep != null &&
        !plan.closed &&
        state.canEditPlan(plan);
    final liveDone = isTask
        ? taskDone
        : (isBill
            ? billPaid
            : (isLoan
                ? loanPaid
                : (isVaccine
                    ? vaccineDone
                    : (isPlanStep ? stepDone : currentItem.isCompleted))));
    final editablePrayers = state
        .allPrayerArticles()
        .where((a) => state.canEditHeritage(a.spaceOwner))
        .toList();
    final canStartInvite = invitation == null &&
        isUpcoming &&
        (isCustom || currentItem.id.startsWith('u_anniv_')) &&
        currentItem.space != AppSpace.personal &&
        state.canInviteIn(currentItem.space);

    final pills = <Widget>[
      if (!currentItem.isCommon)
        StatusPill(
          label: currentItem.space.shortLabel,
          backgroundColor: state
              .spaceSettings(currentItem.space)
              .accentColor
              .withValues(alpha: 0.14),
          textColor: state.spaceSettings(currentItem.space).accentColor,
        ),
      StatusPill(
        label: currentItem.sourceType.labelIn(context.l10n),
        backgroundColor: currentItem.sourceType.color.withValues(alpha: 0.14),
        textColor: currentItem.sourceType.color,
      ),
      if (!liveDone && state.isCalendarItemOverdue(currentItem, now))
        StatusPill.role(
          label: context.l10n.commonOverdue,
          role: HubColors.danger(context),
        ),
    ];

    // Giỗ và ngày lễ tính theo ngày Việt Nam; máy ở giờ khác thì nói thêm
    // ngày đó là lúc nào ở chỗ người xem (DEC-041).
    final vnLine = currentItem.sourceType == CalendarSourceType.anniversary ||
            currentItem.sourceType == CalendarSourceType.holiday
        ? vnTimeLine(currentItem.date, context.l10n)
        : null;

    final pillWrap = Wrap(
      spacing: HubSpacing.xs,
      runSpacing: HubSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: pills,
    );

    final bodyColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!embedded && !context.hubUsesDialogOverlay) ...[
          const HubSheetHandle(),
          const SizedBox(height: HubSpacing.md),
          pillWrap,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: pillWrap),
              const SizedBox(width: HubSpacing.xs),
              if (embedded)
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  tooltip: context.l10n.commonClose,
                  onPressed: onClose,
                )
              else
                CloseButton(onPressed: onClose),
            ],
          ),
        const SizedBox(height: HubSpacing.sm),
        Text(
          currentItem.title,
          style: TextStyle(
            fontSize: HubFontSize.title,
            fontWeight: FontWeight.w700,
            color: AppTheme.ink(context),
          ),
        ),
        const SizedBox(height: HubSpacing.xs),
        Text(
          context.l10n.commonDateLine('${currentItem.date.day}/${currentItem.date.month}/${currentItem.date.year}') +
          '${currentItem.lunarLabel != null ? " • ${currentItem.lunarLabel}" : ""}',
          style: TextStyle(
            fontSize: HubFontSize.small,
            fontWeight: FontWeight.w700,
            color: AppTheme.onTintAmber(context),
          ),
        ),
        if (vnLine != null) ...[
          const SizedBox(height: HubSpacing.xxs),
          Text(
            vnLine,
            style: TextStyle(
              fontSize: HubFontSize.caption,
              color: AppTheme.muted(context),
            ),
          ),
        ],
        if (customEv != null && customEv.place.isNotEmpty) ...[
          const SizedBox(height: HubSpacing.xs),
          InkWell(
            onTap: () => launchUrl(
              Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(customEv.place)}'),
              mode: LaunchMode.externalApplication,
            ),
            child: Row(
              children: [
                Icon(Icons.place_outlined, size: 18, color: AppTheme.muted(context)),
                const SizedBox(width: HubSpacing.xxs),
                Expanded(
                  child: Text(customEv.place,
                      style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.ink(context))),
                ),
                Text(context.l10n.commonDirections,
                    style: const TextStyle(fontSize: HubFontSize.small, fontWeight: FontWeight.w700, color: AppTheme.primaryEmerald)),
              ],
            ),
          ),
        ],
        if (customEv != null && customEv.attendeeNames.isNotEmpty) ...[
          const SizedBox(height: HubSpacing.xs),
          Text(context.l10n.calendarAttendees(customEv.attendeeNames.join(', ')),
              style: TextStyle(fontSize: HubFontSize.small, color: AppTheme.ink(context))),
        ],
        if (customEv != null && customEv.remindBefore != null) ...[
          const SizedBox(height: HubSpacing.xxs),
          Text(
            customEv.remindBefore! >= 1440 ? context.l10n.calendarRemindDaysBefore(customEv.remindBefore! ~/ 1440) : context.l10n.calendarRemindHoursBefore(customEv.remindBefore! ~/ 60),
            style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
          ),
        ],
        if (currentItem.amountVnd != null) ...[
          const SizedBox(height: HubSpacing.xs),
          Text(
            context.l10n.calendarExpectedAmount(state.maskedVnd(currentItem.amountVnd!)),
            style: TextStyle(
              fontSize: HubFontSize.small,
              fontWeight: FontWeight.w700,
              color: AppTheme.onTintEmerald(context),
            ),
          ),
        ],
        if (currentItem.subtitle.isNotEmpty) ...[
          const SizedBox(height: HubSpacing.xs),
          Text(
            currentItem.amountVnd != null
                ? state.maskMoney(currentItem.subtitle)
                : currentItem.subtitle,
            style: TextStyle(
              fontSize: HubFontSize.small,
              color: AppTheme.muted(context),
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
              color: AppTheme.subtleBg(context),
              borderRadius: HubRadius.smAll,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.location_on_rounded,
                  size: 20,
                  color: AppTheme.onTintEmerald(context),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        burialMember.burialPlace.isNotEmpty
                            ? burialMember.burialPlace
                            : context.l10n.calendarSavedGravePlace,
                        style: TextStyle(
                          fontSize: HubFontSize.small,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink(context),
                        ),
                      ),
                      if (burialMember.burialNote.isNotEmpty)
                        Text(
                          burialMember.burialNote,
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
          ),
        ],
        const SizedBox(height: HubSpacing.md),
        Builder(builder: (btnCtx) {
          Widget lockedNotice(String message) => Padding(
                padding: const EdgeInsets.only(bottom: HubSpacing.xs),
                child: Container(
                  padding: const EdgeInsets.all(HubSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppTheme.subtleBg(btnCtx),
                    borderRadius: HubRadius.smAll,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: AppTheme.muted(btnCtx),
                      ),
                      const SizedBox(width: HubSpacing.xs),
                      Expanded(
                        child: Text(
                          message,
                          style: HubText.bodySmall(btnCtx)
                              .copyWith(color: AppTheme.muted(btnCtx)),
                        ),
                      ),
                    ],
                  ),
                ),
              );

          final isFutureMonth = currentItem.date.year > now.year ||
              (currentItem.date.year == now.year &&
                  currentItem.date.month > now.month);
          final nextMonthUnlock = formatDdMm(
              DateTime(currentItem.date.year, currentItem.date.month, 1));
          final canEditCustom = isCustom &&
              customEv != null &&
              onEditCustomEvent != null &&
              state.canEditCustomEvent(customEv);
          final canDeleteCustom = isCustom &&
              customEv != null &&
              state.canDeleteCustomEvent(customEv);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (canToggleTask)
                FilledButton.icon(
                  icon: Icon(taskDone
                      ? Icons.undo_rounded
                      : Icons.check_circle_rounded),
                  label: Text(taskDone
                      ? btnCtx.l10n.calendarMarkNotDone
                      : btnCtx.l10n.calendarMarkDone),
                  onPressed: () {
                    HubHaptics.light();
                    state.toggleTaskCompleted(
                      currentItem.sourceId,
                      now: hubNow(),
                      onDate: currentItem.date,
                    );
                    if (!embedded) onClose?.call();
                  },
                ),
              if (!canToggleTask && taskLockedUntilDue)
                lockedNotice(
                  dateOnly(currentItem.date).isAfter(dateOnly(now))
                      ? btnCtx.l10n.taskLockedUntilDueDate(
                          formatDdMm(currentItem.date))
                      : btnCtx.l10n.taskLockedUntilDueHint,
                ),
              if (canToggleBill)
                FilledButton.icon(
                  icon: Icon(billPaid
                      ? Icons.undo_rounded
                      : Icons.check_circle_rounded),
                  label: Text(billPaid
                      ? btnCtx.l10n.calendarMarkUnpaid
                      : btnCtx.l10n.calendarMarkPaid),
                  onPressed: () {
                    HubHaptics.light();
                    state.toggleRecurringBillPaid(
                      currentItem.sourceId,
                      now: hubNow(),
                      onDate: currentItem.date,
                    );
                    if (!embedded) onClose?.call();
                  },
                ),
              if (!canToggleBill && billLocked)
                lockedNotice(
                  isFutureMonth
                      ? btnCtx.l10n.taskLockedUntilDueDate(nextMonthUnlock)
                      : btnCtx.l10n.taskLockedUntilDueHint,
                ),
              if (canToggleLoan)
                FilledButton.icon(
                  icon: Icon(loanPaid
                      ? Icons.undo_rounded
                      : Icons.check_circle_rounded),
                  label: Text(loanPaid
                      ? btnCtx.l10n.calendarUndoThisPeriod
                      : btnCtx.l10n.calendarConfirmPaidThisPeriod),
                  onPressed: () {
                    HubHaptics.light();
                    state.toggleLoanPaid(
                      currentItem.sourceId,
                      now: hubNow(),
                      onDate: currentItem.date,
                    );
                    if (!embedded) onClose?.call();
                  },
                ),
              if (!canToggleLoan && loanLocked)
                lockedNotice(
                  isFutureMonth
                      ? btnCtx.l10n.taskLockedUntilDueDate(nextMonthUnlock)
                      : btnCtx.l10n.taskLockedUntilDueHint,
                ),
              if (canToggleVaccine)
                FilledButton.icon(
                  icon: Icon(vaccineDone
                      ? Icons.undo_rounded
                      : Icons.vaccines_rounded),
                  label: Text(vaccineDone
                      ? btnCtx.l10n.calendarMarkNotVaccinated
                      : btnCtx.l10n.calendarMarkVaccinated),
                  onPressed: () {
                    HubHaptics.light();
                    state.toggleVaccine(currentItem.sourceId, now: hubNow());
                    if (!embedded) onClose?.call();
                  },
                ),
              if (!canToggleVaccine && vaccineLocked)
                lockedNotice(
                  dateOnly(currentItem.date).isAfter(dateOnly(now))
                      ? btnCtx.l10n.taskLockedUntilDueDate(
                          formatDdMm(currentItem.date))
                      : btnCtx.l10n.taskLockedUntilDueHint,
                ),
              if (canTogglePlanStep)
                FilledButton.icon(
                  icon: Icon(stepDone
                      ? Icons.undo_rounded
                      : Icons.check_circle_rounded),
                  label: Text(stepDone
                      ? btnCtx.l10n.calendarMarkNotDone
                      : btnCtx.l10n.calendarMarkDone),
                  onPressed: () {
                    HubHaptics.light();
                    state.togglePlanStep(plan.id, planStep.id);
                    if (!embedded) onClose?.call();
                  },
                ),
              if ((isPlanStep || isPlanBound) && plan != null) ...[
                if (canTogglePlanStep) const SizedBox(height: HubSpacing.xs),
                if (canTogglePlanStep)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.checklist_rounded, size: 18),
                    label: Text(btnCtx.l10n.notebookPlan),
                    onPressed: () {
                      if (!embedded) onClose?.call();
                      openPlanDetail(hostContext, state, plan.id);
                    },
                  )
                else
                  FilledButton.icon(
                    icon: const Icon(Icons.checklist_rounded, size: 18),
                    label: Text(btnCtx.l10n.notebookPlan),
                    onPressed: () {
                      if (!embedded) onClose?.call();
                      openPlanDetail(hostContext, state, plan.id);
                    },
                  ),
              ],
              if (isVehicleInsp)
                FilledButton.icon(
                  icon: const Icon(Icons.directions_car_outlined),
                  label: Text(btnCtx.l10n.calendarViewVehicle),
                  onPressed: () {
                    if (!embedded) onClose?.call();
                    openVehicle(hostContext, currentItem.sourceId);
                  },
                ),
            if (hasBurialRoute) ...[
              const SizedBox(height: HubSpacing.xs),
              FilledButton.icon(
                icon: const Icon(Icons.directions_rounded, size: 19),
                label: Text(context.l10n.calendarDirectionsToGrave),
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
                FamilyHubState.isRitualCalendarItem(currentItem) &&
                editablePrayers.isNotEmpty) ...[
              const SizedBox(height: HubSpacing.xs),
              TextButton.icon(
                icon: const Icon(Icons.auto_stories_outlined, size: 19),
                label: Text(context.l10n.calendarAssignPrayer),
                onPressed: () async {
                  final pick = await showHubSelectSheet<String>(
                    context: context,
                    title: context.l10n.calendarChoosePrayer,
                    selectedValue: null,
                    options: [
                      for (final a in editablePrayers)
                        HubSelectOption(
                          value: a.id,
                          label: a.title,
                          subtitle: a.occasions.isEmpty
                              ? null
                              : context.l10n.calendarPrayerUsedFor(a.occasions.map(state.occasionLabel).join(', ')),
                        ),
                    ],
                  );
                  final id = pick?.value;
                  if (id == null) return;
                  state.assignPrayer(id, occasionKey);
                  if (!embedded) onClose?.call();
                  if (hostContext.mounted) {
                    showHubSnackBar(hostContext,
                        hostContext.l10n.calendarPrayerAssigned(state.occasionLabel(occasionKey)),
                        icon: Icons.check_rounded);
                  }
                },
              ),
            ],
            if (matchedHeritage != null) ...[
              const SizedBox(height: HubSpacing.xs),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.auto_stories_rounded, size: 19),
                label: Text(context.l10n.calendarReadPrayer),
                onPressed: () {
                  if (!embedded) onClose?.call();
                  HeritageModuleView.openArticleReader(
                    hostContext,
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
                  context.l10n.commonInvitationLine(invitationStatusLine(state, invitation, context.l10n)),
                ),
                onPressed: () {
                  if (!embedded) onClose?.call();
                  openInvitation(hostContext, invitation.id);
                },
              ),
            ] else if (canStartInvite) ...[
              const SizedBox(height: HubSpacing.xs),
              OutlinedButton.icon(
                icon: const Icon(Icons.group_add_rounded, size: 19),
                label: Text(context.l10n.calendarInviteEveryone),
                onPressed: () {
                  if (!embedded) onClose?.call();
                  showInvitationForm(
                    hostContext,
                    eventKey: inviteKey,
                    title: currentItem.title,
                    eventDate: currentItem.date,
                    space: currentItem.space,
                  );
                },
              ),
            ],
            if (canEditCustom || canDeleteCustom) ...[
              const SizedBox(height: HubSpacing.xs),
              Row(
                children: [
                  if (canEditCustom)
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.edit_rounded, size: 18),
                        label: hubButtonLabel(context.l10n.commonEdit),
                        onPressed: () {
                          if (!embedded) onClose?.call();
                          onEditCustomEvent!(customEv);
                        },
                      ),
                    ),
                  if (canEditCustom && canDeleteCustom)
                    const SizedBox(width: HubSpacing.xs),
                  if (canDeleteCustom)
                    Expanded(
                      child: OutlinedButton.icon(
                        style: hubDangerOutlinedStyle(context),
                        icon: const Icon(Icons.delete_rounded, size: 18),
                        label: hubButtonLabel(context.l10n.commonDelete),
                        onPressed: () {
                          deleteWithUndo(
                            hostContext,
                            state: state,
                            message: hostContext.l10n.calendarDeleted,
                            delete: () =>
                                state.removeCustomEvent(currentItem.sourceId),
                          );
                          onClose?.call();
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
                label: Text(context.l10n.calendarViewDayInWeek),
                onPressed: () {
                  if (!embedded) onClose?.call();
                  onJumpToDateOnCalendar!();
                },
              ),
            ],
            ],
          );
        }),
      ],
    );

    if (embedded) {
      return SoftSurfaceCard(
        padding: const EdgeInsets.all(HubSpacing.md),
        border: Border.all(
          color: currentItem.sourceType.color.withValues(alpha: 0.45),
          width: 1.4,
        ),
        child: bodyColumn,
      );
    }
    return bodyColumn;
  }
}
