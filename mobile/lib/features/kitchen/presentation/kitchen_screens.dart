import 'package:flutter/material.dart';

import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_select.dart';
import '../../care/presentation/care_screens.dart';
import '../../../core/l10n/app_locale.dart';
import '../../../core/utils/hub_clock.dart';

// Bếp nhà: menu by real date and meal, the family's dishes with their
// ingredients, and the shared shopping list.

String _dm(DateTime d) => '${d.day}/${d.month}';

/// "Thứ 2, 3/12/2026", with "Hôm nay · " in front for today.
String _dayTitle(AppLocalizations t, DateTime day, {bool isToday = false}) {
  final s = t.commonWeekdayDate(weekdayName(day.weekday, t), '${_dm(day)}/${day.year}');
  return isToday ? t.kitchenTodayPrefix(s) : s;
}

String _shopDayTitle(AppLocalizations t, DateTime day) =>
    t.kitchenShopForDayTitle(weekdayName(day.weekday, t), _dm(day));

/// Opens a kitchen view as its own page (from Today).
Future<void> openKitchenPage(BuildContext context, {bool shopping = false}) =>
    Navigator.of(context).push(HubPageRoute<void>(
      builder: (_) => Scaffold(
        backgroundColor: AppTheme.canvasColor(context),
        appBar: AppBar(title: Text(shopping ? context.l10n.kitchenShopping : context.l10n.kitchenMenu)),
        body: shopping ? const ShoppingListView() : const MealPlanView(),
      ),
    ));

// =========================================================================
// MENU
// =========================================================================

class MealPlanView extends StatefulWidget {
  final bool embedded;
  const MealPlanView({super.key, this.embedded = false});

  @override
  State<MealPlanView> createState() => _MealPlanViewState();
}

class _MealPlanViewState extends State<MealPlanView> {
  DateTime _monday = weekStartOf(hubNow());
  String? _selectedDayKey;

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final canEdit = state.canEditKitchen();
    final today = hubNow();
    final days = [
      for (var i = 0; i < 7; i++)
        DateTime(_monday.year, _monday.month, _monday.day + i),
    ];
    final sunday = days.last;
    final todayKey = menuDayKey(today);
    final isThisWeek = menuDayKey(_monday) == menuDayKey(weekStartOf(today));
    final weekEmpty = days.every((d) => state.dishesOfDay(d).isEmpty);
    final selectedDay = (_selectedDayKey == null
            ? null
            : days.where((d) => menuDayKey(d) == _selectedDayKey).firstOrNull) ??
        days.where((d) => menuDayKey(d) == todayKey).firstOrNull ??
        days.first;
    final selectedKey = menuDayKey(selectedDay);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        final isWide = availableWidth >= HubBreakpoints.expanded;
        final isSplit = !widget.embedded && isWide;

        return HubListDetail(
          forceSinglePane: widget.embedded,
          listBuilder: (listCtx, split) => ListView(
            physics: AppTheme.scrollPhysics,
            padding: hubPagePadding(
              listCtx,
              top: 8,
              bottom: 28,
              availableWidth: HubLayoutScope.availableWidthOf(listCtx),
            ),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: listCtx.l10n.commonPrevWeek,
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () => setState(() {
                      _monday = DateTime(_monday.year, _monday.month, _monday.day - 7);
                      _selectedDayKey = null;
                    }),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(isThisWeek ? listCtx.l10n.commonThisWeek : listCtx.l10n.commonWeekRange(_dm(_monday), _dm(sunday)),
                              style: HubText.heading(listCtx)),
                        ),
                        if (isThisWeek)
                          Text('${_dm(_monday)} – ${_dm(sunday)}', style: HubText.caption(listCtx)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: listCtx.l10n.commonNextWeek,
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: () => setState(() {
                      _monday = DateTime(_monday.year, _monday.month, _monday.day + 7);
                      _selectedDayKey = null;
                    }),
                  ),
                ],
              ),
              HubGap.xs,
              Row(
                children: [
                  if (canEdit) ...[
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.shopping_cart_outlined, size: 18),
                        label: hubButtonLabel(listCtx.l10n.kitchenShopForWeek),
                        onPressed: weekEmpty
                            ? null
                            : () => showShoppingFromMenu(listCtx, days,
                                title: listCtx.l10n.kitchenShopForWeekTitle(_dm(_monday), _dm(sunday))),
                      ),
                    ),
                    HubGap.xs,
                  ] else
                    const Spacer(),
                  IconButton.outlined(
                    tooltip: listCtx.l10n.commonMore,
                    icon: const Icon(Icons.more_horiz_rounded),
                    onPressed: () => _menu(listCtx, state),
                  ),
                ],
              ),
              HubGap.sm,
              SoftSurfaceCard(
                padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
                child: Column(
                  children: [
                    for (var i = 0; i < days.length; i++) ...[
                      if (i > 0) Divider(height: 1, indent: 68, endIndent: 16, color: AppTheme.divider(listCtx)),
                      _DayRow(
                        day: days[i],
                        isToday: menuDayKey(days[i]) == todayKey,
                        selected: split && menuDayKey(days[i]) == selectedKey,
                        onTapOverride: split
                            ? () => setState(() => _selectedDayKey = menuDayKey(days[i]))
                            : null,
                      ),
                    ],
                  ],
                ),
              ),
              HubGap.md,
              const DietTagsSection(),
            ],
          ),
          detailPane: isSplit
              ? _DayMealDetailPane(
                  key: ValueKey(selectedKey),
                  day: selectedDay,
                  isToday: selectedKey == todayKey,
                )
              : null,
        );
      },
    );
  }

  Future<void> _menu(BuildContext context, FamilyHubState state) async {
    final canEdit = state.canEditKitchen();
    final pick = await showHubActionSheet<String>(
      context: context,
      actions: [
        if (canEdit)
          HubSheetAction('copy', context.l10n.kitchenCopyLastWeek, Icons.content_copy_rounded),
        HubSheetAction('dishes', context.l10n.kitchenFamilyDishes, Icons.menu_book_rounded),
        if (canEdit)
          HubSheetAction('slots', context.l10n.kitchenChooseMeals, Icons.view_agenda_outlined),
      ],
    );
    if (!context.mounted) return;
    switch (pick) {
      case 'copy':
        if (!state.canEditKitchen()) return;
        final n = state.copyLastWeekMenu(_monday);
        showHubSnackBar(context,
            n == 0 ? context.l10n.kitchenNothingToCopy : context.l10n.kitchenCopiedDays(n),
            icon: Icons.content_copy_rounded);
      case 'dishes':
        Navigator.of(context).push(HubPageRoute<void>(builder: (_) => const DishLibraryScreen()));
      case 'slots':
        showMealSlotsForm(context);
    }
  }
}

