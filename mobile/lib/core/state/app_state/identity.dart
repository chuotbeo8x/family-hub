part of '../app_state.dart';

/// Danh tính chung, sổ người và nhiều không gian.
extension FamilyHubIdentity on FamilyHubState {
  AuthAccount get authAccount => _authAccount;
  bool get needsOnboarding => !_authAccount.onboardingCompleted;
  bool get isExploreMode => _authAccount.isExploreMode;
  List<PersonRecord> get allPersons => List.unmodifiable(_persons.values);
  List<SpaceInvite> get spaceInvites => List.unmodifiable(_spaceInvites);
  List<ProfileClaimRequest> get claimRequests =>
      List.unmodifiable(_claimRequests);
  List<ProfileClaimRequest> get pendingClaimRequests => _claimRequests
      .where((c) => c.status == ClaimRequestStatus.pending)
      .toList();

  PersonRecord? personForId(String? id) =>
      (id == null || id.isEmpty) ? null : _persons[id];

  void _initDefaultSpaceInstances() {
    if (_spaceInstances.isNotEmpty) return;
    _spaceInstances.addAll([
      SpaceInstance(
        id: 'personal_default',
        type: AppSpace.personal,
        settings: _spaceSettings[AppSpace.personal]!,
      ),
      SpaceInstance(
        id: 'family_default',
        type: AppSpace.family,
        settings: _spaceSettings[AppSpace.family]!,
      ),
      // A clan is opt-in (DEC-001): only when the user joined or made one.
      if (_clanEnabled)
        SpaceInstance(
          id: 'clan_default',
          type: AppSpace.clan,
          settings: _spaceSettings[AppSpace.clan]!,
        ),
    ]);
  }

  /// Traditional clan title of a person ('Trưởng họ'…) or '' (DEC-002).
  String traditionalTitleOf(String personId) =>
      genealogy.findMember(personId)?.traditionalTitle ?? '';

  void setTraditionalTitle(String personId, String title) {
    if (!canAssignRoles(AppSpace.clan)) return;
    final m = genealogy.findMember(personId);
    if (m == null) return;
    // Only one Trưởng họ at a time.
    if (title == kClanHeadTitle) {
      for (final other in genealogy.members) {
        if (other.id != personId && other.traditionalTitle == kClanHeadTitle) {
          genealogy.updateMember(other.copyWith(traditionalTitle: ''));
        }
      }
    }
    genealogy.updateMember(m.copyWith(traditionalTitle: title));
  }

  /// The clan head by title; falls back to the name typed in clan settings.
  String get clanHeadDisplayName {
    for (final m in genealogy.members) {
      if (m.traditionalTitle == kClanHeadTitle) return m.name;
    }
    return spaceSettings(AppSpace.clan).clanHeadName;
  }

  /// Whether the user belongs to at least one clan (DEC-001).
  bool get hasClan => spacesOfType(AppSpace.clan).isNotEmpty;

  /// Starts a new clan; the creator is its digital admin, never
  /// automatically "Trưởng họ" (DEC-002).
  SpaceInstance createClan({
    required String name,
    String templePlace = '',
    String side = '',
  }) {
    _clanEnabled = true;
    final inst = createAdditionalSpace(
      type: AppSpace.clan,
      name: name,
      subtitle: templePlace,
    );
    if (side.isNotEmpty) {
      updateSpaceSettings(
          spaceSettings(AppSpace.clan).copyWith(clanSide: side));
    }
    return inst;
  }

  void _syncActiveSpaceInstance() {
    _initDefaultSpaceInstances();
    for (final sp in AppSpace.values) {
      final activeId = _activeSpaceInstanceIds[sp];
      final idx = _spaceInstances.indexWhere((s) => s.id == activeId);
      if (idx != -1) {
        _spaceInstances[idx] =
            _spaceInstances[idx].copyWith(settings: _spaceSettings[sp]!);
      }
    }
  }

