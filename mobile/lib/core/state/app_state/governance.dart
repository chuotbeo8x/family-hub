part of '../app_state.dart';

/// Vai trò, quyền và xác định thành viên; gộp nhánh họ.
extension FamilyHubGovernance on FamilyHubState {
  String? get actingMemberId => _actingMemberId;

  void setActingMember(String? memberId) {
    // Đã gắn tài khoản trên server: người dùng máy là chủ tài khoản.
    if (isAnyCloudBound) return;
    _actingMemberId = memberId;
    _commit();
  }

  SpaceMember? _findSpaceMemberById(String id) {
    for (final space in AppSpace.values) {
      for (final m in spaceSettings(space).members) {
        if (m.id == id) return m;
      }
    }
    return null;
  }

  SpaceMember? actingMemberForSpace([AppSpace? space]) {
    final target = space ?? activeSpace;
    if (target == AppSpace.personal) return null;
    final members = spaceSettings(target).members;
    if (target == AppSpace.family && isCloudBound) {
      // Gắn tài khoản trên server: chính là người của tài khoản đó.
      final me = myPersonId;
      for (final m in members) {
        if (m.effectivePersonId == me) return m;
      }
      return null;
    }
    if (target == AppSpace.clan && isClanCloudBound) {
      final uid = _authAccount.cloudUid;
      final cmId = (uid != null && uid.isNotEmpty) ? 'cm_$uid' : null;
      final me = myClanPersonId;
      for (final m in members) {
        if (cmId != null && m.id == cmId) return m;
      }
      for (final m in members) {
        if (me.isNotEmpty && m.effectivePersonId == me) return m;
      }
      return null;
    }
    if (_actingMemberId != null) {
      for (final m in members) {
        if (m.id == _actingMemberId) return m;
      }
      final other = _findSpaceMemberById(_actingMemberId!);
      if (other != null) {
        if (other.effectivePersonId.isNotEmpty) {
          for (final m in members) {
            if (m.effectivePersonId == other.effectivePersonId) return m;
          }
        }
        for (final m in members) {
          if (m.name.toLowerCase() == other.name.toLowerCase()) return m;
        }
        // Không tự động nâng quyền từ không gian khác sang không gian chưa gia nhập.
        return SpaceMember(
          id: other.id,
          personId: other.personId,
          name: other.name,
          relation: other.relation,
          role: SpaceAccessLevel.viewer.labelFor(target),
          accessLevel: SpaceAccessLevel.viewer,
          phone: other.phone,
        );
      }
    }
    for (final m in members) {
      if (m.name.toLowerCase() == _userProfile.fullName.toLowerCase()) {
        return m;
      }
    }
    if (_actingMemberId == null) {
      for (final m in members) {
        if (m.accessLevel == SpaceAccessLevel.admin) return m;
      }
    }
    return null;
  }

  /// Name for the greeting: whoever is using the phone now ("Ai đang
  /// dùng máy"), as they are called at home ("Bà Hoa", "Hùng").
  String get greetingName {
    if (_actingMemberId == null) return _userProfile.nickname;
    final parts = actingDisplayName.trim().split(RegExp(r'\s+'));
    if (parts.length <= 1) return actingDisplayName;
    const titles = {
      'ông',
      'bà',
      'bố',
      'mẹ',
      'bé',
      'cô',
      'chú',
      'bác',
      'anh',
      'chị',
      'em',
      'cụ',
      'dì',
      'cậu',
      'thím',
      'mợ'
    };
    return titles.contains(parts.first.toLowerCase())
        ? '${parts.first} ${parts.last}'
        : parts.last;
  }

  String get actingDisplayName {
    if (_actingMemberId == null) return _userProfile.fullName;
    final found = _findSpaceMemberById(_actingMemberId!);
    return found?.name ?? _userProfile.fullName;
  }

  bool get isPreviewingOtherMember => _actingMemberId != null;