class _DayMealDetailPane extends StatelessWidget {
  final DateTime day;
  final bool isToday;
  const _DayMealDetailPane({super.key, required this.day, required this.isToday});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final canEdit = state.canEditKitchen();
    final dishesOfDay = state.dishesOfDay(day);
    final conflicts = state.dietConflictsForDishes(dishesOfDay);

    return ListView(
      padding: hubPagePadding(
        context,
        top: HubSpacing.lg,
        bottom: HubSpacing.xl,
        availableWidth: HubLayoutScope.availableWidthOf(context),
      ),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Row(
            children: [
              SoftIconBadge(
                icon: Icons.restaurant_menu_rounded,
                color: isToday ? AppTheme.primaryEmerald : AppTheme.accentTeal,
                size: 44,
              ),
              HubGap.sm,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _dayTitle(context.l10n, day, isToday: isToday),
                      style: HubText.heading(context),
                    ),
                    HubGap.xxs,
                    Text(
                      dishesOfDay.isEmpty
                          ? context.l10n.kitchenNoMenuForDay
                          : context.l10n.kitchenDishesInDay(dishesOfDay.length),
                      style: HubText.caption(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (conflicts.isNotEmpty) ...[
          HubGap.sm,
          SoftSurfaceCard(
            role: HubColors.warning(context),
            boxShadow: const [],
            padding: const EdgeInsets.all(HubSpacing.sm),
            child: Text(
              context.l10n.kitchenWarningLine(conflicts.join('; ')),
              style: HubText.bodySmall(context).copyWith(color: HubColors.warning(context).onTint),
            ),
          ),
        ],
        for (final slot in state.mealSlots) ...[
          HubGap.md,
          SoftSurfaceCard(
            padding: const EdgeInsets.all(HubSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(mealSlotLabel(slot, l10n: context.l10n), style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
                HubGap.xs,
                Wrap(
                  spacing: HubSpacing.xs,
                  runSpacing: HubSpacing.xs,
                  children: [
                    for (final d in state.dishesFor(day, slot))
                      InputChip(
                        label: Text(d),
                        onDeleted: canEdit
                            ? () {
                                state.setDishes(day, slot, [...state.dishesFor(day, slot)]..remove(d));
                              }
                            : null,
                      ),
                    if (canEdit)
                      ActionChip(
                        avatar: const Icon(Icons.add_rounded, size: 18),
                        label: Text(context.l10n.kitchenAddDish),
                        onPressed: () async {
                          final name = await pickDish(context);
                          if (name == null) return;
                          state.setDishes(day, slot, [...state.dishesFor(day, slot), name]);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
        if (canEdit) ...[
          HubGap.lg,
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
            icon: const Icon(Icons.shopping_cart_outlined),
            label: hubButtonLabel(context.l10n.kitchenShopForDay),
            onPressed: dishesOfDay.isEmpty
                ? null
                : () => showShoppingFromMenu(
                      context,
                      [day],
                      title: _shopDayTitle(context.l10n, day),
                    ),
          ),
        ],
      ],
    );
  }
}

class _DayRow extends StatelessWidget {
  final DateTime day;
  final bool isToday;
  final bool selected;
  final VoidCallback? onTapOverride;
  const _DayRow({
    required this.day,
    required this.isToday,
    this.selected = false,
    this.onTapOverride,
  });

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final slots = state.mealSlots;
    final lines = <String>[
      for (final s in slots)
        if (state.dishesFor(day, s).isNotEmpty)
          '${slots.length > 1 ? '${mealSlotLabel(s, short: true, l10n: context.l10n)}: ' : ''}${state.dishesFor(day, s).join(', ')}',
    ];
    final conflicts = state.dietConflictsForDishes(state.dishesOfDay(day));
    final accent = isToday ? AppTheme.primaryEmerald : AppTheme.accentTeal;
    return ListTile(
      tileColor: selected ? AppTheme.tintSurface(context, accent) : null,
      onTap: onTapOverride ?? () => showDayMenuSheet(context, day),
      leading: CircleAvatar(
        backgroundColor: AppTheme.tintSurface(context, accent),
        child: Text(
          weekdayShortName(day.weekday, context.l10n),
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.caption, color: accent),
        ),
      ),
      title: Text(
        context.l10n.commonWeekdayDate(isToday ? context.l10n.commonToday : weekdayName(day.weekday, context.l10n), _dm(day)),
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(lines.isEmpty ? context.l10n.kitchenNoMenu : lines.join('\n'),
              style: TextStyle(
                  fontSize: HubFontSize.caption,
                  color: lines.isEmpty ? AppTheme.muted(context) : null)),
          if (conflicts.isNotEmpty)
            Text(conflicts.join('; '),
                style: TextStyle(fontSize: HubFontSize.caption, color: HubColors.warning(context).fg)),
        ],
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 20,
        color: selected ? AppTheme.accentText(context, accent) : AppTheme.muted(context),
      ),
    );
  }
}

/// A day's menu: dishes by meal, add from the family's dishes or a new
/// name, and send the day's ingredients to the shopping list.
Future<void> showDayMenuSheet(BuildContext context, DateTime day) {
  final state = FamilyHubScope.of(context);
  return showHubAdaptiveSheet<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
      final canEdit = state.canEditKitchen();
      final conflicts = state.dietConflictsForDishes(state.dishesOfDay(day));
      final isDialog = ctx.hubUsesDialogOverlay;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.9),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            HubSpacing.md,
            isDialog ? HubSpacing.md : HubSpacing.sm,
            HubSpacing.md,
            HubSpacing.lg,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isDialog) ...[
                  const HubSheetHandle(),
                  HubGap.sm,
                ],
                Row(
                  children: [
                    Expanded(
                      child: Text(_dayTitle(ctx.l10n, day),
                          style: HubText.heading(ctx)),
                    ),
                    if (isDialog)
                      IconButton(
                        tooltip: ctx.l10n.commonClose,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                  ],
                ),
                if (conflicts.isNotEmpty) ...[
                  HubGap.xs,
                  SoftSurfaceCard(
                    role: HubColors.warning(ctx),
                    boxShadow: const [],
                    padding: const EdgeInsets.all(HubSpacing.sm),
                    child: Text(ctx.l10n.kitchenWarningLine(conflicts.join('; ')),
                        style: HubText.bodySmall(ctx).copyWith(color: HubColors.warning(ctx).onTint)),
                  ),
                ],
                for (final slot in state.mealSlots) ...[
                  HubGap.md,
                  Text(mealSlotLabel(slot, l10n: ctx.l10n), style: HubText.title(ctx).copyWith(fontWeight: FontWeight.w700)),
                  HubGap.xs,
                  Wrap(
                    spacing: HubSpacing.xs,
                    runSpacing: HubSpacing.xs,
                    children: [
                      for (final d in state.dishesFor(day, slot))
                        InputChip(
                          label: Text(d),
                          onDeleted: canEdit
                              ? () {
                                  state.setDishes(day, slot, [...state.dishesFor(day, slot)]..remove(d));
                                  setSheet(() {});
                                }
                              : null,
                        ),
                      if (canEdit)
                        ActionChip(
                          avatar: const Icon(Icons.add_rounded, size: 18),
                          label: Text(ctx.l10n.kitchenAddDish),
                          onPressed: () async {
                            final name = await pickDish(ctx);
                            if (name == null) return;
                            state.setDishes(day, slot, [...state.dishesFor(day, slot), name]);
                            if (!ctx.mounted) return;
                            setSheet(() {});
                          },
                        ),
                    ],
                  ),
                ],
                if (canEdit) ...[
                  HubGap.lg,
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
                    icon: const Icon(Icons.shopping_cart_outlined),
                    label: Text(ctx.l10n.kitchenShopForDay),
                    onPressed: state.dishesOfDay(day).isEmpty
                        ? null
                        : () {
                            Navigator.pop(ctx);
                            showShoppingFromMenu(context, [day], title: _shopDayTitle(ctx.l10n, day));
                          },
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }),
  );
}

/// Choose a family dish, or type a new one. Returns the dish name.
Future<String?> pickDish(BuildContext context) async {
  final state = FamilyHubScope.of(context);
  final ctrl = TextEditingController();
  return showHubAdaptiveSheet<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
      final q = normalizeVietnamese(ctrl.text);
      final list = state.dishes.where((d) => q.isEmpty || normalizeVietnamese(d.name).contains(q)).toList();
      final exact = list.any((d) => sameShoppingName(d.name, ctrl.text));
      final isDialog = ctx.hubUsesDialogOverlay;
      return Padding(
        padding: EdgeInsets.only(bottom: isDialog ? 0 : MediaQuery.viewInsetsOf(ctx).bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isDialog)
                const Padding(padding: EdgeInsets.only(top: HubSpacing.sm), child: HubSheetHandle()),
              Padding(
                padding: const EdgeInsets.all(HubSpacing.md),
                child: TextField(
                  controller: ctrl,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setSheet(() {}),
                  onSubmitted: (v) {
                    if (v.trim().isNotEmpty) Navigator.pop(ctx, v.trim());
                  },
                  decoration: InputDecoration(
                    labelText: ctx.l10n.kitchenSearchOrNewDish,
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    if (ctrl.text.trim().isNotEmpty && !exact)
                      ListTile(
                        leading: const Icon(Icons.add_rounded),
                        title: Text(ctx.l10n.kitchenNewDish(ctrl.text.trim())),
                        onTap: () => Navigator.pop(ctx, ctrl.text.trim()),
                      ),
                    for (final d in list)
                      ListTile(
                        leading: const Icon(Icons.restaurant_rounded),
                        title: Text(d.name),
                        subtitle: Text(d.ingredients.isEmpty ? ctx.l10n.kitchenNoIngredients : d.ingredients.join(', '),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => Navigator.pop(ctx, d.name),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }),
  );
}

Future<void> showMealSlotsForm(BuildContext context) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditKitchen()) return Future.value();
  final slots = <String>{...state.mealSlots};
  return openFullScreenForm(
    context: context,
    title: context.l10n.kitchenMealsInMenu,
    onSave: (pageCtx, _) {
      if (slots.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.kitchenPickOneMeal);
        return false;
      }
      state.setMealSlots(slots.toList());
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.kitchenPlanFor,
        children: [
          for (final slot in mealSlotKeys)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: slots.contains(slot),
              title: Text(mealSlotLabel(slot, l10n: ctx.l10n)),
              onChanged: (v) => setForm(() => v == true ? slots.add(slot) : slots.remove(slot)),
            ),
        ],
      ),
    ],
  );
}

