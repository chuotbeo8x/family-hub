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

  KitchenDish saveDish(KitchenDish d) {
    final i = _dishes.indexWhere((x) => x.id == d.id);
    if (i == -1) {
      _dishes.add(d);
    } else {
      final old = _dishes[i];
      _dishes[i] = d;
      // Renaming a dish renames it in the menu too.
      if (old.name != d.name) {
        for (final day in _menu.values) {
          for (final slot in day.values) {
            for (var k = 0; k < slot.length; k++) {
              if (sameShoppingName(slot[k], old.name)) slot[k] = d.name;
            }
          }
        }
      }
    }
    _commit();
    return d;
  }

  void removeDish(String id) {
    _dishes.removeWhere((d) => d.id == id);
    _commit();
  }

  // --- Thực đơn theo ngày
  List<String> get mealSlots => [
        for (final k in mealSlotKeys)
          if (_mealSlots.contains(k)) k,
      ];

  void setMealSlots(List<String> slots) {
    if (slots.isEmpty) return;
    _mealSlots
      ..clear()
      ..addAll(slots);
    _commit();
  }

  List<String> dishesFor(DateTime day, String slot) =>
      List.unmodifiable(_menu[menuDayKey(day)]?[slot] ?? const <String>[]);

  /// All dishes of a day, every meal.
  List<String> dishesOfDay(DateTime day) => [
        for (final slot in mealSlotKeys) ...dishesFor(day, slot),
      ];

  void setDishes(DateTime day, String slot, List<String> names) {
    final key = menuDayKey(day);
    final clean = <String>[];
    for (final n in names) {
      final t = n.trim();
      if (t.isNotEmpty && !clean.any((c) => sameShoppingName(c, t)))
        clean.add(t);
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
            id: 'd_${hubNow().microsecondsSinceEpoch}_${_dishes.length}',
            name: n));
      }
    }
    _commit();
  }

  /// Copies last week's menu into the week starting [monday]; days that
  /// already have a menu are kept. Returns how many days were filled.
  int copyLastWeekMenu(DateTime monday) {
    var filled = 0;
    for (var i = 0; i < 7; i++) {
      final day = monday.add(Duration(days: i));
      final from = _menu[menuDayKey(day.subtract(const Duration(days: 7)))];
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
    final exact = tokens(words.join(' | '));
    final plain = [for (final t in exact) normalizeVietnamese(t)];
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
        if (has(noAccent ? plain : exact, want)) {
          out.add('${spaceMemberNameById(e.key)}: $tag');
        }
      }
    }
    return out;
  }

  // --- Đi chợ
  List<ShoppingItem> get shoppingList => List.unmodifiable(_shoppingList);

  List<ShoppingItem> get pendingShopping =>
      _shoppingList.where((s) => !s.bought).toList();

  /// Not-yet-bought items grouped in shop order.
  List<({String category, List<ShoppingItem> items})> get shoppingByCategory {
    final order = [...shoppingCategories.keys, shoppingOtherCategory];
    final out = <({String category, List<ShoppingItem> items})>[];
    for (final c in order) {
      final items = pendingShopping
          .where((s) =>
              (s.category.isEmpty ? shoppingCategoryFor(s.name) : s.category) ==
              c)
          .toList();
      if (items.isNotEmpty) out.add((category: c, items: items));
    }
    return out;
  }

  void toggleShoppingItem(String id) {
    final idx = _shoppingList.indexWhere((s) => s.id == id);
    if (idx != -1) {
      final item = _shoppingList[idx];
      _shoppingList[idx] = item.copyWith(
        bought: !item.bought,
        // Who bought it, so the family sees it (DEC-012).
        boughtBy: !item.bought ? actingDisplayName : null,
        clearBoughtBy: item.bought,
      );
      _commit();
    }
  }

  /// Adds one item; the same name still to buy is merged (quantities
  /// joined). Returns false when it was merged.
  bool _addShopping(String name, {String quantity = '', String note = ''}) {
    final n = name.trim();
    if (n.isEmpty) return false;
    final i = _shoppingList
        .indexWhere((s) => !s.bought && sameShoppingName(s.name, n));
    if (i != -1) {
      final old = _shoppingList[i];
      final q = quantity.trim();
      if (q.isNotEmpty && q != old.quantity) {
        _shoppingList[i] = old.copyWith(
            quantity: old.quantity.isEmpty ? q : '${old.quantity} + $q');
      }
      return false;
    }
    _shoppingList.add(ShoppingItem(
      id: 'sh_${hubNow().microsecondsSinceEpoch}_${_shoppingList.length}',
      name: n[0].toUpperCase() + n.substring(1),
      quantity: quantity.trim(),
      category: shoppingCategoryFor(n),
      addedBy: actingDisplayName,
      note: note.trim(),
    ));
    return true;
  }

  /// "cà chua 1kg, hành, 10 quả trứng": one or many items. Returns how
  /// many new lines were added (the rest merged into existing ones).
  int addShoppingText(String raw) {
    var added = 0;
    for (final p in parseShoppingInput(raw)) {
      if (_addShopping(p.name, quantity: p.quantity)) added++;
    }
    _commit();
    return added;
  }

  void addShoppingItem(String name) => addShoppingText(name);

  void updateShoppingItem(ShoppingItem item) {
    final i = _shoppingList.indexWhere((s) => s.id == item.id);
    if (i == -1) return;
    _shoppingList[i] = item;
    _commit();
  }

  void removeShoppingItem(String id) {
    _shoppingList.removeWhere((s) => s.id == id);
    _commit();
  }

  /// Drops bought items without logging an expense.
  void clearBoughtShopping() {
    _shoppingList.removeWhere((s) => s.bought);
    _commit();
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
          final pending =
              _shoppingList.any((s) => sameShoppingName(s.name, ing));
          (pending ? onList : toBuy).add(ing);
        }
      }
    }
    return (toBuy: toBuy, alreadyOnList: onList, dishesWithout: without);
  }

  /// Adds the chosen ingredients; returns how many were new.
  int addShoppingFromMenu(List<String> ingredients) {
    var added = 0;
    for (final i in ingredients) {
      if (_addShopping(i, note: appL10n.kitchenShoppingFromMenu)) added++;
    }
    _commit();
    return added;
  }

  /// Bought items, ready to be checked out.
  List<ShoppingItem> get boughtShoppingItems =>
      _shoppingList.where((s) => s.bought).toList();

  /// "Chốt đơn & ghi vào Thu chi" (DEC-012): one expense for everything
  /// bought, then those items leave the list. Null when nothing is bought
  /// or the total is not positive.
  ExpenseRecord? checkoutShopping({required int total, String? note}) {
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
      category: 'Sinh hoạt',
      isShared: true,
      date:
          '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}',
      note: [
        names.join(', '),
        if (buyers.isNotEmpty) appL10n.kitchenShopExpenseBuyers(buyers),
        if (note != null && note.trim().isNotEmpty) note.trim(),
      ].join('\n'),
      familyId: 'fam-100',
      spaceOwner: AppSpace.family,
    );
    _shoppingList.removeWhere((s) => s.bought);
    addExpense(record);
    return record;
  }
}
