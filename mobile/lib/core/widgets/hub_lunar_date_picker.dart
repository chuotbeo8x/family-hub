import 'package:flutter/material.dart';

import '../l10n/app_locale.dart';
import '../theme/app_theme.dart';
import '../utils/lunar_calendar.dart';
import '../utils/date_format.dart';
import 'hub_components.dart';

/// A date picked either on the solar calendar or on the lunar calendar.
/// [solar] and [lunar] always describe the same day.
class HubDatePick {
  final bool byLunar;
  final SolarDate solar;
  final LunarDate lunar;

  const HubDatePick({
    required this.byLunar,
    required this.solar,
    required this.lunar,
  });

  factory HubDatePick.fromSolar(SolarDate solar, {bool byLunar = false}) =>
      HubDatePick(
        byLunar: byLunar,
        solar: solar,
        lunar: VietnameseLunarCalendar.solarToLunar(solar),
      );

  factory HubDatePick.fromLunar(LunarDate lunar) => HubDatePick(
        byLunar: true,
        solar: lunarToSolarSafe(lunar),
        lunar: lunar,
      );

  String lunarText([AppLocalizations? l10n]) {
    final t = l10n ?? appL10n;
    return lunar.leap
        ? t.lunarPickLunarShortLeap(lunar.day, lunar.month)
        : t.lunarPickLunarShort(lunar.day, lunar.month);
  }

  String solarText([AppLocalizations? l10n]) =>
      (l10n ?? appL10n).lunarPickSolarShort(solar.formatted);
}

/// Form field: shows both calendars ("Âm 10/10 · Dương 18/11/2026") and
/// opens [showHubLunarDatePicker].
class HubLunarDateField extends StatelessWidget {
  final String label;
  final HubDatePick? value;
  final ValueChanged<HubDatePick> onChanged;

  /// Pick only day and month on the lunar calendar (yearly giỗ of a
  /// family-tree person); no solar tab, no year.
  final bool lunarDayMonthOnly;

  const HubLunarDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.lunarDayMonthOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final v = value;
    final t = context.l10n;
    final String title;
    final String? subtitle;
    if (v == null) {
      title = t.commonChooseDay;
      subtitle = null;
    } else if (lunarDayMonthOnly) {
      title = v.lunarText(t);
      final next = nextSolarForLunarDayMonth(
          v.lunar.day, v.lunar.month, v.lunar.leap, DateTime.now());
      subtitle = t.lunarPickThisYear(next.formatted);
    } else if (v.byLunar) {
      title = v.lunarText(t);
      subtitle = v.solarText(t);
    } else {
      title = v.solarText(t);
      subtitle = v.lunarText(t);
    }
    return InkWell(
      borderRadius: HubRadius.smAll,
      onTap: () async {
        final picked = await showHubLunarDatePicker(
          context,
          initial: v,
          lunarDayMonthOnly: lunarDayMonthOnly,
        );
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_month_rounded),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: HubText.body(context).copyWith(
                fontWeight: FontWeight.w600,
                color: v == null ? AppTheme.muted(context) : AppTheme.ink(context),
              ),
            ),
            if (subtitle != null)
              Text(subtitle, style: HubText.caption(context)),
          ],
        ),
      ),
    );
  }
}

/// Next solar day (on/after [from]) of a yearly lunar day/month.
SolarDate nextSolarForLunarDayMonth(
    int day, int month, bool leap, DateTime from) {
  final ref = dateOnly(from);
  final refLunar =
      VietnameseLunarCalendar.solarToLunar(SolarDate.fromDateTime(ref));
  for (final y in [refLunar.year, refLunar.year + 1]) {
    final s = lunarToSolarSafe(LunarDate(
        day: day,
        month: month,
        year: y,
        leap: leap && lunarYearHasLeapMonth(y, month)));
    if (!s.toDateTime().isBefore(ref)) return s;
  }
  return lunarToSolarSafe(
      LunarDate(day: day, month: month, year: refLunar.year + 1));
}

Future<HubDatePick?> showHubLunarDatePicker(
  BuildContext context, {
  HubDatePick? initial,
  bool lunarDayMonthOnly = false,
}) {
  final now = DateTime.now();
  final start = initial ??
      HubDatePick.fromSolar(SolarDate.fromDateTime(now),
          byLunar: lunarDayMonthOnly);
  return showHubAdaptiveSheet<HubDatePick>(
    context: context,
    dialogMaxWidth: 520,
    sheetMaxWidth: HubBreakpoints.maxFormWidth,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _LunarPickerSheet(
      initial: start,
      lunarDayMonthOnly: lunarDayMonthOnly,
    ),
  );
}

class _LunarPickerSheet extends StatefulWidget {
  final HubDatePick initial;
  final bool lunarDayMonthOnly;
  const _LunarPickerSheet({
    required this.initial,
    required this.lunarDayMonthOnly,
  });

  @override
  State<_LunarPickerSheet> createState() => _LunarPickerSheetState();
}

class _LunarPickerSheetState extends State<_LunarPickerSheet> {
  late bool _byLunar = widget.lunarDayMonthOnly || widget.initial.byLunar;
  late DateTime _solar = widget.initial.solar.toDateTime();
  late int _lDay = widget.initial.lunar.day;
  late int _lMonth = widget.initial.lunar.month;
  late int _lYear = widget.initial.lunar.year;
  late bool _lLeap = widget.initial.lunar.leap;

