import 'package:flutter/material.dart';
import '../l10n/app_locale.dart';
import '../theme/app_theme.dart';
import '../utils/vietnamese_utils.dart';
import 'hub_components.dart';

/// Option descriptor for [HubSelectField] and [HubChoiceChips].
class HubSelectOption<T> {
  final T value;
  final String label;
  final String? subtitle;
  final String? group;
  final IconData? icon;
  final Color? color;
  final String? searchKeywords;
  final String Function(String query)? labelForQuery;
  final String? Function(String query)? subtitleForQuery;

  const HubSelectOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.group,
    this.icon,
    this.color,
    this.searchKeywords,
    this.labelForQuery,
    this.subtitleForQuery,
  });
}

/// Lựa chọn thứ trong tuần (T2…CN), giá trị theo [DateTime] (1 = thứ Hai).
List<HubSelectOption<int>> weekdayShortOptions([AppLocalizations? l10n]) => [
      for (var d = DateTime.monday; d <= DateTime.sunday; d++)
        HubSelectOption(value: d, label: weekdayShortName(d, l10n)),
    ];

/// Opens the custom bottom-sheet picker directly (useful for compact filter pills).
Future<HubSelectPickResult<T>?> showHubSelectSheet<T>({
  required BuildContext context,
  required String title,
  required List<HubSelectOption<T>> options,
  required T? selectedValue,
  bool allowClear = false,
  String? clearLabel,
  bool? searchable,
  String? searchHint,
  T? Function(String query)? customValueBuilder,
  bool normalizePunctuationSearch = false,
}) {
  final showSearch = searchable ?? (options.length >= 6);
  return showHubAdaptiveSheet<HubSelectPickResult<T>>(
    context: context,
    dialogMaxWidth: 520,
    sheetMaxWidth: HubBreakpoints.maxFormWidth,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.cardColor(context),
    builder: (ctx) => _HubSelectSheet<T>(
      title: title,
      options: options,
      selectedValue: selectedValue,
      allowClear: allowClear,
      clearLabel: clearLabel,
      showSearch: showSearch,
      searchHint: searchHint,
      customValueBuilder: customValueBuilder,
      normalizePunctuationSearch: normalizePunctuationSearch,
    ),
  );
}

class HubSelectPickResult<T> {
  final T? value;
  const HubSelectPickResult(this.value);
}

/// Custom searchable bottom-sheet Select replacing cramped default Flutter Dropdowns.
/// Automatically enables Vietnamese accent-insensitive search when options >= 6.
class HubSelectField<T> extends StatelessWidget {
  final String label;
  final String? sheetTitle;
  final String? placeholder;
  final String? helperText;
  final T? value;
  final List<HubSelectOption<T>> options;
  final ValueChanged<T?> onChanged;
  final IconData? leadingIcon;
  final bool allowClear;
  final String? clearLabel;
  final bool? searchable;
  final bool? enableSearch;
  final String? searchHint;
  final bool enabled;
  final T? Function(String query)? customValueBuilder;
  final String? fallbackLabel;
  final bool normalizePunctuationSearch;

