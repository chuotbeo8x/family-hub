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
  final int amount;
  final bool paid;

  const SplitShare({
    required this.name,
    this.weight = 1,
    required this.amount,
    this.paid = false,
  });

  SplitShare copyWith({bool? paid}) =>
      SplitShare(name: name, weight: weight, amount: amount, paid: paid ?? this.paid);

  Map<String, dynamic> toJson() =>
      {'name': name, 'weight': weight, 'amount': amount, 'paid': paid};

  factory SplitShare.fromJson(Map<String, dynamic> j) => SplitShare(
        name: j['name'] as String? ?? '',
        weight: (j['weight'] as num?)?.toDouble() ?? 1,
        amount: (j['amount'] as num?)?.toInt() ?? 0,
        paid: j['paid'] as bool? ?? false,
      );
}

/// A split kept in the Chia tiền history (not in Thu chi).
class SplitRecord {
  final String id;
  final String title;
  final int total;
  final String payer;
  final String atIso;
  final List<SplitShare> shares;

  const SplitRecord({
    required this.id,
    required this.title,
    required this.total,
    this.payer = '',
    required this.atIso,
    required this.shares,
  });

  DateTime get at => DateTime.tryParse(atIso) ?? DateTime(2000);
  int get unpaid => shares.where((s) => !s.paid).fold(0, (a, s) => a + s.amount);
  bool get settled => shares.every((s) => s.paid);

  SplitRecord withShares(List<SplitShare> next) => SplitRecord(
      id: id, title: title, total: total, payer: payer, atIso: atIso, shares: next);

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'total': total,
        'payer': payer,
        'atIso': atIso,
        'shares': shares.map((s) => s.toJson()).toList(),
      };

  factory SplitRecord.fromJson(Map<String, dynamic> j) => SplitRecord(
        id: j['id'] as String,
        title: j['title'] as String? ?? '',
        total: (j['total'] as num?)?.toInt() ?? 0,
        payer: j['payer'] as String? ?? '',
        atIso: j['atIso'] as String? ?? '',
        shares: [
          for (final s in (j['shares'] as List? ?? const []))
            SplitShare.fromJson(Map<String, dynamic>.from(s as Map)),
        ],
      );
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