  List<SpaceInstance> spacesOfType(AppSpace type) {
    _initDefaultSpaceInstances();
    return _spaceInstances.where((s) => s.type == type).toList();
  }

  String activeSpaceInstanceId([AppSpace? space]) =>
      _activeSpaceInstanceIds[space ?? activeSpace] ??
      '${(space ?? activeSpace).name}_default';

  SpaceInstance createAdditionalSpace({
    required AppSpace type,
    required String name,
    String subtitle = '',
    int? accentColorValue,
    String clanBranch = '',
  }) {
    _initDefaultSpaceInstances();
    if (type == AppSpace.clan) _clanEnabled = true;
    final defaults = SpaceSettings.createDefaults()[type]!;
    final selfPersonId = myPersonId;
    final selfName = _userProfile.fullName.trim().isNotEmpty
        ? _userProfile.fullName.trim()
        : _authAccount.displayName.trim();
    final allowPhone = type != AppSpace.clan || _userProfile.sharePhoneWithClan;
    final allowBirth =
        type != AppSpace.clan || _userProfile.shareBirthYearWithClan;
    final selfMember = SpaceMember(
      id: _newUniqueId('mem_self', defaults.members.map((m) => m.id)),
      personId: selfPersonId,
      name: selfName,
      relation: 'Bản thân',
      note: type == AppSpace.clan ? clanBranch : 'Quản trị',
      role: type == AppSpace.clan ? 'Người khởi tạo' : 'Quản trị',
      accessLevel: SpaceAccessLevel.admin,
      phone: allowPhone ? _userProfile.phone : '',
      birthDate: allowBirth && _userProfile.birthDate.trim().isNotEmpty
          ? _userProfile.birthDate
          : null,
    );
    final newSettings = defaults.copyWith(
      name: name.trim(),
      subtitle:
          subtitle.trim().isNotEmpty ? subtitle.trim() : defaults.subtitle,
      accentColorValue: accentColorValue ?? type.defaultColor.toARGB32(),
      clanBranch: clanBranch.trim(),
      // The clan head is a traditional title, set later by the clan.
      clanHeadName: type == AppSpace.clan ? '' : defaults.clanHeadName,
      members: type == AppSpace.personal ? const [] : [selfMember],
    );
    final instance = SpaceInstance(
      id: '${type.name}_${hubNow().millisecondsSinceEpoch}',
      type: type,
      settings: newSettings,
    );
    _spaceInstances.add(instance);
    _activeSpaceInstanceIds[type] = instance.id;
    _spaceSettings[type] = instance.settings;
    _activeSpace = type;
    if (type == AppSpace.clan) {
      _addClanMemberRecordToGenealogy(
        selfMember,
        quiet: true,
        forceSelf: true,
        overrideBranch: clanBranch,
      );
    }
    _rebuildPersonRegistry(preserveExisting: true);
    _commit();
    return instance;
  }

  void selectSpaceInstance(String instanceId) {
    _initDefaultSpaceInstances();
    final found = _spaceInstances.where((s) => s.id == instanceId).toList();
    if (found.isEmpty) return;
    final target = found.first;
    final switchingInstance = _activeSpaceInstanceIds[target.type] != target.id;
    _syncActiveSpaceInstance();
    if (switchingInstance) {
      _actingMemberId = null;
    }
    _activeSpaceInstanceIds[target.type] = target.id;
    _spaceSettings[target.type] = target.settings;
    _activeSpace = target.type;
    _commit();
  }

