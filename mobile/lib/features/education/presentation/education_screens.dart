import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/l10n/app_locale.dart';
import '../../../core/media/media_pick_helper.dart';
import '../../../core/platform/platform_capabilities.dart';
import '../../../core/services/native_actions_service.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_remote_image.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/member_picker.dart';
import '../../scholarship/presentation/scholarship_screens.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/utils/date_format.dart';

// Học tập (Gia đình): pick a child, see the school card (class, homeroom
// teacher, class group), what is coming (exams, school events), extra
// classes and who takes them, fees to pay (into Thu chi), term results
// with a small progress chart, past exams with their results, and a way
// to send a certificate up to the clan's golden board.

String _feeRepeatLabel(AppLocalizations t, String repeat) => switch (repeat) {
      'monthly' => t.commonRepeatMonthly,
      'term' => t.eduRepeatTerm,
      _ => t.commonRepeatOnce,
    };

String _classWhen(AppLocalizations t, ClassSchedule c) {
  final days = c.daysLabelIn(t);
  return c.time.isEmpty ? days : t.eduClassWhen(days, c.time);
}

String _avgText(double v) => v.toStringAsFixed(1).replaceAll('.', ',');
bool _isFor(List<String> ids, String name, String child, FamilyHubState s) {
  final m = s.spaceSettings(AppSpace.family).members.where((x) => x.id == child || x.effectivePersonId == child).firstOrNull;
  return ids.contains(child) ||
      (m != null && (ids.contains(m.id) || ids.contains(m.effectivePersonId))) ||
      (ids.isEmpty && name == s.spaceMemberNameById(child));
}

class EducationView extends StatefulWidget {
  final bool embedded;
  const EducationView({super.key, this.embedded = false});

  @override
  State<EducationView> createState() => _EducationViewState();
}

class _EducationViewState extends State<EducationView> {
  String _child = '';
  String? _selectedKey;

  SpaceMember? _focusMemberForSelection(
    List<SpaceMember> kids,
    String? key,
    List<ExamSchedule> allExams,
    List<ClassSchedule> classes,
    List<SchoolFee> fees,
  ) {
    if (kids.isEmpty || key == null) return kids.firstOrNull;
    String? personId;
    if (key.startsWith('exam:')) {
      final id = key.substring(5);
      final e = allExams.where((x) => x.id == id).firstOrNull;
      personId = e?.memberIds.firstOrNull;
    } else if (key.startsWith('class:')) {
      final id = key.substring(6);
      personId = classes.where((x) => x.id == id).firstOrNull?.personId;
    } else if (key.startsWith('fee:')) {
      final id = key.substring(4);
      personId = fees.where((x) => x.id == id).firstOrNull?.personId;
    }
    if (personId != null && personId.isNotEmpty) {
      final found = kids
          .where((k) => k.id == personId || k.effectivePersonId == personId)
          .firstOrNull;
      if (found != null) return found;
    }
    return kids.firstOrNull;
  }

