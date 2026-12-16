import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/utils/tu_vi.dart';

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
    final r = s.addSplit(title: 'Ăn lẩu', total: 600000, names: ['Hùng', 'Mai', 'An'])!;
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

  test('tử vi: element, star, limits by lunar year and gender', () {
    expect(napAm(1984), 'Hải Trung Kim');
    expect(napAm(1988), 'Đại Lâm Mộc');
    expect(napAm(2026), 'Thiên Hà Thuỷ');
    expect(elementOf(1988), 'Mộc');
    final age = tuoiMu(1988, 2026);
    expect(age, 39);
    expect(starOf(age, male: true), 'Thuỷ Diệu');
    expect(starOf(10, male: true), 'La Hầu');
    expect(starOf(10, male: false), 'Kế Đô');
    expect(kimLau(age), contains('Thê'));
    expect(hoangOc(age).name, 'Lục Hoang Ốc');
    expect(hoangOc(10).name, 'Nhất Cát');
    expect(isTamTai(1988, 2022), isTrue); // Thìn → Dần, Mão, Thìn
    expect(isTamTai(1988, 2026), isFalse);
  });

  test('hợp tuổi: tam hợp counts, khắc mệnh takes away', () {
    final r = hopTuoi(1988, 1984); // Thìn – Tý, Mộc – Kim
    expect(r.notes.any((n) => n.contains('Tam hợp')), isTrue);
    expect(r.notes.any((n) => n.contains('khắc')), isTrue);
    final x = hopTuoi(1984, 1990); // Tý – Ngọ: lục xung
    expect(x.notes.any((n) => n.contains('Lục xung')), isTrue);
  });

  test('xem ngày: twelve gods in order, clash with an age', () {
    final d = DateTime(2026, 11, 28);
    final r = readDay(d);
    expect(r.canChi.split(' ').length, 2);
    expect(trucNotes.containsKey(r.truc), isTrue);
    // Next day moves one god on.
    final next = readDay(d.add(const Duration(days: 1)));
    expect(next.god, isNot(r.god));
    final chi = chiOfDay(d);
    final clashYear = [for (var y = 1980; y < 1992; y++) y]
        .firstWhere((y) => (chiOfYear(y) - chi).abs() == 6);
    expect(dayClashes(d, clashYear), isTrue);
  });

  test('mini app list starts with Karaoke as a web app', () {
    expect(miniApps.first.id, 'karaoke');
    expect(miniApps.first.isWeb, isTrue);
    expect(miniApps.length, 4);
  });

  test('small bills never give a negative part; overpaid is flagged', () {
    final a = splitAmounts(1500, [1, 1, 1]);
    expect(a.reduce((x, y) => x + y), 1500);
    expect(a.every((x) => x >= 0), isTrue);
    expect(a, [500, 500, 500]);
    final b = splitAmounts(100000, [1, 1, 1]);
    expect(b.reduce((x, y) => x + y), 100000);
    expect(b.every((x) => x % 1000 == 0 || x == b.first), isTrue);
    final s = FamilyHubState();
    final r = s.addSplit(title: 'Ăn', total: 300000, names: ['A', 'B'])!;
    s.setSplitAdvanced(r.id, 0, 400000);
    expect(s.splits.first.overpaid, 100000);
  });
}
