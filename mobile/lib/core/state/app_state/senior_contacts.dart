part of '../app_state.dart';

/// Danh bạ gọi nhanh của người cao tuổi.
extension FamilyHubSeniorContacts on FamilyHubState {
  /// Most called first (order kept for ties).
  List<SeniorContact> get seniorContacts {
    final list = [..._seniorContacts];
    final order = {for (var i = 0; i < list.length; i++) list[i].id: i};
    list.sort((a, b) {
      final c = b.callCount.compareTo(a.callCount);
      return c != 0 ? c : order[a.id]!.compareTo(order[b.id]!);
    });
    return List.unmodifiable(list);
  }

  void noteSeniorCall(String contactId) {
    final i = _seniorContacts.indexWhere((c) => c.id == contactId);
    if (i == -1) return;
    _seniorContacts[i] = _seniorContacts[i]
        .copyWith(callCount: _seniorContacts[i].callCount + 1);
    _commit();
  }
}
