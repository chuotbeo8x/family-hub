// Location & weather behaviour (DEC-028): ask once, weather follows where the
// phone is, profile province is never overwritten, no other-member fallback.
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/app_state.dart';

WeatherSnapshot snap(double t) =>
    WeatherSnapshot(tempC: t, weatherCode: 1, fetchedAt: DateTime.now());

void main() {
  setUp(LocationWeatherService.clearTestOverrides);
  tearDown(LocationWeatherService.clearTestOverrides);

  test('new users have not been asked; nothing is read before they agree',
      () async {
    final state = FamilyHubState();
    expect(state.shouldAskLocation, isTrue);
    LocationWeatherService.seedLocationForTest(16.0544, 108.2022); // Đà Nẵng
    LocationWeatherService.seedWeatherForTest(16.0544, 108.2022, snap(30));
    await state.refreshLocationAndWeather();
    // Still the profile province, not the GPS one.
    expect(state.currentWeatherPlace, state.currentUserProvince);
  });

  test('once allowed, weather and place follow the phone', () async {
    final state = FamilyHubState();
    final home = state.currentUserProvince;
    LocationWeatherService.seedLocationForTest(16.0544, 108.2022); // Đà Nẵng
    LocationWeatherService.seedWeatherForTest(16.0544, 108.2022, snap(30));
    await state.setLocationConsent(true);
    expect(state.locationEnabled, isTrue);
    expect(state.currentWeatherPlace, 'Đà Nẵng');
    expect(state.currentUserWeather?.tempC, 30);
    // Travel never overwrites the profile (home) province.
    expect(state.currentUserProvince, home);

    // Moving to another province updates place and weather.
    LocationWeatherService.seedLocationForTest(10.8231, 106.6297);
    LocationWeatherService.seedWeatherForTest(10.8231, 106.6297, snap(33));
    await state.refreshLocationAndWeather();
    expect(state.currentWeatherPlace, 'TP. Hồ Chí Minh');
    expect(state.currentUserWeather?.tempC, 33);
  });

  test('turning location off goes back to the profile province', () async {
    final state = FamilyHubState();
    LocationWeatherService.seedLocationForTest(16.0544, 108.2022);
    LocationWeatherService.seedWeatherForTest(16.0544, 108.2022, snap(30));
    await state.setLocationConsent(true);
    await state.setLocationConsent(false);
    expect(state.shouldAskLocation, isFalse);
    expect(state.currentWeatherPlace, state.currentUserProvince);
  });

  test('never shows another member\'s province weather by accident', () {
    final state = FamilyHubState();
    state.setProvinceWeatherForTest('Cà Mau', snap(35));
    // The user's own province has no weather yet -> nothing, not Cà Mau.
    expect(state.currentUserWeather, isNull);
  });

  test('stale check skips a refresh made moments ago', () async {
    final state = FamilyHubState();
    LocationWeatherService.seedLocationForTest(16.0544, 108.2022);
    LocationWeatherService.seedWeatherForTest(16.0544, 108.2022, snap(30));
    await state.setLocationConsent(true);
    // Move, but the last refresh is fresh: nothing changes yet.
    LocationWeatherService.seedLocationForTest(10.8231, 106.6297);
    await state.refreshLocationIfStale();
    expect(state.currentWeatherPlace, 'Đà Nẵng');
    // Forced refresh (pull to refresh) picks it up.
    await state.refreshLocationAndWeather();
    expect(state.currentWeatherPlace, 'TP. Hồ Chí Minh');
  });

  test('the choice is saved with the app settings', () {
    final s = const AppSettings().copyWith(locationConsent: 'off');
    expect(AppSettings.fromJson(s.toJson()).locationConsent, 'off');
    expect(AppSettings.fromJson(const {}).locationConsent, 'ask');
  });

  test('nearest province maps GPS to a place name', () {
    expect(FamilyHubState.nearestProvince(21.03, 105.85).name, 'Hà Nội');
  });
}
