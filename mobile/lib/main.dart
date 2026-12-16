import 'dart:async';
import 'dart:ui' show PointerDeviceKind;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app/space_switching_bar.dart';
import 'core/auth/auth_service.dart';
import 'core/auth/firebase_auth_service.dart';
import 'core/cloud/app_update_policy.dart';
import 'core/cloud/cloud_clan_service.dart';
import 'core/cloud/cloud_family_service.dart';
import 'core/cloud/cloud_scope.dart';
import 'core/cloud/cloud_vault_sync_service.dart';
import 'core/cloud/firebase_bootstrap.dart';
import 'core/cloud/firebase_guard.dart';
import 'core/cloud/web_login_client.dart';
import 'core/cloud/web_session_service.dart';
import 'features/onboarding/presentation/web_qr_login.dart' show isWebBuild;
import 'core/cloud/invite_redeem_client.dart';
import 'core/cloud/sos_alert_service.dart';
import 'core/cloud/space_membership_client.dart';
import 'core/cloud/usage_limits.dart';
import 'core/l10n/app_locale.dart';
import 'core/media/cloud_media_service.dart';
import 'core/media/firebase_storage_backend.dart';
import 'core/media/media_local_cache.dart';
import 'core/media/media_refs.dart';
import 'core/media/media_upload_queue.dart';
import 'core/media/memory_storage_backend.dart';
import 'core/media/storage_backend.dart';
import 'core/notifications/local_alarm_service_factory.dart';
import 'core/notifications/notification_deep_link.dart';
import 'core/notifications/push_token_service.dart';
import 'core/platform/platform_capabilities.dart';
import 'core/platform/platform_runtime.dart';
import 'core/security/vault_crypto_v2.dart';
import 'core/services/platform_file_share.dart';
import 'core/state/app_state.dart';
import 'core/storage/local_database.dart';
import 'core/storage/local_database_factory.dart';
import 'core/sync/firestore_remote_store.dart';
import 'core/sync/remote_store.dart';
import 'core/sync/sync_engine.dart';
import 'core/sync/sync_space.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/hub_clock.dart';
import 'core/widgets/app_update_gate.dart';
import 'core/widgets/hub_components.dart';
import 'core/widgets/intro_splash.dart';
import 'core/widgets/sync_conflict_prompter.dart';
import 'features/calendar/presentation/calendar_screen.dart';
import 'features/hub/presentation/clan_start.dart';
import 'features/hub/presentation/space_hub_screen.dart';
import 'features/inbox/presentation/inbox_hub_screen.dart';
import 'features/notebook/presentation/notebook_hub_screen.dart';
import 'features/onboarding/presentation/account_identity_sheets.dart';
import 'features/onboarding/presentation/onboarding_screen.dart';
import 'features/onboarding/presentation/sign_in_screen.dart'
    show cloudErrorMessage;
import 'features/senior/presentation/senior_dashboard_screen.dart';
import 'features/settings/presentation/account_sync_section.dart';
import 'features/settings/presentation/settings_screen.dart';
import 'features/senior/presentation/emergency_card.dart';
import 'features/today/presentation/today_screen.dart';

part 'app/cloud_bootstrap.dart';
part 'app/app_root.dart';
part 'app/app_shell.dart';
part 'app/app_navigation.dart';
part 'app/session_expired_banner.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(PlatformFileShare.cleanupStaleTempFiles());
  // Show the bundled font's licence in Settings → licences.
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle
        .loadString('assets/fonts/google_sans_flex/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Google Sans Flex'], text);
  });
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );
  // Firebase is optional: a missing config or a slow start never blocks launch.
  await FirebaseBootstrap.init()
      .timeout(const Duration(seconds: 3), onTimeout: () => false)
      .catchError((_) => false);
  if (FirebaseBootstrap.isReady) {
    // App Check + báo lỗi văng app; không chờ để mở app không bị chậm.
    unawaited(FirebaseGuard.init());
  }
  final storage = createPlatformKeyValueStore();
  // Ngôn ngữ đã chọn trên máy (DEC-041), đọc trước khi dựng màn đầu tiên.
  await loadAppLanguage(storage);
  final state = FamilyHubState(
    storage: storage,
    alarmService: createPlatformAlarmService(),
  );
  await state.loadFromStorage(
    enableFirstRunOnboarding: true,
    signedInEmail: FirebaseBootstrap.isReady
        ? FirebaseAuthService().currentUser?.email
        : null,
  );
  CloudServices? cloud;
  try {
    cloud = await _buildCloudServices(state, storage);
  } catch (_) {
    cloud = null;
  }
  final updatePolicy = AppUpdatePolicy.forRuntime(
    platform: kIsWeb
        ? UpdatePlatform.web
        : isAndroidNative
            ? UpdatePlatform.android
            : null,
    db: FirebaseBootstrap.isReady ? FirebaseFirestore.instance : null,
  );
  runApp(FamilyHubApp(
    initialState: state,
    showIntro: true,
    cloud: cloud,
    updatePolicy: updatePolicy,
  ));
}
