import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/widgets/qr_scan_screen.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:family_hub/main.dart';

class _RecordingAlarmService extends MockLocalAlarmService {
  final List<int> scheduledIds = [];

  @override
  Future<void> scheduleMedicineReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool weekly = false,
    String? payload,
  }) {
    scheduledIds.add(id);
    return super.scheduleMedicineReminder(
      id: id,
      title: title,
      body: body,
      time: time,
      weekly: weekly,
      payload: payload,
    );
  }

  @override
  Future<void> scheduleOneShotReminder({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    bool isEmergency = false,
    String? payload,
  }) {
    scheduledIds.add(id);
    return super.scheduleOneShotReminder(
      id: id,
      title: title,
      body: body,
      time: time,
      isEmergency: isEmergency,
      payload: payload,
    );
  }
}

void main() {
  test('a new account starts empty, with only what the user typed', () {
    final s = FamilyHubState();
    s.completeOnboardingCreateNew(fullName: 'Lê Văn Nam', familyName: 'Nhà Nam');
    // No sample records anywhere.
    expect(s.expenses, isEmpty);
    expect(s.tasks, isEmpty);
    expect(s.shoppingList, isEmpty);
    expect(s.vaultDocs, isEmpty);
    expect(s.heritageArticles, isEmpty);
    expect(s.medicalVisits, isEmpty);
    expect(s.dishes, isEmpty);
    expect(s.appliances, isEmpty);
    expect(s.classSchedules, isEmpty);
    expect(s.fundCampaigns, isEmpty);
    expect(s.dietTags, isEmpty);
    expect(s.vitalPeople, isEmpty);
    expect(s.fundAccount.isSet, isFalse);
    expect(s.tonightDinner, '');
    // Profile holds only the name; nothing borrowed from the sample person.
    final p = s.userProfile;
    expect(p.fullName, 'Lê Văn Nam');
    expect(p.email, '');
    expect(p.bloodType, '');
    expect(p.medicalNotes, '');
    expect(p.birthDate, '');
    expect(p.emergencyContactName, '');
    expect(p.breakGlassDelegateName, '');
    expect(p.sosContacts, isEmpty);
    expect(p.homeAddress, '');
  });

  test('invite QR carries the code and reads back', () {
    final s = FamilyHubState();
    final inv = s.createSpaceInvite(space: AppSpace.family)!;
    final payload = inviteQrPayload(inv.code);
    expect(inviteCodeFromQr(payload), inv.code.toUpperCase());
    expect(s.findInviteByCode(inviteCodeFromQr(payload)!), isNotNull);
    expect(inviteCodeFromQr('fh-ab12cd'), 'FH-AB12CD');
    expect(inviteCodeFromQr('https://example.com'), isNull);
  });

  test('FamilyHubState() mới khởi tạo trống hoàn toàn và không đặt nhắc nào',
      () async {
    final alarms = _RecordingAlarmService();
    final s = FamilyHubState(alarmService: alarms);
    await Future<void>.delayed(Duration.zero);

    expect(s.expenses, isEmpty);
    expect(s.tasks, isEmpty);
    expect(s.medicineDoses, isEmpty);
    expect(s.vaultDocs, isEmpty);
    expect(s.genealogy.members, isEmpty);
    expect(s.genealogy.history, isEmpty);
    expect(s.allPersons, isEmpty);
    expect(s.spaceSettings(AppSpace.family).members, isEmpty);
    expect(s.spaceSettings(AppSpace.clan).members, isEmpty);

    expect(s.needsOnboarding, isTrue);
    expect(s.isExploreMode, isFalse);
    expect(s.hasClan, isFalse);
    expect(s.appSettings.vaultPin, '');
    expect(s.appSettings.vaultPinInitialized, isFalse);
    expect(s.needsInitialPinSetup, isTrue);

    expect(alarms.scheduledIds, isEmpty);
    expect(await alarms.getActiveAlarms(), isEmpty);
  });

  test('sau completeOnboardingCreateNew không còn sót 6 giá trị mẫu', () {
    void expectClean(FamilyHubState s) {
      s.completeOnboardingCreateNew(
        fullName: 'Lê Văn Nam',
        familyName: 'Nhà Nam',
      );
      expect(s.authAccount.email, '');
      expect(s.userProfile.email, '');
      expect(s.emergencyGrant.grantedToName, '');
      expect(s.emergencyGrant.active, isFalse);
      final clan = s.spaceSettings(AppSpace.clan);
      expect(clan.clanHometown, '');
      expect(clan.clanHeadName, '');
      expect(clan.clanBranch, '');
      expect(clan.genealogyBookPreface, '');
      for (final sp in AppSpace.values) {
        expect(s.spaceSettings(sp).monthlyBudget, 0, reason: sp.name);
      }
      expect(s.genealogy.history, isEmpty);
      expect(s.appSettings.vaultPin, '');
      expect(s.needsInitialPinSetup, isTrue);
    }

    expectClean(FamilyHubState());

    final sampled = FamilyHubState.sample();
    final m4 = sampled.genealogy.findMember('m4')!;
    sampled.genealogy.updateMember(m4.copyWith(biography: 'Sửa thử'));
    expect(sampled.genealogy.history, isNotEmpty);
    expectClean(sampled);
  });

  test('FamilyHubState.sample(isExploreMode: true) không đặt nhắc giờ nào',
      () async {
    final alarms = _RecordingAlarmService();
    final s = FamilyHubState.sample(
      alarmService: alarms,
      isExploreMode: true,
    );
    await Future<void>.delayed(Duration.zero);

    expect(s.isExploreMode, isTrue);
    expect(alarms.scheduledIds, isEmpty);
    expect(await alarms.getActiveAlarms(), isEmpty);
  });

  test(
      'AppSettings.fromJson và AuthAccount.fromJson suy luận đúng dữ liệu bản cũ',
      () {
    final withPin = AppSettings.fromJson(const {'vaultPin': '5678'});
    expect(withPin.vaultPin, '5678');
    expect(withPin.vaultPinInitialized, isTrue);

    final withEmptyPin = AppSettings.fromJson(const {'vaultPin': ''});
    expect(withEmptyPin.vaultPin, '');
    expect(withEmptyPin.vaultPinInitialized, isFalse);

    final emptySettings = AppSettings.fromJson(const {});
    expect(emptySettings.vaultPin, '');
    expect(emptySettings.vaultPinInitialized, isFalse);

    final legacyAuth = AuthAccount.fromJson(const {});
    expect(legacyAuth.onboardingCompleted, isTrue);
  });

  test('GenealogyState.loadFromJson({members: []}) xoá sạch members và history',
      () {
    final g = GenealogyState.sample();
    final m4 = g.findMember('m4')!;
    g.updateMember(m4.copyWith(biography: 'Sửa thử'));
    expect(g.members, isNotEmpty);
    expect(g.history, isNotEmpty);

    g.loadFromJson(const {'members': []});
    expect(g.members, isEmpty);
    expect(g.history, isEmpty);
  });

  testWidgets(
      'Cài đặt trên FamilyHubState(): không hiện 1234, đặt PIN mới không cần PIN cũ, ngân sách 0 hiện Chưa đặt không xuống dòng',
      (WidgetTester tester) async {
    final state = FamilyHubState();
    state.completeOnboardingCreateNew(
      fullName: 'Lê Văn Nam',
      familyName: 'Nhà Nam',
    );
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(FamilyHubApp(initialState: state));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Cài đặt'));
    await tester.pumpAndSettle();

    // Tab Ứng dụng: không còn 1234, đặt PIN mới không hỏi PIN hiện tại.
    await tester.scrollUntilVisible(
      find.text('Đặt mã PIN'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('1234'), findsNothing);
    expect(find.text('Chưa đặt mã PIN riêng cho Két giấy tờ'), findsOneWidget);

    await tester.tap(find.text('Đặt mã PIN'));
    await tester.pumpAndSettle();

    expect(find.text('Mã PIN hiện tại'), findsNothing);
    expect(find.text('Quên PIN? Dùng vân tay hoặc khuôn mặt'), findsNothing);
    expect(find.byType(TextField), findsNWidgets(2));

    await tester.enterText(find.byType(TextField).at(0), '4321');
    await tester.enterText(find.byType(TextField).at(1), '4321');
    await tester.tap(find.text('Lưu PIN'));
    await tester.pumpAndSettle();

    expect(state.verifyAppPin('4321'), isTrue);
    expect(state.needsInitialPinSetup, isFalse);
    expect(find.text('Đổi mã PIN'), findsOneWidget);

    // Khi đã có PIN: mở lại form đổi PIN vẫn yêu cầu Mã PIN hiện tại.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Đổi mã PIN'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đổi mã PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Mã PIN hiện tại'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(3));
    await tester.enterText(find.byType(TextField).at(0), '0000');
    await tester.enterText(find.byType(TextField).at(1), '5678');
    await tester.enterText(find.byType(TextField).at(2), '5678');
    await tester.tap(find.text('Lưu PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Mã PIN hiện tại không đúng.'), findsOneWidget);
    expect(state.verifyAppPin('4321'), isTrue);

    await tester.enterText(find.byType(TextField).at(0), '4321');
    await tester.tap(find.text('Lưu PIN'));
    await tester.pumpAndSettle();
    expect(state.verifyAppPin('5678'), isTrue);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Tab Không gian: ngân sách 0 hiện 'Chưa đặt' 1 dòng, nút dùng hubButtonLabel.
    state.updateAppSettings(state.appSettings.copyWith(textScale: 1.12));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Không gian'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Chưa đặt'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    final budgetText = tester.widget<Text>(find.text('Chưa đặt'));
    expect(budgetText.maxLines, 1);
    expect(budgetText.softWrap, isFalse);
    expect(budgetText.overflow, TextOverflow.ellipsis);

    await tester.scrollUntilVisible(
      find.text('Sửa ngân sách và lịch nhắc'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(
      find.ancestor(
        of: find.text('Sửa ngân sách và lịch nhắc'),
        matching: find.byType(FittedBox),
      ),
      findsOneWidget,
    );
  });
}
