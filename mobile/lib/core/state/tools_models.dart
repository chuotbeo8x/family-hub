import 'dart:math' as math;

// Tiện ích on Today: mini apps (Karaoke, Chia tiền, Vòng quay, Đếm ngược).

/// One mini app on the Today grid. [url] opens a web app in an in-app
/// browser tab; otherwise [id] names a built-in screen.
class MiniApp {
  final String id;
  final String title;
  final String? url;
  const MiniApp({required this.id, required this.title, this.url});
  bool get isWeb => url != null;
}

/// Add a line here to add a mini app.
const miniApps = <MiniApp>[
  MiniApp(id: 'karaoke', title: 'Karaoke', url: 'https://ktv.the18th.place'),
  MiniApp(id: 'split', title: 'Chia tiền'),
  MiniApp(id: 'wheel', title: 'Vòng quay'),
  MiniApp(id: 'countdown', title: 'Đếm ngược'),
];

/// One person's part of a split bill.
class SplitShare {
  final String name;
  final double weight;

  /// What this person should pay.
  final int amount;

  /// What this person already paid for the group (đã ứng).
  final int advanced;

  const SplitShare({
    required this.name,
    this.weight = 1,
    required this.amount,
    this.advanced = 0,
  });

  /// Positive: gets money back; negative: still has to pay.
  int get balance => advanced - amount;

  SplitShare copyWith({double? weight, int? amount, int? advanced}) => SplitShare(
        name: name,
        weight: weight ?? this.weight,
        amount: amount ?? this.amount,
        advanced: advanced ?? this.advanced,
      );

  Map<String, dynamic> toJson() =>
      {'name': name, 'weight': weight, 'amount': amount, 'advanced': advanced};

  factory SplitShare.fromJson(Map<String, dynamic> j) => SplitShare(
        name: j['name'] as String? ?? '',
        weight: (j['weight'] as num?)?.toDouble() ?? 1,
        amount: (j['amount'] as num?)?.toInt() ?? 0,
        advanced: (j['advanced'] as num?)?.toInt() ?? 0,
      );
}

/// A split kept in the Chia tiền history (not in Thu chi).
class SplitRecord {
  final String id;
  final String title;
  final int total;
  final String atIso;
  final List<SplitShare> shares;

  const SplitRecord({
    required this.id,
    required this.title,
    required this.total,
    required this.atIso,
    required this.shares,
  });

  DateTime get at => DateTime.tryParse(atIso) ?? DateTime(2000);
  int get advancedTotal => shares.fold(0, (a, s) => a + s.advanced);

  /// Part of the total nobody has put in yet.
  int get missing => total - advancedTotal;

  /// Everyone has paid in and nobody is owed anything.
  bool get settled => missing <= 0 && shares.every((s) => s.balance == 0);

  List<({String from, String to, int amount})> get transfers => settleTransfers(
      [for (final s in shares) (name: s.name, balance: s.balance)]);

  SplitRecord copyWith({int? total, List<SplitShare>? shares}) => SplitRecord(
      id: id, title: title, total: total ?? this.total, atIso: atIso, shares: shares ?? this.shares);

  /// Amounts follow [total] and the weights.
  SplitRecord recomputed() {
    final amounts = splitAmounts(total, [for (final s in shares) s.weight]);
    return copyWith(shares: [
      for (var i = 0; i < shares.length; i++) shares[i].copyWith(amount: amounts[i]),
    ]);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'total': total,
        'atIso': atIso,
        'shares': shares.map((s) => s.toJson()).toList(),
      };

  factory SplitRecord.fromJson(Map<String, dynamic> j) {
    final total = (j['total'] as num?)?.toInt() ?? 0;
    final payer = j['payer'] as String? ?? '';
    var shares = [
      for (final s in (j['shares'] as List? ?? const []))
        SplitShare.fromJson(Map<String, dynamic>.from(s as Map)),
    ];
    // Older saves had "ai trả trước": that person put in the whole total.
    if (payer.isNotEmpty && shares.every((s) => s.advanced == 0)) {
      shares = [
        for (final s in shares) s.name == payer ? s.copyWith(advanced: total) : s,
      ];
    }
    return SplitRecord(
      id: j['id'] as String,
      title: j['title'] as String? ?? '',
      total: total,
      atIso: j['atIso'] as String? ?? '',
      shares: shares,
    );
  }
}

/// Splits [total] by [weights] (1 = one full share). Amounts are rounded to
/// 1.000 đ and the rounding is put on the first person so the sum matches.
List<int> splitAmounts(int total, List<double> weights) {
  if (weights.isEmpty) return const [];
  final sum = weights.fold<double>(0, (a, w) => a + w);
  if (sum <= 0) return List.filled(weights.length, 0);
  final out = [
    for (final w in weights) ((total * w / sum) / 1000).round() * 1000,
  ];
  final diff = total - out.fold<int>(0, (a, v) => a + v);
  out[0] += diff;
  return out;
}

/// Who sends whom how much, in few transfers: the one who owes most pays
/// the one owed most, until everyone is even. Only covers money already
/// put in (a missing part of the total is shown on its own).
List<({String from, String to, int amount})> settleTransfers(
    List<({String name, int balance})> people) {
  final owe = [for (final p in people) if (p.balance < 0) [p.name, -p.balance]];
  final get = [for (final p in people) if (p.balance > 0) [p.name, p.balance]];
  final out = <({String from, String to, int amount})>[];
  while (owe.isNotEmpty && get.isNotEmpty) {
    owe.sort((a, b) => (b[1] as int).compareTo(a[1] as int));
    get.sort((a, b) => (b[1] as int).compareTo(a[1] as int));
    final o = owe.first, g = get.first;
    final amt = math.min(o[1] as int, g[1] as int);
    if (amt <= 0) break;
    out.add((from: o[0] as String, to: g[0] as String, amount: amt));
    o[1] = (o[1] as int) - amt;
    g[1] = (g[1] as int) - amt;
    if (o[1] == 0) owe.removeAt(0);
    if (g[1] == 0) get.removeAt(0);
  }
  return out;
}

/// "Hùng, Mai ,, An" → [Hùng, Mai, An]; duplicates dropped.
List<String> parseNames(String raw) {
  final out = <String>[];
  for (final part in raw.split(RegExp(r'[,;\n]'))) {
    final n = part.trim();
    if (n.isEmpty) continue;
    if (out.any((x) => x.toLowerCase() == n.toLowerCase())) continue;
    out.add(n);
  }
  return out;
}

/// A date to count down to.
class CountdownItem {
  final String id;
  final String title;

  /// yyyy-mm-dd.
  final String date;

  const CountdownItem({required this.id, required this.title, required this.date});

  DateTime get day => DateTime.tryParse(date) ?? DateTime(2100);

  int daysLeft(DateTime now) =>
      day.difference(DateTime(now.year, now.month, now.day)).inDays;

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'date': date};

  factory CountdownItem.fromJson(Map<String, dynamic> j) => CountdownItem(
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        date: j['date'] as String? ?? '',
      );
}