  HubDatePick get _current {
    if (!_byLunar) {
      return HubDatePick.fromSolar(SolarDate.fromDateTime(_solar));
    }
    final leapOk = widget.lunarDayMonthOnly ||
        lunarYearHasLeapMonth(_lYear, _lMonth);
    return HubDatePick.fromLunar(LunarDate(
      day: _lDay,
      month: _lMonth,
      year: _lYear,
      leap: _lLeap && leapOk,
    ));
  }

  void _syncFromSolar() {
    final l = VietnameseLunarCalendar.solarToLunar(
        SolarDate.fromDateTime(_solar));
    _lDay = l.day;
    _lMonth = l.month;
    _lYear = l.year;
    _lLeap = l.leap;
  }

  void _syncFromLunar() {
    _solar = _current.solar.toDateTime();
  }

  @override
  Widget build(BuildContext context) {
    final pick = _current;
    final primary = Theme.of(context).colorScheme.primary;
    final showLeap = widget.lunarDayMonthOnly ||
        lunarYearHasLeapMonth(_lYear, _lMonth);
    final t = context.l10n;
    final preview = widget.lunarDayMonthOnly
        ? t.lunarPickThisYearFalls(nextSolarForLunarDayMonth(
                _lDay, _lMonth, _lLeap, DateTime.now())
            .formatted)
        : (_byLunar
            ? t.lunarPickSolarPreview(pick.solar.formatted,
                weekdayName(pick.solar.toDateTime().weekday, t))
            : t.lunarPickLunarPreview(pick.lunar.fullLabel));

    final isDialog = context.hubUsesDialogOverlay;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            HubSpacing.md, HubSpacing.sm, HubSpacing.md, HubSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!isDialog) ...[
              const HubSheetHandle(),
              HubGap.sm,
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t.commonChooseDay,
                      style: HubText.title(context).copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  CloseButton(onPressed: () => Navigator.of(context).pop()),
                ],
              ),
              HubGap.xs,
            ],
            if (!widget.lunarDayMonthOnly)
              HubSegmentedBar<bool>(
                value: _byLunar,
                items: [
                  (value: false, label: t.commonSolarCalendar, icon: null),
                  (value: true, label: t.commonLunarCalendar, icon: null),
                ],
                onChanged: (v) => setState(() {
                  if (v) {
                    _syncFromSolar();
                  } else {
                    _syncFromLunar();
                  }
                  _byLunar = v;
                }),
              ),
            HubGap.sm,
            if (!_byLunar)
              CalendarDatePicker(
                initialDate: _solar,
                firstDate: DateTime(1900),
                lastDate: DateTime(2100),
                onDateChanged: (d) => setState(() => _solar = d),
              )
            else ...[
              if (!widget.lunarDayMonthOnly)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: t.lunarPickPrevYear,
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () => setState(() => _lYear--),
                    ),
                    Text(
                      t.lunarPickYear(
                          VietnameseLunarCalendar.getCanChiYear(_lYear), '$_lYear'),
                      style: HubText.title(context),
                    ),
                    IconButton(
                      tooltip: t.lunarPickNextYear,
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () => setState(() => _lYear++),
                    ),
                  ],
                ),
              Text(t.lunarPickLunarMonth, style: HubText.label(context)),
              HubGap.xs,
              _Grid(
                count: 12,
                columns: 6,
                selected: _lMonth,
                accent: primary,
                onTap: (m) => setState(() => _lMonth = m),
              ),
              if (showLeap)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(t.lunarPickLeapMonth),
                  value: _lLeap,
                  onChanged: (v) => setState(() => _lLeap = v ?? false),
                ),
              HubGap.xs,
              Text(t.lunarPickLunarDay, style: HubText.label(context)),
              HubGap.xs,
              _Grid(
                count: 30,
                columns: 6,
                selected: _lDay,
                accent: primary,
                onTap: (d) => setState(() => _lDay = d),
              ),
            ],
            HubGap.sm,
            Container(
              padding: const EdgeInsets.all(HubSpacing.sm),
              decoration: BoxDecoration(
                color: AppTheme.tintSurface(context, primary),
                borderRadius: HubRadius.smAll,
              ),
              child: Text(
                preview,
                style: HubText.bodySmall(context).copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accentText(context, primary),
                ),
              ),
            ),
            HubGap.md,
            FilledButton(
              style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50)),
              onPressed: () => Navigator.pop(context, _current),
              child: Text(t.lunarPickThisDay),
            ),
          ],
        ),
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  final int count;
  final int columns;
  final int selected;
  final Color accent;
  final ValueChanged<int> onTap;

  const _Grid({
    required this.count,
    required this.columns,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: columns,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: HubSpacing.xxs,
      crossAxisSpacing: HubSpacing.xxs,
      childAspectRatio: 1.6,
      children: [
        for (var i = 1; i <= count; i++)
          DecoratedBox(
            decoration: BoxDecoration(
              color: i == selected
                  ? AppTheme.tintSurface(context, accent)
                  : AppTheme.subtleBg(context),
              borderRadius: HubRadius.smAll,
            ),
            child: HubClickable(
              borderRadius: HubRadius.smAll,
              onTap: () => onTap(i),
              child: Center(
                child: Text(
                  '$i',
                  style: HubText.bodySmall(context).copyWith(
                    fontWeight: i == selected ? FontWeight.w700 : null,
                    color: i == selected
                        ? AppTheme.accentText(context, accent)
                        : AppTheme.ink(context),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
