part of '../app_state.dart';

/// Ảnh: thay đường dẫn ảnh và đưa ảnh đang nằm trên máy lên mây khi có nhà hoặc họ.
extension FamilyHubMediaPromote on FamilyHubState {
  /// Thay mọi tham chiếu ảnh [oldRef] sang [newRef] trên các bản ghi hiện có
  /// (vd sau khi bản ghi cục bộ được gắn vào gia đình/dòng họ và tải lên Storage).
  /// Truyền [onlySpace] để cô lập trong đúng không gian (Gia đình hoặc Dòng họ).
  bool replaceMediaRef(
    String oldRef,
    String newRef, {
    AppSpace? onlySpace,
    String? onlyCollection,
    String? onlyRecordId,
  }) {
    if (oldRef.isEmpty || oldRef == newRef) return false;
    var changed = false;
    final includeFamily = onlySpace == null || onlySpace == AppSpace.family;
    final includeClan = onlySpace == null || onlySpace == AppSpace.clan;
    bool matchesCollection(String name) =>
        onlyCollection == null || onlyCollection == name;
    bool matchesRecord(String id) => onlyRecordId == null || onlyRecordId == id;

    final isClanGenealogyRef = !isStorageRef(newRef) ||
        extractStoragePath(newRef).contains('/media/genealogy/');
    final allowProfileAndPersons = matchesCollection('persons') &&
        (onlySpace == null ||
            (onlySpace == AppSpace.family && !FamilyHubState._isClanStorageRef(newRef)) ||
            (onlySpace == AppSpace.clan &&
                !isCloudBound &&
                !FamilyHubState._isFamilyStorageRef(newRef) &&
                isClanGenealogyRef));

    if (allowProfileAndPersons &&
        matchesRecord(myPersonId) &&
        _userProfile.avatarPath == oldRef) {
      _userProfile = _userProfile.copyWith(avatarPath: newRef);
      changed = true;
    }

    if (allowProfileAndPersons) {
      for (final entry in _persons.entries.toList()) {
        if (matchesRecord(entry.key) && entry.value.avatarPath == oldRef) {
          _persons[entry.key] = entry.value.copyWith(avatarPath: newRef);
          changed = true;
        }
      }
    }

    if (matchesCollection('persons')) {
      for (var i = 0; i < _spaceInstances.length; i++) {
        final inst = _spaceInstances[i];
        if (onlySpace != null && inst.type != onlySpace) continue;
        if (inst.type == AppSpace.clan &&
            onlySpace == AppSpace.clan &&
            !isClanGenealogyRef) {
          continue;
        }
        var instChanged = false;
        final updatedMembers = inst.settings.members.map((m) {
          if (!matchesRecord(m.effectivePersonId) || m.avatarPath != oldRef) {
            return m;
          }
          instChanged = true;
          return m.copyWith(avatarPath: newRef);
        }).toList();
        if (instChanged) {
          final nextSettings = inst.settings.copyWith(members: updatedMembers);
          _spaceInstances[i] = inst.copyWith(settings: nextSettings);
          if (_activeSpaceInstanceIds[inst.type] == inst.id) {
            _spaceSettings[inst.type] = nextSettings;
          }
          changed = true;
        }
      }

      for (final sp in AppSpace.values) {
        if (onlySpace != null && sp != onlySpace) continue;
        if (sp == AppSpace.clan &&
            onlySpace == AppSpace.clan &&
            !isClanGenealogyRef) {
          continue;
        }
        final cfg = _spaceSettings[sp];
        if (cfg == null) continue;
        var cfgChanged = false;
        final updatedMembers = cfg.members.map((m) {
          if (!matchesRecord(m.effectivePersonId) || m.avatarPath != oldRef) {
            return m;
          }
          cfgChanged = true;
          return m.copyWith(avatarPath: newRef);
        }).toList();
        if (cfgChanged) {
          _spaceSettings[sp] = cfg.copyWith(members: updatedMembers);
          changed = true;
        }
      }
    }

    if (includeClan &&
        matchesCollection('genealogy') &&
        (onlySpace == null || isClanGenealogyRef)) {
      final snap = genealogy.takeSnapshot();
      var genChanged = false;
      final nextMembers = <ClanMember>[];
      for (final m in snap.members) {
        if (!matchesRecord(m.id)) {
          nextMembers.add(m);
          continue;
        }
        final hitPortrait = m.portraitPath == oldRef;
        final hitBurial = m.burialPhotoPath == oldRef;
        if (hitPortrait || hitBurial) {
          genChanged = true;
          nextMembers.add(
            m.copyWith(
              portraitPath: hitPortrait ? newRef : null,
              burialPhotoPath: hitBurial ? newRef : null,
            ),
          );
        } else {
          nextMembers.add(m);
        }
      }
      if (genChanged) {
        _suppressGenealogyListener = true;
        try {
          genealogy.restoreSnapshot((
            egoMemberId: snap.egoMemberId,
            members: nextMembers,
            edges: snap.edges,
            history: snap.history,
          ));
        } finally {
          _suppressGenealogyListener = false;
        }
        changed = true;
      }
    }

    if (matchesCollection('heritageArticles')) {
      for (var i = 0; i < _heritageArticles.length; i++) {
        final a = _heritageArticles[i];
        if (onlySpace != null && a.spaceOwner != onlySpace) continue;
        if (!matchesRecord(a.id)) continue;
        final hitSingle = a.imagePath == oldRef;
        final hitList = a.imagePaths.contains(oldRef);
        if (hitSingle || hitList) {
          _heritageArticles[i] = a.copyWith(
            imagePath: hitSingle ? newRef : a.imagePath,
            imagePaths: hitList
                ? [for (final p in a.imagePaths) p == oldRef ? newRef : p]
                : a.imagePaths,
          );
          changed = true;
        }
      }
    }

    if (includeFamily && matchesCollection('appliances')) {
      for (var i = 0; i < _appliances.length; i++) {
        final a = _appliances[i];
        if (!matchesRecord(a.id)) continue;
        if (a.photos.contains(oldRef)) {
          _appliances[i] = a.copyWith(
            photos: [for (final p in a.photos) p == oldRef ? newRef : p],
          );
          changed = true;
        }
      }
    }

    if (includeFamily && matchesCollection('medicalVisits')) {
      for (var i = 0; i < _medicalVisits.length; i++) {
        final v = _medicalVisits[i];
        if (!matchesRecord(v.id)) continue;
        if (v.prescriptionPhoto == oldRef) {
          _medicalVisits[i] = MedicalVisit(
            id: v.id,
            personId: v.personId,
            personName: v.personName,
            date: v.date,
            place: v.place,
            diagnosis: v.diagnosis,
            note: v.note,
            prescriptionPhoto: newRef,
            nextVisit: v.nextVisit,
            cost: v.cost,
          );
          changed = true;
        }
      }
    }

    if (includeFamily && matchesCollection('termResults')) {
      for (var i = 0; i < _termResults.length; i++) {
        final r = _termResults[i];
        if (!matchesRecord(r.id)) continue;
        if (r.photoPath == oldRef) {
          _termResults[i] = TermResult(
            id: r.id,
            personId: r.personId,
            schoolYear: r.schoolYear,
            term: r.term,
            average: r.average,
            rating: r.rating,
            note: r.note,
            photoPath: newRef,
          );
          changed = true;
        }
      }
    }

    if (includeClan && matchesCollection('scholarshipSubmissions')) {
      for (var i = 0; i < _scholarshipSubmissions.length; i++) {
        final s = _scholarshipSubmissions[i];
        if (!matchesRecord(s.id)) continue;
        if (s.photoPath == oldRef) {
          _scholarshipSubmissions[i] = s.copyWith(photoPath: newRef);
          changed = true;
        }
      }
    }

    if (includeClan && matchesCollection('scholarshipAwards')) {
      for (var i = 0; i < _scholarshipAwards.length; i++) {
        final a = _scholarshipAwards[i];
        if (!matchesRecord(a.id)) continue;
        if (a.photoPath == oldRef) {
          _scholarshipAwards[i] = a.copyWith(photoPath: newRef);
          changed = true;
        }
      }
    }

    if (includeClan && matchesCollection('fundEntries')) {
      for (var i = 0; i < _fundEntries.length; i++) {
        final e = _fundEntries[i];
        if (!matchesRecord(e.id)) continue;
        if (e.receiptPath == oldRef) {
          _fundEntries[i] = FundEntry(
            id: e.id,
            campaignId: e.campaignId,
            kind: e.kind,
            personName: e.personName,
            personId: e.personId,
            amount: e.amount,
            units: e.units,
            note: e.note,
            atIso: e.atIso,
            confirmed: e.confirmed,
            confirmedBy: e.confirmedBy,
            voidOf: e.voidOf,
            receiptPath: newRef,
            recordedBy: e.recordedBy,
          );
          changed = true;
        }
      }
    }

    if (changed) {
      _commit();
    }
    return changed;
  }

