part of '../app_state.dart';

/// Cài đặt ba tầng: máy, người dùng, không gian.
extension FamilyHubSettings on FamilyHubState {
  AppSettings get appSettings => _appSettings;
  UserProfileSettings get userProfile => _userProfile;

  /// Active subtle seasonal theme resolved offline via Lunar/Solar calendar
  /// (or manual preview override from App Settings).
  HubSeasonalTheme get activeSeasonalTheme => SeasonalThemeResolver.resolve(
        date: hubNow(),
        userBirthDate: _userProfile.birthDate,
        autoEnabled: _appSettings.autoSeasonalTheme,
        overrideKey: _appSettings.seasonalThemeOverride,
      );

  SpaceSettings spaceSettings([AppSpace? space]) =>
      _spaceSettings[space ?? activeSpace]!;

  void updateAppSettings(AppSettings updated) {
    final prevBillsAndVehicles = _appSettings.notifyBillsAndVehicles;
    final prevMedicine = _appSettings.notifyMedicine;
    final prevTasks = _appSettings.notifyTasks;
    final prevInvitations = _appSettings.notifyInvitations;
    _appSettings = updated;
    if (updated.launchInSeniorMode && !_isSeniorMode) {
      _isSeniorMode = true;
    }
    if (!isExploreMode &&
        prevBillsAndVehicles != updated.notifyBillsAndVehicles) {
      for (final doc in List<VaultDocument>.from(_vaultDocs)) {
        if (updated.notifyBillsAndVehicles) {
          unawaited(_scheduleVaultDocReminders(doc));
        } else {
          unawaited(_cancelVaultDocReminders(doc.id));
        }
      }
    }
    if (!isExploreMode && prevMedicine != updated.notifyMedicine) {
      if (updated.notifyMedicine) {
        unawaited(_scheduleInitialAlarms());
      } else {
        for (final dose in List<MedicineDose>.from(_medicineDoses)) {
          unawaited(_cancelDoseAlarms(dose.alarmId));
        }
      }
    }
    if (!isExploreMode && prevTasks != updated.notifyTasks) {
      for (final t in List<HouseholdTask>.from(_tasks)) {
        unawaited(_scheduleTaskReminder(t));
      }
    }
    if (!isExploreMode && prevInvitations != updated.notifyInvitations) {
      for (final ev in List<CustomCalendarEvent>.from(_customEvents)) {
        unawaited(_scheduleEventReminder(ev));
      }
    }
    _commit();
    onAppSettingsChanged?.call();
  }

