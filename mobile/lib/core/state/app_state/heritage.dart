part of '../app_state.dart';

/// Nếp nhà: bài viết văn cúng, gia phong, kinh nghiệm.
extension FamilyHubHeritage on FamilyHubState {
  List<HeritageArticle> get heritageArticles =>
      List.unmodifiable(_heritageArticles);

  List<HeritageArticle> heritageArticlesForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    final list =
        _heritageArticles.where((a) => a.spaceOwner == target).toList();
    list.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.id.compareTo(a.id);
    });
    return list;
  }

  List<HeritageArticle> allPrayerArticles() {
    final list =
        _heritageArticles.where((a) => a.category == 'Văn cúng').toList();
    list.sort((a, b) => a.pinned == b.pinned ? 0 : (a.pinned ? -1 : 1));
    return list;
  }

  /// The văn khấn assigned to [occasionKey] (a kind like 'Giỗ' or one
  /// event like 'anniv:m2'). Nothing is guessed: unassigned means none.
  HeritageArticle? prayerForOccasion(
    String occasionKey, {
    AppSpace? preferredSpace,
  }) {
    final prayers = allPrayerArticles();
    if (preferredSpace != null) {
      for (final a in prayers) {
        if (a.spaceOwner == preferredSpace &&
            a.occasions.contains(occasionKey)) {
          return a;
        }
      }
    }
    for (final a in prayers) {
      if (a.occasions.contains(occasionKey)) return a;
    }
    return null;
  }

  /// Prayer for a calendar item: one assigned to this exact event first,
  /// then one assigned to its kind of occasion.
  /// Clan giỗ and rites in the next [days] days, with who looks after
  /// them (Ban lễ nghi) and the văn khấn assigned.
  List<({UnifiedCalendarItem item, String keepers, HeritageArticle? prayer})>
      clanOccasions({int days = 120}) {
    final keepers =
        clanDutyHolders(ClanDuty.rites).map((m) => m.name).join(', ');
    return [
      for (final it
          in upcomingUnifiedItems(days: days, spaceFilter: AppSpace.clan))
        if (it.sourceType == CalendarSourceType.anniversary &&
            it.space == AppSpace.clan)
          (item: it, keepers: keepers, prayer: prayerForCalendarItem(it)),
    ];
  }

  HeritageArticle? prayerForCalendarItem(UnifiedCalendarItem item) {
    final specific = FamilyHubState.specificOccasionKey(item);
    if (specific != null) {
      final p = prayerForOccasion(specific, preferredSpace: item.space);
      if (p != null) return p;
    }
    final kind = item.heritageKeyword ??
        (item.sourceType == CalendarSourceType.anniversary ? 'Giỗ' : null);
    return kind == null
        ? null
        : prayerForOccasion(kind, preferredSpace: item.space);
  }

  /// Assigns a prayer to an occasion; one prayer per occasion, so it is
  /// taken off any other prayer first.
  void assignPrayer(String articleId, String occasionKey) {
    final target =
        _heritageArticles.where((a) => a.id == articleId).firstOrNull;
    if (target == null ||
        target.category != 'Văn cúng' || // l10n-ignore: saved value
        !canEditHeritage(target.spaceOwner)) {
      return;
    }
    for (var i = 0; i < _heritageArticles.length; i++) {
      final a = _heritageArticles[i];
      final has = a.occasions.contains(occasionKey);
      if (a.id == articleId && !has) {
        _heritageArticles[i] =
            a.copyWith(occasions: [...a.occasions, occasionKey]);
      } else if (a.id != articleId && has && canEditHeritage(a.spaceOwner)) {
        _heritageArticles[i] = a.copyWith(
            occasions: a.occasions.where((o) => o != occasionKey).toList());
      }
    }
    _commit();
  }

  void unassignPrayer(String articleId, String occasionKey) {
    final i = _heritageArticles.indexWhere((a) => a.id == articleId);
    if (i == -1) return;
    final a = _heritageArticles[i];
    if (!canEditHeritage(a.spaceOwner) || !a.occasions.contains(occasionKey)) {
      return;
    }
    _heritageArticles[i] = a.copyWith(
        occasions: a.occasions.where((o) => o != occasionKey).toList());
    _commit();
  }

  /// Readable name of an occasion key.
  String occasionLabel(String key) {
    if (key.startsWith('anniv:')) {
      final m = genealogy.findMember(key.substring(6));
      return appL10n.commonAnniversaryShort(
          m == null ? '(${appL10n.occasionDeletedPerson})' : m.name);
    }
    if (key.startsWith('event:')) {
      final id = key.substring(6);
      for (final e in _customEvents) {
        if (e.id == id) return e.title;
      }
      return appL10n.occasionDeletedEvent;
    }
    return prayerOccasionLabels[key] ?? key;
  }

  void addHeritageArticle(HeritageArticle article) {
    if (!canEditHeritage(article.spaceOwner)) return;
    if (article.title.trim().isEmpty || article.content.trim().isEmpty) return;
    final a = article.id.isEmpty
        ? HeritageArticle.fromJson({
            ...article.toJson(),
            'id': _newUniqueId('her', _heritageArticles.map((x) => x.id)),
          })
        : article;
    _heritageArticles.insert(0, a);
    _commit();
  }

  void updateHeritageArticle(HeritageArticle updated) {
    final idx = _heritageArticles.indexWhere((a) => a.id == updated.id);
    if (idx == -1) return;
    if (!canEditHeritage(_heritageArticles[idx].spaceOwner) ||
        !canEditHeritage(updated.spaceOwner)) {
      return;
    }
    if (updated.title.trim().isEmpty || updated.content.trim().isEmpty) return;
    _heritageArticles[idx] = updated.copyWith(editedBy: actingDisplayName);
    _commit();
  }

  void togglePinHeritageArticle(String id) {
    final idx = _heritageArticles.indexWhere((a) => a.id == id);
    if (idx == -1 || !canEditHeritage(_heritageArticles[idx].spaceOwner)) {
      return;
    }
    _heritageArticles[idx] =
        _heritageArticles[idx].copyWith(pinned: !_heritageArticles[idx].pinned);
    _commit();
  }

  void removeHeritageArticle(String id) {
    final idx = _heritageArticles.indexWhere((a) => a.id == id);
    if (idx == -1 || !canDeleteHeritage(_heritageArticles[idx].spaceOwner)) {
      return;
    }
    _heritageArticles.removeAt(idx);
    _commit();
  }
}