  Widget _detailCard(
    BuildContext context, {
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
    required List<HubDetailLine> lines,
    String? note,
    String? primaryLabel,
    IconData? primaryIcon,
    VoidCallback? onPrimary,
    VoidCallback? onEdit,
    VoidCallback? onDelete,
  }) {
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SoftIconBadge(icon: icon, color: accent, size: 44),
              HubGap.sm,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: HubText.heading(context)),
                    if (subtitle.isNotEmpty) ...[
                      HubGap.xxs,
                      Text(subtitle, style: HubText.bodySmall(context).copyWith(color: AppTheme.muted(context))),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (lines.isNotEmpty) ...[
            const Divider(height: 24),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
                child: Row(
                  children: [
                    Icon(l.icon, size: 20, color: AppTheme.muted(context)),
                    HubGap.sm,
                    SizedBox(width: 96, child: Text(l.label, style: HubText.caption(context))),
                    Expanded(
                      child: Text(
                        l.value,
                        style: HubText.bodySmall(context).copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppTheme.ink(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (note != null && note.trim().isNotEmpty) ...[
            HubGap.sm,
            Container(
              padding: const EdgeInsets.all(HubSpacing.sm),
              decoration: BoxDecoration(color: AppTheme.subtleBg(context), borderRadius: HubRadius.smAll),
              child: Text(note.trim(), style: HubText.bodySmall(context).copyWith(height: 1.45)),
            ),
          ],
          if (primaryLabel != null && onPrimary != null) ...[
            HubGap.md,
            HubButton(
              label: primaryLabel,
              icon: primaryIcon,
              expand: true,
              size: HubButtonSize.lg,
              onPressed: onPrimary,
            ),
          ],
          if (onEdit != null || onDelete != null) ...[
            HubGap.sm,
            Row(
              children: [
                if (onEdit != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: hubButtonLabel(context.l10n.commonEdit),
                      onPressed: onEdit,
                    ),
                  ),
                if (onEdit != null && onDelete != null) HubGap.xs,
                if (onDelete != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      style: hubDangerOutlinedStyle(context),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: hubButtonLabel(context.l10n.commonDelete),
                      onPressed: onDelete,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget? _buildSelectedItemCard(
    BuildContext context,
    FamilyHubState state,
    DateTime today,
    String? key,
    List<ExamSchedule> allExams,
    List<CustomCalendarEvent> events,
    List<ClassSchedule> classes,
    List<SchoolFee> fees,
  ) {
    if (key == null) return null;
    final canEditStudy = state.canEditStudy(AppSpace.family);
    final canEditFinance = state.canEditFinance(AppSpace.family);
    final canEditEvents =
        state.canAddCustomEventIn(AppSpace.family) && !state.isSeniorAccount;
    if (key.startsWith('exam:')) {
      final id = key.substring(5);
      final e = allExams.where((x) => x.id == id).firstOrNull;
      if (e == null) return null;
      final past = !(parseDdMmYyyy(e.examDate) ?? DateTime(2100)).isAfter(today);
      return _detailCard(
        context,
        icon: Icons.edit_note_rounded,
        accent: AppTheme.primaryEmerald,
        title: e.title,
        subtitle: e.studentName,
        lines: [
          HubDetailLine(Icons.event_outlined, context.l10n.eduExamDate, [e.examDate, if (e.time.isNotEmpty) e.time].join(' · ')),
          if (e.subject.isNotEmpty) HubDetailLine(Icons.menu_book_outlined, context.l10n.eduSubject, e.subject),
          if (e.result.isNotEmpty) HubDetailLine(Icons.grade_outlined, context.l10n.eduResult, e.result),
        ],
        note: e.notes.isEmpty ? null : e.notes,
        primaryLabel: canEditStudy && past ? (e.result.isEmpty ? context.l10n.eduAddResult : context.l10n.eduEditResult) : null,
        primaryIcon: Icons.grade_outlined,
        onPrimary: canEditStudy && past ? () => _resultInput(context, e) : null,
        onEdit: canEditStudy ? () => showExamForm(context, existing: e) : null,
        onDelete: canEditStudy
            ? () => deleteWithUndo(
                  context,
                  state: state,
                  message: context.l10n.eduExamDeleted,
                  delete: () => state.removeExamSchedule(e.id),
                )
            : null,
      );
    }
    if (key.startsWith('event:')) {
      final id = key.substring(6);
      final ev = events.where((x) => x.id == id).firstOrNull;
      if (ev == null) return null;
      return _detailCard(
        context,
        icon: Icons.school_outlined,
        accent: AppTheme.accentIndigo,
        title: ev.title,
        subtitle: context.l10n.eduSchoolEvent,
        lines: [HubDetailLine(Icons.event_outlined, context.l10n.commonDate, ev.solarDate.formatted)],
        note: ev.note.isEmpty ? null : ev.note,
        onDelete: canEditEvents
            ? () => deleteWithUndo(
                  context,
                  state: state,
                  message: context.l10n.commonDeleted,
                  delete: () => state.removeCustomEvent(ev.id),
                )
            : null,
      );
    }
    if (key.startsWith('class:')) {
      final id = key.substring(6);
      final c = classes.where((x) => x.id == id).firstOrNull;
      if (c == null) return null;
      return _detailCard(
        context,
        icon: Icons.menu_book_outlined,
        accent: AppTheme.accentIndigo,
        title: c.subject,
        subtitle: c.personName,
        lines: [
          HubDetailLine(Icons.event_repeat_outlined, context.l10n.eduSchedule, _classWhen(context.l10n, c)),
          if (c.place.isNotEmpty) HubDetailLine(Icons.place_outlined, context.l10n.eduPlace, c.place),
          if (c.driver.isNotEmpty) HubDetailLine(Icons.directions_car_outlined, context.l10n.eduDriver, c.driver),
          if (c.monthlyFee > 0) HubDetailLine(Icons.payments_outlined, context.l10n.eduFee, context.l10n.eduPerMonth(state.maskedVnd(c.monthlyFee))),
        ],
        onEdit: canEditStudy ? () => showClassForm(context, existing: c) : null,
        onDelete: canEditStudy
            ? () => deleteWithUndo(
                  context,
                  state: state,
                  message: context.l10n.eduClassDeleted,
                  delete: () => state.removeClassSchedule(c.id),
                )
            : null,
      );
    }
    if (key.startsWith('fee:')) {
      final id = key.substring(4);
      final f = fees.where((x) => x.id == id).firstOrNull;
      if (f == null) return null;
      final canPay = state.canPaySchoolFee(f, now: today);
      final lockedUntilDue = !f.paid &&
          canEditFinance &&
          state.isSchoolFeeLockedUntilDueDate(f, now: today);
      final due = parseDdMmYyyy(f.dueDate);
      final unlockTarget = due != null && (f.repeat == 'monthly' || f.repeat == 'term')
          ? DateTime(due.year, due.month, 1)
          : due;
      return _detailCard(
        context,
        icon: Icons.payments_outlined,
        accent: AppTheme.primaryEmerald,
        title: f.title,
        subtitle: state.spaceMemberNameById(f.personId),
        lines: [
          HubDetailLine(Icons.payments_outlined, context.l10n.commonAmount, state.maskedVnd(f.amount)),
          HubDetailLine(Icons.event_outlined, f.paid ? context.l10n.commonPaid : context.l10n.eduDueDate, f.dueDate),
          HubDetailLine(
            Icons.event_repeat_outlined,
            context.l10n.eduRepeat,
            _feeRepeatLabel(context.l10n, f.repeat),
          ),
          if (lockedUntilDue)
            HubDetailLine(
              Icons.lock_outline_rounded,
              context.l10n.taskGroupUpcoming,
              unlockTarget != null
                  ? context.l10n.taskLockedUntilDueDate(formatDdMm(unlockTarget))
                  : context.l10n.taskLockedUntilDueHint,
            ),
        ],
        primaryLabel: canPay ? context.l10n.eduPaidToMoney : null,
        primaryIcon: Icons.check_rounded,
        onPrimary: canPay
            ? () {
                state.paySchoolFee(f.id);
                showHubSnackBar(
                  context,
                  context.l10n.eduAddedToMoney(f.title),
                  icon: Icons.check_rounded,
                  onUndo: () => state.undoSchoolFee(f.id),
                );
              }
            : null,
        onEdit: canEditFinance ? () => showFeeForm(context, existing: f) : null,
        onDelete: canEditFinance
            ? () => deleteWithUndo(
                  context,
                  state: state,
                  message: context.l10n.eduFeeDeleted,
                  delete: () => state.removeSchoolFee(f.id),
                )
            : null,
      );
    }
    return null;
  }

  Widget _buildSplitDetailPane(
    BuildContext context,
    FamilyHubState state,
    DateTime today,
    String? effectiveKey,
    SpaceMember? focusMember,
    List<ExamSchedule> allExams,
    List<CustomCalendarEvent> events,
    List<ClassSchedule> classes,
    List<SchoolFee> fees,
  ) {
    final selectedCard = _buildSelectedItemCard(
      context,
      state,
      today,
      effectiveKey,
      allExams,
      events,
      classes,
      fees,
    );
    if (selectedCard == null && focusMember == null) {
      final canAddAny = state.canEditStudy(AppSpace.family) ||
          state.canEditFinance(AppSpace.family) ||
          (state.canAddCustomEventIn(AppSpace.family) && !state.isSeniorAccount);
      return HubEmptyState(
        icon: Icons.school_outlined,
        color: AppTheme.primaryEmerald,
        title: context.l10n.eduEmptyTitle,
        subtitle: context.l10n.eduEmptySubtitle,
        actionLabel: canAddAny ? context.l10n.commonAdd : null,
        onAction: canAddAny ? () => _addMenu(context, _child) : null,
      );
    }
    final canEditStudy = state.canEditStudy(AppSpace.family);
    final focusProfile = focusMember == null ? null : state.studentProfileFor(focusMember.id);
    final focusResults = focusMember == null ? const <TermResult>[] : state.termResultsFor(focusMember.id);
    final avgResults = focusResults.where((r) => r.average > 0).toList();

    return ListView(
      padding: hubPagePadding(
        context,
        top: HubSpacing.lg,
        bottom: HubSpacing.xl,
        availableWidth: HubLayoutScope.availableWidthOf(context),
      ),
      children: [
        if (selectedCard != null) ...[
          selectedCard,
          if (focusMember != null) HubGap.md,
        ],
        if (focusMember != null) ...[
          SectionHeader(
            title: context.l10n.eduProfileProgress(focusMember.name),
            actionLabel: canEditStudy ? context.l10n.eduAddTerm : null,
            onAction: canEditStudy
                ? () => showTermResultForm(context, personId: focusMember.id)
                : null,
          ),
          HubGap.xs,
          _ProfileCard(member: focusMember, profile: focusProfile),
          if (avgResults.length >= 2) ...[
            HubGap.sm,
            _ProgressChart(results: avgResults),
          ],
          HubGap.sm,
          if (focusResults.isEmpty)
            Text(context.l10n.eduNoTermResults, style: HubText.bodySmall(context))
          else
            HubListGroup(children: [
              for (final r in focusResults.reversed)
                HubListRow(
                  icon: Icons.assignment_turned_in_outlined,
                  iconColor: AppTheme.primaryEmerald,
                  title: '${termNameLabel(r.term, context.l10n)} · ${r.schoolYear}',
                  subtitle: [
                    if (r.average > 0) context.l10n.eduAverageValue(_avgText(r.average)),
                    if (r.rating.isNotEmpty) termRatingLabel(r.rating, context.l10n),
                  ].join(' · '),
                  meta: r.note.isEmpty ? null : r.note,
                  onTap: () => _resultDetail(context, r, focusMember),
                  swipeId: 'result-${r.id}',
                  swipeLeft: canEditStudy
                      ? hubSwipeDelete(
                          context,
                          state: state,
                          message: context.l10n.eduResultDeleted,
                          delete: () => state.removeTermResult(r.id),
                        )
                      : null,
                ),
            ]),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final kids = state.studentMembers;
    if (_child.isNotEmpty && !kids.any((k) => k.id == _child)) _child = '';
    final today = hubToday();
    bool mine(List<String> ids, String name) => _child.isEmpty || _isFor(ids, name, _child, state);

    final exams = state.examsForSpace(AppSpace.family).where((e) => mine(e.memberIds, e.studentName)).toList();
    DateTime examDay(ExamSchedule e) => parseDdMmYyyy(e.examDate) ?? DateTime(2100);
    final upcomingExams = exams.where((e) => !examDay(e).isBefore(today)).toList()
      ..sort((a, b) => examDay(a).compareTo(examDay(b)));
    final pastExams = exams.where((e) => examDay(e).isBefore(today)).toList()
      ..sort((a, b) => examDay(b).compareTo(examDay(a)));
    final events = state.upcomingSchoolEvents(today);
    final classes = state.classSchedules.where((c) => mine([c.personId], c.personName)).toList();
    final fees = state.schoolFeesFor(_child.isEmpty ? null : _child);
    final profile = _child.isEmpty ? null : state.studentProfileFor(_child);
    final results = _child.isEmpty ? const <TermResult>[] : state.termResultsFor(_child);
    final childMember = kids.where((k) => k.id == _child).firstOrNull;
    final awards = childMember == null
        ? const <ScholarshipAward>[]
        : state.scholarshipsForPerson(childMember.effectivePersonId);

    final canEditStudy = state.canEditStudy(AppSpace.family);
    final canEditFinance = state.canEditFinance(AppSpace.family);
    final canEditEvents =
        state.canAddCustomEventIn(AppSpace.family) && !state.isSeniorAccount;
    final canAddAny = canEditStudy || canEditFinance || canEditEvents;

    final validKeys = <String>[
      for (final e in upcomingExams) 'exam:${e.id}',
      for (final ev in events) 'event:${ev.id}',
      for (final c in classes) 'class:${c.id}',
      for (final f in fees) 'fee:${f.id}',
      for (final e in pastExams) 'exam:${e.id}',
    ];
    final effectiveKey = (_selectedKey != null && validKeys.contains(_selectedKey))
        ? _selectedKey
        : validKeys.firstOrNull;
    final focusMember = childMember ??
        _focusMemberForSelection(kids, effectiveKey, exams, classes, fees);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        final isWide = availableWidth >= HubBreakpoints.expanded;
        final isSplit = !widget.embedded && isWide;
        final showFab = canAddAny && !widget.embedded && !isWide;
        final showInlineAdd = canAddAny && (widget.embedded || isWide);

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: showFab
              ? FloatingActionButton.extended(
                  icon: const Icon(Icons.add_rounded),
                  label: Text(context.l10n.commonAdd),
                  onPressed: () => _addMenu(context, _child),
                )
              : null,
          body: HubListDetail(
            forceSinglePane: widget.embedded,
            listBuilder: (listCtx, split) => ListView(
              padding: hubPagePadding(
                listCtx,
                top: 8,
                bottom: showFab ? HubSpacing.fabSafe : HubSpacing.xl,
                availableWidth: HubLayoutScope.availableWidthOf(listCtx),
              ),
              children: [
                if (showInlineAdd) ...[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: hubButtonLabel(listCtx.l10n.commonAdd),
                      onPressed: () => _addMenu(listCtx, _child),
                    ),
                  ),
                  HubGap.sm,
                ],
                if (kids.length > 1)
                  HubChoiceChips<String>(
                    label: context.l10n.eduChild,
                    value: _child,
                    options: [
                      HubSelectOption(value: '', label: context.l10n.commonAll),
                      for (final k in kids) HubSelectOption(value: k.id, label: _shortName(k.name)),
                    ],
                    onChanged: (v) => setState(() => _child = v),
                  ),
                if (!split && childMember != null) ...[
                  HubGap.sm,
                  _ProfileCard(member: childMember, profile: profile),
                ],
                if (upcomingExams.isNotEmpty || events.isNotEmpty) ...[
                  HubGap.md,
                  SectionHeader(title: listCtx.l10n.eduUpcoming),
                  HubGap.xs,
                  HubListGroup(children: [
                    for (final e in upcomingExams)
                      HubListRow(
                        icon: Icons.edit_note_rounded,
                        iconColor: _soonColor(listCtx, daysBetween(today, examDay(e))),
                        title: '${e.title}${_child.isEmpty ? ' · ${e.studentName}' : ''}',
                        subtitle: [
                          e.examDate,
                          if (e.time.isNotEmpty) e.time,
                          if (e.subject.isNotEmpty) e.subject,
                        ].join(' · '),
                        meta: _leftLabel(listCtx.l10n, daysBetween(today, examDay(e))),
                        highlight: split && effectiveKey == 'exam:${e.id}'
                            ? HubColors.accent(listCtx, AppTheme.primaryEmerald)
                            : null,
                        onTap: split
                            ? () => setState(() => _selectedKey = 'exam:${e.id}')
                            : () => _examDetail(listCtx, e),
                        swipeId: 'exam-${e.id}',
                        swipeLeft: canEditStudy
                            ? hubSwipeDelete(
                                listCtx,
                                state: state,
                                message: listCtx.l10n.eduExamDeleted,
                                delete: () => state.removeExamSchedule(e.id),
                              )
                            : null,
                      ),
                    for (final ev in events)
                      HubListRow(
                        icon: Icons.school_outlined,
                        iconColor: _soonColor(listCtx, daysBetween(today, ev.solarDate.toDateTime())),
                        title: ev.title,
                        subtitle: [ev.solarDate.formatted, if (ev.note.isNotEmpty) ev.note].join(' · '),
                        meta: _leftLabel(listCtx.l10n, daysBetween(today, ev.solarDate.toDateTime())),
                        highlight: split && effectiveKey == 'event:${ev.id}'
                            ? HubColors.accent(listCtx, AppTheme.accentIndigo)
                            : null,
                        onTap: split
                            ? () => setState(() => _selectedKey = 'event:${ev.id}')
                            : () => _eventDetail(listCtx, ev),
                        swipeId: 'event-${ev.id}',
                        swipeLeft: canEditEvents
                            ? hubSwipeDelete(
                                listCtx,
                                state: state,
                                message: listCtx.l10n.commonDeleted,
                                delete: () => state.removeCustomEvent(ev.id),
                              )
                            : null,
                      ),
                  ]),
                ],
                HubGap.md,
                SectionHeader(title: listCtx.l10n.eduClassesTitle),
                HubGap.xs,
                if (classes.isEmpty)
                  Text(listCtx.l10n.eduNoClasses, style: HubText.bodySmall(listCtx))
                else
                  HubListGroup(children: [
                    for (final c in classes)
                      HubListRow(
                        icon: Icons.menu_book_outlined,
                        iconColor: AppTheme.accentIndigo,
                        title: '${c.subject}${_child.isEmpty ? ' · ${c.personName}' : ''}',
                        subtitle: [
                          c.daysLabelIn(listCtx.l10n),
                          if (c.time.isNotEmpty) c.time,
                          if (c.place.isNotEmpty) c.place,
                        ].join(' · '),
                        meta: [
                          if (c.driver.isNotEmpty) listCtx.l10n.eduDriverLine(c.driver),
                          if (c.monthlyFee > 0) listCtx.l10n.eduPerMonth(state.maskedVnd(c.monthlyFee)),
                        ].join(' · '),
                        highlight: split && effectiveKey == 'class:${c.id}'
                            ? HubColors.accent(listCtx, AppTheme.accentIndigo)
                            : null,
                        onTap: split
                            ? () => setState(() => _selectedKey = 'class:${c.id}')
                            : () => _classDetail(listCtx, c),
                        swipeId: 'class-${c.id}',
                        swipeLeft: canEditStudy
                            ? hubSwipeDelete(
                                listCtx,
                                state: state,
                                message: listCtx.l10n.eduClassDeleted,
                                delete: () => state.removeClassSchedule(c.id),
                              )
                            : null,
                      ),
                  ]),
                if (fees.isNotEmpty) ...[
                  HubGap.md,
                  SectionHeader(title: listCtx.l10n.eduFeesTitle),
                  HubGap.xs,
                  HubListGroup(children: [
                    for (final f in fees)
                      Builder(builder: (_) {
                        final d = parseDdMmYyyy(f.dueDate);
                        final left = d == null ? null : daysBetween(today, d);
                        return HubListRow(
                          icon: Icons.payments_outlined,
                          iconColor: f.paid
                              ? HubColors.success(listCtx).fg
                              : (left != null && left < 0
                                  ? HubColors.danger(listCtx).fg
                                  : (left != null && left <= 5 ? HubColors.warning(listCtx).fg : AppTheme.muted(listCtx))),
                          title: '${f.title}${_child.isEmpty ? ' · ${state.spaceMemberNameById(f.personId)}' : ''}',
                          subtitle: [
                            state.maskedVnd(f.amount),
                            f.paid ? listCtx.l10n.eduFeePaidPart : listCtx.l10n.eduFeeDuePart(f.dueDate),
                            if (f.repeat == 'monthly') listCtx.l10n.eduRepeatMonthlyShort,
                            if (f.repeat == 'term') listCtx.l10n.eduRepeatTermShort,
                          ].join(' · '),
                          highlight: split && effectiveKey == 'fee:${f.id}'
                              ? HubColors.accent(listCtx, AppTheme.primaryEmerald)
                              : null,
                          trailing: () {
                            final canPay = state.canPaySchoolFee(f, now: today);
                            final lockedUntilDue = !f.paid &&
                                canEditFinance &&
                                state.isSchoolFeeLockedUntilDueDate(f, now: today);
                            if (canPay) {
                              return HubRowAction(
                                label: listCtx.l10n.commonPaid,
                                onPressed: () {
                                  state.paySchoolFee(f.id);
                                  showHubSnackBar(listCtx, listCtx.l10n.eduAddedToMoney(f.title),
                                      icon: Icons.check_rounded, onUndo: () => state.undoSchoolFee(f.id));
                                },
                              );
                            }
                            if (lockedUntilDue) {
                              final due = parseDdMmYyyy(f.dueDate);
                              final unlockTarget = due != null &&
                                      (f.repeat == 'monthly' || f.repeat == 'term')
                                  ? DateTime(due.year, due.month, 1)
                                  : due;
                              final lockMsg = unlockTarget != null
                                  ? listCtx.l10n.taskLockedUntilDueDate(formatDdMm(unlockTarget))
                                  : listCtx.l10n.taskLockedUntilDueHint;
                              return Tooltip(
                                message: lockMsg,
                                child: IconButton(
                                  icon: Icon(
                                    Icons.lock_outline_rounded,
                                    size: 18,
                                    color: AppTheme.muted(listCtx),
                                  ),
                                  onPressed: () => showHubSnackBar(
                                    listCtx,
                                    lockMsg,
                                    icon: Icons.lock_outline_rounded,
                                  ),
                                ),
                              );
                            }
                            return null;
                          }(),
                          onTap: split
                              ? () => setState(() => _selectedKey = 'fee:${f.id}')
                              : () => _feeDetail(listCtx, f),
                          swipeId: 'fee-${f.id}',
                          swipeLeft: canEditFinance
                              ? hubSwipeDelete(
                                  listCtx,
                                  state: state,
                                  message: listCtx.l10n.eduFeeDeleted,
                                  delete: () => state.removeSchoolFee(f.id),
                                )
                              : null,
                          swipeRight: !state.canPaySchoolFee(f, now: today)
                              ? null
                              : HubRowSwipe(
                                  label: listCtx.l10n.commonPaid,
                                  icon: Icons.check_rounded,
                                  onAction: () {
                                    state.paySchoolFee(f.id);
                                    showHubSnackBar(listCtx, listCtx.l10n.eduAddedToMoney(f.title),
                                        icon: Icons.check_rounded, onUndo: () => state.undoSchoolFee(f.id));
                                  },
                                ),
                        );
                      }),
                  ]),
                ],
                if (!split && childMember != null) ...[
                  HubGap.md,
                  SectionHeader(
                    title: listCtx.l10n.eduResultsTitle,
                    actionLabel: canEditStudy ? context.l10n.eduAddTerm : null,
                    onAction: canEditStudy
                        ? () => showTermResultForm(listCtx, personId: _child)
                        : null,
                  ),
                  HubGap.xs,
                  if (results.isEmpty)
                    Text(listCtx.l10n.eduNoTermResults, style: HubText.bodySmall(listCtx))
                  else ...[
                    if (results.where((r) => r.average > 0).length >= 2) ...[
                      _ProgressChart(results: results.where((r) => r.average > 0).toList()),
                      HubGap.xs,
                    ],
                    HubListGroup(children: [
                      for (final r in results.reversed)
                        HubListRow(
                          icon: Icons.assignment_turned_in_outlined,
                          iconColor: AppTheme.primaryEmerald,
                          title: '${termNameLabel(r.term, context.l10n)} · ${r.schoolYear}',
                          subtitle: [
                            if (r.average > 0) context.l10n.eduAverageValue(_avgText(r.average)),
                            if (r.rating.isNotEmpty) termRatingLabel(r.rating, context.l10n),
                          ].join(' · '),
                          meta: r.note.isEmpty ? null : r.note,
                          onTap: () => _resultDetail(listCtx, r, childMember),
                          swipeId: 'result-${r.id}',
                          swipeLeft: canEditStudy
                              ? hubSwipeDelete(
                                  listCtx,
                                  state: state,
                                  message: listCtx.l10n.eduResultDeleted,
                                  delete: () => state.removeTermResult(r.id),
                                )
                              : null,
                        ),
                    ]),
                  ],
                ],
                if (pastExams.isNotEmpty) ...[
                  HubGap.md,
                  SectionHeader(title: listCtx.l10n.eduExamsDone),
                  HubGap.xs,
                  HubPaged<ExamSchedule>(
                    items: pastExams,
                    builder: (context, visible) => HubListGroup(children: [
                      for (final e in visible)
                        HubListRow(
                          icon: Icons.fact_check_outlined,
                          iconColor: AppTheme.muted(context),
                          title: '${e.title}${_child.isEmpty ? ' · ${e.studentName}' : ''}',
                          subtitle: [e.examDate, if (e.subject.isNotEmpty) e.subject].join(' · '),
                          meta: e.result.isEmpty ? null : listCtx.l10n.eduResultLine(e.result),
                          highlight: split && effectiveKey == 'exam:${e.id}'
                              ? HubColors.accent(context, AppTheme.primaryEmerald)
                              : null,
                          trailing: canEditStudy && e.result.isEmpty
                              ? HubRowAction(label: listCtx.l10n.eduAddResult, onPressed: () => _resultInput(context, e))
                              : null,
                          onTap: split
                              ? () => setState(() => _selectedKey = 'exam:${e.id}')
                              : () => _examDetail(context, e),
                          swipeId: 'exam-${e.id}',
                          swipeLeft: canEditStudy
                              ? hubSwipeDelete(
                                  context,
                                  state: state,
                                  message: context.l10n.eduExamDeleted,
                                  delete: () => state.removeExamSchedule(e.id),
                                )
                              : null,
                        ),
                    ]),
                  ),
                ],
                if (state.isModuleEnabled(OptionalModule.scholarship, AppSpace.clan) &&
                    (childMember == null || awards.isNotEmpty)) ...[
                  HubGap.md,
                  HubListGroup(children: [
                    HubListRow(
                      icon: Icons.emoji_events_outlined,
                      iconColor: AppTheme.primaryAmber,
                      title: childMember == null
                          ? listCtx.l10n.eduClanBoard
                          : listCtx.l10n.eduChildOnBoard(childMember.name, awards.length),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(listCtx).push(HubPageRoute<void>(
                        builder: (_) => Scaffold(
                          backgroundColor: AppTheme.canvasColor(listCtx),
                          appBar: AppBar(title: Text(listCtx.l10n.eduClanAwards)),
                          body: const ScholarshipView(),
                        ),
                      )),
                    ),
                  ]),
                ],
              ],
            ),
            detailPane: isSplit
                ? Builder(
                    builder: (detailCtx) => _buildSplitDetailPane(
                      detailCtx,
                      state,
                      today,
                      effectiveKey,
                      focusMember,
                      exams,
                      events,
                      classes,
                      fees,
                    ),
                  )
                : null,
          ),
        );
      },
    );
  }
}

/// "Nguyễn Minh An" → "An"; "Bé Bắp" stays.
String _shortName(String full) {
  final t = full.trim();
  if (t.toLowerCase().startsWith('bé ')) return t; // l10n-ignore: reads typed name
  final parts = t.split(RegExp(r'\s+'));
  return parts.isEmpty ? t : parts.last;
}

Color _soonColor(BuildContext context, int days) =>
    days <= 3 ? HubColors.warning(context).fg : HubColors.success(context).fg;

String _leftLabel(AppLocalizations t, int days) =>
    days == 0 ? t.commonToday : days == 1 ? t.commonTomorrow : t.commonDaysLeft(days);

// ===========================================================================
// PIECES
// ===========================================================================

class _ProfileCard extends StatelessWidget {
  final SpaceMember member;
  final StudentProfile? profile;
  const _ProfileCard({required this.member, required this.profile});

  @override
  Widget build(BuildContext context) {
    final canEditStudy =
        FamilyHubScope.of(context).canEditStudy(AppSpace.family);
    final p = profile;
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      onTap: canEditStudy
          ? () => showStudentProfileForm(context, member: member)
          : null,
      child: Row(
        children: [
          PersonMonogramAvatar(name: member.name, size: 44),
          HubGap.sm,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(member.name, style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
                Text(
                  p == null || (p.school.isEmpty && p.className.isEmpty)
                      ? context.l10n.eduProfileHint
                      : [
                          if (p.className.isNotEmpty) context.l10n.eduClassLine(p.className),
                          if (p.school.isNotEmpty) p.school,
                        ].join(' · '),
                  style: HubText.bodySmall(context),
                ),
                if (p != null && p.teacherName.isNotEmpty)
                  Text(context.l10n.eduTeacherLine(p.teacherName), style: HubText.caption(context)),
              ],
            ),
          ),
          if (p != null && p.groupLink.isNotEmpty)
            IconButton(
              tooltip: context.l10n.eduOpenClassGroup,
              icon: const Icon(Icons.forum_outlined),
              onPressed: () => launchUrl(Uri.parse(p.groupLink), mode: LaunchMode.externalApplication),
            ),
          if (p != null && p.teacherPhone.isNotEmpty)
            IconButton(
              tooltip: context.l10n.eduCallTeacher,
              icon: const Icon(Icons.call_rounded),
              color: AppTheme.accentText(context, AppTheme.primaryEmerald),
              onPressed: () {
                if (!PlatformCapabilities.canCallPhoneDirect) {
                  showHubSnackBar(
                    context,
                    PlatformCapabilities.directCallPhoneNotice(
                      context.l10n.eduTeacherWho,
                      p.teacherPhone,
                    ),
                    icon: Icons.call_rounded,
                  );
                  return;
                }
                NativeActionsService.dialPhone(p.teacherPhone);
              },
            ),
        ],
      ),
    );
  }
}

/// Averages over the terms, as small bars (out of 10).
class _ProgressChart extends StatelessWidget {
  final List<TermResult> results;
  const _ProgressChart({required this.results});

  @override
  Widget build(BuildContext context) {
    final shown = results.length > 6 ? results.sublist(results.length - 6) : results;
    return SoftSurfaceCard(
      padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.md, HubSpacing.md, HubSpacing.sm),
      child: SizedBox(
        height: 130,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final r in shown)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: HubSpacing.xs),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(_avgText(r.average),
                          style: HubText.caption(context).copyWith(fontWeight: FontWeight.w700)),
                      HubGap.xxs,
                      Container(
                        height: 70 * (r.average.clamp(0, 10) / 10),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryEmerald.withValues(alpha: 0.75),
                          borderRadius: HubRadius.xsAll,
                        ),
                      ),
                      HubGap.xxs,
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${termShortLabel(r.term, context.l10n)} ${r.schoolYear.substring(2, 4)}',
                          style: HubText.caption(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// DETAILS
// ===========================================================================

void _examDetail(BuildContext context, ExamSchedule e) {
  final state = FamilyHubScope.of(context);
  final canEditStudy = state.canEditStudy(AppSpace.family);
  showHubDetailSheet(
    context,
    icon: Icons.edit_note_rounded,
    accent: AppTheme.primaryEmerald,
    title: e.title,
    subtitle: e.studentName,
    lines: [
      HubDetailLine(Icons.event_outlined, context.l10n.eduExamDate, [e.examDate, if (e.time.isNotEmpty) e.time].join(' · ')),
      if (e.subject.isNotEmpty) HubDetailLine(Icons.menu_book_outlined, context.l10n.eduSubject, e.subject),
      if (e.result.isNotEmpty) HubDetailLine(Icons.grade_outlined, context.l10n.eduResult, e.result),
    ],
    note: e.notes.isEmpty ? null : e.notes,
    primaryLabel: !canEditStudy || (parseDdMmYyyy(e.examDate) ?? DateTime(2100)).isAfter(hubToday())
        ? null
        : (e.result.isEmpty ? context.l10n.eduAddResult : context.l10n.eduEditResult),
    primaryIcon: Icons.grade_outlined,
    onPrimary: canEditStudy ? () => _resultInput(context, e) : null,
    onEdit: canEditStudy ? () => showExamForm(context, existing: e) : null,
    onDelete: canEditStudy
        ? () => deleteWithUndo(context,
            state: state, message: context.l10n.eduExamDeleted, delete: () => state.removeExamSchedule(e.id))
        : null,
  );
}

Future<void> _resultInput(BuildContext context, ExamSchedule e) async {
  final state = FamilyHubScope.of(context);
  if (!state.canEditStudy(AppSpace.family)) return;
  final ctrl = TextEditingController(text: e.result);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.l10n.eduResultOf(e.title)),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: ctx.l10n.eduScoreHint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.l10n.commonCancel)),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.l10n.commonSave)),
      ],
    ),
  );
  if (ok == true) state.saveExamResult(e.id, ctrl.text);
}

