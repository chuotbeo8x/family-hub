import 'package:flutter/material.dart';
import '../l10n/app_locale.dart';
import '../utils/hub_clock.dart';
import '../theme/app_theme.dart';
import 'hub_components.dart';
import 'hub_select.dart';

/// Unified Vietnamese Date Picker Field replacing all free-text `dd/mm/yyyy` and `dd/mm` TextFields.
/// - When [dayMonthOnly] is false: opens Material 3 DatePicker (`dd/MM/yyyy`) with quick presets.
/// - When [dayMonthOnly] is true: opens a crisp Day + Month bottom sheet (`dd/MM`) ideal for birthdays.
class HubDatePickerField extends StatelessWidget {
  final String label;
  final String value; // 'dd/MM/yyyy' or 'dd/MM' or ''
  final ValueChanged<String> onChanged;
  final bool dayMonthOnly;
  final bool allowClear;
  final String? placeholder;
  final IconData leadingIcon;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final bool showQuickChips;

  const HubDatePickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.dayMonthOnly = false,
    this.allowClear = false,
    this.placeholder,
    this.leadingIcon = Icons.calendar_today_rounded,
    this.firstDate,
    this.lastDate,
    this.showQuickChips = false,
  });

  static String formatFullDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m/${dt.year}';
  }

  static String formatDayMonth(int day, int month) {
    return '${day.toString().padLeft(2, '0')}/${month.toString().padLeft(2, '0')}';
  }

  static DateTime? parseDate(String raw) {
    final clean = raw.trim();
    final full = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(clean);
    if (full != null) {
      final d = int.tryParse(full.group(1)!);
      final m = int.tryParse(full.group(2)!);
      final y = int.tryParse(full.group(3)!);
      if (d != null && m != null && y != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        return DateTime(y, m, d);
      }
    }
    final short = RegExp(r'^(\d{1,2})/(\d{1,2})$').firstMatch(clean);
    if (short != null) {
      final d = int.tryParse(short.group(1)!);
      final m = int.tryParse(short.group(2)!);
      if (d != null && m != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        return DateTime(hubNow().year, m, d);
      }
    }
    return null;
  }

  Future<void> _pick(BuildContext context) async {
    HubHaptics.selection();
    if (dayMonthOnly) {
      await _pickDayMonth(context);
      return;
    }
    final now = hubNow();
    final minDate = firstDate ?? DateTime(1920, 1, 1);
    final maxDate = lastDate ?? DateTime(now.year + 25, 12, 31);
    var initial = parseDate(value) ?? now;
    if (initial.isBefore(minDate)) initial = minDate;
    if (initial.isAfter(maxDate)) initial = maxDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: minDate,
      lastDate: maxDate,
      helpText: label,
      cancelText: context.l10n.commonCancel,
      confirmText: context.l10n.commonChooseDay,
    );
    if (picked != null) {
      onChanged(formatFullDate(picked));
    }
  }

  Future<void> _pickDayMonth(BuildContext context) async {
    final parsed = parseDate(value);
    var day = parsed?.day ?? 1;
    var month = parsed?.month ?? 1;

    await showHubAdaptiveSheet<void>(
      context: context,
      dialogMaxWidth: 480,
      sheetMaxWidth: HubBreakpoints.maxFormWidth,
      backgroundColor: AppTheme.cardColor(context),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final isDialog = ctx.hubUsesDialogOverlay;
          final maxDay = DateTime(2024, month + 1, 0).day; // 2024 leap year allows 29/02
          if (day > maxDay) day = maxDay;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, HubSpacing.sm, 20, HubSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!isDialog) ...[
                    const HubSheetHandle(),
                    const SizedBox(height: HubSpacing.sm),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: HubFontSize.title,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.ink(ctx),
                          ),
                        ),
                      ),
                      if (isDialog)
                        CloseButton(onPressed: () => Navigator.of(ctx).pop()),
                    ],
                  ),
                  const SizedBox(height: HubSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: HubSelectField<int>(
                          label: ctx.l10n.commonDate,
                          value: day,
                          searchable: false,
                          options: List.generate(
                            maxDay,
                            (i) => HubSelectOption(
                              value: i + 1,
                              label: ctx.l10n.pickerDayOption((i + 1).toString().padLeft(2, '0')),
                            ),
                          ),
                          onChanged: (v) {
                            if (v != null) setSheetState(() => day = v);
                          },
                        ),
                      ),
                      const SizedBox(width: HubSpacing.sm),
                      Expanded(
                        child: HubSelectField<int>(
                          label: ctx.l10n.calendarMonth,
                          value: month,
                          searchable: false,
                          options: List.generate(
                            12,
                            (i) => HubSelectOption(
                              value: i + 1,
                              label: ctx.l10n.pickerMonthOption((i + 1).toString().padLeft(2, '0')),
                            ),
                          ),
                          onChanged: (v) {
                            if (v != null) setSheetState(() => month = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: HubSpacing.md),
                  Row(
                    children: [
                      if (allowClear) ...[
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              onChanged('');
                              Navigator.of(ctx).pop();
                            },
                            child: Text(ctx.l10n.pickerClearDate),
                          ),
                        ),
                        const SizedBox(width: HubSpacing.xs),
                      ],
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(double.infinity, 48),
                          ),
                          onPressed: () {
                            onChanged(formatDayMonth(day, month));
                            Navigator.of(ctx).pop();
                          },
                          child: Text(ctx.l10n.pickerChooseValue(formatDayMonth(day, month))),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasValue = value.trim().isNotEmpty;
    final now = hubNow();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: HubRadius.smAll,
          onTap: () => _pick(context),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              prefixIcon: Icon(leadingIcon, size: 20),
              suffixIcon: hasValue && allowClear
                  ? IconButton(tooltip: context.l10n.pickerClearDate,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => onChanged(''),
                    )
                  : const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
            ),
            child: Text(
              hasValue
                  ? value
                  : (placeholder ?? context.l10n.commonChooseDay),
              style: TextStyle(
                fontSize: HubFontSize.small,
                fontWeight: hasValue ? FontWeight.w700 : FontWeight.w500,
                color: hasValue
                    ? AppTheme.ink(context)
                    : AppTheme.muted(context),
              ),
            ),
          ),
        ),
        if (showQuickChips && !dayMonthOnly) ...[
          const SizedBox(height: HubSpacing.xs),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _quickChip(context, context.l10n.commonToday, formatFullDate(now)),
              _quickChip(
                context,
                context.l10n.commonTomorrow,
                formatFullDate(now.add(const Duration(days: 1))),
              ),
              _quickChip(
                context,
                context.l10n.pickerPlusSevenDays,
                formatFullDate(now.add(const Duration(days: 7))),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _quickChip(BuildContext context, String labelText, String formatted) {
    final selected = value == formatted;
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      label: Text(labelText, style: const TextStyle(fontSize: HubFontSize.caption)),
      selected: selected,
      onSelected: (_) {
        HubHaptics.selection();
        onChanged(formatted);
      },
    );
  }
}

