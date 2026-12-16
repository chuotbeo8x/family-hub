part of '../app_state.dart';

/// Mời người vào không gian, ghép máy người cao tuổi bằng mã QR, nhận và gộp hồ sơ.
extension FamilyHubInvites on FamilyHubState {
  // ==================== INVITES, SENIOR QR PAIRING, CLAIM & MERGE ====================
  String _generateInviteCode(String prefix) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final used = {for (final i in _spaceInvites) i.code};
    while (true) {
      final buf = StringBuffer('$prefix-');
      for (var i = 0; i < 4; i++) {
        buf.write(chars[FamilyHubState._fundIdRandom.nextInt(chars.length)]);
      }
      final code = buf.toString();
      if (!used.contains(code)) return code;
    }
  }

  SpaceInvite? createSpaceInvite({
    required AppSpace space,
    String? targetPersonId,
    String? targetPersonName,
    SpaceAccessLevel presetAccessLevel = SpaceAccessLevel.member,
    bool isSeniorPairing = false,
    int validDays = 7,
    int? maxUses,
  }) {
    if (!canManageMembers(space)) return null;
    final effectiveLevel =
        isSeniorPairing ? SpaceAccessLevel.viewer : presetAccessLevel;
    if ((effectiveLevel == SpaceAccessLevel.admin ||
            effectiveLevel == SpaceAccessLevel.manager) &&
        !canAssignRoles(space)) {
      return null;
    }
    final now = hubNow();
    final prefix =
        isSeniorPairing ? 'SR' : (space == AppSpace.clan ? 'CL' : 'FH');
    final code = _generateInviteCode(prefix);
    final invite = SpaceInvite(
      id: _newUniqueId('inv', _spaceInvites.map((i) => i.id)),
      spaceInstanceId: activeSpaceInstanceId(space),
      spaceType: space,
      spaceName: spaceTitleFor(space),
      code: code,
      targetPersonId: targetPersonId,
      targetPersonName: targetPersonName,
      presetAccessLevel: effectiveLevel,
      isSeniorPairing: isSeniorPairing,
      createdByName: actingDisplayName,
      createdAtIso: now.toIso8601String(),
      expiresAtIso: (isSeniorPairing
              ? now.add(const Duration(minutes: 30))
              : now.add(Duration(days: validDays)))
          .toIso8601String(),
      maxUses: maxUses ?? (targetPersonId != null || isSeniorPairing ? 1 : 25),
    );
    _spaceInvites.insert(0, invite);

    if (targetPersonId != null && targetPersonId.isNotEmpty) {
      final p = _persons[targetPersonId];
      if (p != null && p.lifecycleStatus == PersonLifecycleStatus.managed) {
        _persons[targetPersonId] =
            p.copyWith(lifecycleStatus: PersonLifecycleStatus.invited);
      }
    }
    _commit();
    return invite;
  }

  void revokeSpaceInvite(String inviteId) {
    final idx = _spaceInvites.indexWhere((i) => i.id == inviteId);
    if (idx == -1) return;
    if (!canManageMembers(_spaceInvites[idx].spaceType)) return;
    _spaceInvites[idx] = _spaceInvites[idx].copyWith(revoked: true);
    _commit();
  }

  SpaceInvite? findInviteByCode(String rawCode) {
    final normalized = rawCode.trim().toUpperCase().replaceAll(' ', '');
    if (normalized.isEmpty) return null;
    for (final inv in _spaceInvites) {
      if (inv.code.toUpperCase() == normalized) return inv;
    }
    return null;
  }

  /// Someone who has not set up the app yet (first run or "xem thử").
  bool get isNewUser =>
      !_authAccount.onboardingCompleted || _authAccount.isExploreMode;

  InviteRedemptionResult redeemInviteCode({
    required String code,
    required String requesterName,
    String requesterPhone = '',
    bool requesterPhoneVerified = false,
    String? selectedTargetPersonId,
  }) {
    final newUser = isNewUser;
    final baseProfile = newUser ? FamilyHubState.blankProfile : _userProfile;
    final invite = findInviteByCode(code);
    if (invite == null) {
      return InviteRedemptionResult(
        success: false,
        message: appL10n.inviteRedeemNotFound,
      );
    }
    if (!invite.isValidAt(hubNow())) {
      return InviteRedemptionResult(
        success: false,
        message: appL10n.inviteRedeemExpired,
      );
    }

    final idx = _spaceInvites.indexWhere((i) => i.id == invite.id);
    void consumeInvite() {
      // Joining a clan by code is how a clan becomes visible (DEC-001/003).
      if (invite.spaceType == AppSpace.clan) _clanEnabled = true;
      if (idx != -1) {
        _spaceInvites[idx] =
            _spaceInvites[idx].copyWith(usedCount: invite.usedCount + 1);
      }
    }

    // 1. Senior Companion QR Pairing (passwordless elderly setup!)
    if (invite.isSeniorPairing) {
      final pid = invite.targetPersonId;
      if (pid == null || !_persons.containsKey(pid)) {
        return InviteRedemptionResult(
          success: false,
          message: appL10n.inviteRedeemSeniorNoProfile,
        );
      }
      final target = _persons[pid]!;
      consumeInvite();
      _authAccount = AuthAccount(
        id: 'acc_senior_$pid',
        provider: AuthProviderType.seniorQr,
        phone: target.phone,
        displayName: target.fullName,
        isVerified: true,
        claimedPersonId: pid,
        onboardingCompleted: true,
        isExploreMode: false,
        lastLoginAtIso: hubNow().toIso8601String(),
      );
      _userProfile = baseProfile.copyWith(
        fullName: target.fullName,
        nickname:
            target.nickname.isNotEmpty ? target.nickname : target.fullName,
        phone: target.phone,
        linkedGenealogyMemberId: pid,
      );
      syncPersonFields(
        personId: pid,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
      _isSeniorMode = true;
      _appSettings = _appSettings.copyWith(launchInSeniorMode: true);
      unawaited(storage.deleteKey(FamilyHubState.demoStorageKey).catchError((Object _) {}));
      _commit();
      return InviteRedemptionResult(
        success: true,
        enteredSeniorMode: true,
        linkedPersonId: pid,
        message:
            appL10n.inviteRedeemSeniorPaired(target.fullName),
      );
    }

    // 2. Direct 1-1 Invite bound to a specific PersonRecord
    if (invite.isDirectInvite) {
      final pid = invite.targetPersonId!;
      final target = _persons[pid];
      if (target == null || !target.isAlive) {
        return InviteRedemptionResult(
          success: false,
          message: appL10n.inviteRedeemTargetMissing,
        );
      }
      consumeInvite();
      _authAccount = _authAccount.copyWith(
        displayName: target.fullName,
        phone: requesterPhone.trim().isNotEmpty
            ? requesterPhone.trim()
            : target.phone,
        claimedPersonId: pid,
        onboardingCompleted: true,
        isExploreMode: false,
        lastLoginAtIso: hubNow().toIso8601String(),
      );
      _userProfile = baseProfile.copyWith(
        fullName: target.fullName,
        phone: requesterPhone.trim().isNotEmpty
            ? requesterPhone.trim()
            : target.phone,
        linkedGenealogyMemberId: pid,
      );
      if (genealogy.findMember(pid) != null) {
        _suppressGenealogyListener = true;
        genealogy.setEgoMember(pid);
        _suppressGenealogyListener = false;
      }
      syncPersonFields(
        personId: pid,
        phone: requesterPhone.trim().isNotEmpty ? requesterPhone.trim() : null,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: _authAccount.id,
      );
      unawaited(storage.deleteKey(FamilyHubState.demoStorageKey).catchError((Object _) {}));
      selectSpaceInstance(invite.spaceInstanceId);
      return InviteRedemptionResult(
        success: true,
        linkedPersonId: pid,
        message:
            appL10n.inviteRedeemLinked(target.fullName, invite.spaceName),
      );
    }

    // 3. Group Invite: auto-match by verified phone first
    final normPhone = normalizePhoneNumber(requesterPhone);
    if (requesterPhoneVerified && normPhone.isNotEmpty) {
      final phoneMatch = _persons.values.where((p) =>
          p.isAlive &&
          p.lifecycleStatus != PersonLifecycleStatus.claimed &&
          p.normalizedPhone == normPhone);
      if (phoneMatch.isNotEmpty) {
        final target = phoneMatch.first;
        consumeInvite();
        _authAccount = _authAccount.copyWith(
          displayName: target.fullName,
          phone: requesterPhone.trim(),
          isVerified: true,
          claimedPersonId: target.id,
          onboardingCompleted: true,
          isExploreMode: false,
        );
        _userProfile = baseProfile.copyWith(
          fullName: target.fullName,
          phone: requesterPhone.trim(),
          linkedGenealogyMemberId: target.id,
        );
        syncPersonFields(
          personId: target.id,
          lifecycleStatus: PersonLifecycleStatus.claimed,
          claimedByAccountId: _authAccount.id,
        );
        unawaited(storage.deleteKey(FamilyHubState.demoStorageKey).catchError((Object _) {}));
        selectSpaceInstance(invite.spaceInstanceId);
        return InviteRedemptionResult(
          success: true,
          linkedPersonId: target.id,
          message:
              appL10n.inviteRedeemPhoneMatched(target.fullName),
        );
      }
    }

    // 4. Group Invite: name/selected shadow profile -> requires Admin / Clan Head approval
    PersonRecord? shadowCandidate;
    if (selectedTargetPersonId != null && selectedTargetPersonId.isNotEmpty) {
      final picked = _persons[selectedTargetPersonId];
      if (picked != null &&
          picked.isAlive &&
          picked.lifecycleStatus != PersonLifecycleStatus.claimed) {
        shadowCandidate = picked;
      }
    } else {
      final dups = findPotentialDuplicatePersons(
        name: requesterName,
        phone: requesterPhone,
      ).where((p) =>
          p.isAlive && p.lifecycleStatus != PersonLifecycleStatus.claimed);
      if (dups.isNotEmpty) shadowCandidate = dups.first;
    }

    if (shadowCandidate != null) {
      consumeInvite();
      final req = ProfileClaimRequest(
        id: _newUniqueId('claim', _claimRequests.map((c) => c.id)),
        spaceInstanceId: invite.spaceInstanceId,
        spaceType: invite.spaceType,
        targetPersonId: shadowCandidate.id,
        targetPersonName: shadowCandidate.fullName,
        requesterName: requesterName.trim(),
        requesterPhone: requesterPhone.trim(),
        requesterAccountId: _authAccount.id,
        matchReason:
            appL10n.claimMatchInSpace(
                shadowCandidate.fullName, invite.spaceName),
        status: ClaimRequestStatus.pending,
        createdAtIso: hubNow().toIso8601String(),
      );
      _claimRequests.insert(0, req);
      _authAccount = _authAccount.copyWith(
        onboardingCompleted: true,
        isExploreMode: false,
      );
      unawaited(storage.deleteKey(FamilyHubState.demoStorageKey).catchError((Object _) {}));
      _commit();
      return InviteRedemptionResult(
        success: true,
        pendingApproval: true,
        linkedPersonId: shadowCandidate.id,
        claimRequestId: req.id,
        message:
            appL10n.inviteRedeemClaimSent(shadowCandidate.fullName),
      );
    }

    // 5. No shadow match. If I already have my own profile (my own family),
    // keep it and link that same person into the new space (DEC-003).
    consumeInvite();
    final mine = myPersonId;
    if (mine.isNotEmpty && _persons.containsKey(mine)) {
      _authAccount = _authAccount.copyWith(
        onboardingCompleted: true,
        isExploreMode: false,
      );
      final me = _persons[mine]!;
      final already = spaceSettings(invite.spaceType)
          .members
          .any((m) => m.effectivePersonId == mine);
      if (!already) {
        _addSpaceMemberInternal(
          invite.spaceType,
          SpaceMember(
            id: _newUniqueId(
              'mem_join',
              spaceSettings(invite.spaceType).members.map((m) => m.id),
            ),
            personId: mine,
            name: me.fullName,
            relation: 'Thành viên',
            role: invite.presetAccessLevel.shortLabelFor(invite.spaceType),
            accessLevel: invite.presetAccessLevel,
            phone: me.phone,
          ),
        );
      }
      unawaited(storage.deleteKey(FamilyHubState.demoStorageKey).catchError((Object _) {}));
      selectSpaceInstance(invite.spaceInstanceId);
      return InviteRedemptionResult(
        success: true,
        linkedPersonId: mine,
        message: appL10n.inviteRedeemJoinedOwn(invite.spaceName),
      );
    }
    final newPid = _newUniqueId('p_join', _persons.keys);
    final cleanName = requesterName.trim().isNotEmpty
        ? requesterName.trim()
        : _userProfile.fullName;
    _persons[newPid] = PersonRecord(
      id: newPid,
      fullName: cleanName,
      phone: requesterPhone.trim(),
      isAlive: true,
      lifecycleStatus: PersonLifecycleStatus.claimed,
      claimedByAccountId: _authAccount.id,
    );
    _addSpaceMemberInternal(
      invite.spaceType,
      SpaceMember(
        id: _newUniqueId(
          'mem_join',
          spaceSettings(invite.spaceType).members.map((m) => m.id),
        ),
        personId: newPid,
        name: cleanName,
        relation: 'Thành viên',
        role: invite.presetAccessLevel.shortLabelFor(invite.spaceType),
        accessLevel: invite.presetAccessLevel,
        phone: requesterPhone.trim(),
      ),
    );
    _authAccount = _authAccount.copyWith(
      displayName: cleanName,
      phone: requesterPhone.trim(),
      claimedPersonId: newPid,
      onboardingCompleted: true,
      isExploreMode: false,
    );
    unawaited(storage.deleteKey(FamilyHubState.demoStorageKey).catchError((Object _) {}));
    _commit();
    return InviteRedemptionResult(
      success: true,
      linkedPersonId: newPid,
      message: appL10n.inviteRedeemJoinedNew(invite.spaceName, cleanName),
    );
  }

  void approveClaimRequest(String requestId) {
    final idx = _claimRequests.indexWhere((c) => c.id == requestId);
    if (idx == -1) return;
    final req = _claimRequests[idx];
    if (!canReviewClaim(req)) return;
    _claimRequests[idx] = req.copyWith(status: ClaimRequestStatus.approved);
    syncPersonFields(
      personId: req.targetPersonId,
      phone: req.requesterPhone.isNotEmpty ? req.requesterPhone : null,
      lifecycleStatus: PersonLifecycleStatus.claimed,
      claimedByAccountId: req.requesterAccountId,
    );
    logVaultAudit(
      appL10n.auditClaimApproved(req.targetPersonName, req.requesterName),
    );
    _commit();
  }

  void rejectClaimRequest(String requestId) {
    final idx = _claimRequests.indexWhere((c) => c.id == requestId);
    if (idx == -1) return;
    final req = _claimRequests[idx];
    if (!canReviewClaim(req)) return;
    _claimRequests[idx] = req.copyWith(status: ClaimRequestStatus.rejected);
    final targetPerson = _persons[req.targetPersonId];
    if (targetPerson != null &&
        targetPerson.claimedByAccountId == req.requesterAccountId) {
      _persons[req.targetPersonId] = targetPerson.copyWith(
        lifecycleStatus: targetPerson.isAlive
            ? PersonLifecycleStatus.managed
            : PersonLifecycleStatus.deceased,
        clearClaimedAccount: true,
      );
    }
    final myAccountIds = <String>{
      _authAccount.id,
      if ((_authAccount.cloudUid ?? '').isNotEmpty) _authAccount.cloudUid!,
    };
    if (myAccountIds.contains(req.requesterAccountId)) {
      final fallbackPid = _authAccount.cloudClanPersonId ?? '';
      if (_userProfile.linkedGenealogyMemberId == req.targetPersonId) {
        _userProfile = _userProfile.copyWith(
          linkedGenealogyMemberId: fallbackPid,
        );
      }
      if (genealogy.egoMemberId == req.targetPersonId) {
        _suppressGenealogyListener = true;
        try {
          genealogy.loadFromJson({
            ...genealogy.toJson(),
            'egoMemberId': fallbackPid,
          });
        } finally {
          _suppressGenealogyListener = false;
        }
      }
    }
    _commit();
  }

  /// Merges [duplicatePersonId] into [primaryPersonId], preserving graph edges,
  /// richer contact/biographical info, and task/member references with zero data loss.
  bool mergeDuplicatePersons({
    required String primaryPersonId,
    required String duplicatePersonId,
  }) {
    if (!canManageMembers(AppSpace.family) && !canManageMembers(AppSpace.clan)) {
      return false;
    }
    if ((genealogy.findMember(primaryPersonId) != null ||
            genealogy.findMember(duplicatePersonId) != null) &&
        !(canEditWholeTree || !hasClan)) {
      return false;
    }
    if (primaryPersonId == duplicatePersonId) return false;
    final primary = _persons[primaryPersonId];
    final dup = _persons[duplicatePersonId];
    if (primary == null || dup == null) return false;

    final merged = primary.copyWith(
      phone: primary.phone.isNotEmpty ? primary.phone : dup.phone,
      province: primary.province.isNotEmpty ? primary.province : dup.province,
      birthDate: primary.birthDate ?? dup.birthDate,
      birthYear: primary.birthYear ?? dup.birthYear,
      gender:
          primary.gender != PersonGender.other ? primary.gender : dup.gender,
      lifecycleStatus:
          primary.lifecycleStatus == PersonLifecycleStatus.claimed ||
                  dup.lifecycleStatus == PersonLifecycleStatus.claimed
              ? PersonLifecycleStatus.claimed
              : primary.lifecycleStatus,
      claimedByAccountId: primary.claimedByAccountId ?? dup.claimedByAccountId,
    );
    _persons[primaryPersonId] = merged;
    _persons.remove(duplicatePersonId);

    // 1. Rewrite SpaceMember personIds & deduplicate within each SpaceInstance
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      final seenPids = <String>{};
      final nextMembers = <SpaceMember>[];
      for (final m in inst.settings.members) {
        final mappedPid = m.effectivePersonId == duplicatePersonId
            ? primaryPersonId
            : m.effectivePersonId;
        if (!seenPids.add(mappedPid)) continue;
        nextMembers.add(mappedPid == primaryPersonId
            ? m.copyWith(
                personId: primaryPersonId,
                name: merged.fullName,
                phone: merged.phone,
                province: merged.province,
              )
            : m);
      }
      final nextSettings = inst.settings.copyWith(members: nextMembers);
      _spaceInstances[i] = inst.copyWith(settings: nextSettings);
      if (_activeSpaceInstanceIds[inst.type] == inst.id) {
        _spaceSettings[inst.type] = nextSettings;
      }
    }

    // 2. Rewrite Genealogy nodes & edges cleanly without self-loops
    final gmPrimary = genealogy.findMember(primaryPersonId);
    final gmDup = genealogy.findMember(duplicatePersonId);
    if (gmDup != null) {
      final combinedChildren = <String>{
        if (gmPrimary != null) ...gmPrimary.childrenIds,
        ...gmDup.childrenIds,
      }
        ..remove(primaryPersonId)
        ..remove(duplicatePersonId);
      final baseMembers = genealogy.members
          .where((m) => m.id != duplicatePersonId)
          .toList();
      final rewrittenMembers = baseMembers.map((m) {
        if (m.id == primaryPersonId) {
          return m.copyWith(
            phone: m.phone.isNotEmpty ? m.phone : gmDup.phone,
            province: m.province.isNotEmpty ? m.province : gmDup.province,
            biography: m.biography.isNotEmpty ? m.biography : gmDup.biography,
            burialPlace:
                m.burialPlace.isNotEmpty ? m.burialPlace : gmDup.burialPlace,
            parentId: m.parentId ??
                (gmDup.parentId == primaryPersonId ? null : gmDup.parentId),
            motherId: m.motherId ??
                (gmDup.motherId == primaryPersonId ? null : gmDup.motherId),
            spouseId: m.spouseId ??
                (gmDup.spouseId == primaryPersonId ? null : gmDup.spouseId),
            childrenIds: combinedChildren.toList(),
          );
        }
        return m.copyWith(
          parentId:
              m.parentId == duplicatePersonId ? primaryPersonId : m.parentId,
          motherId:
              m.motherId == duplicatePersonId ? primaryPersonId : m.motherId,
          spouseId:
              m.spouseId == duplicatePersonId ? primaryPersonId : m.spouseId,
          childrenIds: m.childrenIds
              .map((c) => c == duplicatePersonId ? primaryPersonId : c)
              .toSet()
              .toList(),
        );
      }).toList();
      if (gmPrimary == null) {
        final rawDup = gmDup.toJson()
          ..['id'] = primaryPersonId
          ..['name'] = merged.fullName;
        if (merged.phone.isNotEmpty) rawDup['phone'] = merged.phone;
        if (merged.province.isNotEmpty) rawDup['province'] = merged.province;
        if (gmDup.parentId == primaryPersonId) rawDup.remove('parentId');
        if (gmDup.motherId == primaryPersonId) rawDup.remove('motherId');
        if (gmDup.spouseId == primaryPersonId) rawDup.remove('spouseId');
        rawDup['childrenIds'] = combinedChildren.toList();
        rewrittenMembers.add(ClanMember.fromJson(rawDup));
      }

      final seenEdgeKeys = <String>{};
      final rewrittenEdges = <RelationEdge>[];
      for (final e in genealogy.edges) {
        final from = e.from == duplicatePersonId ? primaryPersonId : e.from;
        final to = e.to == duplicatePersonId ? primaryPersonId : e.to;
        if (from == to) continue;
        final key = '$from|$to|${e.type}';
        if (seenEdgeKeys.add(key)) {
          rewrittenEdges.add(RelationEdge(from: from, to: to, type: e.type));
        }
      }
      final existingHistory =
          genealogy.history.reversed.map((h) => h.toJson()).toList();
      _suppressGenealogyListener = true;
      genealogy.loadFromJson({
        'egoMemberId': genealogy.egoMemberId == duplicatePersonId
            ? primaryPersonId
            : genealogy.egoMemberId,
        'members': rewrittenMembers.map((e) => e.toJson()).toList(),
        'edges': rewrittenEdges.map((e) => e.toJson()).toList(),
        if (existingHistory.isNotEmpty) 'history': existingHistory,
      });
      _suppressGenealogyListener = false;
    }

    if (_userProfile.linkedGenealogyMemberId == duplicatePersonId) {
      _userProfile =
          _userProfile.copyWith(linkedGenealogyMemberId: primaryPersonId);
    }
    if (_authAccount.claimedPersonId == duplicatePersonId) {
      _authAccount = _authAccount.copyWith(claimedPersonId: primaryPersonId);
    }

    logVaultAudit(
      appL10n.auditProfilesMerged(
          dup.fullName, duplicatePersonId, merged.fullName, primaryPersonId),
    );
    _commit();
    return true;
  }

  /// Safe 2-step Admin / Clan Head transfer guaranteeing at least 1 admin remains.
  bool transferSpaceAdmin({
    required AppSpace space,
    required String fromMemberId,
    required String toMemberId,
  }) {
    if (!canAssignRoles(space)) return false;
    if (fromMemberId == toMemberId) return false;
    final current = spaceSettings(space);
    final toMember =
        current.members.where((m) => m.id == toMemberId).firstOrNull;
    final fromMember =
        current.members.where((m) => m.id == fromMemberId).firstOrNull;
    if (toMember == null ||
        fromMember == null ||
        fromMember.accessLevel != SpaceAccessLevel.admin) {
      return false;
    }

    final isCloudForSpace = space == AppSpace.family
        ? isCloudBound
        : (space == AppSpace.clan ? isClanCloudBound : false);

    String? newHeadName;
    final nextMembers = current.members.map((m) {
      if (m.id == toMemberId) {
        newHeadName = m.name;
        return m.copyWith(
          accessLevel: SpaceAccessLevel.admin,
          role: space == AppSpace.clan ? 'Quản trị' : 'Quản trị',
        );
      }
      if (m.id == fromMemberId && !isCloudForSpace) {
        return m.copyWith(
          accessLevel: space == AppSpace.clan
              ? SpaceAccessLevel.manager
              : SpaceAccessLevel.member,
          role: space == AppSpace.clan ? 'Ban quản trị' : 'Thành viên',
        );
      }
      return m;
    }).toList();

    _spaceSettings[space] = current.copyWith(
      members: nextMembers,
      clanHeadName: space == AppSpace.clan && newHeadName != null
          ? newHeadName
          : current.clanHeadName,
    );
    _syncActiveSpaceInstance();
    logVaultAudit(
      appL10n.auditAdminTransferred(newHeadName ?? toMemberId),
    );
    _commit();
    return true;
  }
}
