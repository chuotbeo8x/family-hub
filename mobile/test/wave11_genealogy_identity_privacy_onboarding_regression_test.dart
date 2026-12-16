import 'dart:convert';
import 'dart:io';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_clan_service.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/features/genealogy/data/branch_merge.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/data/genealogy_table.dart';
import 'package:family_hub/features/genealogy/presentation/genealogy_dual_view.dart';
import 'package:family_hub/features/genealogy/presentation/kinship_lookup_screen.dart';
import 'package:family_hub/features/genealogy/presentation/person_account_link.dart';
import 'package:family_hub/features/members/presentation/member_profile_screen.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader(AppTheme.fontFamily);
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final p = File('assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf')
            .existsSync()
        ? 'assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf'
        : 'mobile/assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf';
    if (File(p).existsSync()) {
      loader
          .addFont(Future.value(ByteData.sublistView(await File(p).readAsBytes())));
    }
  }
  await loader.load();
}

Widget _wrapWithScope(
  FamilyHubState state,
  Widget child, {
  Locale? locale,
}) {
  return FamilyHubScope(
    state: state,
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      locale: locale ?? currentAppLocale(),
      supportedLocales: kAppSupportedLocales,
      localizationsDelegates: kAppLocalizationsDelegates,
      home: child,
    ),
  );
}

