import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

void main() {
  test('split amounts round to 1.000 đ and add up to the total', () {
    final a = splitAmounts(350000, [1, 1, 1]);
    expect(a.fold<int>(0, (x, y) => x + y), 350000);
    expect(a.skip(1).every((v) => v % 1000 == 0), isTrue);
    final b = splitAmounts(300000, [1, 1, 0.5]);
    expect(b, [120000, 120000, 60000]);
  });

  test('split history: payer marked paid, toggle, saved', () {
    final s = FamilyHubState();
    final r = s.addSplit(
      title: 'Ăn lẩu',
      total: 600000,
      people: [(name: 'Hùng', weight: 1), (name: 'Mai', weight: 1), (name: 'An', weight: 1)],
      payer: 'Hùng',
    );
    expect(r.shares.first.paid, isTrue);
    expect(r.unpaid, 400000);
    final expenses = s.expenses.length;
    s.toggleSplitPaid(r.id, 1);
    expect(s.splits.first.unpaid, 200000);
    expect(s.expenses.length, expenses); // not in Thu chi
    final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
    expect(back.splits.single.unpaid, 200000);
  });

  test('countdowns: next Tết first, then added ones', () {
    final s = FamilyHubState();
    final now = DateTime(2026, 11, 28);
    s.addCountdown('Đi Đà Nẵng', DateTime(2027, 6, 1));
    final list = s.countdowns(now);
    expect(list.first.title, 'Tết Nguyên Đán');
    expect(list.first.daysLeft(now), greaterThan(0));
    expect(list.any((c) => c.title == 'Đi Đà Nẵng'), isTrue);
  });

  test('mini app list starts with Karaoke as a web app', () {
    expect(miniApps.first.id, 'karaoke');
    expect(miniApps.first.isWeb, isTrue);
    expect(miniApps.length, 4);
  });
}
