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

  test('names: commas, spaces, blanks and repeats', () {
    expect(parseNames('Hùng, Mai ,, An, hùng'), ['Hùng', 'Mai', 'An']);
    expect(parseNames('  '), isEmpty);
  });

  test('who sends whom: one person paid for all', () {
    final t = settleTransfers([
      (name: 'Hùng', balance: 400000),
      (name: 'Mai', balance: -200000),
      (name: 'An', balance: -200000),
    ]);
    expect(t.length, 2);
    expect(t.every((x) => x.to == 'Hùng' && x.amount == 200000), isTrue);
  });

  test('who sends whom: two paid, few transfers', () {
    final t = settleTransfers([
      (name: 'A', balance: 300000),
      (name: 'B', balance: 100000),
      (name: 'C', balance: -200000),
      (name: 'D', balance: -200000),
    ]);
    expect(t.length, 3);
    expect(t.fold<int>(0, (a, x) => a + x.amount), 400000);
  });

  test('split: advances, weights, total, saved; not in Thu chi', () {
    final s = FamilyHubState();
    final expenses = s.expenses.length;
    final r = s.addSplit(title: 'Ăn lẩu', total: 600000, names: ['Hùng', 'Mai', 'An']);
    expect(r.shares.map((x) => x.amount), [200000, 200000, 200000]);
    expect(r.missing, 600000);
    s.setSplitAdvanced(r.id, 0, 600000);
    var cur = s.splits.first;
    expect(cur.missing, 0);
    expect(cur.transfers.map((t) => '${t.from}>${t.to}'), containsAll(['Mai>Hùng', 'An>Hùng']));
    s.setSplitWeight(r.id, 2, 0.5);
    cur = s.splits.first;
    expect(cur.shares.map((x) => x.amount), [240000, 240000, 120000]);
    expect(cur.shares.fold<int>(0, (a, x) => a + x.amount), 600000);
    s.setSplitTotal(r.id, 500000);
    expect(s.splits.first.shares.fold<int>(0, (a, x) => a + x.amount), 500000);
    expect(s.expenses.length, expenses);
    final back = FamilyHubState()..importBackupJson(s.exportBackupJson());
    expect(back.splits.single.shares.first.advanced, 600000);
  });

  test('older saves: "ai trả trước" becomes that person\'s advance', () {
    final r = SplitRecord.fromJson({
      'id': 'x',
      'title': 'Cũ',
      'total': 300000,
      'payer': 'Mai',
      'atIso': '2026-11-01T00:00:00.000',
      'shares': [
        {'name': 'Hùng', 'amount': 150000, 'paid': false},
        {'name': 'Mai', 'amount': 150000, 'paid': true},
      ],
    });
    expect(r.shares.last.advanced, 300000);
    expect(r.transfers.single.from, 'Hùng');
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