/// Preview of ingredients from the menu, tick what to buy, then add.
Future<void> showShoppingFromMenu(BuildContext context, List<DateTime> days, {required String title}) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditKitchen()) return Future.value();
  final needs = state.shoppingNeedsFor(days);
  final chosen = <String>{...needs.toBuy};
  return openFullScreenForm(
    context: context,
    title: title,
    saveLabel: context.l10n.kitchenAddToShopping,
    onSave: (pageCtx, _) {
      if (chosen.isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.kitchenNoIngredientChosen);
        return false;
      }
      final n = state.addShoppingFromMenu(needs.toBuy.where(chosen.contains).toList());
      showHubSnackBar(pageCtx, pageCtx.l10n.kitchenAddedToShopping(n), icon: Icons.shopping_cart_outlined);
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: needs.toBuy.isEmpty
            ? ctx.l10n.kitchenNothingMoreToBuy
            : ctx.l10n.kitchenToBuyCount(chosen.length, needs.toBuy.length),
        children: [
          for (final i in needs.toBuy)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: chosen.contains(i),
              title: Text(i),
              subtitle: Text(shoppingCategoryLabel(shoppingCategoryFor(i), ctx.l10n)),
              onChanged: (v) => setForm(() => v == true ? chosen.add(i) : chosen.remove(i)),
            ),
          if (needs.alreadyOnList.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: HubSpacing.xs),
              child: Text(ctx.l10n.kitchenAlreadyOnList(needs.alreadyOnList.join(', ')), style: HubText.caption(ctx)),
            ),
        ],
      ),
      if (needs.dishesWithout.isNotEmpty) ...[
        HubGap.md,
        HubFormSection(
          title: ctx.l10n.kitchenDishesWithoutIngredients,
          children: [
            Text(ctx.l10n.kitchenWriteOnce, style: HubText.caption(ctx)),
            for (final d in needs.dishesWithout)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.edit_note_rounded),
                title: Text(d),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  final dish = state.dishByName(d);
                  showDishForm(ctx, existing: dish, initialName: dish == null ? d : '');
                },
              ),
          ],
        ),
      ],
    ],
  );
}