/// Unified Vietnamese 24h Time Picker Field replacing all free-text `HH:mm` TextFields.
class HubTimePickerField extends StatelessWidget {
  final String label;
  final String value; // 'HH:mm' or ''
  final ValueChanged<String> onChanged;
  final bool allowClear;
  final bool showQuickPresets;
  /// Quick time chips; null uses morning, noon, afternoon and evening.
  final List<({String label, String time})>? presets;

  const HubTimePickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.allowClear = false,
    this.showQuickPresets = true,
    this.presets,
  });

  static TimeOfDay parseTime(String raw) {
    final parts = raw.trim().split(':');
    if (parts.length == 2) {
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (h != null && m != null && h >= 0 && h < 24 && m >= 0 && m < 60) {
        return TimeOfDay(hour: h, minute: m);
      }
    }
    return const TimeOfDay(hour: 8, minute: 0);
  }

  static String formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pick(BuildContext context) async {
    HubHaptics.selection();
    final picked = await showTimePicker(
      context: context,
      initialTime: parseTime(value),
      helpText: label,
      cancelText: context.l10n.commonCancel,
      confirmText: context.l10n.pickerChooseTime,
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked != null) {
      onChanged(formatTime(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasValue = value.trim().isNotEmpty;
    final t = context.l10n;
    final presets = this.presets ??
        [
          (label: t.pickerTimeMorning('07:30'), time: '07:30'),
          (label: t.pickerTimeNoon('12:00'), time: '12:00'),
          (label: t.pickerTimeAfternoon('17:30'), time: '17:30'),
          (label: t.pickerTimeEvening('20:30'), time: '20:30'),
        ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: HubRadius.smAll,
          onTap: () => _pick(context),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              prefixIcon: const Icon(Icons.access_time_rounded, size: 20),
              suffixIcon: hasValue && allowClear
                  ? IconButton(tooltip: t.pickerClearTime,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => onChanged(''),
                    )
                  : const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
            ),
            child: Text(
              hasValue ? value : t.pickerChooseTime24h,
              style: TextStyle(
                fontSize: HubFontSize.small,
                fontWeight: hasValue ? FontWeight.w700 : FontWeight.w500,
                color: hasValue
                    ? AppTheme.ink(context)
                    : AppTheme.muted(context),
              ),
            ),
          ),
        ),
        if (showQuickPresets && presets.isNotEmpty) ...[
          const SizedBox(height: HubSpacing.xs),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: presets.map((p) {
              final active = value == p.time;
              return ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: Text(p.label, style: const TextStyle(fontSize: HubFontSize.caption)),
                selected: active,
                onSelected: (_) {
                  HubHaptics.selection();
                  onChanged(p.time);
                },
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}
