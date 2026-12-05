import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

void main() {
  group('Menu by real date', () {
    test('this week has dinners; tonight comes from the menu', () {
      final s = FamilyHubState.sample();
      final monday = weekStartOf(DateTime.now());
      expect(s.dishesFor(monday, 'toi'), ['Cá kho tộ', 'Rau muống luộc', 'Canh chua']);
      final today = DateTime.now();
      s.setDishes(today, 'toi', ['Gà rang gừng']);
      expect(s.tonightDinner, 'Gà rang gừng');
      s.setDishes(today, 'toi', []);
      expect(s.tonightDinner, '');
    });

    test('a new dish joins the family dishes', () {
      final s = FamilyHubState.sample();
      s.setDishes(DateTime(2027, 1, 4), 'toi', ['Bún chả']);
      expect(s.dishByName('bun cha'), isNotNull);
      expect(s.dishByName('Bún chả')!.ingredients, isEmpty);
    });

    test('copy last week keeps days already planned', () {
      final s = FamilyHubState.sample();
      final monday = weekStartOf(DateTime.now());
      final next = monday.add(const Duration(days: 7));
      s.setDishes(next, 'toi', ['Phở bò']);
      final n = s.copyLastWeekMenu(next);
      expect(n, 5); // 6 days planned last week, Monday kept
      expect(s.dishesFor(next, 'toi'), ['Phở bò']);
      expect(s.dishesFor(next.add(const Duration(days: 1)), 'toi'), ['Gà rang gừng', 'Đậu phụ sốt cà chua']);
    });

    test('renaming a dish renames it in the menu', () {
      final s = FamilyHubState.sample();
      final d = s.dishByName('Canh chua')!;
      s.saveDish(d.copyWith(name: 'Canh chua cá lóc'));
      expect(s.dishesFor(weekStartOf(DateTime.now()), 'toi'), contains('Canh chua cá lóc'));
    });

    test('old saves: the 7 weekday lines become this week', () {
      final s = FamilyHubState.sample();
      final j = s.toJson()
        ..remove('menu')
        ..['weeklyMeals'] = {'Thứ 3': 'Bún riêu + Chả lá lốt'};
      final back = FamilyHubState()..importBackupJson(_enc(j));
      final tue = weekStartOf(DateTime.now()).add(const Duration(days: 1));
      expect(back.dishesFor(tue, 'toi'), ['Bún riêu', 'Chả lá lốt']);
    });
  });

  group('Shopping list', () {
    test('quick text: several items, quantities, groups', () {
      final p = parseShoppingInput('cà chua 1kg, 300g thịt bò; hành lá\n10 quả trứng');
      expect(p.map((e) => e.name), ['cà chua', 'thịt bò', 'hành lá', 'trứng']);
      expect(p.map((e) => e.quantity), ['1kg', '300g', '', '10 quả']);
      expect(shoppingCategoryFor('Cà chua'), 'Rau củ quả');
      expect(shoppingCategoryFor('Thịt bò thăn'), 'Thịt cá trứng');
      expect(shoppingCategoryFor('Bột canh'), 'Đồ khô & gia vị');
      expect(shoppingCategoryFor('Giấy vệ sinh'), 'Đồ dùng nhà');
      expect(shoppingCategoryFor('Hoa cúc'), 'Khác');
      expect(shoppingCategoryFor('Nước màu'), 'Đồ khô & gia vị');
      expect(shoppingCategoryFor('Nước ngọt'), 'Sữa & đồ uống');
    });

    test('same item still to buy is merged', () {
      final s = FamilyHubState.sample();
      final before = s.pendingShopping.length;
      expect(s.addShoppingText('cà chua 1kg, Cà Chua 500g'), 1);
      expect(s.pendingShopping.length, before + 1);
      final tomato = s.pendingShopping.firstWhere((i) => sameShoppingName(i.name, 'cà chua'));
      expect(tomato.quantity, '1kg + 500g');
      expect(tomato.addedBy, s.actingDisplayName);
    });

    test('from the menu: ingredients, not dish names; skips what is on the list', () {
      final s = FamilyHubState.sample();
      final thursday = weekStartOf(DateTime.now()).add(const Duration(days: 3));
      final needs = s.shoppingNeedsFor([thursday]);
      // Thịt bò xào ớt chuông + Canh cua mồng tơi; cua and mồng tơi are listed.
      expect(needs.toBuy, containsAll(['Ớt chuông', 'Tỏi']));
      expect(needs.toBuy, isNot(contains('Thịt bò xào ớt chuông')));
      expect(needs.alreadyOnList, containsAll(['Cua đồng xay', 'Rau mồng tơi']));
      final n = s.addShoppingFromMenu(needs.toBuy);
      expect(n, needs.toBuy.length);
      expect(s.shoppingNeedsFor([thursday]).toBuy, isEmpty);
    });

    test('dishes without ingredients are listed to fill in', () {
      final s = FamilyHubState.sample();
      final d = DateTime(2027, 2, 1);
      s.setDishes(d, 'toi', ['Bún chả']);
      expect(s.shoppingNeedsFor([d]).dishesWithout, ['Bún chả']);
    });

    test('clear bought without an expense', () {
      final s = FamilyHubState.sample();
      final expenses = s.expenses.length;
      expect(s.boughtShoppingItems, isNotEmpty);
      s.clearBoughtShopping();
      expect(s.boughtShoppingItems, isEmpty);
      expect(s.expenses.length, expenses);
    });

    test('item details survive save and load', () {
      final s = FamilyHubState.sample();
      final i = s.pendingShopping.first;
      s.updateShoppingItem(i.copyWith(quantity: '2 kg', note: 'Chợ Hôm', price: 120000));
      final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
      final j = back.shoppingList.firstWhere((x) => x.id == i.id);
      expect(j.quantity, '2 kg');
      expect(j.note, 'Chợ Hôm');
      expect(j.price, 120000);
    });
  });
}

String _enc(Map<String, dynamic> j) => jsonEncode(j);