// =========================================================================
// DISHES
// =========================================================================

class DishLibraryScreen extends StatefulWidget {
  const DishLibraryScreen({super.key});

  @override
  State<DishLibraryScreen> createState() => _DishLibraryScreenState();
}

class _DishLibraryScreenState extends State<DishLibraryScreen> {
  String? _selectedDishId;

  Widget _buildDishDetailPane(BuildContext context, FamilyHubState state, KitchenDish? dish) {
    final canEdit = state.canEditKitchen();
    if (dish == null) {
      return HubEmptyState(
        icon: Icons.menu_book_rounded,
        color: AppTheme.accentTeal,
        title: context.l10n.kitchenNoDishes,
        subtitle: context.l10n.kitchenNoDishesHint,
        actionLabel: canEdit ? context.l10n.kitchenAddDish : null,
        onAction: canEdit ? () => showDishForm(context) : null,
      );
    }
    return ListView(
      padding: hubPagePadding(
        context,
        top: HubSpacing.lg,
        bottom: HubSpacing.xl,
        availableWidth: HubLayoutScope.availableWidthOf(context),
      ),
      children: [
        SoftSurfaceCard(
          padding: const EdgeInsets.all(HubSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SoftIconBadge(icon: Icons.restaurant_rounded, color: AppTheme.accentTeal, size: 44),
                  HubGap.sm,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(dish.name, style: HubText.heading(context)),
                        HubGap.xxs,
                        Text(context.l10n.kitchenIngredientCount(dish.ingredients.length), style: HubText.caption(context)),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              if (dish.ingredients.isEmpty)
                Text(context.l10n.kitchenNoIngredientsDot, style: HubText.bodySmall(context))
              else
                Wrap(
                  spacing: HubSpacing.xs,
                  runSpacing: HubSpacing.xs,
                  children: [
                    for (final ing in dish.ingredients)
                      StatusPill(
                        label: ing,
                        backgroundColor: AppTheme.tintSurface(context, AppTheme.accentTeal),
                        textColor: AppTheme.accentText(context, AppTheme.accentTeal),
                      ),
                  ],
                ),
            ],
          ),
        ),
        if (canEdit) ...[
          HubGap.md,
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: hubButtonLabel(context.l10n.commonEdit),
                  onPressed: () => showDishForm(context, existing: dish),
                ),
              ),
              HubGap.xs,
              Expanded(
                child: OutlinedButton.icon(
                  style: hubDangerOutlinedStyle(context),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: hubButtonLabel(context.l10n.kitchenDeleteDish),
                  onPressed: () => deleteWithUndo(
                    context,
                    state: state,
                    message: context.l10n.kitchenDishDeleted,
                    delete: () => state.removeDish(dish.id),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final list = state.dishes;
    final selectedDish =
        list.where((d) => d.id == _selectedDishId).firstOrNull ?? list.firstOrNull;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        final isWide = availableWidth >= HubBreakpoints.expanded;
        final canEdit = state.canEditKitchen();
        final showFab = canEdit && !isWide;
        final showInlineAdd = canEdit && isWide;

        return Scaffold(
          backgroundColor: AppTheme.canvasColor(context),
          appBar: AppBar(title: Text(context.l10n.kitchenFamilyDishes)),
          floatingActionButton: showFab
              ? FloatingActionButton.extended(
                  icon: const Icon(Icons.add_rounded),
                  label: Text(context.l10n.kitchenAddDish),
                  onPressed: () => showDishForm(context),
                )
              : null,
          body: HubListDetail(
            listBuilder: (listCtx, split) => ListView(
              physics: AppTheme.scrollPhysics,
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
                      label: hubButtonLabel(listCtx.l10n.kitchenAddDish),
                      onPressed: () => showDishForm(listCtx),
                    ),
                  ),
                  HubGap.sm,
                ],
                Text(listCtx.l10n.kitchenDishLibraryHint,
                    style: HubText.caption(listCtx)),
                HubGap.sm,
                if (list.isEmpty)
                  HubEmptyState(
                    icon: Icons.menu_book_rounded,
                    title: listCtx.l10n.kitchenNoDishes,
                    subtitle: listCtx.l10n.kitchenNoDishesHintShort,
                  )
                else
                  HubListGroup(children: [
                    for (final d in list)
                      HubListRow(
                        icon: Icons.restaurant_rounded,
                        iconColor: AppTheme.accentTeal,
                        title: d.name,
                        subtitle: d.ingredients.isEmpty ? listCtx.l10n.kitchenNoIngredients : d.ingredients.join(', '),
                        highlight: split && selectedDish?.id == d.id
                            ? HubColors.accent(listCtx, AppTheme.accentTeal)
                            : null,
                        trailing: split ? const Icon(Icons.chevron_right_rounded) : null,
                        onTap: split
                            ? () => setState(() => _selectedDishId = d.id)
                            : () => showHubDetailSheet(
                                  listCtx,
                                  icon: Icons.restaurant_rounded,
                                  accent: AppTheme.accentTeal,
                                  title: d.name,
                                  subtitle: listCtx.l10n.kitchenIngredientCount(d.ingredients.length),
                                  note: d.ingredients.isEmpty
                                      ? listCtx.l10n.kitchenNoIngredientsDot
                                      : d.ingredients.join('\n'),
                                  onEdit: canEdit
                                      ? () => showDishForm(listCtx, existing: d)
                                      : null,
                                  deleteLabel: listCtx.l10n.kitchenDeleteDish,
                                  onDelete: canEdit
                                      ? () => deleteWithUndo(
                                            listCtx,
                                            state: state,
                                            message: listCtx.l10n.kitchenDishDeleted,
                                            delete: () => state.removeDish(d.id),
                                          )
                                      : null,
                                ),
                      ),
                  ]),
              ],
            ),
            detailPane: isWide
                ? Builder(builder: (detailCtx) => _buildDishDetailPane(detailCtx, state, selectedDish))
                : null,
          ),
        );
      },
    );
  }
}