  SpaceAccessLevel currentAccessLevel([AppSpace? space]) {
    final target = space ?? activeSpace;
    if (target == AppSpace.personal) return SpaceAccessLevel.admin;
    if (target == AppSpace.family && isCloudBound) return cloudAccessLevel;
    if (target == AppSpace.clan && isClanCloudBound) {
      return FamilyHubState.clanAccessLevelOfCloud(_authAccount.cloudClanLevel);
    }
    final member = actingMemberForSpace(target);
    if (member != null) return member.accessLevel;
    return _actingMemberId == null
        ? SpaceAccessLevel.admin
        : SpaceAccessLevel.viewer;
  }

  bool canManageSpace([AppSpace? space]) =>
      currentAccessLevel(space) == SpaceAccessLevel.admin;

  /// Only admins change access levels and hand out duties.
  bool canAssignRoles([AppSpace? space]) =>
      currentAccessLevel(space) == SpaceAccessLevel.admin;

  bool get _isClanAdmin =>
      currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.admin;

  /// The clan duty is the acting person's (admins hold every duty).
  bool hasClanDuty(ClanDuty d) {
    if (_isClanAdmin) return true;
    if (currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.viewer) {
      return false;
    }
    if (isClanCloudBound) {
      return _authAccount.cloudClanDuties.contains(d.name);
    }
    return actingMemberForSpace(AppSpace.clan)?.hasDuty(d) ?? false;
  }

  /// Clan members holding a duty (admins excluded: they hold all anyway).
  List<SpaceMember> clanDutyHolders(ClanDuty d) => spaceSettings(AppSpace.clan)
      .members
      .where((m) => m.accessLevel != SpaceAccessLevel.viewer && m.hasDuty(d))
      .toList();

  /// Give or take a clan duty (admins only).
  bool setClanDuty(String memberId, ClanDuty d, bool on) {
    if (!canAssignRoles(AppSpace.clan)) return false;
    final m = spaceSettings(AppSpace.clan)
        .members
        .where((x) => x.id == memberId)
        .firstOrNull;
    if (m == null ||
        m.hasDuty(d) == on ||
        (on && m.accessLevel == SpaceAccessLevel.viewer)) {
      return false;
    }
    final next = [...m.duties.where((x) => x != d.name), if (on) d.name];
    return updateSpaceMember(AppSpace.clan, m.copyWith(duties: next));
  }

  /// Branch of a person: from the family tree, else the member note
  /// ("Chi 2").
  String clanBranchOf(String personId) {
    final b = genealogy.findMember(personId)?.branch.trim() ?? '';
    if (b.isNotEmpty) return b;
    for (final m in spaceSettings(AppSpace.clan).members) {
      if (m.effectivePersonId == personId || m.id == personId) {
        final n = RegExp(r'Chi\s*\d+', caseSensitive: false).firstMatch(m.note);
        if (n != null) return n.group(0)!;
      }
    }
    return '';
  }

  /// Branch the acting person edits as a branch editor.
  String get myClanBranch {
    if (isClanCloudBound) return _authAccount.cloudClanBranchKey;
    final m = actingMemberForSpace(AppSpace.clan);
    if (m == null) return '';
    return clanBranchOf(m.effectivePersonId);
  }

  /// Admins and the genealogy secretary edit anyone; a branch editor only
  /// people of their own branch.
  bool canEditTreePerson(String personId) {
    if (hasClanDuty(ClanDuty.secretary)) return true;
    if (currentAccessLevel(AppSpace.clan) != SpaceAccessLevel.manager)
      return false;
    final mine = myClanBranch;
    final theirs = clanBranchOf(personId);
    return mine.isNotEmpty &&
        theirs.isNotEmpty &&
        FamilyHubState._normBranch(mine) == FamilyHubState._normBranch(theirs);
  }

  bool canReviewTreeChange(TreeChangeRequest r) =>
      canEditTreePerson(r.personId);

  /// Claims of a family profile go to the family admins; local clan ones to
  /// whoever edits that person's branch; cloud clan ones require admin so
  /// server-side `setMemberPersonId` can be committed.
  bool canReviewClaim(ProfileClaimRequest r) => r.spaceType == AppSpace.clan
      ? (isClanCloudBound
          ? canAssignRoles(AppSpace.clan)
          : canEditTreePerson(r.targetPersonId))
      : canManageMembers(r.spaceType);

