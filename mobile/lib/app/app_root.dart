part of '../main.dart';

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
  // Giữ một đối tượng để khung app không gắn lại lắng nghe mỗi lần dựng lại.
  late final Listenable _rootListenable =
      Listenable.merge([_state, appLanguage]);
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
  Timer? _clockTickTimer;
  String _lastClockMinuteKey = '';
  String _lastClockDayKey = '';

  String _minuteKeyOf(DateTime d) =>
      '${d.year}-${d.month}-${d.day}-${d.hour}-${d.minute}';

  String _dayKeyOf(DateTime d) => '${d.year}-${d.month}-${d.day}';

  void _startClockTicker() {
    _clockTickTimer?.cancel();
    final now = hubNow();
    _lastClockMinuteKey = _minuteKeyOf(now);
    _lastClockDayKey = _dayKeyOf(now);
    _clockTickTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _onClockTick(),
    );
  }

  void _onClockTick() {
    if (!mounted) return;
    final now = hubNow();
    final dayKey = _dayKeyOf(now);
    if (dayKey != _lastClockDayKey) {
      _lastClockDayKey = dayKey;
      unawaited(_state.refreshDeviceAlarmsOnResume(forceDayRefresh: true));
    }
    final key = _minuteKeyOf(now);
    if (key == _lastClockMinuteKey) return;
    _lastClockMinuteKey = key;
    _state.refreshClockDependentViews();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastBoundFamilyId = _state.cloudFamilyId;
    _lastBoundClanId = _state.cloudClanId;
    _state.addListener(_onStateChangedForPush);
    _state.addListener(_onStateChangedForMedia);
    _state.onAppSettingsChanged = _onStateChangedForPush;
    appLanguage.addListener(_onLanguageChanged);
    _startClockTicker();
    unawaited(
      _state.alarmService
          .initialize(onNotificationTap: _handleLocalNotificationTap)
          // Máy đổi múi giờ từ lần mở trước: đặt lại các nhắc theo giờ mới.
          .then((_) => _state.syncAlarmTimeZone()),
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
          !_state.isExploreMode &&
          (!_state.needsOnboarding || _state.isAnyCloudBound)) {
        final expectedUid = _state.authAccount.cloudUid;
        final hasLockedUid =
            (_state.isAnyCloudBound || !_state.needsOnboarding) &&
            expectedUid != null &&
            expectedUid.isNotEmpty;
        if (hasLockedUid && current.uid != expectedUid) {
          _state.setCloudSessionExpired(true);
          _state.lockSecurityNow();
        } else {
          _state.syncFromFirebaseUser(current);
          _attachWebSession(cloud, current);
          if (_state.isCloudBound) {
            unawaited(cloud.family.refreshKnownFamilies(current));
          }
        }
      }
      _authSub = cloud.auth.userChanges.listen((user) {
        if (!mounted || _state.isExploreMode) return;
        if (user != null) {
          final expectedUid = _state.authAccount.cloudUid;
          final hasLockedUid =
              (_state.isAnyCloudBound || !_state.needsOnboarding) &&
              expectedUid != null &&
              expectedUid.isNotEmpty;
          if (hasLockedUid && user.uid != expectedUid) {
            _state.setCloudSessionExpired(true);
            _state.lockSecurityNow();
            final webSessions = cloud.webSessions;
            if (webSessions != null) unawaited(webSessions.detach());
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
          _attachWebSession(cloud, user);
          if (_state.isAnyCloudBound && _state.cloudSessionExpired) {
            _state.setCloudSessionExpired(false);
            unawaited(_resumeSync());
          } else {
            if (hasLockedUid && _state.cloudSessionExpired) {
              _state.setCloudSessionExpired(false);
            }
            unawaited(_resumeVaultSync(cloud));
            unawaited(_resumePersonalSync(cloud));
          }
        } else {
          final webSessions = cloud.webSessions;
          if (webSessions != null) unawaited(webSessions.detach());
          _state.lockSecurityNow();
          final expectedUid = _state.authAccount.cloudUid;
          final hasLockedUid =
              (_state.isAnyCloudBound || !_state.needsOnboarding) &&
              expectedUid != null &&
              expectedUid.isNotEmpty;
          if (_state.isAnyCloudBound || hasLockedUid) {
            _state.setCloudSessionExpired(true);
          }
          if (_state.isAnyCloudBound) {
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

  /// Bản web: gắn vào dòng "máy đăng nhập web" của mình (DEC-039).
  void _attachWebSession(CloudServices cloud, AuthUser user) {
    final webSessions = cloud.webSessions;
    if (webSessions == null || !isWebBuild) return;
    unawaited(webSessions.attach(
      user,
      onKicked: (reason) => unawaited(_onWebSessionKicked(cloud, reason)),
    ));
  }

  /// Máy web này bị đăng xuất từ điện thoại hoặc lâu không dùng: dọn máy,
  /// về trang đăng nhập và báo lý do.
  Future<void> _onWebSessionKicked(
    CloudServices cloud,
    WebSessionKick reason,
  ) async {
    final l10n = appL10n;
    final text = reason == WebSessionKick.idle
        ? l10n.webSessionsKickedIdle
        : l10n.webSessionsKickedRemote;
    try {
      await cloud.signOutAndClear();
    } catch (_) {}
    _navKey.currentState?.popUntil((r) => r.isFirst);
    try {
      await cloud.auth.signOut();
    } catch (_) {}
    final ctx = _navKey.currentContext;
    if (ctx != null && ctx.mounted) {
      showHubSnackBar(ctx, text, duration: const Duration(seconds: 8));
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
    if ((_state.isAnyCloudBound || !_state.needsOnboarding) &&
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
    if ((_state.isAnyCloudBound || !_state.needsOnboarding) &&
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
    if (!mounted ||
        _state.needsOnboarding ||
        _state.isExploreMode ||
        _state.cloudSessionExpired) {
      return;
    }
    final link = NotificationDeepLink.fromPayloadMap(msg);
    if (link.type.isEmpty) return;
    if (!NotificationDeepLinkRouter.matchesBoundSpaces(_state, link)) return;

    final rawMsgId = msg['messageId'] is String
        ? (msg['messageId'] as String).trim()
        : '';
    final dedupKey = link.type == 'sos' && link.alertId.isNotEmpty
        ? 'sos:${link.alertId}'
        : (rawMsgId.isNotEmpty ? 'msg:$rawMsgId' : '');
    if (dedupKey.isNotEmpty) {
      if (_seenForegroundIds.contains(dedupKey)) return;
      while (_seenForegroundIds.length >= 64) {
        _seenForegroundIds.remove(_seenForegroundIds.first);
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
    final id = FamilyHubState.foregroundPushNotificationId(seed);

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

  /// Đổi ngôn ngữ: báo máy chủ để thông báo đẩy theo ngôn ngữ mới, đặt lại
  /// các nhắc trên máy để chữ nhắc cũng đổi theo.
  void _onLanguageChanged() {
    _state.invalidateLanguageCaches();
    unawaited(_syncPushIfReady(widget.cloud));
    unawaited(_state.refreshDeviceAlarms());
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
    final user = cloud!.auth.currentUser;
    if (user == null || user.uid.isEmpty) return;
    final expectedUid = _state.authAccount.cloudUid;
    if (expectedUid != null &&
        expectedUid.isNotEmpty &&
        user.uid != expectedUid) {
      return;
    }
    final uid = user.uid;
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
    final latestUser = cloud.auth.currentUser;
    final latestExpectedUid = _state.authAccount.cloudUid;
    if (latestUser == null ||
        latestUser.uid.isEmpty ||
        (latestExpectedUid != null &&
            latestExpectedUid.isNotEmpty &&
            latestUser.uid != latestExpectedUid)) {
      return;
    }
    final latestUid = latestUser.uid;
    if (!force &&
        _lastSyncedPushUid == latestUid &&
        _lastSyncedPushPrefs == latestPrefs) {
      return;
    }
    final ok = await push.syncIfPermitted(
      uid: latestUid,
      settings: latestSettings,
    );
    if (ok &&
        mounted &&
        !_state.cloudSessionExpired &&
        !_state.isExploreMode) {
      _lastSyncedPushUid = latestUid;
      _lastSyncedPushPrefs = latestPrefs;
    }
  }

  Future<void> _verifyCloudSession(CloudServices cloud) async {
    final expectedUid =
        cloud.auth.currentUser?.uid ?? _state.authAccount.cloudUid;
    final valid = await cloud.auth.verifySession();
    if (!mounted) return;
    final currentUid =
        cloud.auth.currentUser?.uid ?? _state.authAccount.cloudUid;
    if (expectedUid != null &&
        currentUid != null &&
        currentUid != expectedUid) {
      return;
    }
    if (!valid) {
      final hasLockedUid =
          (_state.isAnyCloudBound || !_state.needsOnboarding) &&
          (_state.authAccount.cloudUid ?? '').isNotEmpty;
      if (_state.isAnyCloudBound || hasLockedUid) {
        _state.setCloudSessionExpired(true);
        _state.lockSecurityNow();
        await cloud.sync.stop();
        await cloud.clanSync?.stop();
        await cloud.personalSync?.stop();
        await cloud.vaultSync?.stop();
      }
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
    if (prevFid != null &&
        prevFid.isNotEmpty &&
        (nextFid == null || nextFid.isEmpty)) {
      unawaited(media.clearLocalCacheForSpace('family', prevFid));
    }
    if (prevCid != null &&
        prevCid.isNotEmpty &&
        (nextCid == null || nextCid.isEmpty)) {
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
          if (!mounted ||
              _state.isExploreMode ||
              _state.cloudSessionExpired) {
            return;
          }
          final AppSpace space;
          if (task.spaceScope == 'clan') {
            if (!_state.isClanCloudBound ||
                _state.cloudClanId != task.spaceId) {
              return;
            }
            space = AppSpace.clan;
          } else if (task.spaceScope == 'family') {
            if (!_state.isCloudBound ||
                _state.cloudFamilyId != task.spaceId) {
              return;
            }
            space = AppSpace.family;
          } else {
            return;
          }
          _state.replaceMediaRef(
            toLocalCacheRef(task.mediaId),
            storageRef,
            onlySpace: space,
            onlyRecordId: task.recordId == 'self' ? null : task.recordId,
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
      final now = hubNow();
      _lastClockMinuteKey = _minuteKeyOf(now);
      _lastClockDayKey = _dayKeyOf(now);
      _state.refreshClockDependentViews();
      _startClockTicker();
      unawaited(
        _state
            .refreshDeviceAlarmsOnResume()
            .then((_) => _state.syncAlarmTimeZone()),
      );
      unawaited(_state.refreshLocationIfStale());
      unawaited(_syncPushIfReady(widget.cloud, force: true));
      _flushMediaIfReady(widget.cloud);
      final cloud = widget.cloud;
      final vaultUid = _eligibleVaultSyncUid(cloud);
      if (vaultUid != null && cloud?.vaultSync != null) {
        unawaited(cloud!.vaultSync!.syncIfReady(uid: vaultUid));
      }
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _clockTickTimer?.cancel();
      _clockTickTimer = null;
      unawaited(_state.flushPersistence());
      if (_state.appSettings.autoLockMinutes == 0 ||
          !_state.isSecuritySessionUnlocked) {
        _state.lockSecurityNow();
      }
    }
  }

  @override
  void dispose() {
    _clockTickTimer?.cancel();
    _clockTickTimer = null;
    appLanguage.removeListener(_onLanguageChanged);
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
    final personalSync = widget.cloud?.personalSync;
    if (personalSync != null) unawaited(personalSync.stop());
    final push = widget.cloud?.push;
    if (push != null) unawaited(push.dispose());
    final webSessions = widget.cloud?.webSessions;
    if (webSessions != null) unawaited(webSessions.detach());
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
        animation: _rootListenable,
        builder: (context, _) {
          final language = appLanguage.value;
          final textScale = _state.appSettings.textScale;
          final season = _state.activeSeasonalTheme;
          return MaterialApp(
            navigatorKey: _navKey,
            title: 'Gia Ký', // l10n-ignore: brand name
            debugShowCheckedModeBanner: false,
            // Theo máy: để trống để app đổi theo máy ngay khi máy đổi ngôn ngữ.
            locale: language == AppLanguage.system
                ? null
                : resolveAppLocale(language, const []),
            localeListResolutionCallback: (locales, _) =>
                resolveAppLocale(AppLanguage.system, locales ?? const []),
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
    // Trên điện thoại và máy tính bảng, danh sách không tự đặt controller sẽ
    // dùng chung controller chính của màn. Khi màn rộng chia hai cột, hai danh
    // sách cùng bám một controller: thanh cuộn kéo được sẽ lỗi khi kéo. Những
    // danh sách đó chỉ hiện thanh cuộn để nhìn, không kéo.
    if (_usesSharedPrimary(context, details.controller)) {
      return Scrollbar(thumbVisibility: false, interactive: false, child: child);
    }
    return Scrollbar(
      controller: details.controller,
      thumbVisibility: false,
      interactive: true,
      child: child,
    );
  }

  static bool _usesSharedPrimary(
    BuildContext context,
    ScrollController? controller,
  ) {
    if (controller == null) return false;
    var shared = false;
    context.visitAncestorElements((element) {
      final widget = element.widget;
      if (widget is PrimaryScrollController && widget.controller != null) {
        shared = identical(widget.controller, controller);
        return false;
      }
      return true;
    });
    return shared;
  }
}