void _eventDetail(BuildContext context, CustomCalendarEvent ev) {
  final state = FamilyHubScope.of(context);
  final canEditEvents =
      state.canAddCustomEventIn(AppSpace.family) && !state.isSeniorAccount;
  showHubDetailSheet(
    context,
    icon: Icons.school_outlined,
    accent: AppTheme.accentIndigo,
    title: ev.title,
    subtitle: context.l10n.eduSchoolEvent,
    lines: [HubDetailLine(Icons.event_outlined, context.l10n.commonDate, ev.solarDate.formatted)],
    note: ev.note.isEmpty ? null : ev.note,
    onDelete: canEditEvents
        ? () => deleteWithUndo(context,
            state: state, message: context.l10n.commonDeleted, delete: () => state.removeCustomEvent(ev.id))
        : null,
  );
}

void _classDetail(BuildContext context, ClassSchedule c) {
  final state = FamilyHubScope.of(context);
  final canEditStudy = state.canEditStudy(AppSpace.family);
  showHubDetailSheet(
    context,
    icon: Icons.menu_book_outlined,
    accent: AppTheme.accentIndigo,
    title: c.subject,
    subtitle: c.personName,
    lines: [
      HubDetailLine(Icons.event_repeat_outlined, context.l10n.eduSchedule, _classWhen(context.l10n, c)),
      if (c.place.isNotEmpty) HubDetailLine(Icons.place_outlined, context.l10n.eduPlace, c.place),
      if (c.driver.isNotEmpty) HubDetailLine(Icons.directions_car_outlined, context.l10n.eduDriver, c.driver),
      if (c.monthlyFee > 0) HubDetailLine(Icons.payments_outlined, context.l10n.eduFee, context.l10n.eduPerMonth(state.maskedVnd(c.monthlyFee))),
    ],
    onEdit: canEditStudy ? () => showClassForm(context, existing: c) : null,
    onDelete: canEditStudy
        ? () => deleteWithUndo(context,
            state: state, message: context.l10n.eduClassDeleted, delete: () => state.removeClassSchedule(c.id))
        : null,
  );
}

