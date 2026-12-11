import 'dart:async';
import 'dart:ui' show PointerDeviceKind;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'core/state/app_state.dart';
import 'core/storage/local_database.dart';
import 'core/storage/local_database_factory.dart';
import 'core/sync/firestore_remote_store.dart';
import 'core/sync/remote_store.dart';
import 'core/sync/sync_engine.dart';
import 'core/sync/sync_space.dart';
import 'core/theme/app_theme.dart';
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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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

/// Kho dữ liệu từ xa: Firestore khi Firebase đã sẵn sàng (đọc lúc gọi),
/// không thì null (app không có đăng nhập hay đồng bộ, chạy y như trước).
FirestoreRemoteStore? _remoteStore(
  String deviceId, {
  bool configure = true,
}) {
  if (!FirebaseBootstrap.isReady) return null;
  final db = FirebaseFirestore.instance;
  if (configure) FirestoreRemoteStore.configureSettings(db);
  return FirestoreRemoteStore(db, deviceId: deviceId);
}

@visibleForTesting
Future<CloudServices> buildCloudServicesWith({
  required FamilyHubState state,
  required LocalKeyValueStore appStore,
  required LocalKeyValueStore syncStore,
  required AuthService auth,
  required RemoteStore Function(String deviceId) remoteFactory,
  InviteRedeemClient? inviteClient,
  SpaceMembershipClient? membershipClient,
  PushMessagingAdapter? pushAdapter,
  PushTokenService? push,
  SosAlertService? sosAlerts,
  CloudMediaService? media,
  StorageBackend? storageBackend,
  MediaLocalCache? mediaCache,
  CloudVaultSyncService? vaultSync,
  WebLoginClient? webLogin,
  int vaultPbkdf2Iterations = VaultCryptoV2.defaultPbkdf2Iterations,
}) async {
  await migrateSyncKeys(
    appStore,
    syncStore,
    shadowIds: [
      if (state.cloudFamilyId != null) state.cloudFamilyId!,
      if (state.cloudClanId != null) state.cloudClanId!,
    ],
    cloudFamilyId: state.cloudFamilyId,
    cloudClanId: state.cloudClanId,
  );
  final deviceId = await loadOrCreateDeviceId(syncStore);
  final remote = remoteFactory(deviceId);
  final clanRemote = remoteFactory(deviceId);
  final sync = SyncEngine(
    state: state,
    remote: remote,
    local: syncStore,
    deviceId: deviceId,
  );
  if (remote is FirestoreRemoteStore) {
    remote.onLateError = sync.reportLateError;
    remote.onQueued = sync.reportQueued;
    remote.onLateDone = sync.reportLateDone;
  }
  final clanSync = SyncEngine(
    state: state,
    remote: clanRemote,
    local: syncStore,
    deviceId: deviceId,
    space: SyncSpaceConfig.clan(
      state,
      clanSide: () => state.spaceSettings(AppSpace.clan).clanSide,
    ),
  );
  if (clanRemote is FirestoreRemoteStore) {
    clanRemote.onLateError = clanSync.reportLateError;
    clanRemote.onQueued = clanSync.reportQueued;
    clanRemote.onLateDone = clanSync.reportLateDone;
  }
  final personalRemote = remoteFactory(deviceId);
  final personalSync = SyncEngine(
    state: state,
    remote: personalRemote,
    local: syncStore,
    deviceId: deviceId,
    space: SyncSpaceConfig.personal(state),
  );
  if (personalRemote is FirestoreRemoteStore) {
    personalRemote.onLateError = personalSync.reportLateError;
    personalRemote.onQueued = personalSync.reportQueued;
    personalRemote.onLateDone = personalSync.reportLateDone;
  }
  final resolvedPush = push ??
      (pushAdapter != null
          ? PushTokenService(
              adapter: pushAdapter,
              remote: remote,
              deviceId: deviceId,
              currentUid: () => state.authAccount.cloudUid,
              currentSettings: () => state.appSettings,
              isExploreMode: () => state.isExploreMode,
            )
          : null);
  final resolvedSosAlerts = sosAlerts ??
      SosAlertService(
        remote: remote,
        state: state,
        deviceId: deviceId,
        auth: auth,
      );
  final resolvedStorageBackend = storageBackend ??
      (FirebaseBootstrap.isReady
          ? FirebaseStorageBackend()
          : MemoryStorageBackend());
  final resolvedMedia = media ??
      CloudMediaService(
        storage: resolvedStorageBackend,
        cache: mediaCache ??
            (syncStore is MemoryKeyValueStore
                ? MemoryMediaLocalCache()
                : createPlatformMediaLocalCache()),
        queue: MediaUploadQueue(store: syncStore),
      );
  final resolvedVaultSync = vaultSync ??
      CloudVaultSyncService(
        remote: remote,
        storage: resolvedStorageBackend,
        state: state,
        local: syncStore,
        deviceId: deviceId,
        auth: auth,
        pbkdf2Iterations: vaultPbkdf2Iterations,
      );
  resolvedVaultSync.attachToState();
  state.mediaService = resolvedMedia;
  state.onClearSpaceMediaCache = (spaceScope, spaceId) =>
      unawaited(resolvedMedia.clearLocalCacheForSpace(spaceScope, spaceId));
  state.onClearAllMediaCache = resolvedMedia.clearAll;
  final memStorage =
      resolvedStorageBackend is MemoryStorageBackend ? resolvedStorageBackend : null;
  final resolvedFamilyMembership = membershipClient ??
      MemorySpaceMembershipClient(
        remote: remote,
        storageBackend: memStorage,
        deviceId: deviceId,
      );
  final resolvedClanMembership = membershipClient ??
      MemorySpaceMembershipClient(
        remote: clanRemote,
        storageBackend: memStorage,
        deviceId: deviceId,
      );
  return CloudServices(
    auth: auth,
    family: CloudFamilyService(
      remote: remote,
      state: state,
      sync: sync,
      inviteClient: inviteClient,
      membershipClient: resolvedFamilyMembership,
    ),
    sync: sync,
    clan: CloudClanService(
      remote: clanRemote,
      state: state,
      clanSync: clanSync,
      inviteClient: inviteClient,
      membershipClient: resolvedClanMembership,
    ),
    clanSync: clanSync,
    personalSync: personalSync,
    inviteClient: inviteClient,
    membershipClient: membershipClient ?? resolvedFamilyMembership,
    push: resolvedPush,
    sosAlerts: resolvedSosAlerts,
    media: resolvedMedia,
    vaultSync: resolvedVaultSync,
    webLogin: webLogin,
    usageLimits: UsageLimitsService(
      remote: remote,
      uid: () => state.authAccount.cloudUid ?? auth.currentUser?.uid,
    ),
  );
}

/// Dịch vụ máy chủ khi Firebase đã sẵn sàng và có kho dữ liệu từ xa.
Future<CloudServices?> _buildCloudServices(
  FamilyHubState state,
  LocalKeyValueStore storage,
) async {
  if (!FirebaseBootstrap.isReady) return null;
  final syncStore = createPlatformKeyValueStore(dbName: 'family_hub_sync.db');
  var configured = false;
  return buildCloudServicesWith(
    state: state,
    appStore: storage,
    syncStore: syncStore,
    auth: FirebaseAuthService(),
    inviteClient: CloudFunctionsInviteClient(),
    membershipClient: CloudFunctionsMembershipClient(),
    webLogin: CloudFunctionsWebLoginClient(),
    pushAdapter: FirebasePushMessagingAdapter(),
    storageBackend: FirebaseStorageBackend(),
    mediaCache: createPlatformMediaLocalCache(),
    remoteFactory: (deviceId) {
      final store = _remoteStore(deviceId, configure: !configured)!;
      configured = true;
      return store;
    },
  );
}

class FamilyHubApp extends StatefulWidget {
  final FamilyHubState? initialState;

  /// Animated opening screen over the app; only on a real cold start.
  final bool showIntro;

  /// Đăng nhập, nhà trên server và đồng bộ. Null: app chạy không có máy chủ.
  final CloudServices? cloud;

  /// Buộc cập nhật khi bản app quá cũ. Null: không kiểm.
  final AppUpdatePolicy? updatePolicy;
  const FamilyHubApp({
    super.key,
    this.initialState,
    this.showIntro = false,
    this.cloud,
    this.updatePolicy,
  });

  @override
  State<FamilyHubApp> createState() => _FamilyHubAppState();
}