Future<void> showDishForm(
  BuildContext context, {
  KitchenDish? existing,
  String initialName = '',
}) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditKitchen()) return Future.value();
  final nameCtrl = TextEditingController(text: existing?.name ?? initialName);
  final ingCtrl = TextEditingController(text: existing?.ingredients.join(', ') ?? '');
  return openFullScreenForm(
    context: context,
    title: existing == null ? context.l10n.kitchenAddDish : context.l10n.kitchenEditDish,
    onSave: (pageCtx, _) {
      if (nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.kitchenNeedDishName);
        return false;
      }
      if (state.dishNameTaken(nameCtrl.text.trim(), exceptId: existing?.id)) {
        showHubSnackBar(pageCtx, pageCtx.l10n.kitchenDishExists(nameCtrl.text.trim()));
        return false;
      }
      final ings = [
        for (final p in ingCtrl.text.split(RegExp(r'[,;\n]')))
          if (p.trim().isNotEmpty) p.trim()[0].toUpperCase() + p.trim().substring(1),
      ];
      final saved = state.saveDish(
        (existing ?? KitchenDish(id: '', name: ''))
            .copyWith(name: nameCtrl.text.trim(), ingredients: ings),
      );
      if (saved == null) return false;
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.kitchenDish,
        children: [
          TextField(
            controller: nameCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.l10n.kitchenDishName),
          ),
          HubGap.sm,
          TextField(
            controller: ingCtrl,
            minLines: 3,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: ctx.l10n.kitchenIngredientsField,
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    ],
  );
}

