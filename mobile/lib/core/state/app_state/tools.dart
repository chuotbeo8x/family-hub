part of '../app_state.dart';

/// Tiện ích trên Hôm nay: chia tiền, vòng quay.
extension FamilyHubTools on FamilyHubState {
  List<SplitRecord> get splits {
    final list = [..._splits]..sort((a, b) => b.atIso.compareTo(a.atIso));
    return list;
  }

  SplitRecord? addSplit({
    required String title,
    required int total,
    required List<String> names,
    DateTime? at,
  }) {
    final cleanNames = <String>[];
    for (final raw in names) {
      final n = raw.trim();
      if (n.isEmpty) continue;
      if (cleanNames.any((x) => x.toLowerCase() == n.toLowerCase())) continue;
      cleanNames.add(n);
    }
    if (total <= 0 || cleanNames.isEmpty) return null;
    final r = SplitRecord(
      id: _newUniqueId('split', _splits.map((x) => x.id)),
      title: title.trim().isEmpty ? appL10n.toolsSplit : title.trim(),
      total: total,
      atIso: (at ?? hubNow()).toIso8601String(),
      shares: [for (final n in cleanNames) SplitShare(name: n, amount: 0)],
    ).recomputed();
    _splits.add(r);
    _commit();
    return r;
  }

  void _updateSplit(String id, SplitRecord Function(SplitRecord) f) {
    final i = _splits.indexWhere((x) => x.id == id);
    if (i == -1) return;
    final next = f(_splits[i]);
    if (identical(next, _splits[i])) return;
    _splits[i] = next;
    _commit();
  }

  void setSplitAdvanced(String id, int index, int amount) =>
      _updateSplit(id, (r) {
        if (index < 0 || index >= r.shares.length) return r;
        final shares = [...r.shares];
        shares[index] =
            shares[index].copyWith(advanced: amount < 0 ? 0 : amount);
        return r.copyWith(shares: shares);
      });

  void setSplitWeight(String id, int index, double weight) =>
      _updateSplit(id, (r) {
        if (index < 0 ||
            index >= r.shares.length ||
            !weight.isFinite ||
            weight <= 0) {
          return r;
        }
        final shares = [...r.shares];
        shares[index] = shares[index].copyWith(weight: weight);
        return r.copyWith(shares: shares).recomputed();
      });

  void setSplitTotal(String id, int total) => _updateSplit(
      id, (r) => total <= 0 ? r : r.copyWith(total: total).recomputed());

  void removeSplit(String id) {
    final before = _splits.length;
    _splits.removeWhere((x) => x.id == id);
    if (_splits.length != before) _commit();
  }

  List<String> get wheelOptions => List.unmodifiable(_wheelOptions);

  void setWheelOptions(List<String> options) {
    _wheelOptions
      ..clear()
      ..addAll([
        for (final o in options)
          if (o.trim().isNotEmpty) o.trim()
      ]);
    _commit();
  }
}