  /// Đồng bộ danh sách các nhà trên máy chủ (`familyIds`) vào bộ chọn Không gian.
  void syncCloudFamilyInstances(
    List<({String familyId, String familyName})> families, {
    required String activeFamilyId,
  }) {
    _initDefaultSpaceInstances();
    if (families.isEmpty) return;
    final activeSettings = _spaceSettings[AppSpace.family] ??
        SpaceSettings.createDefaults()[AppSpace.family]!;
    final defaults = SpaceSettings.createDefaults()[AppSpace.family]!;
    _spaceInstances.removeWhere((s) => s.type == AppSpace.family);
    for (final f in families) {
      final isActive = f.familyId == activeFamilyId;
      final settings = isActive
          ? (activeSettings.name.trim().isEmpty
              ? activeSettings.copyWith(name: f.familyName)
              : activeSettings)
          : defaults.copyWith(
              name: f.familyName.trim().isNotEmpty
                  ? f.familyName.trim()
                  : appL10n.commonFamily,
              members: const [],
            );
      _spaceInstances.add(SpaceInstance(
        id: f.familyId,
        type: AppSpace.family,
        settings: settings,
      ));
    }
    _activeSpaceInstanceIds[AppSpace.family] = activeFamilyId;
    _commit();
  }

  /// Khởi tạo cài đặt sạch cho một nhà mới tạo trên máy chủ (sau `clearFamilyData`).
  void prepareFreshFamilySpace({
    required String name,
    String subtitle = '',
    int? accentColorValue,
  }) {
    _initDefaultSpaceInstances();
    final defaults = SpaceSettings.createDefaults()[AppSpace.family]!;
    final selfMember = SpaceMember(
      id: _newUniqueId('mem_self', defaults.members.map((m) => m.id)),
      personId: myPersonId,
      name: _userProfile.fullName,
      relation: 'Bản thân',
      note: 'Quản trị',
      role: 'Quản trị',
      accessLevel: SpaceAccessLevel.admin,
      phone: _userProfile.phone,
      birthDate: _userProfile.birthDate,
    );
    _spaceSettings[AppSpace.family] = defaults.copyWith(
      name: name.trim(),
      subtitle:
          subtitle.trim().isNotEmpty ? subtitle.trim() : defaults.subtitle,
      accentColorValue:
          accentColorValue ?? AppSpace.family.defaultColor.toARGB32(),
      members: [selfMember],
    );
    _activeSpace = AppSpace.family;
    _rebuildPersonRegistry(preserveExisting: true);
    _commit();
  }

  PersonGender _inferGender(String name, String relation) {
    final text = '$name $relation'.toLowerCase();
    if (text.contains('thị ') ||
        text.contains('bà ') ||
        text.contains('vợ') ||
        text.contains('mẹ') ||
        text.contains('con gái') ||
        text.contains('chị') ||
        text.contains('cô ') ||
        text.contains('dì')) {
      return PersonGender.female;
    }
    if (text.contains('ông ') ||
        text.contains('chồng') ||
        text.contains('bố') ||
        text.contains('con trai') ||
        text.contains('chủ hộ') ||
        text.contains('trưởng họ') ||
        text.contains('bác cả') ||
        text.contains('chú') ||
        text.contains('văn ') ||
        text.contains('khắc ') ||
        text.contains('bá ') ||
        text.contains('hùng') ||
        text.contains('tuấn') ||
        text.contains('cường') ||
        text.contains('tùng')) {
      return PersonGender.male;
    }
    return PersonGender.other;
  }