void _feeDetail(BuildContext context, SchoolFee f) {
  final state = FamilyHubScope.of(context);
  final canEditFinance = state.canEditFinance(AppSpace.family);
  final today = dateOnly(hubNow());
  final canPay = state.canPaySchoolFee(f, now: today);
  final lockedUntilDue = !f.paid &&
      canEditFinance &&
      state.isSchoolFeeLockedUntilDueDate(f, now: today);
  final due = parseDdMmYyyy(f.dueDate);
  final unlockTarget = due != null && (f.repeat == 'monthly' || f.repeat == 'term')
      ? DateTime(due.year, due.month, 1)
      : due;
  showHubDetailSheet(
    context,
    icon: Icons.payments_outlined,
    accent: AppTheme.primaryEmerald,
    title: f.title,
    subtitle: state.spaceMemberNameById(f.personId),
    lines: [
      HubDetailLine(Icons.payments_outlined, context.l10n.commonAmount, state.maskedVnd(f.amount)),
      HubDetailLine(Icons.event_outlined, f.paid ? context.l10n.commonPaid : context.l10n.eduDueDate, f.dueDate),
      HubDetailLine(Icons.event_repeat_outlined, context.l10n.eduRepeat, _feeRepeatLabel(context.l10n, f.repeat)),
      if (lockedUntilDue)
        HubDetailLine(
          Icons.lock_outline_rounded,
          context.l10n.taskGroupUpcoming,
          unlockTarget != null
              ? context.l10n.taskLockedUntilDueDate(formatDdMm(unlockTarget))
              : context.l10n.taskLockedUntilDueHint,
        ),
    ],
    primaryLabel: canPay ? context.l10n.eduPaidToMoney : null,
    primaryIcon: Icons.check_rounded,
    onPrimary: canPay
        ? () {
            state.paySchoolFee(f.id);
            showHubSnackBar(context, context.l10n.eduAddedToMoney(f.title),
                icon: Icons.check_rounded, onUndo: () => state.undoSchoolFee(f.id));
          }
        : null,
    onEdit: canEditFinance ? () => showFeeForm(context, existing: f) : null,
    onDelete: canEditFinance
        ? () => deleteWithUndo(context,
            state: state, message: context.l10n.eduFeeDeleted, delete: () => state.removeSchoolFee(f.id))
        : null,
  );
}

