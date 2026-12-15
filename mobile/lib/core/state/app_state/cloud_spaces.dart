part of '../app_state.dart';

/// Nhà và họ trên máy chủ: tạo, vào, rời, đồng bộ thành viên.
extension FamilyHubCloudSpaces on FamilyHubState {
  // ==================== NHÀ & HỌ TRÊN SERVER ====================

  /// Đã vào một nhà trên server (CloudFamilyService).
  bool get isCloudBound => _authAccount.cloudFamilyId != null;
  String? get cloudFamilyId => _authAccount.cloudFamilyId;

  /// Đã vào một họ trên server (CloudClanService).
  bool get isClanCloudBound =>
      _authAccount.cloudClanId != null && _authAccount.cloudClanId!.isNotEmpty;
  String? get cloudClanId => _authAccount.cloudClanId;

  /// Đã gắn với ít nhất một không gian trên server (nhà hoặc họ).
  bool get isAnyCloudBound => isCloudBound || isClanCloudBound;

  /// Nguồn chuẩn duy nhất cho mã người của chủ tài khoản trên máy.
  String get myPersonId {
    final cloud = _authAccount.cloudPersonId;
    if (cloud != null && cloud.isNotEmpty) return cloud;
    final claimed = _authAccount.claimedPersonId;
    if (claimed != null && claimed.isNotEmpty) return claimed;
    if (_userProfile.linkedGenealogyMemberId.isNotEmpty) {
      return _userProfile.linkedGenealogyMemberId;
    }
    final fmSelfPid = _spaceSettings[AppSpace.family]
        ?.members
        .where((m) => m.id == 'fm_self')
        .firstOrNull
        ?.personId;
    if (fmSelfPid != null && fmSelfPid.isNotEmpty) return fmSelfPid;
    if (!isCloudBound &&
        isClanCloudBound &&
        (_authAccount.cloudClanPersonId?.isNotEmpty ?? false)) {
      return _authAccount.cloudClanPersonId!;
    }
    return '';
  }

  /// Mã người của chủ tài khoản trong Dòng họ.
  String get myClanPersonId {
    if (isClanCloudBound &&
        (_authAccount.cloudClanPersonId?.isNotEmpty ?? false)) {
      return _authAccount.cloudClanPersonId!;
    }
    if (_userProfile.linkedGenealogyMemberId.isNotEmpty) {
      return _userProfile.linkedGenealogyMemberId;
    }
    return myPersonId;
  }