  void _rebuildPersonRegistry({bool preserveExisting = false}) {
    final selfId = myPersonId;

    // 1. Seed from Genealogy members
    for (final gm in genealogy.members) {
      final existing = _persons[gm.id];
      if (preserveExisting && existing != null) continue;
      final isSelf = selfId.isNotEmpty && gm.id == selfId;
      final status = !gm.isAlive
          ? PersonLifecycleStatus.deceased
          : (isSelf
              ? PersonLifecycleStatus.claimed
              : (existing?.lifecycleStatus ?? PersonLifecycleStatus.managed));
      _persons[gm.id] = PersonRecord(
        id: gm.id,
        fullName: gm.name,
        nickname: existing != null
            ? existing.nickname
            : (isSelf ? _userProfile.nickname : ''),
        gender: gm.gender == 'male'
            ? PersonGender.male
            : (gm.gender == 'female'
                ? PersonGender.female
                : (existing?.gender ?? _inferGender(gm.name, gm.relation))),
        birthDate: gm.birthDate ?? existing?.birthDate,
        birthYear: gm.birthYear ?? existing?.birthYear,
        phone: gm.phone.isNotEmpty ? gm.phone : (existing?.phone ?? ''),
        province: (existing != null && existing.province.isNotEmpty)
            ? existing.province
            : (VietnamLocationCatalog.resolveCurrentProvinceName(gm.province) ??
                ''),
        bloodType: existing != null
            ? existing.bloodType
            : (isSelf ? _userProfile.bloodType : ''),
        isAlive: gm.isAlive,
        lifecycleStatus: status,
        claimedByAccountId: isSelf
            ? _authAccount.id
            : (gm.isAlive ? existing?.claimedByAccountId : null),
        avatarPath: existing != null
            ? existing.avatarPath
            : (isSelf ? _userProfile.avatarPath : null),
      );
    }

    // 2. Seed / merge from all SpaceInstance members
    _initDefaultSpaceInstances();
    for (final inst in _spaceInstances) {
      for (final m in inst.settings.members) {
        final pid = m.effectivePersonId;
        final existing = _persons[pid];
        if (preserveExisting && existing != null) continue;
        final isSelf = selfId.isNotEmpty && pid == selfId;
        _persons[pid] = PersonRecord(
          id: pid,
          fullName: existing?.fullName.isNotEmpty == true
              ? existing!.fullName
              : m.name,
          nickname: existing != null
              ? existing.nickname
              : (isSelf ? _userProfile.nickname : ''),
          gender: existing?.gender ?? _inferGender(m.name, m.relation),
          birthDate: existing?.birthDate ?? m.birthDate,
          birthYear: existing?.birthYear,
          phone: existing?.phone.isNotEmpty == true ? existing!.phone : m.phone,
          province: existing?.province.isNotEmpty == true
              ? existing!.province
              : m.province,
          bloodType: existing != null
              ? existing.bloodType
              : (isSelf ? _userProfile.bloodType : ''),
          isAlive: existing?.isAlive ?? true,
          lifecycleStatus: isSelf
              ? PersonLifecycleStatus.claimed
              : (existing?.lifecycleStatus ?? PersonLifecycleStatus.managed),
          claimedByAccountId:
              isSelf ? _authAccount.id : existing?.claimedByAccountId,
          avatarPath: existing != null
              ? existing.avatarPath
              : (m.avatarPath ?? (isSelf ? _userProfile.avatarPath : null)),
        );
      }
    }

    // 3. Seed self profile only if missing and name is filled (never overwrite existing)
    if (selfId.isNotEmpty &&
        !_persons.containsKey(selfId) &&
        _userProfile.fullName.trim().isNotEmpty) {
      _persons[selfId] = PersonRecord(
        id: selfId,
        fullName: _userProfile.fullName.trim(),
        nickname: _userProfile.nickname,
        gender: _userProfile.gender ?? PersonGender.other,
        birthDate:
            _userProfile.birthDate.isEmpty ? null : _userProfile.birthDate,
        birthYear: birthYearOf(_userProfile.birthDate),
        phone: _userProfile.phone,
        province: _userProfile.province,
        bloodType: _userProfile.bloodType,
        isAlive: true,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
        avatarPath: _userProfile.avatarPath,
      );
    }
  }

  bool _isSelfClanPerson(String personId) =>
      personId.isNotEmpty &&
      (personId == myPersonId ||
          personId == myClanPersonId ||
          personId == _userProfile.linkedGenealogyMemberId);

