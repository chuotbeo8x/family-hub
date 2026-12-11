// SOS (DEC-029): who is called and texted, what the text says, and the
// full-screen countdown (auto-call, cancel, test mode, log).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/services/sos_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/senior/presentation/sos_screen.dart';

FamilyHubState stateWith(List<SosContact> contacts, {String first = 'family'}) {
  final s = FamilyHubState.sample();
  s.updateUserProfile(s.userProfile.copyWith(
    sosContacts: contacts,
    sosCallFirst: first,
    nickname: 'Bà Hoa',
    homeAddress: 'Số 12 ngõ 5 Đông Sơn',
  ));
  return s;
}

const mai = SosContact(name: 'Trần Thị Mai (Vợ)', phone: '0988222333');
const hung = SosContact(name: 'Nguyễn Hùng', phone: '0987654321');
const an = SosContact(name: 'An', phone: '0911000111');
const tuan = SosContact(name: 'Tuấn', phone: '0922000222');

Future<void> pumpSos(WidgetTester t, FamilyHubState s, {bool test = false}) async {
  await t.pumpWidget(FamilyHubScope(
    state: s,
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => SosScreen.open(ctx, isTest: test),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  ));
  await t.tap(find.text('open'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  final calls = <String>[];
  setUp(() {
    calls.clear();
    SosService.debugCallOverride = (n) async {
      calls.add(n);
      return SosCallResult.dialer;
    };
    SosService.debugBatteryOverride = 18;
  });
  tearDown(() {
    SosService.debugCallOverride = null;
    SosService.debugBatteryOverride = null;
  });

  group('who', () {
    test('numbers are cleaned, duplicates dropped, short ones flagged', () {
      final s = stateWith([
        const SosContact(name: 'Mai', phone: '0988 222.333'),
        const SosContact(name: 'Mai 2', phone: '0988-222-333'),
        hung,
      ]);
      expect(s.sosContacts.map((c) => c.phone), ['0988222333', hung.phone]);
      expect(FamilyHubState.sosPhoneProblem('0988 22'), isNotNull);
      expect(FamilyHubState.sosPhoneProblem('115'), isNull);
      expect(FamilyHubState.sosPhoneProblem('+84 988 222 333'), isNull);
    });

    test('an old location is marked in the text', () {
      final s = stateWith([mai]);
      final m = s.buildSosMessage(at: DateTime(2026, 12, 4, 9), lat: 21.0, lng: 105.8, accuracyM: 12, locationIsOld: true);
      expect(m, contains('có thể đã đổi'));
      expect(m, isNot(contains('sai số')));
    });

    test('configured people, in order, at most 3', () {
      final s = stateWith([hung, mai, an, tuan]);
      expect(s.sosContacts.map((c) => c.phone),
          [hung.phone, mai.phone, an.phone]);
      expect(s.sosFirstCall.phone, hung.phone);
    });

    test('family first by default; 115 when chosen or nobody set up', () {
      expect(stateWith([mai]).sosFirstCall.phone, mai.phone);
      expect(stateWith([mai], first: '115').sosFirstCall.phone, '115');
      final none = stateWith([]);
      none.updateUserProfile(none.userProfile
          .copyWith(emergencyContactPhone: '', emergencyContactName: ''));
      // Falls back to a quick-call contact if there is one, else 115.
      expect(none.sosFirstCall.phone, isNotEmpty);
    });
  });

  group('message', () {
    test('who, when, where with accuracy, home, battery', () {
      final s = stateWith([mai]);
      final msg = s.buildSosMessage(
        at: DateTime(2026, 11, 28, 8, 5),
        lat: 21.0285,
        lng: 105.8542,
        accuracyM: 18.4,
        batteryPercent: 18,
      );
      expect(msg, startsWith('BÀ HOA CẦN GIÚP NGAY (08:05).'));
      expect(msg, contains('maps.google.com/?q=21.028500,105.854200'));
      expect(msg, contains('sai số ~18m'));
      expect(msg, contains('Nhà: Số 12 ngõ 5 Đông Sơn.'));
      expect(msg, contains('Pin 18%.'));
      expect(msg, endsWith('Gọi lại ngay.'));
    });

    test('says so when there is no location; marks tests', () {
      final s = stateWith([mai]);
      final msg = s.buildSosMessage(at: DateTime(2026), isTest: true);
      expect(msg, startsWith('[THỬ - KHÔNG PHẢI THẬT]'));
      expect(msg, contains('Chưa lấy được vị trí.'));
    });
  });

  group('screen', () {
    testWidgets(
        'opens directly without countdown or auto-call; tapping contact opens dialer and logs on close',
        (t) async {
      final s = stateWith([mai, hung]);
      await pumpSos(t, s);
      // Không đếm ngược, không tự gọi ai.
      await t.pump(const Duration(seconds: 6));
      expect(calls, isEmpty);
      expect(find.text('Gọi Trần Thị Mai'), findsOneWidget);
      expect(find.text('Gọi Nguyễn Hùng'), findsOneWidget);
      expect(find.text('Gọi cấp cứu 115'), findsOneWidget);
      expect(find.text('Nhắn vị trí cho người thân'), findsOneWidget);
      expect(find.text('Số 12 ngõ 5 Đông Sơn'), findsOneWidget);
      expect(find.text('THẺ KHẨN CẤP'), findsOneWidget);

      await t.tap(find.text('Gọi Trần Thị Mai'));
      await t.pump();
      expect(calls, [mai.phone]);

      await t.ensureVisible(find.text('Xong', skipOffstage: false));
      await t.pumpAndSettle();
      await t.tap(find.text('Xong'));
      await t.pumpAndSettle();
      expect(s.sosLog.first.summary, contains('Trần Thị Mai'));
      expect(s.sosLog.first.isTest, isFalse);
    });

    testWidgets('a failed dialer launch shows a clear message', (t) async {
      SosService.debugCallOverride = (n) async {
        calls.add(n);
        return SosCallResult.failed;
      };
      final s = stateWith([mai, hung]);
      await pumpSos(t, s);
      await t.tap(find.text('Gọi cấp cứu 115'));
      await t.pump();
      expect(calls, ['115']);
      expect(find.textContaining('Không mở được bàn phím gọi 115'),
          findsOneWidget);
    });

    testWidgets('closing without taking action does not spam SOS log',
        (t) async {
      final s = stateWith([mai]);
      await pumpSos(t, s);
      await t.ensureVisible(find.text('Xong', skipOffstage: false));
      await t.pumpAndSettle();
      await t.tap(find.text('Xong'));
      await t.pumpAndSettle();
      expect(calls, isEmpty);
      expect(s.sosLog, isEmpty);
    });

    testWidgets('test mode calls nobody and marks log as test', (t) async {
      final s = stateWith([mai]);
      await pumpSos(t, s, test: true);
      expect(find.text('ĐANG THỬ · KHÔNG GỬI HAY GỌI AI'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('sos-send-alert')));
      await t.pump();
      expect(calls, isEmpty);
      expect(
        find.text('Đây là thử. Lúc thật sẽ gửi thông báo khẩn cho cả nhà.'),
        findsOneWidget,
      );
      // Thẻ "ai đã nhận" ở chế độ thử cũng nói rõ không ai nhận được.
      expect(find.text('Đây là thử, không ai nhận được.'), findsOneWidget);
      await t.ensureVisible(find.text('Xong', skipOffstage: false));
      await t.pumpAndSettle();
      await t.tap(find.text('Xong'));
      await t.pumpAndSettle();
      expect(s.sosLog.first.isTest, isTrue);
    });

    testWidgets('a real SOS action shows up in the inbox', (t) async {
      final s = stateWith([mai]);
      await pumpSos(t, s);
      await t.tap(find.text('Gọi Trần Thị Mai'));
      await t.pump();
      await t.ensureVisible(find.text('Xong', skipOffstage: false));
      await t.pumpAndSettle();
      await t.tap(find.text('Xong'));
      await t.pumpAndSettle();
      final n = s.computeInboxNotifications()
          .where((x) => x.title.startsWith('Đã bấm SOS'));
      expect(n, isNotEmpty);
    });
  });
}
