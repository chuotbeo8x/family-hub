part of '../app_state.dart';

/// Nhịp cầu yêu thương: vị trí và thời tiết, tự tính gợi ý hỏi thăm, chúc mừng, chăm sóc người thân.
extension FamilyHubCareEngine on FamilyHubState {
  double? get lastUserLat =>
      _lastUserLat ?? LocationWeatherService.lastKnownMemoryLocation?.lat;
  double? get lastUserLng =>
      _lastUserLng ?? LocationWeatherService.lastKnownMemoryLocation?.lng;

  String get currentUserProvince {
    final selfPerson = personForId(actorPersonIdFor(AppSpace.family));
    if (selfPerson != null && selfPerson.province.trim().isNotEmpty) {
      return selfPerson.province.trim();
    }
    return _userProfile.province.trim();
  }

  /// Place shown next to the weather: the province the phone is in (when
  /// location is on), otherwise the profile province.
  String get currentWeatherPlace => _hereProvince ?? currentUserProvince;

  WeatherSnapshot? get currentUserWeather {
    if (_hereWeather != null) return _hereWeather;
    final prov = VietnamLocationCatalog.findByText(currentUserProvince);
    // Only the user's own province — never another member's by accident.
    return prov == null ? null : _provinceWeather[prov.name];
  }

  WeatherSnapshot? get hereWeather => _hereWeather;
  String? get hereProvince => _hereProvince;
  bool get hasHereWeather =>
      locationEnabled && _hereWeather != null && _hereProvince != null;

  bool get locationEnabled => _appSettings.locationConsent == 'on';
  bool get shouldAskLocation => _appSettings.locationConsent == 'ask';

  /// Đã qua màn xin quyền của luồng bắt đầu (L-006).
  bool get permissionPrimerSeen => _appSettings.permissionPrimerSeen;

  /// Ghi nhận đã qua màn xin quyền: Hôm nay không hỏi vị trí nữa, và đăng
  /// xuất vẫn giữ (cài đặt của máy, L-002).
  Future<void> markPermissionPrimerSeen() async {
    if (_appSettings.permissionPrimerSeen) return;
    _appSettings = _appSettings.copyWith(permissionPrimerSeen: true);
    _commit();
  }

  /// Bật/tắt vị trí theo thao tác chủ động của người dùng (bấm cập nhật thời
  /// tiết ở Hero Hôm nay hoặc công tắc trong Cài đặt). Khi bật sẽ gọi thẳng
  /// hộp xin quyền của hệ điều hành và chỉ giữ trạng thái bật khi được cấp.
  Future<LocationPermissionOutcome> setLocationConsent(bool on) async {
    if (!on) {
      _appSettings = _appSettings.copyWith(locationConsent: 'off');
      _hereWeather = null;
      _hereProvince = null;
      _commit();
      return LocationPermissionOutcome.denied;
    }
    final outcome = await LocationWeatherService.requestLocationPermission();
    if (outcome != LocationPermissionOutcome.granted) {
      _appSettings = _appSettings.copyWith(locationConsent: 'off');
      _hereWeather = null;
      _hereProvince = null;
      _commit();
      return outcome;
    }
    _appSettings = _appSettings.copyWith(locationConsent: 'on');
    _commit();
    await refreshLocationAndWeather(requestPermissionIfNeeded: false);
    return LocationPermissionOutcome.granted;
  }

  /// Called when the app comes back to the foreground: refresh only if the
  /// last update is older than [maxAge] (no background tracking).
  Future<void> refreshLocationIfStale({
    Duration maxAge = const Duration(minutes: 30),
  }) async {
    final last = _lastLocationRefresh;
    if (last != null && hubNow().difference(last) < maxAge) return;
    await refreshLocationAndWeather();
  }

  @visibleForTesting
  void seedWeatherAndHereProvinceForTest({
    Map<String, WeatherSnapshot>? weather,
    String? hereProvince,
  }) {
    if (weather != null) {
      _provinceWeather.addAll(weather);
    }
    if (hereProvince != null) {
      _hereProvince = hereProvince;
    }
  }