  void updateUserProfile(UserProfileSettings updated) {
    final pid = myPersonId;
    final prevAvatar = _userProfile.avatarPath;
    final prevProfileProvince = _userProfile.province;
    final prevSharePhoneWithClan = _userProfile.sharePhoneWithClan;
    final effectiveUpdated = !canEditMyAvatar
        ? updated.copyWith(
            avatarPath: prevAvatar,
            clearAvatar: prevAvatar == null,
          )
        : updated;
    final nextAvatar = effectiveUpdated.avatarPath;
    final avatarChanged = nextAvatar != prevAvatar;
    final bool? nextClanShareContact = !effectiveUpdated.sharePhoneWithClan
        ? false
        : (!prevSharePhoneWithClan ? true : null);
    _userProfile = effectiveUpdated;
    if (avatarChanged && !_authAccount.googlePhotoImported) {
      // Người dùng đã tự chọn hoặc xoá ảnh: không tự lấy ảnh Google nữa.
      _authAccount = _authAccount.copyWith(googlePhotoImported: true);
    }
    if (effectiveUpdated.linkedGenealogyMemberId.isNotEmpty &&
        genealogy.members
            .any((m) => m.id == effectiveUpdated.linkedGenealogyMemberId)) {
      _suppressGenealogyListener = true;
      genealogy.setEgoMember(effectiveUpdated.linkedGenealogyMemberId);
      _suppressGenealogyListener = false;
    }
    _authAccount = _authAccount.copyWith(
      displayName: effectiveUpdated.fullName,
      phone: effectiveUpdated.phone,
      email: effectiveUpdated.email,
    );
    if (pid.isNotEmpty) {
      syncPersonFields(
        personId: pid,
        fullName: effectiveUpdated.fullName,
        nickname: effectiveUpdated.nickname,
        gender: effectiveUpdated.gender ??
            _persons[pid]?.gender ??
            PersonGender.other,
        phone: effectiveUpdated.phone,
        province: effectiveUpdated.province,
        birthDate: effectiveUpdated.birthDate.isEmpty
            ? null
            : effectiveUpdated.birthDate,
        clearBirthDate: effectiveUpdated.birthDate.isEmpty,
        allowEmptyProvince: true,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
        avatarPath: avatarChanged ? nextAvatar : null,
        clearAvatar: avatarChanged && nextAvatar == null,
        syncGenealogy: !isClanCloudBound,
        shareContactWithClan: nextClanShareContact,
      );
    }
    final clanPid = myClanPersonId;
    if (isClanCloudBound &&
        clanPid.isNotEmpty &&
        clanPid != pid &&
        clanPid != effectiveUpdated.linkedGenealogyMemberId) {
      syncPersonFields(
        personId: clanPid,
        fullName: effectiveUpdated.fullName,
        phone: effectiveUpdated.phone,
        birthDate: effectiveUpdated.birthDate.isEmpty
            ? null
            : effectiveUpdated.birthDate,
        clearBirthDate: effectiveUpdated.birthDate.isEmpty,
        syncGenealogy: !clanRole.isViewer,
        shareContactWithClan: nextClanShareContact,
      );
    }
    if (effectiveUpdated.linkedGenealogyMemberId.isNotEmpty &&
        effectiveUpdated.linkedGenealogyMemberId != pid) {
      final linkedGm =
          genealogy.findMember(effectiveUpdated.linkedGenealogyMemberId);
      if (linkedGm != null && (!isClanCloudBound || !clanRole.isViewer)) {
        final canMutateLinkedBirth =
            !isClanCloudBound || canEditTreePerson(linkedGm.id);
        final clearBday = effectiveUpdated.birthDate.isEmpty ||
            (!effectiveUpdated.shareBirthYearWithClan && canMutateLinkedBirth);
        int? parsedYear;
        if (effectiveUpdated.birthDate.isNotEmpty) {
          parsedYear = birthYearOf(effectiveUpdated.birthDate);
        }
        final nextGender = effectiveUpdated.gender == PersonGender.male
            ? 'male'
            : (effectiveUpdated.gender == PersonGender.female
                ? 'female'
                : linkedGm.gender);
        final allowLocalPortrait = avatarChanged &&
            !isClanCloudBound &&
            (nextAvatar == null || !FamilyHubState._isFamilyStorageRef(nextAvatar));
        final keepExistingLinkedProvince = isClanCloudBound ||
            FamilyHubState._shouldPreserveGenealogyProvince(
              gmProvince: linkedGm.province,
              prevProvince: prevProfileProvince,
              nextProvince: effectiveUpdated.province,
            );
        final nextLinkedProvince = keepExistingLinkedProvince
            ? linkedGm.province
            : effectiveUpdated.province;
        final nextLinkedPhone = effectiveUpdated.sharePhoneWithClan
            ? effectiveUpdated.phone
            : '';
        final nextLinkedBirthDate = clearBday
            ? null
            : (effectiveUpdated.shareBirthYearWithClan
                ? effectiveUpdated.birthDate
                : linkedGm.birthDate);
        final nextLinkedBirthYear = clearBday
            ? null
            : (effectiveUpdated.shareBirthYearWithClan
                ? (parsedYear ?? linkedGm.birthYear)
                : linkedGm.birthYear);
        _suppressGenealogyListener = true;
        genealogy.updateMember(linkedGm.copyWith(
          name: effectiveUpdated.fullName,
          gender: nextGender,
          phone: nextLinkedPhone,
          shareContactWithClan:
              nextClanShareContact ?? linkedGm.shareContactWithClan,
          province: nextLinkedProvince,
          birthDate: nextLinkedBirthDate,
          clearBirthDate: clearBday,
          birthYear: nextLinkedBirthYear,
          clearBirthYear: clearBday,
          portraitPath: allowLocalPortrait ? nextAvatar : null,
          clearPortrait: allowLocalPortrait && nextAvatar == null,
        ));
        _suppressGenealogyListener = false;
      }
    }
    // Lựa chọn A: Khi đổi ảnh đại diện lúc đang gắn Dòng họ, đồng bộ bản
    // riêng sang clans/{cid}/media/genealogy/{myClanPersonId}/... để người họ
    // khác nhà vẫn đọc được portraitPath.
    if (avatarChanged &&
        isClanCloudBound &&
        clanPid.isNotEmpty &&
        !clanRole.isViewer) {
      if (nextAvatar == null) {
        _setClanAvatarLocal(clanPid, null,
            updatePersonIfNoFamily: !isCloudBound);
      } else if (FamilyHubState._isClanStorageRef(nextAvatar)) {
        _setClanAvatarLocal(
          clanPid,
          nextAvatar,
          updatePersonIfNoFamily: !isCloudBound,
        );
      } else {
        final cid = cloudClanId;
        final media = mediaService;
        if (cid != null && cid.isNotEmpty && media != null) {
          unawaited(_copyProfileAvatarToClan(
            sourceRef: nextAvatar,
            clanId: cid,
            clanPersonId: clanPid,
            media: media,
          ));
        }
      }
    }
    _commit();
  }

