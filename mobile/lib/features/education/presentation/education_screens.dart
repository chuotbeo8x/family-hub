import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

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

// Học tập (Gia đình): pick a child, see the school card (class, homeroom
// teacher, class group), what is coming (exams, school events), extra
// classes and who takes them, fees to pay (into Thu chi), term results
// with a small progress chart, past exams with their results, and a way
// to send a certificate up to the clan's golden board.

int _digits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
String _vnd(FamilyHubState s, int v) => s.maskMoney('${formatVndDigits(v)} đ');
DateTime _today() {
  final n = hubNow();
  return DateTime(n.year, n.month, n.day);
}

bool _isFor(List<String> ids, String name, String child, FamilyHubState s) =>
    ids.contains(child) || (ids.isEmpty && name == s.spaceMemberNameById(child));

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
      final found = kids.where((k) => k.id == personId).firstOrNull;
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
                      label: hubButtonLabel('Sửa'),
                      onPressed: onEdit,
                    ),
                  ),
                if (onEdit != null && onDelete != null) HubGap.xs,
                if (onDelete != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      style: hubDangerOutlinedStyle(context),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: hubButtonLabel('Xoá'),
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
    if (key.startsWith('exam:')) {
      final id = key.substring(5);
      final e = allExams.where((x) => x.id == id).firstOrNull;
      if (e == null) return null;
      final past = !(FamilyHubState.parseDdMmYyyy(e.examDate) ?? DateTime(2100)).isAfter(today);
      return _detailCard(
        context,
        icon: Icons.edit_note_rounded,
        accent: AppTheme.primaryEmerald,
        title: e.title,
        subtitle: e.studentName,
        lines: [
          HubDetailLine(Icons.event_outlined, 'Ngày thi', [e.examDate, if (e.time.isNotEmpty) e.time].join(' · ')),
          if (e.subject.isNotEmpty) HubDetailLine(Icons.menu_book_outlined, 'Môn', e.subject),
          if (e.result.isNotEmpty) HubDetailLine(Icons.grade_outlined, 'Kết quả', e.result),
        ],
        note: e.notes.isEmpty ? null : e.notes,
        primaryLabel: past ? (e.result.isEmpty ? 'Ghi kết quả' : 'Sửa kết quả') : null,
        primaryIcon: Icons.grade_outlined,
        onPrimary: past ? () => _resultInput(context, e) : null,
        onEdit: () => showExamForm(context, existing: e),
        onDelete: () => deleteWithUndo(
          context,
          state: state,
          message: 'Đã xoá kỳ thi.',
          delete: () => state.removeExamSchedule(e.id),
        ),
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
        subtitle: 'Việc của trường',
        lines: [HubDetailLine(Icons.event_outlined, 'Ngày', ev.solarDate.formatted)],
        note: ev.note.isEmpty ? null : ev.note,
        onDelete: () => deleteWithUndo(
          context,
          state: state,
          message: 'Đã xoá.',
          delete: () => state.removeCustomEvent(ev.id),
        ),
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
          HubDetailLine(Icons.event_repeat_outlined, 'Lịch', '${c.daysLabel}${c.time.isEmpty ? '' : ' lúc ${c.time}'}'),
          if (c.place.isNotEmpty) HubDetailLine(Icons.place_outlined, 'Nơi học', c.place),
          if (c.driver.isNotEmpty) HubDetailLine(Icons.directions_car_outlined, 'Đưa đón', c.driver),
          if (c.monthlyFee > 0) HubDetailLine(Icons.payments_outlined, 'Học phí', '${_vnd(state, c.monthlyFee)}/tháng'),
        ],
        onEdit: () => showClassForm(context, existing: c),
        onDelete: () => deleteWithUndo(
          context,
          state: state,
          message: 'Đã xoá lịch học.',
          delete: () => state.removeClassSchedule(c.id),
        ),
      );
    }
    if (key.startsWith('fee:')) {
      final id = key.substring(4);
      final f = fees.where((x) => x.id == id).firstOrNull;
      if (f == null) return null;
      return _detailCard(
        context,
        icon: Icons.payments_outlined,
        accent: AppTheme.primaryEmerald,
        title: f.title,
        subtitle: state.spaceMemberNameById(f.personId),
        lines: [
          HubDetailLine(Icons.payments_outlined, 'Số tiền', _vnd(state, f.amount)),
          HubDetailLine(Icons.event_outlined, f.paid ? 'Đã đóng' : 'Hạn đóng', f.dueDate),
          HubDetailLine(
            Icons.event_repeat_outlined,
            'Lặp lại',
            f.repeat == 'monthly' ? 'Hằng tháng' : f.repeat == 'term' ? 'Mỗi học kỳ' : 'Một lần',
          ),
        ],
        primaryLabel: f.paid ? null : 'Đã đóng, ghi vào Thu chi',
        primaryIcon: Icons.check_rounded,
        onPrimary: f.paid
            ? null
            : () {
                state.paySchoolFee(f.id);
                showHubSnackBar(
                  context,
                  'Đã ghi ${f.title} vào Thu chi.',
                  icon: Icons.check_rounded,
                  onUndo: () => state.undoSchoolFee(f.id),
                );
              },
        onEdit: () => showFeeForm(context, existing: f),
        onDelete: () => deleteWithUndo(
          context,
          state: state,
          message: 'Đã xoá khoản đóng.',
          delete: () => state.removeSchoolFee(f.id),
        ),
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
      return HubEmptyState(
        icon: Icons.school_outlined,
        color: AppTheme.primaryEmerald,
        title: 'Chưa có dữ liệu học tập',
        subtitle: 'Thêm lịch thi, lịch học thêm hoặc học phí để theo dõi.',
        actionLabel: 'Thêm',
        onAction: () => _addMenu(context, _child),
      );
    }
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
            title: 'Hồ sơ & tiến độ · ${focusMember.name}',
            actionLabel: '+ Học kỳ',
            onAction: () => showTermResultForm(context, personId: focusMember.id),
          ),
          HubGap.xs,
          _ProfileCard(member: focusMember, profile: focusProfile),
          if (avgResults.length >= 2) ...[
            HubGap.sm,
            _ProgressChart(results: avgResults),
          ],
          HubGap.sm,
          if (focusResults.isEmpty)
            Text('Chưa ghi kết quả học kỳ nào.', style: HubText.bodySmall(context))
          else
            HubListGroup(children: [
              for (final r in focusResults.reversed)
                HubListRow(
                  icon: Icons.assignment_turned_in_outlined,
                  iconColor: AppTheme.primaryEmerald,
                  title: '${r.term} · ${r.schoolYear}',
                  subtitle: [
                    if (r.average > 0) 'Trung bình ${r.average.toStringAsFixed(1).replaceAll('.', ',')}',
                    if (r.rating.isNotEmpty) r.rating,
                  ].join(' · '),
                  meta: r.note.isEmpty ? null : r.note,
                  onTap: () => _resultDetail(context, r, focusMember),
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
    final today = _today();
    bool mine(List<String> ids, String name) => _child.isEmpty || _isFor(ids, name, _child, state);

    final exams = state.examsForSpace(AppSpace.family).where((e) => mine(e.memberIds, e.studentName)).toList();
    DateTime examDay(ExamSchedule e) => FamilyHubState.parseDdMmYyyy(e.examDate) ?? DateTime(2100);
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
        final showFab = !widget.embedded && !isWide;
        final showInlineAdd = widget.embedded || isWide;

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: showFab
              ? FloatingActionButton.extended(
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Thêm'),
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
                      label: hubButtonLabel('Thêm'),
                      onPressed: () => _addMenu(listCtx, _child),
                    ),
                  ),
                  HubGap.sm,
                ],
                if (kids.length > 1)
                  HubChoiceChips<String>(
                    label: 'Con',
                    value: _child,
                    options: [
                      const HubSelectOption(value: '', label: 'Tất cả'),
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
                  const SectionHeader(title: 'Sắp tới'),
                  HubGap.xs,
                  HubListGroup(children: [
                    for (final e in upcomingExams)
                      HubListRow(
                        icon: Icons.edit_note_rounded,
                        iconColor: _soonColor(listCtx, examDay(e).difference(today).inDays),
                        title: '${e.title}${_child.isEmpty ? ' · ${e.studentName}' : ''}',
                        subtitle: [
                          e.examDate,
                          if (e.time.isNotEmpty) e.time,
                          if (e.subject.isNotEmpty) e.subject,
                        ].join(' · '),
                        meta: _leftLabel(examDay(e).difference(today).inDays),
                        highlight: split && effectiveKey == 'exam:${e.id}'
                            ? HubColors.accent(listCtx, AppTheme.primaryEmerald)
                            : null,
                        onTap: split
                            ? () => setState(() => _selectedKey = 'exam:${e.id}')
                            : () => _examDetail(listCtx, e),
                      ),
                    for (final ev in events)
                      HubListRow(
                        icon: Icons.school_outlined,
                        iconColor: _soonColor(listCtx, ev.solarDate.toDateTime().difference(today).inDays),
                        title: ev.title,
                        subtitle: [ev.solarDate.formatted, if (ev.note.isNotEmpty) ev.note].join(' · '),
                        meta: _leftLabel(ev.solarDate.toDateTime().difference(today).inDays),
                        highlight: split && effectiveKey == 'event:${ev.id}'
                            ? HubColors.accent(listCtx, AppTheme.accentIndigo)
                            : null,
                        onTap: split
                            ? () => setState(() => _selectedKey = 'event:${ev.id}')
                            : () => _eventDetail(listCtx, ev),
                      ),
                  ]),
                ],
                HubGap.md,
                const SectionHeader(title: 'Học thêm và đưa đón'),
                HubGap.xs,
                if (classes.isEmpty)
                  Text('Chưa có lịch học thêm.', style: HubText.bodySmall(listCtx))
                else
                  HubListGroup(children: [
                    for (final c in classes)
                      HubListRow(
                        icon: Icons.menu_book_outlined,
                        iconColor: AppTheme.accentIndigo,
                        title: '${c.subject}${_child.isEmpty ? ' · ${c.personName}' : ''}',
                        subtitle: [
                          c.daysLabel,
                          if (c.time.isNotEmpty) c.time,
                          if (c.place.isNotEmpty) c.place,
                        ].join(' · '),
                        meta: [
                          if (c.driver.isNotEmpty) 'Đưa đón: ${c.driver}',
                          if (c.monthlyFee > 0) '${_vnd(state, c.monthlyFee)}/tháng',
                        ].join(' · '),
                        highlight: split && effectiveKey == 'class:${c.id}'
                            ? HubColors.accent(listCtx, AppTheme.accentIndigo)
                            : null,
                        onTap: split
                            ? () => setState(() => _selectedKey = 'class:${c.id}')
                            : () => _classDetail(listCtx, c),
                      ),
                  ]),
                if (fees.isNotEmpty) ...[
                  HubGap.md,
                  const SectionHeader(title: 'Học phí và khoản đóng'),
                  HubGap.xs,
                  HubListGroup(children: [
                    for (final f in fees)
                      Builder(builder: (_) {
                        final d = FamilyHubState.parseDdMmYyyy(f.dueDate);
                        final left = d?.difference(today).inDays;
                        return HubListRow(
                          icon: Icons.payments_outlined,
                          iconColor: f.paid
                              ? HubColors.success(listCtx).fg
                              : (left != null && left < 0
                                  ? HubColors.danger(listCtx).fg
                                  : (left != null && left <= 5 ? HubColors.warning(listCtx).fg : AppTheme.muted(listCtx))),
                          title: '${f.title}${_child.isEmpty ? ' · ${state.spaceMemberNameById(f.personId)}' : ''}',
                          subtitle: '${_vnd(state, f.amount)} · ${f.paid ? 'đã đóng' : 'hạn ${f.dueDate}'}'
                              '${f.repeat == 'monthly' ? ' · hằng tháng' : f.repeat == 'term' ? ' · mỗi kỳ' : ''}',
                          highlight: split && effectiveKey == 'fee:${f.id}'
                              ? HubColors.accent(listCtx, AppTheme.primaryEmerald)
                              : null,
                          trailing: f.paid
                              ? null
                              : HubRowAction(
                                  label: 'Đã đóng',
                                  onPressed: () {
                                    state.paySchoolFee(f.id);
                                    showHubSnackBar(listCtx, 'Đã ghi ${f.title} vào Thu chi.',
                                        icon: Icons.check_rounded, onUndo: () => state.undoSchoolFee(f.id));
                                  },
                                ),
                          onTap: split
                              ? () => setState(() => _selectedKey = 'fee:${f.id}')
                              : () => _feeDetail(listCtx, f),
                        );
                      }),
                  ]),
                ],
                if (!split && childMember != null) ...[
                  HubGap.md,
                  SectionHeader(
                    title: 'Kết quả học tập',
                    actionLabel: '+ Học kỳ',
                    onAction: () => showTermResultForm(listCtx, personId: _child),
                  ),
                  HubGap.xs,
                  if (results.isEmpty)
                    Text('Chưa ghi kết quả học kỳ nào.', style: HubText.bodySmall(listCtx))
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
                          title: '${r.term} · ${r.schoolYear}',
                          subtitle: [
                            if (r.average > 0) 'Trung bình ${r.average.toStringAsFixed(1).replaceAll('.', ',')}',
                            if (r.rating.isNotEmpty) r.rating,
                          ].join(' · '),
                          meta: r.note.isEmpty ? null : r.note,
                          onTap: () => _resultDetail(listCtx, r, childMember),
                        ),
                    ]),
                  ],
                ],
                if (pastExams.isNotEmpty) ...[
                  HubGap.md,
                  const SectionHeader(title: 'Đã thi'),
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
                          meta: e.result.isEmpty ? null : 'Kết quả: ${e.result}',
                          highlight: split && effectiveKey == 'exam:${e.id}'
                              ? HubColors.accent(context, AppTheme.primaryEmerald)
                              : null,
                          trailing: e.result.isEmpty
                              ? HubRowAction(label: 'Ghi kết quả', onPressed: () => _resultInput(context, e))
                              : null,
                          onTap: split
                              ? () => setState(() => _selectedKey = 'exam:${e.id}')
                              : () => _examDetail(context, e),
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
                          ? 'Bảng vàng khuyến học dòng họ'
                          : 'Thành tích của ${childMember.name} trên Bảng vàng dòng họ (${awards.length})',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(listCtx).push(HubPageRoute<void>(
                        builder: (_) => Scaffold(
                          backgroundColor: AppTheme.canvasColor(listCtx),
                          appBar: AppBar(title: const Text('Khuyến học dòng họ')),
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
  if (t.toLowerCase().startsWith('bé ')) return t;
  final parts = t.split(RegExp(r'\s+'));
  return parts.isEmpty ? t : parts.last;
}

Color _soonColor(BuildContext context, int days) =>
    days <= 3 ? HubColors.warning(context).fg : HubColors.success(context).fg;

String _leftLabel(int days) => days == 0 ? 'Hôm nay' : days == 1 ? 'Ngày mai' : 'Còn $days ngày';

// ===========================================================================
// PIECES
// ===========================================================================

class _ProfileCard extends StatelessWidget {
  final SpaceMember member;
  final StudentProfile? profile;
  const _ProfileCard({required this.member, required this.profile});

  @override
  Widget build(BuildContext context) {
    final p = profile;
    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      onTap: () => showStudentProfileForm(context, member: member),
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
                      ? 'Chạm để thêm trường, lớp, cô chủ nhiệm'
                      : [if (p.className.isNotEmpty) 'Lớp ${p.className}', if (p.school.isNotEmpty) p.school].join(' · '),
                  style: HubText.bodySmall(context),
                ),
                if (p != null && p.teacherName.isNotEmpty)
                  Text('Chủ nhiệm: ${p.teacherName}', style: HubText.caption(context)),
              ],
            ),
          ),
          if (p != null && p.groupLink.isNotEmpty)
            IconButton(
              tooltip: 'Mở nhóm lớp',
              icon: const Icon(Icons.forum_outlined),
              onPressed: () => launchUrl(Uri.parse(p.groupLink), mode: LaunchMode.externalApplication),
            ),
          if (p != null && p.teacherPhone.isNotEmpty)
            IconButton(
              tooltip: 'Gọi cô chủ nhiệm',
              icon: const Icon(Icons.call_rounded),
              color: AppTheme.accentText(context, AppTheme.primaryEmerald),
              onPressed: () {
                if (!PlatformCapabilities.canCallPhoneDirect) {
                  showHubSnackBar(
                    context,
                    PlatformCapabilities.directCallPhoneNotice(
                      'cô chủ nhiệm',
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
                      Text(r.average.toStringAsFixed(1).replaceAll('.', ','),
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
                          '${r.term == 'Cả năm' ? 'CN' : r.term == 'Học kỳ I' ? 'HK1' : 'HK2'} ${r.schoolYear.substring(2, 4)}',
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
  showHubDetailSheet(
    context,
    icon: Icons.edit_note_rounded,
    accent: AppTheme.primaryEmerald,
    title: e.title,
    subtitle: e.studentName,
    lines: [
      HubDetailLine(Icons.event_outlined, 'Ngày thi', [e.examDate, if (e.time.isNotEmpty) e.time].join(' · ')),
      if (e.subject.isNotEmpty) HubDetailLine(Icons.menu_book_outlined, 'Môn', e.subject),
      if (e.result.isNotEmpty) HubDetailLine(Icons.grade_outlined, 'Kết quả', e.result),
    ],
    note: e.notes.isEmpty ? null : e.notes,
    primaryLabel: (FamilyHubState.parseDdMmYyyy(e.examDate) ?? DateTime(2100)).isAfter(_today())
        ? null
        : (e.result.isEmpty ? 'Ghi kết quả' : 'Sửa kết quả'),
    primaryIcon: Icons.grade_outlined,
    onPrimary: () => _resultInput(context, e),
    onEdit: () => showExamForm(context, existing: e),
    onDelete: () => deleteWithUndo(context,
        state: state, message: 'Đã xoá kỳ thi.', delete: () => state.removeExamSchedule(e.id)),
  );
}

Future<void> _resultInput(BuildContext context, ExamSchedule e) async {
  final state = FamilyHubScope.of(context);
  final ctrl = TextEditingController(text: e.result);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Kết quả ${e.title}'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Điểm hoặc nhận xét'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lưu')),
      ],
    ),
  );
  if (ok == true) state.saveExamResult(e.id, ctrl.text);
}

void _eventDetail(BuildContext context, CustomCalendarEvent ev) {
  final state = FamilyHubScope.of(context);
  showHubDetailSheet(
    context,
    icon: Icons.school_outlined,
    accent: AppTheme.accentIndigo,
    title: ev.title,
    subtitle: 'Việc của trường',
    lines: [HubDetailLine(Icons.event_outlined, 'Ngày', ev.solarDate.formatted)],
    note: ev.note.isEmpty ? null : ev.note,
    onDelete: () => deleteWithUndo(context,
        state: state, message: 'Đã xoá.', delete: () => state.removeCustomEvent(ev.id)),
  );
}

void _classDetail(BuildContext context, ClassSchedule c) {
  final state = FamilyHubScope.of(context);
  showHubDetailSheet(
    context,
    icon: Icons.menu_book_outlined,
    accent: AppTheme.accentIndigo,
    title: c.subject,
    subtitle: c.personName,
    lines: [
      HubDetailLine(Icons.event_repeat_outlined, 'Lịch', '${c.daysLabel}${c.time.isEmpty ? '' : ' lúc ${c.time}'}'),
      if (c.place.isNotEmpty) HubDetailLine(Icons.place_outlined, 'Nơi học', c.place),
      if (c.driver.isNotEmpty) HubDetailLine(Icons.directions_car_outlined, 'Đưa đón', c.driver),
      if (c.monthlyFee > 0) HubDetailLine(Icons.payments_outlined, 'Học phí', '${_vnd(state, c.monthlyFee)}/tháng'),
    ],
    onEdit: () => showClassForm(context, existing: c),
    onDelete: () => deleteWithUndo(context,
        state: state, message: 'Đã xoá lịch học.', delete: () => state.removeClassSchedule(c.id)),
  );
}

void _feeDetail(BuildContext context, SchoolFee f) {
  final state = FamilyHubScope.of(context);
  showHubDetailSheet(
    context,
    icon: Icons.payments_outlined,
    accent: AppTheme.primaryEmerald,
    title: f.title,
    subtitle: state.spaceMemberNameById(f.personId),
    lines: [
      HubDetailLine(Icons.payments_outlined, 'Số tiền', _vnd(state, f.amount)),
      HubDetailLine(Icons.event_outlined, f.paid ? 'Đã đóng' : 'Hạn đóng', f.dueDate),
      HubDetailLine(Icons.event_repeat_outlined, 'Lặp lại',
          f.repeat == 'monthly' ? 'Hằng tháng' : f.repeat == 'term' ? 'Mỗi học kỳ' : 'Một lần'),
    ],
    primaryLabel: f.paid ? null : 'Đã đóng, ghi vào Thu chi',
    primaryIcon: Icons.check_rounded,
    onPrimary: () {
      state.paySchoolFee(f.id);
      showHubSnackBar(context, 'Đã ghi ${f.title} vào Thu chi.',
          icon: Icons.check_rounded, onUndo: () => state.undoSchoolFee(f.id));
    },
    onEdit: () => showFeeForm(context, existing: f),
    onDelete: () => deleteWithUndo(context,
        state: state, message: 'Đã xoá khoản đóng.', delete: () => state.removeSchoolFee(f.id)),
  );
}

void _resultDetail(BuildContext context, TermResult r, SpaceMember child) {
  final state = FamilyHubScope.of(context);
  // Chỉ gửi được khi ban khuyến học đang mở đợt và còn hạn.
  final canSend = state.isModuleEnabled(OptionalModule.scholarship, AppSpace.clan) &&
      state.scholarshipSubmitClosedReason() == null;
  showHubDetailSheet(
    context,
    icon: Icons.assignment_turned_in_outlined,
    accent: AppTheme.primaryEmerald,
    title: '${r.term} · ${r.schoolYear}',
    subtitle: child.name,
    lines: [
      if (r.average > 0)
        HubDetailLine(Icons.grade_outlined, 'Trung bình', r.average.toStringAsFixed(1).replaceAll('.', ',')),
      if (r.rating.isNotEmpty) HubDetailLine(Icons.workspace_premium_outlined, 'Xếp loại', r.rating),
      if (r.photoPath != null) const HubDetailLine(Icons.image_outlined, 'Học bạ, giấy khen', 'Có ảnh'),
    ],
    note: r.note.isEmpty ? null : r.note,
    primaryLabel: canSend ? 'Gửi lên Bảng vàng dòng họ' : null,
    primaryIcon: Icons.emoji_events_outlined,
    onPrimary: () => showScholarshipSubmitForm(context,
        personId: child.effectivePersonId,
        personName: child.name,
        photoPath: r.photoPath),
    secondaryLabel: r.photoPath == null ? null : 'Xem ảnh',
    secondaryIcon: Icons.image_outlined,
    onSecondary: r.photoPath == null
        ? null
        : () => showDialog<void>(
              context: context,
              builder: (_) => Dialog(
                child: HubRemoteImage(
                  pathOrRef: r.photoPath,
                  fit: BoxFit.contain,
                  fallback: const Padding(
                    padding: EdgeInsets.all(HubSpacing.lg),
                    child: Text('Không mở được ảnh.'),
                  ),
                ),
              ),
            ),
    onEdit: () => showTermResultForm(context, personId: r.personId, existing: r),
    onDelete: () => deleteWithUndo(context,
        state: state, message: 'Đã xoá kết quả.', delete: () => state.removeTermResult(r.id)),
  );
}

// ===========================================================================
// FORMS
// ===========================================================================

Future<void> _addMenu(BuildContext context, String child) async {
  final pick = await showHubSelectSheet<String>(
    context: context,
    title: 'Thêm',
    selectedValue: null,
    searchable: false,
    options: const [
      HubSelectOption(value: 'exam', label: 'Kỳ thi', icon: Icons.edit_note_rounded),
      HubSelectOption(value: 'class', label: 'Lịch học thêm', icon: Icons.menu_book_outlined),
      HubSelectOption(value: 'fee', label: 'Học phí, khoản đóng', icon: Icons.payments_outlined),
      HubSelectOption(value: 'event', label: 'Việc của trường', subtitle: 'Họp phụ huynh, nộp giấy tờ, nghỉ học…', icon: Icons.school_outlined),
      HubSelectOption(value: 'result', label: 'Kết quả học kỳ', icon: Icons.assignment_turned_in_outlined),
    ],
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

Widget _childPicker(FamilyHubState state, List<String> ids, String fallback, StateSetter setForm,
        void Function(List<String> ids, String name) onPicked) =>
    HubMemberPicker(
      state: state,
      space: AppSpace.family,
      label: 'Con nào',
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
  final p = state.studentProfileFor(member.id);
  final school = TextEditingController(text: p?.school ?? '');
  final cls = TextEditingController(text: p?.className ?? '');
  final teacher = TextEditingController(text: p?.teacherName ?? '');
  final phone = TextEditingController(text: p?.teacherPhone ?? '');
  final link = TextEditingController(text: p?.groupLink ?? '');
  return openFullScreenForm(
    context: context,
    title: 'Hồ sơ học tập',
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
          TextField(controller: school, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Trường')),
          HubGap.sm,
          TextField(controller: cls, decoration: const InputDecoration(labelText: 'Lớp')),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Cô, thầy chủ nhiệm',
        children: [
          TextField(controller: teacher, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Tên')),
          HubGap.sm,
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Số điện thoại')),
          HubGap.sm,
          TextField(
            controller: link,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Link nhóm lớp (Zalo…)'),
          ),
        ],
      ),
    ],
  );
}

Future<void> showExamForm(BuildContext context, {ExamSchedule? existing, String personId = ''}) {
  final state = FamilyHubScope.of(context);
  var ids = <String>[...?existing?.memberIds, if (existing == null && personId.isNotEmpty) personId];
  var name = existing?.studentName ?? (personId.isEmpty ? '' : state.spaceMemberNameById(personId));
  final title = TextEditingController(text: existing?.title ?? '');
  final subject = TextEditingController(text: existing?.subject ?? '');
  final notes = TextEditingController(text: existing?.notes ?? '');
  var date = existing?.examDate ?? '';
  var time = existing?.time ?? '';
  return openFullScreenForm(
    context: context,
    title: existing == null ? 'Thêm kỳ thi' : 'Sửa kỳ thi',
    onSave: (pageCtx, _) {
      if (ids.isEmpty || title.text.trim().isEmpty || date.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn con, ghi tên kỳ thi và ngày thi.');
        return false;
      }
      final e = (existing ??
              ExamSchedule(
                id: 'ex_${hubNow().microsecondsSinceEpoch}',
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
        title: 'Kỳ thi',
        children: [
          _childPicker(state, ids, name, setForm, (i, n) {
            ids = i;
            name = n;
          }),
          HubGap.sm,
          TextField(controller: title, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Tên kỳ thi (thi học kỳ I, thi vào 10…)')),
          HubGap.sm,
          TextField(controller: subject, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Môn')),
          HubGap.sm,
          HubDatePickerField(label: 'Ngày thi', value: date, onChanged: (x) => setForm(() => date = x)),
          HubGap.sm,
          HubTimePickerField(label: 'Giờ thi', value: time, allowClear: true, onChanged: (x) => setForm(() => time = x)),
          HubGap.sm,
          TextField(controller: notes, minLines: 2, maxLines: 4, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Ghi chú ôn tập', alignLabelWithHint: true)),
        ],
      ),
    ],
  );
}

Future<void> showClassForm(BuildContext context, {ClassSchedule? existing, String personId = ''}) {
  final state = FamilyHubScope.of(context);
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
    title: existing == null ? 'Thêm lịch học thêm' : 'Sửa lịch học',
    onSave: (pageCtx, _) {
      if (ids.isEmpty || subject.text.trim().isEmpty || days.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn con, ghi môn và chọn ngày học.');
        return false;
      }
      state.saveClassSchedule(ClassSchedule(
        id: existing?.id ?? 'cls_${hubNow().microsecondsSinceEpoch}',
        personId: ids.first,
        personName: state.resolveMemberName(ids.first, name),
        subject: subject.text.trim(),
        weekdays: days.toList()..sort(),
        time: time,
        place: place.text.trim(),
        driver: driverIds.isEmpty ? '' : state.resolveMemberName(driverIds.first, driver),
        driverId: driverIds.isEmpty ? '' : driverIds.first,
        monthlyFee: _digits(fee.text),
      ));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Lịch học',
        children: [
          _childPicker(state, ids, name, setForm, (i, n) {
            ids = i;
            name = n;
          }),
          HubGap.sm,
          TextField(controller: subject, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Môn (tiếng Anh, bơi, piano…)')),
          HubGap.sm,
          Text('Học vào', style: HubText.label(ctx)),
          HubGap.xxs,
          Wrap(
            spacing: HubSpacing.xs,
            runSpacing: HubSpacing.xs,
            children: [
              for (final (d, l) in [(1, 'T2'), (2, 'T3'), (3, 'T4'), (4, 'T5'), (5, 'T6'), (6, 'T7'), (7, 'CN')])
                FilterChip(
                  label: Text(l),
                  selected: days.contains(d),
                  showCheckmark: false,
                  onSelected: (on) => setForm(() => on ? days.add(d) : days.remove(d)),
                ),
            ],
          ),
          HubGap.sm,
          HubTimePickerField(label: 'Giờ học', value: time, allowClear: true, onChanged: (x) => setForm(() => time = x)),
          HubGap.sm,
          TextField(controller: place, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Nơi học')),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Đưa đón và học phí',
        children: [
          HubMemberPicker(
            state: state,
            space: AppSpace.family,
            label: 'Ai đưa đón',
            helperText: 'Người này được nhắc vào ngày học.',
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
          TextField(controller: fee, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Học phí mỗi tháng', suffixText: 'đ')),
        ],
      ),
    ],
  );
}

Future<void> showFeeForm(BuildContext context, {SchoolFee? existing, String personId = ''}) {
  final state = FamilyHubScope.of(context);
  var ids = <String>[if (existing != null) existing.personId, if (existing == null && personId.isNotEmpty) personId];
  var name = existing == null ? (personId.isEmpty ? '' : state.spaceMemberNameById(personId)) : state.spaceMemberNameById(existing.personId);
  final title = TextEditingController(text: existing?.title ?? '');
  final amount = TextEditingController(text: (existing?.amount ?? 0) > 0 ? '${existing!.amount}' : '');
  var due = existing?.dueDate ?? '';
  var repeat = existing?.repeat ?? 'once';
  return openFullScreenForm(
    context: context,
    title: existing == null ? 'Thêm khoản đóng' : 'Sửa khoản đóng',
    onSave: (pageCtx, _) {
      if (ids.isEmpty || title.text.trim().isEmpty || _digits(amount.text) <= 0 || due.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn con, ghi tên khoản, số tiền và hạn đóng.');
        return false;
      }
      state.saveSchoolFee(SchoolFee(
        id: existing?.id ?? 'sf_${hubNow().microsecondsSinceEpoch}',
        personId: ids.first,
        title: title.text.trim(),
        amount: _digits(amount.text),
        dueDate: due,
        repeat: repeat,
        paid: existing?.paid ?? false,
      ));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Khoản đóng',
        children: [
          _childPicker(state, ids, name, setForm, (i, n) {
            ids = i;
            name = n;
          }),
          HubGap.sm,
          TextField(controller: title, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Khoản gì (học phí, quỹ lớp, bán trú…)')),
          HubGap.sm,
          TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Số tiền', suffixText: 'đ')),
          HubGap.sm,
          HubDatePickerField(label: 'Hạn đóng', value: due, onChanged: (x) => setForm(() => due = x)),
          HubGap.sm,
          HubChoiceChips<String>(
            label: 'Lặp lại',
            value: repeat,
            options: const [
              HubSelectOption(value: 'once', label: 'Một lần'),
              HubSelectOption(value: 'monthly', label: 'Hằng tháng'),
              HubSelectOption(value: 'term', label: 'Mỗi học kỳ'),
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
  final title = TextEditingController();
  final note = TextEditingController();
  var date = '';
  return openFullScreenForm(
    context: context,
    title: 'Việc của trường',
    onSave: (pageCtx, _) {
      final d = FamilyHubState.parseDdMmYyyy(date);
      if (title.text.trim().isEmpty || d == null) {
        showHubSnackBar(pageCtx, 'Ghi việc gì và ngày nào.');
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
        title: 'Việc',
        children: [
          TextField(controller: title, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Việc gì (họp phụ huynh, nộp giấy tờ…)')),
          HubGap.sm,
          HubDatePickerField(label: 'Ngày', value: date, onChanged: (x) => setForm(() => date = x)),
          HubGap.sm,
          TextField(controller: note, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Ghi chú (giờ, mang gì…)')),
        ],
      ),
    ],
  );
}

Future<void> showTermResultForm(BuildContext context, {String personId = '', TermResult? existing}) {
  final state = FamilyHubScope.of(context);
  final resultId = existing?.id ?? 'tr_${hubNow().microsecondsSinceEpoch}';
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
      text: (existing?.average ?? 0) > 0 ? existing!.average.toStringAsFixed(1).replaceAll('.', ',') : '');
  final note = TextEditingController(text: existing?.note ?? '');
  String? photo = existing?.photoPath;
  return openFullScreenForm(
    context: context,
    title: existing == null ? 'Kết quả học kỳ' : 'Sửa kết quả',
    onSave: (pageCtx, _) {
      if (ids.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn con.');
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
        showHubSnackBar(pageCtx, 'Đã có kết quả $term năm $year. Mở kết quả đó để sửa.');
        return false;
      }
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Học kỳ',
        children: [
          _childPicker(state, ids, name, setForm, (i, n) {
            ids = i;
            name = n;
          }),
          HubGap.sm,
          HubSelectField<String>(
            label: 'Năm học',
            value: year,
            searchable: false,
            options: [for (final y in years) HubSelectOption(value: y, label: y)],
            onChanged: (x) => setForm(() => year = x ?? year),
          ),
          HubGap.sm,
          HubChoiceChips<String>(
            label: 'Kỳ',
            value: term,
            options: [for (final t in termNames) HubSelectOption(value: t, label: t)],
            onChanged: (x) => setForm(() => term = x),
          ),
          HubGap.sm,
          TextField(controller: avg, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Điểm trung bình (thang 10)')),
          HubGap.sm,
          HubChoiceChips<String>(
            label: 'Xếp loại',
            value: rating,
            options: [for (final r in termRatings) HubSelectOption(value: r, label: r)],
            onChanged: (x) => setForm(() => rating = x),
          ),
          HubGap.sm,
          TextField(controller: note, minLines: 2, maxLines: 4, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Ghi chú (điểm từng môn, nhận xét của cô…)', alignLabelWithHint: true)),
        ],
      ),
      HubGap.md,
      HubFormSection(
        title: 'Ảnh học bạ, giấy khen',
        children: [
          if (photo != null) ...[
            HubRemoteImage(
              pathOrRef: photo,
              height: 140,
              fit: BoxFit.cover,
              borderRadius: HubRadius.mdAll,
              fallback: const SizedBox(height: 40),
            ),
            TextButton(onPressed: () => setForm(() => photo = null), child: const Text('Bỏ ảnh')),
          ],
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Chụp'),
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
                label: const Text('Chọn ảnh'),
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