  @visibleForTesting
  Map<String, WeatherSnapshot> get provinceWeatherCacheForTest =>
      Map.unmodifiable(_provinceWeather);

  /// Automatically computes prioritized Care Suggestions from members, cadence,
  /// GPS distance, Open-Meteo weather, anniversaries, holidays, birthdays, exams & medicines.
  List<CareSuggestion> computeCareSuggestions([DateTime? referenceNow]) {
    final now = referenceNow ?? hubNow();
    final today = dateOnly(now);
    final dayKey = '${today.year}-${today.month}-${today.day}';
    if (referenceNow == null &&
        _careCache != null &&
        _careCacheRevision == _stateRevision &&
        _careCacheDayKey == dayKey) {
      return _careCache!;
    }
    final markersToday = VietnameseLunarCalendar.getCulturalMarkersForDate(now);
    final nextAnniv = getNextAnniversary(now);

    // User reference coordinates (real GPS -> fallback home province Hà Nội)
    final userLat = lastUserLat ?? 21.0285;
    final userLng = lastUserLng ?? 105.8542;

    // Gather deduplicated living people (excluding self & infants).
    // Quan hệ lấy theo thứ tự: tính từ cây gia phả (mình gọi người đó là
    // gì), rồi quan hệ ghi tay. Người có tài khoản đồng bộ về thường không
    // có quan hệ ghi tay, nên trước đây ông bà, bố mẹ có tài khoản không
    // bao giờ được gợi ý hỏi thăm.
    String treeRelation(String? personId) {
      if (personId == null || personId.isEmpty) return '';
      if (genealogy.findMember(personId) == null) return '';
      final r = relativeRelationFor(personId, fallback: '');
      return (r == 'Bản thân' || r == 'Họ hàng') ? '' : r;
    }

    final people = <({
      String id,
      String personId,
      String name,
      String relation,
      String phone,
      String province,
      String? birthDate,
      AppSpace space,
      String note,
    })>[];
    final indexByName = <String, int>{};
    final selfNorm = normalizeVietnamese(_userProfile.fullName);
    final famActor =
        actingMemberId != null ? actingMemberForSpace(AppSpace.family) : null;
    final selfIds = <String>{
      myPersonId,
      myClanPersonId,
      if (famActor != null) ...[famActor.id, famActor.effectivePersonId],
    }..remove('');

    void addPerson({
      required String id,
      required String personId,
      required String name,
      required String relation,
      required String phone,
      required String province,
      required String? birthDate,
      required AppSpace space,
      required String note,
    }) {
      final norm = normalizeVietnamese(name);
      if (norm.isEmpty || norm == selfNorm) return;
      final at = indexByName[norm];
      if (at == null) {
        indexByName[norm] = people.length;
        people.add((
          id: id,
          personId: personId,
          name: name,
          relation: relation,
          phone: phone,
          province: province,
          birthDate: birthDate,
          space: space,
          note: note,
        ));
        return;
      }
      // Cùng một người ở nhiều nơi: bù chỗ còn trống thay vì bỏ qua.
      final cur = people[at];
      people[at] = (
        id: cur.id,
        personId: cur.personId.trim().isNotEmpty ? cur.personId : personId,
        name: cur.name,
        relation: cur.relation.trim().isNotEmpty ? cur.relation : relation,
        phone: cur.phone.trim().isNotEmpty ? cur.phone : phone,
        province: cur.province.trim().isNotEmpty ? cur.province : province,
        birthDate: (cur.birthDate ?? '').trim().isNotEmpty
            ? cur.birthDate
            : birthDate,
        space: cur.space,
        note: cur.note.trim().isNotEmpty ? cur.note : note,
      );
    }

    for (final sp in [AppSpace.family, AppSpace.clan]) {
      for (final m in spaceSettings(sp).members) {
        if (m.note.toLowerCase().contains('tháng tuổi')) continue;
        final pid = m.effectivePersonId;
        if (selfIds.contains(pid) || selfIds.contains(m.id)) continue;
        final fromTree = treeRelation(pid);
        addPerson(
          id: m.id,
          personId: pid,
          name: m.name,
          relation: fromTree.isNotEmpty ? fromTree : m.relation,
          phone: m.phone,
          province: m.province,
          birthDate: m.birthDate,
          space: sp,
          note: m.note,
        );
      }
    }
    for (final gm in genealogy.members) {
      if (!gm.isAlive || gm.side == 'SELF' || selfIds.contains(gm.id)) {
        continue;
      }
      final fromTree = treeRelation(gm.id);
      addPerson(
        id: 'gen_${gm.id}',
        personId: gm.id,
        name: gm.name,
        relation: fromTree.isNotEmpty ? fromTree : gm.relation,
        phone: gm.phone,
        province: gm.province,
        birthDate: gm.birthDate,
        space: AppSpace.clan,
        note: gm.branch,
      );
    }

    final results = <CareSuggestion>[];
    for (final p in people) {
      if (_careMutedPersonIds.contains(p.id)) continue;

      final snoozeIso = _careSnoozedUntilIso[p.id];
      if (snoozeIso != null) {
        final until = DateTime.tryParse(snoozeIso);
        if (until != null && now.isBefore(until)) continue;
      }

      final lastIso = _careLastContactedIso[p.id];
      final lastDt = lastIso != null ? DateTime.tryParse(lastIso) : null;
      final contactedToday = lastDt != null &&
          isSameDay(lastDt, today);
      final daysSince = lastDt != null
          ? daysBetween(lastDt, today)
          : null;

      // Resolve location & distance
      final provObj = VietnamLocationCatalog.findByText(
        p.province.isNotEmpty
            ? p.province
            : (p.space == AppSpace.clan
                ? spaceSettings(AppSpace.clan).clanHometown
                : ''),
      );
      double? distKm;
      WeatherSnapshot? weather;
      if (provObj != null) {
        distKm = VietnamLocationCatalog.haversineKm(
          userLat,
          userLng,
          provObj.lat,
          provObj.lng,
        );
        weather = _provinceWeather[provObj.name];
      }

      final isElder = FamilyHubState._isElderOrExtendedRelation(p.relation);
      final isFar = distKm != null && distKm >= 30.0;
      final isNearRemoteHome =
          distKm != null && distKm < 12.0 && isElder && (daysSince ?? 0) >= 5;

      // General rule: cadence applies to elders/relatives OR anyone > 30km away
      final baseCycle = spaceSettings(p.space).careCycleDays;
      final targetCycle = p.space == AppSpace.clan
          ? baseCycle
          : (isElder ? baseCycle : (baseCycle + 3));

      final reasons = <String>[];
      var score = 0;
      var tag = 'Hỏi thăm'; // l10n-ignore: saved tag, shown through careTagLabel
      // Suggested messages below stay Vietnamese: they are sent to relatives
      // and are built from Vietnamese kinship pronouns.
      final pron = FamilyHubState._kinshipPronouns(
        p.relation,
        p.name,
        selfGender: _userProfile.gender,
      );
      String? customMsg;

      // 1. Severe weather at person's province (real Open-Meteo data)
      if (weather != null && weather.isSevere && (isElder || isFar)) {
        score += 48;
        tag = 'Thời tiết'; // l10n-ignore: saved tag, shown through careTagLabel
        final place = provObj?.name ?? p.province;
        if (weather.isExtremeCold) {
          reasons.add(appL10n.careReasonCold(place, weather.tempC.round()));
          customMsg =
              '${pron.targetCall} ơi, ở $place đang rét đậm ${weather.tempC.round()}°C, ${pron.you} nhớ giữ ấm và tắm sớm nhé${pron.a}!';
        } else if (weather.isExtremeHeat) {
          reasons.add(appL10n.careReasonHeat(place, weather.tempC.round()));
          customMsg =
              '${pron.targetCall} ơi, ở $place đang nắng nóng ${weather.tempC.round()}°C, nhớ uống đủ nước và hạn chế ra ngoài trưa nay nhé${pron.a}!';
        } else {
          reasons.add(
              appL10n.careReasonCondition(place, weather.conditionLabel));
          customMsg =
              '${pron.targetCall} ơi, nghe tin ở $place đang ${weather.conditionLabel}, nhà mình có an toàn không${pron.a}?';
        }
      }

      // 2. Birthday within 0-2 days
      final bdayIn = FamilyHubState.daysToBirthday(p.birthDate, now);
      if (bdayIn != null && bdayIn <= 2) {
        score += 55;
        tag = 'Sinh nhật'; // l10n-ignore: saved tag, shown through careTagLabel
        reasons.add(bdayIn == 0
            ? appL10n.careReasonBirthdayToday(p.name)
            : appL10n.careReasonBirthdayInDays(bdayIn, p.name));
        customMsg ??=
            'Chúc mừng sinh nhật ${pron.targetCall}! Chúc ${pron.you} luôn mạnh khoẻ, bình an và nhiều niềm vui${pron.a}!';
      }

      // 3. Upcoming Clan Anniversary within 0-5 days (for Clan head / elders)
      if (nextAnniv != null &&
          nextAnniv.daysUntil <= 5 &&
          p.space == AppSpace.clan &&
          isElder) {
        score += 42;
        if (tag == 'Hỏi thăm') tag = 'Giỗ chạp'; // l10n-ignore: saved tag, shown through careTagLabel
        reasons.add(nextAnniv.daysUntil == 0
            ? (nextAnniv.occurrence.isEve
                ? appL10n.careReasonAnnivEveToday(nextAnniv.member.relation)
                : appL10n.careReasonAnnivToday(nextAnniv.member.relation))
            : appL10n.careReasonAnnivInDays(
                nextAnniv.daysUntil, nextAnniv.member.relation));
        customMsg ??=
            '${pron.selfPronoun[0].toUpperCase()}${pron.selfPronoun.substring(1)} chào ${pron.targetCall}${pron.a}, sắp tới lễ Giỗ ${nextAnniv.member.relation} (${nextAnniv.solarDate.formatted}), gia đình cần chuẩn bị gì để ${pron.selfPronoun} phụ giúp${pron.a}!';
      }

      // 4. Vietnamese Cultural Holiday / Solar Term context
      for (final mk in markersToday) {
        final aud = mk.careAudience;
        if (aud == null) continue;
        final matchesAudience = aud == 'all_family' ||
            (aud == 'parents_elders' && isElder) ||
            (aud == 'women' && FamilyHubState._isFemaleRelation(p.relation)) ||
            (aud == 'children' && FamilyHubState._isChildRelation(p.relation));
        if (matchesAudience) {
          score += 38;
          if (tag == 'Hỏi thăm') tag = 'Ngày lễ'; // l10n-ignore: saved tag, shown through careTagLabel
          reasons.add(appL10n.careReasonHoliday(mk.title));
          customMsg ??=
              'Nhân dịp ${mk.title}, ${pron.selfPronoun} chúc ${pron.you} luôn mạnh khoẻ, vui vẻ và bình an!';
          break;
        }
      }

      // 5. Upcoming Exam (0-3 days) for student member
      for (final ex in _examSchedules) {
        if (matchesVietnameseQuery(ex.studentName, p.name)) {
          final exDt = parseDdMmYyyy(ex.examDate);
          if (exDt != null) {
            final diff = daysBetween(today, exDt);
            if (diff >= 0 && diff <= 3) {
              score += 36;
              if (tag == 'Hỏi thăm') tag = 'Học tập'; // l10n-ignore: saved tag, shown through careTagLabel
              reasons.add(diff == 0
                  ? appL10n.careReasonExamToday(p.name, ex.title)
                  : appL10n.careReasonExamInDays(diff, ex.title));
              customMsg ??=
                  'Chúc ${pron.you} bình tĩnh, tự tin làm bài thi ${ex.title} thật tốt nhé!';
              break;
            }
          }
        }
      }

      // 6. Pending Medicine Doses for this member
      final personNames = {
        ..._namesOfPerson(p.personId),
        p.name.trim().toLowerCase(),
      }..remove('');
      final pendingMedsForPerson = dosesOn(now, space: AppSpace.family)
          .where((d) =>
              !isDoseTakenOn(d, now) &&
              (_itemIsFor(d.memberIds, d.memberName, p.personId, personNames) ||
                  d.memberIds.contains(p.id)))
          .toList();
      if (pendingMedsForPerson.isNotEmpty) {
        score += 32;
        if (tag == 'Hỏi thăm') tag = 'Sức khoẻ'; // l10n-ignore: saved tag, shown through careTagLabel
        reasons.add(
            appL10n.careReasonPendingMeds(pendingMedsForPerson.length));
        customMsg ??=
            '${pron.targetCall} ơi, ${pron.you} nhớ uống thuốc đúng giờ nhé${pron.a}. ${_capitalizeFirst(pron.selfPronoun)} mong ${pron.you} luôn khoẻ.';
      }

      // 7. Cadence Overdue + Distance awareness (General Rule!)
      if ((isElder || isFar) &&
          (daysSince == null || daysSince >= targetCycle)) {
        final overdue = (daysSince ?? targetCycle) - targetCycle;
        score += 24 + (overdue.clamp(0, 14) * 2) + (isFar ? 8 : 0);
        if (tag == 'Hỏi thăm' && isFar) tag = 'Ở xa'; // l10n-ignore: saved tag, shown through careTagLabel
        if (daysSince != null) {
          reasons.add(appL10n.careReasonDaysSince(daysSince));
        } else {
          reasons.add(appL10n.careReasonTimeToAsk);
        }
      } else if (isNearRemoteHome) {
        score += 28;
        if (tag == 'Hỏi thăm') tag = 'Gần quê'; // l10n-ignore: saved tag, shown through careTagLabel
        reasons.add(appL10n.careReasonNearHome(p.name));
      }

      if (score == 0 && !contactedToday) continue;
      if (contactedToday) {
        // Still show briefly at the bottom if contacted today so user sees confirmation
        score = 5;
        if (reasons.isEmpty) reasons.add(appL10n.careReasonContactedToday);
      }

      final tsLabel = lastDt != null
          ? '${formatHhMm(lastDt.hour, lastDt.minute)} • ${lastDt.day}/${lastDt.month}'
          : null;

      results.add(CareSuggestion(
        id: 'care_${p.id}',
        personId: p.id,
        personName: p.name,
        relation: p.relation,
        phone: p.phone,
        province: provObj?.name ?? p.province,
        reason: '${reasons.join(' • ')}.',
        // Lời gửi vào Hộp thư: hỏi thăm ngắn, không hứa gọi điện.
        suggestedMessage: customMsg ??
            '${pron.targetCall} ơi, dạo này ${pron.you} có khoẻ không${pron.a}? ${_capitalizeFirst(pron.selfPronoun)} nhớ ${pron.you} lắm.',
        contextTag: contactedToday ? 'Đã hỏi thăm' : tag, // l10n-ignore: saved tag, shown through careTagLabel
        priorityScore: score,
        distanceKm: distKm,
        contacted: contactedToday,
        lastContactedAt: tsLabel,
        spaceOwner: p.space,
      ));
    }

    results.sort((a, b) {
      if (a.contacted != b.contacted) return a.contacted ? 1 : -1;
      return b.priorityScore.compareTo(a.priorityScore);
    });
    final frozen = List<CareSuggestion>.unmodifiable(results);
    if (referenceNow == null) {
      _careCache = frozen;
      _careCacheRevision = _stateRevision;
      _careCacheDayKey = dayKey;
    }
    return frozen;
  }