  /// Gắn máy với tài khoản trên server: từ giờ người dùng máy là [personId]
  /// và không đổi "Ai đang dùng máy" được nữa. Chỉ lưu trên máy.
  void bindCloudIdentity({
    required String uid,
    required String personId,
    required SpaceAccessLevel level,
    required String familyId,
    String? cloudLevel,
    String? memberName,
  }) {
    _authAccount = _authAccount.copyWith(
      cloudUid: uid,
      cloudPersonId: personId,
      cloudFamilyId: familyId,
      cloudLevel: cloudLevel ?? FamilyHubState.cloudLevelOf(level),
      claimedPersonId: personId,
    );
    final trimmedMemberName = memberName?.trim() ?? '';
    final nextProfileName =
        _userProfile.fullName.trim().isEmpty && trimmedMemberName.isNotEmpty
            ? trimmedMemberName
            : null;
    _userProfile = _userProfile.copyWith(
      linkedGenealogyMemberId: personId,
      fullName: nextProfileName,
    );
    final fam = _spaceSettings[AppSpace.family];
    if (fam != null &&
        fam.members.any((m) => m.id == 'fm_self' && m.personId != personId)) {
      _spaceSettings[AppSpace.family] = fam.copyWith(
        members: [
          for (final m in fam.members)
            m.id == 'fm_self' ? m.copyWith(personId: personId) : m,
        ],
      );
    }
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      if (inst.type == AppSpace.family &&
          inst.settings.members
              .any((m) => m.id == 'fm_self' && m.personId != personId)) {
        _spaceInstances[i] = inst.copyWith(
          settings: inst.settings.copyWith(
            members: [
              for (final m in inst.settings.members)
                m.id == 'fm_self' ? m.copyWith(personId: personId) : m,
            ],
          ),
        );
      }
    }
    if (genealogy.findMember(personId) != null) {
      _suppressGenealogyListener = true;
      genealogy.setEgoMember(personId);
      _suppressGenealogyListener = false;
    }
    final seedName = _userProfile.fullName.trim().isNotEmpty
        ? _userProfile.fullName.trim()
        : trimmedMemberName;
    if (personId.isNotEmpty &&
        !_persons.containsKey(personId) &&
        seedName.isNotEmpty) {
      _persons[personId] = PersonRecord(
        id: personId,
        fullName: seedName,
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
      );
    }
    _actingMemberId = null;
    _changedWithoutSync();
  }

  /// Gắn máy với tài khoản cấp `senior` từ mã mời trên server: đặt đúng
  /// `cloudLevel = 'senior'`, bật Chế độ Người cao tuổi và hoàn tất màn chào
  /// không tạo sổ mẫu/ngầm. Không phát [localChanges].
  void enterSeniorFromCloudInvite({
    required String uid,
    required String personId,
    required String familyId,
    String? memberName,
  }) {
    bindCloudIdentity(
      uid: uid,
      personId: personId,
      level: FamilyHubState.accessLevelOfCloud('senior'),
      familyId: familyId,
      cloudLevel: 'senior',
      memberName: memberName,
    );
    _authAccount = _authAccount.copyWith(
      provider: AuthProviderType.seniorQr,
      isVerified: true,
      onboardingCompleted: true,
      isExploreMode: false,
      lastLoginAtIso: hubNow().toIso8601String(),
    );
    _isSeniorMode = true;
    _appSettings = _appSettings.copyWith(launchInSeniorMode: true);
    unawaited(storage.deleteKey(FamilyHubState.demoStorageKey).catchError((Object _) {}));
    _changedWithoutSync();
  }

  /// Gắn máy với Dòng họ trên server (cô lập hoàn toàn với thông tin nhà).
  void bindCloudClan({
    required String uid,
    required String clanId,
    String? personId,
    required SpaceAccessLevel level,
    List<String> duties = const [],
    String branchKey = '',
    String? memberName,
  }) {
    final trimmedPid =
        (personId != null && personId.isNotEmpty) ? personId : null;
    final trimmedMemberName = memberName?.trim() ?? '';
    final nextAuthDisplay =
        _authAccount.displayName.trim().isEmpty && trimmedMemberName.isNotEmpty
            ? trimmedMemberName
            : null;
    _authAccount = _authAccount.copyWith(
      cloudUid: uid,
      cloudClanId: clanId,
      cloudClanPersonId: trimmedPid,
      cloudClanLevel: FamilyHubState.cloudClanLevelOf(level),
      cloudClanDuties: List<String>.unmodifiable(duties),
      cloudClanBranchKey: branchKey,
      displayName: nextAuthDisplay,
    );
    final nextProfileName =
        _userProfile.fullName.trim().isEmpty && trimmedMemberName.isNotEmpty
            ? trimmedMemberName
            : null;
    final nextLinkedId =
        _userProfile.linkedGenealogyMemberId.isEmpty && trimmedPid != null
            ? trimmedPid
            : null;
    if (nextProfileName != null || nextLinkedId != null) {
      _userProfile = _userProfile.copyWith(
        fullName: nextProfileName,
        linkedGenealogyMemberId: nextLinkedId,
      );
    }
    _clanEnabled = true;
    if (spacesOfType(AppSpace.clan).isEmpty) {
      final clanInstanceId =
          _activeSpaceInstanceIds[AppSpace.clan] ?? 'clan_default';
      _activeSpaceInstanceIds[AppSpace.clan] = clanInstanceId;
      _spaceInstances.add(SpaceInstance(
        id: clanInstanceId,
        type: AppSpace.clan,
        settings: _spaceSettings[AppSpace.clan]!,
      ));
    }
    final clanPid = myClanPersonId;
    if (clanPid.isNotEmpty &&
        genealogy.egoMemberId.isEmpty &&
        genealogy.findMember(clanPid) != null) {
      _suppressGenealogyListener = true;
      try {
        genealogy.setEgoMember(clanPid);
      } finally {
        _suppressGenealogyListener = false;
      }
    }
    final seedName = _userProfile.fullName.trim().isNotEmpty
        ? _userProfile.fullName.trim()
        : trimmedMemberName;
    if (clanPid.isNotEmpty &&
        !_persons.containsKey(clanPid) &&
        seedName.isNotEmpty) {
      _persons[clanPid] = PersonRecord(
        id: clanPid,
        fullName: seedName,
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
      );
    }
    _actingMemberId = null;
    _changedWithoutSync();
  }

  /// Đặt "Tôi trên cây gia phả" sang [myClanPersonId] khi cây họ vừa tải mà
  /// chưa có egoMemberId, không phát [localChanges].
  void ensureClanEgoIfEmpty() {
    final clanPid = myClanPersonId;
    if (!isClanCloudBound ||
        genealogy.egoMemberId.isNotEmpty ||
        clanPid.isEmpty ||
        genealogy.findMember(clanPid) == null) {
      return;
    }
    _suppressGenealogyListener = true;
    try {
      genealogy.setEgoMember(clanPid);
    } finally {
      _suppressGenealogyListener = false;
    }
    _changedWithoutSync();
  }

  /// Gỡ nút đại diện rỗng do máy tự tạo lúc lập sổ khi vừa ghép vào đúng
  /// người có sẵn trên cây gia phả của họ trên server. Không phát [localChanges].
  void removeLocalSoloGenealogyMember(String personId) {
    final m = genealogy.findMember(personId);
    if (m == null) return;
    if (m.parentId != null ||
        m.motherId != null ||
        m.spouseId != null ||
        m.childrenIds.isNotEmpty) {
      return;
    }
    if (genealogy.edges.any((e) => e.from == personId || e.to == personId)) {
      return;
    }
    if (genealogy.members.any((o) =>
        o.id != personId &&
        (o.parentId == personId ||
            o.motherId == personId ||
            o.spouseId == personId ||
            o.childrenIds.contains(personId)))) {
      return;
    }
    final gJson = genealogy.toJson();
    final members = (gJson['members'] as List<dynamic>?)
            ?.where((x) => x is Map && x['id']?.toString() != personId)
            .toList() ??
        const [];
    final history = (gJson['history'] as List<dynamic>?)
            ?.where((h) => h is Map && h['personId']?.toString() != personId)
            .toList() ??
        const [];
    _suppressGenealogyListener = true;
    try {
      genealogy.loadFromJson({
        ...gJson,
        'egoMemberId':
            genealogy.egoMemberId == personId ? '' : genealogy.egoMemberId,
        'members': members,
        'history': history,
      });
    } finally {
      _suppressGenealogyListener = false;
    }
    _changedWithoutSync();
  }

  /// Gửi yêu cầu nhận hồ sơ trên cây gia phả của họ để quản trị duyệt.
  ProfileClaimRequest submitClanClaimRequest({
    required String targetPersonId,
    required String targetPersonName,
    required String requesterAccountId,
    required String requesterName,
    String requesterPhone = '',
    String matchReason = '',
  }) {
    final existing = _claimRequests.where((c) =>
        c.spaceType == AppSpace.clan &&
        c.status == ClaimRequestStatus.pending &&
        c.targetPersonId == targetPersonId &&
        c.requesterAccountId == requesterAccountId);
    if (existing.isNotEmpty) return existing.first;
    final req = ProfileClaimRequest(
      id: _newUniqueId('claim', _claimRequests.map((c) => c.id)),
      spaceInstanceId: activeSpaceInstanceId(AppSpace.clan),
      spaceType: AppSpace.clan,
      targetPersonId: targetPersonId,
      targetPersonName: targetPersonName,
      requesterName: requesterName.trim(),
      requesterPhone: requesterPhone.trim(),
      requesterAccountId: requesterAccountId,
      matchReason: matchReason.isNotEmpty
          ? matchReason
          : appL10n.claimMatchInTree(targetPersonName),
      status: ClaimRequestStatus.pending,
      createdAtIso: hubNow().toIso8601String(),
    );
    _claimRequests.insert(0, req);
    _commit();
    return req;
  }
  bool get cloudSessionExpired => _cloudSessionExpired;

  /// Ảnh của tài khoản Google đang đăng nhập (không lưu xuống máy).
  String? get accountPhotoUrl => _accountPhotoUrl;
  bool get canUseAccountPhoto =>
      canEditMyAvatar && (_accountPhotoUrl?.isNotEmpty ?? false);

  /// Tải ảnh tài khoản Google về làm ảnh đại diện (nén, lưu như ảnh tự chọn).
  /// [onlyIfEmpty]: chỉ đặt khi người dùng chưa có ảnh, để không bao giờ ghi
  /// đè ảnh người dùng tự đặt.
  Future<String?> importAccountPhoto({
    bool onlyIfEmpty = false,
    CloudMediaService? media,
  }) async {
    final url = _accountPhotoUrl;
    if (url == null || url.isEmpty || !canEditMyAvatar) return null;
    final epoch = _accountEpoch;
    bool hasOwnPhoto() => _userProfile.avatarPath?.isNotEmpty ?? false;
    bool stillValid() =>
        epoch == _accountEpoch &&
        _accountPhotoUrl == url &&
        (!onlyIfEmpty || (!hasOwnPhoto() && !isAnyCloudBound));
    if (!stillValid()) return null;
    final bytes = await RemoteImageFetcher.fetch(url);
    if (bytes == null || bytes.isEmpty || !stillValid()) return null;
    return updateMyAvatarFromBytes(bytes,
        media: media, shouldCommit: stillValid);
  }

  /// Lần đầu đăng nhập Google mà chưa có ảnh: lấy ảnh Google về, một lần.
  /// Chỉ chạy khi máy chưa gắn nhà/họ trên máy chủ: khi đã gắn, ảnh trên
  /// máy chủ (có thể người dùng tự đặt ở máy khác) là ảnh thật, không đè.
  void _maybeImportAccountPhotoOnce() {
    if (_accountPhotoImport != null ||
        isExploreMode ||
        isAnyCloudBound ||
        _authAccount.googlePhotoImported ||
        _authAccount.provider != AuthProviderType.google ||
        !canUseAccountPhoto) {
      return;
    }
    if (_userProfile.avatarPath?.isNotEmpty ?? false) {
      // Đã có ảnh tự đặt: coi như đã quyết, không bao giờ tự lấy nữa.
      _markAccountPhotoDecided();
      return;
    }
    final epoch = _accountEpoch;
    _accountPhotoImport = () async {
      try {
        final ref = await importAccountPhoto(onlyIfEmpty: true);
        if (ref != null && epoch == _accountEpoch) {
          _markAccountPhotoDecided();
        }
      } catch (_) {
      } finally {
        _accountPhotoImport = null;
      }
    }();
  }

  void _markAccountPhotoDecided() {
    if (_authAccount.googlePhotoImported) return;
    _authAccount = _authAccount.copyWith(googlePhotoImported: true);
    _changedWithoutSync();
  }

  /// Chờ lần tự lấy ảnh Google đang chạy (dùng trong test).
  @visibleForTesting
  Future<void> waitAccountPhotoImport() async => _accountPhotoImport;

  void unbindCloudIdentity() {
    _authAccount = _authAccount.copyWith(clearFamilyCloud: true);
    if (!isAnyCloudBound) _cloudSessionExpired = false;
    _changedWithoutSync();
  }

  void unbindCloudClanIdentity() {
    _authAccount = _authAccount.copyWith(clearClanCloud: true);
    if (!isAnyCloudBound) _cloudSessionExpired = false;
    _changedWithoutSync();
  }

  /// Quyền trong Gia đình khi đã gắn tài khoản trên server.
  SpaceAccessLevel get cloudAccessLevel =>
      FamilyHubState.accessLevelOfCloud(_authAccount.cloudLevel);

  /// Vai trò dòng họ hiện tại (đọc từ tài khoản server khi đã gắn họ).
  ClanRole get clanRole {
    if (isClanCloudBound) {
      return ClanRole(
        uid: _authAccount.cloudUid ?? '',
        level: FamilyHubState.cloudClanLevelOf(
          FamilyHubState.clanAccessLevelOfCloud(_authAccount.cloudClanLevel),
        ),
        duties: _authAccount.cloudClanDuties.toSet(),
        branchKey: _authAccount.cloudClanBranchKey,
        personId: myClanPersonId,
      );
    }
    return ClanRole(
      uid: _authAccount.cloudUid ?? '',
      level: currentAccessLevel(AppSpace.clan).name,
      duties: {
        for (final d in ClanDuty.values)
          if (hasClanDuty(d)) d.name,
      },
      branchKey: branchKeyOf(myClanBranch),
      personId: myClanPersonId,
    );
  }

  /// Cập nhật tên của chính chủ tài khoản từ `members/{uid}.name` trên
  /// server (hoặc tên đã sửa trên máy không ghi trực tiếp được lúc mất mạng)
  /// vào hồ sơ, tài khoản, PersonRecord, danh sách thành viên và cây gia phả
  /// mà không phát [localChanges].
  void applyRemoteMemberSelfName(
    String name, {
    AppSpace space = AppSpace.family,
  }) {
    final n = name.trim();
    if (n.isEmpty) return;
    final famPid = myPersonId;
    final clanPid = myClanPersonId;
    final pids = <String>{
      if (famPid.isNotEmpty) famPid,
      if (space == AppSpace.clan && clanPid.isNotEmpty) clanPid,
      if (space == AppSpace.family && isClanCloudBound && clanPid.isNotEmpty)
        clanPid,
    };
    var hasMismatch = _userProfile.fullName.trim() != n ||
        _authAccount.displayName.trim() != n;
    if (!hasMismatch) {
      for (final pid in pids) {
        final personBefore = _persons[pid];
        if (personBefore == null || personBefore.fullName.trim() != n) {
          hasMismatch = true;
          break;
        }
        final hasSpaceMismatch = _spaceInstances.any((inst) =>
                inst.settings.members.any(
                    (m) => m.effectivePersonId == pid && m.name.trim() != n)) ||
            _spaceSettings.values.any((s) => s.members
                .any((m) => m.effectivePersonId == pid && m.name.trim() != n));
        if (hasSpaceMismatch) {
          hasMismatch = true;
          break;
        }
        final treeMember = genealogy.findMember(pid);
        if (treeMember != null && treeMember.name.trim() != n) {
          hasMismatch = true;
          break;
        }
      }
    }
    if (!hasMismatch) return;
    if (_userProfile.fullName.trim() != n) {
      _userProfile = _userProfile.copyWith(fullName: n);
    }
    if (_authAccount.displayName.trim() != n) {
      _authAccount = _authAccount.copyWith(displayName: n);
    }
    for (final pid in pids) {
      syncPersonFields(personId: pid, fullName: n);
    }
    _changedWithoutSync();
  }

  /// Cập nhật `avatarPath` cho chính chủ tài khoản từ `members/{uid}.avatarPath`
  /// trên server mà không phát [localChanges].
  void applyRemoteMemberSelfAvatar(
    String? avatarPath, {
    AppSpace space = AppSpace.family,
  }) {
    final normalized = avatarPath != null && avatarPath.trim().isNotEmpty
        ? avatarPath.trim()
        : null;
    if (space == AppSpace.family) {
      if (FamilyHubState._isClanStorageRef(normalized)) return;
      final famPid = myPersonId;
      var changed = _userProfile.avatarPath != normalized;
      if (changed) {
        _userProfile = _userProfile.copyWith(
          avatarPath: normalized,
          clearAvatar: normalized == null,
        );
      }
      if (famPid.isNotEmpty) {
        final curPerson = _persons[famPid];
        final curFamMember = spaceSettings(AppSpace.family)
            .members
            .where((m) => m.effectivePersonId == famPid)
            .firstOrNull;
        if (curPerson?.avatarPath != normalized ||
            (curFamMember != null && curFamMember.avatarPath != normalized)) {
          syncPersonFields(
            personId: famPid,
            avatarPath: normalized,
            clearAvatar: normalized == null,
            syncGenealogy: !isClanCloudBound,
          );
          changed = true;
        }
      }
      if (changed) _changedWithoutSync();
      return;
    }

    // AppSpace.clan
    if (FamilyHubState._isFamilyStorageRef(normalized)) return;
    final clanPid = myClanPersonId;
    var changed = false;
    if (!isCloudBound && _userProfile.avatarPath != normalized) {
      _userProfile = _userProfile.copyWith(
        avatarPath: normalized,
        clearAvatar: normalized == null,
      );
      changed = true;
    }
    if (clanPid.isNotEmpty) {
      if (_setClanAvatarLocal(clanPid, normalized,
          updatePersonIfNoFamily: !isCloudBound)) {
        changed = true;
      }
    }
    if (changed) _changedWithoutSync();
  }

  bool _setClanAvatarLocal(
    String clanPersonId,
    String? clanAvatarRef, {
    bool updatePersonIfNoFamily = false,
  }) {
    if (FamilyHubState._isFamilyStorageRef(clanAvatarRef)) return false;
    var changed = false;
    if (updatePersonIfNoFamily) {
      final p = _persons[clanPersonId];
      if (p != null && p.avatarPath != clanAvatarRef) {
        _persons[clanPersonId] = p.copyWith(
          avatarPath: clanAvatarRef,
          clearAvatar: clanAvatarRef == null,
        );
        changed = true;
      }
    }
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      if (inst.type != AppSpace.clan) continue;
      var instChanged = false;
      final updatedMembers = inst.settings.members.map((m) {
        if (m.effectivePersonId != clanPersonId ||
            m.avatarPath == clanAvatarRef) {
          return m;
        }
        instChanged = true;
        return m.copyWith(
          avatarPath: clanAvatarRef,
          clearAvatar: clanAvatarRef == null,
        );
      }).toList();
      if (instChanged) {
        final nextSettings = inst.settings.copyWith(members: updatedMembers);
        _spaceInstances[i] = inst.copyWith(settings: nextSettings);
        if (_activeSpaceInstanceIds[AppSpace.clan] == inst.id) {
          _spaceSettings[AppSpace.clan] = nextSettings;
        }
        changed = true;
      }
    }
    final clanCfg = _spaceSettings[AppSpace.clan];
    if (clanCfg != null) {
      var cfgChanged = false;
      final updatedMembers = clanCfg.members.map((m) {
        if (m.effectivePersonId != clanPersonId ||
            m.avatarPath == clanAvatarRef) {
          return m;
        }
        cfgChanged = true;
        return m.copyWith(
          avatarPath: clanAvatarRef,
          clearAvatar: clanAvatarRef == null,
        );
      }).toList();
      if (cfgChanged) {
        _spaceSettings[AppSpace.clan] =
            clanCfg.copyWith(members: updatedMembers);
        changed = true;
      }
    }
    final gm = genealogy.findMember(clanPersonId);
    if (gm != null && gm.portraitPath != clanAvatarRef) {
      _suppressGenealogyListener = true;
      try {
        genealogy.updateMember(gm.copyWith(
          portraitPath: clanAvatarRef,
          clearPortrait: clanAvatarRef == null,
        ));
      } finally {
        _suppressGenealogyListener = false;
      }
      changed = true;
    }
    return changed;
  }

  /// Đưa người trong nhà trên server (`families/{fid}/members`) vào danh
  /// sách thành viên Gia đình. Người chưa có (so theo người) được thêm với
  /// mã `cm_<uid>`; mức của phần tử `cm_*` theo server; phần tử `cm_*` không
  /// còn trên server bị bỏ. Thành viên người dùng tự thêm giữ nguyên.
  ///
  /// Máy quản trị lưu và gửi lên; máy khác chỉ hiện trên máy.
  void applyCloudMembers(List<CloudMemberInfo> members) {
    var authChanged = false;
    final myUid = _authAccount.cloudUid;
    if (isCloudBound && myUid != null && myUid.isNotEmpty) {
      final selfCm = members.where((m) => m.uid == myUid).firstOrNull;
      if (selfCm != null) {
        final nextLevel = selfCm.level == 'admin' || selfCm.level == 'senior'
            ? selfCm.level
            : 'member';
        final nextPid = selfCm.personId.isNotEmpty ? selfCm.personId : null;
        final pidChanged = nextPid != null &&
            nextPid != (_authAccount.cloudPersonId ?? '');
        if (_authAccount.cloudLevel != nextLevel || pidChanged) {
          _authAccount = _authAccount.copyWith(
            cloudLevel: nextLevel,
            cloudPersonId: nextPid,
          );
          authChanged = true;
        }
      }
    }

    final current = spaceSettings(AppSpace.family);
    final onServer = {for (final m in members) 'cm_${m.uid}'};
    var changed = false;
    final next = <SpaceMember>[];
    for (final m in current.members) {
      if (m.id.startsWith('cm_') && !onServer.contains(m.id)) {
        changed = true;
        continue;
      }
      next.add(m);
    }
    final seniorPersonRenames = <({String personId, String name})>[];
    final avatarUpdates = <({String personId, String? avatarPath})>[];
    for (final cm in members) {
      if (cm.personId.isEmpty) continue;
      final level = FamilyHubState.displayLevelOfCloud(cm.level);
      final role = level.shortLabelFor(AppSpace.family);
      final safeAvatar =
          FamilyHubState._isClanStorageRef(cm.avatarPath) ? null : cm.avatarPath;
      final i = next.indexWhere((m) => m.effectivePersonId == cm.personId);
      if (i == -1) {
        next.add(SpaceMember(
          id: 'cm_${cm.uid}',
          personId: cm.personId,
          name: cm.name,
          relation: '',
          role: role,
          accessLevel: level,
          avatarPath: cm.hasAvatarPath ? safeAvatar : null,
        ));
        changed = true;
      } else {
        var m = next[i];
        var itemChanged = false;
        if (m.accessLevel != level || m.role != role) {
          m = m.copyWith(accessLevel: level, role: role);
          itemChanged = true;
        }
        if (cm.name.isNotEmpty && m.name != cm.name) {
          m = m.copyWith(name: cm.name);
          itemChanged = true;
        }
        if (cm.hasAvatarPath && m.avatarPath != safeAvatar) {
          m = m.copyWith(
              avatarPath: safeAvatar, clearAvatar: safeAvatar == null);
          itemChanged = true;
        }
        if (itemChanged) {
          next[i] = m;
          changed = true;
        }
      }
      if (_authAccount.cloudLevel == 'admin' &&
          cm.level == 'senior' &&
          cm.name.isNotEmpty &&
          _persons[cm.personId]?.fullName != cm.name) {
        seniorPersonRenames.add((personId: cm.personId, name: cm.name));
      }
      if (cm.hasAvatarPath &&
          !FamilyHubState._isClanStorageRef(cm.avatarPath) &&
          _persons[cm.personId]?.avatarPath != safeAvatar) {
        avatarUpdates.add((personId: cm.personId, avatarPath: safeAvatar));
      }
    }
    if (!authChanged &&
        !changed &&
        seniorPersonRenames.isEmpty &&
        avatarUpdates.isEmpty) return;
    if (changed) {
      _spaceSettings[AppSpace.family] = current.copyWith(members: next);
    }
    for (final r in seniorPersonRenames) {
      syncPersonFields(personId: r.personId, fullName: r.name);
    }
    for (final a in avatarUpdates) {
      syncPersonFields(
        personId: a.personId,
        avatarPath: a.avatarPath,
        clearAvatar: a.avatarPath == null,
        syncGenealogy: false,
      );
    }
    if (_authAccount.cloudLevel == 'admin') {
      _commit();
    } else {
      _changedWithoutSync();
    }
  }

  /// Đưa người trong họ trên server (`clans/{cid}/members`) vào danh sách
  /// thành viên Dòng họ (`cm_<uid>`), đồng bộ cấp, nhiệm vụ, chi, mã người
  /// (`personId`) và tên thành viên không tự sửa trực tiếp lên cây được.
  void applyCloudClanMembers(List<CloudMemberInfo> members) {
    if (!isClanCloudBound && members.isEmpty) return;

    var authChanged = false;
    String? oldClanPid;
    String? newClanPid;
    final myUid = _authAccount.cloudUid;
    if (isClanCloudBound && myUid != null && myUid.isNotEmpty) {
      final selfCm = members.where((m) => m.uid == myUid).firstOrNull;
      if (selfCm != null) {
        final nextLevel =
            FamilyHubState.cloudClanLevelOf(FamilyHubState.clanAccessLevelOfCloud(selfCm.level));
        final nextDuties = List<String>.unmodifiable(selfCm.duties);
        final nextBranchKey = branchKeyOf(selfCm.branchKey);
        final nextPid = selfCm.personId.isNotEmpty ? selfCm.personId : null;
        final pidChanged = nextPid != null &&
            nextPid != (_authAccount.cloudClanPersonId ?? '');
        if (_authAccount.cloudClanLevel != nextLevel ||
            !FamilyHubState._sameStringList(_authAccount.cloudClanDuties, nextDuties) ||
            _authAccount.cloudClanBranchKey != nextBranchKey ||
            pidChanged) {
          oldClanPid = _authAccount.cloudClanPersonId;
          newClanPid = nextPid;
          _authAccount = _authAccount.copyWith(
            cloudClanLevel: nextLevel,
            cloudClanDuties: nextDuties,
            cloudClanBranchKey: nextBranchKey,
            cloudClanPersonId: nextPid,
          );
          authChanged = true;
        }
      }
    }
    if (newClanPid != null &&
        newClanPid.isNotEmpty &&
        genealogy.findMember(newClanPid) != null &&
        (genealogy.egoMemberId.isEmpty ||
            genealogy.egoMemberId == oldClanPid)) {
      _suppressGenealogyListener = true;
      try {
        genealogy.setEgoMember(newClanPid);
      } finally {
        _suppressGenealogyListener = false;
      }
      if (_userProfile.linkedGenealogyMemberId.isEmpty ||
          _userProfile.linkedGenealogyMemberId == oldClanPid) {
        _userProfile =
            _userProfile.copyWith(linkedGenealogyMemberId: newClanPid);
      }
      // Quản trị gắn mình sang người thật trên cây: hồ sơ tự tạo lúc vào họ
      // (đứng lẻ) không còn dùng, bỏ khỏi cây trên máy.
      if (oldClanPid != null &&
          oldClanPid.isNotEmpty &&
          oldClanPid != newClanPid) {
        removeLocalSoloGenealogyMember(oldClanPid);
      }
    }

    final current = spaceSettings(AppSpace.clan);
    final onServer = {for (final m in members) 'cm_${m.uid}'};
    var changed = false;
    final next = <SpaceMember>[];
    for (final m in current.members) {
      if (m.id.startsWith('cm_') && !onServer.contains(m.id)) {
        changed = true;
        continue;
      }
      next.add(m);
    }

    final treeRenames = <({String personId, String name})>[];
    for (final cm in members) {
      if (cm.personId.isEmpty) continue;
      final level = FamilyHubState.clanAccessLevelOfCloud(cm.level);
      final role = level.labelFor(AppSpace.clan);
      final duties = List<String>.unmodifiable(cm.duties);
      final cmId = 'cm_${cm.uid}';
      var idx = next.indexWhere((m) => m.id == cmId);
      if (idx == -1) {
        idx = next.indexWhere(
          (m) => !m.id.startsWith('cm_') && m.effectivePersonId == cm.personId,
        );
      }
      final safeAvatar =
          FamilyHubState._isFamilyStorageRef(cm.avatarPath) ? null : cm.avatarPath;
      if (idx == -1) {
        next.add(SpaceMember(
          id: cmId,
          personId: cm.personId,
          name: cm.name,
          relation: '',
          role: role,
          accessLevel: level,
          duties: duties,
          branchKey: cm.branchKey,
          avatarPath: cm.hasAvatarPath ? safeAvatar : null,
        ));
        changed = true;
      } else {
        var m = next[idx];
        var itemChanged = false;
        if (m.personId != cm.personId) {
          m = m.copyWith(personId: cm.personId);
          itemChanged = true;
        }
        if (m.accessLevel != level || m.role != role) {
          m = m.copyWith(accessLevel: level, role: role);
          itemChanged = true;
        }
        if (!FamilyHubState._sameStringList(m.duties, duties)) {
          m = m.copyWith(duties: duties);
          itemChanged = true;
        }
        if (m.branchKey != cm.branchKey) {
          m = m.copyWith(branchKey: cm.branchKey);
          itemChanged = true;
        }
        if (cm.name.isNotEmpty && m.name != cm.name) {
          m = m.copyWith(name: cm.name);
          itemChanged = true;
        }
        if (cm.hasAvatarPath && m.avatarPath != safeAvatar) {
          m = m.copyWith(
              avatarPath: safeAvatar, clearAvatar: safeAvatar == null);
          itemChanged = true;
        }
        if (itemChanged) {
          next[idx] = m;
          changed = true;
        }
      }

      if (isClanCloudBound &&
          cm.name.isNotEmpty &&
          canEditTreePerson(cm.personId)) {
        final personBranch = branchKeyOf(clanBranchOf(cm.personId));
        if (!FamilyHubState._canCloudMemberDirectWriteTreeName(cm, personBranch)) {
          final gm = genealogy.findMember(cm.personId);
          final curPersonName = _persons[cm.personId]?.fullName;
          if (curPersonName != cm.name || (gm != null && gm.name != cm.name)) {
            treeRenames.add((personId: cm.personId, name: cm.name));
          }
        }
      }
      if (isClanCloudBound && cm.hasAvatarPath && cm.level != 'viewer') {
        final gm = genealogy.findMember(cm.personId);
        if (gm != null && gm.portraitPath != safeAvatar) {
          _setClanAvatarLocal(
            cm.personId,
            safeAvatar,
            updatePersonIfNoFamily: !isCloudBound,
          );
          changed = true;
        }
      }
    }

    if (!authChanged && !changed && treeRenames.isEmpty) return;
    if (changed) {
      _spaceSettings[AppSpace.clan] = current.copyWith(members: next);
    }
    for (final r in treeRenames) {
      syncPersonFields(personId: r.personId, fullName: r.name);
    }
    if (isClanCloudBound && (_isClanAdmin || treeRenames.isNotEmpty)) {
      _commit();
    } else {
      _changedWithoutSync();
    }
  }

  /// Máy có ít nhất một bản ghi thuộc Gia đình (danh sách hoặc bảng theo
  /// mã), tức là có thứ sẽ mất khi [clearFamilyData]. Cài đặt Gia đình và
  /// bữa ăn (luôn có) không tính; ngân sách theo mục của Gia đình có
  /// thì tính. Hồ sơ người (`persons`) là sổ
  /// người chung của mọi không gian, không tính và không bị xoá.
  bool get hasFamilyRecords {
    final json = toJson();
    for (final r in syncRoutes.values) {
      if (r.defaultScope != SyncScope.family) continue;
      if (r.jsonKey == 'persons') continue;
      final v = json[r.jsonKey];
      if (r.spaceSubKey && r.jsonKey == 'categoryBudgets') {
        // Ngân sách theo mục của Gia đình cũng mất khi dọn.
        final fam = v is Map ? v[AppSpace.family.name] : null;
        if (fam is Map && fam.isNotEmpty) return true;
        continue;
      }
      final Iterable<Object?> items = switch (r.shape) {
        RouteShape.list => v is List ? v : const [],
        RouteShape.mapOfDocs => v is Map ? v.values : const [],
        RouteShape.singleDoc => const [],
      };
      for (final item in items) {
        if (item is! Map) {
          if (r.shape == RouteShape.mapOfDocs) return true;
          continue;
        }
        if (scopeOfItem(r, Map<String, dynamic>.from(item)) ==
            SyncScope.family) {
          return true;
        }
      }
    }
    return false;
  }

  /// Xoá mọi bản ghi thuộc Gia đình trên máy (Cá nhân, Dòng họ, Két và dữ
  /// liệu chỉ ở máy giữ nguyên). Cài đặt Gia đình về mặc định của một nhà
  /// trống. Không phát [localChanges], nên bộ đồng bộ không gửi lệnh xoá.
  void clearFamilyData({bool clearMediaCache = true}) {
    final prevFamilyId = _authAccount.cloudFamilyId;
    final json = toJson();
    final partial = <String, dynamic>{};
    for (final r in syncRoutes.values) {
      if (r.defaultScope != SyncScope.family) continue;
      if (r.jsonKey == 'persons') continue; // sổ người chung, giữ nguyên
      final v = json[r.jsonKey];
      switch (r.shape) {
        case RouteShape.list:
          if (v is! List) continue;
          partial[r.jsonKey] = [
            for (final item in v)
              if (item is Map &&
                  scopeOfItem(r, Map<String, dynamic>.from(item)) !=
                      SyncScope.family)
                item,
          ];
        case RouteShape.mapOfDocs:
          if (v is! Map) continue;
          partial[r.jsonKey] = <String, dynamic>{
            for (final e in v.entries)
              if (e.value is Map &&
                  scopeOfItem(r, Map<String, dynamic>.from(e.value as Map)) !=
                      SyncScope.family)
                e.key.toString(): e.value,
          };
        case RouteShape.singleDoc:
          break; // làm riêng bên dưới
      }
    }
    // Giá trị của một nhà mới trống (như completeOnboardingCreateNew).
    partial['mealSlots'] = ['toi'];
    final me = myPersonId;
    final family = SpaceSettings.createDefaults()[AppSpace.family]!.copyWith(
      name: appL10n.commonFamily,
      members: [
        for (final m in spaceSettings(AppSpace.family).members)
          if (m.effectivePersonId == me)
            (FamilyHubState._isFamilyStorageRef(m.avatarPath)
                ? m.copyWith(clearAvatar: true)
                : m),
      ],
    );
    partial['spaceSettings'] = {
      ...json['spaceSettings'] as Map<String, dynamic>,
      AppSpace.family.name: family.toJson(),
    };
    // Ngân sách theo mục của Gia đình về trống; của Cá nhân giữ nguyên.
    partial['categoryBudgets'] = {
      for (final e in (json['categoryBudgets'] as Map).entries)
        if (e.key != AppSpace.family.name) e.key: e.value,
    };
    partial['directMessages'] = const <dynamic>[];
    final dosesBefore = [for (final d in _medicineDoses) d.alarmId];
    final tasksBefore = [for (final t in _tasks) t.id];
    final eventsBefore = [for (final e in _customEvents) e.id];
    _applyJson(partial, partial: true);
    if (FamilyHubState._isFamilyStorageRef(_userProfile.avatarPath)) {
      _userProfile = _userProfile.copyWith(clearAvatar: true);
    }
    for (final entry in _persons.entries.toList()) {
      if (FamilyHubState._isFamilyStorageRef(entry.value.avatarPath)) {
        _persons[entry.key] = entry.value.copyWith(clearAvatar: true);
      }
    }
    // Tắt nhắc giờ của các bản ghi vừa xoá.
    final dosesLeft = {for (final d in _medicineDoses) d.alarmId};
    final tasksLeft = {for (final t in _tasks) t.id};
    final eventsLeft = {for (final e in _customEvents) e.id};
    final alarms = [
      for (final id in dosesBefore)
        if (!dosesLeft.contains(id)) ...medicineAlarmIds(id),
      for (final id in tasksBefore)
        if (!tasksLeft.contains(id)) FamilyHubState._taskAlarmId(id),
      for (final id in eventsBefore)
        if (!eventsLeft.contains(id)) FamilyHubState._eventAlarmId(id),
    ];
    for (final id in alarms) {
      unawaited(alarmService.cancelReminder(id).catchError((Object _) {}));
    }
    if (clearMediaCache && prevFamilyId != null && prevFamilyId.isNotEmpty) {
      final clearCb = onClearSpaceMediaCache;
      if (clearCb != null) {
        clearCb('family', prevFamilyId);
      } else {
        final m = mediaService;
        if (m != null) {
          unawaited(m.clearLocalCacheForSpace('family', prevFamilyId));
        }
      }
    }
    _changedWithoutSync();
  }

  /// Chụp phần dữ liệu Gia đình đang có trên máy, đúng phần [clearFamilyData]
  /// sẽ xoá, để quay lại nhà này thì [restoreFamilyData] trả về như cũ.
  Map<String, dynamic> exportFamilyData() {
    final json = toJson();
    final routes = <String, dynamic>{};
    for (final r in syncRoutes.values) {
      if (r.defaultScope != SyncScope.family) continue;
      if (r.jsonKey == 'persons') continue; // sổ người chung, không xoá
      final v = json[r.jsonKey];
      switch (r.shape) {
        case RouteShape.list:
          if (v is! List) continue;
          routes[r.jsonKey] = [
            for (final item in v)
              if (item is Map &&
                  scopeOfItem(r, Map<String, dynamic>.from(item)) ==
                      SyncScope.family)
                item,
          ];
        case RouteShape.mapOfDocs:
          if (v is! Map) continue;
          routes[r.jsonKey] = <String, dynamic>{
            for (final e in v.entries)
              if (e.value is Map &&
                  scopeOfItem(r, Map<String, dynamic>.from(e.value as Map)) ==
                      SyncScope.family)
                e.key.toString(): e.value,
          };
        case RouteShape.singleDoc:
          break;
      }
    }
    final budgets = json['categoryBudgets'];
    return jsonDecode(jsonEncode({
      'v': 1,
      'routes': routes,
      'mealSlots': json['mealSlots'],
      'familySettings': spaceSettings(AppSpace.family).toJson(),
      if (budgets is Map && budgets.containsKey(AppSpace.family.name))
        'familyBudgets': budgets[AppSpace.family.name],
      'directMessages': json['directMessages'],
      // Ảnh đại diện trong kho của nhà này: [clearFamilyData] bỏ đi, nên phải
      // trả lại, kẻo lần đồng bộ sau coi như mình vừa xoá ảnh.
      'avatars': <String, dynamic>{
        if (FamilyHubState._isFamilyStorageRef(_userProfile.avatarPath))
          '': _userProfile.avatarPath,
        for (final e in _persons.entries)
          if (FamilyHubState._isFamilyStorageRef(e.value.avatarPath))
            e.key: e.value.avatarPath,
      },
    })) as Map<String, dynamic>;
  }

  /// Trả lại dữ liệu Gia đình đã chụp bằng [exportFamilyData]. Gọi ngay sau
  /// [clearFamilyData]; dữ liệu Cá nhân, Dòng họ đang có giữ nguyên. Đặt lại
  /// nhắc giờ của các bản ghi được trả về. Không phát [localChanges].
  void restoreFamilyData(Map<String, dynamic> snapshot) {
    if (snapshot['v'] != 1) {
      throw const FormatException('Bản sao dữ liệu nhà không đúng dạng'); // l10n-ignore: developer message
    }
    final json = toJson();
    final partial = <String, dynamic>{};
    final routes = snapshot['routes'];
    if (routes is Map) {
      for (final e in routes.entries) {
        final r = syncRoutes[e.key];
        if (r == null ||
            r.defaultScope != SyncScope.family ||
            r.jsonKey == 'persons') {
          continue;
        }
        final cur = json[r.jsonKey];
        final saved = e.value;
        switch (r.shape) {
          case RouteShape.list:
            if (saved is! List) continue;
            partial[r.jsonKey] = [
              if (cur is List)
                for (final item in cur)
                  if (item is Map &&
                      scopeOfItem(r, Map<String, dynamic>.from(item)) !=
                          SyncScope.family)
                    item,
              ...saved,
            ];
          case RouteShape.mapOfDocs:
            if (saved is! Map) continue;
            partial[r.jsonKey] = <String, dynamic>{
              if (cur is Map)
                for (final c in cur.entries)
                  if (c.value is Map &&
                      scopeOfItem(
                              r, Map<String, dynamic>.from(c.value as Map)) !=
                          SyncScope.family)
                    c.key.toString(): c.value,
              for (final s in saved.entries) s.key.toString(): s.value,
            };
          case RouteShape.singleDoc:
            break;
        }
      }
    }
    if (snapshot['mealSlots'] is List) {
      partial['mealSlots'] = snapshot['mealSlots'];
    }
    final family = snapshot['familySettings'];
    if (family is Map) {
      partial['spaceSettings'] = {
        ...json['spaceSettings'] as Map<String, dynamic>,
        AppSpace.family.name: family,
      };
    }
    if (snapshot.containsKey('familyBudgets')) {
      partial['categoryBudgets'] = {
        for (final e in (json['categoryBudgets'] as Map).entries)
          if (e.key != AppSpace.family.name) e.key: e.value,
        AppSpace.family.name: snapshot['familyBudgets'],
      };
    }
    if (snapshot['directMessages'] is List) {
      partial['directMessages'] = snapshot['directMessages'];
    }
    if (partial.isNotEmpty) applyRemoteJson(partial);

    final avatars = snapshot['avatars'];
    if (avatars is Map && avatars.isNotEmpty) {
      var changed = false;
      for (final e in avatars.entries) {
        final path = e.value;
        if (path is! String || path.isEmpty) continue;
        if (e.key == '') {
          if ((_userProfile.avatarPath ?? '').isEmpty) {
            _userProfile = _userProfile.copyWith(avatarPath: path);
            changed = true;
          }
          continue;
        }
        final person = _persons[e.key];
        if (person != null && (person.avatarPath ?? '').isEmpty) {
          _persons[e.key] = person.copyWith(avatarPath: path);
          changed = true;
        }
      }
      if (changed) _changedWithoutSync();
    }
  }

  /// Xoá mọi bản ghi thuộc Dòng họ trên máy (Gia đình, Cá nhân, Két và dữ
  /// liệu không thuộc phía họ giữ nguyên). Đặt lại Dòng họ về trạng thái chưa
  /// bật (`hasClan == false`). Không phát [localChanges].
  void clearClanData({bool clearMediaCache = true}) {
    final prevClanId = _authAccount.cloudClanId;
    final json = toJson();
    final clanSide = spaceSettings(AppSpace.clan).clanSide;
    final partial = <String, dynamic>{};
    for (final r in SyncRoutes.forScope(SyncScope.clan)) {
      if (r.spaceSubKey) continue;
      final v = json[r.jsonKey];
      switch (r.shape) {
        case RouteShape.list:
          if (v is! List) continue;
          if (r.defaultScope == SyncScope.clan) {
            partial[r.jsonKey] = const <dynamic>[];
          } else {
            partial[r.jsonKey] = [
              for (final item in v)
                if (item is Map &&
                    scopeOfItem(r, Map<String, dynamic>.from(item)) !=
                        SyncScope.clan)
                  item,
            ];
          }
        case RouteShape.mapOfDocs:
          if (v is! Map) continue;
          partial[r.jsonKey] = <String, dynamic>{
            for (final e in v.entries)
              if (e.value is Map &&
                  scopeOfItem(r, Map<String, dynamic>.from(e.value as Map)) !=
                      SyncScope.clan)
                e.key.toString(): e.value,
          };
        case RouteShape.singleDoc:
          if (r.jsonKey == 'fundAccount') {
            partial['fundAccount'] = const FundAccount().toJson();
          }
      }
    }
    final clanDefaults =
        SpaceSettings.createDefaults()[AppSpace.clan]!.copyWith(
      name: '',
      clanHeadName: '',
      clanBranch: '',
      members: const [],
    );
    partial['spaceSettings'] = {
      ...json['spaceSettings'] as Map<String, dynamic>,
      AppSpace.clan.name: clanDefaults.toJson(),
    };
    partial['categoryBudgets'] = {
      for (final e in (json['categoryBudgets'] as Map).entries)
        if (e.key != AppSpace.clan.name) e.key: e.value,
    };

    final familyKeepIds = <String>{
      if (myPersonId.isNotEmpty) myPersonId,
      for (final m in spaceSettings(AppSpace.family).members)
        m.effectivePersonId,
      for (final inst in _spaceInstances)
        if (inst.type == AppSpace.family)
          for (final m in inst.settings.members) m.effectivePersonId,
    };
    final toRemoveFromTree = <String>{
      for (final m in genealogy.members)
        if (isClanSide(m.side, clanSide) && !familyKeepIds.contains(m.id)) m.id,
    };

    final tasksBefore = [for (final t in _tasks) t.id];
    final eventsBefore = [for (final e in _customEvents) e.id];
    _applyJson(partial, partial: true);

    if (toRemoveFromTree.isNotEmpty) {
      _suppressGenealogyListener = true;
      try {
        genealogy.mergeRemote(
          removedPersons: toRemoveFromTree,
          clanSide: clanSide,
        );
        final curEgo = genealogy.egoMemberId;
        final fallbackEgo =
            (myPersonId.isNotEmpty && genealogy.findMember(myPersonId) != null)
                ? myPersonId
                : '';
        if (curEgo.isNotEmpty && genealogy.findMember(curEgo) == null) {
          final gJson = genealogy.toJson();
          final history = (gJson['history'] as List<dynamic>?)
                  ?.where((h) =>
                      h is Map &&
                      !toRemoveFromTree.contains(h['personId']?.toString()))
                  .toList() ??
              const [];
          genealogy.loadFromJson({
            ...gJson,
            'egoMemberId': fallbackEgo,
            'history': history,
          });
        } else {
          final gJson = genealogy.toJson();
          final rawHistory = gJson['history'] as List<dynamic>?;
          if (rawHistory != null &&
              rawHistory.any((h) =>
                  h is Map &&
                  toRemoveFromTree.contains(h['personId']?.toString()))) {
            genealogy.loadFromJson({
              ...gJson,
              'history': rawHistory
                  .where((h) =>
                      h is Map &&
                      !toRemoveFromTree.contains(h['personId']?.toString()))
                  .toList(),
            });
          }
        }
        if (_userProfile.linkedGenealogyMemberId.isNotEmpty &&
            toRemoveFromTree.contains(_userProfile.linkedGenealogyMemberId)) {
          _userProfile = _userProfile.copyWith(
            linkedGenealogyMemberId: fallbackEgo,
          );
        }
      } finally {
        _suppressGenealogyListener = false;
      }
    }

    _spaceInstances.removeWhere((s) => s.type == AppSpace.clan);
    _activeSpaceInstanceIds[AppSpace.clan] = 'clan_default';
    _spaceSettings[AppSpace.clan] = clanDefaults;
    _clanEnabled = false;
    if (_activeSpace == AppSpace.clan) {
      _activeSpace = AppSpace.family;
    }

    final tasksLeft = {for (final t in _tasks) t.id};
    final eventsLeft = {for (final e in _customEvents) e.id};
    final alarms = [
      for (final id in tasksBefore)
        if (!tasksLeft.contains(id)) FamilyHubState._taskAlarmId(id),
      for (final id in eventsBefore)
        if (!eventsLeft.contains(id)) FamilyHubState._eventAlarmId(id),
    ];
    for (final id in alarms) {
      unawaited(alarmService.cancelReminder(id).catchError((Object _) {}));
    }
    if (FamilyHubState._isClanStorageRef(_userProfile.avatarPath)) {
      _userProfile = _userProfile.copyWith(clearAvatar: true);
    }
    for (final entry in _persons.entries.toList()) {
      if (FamilyHubState._isClanStorageRef(entry.value.avatarPath)) {
        _persons[entry.key] = entry.value.copyWith(clearAvatar: true);
      }
    }
    final remainingClanRefs = genealogy.members
        .where((m) =>
            FamilyHubState._isClanStorageRef(m.portraitPath) ||
            FamilyHubState._isClanStorageRef(m.burialPhotoPath))
        .toList();
    if (remainingClanRefs.isNotEmpty) {
      _suppressGenealogyListener = true;
      try {
        for (final m in remainingClanRefs) {
          genealogy.updateMember(m.copyWith(
            clearPortrait: FamilyHubState._isClanStorageRef(m.portraitPath),
            clearBurialPhoto: FamilyHubState._isClanStorageRef(m.burialPhotoPath),
          ));
        }
      } finally {
        _suppressGenealogyListener = false;
      }
    }
    if (clearMediaCache && prevClanId != null && prevClanId.isNotEmpty) {
      final clearCb = onClearSpaceMediaCache;
      if (clearCb != null) {
        clearCb('clan', prevClanId);
      } else {
        final m = mediaService;
        if (m != null) {
          unawaited(m.clearLocalCacheForSpace('clan', prevClanId));
        }
      }
    }
    _changedWithoutSync();
  }

  /// Thông báo cập nhật giao diện & lưu máy sau khi di trú âm thầm (không phát [localChanges]).
  void notifyAfterSilentMigration() => _changedWithoutSync();

  /// Chuyển đổi tên tỉnh/thành cũ (trước 7/2025) sang danh mục 34 tỉnh mới
  /// cho dữ liệu cá nhân, thành viên không gian và cache thời tiết;
  /// tuyệt đối không đụng vào gia phả (`genealogy.members`) hay `clanHometown`.
  bool migrateLegacyProvinces({bool notify = false}) {
    var changed = false;

    if (_userProfile.province.isNotEmpty) {
      final next = VietnamLocationCatalog.migrateProvinceName(
        _userProfile.province,
      );
      if (next != _userProfile.province) {
        _userProfile = _userProfile.copyWith(province: next);
        changed = true;
      }
    }

    for (final id in _persons.keys.toList()) {
      final p = _persons[id]!;
      if (p.province.isEmpty) continue;
      final next = VietnamLocationCatalog.migrateProvinceName(p.province);
      if (next != p.province) {
        _persons[id] = p.copyWith(province: next);
        changed = true;
      }
    }

    var spaceChanged = false;
    for (final sp in AppSpace.values) {
      final cur = _spaceSettings[sp];
      if (cur == null) continue;
      var membersChanged = false;
      final nextMembers = cur.members.map((m) {
        if (m.province.isEmpty) return m;
        final next = VietnamLocationCatalog.migrateProvinceName(m.province);
        if (next != m.province) {
          membersChanged = true;
          return m.copyWith(province: next);
        }
        return m;
      }).toList();
      if (membersChanged) {
        _spaceSettings[sp] = cur.copyWith(members: nextMembers);
        spaceChanged = true;
        changed = true;
      }
    }

    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      var membersChanged = false;
      final nextMembers = inst.settings.members.map((m) {
        if (m.province.isEmpty) return m;
        final next = VietnamLocationCatalog.migrateProvinceName(m.province);
        if (next != m.province) {
          membersChanged = true;
          return m.copyWith(province: next);
        }
        return m;
      }).toList();
      if (membersChanged) {
        _spaceInstances[i] = inst.copyWith(
          settings: inst.settings.copyWith(members: nextMembers),
        );
        spaceChanged = true;
        changed = true;
      }
    }
    if (spaceChanged) {
      _syncActiveSpaceInstance();
    }

    if (_hereProvince != null && _hereProvince!.isNotEmpty) {
      final nextHere =
          VietnamLocationCatalog.migrateProvinceName(_hereProvince!);
      if (nextHere != _hereProvince) {
        _hereProvince = nextHere;
        changed = true;
      }
    }

    if (_provinceWeather.isNotEmpty) {
      for (final entry in _provinceWeather.entries.toList()) {
        final nextKey = VietnamLocationCatalog.migrateProvinceName(entry.key);
        if (nextKey != entry.key) {
          _provinceWeather.remove(entry.key);
          if (nextKey.isNotEmpty && !_provinceWeather.containsKey(nextKey)) {
            _provinceWeather[nextKey] = entry.value;
          }
          changed = true;
        }
      }
    }

    if (notify && changed) {
      _commit();
    }
    return changed;
  }
}
