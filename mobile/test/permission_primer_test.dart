// Luồng xin quyền trực tiếp bằng hộp thoại hệ điều hành (không dựng popup app):
// 1. Lần đầu vào chỉ xin quyền Thông báo đúng 1 lần, không hỏi quyền khác.
// 2. Hero Today không hiện thời tiết giả khi chưa có quyền vị trí; bấm vào mới xin vị trí.
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/services/sos_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/onboarding/presentation/onboarding_screen.dart';
import 'package:family_hub/features/today/presentation/today_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _CountingAlarmService extends MockLocalAlarmService {
  int requestCalls = 0;

  @override
  Future<bool> requestNotificationPermission() async {
    requestCalls++;
    return super.requestNotificationPermission();
  }
}

void main() {
  setUp(() {
    LocationWeatherService.clearTestOverrides();
    SosService.debugTrackOpenSettings = false;
    SosService.debugOpenSettingsCount = 0;
  });

  tearDown(() {
    LocationWeatherService.clearTestOverrides();
    SosService.debugTrackOpenSettings = false;
    SosService.debugOpenSettingsCount = 0;
  });

  testWidgets(
      'luồng bắt đầu không hiện màn xin quyền tự dựng, chỉ xin Thông báo 1 lần',
      (t) async {
    var locationRequests = 0;
    LocationWeatherService.debugRequestPermissionOverride = () async {
      locationRequests++;
      return LocationPermissionOutcome.granted;
    };

    final alarm = _CountingAlarmService();
    final state = FamilyHubState(
      storage: MemoryKeyValueStore(),
      alarmService: alarm,
    );
    addTearDown(state.dispose);

    await t.pumpWidget(
      FamilyHubScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const OnboardingScreen(),
        ),
      ),
    );
    await t.pumpAndSettle();

    await t.tap(find.text('Bắt đầu'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Nguyễn Văn An');
    await t.tap(find.text('Tiếp tục'));
    await t.pumpAndSettle();

    // Không hiện màn xin quyền tự dựng.
    expect(find.text('Để Gia Ký nhắc đúng lúc'), findsNothing);
    expect(state.needsOnboarding, isFalse);
    // Chỉ xin quyền thông báo 1 lần, tuyệt đối không xin vị trí.
    expect(alarm.requestCalls, 1);
    expect(locationRequests, 0);
  });

  testWidgets(
      'Hero Today không tự bật sheet vị trí và không hiện thời tiết giả; bấm vào mới xin quyền vị trí',
      (t) async {
    var locationRequests = 0;
    LocationWeatherService.debugRequestPermissionOverride = () async {
      locationRequests++;
      LocationWeatherService.seedLocationForTest(16.0544, 108.2022); // Đà Nẵng
      LocationWeatherService.seedWeatherForTest(
        16.0544,
        108.2022,
        WeatherSnapshot(tempC: 29, weatherCode: 1, fetchedAt: DateTime.now()),
      );
      return LocationPermissionOutcome.granted;
    };

    final state = FamilyHubState.sample();
    state.setProvinceWeatherForTest(
      state.currentUserProvince,
      WeatherSnapshot(tempC: 35, weatherCode: 1, fetchedAt: DateTime.now()),
    );
    addTearDown(state.dispose);

    await t.pumpWidget(
      FamilyHubScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(body: TodayScreen()),
        ),
      ),
    );
    await t.pumpAndSettle();

    // Không tự hiện sheet xin vị trí tự dựng.
    expect(find.text('Thời tiết nơi bạn đang ở'), findsNothing);
    // Không hiện thời tiết giả từ tỉnh trong hồ sơ (35°C).
    expect(find.textContaining('35°C'), findsNothing);
    // Hiện lời nhắc bấm để cập nhật thời tiết.
    expect(find.text('Bấm để cập nhật thời tiết'), findsOneWidget);
    expect(locationRequests, 0);

    // Bấm vào pill -> xin quyền vị trí trực tiếp và hiện thời tiết thật.
    await t.tap(find.byKey(const ValueKey('today_hero_weather_pill')));
    await t.pumpAndSettle();

    expect(locationRequests, 1);
    expect(state.locationEnabled, isTrue);
    expect(find.text('29°C • Đà Nẵng'), findsOneWidget);
  });

  testWidgets(
      'bấm cập nhật thời tiết khi quyền bị chặn vĩnh viễn: không bật giả, hiện nút Mở cài đặt',
      (t) async {
    SosService.debugTrackOpenSettings = true;
    LocationWeatherService.debugRequestPermissionOverride =
        () async => LocationPermissionOutcome.deniedForever;

    final state = FamilyHubState.sample();
    addTearDown(state.dispose);

    await t.pumpWidget(
      FamilyHubScope(
        state: state,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(body: TodayScreen()),
        ),
      ),
    );
    await t.pumpAndSettle();

    await t.tap(find.byKey(const ValueKey('today_hero_weather_pill')));
    await t.pumpAndSettle();

    expect(state.locationEnabled, isFalse);
    expect(find.text('Mở cài đặt'), findsOneWidget);
    await t.tap(find.text('Mở cài đặt'));
    await t.pumpAndSettle();
    expect(SosService.debugOpenSettingsCount, 1);
  });
}