// =========================================================================
// SHOPPING LIST
// =========================================================================

class ShoppingListView extends StatefulWidget {
  final bool embedded;
  const ShoppingListView({super.key, this.embedded = false});

  @override
  State<ShoppingListView> createState() => _ShoppingListViewState();
}

class _ShoppingListViewState extends State<ShoppingListView> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _add(FamilyHubState state) {
    if (!state.canEditKitchen() || _ctrl.text.trim().isEmpty) return;
    final added = state.addShoppingText(_ctrl.text);
    _ctrl.clear();
    HubHaptics.light();
    if (added == 0) {
      showHubSnackBar(context, context.l10n.kitchenAlreadyOnListOne, icon: Icons.merge_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final canEdit = state.canEditKitchen();
    final canCheckout = canEdit && state.canEditFinance(AppSpace.family);
    final groups = state.shoppingByCategory;
    final bought = state.boughtShoppingItems;
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : HubLayoutScope.availableWidthOf(context);
        return ListView(
          physics: AppTheme.scrollPhysics,
          padding: hubPagePadding(
            context,
            top: 8,
            bottom: 28,
            availableWidth: availableWidth,
            maxWidth: HubSpacing.maxContentWidth,
          ),
          children: [
        if (canEdit) ...[
          SoftSurfaceCard(
            padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.xxs, HubSpacing.xs, HubSpacing.xxs),
            borderRadius: HubRadius.pillAll,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (_) => _add(state),
                    decoration: InputDecoration(
                      filled: false,
                      border: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                      labelText: context.l10n.kitchenAddItemsField,
                    ),
                  ),
                ),
                IconButton.filled(
                  tooltip: context.l10n.commonAdd,
                  icon: const Icon(Icons.add_rounded),
                  onPressed: () => _add(state),
                ),
              ],
            ),
          ),
          HubGap.xxs,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm),
            child: Text(context.l10n.kitchenInputExample, style: HubText.caption(context)),
          ),
          HubGap.md,
        ],
        if (groups.isEmpty && bought.isEmpty)
          HubEmptyState(
            icon: Icons.shopping_cart_outlined,
            title: context.l10n.kitchenNothingToBuy,
            subtitle: context.l10n.kitchenNothingToBuyHint,
          ),
        for (final g in groups) ...[
          Text(context.l10n.kitchenGroupTitle(shoppingCategoryLabel(g.category, context.l10n), g.items.length), style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
          HubGap.xs,
          HubListGroup(children: [for (final i in g.items) _ShoppingRow(item: i)]),
          HubGap.md,
        ],
        if (bought.isNotEmpty) ...[
          Text(context.l10n.kitchenBoughtTitle(bought.length), style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
          HubGap.xs,
          HubListGroup(children: [for (final i in bought) _ShoppingRow(item: i)]),
          if (canCheckout) ...[
            HubGap.sm,
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
              icon: const Icon(Icons.receipt_long_rounded),
              label: hubButtonLabel(context.l10n.kitchenCheckout),
              onPressed: () => showShoppingCheckout(context),
            ),
          ],
          if (canEdit) ...[
            HubGap.xs,
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
              onPressed: () {
                final snap = state.takeUndoSnapshot();
                state.clearBoughtShopping();
                final after = state.takeUndoSnapshot();
                showHubSnackBar(context, context.l10n.kitchenClearedBought(bought.length),
                    icon: Icons.cleaning_services_outlined,
                    onUndo: () => state.restoreUndoSnapshot(snap, after: after));
              },
              child: Text(context.l10n.kitchenClearOnly),
            ),
          ],
        ],
          ],
        );
      },
    );
  }
}