  List<CareSuggestion> get careSuggestions => computeCareSuggestions();

  List<CareSuggestion> careForSpace([AppSpace? space]) {
    final target = space ?? _activeSpace;
    return computeCareSuggestions()
        .where((c) => c.spaceOwner == target)
        .toList();
  }

  List<LoveMessage> get loveMessages => List.unmodifiable(_loveMessages);

  String _extractPersonId(String idOrPersonId) =>
      idOrPersonId.startsWith('care_')
          ? idOrPersonId.substring(5)
          : idOrPersonId;

  void markCareContacted(String idOrPersonId) {
    final key = _extractPersonId(idOrPersonId);
    _careLastContactedIso[key] = hubNow().toIso8601String();
    _careSnoozedUntilIso.remove(key);
    _commit();
  }

  void snoozeCarePerson(String idOrPersonId, {int days = 3}) {
    final key = _extractPersonId(idOrPersonId);
    _careSnoozedUntilIso[key] =
        hubNow().add(Duration(days: days)).toIso8601String();
    _commit();
  }

  void unsnoozeCarePerson(String idOrPersonId) {
    final key = _extractPersonId(idOrPersonId);
    if (_careSnoozedUntilIso.remove(key) != null) {
      _commit();
    }
  }

  void muteCarePerson(String idOrPersonId) {
    final key = _extractPersonId(idOrPersonId);
    _careMutedPersonIds.add(key);
    _commit();
  }

