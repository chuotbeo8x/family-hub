import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/inbox/presentation/conversation_screens.dart';
import 'package:family_hub/features/members/presentation/member_profile_screen.dart';
import 'package:family_hub/features/notebook/presentation/item_detail_sheets.dart';

Future<void> pumpIn(WidgetTester t, FamilyHubState s, Widget child) async {
  await t.binding.setSurfaceSize(const Size(420, 900));
  await t.pumpWidget(FamilyHubScope(
    state: s,
    child: MaterialApp(theme: AppTheme.lightTheme, home: child),
  ));
  await t.pumpAndSettle();
}

void main() {
  group('Conversations & threads', () {
    test('list has the family channels and the seeded direct chat', () {
      final s = FamilyHubState.sample();
      expect(s.currentActorPersonId, 'm5');
      final keys = s.messageConversations().map((c) => c.key).toList();
      expect(keys.take(3), ['familyChat', 'seniorMailbox', 'clanBroadcast']);
      expect(keys, contains(directConversationKey('m5', 'm6')));
      final dm = s
          .messageConversations()
          .firstWhere((c) => c.key == directConversationKey('m5', 'm6'));
      expect(dm.title, 'Trần Thị Mai');
      expect(dm.peerPersonId, 'm6');
      expect(dm.unreadCount, 1);
    });

    test('replies attach to the thread root, even a reply to a reply', () {
      final s = FamilyHubState.sample();
      final root = s.sendToConversation('familyChat', content: 'Tối nay ăn gì?')!;
      final r1 = s.sendToConversation('familyChat',
          content: 'Ăn phở', threadRootId: root.id)!;
      final r2 = s.sendToConversation('familyChat',
          content: 'Đồng ý', threadRootId: r1.id)!;
      expect(r1.threadRootId, root.id);
      expect(r2.threadRootId, root.id);
      expect(s.threadReplies(root.id).map((m) => m.id), [r1.id, r2.id]);
      expect(s.threadRoots('familyChat').any((m) => m.id == r1.id), isFalse);
      expect(s.threadRoots('familyChat').last.id, root.id);
    });

    test('direct message stores both people and a stable key', () {
      final s = FamilyHubState.sample();
      final key = s.directKeyWith('m8');
      expect(key, directConversationKey('m8', 'm5'));
      final msg = s.sendToConversation(key, content: 'Con học xong chưa?')!;
      expect(msg.channel, MessageChannelType.direct);
      expect(msg.participantIds, ['m5', 'm8']);
      expect(msg.recipientName, 'Nguyễn Minh An');
      expect(msg.conversationKey, key);
      expect(s.threadRoots(key).single.id, msg.id);

      final back = FamilyMessage.fromJson(msg.toJson());
      expect(back.participantIds, ['m5', 'm8']);
      expect(back.conversationKey, key);
    });

    test('opening a conversation leaves thread replies unread until the '
        'thread is opened', () {
      final s = FamilyHubState.sample();
      expect(s.unreadInThread('fmsg_2'), 1); // An's reply
      s.markConversationRead('familyChat');
      expect(s.unreadInThread('fmsg_2'), 1);
      s.markThreadRead('fmsg_2');
      expect(s.unreadInThread('fmsg_2'), 0);
      expect(s.unreadInConversation('familyChat'), 0);
    });

    test('clan board: only admins start posts, anyone replies', () {
      final s = FamilyHubState.sample();
      expect(s.canStartThreadIn('clanBroadcast'),
          s.canPostToChannel(MessageChannelType.clanBroadcast));
      final reply = s.sendToConversation('clanBroadcast',
          content: 'Nhà con đi 4 người ạ', threadRootId: 'cmsg_1');
      expect(reply, isNotNull);
      expect(reply!.threadRootId, 'cmsg_1');
    });

    testWidgets('thread screen shows the root, replies and sends a reply',
        (t) async {
      final s = FamilyHubState.sample();
      await pumpIn(t, s, const ThreadScreen(rootId: 'fmsg_2'));
      expect(find.text('Chuỗi trả lời'), findsOneWidget);
      expect(find.text('2 trả lời'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Bố mua bia nhé');
      await t.tap(find.byTooltip('Gửi'));
      await t.pumpAndSettle();
      expect(find.text('3 trả lời'), findsOneWidget);
      expect(s.threadReplies('fmsg_2').last.content, 'Bố mua bia nhé');
    });
  });

  group('Member profile', () {
    test('items are gathered by the names a person goes by', () {
      final s = FamilyHubState.sample();
      expect(s.medicinesForPerson('m5').map((d) => d.title),
          contains('Vitamin Tổng Hợp & Omega 3'));
      expect(s.openTasksForPerson('m6'), isNotEmpty);
      expect(s.personIdForName('Bé Bắp (18T)'), 'p_bap');
      // "Mẹ Hoa / Bà Nội" is found through relation + given name.
      expect(s.medicinesForPerson('p_hoa').map((d) => d.title),
          contains('Thuốc Uống Tối'));
    });

    test('items saved with member ids are found by id, not by name', () async {
      final s = FamilyHubState.sample();
      await s.addMedicineDose(
        title: 'Siro ho',
        timeLabel: '20:00',
        dosage: '5ml',
        memberName: 'Cu Tí', // a nickname that matches nobody
        memberIds: const ['fm3'],
      );
      expect(s.medicinesForPerson('m8').map((d) => d.title), contains('Siro ho'));
      final back = MedicineDose.fromJson(
          s.medicineDoses.firstWhere((d) => d.title == 'Siro ho').toJson());
      expect(back.memberIds, ['fm3']);
      expect(s.vaccinesForPerson('p_bap'), isNotEmpty);
    });

    testWidgets('profile shows call, message and edit; Nhắn opens the chat',
        (t) async {
      final s = FamilyHubState.sample();
      await pumpIn(t, s, const MemberProfileScreen(personId: 'm6'));
      expect(find.text('Trần Thị Mai'), findsWidgets);
      expect(find.text('Gọi'), findsOneWidget);
      expect(find.text('Nhắn'), findsOneWidget);
      expect(find.text('Sửa'), findsOneWidget); // m5 is family admin
      expect(find.text('Việc đang làm'), findsOneWidget);
      await t.tap(find.text('Nhắn'));
      await t.pumpAndSettle();
      expect(find.textContaining('giấy tờ xe'), findsOneWidget);
    });

    testWidgets('own profile has no call or message buttons', (t) async {
      final s = FamilyHubState.sample();
      await pumpIn(t, s, const MemberProfileScreen(personId: 'm5'));
      expect(find.text('Hồ sơ của bạn'), findsOneWidget);
      expect(find.text('Nhắn'), findsNothing);
      expect(find.text('Gọi'), findsNothing);
    });
  });

  group('Detail before edit', () {
    testWidgets('medicine opens a detail sheet with Sửa and Xoá', (t) async {
      final s = FamilyHubState.sample();
      final dose = s.medicinesForPerson('m5').first;
      await pumpIn(
        t,
        s,
        Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showMedicineDetail(ctx, s, dose),
                child: const Text('mở'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('mở'));
      await t.pumpAndSettle();
      expect(find.text(dose.title), findsOneWidget);
      expect(find.text('Sửa'), findsOneWidget);
      expect(find.text('Xoá'), findsOneWidget);
      final wasTaken = dose.taken;
      await t.tap(find.text(wasTaken ? 'Đánh dấu chưa uống' : 'Đã uống'));
      await t.pumpAndSettle();
      expect(
        s.medicineDoses.firstWhere((d) => d.alarmId == dose.alarmId).taken,
        !wasTaken,
      );
    });
  });
}
