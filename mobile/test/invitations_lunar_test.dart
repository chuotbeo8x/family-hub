import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/core/widgets/hub_lunar_date_picker.dart';
import 'package:family_hub/features/events/presentation/invitation_screens.dart';
import 'package:family_hub/main.dart';

Future<void> pumpIn(WidgetTester t, FamilyHubState s, Widget child) async {
  await t.binding.setSurfaceSize(const Size(420, 1400));
  await t.pumpWidget(FamilyHubScope(
    state: s,
    child: MaterialApp(theme: AppTheme.lightTheme, home: child),
  ));
  await t.pumpAndSettle();
}

EventInvitation invite(FamilyHubState s, {int seats = 6}) {
  final now = DateTime.now();
  return s.createInvitation(
    eventKey: 'ev_test',
    title: 'Mừng thọ bà',
    eventDate: now.add(const Duration(days: 10)),
    space: AppSpace.family,
    inviteeIds: const ['m6', 'm8', 'p_hoa'],
    deadline: now.add(const Duration(days: 5)),
    seatsPerTable: seats,
    note: 'Nhà hàng Sen',
  )!;
}

void main() {
  group('Invitations', () {
    test('sending posts in the family chat, notifies and links the event', () {
      final s = FamilyHubState.sample();
      final inv = invite(s);
      expect(s.invitationForEventKey('ev_test')?.id, inv.id);
      final msg = s.messageById(inv.messageId!)!;
      expect(msg.channel, MessageChannelType.familyChat);
      expect(msg.linkedEventId, inv.id);
      expect(msg.content, contains('Mừng thọ bà'));
      expect(
        s.computeInboxNotifications().any((n) =>
            n.actionType == NotificationActionType.openRsvp &&
            n.actionTargetId == inv.id),
        isTrue,
      );
      expect(s.isInvitationHost(inv), isTrue);
    });

    test('not answered list and tables follow the chosen seats per table', () {
      final s = FamilyHubState.sample();
      final inv = invite(s, seats: 8);
      expect(s.notAnsweredIds(inv), ['m6', 'm8', 'p_hoa']);
      s.setActingMember('fm2'); // Mai answers
      s.submitEventRsvp(
        eventId: inv.id,
        eventTitle: inv.title,
        space: inv.space,
        status: RsvpStatus.going,
        adultsCount: 7,
        childrenCount: 2,
      );
      s.setActingMember(null);
      expect(s.notAnsweredIds(inv), ['m8', 'p_hoa']);
      final sum = s.rsvpSummaryForEvent(inv.id);
      expect(sum.totalPeople, 9);
      expect(sum.estimatedTables, 2); // 9 / 8 per table
    });

    test('locked or past the deadline: answers are refused', () {
      final s = FamilyHubState.sample();
      final inv = invite(s);
      s.setInvitationLocked(inv.id, true);
      s.setActingMember('fm2');
      s.submitEventRsvp(
        eventId: inv.id,
        eventTitle: inv.title,
        space: inv.space,
        status: RsvpStatus.going,
      );
      expect(s.rsvpsForEvent(inv.id), isEmpty);
      final open = s.invitationById(inv.id)!.copyWith(locked: false);
      expect(
        s.canAnswerInvitation(
            open, DateTime.now().add(const Duration(days: 6))),
        isFalse,
      );
      expect(s.canAnswerInvitation(open), isTrue);
    });

    test('nudging someone sends them a private message', () {
      final s = FamilyHubState.sample();
      final inv = invite(s);
      final msg = s.remindInvitee(inv, 'm8')!;
      expect(msg.channel, MessageChannelType.direct);
      expect(msg.participantIds, containsAll(['m5', 'm8']));
      expect(msg.content, contains('Mừng thọ bà'));
    });

    test('invitee sees it as pending until they answer', () {
      final s = FamilyHubState.sample();
      final inv = invite(s);
      s.setActingMember('fm3'); // An
      expect(s.pendingInvitationsForMe().map((i) => i.id), contains(inv.id));
      s.submitEventRsvp(
        eventId: inv.id,
        eventTitle: inv.title,
        space: inv.space,
        status: RsvpStatus.declined,
      );
      expect(s.pendingInvitationsForMe().map((i) => i.id),
          isNot(contains(inv.id)));
    });

    test('invitation survives a save and reload', () async {
      final storage = MemoryKeyValueStore();
      final s = FamilyHubState.sample(storage: storage);
      final inv = invite(s, seats: 10);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final r = FamilyHubState(storage: storage);
      await r.loadFromStorage();
      final back = r.invitationById(inv.id)!;
      expect(back.seatsPerTable, 10);
      expect(back.inviteeIds, ['m6', 'm8', 'p_hoa']);
      expect(back.note, 'Nhà hàng Sen');
    });

    testWidgets('host sees numbers, who has not answered and can lock',
        (t) async {
      final s = FamilyHubState.sample();
      final inv = invite(s);
      await pumpIn(t, s, InvitationScreen(invitationId: inv.id));
      expect(find.text('Bạn là người mời'), findsOneWidget);
      expect(find.text('Chưa trả lời (3)'), findsOneWidget);
      await t.tap(find.text('Chốt số'));
      await t.pumpAndSettle();
      expect(s.invitationById(inv.id)!.locked, isTrue);
      expect(find.text('Đã chốt số'), findsOneWidget);
    });

    testWidgets('invitee answers Đi with head counts', (t) async {
      final s = FamilyHubState.sample();
      final inv = invite(s);
      s.setActingMember('fm2');
      await pumpIn(t, s, InvitationScreen(invitationId: inv.id));
      await t.tap(find.text('Đi'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Thêm Người lớn'));
      await t.pump();
      await t.tap(find.text('Gửi trả lời'));
      await t.pumpAndSettle();
      final r = s.myRsvpForEvent(inv.id)!;
      expect(r.status, RsvpStatus.going);
      expect(r.adultsCount, 2);
      expect(find.text('Nhà bạn: Tham dự'), findsOneWidget);
    });
  });

  group('Senior mode', () {
    testWidgets('grandma answers an invitation with one big tap', (t) async {
      final s = FamilyHubState.sample();
      // Keep the sample event ahead of today whatever the date.
      s.updateInvitation(s.invitationById('inv_2')!.copyWith(
          clearDeadline: true,
          eventDateIso: DateTime.now().add(const Duration(days: 3)).toIso8601String()));
      s.setActingMember('fm5'); // Bà Hoa, invited to inv_2
      s.toggleSeniorMode(true);
      // Test glyphs are much wider than the real font: use a wide surface.
      await t.binding.setSurfaceSize(const Size(1400, 3000));
      await t.pumpWidget(FamilyHubApp(initialState: s));
      await t.pumpAndSettle();
      expect(find.text('CÓ, TÔI ĐI'), findsOneWidget);
      await t.tap(find.text('CÓ, TÔI ĐI'));
      await t.pumpAndSettle();
      final r = s.myRsvpForEvent('inv_2')!;
      expect(r.status, RsvpStatus.going);
      expect(r.adultsCount, 1);
      expect(find.text('CÓ, TÔI ĐI'), findsNothing);
      expect(find.text('Đã báo: Tham dự'), findsOneWidget);
    });
  });

  group('Lunar dates', () {
    test('a yearly lunar giỗ lands on the right solar day each year', () {
      const ev = CustomCalendarEvent(
        id: 'g1',
        title: 'Giỗ ông',
        solarDate: SolarDate(day: 3, month: 12, year: 2026),
        lunarLabel: '25/10',
        lunarDay: 25,
        lunarMonth: 10,
        repeatYearlyLunar: true,
      );
      final y2026 = lunarToSolarSafe(
          const LunarDate(day: 25, month: 10, year: 2026));
      final y2027 = lunarToSolarSafe(
          const LunarDate(day: 25, month: 10, year: 2027));
      expect(y2026, const SolarDate(day: 3, month: 12, year: 2026));
      expect(ev.occursOn(y2026), isTrue);
      expect(ev.occursOn(y2027), isTrue);
      expect(ev.occursOn(const SolarDate(day: 3, month: 12, year: 2027)),
          y2027 == const SolarDate(day: 3, month: 12, year: 2027));
      // Not before the first year.
      expect(
          ev.occursOn(lunarToSolarSafe(
              const LunarDate(day: 25, month: 10, year: 2025))),
          isFalse);
    });

    test('day 30 falls on day 29 when the lunar month is short', () {
      for (var y = 2024; y <= 2030; y++) {
        for (var m = 1; m <= 12; m++) {
          final s = lunarToSolarSafe(LunarDate(day: 30, month: m, year: y));
          final back = VietnameseLunarCalendar.solarToLunar(s);
          expect(back.month, m, reason: '30/$m/$y');
          expect(back.day >= 29, isTrue, reason: '30/$m/$y');
        }
      }
    });

    test('a giỗ shows in the calendar on its solar day', () {
      final s = FamilyHubState.sample();
      final items = s.unifiedEventsForDate(DateTime(2026, 12, 3));
      expect(items.any((i) => i.title == 'Lễ Giỗ Tổ Đại Tộc'), isTrue);
      final key = s.invitationKeyForItem(
          items.firstWhere((i) => i.title == 'Lễ Giỗ Tổ Đại Tộc'));
      expect(key, 'ev_4@2026');
      expect(s.invitationForEventKey(key)?.id, 'inv_1');
    });

    test('picking a lunar date gives the matching solar date', () {
      final p = HubDatePick.fromLunar(
          const LunarDate(day: 1, month: 1, year: 2027));
      expect(p.byLunar, isTrue);
      expect(VietnameseLunarCalendar.solarToLunar(p.solar),
          const LunarDate(day: 1, month: 1, year: 2027));
    });
  });
}