void _resultDetail(BuildContext context, TermResult r, SpaceMember child) {
  final state = FamilyHubScope.of(context);
  final canEditStudy = state.canEditStudy(AppSpace.family);
  // Chỉ gửi được khi ban khuyến học đang mở đợt, còn hạn và người dùng có quyền nộp.
  final canSend = state.hasClan &&
      state.isModuleEnabled(OptionalModule.scholarship, AppSpace.clan) &&
      state.canSubmitScholarship &&
      state.scholarshipSubmitClosedReason() == null;
  showHubDetailSheet(
    context,
    icon: Icons.assignment_turned_in_outlined,
    accent: AppTheme.primaryEmerald,
    title: '${termNameLabel(r.term, context.l10n)} · ${r.schoolYear}',
    subtitle: child.name,
    lines: [
      if (r.average > 0)
        HubDetailLine(Icons.grade_outlined, context.l10n.eduAverage, _avgText(r.average)),
      if (r.rating.isNotEmpty)
        HubDetailLine(Icons.workspace_premium_outlined, context.l10n.eduRating, termRatingLabel(r.rating, context.l10n)),
      if (r.photoPath != null)
        HubDetailLine(Icons.image_outlined, context.l10n.eduReportPhoto, context.l10n.commonHasPhoto),
    ],
    note: r.note.isEmpty ? null : r.note,
    primaryLabel: canSend ? context.l10n.eduSendToBoard : null,
    primaryIcon: Icons.emoji_events_outlined,
    onPrimary: canSend
        ? () => showScholarshipSubmitForm(context,
            personId: child.effectivePersonId,
            personName: child.name,
            photoPath: r.photoPath)
        : null,
    secondaryLabel: r.photoPath == null ? null : context.l10n.commonViewPhoto,
    secondaryIcon: Icons.image_outlined,
    onSecondary: r.photoPath == null
        ? null
        : () => showDialog<void>(
              context: context,
              builder: (_) => Dialog(
                child: HubRemoteImage(
                  pathOrRef: r.photoPath,
                  fit: BoxFit.contain,
                  fallback: Padding(
                    padding: const EdgeInsets.all(HubSpacing.lg),
                    child: Text(context.l10n.commonCannotOpenImage),
                  ),
                ),
              ),
            ),
    onEdit: canEditStudy ? () => showTermResultForm(context, personId: r.personId, existing: r) : null,
    onDelete: canEditStudy
        ? () => deleteWithUndo(context,
            state: state, message: context.l10n.eduResultDeleted, delete: () => state.removeTermResult(r.id))
        : null,
  );
}

