import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../hub/presentation/clan_start.dart';
import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/lunar_calendar.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_lunar_date_picker.dart';
import '../../../core/widgets/hub_select.dart';
import '../../../core/widgets/hub_date_time_picker.dart';
import '../../../core/widgets/member_picker.dart';
import 'calendar_item_detail_sheet.dart';
import '../../../core/utils/hub_clock.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/utils/date_format.dart';

/// Tab 2: Lịch Âm–Dương Hợp Nhất — Mặc định hiển thị theo Tuần (Week View)
/// với tuỳ chọn mở rộng Tháng, bộ lọc theo Không gian & Chủ đề, tự động tổng hợp
/// mọi ngày giỗ, rằm/mùng 1, 24 tiết khí, lễ kỷ niệm, hóa đơn, trả góp, tiêm chủng, lịch thi, đăng kiểm xe và sự kiện.
class CalendarScreen extends StatefulWidget {
  final ScrollController? scrollController;
  const CalendarScreen({super.key, this.scrollController});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _selectedDate;
  late DateTime _focusedMonth;
  /// A crowded day lists the first few, then "Xem thêm N mục".
  static const _kDayFold = 5;
  DateTime? _openDay; // the day whose full list is open
  bool _isWeekView = true; // Default: Week view as requested
  AppSpace? _spaceFilter; // null = Tất cả không gian
  CalendarSourceType? _typeFilter; // null = Tất cả loại
  String? _sideFilter; // giỗ: 'noi' | 'ngoai' | null = cả hai (DEC-005)
  final GlobalKey _weekSummaryKey = GlobalKey();
  int _lastAppliedIntentNonce = 0;
  String? _selectedItemId;
  UnifiedCalendarItem? _selectedFallbackItem;

  /// Khung phải (màn rộng): cuộn về đầu mỗi khi chọn ngày hay chọn mục,
  /// để thứ vừa chọn luôn nằm trong tầm nhìn.
  final ScrollController _detailScroll = ScrollController();

  @override
  void dispose() {
    _detailScroll.dispose();
    super.dispose();
  }

