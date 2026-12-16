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
      final target = pid == null ? null : _persons[pid];
      if (pid == null || target == null || !target.isAlive) {
        return InviteRedemptionResult(
          success: false,
          message: appL10n.inviteRedeemSeniorNoProfile,
        );
      }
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
      selectSpaceInstance(invite.spaceInstanceId);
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
      if (target == null ||
          !target.isAlive ||
          target.lifecycleStatus == PersonLifecycleStatus.claimed) {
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
        : baseProfile.fullName;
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
    _userProfile = baseProfile.copyWith(
      fullName: cleanName,
      phone: requesterPhone.trim(),
      linkedGenealogyMemberId: newPid,
    );
    unawaited(storage.deleteKey(FamilyHubState.demoStorageKey).catchError((Object _) {}));
    selectSpaceInstance(invite.spaceInstanceId);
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
    if (primaryPersonId == duplicatePersonId) return false;
    final inFamily = _spaceInstances.any((s) =>
        s.type == AppSpace.family &&
        s.settings.members.any((m) =>
            m.effectivePersonId == primaryPersonId ||
            m.effectivePersonId == duplicatePersonId));
    final inClan = _spaceInstances.any((s) =>
        s.type == AppSpace.clan &&
        s.settings.members.any((m) =>
            m.effectivePersonId == primaryPersonId ||
            m.effectivePersonId == duplicatePersonId));
    final touchesTree = genealogy.findMember(primaryPersonId) != null ||
        genealogy.findMember(duplicatePersonId) != null;
    if (inFamily && !canManageMembers(AppSpace.family)) return false;
    if (inClan && !canManageMembers(AppSpace.clan)) return false;
    if (touchesTree && !(canEditWholeTree || !hasClan)) return false;
    if (!inFamily &&
        !inClan &&
        !touchesTree &&
        !canManageMembers(activeSpace)) {
      return false;
    }

    final primary = _persons[primaryPersonId];
    final dup = _persons[duplicatePersonId];
    if (primary == null || dup == null) return false;

    // DFS cycle check: reject merging an ancestor with a descendant.
    if (touchesTree) {
      final childrenAdj = <String, Set<String>>{};
      for (final m in genealogy.members) {
        if (m.parentId != null && m.parentId!.isNotEmpty) {
          (childrenAdj[m.parentId!] ??= <String>{}).add(m.id);
        }
        if (m.motherId != null && m.motherId!.isNotEmpty) {
          (childrenAdj[m.motherId!] ??= <String>{}).add(m.id);
        }
        for (final c in m.childrenIds) {
          if (c.isNotEmpty) (childrenAdj[m.id] ??= <String>{}).add(c);
        }
      }
      for (final e in genealogy.edges) {
        if (e.type == 'PARENT_CHILD' &&
            e.from.isNotEmpty &&
            e.to.isNotEmpty) {
          (childrenAdj[e.from] ??= <String>{}).add(e.to);
        }
      }
      bool reaches(String start, String target) {
        final seen = <String>{};
        final stack = <String>[start];
        while (stack.isNotEmpty) {
          final cur = stack.removeLast();
          if (!seen.add(cur)) continue;
          final next = childrenAdj[cur];
          if (next == null) continue;
          if (next.contains(target)) return true;
          stack.addAll(next);
        }
        return false;
      }

      if (reaches(primaryPersonId, duplicatePersonId) ||
          reaches(duplicatePersonId, primaryPersonId)) {
        return false;
      }
    }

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
    // keeping cm_ ID and highest accessLevel (lowest enum index) + merged duties.
    for (var i = 0; i < _spaceInstances.length; i++) {
      final inst = _spaceInstances[i];
      if (!canManageMembers(inst.type)) continue;
      final idxByPid = <String, int>{};
      final nextMembers = <SpaceMember>[];
      for (final m in inst.settings.members) {
        final mappedPid = m.effectivePersonId == duplicatePersonId
            ? primaryPersonId
            : m.effectivePersonId;
        final existingIdx = idxByPid[mappedPid];
        if (existingIdx == null) {
          idxByPid[mappedPid] = nextMembers.length;
          nextMembers.add(mappedPid == primaryPersonId
              ? m.copyWith(
                  personId: primaryPersonId,
                  name: merged.fullName,
                  phone: merged.phone,
                  province: merged.province,
                )
              : m);
          continue;
        }
        if (mappedPid == primaryPersonId) {
          final prev = nextMembers[existingIdx];
          final chooseM = (!prev.id.startsWith('cm_') &&
                  m.id.startsWith('cm_')) ||
              (m.id.startsWith('cm_') == prev.id.startsWith('cm_') &&
                  m.accessLevel.index < prev.accessLevel.index);
          final winner = chooseM ? m : prev;
          final loser = chooseM ? prev : m;
          final higherLevel = m.accessLevel.index < prev.accessLevel.index
              ? m.accessLevel
              : prev.accessLevel;
          final higherRole = m.accessLevel.index < prev.accessLevel.index
              ? m.role
              : prev.role;
          final combinedDuties = <String>{
            ...prev.duties,
            ...m.duties,
          }.toList();
          nextMembers[existingIdx] = SpaceMember(
            id: winner.id,
            personId: primaryPersonId,
            name: merged.fullName,
            relation: winner.relation.isNotEmpty
                ? winner.relation
                : loser.relation,
            note: winner.note.isNotEmpty ? winner.note : loser.note,
            role: higherRole,
            accessLevel: higherLevel,
            phone: merged.phone,
            province: merged.province,
            birthDate: winner.birthDate ?? loser.birthDate,
            duties: combinedDuties,
            branchKey: winner.branchKey.isNotEmpty
                ? winner.branchKey
                : loser.branchKey,
            avatarPath: winner.avatarPath ?? loser.avatarPath,
          );
        }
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
      String? resolvePrimaryRef(String? a, String? b) {
        final raw = (a != null && a.isNotEmpty) ? a : b;
        if (raw == null || raw.isEmpty) return null;
        final mapped = raw == duplicatePersonId ? primaryPersonId : raw;
        return mapped == primaryPersonId ? null : mapped;
      }

      String? rewriteOtherRef(String? v) {
        if (v == null || v.isEmpty) return null;
        return v == duplicatePersonId ? primaryPersonId : v;
      }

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
          final nextParent = resolvePrimaryRef(m.parentId, gmDup.parentId);
          final nextMother = resolvePrimaryRef(m.motherId, gmDup.motherId);
          final nextSpouse = resolvePrimaryRef(m.spouseId, gmDup.spouseId);
          return m.copyWith(
            phone: m.phone.isNotEmpty ? m.phone : gmDup.phone,
            province: m.province.isNotEmpty ? m.province : gmDup.province,
            biography: m.biography.isNotEmpty ? m.biography : gmDup.biography,
            burialPlace:
                m.burialPlace.isNotEmpty ? m.burialPlace : gmDup.burialPlace,
            branch: m.branch.isNotEmpty ? m.branch : gmDup.branch,
            gender: m.gender.isNotEmpty ? m.gender : gmDup.gender,
            traditionalTitle: m.traditionalTitle.isNotEmpty
                ? m.traditionalTitle
                : gmDup.traditionalTitle,
            birthYear: m.birthYear ?? gmDup.birthYear,
            birthDate: m.birthDate ?? gmDup.birthDate,
            parentId: nextParent,
            clearParent: nextParent == null,
            motherId: nextMother,
            clearMother: nextMother == null,
            spouseId: nextSpouse,
            clearSpouse: nextSpouse == null,
            childrenIds: combinedChildren.toList(),
          );
        }
        final nextParent = rewriteOtherRef(m.parentId);
        final nextMother = rewriteOtherRef(m.motherId);
        final nextSpouse = rewriteOtherRef(m.spouseId);
        return m.copyWith(
          parentId: nextParent,
          clearParent: nextParent == null,
          motherId: nextMother,
          clearMother: nextMother == null,
          spouseId: nextSpouse,
          clearSpouse: nextSpouse == null,
          childrenIds: m.childrenIds
              .map((c) => c == duplicatePersonId ? primaryPersonId : c)
              .where((c) => c != m.id)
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

      final canonicalEdgeIndex = <String, int>{};
      final rewrittenEdges = <RelationEdge>[];
      for (final e in genealogy.edges) {
        final from = e.from == duplicatePersonId ? primaryPersonId : e.from;
        final to = e.to == duplicatePersonId ? primaryPersonId : e.to;
        if (from == to) continue;
        final docId = edgeDocId({'from': from, 'to': to, 'type': e.type});
        final existingIdx = canonicalEdgeIndex[docId];
        if (existingIdx == null) {
          canonicalEdgeIndex[docId] = rewrittenEdges.length;
          rewrittenEdges.add(RelationEdge(
            from: from,
            to: to,
            type: e.type,
            status: e.status,
            adopted: e.adopted,
          ));
        } else {
          final prev = rewrittenEdges[existingIdx];
          rewrittenEdges[existingIdx] = RelationEdge(
            from: prev.from,
            to: prev.to,
            type: prev.type,
            status: prev.status.isNotEmpty ? prev.status : e.status,
            adopted: prev.adopted || e.adopted,
          );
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
      genealogy.rebuildChildren();
      _suppressGenealogyListener = false;
    }

    // 3. Rewrite all domain person-ID lists & maps.
    String remapRaw(String id) =>
        id == duplicatePersonId ? primaryPersonId : id;
    String remapPrefixed(String id) {
      if (id == duplicatePersonId) return primaryPersonId;
      if (id == 'gen_$duplicatePersonId') return 'gen_$primaryPersonId';
      return id;
    }

    List<String> remapPrefixedList(List<String> ids) {
      final seen = <String>{};
      final out = <String>[];
      for (final raw in ids) {
        final mapped = remapPrefixed(raw);
        if (seen.add(mapped)) out.add(mapped);
      }
      return out;
    }

    List<String> remapRawList(List<String> ids) {
      final seen = <String>{};
      final out = <String>[];
      for (final raw in ids) {
        final mapped = remapRaw(raw);
        if (seen.add(mapped)) out.add(mapped);
      }
      return out;
    }

    for (var i = 0; i < _tasks.length; i++) {
      final t = _tasks[i];
      final nextIds = remapPrefixedList(t.assigneeIds);
      if (nextIds.length != t.assigneeIds.length ||
          !List.generate(nextIds.length, (k) => nextIds[k] == t.assigneeIds[k])
              .every((eq) => eq)) {
        _tasks[i] = t.copyWith(assigneeIds: nextIds);
      }
    }

    for (var i = 0; i < _medicineDoses.length; i++) {
      final d = _medicineDoses[i];
      if (d.memberIds.any(
          (id) => id == duplicatePersonId || id == 'gen_$duplicatePersonId')) {
        _medicineDoses[i] = d.copyWith(memberIds: remapPrefixedList(d.memberIds));
      }
    }

    for (var i = 0; i < _medicalVisits.length; i++) {
      final v = _medicalVisits[i];
      if (v.personId == duplicatePersonId) {
        _medicalVisits[i] = MedicalVisit(
          id: v.id,
          personId: primaryPersonId,
          personName: merged.fullName,
          date: v.date,
          place: v.place,
          diagnosis: v.diagnosis,
          note: v.note,
          prescriptionPhoto: v.prescriptionPhoto,
          nextVisit: v.nextVisit,
          cost: v.cost,
        );
      }
    }

    for (var i = 0; i < _vitals.length; i++) {
      final v = _vitals[i];
      if (v.personId == duplicatePersonId) {
        _vitals[i] = VitalReading(
          id: v.id,
          personId: primaryPersonId,
          personName: merged.fullName,
          kind: v.kind,
          value: v.value,
          value2: v.value2,
          atIso: v.atIso,
          note: v.note,
        );
      }
    }

    for (var i = 0; i < _vaccines.length; i++) {
      final v = _vaccines[i];
      if (v.memberIds.any(
          (id) => id == duplicatePersonId || id == 'gen_$duplicatePersonId')) {
        _vaccines[i] = v.copyWith(memberIds: remapPrefixedList(v.memberIds));
      }
    }

    for (var i = 0; i < _classSchedules.length; i++) {
      final c = _classSchedules[i];
      if (c.personId == duplicatePersonId || c.driverId == duplicatePersonId) {
        _classSchedules[i] = ClassSchedule(
          id: c.id,
          personId: remapRaw(c.personId),
          personName: c.personId == duplicatePersonId
              ? merged.fullName
              : c.personName,
          subject: c.subject,
          weekdays: c.weekdays,
          time: c.time,
          place: c.place,
          driver: c.driverId == duplicatePersonId ? merged.fullName : c.driver,
          driverId: remapRaw(c.driverId),
          monthlyFee: c.monthlyFee,
        );
      }
    }

    if (_studentProfiles.any((s) => s.personId == duplicatePersonId)) {
      final byPid = <String, StudentProfile>{};
      for (final s in _studentProfiles) {
        final pid = remapRaw(s.personId);
        final prev = byPid[pid];
        if (prev == null) {
          byPid[pid] = pid == s.personId
              ? s
              : StudentProfile(
                  personId: pid,
                  school: s.school,
                  className: s.className,
                  teacherName: s.teacherName,
                  teacherPhone: s.teacherPhone,
                  groupLink: s.groupLink,
                );
        } else {
          final isPrimaryOrig = s.personId == primaryPersonId;
          final a = isPrimaryOrig ? s : prev;
          final b = isPrimaryOrig ? prev : s;
          byPid[pid] = StudentProfile(
            personId: pid,
            school: a.school.isNotEmpty ? a.school : b.school,
            className: a.className.isNotEmpty ? a.className : b.className,
            teacherName:
                a.teacherName.isNotEmpty ? a.teacherName : b.teacherName,
            teacherPhone:
                a.teacherPhone.isNotEmpty ? a.teacherPhone : b.teacherPhone,
            groupLink: a.groupLink.isNotEmpty ? a.groupLink : b.groupLink,
          );
        }
      }
      _studentProfiles
        ..clear()
        ..addAll(byPid.values);
    }

    for (var i = 0; i < _termResults.length; i++) {
      final r = _termResults[i];
      if (r.personId == duplicatePersonId) {
        _termResults[i] = TermResult(
          id: r.id,
          personId: primaryPersonId,
          schoolYear: r.schoolYear,
          term: r.term,
          average: r.average,
          rating: r.rating,
          note: r.note,
          photoPath: r.photoPath,
        );
      }
    }

    for (var i = 0; i < _schoolFees.length; i++) {
      final f = _schoolFees[i];
      if (f.personId == duplicatePersonId) {
        _schoolFees[i] = SchoolFee(
          id: f.id,
          personId: primaryPersonId,
          title: f.title,
          amount: f.amount,
          dueDate: f.dueDate,
          repeat: f.repeat,
          paid: f.paid,
          prevDueDate: f.prevDueDate,
          lastExpenseId: f.lastExpenseId,
          lastPaidOn: f.lastPaidOn,
        );
      }
    }

    for (var i = 0; i < _examSchedules.length; i++) {
      final e = _examSchedules[i];
      if (e.memberIds.any(
          (id) => id == duplicatePersonId || id == 'gen_$duplicatePersonId')) {
        _examSchedules[i] =
            e.copyWith(memberIds: remapPrefixedList(e.memberIds));
      }
    }

    for (var i = 0; i < _scholarshipSubmissions.length; i++) {
      final s = _scholarshipSubmissions[i];
      if (s.personId == duplicatePersonId ||
          s.submittedById == duplicatePersonId) {
        _scholarshipSubmissions[i] = ScholarshipSubmission(
          id: s.id,
          studentName: s.personId == duplicatePersonId
              ? merged.fullName
              : s.studentName,
          personId: remapRaw(s.personId),
          achievement: s.achievement,
          schoolYear: s.schoolYear,
          photoPath: s.photoPath,
          submittedBy: s.submittedById == duplicatePersonId
              ? merged.fullName
              : s.submittedBy,
          submittedAtIso: s.submittedAtIso,
          status: s.status,
          reviewNote: s.reviewNote,
          category: s.category,
          roundId: s.roundId,
          submittedById: remapRaw(s.submittedById),
        );
      }
    }

    for (var i = 0; i < _scholarshipAwards.length; i++) {
      final a = _scholarshipAwards[i];
      if (a.memberIds.any(
          (id) => id == duplicatePersonId || id == 'gen_$duplicatePersonId')) {
        _scholarshipAwards[i] =
            a.copyWith(memberIds: remapPrefixedList(a.memberIds));
      }
    }

    for (var i = 0; i < _claimRequests.length; i++) {
      final r = _claimRequests[i];
      if (r.targetPersonId == duplicatePersonId ||
          r.requesterAccountId == duplicatePersonId) {
        _claimRequests[i] = ProfileClaimRequest(
          id: r.id,
          spaceInstanceId: r.spaceInstanceId,
          spaceType: r.spaceType,
          targetPersonId: remapRaw(r.targetPersonId),
          targetPersonName: r.targetPersonId == duplicatePersonId
              ? merged.fullName
              : r.targetPersonName,
          requesterName: r.requesterName,
          requesterPhone: r.requesterPhone,
          requesterAccountId: remapRaw(r.requesterAccountId),
          matchReason: r.matchReason,
          status: r.status,
          createdAtIso: r.createdAtIso,
        );
      }
    }

    for (var i = 0; i < _treeChanges.length; i++) {
      final t = _treeChanges[i];
      if (t.personId == duplicatePersonId ||
          t.requesterId == duplicatePersonId) {
        _treeChanges[i] = TreeChangeRequest(
          id: t.id,
          personId: remapRaw(t.personId),
          personName:
              t.personId == duplicatePersonId ? merged.fullName : t.personName,
          requesterId: remapRaw(t.requesterId),
          requesterName: t.requesterId == duplicatePersonId
              ? merged.fullName
              : t.requesterName,
          kind: t.kind,
          note: t.note,
          status: t.status,
          createdAtIso: t.createdAtIso,
        );
      }
    }

    if (_eventRsvps.any((r) => r.personId == duplicatePersonId)) {
      final seenRsvp = <String>{};
      final nextRsvps = <EventRsvp>[];
      for (final r in _eventRsvps) {
        final pid = remapRaw(r.personId);
        final key = '${r.eventId}|${r.space.name}|$pid';
        if (!seenRsvp.add(key)) continue;
        nextRsvps.add(pid == r.personId
            ? r
            : EventRsvp(
                id: r.id,
                eventId: r.eventId,
                eventTitle: r.eventTitle,
                space: r.space,
                personId: pid,
                personName: merged.fullName,
                status: r.status,
                adultsCount: r.adultsCount,
                childrenCount: r.childrenCount,
                note: r.note,
                updatedAtIso: r.updatedAtIso,
              ));
      }
      _eventRsvps
        ..clear()
        ..addAll(nextRsvps);
    }

    for (var i = 0; i < _familyMessages.length; i++) {
      final msg = _familyMessages[i];
      final touched = msg.senderPersonId == duplicatePersonId ||
          msg.participantIds.contains(duplicatePersonId) ||
          msg.readByPersonIds.contains(duplicatePersonId) ||
          msg.reactions.values.any((list) => list.contains(duplicatePersonId));
      if (touched) {
        final nextReactions = <String, List<String>>{
          for (final entry in msg.reactions.entries)
            entry.key: remapRawList(entry.value),
        };
        _familyMessages[i] = FamilyMessage(
          id: msg.id,
          channel: msg.channel,
          senderPersonId: remapRaw(msg.senderPersonId),
          senderName: msg.senderPersonId == duplicatePersonId
              ? merged.fullName
              : msg.senderName,
          recipientName: msg.recipientName,
          content: msg.content,
          createdAtIso: msg.createdAtIso,
          timeLabel: msg.timeLabel,
          isPinned: msg.isPinned,
          readByPersonIds: remapRawList(msg.readByPersonIds),
          reactions: nextReactions,
          replyToMessageId: msg.replyToMessageId,
          replyPreviewText: msg.replyPreviewText,
          linkedEventId: msg.linkedEventId,
          detectedExpenseAmount: msg.detectedExpenseAmount,
          detectedExpenseTitle: msg.detectedExpenseTitle,
          convertedToExpense: msg.convertedToExpense,
          convertedToTask: msg.convertedToTask,
          threadRootId: msg.threadRootId,
          participantIds: remapRawList(msg.participantIds),
        );
      }
    }

    final dupDiet = _dietTags.remove(duplicatePersonId);
    if (dupDiet != null && dupDiet.isNotEmpty) {
      _dietTags[primaryPersonId] = <String>{
        ...?_dietTags[primaryPersonId],
        ...dupDiet,
      }.toList();
    }

    final dupLastContact = _careLastContactedIso.remove(duplicatePersonId);
    if (dupLastContact != null) {
      final prev = _careLastContactedIso[primaryPersonId];
      if (prev == null || dupLastContact.compareTo(prev) > 0) {
        _careLastContactedIso[primaryPersonId] = dupLastContact;
      }
    }

    final dupSnooze = _careSnoozedUntilIso.remove(duplicatePersonId);
    if (dupSnooze != null) {
      final prev = _careSnoozedUntilIso[primaryPersonId];
      if (prev == null || dupSnooze.compareTo(prev) > 0) {
        _careSnoozedUntilIso[primaryPersonId] = dupSnooze;
      }
    }

    if (_careMutedPersonIds.remove(duplicatePersonId)) {
      _careMutedPersonIds.add(primaryPersonId);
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