// ===========================================================================
// FORMS
// ===========================================================================

Future<void> _addMenu(BuildContext context, String child) async {
  final state = FamilyHubScope.of(context);
  final canEditStudy = state.canEditStudy(AppSpace.family);
  final canEditFinance = state.canEditFinance(AppSpace.family);
  final canEditEvents =
      state.canAddCustomEventIn(AppSpace.family) && !state.isSeniorAccount;
  final options = [
    if (canEditStudy) ...[
      HubSelectOption(value: 'exam', label: context.l10n.eduExam, icon: Icons.edit_note_rounded),
      HubSelectOption(value: 'class', label: context.l10n.eduExtraClass, icon: Icons.menu_book_outlined),
    ],
    if (canEditFinance)
      HubSelectOption(value: 'fee', label: context.l10n.eduFeeOrPayment, icon: Icons.payments_outlined),
    if (canEditEvents)
      HubSelectOption(
          value: 'event',
          label: context.l10n.eduSchoolEvent,
          subtitle: context.l10n.eduSchoolEventHint,
          icon: Icons.school_outlined),
    if (canEditStudy)
      HubSelectOption(value: 'result', label: context.l10n.eduTermResult, icon: Icons.assignment_turned_in_outlined),
  ];
  if (options.isEmpty) return;
  final pick = await showHubSelectSheet<String>(
    context: context,
    title: context.l10n.commonAdd,
    selectedValue: null,
    searchable: false,
    options: options,
  );
  if (pick?.value == null || !context.mounted) return;
  switch (pick!.value) {
    case 'exam':
      showExamForm(context, personId: child);
    case 'class':
      showClassForm(context, personId: child);
    case 'fee':
      showFeeForm(context, personId: child);
    case 'event':
      showSchoolEventForm(context);
    case 'result':
      showTermResultForm(context, personId: child);
  }
}

Widget _childPicker(BuildContext context, FamilyHubState state, List<String> ids, String fallback, StateSetter setForm,
        void Function(List<String> ids, String name) onPicked) =>
    HubMemberPicker(
      state: state,
      space: AppSpace.family,
      label: context.l10n.eduWhichChild,
      includeClanRelatives: false,
      selectedIds: ids,
      fallbackSelectedText: fallback,
      onSelected: (picked) => setForm(() => onPicked(
            picked.map((c) => c.id).toList(),
            picked.isEmpty ? '' : picked.first.name,
          )),
    );