  /// Synchronizes core identity fields of a Person across ALL spaces and Genealogy.
  void syncPersonFields({
    required String personId,
    String? fullName,
    String? nickname,
    String? phone,
    String? province,
    String? birthDate,
    bool clearBirthDate = false,
    bool allowEmptyProvince = false,
    PersonGender? gender,
    PersonLifecycleStatus? lifecycleStatus,
    String? claimedByAccountId,
    bool clearClaimedAccount = false,
    String? avatarPath,
    bool clearAvatar = false,
    bool syncGenealogy = true,
    bool? shareContactWithClan,
  }) {
    _syncActiveSpaceInstance();
    final prev = _persons[personId];
    int? parsedBirthYear;
    if (!clearBirthDate && birthDate != null && birthDate.trim().isNotEmpty) {
      parsedBirthYear = birthYearOf(birthDate);
    }
    final next =
        (prev ?? PersonRecord(id: personId, fullName: fullName ?? '')).copyWith(
      fullName: fullName,
      nickname: nickname,
      phone: phone,
      province: province,
      birthDate: birthDate,
      clearBirthDate: clearBirthDate,
      birthYear: parsedBirthYear,
      clearBirthYear: clearBirthDate,
      gender: gender,
      lifecycleStatus: lifecycleStatus,
      claimedByAccountId: claimedByAccountId,
      clearClaimedAccount: clearClaimedAccount,
      avatarPath: avatarPath,
      clearAvatar: clearAvatar,
    );
    _persons[personId] = next;
    final isSelfClan = _isSelfClanPerson(personId);
    final allowClanPhone = !isSelfClan || _userProfile.sharePhoneWithClan;
    final allowClanBirth = !isSelfClan || _userProfile.shareBirthYearWithClan;

    // Reflect across all SpaceInstances
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      var changed = false;
      final updatedMembers = inst.settings.members.map((m) {
        if (m.effectivePersonId != personId) return m;
        changed = true;
        final isClan = inst.type == AppSpace.clan;
        final spacePhone = isClan && isSelfClan
            ? (allowClanPhone ? next.phone : '')
            : next.phone;
        final spaceClearBirth =
            clearBirthDate || (isClan && isSelfClan && !allowClanBirth);
        final spaceBirthDate =
            spaceClearBirth ? null : (next.birthDate ?? m.birthDate);
        final bool allowAvatarInSpace;
        if (clearAvatar) {
          if (isClan) {
            allowAvatarInSpace =
                syncGenealogy && !FamilyHubState._isClanStorageRef(m.avatarPath);
          } else {
            allowAvatarInSpace = true;
          }
        } else {
          allowAvatarInSpace = avatarPath != null &&
              (inst.type == AppSpace.family
                  ? (!FamilyHubState._isClanStorageRef(avatarPath) || !isCloudBound)
                  : (syncGenealogy &&
                      (!FamilyHubState._isFamilyStorageRef(avatarPath) || !isClanCloudBound)));
        }
        return m.copyWith(
          personId: personId,
          name: next.fullName,
          phone: spacePhone,
          province: allowEmptyProvince
              ? next.province
              : (next.province.isNotEmpty ? next.province : m.province),
          birthDate: spaceBirthDate,
          clearBirthDate: spaceClearBirth,
          avatarPath: allowAvatarInSpace ? avatarPath : null,
          clearAvatar: allowAvatarInSpace && clearAvatar,
        );
      }).toList();
      if (changed) {
        final nextSettings = inst.settings.copyWith(members: updatedMembers);
        _spaceInstances[i] = inst.copyWith(settings: nextSettings);
        if (_activeSpaceInstanceIds[inst.type] == inst.id) {
          _spaceSettings[inst.type] = nextSettings;
        }
      }
    }

