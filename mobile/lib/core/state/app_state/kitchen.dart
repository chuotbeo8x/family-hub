part of '../app_state.dart';

/// Bếp nhà: món ăn, thực đơn tuần, danh sách đi chợ.
extension FamilyHubKitchen on FamilyHubState {
  // --- Món của nhà
  List<KitchenDish> get dishes {
    final list = [..._dishes]..sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  KitchenDish? dishByName(String name) {
    for (final d in _dishes) {
      if (sameShoppingName(d.name, name)) return d;
    }
    return null;
  }

  /// Another dish already has this name.
  bool dishNameTaken(String name, {String? exceptId}) =>
      _dishes.any((d) => d.id != exceptId && sameShoppingName(d.name, name));

  KitchenDish? saveDish(KitchenDish d) {
    if (!canEditKitchen()) return null;
    final name = d.name.trim();
    if (name.isEmpty) return null;
    final exceptId = d.id.isEmpty ? null : d.id;
    if (dishNameTaken(name, exceptId: exceptId)) return null;
    final id = d.id.isEmpty
        ? _newUniqueId('d', _dishes.map((x) => x.id))
        : d.id;
    final next = KitchenDish(
      id: id,
      name: name,
      ingredients: d.ingredients,
    );
    final i = _dishes.indexWhere((x) => x.id == next.id);
    if (i == -1) {
      _dishes.add(next);
    } else {
      final old = _dishes[i];
      _dishes[i] = next;
      // Renaming a dish renames it in the menu too.
      if (old.name != next.name) {
        for (final day in _menu.values) {
          for (final slot in day.values) {
            for (var k = 0; k < slot.length; k++) {
              if (sameShoppingName(slot[k], old.name)) slot[k] = next.name;
            }
          }
        }
      }
    }
    _commit();
    return next;
  }

  void removeDish(String id) {
    if (!canEditKitchen()) return;
    final before = _dishes.length;
    _dishes.removeWhere((d) => d.id == id);
    if (_dishes.length != before) _commit();
  }

  // --- Thực đơn theo ngày
  List<String> get mealSlots => [
        for (final k in mealSlotKeys)
          if (_mealSlots.contains(k)) k,
      ];

  void setMealSlots(List<String> slots) {
    if (!canEditKitchen()) return;
    final valid = [
      for (final k in mealSlotKeys)
        if (slots.contains(k)) k,
    ];
    if (valid.isEmpty) return;
    _mealSlots
      ..clear()
      ..addAll(valid);
    _commit();
  }

  List<String> dishesFor(DateTime day, String slot) =>
      List.unmodifiable(_menu[menuDayKey(day)]?[slot] ?? const <String>[]);

  /// All dishes of a day, every meal.
  List<String> dishesOfDay(DateTime day) => [
        for (final slot in mealSlotKeys) ...dishesFor(day, slot),
      ];

  void setDishes(DateTime day, String slot, List<String> names) {
    if (!canEditKitchen() || !mealSlotKeys.contains(slot)) return;
    final key = menuDayKey(day);
    final clean = <String>[];
    for (final n in names) {
      final t = n.trim();
      if (t.isNotEmpty && !clean.any((c) => sameShoppingName(c, t))) {
        clean.add(t);
      }
    }
    final dayMap = _menu.putIfAbsent(key, () => {});
    if (clean.isEmpty) {
      dayMap.remove(slot);
      if (dayMap.isEmpty) _menu.remove(key);
    } else {
      dayMap[slot] = clean;
    }
    // A new dish joins the family dishes so its ingredients can be added.
    for (final n in clean) {
      if (dishByName(n) == null) {
        _dishes.add(KitchenDish(
          id: _newUniqueId('d', _dishes.map((x) => x.id)),
          name: n,
        ));
      }
    }
    _commit();
  }

  /// Copies last week's menu into the week starting [monday]; days that
  /// already have a menu are kept. Returns how many days were filled.
  int copyLastWeekMenu(DateTime monday) {
    if (!canEditKitchen()) return 0;
    var filled = 0;
    for (var i = 0; i < 7; i++) {
      final day = DateTime(monday.year, monday.month, monday.day + i);
      final prevDay = DateTime(day.year, day.month, day.day - 7);
      final from = _menu[menuDayKey(prevDay)];
      final key = menuDayKey(day);
      if (from == null || (_menu[key]?.isNotEmpty ?? false)) continue;
      _menu[key] = {
        for (final e in from.entries) e.key: [...e.value]
      };
      filled++;
    }
    if (filled > 0) _commit();
    return filled;
  }

  /// Dinner of today, from the menu ('' when not planned).
  String get tonightDinner => dishesFor(hubNow(), 'toi').join(', ');

  // --- Kiêng ăn: warnings from dish names and their ingredients
  /// A tag matches whole words only, so "kiêng cá" does not hit "cà
  /// chua" or "canh". Written without accents ("kieng ca") it is matched
  /// without accents.
  List<String> dietConflictsForDishes(List<String> dishNames) {
    final words = <String>[
      for (final n in dishNames) ...[
        n,
        ...?dishByName(n)?.ingredients,
      ],
    ];
    List<String> tokens(String x) => x
        .toLowerCase()
        .split(RegExp(r'[\s,;|()/.\-]+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final exactSegs = [
      for (final w in words)
        if (tokens(w).isNotEmpty) tokens(w),
    ];
    final plainSegs = [
      for (final seg in exactSegs)
        [for (final t in seg) normalizeVietnamese(t)],
    ];
    bool has(List<String> hay, List<String> needle) {
      for (var i = 0; i + needle.length <= hay.length; i++) {
        var ok = true;
        for (var j = 0; j < needle.length && ok; j++) {
          ok = hay[i + j] == needle[j];
        }
        if (ok) return true;
      }
      return false;
    }

    final out = <String>[];
    for (final e in _dietTags.entries) {
      for (final tag in e.value) {
        final m = RegExp(r'^(?:dị ứng|di ung|kiêng|kieng)\s+(.+)$',
                caseSensitive: false)
            .firstMatch(tag.trim());
        if (m == null) continue;
        final want = tokens(m.group(1)!);
        if (want.isEmpty) continue;
        final noAccent = want.every((w) => normalizeVietnamese(w) == w);
        final targetSegs = noAccent ? plainSegs : exactSegs;
        if (targetSegs.any((seg) => has(seg, want))) {
          out.add('${spaceMemberNameById(e.key)}: $tag');
        }
      }
    }
    return out;
  }

  // --- Đi chợ
  bool _isFamilyShopping(ShoppingItem s) => s.spaceOwner == AppSpace.family;

  List<ShoppingItem> get shoppingList => List.unmodifiable(_shoppingList);

  List<ShoppingItem> get pendingShopping =>
      _shoppingList.where((s) => _isFamilyShopping(s) && !s.bought).toList();

  /// Not-yet-bought items grouped in shop order (plus any custom categories).
  List<({String category, List<ShoppingItem> items})> get shoppingByCategory {
    final pending = pendingShopping;
    String catOf(ShoppingItem s) =>
        s.category.isEmpty ? shoppingCategoryFor(s.name) : s.category;
    final standard = [...shoppingCategories.keys];
    final extraCats = <String>[];
    for (final s in pending) {
      final c = catOf(s);
      if (!standard.contains(c) &&
          c != shoppingOtherCategory &&
          !extraCats.contains(c)) {
        extraCats.add(c);
      }
    }
    final order = [...standard, ...extraCats, shoppingOtherCategory];
    final out = <({String category, List<ShoppingItem> items})>[];
    for (final c in order) {
      final items = pending.where((s) => catOf(s) == c).toList();
      if (items.isNotEmpty) out.add((category: c, items: items));
    }
    return out;
  }

  void toggleShoppingItem(String id) {
    if (!canEditKitchen()) return;
    final idx = _shoppingList.indexWhere((s) => s.id == id);
    if (idx == -1) return;
    final item = _shoppingList[idx];
    if (item.spaceOwner == AppSpace.clan) return;
    _shoppingList[idx] = item.copyWith(
      bought: !item.bought,
      // Who bought it, so the family sees it (DEC-012).
      boughtBy: !item.bought ? actingDisplayName : null,
      clearBoughtBy: item.bought,
    );
    _commit();
  }

  /// Adds one item; the same name still to buy is merged (quantities
  /// joined). Returns whether it was newly added and whether state changed.
  ({bool added, bool changed}) _addShopping(
    String name, {
    String quantity = '',
    String note = '',
  }) {
    final n = name.trim();
    if (n.isEmpty) return (added: false, changed: false);
    final i = _shoppingList.indexWhere(
      (s) => _isFamilyShopping(s) && !s.bought && sameShoppingName(s.name, n),
    );
    if (i != -1) {
      final old = _shoppingList[i];
      final q = quantity.trim();
      if (q.isNotEmpty && q != old.quantity) {
        _shoppingList[i] = old.copyWith(
          quantity: old.quantity.isEmpty ? q : '${old.quantity} + $q',
        );
        return (added: false, changed: true);
      }
      return (added: false, changed: false);
    }
    _shoppingList.add(ShoppingItem(
      id: _newUniqueId('sh', _shoppingList.map((s) => s.id)),
      name: n[0].toUpperCase() + n.substring(1),
      quantity: quantity.trim(),
      category: shoppingCategoryFor(n),
      addedBy: actingDisplayName,
      note: note.trim(),
      spaceOwner: AppSpace.family,
    ));
    return (added: true, changed: true);
  }

  /// "cà chua 1kg, hành, 10 quả trứng": one or many items. Returns how
  /// many new lines were added (the rest merged into existing ones).
  int addShoppingText(String raw) {
    if (!canEditKitchen()) return 0;
    var added = 0;
    var changed = false;
    for (final p in parseShoppingInput(raw)) {
      final r = _addShopping(p.name, quantity: p.quantity);
      if (r.added) added++;
      if (r.changed) changed = true;
    }
    if (changed) _commit();
    return added;
  }

  void addShoppingItem(String name) => addShoppingText(name);

  void updateShoppingItem(ShoppingItem item) {
    if (!canEditKitchen()) return;
    if (item.spaceOwner == AppSpace.clan || item.name.trim().isEmpty) return;
    final i = _shoppingList.indexWhere((s) => s.id == item.id);
    if (i == -1) return;
    final existing = _shoppingList[i];
    if (existing.spaceOwner == AppSpace.clan) return;
    _shoppingList[i] = item.copyWith(
      name: item.name.trim(),
      price: item.price < 0 ? 0 : item.price,
      spaceOwner: existing.spaceOwner == AppSpace.family
          ? AppSpace.family
          : item.spaceOwner,
    );
    _commit();
  }

  void removeShoppingItem(String id) {
    if (!canEditKitchen()) return;
    final before = _shoppingList.length;
    _shoppingList.removeWhere((s) => _isFamilyShopping(s) && s.id == id);
    if (_shoppingList.length != before) _commit();
  }

  /// Drops bought items without logging an expense.
  void clearBoughtShopping() {
    if (!canEditKitchen()) return;
    final before = _shoppingList.length;
    _shoppingList.removeWhere((s) => _isFamilyShopping(s) && s.bought);
    if (_shoppingList.length != before) _commit();
  }

  /// What the dishes of [days] need: ingredients not already on the list,
  /// and dishes that have no ingredients yet.
  ({List<String> toBuy, List<String> alreadyOnList, List<String> dishesWithout})
      shoppingNeedsFor(List<DateTime> days) {
    final toBuy = <String>[];
    final onList = <String>[];
    final without = <String>[];
    for (final d in days) {
      for (final name in dishesOfDay(d)) {
        final dish = dishByName(name);
        if (dish == null || dish.ingredients.isEmpty) {
          if (!without.any((w) => sameShoppingName(w, name))) without.add(name);
          continue;
        }
        for (final ing in dish.ingredients) {
          if (toBuy.any((x) => sameShoppingName(x, ing)) ||
              onList.any((x) => sameShoppingName(x, ing))) {
            continue;
          }
          // Still to buy, or bought and not yet checked out (in hand).
          final pending = _shoppingList
              .any((s) => _isFamilyShopping(s) && sameShoppingName(s.name, ing));
          (pending ? onList : toBuy).add(ing);
        }
      }
    }
    return (toBuy: toBuy, alreadyOnList: onList, dishesWithout: without);
  }

  /// Adds the chosen ingredients; returns how many were new.
  int addShoppingFromMenu(List<String> ingredients) {
    if (!canEditKitchen()) return 0;
    var added = 0;
    var changed = false;
    for (final i in ingredients) {
      final r = _addShopping(i, note: appL10n.kitchenShoppingFromMenu);
      if (r.added) added++;
      if (r.changed) changed = true;
    }
    if (changed) _commit();
    return added;
  }

  /// Bought items, ready to be checked out.
  List<ShoppingItem> get boughtShoppingItems =>
      _shoppingList.where((s) => _isFamilyShopping(s) && s.bought).toList();

  /// "Chốt đơn & ghi vào Thu chi" (DEC-012): one expense for everything
  /// bought, then those items leave the list. Null when not permitted,
  /// nothing is bought, or the total is not positive.
  ExpenseRecord? checkoutShopping({required int total, String? note}) {
    if (!canEditKitchen() || !canEditFinance(AppSpace.family)) return null;
    final bought = boughtShoppingItems;
    if (bought.isEmpty || total <= 0) return null;
    final names = bought.map((b) => b.name).toList();
    final title = names.length <= 3
        ? appL10n.kitchenShopExpenseTitle(names.join(', '))
        : appL10n.kitchenShopExpenseTitleMore(
            names.take(3).join(', '), names.length - 3);
    final buyers =
        bought.map((b) => b.boughtBy).whereType<String>().toSet().join(', ');
    final now = hubNow();
    final record = ExpenseRecord(
      id: _newUniqueId('exp_shop', _expenses.map((e) => e.id)),
      title: title,
      amount: total,
      category: 'Sinh hoạt', // l10n-ignore: saved value
      isShared: true,
      date: formatDdMmYyyy(now),
      note: [
        names.join(', '),
        if (buyers.isNotEmpty) appL10n.kitchenShopExpenseBuyers(buyers),
        if (note != null && note.trim().isNotEmpty) note.trim(),
      ].join('\n'),
      familyId: 'fam-100',
      spaceOwner: AppSpace.family,
    );
    _shoppingList.removeWhere((s) => _isFamilyShopping(s) && s.bought);
    addExpense(record);
    return record;
  }
}