  bool canManageMembers([AppSpace? space]) {
    final lvl = currentAccessLevel(space);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  bool canEditFinance([AppSpace? space]) {
    final target = space ?? activeSpace;
    if (target == AppSpace.clan) return hasClanDuty(ClanDuty.treasurer);
    if (target == AppSpace.family && isSeniorAccount) return false;
    final lvl = currentAccessLevel(target);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  bool canManageVaultBreakGlass([AppSpace? space]) {
    final target = space ?? activeSpace;
    if (target != AppSpace.family) return false;
    if (isPreviewingOtherMember) return false;
    final lvl = currentAccessLevel(AppSpace.family);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  bool _isValidEmergencyGrantForActor([DateTime? now]) {
    final at = now ?? hubNow();
    if (!_emergencyGrant.isValidAt(at)) return false;
    final grantedPid = _emergencyGrant.grantedToPersonId.trim();
    if (grantedPid.isNotEmpty) {
      final actorPid = actorPersonIdFor(AppSpace.family);
      return actorPid.isNotEmpty && actorPid == grantedPid;
    }
    final granted = FamilyHubState._normalizeDelegateName(_emergencyGrant.grantedToName);
    if (granted.isEmpty) return false;
    final actor = FamilyHubState._normalizeDelegateName(actingDisplayName);
    return actor.isNotEmpty && actor == granted;
  }

  bool canAccessSharedVault([AppSpace? space]) {
    final target = space ?? activeSpace;
    if (target == AppSpace.personal) return true;
    final lvl = currentAccessLevel(target);
    if (lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager) {
      return true;
    }
    return target == AppSpace.family && _isValidEmergencyGrantForActor();
  }

  bool canEditVault([AppSpace? space]) {
    final target = space ?? activeSpace;
    if (target == AppSpace.personal) return true;
    if (target == AppSpace.family && isSeniorAccount) return false;
    final lvl = currentAccessLevel(target);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  bool canEditAssets([AppSpace? space]) {
    final target = space ?? activeSpace;
    if (target == AppSpace.personal) return true;
    if (target == AppSpace.clan) return false;
    if (isSeniorAccount) return false;
    return currentAccessLevel(target) != SpaceAccessLevel.viewer;
  }

  bool canEditStudy([AppSpace? space]) {
    final target = space ?? activeSpace;
    if (target == AppSpace.personal) return true;
    if (target == AppSpace.clan) return false;
    if (isSeniorAccount) return false;
    return currentAccessLevel(target) != SpaceAccessLevel.viewer;
  }

  bool canEditKitchen() =>
      !isSeniorAccount &&
      currentAccessLevel(AppSpace.family) != SpaceAccessLevel.viewer;

  bool canEditSharedNotes([AppSpace? space]) {
    final target = space ?? activeSpace;
    if (target == AppSpace.personal) return true;
    final lvl = currentAccessLevel(target);
    if (target == AppSpace.clan) {
      return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
    }
    if (isSeniorAccount) return false;
    return lvl != SpaceAccessLevel.viewer;
  }

  /// Shows the tree editing tools at all: admins, the secretary and
  /// branch editors (who are then limited by [canEditTreePerson]).
  bool get canEditGenealogy {
    final lvl = currentAccessLevel(AppSpace.clan);
    return lvl == SpaceAccessLevel.admin ||
        lvl == SpaceAccessLevel.manager ||
        hasClanDuty(ClanDuty.secretary);
  }

  /// Whole-tree tools (merge, print book): admins and the secretary.
  bool get canEditWholeTree => hasClanDuty(ClanDuty.secretary);

  /// A claimed member edits their own photo, phone and story, and those of
  /// their young children, without an admin (DEC-006).
  bool canSelfEditTreePerson(String personId) {
    if (currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.viewer) {
      return false;
    }
    final me = actorPersonIdFor(AppSpace.clan);
    if (me.isEmpty) return false;
    if (personId == me) return true;
    final m = genealogy.findMember(personId);
    if (m == null || !m.isAlive) return false;
    if (m.parentId != me && m.motherId != me) return false;
    final p = personForId(personId);
    if (p != null &&
        (p.lifecycleStatus == PersonLifecycleStatus.claimed ||
            (p.claimedByAccountId ?? '').isNotEmpty)) {
      return false;
    }
    final year = m.birthYear;
    return year == null || hubNow().year - year < 16;
  }

  List<({String id, DateTime at, String summary})> get recentMerges {
    _pruneMergeSnapshots();
    return [
      for (final m in _mergeSnapshots)
        (
          id: m['id'] as String,
          at: DateTime.parse(m['atIso'] as String),
          summary: m['summary'] as String,
        ),
    ];
  }

  void _pruneMergeSnapshots([DateTime? now]) {
    final cutoff = (now ?? hubNow()).subtract(const Duration(days: 30));
    _mergeSnapshots.removeWhere(
        (m) => DateTime.parse(m['atIso'] as String).isBefore(cutoff));
  }

  /// Grafts the branch; null while a conflict is unanswered or actor lacks permission.
  /// The sender becomes a branch editor of the clan when they are in the branch.
  String? applyBranchMerge(MergePlan plan, Map<String, bool> sameAsMatch) {
    if (!canEditWholeTree) return null;
    final before = genealogy.toJson();
    _suppressGenealogyListener = true;
    final mapped = applyMerge(plan, genealogy, sameAsMatch);
    _suppressGenealogyListener = false;
    if (mapped == null) return null;
    final added = mapped.values.where((v) => v.startsWith('mg_')).length;
    final merged = mapped.length - added;
    final summary = appL10n.branchMergeSummary(
        plan.package.clanName.isEmpty
            ? plan.package.senderName
            : plan.package.clanName,
        added,
        merged);
    final now = hubNow();
    _mergeSnapshots.insert(0, {
      'id': _newUniqueId(
        'merge',
        _mergeSnapshots.map((m) => (m['id'] as String?) ?? ''),
      ),
      'atIso': now.toIso8601String(),
      'summary': summary,
      'tree': before,
    });
    _pruneMergeSnapshots(now);
    final senderMine = mapped[plan.package.senderId];
    if (senderMine != null) {
      final clan = spaceSettings(AppSpace.clan);
      final idx =
          clan.members.indexWhere((m) => m.effectivePersonId == senderMine);
      if (idx == -1) {
        _addSpaceMemberInternal(
          AppSpace.clan,
          SpaceMember(
            id: _newUniqueId(
              'mem_merge',
              clan.members.map((m) => m.id),
            ),
            personId: senderMine,
            name: genealogy.findMember(senderMine)?.name ??
                plan.package.senderName,
            relation: 'Thành viên',
            role: 'Phụ trách chi',
            accessLevel: SpaceAccessLevel.manager,
          ),
        );
      } else if (clan.members[idx].accessLevel == SpaceAccessLevel.member ||
          clan.members[idx].accessLevel == SpaceAccessLevel.viewer) {
        updateSpaceMember(
          AppSpace.clan,
          clan.members[idx].copyWith(accessLevel: SpaceAccessLevel.manager),
        );
      }
    }
    logVaultAudit(summary);
    _commit();
    return summary;
  }

  /// Puts the tree back as it was before merge [id] (later edits are lost).
  bool undoBranchMerge(String id) {
    if (!canEditWholeTree) return false;
    final idx = _mergeSnapshots.indexWhere((m) => m['id'] == id);
    if (idx == -1) return false;
    final tree = _mergeSnapshots[idx]['tree'] as Map<String, dynamic>;
    _suppressGenealogyListener = true;
    genealogy.loadFromJson(tree);
    _suppressGenealogyListener = false;
    _mergeSnapshots.removeRange(0, idx + 1);
    _commit();
    return true;
  }

  List<TreeChangeRequest> get pendingTreeChanges =>
      _treeChanges.where((r) => r.status == 'pending').toList();

  /// Pending tree changes the acting person may decide.
  List<TreeChangeRequest> get reviewableTreeChanges =>
      pendingTreeChanges.where(canReviewTreeChange).toList();

  /// Pending profile claims the acting person may decide.
  List<ProfileClaimRequest> get reviewableClaimRequests =>
      pendingClaimRequests.where(canReviewClaim).toList();

  /// Structure changes from non-admins wait for approval (DEC-006).
  TreeChangeRequest? requestTreeChange({
    required String personId,
    required String kind,
    String note = '',
  }) {
    if (currentAccessLevel(AppSpace.clan) == SpaceAccessLevel.viewer) {
      return null;
    }
    final actorId = actorPersonIdFor(AppSpace.clan);
    if (actorId.isEmpty || personId.trim().isEmpty) return null;
    final now = hubNow();
    final req = TreeChangeRequest(
      id: _newUniqueId('tcr', _treeChanges.map((r) => r.id)),
      personId: personId.trim(),
      personName: genealogy.findMember(personId.trim())?.name ?? '',
      requesterId: actorId,
      requesterName: actingDisplayName,
      kind: kind,
      note: note.trim(),
      createdAtIso: now.toIso8601String(),
    );
    _treeChanges.insert(0, req);
    _commit();
    return req;
  }

  /// Approving a removal removes the person; other kinds are marked done
  /// after the admin has edited the tree.
  void resolveTreeChange(String id, {required bool approve}) {
    final idx = _treeChanges.indexWhere((r) => r.id == id);
    if (idx == -1) return;
    final req = _treeChanges[idx];
    if (req.status != 'pending') return;
    if (!canReviewTreeChange(req)) return;
    if (approve && req.kind == 'remove') {
      genealogy.removeMember(req.personId);
    }
    _treeChanges[idx] = req.copyWith(status: approve ? 'approved' : 'rejected');
    _commit();
  }

  bool canEditHeritage([AppSpace? space]) {
    if ((space ?? activeSpace) == AppSpace.clan) {
      return hasClanDuty(ClanDuty.rites);
    }
    final lvl = currentAccessLevel(space);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  bool canDeleteRecords([AppSpace? space]) {
    final lvl = currentAccessLevel(space);
    return lvl == SpaceAccessLevel.admin || lvl == SpaceAccessLevel.manager;
  }

  bool canDeleteHeritage([AppSpace? space]) {
    final target = space ?? activeSpace;
    if (target == AppSpace.clan) return canEditHeritage(AppSpace.clan);
    return canEditHeritage(target) && canDeleteRecords(target);
  }

  /// Returns structured list of selectable people for the given space (no freehand typing!).
  List<MemberCandidate> memberCandidatesForSpace(
    AppSpace space, {
    bool includeClanRelatives = true,
    bool includeDeceased = false,
  }) {
    final list = <MemberCandidate>[];
    final seenNames = <String>{};

    if (space == AppSpace.personal) {
      list.add(MemberCandidate(
        id: 'self',
        name: _userProfile.fullName,
        relation: 'Bản thân',
        phone: _userProfile.phone,
        groupLabel: appL10n.commonPersonal,
        accessLevel: SpaceAccessLevel.admin,
      ));
      seenNames.add(_userProfile.fullName.toLowerCase());
      if (includeClanRelatives) {
        for (final m in spaceSettings(AppSpace.family).members) {
          if (seenNames.add(m.name.toLowerCase())) {
            list.add(MemberCandidate(
              id: m.id,
              name: m.name,
              relation: m.relationSummary,
              phone: canSeeContactOf(m.effectivePersonId) ? m.phone : '',
              groupLabel: appL10n.commonFamily,
              accessLevel: m.accessLevel,
            ));
          }
        }
      }
      return list;
    }

    // Group 1: Primary space members
    final group1Label = space == AppSpace.family
        ? appL10n.pickerGroupHousehold
        : appL10n.pickerGroupClanMembers;
    for (final m in spaceSettings(space).members) {
      if (seenNames.add(m.name.toLowerCase())) {
        list.add(MemberCandidate(
          id: m.id,
          name: m.name,
          relation: m.relationSummary,
          phone: canSeeContactOf(m.effectivePersonId) ? m.phone : '',
          groupLabel: group1Label,
          accessLevel: m.accessLevel,
        ));
      }
    }

    // Group 2: Relatives from Genealogy (living, or including ancestors when writing Nếp Nhà)
    if (includeClanRelatives) {
      final group2Label = space == AppSpace.family
          ? appL10n.pickerGroupFamilyTree
          : appL10n.pickerGroupClanTree;
      for (final gm in genealogy.members) {
        if (!includeDeceased && !gm.isAlive) continue;
        if (seenNames.add(gm.name.toLowerCase())) {
          list.add(MemberCandidate(
            id: 'gen_${gm.id}',
            name: gm.name,
            relation: '${gm.relation} • ${gm.branch}',
            phone: canSeeContactOf(gm.id) ? gm.phone : '',
            groupLabel: gm.isAlive ? group2Label : appL10n.pickerGroupAncestors,
            isDeceased: !gm.isAlive,
          ));
        }
      }
    }

    return list;
  }

  /// Resolves the freshest member display name by ID, falling back to stored text.
  String resolveMemberName(String? id, String fallbackName) {
    if (id == null || id.isEmpty) return fallbackName;
    if (id == 'self') return _userProfile.fullName;
    final spaceMem = _findSpaceMemberById(id);
    if (spaceMem != null) return spaceMem.name;
    if (id.startsWith('gen_')) {
      final gid = id.substring(4);
      final gm = genealogy.findMember(gid);
      if (gm != null && gm.name.trim().isNotEmpty) return gm.name;
      final person = _persons[gid];
      if (person != null && person.fullName.trim().isNotEmpty) {
        return person.fullName;
      }
      return fallbackName;
    }
    final person = _persons[id];
    if (person != null && person.fullName.trim().isNotEmpty) {
      return person.fullName;
    }
    final gm = genealogy.findMember(id);
    if (gm != null && gm.name.trim().isNotEmpty) return gm.name;
    return fallbackName;
  }

  /// Normalizes picker IDs (`'gen_<id>'`, `SpaceMember.id`, `'self'`) to a
  /// canonical person/genealogy ID (`m8`, `p_...`).
  String canonicalPersonIdOf(String rawId, {AppSpace? space}) {
    final trimmed = rawId.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed == 'self') {
      return space == null
          ? currentActorPersonId
          : actorPersonIdFor(space);
    }
    if (trimmed.startsWith('gen_')) return trimmed.substring(4);
    final spaceMem = _findSpaceMemberById(trimmed);
    if (spaceMem != null) return spaceMem.effectivePersonId;
    return trimmed;
  }

  String resolveMemberNames(List<String> ids, String fallbackText) {
    if (ids.isEmpty) return fallbackText;
    final resolved = <String>[];
    for (final id in ids) {
      final name = resolveMemberName(id, '');
      if (name.isNotEmpty) resolved.add(name);
    }
    return resolved.isEmpty ? fallbackText : resolved.join(', ');
  }

  bool isTaskAssignedToActingMember(HouseholdTask task) {
    final activeName = actingDisplayName.toLowerCase();
    final currentSpaceMember = actingMemberForSpace(task.spaceOwner);
    if (task.assigneeIds.isNotEmpty) {
      if (_actingMemberId == null && task.assigneeIds.contains('self')) {
        return true;
      }
      if (_actingMemberId != null &&
          task.assigneeIds.contains(_actingMemberId)) {
        return true;
      }
      if (currentSpaceMember != null &&
          task.assigneeIds.contains(currentSpaceMember.id)) {
        return true;
      }
      for (final id in task.assigneeIds) {
        if (resolveMemberName(id, '').toLowerCase() == activeName) return true;
      }
      return false;
    }
    return task.assignee.toLowerCase().contains(activeName);
  }
}
