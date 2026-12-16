part of '../app_state.dart';

/// Đồng bộ dữ liệu với máy chủ.
extension FamilyHubSync on FamilyHubState {
  /// Phát sau mỗi lần dữ liệu đổi trên máy này (mỗi `_commit`).
  /// Bộ đồng bộ nghe để gửi lên server.
  Stream<void> get localChanges => _localChanges.stream;

  void _applyRemoteVirtualGenealogy(Map<String, dynamic> partial) {
    List<Map<String, dynamic>>? parseList(String key) {
      if (!partial.containsKey(key) || partial[key] == null) return null;
      final raw = partial[key];
      if (raw is! List) {
        throw FormatException('Expected List for $key');
      }
      return [
        for (final item in raw)
          item is Map
              ? Map<String, dynamic>.from(item)
              : throw FormatException('Expected Map item in $key'),
      ];
    }

    final persons = parseList('clanPersons');
    final edges = parseList('clanEdges');
    final edits = parseList('treeEdits');
    final clanSide = spaceSettings(AppSpace.clan).clanSide;

    final Set<String> removedPersons;
    if (persons != null) {
      final incomingIds = <String>{
        for (final p in persons)
          if (p['id'] is String && (p['id'] as String).isNotEmpty)
            p['id'] as String,
      };
      removedPersons = {
        for (final m in genealogy.members)
          if (isClanSide(m.side, clanSide) && !incomingIds.contains(m.id)) m.id,
      };
    } else {
      removedPersons = const {};
    }

    final Set<String> removedEdges;
    if (edges != null) {
      final byId = {for (final m in genealogy.members) m.id: m};
      final incomingEdgeIds = <String>{
        for (final e in edges) edgeDocId(e),
      };
      removedEdges = {
        for (final e in genealogy.edges)
          if (!FamilyHubState._touchesNonClanMember(e, byId, clanSide) &&
              !incomingEdgeIds.contains(edgeDocId(e.toJson())))
            edgeDocId(e.toJson()),
      };
    } else {
      removedEdges = const {};
    }

    _suppressGenealogyListener = true;
    try {
      genealogy.mergeRemote(
        persons: persons,
        edges: edges,
        edits: edits,
        removedPersons: removedPersons,
        removedEdges: removedEdges,
        clanSide: clanSide,
      );
      final clanPid = myClanPersonId;
      if (isClanCloudBound &&
          genealogy.egoMemberId.isEmpty &&
          clanPid.isNotEmpty &&
          genealogy.findMember(clanPid) != null) {
        genealogy.setEgoMember(clanPid);
      }
    } finally {
      _suppressGenealogyListener = false;
    }
  }