  const HubSelectField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.sheetTitle,
    this.placeholder,
    this.helperText,
    this.leadingIcon,
    this.allowClear = false,
    this.clearLabel,
    this.searchable,
    this.enableSearch,
    this.searchHint,
    this.enabled = true,
    this.customValueBuilder,
    this.fallbackLabel,
    this.normalizePunctuationSearch = false,
  });

  HubSelectOption<T>? _findSelected() {
    for (final o in options) {
      if (o.value == value) return o;
    }
    return null;
  }

  Future<void> _openPicker(BuildContext context) async {
    if (!enabled) return;
    final picked = await showHubSelectSheet<T>(
      context: context,
      title: sheetTitle ?? label,
      options: options,
      selectedValue: value,
      allowClear: allowClear,
      clearLabel: clearLabel,
      searchable: searchable ?? enableSearch,
      searchHint: searchHint,
      customValueBuilder: customValueBuilder,
      normalizePunctuationSearch: normalizePunctuationSearch,
    );
    if (picked != null) {
      onChanged(picked.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _findSelected();
    final rawFallback = selected == null && value != null
        ? (fallbackLabel ??
            (customValueBuilder != null ? value.toString() : null))
        : null;
    final customText = rawFallback != null && rawFallback.trim().isNotEmpty
        ? rawFallback.trim()
        : null;
    final hasSelection = selected != null || customText != null;
    final dark = AppTheme.isDark(context);
    final iconToShow = selected?.icon ?? leadingIcon;
    final iconColor = selected?.color ?? AppTheme.primaryEmeraldDark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label.isNotEmpty) ...[
          Text(
            label,
            style: TextStyle(
              fontSize: HubFontSize.caption,
              fontWeight: FontWeight.w700,
              color: AppTheme.muted(context),
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
        ],
        Opacity(
          opacity: enabled ? 1.0 : 0.55,
          child: InkWell(
            onTap: enabled ? () => _openPicker(context) : null,
            borderRadius: HubRadius.smAll,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md, vertical: HubSpacing.sm),
              decoration: BoxDecoration(
                color: dark ? AppTheme.primaryDeepPine : AppTheme.warmIvoryBg,
                borderRadius: HubRadius.smAll,
                border: Border.all(
                  color: hasSelection
                      ? iconColor.withValues(alpha: 0.4)
                      : (dark
                          ? AppTheme.inkBody
                          : AppTheme.borderNeutral),
                ),
              ),
              child: Row(
                children: [
                  if (iconToShow != null) ...[
                    Icon(iconToShow, size: 19, color: iconColor),
                    const SizedBox(width: HubSpacing.xs),
                  ],
                  Expanded(
                    child: selected != null
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                selected.label,
                                style: TextStyle(
                                  fontSize: HubFontSize.small,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.ink(context),
                                ),
                              ),
                              if (selected.subtitle != null &&
                                  selected.subtitle!.isNotEmpty) ...[
                                const SizedBox(height: HubSpacing.xxs),
                                Text(
                                  selected.subtitle!,
                                  style: TextStyle(
                                    fontSize: HubFontSize.caption,
                                    color: AppTheme.muted(context),
                                  ),
                                ),
                              ],
                            ],
                          )
                        : (customText != null
                            ? Text(
                                customText,
                                style: TextStyle(
                                  fontSize: HubFontSize.small,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.ink(context),
                                ),
                              )
                            : Text(
                                placeholder ?? context.l10n.selectTapToChoose,
                                style: TextStyle(
                                  fontSize: HubFontSize.small,
                                  color: AppTheme.muted(context),
                                ),
                              )),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: AppTheme.muted(context),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (helperText != null) ...[
          const SizedBox(height: HubSpacing.xxs),
          Text(
            helperText!,
            style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(context)),
          ),
        ],
      ],
    );
  }
}

class _HubSelectSheet<T> extends StatefulWidget {
  final String title;
  final List<HubSelectOption<T>> options;
  final T? selectedValue;
  final bool allowClear;
  final String? clearLabel;
  final bool showSearch;
  final String? searchHint;
  final T? Function(String query)? customValueBuilder;
  final bool normalizePunctuationSearch;

  const _HubSelectSheet({
    required this.title,
    required this.options,
    required this.selectedValue,
    required this.allowClear,
    this.clearLabel,
    required this.showSearch,
    this.searchHint,
    this.customValueBuilder,
    this.normalizePunctuationSearch = false,
  });

  @override
  State<_HubSelectSheet<T>> createState() => _HubSelectSheetState<T>();
}

