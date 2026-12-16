import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/senior/presentation/senior_dashboard_screen.dart';
import 'package:family_hub/core/utils/date_format.dart';

// Người cao tuổi: việc hôm nay của ông bà, người hay gọi lên đầu.
void main() {
  test('today for grandma: her event, follow-up visit, task given to her', () {
    final s = FamilyHubState.sample();
    s.setActingMember('fm5');
    final me = s.actingDisplayName;
    final now = DateTime.now();
    final today = SolarDate.fromDateTime(now);
    s.setActingMember(null);
    s.addCustomEvent(CustomCalendarEvent(
        id: 'e1', title: 'Đi chùa', solarDate: today, lunarLabel: '', startTime: '07:30', attendeeNames: [me]));
    s.addCustomEvent(CustomCalendarEvent(
        id: 'e2', title: 'Việc của người khác', solarDate: today, lunarLabel: '', attendeeNames: const ['Ai đó']));
    s.saveMedicalVisit(MedicalVisit(
        id: 'v1', personName: me, date: '01/11/2026', nextVisit: formatDdMmYyyy(now), place: 'BV Bạch Mai'));
    s.setActingMember('fm5');
    final agenda = s.seniorAgendaToday(now);
    final titles = agenda.map((a) => a.title).toList();
    expect(titles, contains('Đi chùa'));
    expect(titles, contains('Đi tái khám'));
    expect(titles, isNot(contains('Việc của người khác')));
    expect(agenda.first.time, '07:30');
  });

  test('most called contact comes first', () {
    final s = FamilyHubState.sample();
    final last = s.seniorContacts.last;
    s.noteSeniorCall(last.id);
    expect(s.seniorContacts.first.id, last.id);
  });

  test(
      'T7-M1: seniorDosesToday và currentUserProvince giữ đúng hồ sơ nhà khi đang ở tab Họ',
      () async {
    final s = FamilyHubState()
      ..completeOnboardingCreateNew(
        fullName: 'Ông Nội',
        province: 'Huế',
        familyName: 'Nhà Nội',
      );
    addTearDown(s.dispose);
    final famPid = s.myPersonId;
    s.genealogy.addMember(const ClanMember(
      id: 'p_clan_khac',
      name: 'Cụ Trên Cây',
      relation: 'Thành viên',
      branch: 'Chi 1',
      generation: 2,
      province: 'Nam Định',
    ));
    s.bindCloudIdentity(
      uid: 'u1',
      personId: famPid,
      level: SpaceAccessLevel.admin,
      familyId: 'f_1',
    );
    s.bindCloudClan(
      uid: 'u1',
      clanId: 'c_1',
      personId: 'p_clan_khac',
      level: SpaceAccessLevel.member,
    );
    s.setSpace(AppSpace.clan);

    expect(s.currentUserProvince, 'Huế');

    await s.addMedicineDose(
      title: 'Thuốc huyết áp của tôi',
      timeLabel: '07:00',
      dosage: '1 viên',
      memberName: 'Tên khác trên đơn',
      memberIds: [famPid],
      spaceOwner: AppSpace.family,
    );
    await s.addMedicineDose(
      title: 'Thuốc của cháu',
      timeLabel: '08:00',
      dosage: '1 viên',
      memberName: 'Cháu Minh',
      memberIds: ['p_other'],
      spaceOwner: AppSpace.family,
    );
    final doses = s.seniorDosesToday();
    expect(doses.map((d) => d.title), ['Thuốc huyết áp của tôi']);
  });

  testWidgets(
      'T7-M1: _SeniorInvitations hiện lời mời đã trả lời của cả Gia đình và Dòng họ khi đang ở tab Họ',
      (t) async {
    final s = FamilyHubState()
      ..completeOnboardingCreateNew(
        fullName: 'Ông Nội',
        familyName: 'Nhà Nội',
      );
    addTearDown(s.dispose);
    final famPid = s.myPersonId;
    s.bindCloudIdentity(
      uid: 'u1',
      personId: famPid,
      level: SpaceAccessLevel.admin,
      familyId: 'f_1',
    );
    s.bindCloudClan(
      uid: 'u1',
      clanId: 'c_1',
      personId: 'p_clan_khac',
      level: SpaceAccessLevel.member,
    );

    final nextWeek = DateTime.now().add(const Duration(days: 3));
    final famInv = EventInvitation(
      id: 'inv_fam_answered',
      eventKey: 'ev_fam',
      title: 'Cơm gia đình cuối tuần',
      eventDateIso: nextWeek.toIso8601String(),
      dateLabel: FamilyHubState.invitationDateLabel(nextWeek),
      space: AppSpace.family,
      hostPersonId: 'p_host_fam',
      hostName: 'Con trai',
      inviteeIds: [famPid],
      createdAtIso: DateTime.now().toIso8601String(),
    );
    final clanInv = EventInvitation(
      id: 'inv_clan_answered',
      eventKey: 'ev_clan',
      title: 'Họp mặt dòng họ',
      eventDateIso: nextWeek.toIso8601String(),
      dateLabel: FamilyHubState.invitationDateLabel(nextWeek),
      space: AppSpace.clan,
      hostPersonId: 'p_host_clan',
      hostName: 'Trưởng họ',
      inviteeIds: const ['p_clan_khac'],
      createdAtIso: DateTime.now().toIso8601String(),
    );
    s.applyRemoteJson({
      'eventInvitations': [famInv.toJson(), clanInv.toJson()],
    });
    s.submitEventRsvp(
      eventId: famInv.id,
      eventTitle: famInv.title,
      space: AppSpace.family,
      status: RsvpStatus.going,
    );
    s.submitEventRsvp(
      eventId: clanInv.id,
      eventTitle: clanInv.title,
      space: AppSpace.clan,
      status: RsvpStatus.going,
    );

    // Đang ở tab Họ nhưng vẫn phải hiện lời mời đã trả lời của cả Gia đình lẫn Dòng họ.
    s.setSpace(AppSpace.clan);

    await t.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      FamilyHubScope(
        state: s,
        child: MaterialApp(
          theme: AppTheme.seniorTheme,
          home: const SeniorDashboardScreen(),
        ),
      ),
    );
    await t.pumpAndSettle();

    expect(find.text('Cơm gia đình cuối tuần'), findsOneWidget);
    expect(find.text('Họp mặt dòng họ'), findsOneWidget);
  });
}