  Future<void> _copyProfileAvatarToClan({
    required String sourceRef,
    required String clanId,
    required String clanPersonId,
    required CloudMediaService media,
  }) async {
    try {
      final clanRef = await media.copyOrReuploadRef(
        sourceRef,
        targetSpaceScope: 'clan',
        targetSpaceId: clanId,
        targetCategory: 'genealogy',
        targetRecordId: clanPersonId,
        fieldName: 'portraitPath',
        isExploreMode: isExploreMode,
      );
      if (!isClanCloudBound ||
          cloudClanId != clanId ||
          myClanPersonId != clanPersonId ||
          _userProfile.avatarPath != sourceRef) {
        return;
      }
      if (FamilyHubState._isFamilyStorageRef(clanRef)) return;
      if (_setClanAvatarLocal(
        clanPersonId,
        clanRef,
        updatePersonIfNoFamily: !isCloudBound,
      )) {
        _commit();
      }
    } catch (_) {}
  }

  Future<String?> updateMyAvatarFromBytes(
    List<int> rawBytes, {
    CloudMediaService? media,
    bool Function()? shouldCommit,
  }) async {
    if (!canEditMyAvatar) return null;
    final bytes =
        rawBytes is Uint8List ? rawBytes : Uint8List.fromList(rawBytes);
    if (bytes.isEmpty) return null;
    final resolved = media ?? ensureMediaService();
    mediaService ??= resolved;
    final String ref;
    if (isCloudBound && cloudFamilyId != null && cloudFamilyId!.isNotEmpty) {
      ref = await resolved.stageImage(
        rawBytes: bytes,
        spaceScope: 'family',
        spaceId: cloudFamilyId,
        category: 'avatars',
        recordId: myPersonId.isNotEmpty ? myPersonId : 'self',
        fieldName: 'avatarPath',
        maxLongEdge: MediaCompressService.avatarMaxLongEdge,
        isExploreMode: isExploreMode,
      );
    } else if (isClanCloudBound &&
        cloudClanId != null &&
        cloudClanId!.isNotEmpty &&
        myClanPersonId.isNotEmpty) {
      ref = await resolved.stageImage(
        rawBytes: bytes,
        spaceScope: 'clan',
        spaceId: cloudClanId,
        category: 'genealogy',
        recordId: myClanPersonId,
        fieldName: 'portraitPath',
        maxLongEdge: MediaCompressService.avatarMaxLongEdge,
        isExploreMode: isExploreMode,
      );
    } else {
      ref = await resolved.stageImage(
        rawBytes: bytes,
        spaceScope: 'family',
        spaceId: null,
        category: 'avatars',
        recordId: myPersonId.isNotEmpty ? myPersonId : 'self',
        fieldName: 'avatarPath',
        maxLongEdge: MediaCompressService.avatarMaxLongEdge,
        isExploreMode: isExploreMode,
      );
    }
    if (shouldCommit != null && !shouldCommit()) return null;
    updateUserProfile(_userProfile.copyWith(avatarPath: ref));
    return ref;
  }

  void clearMyAvatar() {
    if (!canEditMyAvatar) return;
    updateUserProfile(_userProfile.copyWith(clearAvatar: true));
  }