class _ShoppingRow extends StatelessWidget {
  final ShoppingItem item;
  const _ShoppingRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final canEdit = state.canEditKitchen();
    final i = item;
    return HubListRow(
      leading: IconButton(
        tooltip: i.bought ? context.l10n.kitchenUnmarkBought : context.l10n.kitchenMarkBought,
        icon: Icon(
          i.bought ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          color: i.bought ? AppTheme.primaryEmerald : AppTheme.muted(context),
        ),
        onPressed: canEdit
            ? () {
                HubHaptics.light();
                state.toggleShoppingItem(i.id);
              }
            : null,
      ),
      title: i.quantity.isEmpty ? i.name : '${i.name} · ${i.quantity}',
      subtitle: [
        if (i.bought && i.boughtBy != null) context.l10n.kitchenBoughtBy(i.boughtBy!),
        if (!i.bought && i.addedBy.isNotEmpty) context.l10n.kitchenAddedBy(i.addedBy),
        if (i.note.isNotEmpty) i.note,
      ].join(' · '),
      onTap: () => showShoppingItemDetail(context, i),
    );
  }
}

void showShoppingItemDetail(BuildContext context, ShoppingItem i) {
  final state = FamilyHubScope.of(context);
  final canEdit = state.canEditKitchen();
  final t = context.l10n;
  showHubDetailSheet(
    context,
    icon: Icons.shopping_basket_outlined,
    accent: AppTheme.primaryEmerald,
    title: i.name,
    subtitle: shoppingCategoryLabel(i.category.isEmpty ? shoppingCategoryFor(i.name) : i.category, t),
    tags: [if (i.bought) t.kitchenBought],
    lines: [
      if (i.quantity.isNotEmpty) HubDetailLine(Icons.scale_outlined, t.kitchenQuantity, i.quantity),
      if (i.addedBy.isNotEmpty) HubDetailLine(Icons.person_outline_rounded, t.kitchenAdder, i.addedBy),
      if (i.boughtBy != null) HubDetailLine(Icons.shopping_bag_outlined, t.kitchenBuyer, i.boughtBy!),
      if (i.price > 0) HubDetailLine(Icons.payments_outlined, t.kitchenPrice, state.maskedVnd(i.price)),
    ],
    note: i.note.isEmpty ? null : i.note,
    primaryLabel: canEdit ? (i.bought ? t.kitchenUnmarkBought : t.kitchenMarkBought) : null,
    primaryIcon: canEdit ? (i.bought ? Icons.undo_rounded : Icons.check_rounded) : null,
    onPrimary: canEdit ? () => state.toggleShoppingItem(i.id) : null,
    onEdit: canEdit ? () => showShoppingItemForm(context, i) : null,
    deleteLabel: t.kitchenRemoveFromList,
    onDelete: canEdit
        ? () => deleteWithUndo(
              context,
              state: state,
              message: t.kitchenItemDeleted,
              delete: () => state.removeShoppingItem(i.id),
            )
        : null,
  );
}

Future<void> showShoppingItemForm(BuildContext context, ShoppingItem i) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditKitchen()) return Future.value();
  final nameCtrl = TextEditingController(text: i.name);
  final qtyCtrl = TextEditingController(text: i.quantity);
  final noteCtrl = TextEditingController(text: i.note);
  final priceCtrl = TextEditingController(text: i.price > 0 ? '${i.price}' : '');
  var category = i.category.isEmpty ? shoppingCategoryFor(i.name) : i.category;
  final categoryKeys = [
    ...shoppingCategories.keys,
    shoppingOtherCategory,
    if (!shoppingCategories.containsKey(category) && category != shoppingOtherCategory)
      category,
  ];
  return openFullScreenForm(
    context: context,
    title: context.l10n.kitchenEditItem,
    onSave: (pageCtx, _) {
      if (nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, pageCtx.l10n.kitchenNeedDishName);
        return false;
      }
      state.updateShoppingItem(i.copyWith(
        name: nameCtrl.text.trim(),
        quantity: qtyCtrl.text.trim(),
        note: noteCtrl.text.trim(),
        price: parseMoney(priceCtrl.text),
        category: category,
      ));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.kitchenItem,
        children: [
          TextField(controller: nameCtrl, decoration: InputDecoration(labelText: ctx.l10n.commonName)),
          HubGap.sm,
          TextField(controller: qtyCtrl, decoration: InputDecoration(labelText: ctx.l10n.kitchenQuantityField)),
          HubGap.sm,
          HubSelectField<String>(
            label: ctx.l10n.kitchenGroup,
            value: category,
            options: [
              for (final c in categoryKeys)
                HubSelectOption(value: c, label: shoppingCategoryLabel(c, ctx.l10n)),
            ],
            onChanged: (v) => setForm(() => category = v ?? category),
          ),
          HubGap.sm,
          TextField(
            controller: priceCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: ctx.l10n.kitchenPriceField, suffixText: vndSign),
          ),
          HubGap.sm,
          TextField(
            controller: noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: ctx.l10n.kitchenItemNoteField),
          ),
        ],
      ),
    ],
  );
}

