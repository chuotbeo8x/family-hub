part of '../app_state.dart';

/// Bước bắt đầu và đăng nhập dần.
extension FamilyHubOnboarding on FamilyHubState {
  /// Phần cài đặt thuộc về máy chứ không thuộc tài khoản.
  Map<String, dynamic> devicePrefsJson() => {
        'themePreference': _appSettings.themePreference.name,
        'textScale': _appSettings.textScale,
        'autoSeasonalTheme': _appSettings.autoSeasonalTheme,
        'seasonalThemeOverride': _appSettings.seasonalThemeOverride,
        'locationConsent': _appSettings.locationConsent,
        'permissionPrimerSeen': _appSettings.permissionPrimerSeen,
      };

  void applyDevicePrefsJson(Map<String, dynamic> json) {
    final theme = AppThemePreference.values
        .where((e) => e.name == json['themePreference'])
        .firstOrNull;
    final consent = json['locationConsent'];
    _appSettings = _appSettings.copyWith(
      themePreference: theme ?? _appSettings.themePreference,
      textScale:
          (json['textScale'] as num?)?.toDouble() ?? _appSettings.textScale,
      autoSeasonalTheme:
          json['autoSeasonalTheme'] as bool? ?? _appSettings.autoSeasonalTheme,
      seasonalThemeOverride: json['seasonalThemeOverride'] as String? ??
          _appSettings.seasonalThemeOverride,
      locationConsent:
          consent is String && const {'ask', 'on', 'off'}.contains(consent)
              ? consent
              : _appSettings.locationConsent,
      permissionPrimerSeen: json['permissionPrimerSeen'] == true ||
          _appSettings.permissionPrimerSeen,
    );
  }

  /// Xong màn chào nhờ vào (lại) một nhà trên server: dữ liệu Gia đình đã
  /// nhận từ server, chỉ cần đóng màn chào.
  void completeOnboardingCloud() {
    _authAccount = _authAccount.copyWith(
      onboardingCompleted: true,
      isExploreMode: false,
    );
    unawaited(storage.deleteKey(FamilyHubState.demoStorageKey).catchError((Object _) {}));
    _changedWithoutSync();
  }