  void unmuteCarePerson(String idOrPersonId) {
    final key = _extractPersonId(idOrPersonId);
    if (_careMutedPersonIds.remove(key)) {
      _commit();
    }
  }

  void unmuteAllCarePeople() {
    _careMutedPersonIds.clear();
    _careSnoozedUntilIso.clear();
    _commit();
  }

  void sendLoveMessage({
    required String sender,
    required String recipient,
    required String message,
    String? suggestionId,
  }) {
    final now = hubNow();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final cleanMsg = message.trim();
    final id = _newUniqueId('lm', _loveMessages.map((m) => m.id));
    _loveMessages.insert(
      0,
      LoveMessage(
        id: id,
        sender: sender,
        recipient: recipient,
        message: cleanMsg,
        timestampLabel: appL10n.notifTimeToday('$hh:$mm'),
      ),
    );
    final actorId = actorPersonIdFor(AppSpace.family);
    _familyMessages.insert(
      0,
      FamilyMessage(
        id: 'msg_$id',
        channel: MessageChannelType.seniorMailbox,
        senderPersonId: actorId,
        senderName: sender,
        recipientName: recipient,
        content: cleanMsg,
        createdAtIso: now.toIso8601String(),
        timeLabel: appL10n.notifTimeToday('$hh:$mm'),
        readByPersonIds: [actorId],
      ),
    );
    if (suggestionId != null) {
      markCareContacted(suggestionId);
    } else {
      _commit();
    }
  }

  bool canDeleteLoveMessage(LoveMessage m) {
    final linked = messageById('msg_${m.id}') ?? messageById(m.id);
    if (linked != null) return canDeleteMessage(linked);
    if (canEditHealth(AppSpace.family)) return true;
    return m.sender.trim().toLowerCase() ==
        actingDisplayName.trim().toLowerCase();
  }

  bool deleteLoveMessage(String id) {
    final m = _loveMessages.where((x) => x.id == id).firstOrNull;
    if (m != null && !canDeleteLoveMessage(m)) return false;
    final linked = messageById('msg_$id') ?? messageById(id);
    if (linked != null && !canDeleteMessage(linked)) return false;
    _loveMessages.removeWhere((x) => x.id == id);
    _familyMessages.removeWhere((x) => x.id == 'msg_$id' || x.id == id);
    _commit();
    return true;
  }
}