    // Reflect into Genealogy node if present
    final gm = genealogy.findMember(personId);
    if (gm != null) {
      final nextGender = next.gender == PersonGender.male
          ? 'male'
          : (next.gender == PersonGender.female ? 'female' : gm.gender);
      final allowPortrait = syncGenealogy &&
          (clearAvatar ||
              (avatarPath != null &&
                  (!FamilyHubState._isFamilyStorageRef(avatarPath) || !isClanCloudBound)));
      final keepExistingGmProvince = FamilyHubState._shouldPreserveGenealogyProvince(
        gmProvince: gm.province,
        prevProvince: prev?.province,
        nextProvince: next.province,
      );
      final nextGmProvince = keepExistingGmProvince
          ? gm.province
          : (allowEmptyProvince
              ? next.province
              : (next.province.isNotEmpty ? next.province : gm.province));
      final nextGmPhone = isSelfClan
          ? (allowClanPhone ? next.phone : '')
          : next.phone;
      final canMutateGmBirth =
          !isClanCloudBound || canEditTreePerson(gm.id);
      final gmClearBirth = clearBirthDate ||
          (isSelfClan && !allowClanBirth && canMutateGmBirth);
      final nextGmBirthDate =
          gmClearBirth ? null : (allowClanBirth ? (next.birthDate ?? gm.birthDate) : gm.birthDate);
      final nextGmBirthYear = gmClearBirth
          ? null
          : (allowClanBirth ? (parsedBirthYear ?? next.birthYear ?? gm.birthYear) : gm.birthYear);
      final nextGmShareContact = isSelfClan
          ? (!allowClanPhone
              ? false
              : (shareContactWithClan ?? gm.shareContactWithClan))
          : gm.shareContactWithClan;
      _suppressGenealogyListener = true;
      genealogy.updateMember(gm.copyWith(
        name: next.fullName,
        gender: nextGender,
        phone: nextGmPhone,
        shareContactWithClan: nextGmShareContact,
        province: nextGmProvince,
        birthDate: nextGmBirthDate,
        clearBirthDate: gmClearBirth,
        birthYear: nextGmBirthYear,
        clearBirthYear: gmClearBirth,
        portraitPath: allowPortrait ? avatarPath : null,
        clearPortrait: allowPortrait && clearAvatar,
      ));
      _suppressGenealogyListener = false;
    }
  }

  /// Finds potential duplicate PersonRecords by normalized phone OR accent-insensitive name + birthYear.
  List<PersonRecord> findPotentialDuplicatePersons({
    required String name,
    String phone = '',
    int? birthYear,
    String? excludePersonId,
  }) {
    final normPhone = normalizePhoneNumber(phone);
    final normName = normalizeVietnamese(name);
    if (normPhone.isEmpty && normName.isEmpty) return const [];
    return _persons.values.where((p) {
      if (excludePersonId != null && p.id == excludePersonId) return false;
      if (normPhone.isNotEmpty &&
          p.normalizedPhone.isNotEmpty &&
          normPhone == p.normalizedPhone) {
        return true;
      }
      if (normName.isEmpty) return false;
      final sameName = normalizeVietnamese(p.fullName) == normName;
      if (!sameName) return false;
      return birthYear == null ||
          p.birthYear == null ||
          p.birthYear == birthYear;
    }).toList();
  }

  /// Computes relative Vietnamese kinship from current user/acting member to [targetPersonId].
  String relativeRelationFor(
    String? targetPersonId, {
    String fallback = 'Thành viên',
  }) {
    final actingMem = actingMemberForSpace();
    final egoId = actingMem?.effectivePersonId ??
        (activeSpace == AppSpace.clan && myClanPersonId.isNotEmpty
            ? myClanPersonId
            : myPersonId);
    return RelativeKinshipResolver.resolve(
      egoId: egoId,
      targetId: targetPersonId,
      persons: _persons,
      fallbackRelation: fallback,
      graph: kinshipGraph(),
    );
  }

  /// Who is whose parent / child / spouse in the tree, kept until the tree
  /// changes, so a list of 500 people does not rebuild it for every row.
  KinshipGraph kinshipGraph() {
    final rev = genealogy.revision;
    if (_kinshipGraph == null || _kinshipGraphRevision != rev) {
      _kinshipGraph = KinshipGraph.build(
        members: genealogy.members,
        edges: genealogy.edges,
      );
      _kinshipGraphRevision = rev;
    }
    return _kinshipGraph!;
  }
}
