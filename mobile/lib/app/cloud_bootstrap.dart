part of '../main.dart';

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
  WebSessionApi? webSessionApi,
  bool? webSessionsIsWeb,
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
  final familyServiceRemote = remoteFactory(deviceId);
  final clanServiceRemote = remoteFactory(deviceId);
  final vaultRemote = remoteFactory(deviceId);
  final auxRemote = remoteFactory(deviceId);
  final resolvedPush = push ??
      (pushAdapter != null
          ? PushTokenService(
              adapter: pushAdapter,
              remote: auxRemote,
              deviceId: deviceId,
              currentUid: () => state.authAccount.cloudUid,
              currentSettings: () => state.appSettings,
              isExploreMode: () => state.isExploreMode,
            )
          : null);
  final resolvedSosAlerts = sosAlerts ??
      SosAlertService(
        remote: auxRemote,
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
        remote: vaultRemote,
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
        remote: familyServiceRemote,
        storageBackend: memStorage,
        deviceId: deviceId,
      );
  final resolvedClanMembership = membershipClient ??
      MemorySpaceMembershipClient(
        remote: clanServiceRemote,
        storageBackend: memStorage,
        deviceId: deviceId,
      );
  // Kho riêng cho máy đăng nhập web: lỗi ghi muộn ở đây không làm bộ đồng
  // bộ nhà báo lỗi.
  final webSessionRemote = remoteFactory(deviceId);
  return CloudServices(
    auth: auth,
    family: CloudFamilyService(
      remote: familyServiceRemote,
      state: state,
      sync: sync,
      inviteClient: inviteClient,
      membershipClient: resolvedFamilyMembership,
    ),
    sync: sync,
    clan: CloudClanService(
      remote: clanServiceRemote,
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
    webSessions: WebSessionService(
      remote: webSessionRemote,
      store: syncStore,
      deviceId: deviceId,
      api: webSessionApi ??
          MemoryWebSessionApi(
            remote: webSessionRemote,
            uid: () => state.authAccount.cloudUid ?? auth.currentUser?.uid,
          ),
      isWeb: webSessionsIsWeb ?? isWebBuild,
    ),
    usageLimits: UsageLimitsService(
      remote: auxRemote,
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
    webSessionApi: CloudFunctionsWebSessionApi(),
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