  /// Chỉ nối tài khoản với một thành viên trên cây gia phả (không chép tên,
  /// SĐT, ngày sinh hay tỉnh của hồ sơ sang người đó).
  void linkMyGenealogyMember(String targetMemberId) {
    final targetMember = genealogy.findMember(targetMemberId);
    if (targetMemberId.isEmpty ||
        targetMember == null ||
        !targetMember.isAlive) {
      return;
    }
    final oldIds = <String>{
      _userProfile.linkedGenealogyMemberId,
      if (!isAnyCloudBound && _authAccount.claimedPersonId != null)
        _authAccount.claimedPersonId!,
    };
    final primaryCloudId = myPersonId;
    for (final oldId in oldIds) {
      if (oldId.isEmpty || oldId == targetMemberId) continue;
      if (isAnyCloudBound && oldId == primaryCloudId) continue;
      final prev = _persons[oldId];
      if (prev != null &&
          prev.lifecycleStatus == PersonLifecycleStatus.claimed) {
        _persons[oldId] = prev.copyWith(
          lifecycleStatus: prev.isAlive
              ? PersonLifecycleStatus.managed
              : PersonLifecycleStatus.deceased,
          clearClaimedAccount: true,
        );
      }
    }
    _userProfile =
        _userProfile.copyWith(linkedGenealogyMemberId: targetMemberId);
    if (!isAnyCloudBound) {
      _authAccount = _authAccount.copyWith(claimedPersonId: targetMemberId);
    }
    _suppressGenealogyListener = true;
    genealogy.setEgoMember(targetMemberId);
    _suppressGenealogyListener = false;
    final target = _persons[targetMemberId];
    if (target != null) {
      _persons[targetMemberId] = target.copyWith(
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
    }
    _commit();
  }

  void updateSpaceSettings(SpaceSettings updated) {
    _spaceSettings[updated.space] = updated;
    _syncActiveSpaceInstance();
    _commit();
  }

  bool _addClanMemberRecordToGenealogy(
    SpaceMember member, {
    bool quiet = false,
    bool forceSelf = false,
    String? overrideBranch,
  }) {
    final pid = member.effectivePersonId;
    if (pid.isEmpty || genealogy.findMember(pid) != null) return false;
    final person = _persons[pid];
    final name = [
      member.name.trim(),
      if (person != null) person.fullName.trim(),
      if (forceSelf) _userProfile.fullName.trim(),
      if (forceSelf) _authAccount.displayName.trim(),
    ].firstWhere((s) => s.isNotEmpty, orElse: () => '');
    if (name.isEmpty) return false;

    final isSelf = forceSelf ||
        (myPersonId.isNotEmpty && pid == myPersonId) ||
        (myClanPersonId.isNotEmpty && pid == myClanPersonId);
    final clanCfg = spaceSettings(AppSpace.clan);
    final isMaternalClan = clanCfg.clanSide.trim().toLowerCase() == 'ngoai';
    final side = isSelf ? 'SELF' : (isMaternalClan ? 'MATERNAL' : 'PATERNAL');

    final noteBranch = RegExp(r'Chi\s*\d+', caseSensitive: false)
            .firstMatch(member.note)
            ?.group(0)
            ?.trim() ??
        '';
    final branch = [
      overrideBranch?.trim() ?? '',
      member.branchKey.trim(),
      noteBranch,
      myClanBranch.trim(),
      clanCfg.clanBranch.trim(),
      'Chi chính', // l10n-ignore: saved value
    ].firstWhere((s) => s.isNotEmpty);

    final egoGen = genealogy.egoMember?.generation;
    final generation = (egoGen != null && egoGen > 1) ? egoGen : 2;
    final relation = member.relation.trim().isNotEmpty
        ? member.relation.trim()
        : (isSelf ? 'Bản thân' : 'Thành viên'); // l10n-ignore: saved value

    final knownGender =
        isSelf ? (_userProfile.gender ?? person?.gender) : person?.gender;
    final gender = switch (knownGender) {
      PersonGender.male => 'male',
      PersonGender.female => 'female',
      _ => ClanMember.guessGender(name, relation),
    };

    final canShareBirth = !isSelf || _userProfile.shareBirthYearWithClan;
    final birthDate = canShareBirth
        ? [
            member.birthDate?.trim() ?? '',
            person?.birthDate?.trim() ?? '',
            if (isSelf) _userProfile.birthDate.trim(),
          ].firstWhere((s) => s.isNotEmpty, orElse: () => '')
        : '';
    final resolvedBirthDate = birthDate.isEmpty ? null : birthDate;
    final birthYear = canShareBirth
        ? (person?.birthYear ??
            (resolvedBirthDate != null ? birthYearOf(resolvedBirthDate) : null))
        : null;

    final canSharePhone = !isSelf || _userProfile.sharePhoneWithClan;
    final phone = canSharePhone
        ? [
            member.phone.trim(),
            person?.phone.trim() ?? '',
            if (isSelf) _userProfile.phone.trim(),
          ].firstWhere((s) => s.isNotEmpty, orElse: () => '')
        : '';

    final province = [
      member.province.trim(),
      person?.province.trim() ?? '',
      if (isSelf) _userProfile.province.trim(),
    ].firstWhere((s) => s.isNotEmpty, orElse: () => '');

    final rawAvatar =
        member.avatarPath ?? (isSelf ? _userProfile.avatarPath : null);
    final portraitPath = (rawAvatar != null &&
            rawAvatar.trim().isNotEmpty &&
            !FamilyHubState._isFamilyStorageRef(rawAvatar))
        ? rawAvatar.trim()
        : null;

    final clanMember = ClanMember(
      id: pid,
      name: name,
      relation: relation,
      branch: branch,
      generation: generation,
      birthYear: birthYear,
      birthDate: resolvedBirthDate,
      isAlive: person?.isAlive ?? true,
      phone: phone,
      province: province,
      side: side,
      gender: gender,
      portraitPath: portraitPath,
      shareContactWithClan: isSelf ? _userProfile.sharePhoneWithClan : false,
    );

    _suppressGenealogyListener = true;
    try {
      if (quiet) {
        genealogy.addMembersQuiet([clanMember]);
      } else {
        genealogy.addMember(clanMember);
      }
      if (isSelf &&
          (genealogy.egoMemberId.isEmpty ||
              genealogy.findMember(genealogy.egoMemberId) == null)) {
        genealogy.setEgoMember(pid);
      }
    } finally {
      _suppressGenealogyListener = false;
    }
    if (isSelf && _userProfile.linkedGenealogyMemberId.isEmpty) {
      _userProfile = _userProfile.copyWith(linkedGenealogyMemberId: pid);
    }
    return true;
  }

  List<SpaceMember> get clanMembersMissingFromGenealogy {
    final seen = <String>{};
    final out = <SpaceMember>[];
    for (final m in spaceSettings(AppSpace.clan).members) {
      final pid = m.effectivePersonId;
      if (pid.isEmpty || !seen.add(pid)) continue;
      if (genealogy.findMember(pid) != null) continue;
      final person = _persons[pid];
      final resolvedName = m.name.trim().isNotEmpty
          ? m.name.trim()
          : (person?.fullName.trim() ?? '');
      if (resolvedName.isEmpty) continue;
      out.add(m);
    }
    return out;
  }

  bool get isSelfMissingFromGenealogy {
    final selfPid = myClanPersonId.isNotEmpty ? myClanPersonId : myPersonId;
    final selfName = _userProfile.fullName.trim().isNotEmpty
        ? _userProfile.fullName.trim()
        : _authAccount.displayName.trim();
    return hasClan &&
        selfPid.isNotEmpty &&
        selfName.isNotEmpty &&
        genealogy.findMember(selfPid) == null;
  }

  int get missingClanTreeMembersCount {
    final pids = {
      for (final m in clanMembersMissingFromGenealogy) m.effectivePersonId,
    };
    if (isSelfMissingFromGenealogy) {
      final selfPid = myClanPersonId.isNotEmpty ? myClanPersonId : myPersonId;
      pids.add(selfPid);
    }
    return pids.length;
  }

  int syncMissingClanMembersToGenealogy() {
    if (!canEditGenealogy) return 0;
    var added = 0;
    for (final m in clanMembersMissingFromGenealogy) {
      if (_addClanMemberRecordToGenealogy(m)) {
        added++;
      }
    }
    if (isSelfMissingFromGenealogy) {
      final selfPid = myClanPersonId.isNotEmpty ? myClanPersonId : myPersonId;
      final selfName = _userProfile.fullName.trim().isNotEmpty
          ? _userProfile.fullName.trim()
          : _authAccount.displayName.trim();
      final level = currentAccessLevel(AppSpace.clan);
      final selfMember = SpaceMember(
        id: selfPid,
        personId: selfPid,
        name: selfName,
        relation: 'Bản thân', // l10n-ignore: saved value
        role: level.labelFor(AppSpace.clan),
        accessLevel: level,
        phone: _userProfile.sharePhoneWithClan ? _userProfile.phone : '',
        province: _userProfile.province,
        birthDate: !_userProfile.shareBirthYearWithClan ||
                _userProfile.birthDate.trim().isEmpty
            ? null
            : _userProfile.birthDate.trim(),
        avatarPath: _userProfile.avatarPath,
      );
      if (_addClanMemberRecordToGenealogy(selfMember, forceSelf: true)) {
        added++;
      }
    }
    if (added > 0) {
      _rebuildPersonRegistry(preserveExisting: true);
      _commit();
    }
    return added;
  }

  void _addSpaceMemberInternal(AppSpace space, SpaceMember member) {
    final pid = member.effectivePersonId;
    final linkedMember =
        member.personId == null ? member.copyWith(personId: pid) : member;
    final current = spaceSettings(space);
    final next = List<SpaceMember>.from(current.members)..add(linkedMember);
    _spaceSettings[space] = current.copyWith(members: next);
    _syncActiveSpaceInstance();
    if (!_persons.containsKey(pid)) {
      _persons[pid] = PersonRecord(
        id: pid,
        fullName: linkedMember.name,
        gender: _inferGender(linkedMember.name, linkedMember.relation),
        birthDate: linkedMember.birthDate,
        phone: linkedMember.phone,
        province: linkedMember.province,
        avatarPath: linkedMember.avatarPath,
        isAlive: true,
        lifecycleStatus: PersonLifecycleStatus.managed,
      );
    }
    if (space == AppSpace.clan && canEditGenealogy) {
      _addClanMemberRecordToGenealogy(linkedMember);
    }
    _commit();
  }

  bool addSpaceMember(AppSpace space, SpaceMember member) {
    if (member.name.trim().isEmpty) return false;
    if (!canManageMembers(space)) return false;
    if ((member.accessLevel == SpaceAccessLevel.admin ||
            member.accessLevel == SpaceAccessLevel.manager) &&
        !canAssignRoles(space)) {
      return false;
    }
    _addSpaceMemberInternal(space, member);
    return true;
  }

  bool _hasAnotherAdmin(AppSpace space, String memberId) {
    final members = spaceSettings(space).members;
    final target = members.where((m) => m.id == memberId).toList();
    if (target.isEmpty) return true;
    if (target.first.accessLevel != SpaceAccessLevel.admin) return true;
    final adminCount =
        members.where((m) => m.accessLevel == SpaceAccessLevel.admin).length;
    return adminCount > 1;
  }

  /// Ensures at least 1 admin always remains in Family / Clan space, enforces
  /// member management / role-assignment permissions, and hides manual deletion
  /// for cloud-synced members (`cm_*`).
  bool canRemoveSpaceMember(AppSpace space, String memberId) {
    if (!canManageMembers(space)) return false;
    if (memberId.startsWith('cm_')) return false;
    final target = spaceSettings(space)
        .members
        .where((m) => m.id == memberId)
        .firstOrNull;
    if (target == null) return false;
    if ((target.accessLevel == SpaceAccessLevel.admin ||
            target.accessLevel == SpaceAccessLevel.manager) &&
        !canAssignRoles(space)) {
      return false;
    }
    return _hasAnotherAdmin(space, memberId);
  }

  bool canChangeMemberAccessLevel(
    AppSpace space,
    String memberId,
    SpaceAccessLevel nextLevel,
  ) {
    if (nextLevel == SpaceAccessLevel.admin) return true;
    return _hasAnotherAdmin(space, memberId);
  }

  bool updateSpaceMember(AppSpace space, SpaceMember updated) {
    if (updated.name.trim().isEmpty) return false;
    if (!canChangeMemberAccessLevel(space, updated.id, updated.accessLevel)) {
      return false;
    }
    final before = spaceSettings(space)
        .members
        .where((m) => m.id == updated.id)
        .firstOrNull;
    if (before == null) return false;
    final rolesChanged = before.accessLevel != updated.accessLevel ||
        before.duties.toSet().difference(updated.duties.toSet()).isNotEmpty ||
        updated.duties.toSet().difference(before.duties.toSet()).isNotEmpty;
    if (rolesChanged && !canAssignRoles(space)) return false;
    final actorPid = actorPersonIdFor(space);
    final isSelf = (actorPid.isNotEmpty && before.effectivePersonId == actorPid) ||
        (space == AppSpace.family &&
            myPersonId.isNotEmpty &&
            before.effectivePersonId == myPersonId) ||
        (space == AppSpace.clan &&
            isClanCloudBound &&
            myClanPersonId.isNotEmpty &&
            before.effectivePersonId == myClanPersonId);
    final canEditSelf = isSelf &&
        !isSeniorAccount &&
        !rolesChanged &&
        before.personId == updated.personId &&
        !(space == AppSpace.clan &&
            currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.viewer);
    if (!canManageMembers(space) && !canEditSelf) return false;
    if (space == AppSpace.clan &&
        isClanCloudBound &&
        updated.id.startsWith('cm_') &&
        (rolesChanged || before.personId != updated.personId)) {
      return false;
    }
    final avatarChanged = before.avatarPath != updated.avatarPath;
    if (avatarChanged &&
        isSeniorAccount &&
        updated.effectivePersonId == myPersonId) {
      return false;
    }
    final current = spaceSettings(space);
    final next =
        current.members.map((m) => m.id == updated.id ? updated : m).toList();
    _spaceSettings[space] = current.copyWith(members: next);
    if (space == AppSpace.clan) {
      syncPersonFields(
        personId: updated.effectivePersonId,
        fullName: updated.name,
        phone: updated.phone,
        province: updated.province,
        birthDate: updated.birthDate,
        clearBirthDate: updated.birthDate == null,
        allowEmptyProvince: true,
        syncGenealogy: false,
      );
      if (avatarChanged) {
        _setClanAvatarLocal(
          updated.effectivePersonId,
          updated.avatarPath,
          updatePersonIfNoFamily: !isCloudBound,
        );
      }
    } else {
      syncPersonFields(
        personId: updated.effectivePersonId,
        fullName: updated.name,
        phone: updated.phone,
        province: updated.province,
        birthDate: updated.birthDate,
        clearBirthDate: updated.birthDate == null,
        allowEmptyProvince: true,
        avatarPath: avatarChanged ? updated.avatarPath : null,
        clearAvatar: avatarChanged && updated.avatarPath == null,
        syncGenealogy: !isClanCloudBound,
      );
    }
    final targetPid = updated.effectivePersonId;
    if (targetPid == myPersonId ||
        (isClanCloudBound && targetPid == myClanPersonId)) {
      final updateProfileAvatar =
          avatarChanged && (space == AppSpace.family || !isCloudBound);
      _userProfile = _userProfile.copyWith(
        fullName: updated.name,
        phone: updated.phone,
        province: updated.province,
        birthDate: updated.birthDate ?? '',
        avatarPath: updateProfileAvatar ? updated.avatarPath : null,
        clearAvatar: updateProfileAvatar && updated.avatarPath == null,
      );
      _authAccount = _authAccount.copyWith(
        displayName: updated.name,
        phone: updated.phone,
      );
      if (targetPid == myClanPersonId &&
          myPersonId.isNotEmpty &&
          myPersonId != targetPid) {
        syncPersonFields(personId: myPersonId, fullName: updated.name);
      }
      if (updateProfileAvatar &&
          isClanCloudBound &&
          myClanPersonId.isNotEmpty &&
          !clanRole.isViewer) {
        if (updated.avatarPath == null) {
          _setClanAvatarLocal(
            myClanPersonId,
            null,
            updatePersonIfNoFamily: !isCloudBound,
          );
        } else if (!FamilyHubState._isClanStorageRef(updated.avatarPath)) {
          final cid = cloudClanId;
          final media = mediaService;
          if (cid != null && cid.isNotEmpty && media != null) {
            unawaited(_copyProfileAvatarToClan(
              sourceRef: updated.avatarPath!,
              clanId: cid,
              clanPersonId: myClanPersonId,
              media: media,
            ));
          }
        }
      }
    }
    _commit();
    return true;
  }

  bool removeSpaceMember(AppSpace space, String memberId) {
    if (!canRemoveSpaceMember(space, memberId)) return false;
    final current = spaceSettings(space);
    final next = current.members.where((m) => m.id != memberId).toList();
    _spaceSettings[space] = current.copyWith(members: next);
    _syncActiveSpaceInstance();
    if (_actingMemberId == memberId) _actingMemberId = null;
    _commit();
    return true;
  }
}