  /// Creates a clean, real-user Family Hub workspace with zero sample data.
  void completeOnboardingCreateNew({
    required String fullName,
    String nickname = '',
    PersonGender? gender,
    String birthDate = '',
    String phone = '',
    String province = '',
    required String familyName,
    String clanName = '',
    List<({String name, String relation, PersonGender gender, String phone})>
        quickRelatives = const [],
    bool finishOnboarding = true,
  }) {
    final cleanName = fullName.trim();
    final cleanNick = nickname.trim().isNotEmpty
        ? nickname.trim()
        : cleanName.split(' ').last;
    final cleanFam = familyName.trim().isNotEmpty
        ? familyName.trim()
        : appL10n.spaceDefaultFamilyName(cleanNick);
    final selfPersonId = _newUniqueId('p_self', _persons.keys);
    final parsedBirthYear = birthYearOf(birthDate);

    if (_medicineDoses.isNotEmpty ||
        _tasks.isNotEmpty ||
        _customEvents.isNotEmpty ||
        _vaultDocs.isNotEmpty) {
      unawaited(alarmService.cancelAll().catchError((Object _) {}));
    }

    // Clear all sample domain records so real user starts clean
    _careLastContactedIso.clear();
    _careSnoozedUntilIso.clear();
    _careMutedPersonIds.clear();
    _loveMessages.clear();
    _medicineDoses.clear();
    _shoppingList.clear();
    _expenses.clear();
    _recurringBills.clear();
    _loans.clear();
    _vaultDocs.clear();
    _vaultAuditLogs
      ..clear()
      ..add(VaultAuditEntry(
        timestamp: appL10n.sosIncomingJustNow,
        action: appL10n.auditFamilyCreated,
      ));
    _emergencyGrant = EmergencyBreakGlassGrant(
      grantedToName: '',
      grantedToRelation: '',
      active: false,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(0),
    );
    _vaccines.clear();
    _vehicles.clear();
    _sharedNotes.clear();
    _examSchedules.clear();
    _scholarshipAwards.clear();
    _seniorContacts.clear();
    _sosLog.clear();
    _customEvents.clear();
    _tasks.clear();
    _plans.clear();
    _spaceInvites.clear();
    _claimRequests.clear();
    _savedNotifications.clear();
    _readNotificationIds.clear();
    _archivedNotificationIds.clear();
    _snoozedNotificationUntilIso.clear();
    _familyMessages.clear();
    _eventRsvps.clear();
    _invitations.clear();
    _actingMemberId = null;
    _isSeniorMode = false;
    _menu.clear();
    // Everything added after the first release starts empty too.
    _dishes.clear();
    _mealSlots
      ..clear()
      ..add('toi');
    _heritageArticles.clear();
    _medicalVisits.clear();
    _medicineStocks.clear();
    _medTakes.clear();
    _vitals.clear();
    _dietTags.clear();
    _classSchedules.clear();
    _studentProfiles.clear();
    _termResults.clear();
    _schoolFees.clear();
    _maintenanceLogs.clear();
    _appliances.clear();
    _applianceRepairs.clear();
    _scholarshipSubmissions.clear();
    _scholarshipRounds.clear();
    _fundCampaigns.clear();
    _fundEntries.clear();
    _fundAccount = const FundAccount();
    _categoryBudgets.clear();
    _mergeSnapshots.clear();
    _treeChanges.clear();
    _loveMessages.clear();
    _splits.clear();
    _wheelOptions.clear();

    // Create fresh Person + Genealogy + SpaceMembers
    _persons.clear();
    final familyMembers = <SpaceMember>[
      SpaceMember(
        id: 'fm_self',
        personId: selfPersonId,
        name: cleanName,
        relation: 'Bản thân',
        note: 'Chủ hộ',
        role: 'Quản trị',
        accessLevel: SpaceAccessLevel.admin,
        phone: phone.trim(),
        province: province.trim(),
        birthDate: birthDate.trim().isEmpty ? null : birthDate.trim(),
      ),
    ];
    final genMembers = <ClanMember>[
      ClanMember(
        id: selfPersonId,
        name: cleanName,
        relation: 'Tôi (Chủ hộ)',
        branch: 'Chi chính',
        generation: 2,
        birthYear: parsedBirthYear,
        birthDate: birthDate.trim().isEmpty ? null : birthDate.trim(),
        isAlive: true,
        phone: phone.trim(),
        province: province.trim(),
        side: 'SELF',
        gender: gender == PersonGender.male
            ? 'male'
            : (gender == PersonGender.female ? 'female' : ''),
      ),
    ];
    final genEdges = <RelationEdge>[];
    final selfChildren = <String>[];
    String? selfSpouseId;
    String? selfParentId;
    String? selfMotherId;

    var seq = 1;
    for (final rel in quickRelatives) {
      if (rel.name.trim().isEmpty) continue;
      final pid = _newUniqueId('p_rel', _persons.keys);
      seq++;
      final relLower = rel.relation.toLowerCase();
      final isSpouse = relLower.contains('vợ') || relLower.contains('chồng');
      final isParent = relLower == 'bố' || relLower == 'mẹ';
      final isChild = relLower.contains('con');

      familyMembers.add(SpaceMember(
        id: 'fm_$seq',
        personId: pid,
        name: rel.name.trim(),
        relation: rel.relation,
        role:
            isSpouse ? 'Quản trị' : (isParent ? 'Cần chăm sóc' : 'Thành viên'),
        accessLevel: isSpouse
            ? SpaceAccessLevel.admin
            : (isParent ? SpaceAccessLevel.viewer : SpaceAccessLevel.member),
        phone: rel.phone.trim(),
        province: province.trim(),
      ));

      if (isSpouse) {
        selfSpouseId = pid;
        genEdges.add(RelationEdge(from: selfPersonId, to: pid, type: 'SPOUSE'));
      } else if (isParent) {
        if (relLower == 'mẹ' || rel.gender == PersonGender.female) { // l10n-ignore: saved value
          selfMotherId ??= pid;
        } else {
          selfParentId ??= pid;
        }
        genEdges.add(
            RelationEdge(from: pid, to: selfPersonId, type: 'PARENT_CHILD'));
      } else if (isChild) {
        selfChildren.add(pid);
        genEdges.add(
            RelationEdge(from: selfPersonId, to: pid, type: 'PARENT_CHILD'));
      }

      genMembers.add(ClanMember(
        id: pid,
        name: rel.name.trim(),
        relation: rel.relation,
        branch: isSpouse ? 'Bên Ngoại' : 'Chi chính',
        generation: isParent ? 1 : (isChild ? 3 : 2),
        isAlive: true,
        phone: rel.phone.trim(),
        province: province.trim(),
        parentId: isChild ? selfPersonId : null,
        spouseId: isSpouse ? selfPersonId : null,
        side: isSpouse ? 'SPOUSE' : 'PATERNAL',
        gender: rel.gender == PersonGender.male
            ? 'male'
            : (rel.gender == PersonGender.female ? 'female' : ''),
        childrenIds: isParent ? [selfPersonId] : const [],
      ));

      _persons[pid] = PersonRecord(
        id: pid,
        fullName: rel.name.trim(),
        gender: rel.gender,
        phone: rel.phone.trim(),
        province: province.trim(),
        isAlive: true,
        lifecycleStatus: PersonLifecycleStatus.managed,
      );
    }

    genMembers[0] = genMembers[0].copyWith(
      parentId: selfParentId,
      motherId: selfMotherId,
      spouseId: selfSpouseId,
      childrenIds: selfChildren,
    );

    _suppressGenealogyListener = true;
    genealogy.loadFromJson({
      'egoMemberId': selfPersonId,
      'members': genMembers.map((e) => e.toJson()).toList(),
      'edges': genEdges.map((e) => e.toJson()).toList(),
      'history': const [],
    });
    _suppressGenealogyListener = false;

    _userProfile = FamilyHubState.blankProfile.copyWith(
      fullName: cleanName,
      nickname: cleanNick,
      gender: gender,
      clearGender: gender == null,
      phone: phone.trim(),
      birthDate: birthDate.trim(),
      province: province.trim(),
      linkedGenealogyMemberId: selfPersonId,
      emergencyContactName: quickRelatives.isNotEmpty
          ? '${quickRelatives.first.name} (${quickRelatives.first.relation})'
          : '',
      emergencyContactPhone:
          quickRelatives.isNotEmpty ? quickRelatives.first.phone : '',
    );

    _authAccount = _authAccount.copyWith(
      displayName: cleanName,
      phone: phone.trim(),
      email: _authAccount.email == 'hung.nguyen@familyhub.vn'
          ? ''
          : _authAccount.email,
      claimedPersonId: selfPersonId,
      // Luồng bắt đầu mới còn bước Mời và xin quyền sau khi tạo sổ (L-006):
      // khi đó màn chào tự đóng bằng [completeOnboardingCloud].
      onboardingCompleted: finishOnboarding || _authAccount.onboardingCompleted,
      isExploreMode: false,
      lastLoginAtIso: hubNow().toIso8601String(),
    );

    if (_appSettings.vaultPin == '1234') {
      _appSettings = _appSettings.copyWith(
        vaultPin: '',
        vaultPinInitialized: false,
      );
    }

    final defaults = SpaceSettings.createDefaults();
    final personalSettings = defaults[AppSpace.personal]!;
    final familySettings = defaults[AppSpace.family]!.copyWith(
      name: cleanFam,
      members: familyMembers,
    );
    // No clan at onboarding (DEC-001); joining or starting one is opt-in.
    final clanSettings = defaults[AppSpace.clan]!.copyWith(
      name: '',
      clanHeadName: '',
      clanBranch: '',
      members: const [],
    );
    _clanEnabled = false;

    _spaceSettings[AppSpace.personal] = personalSettings;
    _spaceSettings[AppSpace.family] = familySettings;
    _spaceSettings[AppSpace.clan] = clanSettings;
    _spaceInstances
      ..clear()
      ..addAll([
        SpaceInstance(
            id: 'personal_default',
            type: AppSpace.personal,
            settings: personalSettings),
        SpaceInstance(
            id: 'family_default',
            type: AppSpace.family,
            settings: familySettings),
      ]);
    _activeSpaceInstanceIds[AppSpace.personal] = 'personal_default';
    _activeSpaceInstanceIds[AppSpace.family] = 'family_default';
    _activeSpaceInstanceIds[AppSpace.clan] = 'clan_default';
    _activeSpace = AppSpace.family;

    _persons[selfPersonId] = PersonRecord(
      id: selfPersonId,
      fullName: cleanName,
      nickname: cleanNick,
      gender: gender ?? PersonGender.other,
      birthDate: birthDate.trim().isEmpty ? null : birthDate.trim(),
      birthYear: parsedBirthYear,
      phone: phone.trim(),
      province: province.trim(),
      isAlive: true,
      lifecycleStatus: PersonLifecycleStatus.claimed,
      claimedByAccountId: _authAccount.id,
    );

    _rebuildPersonRegistry(preserveExisting: true);
    unawaited(storage.deleteKey(FamilyHubState.demoStorageKey).catchError((Object _) {}));
    _commit();
  }
}