  void _scrollDetailToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_detailScroll.hasClients) return;
      _detailScroll.animateTo(
        0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    });
  }

  /// Chọn một ngày trên lịch: bỏ chi tiết đang mở để danh sách của ngày
  /// hiện ngay đầu khung phải.
  void _selectDay(DateTime day, {bool moveMonth = false}) {
    setState(() {
      _selectedDate = day;
      if (moveMonth) _focusedMonth = DateTime(day.year, day.month, 1);
      _selectedItemId = null;
      _selectedFallbackItem = null;
    });
    _scrollDetailToTop();
  }

  @override
  void initState() {
    super.initState();
    final now = hubNow();
    _selectedDate = dateOnly(now);
    _focusedMonth = DateTime(now.year, now.month, 1);
  }

  void _applyPendingIntentIfNeeded(FamilyHubState state) {
    final pending = state.pendingCalendarIntent;
    if (pending == null || pending.nonce == _lastAppliedIntentNonce) return;
    _lastAppliedIntentNonce = pending.nonce;
    final intent = state.consumeCalendarNavIntent();
    if (intent == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _spaceFilter = intent.spaceFilter;
        _typeFilter = null;
        _sideFilter = null;
        if (intent.focusDate != null) {
          final dt = intent.focusDate!;
          _selectedDate = dateOnly(dt);
          _focusedMonth = DateTime(dt.year, dt.month, 1);
        }
        if (intent.scrollToWeekSummary) {
          _isWeekView = true;
        }
      });
      if (intent.scrollToWeekSummary) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final targetCtx = _weekSummaryKey.currentContext;
          if (targetCtx != null && mounted) {
            Scrollable.ensureVisible(
              targetCtx,
              duration: const Duration(milliseconds: 340),
              curve: Curves.easeOutCubic,
              alignment: 0.05,
            );
          }
        });
      } else if (intent.focusDate != null &&
          widget.scrollController != null &&
          widget.scrollController!.hasClients) {
        widget.scrollController!.animateTo(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  DateTime _startOfWeek(DateTime d) {
    final diff = d.weekday - DateTime.monday;
    return DateTime(d.year, d.month, d.day - diff);
  }

  void _shiftWeek(int deltaWeeks) {
    HubHaptics.selection();
    setState(() {
      _selectedDate = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day + deltaWeeks * 7,
      );
      _focusedMonth = DateTime(_selectedDate.year, _selectedDate.month, 1);
    });
  }

  void _shiftMonth(int deltaMonths) {
    HubHaptics.selection();
    setState(() {
      _focusedMonth =
          DateTime(_focusedMonth.year, _focusedMonth.month + deltaMonths, 1);
      final maxDay =
          DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
      _selectedDate = DateTime(
        _focusedMonth.year,
        _focusedMonth.month,
        _selectedDate.day.clamp(1, maxDay),
      );
    });
  }

  void _jumpToToday() {
    HubHaptics.selection();
    final now = hubNow();
    setState(() {
      _selectedDate = dateOnly(now);
      _focusedMonth = DateTime(now.year, now.month, 1);
    });
  }

  bool _sideOk(UnifiedCalendarItem i) =>
      _sideFilter == null ||
      _typeFilter != CalendarSourceType.anniversary ||
      i.familySide == _sideFilter;

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    _applyPendingIntentIfNeeded(state);
    final selectedSolar = SolarDate(
      day: _selectedDate.day,
      month: _selectedDate.month,
      year: _selectedDate.year,
    );
    final selectedLunar = VietnameseLunarCalendar.solarToLunar(selectedSolar);
    final selectedSolarTerm = VietnameseLunarCalendar.getSolarTerm(selectedSolar);

    final weekStart = _startOfWeek(_selectedDate);
    final weekEnd = DateTime(weekStart.year, weekStart.month, weekStart.day + 6);

    final dayItems = state
        .unifiedEventsForDate(
          _selectedDate,
          spaceFilter: _spaceFilter,
          typeFilter: _typeFilter,
        )
        .where(_sideOk)
        .toList();
    final dayOpen = _openDay == _selectedDate;
    final now = hubNow();
    final today = dateOnly(now);
    final rawWeekItems = state
        .unifiedEventsInRange(
          weekStart,
          weekEnd,
          spaceFilter: _spaceFilter,
          typeFilter: _typeFilter,
        )
        .where(_sideOk)
        .toList();
    final repeatingTaskIds = {
      for (final t in state.tasks)
        if (t.recurrence != 'Một lần') t.id, // l10n-ignore: saved value
    };
    final preferredRepeatDay = <String, DateTime>{};
    for (final i in rawWeekItems) {
      if (i.sourceType != CalendarSourceType.task ||
          !repeatingTaskIds.contains(i.sourceId)) {
        continue;
      }
      final prev = preferredRepeatDay[i.sourceId];
      if (prev == null) {
        preferredRepeatDay[i.sourceId] = i.date;
      } else if (isSameDay(i.date, today)) {
        preferredRepeatDay[i.sourceId] = i.date;
      } else if (!isSameDay(prev, today) &&
          prev.isBefore(today) &&
          !i.date.isBefore(today)) {
        preferredRepeatDay[i.sourceId] = i.date;
      }
    }
    final weekItems = [
      for (final i in rawWeekItems)
        if (i.sourceType != CalendarSourceType.task ||
            !repeatingTaskIds.contains(i.sourceId) ||
            isSameDay(i.date, preferredRepeatDay[i.sourceId]!))
          i,
    ];

    final overdue = state.overdueCalendarItems(
      spaceFilter: _spaceFilter,
      typeFilter: _typeFilter,
    );
    final nextAnniv = state.getNextAnniversary(now);
    final allowedEventSpaces = AppSpace.values
        .where((sp) =>
            state.canAddCustomEventIn(sp) &&
            (sp != AppSpace.clan || state.hasClan))
        .toList();

    UnifiedCalendarItem? activeDetail;
    if (_selectedItemId != null) {
      for (final it in [...overdue, ...dayItems, ...weekItems]) {
        if (it.id == _selectedItemId) {
          activeDetail = it;
          break;
        }
      }
      if (activeDetail == null &&
          _selectedFallbackItem != null &&
          _selectedFallbackItem!.id == _selectedItemId) {
        final fb = _selectedFallbackItem!;
        final isDeletedCustom = fb.id.startsWith('u_ev_') &&
            !state.customEvents.any((e) => e.id == fb.sourceId);
        if (!isDeletedCustom) {
          for (final it in state.unifiedEventsForDate(fb.date)) {
            if (it.id == _selectedItemId) {
              activeDetail = it;
              break;
            }
          }
        }
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        final isSplit = availableWidth >= HubBreakpoints.expanded;

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: (!isSplit && allowedEventSpaces.isNotEmpty)
              ? FloatingActionButton.extended(
                  heroTag: 'calendar_add_event',
                  icon: const Icon(Icons.add_rounded),
                  label: Text(context.l10n.calendarAddEvent),
                  onPressed: () {
                    HubHaptics.light();
                    _showAddOrEditEventDialog(context, state);
                  },
                )
              : null,
          body: isSplit
              ? HubListDetail(
                  expandedListWidth: 420,
                  largeListWidth: 480,
                  onCloseDetail: _selectedItemId != null
                      ? () => setState(() {
                            _selectedItemId = null;
                            _selectedFallbackItem = null;
                          })
                      : null,
                  listBuilder: (listCtx, _) => SingleChildScrollView(
                    controller: widget.scrollController,
                    physics: AppTheme.scrollPhysics,
                    padding: const EdgeInsets.fromLTRB(
                      HubSpacing.md,
                      8,
                      HubSpacing.md,
                      28,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HubWideSpaceFilterBar(
                          state: state,
                          selectedSpace: _spaceFilter,
                          label: context.l10n.calendarFilterLabel,
                          allTooltip: context.l10n.calendarAllCalendars,
                          onChanged: (sp) => setState(() => _spaceFilter = sp),
                          dense: true,
                        ),
                        if (_spaceFilter == AppSpace.clan &&
                            !state.hasClan) ...[
                          const SizedBox(height: HubSpacing.sm),
                          const ClanStartPanel(),
                        ],
                        const SizedBox(height: HubSpacing.xs),
                        _buildCalendarCard(
                          listCtx,
                          state,
                          weekStart: weekStart,
                          weekEnd: weekEnd,
                          selectedLunar: selectedLunar,
                          selectedSolarTerm: selectedSolarTerm,
                        ),
                        if (allowedEventSpaces.isNotEmpty) ...[
                          const SizedBox(height: HubSpacing.sm),
                          FilledButton.icon(
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: Text(context.l10n.calendarAddEvent),
                            onPressed: () {
                              HubHaptics.light();
                              _showAddOrEditEventDialog(context, state);
                            },
                          ),
                        ],
                        const SizedBox(height: HubSpacing.sm),
                        _buildTypeFilterChips(isSplit: true),
                        if (nextAnniv != null &&
                            (_spaceFilter == null ||
                                _spaceFilter == AppSpace.clan) &&
                            (_typeFilter == null ||
                                _typeFilter ==
                                    CalendarSourceType.anniversary)) ...[
                          const SizedBox(height: HubSpacing.md),
                          _buildNextAnnivBanner(
                            listCtx,
                            state,
                            nextAnniv,
                            isSplit: true,
                            activeDetailId: activeDetail?.id,
                          ),
                        ],
                      ],
                    ),
                  ),
                  detailPane: Builder(
                    builder: (detailCtx) => SingleChildScrollView(
                      controller: _detailScroll,
                      physics: AppTheme.scrollPhysics,
                      padding: hubPagePadding(detailCtx, top: 8, bottom: 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (activeDetail != null) ...[
                            UnifiedCalendarItemDetailBody(
                              state: state,
                              item: activeDetail,
                              embedded: true,
                              onEditCustomEvent: (ev) =>
                                  _showAddOrEditEventDialog(
                                context,
                                state,
                                existing: ev,
                              ),
                              onJumpToDateOnCalendar:
                                  activeDetail.date.year !=
                                              _selectedDate.year ||
                                          activeDetail.date.month !=
                                              _selectedDate.month ||
                                          activeDetail.date.day !=
                                              _selectedDate.day
                                      ? () {
                                          final dt = DateTime(
                                            activeDetail!.date.year,
                                            activeDetail.date.month,
                                            activeDetail.date.day,
                                          );
                                          setState(() {
                                            _selectedDate = dt;
                                            _focusedMonth = DateTime(
                                              dt.year,
                                              dt.month,
                                              1,
                                            );
                                          });
                                        }
                                      : null,
                              onClose: () => setState(() {
                                _selectedItemId = null;
                                _selectedFallbackItem = null;
                              }),
                            ),
                            const SizedBox(height: HubSpacing.md),
                          ],
                          ..._buildAgendaSections(
                            detailCtx,
                            state,
                            overdue: overdue,
                            dayItems: dayItems,
                            weekItems: weekItems,
                            dayOpen: dayOpen,
                            selectedLunar: selectedLunar,
                            weekStart: weekStart,
                            weekEnd: weekEnd,
                            isSplit: true,
                            activeDetailId: activeDetail?.id,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : SingleChildScrollView(
                  controller: widget.scrollController,
                  physics: AppTheme.scrollPhysics,
                  padding: hubPagePadding(
                    context,
                    top: 8,
                    bottom: HubSpacing.fabSafe,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Space Filter Bar ([All icon] | Cá nhân | Gia đình | Dòng họ)
                      HubSpaceFilterBar(
                        state: state,
                        selectedSpace: _spaceFilter,
                        allTooltip: context.l10n.commonAllSpaces,
                        onChanged: (sp) => setState(() => _spaceFilter = sp),
                      ),
                      if (_spaceFilter == AppSpace.clan && !state.hasClan) ...[
                        const SizedBox(height: HubSpacing.sm),
                        const ClanStartPanel(),
                      ],
                      const SizedBox(height: HubSpacing.xs),

                      // 2. Week / Month Calendar Card (with horizontal swipe)
                      _buildCalendarCard(
                        context,
                        state,
                        weekStart: weekStart,
                        weekEnd: weekEnd,
                        selectedLunar: selectedLunar,
                        selectedSolarTerm: selectedSolarTerm,
                      ),

                      const SizedBox(height: HubSpacing.sm),

                      // 3. Category Filter Chips
                      _buildTypeFilterChips(isSplit: false),
                      const SizedBox(height: HubSpacing.sm),

                      // 4 & 5. Overdue + Selected Day Agenda + Full Week Overview
                      ..._buildAgendaSections(
                        context,
                        state,
                        overdue: overdue,
                        dayItems: dayItems,
                        weekItems: weekItems,
                        dayOpen: dayOpen,
                        selectedLunar: selectedLunar,
                        weekStart: weekStart,
                        weekEnd: weekEnd,
                        isSplit: false,
                      ),

                      // 6. Next Clan Anniversary Banner (opens rich detail sheet with Burial GPS, Prayer & RSVP)
                      if (nextAnniv != null &&
                          (_spaceFilter == null ||
                              _spaceFilter == AppSpace.clan) &&
                          (_typeFilter == null ||
                              _typeFilter ==
                                  CalendarSourceType.anniversary)) ...[
                        const SizedBox(height: HubSpacing.md),
                        _buildNextAnnivBanner(
                          context,
                          state,
                          nextAnniv,
                          isSplit: false,
                        ),
                      ],
                    ],
                  ),
                ),
        );
      },
    );
  }

  Widget _buildCalendarCard(
    BuildContext context,
    FamilyHubState state, {
    required DateTime weekStart,
    required DateTime weekEnd,
    required LunarDate selectedLunar,
    required String selectedSolarTerm,
  }) {
    return SoftSurfaceCard(
      padding: const EdgeInsets.fromLTRB(
        HubSpacing.md,
        HubSpacing.md,
        HubSpacing.md,
        HubSpacing.md,
      ),
      child: Column(
        children: [
          // Header: Month/Week range + Today + Week/Month switch
          Row(
            children: [
              IconButton(
                tooltip: context.l10n.calendarPrevious,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () =>
                    _isWeekView ? _shiftWeek(-1) : _shiftMonth(-1),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _isWeekView
                          ? context.l10n.commonWeekRange('${weekStart.day}/${weekStart.month}', '${weekEnd.day}/${weekEnd.month}/${weekEnd.year}')
                          : context.l10n.calendarMonthYear('${_focusedMonth.month}', '${_focusedMonth.year}'),
                      style: TextStyle(
                        fontSize: HubFontSize.body,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink(context),
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      context.l10n.calendarLunarWithTerm(selectedLunar.fullLabel, selectedSolarTerm),
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.onTintAmber(context),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.l10n.calendarNext,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () =>
                    _isWeekView ? _shiftWeek(1) : _shiftMonth(1),
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.xs),
          // Wrap: chữ rất to thì nút Hôm nay và Tuần/Tháng xuống hai dòng.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: HubSpacing.xs,
                children: [
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.today_rounded, size: 15),
                    label: Text(
                      context.l10n.commonToday,
                      style: const TextStyle(
                        fontSize: HubFontSize.caption,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: _jumpToToday,
                  ),
                  SizedBox(
                    width: 168,
                    child: HubSegmentedBar<bool>(
                      items: [
                        (value: true, label: context.l10n.calendarWeek, icon: null),
                        (value: false, label: context.l10n.calendarMonth, icon: null),
                      ],
                      value: _isWeekView,
                      onChanged: (v) => setState(() => _isWeekView = v),
                    ),
                  ),
                ],
            ),
          ),
          const SizedBox(height: HubSpacing.sm),

          // Weekday headers
          Row(
            children: [
              for (var d = DateTime.monday; d <= DateTime.sunday; d++)
                _WeekdayLabel(weekdayShortName(d, context.l10n), isWeekend: d >= DateTime.saturday),
            ],
          ),
          const SizedBox(height: HubSpacing.xs),

          // Calendar grid: swipe left/right to navigate weeks or months
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragEnd: (details) {
              final vx = details.primaryVelocity ?? 0;
              if (vx.abs() < 220) return;
              final delta = vx < 0 ? 1 : -1;
              if (_isWeekView) {
                _shiftWeek(delta);
              } else {
                _shiftMonth(delta);
              }
            },
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: KeyedSubtree(
                key: ValueKey<String>(
                  _isWeekView
                      ? 'w_${weekStart.year}_${weekStart.month}_${weekStart.day}'
                      : 'm_${_focusedMonth.year}_${_focusedMonth.month}',
                ),
                child: _isWeekView
                    ? _buildWeekStrip(context, state, weekStart)
                    : _buildMonthGrid(context, state),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeFilterChips({required bool isSplit}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isSplit)
          Wrap(
            spacing: HubSpacing.xs,
            runSpacing: HubSpacing.xs,
            children: [
              _typeChip(null, context.l10n.calendarAllCalendars),
              for (final t in CalendarSourceType.values) _typeChip(t, t.labelIn(context.l10n)),
            ],
          )
        else
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _typeChip(null, context.l10n.calendarAllCalendars),
                const SizedBox(width: HubSpacing.xs),
                ...CalendarSourceType.values.map(
                  (t) => Padding(
                    padding: const EdgeInsets.only(right: HubSpacing.xs),
                    child: _typeChip(t, t.labelIn(context.l10n)),
                  ),
                ),
              ],
            ),
          ),
        if (_typeFilter == CalendarSourceType.anniversary) ...[
          const SizedBox(height: HubSpacing.xs),
          HubSegmentedBar<String>(
            value: _sideFilter ?? '',
            items: [
              (value: '', label: context.l10n.commonAll, icon: null),
              (value: 'noi', label: context.l10n.commonPaternalSide, icon: null),
              (value: 'ngoai', label: context.l10n.commonMaternalSide, icon: null),
            ],
            onChanged: (v) =>
                setState(() => _sideFilter = v.isEmpty ? null : v),
          ),
        ],
      ],
    );
  }

  List<Widget> _buildAgendaSections(
    BuildContext context,
    FamilyHubState state, {
    required List<UnifiedCalendarItem> overdue,
    required List<UnifiedCalendarItem> dayItems,
    required List<UnifiedCalendarItem> weekItems,
    required bool dayOpen,
    required LunarDate selectedLunar,
    required DateTime weekStart,
    required DateTime weekEnd,
    required bool isSplit,
    String? activeDetailId,
  }) {
    // Màn rộng: ngày đang chọn đứng đầu khung phải, Quá hạn xuống sau.
    final overdueSection = <Widget>[
      if (overdue.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(title: context.l10n.calendarOverdueTitle('${overdue.length}')),
            const SizedBox(height: HubSpacing.xs),
            for (final item in overdue)
              _buildCalendarItemCard(
                context,
                state,
                item,
                showDateBadge: true,
                isSplit: isSplit,
                selected: isSplit && activeDetailId == item.id,
              ),
            const SizedBox(height: HubSpacing.sm),
          ],
        ),
    ];
    return [
      if (!isSplit) ...overdueSection,
      SectionHeader(
        title:
            context.l10n.calendarDayTitle('${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}', '${dayItems.length}'),
        trailing: Text(
          selectedLunar.shortLabel,
          style: TextStyle(
            fontSize: HubFontSize.caption,
            fontWeight: FontWeight.w700,
            color: AppTheme.onTintAmber(context),
          ),
        ),
      ),
      const SizedBox(height: HubSpacing.xs),
      if (dayItems.isEmpty)
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Row(
            children: [
              const SoftIconBadge(
                icon: Icons.event_available_rounded,
                color: AppTheme.primaryEmerald,
                size: 42,
              ),
              const SizedBox(width: HubSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.calendarNothingThisDay,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: HubFontSize.small,
                        color: AppTheme.ink(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        )
      else ...[
        ...(dayOpen || dayItems.length <= _kDayFold + 1
                ? dayItems
                : dayItems.take(_kDayFold))
            .map(
          (item) => _buildCalendarItemCard(
            context,
            state,
            item,
            showDateBadge: false,
            isSplit: isSplit,
            selected: isSplit && activeDetailId == item.id,
          ),
        ),
        if (dayItems.length > _kDayFold + 1)
          Center(
            child: TextButton.icon(
              icon: Icon(
                dayOpen
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
                size: 18,
              ),
              label: Text(
                dayOpen
                    ? context.l10n.commonCollapse
                    : context.l10n.calendarShowMoreItems(dayItems.length - _kDayFold),
              ),
              onPressed: () {
                HubHaptics.selection();
                setState(() => _openDay = dayOpen ? null : _selectedDate);
              },
            ),
          ),
      ],
      const SizedBox(height: HubSpacing.md),
      if (isSplit) ...overdueSection,
      KeyedSubtree(
        key: _weekSummaryKey,
        child: SectionHeader(
          title:
              context.l10n.calendarWeekSummary('${weekStart.day}/${weekStart.month}', '${weekEnd.day}/${weekEnd.month}'),
          trailing: StatusPill(
            label: context.l10n.calendarItemCount(weekItems.length),
            backgroundColor: AppTheme.tintSky(context),
            textColor: AppTheme.onTintSky(context),
            fontSize: HubFontSize.caption,
          ),
        ),
      ),
      const SizedBox(height: HubSpacing.xs),
      if (weekItems.isEmpty)
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Text(
            context.l10n.calendarWeekEmpty,
            style: TextStyle(
              fontSize: HubFontSize.small,
              color: AppTheme.muted(context),
            ),
          ),
        )
      else
        ...weekItems.map(
          (item) => _buildCalendarItemCard(
            context,
            state,
            item,
            showDateBadge: true,
            isSplit: isSplit,
            selected: isSplit && activeDetailId == item.id,
          ),
        ),
    ];
  }

  Widget _buildNextAnnivBanner(
    BuildContext context,
    FamilyHubState state,
    NextAnniversary nextAnniv, {
    required bool isSplit,
    String? activeDetailId,
  }) {
    final dt = nextAnniv.solarDate.toDateTime();
    final annivItem = UnifiedCalendarItem(
      id: 'u_anniv_${VietnameseLunarCalendar.anniversaryOccurrenceKey(nextAnniv.member.id, nextAnniv.occurrence)}',
      sourceId: nextAnniv.member.id,
      sourceType: CalendarSourceType.anniversary,
      space: AppSpace.clan,
      date: dt,
      title: state.anniversaryTitle(nextAnniv.member, nextAnniv.occurrence),
      subtitle: [
        state.anniversaryNote(nextAnniv.member, nextAnniv.occurrence),
        nextAnniv.member.biography.isNotEmpty
            ? nextAnniv.member.biography
            : nextAnniv.member.branch,
      ].whereType<String>().join(' • '),
      lunarLabel:
          '${nextAnniv.member.deathAnniversaryLunar} • ${daysLeftLabel(nextAnniv.daysUntil, context.l10n)}',
      heritageKeyword: 'Giỗ', // l10n-ignore: saved value
      burialMemberId: nextAnniv.member.id,
    );
    final selected = isSplit && activeDetailId == annivItem.id;

    return SoftSurfaceCard(
      padding: const EdgeInsets.all(HubSpacing.md),
      color: AppTheme.tintAmber(context),
      border: Border.all(
        color: selected
            ? AppTheme.primaryAmber
            : AppTheme.primaryAmber.withValues(alpha: 0.4),
        width: selected ? 1.6 : 1.0,
      ),
      onTap: () {
        HubHaptics.selection();
        if (isSplit) {
          setState(() {
            _selectedItemId = annivItem.id;
            _selectedFallbackItem = annivItem;
          });
          _scrollDetailToTop();
          return;
        }
        showUnifiedCalendarItemDetailSheet(
          context,
          state,
          annivItem,
          onJumpToDateOnCalendar: () {
            setState(() {
              _selectedDate = dt;
              _focusedMonth = DateTime(dt.year, dt.month, 1);
            });
            if (widget.scrollController != null &&
                widget.scrollController!.hasClients) {
              widget.scrollController!.animateTo(
                0,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
              );
            }
          },
        );
      },
      child: Row(
        children: [
          SoftIconBadge(
            icon: Icons.local_fire_department_rounded,
            color: AppTheme.onTintAmber(context),
            size: 44,
          ),
          const SizedBox(width: HubSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.calendarUpcomingAnniversaryHeader,
                  style: TextStyle(
                    fontSize: HubFontSize.caption,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: AppTheme.onTintAmber(context),
                  ),
                ),
                const SizedBox(height: HubSpacing.xxs),
                Text(
                  state.anniversaryTitle(nextAnniv.member, nextAnniv.occurrence),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: HubFontSize.small,
                    color: AppTheme.ink(context),
                  ),
                ),
                Text(
                  context.l10n.calendarAnniversaryDates(nextAnniv.solarDate.formatted, nextAnniv.member.deathAnniversaryLunar ?? '', daysLeftLabel(nextAnniv.daysUntil, context.l10n)),
                  style: TextStyle(
                    fontSize: HubFontSize.caption,
                    color: AppTheme.muted(context),
                  ),
                ),
                if (state.anniversaryNote(
                        nextAnniv.member, nextAnniv.occurrence)
                    case final note?)
                  Text(
                    note,
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      color: AppTheme.muted(context),
                    ),
                  ),
                if (isOutsideVietnamTime())
                  Text(
                    context.l10n.anniversaryVietnamTimeNote,
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      fontStyle: FontStyle.italic,
                      color: AppTheme.muted(context),
                    ),
                  ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            color: AppTheme.onTintAmber(context),
          ),
        ],
      ),
    );
  }

  Widget _buildWeekStrip(
    BuildContext context,
    FamilyHubState state,
    DateTime weekStart,
  ) {
    final now = hubNow();
    final today = dateOnly(now);

    return Row(
      children: List.generate(7, (idx) {
        final day = DateTime(weekStart.year, weekStart.month, weekStart.day + idx);
        final solar = SolarDate(day: day.day, month: day.month, year: day.year);
        final lunar = VietnameseLunarCalendar.solarToLunar(solar);
        final selected = isSameDay(day, _selectedDate);
        final isToday = isSameDay(day, today);
        final items = state
            .unifiedEventsForDate(
              day,
              spaceFilter: _spaceFilter,
              typeFilter: _typeFilter,
            )
            .where(_sideOk)
            .toList();
        final dotSpaces = items.map((e) => e.space).toSet().take(3).toList();

        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: HubClickable(
              borderRadius: HubRadius.smAll,
              onTap: () => _selectDay(day, moveMonth: true),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: EdgeInsets.zero,
                padding: const EdgeInsets.symmetric(vertical: HubSpacing.sm),
                decoration: BoxDecoration(
                  color: selected
                      ? AppTheme.primaryEmerald
                      : (isToday
                          ? AppTheme.primaryEmerald.withValues(alpha: 0.12)
                          : Colors.transparent),
                  borderRadius: HubRadius.smAll,
                  border: isToday && !selected
                      ? Border.all(color: AppTheme.primaryEmerald, width: 1.3)
                      : null,
                ),
                child: Column(
                  children: [
                    Text(
                      '${day.day}',
                      style: TextStyle(
                        fontSize: HubFontSize.body,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? Colors.white
                            : (day.weekday >= 6
                                ? AppTheme.loveRoseDark
                                : AppTheme.ink(context)),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      lunar.day == 1 ? '${lunar.day}/${lunar.month}' : '${lunar.day}',
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        fontWeight: lunar.day == 1 || lunar.day == 15
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected
                            ? Colors.white.withValues(alpha: 0.9)
                            : (lunar.day == 1 || lunar.day == 15
                                ? AppTheme.primaryAmberDark
                                : AppTheme.muted(context)),
                      ),
                    ),
                    const SizedBox(height: HubSpacing.xxs),
                    SizedBox(
                      height: 10,
                      child: _dayMarks(state, dotSpaces, items.length, selected, 5),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildMonthGrid(BuildContext context, FamilyHubState state) {
    final firstDay = _focusedMonth;
    final daysInMonth = DateTime(firstDay.year, firstDay.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday - DateTime.monday;
    final totalCells = leadingBlanks + daysInMonth;
    final rows = (totalCells / 7).ceil();
    final now = hubNow();
    final today = dateOnly(now);

    return Column(
      children: List.generate(rows, (r) {
        return Padding(
          padding: const EdgeInsets.only(bottom: HubSpacing.xxs),
          child: Row(
            children: List.generate(7, (c) {
              final cellIndex = r * 7 + c;
              final dayNum = cellIndex - leadingBlanks + 1;
              if (dayNum < 1 || dayNum > daysInMonth) {
                return const Expanded(child: SizedBox(height: 46));
              }
              final day = DateTime(firstDay.year, firstDay.month, dayNum);
              final solar =
                  SolarDate(day: day.day, month: day.month, year: day.year);
              final lunar = VietnameseLunarCalendar.solarToLunar(solar);
              final selected = isSameDay(day, _selectedDate);
              final isToday = isSameDay(day, today);
              final items = state
                  .unifiedEventsForDate(
                    day,
                    spaceFilter: _spaceFilter,
                    typeFilter: _typeFilter,
                  )
                  .where(_sideOk)
                  .toList();
              final dotSpaces =
                  items.map((e) => e.space).toSet().take(3).toList();

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(1.5),
                  child: HubClickable(
                    borderRadius: HubRadius.xsAll,
                    onTap: () => _selectDay(day),
                    child: Container(
                      // Ô cao theo cỡ chữ (cài đặt chữ Lớn, chữ to của máy).
                      height: 48 *
                          math.max(
                            1.0,
                            MediaQuery.textScalerOf(context).scale(16) / 16,
                          ),
                      margin: EdgeInsets.zero,
                      decoration: BoxDecoration(
                        color: selected
                            ? AppTheme.primaryEmerald
                            : (isToday
                                ? AppTheme.primaryEmerald.withValues(alpha: 0.12)
                                : Colors.transparent),
                        borderRadius: HubRadius.xsAll,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$dayNum',
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? Colors.white
                                  : AppTheme.ink(context),
                            ),
                          ),
                          Text(
                            lunar.day == 1
                                ? '${lunar.day}/${lunar.month}'
                                : '${lunar.day}',
                            style: TextStyle(
                              fontSize: HubFontSize.caption,
                              color: selected
                                  ? Colors.white70
                                  : AppTheme.muted(context),
                            ),
                          ),
                          if (dotSpaces.isNotEmpty)
                            SizedBox(
                              height: 10,
                              child: _dayMarks(state, dotSpaces, items.length, selected, 4),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        );
      }),
    );
  }

  /// Up to 3 coloured dots (one per space) under a day; a day with more
  /// than 3 things also gets a tiny "+N" so a crowded day stands out.
  Widget _dayMarks(FamilyHubState state, List<AppSpace> spaces, int count,
      bool selected, double dot) {
    if (spaces.isEmpty) return const SizedBox.shrink();
    final extra = count - 3;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final sp in spaces)
          Container(
            width: dot,
            height: dot,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? Colors.white : state.spaceSettings(sp).accentColor,
            ),
          ),
        if (extra > 0)
          Padding(
            padding: const EdgeInsets.only(left: 1),
            child: Text(
              '+$extra',
              maxLines: 1,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: 9,
                height: 1,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : AppTheme.muted(context),
              ),
            ),
          ),
      ],
    );
  }

  Widget _typeChip(CalendarSourceType? type, String label) {
    final selected = _typeFilter == type;
    final dark = AppTheme.isDark(context);
    // Selected = light tint + coloured text, no border (one selection look
    // across the app).
    final color = type?.color ?? Theme.of(context).colorScheme.primary;
    return HubClickable(
      borderRadius: HubRadius.pillAll,
      onTap: () {
        HubHaptics.selection();
        setState(() => _typeFilter = type);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: dark ? 0.24 : 0.14)
              : AppTheme.cardColor(context),
          borderRadius: HubRadius.pillAll,
          border: Border.all(
            color: selected ? Colors.transparent : AppTheme.border(context),
          ),
        ),
        child: Center(
          widthFactor: 1.0,
          child: Text(
            label,
            style: TextStyle(
              fontSize: HubFontSize.caption,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected
                  ? AppTheme.accentText(context, color)
                  : AppTheme.muted(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCalendarItemCard(
    BuildContext context,
    FamilyHubState state,
    UnifiedCalendarItem item, {
    required bool showDateBadge,
    bool isSplit = false,
    bool selected = false,
  }) {
    final spaceColor = state.spaceSettings(item.space).accentColor;
    final typeColor = item.sourceType.color;

    return Padding(
      padding: const EdgeInsets.only(bottom: HubSpacing.sm),
      child: SoftSurfaceCard(
        padding: const EdgeInsets.all(HubSpacing.md),
        border: selected ? Border.all(color: typeColor, width: 1.5) : null,
        onTap: isSplit
            ? () {
                HubHaptics.selection();
                setState(() {
                  _selectedItemId = item.id;
                  _selectedFallbackItem = item;
                });
                _scrollDetailToTop();
              }
            : () => _showItemDetailSheet(context, state, item),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showDateBadge)
              Container(
                width: 44,
                padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.12),
                  borderRadius: HubRadius.smAll,
                ),
                child: Column(
                  children: [
                    Text(
                      '${item.date.day}',
                      style: TextStyle(
                        fontSize: HubFontSize.body,
                        fontWeight: FontWeight.w700,
                        color: typeColor,
                      ),
                    ),
                    Text(
                      monthShortLabel(context.l10n, item.date.month),
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        fontWeight: FontWeight.w700,
                        color: typeColor,
                      ),
                    ),
                  ],
                ),
              )
            else
              SoftIconBadge(
                icon: item.sourceType.icon,
                color: typeColor,
                size: 42,
              ),
            const SizedBox(width: HubSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Wrap để nhãn xuống dòng thay vì tràn ở máy hẹp (360).
                  Wrap(
                    spacing: HubSpacing.xs,
                    runSpacing: HubSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (!item.isCommon)
                        StatusPill(
                          label: item.space.shortLabel,
                          backgroundColor: spaceColor.withValues(alpha: 0.12),
                          textColor: spaceColor,
                          fontSize: HubFontSize.caption,
                        ),
                      StatusPill(
                        label: item.sourceType.labelIn(context.l10n),
                        backgroundColor: typeColor.withValues(alpha: 0.12),
                        textColor: typeColor,
                        fontSize: HubFontSize.caption,
                      ),
                      if (item.familySide != null)
                        StatusPill(
                          label: clanSideLabel(item.familySide, context.l10n),
                          backgroundColor: AppTheme.subtleBg(context),
                          textColor: AppTheme.inkSecondaryOf(context),
                          fontSize: HubFontSize.caption,
                        ),
                      if (item.isCompleted)
                        const Icon(Icons.check_circle_rounded,
                            size: 16, color: AppTheme.primaryEmerald),
                      if (state.isCalendarItemOverdue(item))
                        StatusPill(
                          label: context.l10n.commonOverdue,
                          backgroundColor: HubColors.danger(context).tint,
                          textColor: HubColors.danger(context).onTint,
                          fontSize: HubFontSize.caption,
                        ),
                    ],
                  ),
                  const SizedBox(height: HubSpacing.xs),
                  Text(
                    item.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: HubFontSize.body,
                      height: 1.3,
                      color: AppTheme.ink(context),
                      decoration: item.isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  if (item.subtitle.isNotEmpty) ...[
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      item.amountVnd != null
                          ? state.maskMoney(item.subtitle)
                          : item.subtitle,
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        height: 1.35,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ],
                  if (item.lunarLabel != null || item.amountVnd != null) ...[
                    const SizedBox(height: HubSpacing.xxs),
                    Text(
                      [
                        if (item.lunarLabel != null) item.lunarLabel!,
                        if (item.amountVnd != null)
                          state.maskedVnd(item.amountVnd!),
                      ].join(' • '),
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        fontWeight: FontWeight.w700,
                        color: typeColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                size: 20, color: AppTheme.inkMuted),
          ],
        ),
      ),
    );
  }

  void _showItemDetailSheet(
    BuildContext context,
    FamilyHubState state,
    UnifiedCalendarItem item,
  ) {
    showUnifiedCalendarItemDetailSheet(
      context,
      state,
      item,
      onEditCustomEvent: (ev) =>
          _showAddOrEditEventDialog(context, state, existing: ev),
    );
  }

  void _showAddOrEditEventDialog(
    BuildContext context,
    FamilyHubState state, {
    CustomCalendarEvent? existing,
  }) {
    if (existing != null && !state.canEditCustomEvent(existing)) return;
    final allowedSpaces = AppSpace.values
        .where((sp) =>
            state.canAddCustomEventIn(sp) &&
            (sp != AppSpace.clan || state.hasClan))
        .toList();
    if (existing != null && !allowedSpaces.contains(existing.spaceOwner)) {
      allowedSpaces.add(existing.spaceOwner);
    }
    if (allowedSpaces.isEmpty) return;

    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    HubDatePick pick = existing != null && existing.lunarDay != null
        ? () {
            final baseLunar =
                VietnameseLunarCalendar.solarToLunar(existing.solarDate);
            return HubDatePick(
              byLunar: true,
              solar: existing.solarDate,
              lunar: LunarDate(
                day: existing.lunarDay!,
                month: existing.lunarMonth ?? baseLunar.month,
                year: baseLunar.year,
                leap: existing.lunarLeap,
              ),
            );
          }()
        : HubDatePick.fromSolar(
            existing?.solarDate ?? SolarDate.fromDateTime(_selectedDate));
    AppSpace chosenSpace = existing?.spaceOwner ??
        ((_spaceFilter != null && allowedSpaces.contains(_spaceFilter!))
            ? _spaceFilter!
            : (allowedSpaces.contains(state.activeSpace)
                ? state.activeSpace
                : allowedSpaces.first));
    bool isAnniv = existing?.isClanAnniversary ?? false;
    bool repeatYearly = existing?.repeatYearlyLunar ?? false;
    bool repeatSolar = existing?.repeatYearlySolar ?? false;
    String startTime = existing?.startTime ?? '';
    String endTime = existing?.endTime ?? '';
    final placeCtrl = TextEditingController(text: existing?.place ?? '');
    String endDate = existing?.endDate == null
        ? ''
        : formatDdMmYyyy(existing!.endDate!.toDateTime());
    int remind = existing?.remindBefore ?? -1;
    List<String> attendeeIds = [...?existing?.attendeeIds];
    String attendeeText = existing?.attendeeNames.join(', ') ?? '';

    openFullScreenForm(
      context: context,
      title: existing == null ? context.l10n.calendarAddEvent : context.l10n.calendarEditEvent,
      deleteLabel: (existing != null && state.canDeleteCustomEvent(existing))
          ? context.l10n.calendarDeleteThisEvent
          : null,
      onDelete: (existing != null && state.canDeleteCustomEvent(existing))
          ? () => state.removeCustomEvent(existing.id)
          : null,
      onSave: (pageCtx, _) {
        if (titleCtrl.text.trim().isEmpty) {
          showHubSnackBar(pageCtx, pageCtx.l10n.calendarEventNameRequired);
          return false;
        }
        final solar = pick.solar;
        final lunar = pick.lunar;
        final yearly = pick.byLunar && repeatYearly;
        final yearlySolar = !pick.byLunar && repeatSolar;
        final annivFlag = isAnniv && chosenSpace != AppSpace.personal;
        final pickedDate = solar.toDateTime();
        final effectiveEnd =
            (yearly || yearlySolar) ? null : parseDdMmYyyy(endDate);
        if (effectiveEnd != null && effectiveEnd.isBefore(pickedDate)) {
          showHubSnackBar(pageCtx, pageCtx.l10n.calendarEndDateBeforeStart);
          return false;
        }
        if (startTime.isNotEmpty &&
            endTime.isNotEmpty &&
            endTime.compareTo(startTime) <= 0 &&
            (effectiveEnd == null || isSameDay(effectiveEnd, pickedDate))) {
          showHubSnackBar(pageCtx, pageCtx.l10n.calendarEndTimeBeforeStart);
          return false;
        }
        final endSolar =
            effectiveEnd == null ? null : SolarDate.fromDateTime(effectiveEnd);
        final names = attendeeText.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
        if (existing == null) {
          state.addCustomEvent(CustomCalendarEvent(
            id: state.newUniqueId('ev', state.customEvents.map((e) => e.id)),
            title: titleCtrl.text.trim(),
            solarDate: solar,
            lunarLabel: lunar.shortLabel,
            isClanAnniversary: annivFlag,
            branch: chosenSpace.shortLabel,
            note: noteCtrl.text.trim(),
            spaceOwner: chosenSpace,
            lunarDay: pick.byLunar ? lunar.day : null,
            lunarMonth: pick.byLunar ? lunar.month : null,
            lunarLeap: pick.byLunar && lunar.leap,
            repeatYearlyLunar: yearly,
            repeatYearlySolar: yearlySolar,
            startTime: startTime,
            endTime: startTime.isEmpty ? '' : endTime,
            place: placeCtrl.text.trim(),
            endDate: endSolar,
            remindBefore: remind < 0 ? null : remind,
            attendeeIds: attendeeIds,
            attendeeNames: names,
          ));
        } else {
          state.updateCustomEvent(existing.copyWith(
            title: titleCtrl.text.trim(),
            solarDate: solar,
            lunarLabel: lunar.shortLabel,
            isClanAnniversary: annivFlag,
            branch: chosenSpace.shortLabel,
            note: noteCtrl.text.trim(),
            spaceOwner: chosenSpace,
            clearLunar: !pick.byLunar,
            lunarDay: pick.byLunar ? lunar.day : null,
            lunarMonth: pick.byLunar ? lunar.month : null,
            lunarLeap: pick.byLunar && lunar.leap,
            repeatYearlyLunar: yearly,
            repeatYearlySolar: yearlySolar,
            startTime: startTime,
            endTime: startTime.isEmpty ? '' : endTime,
            place: placeCtrl.text.trim(),
            endDate: endSolar,
            clearEndDate: endSolar == null,
            remindBefore: remind < 0 ? null : remind,
            clearRemind: remind < 0,
            attendeeIds: attendeeIds,
            attendeeNames: names,
          ));
        }
        setState(() {
          _selectedDate = pickedDate;
          _focusedMonth = DateTime(pickedDate.year, pickedDate.month, 1);
        });
        return true;
      },
      builder: (pageCtx, setFormState) {
        return [
          HubFormSection(
            title: context.l10n.calendarEventInfo,
            children: [
              TextField(
                controller: titleCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: context.l10n.commonEventName,
                ),
              ),
              const SizedBox(height: HubSpacing.sm),
              HubChoiceChips<AppSpace>(
                label: context.l10n.calendarBelongsToSpace,
                value: chosenSpace,
                options: allowedSpaces
                    .map((sp) => HubSelectOption(
                          value: sp,
                          label: sp.shortLabel,
                          icon: sp.icon,
                          color: state.spaceSettings(sp).accentColor,
                        ))
                    .toList(),
                onChanged: (v) => setFormState(() => chosenSpace = v),
              ),
              const SizedBox(height: HubSpacing.xs),
              if (chosenSpace != AppSpace.personal)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.l10n.calendarIsAnniversary),
                  value: isAnniv,
                  onChanged: (v) => setFormState(() {
                    isAnniv = v;
                    // A giỗ is kept by the lunar date, every year.
                    if (v) {
                      repeatYearly = true;
                      if (!pick.byLunar) {
                        pick = HubDatePick(
                          byLunar: true,
                          solar: pick.solar,
                          lunar: pick.lunar,
                        );
                      }
                    }
                  }),
                ),
              HubLunarDateField(
                label: context.l10n.commonDate,
                value: pick,
                onChanged: (v) => setFormState(() => pick = v),
              ),
              if (pick.byLunar)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.l10n.calendarRepeatLunarYearly),
                  value: repeatYearly,
                  onChanged: (v) => setFormState(() => repeatYearly = v),
                )
              else
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.l10n.calendarRepeatYearly),
                  value: repeatSolar,
                  onChanged: (v) => setFormState(() => repeatSolar = v),
                ),
              if (!(pick.byLunar ? repeatYearly : repeatSolar)) ...[
                const SizedBox(height: HubSpacing.xs),
                HubDatePickerField(
                  label: context.l10n.calendarEndDateLabel,
                  placeholder: context.l10n.calendarSingleDay,
                  value: endDate,
                  allowClear: true,
                  onChanged: (v) => setFormState(() => endDate = v),
                ),
              ],
            ],
          ),
          const SizedBox(height: HubSpacing.sm),
          HubFormSection(
            title: context.l10n.calendarTimeAndReminder,
            children: [
              Row(
                children: [
                  Expanded(
                    child: HubTimePickerField(
                      label: context.l10n.calendarFromTime,
                      value: startTime,
                      allowClear: true,
                      showQuickPresets: false,
                      onChanged: (v) => setFormState(() => startTime = v),
                    ),
                  ),
                  if (startTime.isNotEmpty) ...[
                    const SizedBox(width: HubSpacing.sm),
                    Expanded(
                      child: HubTimePickerField(
                        label: context.l10n.calendarToTime,
                        value: endTime,
                        allowClear: true,
                        showQuickPresets: false,
                        onChanged: (v) => setFormState(() => endTime = v),
                      ),
                    ),
                  ],
                ],
              ),
              if (startTime.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: HubSpacing.xxs),
                  child: Text(context.l10n.calendarAllDayHint,
                      style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(pageCtx))),
                ),
              const SizedBox(height: HubSpacing.sm),
              HubChoiceChips<int>(
                label: context.l10n.calendarRemindBefore,
                value: remind,
                options: [
                  HubSelectOption(value: -1, label: context.l10n.calendarNoReminder),
                  HubSelectOption(value: 60, label: context.l10n.calendarOneHour),
                  HubSelectOption(value: 1440, label: context.l10n.calendarOneDay),
                  HubSelectOption(value: 4320, label: context.l10n.calendarThreeDays),
                ],
                onChanged: (v) => setFormState(() => remind = v),
              ),
            ],
          ),
          const SizedBox(height: HubSpacing.sm),
          HubFormSection(
            title: context.l10n.calendarPlaceAttendeesNote,
            children: [
              TextField(
                controller: placeCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: context.l10n.calendarPlaceOptional),
              ),
              const SizedBox(height: HubSpacing.sm),
              HubMemberPicker(
                state: state,
                space: chosenSpace == AppSpace.personal ? AppSpace.family : chosenSpace,
                label: context.l10n.calendarWhoAttends,
                multiSelect: true,
                allowClear: true,
                selectedIds: attendeeIds,
                fallbackSelectedText: attendeeText,
                onSelected: (picked) => setFormState(() {
                  attendeeIds = picked.map((c) => c.id).toList();
                  attendeeText = picked.map((c) => c.name).join(', ');
                }),
              ),
              const SizedBox(height: HubSpacing.sm),
              TextField(
                controller: noteCtrl,
                maxLines: 5,
                minLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: context.l10n.commonNote,
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ];
      },
    );
  }
}

class _WeekdayLabel extends StatelessWidget {
  final String text;
  final bool isWeekend;

  const _WeekdayLabel(this.text, {this.isWeekend = false});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Center(
        child: Text(
          text,
          style: TextStyle(
            fontSize: HubFontSize.caption,
            fontWeight: FontWeight.w700,
            color: isWeekend ? AppTheme.loveRoseDark : AppTheme.muted(context),
          ),
        ),
      ),
    );
  }
}