/// One expense for everything bought (DEC-012). Prices typed on items
/// are summed as the starting total.
Future<void> showShoppingCheckout(BuildContext context) {
  final state = FamilyHubScope.of(context);
  if (!state.canEditKitchen() || !state.canEditFinance(AppSpace.family)) {
    return Future.value();
  }
  final bought = state.boughtShoppingItems;
  final sum = bought.fold<int>(0, (a, b) => a + b.price);
  final totalCtrl = TextEditingController(text: sum > 0 ? '$sum' : '');
  final noteCtrl = TextEditingController();
  return openFullScreenForm(
    context: context,
    title: context.l10n.kitchenCheckoutTitle,
    saveLabel: context.l10n.commonLogToMoney,
    onSave: (pageCtx, _) {
      final total = parseMoney(totalCtrl.text);
      if (total <= 0) {
        showHubSnackBar(pageCtx, pageCtx.l10n.kitchenNeedTotal);
        return false;
      }
      final snap = state.takeUndoSnapshot();
      final rec = state.checkoutShopping(total: total, note: noteCtrl.text);
      if (rec == null) return false;
      final after = state.takeUndoSnapshot();
      showHubSnackBar(context, context.l10n.kitchenLoggedTotal(formatVnd(total)),
          icon: Icons.check_rounded,
          onUndo: () => state.restoreUndoSnapshot(snap, after: after));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: ctx.l10n.kitchenBoughtItems(bought.length),
        children: [
          for (final b in bought)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: HubSpacing.xxs),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, size: 18, color: AppTheme.primaryEmerald),
                  HubGap.xs,
                  Expanded(child: Text(b.quantity.isEmpty ? b.name : '${b.name} · ${b.quantity}')),
                  if (b.price > 0) Text(formatVndDigits(b.price), style: HubText.caption(ctx)),
                ],
              ),
            ),
          HubGap.sm,
          TextField(
            controller: totalCtrl,
            autofocus: sum == 0,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: ctx.l10n.kitchenTotalPaid, suffixText: vndSign),
          ),
          HubGap.sm,
          TextField(controller: noteCtrl, decoration: InputDecoration(labelText: ctx.l10n.commonNote)),
        ],
      ),
    ],
  );
}

// =========================================================================
// DIET TAGS (moved from the old meal extras)
// =========================================================================

class DietTagsSection extends StatelessWidget {
  const DietTagsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final canEdit = state.canEditHealth(AppSpace.family);
    final tags = state.dietTags;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: context.l10n.commonDietTitle,
          actionLabel: canEdit ? context.l10n.commonEdit : null,
          onAction: canEdit ? () => showDietTagsForm(context) : null,
        ),
        HubGap.xs,
        if (tags.isEmpty)
          Text(context.l10n.kitchenNoDietTags, style: HubText.bodySmall(context))
        else
          HubListGroup(children: [
            for (final e in tags.entries)
              HubListRow(
                icon: Icons.no_food_outlined,
                iconColor: AppTheme.primaryAmber,
                title: state.spaceMemberNameById(e.key),
                subtitle: e.value.join(' · '),
                onTap: canEdit ? () => showDietTagsForm(context, personId: e.key) : null,
              ),
          ]),
        HubGap.xxs,
        Text(context.l10n.kitchenDietHint,
            style: HubText.caption(context)),
      ],
    );
  }
}

/// Today: dinner from the menu and what is left to buy.
class TodayKitchenCard extends StatelessWidget {
  const TodayKitchenCard({super.key});

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final today = hubNow();
    final dinner = state.dishesFor(today, 'toi');
    final pending = state.pendingShopping;
    final bought = state.boughtShoppingItems;
    final showMenu = state.isModuleEnabled(OptionalModule.mealPlan, AppSpace.family);
    final showShop = state.isModuleEnabled(OptionalModule.shopping, AppSpace.family);
    return HubListGroup(children: [
      if (showMenu)
      HubListRow(
        icon: Icons.restaurant_menu_rounded,
        iconColor: AppTheme.primaryEmerald,
        title: dinner.isEmpty ? context.l10n.kitchenNoDinner : dinner.join(', '),
        subtitle: context.l10n.kitchenTonight,
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => showDayMenuSheet(context, today),
      ),
      if (showShop)
      HubListRow(
        icon: Icons.shopping_cart_outlined,
        iconColor: AppTheme.primaryAmber,
        title: pending.isEmpty ? context.l10n.kitchenNothingToBuy : context.l10n.kitchenToBuyItems(pending.length),
        subtitle: pending.isEmpty
            ? (bought.isEmpty ? context.l10n.kitchenOpenShopping : context.l10n.kitchenBoughtWaiting(bought.length))
            : pending.take(4).map((s) => s.name).join(', ') + (pending.length > 4 ? '…' : ''),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => openKitchenPage(context, shopping: true),
      ),
    ]);
  }
}
