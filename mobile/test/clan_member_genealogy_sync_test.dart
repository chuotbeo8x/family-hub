import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/presentation/genealogy_dual_view.dart';
import 'package:family_hub/features/genealogy/widgets/patrilineal_tree_widget.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/l10n/app_localizations.dart';

FamilyHubState _freshUser({
  String fullName = 'Lê Văn Nam',
  String familyName = 'Nhà Nam',
}) {
  final state = FamilyHubState();
  state.completeOnboardingCreateNew(
    fullName: fullName,
    phone: '0901234567',
    familyName: familyName,
  );
  return state;
}

void main() {
  group('Clan creator & member sync to genealogy', () {
    test('cloud-resumed creator is seeded onto tree on createClan', () {
      final state = FamilyHubState();
      addTearDown(state.dispose);

      state.bindCloudIdentity(
        uid: 'u_admin',
        personId: 'p_admin',
        level: SpaceAccessLevel.admin,
        familyId: 'fam_cloud_1',
        memberName: 'Nguyễn Minh Quân',
      );
      expect(state.genealogy.members, isEmpty);

      state.createClan(name: 'Họ Nguyễn', side: 'noi');

      final selfNode = state.genealogy.findMember('p_admin');
      expect(selfNode, isNotNull);
      expect(selfNode!.name, 'Nguyễn Minh Quân');
      expect(selfNode.side, 'SELF');
      expect(selfNode.generation, greaterThanOrEqualTo(2));
      expect(state.genealogy.egoMemberId, 'p_admin');
      expect(
        state.genealogy.treeMembersForSide('noi').map((m) => m.id),
        contains('p_admin'),
      );
    });

    test('createClan falls back to auth displayName when userProfile name is empty', () {
      final state = FamilyHubState();
      addTearDown(state.dispose);

      state.bindCloudIdentity(
        uid: 'u_fb',
        personId: 'p_fb',
        level: SpaceAccessLevel.admin,
        familyId: 'fam_fb',
      );
      final authJson =
          Map<String, dynamic>.from(state.toJson()['authAccount'] as Map);
      authJson['displayName'] = 'Trần Văn Quản Trị';
      state.applyRemoteJson({'authAccount': authJson});

      expect(state.userProfile.fullName, isEmpty);
      expect(state.genealogy.members, isEmpty);

      state.createClan(name: 'Họ Trần', side: 'noi');

      final selfNode = state.genealogy.findMember('p_fb');
      expect(selfNode, isNotNull);
      expect(selfNode!.name, 'Trần Văn Quản Trị');
      expect(selfNode.side, 'SELF');
      expect(selfNode.generation, greaterThanOrEqualTo(2));
      expect(state.genealogy.egoMemberId, 'p_fb');
    });

    test('addSpaceMember syncs clan members (noi/ngoai, avatar filtering) but skips family space', () {
      final noiState = _freshUser();
      addTearDown(noiState.dispose);
      noiState.createClan(name: 'Họ Lê Nội', side: 'noi');

      noiState.addSpaceMember(
        AppSpace.clan,
        const SpaceMember(
          id: 'mem_clan_1',
          personId: 'p_clan_1',
          name: 'Lê Hoàng Long',
          relation: 'Chú',
          role: 'Thành viên',
          branchKey: 'Chi 2',
          avatarPath: 'storage:families/fam_1/avatar.jpg',
        ),
      );

      final addedNoi = noiState.genealogy.findMember('p_clan_1');
      expect(addedNoi, isNotNull);
      expect(addedNoi!.name, 'Lê Hoàng Long');
      expect(addedNoi.side, 'PATERNAL');
      expect(addedNoi.generation, greaterThanOrEqualTo(2));
      expect(addedNoi.branch, 'Chi 2');
      expect(addedNoi.portraitPath, isNull);

      noiState.addSpaceMember(
        AppSpace.clan,
        const SpaceMember(
          id: 'mem_clan_2',
          personId: 'p_clan_2',
          name: 'Lê Thị Hoa',
          relation: 'Cô',
          role: 'Thành viên',
          avatarPath: '/local/avatars/hoa.jpg',
        ),
      );
      expect(noiState.genealogy.findMember('p_clan_2')?.portraitPath, '/local/avatars/hoa.jpg');

      noiState.addSpaceMember(
        AppSpace.family,
        const SpaceMember(
          id: 'mem_fam_only',
          personId: 'p_fam_only',
          name: 'Bạn Cùng Nhà',
          relation: 'Người thân',
          role: 'Thành viên',
        ),
      );
      expect(noiState.genealogy.findMember('p_fam_only'), isNull);

      final ngoaiState = _freshUser();
      addTearDown(ngoaiState.dispose);
      ngoaiState.createClan(name: 'Họ Trần Ngoại', side: 'ngoai');
      ngoaiState.addSpaceMember(
        AppSpace.clan,
        const SpaceMember(
          id: 'mem_ngoai_1',
          personId: 'p_ngoai_1',
          name: 'Trần Văn Ngoại',
          relation: 'Cậu',
          role: 'Thành viên',
        ),
      );
      final addedNgoai = ngoaiState.genealogy.findMember('p_ngoai_1');
      expect(addedNgoai, isNotNull);
      expect(addedNgoai!.side, 'MATERNAL');
      expect(addedNgoai.generation, greaterThanOrEqualTo(2));
    });

    testWidgets('backfill helpers, GenealogyDualView empty-state button, and SettingsScreen card sync missing admin & members',
        (tester) async {
      final state = _freshUser(fullName: 'Phạm Quản Trị');
      addTearDown(state.dispose);
      state.createClan(name: 'Họ Phạm', side: 'noi');

      final selfId = state.myPersonId;
      state.genealogy.removeMember(selfId);

      final currentClan = state.spaceSettings(AppSpace.clan);
      state.updateSpaceSettings(
        currentClan.copyWith(
          members: [
            ...currentClan.members,
            const SpaceMember(
              id: 'mem_missing_1',
              personId: 'p_missing_1',
              name: 'Phạm Hữu Tâm',
              relation: 'Bác',
              role: 'Thành viên',
            ),
          ],
        ),
      );

      expect(state.isSelfMissingFromGenealogy, isTrue);
      expect(
        state.clanMembersMissingFromGenealogy.map((m) => m.effectivePersonId),
        containsAll([selfId, 'p_missing_1']),
      );
      expect(state.missingClanTreeMembersCount, 2);

      await tester.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: const Scaffold(body: GenealogyDualView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.sync_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.sync_rounded));
      await tester.pumpAndSettle();

      expect(state.missingClanTreeMembersCount, 0);
      expect(state.isSelfMissingFromGenealogy, isFalse);
      expect(state.genealogy.findMember(selfId), isNotNull);
      expect(state.genealogy.findMember('p_missing_1'), isNotNull);
      expect(find.textContaining('Phạm Quản Trị'), findsWidgets);
      expect(find.textContaining('Phạm Hữu Tâm'), findsWidgets);

      // Verify SettingsScreen also surfaces the notice when another member is missing.
      state.updateSpaceSettings(
        state.spaceSettings(AppSpace.clan).copyWith(
          members: [
            ...state.spaceSettings(AppSpace.clan).members,
            const SpaceMember(
              id: 'mem_missing_2',
              personId: 'p_missing_2',
              name: 'Phạm Thị Lan',
              relation: 'Cô',
              role: 'Thành viên',
            ),
          ],
        ),
      );
      expect(state.missingClanTreeMembersCount, 1);

      await tester.pumpWidget(
        FamilyHubScope(
          state: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: const SettingsScreen(
              initialTab: 2,
              initialSpace: AppSpace.clan,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final addToTreeFinder = find.text('Đưa lên cây gia phả');
      await tester.scrollUntilVisible(
        addToTreeFinder,
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();

      expect(addToTreeFinder, findsOneWidget);
      await tester.tap(addToTreeFinder);
      await tester.pumpAndSettle();

      expect(state.missingClanTreeMembersCount, 0);
      expect(state.genealogy.findMember('p_missing_2'), isNotNull);
    });
  });

  group('Maternal side tree & spouse-child resolution', () {
    testWidgets('PatrilinealTreeWidget and GenealogyState helpers respect clanSide == ngoai',
        (tester) async {
      final g = GenealogyState();
      g.addMember(const ClanMember(
        id: 'pat_1',
        name: 'Nguyễn Văn Nội',
        relation: 'Ông nội',
        branch: 'Chi Nội',
        generation: 1,
        gender: 'male',
        side: 'PATERNAL',
      ));
      g.addMember(const ClanMember(
        id: 'mat_1',
        name: 'Trần Văn Ngoại',
        relation: 'Ông ngoại',
        branch: 'Bên Ngoại',
        generation: 1,
        gender: 'male',
        side: 'MATERNAL',
      ));
      g.addMember(const ClanMember(
        id: 'self_1',
        name: 'Nguyễn Minh',
        relation: 'Bản thân',
        branch: 'Bên Ngoại',
        generation: 2,
        gender: 'male',
        parentId: 'mat_1',
        side: 'SELF',
      ));
      g.addSpouseOf(g.findMember('self_1')!, name: 'Lê Thị Vợ');

      expect(
        g.treeMembersForSide('ngoai').map((m) => m.id),
        containsAll(['mat_1', 'self_1']),
      );
      expect(
        g.treeMembersForSide('ngoai').map((m) => m.id),
        isNot(contains('pat_1')),
      );
      expect(
        g.bookOrder('ngoai').take(3).map((m) => m.id),
        containsAll(['mat_1', 'self_1']),
      );
      expect(g.dinhCount(clanSide: 'ngoai'), 2);
      final st = g.stats(clanSide: 'ngoai');
      expect(st.total, 3);
      expect(st.dinh, 2);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: PatrilinealTreeWidget(
                members: g.members,
                clanSide: 'ngoai',
                marriagesOf: g.marriagesOf,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Trần Văn Ngoại'), findsOneWidget);
      expect(find.textContaining('Nguyễn Minh'), findsOneWidget);
      expect(find.textContaining('Nguyễn Văn Nội'), findsNothing);
    });

    test('addSpouseOf links both spouseId fields with empty edge status and addChildOf resolves SPOUSE parent', () {
      final g = GenealogyState();
      g.addMember(const ClanMember(
        id: 'father_1',
        name: 'Nguyễn Văn Cha',
        relation: 'Cha',
        branch: 'Chi 1',
        generation: 2,
        gender: 'male',
        side: 'PATERNAL',
      ));

      final spouseRes = g.addSpouseOf(
        g.findMember('father_1')!,
        name: 'Trần Thị Mẹ',
      );
      expect(spouseRes.valid, isTrue);

      final updatedFather = g.findMember('father_1')!;
      final spouse = g.members.firstWhere((m) => m.name == 'Trần Thị Mẹ');
      expect(updatedFather.spouseId, spouse.id);
      expect(spouse.spouseId, updatedFather.id);
      expect(
        g.edges.where((e) => e.type == 'SPOUSE' && e.links(updatedFather.id, spouse.id)).single.status,
        isEmpty,
      );

      final childRes = g.addChildOf(
        spouse,
        name: 'Nguyễn Văn Con',
        gender: 'male',
        clanSide: 'noi',
      );
      expect(childRes.valid, isTrue);
      final child = g.members.firstWhere((m) => m.name == 'Nguyễn Văn Con');
      expect(child.parentId, updatedFather.id);
      expect(child.motherId, spouse.id);
      expect(child.side, 'PATERNAL');
      expect(g.treeMembersForSide('noi').map((m) => m.id), contains(child.id));

      // Also verify maternal SELF spouse child resolution keeps MATERNAL side.
      final gNgoai = GenealogyState();
      gNgoai.addMember(const ClanMember(
        id: 'self_ngoai',
        name: 'Lê Bản Thân',
        relation: 'Bản thân',
        branch: 'Bên Ngoại',
        generation: 2,
        gender: 'male',
        side: 'SELF',
      ));
      gNgoai.addSpouseOf(gNgoai.findMember('self_ngoai')!, name: 'Võ Thị Vợ');
      final spouseNgoai = gNgoai.members.firstWhere((m) => m.name == 'Võ Thị Vợ');
      final childNgoaiRes = gNgoai.addChildOf(
        spouseNgoai,
        name: 'Lê Con Ngoại',
        gender: 'female',
        clanSide: 'ngoai',
      );
      expect(childNgoaiRes.valid, isTrue);
      final childNgoai = gNgoai.members.firstWhere((m) => m.name == 'Lê Con Ngoại');
      expect(childNgoai.parentId, 'self_ngoai');
      expect(childNgoai.motherId, spouseNgoai.id);
      expect(childNgoai.side, 'MATERNAL');
      expect(gNgoai.treeMembersForSide('ngoai').map((m) => m.id), contains(childNgoai.id));
    });
  });
}
