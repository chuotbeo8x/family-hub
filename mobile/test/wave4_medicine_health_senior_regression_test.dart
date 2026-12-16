import 'dart:convert';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/invite_redeem_client.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/date_format.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/care/presentation/care_screens.dart';
import 'package:family_hub/features/care/presentation/health_screens.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/features/members/presentation/member_profile_screen.dart';
import 'package:family_hub/features/senior/presentation/emergency_card.dart';
import 'package:family_hub/features/senior/presentation/senior_dashboard_screen.dart';
import 'package:family_hub/features/today/presentation/today_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _SyncDevice {
  _SyncDevice(this.backend, this.id)
      : auth = FakeAuthService(),
        store = MemoryKeyValueStore() {
    state = FamilyHubState(storage: store);
  }

  final MemoryBackend backend;
  final String id;
  final FakeAuthService auth;
  final MemoryKeyValueStore store;
  late FamilyHubState state;
  late MemoryRemoteStore remote;
  late SyncEngine sync;
  late CloudFamilyService family;

  void wire() {
    remote = MemoryRemoteStore.client(backend, id);
    sync = SyncEngine(state: state, remote: remote, local: store, deviceId: id);
    family = CloudFamilyService(
      remote: remote,
      state: state,
      sync: sync,
      inviteClient: MemoryInviteRedeemClient(remote: remote, deviceId: id),
    );
  }
}

Future<void> _settleSync(WidgetTester t, {bool Function()? until}) async {
  for (var i = 0; i < 40 && !(until?.call() ?? false); i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 80));
  }
  await t.pumpAndSettle();
}

Future<T> _awaitSync<T>(WidgetTester t, Future<T> future) async {
  var done = false;
  late T value;
  Object? error;
  future.then((v) {
    value = v;
    done = true;
  }, onError: (Object e) {
    error = e;
    done = true;
  });
  await _settleSync(t, until: () => done);
  if (!done) fail('Sync future timed out');
  if (error != null) throw error!;
  return value;
}

FamilyHubState _cleanState(
  WidgetTester? t, {
  required DateTime now,
  bool withClan = false,
  AppSpace space = AppSpace.family,
}) {
  hubNowOverride = () => now;
  final state = FamilyHubState(
    storage: MemoryKeyValueStore(),
    alarmService: MockLocalAlarmService(),
  );
  state.completeOnboardingCreateNew(
    fullName: 'Nguyễn An',
    familyName: 'Gia đình An',
    quickRelatives: const [
      (
        name: 'Bà Hoa',
        relation: 'Mẹ',
        gender: PersonGender.female,
        phone: '0901112233',
      ),
    ],
  );
  if (withClan) {
    state.createClan(name: 'Họ Nguyễn');
  }
  state.setSpace(space);
  if (t != null) {
    addTearDown(() => hubNowOverride = null);
    addTearDown(state.dispose);
  }
  return state;
}

Widget _wrapApp(
  FamilyHubState state,
  Widget home, {
  ThemeData? theme,
}) {
  return FamilyHubScope(
    state: state,
    child: MaterialApp(
      theme: theme ?? AppTheme.lightTheme,
      localizationsDelegates: kAppLocalizationsDelegates,
      supportedLocales: kAppSupportedLocales,
      locale: const Locale('vi'),
      home: home,
    ),
  );
}