class _HubSelectSheetState<T> extends State<_HubSelectSheet<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final trimmedQuery = _query.trim();
    final geoQuery = widget.normalizePunctuationSearch
        ? VietnamLocationCatalog.normalizeGeo(trimmedQuery)
        : '';
    final filtered = trimmedQuery.isEmpty
        ? widget.options
        : widget.options.where((o) {
            final dynamicLabel = o.labelForQuery?.call(_query);
            final dynamicSub = o.subtitleForQuery?.call(_query);
            final hay =
                '${o.label} ${dynamicLabel ?? ""} ${o.subtitle ?? ""} ${dynamicSub ?? ""} ${o.group ?? ""} ${o.searchKeywords ?? ""}';
            if (matchesVietnameseQuery(hay, _query)) return true;
            return geoQuery.isNotEmpty &&
                VietnamLocationCatalog.normalizeGeo(hay).contains(geoQuery);
          }).toList();

    final normQuery = normalizeVietnamese(trimmedQuery);
    final hasExactOption = trimmedQuery.isNotEmpty &&
        widget.options.any((o) {
          final dynamicLabel = o.labelForQuery?.call(_query) ?? o.label;
          if (normalizeVietnamese(o.label) == normQuery ||
              normalizeVietnamese(dynamicLabel) == normQuery ||
              normalizeVietnamese(o.value.toString()) == normQuery) {
            return true;
          }
          if (geoQuery.isEmpty) return false;
          return VietnamLocationCatalog.normalizeGeo(o.label) == geoQuery ||
              VietnamLocationCatalog.normalizeGeo(dynamicLabel) == geoQuery ||
              VietnamLocationCatalog.normalizeGeo(o.value.toString()) ==
                  geoQuery;
        });
    final customCandidate = (widget.customValueBuilder != null &&
            trimmedQuery.isNotEmpty &&
            !hasExactOption)
        ? widget.customValueBuilder!(trimmedQuery)
        : null;

    final grouped = <String, List<HubSelectOption<T>>>{};
    for (final o in filtered) {
      grouped.putIfAbsent(o.group ?? '', () => []).add(o);
    }

    final isDialog = context.hubUsesDialogOverlay;
    final initialSize =
        widget.options.length <= 5 ? 0.52 : (widget.showSearch ? 0.78 : 0.65);

    Widget buildHeader() => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            isDialog ? HubSpacing.sm : HubSpacing.md,
            isDialog ? HubSpacing.xs : HubSpacing.md,
            HubSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: HubFontSize.title,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (widget.allowClear && widget.selectedValue != null) ...[
                const SizedBox(width: HubSpacing.xs),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isDialog
                        ? 200.0
                        : MediaQuery.sizeOf(context).width * 0.45,
                  ),
                  child: TextButton(
                    onPressed: () => Navigator.of(context)
                        .pop(HubSelectPickResult<T>(null)),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        widget.clearLabel ?? context.l10n.selectClear,
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                ),
              ],
              if (isDialog) ...[
                const SizedBox(width: HubSpacing.xxs),
                CloseButton(onPressed: () => Navigator.of(context).pop()),
              ],
            ],
          ),
        );

    final searchField = widget.showSearch
        ? Padding(
            padding: const EdgeInsets.fromLTRB(
                HubSpacing.md, 0, HubSpacing.md, HubSpacing.sm),
            child: TextField(
              decoration: InputDecoration(
                hintText: widget.searchHint ?? context.l10n.adminSearch,
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: HubSpacing.sm, vertical: HubSpacing.sm),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          )
        : null;

    final listChildren = <Widget>[
      if (customCandidate != null)
        Padding(
          padding: const EdgeInsets.only(bottom: HubSpacing.xs),
          child: SoftSurfaceCard(
            padding: const EdgeInsets.symmetric(
              horizontal: HubSpacing.md,
              vertical: HubSpacing.sm,
            ),
            border: Border.all(
              color: AppTheme.primaryEmerald.withValues(alpha: 0.45),
            ),
            onTap: () => Navigator.of(context)
                .pop(HubSelectPickResult<T>(customCandidate)),
            child: Row(
              children: [
                const SoftIconBadge(
                  icon: Icons.edit_location_alt_outlined,
                  color: AppTheme.primaryEmerald,
                  size: 36,
                ),
                const SizedBox(width: HubSpacing.sm),
                Expanded(
                  child: Text(
                    context.l10n.selectUseTyped(trimmedQuery),
                    style: TextStyle(
                      fontSize: HubFontSize.body,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      for (final entry in grouped.entries) ...[
        if (entry.key.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
                HubSpacing.xxs, HubSpacing.sm, HubSpacing.xxs, HubSpacing.xs),
            child: Text(
              entry.key,
              style: TextStyle(
                fontSize: HubFontSize.caption,
                fontWeight: FontWeight.w700,
                color: AppTheme.muted(context),
              ),
            ),
          ),
        for (final o in entry.value)
          Padding(
            padding: const EdgeInsets.only(bottom: HubSpacing.xs),
            child: _buildOptionCard(context, o),
          ),
      ],
      if (filtered.isEmpty && customCandidate == null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Center(
            child: Text(
              context.l10n.selectNotFound,
              style: TextStyle(color: AppTheme.muted(context)),
            ),
          ),
        ),
    ];

    if (isDialog) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          buildHeader(),
          if (searchField != null) searchField,
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                  HubSpacing.md, 2, HubSpacing.md, 20),
              children: listChildren,
            ),
          ),
        ],
      );
    }

    return DraggableScrollableSheet(
      initialChildSize: initialSize,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (ctx, scrollCtrl) => Column(
        children: [
          const SizedBox(height: HubSpacing.xs),
          const HubSheetHandle(),
          buildHeader(),
          if (searchField != null) searchField,
          Expanded(
            child: ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(
                  HubSpacing.md, 2, HubSpacing.md, 20),
              children: listChildren,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionCard(BuildContext context, HubSelectOption<T> o) {
    final isSelected = o.value == widget.selectedValue;
    final accent = o.color ?? AppTheme.primaryEmerald;
    final dark = AppTheme.isDark(context);
    final displayLabel = o.labelForQuery?.call(_query) ?? o.label;
    final displaySubtitle =
        o.subtitleForQuery != null ? o.subtitleForQuery!(_query) : o.subtitle;

    return SoftSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md, vertical: HubSpacing.sm),
      color: isSelected ? AppTheme.tintSurface(context, accent) : null,
      border: Border.all(
        color: isSelected
            ? Colors.transparent
            : (dark ? AppTheme.inkBody : AppTheme.borderNeutral),
      ),
      onTap: () => Navigator.of(context).pop(HubSelectPickResult<T>(o.value)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (o.icon != null) ...[
            SoftIconBadge(
              icon: o.icon!,
              color: accent,
              size: 36,
            ),
            const SizedBox(width: HubSpacing.sm),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayLabel,
                  style: TextStyle(
                    fontSize: HubFontSize.body,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w700,
                    color: AppTheme.ink(context),
                  ),
                ),
                if (displaySubtitle != null && displaySubtitle.isNotEmpty) ...[
                  const SizedBox(height: HubSpacing.xxs),
                  Text(
                    displaySubtitle,
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      height: 1.35,
                      color: AppTheme.muted(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (isSelected) ...[
            const SizedBox(width: HubSpacing.xs),
            Icon(Icons.check_circle_rounded, color: accent, size: 22),
          ],
        ],
      ),
    );
  }
}

/// 1-tap Choice Chips for short 2–5 option selections directly inline on a form.
class HubChoiceChips<T> extends StatelessWidget {
  final String label;
  final T? value;
  final List<HubSelectOption<T>> options;
  final ValueChanged<T>? onChanged;
  final Color? accentColor;

  const HubChoiceChips({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final chips = options.length <= 3
        ? Row(
            children: [
              for (var i = 0; i < options.length; i++) ...[
                if (i > 0) const SizedBox(width: HubSpacing.xs),
                Expanded(child: chip(options[i], expand: true)),
              ],
            ],
          )
        : Wrap(
            spacing: 8,
            runSpacing: 8,
            children: options.map((o) => chip(o)).toList(),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label.isNotEmpty) ...[
          Text(
            label,
            style: TextStyle(
              fontSize: HubFontSize.caption,
              fontWeight: FontWeight.w700,
              color: AppTheme.muted(context),
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
        ],
        // Up to 3 options share one row in equal widths (never wrap to a
        // lonely second line); more options wrap.
        onChanged == null ? Opacity(opacity: 0.55, child: chips) : chips,
      ],
    );
  }

  Widget chip(HubSelectOption<T> o, {bool expand = false}) => _HubChip(
        label: o.label,
        icon: o.icon,
        color: o.color ?? accentColor,
        selected: o.value == value,
        expand: expand,
        onTap: onChanged == null ? null : () => onChanged!(o.value),
      );
}

/// Several picks from a short list, same chip look as [HubChoiceChips].
class HubMultiChips<T> extends StatelessWidget {
  final String label;
  final Set<T> values;
  final List<HubSelectOption<T>> options;
  final ValueChanged<Set<T>>? onChanged;
  final Color? accentColor;

  /// Equal-width chips on one row (short labels like T2…CN).
  final bool oneRow;

  const HubMultiChips({
    super.key,
    required this.label,
    required this.values,
    required this.options,
    this.onChanged,
    this.accentColor,
    this.oneRow = false,
  });

  Widget _chip(HubSelectOption<T> o, {bool expand = false}) => Semantics(
        checked: values.contains(o.value),
        child: _HubChip(
          label: o.label,
          icon: o.icon,
          color: o.color ?? accentColor,
          selected: values.contains(o.value),
          expand: expand,
          onTap: onChanged == null
              ? null
              : () {
                  final next = <T>{...values};
                  if (!next.remove(o.value)) next.add(o.value);
                  onChanged!(next);
                },
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label.isNotEmpty) ...[
          Text(
            label,
            style: TextStyle(
              fontSize: HubFontSize.caption,
              fontWeight: FontWeight.w700,
              color: AppTheme.muted(context),
            ),
          ),
          const SizedBox(height: HubSpacing.xs),
        ],
        if (oneRow)
          Row(
            children: [
              for (var i = 0; i < options.length; i++) ...[
                if (i > 0) const SizedBox(width: HubSpacing.xxs),
                Expanded(child: _chip(options[i], expand: true)),
              ],
            ],
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final o in options) _chip(o)],
          ),
      ],
    );
  }
}

class _HubChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? color;
  final bool selected;
  final bool expand;
  final VoidCallback? onTap;

  const _HubChip({
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    this.expand = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final c = color ?? AppTheme.primaryEmerald;
    return HubClickable(
      borderRadius: HubRadius.pillAll,
      onTap: onTap,
      child: AnimatedContainer(
        duration: HubMotion.fast,
        alignment: expand ? Alignment.center : null,
        // Equal-width row: tighter padding and no icon so labels fit.
        padding: EdgeInsets.symmetric(
            horizontal: expand ? HubSpacing.xxs : HubSpacing.sm,
            vertical: HubSpacing.xs),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.tintSurface(context, c)
              : (dark ? AppTheme.primaryDeepPine : AppTheme.warmIvoryBg),
          borderRadius: HubRadius.pillAll,
          border: Border.all(
            color: selected
                ? Colors.transparent
                : (dark
                    ? AppTheme.inkBody
                    : AppTheme.borderNeutral),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null && !expand) ...[
              Icon(
                icon,
                size: 16,
                color: AppTheme.accentText(context, c),
              ),
              const SizedBox(width: HubSpacing.xs),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? AppTheme.accentText(context, c)
                      : AppTheme.ink(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reusable searchable Vietnam Province/City picker (34 provinces/cities grouped by region,
/// with optional pre-7/2025 historical provinces and custom free-text entry for genealogy).
class HubProvincePicker extends StatelessWidget {
  final String? label;
  final String value;
  final ValueChanged<String> onChanged;
  final String? helperText;
  final bool includeLegacyProvinces;
  final bool allowCustomText;

  const HubProvincePicker({
    super.key,
    this.label,
    required this.value,
    required this.onChanged,
    this.helperText,
    this.includeLegacyProvinces = false,
    this.allowCustomText = false,
  });

  @override
  Widget build(BuildContext context) {
    final options = <HubSelectOption<String>>[
      for (final p in VietnamLocationCatalog.provinces)
        HubSelectOption<String>(
          value: p.name,
          label: p.name,
          labelForQuery: (q) {
            final former = VietnamLocationCatalog.matchedFormerProvince(p, q);
            return former == null
                ? p.name
                : context.l10n.provinceWithFormer(p.name, former);
          },
          group: regionLabel(p.region, context.l10n),
          icon: Icons.location_on_outlined,
          color: AppTheme.accentSky,
          searchKeywords: [
            VietnamLocationCatalog.normalizeGeo(p.name),
            for (final f in p.formerProvinces) ...[
              f,
              f.replaceAll(' - ', ' '),
              VietnamLocationCatalog.normalizeGeo(f),
            ],
            for (final e in VietnamLocationCatalog.legacyProvinceMap.entries)
              if (e.value == p.name) ...[
                e.key,
                VietnamLocationCatalog.normalizeGeo(e.key),
              ],
          ].join(' '),
        ),
      if (includeLegacyProvinces)
        for (final h in VietnamLocationCatalog.historicalProvinces)
          HubSelectOption<String>(
            value: h.oldName,
            label: context.l10n.provinceNowIs(h.oldName, h.newName),
            group: context.l10n.provinceOldGroup,
            icon: Icons.history_edu_outlined,
            color: AppTheme.primaryAmberDark,
            searchKeywords: [
              h.oldName,
              h.oldName.replaceAll(' - ', ' '),
              VietnamLocationCatalog.normalizeGeo(h.oldName),
              for (final e in VietnamLocationCatalog.legacyProvinceMap.entries)
                if (VietnamLocationCatalog.normalizeGeo(e.key) ==
                    VietnamLocationCatalog.normalizeGeo(h.oldName))
                  e.key,
              h.newName,
              VietnamLocationCatalog.normalizeGeo(h.newName),
            ].join(' '),
          ),
    ];

    final trimmed = value.trim();
    final String? effectiveValue;
    if (trimmed.isEmpty) {
      effectiveValue = null;
    } else if (includeLegacyProvinces) {
      effectiveValue = trimmed;
    } else {
      effectiveValue =
          VietnamLocationCatalog.resolveCurrentProvinceName(trimmed) ?? trimmed;
    }

    return HubSelectField<String>(
      label: label ?? context.l10n.provinceLivingLabel,
      placeholder: context.l10n.provinceChoose,
      helperText: helperText,
      value: effectiveValue,
      options: options,
      leadingIcon: Icons.location_on_outlined,
      allowClear: true,
      searchable: true,
      normalizePunctuationSearch: true,
      customValueBuilder: allowCustomText ? (q) => q.trim() : null,
      fallbackLabel: allowCustomText ? effectiveValue : null,
      onChanged: (v) => onChanged(v ?? ''),
    );
  }
}