  /// Nâng cấp các tham chiếu ảnh cục bộ (`local_media:...` hoặc ref `families/`
  /// tạm trên cây họ trước khi gắn họ) sang `storage:...` thuộc không gian đích
  /// bằng [CloudMediaService.copyOrReuploadRef] + [replaceMediaRef].
  /// Tuần tự hoá các lần gọi chồng chéo để tránh sao chép/tải lên trùng lặp.
  Future<void> promoteLocalMediaForBoundSpaces(CloudMediaService media) async {
    if (isExploreMode) return;
    final inFlight = _promotingLocalMedia;
    if (inFlight != null) {
      _promoteLocalMediaAgain = true;
      _pendingPromoteMedia = media;
      await inFlight;
      return;
    }
    final completer = Completer<void>();
    _promotingLocalMedia = completer.future;
    var currentMedia = media;
    try {
      do {
        _promoteLocalMediaAgain = false;
        _pendingPromoteMedia = null;
        await _runPromoteLocalMediaForBoundSpaces(currentMedia);
        if (_pendingPromoteMedia != null) {
          currentMedia = _pendingPromoteMedia!;
        }
      } while (_promoteLocalMediaAgain && !isExploreMode);
      completer.complete();
    } catch (e, st) {
      completer.completeError(e, st);
      rethrow;
    } finally {
      if (identical(_promotingLocalMedia, completer.future)) {
        _promotingLocalMedia = null;
      }
    }
  }

