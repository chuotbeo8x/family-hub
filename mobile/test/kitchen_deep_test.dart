import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

// Thực đơn & Đi chợ: kiêng ăn khớp cả chữ, không trùng tên món, món đã
// mua đang cầm không bị thêm lại, chốt đơn hoàn tác được.
void main() {
  test('diet tags match whole words, with or without accents', () {
    final s = FamilyHubState.sample();
    s.setDietTags('fm2', ['Kiêng cá']);
    final names = s.dietConflictsForDishes(['Gà rang gừng', 'Đậu phụ sốt cà chua', 'Canh bí xanh tôm', 'Cải chíp xào nấm']);
    expect(names.where((c) => c.contains('Kiêng cá')), isEmpty);
    expect(s.dietConflictsForDishes(['Cá kho tộ']).where((c) => c.contains('Kiêng cá')), isNotEmpty);
    s.setDietTags('fm2', ['kieng thit bo']);
    expect(s.dietConflictsForDishes(['Thịt bò xào ớt chuông']).where((c) => c.contains('kieng thit bo')), isNotEmpty);
    expect(s.dietConflictsForDishes(['Tôm rim thịt']).where((c) => c.contains('kieng thit bo')), isEmpty);
  });

  test('dish names are unique; a meal does not list a dish twice', () {
    final s = FamilyHubState.sample();
    expect(s.dishNameTaken('cá kho tộ'), isTrue);
    final id = s.dishByName('Cá kho tộ')!.id;
    expect(s.dishNameTaken('Cá kho tộ', exceptId: id), isFalse);
    final day = DateTime(2030, 1, 7);
    s.setDishes(day, 'toi', ['Canh chua', 'canh chua', 'Gà rang gừng']);
    expect(s.dishesFor(day, 'toi'), ['Canh chua', 'Gà rang gừng']);
  });

  test('bought items in hand are not added again from the menu', () {
    final s = FamilyHubState.sample();
    final day = DateTime(2030, 1, 8);
    s.setDishes(day, 'toi', ['Rau muống luộc']);
    s.addShoppingText('Rau muống');
    final item = s.shoppingList.firstWhere((i) => i.name == 'Rau muống');
    s.toggleShoppingItem(item.id);
    final needs = s.shoppingNeedsFor([day]);
    expect(needs.toBuy.contains('Rau muống'), isFalse);
    expect(needs.alreadyOnList.contains('Rau muống'), isTrue);
  });

  test('checkout can be undone', () {
    final s = FamilyHubState.sample();
    final n0 = s.expenses.length;
    final bought0 = s.boughtShoppingItems.length;
    expect(bought0, greaterThan(0));
    final snap = s.takeUndoSnapshot();
    expect(s.checkoutShopping(total: 120000), isNotNull);
    expect(s.expenses.length, n0 + 1);
    s.restoreUndoSnapshot(snap);
    expect(s.expenses.length, n0);
    expect(s.boughtShoppingItems.length, bought0);
  });
}