class _FamilyHubAppState extends State<FamilyHubApp>
    with WidgetsBindingObserver {
  late final FamilyHubState _state = widget.initialState ?? FamilyHubState();
  late bool _introDone = !widget.showIntro;
  final _introKey = GlobalKey();
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  StreamSubscription<AuthUser?>? _authSub;
  StreamSubscription<Map<String, dynamic>>? _foregroundMsgSub;
  StreamSubscription<Map<String, dynamic>>? _openedAppSub;
  final Set<String> _seenForegroundIds = <String>{};
  bool _initialMessageChecked = false;
  int _foregroundNotifSeq = 0;
  String? _lastSyncedPushUid;
  DeviceNotificationPrefs? _lastSyncedPushPrefs;
  SyncEngine? _watchedSync;
  SyncConflictPrompter? _conflictPrompter;
  SyncEngine? _watchedClanSync;
  SyncStatus? _lastFamilySyncStatus;
  SyncStatus? _lastClanSyncStatus;
  String? _lastBoundFamilyId;
  String? _lastBoundClanId;
  String? _vaultSyncResumingUid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastBoundFamilyId = _state.cloudFamilyId;
    _lastBoundClanId = _state.cloudClanId;
    _state.addListener(_onStateChangedForPush);
    _state.addListener(_onStateChangedForMedia);
    _state.onAppSettingsChanged = _onStateChangedForPush;
    unawaited(
      _state.alarmService.initialize(
        onNotificationTap: _handleLocalNotificationTap,
      ),
    );
    unawaited(_state.refreshLocationAndWeather());
    final cloud = widget.cloud;
    if (cloud != null) {
      _conflictPrompter = SyncConflictPrompter(
        navigatorKey: _navKey,
        engines: [
          cloud.sync,
          if (cloud.clanSync != null) cloud.clanSync!,
          if (cloud.personalSync != null) cloud.personalSync!,
        ],
      )..attach();
    }
    if (cloud != null && cloud.media != null) {
      _state.mediaService ??= cloud.media;
      _watchedSync = cloud.sync;
      _lastFamilySyncStatus = cloud.sync.status.value;
      cloud.sync.status.addListener(_onFamilySyncStatusChanged);
      cloud.sync.pushCompletedSeq.addListener(_onSyncPushCompleted);
      final clanSync = cloud.clanSync;
      if (clanSync != null) {
        _watchedClanSync = clanSync;
        _lastClanSyncStatus = clanSync.status.value;
        clanSync.status.addListener(_onClanSyncStatusChanged);
        clanSync.pushCompletedSeq.addListener(_onSyncPushCompleted);
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_handleInitialLaunchNotification(cloud?.push?.adapter));
    });
    if (cloud != null) {
      final push = cloud.push;
      if (push != null) {
        _state.onNotificationPermissionGranted =
            () => unawaited(_syncPushIfReady(cloud, force: true));
        final adapter = push.adapter;
        try {
          _foregroundMsgSub = adapter.onForegroundMessage.listen(
            _handleForegroundPush,
            onError: (_) {},
          );
        } catch (_) {
          _foregroundMsgSub = null;
        }
        try {
          _openedAppSub = adapter.onMessageOpenedApp.listen(
            _handleOpenedPush,
            onError: (_) {},
          );
        } catch (_) {
          _openedAppSub = null;
        }
      }
      final current = cloud.auth.currentUser;
      if (current != null &&
          (!_state.needsOnboarding || _state.isAnyCloudBound)) {
        final expectedUid = _state.authAccount.cloudUid;
        if (!_state.isAnyCloudBound ||
            expectedUid == null ||
            expectedUid.isEmpty ||
            current.uid == expectedUid) {
          _state.syncFromFirebaseUser(current);
          if (_state.isCloudBound) {
            unawaited(cloud.family.refreshKnownFamilies(current));
          }
        }
      }
      _authSub = cloud.auth.userChanges.listen((user) {
        if (!mounted) return;
        if (user != null) {
          final expectedUid = _state.authAccount.cloudUid;
          if (_state.isAnyCloudBound &&
              expectedUid != null &&
              expectedUid.isNotEmpty &&
              user.uid != expectedUid) {
            _state.setCloudSessionExpired(true);
            unawaited(cloud.sync.stop());
            final clanSync = cloud.clanSync;
            if (clanSync != null) unawaited(clanSync.stop());
            final personalSync = cloud.personalSync;
            if (personalSync != null) unawaited(personalSync.stop());
            final vaultSync = cloud.vaultSync;
            if (vaultSync != null) unawaited(vaultSync.stop());
            return;
          }
          if (!_state.needsOnboarding || _state.isAnyCloudBound) {
            _state.syncFromFirebaseUser(user);
          }
          if (_state.isAnyCloudBound && _state.cloudSessionExpired) {
            _state.setCloudSessionExpired(false);
            unawaited(_resumeSync());
          } else {
            unawaited(_resumeVaultSync(cloud));
            unawaited(_resumePersonalSync(cloud));
          }
        } else {
          if (_state.isAnyCloudBound) {
            _state.setCloudSessionExpired(true);
            unawaited(cloud.sync.stop());
            final clanSync = cloud.clanSync;
            if (clanSync != null) unawaited(clanSync.stop());
            final personalSync = cloud.personalSync;
            if (personalSync != null) unawaited(personalSync.stop());
            final vaultSync = cloud.vaultSync;
            if (vaultSync != null) unawaited(vaultSync.stop());
          } else {
            final personalSync = cloud.personalSync;
            if (personalSync != null) unawaited(personalSync.stop());
            final vaultSync = cloud.vaultSync;
            if (vaultSync != null) unawaited(vaultSync.stop());
          }
        }
      });
    }
    unawaited(_resumeSync());
    if (cloud != null && !_state.isAnyCloudBound) {
      unawaited(_resumeVaultSync(cloud));
      unawaited(_resumePersonalSync(cloud));
    }
  }

  String? _eligiblePersonalSyncUid(CloudServices? cloud) {
    final personalSync = cloud?.personalSync;
    if (personalSync == null ||
        _state.isExploreMode ||
        _state.cloudSessionExpired ||
        _state.isSeniorAccount ||
        (_state.needsOnboarding && !_state.isAnyCloudBound)) {
      return null;
    }
    final user = cloud!.auth.currentUser;
    if (user == null) return null;
    final expectedUid = _state.authAccount.cloudUid;
    if (_state.isAnyCloudBound &&
        expectedUid != null &&
        expectedUid.isNotEmpty &&
        user.uid != expectedUid) {
      return null;
    }
    return user.uid;
  }

  Future<void> _resumePersonalSync(CloudServices cloud) async {
    final uid = _eligiblePersonalSyncUid(cloud);
    final personalSync = cloud.personalSync;
    if (uid == null || personalSync == null) return;
    final targetSpaceId = '$uid/personal/v1';
    if (personalSync.spaceId == targetSpaceId &&
        personalSync.status.value != SyncStatus.off) {
      return;
    }
    try {
      await personalSync.startSpace(targetSpaceId);
    } catch (_) {}
  }

  String? _eligibleVaultSyncUid(CloudServices? cloud) {
    if (!PlatformCapabilities.canAccessVault) return null;
    final vaultSync = cloud?.vaultSync;
    if (vaultSync == null ||
        _state.isExploreMode ||
        _state.cloudSessionExpired ||
        _state.isSeniorAccount ||
        (_state.needsOnboarding && !_state.isAnyCloudBound)) {
      return null;
    }
    final user = cloud!.auth.currentUser;
    if (user == null) return null;
    final expectedUid = _state.authAccount.cloudUid;
    if (_state.isAnyCloudBound &&
        expectedUid != null &&
        expectedUid.isNotEmpty &&
        user.uid != expectedUid) {
      return null;
    }
    return user.uid;
  }

  Future<void> _resumeVaultSync(CloudServices cloud) async {
    final uid = _eligibleVaultSyncUid(cloud);
    final vaultSync = cloud.vaultSync;
    if (uid == null || vaultSync == null) return;
    if (_vaultSyncResumingUid == uid) return;
    _vaultSyncResumingUid = uid;
    try {
      await vaultSync.refreshAndSyncOnLaunch(uid: uid);
    } catch (_) {
    } finally {
      if (_vaultSyncResumingUid == uid) {
        _vaultSyncResumingUid = null;
      }
    }
  }

  /// Máy đã gắn một nhà hoặc họ trên server: bật lại đồng bộ. Lỗi thì trạng
  /// thái đồng bộ báo lỗi (Cài đặt có nút thử lại), app vẫn chạy.
  Future<void> _resumeSync() async {
    final cloud = widget.cloud;
    final fid = _state.cloudFamilyId;
    final cid = _state.cloudClanId;
    final hasFamily = _state.isCloudBound && fid != null && fid.isNotEmpty;
    final hasClan = _state.isClanCloudBound && cid != null && cid.isNotEmpty;
    if (cloud == null || (!hasFamily && !hasClan) || _state.isExploreMode) {
      return;
    }
    final user = cloud.auth.currentUser;
    final expectedUid = _state.authAccount.cloudUid;
    if (user == null ||
        (expectedUid != null &&
            expectedUid.isNotEmpty &&
            user.uid != expectedUid)) {
      _state.setCloudSessionExpired(true);
      await cloud.sync.stop();
      await cloud.clanSync?.stop();
      await cloud.personalSync?.stop();
      await cloud.vaultSync?.stop();
      return;
    }
    _state.setCloudSessionExpired(false);
    _state.syncFromFirebaseUser(user);
    // Đã chạy (vừa tạo hay vào nhà/họ): không bật lại.
    if (hasFamily && cloud.sync.status.value == SyncStatus.off) {
      try {
        await cloud.sync.start(familyId: fid);
      } catch (_) {}
    }
    if (!mounted || _state.cloudSessionExpired) return;
    final clanSync = cloud.clanSync;
    if (hasClan &&
        clanSync != null &&
        clanSync.status.value == SyncStatus.off) {
      try {
        await clanSync.startSpace(cid);
      } catch (_) {}
    }
    if (!mounted || _state.cloudSessionExpired) return;
    unawaited(_verifyCloudSession(cloud));
    unawaited(_syncPushIfReady(cloud));
    _flushMediaIfReady(cloud);
    unawaited(_resumeVaultSync(cloud));
    unawaited(_resumePersonalSync(cloud));
  }

  void _handleForegroundPush(Map<String, dynamic> msg) {
    if (!mounted || _state.needsOnboarding || _state.isExploreMode) return;
    final link = NotificationDeepLink.fromPayloadMap(msg);
    if (link.type.isEmpty) return;

    final rawMsgId = msg['messageId'] is String
        ? (msg['messageId'] as String).trim()
        : '';
    final dedupKey = link.type == 'sos' && link.alertId.isNotEmpty
        ? 'sos:${link.alertId}'
        : (rawMsgId.isNotEmpty ? 'msg:$rawMsgId' : '');
    if (dedupKey.isNotEmpty) {
      if (_seenForegroundIds.contains(dedupKey)) return;
      if (_seenForegroundIds.length >= 64) {
        _seenForegroundIds.clear();
      }
      _seenForegroundIds.add(dedupKey);
    }

    final isEmergency = link.type == 'sos';
    final isMessage =
        !isEmergency && (link.type == 'dm' || link.type == 'message');
    final notifMap = msg['notification'] is Map ? msg['notification'] as Map : null;
    final rawTitle =
        (msg['title'] ?? notifMap?['title'])?.toString().trim() ?? '';
    final rawBody =
        (msg['body'] ?? notifMap?['body'])?.toString().trim() ?? '';
    final t = _navKey.currentContext?.l10n ?? appL10n;
    final title = rawTitle.isNotEmpty
        ? rawTitle
        : (isEmergency
            ? t.notifSosTitle
            : (isMessage ? t.msgNew : t.notifDefaultTitle));
    final body = rawBody.isNotEmpty ? rawBody : t.notifDefaultBody;

    final seed = dedupKey.isNotEmpty
        ? dedupKey
        : '${link.type}:${link.targetId}:${++_foregroundNotifSeq}';
    final id = 1500000000 + (seed.hashCode & 0x0FFFFFFF);

    unawaited(
      _state.alarmService.showInstantNotification(
        id: id,
        title: title,
        body: body,
        isEmergency: isEmergency,
        isMessage: isMessage,
        payload: link.encodePayload(),
      ),
    );
  }

  void _handleOpenedPush(Map<String, dynamic> msg) {
    if (!mounted || _state.needsOnboarding || _state.isExploreMode) return;
    final link = NotificationDeepLink.fromPayloadMap(msg);
    if (link.type.isEmpty) return;
    unawaited(_openDeepLink(link));
  }

  Future<void> _handleInitialLaunchNotification(
    PushMessagingAdapter? adapter,
  ) async {
    if (_initialMessageChecked || !mounted) return;
    _initialMessageChecked = true;

    NotificationDeepLink? pushLink;
    if (adapter != null) {
      try {
        final msg = await adapter.getInitialMessage();
        if (msg != null) {
          final parsed = NotificationDeepLink.fromPayloadMap(msg);
          if (parsed.type.isNotEmpty) {
            pushLink = parsed;
          }
        }
      } catch (_) {}
    }

    if (!mounted) return;

    NotificationDeepLink? localLink;
    try {
      final rawPayload = await _state.alarmService.initialNotificationPayload();
      localLink = NotificationDeepLink.decodePayload(rawPayload);
    } catch (_) {}

    if (!mounted || _state.needsOnboarding) return;

    if (pushLink != null && !_state.isExploreMode) {
      await _openDeepLink(pushLink);
      return;
    }
    if (localLink != null) {
      if (_state.isExploreMode && localLink.type != 'vault') return;
      await _openDeepLink(localLink, isLocal: true);
    }
  }

  void _handleLocalNotificationTap(String? payload) {
    if (!mounted || _state.needsOnboarding) return;
    final link = NotificationDeepLink.decodePayload(payload);
    if (link == null) return;
    if (_navKey.currentState?.overlay?.context == null &&
        _navKey.currentContext == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_openDeepLink(link, isLocal: true));
        }
      });
      return;
    }
    unawaited(_openDeepLink(link, isLocal: true));
  }

  Future<void> _openDeepLink(
    NotificationDeepLink link, {
    bool isLocal = false,
  }) async {
    if (!mounted || _state.needsOnboarding) return;
    if (_state.isExploreMode && (!isLocal || link.type != 'vault')) return;
    final navCtx =
        _navKey.currentState?.overlay?.context ?? _navKey.currentContext;
    if (navCtx == null || !navCtx.mounted) return;
    final opened = await NotificationDeepLinkRouter.open(
      navCtx,
      _state,
      widget.cloud,
      link,
    );
    if (opened && mounted && !_introDone) {
      setState(() => _introDone = true);
    }
  }

  void _onStateChangedForPush() {
    final cloud = widget.cloud;
    if (cloud != null) {
      unawaited(_resumePersonalSync(cloud));
    }
    if (cloud?.push == null) return;
    unawaited(_syncPushIfReady(cloud));
  }

  Future<void> _syncPushIfReady(
    CloudServices? cloud, {
    bool force = false,
  }) async {
    final push = cloud?.push;
    if (push == null) return;
    if (_state.isExploreMode ||
        _state.needsOnboarding ||
        !_state.isAnyCloudBound ||
        _state.cloudSessionExpired) {
      _lastSyncedPushUid = null;
      _lastSyncedPushPrefs = null;
      return;
    }
    final uid = cloud!.auth.currentUser?.uid ?? _state.authAccount.cloudUid;
    if (uid == null || uid.isEmpty) return;
    final settings = _state.appSettings;
    final prefs = DeviceNotificationPrefs.fromAppSettings(settings);
    if (!force &&
        _lastSyncedPushUid == uid &&
        _lastSyncedPushPrefs == prefs) {
      return;
    }
    final bool permitted;
    try {
      permitted = await push.adapter.hasPermission();
    } catch (_) {
      return;
    }
    if (!mounted ||
        !permitted ||
        _state.isExploreMode ||
        _state.needsOnboarding ||
        !_state.isAnyCloudBound ||
        _state.cloudSessionExpired) {
      return;
    }
    final latestSettings = _state.appSettings;
    final latestPrefs = DeviceNotificationPrefs.fromAppSettings(latestSettings);
    final latestUid =
        cloud.auth.currentUser?.uid ?? _state.authAccount.cloudUid;
    if (latestUid == null || latestUid.isEmpty) return;
    if (!force &&
        _lastSyncedPushUid == latestUid &&
        _lastSyncedPushPrefs == latestPrefs) {
      return;
    }
    _lastSyncedPushUid = latestUid;
    _lastSyncedPushPrefs = latestPrefs;
    await push.syncIfPermitted(uid: latestUid, settings: latestSettings);
  }

  Future<void> _verifyCloudSession(CloudServices cloud) async {
    final valid = await cloud.auth.verifySession();
    if (!valid && mounted && _state.isAnyCloudBound) {
      _state.setCloudSessionExpired(true);
      await cloud.sync.stop();
      await cloud.clanSync?.stop();
      await cloud.vaultSync?.stop();
    }
  }

  void _onFamilySyncStatusChanged() {
    final next = _watchedSync?.status.value;
    final prev = _lastFamilySyncStatus;
    _lastFamilySyncStatus = next;
    if (next == SyncStatus.synced && prev != SyncStatus.synced) {
      _flushMediaIfReady(widget.cloud);
    }
  }

  void _onClanSyncStatusChanged() {
    final next = _watchedClanSync?.status.value;
    final prev = _lastClanSyncStatus;
    _lastClanSyncStatus = next;
    if (next == SyncStatus.synced && prev != SyncStatus.synced) {
      _flushMediaIfReady(widget.cloud);
    }
  }

  void _onSyncPushCompleted() {
    _flushMediaIfReady(widget.cloud);
  }

  void _onStateChangedForMedia() {
    final cloud = widget.cloud;
    final media = cloud?.media;
    final nextFid = _state.cloudFamilyId;
    final nextCid = _state.cloudClanId;
    final prevFid = _lastBoundFamilyId;
    final prevCid = _lastBoundClanId;
    _lastBoundFamilyId = nextFid;
    _lastBoundClanId = nextCid;
    if (media == null) return;
    if (prevFid != null && prevFid.isNotEmpty && nextFid != prevFid) {
      unawaited(media.clearLocalCacheForSpace('family', prevFid));
    }
    if (prevCid != null && prevCid.isNotEmpty && nextCid != prevCid) {
      unawaited(media.clearLocalCacheForSpace('clan', prevCid));
    }
    final boundNewSpace =
        (nextFid != null && nextFid.isNotEmpty && nextFid != prevFid) ||
            (nextCid != null && nextCid.isNotEmpty && nextCid != prevCid);
    if (boundNewSpace) {
      unawaited(_promoteAndFlushMedia(cloud));
    }
  }

  Future<void> _promoteAndFlushMedia(CloudServices? cloud) async {
    final media = cloud?.media;
    if (media == null) return;
    if (_state.isExploreMode ||
        !_state.isAnyCloudBound ||
        _state.cloudSessionExpired) {
      return;
    }
    await _state.promoteLocalMediaForBoundSpaces(media);
    if (mounted) _flushMediaIfReady(cloud);
  }

  void _flushMediaIfReady(CloudServices? cloud) {
    final media = cloud?.media;
    if (media == null) return;
    if (_state.isExploreMode ||
        !_state.isAnyCloudBound ||
        _state.cloudSessionExpired) {
      return;
    }
    if (cloud!.auth.currentUser == null) return;
    unawaited(
      media.flushQueue(
        onItemUploaded: (task, storageRef) {
          if (!mounted) return;
          _state.replaceMediaRef(
            toLocalCacheRef(task.mediaId),
            storageRef,
            onlySpace:
                task.spaceScope == 'clan' ? AppSpace.clan : AppSpace.family,
          );
        },
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back in the foreground: refresh location & weather if older than 30
    // minutes (no background tracking, to save battery).
    if (state == AppLifecycleState.resumed) {
      unawaited(_state.refreshLocationIfStale());
      unawaited(_syncPushIfReady(widget.cloud, force: true));
      _flushMediaIfReady(widget.cloud);
      final cloud = widget.cloud;
      final vaultUid = _eligibleVaultSyncUid(cloud);
      if (vaultUid != null && cloud?.vaultSync != null) {
        unawaited(cloud!.vaultSync!.syncIfReady(uid: vaultUid));
      }
    }
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) &&
        _state.appSettings.autoLockMinutes == 0) {
      _state.lockSecurityNow();
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _authSub = null;
    _foregroundMsgSub?.cancel();
    _foregroundMsgSub = null;
    _openedAppSub?.cancel();
    _openedAppSub = null;
    _conflictPrompter?.detach();
    _conflictPrompter = null;
    _watchedSync?.status.removeListener(_onFamilySyncStatusChanged);
    _watchedSync?.pushCompletedSeq.removeListener(_onSyncPushCompleted);
    _watchedSync = null;
    _watchedClanSync?.status.removeListener(_onClanSyncStatusChanged);
    _watchedClanSync?.pushCompletedSeq.removeListener(_onSyncPushCompleted);
    _watchedClanSync = null;
    _state.removeListener(_onStateChangedForPush);
    _state.removeListener(_onStateChangedForMedia);
    _state.onAppSettingsChanged = null;
    _state.onNotificationPermissionGranted = null;
    WidgetsBinding.instance.removeObserver(this);
    final sync = widget.cloud?.sync;
    if (sync != null) unawaited(sync.stop());
    final clanSync = widget.cloud?.clanSync;
    if (clanSync != null) unawaited(clanSync.stop());
    final vaultSync = widget.cloud?.vaultSync;
    if (vaultSync != null) unawaited(vaultSync.stop());
    final push = widget.cloud?.push;
    if (push != null) unawaited(push.dispose());
    if (widget.initialState == null) {
      _state.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CloudScope(
      services: widget.cloud,
      child: FamilyHubScope(
      state: _state,
      child: AnimatedBuilder(
        animation: _state,
        builder: (context, _) {
          final textScale = _state.appSettings.textScale;
          final season = _state.activeSeasonalTheme;
          return MaterialApp(
            navigatorKey: _navKey,
            title: 'Gia Ký', // l10n-ignore: brand name
            debugShowCheckedModeBanner: false,
            locale: kAppLocale,
            supportedLocales: kAppSupportedLocales,
            localizationsDelegates: kAppLocalizationsDelegates,
            scrollBehavior: const _HubDesktopScrollBehavior(),
            themeAnimationDuration: Duration.zero,
            theme: _state.isSeniorMode
                ? AppTheme.seniorThemeFor(season)
                : AppTheme.lightThemeFor(season),
            darkTheme: _state.isSeniorMode
                ? AppTheme.seniorThemeFor(season)
                : AppTheme.darkThemeFor(season),
            themeMode: _state.isSeniorMode
                ? ThemeMode.light
                : _state.appSettings.flutterThemeMode,
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              return AnnotatedRegion<SystemUiOverlayStyle>(
                value: AppTheme.systemOverlayStyle(context),
                child: MediaQuery(
                  data: mq.copyWith(
                    textScaler: combinedTextScaler(mq.textScaler, textScale),
                  ),
                  child: AppUpdateGate(
                    policy: widget.updatePolicy,
                    child: Stack(
                      children: [
                        child ?? const SizedBox.shrink(),
                        if (!_introDone)
                          Positioned.fill(
                            child: IntroSplash(
                              key: _introKey,
                              onDone: () {
                                if (mounted) setState(() => _introDone = true);
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
            home: const _FamilyHubShell(),
          );
        },
      ),
      ),
    );
  }
}

class _FamilyHubShell extends StatefulWidget {
  const _FamilyHubShell();

  @override
  State<_FamilyHubShell> createState() => _FamilyHubShellState();
}

class _FamilyHubShellState extends State<_FamilyHubShell> {
  final ScrollController _todayScroll = ScrollController();
  final ScrollController _calendarScroll = ScrollController();
  final ScrollController _notebookScroll = ScrollController();
  final ScrollController _spaceScroll = ScrollController();

  @override
  void dispose() {
    _todayScroll.dispose();
    _calendarScroll.dispose();
    _notebookScroll.dispose();
    _spaceScroll.dispose();
    super.dispose();
  }

  ScrollController _controllerForTab(int idx) {
    switch (idx) {
      case 0:
        return _todayScroll;
      case 1:
        return _calendarScroll;
      case 2:
        return _notebookScroll;
      default:
        return _spaceScroll;
    }
  }

  void _handleTabSelected(FamilyHubState state, int idx) {
    HubHaptics.selection();
    if (state.currentTabIndex == idx) {
      final controller = _controllerForTab(idx);
      if (controller.hasClients && controller.offset > 0) {
        controller.animateTo(
          0,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      }
      return;
    }
    state.setTabIndex(idx);
  }

  void _openSettings(BuildContext context, int initialTab, {AppSpace? space}) {
    HubHaptics.selection();
    Navigator.of(context).push(
      HubPageRoute<void>(
        builder: (_) => SettingsScreen(
          initialTab: initialTab,
          initialSpace: space,
        ),
      ),
    );
  }

  void _showSpacePicker(BuildContext context, FamilyHubState state) {
    HubHaptics.selection();
    showHubAdaptiveSheet<void>(
      context: context,
      dialogMaxWidth: 480,
      sheetMaxWidth: HubBreakpoints.maxFormWidth,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final isDialog = ctx.hubUsesDialogOverlay;
        return SafeArea(
          top: !isDialog,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              isDialog ? HubSpacing.md : HubSpacing.sm,
              20,
              HubSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isDialog) ...[
                  const HubSheetHandle(),
                  const SizedBox(height: HubSpacing.md),
                  Text(
                    ctx.l10n.spaceSwitchTitle,
                    style: const TextStyle(
                      fontSize: HubFontSize.heading,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                ] else
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          ctx.l10n.spaceSwitchTitle,
                          style: const TextStyle(
                            fontSize: HubFontSize.heading,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      const Spacer(),
                      const CloseButton(),
                    ],
                  ),
                const SizedBox(height: HubSpacing.xxs),
                Text(
                  ctx.l10n.spaceSwitchHint,
                  style: TextStyle(
                    fontSize: HubFontSize.small,
                    color: AppTheme.muted(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.md),
              for (final sp in AppSpace.values) ...[
                for (final inst in state.spacesOfType(sp)) ...[
                  _spaceInstanceOption(
                    ctx,
                    parentContext: context,
                    state: state,
                    instance: inst,
                  ),
                  const SizedBox(height: HubSpacing.xs),
                ],
              ],
              if (!state.hasClan) ...[
                SoftSurfaceCard(
                  padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.sm, HubSpacing.xs, HubSpacing.sm),
                  border: Border.all(color: AppTheme.border(ctx)),
                  boxShadow: const [],
                  onTap: () {
                    Navigator.pop(ctx);
                    showClanStartSheet(context);
                  },
                  child: Row(
                    children: [
                      SoftIconBadge(icon: AppSpace.clan.icon, color: AppSpace.clan.defaultColor, size: 44),
                      const SizedBox(width: HubSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(ctx.l10n.commonClan, style: TextStyle(fontWeight: FontWeight.w700, fontSize: HubFontSize.body, color: AppTheme.ink(ctx))),
                            Text(ctx.l10n.spaceNoClanYet, style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(ctx))),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: AppTheme.muted(ctx)),
                    ],
                  ),
                ),
                const SizedBox(height: HubSpacing.xs),
              ],
              const SizedBox(height: HubSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.add_home_work_rounded, size: 18),
                      label: hubButtonLabel(ctx.l10n.spaceCreateNew),
                      onPressed: () {
                        Navigator.pop(ctx);
                        showCreateSpaceSheet(context, state);
                      },
                    ),
                  ),
                  const SizedBox(width: HubSpacing.xs),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                      label: hubButtonLabel(ctx.l10n.onboardingEnterCodeTitle),
                      onPressed: () {
                        Navigator.pop(ctx);
                        showRedeemInviteSheet(context, state);
                      },
                    ),
                  ),
                ],
              ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _spaceInstanceOption(
    BuildContext ctx, {
    required BuildContext parentContext,
    required FamilyHubState state,
    required SpaceInstance instance,
  }) {
    final space = instance.type;
    final selected = state.activeSpace == space &&
        state.activeSpaceInstanceId(space) == instance.id;
    final cfg = instance.settings;
    final color = cfg.accentColor;
    final displayTitle = (space == AppSpace.personal && cfg.name == 'Sổ Cá Nhân') // l10n-ignore: saved default name
        ? ctx.l10n.spacePersonalBookNamed(state.userProfile.fullName)
        : (space == AppSpace.clan && cfg.clanBranch.isNotEmpty)
            ? '${cfg.name} (${cfg.clanBranch})'
            : cfg.name;

    return SoftSurfaceCard(
      padding: const EdgeInsets.fromLTRB(HubSpacing.md, HubSpacing.sm, HubSpacing.xs, HubSpacing.sm),
      color: selected
          ? AppTheme.tintSurface(ctx, color)
          : AppTheme.cardColor(ctx),
      border: Border.all(
        color: selected ? Colors.transparent : AppTheme.border(ctx),
      ),
      boxShadow: selected && !AppTheme.isDark(ctx) ? AppTheme.softShadow : const [],
      onTap: () async {
        HubHaptics.selection();
        Navigator.pop(ctx);
        final cloud = CloudScope.maybeOf(parentContext);
        final user = cloud?.auth.currentUser;
        if (space == AppSpace.family &&
            cloud != null &&
            user != null &&
            state.isCloudBound &&
            !state.isExploreMode &&
            instance.id != state.cloudFamilyId) {
          try {
            await cloud.family.switchFamily(user, instance.id);
            if (parentContext.mounted) {
              showHubSnackBar(
                parentContext,
                parentContext.l10n.spaceSwitchedTo(displayTitle),
                icon: Icons.home_rounded,
              );
            }
          } catch (e) {
            if (parentContext.mounted) {
              showHubSnackBar(
                parentContext,
                parentContext.l10n.spaceSwitchFailed(
                    cloudErrorMessage(e, parentContext.l10n)),
                icon: Icons.info_outline_rounded,
                accentColor: AppTheme.primaryAmber,
              );
            }
          }
          return;
        }
        state.selectSpaceInstance(instance.id);
      },
      child: Row(
        children: [
          SoftIconBadge(icon: space.icon, color: color, size: 44),
          const SizedBox(width: HubSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayTitle,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: HubFontSize.body,
                    color: AppTheme.ink(ctx),
                  ),
                ),
                const SizedBox(height: HubSpacing.xxs),
                Text(
                  '${space.shortLabel} • ${cfg.subtitle}',
                  style: TextStyle(fontSize: HubFontSize.caption, color: AppTheme.muted(ctx)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (selected)
            Padding(
              padding: const EdgeInsets.only(right: HubSpacing.xxs),
              child: Icon(Icons.check_circle_rounded, color: color, size: 22),
            ),
          IconButton(
            tooltip: ctx.l10n.spaceSettingsFor(space.shortLabel),
            icon: Icon(Icons.settings_outlined,
                size: 20, color: AppTheme.muted(ctx)),
            onPressed: () {
              state.selectSpaceInstance(instance.id);
              Navigator.pop(ctx);
              _openSettings(parentContext, 2, space: space);
            },
          ),
        ],
      ),
    );
  }

  IconData _spaceIcon(AppSpace space) {
    switch (space) {
      case AppSpace.personal:
        return Icons.person_rounded;
      case AppSpace.family:
        return Icons.home_rounded;
      case AppSpace.clan:
        return Icons.account_tree_rounded;
    }
  }

  Widget _buildSessionExpiredBanner(
    BuildContext context,
    CloudServices cloud,
    FamilyHubState state,
  ) =>
      SessionExpiredBanner(cloud: cloud, state: state);

  void _openInbox(BuildContext context) {
    HubHaptics.selection();
    Navigator.of(context).push(
      HubPageRoute<void>(
        builder: (_) => const InboxHubScreen(),
      ),
    );
  }

  void _togglePrivacyMode(BuildContext context, FamilyHubState state) {
    HubHaptics.light();
    final next = !state.isPrivacyMode;
    state.togglePrivacyMode(next);
    showHubSnackBar(
      context,
      next
          ? context.l10n.privacyHiddenSnack
          : context.l10n.privacyShownSnack,
      icon: next ? Icons.visibility_off_rounded : Icons.visibility_rounded,
      accentColor: next ? const Color(0xFFFBBF24) : const Color(0xFF34D399),
      duration: const Duration(seconds: 2),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = FamilyHubScope.of(context);
    final cloud = CloudScope.maybeOf(context);

    if (state.needsOnboarding) {
      return const OnboardingScreen();
    }

    // Chế Độ Người Cao Tuổi (Spec Section 6)
    if (state.isSeniorMode) {
      Future<void> confirmExitSeniorMode() async {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              ctx.l10n.seniorExitTitle,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            content: Text(
              ctx.l10n.seniorExitBody,
              style: const TextStyle(fontSize: HubFontSize.body, height: 1.45),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(
                  ctx.l10n.commonStay,
                  style: const TextStyle(fontSize: HubFontSize.body),
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(
                  ctx.l10n.seniorExitButton,
                  style: const TextStyle(fontSize: HubFontSize.body),
                ),
              ),
            ],
          ),
        );
        if (confirm == true) {
          state.toggleSeniorMode(false);
        }
      }

      final isWideSenior = context.hubUsesSplitView;
      final titleColumn = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              context.l10n.seniorModeBadge,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontSize: HubFontSize.caption,
                color: AppTheme.royalIndigo,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: HubSpacing.xxs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              context.l10n.notebookFamilyTitle,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontSize: HubFontSize.heading,
                fontWeight: FontWeight.w700,
                color: AppTheme.inkPrimary,
              ),
            ),
          ),
        ],
      );

      final exitLabel = Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: HubSpacing.md,
          vertical: HubSpacing.sm,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isWideSenior
                ? 280
                : MediaQuery.sizeOf(context).width * 0.48,
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(
              fontSize: HubFontSize.small,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
            child: hubButtonLabel(context.l10n.seniorExitButton),
          ),
        ),
      );

      final exitPillButton = Material(
        color: AppTheme.inkPrimary,
        borderRadius: HubRadius.pillAll,
        child: isWideSenior
            ? HubClickable(
                borderRadius: HubRadius.pillAll,
                hoverColor: Colors.white.withValues(alpha: 0.14),
                onTap: confirmExitSeniorMode,
                child: exitLabel,
              )
            : InkWell(
                onTap: confirmExitSeniorMode,
                borderRadius: HubRadius.pillAll,
                child: exitLabel,
              ),
      );

      final seasonalBannerRow = Row(
        children: [
          Icon(
            state.activeSeasonalTheme.icon,
            color: const Color(0xFFFEF08A),
            size: 20,
          ),
          const SizedBox(width: HubSpacing.xs),
          Expanded(
            child: Text(
              state.activeSeasonalTheme.greetingIn(context.l10n),
              style: const TextStyle(
                fontSize: HubFontSize.body,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      );

      return Scaffold(
        backgroundColor: const Color(0xFFEEF2F6),
        appBar: isWideSenior
            ? AppBar(
                toolbarHeight: 70,
                backgroundColor: const Color(0xFFEEF2F6),
                automaticallyImplyLeading: false,
                titleSpacing: 0,
                title: HubContentFrame(
                  maxWidth: HubSpacing.maxContentWidth,
                  padding: const EdgeInsets.symmetric(horizontal: HubSpacing.md),
                  child: Row(
                    children: [
                      Flexible(child: titleColumn),
                      const Spacer(),
                      exitPillButton,
                    ],
                  ),
                ),
              )
            : AppBar(
                toolbarHeight: 70,
                backgroundColor: const Color(0xFFEEF2F6),
                titleSpacing: 18,
                title: titleColumn,
                actions: [
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(right: HubSpacing.md),
                      child: exitPillButton,
                    ),
                  ),
                ],
              ),
        body: Column(
          children: [
            if (state.activeSeasonalTheme.isActive &&
                state.activeSeasonalTheme.greeting.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: HubSpacing.md,
                  vertical: HubSpacing.sm,
                ),
                color: state.activeSeasonalTheme.primaryLight,
                child: isWideSenior
                    ? HubContentFrame(
                        maxWidth: HubSpacing.maxContentWidth,
                        child: seasonalBannerRow,
                      )
                    : seasonalBannerRow,
              ),
            if (state.cloudSessionExpired && cloud != null)
              _buildSessionExpiredBanner(context, cloud, state),
            const Expanded(child: SeniorDashboardScreen()),
          ],
        ),
      );
    }

    // Giao diện chuẩn 4 Tab với Top Space Pill & Bottom Dock thích ứng Sáng/Tối + Mùa Lễ Hội
    final season = state.activeSeasonalTheme;
    final dark = AppTheme.isDark(context);
    final accent = season.isActive
        ? season.primaryFor(dark ? Brightness.dark : Brightness.light)
        : state.spaceSettings().accentColor;
    final showPrivacyBtn = state.appSettings.showPrivacyButtonOnAppBar;
    final privacyOn = state.isPrivacyMode;
    final windowClass = context.hubWindowClass;
    final isCompact = windowClass == HubWindowClass.compact;
    final isMedium = windowClass == HubWindowClass.medium;
    final isExpandedOrLarge =
        windowClass == HubWindowClass.expanded ||
        windowClass == HubWindowClass.large;
    final sidebarWidth = windowClass == HubWindowClass.large
        ? HubBreakpoints.largeSidebarWidth
        : HubBreakpoints.expandedSidebarWidth;

    final appBar = isExpandedOrLarge
        ? null
        : AppBar(
            toolbarHeight: 64,
            titleSpacing: 16,
            // Let the pills' soft shadows spill below the bar instead of being
            // cut on a hard line.
            clipBehavior: Clip.none,
            title: Semantics(
              container: true,
              button: true,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => _showSpacePicker(context, state),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(
                      HubSpacing.xs,
                      HubSpacing.xs,
                      HubSpacing.sm,
                      HubSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.cardColor(context),
                      borderRadius: HubRadius.pillAll,
                      border: Border.all(
                        color: season.isActive
                            ? accent.withValues(alpha: dark ? 0.35 : 0.25)
                            : AppTheme.border(context),
                      ),
                      boxShadow: dark ? const [] : AppTheme.softShadow,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: HubMotion.normal,
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: dark ? 0.22 : 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            _spaceIcon(state.activeSpace),
                            color: accent,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: HubSpacing.xs),
                        Flexible(
                          child: Text(
                            state.spaceTitle,
                            style: TextStyle(
                              fontSize: HubFontSize.small,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink(context),
                              letterSpacing: -0.2,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: HubSpacing.xxs),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: AppTheme.muted(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            actions: [
              if (state.appSettings.showSosButton) ...[
                const SosHeaderButton(),
                const SizedBox(width: HubSpacing.xs),
              ],
              if (showPrivacyBtn) ...[
                _HeaderIconPill(
                  tooltip: privacyOn
                      ? context.l10n.privacyTurnOff
                      : context.l10n.privacyHideAmounts,
                  icon: privacyOn
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_outlined,
                  color: privacyOn
                      ? AppTheme.onTintAmber(context)
                      : AppTheme.muted(context),
                  bgColor: privacyOn
                      ? AppTheme.tintAmber(context)
                      : AppTheme.cardColor(context),
                  onTap: () => _togglePrivacyMode(context, state),
                ),
                const SizedBox(width: HubSpacing.xs),
              ],
              Builder(builder: (ctx) {
                final unread = state.totalUnreadInboxCount;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _HeaderIconPill(
                      tooltip: context.l10n.navInboxTooltip,
                      icon: unread > 0
                          ? Icons.notifications_active_rounded
                          : Icons.notifications_outlined,
                      color: unread > 0 ? accent : AppTheme.ink(context),
                      bgColor: AppTheme.cardColor(context),
                      onTap: () => _openInbox(context),
                    ),
                    if (unread > 0)
                      Positioned(
                        top: -3,
                        right: -3,
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: HubSpacing.xxs, vertical: 1.5),
                            constraints: const BoxConstraints(minWidth: 18),
                            decoration: BoxDecoration(
                              color: AppTheme.loveRose,
                              borderRadius: HubRadius.pillAll,
                              border: Border.all(
                                color: AppTheme.canvasColor(context),
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              unread > 99 ? '99+' : '$unread',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: HubFontSize.caption,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              }),
              const SizedBox(width: HubSpacing.xs),
              Padding(
                padding: const EdgeInsets.only(right: HubSpacing.md),
                child: _HeaderIconPill(
                  tooltip: context.l10n.settingsTitle,
                  icon: Icons.settings_rounded,
                  color: AppTheme.ink(context),
                  bgColor: AppTheme.cardColor(context),
                  onTap: () => _openSettings(context, 0),
                ),
              ),
            ],
          );

    final body = Column(
      children: [
        // Seasonal accent line sits in its own gap so it never presses
        // against the space pill above or the filter chips below.
        if (season.isActive)
          Padding(
            padding: const EdgeInsets.only(top: HubSpacing.xs),
            child: Container(
              height: 2,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: season.heroGradient),
              ),
            ),
          ),
        // Default breathing room between the app bar and each tab's first row.
        const SizedBox(height: HubSpacing.sm),
        if (state.isExploreMode)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
                horizontal: HubSpacing.md, vertical: HubSpacing.xs),
            color: AppTheme.tintEmerald(context),
            child: Row(
              children: [
                Icon(
                  Icons.explore_rounded,
                  size: 15,
                  color: AppTheme.onTintEmerald(context),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: Text(
                    context.l10n.trialBanner,
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.onTintEmerald(context),
                    ),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding:
                        const EdgeInsets.symmetric(horizontal: HubSpacing.sm),
                    minimumSize: const Size(0, 28),
                    textStyle: const TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () async {
                    HubHaptics.selection();
                    await state.exitExploreMode();
                  },
                  child: hubButtonLabel(context.l10n.accountExitTrial),
                ),
              ],
            ),
          ),
        // No banner when privacy mode is on: the eye button in the app bar
        // already switches to a crossed-out eye on a tinted background.
        if (state.cloudSessionExpired && cloud != null)
          _buildSessionExpiredBanner(context, cloud, state),
        if (state.isPreviewingOtherMember)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
                horizontal: HubSpacing.md, vertical: HubSpacing.xs),
            color: AppTheme.tintAmber(context),
            child: Row(
              children: [
                Icon(
                  Icons.visibility_rounded,
                  size: 16,
                  color: AppTheme.onTintAmber(context),
                ),
                const SizedBox(width: HubSpacing.xs),
                Expanded(
                  child: Text(
                    context.l10n.actingAs(state.actingDisplayName),
                    style: TextStyle(
                      fontSize: HubFontSize.caption,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.onTintAmber(context),
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding:
                        const EdgeInsets.symmetric(horizontal: HubSpacing.xs),
                    minimumSize: const Size(0, 28),
                  ),
                  onPressed: () => state.setActingMember(null),
                  child: Text(context.l10n.commonExit),
                ),
              ],
            ),
          ),
        Expanded(
          child: TweenAnimationBuilder<double>(
            key: ValueKey<int>(state.currentTabIndex),
            tween: Tween<double>(begin: 0.88, end: 1.0),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            builder: (context, opacity, child) => Opacity(
              opacity: opacity,
              child: child,
            ),
            child: IndexedStack(
              index: state.currentTabIndex,
              children: [
                TodayScreen(scrollController: _todayScroll),
                CalendarScreen(scrollController: _calendarScroll),
                NotebookHubScreen(scrollController: _notebookScroll),
                SpaceHubScreen(scrollController: _spaceScroll),
              ],
            ),
          ),
        ),
      ],
    );

    return HubAdaptiveScaffold(
      appBar: appBar,
      body: body,
      bottomNavigationBar: isCompact
          ? _RefinedBottomDock(
              currentIndex: state.currentTabIndex,
              onSelected: (idx) => _handleTabSelected(state, idx),
              spaceLabel: state.spaceHubNavLabel,
              spaceIcon: _spaceIcon(state.activeSpace),
              accentColor: accent,
              vertical: false,
            )
          : null,
      compactRail: isMedium
          ? _RefinedBottomDock(
              currentIndex: state.currentTabIndex,
              onSelected: (idx) => _handleTabSelected(state, idx),
              spaceLabel: state.spaceHubNavLabel,
              spaceIcon: _spaceIcon(state.activeSpace),
              accentColor: accent,
              vertical: true,
            )
          : null,
      expandedSidebar: isExpandedOrLarge
          ? _WideNavigationSidebar(
              width: sidebarWidth,
              state: state,
              accentColor: accent,
              spaceIcon: _spaceIcon(state.activeSpace),
              currentIndex: state.currentTabIndex,
              onTabSelected: (idx) => _handleTabSelected(state, idx),
              onOpenSpacePicker: () => _showSpacePicker(context, state),
              onOpenInbox: () => _openInbox(context),
              onOpenSettings: () => _openSettings(context, 0),
              onTogglePrivacy: () => _togglePrivacyMode(context, state),
            )
          : null,
    );
  }
}

/// Logo ở đầu thanh bên màn rộng: đúng cụm logo ở màn bắt đầu (biểu tượng +
/// chữ Gia Ký kèm khẩu hiệu, cùng tỉ lệ), tô dải màu như màn mở app.
class _SidebarBrand extends StatelessWidget {
  const _SidebarBrand();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.l10n.onboardingAppLabel,
      child: ExcludeSemantics(
        child: Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: AppTheme.brandGradient.createShader,
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Tỉ lệ 30 : 26 như màn bắt đầu, phóng to 1,6 lần.
                  Image(
                    image: AssetImage('assets/brand/giaky_mark_white.png'),
                    height: 48,
                    filterQuality: FilterQuality.medium,
                  ),
                  SizedBox(width: 13),
                  Image(
                    image: AssetImage('assets/brand/giaky_wordmark_white.png'),
                    height: 42,
                    filterQuality: FilterQuality.medium,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WideNavigationSidebar extends StatelessWidget {
  final double width;
  final FamilyHubState state;
  final Color accentColor;
  final IconData spaceIcon;
  final int currentIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onOpenSpacePicker;
  final VoidCallback onOpenInbox;
  final VoidCallback onOpenSettings;
  final VoidCallback onTogglePrivacy;

  const _WideNavigationSidebar({
    required this.width,
    required this.state,
    required this.accentColor,
    required this.spaceIcon,
    required this.currentIndex,
    required this.onTabSelected,
    required this.onOpenSpacePicker,
    required this.onOpenInbox,
    required this.onOpenSettings,
    required this.onTogglePrivacy,
  });

  Color _readableAccent(bool dark, Color color) {
    if (!dark) return color;
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness(hsl.lightness.clamp(0.62, 0.78)).toColor();
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final season = state.activeSeasonalTheme;
    final activeFg = _readableAccent(dark, accentColor);
    final unread = state.totalUnreadInboxCount;
    final showPrivacyBtn = state.appSettings.showPrivacyButtonOnAppBar;
    final privacyOn = state.isPrivacyMode;
    final showSosBtn = state.appSettings.showSosButton;
    final items = [
      (
        icon: Icons.wb_sunny_rounded,
        outline: Icons.wb_sunny_outlined,
        label: context.l10n.commonToday,
      ),
      (
        icon: Icons.calendar_month_rounded,
        outline: Icons.calendar_month_outlined,
        label: context.l10n.navCalendar,
      ),
      (
        icon: Icons.auto_stories_rounded,
        outline: Icons.auto_stories_outlined,
        label: context.l10n.navNotebook,
      ),
      (
        icon: spaceIcon,
        outline: spaceIcon,
        label: state.spaceHubNavLabel,
      ),
    ];

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        border: Border(
          right: BorderSide(color: AppTheme.divider(context), width: 0.8),
        ),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                HubSpacing.sm,
                HubSpacing.md,
                HubSpacing.sm,
                HubSpacing.xs,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(
                      HubSpacing.xs,
                      HubSpacing.xxs,
                      HubSpacing.xs,
                      0,
                    ),
                    child: _SidebarBrand(),
                  ),
                  const SizedBox(height: HubSpacing.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: HubSpacing.xxs,
                    ),
                    child: Text(
                      context.l10n.navActiveSpace,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: HubFontSize.caption,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.muted(context),
                      ),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Container(
                    padding: const EdgeInsets.all(HubSpacing.xs),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceSecondary(context),
                      borderRadius: HubRadius.mdAll,
                      border: Border.all(
                        color: season.isActive
                            ? accentColor.withValues(alpha: dark ? 0.35 : 0.25)
                            : AppTheme.border(context),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HubClickable(
                          borderRadius: HubRadius.smAll,
                          onTap: onOpenSpacePicker,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: HubSpacing.xxs,
                              vertical: HubSpacing.xxs,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: accentColor.withValues(
                                      alpha: dark ? 0.22 : 0.14,
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    spaceIcon,
                                    color: activeFg,
                                    size: 16,
                                  ),
                                ),
                                const SizedBox(width: HubSpacing.xs),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        state.spaceTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: HubFontSize.small,
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.ink(context),
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                      Text(
                                        state.activeSpace.shortLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: HubFontSize.caption,
                                          fontWeight: FontWeight.w600,
                                          color: activeFg,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.unfold_more_rounded,
                                  size: 18,
                                  color: AppTheme.muted(context),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: HubSpacing.sm,
                  vertical: HubSpacing.xs,
                ),
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const SizedBox(height: HubSpacing.xxs),
                    _buildNavItem(context, i, items[i], dark, activeFg),
                  ],
                ],
              ),
            ),
            Divider(height: 1, thickness: 0.8, color: AppTheme.divider(context)),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                HubSpacing.sm,
                HubSpacing.xs,
                HubSpacing.sm,
                HubSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: context.l10n.navInboxTooltip,
                    child: HubClickable(
                      borderRadius: HubRadius.smAll,
                      onTap: onOpenInbox,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: HubSpacing.sm,
                          vertical: HubSpacing.xs,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              unread > 0
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_outlined,
                              size: 20,
                              color:
                                  unread > 0 ? activeFg : AppTheme.ink(context),
                            ),
                            const SizedBox(width: HubSpacing.sm),
                            Expanded(
                              child: Text(
                                context.l10n.navInbox,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: HubFontSize.small,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.ink(context),
                                ),
                              ),
                            ),
                            if (unread > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: HubSpacing.xs,
                                  vertical: 2,
                                ),
                                constraints: const BoxConstraints(minWidth: 22),
                                decoration: BoxDecoration(
                                  color: AppTheme.loveRose,
                                  borderRadius: HubRadius.pillAll,
                                ),
                                child: Text(
                                  unread > 99 ? '99+' : '$unread',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: HubFontSize.caption,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: HubSpacing.xxs),
                  Tooltip(
                    message: context.l10n.settingsTitle,
                    child: HubClickable(
                      borderRadius: HubRadius.smAll,
                      onTap: onOpenSettings,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: HubSpacing.sm,
                          vertical: HubSpacing.xs,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.settings_rounded,
                              size: 20,
                              color: AppTheme.ink(context),
                            ),
                            const SizedBox(width: HubSpacing.sm),
                            Expanded(
                              child: Text(
                                context.l10n.settingsTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: HubFontSize.small,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.ink(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (showPrivacyBtn) ...[
                    const SizedBox(height: HubSpacing.xxs),
                    Tooltip(
                      message: privacyOn
                          ? context.l10n.privacyTurnOff
                          : context.l10n.privacyHideAmounts,
                      child: HubClickable(
                        borderRadius: HubRadius.smAll,
                        onTap: onTogglePrivacy,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: HubSpacing.sm,
                            vertical: HubSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: privacyOn
                                ? AppTheme.tintAmber(context)
                                : Colors.transparent,
                            borderRadius: HubRadius.smAll,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                privacyOn
                                    ? Icons.visibility_off_rounded
                                    : Icons.visibility_outlined,
                                size: 20,
                                color: privacyOn
                                    ? AppTheme.onTintAmber(context)
                                    : AppTheme.muted(context),
                              ),
                              const SizedBox(width: HubSpacing.sm),
                              Expanded(
                                child: Text(
                                  privacyOn ? context.l10n.privacyHiding : context.l10n.privacyHideShort,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: HubFontSize.small,
                                    fontWeight: FontWeight.w600,
                                    color: privacyOn
                                        ? AppTheme.onTintAmber(context)
                                        : AppTheme.ink(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (showSosBtn) ...[
                    const SizedBox(height: HubSpacing.xs),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: HubSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          const SosHeaderButton(),
                          const SizedBox(width: HubSpacing.xs),
                          Expanded(
                            child: Text(
                              context.l10n.sosHoldToCall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: HubFontSize.caption,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.muted(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(
    BuildContext context,
    int idx,
    ({IconData icon, IconData outline, String label}) item,
    bool dark,
    Color activeFg,
  ) {
    final active = idx == currentIndex;
    return HubClickable(
      borderRadius: HubRadius.smAll,
      onTap: () => onTabSelected(idx),
      child: AnimatedContainer(
        duration: HubMotion.normal,
        curve: Curves.easeOutCubic,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(
          horizontal: HubSpacing.sm,
          vertical: HubSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: active
              ? accentColor.withValues(alpha: dark ? 0.22 : 0.12)
              : Colors.transparent,
          borderRadius: HubRadius.smAll,
        ),
        child: Row(
          children: [
            Icon(
              active ? item.icon : item.outline,
              size: 22,
              color: active ? activeFg : AppTheme.muted(context),
            ),
            const SizedBox(width: HubSpacing.sm),
            Expanded(
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: HubFontSize.small,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: active ? activeFg : AppTheme.ink(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderIconPill extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final Color color;
  final Color bgColor;
  final VoidCallback onTap;

  const _HeaderIconPill({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.bgColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bgColor,
        shape: const CircleBorder(),
        elevation: 0,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.border(context)),
              boxShadow: dark ? const [] : AppTheme.softShadow,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
        ),
      ),
    );
  }
}

class _RefinedBottomDock extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final String spaceLabel;
  final IconData spaceIcon;
  final Color accentColor;

  const _RefinedBottomDock({
    required this.currentIndex,
    required this.onSelected,
    required this.spaceLabel,
    required this.spaceIcon,
    required this.accentColor,
    this.vertical = false,
  });

  /// Side-rail layout for wide screens.
  final bool vertical;

  Color _readableAccent(bool dark) {
    if (!dark) return accentColor;
    // Lift dark-mode icon/text luminance while preserving space hue
    final hsl = HSLColor.fromColor(accentColor);
    return hsl.withLightness(hsl.lightness.clamp(0.62, 0.78)).toColor();
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final activeFg = _readableAccent(dark);
    final items = [
      (icon: Icons.wb_sunny_rounded, outline: Icons.wb_sunny_outlined, label: context.l10n.commonToday),
      (icon: Icons.calendar_month_rounded, outline: Icons.calendar_month_outlined, label: context.l10n.navCalendar),
      (icon: Icons.auto_stories_rounded, outline: Icons.auto_stories_outlined, label: context.l10n.navNotebook),
      (icon: spaceIcon, outline: spaceIcon, label: spaceLabel),
    ];

    Widget tile(int idx) {
      final item = items[idx];
      final active = idx == currentIndex;
      return InkWell(
        onTap: () => onSelected(idx),
        borderRadius: HubRadius.smAll,
        child: AnimatedContainer(
          duration: HubMotion.normal,
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(vertical: HubSpacing.xs),
          decoration: BoxDecoration(
            color: active
                ? accentColor.withValues(alpha: dark ? 0.22 : 0.12)
                : Colors.transparent,
            borderRadius: HubRadius.smAll,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                active ? item.icon : item.outline,
                size: 24,
                color: active ? activeFg : AppTheme.muted(context),
              ),
              HubGap.xxs,
              Text(
                item.label,
                style: TextStyle(
                  fontSize: vertical ? 13 : HubFontSize.caption,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: active ? activeFg : AppTheme.muted(context),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );
    }

    if (vertical) {
      return Container(
        width: 96,
        decoration: BoxDecoration(
          color: AppTheme.cardColor(context),
          border: Border(
            right: BorderSide(color: AppTheme.divider(context), width: 0.8),
          ),
        ),
        child: SafeArea(
          right: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: HubSpacing.xs,
              vertical: HubSpacing.md,
            ),
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) HubGap.xs,
                  tile(i),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        border: Border(
          top: BorderSide(
            color: AppTheme.divider(context),
            width: 0.8,
          ),
        ),
        boxShadow: dark
            ? const []
            : [
                BoxShadow(
                  color: AppTheme.primaryDeepPine.withValues(alpha: 0.05),
                  blurRadius: 20,
                  offset: const Offset(0, -4),
                ),
              ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: HubSpacing.sm,
            vertical: HubSpacing.xs,
          ),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++) Expanded(child: tile(i)),
            ],
          ),
        ),
      ),
    );
  }
}

class SessionExpiredBanner extends StatelessWidget {
  final CloudServices cloud;
  final FamilyHubState state;

  const SessionExpiredBanner({
    super.key,
    required this.cloud,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final text = Text(
      context.l10n.accountSessionExpired,
      style: TextStyle(
        fontSize: HubFontSize.caption,
        fontWeight: FontWeight.w700,
        color: AppTheme.onTintAmber(context),
      ),
    );
    final button = FilledButton(
      style: FilledButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: HubSpacing.sm),
        minimumSize: const Size(0, 32),
      ),
      onPressed: () => reSignInExpiredSession(context, cloud, state),
      child: hubButtonLabel(context.l10n.accountSignInAgain),
    );
    final scaled =
        MediaQuery.textScalerOf(context).scale(HubFontSize.small) > 18;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: HubSpacing.md,
        vertical: HubSpacing.xs,
      ),
      color: AppTheme.tintAmber(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (scaled && constraints.maxWidth < HubBreakpoints.medium) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.lock_clock_rounded,
                      size: 16,
                      color: AppTheme.onTintAmber(context),
                    ),
                    const SizedBox(width: HubSpacing.xs),
                    Expanded(child: text),
                  ],
                ),
                const SizedBox(height: HubSpacing.xs),
                button,
              ],
            );
          }
          return Row(
            children: [
              Icon(
                Icons.lock_clock_rounded,
                size: 16,
                color: AppTheme.onTintAmber(context),
              ),
              const SizedBox(width: HubSpacing.xs),
              Expanded(child: text),
              const SizedBox(width: HubSpacing.xs),
              button,
            ],
          );
        },
      ),
    );
  }
}

class _HubDesktopScrollBehavior extends MaterialScrollBehavior {
  const _HubDesktopScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final isVertical = details.direction == AxisDirection.down ||
        details.direction == AxisDirection.up;
    final showDesktopBar = kIsWeb ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        MediaQuery.sizeOf(context).width >= HubBreakpoints.expanded;
    if (!isVertical || !showDesktopBar) {
      return child;
    }
    return Scrollbar(
      controller: details.controller,
      thumbVisibility: false,
      interactive: true,
      child: child,
    );
  }
}