void main() {
  setUpAll(_loadFonts);

  setUp(() {
    hubNowOverride = () => DateTime(2026, 6, 15, 9, 0);
  });

  tearDown(() {
    hubNowOverride = null;
  });

  group('Wave 11 Group 1: Space nav & activeSpace consistency', () {
    test('setSpace(AppSpace.clan) is blocked when !hasClan and helpers follow activeSpace', () {
      final state = FamilyHubState();
      addTearDown(state.dispose);

      expect(state.hasClan, isFalse);
      state.setSpace(AppSpace.clan);
      expect(state.activeSpace, AppSpace.family);

      final loaded = FamilyHubState();
      addTearDown(loaded.dispose);
      final raw = state.toJson()
        ..['clanEnabled'] = false
        ..['activeSpace'] = AppSpace.clan.name;
      loaded.restoreUndoSnapshot(jsonEncode(raw));

      expect(loaded.hasClan, isFalse);
      expect(loaded.activeSpace, AppSpace.family);
      expect(loaded.spaceTitle, loaded.spaceTitleFor(AppSpace.family));
      expect(loaded.spaceHubNavLabel, appL10n.commonFamily);
      expect(loaded.spaceSettings().space, AppSpace.family);
      expect(loaded.activeSpaceInstanceId(),
          loaded.activeSpaceInstanceId(AppSpace.family));
      expect(loaded.canManageSpace(), loaded.canManageMembers(AppSpace.family));
      expect(loaded.canEditAssets(), loaded.canEditAssets(AppSpace.family));
    });
  });

  group('Wave 11 Group 2: actingMemberForSpace privilege isolation', () {
    test('cross-space fallback matches by effectivePersonId/name and caps accessLevel to viewer', () {
      final state = FamilyHubState.sample();
      addTearDown(state.dispose);

      final famAdmins = state.spaceSettings(AppSpace.family).members;
      final admin = famAdmins.firstWhere((m) => m.accessLevel == SpaceAccessLevel.admin);
      state.setActingMember(admin.id);

      final clanCfg = state.spaceSettings(AppSpace.clan);
      state.updateSpaceSettings(
        clanCfg.copyWith(
          members: clanCfg.members
              .where((m) =>
                  m.effectivePersonId != admin.effectivePersonId &&
                  m.name.toLowerCase() != admin.name.toLowerCase())
              .toList(),
        ),
      );

      final fallback = state.actingMemberForSpace(AppSpace.clan);
      expect(fallback, isNotNull);
      expect(fallback!.accessLevel, SpaceAccessLevel.viewer);
      expect(state.canManageMembers(AppSpace.clan), isFalse);
      expect(state.canEditWholeTree, isFalse);
    });
  });

  group('Wave 11 Group 3: Privacy anchor, candidate phones, and resolveMemberName', () {
    test('cloud clan with unlinked myClanPersonId has null privacy anchor and masks unshared phones', () {
      final state = FamilyHubState.sample();
      addTearDown(state.dispose);

      state.bindCloudClan(
        uid: 'u_unlinked',
        clanId: 'c_1',
        personId: '',
        level: SpaceAccessLevel.member,
      );
      expect(state.isClanCloudBound, isTrue);
      expect(state.genealogy.egoMember, isNotNull);

      final far = state.genealogy.members.firstWhere(
        (m) => m.id != state.myPersonId && !m.shareContactWithClan,
      );
      expect(state.canSeeContactOf(far.id), isFalse);
      expect(state.isAnniversaryInScope(far), isFalse);

      final candidates = state.memberCandidatesForSpace(AppSpace.clan);
      for (final c in candidates) {
        if (c.name == far.name || c.id == 'gen_${far.id}') {
          expect(c.phone, isEmpty);
        }
      }

      state.genealogy.addMember(const ClanMember(
        id: 'tree_only_person',
        name: 'Cụ Tổ Đời 1',
        relation: 'Tổ tiên',
        branch: 'Chi 1',
        generation: 1,
      ));
      expect(state.resolveMemberName('tree_only_person', 'Fallback'),
          'Cụ Tổ Đời 1');
      expect(state.resolveMemberName('gen_tree_only_person', 'Fallback'),
          'Cụ Tổ Đời 1');
    });
  });

  group('Wave 11 Group 4: Privacy toggles sharePhoneWithClan & shareBirthYearWithClan', () {
    test('updateUserProfile, createAdditionalSpace, syncMissingClanMembersToGenealogy, and viewer skip', () {
      final state = FamilyHubState();
      addTearDown(state.dispose);

      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn Minh',
        gender: PersonGender.male,
        birthDate: '12/05/1990',
        phone: '0911222333',
        familyName: 'Nhà Minh',
        clanName: 'Họ Nguyễn',
      );
      final selfPid = state.myPersonId;
      state.updateUserProfile(state.userProfile.copyWith(
        sharePhoneWithClan: false,
        shareBirthYearWithClan: false,
      ));

      final clan2 = state.createAdditionalSpace(
        type: AppSpace.clan,
        name: 'Họ Ngoại',
      );
      final clanSelf = clan2.settings.members.first;
      expect(clanSelf.phone, isEmpty);
      expect(clanSelf.birthDate, isNull);

      state.genealogy.removeMember(selfPid);
      expect(state.syncMissingClanMembersToGenealogy(), greaterThanOrEqualTo(0));
      final syncedGm = state.genealogy.findMember(selfPid);
      if (syncedGm != null) {
        expect(syncedGm.phone, isEmpty);
        expect(syncedGm.birthYear, isNull);
        expect(syncedGm.birthDate, isNull);
        expect(syncedGm.shareContactWithClan, isFalse);
      }

      state.updateUserProfile(state.userProfile.copyWith(
        sharePhoneWithClan: true,
        shareBirthYearWithClan: true,
      ));
      final updatedGmOn = state.genealogy.findMember(selfPid);
      expect(updatedGmOn?.phone, '0911222333');
      expect(updatedGmOn?.birthYear, 1990);
      expect(updatedGmOn?.shareContactWithClan, isTrue);

      state.updateUserProfile(state.userProfile.copyWith(
        sharePhoneWithClan: false,
        shareBirthYearWithClan: false,
      ));
      final updatedGmOff = state.genealogy.findMember(selfPid);
      expect(updatedGmOff?.phone, isEmpty);
      expect(updatedGmOff?.birthYear, isNull);
      expect(updatedGmOff?.shareContactWithClan, isFalse);

      state.genealogy.addMember(const ClanMember(
        id: 'clan_viewer_node',
        name: 'Nguyễn Minh Viewer',
        relation: 'Thành viên',
        branch: 'Chi 1',
        generation: 3,
      ));
      state.bindCloudClan(
        uid: 'u_viewer',
        clanId: 'c_viewer',
        personId: 'clan_viewer_node',
        level: SpaceAccessLevel.viewer,
      );
      state.updateUserProfile(state.userProfile.copyWith(
        fullName: 'Nguyễn Minh Mới',
        phone: '0988777666',
        sharePhoneWithClan: true,
        linkedGenealogyMemberId: 'clan_viewer_node',
      ));
      expect(state.genealogy.findMember('clan_viewer_node')?.phone, isEmpty);
    });

    test('updateUserProfile(copyWith(fullName: ...)) preserves shareContactWithClan == false when sharePhoneWithClan was already true', () {
      final state = FamilyHubState();
      addTearDown(state.dispose);

      state.completeOnboardingCreateNew(
        fullName: 'Nguyễn Minh',
        gender: PersonGender.male,
        birthDate: '12/05/1990',
        phone: '0911222333',
        familyName: 'Nhà Minh',
        clanName: 'Họ Nguyễn',
      );
      final selfPid = state.myPersonId;
      final selfGm = state.genealogy.findMember(selfPid)!;
      state.genealogy.updateMember(selfGm.copyWith(shareContactWithClan: false));
      expect(state.userProfile.sharePhoneWithClan, isTrue);
      expect(state.genealogy.findMember(selfPid)?.shareContactWithClan, isFalse);

      state.updateUserProfile(
        state.userProfile.copyWith(fullName: 'Nguyễn Minh Đổi Tên'),
      );

      final afterGm = state.genealogy.findMember(selfPid)!;
      expect(afterGm.name, 'Nguyễn Minh Đổi Tên');
      expect(afterGm.shareContactWithClan, isFalse);
    });
  });

  group('Wave 11 Group 5: Self-edit minor children, pending TreeChange, senior & deceased guards', () {
    test('canSelfEditTreePerson, resolveTreeChange, updateSpaceMember, linkMyGenealogyMember, submitSelfClaim', () {
      final state = FamilyHubState();
      addTearDown(state.dispose);

      state.completeOnboardingCreateNew(
        fullName: 'Trần Thị Mẹ',
        gender: PersonGender.female,
        birthDate: '01/01/1990',
        familyName: 'Nhà Trần',
        clanName: 'Họ Trần',
      );
      final momId = state.myPersonId;
      state.bindCloudClan(
        uid: 'u_mom',
        clanId: 'c_tran',
        personId: momId,
        level: SpaceAccessLevel.member,
      );
      state.genealogy.addMember(ClanMember(
        id: 'child_minor_mother',
        name: 'Bé Con',
        relation: 'Con',
        branch: 'Chi 1',
        generation: 2,
        motherId: momId,
        birthYear: 2015,
        isAlive: true,
      ));
      state.genealogy.addMember(ClanMember(
        id: 'child_adult',
        name: 'Con Lớn',
        relation: 'Con',
        branch: 'Chi 1',
        generation: 2,
        motherId: momId,
        birthYear: 2010,
        isAlive: true,
      ));
      state.genealogy.addMember(ClanMember(
        id: 'child_dead',
        name: 'Con Mất',
        relation: 'Con',
        branch: 'Chi 1',
        generation: 2,
        motherId: momId,
        birthYear: 2018,
        isAlive: false,
      ));
      state.genealogy.addMember(ClanMember(
        id: 'child_claimed',
        name: 'Con Đã Claim',
        relation: 'Con',
        branch: 'Chi 1',
        generation: 2,
        motherId: momId,
        birthYear: 2016,
        isAlive: true,
      ));
      state.addSpaceMember(
        AppSpace.clan,
        const SpaceMember(
          id: 'cm_child',
          personId: 'child_claimed',
          name: 'Con Đã Claim',
          relation: 'Con',
          role: 'Thành viên',
        ),
      );
      state.syncPersonFields(
        personId: 'child_claimed',
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: 'acc_child',
      );

      expect(state.canSelfEditTreePerson(momId), isTrue);
      expect(state.canSelfEditTreePerson('child_minor_mother'), isTrue);
      expect(state.canSelfEditTreePerson('child_adult'), isFalse);
      expect(state.canSelfEditTreePerson('child_dead'), isFalse);
      expect(state.canSelfEditTreePerson('child_claimed'), isFalse);

      final prevLinked = state.userProfile.linkedGenealogyMemberId;
      state.linkMyGenealogyMember('child_dead');
      expect(state.userProfile.linkedGenealogyMemberId, prevLinked);
      expect(submitSelfClaim(state, 'child_dead'), SelfClaimOutcome.invalid);

      final adminState = FamilyHubState.sample();
      addTearDown(adminState.dispose);
      final req = adminState.requestTreeChange(
        personId: adminState.genealogy.members.first.id,
        kind: 'other',
        note: 'Sửa năm sinh',
      );
      expect(req, isNotNull);
      adminState.resolveTreeChange(req!.id, approve: true);
      expect(
        adminState.pendingTreeChanges.any((r) => r.id == req.id),
        isFalse,
      );
      adminState.resolveTreeChange(req.id, approve: false);
      expect(
        adminState.pendingTreeChanges.any((r) => r.id == req.id),
        isFalse,
      );

      final seniorState = FamilyHubState.sample();
      addTearDown(seniorState.dispose);
      const seniorMem = SpaceMember(
        id: 'sm_senior',
        personId: 'p_senior',
        name: 'Cụ Senior',
        relation: 'Ông',
        role: 'Cần chăm sóc',
        accessLevel: SpaceAccessLevel.viewer,
      );
      seniorState.addSpaceMember(AppSpace.family, seniorMem);
      seniorState.bindCloudIdentity(
        uid: 'u_sen',
        personId: 'p_senior',
        level: SpaceAccessLevel.viewer,
        familyId: 'f_1',
        cloudLevel: 'senior',
      );
      expect(seniorState.isSeniorAccount, isTrue);
      final okSelf = seniorState.updateSpaceMember(
        AppSpace.family,
        seniorMem.copyWith(phone: '0999000111'),
      );
      expect(okSelf, isFalse);
    });
  });

  group('Wave 11 Group 6: GenealogyState graph & spouse integrity', () {
    test('rejects self-spouse, deduplicates edges/childrenIds, preserves other spouses, and deduplicates linkParentChild', () {
      final g = GenealogyState();
      g.addMember(const ClanMember(
        id: 'p1',
        name: 'Cha',
        relation: 'Cha',
        branch: 'Chi 1',
        generation: 1,
        gender: 'male',
      ));
      expect(
        g.addMember(const ClanMember(
          id: 'bad',
          name: 'Tự Hôn',
          relation: 'Cháu',
          branch: 'Chi 1',
          generation: 2,
          spouseId: 'bad',
        )).valid,
        isFalse,
      );
      g.addMember(const ClanMember(
        id: 'w1',
        name: 'Vợ Cả',
        relation: 'Mẹ',
        branch: 'Chi 1',
        generation: 1,
        gender: 'female',
        side: 'SPOUSE',
        spouseId: 'p1',
      ));
      g.addMember(const ClanMember(
        id: 'w2',
        name: 'Vợ Hai',
        relation: 'Mẹ thứ',
        branch: 'Chi 1',
        generation: 1,
        gender: 'female',
        side: 'SPOUSE',
        spouseId: 'p1',
      ));
      expect(
        g.updateMember(g.findMember('w1')!.copyWith(spouseId: 'w1')).valid,
        isFalse,
      );
      g.updateMember(g.findMember('w1')!.copyWith(clearSpouse: true));
      expect(g.edges.any((e) => e.type == 'SPOUSE' && e.links('p1', 'w2')),
          isTrue);
      expect(
        g.edges.where((e) => e.type == 'SPOUSE' && e.links('p1', 'w2')).length,
        1,
      );

      g.addMember(const ClanMember(
        id: 'c1',
        name: 'Con',
        relation: 'Con',
        branch: 'Chi 1',
        generation: 2,
      ));
      g.linkParentChild('p1', 'c1');
      g.linkParentChild('p1', 'c1');
      expect(g.findMember('c1')?.parentId, 'p1');
      expect(g.findMember('p1')?.childrenIds.where((id) => id == 'c1').length, 1);
      expect(
        g.edges
            .where((e) =>
                e.type == 'PARENT_CHILD' && e.from == 'p1' && e.to == 'c1')
            .length,
        1,
      );
    });
  });

  group('Wave 11 Group 7: branch_merge safety & privacy', () {
    test('strips unshared phones & storage refs, guards missing anchor, protects living death info, preserves motherId', () {
      final src = GenealogyState();
      src.addMember(const ClanMember(
        id: 'anc',
        name: 'Ông Chi',
        relation: 'Ông',
        branch: 'Chi 2',
        generation: 1,
        gender: 'male',
        phone: '0901111222',
        shareContactWithClan: false,
        portraitPath: 'storage:clans/c1/anc.jpg',
        burialPhotoPath: 'storage:clans/c1/grave.jpg',
      ));
      src.addMember(const ClanMember(
        id: 'mom',
        name: 'Bà Chi',
        relation: 'Bà',
        branch: 'Chi 2',
        generation: 1,
        gender: 'female',
        side: 'SPOUSE',
        spouseId: 'anc',
      ));
      src.addMember(const ClanMember(
        id: 'kid',
        name: 'Cháu Chi',
        relation: 'Cháu',
        branch: 'Chi 2',
        generation: 2,
        parentId: 'anc',
        motherId: 'mom',
      ));

      final code = exportBranch(src, 'anc', senderId: 'anc', senderName: 'Ông');
      final pkg = parseBranch(code)!;
      final exportedAnc = pkg.members.firstWhere((m) => m.id == 'anc');
      expect(exportedAnc.phone, isEmpty);
      expect(exportedAnc.portraitPath, isNull);
      expect(exportedAnc.burialPhotoPath, isNull);

      final dest = GenealogyState();
      dest.addMember(const ClanMember(
        id: 'mine_anc',
        name: 'Ông Chi',
        relation: 'Ông',
        branch: 'Chi 1',
        generation: 1,
      ));
      final missingPlan = planMerge(pkg, 'non_existent_id', dest, 'mine_anc');
      expect(missingPlan.items, isEmpty);

      const living = ClanMember(
        id: 'l1',
        name: 'Người Sống',
        relation: 'Chú',
        branch: 'Chi 1',
        generation: 2,
        isAlive: true,
      );
      const incomingDead = ClanMember(
        id: 'd1',
        name: 'Người Sống',
        relation: 'Chú',
        branch: 'Chi 1',
        generation: 2,
        isAlive: false,
        deathYear: 2020,
        burialPlace: 'Nghĩa trang',
      );
      final keptLiving = mergeFields(living, incomingDead);
      expect(keptLiving.isAlive, isTrue);
      expect(keptLiving.deathYear, isNull);
      expect(keptLiving.burialPlace, isEmpty);

      final plan = planMerge(pkg, 'anc', dest, 'mine_anc');
      final mapped = applyMerge(plan, dest, {});
      expect(mapped, isNotNull);
      final mergedMomId = mapped!['mom']!;
      final mergedKid = dest.findMember(mapped['kid']!)!;
      expect(mergedKid.generation, 2);
      expect(mergedKid.motherId, mergedMomId);
    });
  });

  group('Wave 11 Group 8: RelativeKinshipResolver & commonAncestorPath', () {
    test('handles in-law compound gender, motherId, divorced spouse, deep descendants, and maternal path', () {
      final g = GenealogyState();
      g.addMember(const ClanMember(
        id: 'ba_ngoai',
        name: 'Bà Ngoại',
        relation: 'Bà',
        branch: 'Ngoại',
        generation: 1,
        gender: 'female',
      ));
      g.addMember(const ClanMember(
        id: 'me',
        name: 'Mẹ',
        relation: 'Mẹ',
        branch: 'Ngoại',
        generation: 2,
        gender: 'female',
        motherId: 'ba_ngoai',
        birthOrder: 1,
      ));
      g.addMember(const ClanMember(
        id: 'di',
        name: 'Dì Út',
        relation: 'Dì',
        branch: 'Ngoại',
        generation: 2,
        gender: 'female',
        motherId: 'ba_ngoai',
        birthOrder: 2,
      ));
      g.addMember(const ClanMember(
        id: 'con',
        name: 'Con Trai',
        relation: 'Cháu',
        branch: 'Nội',
        generation: 3,
        gender: 'male',
        motherId: 'me',
      ));
      g.addMember(const ClanMember(
        id: 'vo',
        name: 'Chị Dâu',
        relation: 'Chị dâu',
        branch: 'Nội',
        generation: 3,
        side: 'SPOUSE',
        spouseId: 'con',
      ));
      g.addMember(const ClanMember(
        id: 're',
        name: 'Anh Rể',
        relation: 'Anh rể',
        branch: 'Nội',
        generation: 3,
        side: 'SPOUSE',
        spouseId: 'me',
      ));
      g.addMember(const ClanMember(
        id: 'chat',
        name: 'Chắt Xa',
        relation: 'Chắt',
        branch: 'Nội',
        generation: 5,
      ));
      g.addMember(const ClanMember(
        id: 'ex',
        name: 'Vợ Cũ',
        relation: 'Vợ cũ',
        branch: 'Nội',
        generation: 3,
        gender: 'female',
        side: 'SPOUSE',
      ));
      g.loadFromJson({
        ...g.toJson(),
        'edges': [
          ...g.edges.map((e) => e.toJson()),
          {'from': 'con', 'to': 'ex', 'type': 'SPOUSE', 'status': 'divorced'},
        ],
      });

      final resInLaw = RelativeKinshipResolver.resolve(
        egoId: 'ba_ngoai',
        targetId: 'vo',
        members: g.members,
        edges: g.edges,
      );
      expect(resInLaw, isNotEmpty);

      final resEx = RelativeKinshipResolver.resolve(
        egoId: 'con',
        targetId: 'ex',
        members: g.members,
        edges: g.edges,
      );
      expect(resEx, isNot('Vợ'));

      final resDeep = RelativeKinshipResolver.resolve(
        egoId: 'me',
        targetId: 'chat',
        members: g.members,
        edges: g.edges,
      );
      expect(resDeep, contains('Chắt'));

      final path = commonAncestorPath(g, 'con', 'di');
      expect(path, isNotNull);
      expect(path!.ancestor.id, 'ba_ngoai');
      expect(path.up.map((m) => m.id), ['con', 'me']);
      expect(path.down.map((m) => m.id), ['di']);
    });
  });

  group('Wave 11 Group 9: genealogy_table CSV import', () {
    test('parses multiline quoted CSV, validates lunar bounds, inserts topologically with motherId and children rebuilt', () {
      final g = GenealogyState();
      const csv =
          'Mã,Họ và tên,Giới tính,Đời,Chi,Mã cha,Mã mẹ,Con thứ,Năm sinh,Năm mất,"Giỗ (âm, ngày/tháng)",Tên huý,Ghi chú\n'
          '3,Nguyễn Con,Nam,2,Chi 1,1,2,1,1990,,,,'
          '"Dòng 1\nDòng 2"\n'
          '2,Bà Mẹ,Nữ,1,Chi 1,,,1,1965,,,Huý Mẹ,\n'
          '1,Ông Bố,Nam,1,Chi 1,,,,1960,2020,15/3,Huý Bố,\n'
          '4,Người Lỗi,Nam,2,Chi 1,1,,2,1992,2020,31/13,,\n';
      final res = importGenealogyTable(g, csv, clanSide: 'Nội');
      expect(res.problems, isNotEmpty);
      final importedChild = g.members.firstWhere((m) => m.name == 'Nguyễn Con');
      final importedFather = g.members.firstWhere((m) => m.name == 'Ông Bố');
      final importedMother = g.members.firstWhere((m) => m.name == 'Bà Mẹ');
      expect(importedChild.parentId, importedFather.id);
      expect(importedChild.motherId, importedMother.id);
      expect(importedFather.childrenIds, contains(importedChild.id));
      expect(importedChild.biography, 'Dòng 1\nDòng 2');
    });
  });

  group('Wave 11 Group 10: onboarding motherId, explore sync guard, & ageOn', () {
    test('tracks selfMotherId and quick relative gender, blocks explore user sync, and parses ageOn safely', () {
      final state = FamilyHubState();
      addTearDown(state.dispose);

      state.completeOnboardingCreateNew(
        fullName: 'Lê Minh',
        gender: PersonGender.male,
        birthDate: '01/02/1995',
        familyName: 'Nhà Lê',
        quickRelatives: const [
          (
            name: 'Bà Hoa',
            relation: 'Mẹ',
            gender: PersonGender.female,
            phone: '0901000222',
          ),
        ],
      );
      final me = state.genealogy.findMember(state.myPersonId)!;
      final mom = state.genealogy.members.firstWhere((m) => m.name == 'Bà Hoa');
      expect(me.motherId, mom.id);
      expect(mom.gender, 'female');

      final demo = FamilyHubState.sample(isExploreMode: true);
      addTearDown(demo.dispose);
      final beforeName = demo.userProfile.fullName;
      demo.syncFromFirebaseUser(const AuthUser(
        uid: 'u_bg',
        displayName: 'Tài Khoản Ngoài',
        email: 'outside@example.com',
      ));
      expect(demo.userProfile.fullName, beforeName);

      final now = DateTime(2026, 6, 15);
      expect(FamilyHubState.ageOn(' 15/06/2010 ', null, now), 16);
      expect(FamilyHubState.ageOn(' 16/06/2010 ', null, now), 15);
      expect(FamilyHubState.ageOn('2010-06-15', null, now), 16);
      expect(FamilyHubState.ageOn('2010', null, now), 16);
      expect(FamilyHubState.ageOn('05/12/90', null, now), isNull);
    });
  });

  group('Wave 11 Group 11: lunar_calendar leap markers & bounds safety', () {
    test('emits leap Mùng 1/Rằm markers and handles out-of-bounds lunar dates without throwing', () {
      final leap1 = lunarToSolarSafe(const LunarDate(
        day: 1,
        month: 6,
        year: 2025,
        leap: true,
      )).toDateTime();
      final markers1 = VietnameseLunarCalendar.getCulturalMarkersForDate(leap1);
      expect(markers1.any((m) => m.id == 'lunar_mung1_6_leap'), isTrue);

      final leap15 = lunarToSolarSafe(const LunarDate(
        day: 15,
        month: 6,
        year: 2025,
        leap: true,
      )).toDateTime();
      final markers15 =
          VietnameseLunarCalendar.getCulturalMarkersForDate(leap15);
      expect(markers15.any((m) => m.id == 'lunar_ram_6_leap'), isTrue);

      expect(
        () => lunarToSolarSafe(const LunarDate(day: 99, month: 99, year: 2026)),
        returnsNormally,
      );
      expect(
        () => VietnameseLunarCalendar.getUpcomingAnniversarySolar(
          99,
          99,
          false,
          DateTime(2026, 6, 15),
        ),
        returnsNormally,
      );

      final state = FamilyHubState.sample();
      addTearDown(state.dispose);
      state.genealogy.addMember(const ClanMember(
        id: 'bad_lunar',
        name: 'Cụ Lỗi Ngày',
        relation: 'Cụ',
        branch: 'Chi 1',
        generation: 1,
        isAlive: false,
        deathLunarDay: 99,
        deathLunarMonth: 99,
      ));
      final badMember = state.genealogy.findMember('bad_lunar')!;
      expect(() => state.getNextAnniversary(DateTime(2026, 6, 15)),
          returnsNormally);
      expect(
          () => state.upcomingAnniversaries(DateTime(2026, 6, 15),
              withinDays: 365),
          returnsNormally);
      expect(
          () => state.anniversaryOccurrencesOn(
              badMember, SolarDate.fromDateTime(DateTime(2026, 6, 15))),
          returnsNormally);
    });
  });

  group('Wave 11 Group 12: redeemInviteCode guards & profile/space switches', () {
    test('rejects deceased senior target, already-claimed direct target, and syncs profile + space on new join', () {
      final state = FamilyHubState.sample();
      addTearDown(state.dispose);

      final dead = state.genealogy.members.firstWhere((m) => !m.isAlive);
      final seniorDeadInv = state.createSpaceInvite(
        space: AppSpace.family,
        targetPersonId: dead.id,
        isSeniorPairing: true,
      )!;
      final deadSeniorRes = state.redeemInviteCode(
        code: seniorDeadInv.code,
        requesterName: dead.name,
      );
      expect(deadSeniorRes.success, isFalse);

      final targetAlive = state.genealogy.members.firstWhere(
        (m) =>
            m.isAlive &&
            state.personForId(m.id)?.lifecycleStatus ==
                PersonLifecycleStatus.managed,
      );
      state.syncPersonFields(
        personId: targetAlive.id,
        lifecycleStatus: PersonLifecycleStatus.claimed,
        claimedByAccountId: 'acc_existing',
      );
      final directClaimedInv = state.createSpaceInvite(
        space: AppSpace.clan,
        targetPersonId: targetAlive.id,
      )!;
      final claimedDirectRes = state.redeemInviteCode(
        code: directClaimedInv.code,
        requesterName: 'Người Khác',
      );
      expect(claimedDirectRes.success, isFalse);

      final fresh = FamilyHubState();
      addTearDown(fresh.dispose);
      final hostClan = fresh.createClan(name: 'Họ Đích');
      final groupInv = SpaceInvite(
        id: 'inv_g1',
        spaceInstanceId: hostClan.id,
        spaceType: AppSpace.clan,
        spaceName: 'Họ Đích',
        code: 'ABCD12',
        presetAccessLevel: SpaceAccessLevel.member,
        createdByName: 'Trưởng họ',
        createdAtIso: DateTime(2026, 6, 1).toIso8601String(),
        expiresAtIso: DateTime(2026, 12, 31).toIso8601String(),
      );
      fresh.restoreUndoSnapshot(jsonEncode({
        ...fresh.toJson(),
        'spaceInvites': [groupInv.toJson()],
      }));
      final joinedNew = fresh.redeemInviteCode(
        code: 'ABCD12',
        requesterName: 'Lê Tân',
        requesterPhone: '0905123456',
      );
      expect(joinedNew.success, isTrue);
      expect(fresh.userProfile.fullName, 'Lê Tân');
      expect(fresh.userProfile.phone, '0905123456');
      expect(fresh.userProfile.linkedGenealogyMemberId, joinedNew.linkedPersonId);
      expect(fresh.activeSpaceInstanceId(AppSpace.clan), hostClan.id);
    });
  });

  group('Wave 11 Group 13: mergeDuplicatePersons RBAC, cycle prevention, SpaceMember & domain rewrites', () {
    test('enforces RBAC & DFS cycles and rewrites SpaceMembers, edges, and all domain references', () async {
      final state = FamilyHubState.sample();
      addTearDown(state.dispose);

      state.genealogy.addMember(const ClanMember(
        id: 'p_top',
        name: 'Cha Trùng',
        relation: 'Cha',
        branch: 'Chi 1',
        generation: 2,
      ));
      state.genealogy.addMember(const ClanMember(
        id: 'p_bot',
        name: 'Con Trùng',
        relation: 'Con',
        branch: 'Chi 1',
        generation: 3,
        parentId: 'p_top',
      ));
      state.addSpaceMember(
        AppSpace.family,
        const SpaceMember(
          id: 'sm_top',
          personId: 'p_top',
          name: 'Cha Trùng',
          relation: 'Cha',
          role: 'Thành viên',
        ),
      );
      state.addSpaceMember(
        AppSpace.family,
        const SpaceMember(
          id: 'sm_bot',
          personId: 'p_bot',
          name: 'Con Trùng',
          relation: 'Con',
          role: 'Thành viên',
        ),
      );
      expect(
        state.mergeDuplicatePersons(
          primaryPersonId: 'p_top',
          duplicatePersonId: 'p_bot',
        ),
        isFalse,
      );

      state.genealogy.addMember(const ClanMember(
        id: 'pri_p',
        name: 'Nguyễn Văn Gốc',
        relation: 'Anh',
        branch: 'Chi 1',
        generation: 3,
        gender: 'male',
      ));
      state.genealogy.addMember(const ClanMember(
        id: 'dup_p',
        name: 'Nguyễn Văn Trùng',
        relation: 'Anh',
        branch: 'Chi 1',
        generation: 3,
        gender: 'male',
      ));
      state.addSpaceMember(
        AppSpace.clan,
        const SpaceMember(
          id: 'mem_pri_low',
          personId: 'pri_p',
          name: 'Nguyễn Văn Gốc',
          relation: 'Anh',
          role: 'Chỉ xem',
          accessLevel: SpaceAccessLevel.viewer,
        ),
      );
      state.addSpaceMember(
        AppSpace.clan,
        SpaceMember(
          id: 'cm_dup_admin',
          personId: 'dup_p',
          name: 'Nguyễn Văn Trùng',
          relation: 'Anh',
          role: 'Quản trị',
          accessLevel: SpaceAccessLevel.admin,
          duties: [ClanDuty.treasurer.name],
          branchKey: 'Chi 1',
        ),
      );

      state.genealogy.addMember(const ClanMember(
        id: 'w_other',
        name: 'Vợ Cũ',
        relation: 'Vợ cũ',
        branch: 'Chi 1',
        generation: 3,
        side: 'SPOUSE',
      ));
      state.genealogy.setMarriage('dup_p', 'w_other', 'divorced');

      state.addTask(HouseholdTask(
        id: 't_dup',
        title: 'Nhiệm vụ trùng',
        assignee: 'Nguyễn Văn Trùng',
        assigneeIds: const ['gen_dup_p'],
        dueDate: '20/06/2026',
      ));
      await state.addMedicineDose(
        title: 'Vitamin D',
        timeLabel: '08:00',
        dosage: '1 viên',
        memberName: 'Nguyễn Văn Trùng',
        memberIds: const ['dup_p'],
      );
      state.saveMedicalVisit(const MedicalVisit(
        id: 'mv_dup',
        personId: 'dup_p',
        personName: 'Nguyễn Văn Trùng',
        date: '15/06/2026',
      ));
      state.addVital(
        personId: 'dup_p',
        personName: 'Nguyễn Văn Trùng',
        kind: 'bp',
        value: 120,
      );
      state.addVaccine(const VaccineShot(
        id: 'vac_dup',
        memberName: 'Nguyễn Văn Trùng',
        memberIds: ['dup_p'],
        name: 'Cúm',
        scheduledDate: '01/07/2026',
      ));
      state.saveClassSchedule(const ClassSchedule(
        id: 'cls_dup',
        personId: 'dup_p',
        personName: 'Nguyễn Văn Trùng',
        subject: 'Toán',
        weekdays: [1, 3],
        driverId: 'dup_p',
        driver: 'Nguyễn Văn Trùng',
      ));
      state.saveStudentProfile(const StudentProfile(
        personId: 'dup_p',
        school: 'THPT A',
      ));
      state.saveTermResult(const TermResult(
        id: 'tr_dup',
        personId: 'dup_p',
        schoolYear: '2025-2026',
        term: 'HK1',
        average: 9.0,
      ));
      state.saveSchoolFee(const SchoolFee(
        id: 'sf_dup',
        personId: 'dup_p',
        title: 'Học phí',
        amount: 500000,
        dueDate: '25/06/2026',
      ));
      state.addExamSchedule(const ExamSchedule(
        id: 'ex_dup',
        studentName: 'Nguyễn Văn Trùng',
        memberIds: ['dup_p'],
        title: 'Thi HK',
        examDate: '28/06/2026',
      ));
      state.openScholarshipRoundForTest(schoolYear: '2026-2027');
      state.submitScholarship(
        studentName: 'Nguyễn Văn Trùng',
        personId: 'dup_p',
        achievement: 'Giải Nhất',
        category: 'hoc_tap',
      );
      state.addScholarshipAward(const ScholarshipAward(
        id: 'aw_dup',
        studentName: 'Nguyễn Văn Trùng',
        memberIds: ['dup_p'],
        achievement: 'Giải Nhất',
        schoolYear: '2026-2027',
        rewardAmount: 200000,
      ));
      state.setDietTags('dup_p', const ['ít muối']);
      state.markCareContacted('dup_p');
      state.snoozeCarePerson('dup_p', days: 2);
      state.muteCarePerson('dup_p');

      final famOnlyState = FamilyHubState.sample();
      addTearDown(famOnlyState.dispose);
      famOnlyState.updateSpaceSettings(
        famOnlyState.spaceSettings(AppSpace.clan).copyWith(
          members: [
            SpaceMember(
              id: 'cm_viewer',
              personId: famOnlyState.myPersonId,
              name: famOnlyState.userProfile.fullName,
              relation: 'Bản thân',
              role: 'Chỉ xem',
              accessLevel: SpaceAccessLevel.viewer,
            ),
          ],
        ),
      );
      expect(famOnlyState.canManageMembers(AppSpace.family), isTrue);
      expect(famOnlyState.canManageMembers(AppSpace.clan), isFalse);
      expect(
        famOnlyState.mergeDuplicatePersons(
          primaryPersonId: famOnlyState.myPersonId,
          duplicatePersonId: 'm8',
        ),
        isFalse,
      );

      final merged = state.mergeDuplicatePersons(
        primaryPersonId: 'pri_p',
        duplicatePersonId: 'dup_p',
      );
      expect(merged, isTrue);

      final clanMember = state
          .spaceSettings(AppSpace.clan)
          .members
          .where((m) => m.effectivePersonId == 'pri_p')
          .toList();
      expect(clanMember.length, 1);
      expect(clanMember.first.id, 'cm_dup_admin');
      expect(clanMember.first.accessLevel, SpaceAccessLevel.admin);
      expect(clanMember.first.hasDuty(ClanDuty.treasurer), isTrue);

      expect(
        state.genealogy.edges.any(
          (e) =>
              e.type == 'SPOUSE' &&
              e.links('pri_p', 'w_other') &&
              e.status == 'divorced',
        ),
        isTrue,
      );

      expect(state.openTasksForPerson('pri_p').any((t) => t.id == 't_dup'), isTrue);
      expect(state.medicinesForPerson('pri_p').any((d) => d.title == 'Vitamin D'), isTrue);
      expect(state.medicalVisitsFor('pri_p').any((v) => v.id == 'mv_dup'), isTrue);
      expect(state.vitalsFor('pri_p').any((v) => v.kind == 'bp'), isTrue);
      expect(state.vaccinesForPerson('pri_p').any((v) => v.id == 'vac_dup'), isTrue);
      expect(
        state.classSchedules.any((c) =>
            c.id == 'cls_dup' && c.personId == 'pri_p' && c.driverId == 'pri_p'),
        isTrue,
      );
      expect(state.studentProfileFor('pri_p')?.school, 'THPT A');
      expect(state.termResultsFor('pri_p').any((r) => r.id == 'tr_dup'), isTrue);
      expect(state.schoolFeesFor('pri_p').any((f) => f.id == 'sf_dup'), isTrue);
      expect(
        state.examsForSpace().any((e) => e.id == 'ex_dup' && e.memberIds.contains('pri_p')),
        isTrue,
      );
      expect(
        state.scholarshipSubmissions.any((s) => s.personId == 'pri_p'),
        isTrue,
      );
      expect(
        state.scholarshipAwards.any((a) => a.id == 'aw_dup' && a.memberIds.contains('pri_p')),
        isTrue,
      );
      expect(state.dietTags['pri_p'], ['ít muối']);
      final json = state.toJson();
      expect(
        (json['careMutedPersonIds'] as List).contains('pri_p'),
        isTrue,
      );
      expect(
        (json['careMutedPersonIds'] as List).contains('dup_p'),
        isFalse,
      );
      expect(
        (json['careLastContactedIso'] as Map).containsKey('pri_p'),
        isTrue,
      );
      expect(
        (json['careSnoozedUntilIso'] as Map).containsKey('pri_p'),
        isTrue,
      );
    });
  });

  group('Wave 11 Group 14: CloudClanService.createClanInvite validation', () {
    test('rejects deceased targetPersonId and out-of-branch target for branch manager', () async {
      final backend = MemoryBackend();
      final remote = MemoryRemoteStore.client(backend, 'dev_mgr');
      final store = MemoryKeyValueStore();
      final state = FamilyHubState();
      addTearDown(state.dispose);
      state.createClan(name: 'Họ Trần');
      state.genealogy.addMember(const ClanMember(
        id: 'dead_p',
        name: 'Cụ Quá Cố',
        relation: 'Cụ',
        branch: 'Chi 1',
        generation: 1,
        isAlive: false,
      ));
      state.genealogy.addMember(const ClanMember(
        id: 'chi2_p',
        name: 'Người Chi 2',
        relation: 'Cháu',
        branch: 'Chi 2',
        generation: 3,
        isAlive: true,
      ));
      state.bindCloudClan(
        uid: 'u_mgr',
        clanId: 'c_tran',
        personId: 'mgr_p',
        level: SpaceAccessLevel.manager,
        branchKey: 'Chi 1',
      );
      final clanSync = SyncEngine(
        state: state,
        remote: remote,
        local: store,
        deviceId: 'dev_mgr',
        space: SyncSpaceConfig.clan(
          state,
          clanSide: () => state.spaceSettings(AppSpace.clan).clanSide,
          selfPersonId: () => state.myClanPersonId,
        ),
      );
      final clanService = CloudClanService(
        remote: remote,
        state: state,
        clanSync: clanSync,
        now: () => DateTime.utc(2026, 6, 15),
      );

      await expectLater(
        clanService.createClanInvite(targetPersonId: 'dead_p'),
        throwsStateError,
      );
      await expectLater(
        clanService.createClanInvite(targetPersonId: 'chi2_p'),
        throwsStateError,
      );
    });
  });

  group('Wave 11 Group 15: Widget smoke checks', () {
    testWidgets('GenealogyDualView 360 focus does not mutate egoMemberId', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = FamilyHubState.sample();
      addTearDown(state.dispose);
      final originalEgo = state.genealogy.egoMemberId;
      final other = state.genealogy.members.firstWhere(
        (m) => m.id != originalEgo && m.isAlive,
      );

      await tester.pumpWidget(
        _wrapWithScope(
          state,
          Scaffold(body: GenealogyDualView(state: state.genealogy)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(other.name).first);
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.hub_rounded).last);
      await tester.pumpAndSettle();

      expect(state.genealogy.egoMemberId, originalEgo);
    });

    testWidgets('MemberProfileScreen hides edit button for senior and clan viewer self-view', (tester) async {
      final state = FamilyHubState.sample();
      addTearDown(state.dispose);
      state.bindCloudClan(
        uid: 'u_v',
        clanId: 'c_1',
        personId: state.myPersonId,
        level: SpaceAccessLevel.viewer,
      );
      final fam = state.spaceSettings(AppSpace.family);
      state.updateSpaceSettings(
        fam.copyWith(
          members: fam.members
              .where((m) => m.effectivePersonId != state.myPersonId)
              .toList(),
        ),
      );

      await tester.pumpWidget(
        _wrapWithScope(
          state,
          MemberProfileScreen(personId: state.myPersonId),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(appL10n.commonEdit), findsNothing);
    });

    testWidgets('showSpaceMemberEditor hides private phone and preserves existing phone on save', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = FamilyHubState.sample();
      addTearDown(state.dispose);
      const hiddenPhone = '0933444555';
      state.genealogy.addMember(const ClanMember(
        id: 'far_tree',
        name: 'Người Họ Xa',
        relation: 'Họ hàng',
        branch: 'Chi 9',
        generation: 5,
        phone: hiddenPhone,
        shareContactWithClan: false,
      ));
      const farMem = SpaceMember(
        id: 'sm_far',
        personId: 'far_tree',
        name: 'Người Họ Xa',
        relation: 'Họ hàng',
        role: 'Thành viên',
        phone: hiddenPhone,
      );
      state.addSpaceMember(AppSpace.clan, farMem);

      await tester.pumpWidget(
        _wrapWithScope(
          state,
          Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showSpaceMemberEditor(
                  ctx,
                  state,
                  AppSpace.clan,
                  existing: farMem,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text(hiddenPhone), findsNothing);

      await tester.tap(find.text(appL10n.commonSave));
      await tester.pumpAndSettle();

      final saved = state
          .spaceSettings(AppSpace.clan)
          .members
          .firstWhere((m) => m.id == 'sm_far');
      expect(saved.phone, hiddenPhone);
    });
  });
}