void main() {
  tearDown(() {
    hubNowOverride = null;
  });

  group('Wave 4 Group 1: Medicine sync & medTakes truth', () {
    testWidgets(
      'Senior unticking an Admin-ticked dose converges via medTakes without resurrection',
      (t) async {
        hubNowOverride = () => DateTime(2026, 12, 16, 8, 5);
        final backend = MemoryBackend();
        final admin = _SyncDevice(backend, 'ADMIN');
        admin.state.completeOnboardingCreateNew(
          fullName: 'Con Cả',
          familyName: 'Nhà Họ Trần',
          quickRelatives: const [
            (
              name: 'Bà Nội',
              relation: 'Mẹ',
              gender: PersonGender.female,
              phone: '0902223344',
            ),
          ],
        );
        admin.wire();
        final senior = _SyncDevice(backend, 'SENIOR')..wire();
        addTearDown(() {
          admin.state.dispose();
          senior.state.dispose();
        });

        final ua = await _awaitSync(t, admin.auth.signInWithGoogle());
        await _awaitSync(t, admin.family.createFamily(ua));
        final baPid = admin.state.allPersons
            .firstWhere((p) => p.fullName == 'Bà Nội')
            .id;

        await _awaitSync(
          t,
          admin.state.addMedicineDose(
            title: 'Thuốc tim mạch',
            timeLabel: '07:00',
            dosage: '1 viên',
            memberName: 'Bà Nội',
            memberIds: [baPid],
          ),
        );
        final adminDose = admin.state.medicineDoses
            .firstWhere((d) => d.title == 'Thuốc tim mạch');
        await _awaitSync(t, admin.state.toggleMedicineTaken(adminDose.alarmId));
        await _awaitSync(t, admin.sync.flush());
        await _settleSync(t);

        final code = await _awaitSync(
          t,
          admin.family.createInviteCode(
            ttl: const Duration(minutes: 30),
            maxUses: 1,
            presetLevel: 'senior',
            targetPersonId: baPid,
            targetName: 'Bà Nội',
          ),
        );
        final outcome = await _awaitSync(
          t,
          senior.family.joinAsSeniorWithCode(senior.auth, code),
        );
        expect(outcome.result, JoinResult.joined);
        await _settleSync(t);

        var seniorDose = senior.state.medicineDoses
            .firstWhere((d) => d.title == 'Thuốc tim mạch');
        expect(senior.state.isDoseTakenOn(seniorDose), isTrue);

        // Senior unticks the dose and pushes; Admin pulls and clears stale takenOn.
        await _awaitSync(
          t,
          senior.state.toggleMedicineTaken(seniorDose.alarmId),
        );
        await _awaitSync(t, senior.sync.flush());
        await _settleSync(t);

        final adminAfter = admin.state.medicineDoses
            .firstWhere((d) => d.alarmId == adminDose.alarmId);
        expect(admin.state.medTakes, isEmpty);
        expect(admin.state.isDoseTakenOn(adminAfter), isFalse);
        expect(adminAfter.taken, isFalse);
        expect(admin.state.doseTakenAtLabelOn(adminAfter), isNull);
        expect(admin.state.doseTakenByOn(adminAfter), isEmpty);

        // Admin edits dosage metadata and pushes; Senior stays unticked.
        await _awaitSync(
          t,
          admin.state.saveMedicine(
            groupKey: adminAfter.groupKey,
            title: adminAfter.title,
            times: [adminAfter.timeLabel],
            dosage: '1 viên sau ăn',
            memberName: adminAfter.memberName,
            memberIds: adminAfter.memberIds,
          ),
        );
        await _awaitSync(t, admin.sync.flush());
        await _settleSync(t);

        seniorDose = senior.state.medicineDoses
            .firstWhere((d) => d.alarmId == adminDose.alarmId);
        expect(seniorDose.dosage, '1 viên sau ăn');
        expect(senior.state.isDoseTakenOn(seniorDose), isFalse);
        expect(seniorDose.taken, isFalse);

        await _awaitSync(t, admin.sync.stop());
        await _awaitSync(t, senior.sync.stop());
      },
    );

    test(
      'legacy backup without medTakes backfills medTakes; saveMedicine migrates groupKey and clamps pillsPerDose',
      () async {
        final now = DateTime(2026, 12, 16, 9, 0);
        final state = _cleanState(null, now: now);
        addTearDown(state.dispose);

        await state.saveMedicine(
          title: 'Magie',
          times: ['08:00'],
          dosage: '1v',
          memberName: 'Bà Hoa',
          pillsPerDose: 0,
        );
        final created = state.medicineDoses.firstWhere((d) => d.title == 'Magie');
        expect(created.pillsPerDose, 1.0);
        expect(created.spaceOwner, AppSpace.family);

        await state.saveMedicine(
          title: 'Kẽm',
          times: ['09:00'],
          dosage: '1v',
          memberName: 'Bà Hoa',
          pillsPerDose: -2,
        );
        expect(
          state.medicineDoses.firstWhere((d) => d.title == 'Kẽm').pillsPerDose,
          1.0,
        );

        // Legacy backup without medTakes backfills from takenOn.
        final sSample = FamilyHubState.sample();
        addTearDown(sSample.dispose);
        await sSample.toggleMedicineTaken(101, now: now);
        final backupMap =
            jsonDecode(sSample.exportBackupJson()) as Map<String, dynamic>;
        backupMap.remove('medTakes');

        final restored = FamilyHubState(
          storage: MemoryKeyValueStore(),
          alarmService: MockLocalAlarmService(),
        )..importBackupJson(jsonEncode(backupMap));
        addTearDown(restored.dispose);
        final d101 = restored.medicineDoses.firstWhere((d) => d.alarmId == 101);
        expect(restored.medTakes.where((m) => m.alarmId == 101), hasLength(1));
        expect(restored.isDoseTakenOn(d101, now), isTrue);
        expect(restored.medLogFor(d101.groupKey, now: now), hasLength(1));

        // Saving legacy a101 dose group migrates medTakes groupKey to mg_101.
        final migratedGid = await restored.saveMedicine(
          groupKey: d101.groupKey,
          title: d101.title,
          times: [d101.timeLabel],
          dosage: d101.dosage,
          memberName: d101.memberName,
        );
        expect(migratedGid, 'mg_101');
        expect(restored.medLogFor(migratedGid, now: now), hasLength(1));
      },
    );

    test(
      'calendar-day math in medLogFor, medAdherence, and 60-day prune uses calendar days',
      () async {
        final now = DateTime(2026, 12, 16, 10, 0);
        final state = _cleanState(null, now: now);
        addTearDown(state.dispose);

        final gid = await state.saveMedicine(
          title: 'Vitamin D',
          times: ['08:00'],
          dosage: '1v',
          memberName: 'Bà Hoa',
        );
        final dose = state.medicineDoses.firstWhere((d) => d.groupKey == gid);

        // Mark 6 days ago, 60 days ago, and 61 days ago.
        final d6Ago = DateTime(2026, 12, 10, 8, 0);
        final d60Ago = DateTime(2026, 10, 17, 8, 0);
        final d61Ago = DateTime(2026, 10, 16, 8, 0);
        await state.toggleMedicineTaken(dose.alarmId, now: d61Ago);
        await state.toggleMedicineTaken(dose.alarmId, now: d60Ago);
        await state.toggleMedicineTaken(dose.alarmId, now: d6Ago);
        // Trigger prune with a take on Dec 16.
        await state.toggleMedicineTaken(dose.alarmId, now: now);

        expect(
          state.medTakes.any((m) => m.day == '2026-10-16'),
          isFalse,
        );
        expect(
          state.medTakes.any((m) => m.day == '2026-10-17'),
          isTrue,
        );

        final earlyMorning = DateTime(2026, 12, 16, 0, 5);
        expect(
          state.medLogFor(gid, days: 7, now: earlyMorning).map((m) => m.day),
          contains('2026-12-10'),
        );
        final adh = state.medAdherence(gid, days: 7, now: now);
        expect(adh.due, 7);
        expect(adh.taken, 2);
      },
    );
  });

  group('Wave 4 Group 2: State RBAC guards & future vaccine lock', () {
    test(
      'viewer fm5 is blocked from all health/contact mutations except noteSeniorCall',
      () async {
        final now = DateTime(2026, 12, 16, 9, 0);
        hubNowOverride = () => now;
        final state = FamilyHubState.sample();
        addTearDown(state.dispose);

        final hoa = state
            .spaceSettings(AppSpace.family)
            .members
            .firstWhere((m) => m.id == 'fm5');
        state.updateSpaceMember(
          AppSpace.family,
          hoa.copyWith(accessLevel: SpaceAccessLevel.viewer),
        );
        final d101 = state.medicineDoses.firstWhere((d) => d.alarmId == 101);
        final v0 = state.vaccines.first;
        state.saveMedicalVisit(MedicalVisit(
          id: 'mv_seed',
          personId: 'fm5',
          personName: 'Bà Hoa',
          date: '16/12/2026',
          nextVisit: '20/12/2026',
        ));
        state.addVital(
          personId: 'fm5',
          personName: 'Bà Hoa',
          kind: 'sugar',
          value: 6.1,
        );
        final contact0 = state.seniorContacts.first;

        final doseCountBefore = state.medicineDoses.length;
        final vacCountBefore = state.vaccines.length;
        final visitCountBefore = state.medicalVisits.length;
        final vitalCountBefore = state.vitalsFor('fm5').length;
        final stockBefore = state.medicineStockFor(101)!.pillsLeft;
        final contactCountBefore = state.seniorContacts.length;
        final taskCountBefore = state.tasks.length;
        final dietBefore = state.dietTags['fm5'];
        final callsBefore = contact0.callCount;

        state.setActingMember('fm5');

        await state.saveMedicine(
          title: 'Hack med',
          times: ['08:00'],
          dosage: '1v',
          memberName: 'Bà Hoa',
        );
        await state.removeMedicine(d101.groupKey);
        await state.updateMedicineDose(d101.copyWith(title: 'Changed'));
        await state.removeMedicineDose(101);
        expect(state.medicineDoses.length, doseCountBefore);
        expect(
          state.medicineDoses.firstWhere((d) => d.alarmId == 101).title,
          d101.title,
        );

        state.addVaccine(VaccineShot(
          id: 'vx_hack',
          memberName: 'Bé Bắp',
          name: 'Hack',
          scheduledDate: '16/12/2026',
        ));
        state.updateVaccine(v0.copyWith(name: 'Hacked'));
        state.removeVaccine(v0.id);
        expect(
          state.addVaccineSeries(
            memberName: 'Bé mới',
            memberIds: const ['x1'],
            birth: DateTime(2026, 1, 1),
            now: now,
          ),
          0,
        );
        expect(state.vaccines.length, vacCountBefore);
        expect(state.vaccines.any((v) => v.id == v0.id && v.name == v0.name), isTrue);

        state.saveMedicalVisit(MedicalVisit(
          id: 'mv_hack',
          personId: 'fm5',
          personName: 'Bà Hoa',
          date: '16/12/2026',
          cost: 500000,
        ), toFinance: true);
        state.removeMedicalVisit('mv_seed');
        expect(
          state.addRevisitTask(state.medicalVisits.first),
          isNull,
        );
        expect(state.medicalVisits.length, visitCountBefore);
        expect(state.tasks.length, taskCountBefore);

        state.setMedicineStock(101, 999, 1);
        expect(state.medicineStockFor(101)!.pillsLeft, stockBefore);

        expect(
          state.addVital(
            personId: 'fm5',
            personName: 'Bà Hoa',
            kind: 'bp',
            value: 160,
            value2: 95,
          ),
          isNull,
        );
        state.removeVital(state.vitalsFor('fm5').first.id);
        expect(state.vitalsFor('fm5').length, vitalCountBefore);

        state.setDietTags('fm5', ['Hack tag']);
        expect(state.dietTags['fm5'], dietBefore);

        state.addSeniorContact(const SeniorContact(
          id: 'sc_hack',
          name: 'Stranger',
          relation: 'Khác',
          phone: '0999',
        ));
        state.updateSeniorContact(contact0.copyWith(name: 'Changed'));
        state.removeSeniorContact(contact0.id);
        expect(state.seniorContacts.length, contactCountBefore);
        expect(
          state.seniorContacts.any((c) => c.id == contact0.id && c.name == contact0.name),
          isTrue,
        );

        state.noteSeniorCall(contact0.id);
        expect(
          state.seniorContacts.firstWhere((c) => c.id == contact0.id).callCount,
          callsBefore + 1,
        );
      },
    );

    test(
      'updateVaccine cannot flip a future vaccine to completed; canMarkDose checks actorPersonIdFor',
      () {
        final now = DateTime(2026, 12, 16, 9, 0);
        final state = _cleanState(null, now: now);
        addTearDown(state.dispose);

        state.addVaccine(const VaccineShot(
          id: 'vx_future',
          memberName: 'Bé Bắp',
          name: 'Cúm mùa',
          scheduledDate: '25/12/2026',
          completed: false,
        ));
        final futureShot = state.vaccines.firstWhere((v) => v.id == 'vx_future');
        state.updateVaccine(futureShot.copyWith(completed: true));
        expect(
          state.vaccines.firstWhere((v) => v.id == 'vx_future').completed,
          isFalse,
        );

        // Cloud-bound senior whose actorPersonIdFor matches dose.memberIds with no SpaceMember match.
        final cloudSenior = FamilyHubState(
          storage: MemoryKeyValueStore(),
          alarmService: MockLocalAlarmService(),
        );
        addTearDown(cloudSenior.dispose);
        cloudSenior.bindCloudIdentity(
          uid: 'u_ba',
          personId: 'p_ba_cloud',
          level: SpaceAccessLevel.viewer,
          cloudLevel: 'senior',
          familyId: 'fam_cloud',
          memberName: 'Bà Nội',
        );
        const ownDose = MedicineDose(
          alarmId: 501,
          title: 'Tim mạch',
          timeLabel: '07:00',
          dosage: '1v',
          memberName: 'Bà Nội',
          memberIds: ['p_ba_cloud'],
          spaceOwner: AppSpace.family,
        );
        const otherDose = MedicineDose(
          alarmId: 502,
          title: 'Tiểu đường',
          timeLabel: '08:00',
          dosage: '1v',
          memberName: 'Ông Nội',
          memberIds: ['p_ong_cloud'],
          spaceOwner: AppSpace.family,
        );
        expect(cloudSenior.canMarkDose(ownDose), isTrue);
        expect(cloudSenior.canMarkDose(otherDose), isFalse);
      },
    );
  });

  group('Wave 4 Group 3: Visit finance deduplication & lowMedicines filtering', () {
    test(
      'editing visit cost updates exp_visit_<id> in place and blocks members without canEditFinance',
      () async {
        final now = DateTime(2026, 12, 16, 9, 0);
        final state = _cleanState(null, now: now);
        addTearDown(state.dispose);

        final startExpenses = state.expenses.length;
        const v = MedicalVisit(
          id: 'mv_dedup',
          personId: 'p1',
          personName: 'Bà Hoa',
          date: '16/12/2026',
          diagnosis: 'Khám tim mạch',
          cost: 300000,
        );
        state.saveMedicalVisit(v, toFinance: true);
        expect(state.expenses.length, startExpenses + 1);
        expect(
          state.expenses.firstWhere((e) => e.id == 'exp_visit_mv_dedup').amount,
          300000,
        );

        state.saveMedicalVisit(
          const MedicalVisit(
            id: 'mv_dedup',
            personId: 'p1',
            personName: 'Bà Hoa',
            date: '16/12/2026',
            diagnosis: 'Khám tim mạch',
            cost: 450000,
          ),
          toFinance: true,
        );
        expect(state.expenses.length, startExpenses + 1);
        expect(
          state.expenses.firstWhere((e) => e.id == 'exp_visit_mv_dedup').amount,
          450000,
        );

        // Standard member (canEditHealth=true, canEditFinance=false) saves visit without creating expense.
        final member = state
            .spaceSettings(AppSpace.family)
            .members
            .firstWhere((m) => m.name == 'Bà Hoa');
        state.updateSpaceMember(
          AppSpace.family,
          member.copyWith(accessLevel: SpaceAccessLevel.member),
        );
        state.setActingMember(member.id);
        state.saveMedicalVisit(
          const MedicalVisit(
            id: 'mv_nofin',
            personId: 'p1',
            personName: 'Bà Hoa',
            date: '16/12/2026',
            cost: 200000,
          ),
          toFinance: true,
        );
        expect(
          state.medicalVisits.any((x) => x.id == 'mv_nofin'),
          isTrue,
        );
        expect(
          state.expenses.any((e) => e.id == 'exp_visit_mv_nofin'),
          isFalse,
        );
      },
    );

    test(
      'lowMedicines excludes ended courses and isolates spaces; medPillsNow ignores future MedTakes',
      () async {
        final now = DateTime(2026, 12, 16, 10, 0);
        final state = _cleanState(null, now: now, space: AppSpace.family);
        addTearDown(state.dispose);

        final famActive = await state.saveMedicine(
          title: 'Active Low',
          times: ['08:00'],
          dosage: '1v',
          memberName: 'Bà Hoa',
          spaceOwner: AppSpace.family,
          endDate: '20/12/2026',
        );
        final famEnded = await state.saveMedicine(
          title: 'Ended Low',
          times: ['08:00'],
          dosage: '1v',
          memberName: 'Bà Hoa',
          spaceOwner: AppSpace.family,
          endDate: '15/12/2026',
        );
        final persActive = await state.saveMedicine(
          title: 'Personal Low',
          times: ['08:00'],
          dosage: '1v',
          memberName: 'Nguyễn An',
          spaceOwner: AppSpace.personal,
        );

        final famDose = state.medicineDoses.firstWhere((d) => d.groupKey == famActive);
        final endedDose = state.medicineDoses.firstWhere((d) => d.groupKey == famEnded);
        final persDose = state.medicineDoses.firstWhere((d) => d.groupKey == persActive);

        state.setMedicineStock(famDose.alarmId, 3, 1, at: now);
        state.setMedicineStock(endedDose.alarmId, 2, 1, at: now);
        state.setMedicineStock(persDose.alarmId, 2, 1, at: now);

        // Log a future take beyond [now]: must not decrement medPillsNow(now).
        await state.toggleMedicineTaken(
          famDose.alarmId,
          now: DateTime(2026, 12, 17, 8, 0),
        );
        expect(state.medPillsNow(famActive, now), 3);

        final famLowIds = state
            .lowMedicines(now, AppSpace.family)
            .map((e) => e.dose.groupKey)
            .toList();
        expect(famLowIds, contains(famActive));
        expect(famLowIds, isNot(contains(endedDose.groupKey)));
        expect(famLowIds, isNot(contains(persActive)));

        final persLowIds = state
            .lowMedicines(now, AppSpace.personal)
            .map((e) => e.dose.groupKey)
            .toList();
        expect(persLowIds, contains(persActive));
        expect(persLowIds, isNot(contains(famActive)));
      },
    );
  });

  group('Wave 4 Group 4: Senior agenda, doses, quick reply & love messages', () {
    test(
      'seniorAgendaToday matches by IDs & excludes clan items; seniorDosesToday returns empty for viewer without doses',
      () async {
        final now = DateTime(2026, 12, 16, 9, 0);
        final state = _cleanState(null, now: now, withClan: true);
        addTearDown(state.dispose);

        final hoaMember = state
            .spaceSettings(AppSpace.family)
            .members
            .firstWhere((m) => m.name == 'Bà Hoa');
        state.updateSpaceMember(
          AppSpace.family,
          hoaMember.copyWith(accessLevel: SpaceAccessLevel.viewer),
        );
        final anPerson = state.allPersons.firstWhere((p) => p.fullName == 'Nguyễn An');

        final todaySolar = SolarDate.fromDateTime(now);
        final todayStr = formatDdMmYyyy(now);

        state.addCustomEvent(CustomCalendarEvent(
          id: 'ev_fam_id',
          title: 'Khám mắt Bà Hoa',
          solarDate: todaySolar,
          lunarLabel: '',
          startTime: '08:00',
          attendeeIds: [hoaMember.id],
          attendeeNames: const ['Tên khác'],
          spaceOwner: AppSpace.family,
        ));
        state.addCustomEvent(CustomCalendarEvent(
          id: 'ev_clan_id',
          title: 'Họp họ',
          solarDate: todaySolar,
          lunarLabel: '',
          startTime: '10:00',
          attendeeIds: [hoaMember.effectivePersonId],
          spaceOwner: AppSpace.clan,
        ));
        state.saveMedicalVisit(MedicalVisit(
          id: 'mv_hoa_id',
          personId: hoaMember.effectivePersonId,
          personName: 'Tên gọi ở nhà',
          date: '01/12/2026',
          nextVisit: todayStr,
          place: 'BV Lão khoa',
        ));
        state.addVaccine(VaccineShot(
          id: 'vx_fam_id',
          memberName: 'Tên khác',
          memberIds: [hoaMember.effectivePersonId],
          name: 'Phế cầu',
          scheduledDate: todayStr,
          spaceOwner: AppSpace.family,
        ));
        state.addVaccine(VaccineShot(
          id: 'vx_clan_id',
          memberName: 'Bà Hoa',
          memberIds: [hoaMember.effectivePersonId],
          name: 'Mũi họ',
          scheduledDate: todayStr,
          spaceOwner: AppSpace.clan,
        ));

        // Add doses for OTHER members (family + personal), NONE for Bà Hoa.
        await state.saveMedicine(
          title: 'Thuốc của An',
          times: ['08:00'],
          dosage: '1v',
          memberName: 'Nguyễn An',
          memberIds: [anPerson.id],
          spaceOwner: AppSpace.family,
        );
        await state.saveMedicine(
          title: 'Thuốc riêng',
          times: ['08:00'],
          dosage: '1v',
          memberName: 'Nguyễn An',
          spaceOwner: AppSpace.personal,
        );

        state.setActingMember(hoaMember.id);
        final agendaTitles = state.seniorAgendaToday(now).map((a) => a.title).toList();
        expect(agendaTitles, contains('Khám mắt Bà Hoa'));
        expect(agendaTitles, contains(appL10n.seniorAgendaRecheck));
        expect(agendaTitles, contains(appL10n.seniorAgendaVaccine('Phế cầu')));
        expect(agendaTitles, isNot(contains('Họp họ')));
        expect(agendaTitles, isNot(contains(appL10n.seniorAgendaVaccine('Mũi họ'))));

        expect(state.seniorDosesToday(now), isEmpty);
      },
    );

    test(
      'sendSeniorQuickReply uses acting family member name and bidirectional love deletion respects RBAC',
      () {
        final now = DateTime(2026, 12, 16, 9, 0);
        final state = _cleanState(null, now: now);
        addTearDown(state.dispose);

        final hoaMember = state
            .spaceSettings(AppSpace.family)
            .members
            .firstWhere((m) => m.name == 'Bà Hoa');
        state.updateSpaceMember(
          AppSpace.family,
          hoaMember.copyWith(accessLevel: SpaceAccessLevel.viewer),
        );

        state.sendLoveMessage(
          sender: 'Nguyễn An',
          recipient: 'Bà Hoa',
          message: 'Bà nhớ ăn sáng nhé',
        );
        final adminLove = state.loveMessages.first;
        final adminFamilyMsgId = 'msg_${adminLove.id}';
        expect(
          state.messagesForChannel(MessageChannelType.seniorMailbox).any((m) => m.id == adminFamilyMsgId),
          isTrue,
        );

        // Viewer Bà Hoa cannot delete Admin's love message, but can send her own quick reply with 'Bà Hoa'.
        state.setActingMember(hoaMember.id);
        expect(state.canDeleteLoveMessage(adminLove), isFalse);
        expect(state.deleteLoveMessage(adminLove.id), isFalse);
        expect(state.loveMessages.any((m) => m.id == adminLove.id), isTrue);

        state.sendSeniorQuickReply('Bà cảm ơn con');
        final replyLove = state.loveMessages.first;
        expect(replyLove.sender, 'Bà Hoa');
        expect(
          state
              .computeInboxNotifications(referenceTime: now)
              .any((n) => n.title.contains('Bà Hoa')),
          isTrue,
        );
        expect(state.canDeleteLoveMessage(replyLove), isTrue);

        // Admin deletes via deleteFamilyMessage('msg_<id>') -> syncs to loveMessages too.
        state.setActingMember(null);
        expect(state.deleteFamilyMessage(adminFamilyMsgId), isTrue);
        expect(state.loveMessages.any((m) => m.id == adminLove.id), isFalse);
      },
    );
  });

  group('Wave 4 Group 5: Emergency card & Care Engine', () {
    test(
      'emergencyCardLines filters ended/clan medicines and deduplicates by groupKey; Care Engine matches family pending meds by personId',
      () async {
        final now = DateTime(2026, 12, 16, 9, 0);
        final state = _cleanState(null, now: now, withClan: true);
        addTearDown(state.dispose);

        final selfPid = state.myPersonId;
        final hoa = state
            .spaceSettings(AppSpace.family)
            .members
            .firstWhere((m) => m.name == 'Bà Hoa');
        state.updateAppSettings(state.appSettings.copyWith(cardShowMedicines: true));

        await state.saveMedicine(
          title: 'Huyết áp sáng tối',
          times: ['07:00', '19:00'],
          dosage: '1 viên',
          memberName: 'Nguyễn An',
          memberIds: [selfPid],
          spaceOwner: AppSpace.family,
          endDate: '20/12/2026',
        );
        await state.saveMedicine(
          title: 'Thuốc đã hết',
          times: ['08:00'],
          dosage: '1 viên',
          memberName: 'Nguyễn An',
          memberIds: [selfPid],
          spaceOwner: AppSpace.family,
          endDate: '15/12/2026',
        );
        // Directly test emergencyCardLines doesn't keep clan/ended and deduplicates multi-time dose.
        state.applyRemoteJson({
          'medicineDoses': [
            for (final d in state.medicineDoses) d.toJson(),
            MedicineDose(
              alarmId: 9991,
              title: 'Clan direct',
              timeLabel: '08:00',
              dosage: '1v',
              memberName: 'Nguyễn An',
              memberIds: [selfPid],
              spaceOwner: AppSpace.clan,
            ).toJson(),
          ],
        });

        final lines = emergencyCardLines(state);
        final medVal = lines
            .firstWhere((l) => l.label == appL10n.emergencyCardMedicines)
            .value;
        expect('Huyết áp sáng tối'.allMatches(medVal), hasLength(1));
        expect(medVal, isNot(contains('Thuốc đã hết')));
        expect(medVal, isNot(contains('Clan direct')));

        // Care suggestions: add pending dose with hoa.effectivePersonId and different memberName,
        // plus personal dose whose name happens to contain 'Bà Hoa' -> only family dose counts.
        await state.saveMedicine(
          title: 'Thuốc Bà Hoa',
          times: ['08:00'],
          dosage: '1v',
          memberName: 'Mẹ yêu',
          memberIds: [hoa.effectivePersonId],
          spaceOwner: AppSpace.family,
        );
        await state.saveMedicine(
          title: 'Personal decoy',
          times: ['08:00'],
          dosage: '1v',
          memberName: 'Bà Hoa',
          memberIds: [selfPid],
          spaceOwner: AppSpace.personal,
        );

        final hoaCare = state
            .computeCareSuggestions(now)
            .firstWhere((c) => c.personId == hoa.id);
        expect(hoaCare.reason, contains(appL10n.careReasonPendingMeds(1)));

        // Acting as Bà Hoa excludes herself from suggestions.
        state.setActingMember(hoa.id);
        expect(
          state.computeCareSuggestions(now).any((c) => c.personId == hoa.id),
          isFalse,
        );
      },
    );
  });

  group('Wave 4 Group 6: UI widget regressions', () {
    testWidgets(
      'MedicineGroupRow endDate boundary and live showMedicineGroupDetail updates',
      (t) async {
        final now = DateTime(2026, 12, 16, 20, 0);
        final state = _cleanState(t, now: now);

        await state.saveMedicine(
          title: 'Thuốc hôm nay hết',
          times: ['08:00'],
          dosage: '1v',
          memberName: 'Bà Hoa',
          endDate: '16/12/2026',
        );
        await state.saveMedicine(
          title: 'Thuốc hôm qua hết',
          times: ['08:00'],
          dosage: '1v',
          memberName: 'Bà Hoa',
          endDate: '15/12/2026',
        );

        final todayGroup = state.medicineDoses
            .where((d) => d.title == 'Thuốc hôm nay hết')
            .toList();
        final endedGroup = state.medicineDoses
            .where((d) => d.title == 'Thuốc hôm qua hết')
            .toList();

        await t.pumpWidget(_wrapApp(
          state,
          Scaffold(
            body: Column(
              children: [
                MedicineGroupRow(group: todayGroup),
                MedicineGroupRow(group: endedGroup),
              ],
            ),
          ),
        ));
        await t.pumpAndSettle();

        expect(find.textContaining(appL10n.healthUntil('16/12')), findsOneWidget);
        expect(find.textContaining(appL10n.healthCourseDone), findsOneWidget);

        // Open detail sheet for today's group and toggle state live while open.
        await t.tap(find.text('Thuốc hôm nay hết'));
        await t.pumpAndSettle();
        expect(find.text(appL10n.commonMarkTaken), findsOneWidget);

        await t.runAsync(() => state.toggleMedicineTaken(todayGroup.first.alarmId));
        await t.pumpAndSettle();
        expect(find.text(appL10n.healthMarkNotTaken), findsOneWidget);
      },
    );

    testWidgets(
      'VitalsScreen, MedicalVisitsScreen, and SeniorDashboardScreen hide edit controls for viewers and show for admin',
      (t) async {
        final now = DateTime(2026, 12, 16, 9, 0);
        hubNowOverride = () => now;
        final state = FamilyHubState.sample();
        addTearDown(state.dispose);
        final hoa = state
            .spaceSettings(AppSpace.family)
            .members
            .firstWhere((m) => m.id == 'fm5');
        state.updateSpaceMember(
          AppSpace.family,
          hoa.copyWith(accessLevel: SpaceAccessLevel.viewer),
        );

        // 1. VitalsScreen as viewer vs admin
        state.setActingMember('fm5');
        await t.pumpWidget(_wrapApp(
          state,
          const VitalsScreen(personId: 'fm5', personName: 'Bà Hoa'),
        ));
        await t.pumpAndSettle();
        expect(find.byIcon(Icons.alarm_add_rounded), findsNothing);
        expect(find.byType(FloatingActionButton), findsNothing);

        state.setActingMember(null);
        await t.pumpWidget(_wrapApp(
          state,
          const VitalsScreen(personId: 'fm5', personName: 'Bà Hoa'),
        ));
        await t.pumpAndSettle();
        expect(find.byIcon(Icons.alarm_add_rounded), findsOneWidget);
        expect(find.byType(FloatingActionButton), findsOneWidget);

        // 2. MedicalVisitsScreen as viewer vs admin
        state.setActingMember('fm5');
        await t.pumpWidget(_wrapApp(state, const MedicalVisitsScreen()));
        await t.pumpAndSettle();
        expect(find.byType(FloatingActionButton), findsNothing);

        state.setActingMember(null);
        await t.pumpWidget(_wrapApp(state, const MedicalVisitsScreen()));
        await t.pumpAndSettle();
        expect(find.byType(FloatingActionButton), findsOneWidget);

        // 3. SeniorDashboardScreen contacts edit controls as viewer vs admin
        await t.binding.setSurfaceSize(const Size(800, 2000));
        addTearDown(() => t.binding.setSurfaceSize(null));

        state.setActingMember('fm5');
        await t.pumpWidget(_wrapApp(
          state,
          const SeniorDashboardScreen(),
          theme: AppTheme.seniorTheme,
        ));
        await t.pumpAndSettle();
        expect(find.text(appL10n.seniorClanQuickDial), findsOneWidget);
        expect(find.text(appL10n.seniorAddNumber), findsNothing);
        expect(find.byIcon(Icons.edit_outlined), findsNothing);

        state.setActingMember(null);
        await t.pumpWidget(_wrapApp(
          state,
          const SeniorDashboardScreen(),
          theme: AppTheme.seniorTheme,
        ));
        await t.pumpAndSettle();
        expect(find.text(appL10n.seniorClanQuickDial), findsOneWidget);
        expect(find.text(appL10n.seniorAddNumber), findsOneWidget);
        expect(find.byIcon(Icons.edit_outlined), findsWidgets);
      },
    );

    testWidgets(
      'TodayScreen hides urgent dose Mark Taken for unauthorized viewer and hides Love delete button',
      (t) async {
        final now = DateTime(2026, 12, 16, 9, 30);
        hubNowOverride = () => now;
        final state = FamilyHubState.sample();
        addTearDown(state.dispose);
        final hoa = state
            .spaceSettings(AppSpace.family)
            .members
            .firstWhere((m) => m.id == 'fm5');
        state.updateSpaceMember(
          AppSpace.family,
          hoa.copyWith(accessLevel: SpaceAccessLevel.viewer),
        );
        state.sendLoveMessage(
          sender: 'Nguyễn Hùng',
          recipient: 'Bà Hoa',
          message: 'Chúc bà buổi sáng vui vẻ',
        );

        await t.binding.setSurfaceSize(const Size(800, 2400));
        addTearDown(() => t.binding.setSurfaceSize(null));

        // Mark Bà Hoa's own evening dose doesn't interfere; clear Bố Dũng's 08:00 missed dose is shown in urgent.
        state.setActingMember('fm5');
        await t.pumpWidget(_wrapApp(state, const Scaffold(body: TodayScreen())));
        await t.pumpAndSettle();

        // Admin's missed 08:00 dose appears in Urgent without a HubRowAction("Đã uống") for viewer fm5.
        final urgentDoseRow = find.ancestor(
          of: find.textContaining('Thuốc Uống Sáng'),
          matching: find.byType(HubListRow),
        );
        expect(urgentDoseRow, findsOneWidget);
        expect(
          find.descendant(
            of: urgentDoseRow,
            matching: find.byType(HubRowAction),
          ),
          findsNothing,
        );

        // Open Care & Love messages sheet: delete icon must be hidden for Admin's love message when viewer opens it.
        final careViewAll = find.textContaining('Xem tất cả (');
        await t.scrollUntilVisible(
          careViewAll,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await t.tap(careViewAll.first);
        await t.pumpAndSettle();
        final sheetScroll = find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .last;
        await t.scrollUntilVisible(
          find.text('"Chúc bà buổi sáng vui vẻ"'),
          250,
          scrollable: sheetScroll,
        );
        expect(find.text('"Chúc bà buổi sáng vui vẻ"'), findsOneWidget);
        expect(
          find.byTooltip(appL10n.todayLoveDeleteTooltip),
          findsNothing,
        );

        // Dismiss sheet and verify Admin sees delete tooltip on the same love message.
        Navigator.of(t.element(find.text('"Chúc bà buổi sáng vui vẻ"'))).pop();
        await t.pumpAndSettle();

        state.setActingMember(null);
        await t.pumpWidget(_wrapApp(
          state,
          const Scaffold(body: TodayScreen(key: ValueKey('today_admin'))),
        ));
        await t.pumpAndSettle();

        await t.scrollUntilVisible(
          careViewAll,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await t.tap(careViewAll.first);
        await t.pumpAndSettle();
        await t.scrollUntilVisible(
          find.text('"Chúc bà buổi sáng vui vẻ"'),
          250,
          scrollable: find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .last,
        );
        expect(
          find.byTooltip(appL10n.todayLoveDeleteTooltip),
          findsWidgets,
        );
      },
    );
  });

  group('Wave 4 Group 7: MemberProfileScreen canonical IDs', () {
    testWidgets(
      'MemberProfileScreen strips gen_ prefix and maps SpaceMember IDs to effectivePersonId',
      (t) async {
        final now = DateTime(2026, 12, 16, 9, 0);
        final state = _cleanState(null, now: now, withClan: true);
        addTearDown(state.dispose);

        state.genealogy.addMember(const ClanMember(
          id: 'gm_cu_to',
          name: 'Cụ Tổ Nguyễn',
          relation: 'Ông Tổ',
          branch: 'Chi 1',
          generation: 1,
          province: 'Nam Định',
        ));
        final hoaMember = state
            .spaceSettings(AppSpace.family)
            .members
            .firstWhere((m) => m.name == 'Bà Hoa');
        state.addVaccine(VaccineShot(
          id: 'vx_hoa_prof',
          memberName: 'Mẹ yêu',
          memberIds: [hoaMember.effectivePersonId],
          name: 'Cúm 2026',
          scheduledDate: '20/12/2026',
        ));

        await t.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => t.binding.setSurfaceSize(null));

        await t.pumpWidget(_wrapApp(
          state,
          const MemberProfileScreen(personId: 'gen_gm_cu_to'),
        ));
        await t.pumpAndSettle();
        expect(find.text('Cụ Tổ Nguyễn'), findsWidgets);
        expect(find.textContaining('Chi 1'), findsOneWidget);

        await t.pumpWidget(_wrapApp(
          state,
          MemberProfileScreen(
            key: const ValueKey('prof_hoa'),
            personId: hoaMember.id,
          ),
        ));
        await t.pumpAndSettle();
        expect(find.text('Bà Hoa'), findsWidgets);
        expect(find.text('Cúm 2026'), findsOneWidget);
      },
    );
  });
}
