// L-002: đăng xuất không xoá cài đặt riêng của máy (vị trí, giao diện, cỡ chữ,
// mùa lễ), nên máy không hỏi lại quyền vị trí sau khi đăng nhập lại.
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('đăng xuất giữ cài đặt máy, xoá cài đặt tài khoản', () async {
    final store = MemoryKeyValueStore();
    final state =
        FamilyHubState(storage: store, alarmService: MockLocalAlarmService());
    state.completeOnboardingCreateNew(
        fullName: 'Người Dùng', familyName: 'Nhà Riêng');
    state.updateAppSettings(state.appSettings.copyWith(
      locationConsent: 'on',
      themePreference: AppThemePreference.dark,
      textScale: 1.12,
      autoSeasonalTheme: false,
      seasonalThemeOverride: 'tet',
      notifyMessages: false,
    ));

    await state.clearAllAccountData();

    expect(state.appSettings.locationConsent, 'on');
    expect(state.shouldAskLocation, isFalse);
    expect(state.appSettings.themePreference, AppThemePreference.dark);
    expect(state.appSettings.textScale, 1.12);
    expect(state.appSettings.autoSeasonalTheme, isFalse);
    expect(state.appSettings.seasonalThemeOverride, 'tet');
    // Cài đặt của tài khoản vẫn về mặc định.
    expect(state.appSettings.notifyMessages, isTrue);
    expect(await store.readJson(FamilyHubState.storageKey), isNull);
    state.dispose();

    // Mở lại app sau khi đăng xuất: vẫn nhớ lựa chọn của máy.
    final reopened =
        FamilyHubState(storage: store, alarmService: MockLocalAlarmService());
    await reopened.loadFromStorage(enableFirstRunOnboarding: true);
    expect(reopened.needsOnboarding, isTrue);
    expect(reopened.appSettings.locationConsent, 'on');
    expect(reopened.appSettings.themePreference, AppThemePreference.dark);
    expect(reopened.appSettings.textScale, 1.12);
    reopened.dispose();
  });

  test('lưu tệp hỏng thì bỏ qua giá trị lạ', () {
    final state = FamilyHubState(storage: MemoryKeyValueStore());
    state.applyDevicePrefsJson(
        {'locationConsent': 'maybe', 'themePreference': 'xyz'});
    expect(state.appSettings.locationConsent, 'ask');
    expect(state.appSettings.themePreference, AppThemePreference.light);
    state.dispose();
  });

  test('đăng xuất giữ "đã qua màn xin quyền" (L-006)', () async {
    final store = MemoryKeyValueStore();
    final state =
        FamilyHubState(storage: store, alarmService: MockLocalAlarmService());
    state.completeOnboardingCreateNew(
        fullName: 'Người Dùng', familyName: 'Nhà Riêng');
    expect(state.permissionPrimerSeen, isFalse);
    await state.markPermissionPrimerSeen();
    await state.clearAllAccountData();
    expect(state.permissionPrimerSeen, isTrue);
    state.dispose();
    final reopened =
        FamilyHubState(storage: store, alarmService: MockLocalAlarmService());
    await reopened.loadFromStorage(enableFirstRunOnboarding: true);
    expect(reopened.permissionPrimerSeen, isTrue);
    reopened.dispose();
  });

  test('giá trị lạ của permissionPrimerSeen coi là chưa qua', () {
    final state = FamilyHubState(storage: MemoryKeyValueStore());
    state.applyDevicePrefsJson({'permissionPrimerSeen': 'yes'});
    expect(state.permissionPrimerSeen, isFalse);
    state.dispose();
  });
}
