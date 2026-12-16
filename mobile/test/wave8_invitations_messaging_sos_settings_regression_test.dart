import 'dart:io';

import 'package:family_hub/core/cloud/sos_alert_service.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/services/sos_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_space.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/widgets/member_picker.dart';
import 'package:family_hub/features/events/presentation/invitation_screens.dart';
import 'package:family_hub/features/genealogy/data/branch_merge.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/inbox/presentation/conversation_screens.dart';
import 'package:family_hub/features/senior/presentation/sos_screen.dart';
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

  Widget wrapWithScope(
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

  ClanMember _mergeNode(
    String id,
    String name,
    int gen, {
    String? parent,
  }) =>
      ClanMember(
        id: id,
        name: name,
        relation: '',
        branch: '',
        generation: gen,
        isAlive: true,
        parentId: parent,
        side: 'PATERNAL',
      );

  group('Wave 8 Group 1: Invitations & RSVP RBAC', () {
    test(
        'canInviteIn and createInvitation enforce family/clan roles, personal space, and non-empty title',
        () {
      final s = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(s.dispose);

      // Admin: family & clan allowed, personal forbidden.
      expect(s.canInviteIn(AppSpace.family), isTrue);
      expect(s.canInviteIn(AppSpace.clan), isTrue);
      expect(s.canInviteIn(AppSpace.personal), isFalse);
      expect(
        s.createInvitation(
          eventKey: 'k_pers',
          title: 'Cá nhân',
          eventDate: DateTime(2026, 12, 28),
          space: AppSpace.personal,
          inviteeIds: const ['m6'],
        ),
        isNull,
      );

      // Empty/whitespace title is rejected.
      expect(
        s.createInvitation(
          eventKey: 'k_empty',
          title: '   ',
          eventDate: DateTime(2026, 12, 28),
          space: AppSpace.family,
          inviteeIds: const ['m6'],
        ),
        isNull,
      );

      // Regular family member can invite in family, NOT in clan.
      s.setActingMember('fm3');
      expect(s.canInviteIn(AppSpace.family), isTrue);
      expect(s.canInviteIn(AppSpace.clan), isFalse);
      expect(
        s.createInvitation(
          eventKey: 'k_clan_deny',
          title: 'Họp họ trái phép',
          eventDate: DateTime(2026, 12, 28),
          space: AppSpace.clan,
          inviteeIds: const ['m4'],
        ),
        isNull,
      );

      // Family viewer (fm5) cannot invite in family.
      s.setActingMember('fm5');
      expect(s.canInviteIn(AppSpace.family), isFalse);
      expect(
        s.createInvitation(
          eventKey: 'k_view_deny',
          title: 'Viewer mời',
          eventDate: DateTime(2026, 12, 28),
          space: AppSpace.family,
          inviteeIds: const ['m6'],
        ),
        isNull,
      );

      // Senior account cannot invite in family.
      final sSenior = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(sSenior.dispose);
      sSenior.bindCloudIdentity(
        uid: 'u_sr_inv',
        personId: 'p_hoa',
        level: SpaceAccessLevel.viewer,
        familyId: 'f_sr_inv',
        cloudLevel: 'senior',
      );
      expect(sSenior.canInviteIn(AppSpace.family), isFalse);
      expect(
        sSenior.createInvitation(
          eventKey: 'k_senior_deny',
          title: 'Ông bà mời',
          eventDate: DateTime(2026, 12, 28),
          space: AppSpace.family,
          inviteeIds: const ['m6'],
        ),
        isNull,
      );
    });

    test(
        'canManageInvitation restricts edit/lock/cancel/remind to host or admin and blocks locked reminders',
        () {
      final s = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(s.dispose);

      // Add a regular member fm_other so non-host member denial is tested against member role.
      s.setActingMember(null);
      expect(
        s.addSpaceMember(
          AppSpace.family,
          const SpaceMember(
            id: 'fm_other',
            personId: 'p_other',
            name: 'Thành viên khác',
            relation: 'Anh',
            note: '',
            role: 'Thành viên',
            accessLevel: SpaceAccessLevel.member,
            phone: '',
            province: '',
          ),
        ),
        isTrue,
      );

      // Member fm3 (pId m8) invites fm2 (m6) & self (m8).
      s.setActingMember('fm3');
      final inv = s.createInvitation(
        eventKey: 'k_host_check',
        title: '  Liên hoan cuối tuần  ',
        eventDate: DateTime(2026, 12, 28),
        space: AppSpace.family,
        inviteeIds: const ['m6', 'm8', 'm6', '  '],
        seatsPerTable: 0,
      )!;
      expect(inv.title, 'Liên hoan cuối tuần');
      expect(inv.inviteeIds, ['m6']); // self (m8), empty & duplicates stripped
      expect(inv.seatsPerTable, 6);
      expect(s.canManageInvitation(inv), isTrue);

      // Another regular member fm_other (p_other) cannot manage, lock, remind, or cancel.
      s.setActingMember('fm_other');
      expect(s.canManageInvitation(inv), isFalse);
      expect(s.updateInvitation(inv.copyWith(title: 'Đổi tên')), isFalse);
      expect(s.updateInvitationWithNotice(inv.copyWith(note: 'Ghi chú giả')),
          isFalse);
      expect(s.setInvitationLocked(inv.id, true), isFalse);
      expect(s.cancelInvitation(inv.id, reason: 'Huỷ giả'), isFalse);
      expect(s.remindInvitee(inv, 'm5'), isNull);

      // Space admin (null -> fm_self / m5) can manage and lock; locked blocks remind.
      s.setActingMember(null);
      expect(s.canManageInvitation(inv), isTrue);
      expect(s.setInvitationLocked(inv.id, true), isTrue);
      expect(s.remindInvitee(s.invitationById(inv.id)!, 'm6'), isNull);
      expect(s.setInvitationLocked(inv.id, false), isTrue);
      expect(s.remindInvitee(s.invitationById(inv.id)!, 'm6'), isNotNull);
      expect(s.cancelInvitation(inv.id), isTrue);
      expect(s.invitationById(inv.id)!.cancelled, isTrue);
    });

    test(
        'submitEventRsvp enforces space match, lock/deadline, and clan viewer block while allowing family senior',
        () {
      hubNowOverride = () => DateTime(2026, 12, 16, 10, 0);
      addTearDown(() => hubNowOverride = null);

      final s = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(s.dispose);

      final famInv = s.createInvitation(
        eventKey: 'ev_fam_rsvp',
        title: 'Cơm tất niên',
        eventDate: DateTime(2026, 12, 25),
        space: AppSpace.family,
        inviteeIds: const ['fm5', 'm6'],
        deadline: DateTime(2026, 12, 20),
      )!;
      final clanInv = s.createInvitation(
        eventKey: 'ev_clan_rsvp',
        title: 'Giỗ Tổ',
        eventDate: DateTime(2026, 12, 26),
        space: AppSpace.clan,
        inviteeIds: const ['m5', 'p_clan_viewer'],
      )!;

      // Space mismatch rejected.
      expect(
        s.submitEventRsvp(
          eventId: famInv.id,
          eventTitle: famInv.title,
          space: AppSpace.clan,
          status: RsvpStatus.going,
        ),
        isFalse,
      );

      // Clan viewer blocked on clan invitations.
      s.bindCloudClan(
        uid: 'u_clan_view',
        clanId: 'c1',
        personId: 'p_clan_viewer',
        level: SpaceAccessLevel.viewer,
      );
      expect(s.canAnswerInvitation(clanInv), isFalse);
      expect(
        s.submitEventRsvp(
          eventId: clanInv.id,
          eventTitle: clanInv.title,
          space: AppSpace.clan,
          status: RsvpStatus.going,
        ),
        isFalse,
      );

      // Family senior still allowed to RSVP on family invitations.
      s.bindCloudIdentity(
        uid: 'u_senior',
        personId: 'p_hoa',
        level: SpaceAccessLevel.viewer,
        familyId: 'f1',
        cloudLevel: 'senior',
      );
      expect(s.canAnswerInvitation(famInv), isTrue);
      expect(
        s.submitEventRsvp(
          eventId: famInv.id,
          eventTitle: famInv.title,
          space: AppSpace.family,
          status: RsvpStatus.going,
          adultsCount: 1,
        ),
        isTrue,
      );

      // Past deadline & locked return false.
      s.bindCloudIdentity(
        uid: 'u_admin',
        personId: 'm5',
        level: SpaceAccessLevel.admin,
        familyId: 'f1',
        cloudLevel: 'admin',
      );
      hubNowOverride = () => DateTime(2026, 12, 22, 10, 0);
      expect(s.canAnswerInvitation(famInv), isFalse);
      expect(
        s.submitEventRsvp(
          eventId: famInv.id,
          eventTitle: famInv.title,
          space: AppSpace.family,
          status: RsvpStatus.declined,
        ),
        isFalse,
      );
    });

    testWidgets(
        'InvitationScreen hides host actions from non-host regular member and shows locked notice in showRsvpSheet',
        (tester) async {
      final s = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(s.dispose);
      s.setActingMember('fm3');
      final inv = s.createInvitation(
        eventKey: 'ev_ui',
        title: 'Mừng thọ cuối năm',
        eventDate: DateTime(2026, 12, 29),
        space: AppSpace.family,
        inviteeIds: const ['m6'],
      )!;

      // View as invited regular member fm2 (not host, not admin).
      s.setActingMember('fm2');
      await tester.pumpWidget(
        wrapWithScope(s, InvitationScreen(invitationId: inv.id)),
      );
      await tester.pumpAndSettle();
      expect(find.text(appL10n.invitationLock), findsNothing);
      expect(find.text(appL10n.invitationCancel), findsNothing);

      // Host locks invitation, then non-host calls showRsvpSheet -> shows locked snackbar, no RSVP recorded.
      s.setActingMember('fm3');
      expect(s.setInvitationLocked(inv.id, true), isTrue);
      s.setActingMember('fm2');
      await tester.pumpAndSettle();

      await showRsvpSheet(
        tester.element(find.byType(InvitationScreen)),
        s.invitationById(inv.id)!,
      );
      await tester.pump();
      expect(find.text(appL10n.invitationLockedByHost), findsAtLeastNWidgets(1));
      expect(s.myRsvpForEvent(inv.id), isNull);
    });
  });

  group('Wave 8 Group 2: Messaging, DM Isolation & Sync Guards', () {
    test(
        'senior cannot delete non-direct familyMessages in state or SyncSpaceConfig but can delete own DM',
        () {
      final s = FamilyHubState(storage: MemoryKeyValueStore())
        ..completeOnboardingCreateNew(
          fullName: 'Bà Nội',
          familyName: 'Nhà Nội',
        )
        ..bindCloudIdentity(
          uid: 'u_sr',
          personId: 'p_sr',
          level: SpaceAccessLevel.viewer,
          familyId: 'f1',
          cloudLevel: 'senior',
        );
      addTearDown(s.dispose);

      final pub = s.sendFamilyMessage(
        channel: MessageChannelType.familyChat,
        content: 'Ông bà chào các con',
      )!;
      final dm = s.sendFamilyMessage(
        channel: MessageChannelType.direct,
        content: 'Nhắn riêng cho cháu',
        directPeerId: 'p_child',
      )!;

      expect(s.canDeleteMessage(pub), isFalse);
      expect(s.deleteFamilyMessage(pub.id), isFalse);
      expect(s.messageById(pub.id), isNotNull);

      expect(s.canDeleteMessage(dm), isTrue);
      expect(s.deleteFamilyMessage(dm.id), isTrue);
      expect(s.messageById(dm.id), isNull);

      // Sync check matches firestore.rules: block senior delete on familyMessages, allow DM.
      final famSync = SyncSpaceConfig.family(s);
      expect(
        famSync.canWriteItem!('familyMessages', pub.toJson(), null),
        isFalse,
      );
    });

    test(
        'clanBroadcast Option 1: blocks viewer always, blocks cloud member, allows local member reply on valid root only',
        () {
      final s = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(s.dispose);

      final clanRoot = s.sendFamilyMessage(
        channel: MessageChannelType.clanBroadcast,
        content: 'Thông báo họp họ',
      )!;
      final famRoot = s.sendFamilyMessage(
        channel: MessageChannelType.familyChat,
        content: 'Tin gia đình',
      )!;

      // Local non-cloud clan member: can reply to valid clanBroadcast root,
      // cannot start post, pin, fake rootId, or reply cross-channel.
      s.setActingMember('fm3'); // local clan access: member
      expect(s.canStartThreadIn('clanBroadcast'), isFalse);
      expect(s.canPinMessage(clanRoot), isFalse);
      expect(s.canReplyToMessage(clanRoot), isTrue);
      expect(s.canReactToMessage(clanRoot), isTrue);
      expect(
        s.sendFamilyMessage(
          channel: MessageChannelType.clanBroadcast,
          content: 'Fake root',
          threadRootId: 'non_existent_root',
        ),
        isNull,
      );
      expect(
        s.sendFamilyMessage(
          channel: MessageChannelType.clanBroadcast,
          content: 'Cross channel root',
          threadRootId: famRoot.id,
        ),
        isNull,
      );
      expect(
        s.sendFamilyMessage(
          channel: MessageChannelType.clanBroadcast,
          content: 'Con xin tham dự',
          threadRootId: clanRoot.id,
        ),
        isNotNull,
      );

      // Clan viewer (local & cloud): blocked from reply, react, pin.
      s.setActingMember(null);
      s.addSpaceMember(
        AppSpace.clan,
        const SpaceMember(
          id: 'cm_view',
          personId: 'p_cm_view',
          name: 'Khách Họ',
          relation: 'Cháu',
          role: 'Chỉ xem',
          accessLevel: SpaceAccessLevel.viewer,
        ),
      );
      s.setActingMember('cm_view');
      expect(s.canReplyToMessage(clanRoot), isFalse);
      expect(s.canReactToMessage(clanRoot), isFalse);
      expect(
        s.sendFamilyMessage(
          channel: MessageChannelType.clanBroadcast,
          content: 'Viewer reply',
          threadRootId: clanRoot.id,
        ),
        isNull,
      );

      // Cloud-bound clan member: blocked from clanBroadcast replies/reactions/pins.
      s.setActingMember(null);
      s.bindCloudClan(
        uid: 'u_cm',
        clanId: 'c1',
        personId: 'm8',
        level: SpaceAccessLevel.member,
      );
      expect(s.canReplyToMessage(clanRoot), isFalse);
      expect(s.canReactToMessage(clanRoot), isFalse);
      expect(
        s.sendFamilyMessage(
          channel: MessageChannelType.clanBroadcast,
          content: 'Cloud member reply',
          threadRootId: clanRoot.id,
        ),
        isNull,
      );
    });

    test(
        'DM isolation, empty participantIds guard, orphan reply promotion, LoveMessage bypass lock, and quick-reply ID uniqueness',
        () {
      hubNowOverride = () => DateTime(2026, 12, 16, 9, 30);
      addTearDown(() => hubNowOverride = null);

      final s = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(s.dispose);

      // Empty participantIds in direct message does not throw StateError.
      const malformedDm = FamilyMessage(
        id: 'dm_malformed',
        channel: MessageChannelType.direct,
        senderPersonId: 'p1',
        senderName: 'A',
        content: 'test',
        createdAtIso: '2026-12-16T09:00:00',
        timeLabel: '09:00',
      );
      expect(malformedDm.conversationKey, 'direct');

      // Unknown message ID cannot delete LoveMessage 'lm_1'.
      final loveBefore = s.loveMessages.length;
      expect(s.deleteFamilyMessage('lm_1'), isFalse);
      expect(s.loveMessages.length, loveBefore);

      // Create DM thread m5 <-> m6 with peer reply, verify 3rd-party fm2 isolation.
      final dmKey = s.directKeyWith('m6');
      final dmRoot = s.sendToConversation(dmKey, content: 'Chào em')!;
      s.setActingMember('fm2'); // m6
      final peerReply = s.sendToConversation(
        dmKey,
        content: 'Em chào anh',
        threadRootId: dmRoot.id,
      )!;

      // 3rd party fm3 (m8) cannot see, read, or react to m5<->m6 DM.
      s.setActingMember('fm3');
      expect(
        s.messagesForChannel(MessageChannelType.direct).any((m) => m.id == dmRoot.id),
        isFalse,
      );
      expect(s.threadReplies(dmRoot.id), isEmpty);
      s.toggleReactionOnMessage(dmRoot.id, '❤️');
      expect(s.messageById(dmRoot.id)!.reactions, isEmpty);

      // Admin m5 deletes their DM root -> peer reply survives and is promoted in threadRoots!
      s.setActingMember(null);
      expect(s.deleteFamilyMessage(dmRoot.id), isTrue);
      expect(s.messageById(dmRoot.id), isNull);
      expect(s.messageById(peerReply.id), isNotNull);
      expect(
        s.threadRoots(dmKey).any((m) => m.id == peerReply.id),
        isTrue,
      );

      // Blank senior quick reply ignored; consecutive quick replies under frozen clock get unique notif IDs.
      final notifBefore = s
          .computeInboxNotifications()
          .where((n) => n.id.startsWith('notif_senior_reply'))
          .length;
      s.sendSeniorQuickReply('   ');
      expect(
        s
            .computeInboxNotifications()
            .where((n) => n.id.startsWith('notif_senior_reply'))
            .length,
        notifBefore,
      );
      s.sendSeniorQuickReply('Ông khoẻ');
      s.sendSeniorQuickReply('Bà khoẻ');
      final addedNotifs = s
          .computeInboxNotifications()
          .where((n) => n.id.startsWith('notif_senior_reply'))
          .toList();
      expect(addedNotifs.length, notifBefore + 2);
      expect(addedNotifs[0].id, isNot(addedNotifs[1].id));
    });

    test(
        'pin, convertMessageToExpense, convertMessageToTask, and unreadMessagesCount without clan',
        () {
      final s = FamilyHubState(storage: MemoryKeyValueStore())
        ..completeOnboardingCreateNew(
          fullName: 'Chủ nhà',
          familyName: 'Nhà riêng',
        );
      addTearDown(s.dispose);

      // Add a stray clanBroadcast message when !hasClan -> unreadMessagesCount skips it.
      s.applyRemoteJson({
        'familyMessages': [
          const FamilyMessage(
            id: 'stray_clan_msg',
            channel: MessageChannelType.clanBroadcast,
            senderPersonId: 'other',
            senderName: 'Khác',
            content: 'Tin họ lạc',
            createdAtIso: '2026-12-16T08:00:00',
            timeLabel: '08:00',
          ).toJson(),
        ],
      });
      expect(s.hasClan, isFalse);
      expect(s.unreadMessagesCount(), 0);

      // Viewer / senior blocked from pinning, converting expense, or converting task.
      final famMsg = s.sendFamilyMessage(
        channel: MessageChannelType.familyChat,
        content: 'Mua sữa hết 200k',
      )!;
      expect(famMsg.detectedExpenseAmount, 200000);

      s.bindCloudIdentity(
        uid: 'u_sr_pin',
        personId: 'p_sr_pin',
        level: SpaceAccessLevel.viewer,
        familyId: s.cloudFamilyId ?? 'f_local',
        cloudLevel: 'senior',
      );
      expect(s.canPinMessage(famMsg), isFalse);
      s.togglePinFamilyMessage(famMsg.id);
      expect(s.messageById(famMsg.id)!.isPinned, isFalse);
      expect(s.convertMessageToExpense(famMsg.id), isFalse);
      expect(s.convertMessageToTask(famMsg.id), isFalse);

      // Senior sendFamilyMessage strips pinImmediately in public channels.
      final unpinned = s.sendFamilyMessage(
        channel: MessageChannelType.familyChat,
        content: 'Gửi thử ghim',
        pinImmediately: true,
      )!;
      expect(unpinned.isPinned, isFalse);
    });

    testWidgets(
        'ConversationListView renders English yesterday label without Vietnamese string and ThreadBody hides unauthorized composer',
        (tester) async {
      hubNowOverride = () => DateTime(2026, 12, 16, 14, 0);
      addTearDown(() => hubNowOverride = null);

      final s = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(s.dispose);
      s.setActingMember(null);
      final clanRoot = s.sendFamilyMessage(
        channel: MessageChannelType.clanBroadcast,
        content: 'Họp họ ngày mai',
      )!;
      // Inject a familyChat message from yesterday cleanly.
      s.applyRemoteJson({
        'familyMessages': [
          FamilyMessage(
            id: 'yest_msg',
            channel: MessageChannelType.familyChat,
            senderPersonId: 'm6',
            senderName: 'Trần Thị Mai',
            content: 'Hôm qua em mua cam',
            createdAtIso: DateTime(2026, 12, 15, 18, 30).toIso8601String(),
            timeLabel: 'Hôm qua, 18:30',
          ).toJson(),
          ...s.messagesForChannel(MessageChannelType.familyChat).map((m) => m.toJson()),
          ...s.messagesForChannel(MessageChannelType.clanBroadcast).map((m) => m.toJson()),
        ],
      });

      await tester.binding.setSurfaceSize(const Size(430, 880));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // English locale renders "Yesterday" cleanly.
      await tester.pumpWidget(
        wrapWithScope(
          s,
          const Scaffold(body: ConversationListView()),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Yesterday'), findsOneWidget);

      // Cloud-bound clan member opening ThreadScreen on clanBroadcast cannot see reply composer.
      s.bindCloudClan(
        uid: 'u_mem',
        clanId: 'c1',
        personId: 'm8',
        level: SpaceAccessLevel.member,
      );
      await tester.pumpWidget(
        wrapWithScope(s, ThreadScreen(rootId: clanRoot.id)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
    });
  });

  group('Wave 8 Group 3: SOS & Senior Contacts', () {
    test(
        'sosContacts validates dialable numbers and SosAlertService uses hubNow by default',
        () async {
      final frozenNow = DateTime.utc(2026, 12, 16, 11, 22, 33);
      hubNowOverride = () => frozenNow;
      addTearDown(() => hubNowOverride = null);

      final s = FamilyHubState(storage: MemoryKeyValueStore())
        ..completeOnboardingCreateNew(
          fullName: 'Ông Năm',
          familyName: 'Nhà Năm',
        )
        ..bindCloudIdentity(
          uid: 'u_sos',
          personId: 'p_sos',
          level: SpaceAccessLevel.admin,
          familyId: 'fam_sos',
        );
      addTearDown(s.dispose);

      // Non-dialable legacy emergency phone & senior contact phone are skipped.
      s.updateUserProfile(s.userProfile.copyWith(
        sosContacts: const [],
        emergencyContactName: 'Không hợp lệ',
        emergencyContactPhone: 'chưa có số',
      ));
      s.addSeniorContact(const SeniorContact(
        id: 'sc_bad',
        name: 'Số hỏng',
        relation: 'Con',
        phone: 'abc ---',
      ));
      expect(s.sosContacts, isEmpty);
      expect(s.sosFirstCall.phone, '115');

      // Consecutive SeniorContact creation gets unique IDs even if milliseconds are identical.
      final c1 = SeniorContact(
        id: s.newUniqueId('sc', s.seniorContacts.map((c) => c.id)),
        name: 'Con Trai',
        relation: 'Con',
        phone: '0911222333',
      );
      s.addSeniorContact(c1);
      final c2 = SeniorContact(
        id: s.newUniqueId('sc', s.seniorContacts.map((c) => c.id)),
        name: 'Con Gái',
        relation: 'Con',
        phone: '0944555666',
      );
      expect(c1.id, isNot(c2.id));

      final backend = MemoryBackend();
      final remote = MemoryRemoteStore.client(backend, 'dev_sos');
      final service = SosAlertService(
        remote: remote,
        state: s,
        deviceId: 'dev_sos',
      );
      final outcome = await service.sendSosAlert();
      expect(outcome, isNotNull);
      expect(outcome!.alert.atIso, frozenNow.toIso8601String());
    });

    testWidgets(
        'SosScreen test mode disables repeated alert taps and skips launchUrl SMS calls',
        (tester) async {
      final launched = <String>[];
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        launched.add('${call.method}:${call.arguments}');
        return true;
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null));

      SosService.debugCallOverride = (_) async => SosCallResult.dialer;
      SosService.debugBatteryOverride = 75;
      addTearDown(() {
        SosService.debugCallOverride = null;
        SosService.debugBatteryOverride = null;
      });

      final s = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(s.dispose);
      s.updateUserProfile(s.userProfile.copyWith(
        sosContacts: const [SosContact(name: 'Hùng', phone: '0912345678')],
      ));

      await tester.pumpWidget(
        wrapWithScope(
          s,
          Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => SosScreen.open(ctx, isTest: true),
                  child: const Text('open-sos'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open-sos'));
      await tester.pumpAndSettle();

      // Tap test SMS button -> does NOT invoke url_launcher, renders test preview.
      await tester.tap(find.text(appL10n.sosTextLocation));
      await tester.pump();
      expect(launched, isEmpty);
      expect(find.textContaining(appL10n.sosAlertTestNote), findsOneWidget);

      // Tap test SOS alert -> sets sent and disables subsequent taps.
      final sendBtn = find.byKey(const ValueKey('sos-send-alert'));
      await tester.tap(sendBtn);
      await tester.pump();
      expect(find.text(appL10n.sosAlertSentButton), findsOneWidget);
      await tester.tap(sendBtn);
      await tester.pump();

      await tester.ensureVisible(find.text(appL10n.commonDone, skipOffstage: false));
      await tester.pumpAndSettle();
      await tester.tap(find.text(appL10n.commonDone));
      await tester.pumpAndSettle();
      expect(s.sosLog, hasLength(1));
      expect(
        RegExp(RegExp.escape(appL10n.sosLogAlertTest))
            .allMatches(s.sosLog.first.summary)
            .length,
        1,
      );
    });
  });

  group('Wave 8 Group 4: Settings, Modules, Invites, Governance & AppLock', () {
    test(
        'member management, roles, modules, invites, transfer, merge, and governance enforce RBAC',
        () {
      hubNowOverride = () => DateTime(2026, 12, 16, 12, 0);
      addTearDown(() => hubNowOverride = null);

      final s = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(s.dispose);

      // Non-admin manager in clan cannot assign admin/manager roles or remove manager.
      s.setActingMember('cm2'); // clan manager
      expect(
        s.addSpaceMember(
          AppSpace.clan,
          const SpaceMember(
            id: 'cm_bad_mgr',
            name: 'Nâng Quyền Lậu',
            relation: 'Cháu',
            role: 'Quản trị',
            accessLevel: SpaceAccessLevel.admin,
          ),
        ),
        isFalse,
      );
      expect(s.canRemoveSpaceMember(AppSpace.clan, 'cm1'), isFalse);
      expect(
        s.createSpaceInvite(
          space: AppSpace.clan,
          presetAccessLevel: SpaceAccessLevel.admin,
        ),
        isNull,
      );
      expect(
        s.transferSpaceAdmin(
          space: AppSpace.clan,
          fromMemberId: 'cm1',
          toMemberId: 'cm2',
        ),
        isFalse,
      );

      // Regular member cannot add members, toggle modules, edit others, revoke invites, or merge.
      s.setActingMember(null);
      final famInvite = s.createSpaceInvite(space: AppSpace.family)!;
      s.setActingMember('fm3'); // m8, family member
      expect(
        s.addSpaceMember(
          AppSpace.family,
          const SpaceMember(
            id: 'fm_unauth',
            name: 'Thêm Lậu',
            relation: 'Em',
            role: 'Thành viên',
          ),
        ),
        isFalse,
      );
      expect(s.toggleModule(OptionalModule.vehicles, false, AppSpace.family),
          isFalse);
      expect(s.canRemoveSpaceMember(AppSpace.family, 'fm2'), isFalse);
      expect(s.removeSpaceMember(AppSpace.family, 'fm2'), isFalse);
      s.revokeSpaceInvite(famInvite.id);
      expect(s.findInviteByCode(famInvite.code)!.revoked, isFalse);

      // Non-manager cannot edit ANOTHER member via updateSpaceMember, CAN edit self.
      final mai = s.spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.id == 'fm2');
      expect(
        s.updateSpaceMember(AppSpace.family, mai.copyWith(name: 'Đổi Tên Mai')),
        isFalse,
      );
      final meAn = s.spaceSettings(AppSpace.family)
          .members
          .firstWhere((m) => m.id == 'fm3');
      expect(
        s.updateSpaceMember(AppSpace.family, meAn.copyWith(phone: '0900111222')),
        isTrue,
      );
      // Cannot raise own role.
      expect(
        s.updateSpaceMember(
          AppSpace.family,
          meAn.copyWith(accessLevel: SpaceAccessLevel.admin),
        ),
        isFalse,
      );

      // Clan viewer cannot request tree change or merge persons.
      s.bindCloudClan(
        uid: 'u_view',
        clanId: 'c1',
        personId: 'm8',
        level: SpaceAccessLevel.viewer,
      );
      expect(
        s.requestTreeChange(personId: 'm4', kind: 'edit', note: 'Viewer edit'),
        isNull,
      );
      expect(
        s.mergeDuplicatePersons(primaryPersonId: 'm5', duplicatePersonId: 'm8'),
        isFalse,
      );

      // Non-admin cannot apply or undo branch merge; admin gets unique merge snapshot IDs.
      final pkg = BranchPackage(
        rootId: 'x1',
        senderId: 'x2',
        senderName: 'Mới',
        clanName: 'Chi mới',
        members: [
          _mergeNode('x1', 'Nguyễn Bá Thứ', 2),
          _mergeNode('x2', 'Nguyễn Văn Mới 1', 3, parent: 'x1'),
        ],
      );
      final plan = planMerge(pkg, 'x1', s.genealogy, 'm3');
      expect(s.applyBranchMerge(plan, {}), isNull);

      s.bindCloudClan(
        uid: 'u_adm',
        clanId: 'c1',
        personId: 'm5',
        level: SpaceAccessLevel.admin,
      );
      s.setActingMember(null);
      final sum1 = s.applyBranchMerge(plan, {})!;
      expect(sum1, isNotEmpty);
      final pkg2 = BranchPackage(
        rootId: 'y1',
        senderId: 'y2',
        senderName: 'Mới 2',
        clanName: 'Chi mới 2',
        members: [
          _mergeNode('y1', 'Nguyễn Bá Thứ', 2),
          _mergeNode('y2', 'Nguyễn Văn Mới 2', 3, parent: 'y1'),
        ],
      );
      final plan2 = planMerge(pkg2, 'y1', s.genealogy, 'm3');
      s.applyBranchMerge(plan2, {})!;
      final merges = s.recentMerges;
      expect(merges.length, 2);
      expect(merges[0].id, isNot(merges[1].id));

      // Non-admin cannot undo merge.
      s.bindCloudClan(
        uid: 'u_mgr',
        clanId: 'c1',
        personId: 'p_tuan',
        level: SpaceAccessLevel.manager,
      );
      expect(s.undoBranchMerge(merges[0].id), isFalse);
      s.bindCloudClan(
        uid: 'u1',
        clanId: 'c1',
        personId: 'm5',
        level: SpaceAccessLevel.admin,
      );
      expect(s.undoBranchMerge(merges[0].id), isTrue);

      // transferSpaceAdmin requires source member to be admin.
      expect(
        s.transferSpaceAdmin(
          space: AppSpace.clan,
          fromMemberId: 'cm2', // manager, not admin
          toMemberId: 'cm3',
        ),
        isFalse,
      );
    });

    test('AppLock enforces 4-6 digit PIN and treats empty vaultPin as uninitialized',
        () {
      final s = FamilyHubState(storage: MemoryKeyValueStore())
        ..completeOnboardingCreateNew(fullName: 'An', familyName: 'Nhà An');
      addTearDown(s.dispose);

      // Initialized flag true with empty hash still requires initial PIN setup.
      s.updateAppSettings(
        s.appSettings.copyWith(vaultPinInitialized: true, vaultPin: ''),
      );
      expect(s.needsInitialPinSetup, isTrue);

      expect(s.updateAppPin('123'), isFalse);
      expect(s.updateAppPin('abcd'), isFalse);
      expect(s.updateAppPin('1234567'), isFalse);
      expect(s.updateAppPin(' 2468 '), isTrue);
      expect(s.needsInitialPinSetup, isFalse);
      expect(s.verifyAppPin('2468'), isTrue);
    });

    testWidgets(
        'MemberPicker hides Add New Member button for non-manager and shows it for admin',
        (tester) async {
      final s = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(s.dispose);

      // Non-manager fm3 opens picker -> Add New button hidden.
      s.setActingMember('fm3');
      await tester.pumpWidget(
        wrapWithScope(
          s,
          Scaffold(
            body: HubMemberPicker(
              state: s,
              space: AppSpace.family,
              label: 'Chọn thành viên test',
              includeClanRelatives: false,
              selectedIds: const [],
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(appL10n.memberPickChoose));
      await tester.pumpAndSettle();
      expect(find.byType(DraggableScrollableSheet), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -800));
      await tester.pumpAndSettle();
      expect(find.text(appL10n.memberPickAddNew), findsNothing);

      // Close sheet, switch to admin, reopen -> Add New button visible.
      Navigator.of(tester.element(find.byType(DraggableScrollableSheet))).pop();
      await tester.pumpAndSettle();
      s.setActingMember(null);
      await tester.pumpAndSettle();
      await tester.tap(find.text(appL10n.memberPickChoose));
      await tester.pumpAndSettle();
      expect(find.byType(DraggableScrollableSheet), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(appL10n.memberPickAddNew),
        250,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(appL10n.memberPickAddNew), findsOneWidget);
    });
  });
}