  void _syncProfileAndMembersFromRemotePersons({
    required Map<String, PersonRecord> personsBefore,
    required PersonRecord? selfBefore,
    bool preserveLocalSelfAvatar = false,
  }) {
    final pid = myPersonId;
    if (pid.isNotEmpty) {
      final selfAfter = _persons[pid];
      if (selfAfter != null) {
        final profileFieldsChanged = selfBefore == null ||
            FamilyHubState._personProfileFieldsChanged(selfBefore, selfAfter);
        final avatarChanged = !preserveLocalSelfAvatar &&
            !FamilyHubState._isClanStorageRef(selfAfter.avatarPath) &&
            ((selfBefore != null &&
                    selfBefore.avatarPath != selfAfter.avatarPath) ||
                (selfAfter.avatarPath != null &&
                    _userProfile.avatarPath != selfAfter.avatarPath) ||
                (selfAfter.avatarPath == null &&
                    FamilyHubState._isFamilyStorageRef(_userProfile.avatarPath)));
        if (profileFieldsChanged || avatarChanged) {
          _userProfile = _userProfile.copyWith(
            fullName: profileFieldsChanged && selfAfter.fullName.isNotEmpty
                ? selfAfter.fullName
                : null,
            nickname: profileFieldsChanged ? selfAfter.nickname : null,
            gender: profileFieldsChanged
                ? (selfAfter.gender == PersonGender.other
                    ? null
                    : selfAfter.gender)
                : null,
            clearGender:
                profileFieldsChanged && selfAfter.gender == PersonGender.other,
            birthDate:
                profileFieldsChanged ? (selfAfter.birthDate ?? '') : null,
            phone: profileFieldsChanged ? selfAfter.phone : null,
            province: profileFieldsChanged ? selfAfter.province : null,
            avatarPath: avatarChanged ? selfAfter.avatarPath : null,
            clearAvatar: avatarChanged && selfAfter.avatarPath == null,
          );
          if (profileFieldsChanged && selfAfter.fullName.isNotEmpty) {
            _authAccount =
                _authAccount.copyWith(displayName: selfAfter.fullName);
          }
        }
      }
    }

    final changedIds = <String>{
      for (final p in _persons.values)
        if (personsBefore[p.id] == null ||
            personsBefore[p.id]!.fullName != p.fullName ||
            personsBefore[p.id]!.phone != p.phone ||
            personsBefore[p.id]!.province != p.province ||
            personsBefore[p.id]!.birthDate != p.birthDate ||
            personsBefore[p.id]!.avatarPath != p.avatarPath)
          p.id,
    };
    if (changedIds.isEmpty) return;

    final fam = _spaceSettings[AppSpace.family];
    if (fam != null) {
      var listChanged = false;
      final updatedMembers = fam.members.map((m) {
        final targetPid = m.effectivePersonId;
        if (!changedIds.contains(targetPid)) return m;
        final p = _persons[targetPid];
        if (p == null) return m;
        final nextName = p.fullName.isNotEmpty ? p.fullName : m.name;
        final nextPhone = p.phone;
        final nextProvince = p.province;
        final nextBirthDate = p.birthDate;
        final allowAvatar = !(preserveLocalSelfAvatar && targetPid == pid) &&
            !FamilyHubState._isClanStorageRef(p.avatarPath) &&
            (p.avatarPath != null ||
                personsBefore[targetPid]?.avatarPath != null ||
                FamilyHubState._isFamilyStorageRef(m.avatarPath));
        final nextAvatar = allowAvatar ? p.avatarPath : m.avatarPath;
        if (m.name == nextName &&
            m.phone == nextPhone &&
            m.province == nextProvince &&
            m.birthDate == nextBirthDate &&
            m.avatarPath == nextAvatar) {
          return m;
        }
        listChanged = true;
        return m.copyWith(
          name: nextName,
          phone: nextPhone,
          province: nextProvince,
          birthDate: nextBirthDate,
          clearBirthDate: nextBirthDate == null,
          avatarPath: nextAvatar,
          clearAvatar: nextAvatar == null,
        );
      }).toList();
      if (listChanged) {
        _spaceSettings[AppSpace.family] = fam.copyWith(members: updatedMembers);
      }
    }

    for (final id in changedIds) {
      final p = _persons[id];
      final gm = p == null ? null : genealogy.findMember(id);
      if (p != null && gm != null) {
        final isSelfClan = _isSelfClanPerson(id);
        final allowPhone = !isSelfClan || _userProfile.sharePhoneWithClan;
        final allowBirth = !isSelfClan || _userProfile.shareBirthYearWithClan;
        final nextGender = p.gender == PersonGender.male
            ? 'male'
            : (p.gender == PersonGender.female ? 'female' : gm.gender);
        final nextName = p.fullName.isNotEmpty ? p.fullName : gm.name;
        final nextPhone = allowPhone ? p.phone : '';
        final nextShareContact = (isSelfClan && !allowPhone)
            ? false
            : gm.shareContactWithClan;
        final canMutateBirth = !isClanCloudBound || canEditTreePerson(gm.id);
        final clearGmBirth = (isSelfClan && !allowBirth && canMutateBirth) ||
            (p.birthDate == null && p.birthYear == null);
        final nextBirthDate =
            clearGmBirth ? null : (allowBirth ? p.birthDate : gm.birthDate);
        final nextBirthYear =
            clearGmBirth ? null : (allowBirth ? p.birthYear : gm.birthYear);
        final keepExistingGmProvince = FamilyHubState._shouldPreserveGenealogyProvince(
          gmProvince: gm.province,
          prevProvince: personsBefore[id]?.province,
          nextProvince: p.province,
        );
        final nextProvince = keepExistingGmProvince ? gm.province : p.province;
        if (gm.name != nextName ||
            gm.gender != nextGender ||
            gm.phone != nextPhone ||
            gm.shareContactWithClan != nextShareContact ||
            gm.province != nextProvince ||
            gm.birthDate != nextBirthDate ||
            gm.birthYear != nextBirthYear) {
          _suppressGenealogyListener = true;
          genealogy.updateMember(gm.copyWith(
            name: nextName,
            gender: nextGender,
            phone: nextPhone,
            shareContactWithClan: nextShareContact,
            province: nextProvince,
            birthDate: nextBirthDate,
            clearBirthDate: clearGmBirth,
            birthYear: nextBirthYear,
            clearBirthYear: clearGmBirth,
          ));
          _suppressGenealogyListener = false;
        }
      }
    }
  }