Future<void> showStudentProfileForm(BuildContext context, {required SpaceMember member}) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditStudy(AppSpace.family)) return Future.value();
  final p = state.studentProfileFor(member.id);
  final school = TextEditingController(text: p?.school ?? '');
  final cls = TextEditingController(text: p?.className ?? '');
  final teacher = TextEditingController(text: p?.teacherName ?? '');
  final phone = TextEditingController(text: p?.teacherPhone ?? '');
  final link = TextEditingController(text: p?.groupLink ?? '');
  return openFullScreenForm(
    context: context,
    title: context.l10n.eduProfileTitle,
    onSave: (_, __) {
      state.saveStudentProfile(StudentProfile(
        personId: member.id,
        school: school.text.trim(),
        className: cls.text.trim(),
        teacherName: teacher.text.trim(),
        teacherPhone: phone.text.trim(),
        groupLink: link.text.trim(),
      ));
      return true;
    },
    builder: (ctx, _) => [
      HubFormSection(
        title: member.name,
        children: [
          TextField(controller: school, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: ctx.l10n.eduSchool)),
          HubGap.sm,
          TextField(controller: cls, decoration: InputDecoration(labelText: ctx.l10n.eduClass)),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: ctx.l10n.eduTeacherTitle,
        children: [
          TextField(controller: teacher, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: ctx.l10n.commonName)),
          HubGap.sm,
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: ctx.l10n.commonPhoneNumber)),
          HubGap.sm,
          TextField(
            controller: link,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(labelText: ctx.l10n.eduGroupLink),
          ),
        ],
      ),
    ],
  );
}

Future<void> showExamForm(BuildContext context, {ExamSchedule? existing, String personId = ''}) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditStudy(AppSpace.family)) return Future.value();
  var ids = <String>[...?existing?.memberIds, if (existing == null && personId.isNotEmpty) personId];
  var name = existing?.studentName ?? (personId.isEmpty ? '' : state.spaceMemberNameById(personId));
  final title = TextEditingController(text: existing?.title ?? '');
  final subject = TextEditingController(text: existing?.subject ?? '');
  final notes = TextEditingController(text: existing?.notes ?? '');
  var date = existing?.examDate ?? '';
  var time = existing?.time ?? '';
  return openFullScreenForm(
    context: context,
    title: existing == null ? context.l10n.eduAddExam : context.l10n.eduEditExam,
    onSave: (pageCtx, _) {
      if (ids.isEmpty || title.text.trim().isEmpty || date.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.eduExamNeeds);
        return false;
      }
      final e = (existing ??
              ExamSchedule(
                id: state.newUniqueId(
                  'ex',
                  state.examSchedules.map((x) => x.id),
                ),
                studentName: name,
                title: '',
                examDate: date,
              ))
          .copyWith(
        studentName: state.resolveMemberName(ids.first, name),
        memberIds: ids,
        title: title.text.trim(),
        subject: subject.text.trim(),
        examDate: date,
        time: time,
        notes: notes.text.trim(),
        spaceOwner: AppSpace.family,
      );
      if (existing == null) {
        state.addExamSchedule(e);
      } else {
        state.updateExamSchedule(e);
      }
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.eduExam,
        children: [
          _childPicker(ctx, state, ids, name, setForm, (i, n) {
            ids = i;
            name = n;
          }),
          HubGap.sm,
          TextField(controller: title, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: ctx.l10n.eduExamName)),
          HubGap.sm,
          TextField(controller: subject, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: ctx.l10n.eduSubject)),
          HubGap.sm,
          HubDatePickerField(label: ctx.l10n.eduExamDate, value: date, onChanged: (x) => setForm(() => date = x)),
          HubGap.sm,
          HubTimePickerField(label: ctx.l10n.eduExamTime, value: time, allowClear: true, onChanged: (x) => setForm(() => time = x)),
          HubGap.sm,
          TextField(controller: notes, minLines: 2, maxLines: 4, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: ctx.l10n.eduStudyNotes, alignLabelWithHint: true)),
        ],
      ),
    ],
  );
}

Future<void> showClassForm(BuildContext context, {ClassSchedule? existing, String personId = ''}) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditStudy(AppSpace.family)) return Future.value();
  var ids = <String>[if (existing != null && existing.personId.isNotEmpty) existing.personId, if (existing == null && personId.isNotEmpty) personId];
  var name = existing?.personName ?? (personId.isEmpty ? '' : state.spaceMemberNameById(personId));
  var driverIds = <String>[if (existing != null && existing.driverId.isNotEmpty) existing.driverId];
  var driver = existing?.driver ?? '';
  final subject = TextEditingController(text: existing?.subject ?? '');
  final place = TextEditingController(text: existing?.place ?? '');
  final fee = TextEditingController(text: (existing?.monthlyFee ?? 0) > 0 ? '${existing!.monthlyFee}' : '');
  var days = <int>{...?existing?.weekdays};
  var time = existing?.time ?? '';
  return openFullScreenForm(
    context: context,
    title: existing == null ? context.l10n.eduAddClass : context.l10n.eduEditClass,
    onSave: (pageCtx, _) {
      if (ids.isEmpty || subject.text.trim().isEmpty || days.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.eduClassNeeds);
        return false;
      }
      state.saveClassSchedule(ClassSchedule(
        id: existing?.id ??
            state.newUniqueId('cls', state.classSchedules.map((x) => x.id)),
        personId: ids.first,
        personName: state.resolveMemberName(ids.first, name),
        subject: subject.text.trim(),
        weekdays: days.toList()..sort(),
        time: time,
        place: place.text.trim(),
        driver: driverIds.isEmpty ? '' : state.resolveMemberName(driverIds.first, driver),
        driverId: driverIds.isEmpty ? '' : driverIds.first,
        monthlyFee: parseMoney(fee.text),
      ));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.eduClassSection,
        children: [
          _childPicker(ctx, state, ids, name, setForm, (i, n) {
            ids = i;
            name = n;
          }),
          HubGap.sm,
          TextField(controller: subject, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: ctx.l10n.eduClassSubject)),
          HubGap.sm,
          Text(ctx.l10n.eduClassDays, style: HubText.label(ctx)),
          HubGap.xxs,
          Wrap(
            spacing: HubSpacing.xs,
            runSpacing: HubSpacing.xs,
            children: [
              for (var d = DateTime.monday; d <= DateTime.sunday; d++)
                FilterChip(
                  label: Text(weekdayShortName(d, ctx.l10n)),
                  selected: days.contains(d),
                  showCheckmark: false,
                  onSelected: (on) => setForm(() => on ? days.add(d) : days.remove(d)),
                ),
            ],
          ),
          HubGap.sm,
          HubTimePickerField(label: ctx.l10n.eduClassTime, value: time, allowClear: true, onChanged: (x) => setForm(() => time = x)),
          HubGap.sm,
          TextField(controller: place, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: ctx.l10n.eduPlace)),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: ctx.l10n.eduDriverFeeTitle,
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.family,
            label: ctx.l10n.eduWhoDrives,
            helperText: ctx.l10n.eduDriverHelper,
            includeClanRelatives: false,
            allowClear: true,
            selectedIds: driverIds,
            fallbackSelectedText: driver,
            onSelected: (picked) => setForm(() {
              driverIds = picked.map((c) => c.id).toList();
              driver = picked.isEmpty ? '' : picked.first.name;
            }),
          ),
          HubGap.sm,
          TextField(controller: fee, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: ctx.l10n.eduMonthlyFee, suffixText: vndSign)),
        ],
      ),
    ],
  );
}

