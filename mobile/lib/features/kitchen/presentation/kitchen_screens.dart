import 'package:flutter/material.dart';

import '../../../core/state/app_state.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/widgets/hub_components.dart';
import '../../../core/widgets/hub_detail_sheet.dart';
import '../../../core/widgets/hub_select.dart';
import '../../care/presentation/care_screens.dart';
import '../../../core/utils/hub_clock.dart';

// Bếp nhà: menu by real date and meal, the family's dishes with their
// ingredients, and the shared shopping list.

String _dm(DateTime d) => '${d.day}/${d.month}';

int _digits(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

/// Opens a kitchen view as its own page (from Today).
Future<void> openKitchenPage(BuildContext context, {bool shopping = false}) =>
    Navigator.of(context).push(HubPageRoute<void>(
      builder: (_) => Scaffold(
        backgroundColor: AppTheme.canvasColor(context),
        appBar: AppBar(title: Text(shopping ? 'Đi chợ' : 'Thực đơn')),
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
    final today = hubNow();
    final days = [for (var i = 0; i < 7; i++) _monday.add(Duration(days: i))];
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
                    tooltip: 'Tuần trước',
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () => setState(() {
                      _monday = _monday.subtract(const Duration(days: 7));
                      _selectedDayKey = null;
                    }),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(isThisWeek ? 'Tuần này' : 'Tuần ${_dm(_monday)} – ${_dm(sunday)}',
                              style: HubText.heading(listCtx)),
                        ),
                        if (isThisWeek)
                          Text('${_dm(_monday)} – ${_dm(sunday)}', style: HubText.caption(listCtx)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tuần sau',
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: () => setState(() {
                      _monday = _monday.add(const Duration(days: 7));
                      _selectedDayKey = null;
                    }),
                  ),
                ],
              ),
              HubGap.xs,
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.shopping_cart_outlined, size: 18),
                      label: hubButtonLabel('Đi chợ cho tuần'),
                      onPressed: weekEmpty
                          ? null
                          : () => showShoppingFromMenu(listCtx, days,
                              title: 'Đi chợ cho tuần ${_dm(_monday)} – ${_dm(sunday)}'),
                    ),
                  ),
                  HubGap.xs,
                  IconButton.outlined(
                    tooltip: 'Thêm',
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
    final pick = await showHubActionSheet<String>(
      context: context,
      actions: const [
        HubSheetAction('copy', 'Chép thực đơn tuần trước', Icons.content_copy_rounded),
        HubSheetAction('dishes', 'Món của nhà', Icons.menu_book_rounded),
        HubSheetAction('slots', 'Chọn bữa hiện trong thực đơn', Icons.view_agenda_outlined),
      ],
    );
    if (!context.mounted) return;
    switch (pick) {
      case 'copy':
        final n = state.copyLastWeekMenu(_monday);
        showHubSnackBar(context,
            n == 0 ? 'Tuần trước chưa có thực đơn, hoặc tuần này đã đủ.' : 'Đã chép $n ngày từ tuần trước.',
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
                      '${isToday ? 'Hôm nay · ' : ''}${weekdayNames[day.weekday]}, ${_dm(day)}/${day.year}',
                      style: HubText.heading(context),
                    ),
                    HubGap.xxs,
                    Text(
                      dishesOfDay.isEmpty
                          ? 'Chưa lên thực đơn cho ngày này'
                          : '${dishesOfDay.length} món trong ngày',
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
              'Lưu ý: ${conflicts.join('; ')}',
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
                Text(mealSlotLabels[slot]!, style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
                HubGap.xs,
                Wrap(
                  spacing: HubSpacing.xs,
                  runSpacing: HubSpacing.xs,
                  children: [
                    for (final d in state.dishesFor(day, slot))
                      InputChip(
                        label: Text(d),
                        onDeleted: () {
                          state.setDishes(day, slot, [...state.dishesFor(day, slot)]..remove(d));
                        },
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Thêm món'),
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
        HubGap.lg,
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
          icon: const Icon(Icons.shopping_cart_outlined),
          label: hubButtonLabel('Đi chợ cho ngày này'),
          onPressed: dishesOfDay.isEmpty
              ? null
              : () => showShoppingFromMenu(
                    context,
                    [day],
                    title: 'Đi chợ cho ${weekdayNames[day.weekday]!.toLowerCase()} ${_dm(day)}',
                  ),
        ),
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
          '${slots.length > 1 ? '${mealSlotLabels[s]!.replaceFirst('Bữa ', '')}: ' : ''}${state.dishesFor(day, s).join(', ')}',
    ];
    final conflicts = state.dietConflictsForDishes(state.dishesOfDay(day));
    final accent = isToday ? AppTheme.primaryEmerald : AppTheme.accentTeal;
    return ListTile(
      tileColor: selected ? AppTheme.tintSurface(context, accent) : null,
      onTap: onTapOverride ?? () => showDayMenuSheet(context, day),
      leading: CircleAvatar(
        backgroundColor: AppTheme.tintSurface(context, accent),
        child: Text(
          day.weekday == 7 ? 'CN' : 'T${day.weekday + 1}',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.caption, color: accent),
        ),
      ),
      title: Text(
        '${isToday ? 'Hôm nay' : weekdayNames[day.weekday]!}, ${_dm(day)}',
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.small),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(lines.isEmpty ? 'Chưa lên thực đơn' : lines.join('\n'),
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
                      child: Text('${weekdayNames[day.weekday]}, ${_dm(day)}/${day.year}',
                          style: HubText.heading(ctx)),
                    ),
                    if (isDialog)
                      IconButton(
                        tooltip: 'Đóng',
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
                    child: Text('Lưu ý: ${conflicts.join('; ')}',
                        style: HubText.bodySmall(ctx).copyWith(color: HubColors.warning(ctx).onTint)),
                  ),
                ],
                for (final slot in state.mealSlots) ...[
                  HubGap.md,
                  Text(mealSlotLabels[slot]!, style: HubText.title(ctx).copyWith(fontWeight: FontWeight.w700)),
                  HubGap.xs,
                  Wrap(
                    spacing: HubSpacing.xs,
                    runSpacing: HubSpacing.xs,
                    children: [
                      for (final d in state.dishesFor(day, slot))
                        InputChip(
                          label: Text(d),
                          onDeleted: () {
                            state.setDishes(day, slot, [...state.dishesFor(day, slot)]..remove(d));
                            setSheet(() {});
                          },
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Thêm món'),
                        onPressed: () async {
                          final name = await pickDish(ctx);
                          if (name == null) return;
                          state.setDishes(day, slot, [...state.dishesFor(day, slot), name]);
                          setSheet(() {});
                        },
                      ),
                    ],
                  ),
                ],
                HubGap.lg,
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
                  icon: const Icon(Icons.shopping_cart_outlined),
                  label: const Text('Đi chợ cho ngày này'),
                  onPressed: state.dishesOfDay(day).isEmpty
                      ? null
                      : () {
                          Navigator.pop(ctx);
                          showShoppingFromMenu(context, [day], title: 'Đi chợ cho ${weekdayNames[day.weekday]!.toLowerCase()} ${_dm(day)}');
                        },
                ),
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
                  decoration: const InputDecoration(
                    labelText: 'Tìm hoặc gõ món mới',
                    prefixIcon: Icon(Icons.search_rounded),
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
                        title: Text('Món mới: ${ctrl.text.trim()}'),
                        onTap: () => Navigator.pop(ctx, ctrl.text.trim()),
                      ),
                    for (final d in list)
                      ListTile(
                        leading: const Icon(Icons.restaurant_rounded),
                        title: Text(d.name),
                        subtitle: Text(d.ingredients.isEmpty ? 'Chưa ghi nguyên liệu' : d.ingredients.join(', '),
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
  final slots = <String>{...state.mealSlots};
  return openFullScreenForm(
    context: context,
    title: 'Bữa trong thực đơn',
    onSave: (pageCtx, _) {
      if (slots.isEmpty) {
        showHubSnackBar(pageCtx, 'Chọn ít nhất một bữa.');
        return false;
      }
      state.setMealSlots(slots.toList());
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Lên thực đơn cho',
        children: [
          for (final e in mealSlotLabels.entries)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: slots.contains(e.key),
              title: Text(e.value),
              onChanged: (v) => setForm(() => v == true ? slots.add(e.key) : slots.remove(e.key)),
            ),
        ],
      ),
    ],
  );
}

/// Preview of ingredients from the menu, tick what to buy, then add.
Future<void> showShoppingFromMenu(BuildContext context, List<DateTime> days, {required String title}) {
  final state = FamilyHubScope.of(context);
  final needs = state.shoppingNeedsFor(days);
  final chosen = <String>{...needs.toBuy};
  return openFullScreenForm(
    context: context,
    title: title,
    saveLabel: 'Thêm vào danh sách đi chợ',
    onSave: (pageCtx, _) {
      if (chosen.isEmpty) {
        showHubSnackBar(pageCtx, 'Chưa chọn nguyên liệu nào.');
        return false;
      }
      final n = state.addShoppingFromMenu(needs.toBuy.where(chosen.contains).toList());
      showHubSnackBar(context, 'Đã thêm $n món vào danh sách đi chợ.', icon: Icons.shopping_cart_outlined);
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: needs.toBuy.isEmpty ? 'Không còn gì cần mua thêm' : 'Cần mua (${chosen.length}/${needs.toBuy.length})',
        children: [
          for (final i in needs.toBuy)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: chosen.contains(i),
              title: Text(i),
              subtitle: Text(shoppingCategoryFor(i)),
              onChanged: (v) => setForm(() => v == true ? chosen.add(i) : chosen.remove(i)),
            ),
          if (needs.alreadyOnList.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: HubSpacing.xs),
              child: Text('Đã có trong danh sách: ${needs.alreadyOnList.join(', ')}', style: HubText.caption(ctx)),
            ),
        ],
      ),
      if (needs.dishesWithout.isNotEmpty) ...[
        HubGap.md,
        HubFormSection(
          title: 'Món chưa ghi nguyên liệu',
          children: [
            Text('Ghi một lần, lần sau app tự lên danh sách.', style: HubText.caption(ctx)),
            for (final d in needs.dishesWithout)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.edit_note_rounded),
                title: Text(d),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  final dish = state.dishByName(d);
                  if (dish != null) showDishForm(ctx, existing: dish);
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
    if (dish == null) {
      return HubEmptyState(
        icon: Icons.menu_book_rounded,
        color: AppTheme.accentTeal,
        title: 'Chưa có món nào',
        subtitle: 'Thêm những món nhà hay nấu để gợi ý nguyên liệu khi lên thực đơn.',
        actionLabel: 'Thêm món',
        onAction: () => showDishForm(context),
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
                        Text('${dish.ingredients.length} nguyên liệu', style: HubText.caption(context)),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              if (dish.ingredients.isEmpty)
                Text('Chưa ghi nguyên liệu.', style: HubText.bodySmall(context))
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
        HubGap.md,
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: hubButtonLabel('Sửa'),
                onPressed: () => showDishForm(context, existing: dish),
              ),
            ),
            HubGap.xs,
            Expanded(
              child: OutlinedButton.icon(
                style: hubDangerOutlinedStyle(context),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: hubButtonLabel('Xoá món'),
                onPressed: () => deleteWithUndo(
                  context,
                  state: state,
                  message: 'Đã xoá món.',
                  delete: () => state.removeDish(dish.id),
                ),
              ),
            ),
          ],
        ),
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
        final showFab = !isWide;
        final showInlineAdd = isWide;

        return Scaffold(
          backgroundColor: AppTheme.canvasColor(context),
          appBar: AppBar(title: const Text('Món của nhà')),
          floatingActionButton: showFab
              ? FloatingActionButton.extended(
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Thêm món'),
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
                      label: hubButtonLabel('Thêm món'),
                      onPressed: () => showDishForm(listCtx),
                    ),
                  ),
                  HubGap.sm,
                ],
                Text('Mỗi món ghi nguyên liệu một lần, khi lên thực đơn app tự gom thành danh sách đi chợ.',
                    style: HubText.caption(listCtx)),
                HubGap.sm,
                if (list.isEmpty)
                  const HubEmptyState(
                    icon: Icons.menu_book_rounded,
                    title: 'Chưa có món nào',
                    subtitle: 'Thêm những món nhà hay nấu.',
                  )
                else
                  HubListGroup(children: [
                    for (final d in list)
                      HubListRow(
                        icon: Icons.restaurant_rounded,
                        iconColor: AppTheme.accentTeal,
                        title: d.name,
                        subtitle: d.ingredients.isEmpty ? 'Chưa ghi nguyên liệu' : d.ingredients.join(', '),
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
                                  subtitle: '${d.ingredients.length} nguyên liệu',
                                  note: d.ingredients.isEmpty ? 'Chưa ghi nguyên liệu.' : d.ingredients.join('\n'),
                                  onEdit: () => showDishForm(listCtx, existing: d),
                                  deleteLabel: 'Xoá món',
                                  onDelete: () => deleteWithUndo(listCtx,
                                      state: state, message: 'Đã xoá món.', delete: () => state.removeDish(d.id)),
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

Future<void> showDishForm(BuildContext context, {KitchenDish? existing}) {
  final state = FamilyHubScope.of(context);
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final ingCtrl = TextEditingController(text: existing?.ingredients.join(', ') ?? '');
  return openFullScreenForm(
    context: context,
    title: existing == null ? 'Thêm món' : 'Sửa món',
    onSave: (pageCtx, _) {
      if (nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tên món.');
        return false;
      }
      if (state.dishNameTaken(nameCtrl.text.trim(), exceptId: existing?.id)) {
        showHubSnackBar(pageCtx, 'Đã có món "${nameCtrl.text.trim()}". Mở món đó để sửa.');
        return false;
      }
      final ings = [
        for (final p in ingCtrl.text.split(RegExp(r'[,;\n]')))
          if (p.trim().isNotEmpty) p.trim()[0].toUpperCase() + p.trim().substring(1),
      ];
      state.saveDish((existing ?? KitchenDish(id: 'd_${hubNow().microsecondsSinceEpoch}', name: ''))
          .copyWith(name: nameCtrl.text.trim(), ingredients: ings));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Món',
        children: [
          TextField(
            controller: nameCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Tên món'),
          ),
          HubGap.sm,
          TextField(
            controller: ingCtrl,
            minLines: 3,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Nguyên liệu, cách nhau bằng dấu phẩy',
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
    if (_ctrl.text.trim().isEmpty) return;
    final before = state.pendingShopping.length;
    state.addShoppingText(_ctrl.text);
    final added = state.pendingShopping.length - before;
    _ctrl.clear();
    HubHaptics.light();
    if (added == 0) {
      showHubSnackBar(context, 'Món này đã có trong danh sách.', icon: Icons.merge_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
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
                  decoration: const InputDecoration(
                    filled: false,
                    border: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    labelText: 'Thêm món, cách nhau bằng dấu phẩy',
                  ),
                ),
              ),
              IconButton.filled(
                tooltip: 'Thêm',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _add(state),
              ),
            ],
          ),
        ),
        HubGap.xxs,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm),
          child: Text('Ví dụ cách gõ: cà chua 1kg, 300g thịt bò, hành lá', style: HubText.caption(context)),
        ),
        HubGap.md,
        if (groups.isEmpty && bought.isEmpty)
          const HubEmptyState(
            icon: Icons.shopping_cart_outlined,
            title: 'Chưa cần mua gì',
            subtitle: 'Gõ món ở trên, hoặc lên danh sách từ Thực đơn.',
          ),
        for (final g in groups) ...[
          Text('${g.category} (${g.items.length})', style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
          HubGap.xs,
          HubListGroup(children: [for (final i in g.items) _ShoppingRow(item: i)]),
          HubGap.md,
        ],
        if (bought.isNotEmpty) ...[
          Text('Đã mua (${bought.length})', style: HubText.title(context).copyWith(fontWeight: FontWeight.w700)),
          HubGap.xs,
          HubListGroup(children: [for (final i in bought) _ShoppingRow(item: i)]),
          HubGap.sm,
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
            icon: const Icon(Icons.receipt_long_rounded),
            label: hubButtonLabel('Chốt đơn & ghi Thu chi'),
            onPressed: () => showShoppingCheckout(context),
          ),
          HubGap.xs,
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
            onPressed: () {
              final snap = state.takeUndoSnapshot();
              state.clearBoughtShopping();
              final after = state.takeUndoSnapshot();
              showHubSnackBar(context, 'Đã dọn ${bought.length} món đã mua.',
                  icon: Icons.cleaning_services_outlined,
                  onUndo: () => state.restoreUndoSnapshot(snap, after: after));
            },
            child: const Text('Chỉ dọn danh sách, không ghi tiền'),
          ),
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
    final i = item;
    return HubListRow(
      leading: IconButton(
        tooltip: i.bought ? 'Bỏ đánh dấu đã mua' : 'Đánh dấu đã mua',
        icon: Icon(
          i.bought ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          color: i.bought ? AppTheme.primaryEmerald : AppTheme.muted(context),
        ),
        onPressed: () {
          HubHaptics.light();
          state.toggleShoppingItem(i.id);
        },
      ),
      title: i.quantity.isEmpty ? i.name : '${i.name} · ${i.quantity}',
      subtitle: [
        if (i.bought && i.boughtBy != null) 'Đã mua: ${i.boughtBy}',
        if (!i.bought && i.addedBy.isNotEmpty) 'Thêm bởi ${i.addedBy}',
        if (i.note.isNotEmpty) i.note,
      ].join(' · '),
      onTap: () => showShoppingItemDetail(context, i),
    );
  }
}

void showShoppingItemDetail(BuildContext context, ShoppingItem i) {
  final state = FamilyHubScope.of(context);
  showHubDetailSheet(
    context,
    icon: Icons.shopping_basket_outlined,
    accent: AppTheme.primaryEmerald,
    title: i.name,
    subtitle: i.category.isEmpty ? shoppingCategoryFor(i.name) : i.category,
    tags: [if (i.bought) 'Đã mua'],
    lines: [
      if (i.quantity.isNotEmpty) HubDetailLine(Icons.scale_outlined, 'Số lượng', i.quantity),
      if (i.addedBy.isNotEmpty) HubDetailLine(Icons.person_outline_rounded, 'Người thêm', i.addedBy),
      if (i.boughtBy != null) HubDetailLine(Icons.shopping_bag_outlined, 'Người mua', i.boughtBy!),
      if (i.price > 0) HubDetailLine(Icons.payments_outlined, 'Giá', state.maskMoney('${formatVndDigits(i.price)} đ')),
    ],
    note: i.note.isEmpty ? null : i.note,
    primaryLabel: i.bought ? 'Bỏ đánh dấu đã mua' : 'Đánh dấu đã mua',
    primaryIcon: i.bought ? Icons.undo_rounded : Icons.check_rounded,
    onPrimary: () => state.toggleShoppingItem(i.id),
    onEdit: () => showShoppingItemForm(context, i),
    deleteLabel: 'Xoá khỏi danh sách',
    onDelete: () => deleteWithUndo(context,
        state: state, message: 'Đã xoá món cần mua.', delete: () => state.removeShoppingItem(i.id)),
  );
}

Future<void> showShoppingItemForm(BuildContext context, ShoppingItem i) {
  final state = FamilyHubScope.of(context);
  final nameCtrl = TextEditingController(text: i.name);
  final qtyCtrl = TextEditingController(text: i.quantity);
  final noteCtrl = TextEditingController(text: i.note);
  final priceCtrl = TextEditingController(text: i.price > 0 ? '${i.price}' : '');
  var category = i.category.isEmpty ? shoppingCategoryFor(i.name) : i.category;
  return openFullScreenForm(
    context: context,
    title: 'Sửa món cần mua',
    onSave: (pageCtx, _) {
      if (nameCtrl.text.trim().isEmpty) {
        showHubSnackBar(pageCtx, 'Nhập tên món.');
        return false;
      }
      state.updateShoppingItem(i.copyWith(
        name: nameCtrl.text.trim(),
        quantity: qtyCtrl.text.trim(),
        note: noteCtrl.text.trim(),
        price: _digits(priceCtrl.text),
        category: category,
      ));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Món cần mua',
        children: [
          TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Tên')),
          HubGap.sm,
          TextField(controller: qtyCtrl, decoration: const InputDecoration(labelText: 'Số lượng (1 kg, 2 bó…)')),
          HubGap.sm,
          HubSelectField<String>(
            label: 'Nhóm',
            value: category,
            options: [
              for (final c in [...shoppingCategories.keys, shoppingOtherCategory]) HubSelectOption(value: c, label: c),
            ],
            onChanged: (v) => setForm(() => category = v ?? category),
          ),
          HubGap.sm,
          TextField(
            controller: priceCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Giá (nếu muốn ghi)', suffixText: 'đ'),
          ),
          HubGap.sm,
          TextField(
            controller: noteCtrl,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Ghi chú (loại, hãng, chỗ mua…)'),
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
  final bought = state.boughtShoppingItems;
  final sum = bought.fold<int>(0, (a, b) => a + b.price);
  final totalCtrl = TextEditingController(text: sum > 0 ? '$sum' : '');
  final noteCtrl = TextEditingController();
  return openFullScreenForm(
    context: context,
    title: 'Chốt đơn đi chợ',
    saveLabel: 'Ghi vào Thu chi',
    onSave: (pageCtx, _) {
      final total = _digits(totalCtrl.text);
      if (total <= 0) {
        showHubSnackBar(pageCtx, 'Nhập tổng tiền đã trả.');
        return false;
      }
      final snap = state.takeUndoSnapshot();
      state.checkoutShopping(total: total, note: noteCtrl.text);
      final after = state.takeUndoSnapshot();
      showHubSnackBar(context, 'Đã ghi ${formatVndDigits(total)} đ vào Thu chi.',
          icon: Icons.check_rounded,
          onUndo: () => state.restoreUndoSnapshot(snap, after: after));
      return true;
    },
    builder: (ctx, setForm) => [
      HubFormSection(
        title: 'Đã mua (${bought.length} món)',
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
            decoration: const InputDecoration(labelText: 'Tổng tiền đã trả', suffixText: 'đ'),
          ),
          HubGap.sm,
          TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'Ghi chú')),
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
    final tags = state.dietTags;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Kiêng ăn & dị ứng',
          actionLabel: 'Sửa',
          onAction: () => showDietTagsForm(context),
        ),
        HubGap.xs,
        if (tags.isEmpty)
          Text('Chưa ghi ai kiêng ăn hay dị ứng gì.', style: HubText.bodySmall(context))
        else
          HubListGroup(children: [
            for (final e in tags.entries)
              HubListRow(
                icon: Icons.no_food_outlined,
                iconColor: AppTheme.primaryAmber,
                title: state.spaceMemberNameById(e.key),
                subtitle: e.value.join(' · '),
                onTap: () => showDietTagsForm(context, personId: e.key),
              ),
          ]),
        HubGap.xxs,
        Text('Món có nguyên liệu trùng thẻ "Dị ứng …" hay "Kiêng …" sẽ được nhắc trong thực đơn.',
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
        title: dinner.isEmpty ? 'Chưa lên thực đơn tối nay' : dinner.join(', '),
        subtitle: 'Bữa tối nay',
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => showDayMenuSheet(context, today),
      ),
      if (showShop)
      HubListRow(
        icon: Icons.shopping_cart_outlined,
        iconColor: AppTheme.primaryAmber,
        title: pending.isEmpty ? 'Chưa cần mua gì' : 'Cần mua ${pending.length} món',
        subtitle: pending.isEmpty
            ? (bought.isEmpty ? 'Mở danh sách đi chợ' : '${bought.length} món đã mua, chờ chốt đơn')
            : pending.take(4).map((s) => s.name).join(', ') + (pending.length > 4 ? '…' : ''),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => openKitchenPage(context, shopping: true),
      ),
    ]);
  }
}
