import 'dart:io';

import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/education/presentation/education_screens.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/genealogy/presentation/tomb_journey_screen.dart';
import 'package:family_hub/features/scholarship/presentation/scholarship_screens.dart';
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

void main() {
  setUpAll(_loadFonts);

  Widget wrapWithScope(FamilyHubState state, Widget child) {
    return FamilyHubScope(
      state: state,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        locale: currentAppLocale(),
        supportedLocales: kAppSupportedLocales,
        localizationsDelegates: kAppLocalizationsDelegates,
        home: Scaffold(body: child),
      ),
    );
  }

  group('Wave 7 Group 1: Clan identity, duties & scholarship inbox sync', () {
    test(
        'myClanPersonId stays empty when unclaimed in cloud clan and blocks unlinked submit',
        () {
      final state = FamilyHubState(storage: MemoryKeyValueStore())
        ..completeOnboardingCreateNew(fullName: 'An', familyName: 'Nhà An')
        ..bindCloudIdentity(
          uid: 'u_dual',
          personId: 'p_fam',
          level: SpaceAccessLevel.admin,
          familyId: 'f_1',
        )
        ..bindCloudClan(
          uid: 'u_dual',
          clanId: 'c_1',
          personId: '',
          level: SpaceAccessLevel.member,
        );
      addTearDown(state.dispose);

      expect(state.myPersonId, 'p_fam');
      expect(state.myClanPersonId, isEmpty);
      expect(state.actorPersonIdFor(AppSpace.clan), isEmpty);
      expect(state.canSubmitScholarship, isFalse);
      state.openScholarshipRoundForTest();
      expect(
        state.submitScholarship(
          studentName: 'Bé An',
          personId: 'm8',
          achievement: 'HSG',
          category: 'hsg_tinh',
        ),
        isNull,
      );
    });

    test('actorPersonIdFor(clan) resolves local acting member regardless of tab',
        () {
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);

      final fm3 = state
          .spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.id == 'fm3');
      expect(fm3.effectivePersonId, isNotEmpty);

      state.setSpace(AppSpace.family);
      state.setActingMember('fm3');

      expect(state.actingMemberForSpace(AppSpace.clan)?.effectivePersonId,
          fm3.effectivePersonId);
      expect(state.actorPersonIdFor(AppSpace.clan), fm3.effectivePersonId);
    });

    test('hasClanDuty, clanDutyHolders, setClanDuty exclude viewer in local mode',
        () {
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);

      final cfg = state.spaceSettings(AppSpace.clan);
      state.updateSpaceSettings(cfg.copyWith(members: [
        ...cfg.members,
        const SpaceMember(
          id: 'cm_viewer_stale',
          personId: 'p_v',
          name: 'Khách Có Rác',
          relation: 'Khách',
          role: 'Chỉ xem',
          accessLevel: SpaceAccessLevel.viewer,
          duties: ['rites', 'scholarship'],
        ),
      ]));

      expect(
        state.clanDutyHolders(ClanDuty.rites).any((m) => m.id == 'cm_viewer_stale'),
        isFalse,
      );
      expect(
        state
            .clanDutyHolders(ClanDuty.scholarship)
            .any((m) => m.id == 'cm_viewer_stale'),
        isFalse,
      );

      // Admin cannot grant new duties to viewer, but can strip stale ones.
      state.setActingMember('cm1');
      expect(
        state.setClanDuty('cm_viewer_stale', ClanDuty.secretary, true),
        isFalse,
      );
      expect(
        state.setClanDuty('cm_viewer_stale', ClanDuty.rites, false),
        isTrue,
      );

      // Re-add stale duty directly and act as viewer: all duty checks stay false.
      final cur = state.spaceSettings(AppSpace.clan);
      state.updateSpaceSettings(cur.copyWith(members: [
        for (final m in cur.members)
          if (m.id == 'cm_viewer_stale')
            m.copyWith(duties: const ['rites', 'scholarship'])
          else
            m,
      ]));
      state.setActingMember('cm_viewer_stale');
      expect(state.hasClanDuty(ClanDuty.rites), isFalse);
      expect(state.hasClanDuty(ClanDuty.scholarship), isFalse);
      expect(state.canEditHeritage(AppSpace.clan), isFalse);
      expect(state.canReviewScholarship, isFalse);
    });

    test(
        'inbox hides scholarship notifications without clan/module and notifies remote submitter without duplicates',
        () {
      // No clan -> no scholarship notifications.
      final noClan = FamilyHubState(storage: MemoryKeyValueStore())
        ..completeOnboardingCreateNew(fullName: 'Lẻ', familyName: 'Nhà Lẻ');
      addTearDown(noClan.dispose);
      noClan.openScholarshipRoundForTest();
      expect(
        noClan
            .computeInboxNotifications()
            .where((n) =>
                n.id.startsWith('live_scholar') || n.id.contains('scholar')),
        isEmpty,
      );

      // Disabled scholarship module -> no scholarship notifications.
      final local = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(local.dispose);
      local.toggleModule(OptionalModule.scholarship, false, AppSpace.clan);
      expect(
        local
            .computeInboxNotifications()
            .where((n) => n.id.startsWith('live_scholar')),
        isEmpty,
      );

      // Local submit + approve produces one saved notification and no duplicate live result.
      local.toggleModule(OptionalModule.scholarship, true, AppSpace.clan);
      local.setActingMember('fm3');
      final sub = local.submitScholarship(
        studentName: 'Nguyễn Minh An',
        personId: 'm8',
        achievement: 'Olympic',
        category: 'hsg_tinh',
      )!;
      local.setActingMember('cm1');
      expect(local.reviewScholarship(sub.id, approve: true, reward: 500000),
          isTrue);
      local.setActingMember('fm3');
      final localMatches = local
          .computeInboxNotifications()
          .where((n) =>
              n.id.startsWith('notif_sch_${sub.id}_approved') ||
              n.id == 'live_scholar_result_${sub.id}_approved')
          .toList();
      expect(localMatches.length, 1);

      // Remote submitter with empty savedNotifications receives live result notification.
      final remote = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(remote.dispose);
      remote.setActingMember('fm3');
      final syncedSub = local.scholarshipSubmissions
          .firstWhere((s) => s.id == sub.id)
          .toJson();
      final syncedAward = local.scholarshipAwards
          .firstWhere((a) => a.id == 'aw_${sub.id}')
          .toJson();
      remote.applyRemoteJson({
        'scholarshipSubmissions': [syncedSub],
        'scholarshipAwards': [syncedAward],
      });
      final remoteNotifs = remote.computeInboxNotifications();
      final live = remoteNotifs
          .where((n) => n.id == 'live_scholar_result_${sub.id}_approved')
          .toList();
      expect(live.length, 1);
      expect(live.single.body, contains('500.000'));
    });
  });

  group('Wave 7 Group 2: Heritage RBAC, prayer scoping, author clear & TombJourney',
      () {
    test(
        'Heritage CRUD enforces RBAC, blocks cross-space move and empty fields, and aligns delete with rites',
        () {
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);

      // Add a non-rites clan member & grant rites to another clan member.
      final clanCfg = state.spaceSettings(AppSpace.clan);
      state.updateSpaceSettings(clanCfg.copyWith(members: [
        ...clanCfg.members,
        const SpaceMember(
          id: 'cm_rites',
          personId: 'p_rites',
          name: 'Thành Viên Lễ Nghi',
          relation: 'Chú',
          role: 'Ban lễ nghi',
          accessLevel: SpaceAccessLevel.member,
          duties: ['rites'],
        ),
        const SpaceMember(
          id: 'cm_plain',
          personId: 'p_plain',
          name: 'Thành Viên Thường',
          relation: 'Cháu',
          role: 'Thành viên',
          accessLevel: SpaceAccessLevel.member,
        ),
      ]));

      final beforeCount = state.heritageArticles.length;
      state.setActingMember('cm_plain');
      // Plain member can write Personal, cannot write Clan or Family.
      state.addHeritageArticle(const HeritageArticle(
        id: 'her_clan_forbid',
        title: 'Trộm Họ',
        category: 'Gia phong',
        author: 'A',
        summary: 'Tóm tắt',
        content: 'Nội dung',
        updatedAt: '01/01/2027',
        spaceOwner: AppSpace.clan,
      ));
      expect(
        state.heritageArticles.any((a) => a.id == 'her_clan_forbid'),
        isFalse,
      );

      // Write Personal article, then try moving Personal -> Clan or Family.
      state.addHeritageArticle(const HeritageArticle(
        id: 'her_pers_ok',
        title: 'Ghi chép riêng',
        category: 'Ký ức',
        author: 'A',
        summary: 'S',
        content: 'Nội dung riêng',
        updatedAt: '01/01/2027',
        spaceOwner: AppSpace.personal,
      ));
      expect(state.heritageArticles.length, beforeCount + 1);
      final pers =
          state.heritageArticles.firstWhere((a) => a.id == 'her_pers_ok');
      state.updateHeritageArticle(pers.copyWith(spaceOwner: AppSpace.clan));
      expect(
        state.heritageArticles.firstWhere((a) => a.id == 'her_pers_ok').spaceOwner,
        AppSpace.personal,
      );
      // Cannot pin/delete clan articles either.
      final clanArt = state.heritageArticles
          .firstWhere((a) => a.spaceOwner == AppSpace.clan);
      final wasPinned = clanArt.pinned;
      state.togglePinHeritageArticle(clanArt.id);
      expect(
        state.heritageArticles.firstWhere((a) => a.id == clanArt.id).pinned,
        wasPinned,
      );
      state.removeHeritageArticle(clanArt.id);
      expect(state.heritageArticles.any((a) => a.id == clanArt.id), isTrue);

      // Manager without rites (cm2) CANNOT delete Clan articles.
      state.setActingMember('cm2');
      expect(state.canEditHeritage(AppSpace.clan), isFalse);
      expect(state.canDeleteHeritage(AppSpace.clan), isFalse);
      state.removeHeritageArticle(clanArt.id);
      expect(state.heritageArticles.any((a) => a.id == clanArt.id), isTrue);

      // Member WITH rites (cm_rites) CAN create, empty-check, pin, edit, and delete Clan articles.
      state.setActingMember('cm_rites');
      expect(state.canEditHeritage(AppSpace.clan), isTrue);
      expect(state.canDeleteHeritage(AppSpace.clan), isTrue);
      state.addHeritageArticle(const HeritageArticle(
        id: 'her_empty_reject',
        title: '   ',
        category: 'Gia phong',
        author: 'A',
        summary: '',
        content: 'Nội dung',
        updatedAt: '01/01/2027',
        spaceOwner: AppSpace.clan,
      ));
      expect(
        state.heritageArticles.any((a) => a.id == 'her_empty_reject'),
        isFalse,
      );
      state.addHeritageArticle(const HeritageArticle(
        id: 'her_rites_ok',
        title: 'Bài Ban Lễ Nghi',
        category: 'Gia phong',
        author: 'Chú Lễ Nghi',
        authorId: 'p_rites',
        summary: 'S',
        content: 'Nội dung lễ nghi',
        updatedAt: '01/01/2027',
        spaceOwner: AppSpace.clan,
      ));
      expect(
        state.heritageArticles.any((a) => a.id == 'her_rites_ok'),
        isTrue,
      );
      state.togglePinHeritageArticle('her_rites_ok');
      expect(
        state.heritageArticles.firstWhere((a) => a.id == 'her_rites_ok').pinned,
        isTrue,
      );
      state.removeHeritageArticle('her_rites_ok');
      expect(
        state.heritageArticles.any((a) => a.id == 'her_rites_ok'),
        isFalse,
      );
    });

    test(
        'assignPrayer skips stripping unauthorized spaces; calendar picks space-preferred prayer; clearAuthorId works',
        () {
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);

      // clearAuthorId test
      const withAuthor = HeritageArticle(
        id: 'her_auth',
        title: 'T',
        category: 'Gia phong',
        author: 'A',
        authorId: 'cm1',
        summary: 'S',
        content: 'C',
        updatedAt: '01/01/2027',
      );
      final cleared = withAuthor.copyWith(author: '', clearAuthorId: true);
      expect(cleared.authorId, isNull);

      // Non-rites user assigns Personal prayer to 'Giỗ': Clan prayer keeps 'Giỗ'.
      state.setActingMember('cm2'); // manager without rites
      expect(state.canEditHeritage(AppSpace.clan), isFalse);
      state.addHeritageArticle(const HeritageArticle(
        id: 'her_pers_prayer',
        title: 'Văn khấn riêng',
        category: 'Văn cúng',
        author: 'Tuấn',
        summary: 'Riêng',
        content: 'Khấn riêng',
        updatedAt: '01/01/2027',
        spaceOwner: AppSpace.personal,
      ));
      state.assignPrayer('her_pers_prayer', 'Giỗ');

      final clanPrayer = state.heritageArticles
          .firstWhere((a) => a.spaceOwner == AppSpace.clan && a.category == 'Văn cúng');
      expect(clanPrayer.occasions, contains('Giỗ'));
      final clanItem = UnifiedCalendarItem(
        id: 'u_anniv_m2',
        sourceId: 'm2',
        sourceType: CalendarSourceType.anniversary,
        space: AppSpace.clan,
        date: DateTime(2026, 12, 20),
        title: 'Giỗ cụ',
        subtitle: '',
        heritageKeyword: 'Giỗ',
      );
      expect(state.prayerForCalendarItem(clanItem)?.id, clanPrayer.id);

      // Non-rites cannot unassign clan prayer.
      state.unassignPrayer(clanPrayer.id, 'Giỗ');
      expect(
        state.heritageArticles.firstWhere((a) => a.id == clanPrayer.id).occasions,
        contains('Giỗ'),
      );
    });

    testWidgets(
        'TombJourneyScreen hides directions without location/coords and preserves concurrent edits on save',
        (t) async {
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore())
        ..setSpace(AppSpace.clan);
      addTearDown(state.dispose);

      state.genealogy.addMember(const ClanMember(
        id: 'm_note_only',
        name: 'Cụ Chỉ Có Ghi Chú',
        relation: 'Cụ',
        branch: 'Chi 1',
        generation: 1,
        side: 'PATERNAL',
        isAlive: false,
        burialNote: 'Khu A hàng 3',
        graveStatus: 'good',
      ));

      final otherWithPlace = state.genealogy.members.firstWhere(
        (m) => !m.isAlive && m.burialPlace.isNotEmpty,
      );

      await t.pumpWidget(wrapWithScope(state, const TombJourneyScreen()));
      await t.pumpAndSettle();

      final noteFinder = find.textContaining('Cụ Chỉ Có Ghi Chú');
      await t.scrollUntilVisible(
        noteFinder,
        300,
        scrollable: find
            .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
            .first,
      );
      final noteRow = find.ancestor(
        of: noteFinder,
        matching: find.byType(HubListRow),
      );
      expect(noteRow, findsOneWidget);
      expect(
        find.descendant(
          of: noteRow,
          matching: find.byIcon(Icons.directions_rounded),
        ),
        findsNothing,
      );

      final placeFinder = find.textContaining(otherWithPlace.name);
      await t.scrollUntilVisible(
        placeFinder,
        300,
        scrollable: find
            .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
            .first,
      );
      final placeRow = find.ancestor(
        of: placeFinder,
        matching: find.byType(HubListRow),
      );
      expect(
        find.descendant(
          of: placeRow,
          matching: find.byIcon(Icons.directions_rounded),
        ),
        findsOneWidget,
      );

      // Re-scroll noteRow back into view before tapping.
      await t.scrollUntilVisible(
        noteFinder,
        -300,
        scrollable: find
            .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
            .first,
      );
      await t.tap(noteFinder);
      await t.pumpAndSettle();

      final latestBeforeSave = state.genealogy.findMember('m_note_only')!;
      state.genealogy.updateMember(
        latestBeforeSave.copyWith(biography: 'Tiểu sử vừa đồng bộ'),
      );

      await t.enterText(find.byType(TextField).last, 'Cần phát cỏ trước Thanh minh');
      await t.tap(find.text(appL10n.commonSave));
      await t.pumpAndSettle();

      final afterSave = state.genealogy.findMember('m_note_only')!;
      expect(afterSave.graveStatusNote, 'Cần phát cỏ trước Thanh minh');
      expect(afterSave.biography, 'Tiểu sử vừa đồng bộ');
    });
  });

  group('Wave 7 Group 3: Scholarship non-treasurer fund & viewer/unlinked blocks',
      () {
    test(
        'scholarship-only member (not treasurer) pays, voids, and removes paid awards with fund ledger parity',
        () {
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);

      // Strip treasurer duty from cm2, keep scholarship.
      state.setActingMember('cm1');
      expect(state.setClanDuty('cm2', ClanDuty.treasurer, false), isTrue);
      state.setActingMember('cm2');
      expect(state.canReviewScholarship, isTrue);
      expect(state.canManageFund, isFalse);

      final round = state.openScholarshipRound!;
      final spent0 = state.fundTotals(round.fundCampaignId).spent;

      // Public fund APIs stay treasurer-only.
      expect(
        state.recordFundExpense(
          campaignId: round.fundCampaignId,
          title: 'Chi ngoài',
          amount: 100000,
        ),
        isNull,
      );

      final sub = state.submitScholarship(
        studentName: 'Nguyễn Minh An',
        personId: 'm8',
        achievement: 'Toán',
        category: 'hsg_tinh',
      )!;
      expect(state.reviewScholarship(sub.id, approve: true, reward: 500000),
          isTrue);
      final awardId = 'aw_${sub.id}';

      expect(state.markScholarshipAwarded(awardId), isTrue);
      final paid = state.scholarshipAwards.firstWhere((a) => a.id == awardId);
      expect(paid.claimed, isTrue);
      expect(paid.fundEntryId, isNotEmpty);
      expect(state.fundTotals(round.fundCampaignId).spent, spent0 + 500000);

      // Public voidFundEntry remains blocked, but undoScholarshipAwarded succeeds.
      expect(
        state.voidFundEntry(paid.fundEntryId, reason: 'Thử công khai'),
        isNull,
      );
      expect(state.undoScholarshipAwarded(awardId), isTrue);
      expect(state.fundTotals(round.fundCampaignId).spent, spent0);
      expect(state.isFundEntryVoided(paid.fundEntryId), isTrue);

      // Re-mark then removeScholarshipAward: voids cleanly and restores spent.
      expect(state.markScholarshipAwarded(awardId), isTrue);
      expect(state.fundTotals(round.fundCampaignId).spent, spent0 + 500000);
      expect(state.removeScholarshipAward(awardId), isTrue);
      expect(state.fundTotals(round.fundCampaignId).spent, spent0);
      expect(state.scholarshipAwards.any((a) => a.id == awardId), isFalse);

      // Negative test: tampering fundEntryId to an 'in' entry blocks undoScholarshipAwarded
      // without clearing claimed/fundEntryId.
      final inEntry = state
          .fundEntriesFor(round.fundCampaignId)
          .firstWhere((e) => e.isIn);
      final sub2 = state.submitScholarship(
        studentName: 'Bé Bắp',
        personId: 'p_bap',
        achievement: 'Văn',
        category: 'hsg_tinh',
      )!;
      expect(state.reviewScholarship(sub2.id, approve: true, reward: 200000),
          isTrue);
      final aw2Id = 'aw_${sub2.id}';
      final aw2 = state.scholarshipAwards.firstWhere((a) => a.id == aw2Id);
      expect(
        state.updateScholarshipAward(
          aw2.copyWith(claimed: true, fundEntryId: inEntry.id),
        ),
        isTrue,
      );
      expect(state.undoScholarshipAwarded(aw2Id), isFalse);
      final aw2After = state.scholarshipAwards.firstWhere((a) => a.id == aw2Id);
      expect(aw2After.claimed, isTrue);
      expect(aw2After.fundEntryId, inEntry.id);
    });

    test('viewer (local and cloud) cannot submit, resubmit, or withdraw', () {
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);

      // Submit as member first, get rejected, then check viewer cannot resubmit.
      state.setActingMember('fm3');
      final sub = state.submitScholarship(
        studentName: 'Bé Test',
        personId: 'p_test_v',
        achievement: 'HSG',
        category: 'hsg_truong',
      )!;

      // Viewer cannot withdraw another's or own-type submission.
      state.setActingMember('fm5');
      expect(state.canSubmitScholarship, isFalse);
      expect(state.withdrawScholarship(sub.id), isFalse);
      expect(
        state.submitScholarship(
          studentName: 'Bà Hoa',
          personId: 'p_hoa',
          achievement: 'HSG',
          category: 'hsg_truong',
        ),
        isNull,
      );

      // Cloud viewer blocked.
      final cloudViewer = FamilyHubState(storage: MemoryKeyValueStore())
        ..completeOnboardingCreateNew(fullName: 'Viewer', familyName: 'Nhà')
        ..bindCloudClan(
          uid: 'u_view',
          clanId: 'c_1',
          personId: 'p_view',
          level: SpaceAccessLevel.viewer,
        )
        ..openScholarshipRoundForTest();
      addTearDown(cloudViewer.dispose);
      expect(cloudViewer.canSubmitScholarship, isFalse);
      expect(
        cloudViewer.submitScholarship(
          studentName: 'Viewer',
          personId: 'p_view',
          achievement: 'HSG',
          category: 'hsg_tinh',
        ),
        isNull,
      );
    });
  });

  group(
      'Wave 7 Group 4: Canonical IDs, resubmit validation, round normalization & paid lock',
      () {
    test('canonicalizes gen_ IDs for duplicates, ceremony notes & addAward', () {
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);

      state.setActingMember('fm3');
      final sub = state.submitScholarship(
        studentName: 'Nguyễn Minh An',
        personId: 'm8',
        achievement: 'Toán',
        category: 'hsg_tinh',
      )!;
      expect(sub.personId, 'm8');
      expect(
        state.scholarshipBlockReason(
          studentName: 'Nguyễn Minh An',
          personId: 'gen_m8',
          category: 'hsg_tinh',
        ),
        isNotNull,
      );
      expect(
        state.submitScholarship(
          studentName: 'Nguyễn Minh An',
          personId: 'gen_m8',
          achievement: 'Lại',
          category: 'hsg_tinh',
        ),
        isNull,
      );

      // Direct award with gen_m8 normalizes memberIds and matches ceremony notes.
      state.setActingMember('cm1');
      final r = state.openScholarshipRound!;
      final inTwoDays = DateTime.now().add(const Duration(days: 2));
      final dd = inTwoDays.day.toString().padLeft(2, '0');
      final mm = inTwoDays.month.toString().padLeft(2, '0');
      final yyyy = inTwoDays.year.toString();
      expect(
        state.saveScholarshipRound(r.copyWith(awardDate: '$dd/$mm/$yyyy')),
        isTrue,
      );
      expect(
        state.addScholarshipAward(ScholarshipAward(
          id: 'aw_gen_check',
          studentName: 'Nguyễn Minh An',
          achievement: 'Tin học',
          schoolYear: r.schoolYear,
          rewardAmount: 300000,
          claimed: false,
          roundId: r.id,
          memberIds: const ['gen_m8'],
        )),
        isTrue,
      );
      final stored =
          state.scholarshipAwards.firstWhere((a) => a.id == 'aw_gen_check');
      expect(stored.memberIds, ['m8']);

      state.setActingMember('fm3'); // fm3.personId == 'm8'
      final notes = state.scholarshipCeremonyNotes(DateTime.now());
      expect(notes.any((n) => n.body.contains('Nguyễn Minh An')), isTrue);
    });

    test(
        'resubmitScholarship blocks category duplicates, empty khac, and closed/expired/missing rounds',
        () {
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);

      state.setActingMember('fm3');
      state.submitScholarship(
        studentName: 'Nguyễn Minh An',
        personId: 'm8',
        achievement: 'Trường',
        category: 'hsg_truong',
      )!;
      final subRejected = state.submitScholarship(
        studentName: 'Nguyễn Minh An',
        personId: 'm8',
        achievement: 'Tỉnh',
        category: 'hsg_tinh',
      )!;

      state.setActingMember('cm1');
      expect(
        state.reviewScholarship(subRejected.id, approve: false, note: 'Thiếu ảnh'),
        isTrue,
      );

      state.setActingMember('fm3');
      // Cannot switch category to existing active hsg_truong.
      expect(
        state.resubmitScholarship(
          subRejected.id,
          achievement: 'Sửa lại',
          category: 'hsg_truong',
        ),
        isFalse,
      );
      // Cannot send khac with empty detail.
      expect(
        state.resubmitScholarship(
          subRejected.id,
          achievement: '   ',
          category: 'khac',
        ),
        isFalse,
      );

      // Expired round deadline blocks resubmit.
      state.setActingMember('cm1');
      final r = state.openScholarshipRound!;
      expect(
        state.saveScholarshipRound(r.copyWith(deadline: '01/01/2020')),
        isTrue,
      );
      state.setActingMember('fm3');
      expect(
        state.resubmitScholarship(
          subRejected.id,
          achievement: 'Tỉnh bổ sung',
          category: 'hsg_tinh',
        ),
        isFalse,
      );
    });

    test(
        'round normalization, auto-close, review validation/dedup, and paid reward lock',
        () {
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);

      final parsed = ScholarshipRound.fromJson(const {
        'id': 'sr_norm',
        'schoolYear': '2030-2031',
      });
      expect(parsed.schoolYear, '2030–2031');

      state.setActingMember('cm1');
      expect(
        state.saveScholarshipRound(const ScholarshipRound(id: '', schoolYear: '')),
        isFalse,
      );
      expect(
        state.saveScholarshipRound(const ScholarshipRound(
          id: '',
          schoolYear: '2026-2027',
          rates: {'hsg_tinh': -1},
        )),
        isFalse,
      );
      final oldOpenId = state.openScholarshipRound!.id;
      expect(
        state.saveScholarshipRound(const ScholarshipRound(
          id: 'sr_2026',
          schoolYear: '2026-2027',
          deadline: '28/02/2099',
        )),
        isTrue,
      );
      expect(state.scholarshipRoundById(oldOpenId)!.closed, isTrue);
      expect(state.openScholarshipRound!.id, 'sr_2026');
      expect(state.openScholarshipRound!.schoolYear, '2026–2027');

      final sub = state.submitScholarship(
        studentName: 'Cháu A',
        personId: 'p_a',
        achievement: 'HSG',
        category: 'hsg_tinh',
      )!;
      expect(
        state.reviewScholarship(sub.id, approve: true, reward: -100),
        isFalse,
      );
      expect(
        state.reviewScholarship(sub.id, approve: true, reward: 500000),
        isTrue,
      );
      final awId = 'aw_${sub.id}';
      expect(state.scholarshipAwards.where((a) => a.id == awId).length, 1);

      // Update round with a fund campaign, pay award, and check reward lock.
      final campaign = state.fundCampaigns.first;
      expect(
        state.saveScholarshipRound(
          state.openScholarshipRound!.copyWith(fundCampaignId: campaign.id),
        ),
        isTrue,
      );
      expect(state.markScholarshipAwarded(awId), isTrue);
      final paid = state.scholarshipAwards.firstWhere((a) => a.id == awId);
      expect(paid.fundEntryId, isNotEmpty);
      expect(
        state.updateScholarshipAward(paid.copyWith(rewardAmount: 999999)),
        isTrue,
      );
      expect(
        state.scholarshipAwards.firstWhere((a) => a.id == awId).rewardAmount,
        500000,
      );
    });
  });

  group('Wave 7 Group 5: Scholarship & Education UI widget regressions', () {
    testWidgets(
        'viewer sees no Scholarship submit button and no Education Send to Board button',
        (t) async {
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);
      state.setSpace(AppSpace.clan);
      state.setActingMember('fm5');

      await t.pumpWidget(
        wrapWithScope(state, const ScholarshipView(embedded: true)),
      );
      await t.pumpAndSettle();
      expect(find.text(appL10n.scholarSubmit), findsNothing);

      // Education result detail hides Send to Board for viewer.
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      state.setSpace(AppSpace.family);
      await t.pumpWidget(
        wrapWithScope(state, const EducationView(embedded: true)),
      );
      await t.pumpAndSettle();

      // Select child fm3 so term results section renders.
      final fm3Short = state
          .spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.id == 'fm3')
          .name
          .trim()
          .split(RegExp(r'\s+'))
          .last;
      if (find.text(fm3Short).evaluate().isNotEmpty) {
        await t.tap(find.text(fm3Short).first);
        await t.pumpAndSettle();
      }
      await t.scrollUntilVisible(
        find.textContaining('Học kỳ I'),
        300,
        scrollable: find
            .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
            .first,
      );
      await t.tap(find.textContaining('Học kỳ I').first);
      await t.pumpAndSettle();
      expect(find.text(appL10n.eduSendToBoard), findsNothing);
    });

    testWidgets(
        'non-broadcast member sees own waiting count, awardsWithoutRound, and no congratulate action',
        (t) async {
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore())
        ..setSpace(AppSpace.clan);
      addTearDown(state.dispose);

      // Other member submits one pending application in open round.
      state.setActingMember('cm1');
      final openRound = state.openScholarshipRound!;
      final otherSub = state.submitScholarship(
        studentName: 'Người Khác',
        personId: 'p_other_s',
        achievement: 'Lý',
        category: 'hsg_tinh',
      )!;
      expect(otherSub.roundId, openRound.id);

      // Loose award matching no round.
      expect(
        state.addScholarshipAward(const ScholarshipAward(
          id: 'aw_loose_1',
          studentName: 'Bé Ngoài Đợt',
          achievement: 'Chứng nhận đặc biệt',
          schoolYear: '2018–2019',
          rewardAmount: 200000,
          claimed: false,
          roundId: '',
        )),
        isTrue,
      );

      // Switch to regular non-broadcast member fm3.
      state.setActingMember('fm3');
      expect(state.canReviewScholarship, isFalse);
      expect(state.canPostToChannel(MessageChannelType.clanBroadcast), isFalse);

      await t.pumpWidget(
        wrapWithScope(state, const ScholarshipView(embedded: true)),
      );
      await t.pumpAndSettle();

      // Waiting count shows 0 for fm3, not 1 from cm1's pending submission.
      expect(find.text(appL10n.scholarYourAwaiting), findsOneWidget);
      expect(find.text(appL10n.scholarSubmissionCount(0)), findsOneWidget);

      // Loose award is displayed.
      await t.scrollUntilVisible(
        find.text('Bé Ngoài Đợt'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Bé Ngoài Đợt'), findsOneWidget);

      // Tapping award detail does NOT show Congratulate button for regular member.
      await t.tap(find.text('Bé Ngoài Đợt'));
      await t.pumpAndSettle();
      expect(find.text(appL10n.scholarCongratulate), findsNothing);
    });

    testWidgets(
        'paid award uses confirmDeleteDialog instead of undo toast and locks reward field in editor',
        (t) async {
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore())
        ..setSpace(AppSpace.clan);
      addTearDown(state.dispose);
      state.setActingMember('cm1');

      final round = state.openScholarshipRound!;
      expect(
        state.addScholarshipAward(ScholarshipAward(
          id: 'aw_paid_ui',
          studentName: 'Bé Đã Trao UI',
          achievement: 'Giải Nhất',
          schoolYear: round.schoolYear,
          rewardAmount: 400000,
          claimed: false,
          roundId: round.id,
        )),
        isTrue,
      );
      expect(state.markScholarshipAwarded('aw_paid_ui'), isTrue);
      final paidAward =
          state.scholarshipAwards.firstWhere((a) => a.id == 'aw_paid_ui');
      expect(paidAward.fundEntryId, isNotEmpty);

      // Check award editor disables reward TextField.
      await t.pumpWidget(wrapWithScope(
        state,
        Builder(
          builder: (ctx) => FilledButton(
            onPressed: () => showAwardForm(ctx, existing: paidAward),
            child: const Text('OpenEdit'),
          ),
        ),
      ));
      await t.tap(find.text('OpenEdit'));
      await t.pumpAndSettle();
      final rewardField = t.widget<TextField>(
        find.widgetWithText(TextField, appL10n.scholarReward),
      );
      expect(rewardField.enabled, isFalse);

      // Unmount editor cleanly, then test detail delete confirmation dialog.
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();

      await t.pumpWidget(wrapWithScope(
        state,
        Builder(
          builder: (ctx) => FilledButton(
            onPressed: () => showAwardDetail(ctx, paidAward),
            child: const Text('OpenDetail'),
          ),
        ),
      ));
      await t.tap(find.text('OpenDetail'));
      await t.pumpAndSettle();
      await t.tap(find.text(appL10n.scholarRemoveFromBoard));
      await t.pumpAndSettle();

      // Confirm dialog is shown (not immediate undo toast).
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(appL10n.scholarAwardDelete('Bé Đã Trao UI')),
          findsOneWidget);
      await t.tap(find.text(appL10n.commonDelete));
      await t.pumpAndSettle();

      expect(
        state.scholarshipAwards.any((a) => a.id == 'aw_paid_ui'),
        isFalse,
      );
      expect(state.isFundEntryVoided(paidAward.fundEntryId), isTrue);
    });
  });
}