Future<void> showFeeForm(BuildContext context, {SchoolFee? existing, String personId = ''}) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditFinance(AppSpace.family)) return Future.value();
  var ids = <String>[if (existing != null) existing.personId, if (existing == null && personId.isNotEmpty) personId];
  var name = existing == null ? (personId.isEmpty ? '' : state.spaceMemberNameById(personId)) : state.spaceMemberNameById(existing.personId);
  final title = TextEditingController(text: existing?.title ?? '');
  final amount = TextEditingController(text: (existing?.amount ?? 0) > 0 ? '${existing!.amount}' : '');
  var due = existing?.dueDate ?? '';
  var repeat = existing?.repeat ?? 'once';
  return openFullScreenForm(
    context: context,
    title: existing == null ? context.l10n.eduAddFee : context.l10n.eduEditFee,
    onSave: (pageCtx, _) {
      if (ids.isEmpty || title.text.trim().isEmpty || parseMoney(amount.text) <= 0 || due.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.eduFeeNeeds);
        return false;
      }
      state.saveSchoolFee(SchoolFee(
        id: existing?.id ??
            state.newUniqueId('sf', state.schoolFeesFor().map((x) => x.id)),
        personId: ids.first,
        title: title.text.trim(),
        amount: parseMoney(amount.text),
        dueDate: due,
        repeat: repeat,
        paid: existing?.paid ?? false,
        prevDueDate: existing?.prevDueDate ?? '',
        lastExpenseId: existing?.lastExpenseId ?? '',
        lastPaidOn: existing?.lastPaidOn ?? '',
      ));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.eduFeeSection,
        children: [
          _childPicker(ctx, state, ids, name, setForm, (i, n) {
            ids = i;
            name = n;
          }),
          HubGap.sm,
          TextField(controller: title, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: ctx.l10n.eduFeeName)),
          HubGap.sm,
          TextField(controller: amount, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: ctx.l10n.commonAmount, suffixText: vndSign)),
          HubGap.sm,
          HubDatePickerField(label: ctx.l10n.eduDueDate, value: due, onChanged: (x) => setForm(() => due = x)),
          HubGap.sm,
          HubChoiceChips<String>(
            label: ctx.l10n.eduRepeat,
            value: repeat,
            options: [
              for (final r in const ['once', 'monthly', 'term'])
                HubSelectOption(value: r, label: _feeRepeatLabel(ctx.l10n, r)),
            ],
            onChanged: (x) => setForm(() => repeat = x),
          ),
        ],
      ),
    ],
  );
}

Future<void> showSchoolEventForm(BuildContext context) {
  final state = FamilyHubScope.of(context);
  if (!state.canAddCustomEventIn(AppSpace.family) || state.isSeniorAccount) {
    return Future.value();
  }
  final title = TextEditingController();
  final note = TextEditingController();
  var date = '';
  return openFullScreenForm(
    context: context,
    title: context.l10n.eduSchoolEvent,
    onSave: (pageCtx, _) {
      final d = parseDdMmYyyy(date);
      if (title.text.trim().isEmpty || d == null) {
        showHubSnackBar(pageCtx, pageCtx.l10n.eduEventNeeds);
        return false;
      }
      final solar = SolarDate(day: d.day, month: d.month, year: d.year);
      final lunar = VietnameseLunarCalendar.solarToLunar(solar);
      state.addCustomEvent(CustomCalendarEvent(
        id: state.newUniqueId('ev', state.customEvents.map((e) => e.id)),
        title: title.text.trim(),
        solarDate: solar,
        lunarLabel: '${lunar.day}/${lunar.month}',
        branch: schoolEventBranch,
        note: note.text.trim(),
        spaceOwner: AppSpace.family,
      ));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.eduEventSection,
        children: [
          TextField(controller: title, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: ctx.l10n.eduEventName)),
          HubGap.sm,
          HubDatePickerField(label: ctx.l10n.commonDate, value: date, onChanged: (x) => setForm(() => date = x)),
          HubGap.sm,
          TextField(controller: note, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: ctx.l10n.eduEventNote)),
        ],
      ),
    ],
  );
}

Future<void> showTermResultForm(BuildContext context, {String personId = '', TermResult? existing}) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditStudy(AppSpace.family)) return Future.value();
  final resultId = existing?.id ??
      state.newUniqueId(
        'tr',
        personId.isEmpty
            ? const <String>[]
            : state.termResultsFor(personId).map((x) => x.id),
      );
  var ids = <String>[if (existing != null) existing.personId, if (existing == null && personId.isNotEmpty) personId];
  var name = ids.isEmpty ? '' : state.spaceMemberNameById(ids.first);
  final thisYear = schoolYearOf(hubNow());
  final y0 = int.parse(thisYear.substring(0, 4));
  final years = [for (var y = y0; y >= y0 - 4; y--) '$y–${y + 1}'];
  var year = existing?.schoolYear ?? thisYear;
  if (!years.contains(year)) years.add(year);
  var term = existing?.term ?? termNames.first;
  var rating = existing?.rating ?? '';
  final avg = TextEditingController(
      text: (existing?.average ?? 0) > 0 ? _avgText(existing!.average) : '');
  final note = TextEditingController(text: existing?.note ?? '');
  String? photo = existing?.photoPath;
  return openFullScreenForm(
    context: context,
    title: existing == null ? context.l10n.eduTermResult : context.l10n.eduEditResult,
    onSave: (pageCtx, _) {
      if (ids.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.eduPickChild);
        return false;
      }
      final a = double.tryParse(avg.text.trim().replaceAll(',', '.')) ?? 0;
      final saved = state.saveTermResult(TermResult(
        id: resultId,
        personId: ids.first,
        schoolYear: year,
        term: term,
        average: a.clamp(0, 10).toDouble(),
        rating: rating,
        note: note.text.trim(),
        photoPath: photo,
      ));
      if (!saved) {
        showHubSnackBar(pageCtx, pageCtx.l10n.eduResultExists(termNameLabel(term, pageCtx.l10n), year));
        return false;
      }
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.eduTermSection,
        children: [
          _childPicker(ctx, state, ids, name, setForm, (i, n) {
            ids = i;
            name = n;
          }),
          HubGap.sm,
          HubSelectField<String>(
            label: ctx.l10n.commonSchoolYear,
            value: year,
            searchable: false,
            options: [for (final y in years) HubSelectOption(value: y, label: y)],
            onChanged: (x) => setForm(() => year = x ?? year),
          ),
          HubGap.sm,
          HubChoiceChips<String>(
            label: ctx.l10n.eduTerm,
            value: term,
            options: [for (final t in termNames) HubSelectOption(value: t, label: termNameLabel(t, ctx.l10n))],
            onChanged: (x) => setForm(() => term = x),
          ),
          HubGap.sm,
          TextField(controller: avg, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: ctx.l10n.eduAverageField)),
          HubGap.sm,
          HubChoiceChips<String>(
            label: ctx.l10n.eduRating,
            value: rating,
            options: [for (final r in termRatings) HubSelectOption(value: r, label: termRatingLabel(r, ctx.l10n))],
            onChanged: (x) => setForm(() => rating = x),
          ),
          HubGap.sm,
          TextField(controller: note, minLines: 2, maxLines: 4, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: ctx.l10n.eduResultNote, alignLabelWithHint: true)),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: ctx.l10n.eduReportPhotoTitle,
        children: [
          if (photo != null) ...[
            HubRemoteImage(
              pathOrRef: photo,
              height: 140,
              fit: BoxFit.cover,
              borderRadius: HubRadius.mdAll,
              fallback: const SizedBox(height: 40),
            ),
            TextButton(onPressed: () => setForm(() => photo = null), child: Text(ctx.l10n.commonRemovePhoto)),
          ],
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(ctx.l10n.commonTakePhoto),
                onPressed: () async {
                  final ref = await MediaPickHelper.pickAndStageImage(
                    ctx,
                    state: state,
                    source: ImageSource.camera,
                    spaceScope: 'family',
                    spaceId: state.cloudFamilyId,
                    category: 'education',
                    recordId: resultId,
                    fieldName: 'photoPath',
                  );
                  if (ref != null) setForm(() => photo = ref);
                },
              ),
            ),
            HubGap.xs,
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(ctx.l10n.commonChoosePhoto),
                onPressed: () async {
                  final ref = await MediaPickHelper.pickAndStageImage(
                    ctx,
                    state: state,
                    source: ImageSource.gallery,
                    spaceScope: 'family',
                    spaceId: state.cloudFamilyId,
                    category: 'education',
                    recordId: resultId,
                    fieldName: 'photoPath',
                  );
                  if (ref != null) setForm(() => photo = ref);
                },
              ),
            ),
          ]),
        ],
      ),
    ],
  );
}