  Future<void> _runPromoteLocalMediaForBoundSpaces(
    CloudMediaService media,
  ) async {
    if (isExploreMode) return;
    final epoch = _accountEpoch;
    final famId = isCloudBound ? cloudFamilyId : null;
    final cid = isClanCloudBound ? cloudClanId : null;

    bool familyStillActive() =>
        epoch == _accountEpoch &&
        !isExploreMode &&
        !isSeniorAccount &&
        isCloudBound &&
        famId != null &&
        famId.isNotEmpty &&
        cloudFamilyId == famId;

    bool clanStillActive() =>
        epoch == _accountEpoch &&
        !isExploreMode &&
        isClanCloudBound &&
        cid != null &&
        cid.isNotEmpty &&
        cloudClanId == cid;

    // 1. Ảnh đại diện của chính mình (Gia đình và/hoặc Dòng họ).
    final selfAvatar = _userProfile.avatarPath;
    final clanPid = myClanPersonId;
    if (selfAvatar != null && isLocalCacheRef(selfAvatar)) {
      if (familyStillActive()) {
        try {
          final famRef = await media.copyOrReuploadRef(
            selfAvatar,
            targetSpaceScope: 'family',
            targetSpaceId: famId!,
            targetCategory: 'avatars',
            targetRecordId: myPersonId.isNotEmpty ? myPersonId : 'self',
            fieldName: 'avatarPath',
            isExploreMode: isExploreMode,
          );
          if (!familyStillActive()) return;
          if (famRef != selfAvatar) {
            if (_userProfile.avatarPath == selfAvatar) {
              _userProfile = _userProfile.copyWith(avatarPath: famRef);
            }
            if (myPersonId.isNotEmpty) {
              syncPersonFields(
                personId: myPersonId,
                avatarPath: famRef,
                syncGenealogy: false,
              );
            }
            _commit();
          }
        } catch (_) {}
      }
      if (clanStillActive() && clanPid.isNotEmpty && !clanRole.isViewer) {
        try {
          final clanRef = await media.copyOrReuploadRef(
            selfAvatar,
            targetSpaceScope: 'clan',
            targetSpaceId: cid!,
            targetCategory: 'genealogy',
            targetRecordId: clanPid,
            fieldName: 'portraitPath',
            isExploreMode: isExploreMode,
          );
          if (!clanStillActive()) return;
          if (clanRef != selfAvatar &&
              !FamilyHubState._isFamilyStorageRef(clanRef)) {
            if (!familyStillActive()) {
              if (_userProfile.avatarPath == selfAvatar) {
                _userProfile = _userProfile.copyWith(avatarPath: clanRef);
              }
            }
            _setClanAvatarLocal(
              clanPid,
              clanRef,
              updatePersonIfNoFamily: famId == null || famId.isEmpty,
            );
            _commit();
          }
        } catch (_) {}
      }
    } else if (selfAvatar != null &&
        FamilyHubState._isFamilyStorageRef(selfAvatar) &&
        clanStillActive() &&
        clanPid.isNotEmpty &&
        !clanRole.isViewer) {
      final gm = genealogy.findMember(clanPid);
      if (gm != null &&
          (gm.portraitPath == null ||
              gm.portraitPath!.isEmpty ||
              FamilyHubState._isFamilyStorageRef(gm.portraitPath))) {
        await _copyProfileAvatarToClan(
          sourceRef: selfAvatar,
          clanId: cid!,
          clanPersonId: clanPid,
          media: media,
        );
        if (epoch != _accountEpoch || isExploreMode) return;
      }
    }

    // 2. Các bản ghi Gia đình (chỉ thay trong phạm vi Gia đình và đúng bản ghi).
    if (familyStillActive()) {
      final familyPersonIds = <String>{
        for (final m in spaceSettings(AppSpace.family).members)
          if (m.effectivePersonId.isNotEmpty) m.effectivePersonId,
      };
      for (final entry in _persons.entries.toList()) {
        if (!familyStillActive()) break;
        if (!familyPersonIds.contains(entry.key)) continue;
        final av = entry.value.avatarPath;
        if (av != null && isLocalCacheRef(av)) {
          try {
            final ref = await media.copyOrReuploadRef(
              av,
              targetSpaceScope: 'family',
              targetSpaceId: famId!,
              targetCategory: 'avatars',
              targetRecordId: entry.key,
              fieldName: 'avatarPath',
              isExploreMode: isExploreMode,
            );
            if (!familyStillActive()) return;
            replaceMediaRef(
              av,
              ref,
              onlySpace: AppSpace.family,
              onlyCollection: 'persons',
              onlyRecordId: entry.key,
            );
          } catch (_) {}
        }
      }
      for (final a in List<HeritageArticle>.from(_heritageArticles)) {
        if (!familyStillActive()) break;
        if (a.spaceOwner != AppSpace.family) continue;
        final refs = <String>{
          ...a.imagePaths,
          if (a.imagePath != null) a.imagePath!,
        };
        for (final pth in refs) {
          if (!familyStillActive()) break;
          if (!isLocalCacheRef(pth)) continue;
          try {
            final ref = await media.copyOrReuploadRef(
              pth,
              targetSpaceScope: 'family',
              targetSpaceId: famId!,
              targetCategory: 'heritage',
              targetRecordId: a.id,
              fieldName: 'imagePaths',
              isExploreMode: isExploreMode,
            );
            if (!familyStillActive()) return;
            replaceMediaRef(
              pth,
              ref,
              onlySpace: AppSpace.family,
              onlyCollection: 'heritageArticles',
              onlyRecordId: a.id,
            );
          } catch (_) {}
        }
      }
      for (final a in List<HomeAppliance>.from(_appliances)) {
        if (!familyStillActive()) break;
        for (final pth in a.photos) {
          if (!familyStillActive()) break;
          if (!isLocalCacheRef(pth)) continue;
          try {
            final ref = await media.copyOrReuploadRef(
              pth,
              targetSpaceScope: 'family',
              targetSpaceId: famId!,
              targetCategory: 'appliances',
              targetRecordId: a.id,
              fieldName: 'photos',
              isExploreMode: isExploreMode,
            );
            if (!familyStillActive()) return;
            replaceMediaRef(
              pth,
              ref,
              onlySpace: AppSpace.family,
              onlyCollection: 'appliances',
              onlyRecordId: a.id,
            );
          } catch (_) {}
        }
      }
      for (final v in List<MedicalVisit>.from(_medicalVisits)) {
        if (!familyStillActive()) break;
        final pth = v.prescriptionPhoto;
        if (pth == null || !isLocalCacheRef(pth)) continue;
        try {
          final ref = await media.copyOrReuploadRef(
            pth,
            targetSpaceScope: 'family',
            targetSpaceId: famId!,
            targetCategory: 'medical',
            targetRecordId: v.id,
            fieldName: 'prescriptionPhoto',
            isExploreMode: isExploreMode,
          );
          if (!familyStillActive()) return;
          replaceMediaRef(
            pth,
            ref,
            onlySpace: AppSpace.family,
            onlyCollection: 'medicalVisits',
            onlyRecordId: v.id,
          );
        } catch (_) {}
      }
      for (final r in List<TermResult>.from(_termResults)) {
        if (!familyStillActive()) break;
        final pth = r.photoPath;
        if (pth == null || !isLocalCacheRef(pth)) continue;
        try {
          final ref = await media.copyOrReuploadRef(
            pth,
            targetSpaceScope: 'family',
            targetSpaceId: famId!,
            targetCategory: 'education',
            targetRecordId: r.id,
            fieldName: 'photoPath',
            isExploreMode: isExploreMode,
          );
          if (!familyStillActive()) return;
          replaceMediaRef(
            pth,
            ref,
            onlySpace: AppSpace.family,
            onlyCollection: 'termResults',
            onlyRecordId: r.id,
          );
        } catch (_) {}
      }
    }

    // 3. Các bản ghi Dòng họ (chỉ thay trong phạm vi Dòng họ và đúng bản ghi).
    if (clanStillActive()) {
      final clanSide = spaceSettings(AppSpace.clan).clanSide;
      for (final m in List<ClanMember>.from(genealogy.members)) {
        if (!clanStillActive()) break;
        if (!isClanSide(m.side, clanSide)) continue;
        if (!canEditTreePerson(m.id) && !canSelfEditTreePerson(m.id)) continue;
        final pRef = m.portraitPath;
        if (pRef != null &&
            (isLocalCacheRef(pRef) || FamilyHubState._isFamilyStorageRef(pRef))) {
          try {
            final ref = await media.copyOrReuploadRef(
              pRef,
              targetSpaceScope: 'clan',
              targetSpaceId: cid!,
              targetCategory: 'genealogy',
              targetRecordId: m.id,
              fieldName: 'portraitPath',
              isExploreMode: isExploreMode,
            );
            if (!clanStillActive()) return;
            if (!FamilyHubState._isFamilyStorageRef(ref)) {
              _setClanAvatarLocal(m.id, ref);
              _commit();
            }
          } catch (_) {}
        }
        final bRef = m.burialPhotoPath;
        if (clanStillActive() &&
            canEditTreePerson(m.id) &&
            bRef != null &&
            (isLocalCacheRef(bRef) || FamilyHubState._isFamilyStorageRef(bRef))) {
          try {
            final ref = await media.copyOrReuploadRef(
              bRef,
              targetSpaceScope: 'clan',
              targetSpaceId: cid!,
              targetCategory: 'genealogy',
              targetRecordId: m.id,
              fieldName: 'burialPhotoPath',
              isExploreMode: isExploreMode,
            );
            if (!clanStillActive()) return;
            final cur = genealogy.findMember(m.id);
            if (cur != null && cur.burialPhotoPath == bRef && ref != bRef) {
              _suppressGenealogyListener = true;
              try {
                genealogy.updateMember(cur.copyWith(burialPhotoPath: ref));
              } finally {
                _suppressGenealogyListener = false;
              }
              _commit();
            }
          } catch (_) {}
        }
      }
      if (clanStillActive() && canEditHeritage(AppSpace.clan)) {
        for (final a in List<HeritageArticle>.from(_heritageArticles)) {
          if (!clanStillActive()) break;
          if (a.spaceOwner != AppSpace.clan) continue;
          final refs = <String>{
            ...a.imagePaths,
            if (a.imagePath != null) a.imagePath!,
          };
          for (final pth in refs) {
            if (!clanStillActive()) break;
            if (!isLocalCacheRef(pth)) continue;
            try {
              final ref = await media.copyOrReuploadRef(
                pth,
                targetSpaceScope: 'clan',
                targetSpaceId: cid!,
                targetCategory: 'heritage',
                targetRecordId: a.id,
                fieldName: 'imagePaths',
                isExploreMode: isExploreMode,
              );
              if (!clanStillActive()) return;
              replaceMediaRef(
                pth,
                ref,
                onlySpace: AppSpace.clan,
                onlyCollection: 'heritageArticles',
                onlyRecordId: a.id,
              );
            } catch (_) {}
          }
        }
      }
      for (final s
          in List<ScholarshipSubmission>.from(_scholarshipSubmissions)) {
        if (!clanStillActive()) break;
        final pth = s.photoPath;
        if (pth == null || !isLocalCacheRef(pth)) continue;
        final allowed = canReviewScholarship ||
            (!clanRole.isViewer &&
                s.submittedById == clanPid &&
                s.status != 'approved');
        if (!allowed) continue;
        try {
          final ref = await media.copyOrReuploadRef(
            pth,
            targetSpaceScope: 'clan',
            targetSpaceId: cid!,
            targetCategory: 'scholarship',
            targetRecordId: s.id,
            fieldName: 'photoPath',
            isExploreMode: isExploreMode,
          );
          if (!clanStillActive()) return;
          replaceMediaRef(
            pth,
            ref,
            onlySpace: AppSpace.clan,
            onlyCollection: 'scholarshipSubmissions',
            onlyRecordId: s.id,
          );
        } catch (_) {}
      }
      if (clanStillActive() && canReviewScholarship) {
        for (final a in List<ScholarshipAward>.from(_scholarshipAwards)) {
          if (!clanStillActive()) break;
          final pth = a.photoPath;
          final isNonAwardScholarshipRef = pth != null &&
              pth.contains('/media/scholarship/') &&
              !pth.contains('/media/scholarship/${a.id}/') &&
              !pth.contains('/media/scholarship/aw_');
          if (pth == null ||
              (!isLocalCacheRef(pth) && !isNonAwardScholarshipRef)) {
            continue;
          }
          try {
            final ref = await media.copyOrReuploadRef(
              pth,
              targetSpaceScope: 'clan',
              targetSpaceId: cid!,
              targetCategory: 'scholarship',
              targetRecordId: a.id,
              fieldName: 'photoPath',
              isExploreMode: isExploreMode,
            );
            if (!clanStillActive()) return;
            replaceMediaRef(
              pth,
              ref,
              onlySpace: AppSpace.clan,
              onlyCollection: 'scholarshipAwards',
              onlyRecordId: a.id,
            );
          } catch (_) {}
        }
      }
      if (clanStillActive() &&
          (clanRole.hasDuty('treasurer') || clanRole.hasDuty('scholarship'))) {
        for (final e in List<FundEntry>.from(_fundEntries)) {
          if (!clanStillActive()) break;
          final pth = e.receiptPath;
          if (pth == null || !isLocalCacheRef(pth)) continue;
          try {
            final ref = await media.copyOrReuploadRef(
              pth,
              targetSpaceScope: 'clan',
              targetSpaceId: cid!,
              targetCategory: 'fund',
              targetRecordId: e.id,
              fieldName: 'receiptPath',
              isExploreMode: isExploreMode,
            );
            if (!clanStillActive()) return;
            replaceMediaRef(
              pth,
              ref,
              onlySpace: AppSpace.clan,
              onlyCollection: 'fundEntries',
              onlyRecordId: e.id,
            );
          } catch (_) {}
        }
      }
    }
  }
}