  /// Chuỗi JSON của từng liều/việc/sự kiện/giấy tờ Két, chỉ cho các khoá có
  /// trong [keys]. Khoá: 'd:<alarmId>', 't:<id>', 'e:<id>', 'v:<id>'.
  Map<String, String> _alarmSnapshot(Iterable<String> keys) {
    final k = keys.toSet();
    return {
      if (k.contains('medicineDoses'))
        for (final d in _medicineDoses)
          'd:${d.alarmId}': jsonEncode(d.toJson()),
      if (k.contains('tasks'))
        for (final t in _tasks) 't:${t.id}': jsonEncode(t.toJson()),
      if (k.contains('customEvents'))
        for (final e in _customEvents) 'e:${e.id}': jsonEncode(e.toJson()),
      if (k.contains('vaultDocs'))
        for (final v in _vaultDocs) 'v:${v.id}': jsonEncode(v.toJson()),
    };
  }

  /// So với [before]: mục mất thì huỷ nhắc; mục mới hoặc đổi thì đặt lại.
  /// Lỗi của bộ nhắc bị bỏ qua.
  void _reconcileAlarms(Map<String, String> before, Iterable<String> keys) {
    if (isExploreMode) return;
    final after = _alarmSnapshot(keys);
    void swallow(Future<void> f) => unawaited(f.catchError((Object _) {}));
    for (final key in before.keys) {
      if (after.containsKey(key)) continue;
      final id = key.substring(2);
      if (key[0] == 'v') {
        swallow(_cancelVaultDocReminders(id));
        continue;
      }
      if (key[0] == 'd') {
        final doseId = int.tryParse(id);
        if (doseId != null) swallow(_cancelDoseAlarms(doseId));
        continue;
      }
      final alarmId = key[0] == 't'
          ? FamilyHubState._taskAlarmId(id)
          : FamilyHubState._eventAlarmId(id);
      swallow(alarmService.cancelReminder(alarmId));
    }
    for (final entry in after.entries) {
      if (before[entry.key] == entry.value) continue;
      final id = entry.key.substring(2);
      try {
        switch (entry.key[0]) {
          case 'd':
            for (final d in _medicineDoses.reversed) {
              if ('${d.alarmId}' == id) {
                swallow(_rescheduleDose(d));
                break;
              }
            }
          case 't':
            for (final t in _tasks.reversed) {
              if (t.id == id) {
                unawaited(_scheduleTaskReminder(t));
                break;
              }
            }
          case 'v':
            for (final v in _vaultDocs.reversed) {
              if (v.id == id) {
                unawaited(_scheduleVaultDocReminders(v));
                break;
              }
            }
          default:
            for (final e in _customEvents.reversed) {
              if (e.id == id) {
                unawaited(_scheduleEventReminder(e));
                break;
              }
            }
        }
      } catch (_) {}
    }
  }
}
