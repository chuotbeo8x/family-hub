import 'dart:async';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/auth/firebase_auth_service.dart';
import 'package:family_hub/core/cloud/app_update_policy.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/usage_limits.dart';
import 'package:family_hub/core/cloud/web_login_client.dart';
import 'package:family_hub/core/cloud/web_session_service.dart';
import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/notifications/local_alarm_service_io.dart';
import 'package:family_hub/core/notifications/notification_deep_link.dart';
import 'package:family_hub/core/notifications/push_token_service.dart';
import 'package:family_hub/core/platform/platform_capabilities.dart';
import 'package:family_hub/core/security/vault_crypto_v2.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/app_update_gate.dart';
import 'package:family_hub/core/widgets/qr_scan_screen.dart';
import 'package:family_hub/features/inbox/presentation/conversation_screens.dart';
import 'package:family_hub/features/onboarding/presentation/web_qr_login.dart';
import 'package:family_hub/features/settings/presentation/web_devices_screen.dart';
import 'package:family_hub/main.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

Future<void> _settle(WidgetTester t, {bool Function()? until}) async {
  for (var i = 0; i < 40 && !(until?.call() ?? false); i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 40));
  }
  await t.pumpAndSettle();
}

Future<T> _awaitWidget<T>(WidgetTester t, Future<T> future) async {
  var done = false;
  late T result;
  Object? error;
  StackTrace? trace;
  future.then((v) {
    result = v;
    done = true;
  }, onError: (Object e, StackTrace st) {
    error = e;
    trace = st;
    done = true;
  });
  await _settle(t, until: () => done);
  if (!done) fail('Timed out awaiting widget future');
  if (error != null) Error.throwWithStackTrace(error!, trace ?? StackTrace.current);
  return result;
}

class _RemoteFaultControl {
  bool failApply = false;
}

class _FailingApplyRemote implements RemoteStore {
  _FailingApplyRemote(this._inner, {_RemoteFaultControl? fault})
      : _fault = fault;

  final MemoryRemoteStore _inner;
  final _RemoteFaultControl? _fault;
  bool failApply = false;
  Completer<Map<String, Map<String, dynamic>>>? pendingFetchAll;

  @override
  Future<void> apply(List<RemoteOp> ops, {required String deviceId}) async {
    if (failApply || (_fault?.failApply ?? false)) {
      throw const RemoteOfflineException();
    }
    await _inner.apply(ops, deviceId: deviceId);
  }

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) async {
    final pending = pendingFetchAll;
    if (pending != null) {
      return pending.future;
    }
    return _inner.fetchAll(
      collectionPath,
      serverOnly: serverOnly,
      filter: filter,
    );
  }

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) =>
      _inner.getDoc(collectionPath, id);

  @override
  Stream<List<RemoteChange>> watch(
    String collectionPath, {
    QueryFilter? filter,
  }) =>
      _inner.watch(collectionPath, filter: filter);
}

class _ControllableWebSessionApi implements WebSessionApi {
  _ControllableWebSessionApi(this.inner);

  final MemoryWebSessionApi inner;
  Completer<String>? nextRegisterBlocker;
  bool throwOnSignOutAll = false;
  String? lastRegisteredId;

  @override
  Future<String> register(WebSessionMethod method) async {
    final blocker = nextRegisterBlocker;
    if (blocker != null) {
      nextRegisterBlocker = null;
      final id = await blocker.future;
      lastRegisteredId = id;
      final uid = inner.uid();
      if (uid != null && uid.isNotEmpty) {
        final now = DateTime.now().toUtc().toIso8601String();
        await inner.remote.apply([
          UpsertOp('users/$uid/webSessions', id, {
            'browser': inner.browser,
            'os': inner.os,
            'method': method.name,
            'createdAtIso': now,
            'lastSeenIso': now,
          }),
        ], deviceId: 'api');
      }
      return id;
    }
    final id = await inner.register(method);
    lastRegisteredId = id;
    return id;
  }

  @override
  Future<String> signOutAll() async {
    if (throwOnSignOutAll) {
      throw const WebSessionFailure('Không thể đăng xuất tất cả.');
    }
    return inner.signOutAll();
  }
}

class _ThrowingCustomTokenAuth extends FakeAuthService {
  Object? nextCustomTokenError;

  @override
  Future<AuthUser> signInWithCustomToken(String token) async {
    final err = nextCustomTokenError;
    if (err != null) throw err;
    return super.signInWithCustomToken(token);
  }
}

class _CustomWebLoginClient implements WebLoginClient {
  Future<bool> Function()? onQrLoginOnly;
  Future<WebLoginSession> Function()? onStart;
  Future<WebLoginClaim> Function(WebLoginSession s)? onClaim;
  Future<WebLoginPeek> Function(String id)? onPeek;
  Future<WebLoginStatus> Function(String id)? onApprove;

  @override
  Future<bool> qrLoginOnly() =>
      onQrLoginOnly != null ? onQrLoginOnly!() : Future.value(true);

  @override
  Future<WebLoginSession> start() => onStart!();

  @override
  Future<WebLoginClaim> claim(WebLoginSession session) => onClaim!(session);

  @override
  Future<WebLoginPeek> peek(String id) =>
      onPeek != null
          ? onPeek!(id)
          : Future.value(const WebLoginPeek(WebLoginStatus.pending));

  @override
  Future<WebLoginStatus> approve(String id) =>
      onApprove != null
          ? onApprove!(id)
          : Future.value(WebLoginStatus.approved);
}

class _StreamMobileScannerController extends Fake
    implements MobileScannerController {
  _StreamMobileScannerController()
      : _notifier = ValueNotifier<MobileScannerState>(
          const MobileScannerState.uninitialized(),
        ),
        _barcodes = StreamController<BarcodeCapture>.broadcast();

  final ValueNotifier<MobileScannerState> _notifier;
  final StreamController<BarcodeCapture> _barcodes;

  void emitCapture(BarcodeCapture capture) {
    if (!_barcodes.isClosed) _barcodes.add(capture);
  }

  @override
  MobileScannerState get value => _notifier.value;

  @override
  void addListener(VoidCallback listener) => _notifier.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _notifier.removeListener(listener);

  @override
  bool get autoStart => false;

  @override
  Stream<BarcodeCapture> get barcodes => _barcodes.stream;

  @override
  void attach() {}

  @override
  Future<void> start({
    CameraFacing? cameraDirection,
    CameraLensType? cameraLensType,
  }) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> toggleTorch() async {}

  @override
  Future<void> dispose() async {
    await _barcodes.close();
    _notifier.dispose();
  }
}

class _InitTrackingGoogleSignInPlatform extends GoogleSignInPlatform {
  int initCalls = 0;
  int signOutCalls = 0;
  Completer<void>? nextInitCompleter;
  bool failNextInit = false;

  @override
  Future<void> init(InitParameters params) async {
    initCalls++;
    if (failNextInit) {
      failNextInit = false;
      throw PlatformException(code: 'init_failed', message: 'boom');
    }
    final c = nextInitCompleter;
    if (c != null) {
      await c.future;
    }
  }

  @override
  Future<void> signOut(SignOutParams params) async {
    signOutCalls++;
  }

  @override
  Future<AuthenticationResults?> attemptLightweightAuthentication(
    AttemptLightweightAuthenticationParameters params,
  ) =>
      throw UnimplementedError();

  @override
  bool supportsAuthenticate() => false;

  @override
  Future<AuthenticationResults> authenticate(AuthenticateParameters params) =>
      throw UnimplementedError();

  @override
  bool authorizationRequiresUserInteraction() => false;

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
    ClientAuthorizationTokensForScopesParameters params,
  ) =>
      throw UnimplementedError();

  @override
  Future<ServerAuthorizationTokenData?> serverAuthorizationTokensForScopes(
    ServerAuthorizationTokensForScopesParameters params,
  ) =>
      throw UnimplementedError();

  @override
  Future<void> disconnect(DisconnectParams params) => throw UnimplementedError();
}

class _PlatformExceptionFirebaseAuth extends Fake implements fb.FirebaseAuth {
  @override
  fb.User? get currentUser => null;

  @override
  Stream<fb.User?> userChanges() => const Stream<fb.User?>.empty();

  @override
  Future<void> sendPasswordResetEmail({
    required String email,
    fb.ActionCodeSettings? actionCodeSettings,
  }) async {
    throw PlatformException(code: 'internal', message: 'platform reset fail');
  }
}

Future<({
  FamilyHubState state,
  CloudServices cloud,
  MemoryBackend backend,
  MemoryPushMessagingAdapter pushAdapter,
  MockLocalAlarmService alarms,
  FakeAuthService auth,
  _FailingApplyRemote spyRemote,
  _RemoteFaultControl fault,
})> _setupAppDevice(
  WidgetTester t, {
  bool bindFamily = true,
  bool initialPushPermission = true,
  FakeAuthService? authOverride,
  bool withWebSessions = false,
}) async {
  final backend = MemoryBackend();
  final appStore = MemoryKeyValueStore();
  final syncStore = MemoryKeyValueStore();
  final auth = authOverride ??
      FakeAuthService(fakeGoogleEmail: 'an@example.com', fakeGoogleName: 'An');
  final pushAdapter =
      MemoryPushMessagingAdapter(initialPermission: initialPushPermission);
  final alarms = MockLocalAlarmService();
  final state = FamilyHubState(storage: appStore, alarmService: alarms);
  final fault = _RemoteFaultControl();
  late _FailingApplyRemote spyRemote;

  final baseCloud = await _awaitWidget(
    t,
    buildCloudServicesWith(
      state: state,
      appStore: appStore,
      syncStore: syncStore,
      auth: auth,
      remoteFactory: (id) {
        spyRemote = _FailingApplyRemote(
          MemoryRemoteStore.client(backend, id),
          fault: fault,
        );
        return spyRemote;
      },
      pushAdapter: pushAdapter,
    ),
  );

  final webSessions = withWebSessions
      ? WebSessionService(
          remote: spyRemote,
          store: syncStore,
          deviceId: 'web_dev_1',
          api: MemoryWebSessionApi(
            remote: spyRemote,
            uid: () => auth.currentUser?.uid,
          ),
          isWeb: true,
        )
      : baseCloud.webSessions;

  final cloud = CloudServices(
    auth: baseCloud.auth,
    family: baseCloud.family,
    sync: baseCloud.sync,
    clan: baseCloud.clan,
    clanSync: baseCloud.clanSync,
    personalSync: baseCloud.personalSync,
    inviteClient: baseCloud.inviteClient,
    membershipClient: baseCloud.membershipClient,
    push: baseCloud.push,
    sosAlerts: baseCloud.sosAlerts,
    media: baseCloud.media,
    vaultSync: baseCloud.vaultSync,
    webLogin: baseCloud.webLogin,
    webSessions: webSessions,
    usageLimits: baseCloud.usageLimits,
  );

  final user = await _awaitWidget(t, auth.signInWithGoogle());
  state.completeOnboardingCreateNew(
    fullName: 'Nguyễn An',
    familyName: 'Nhà An',
  );
  if (bindFamily) {
    await _awaitWidget(t, cloud.family.createFamily(user));
  } else {
    state.syncFromFirebaseUser(user);
  }
  await _awaitWidget(t, cloud.sync.stop());
  await _awaitWidget(t, cloud.clanSync?.stop() ?? Future<void>.value());

  addTearDown(() async {
    await _awaitWidget(t, webSessions?.detach() ?? Future<void>.value());
    await _awaitWidget(t, cloud.push?.dispose() ?? Future<void>.value());
    await _awaitWidget(t, cloud.clanSync?.stop() ?? Future<void>.value());
    await _awaitWidget(t, cloud.personalSync?.stop() ?? Future<void>.value());
    await _awaitWidget(t, cloud.sync.stop());
    await _awaitWidget(t, pushAdapter.dispose());
    state.dispose();
  });

  return (
    state: state,
    cloud: cloud,
    backend: backend,
    pushAdapter: pushAdapter,
    alarms: alarms,
    auth: auth,
    spyRemote: spyRemote,
    fault: fault,
  );
}

void main() {
  tearDown(() {
    PlatformCapabilities.debugOverrideIsWeb = null;
  });

  group('Wave 12B Group 1: NotificationDeepLinkRouter', () {
    testWidgets(
      'matchesBoundSpaces rejects foreign family/clan IDs; open() guards clan fallback, scholarship, and web vault',
      (t) async {
        final setup = await _setupAppDevice(t, bindFamily: true);
        final state = setup.state;
        final fid = state.cloudFamilyId!;

        expect(
          NotificationDeepLinkRouter.matchesBoundSpaces(
            state,
            const NotificationDeepLink(
              type: 'task',
              space: 'family',
              familyId: 'foreign_family',
            ),
          ),
          isFalse,
        );
        expect(
          NotificationDeepLinkRouter.matchesBoundSpaces(
            state,
            const NotificationDeepLink(
              type: 'sos',
              space: 'family',
              familyId: 'foreign_family',
            ),
          ),
          isTrue,
        );
        expect(
          NotificationDeepLinkRouter.matchesBoundSpaces(
            state,
            NotificationDeepLink(
              type: 'task',
              space: 'family',
              familyId: fid,
            ),
          ),
          isTrue,
        );

        late BuildContext navCtx;
        await t.pumpWidget(
          FamilyHubScope(
            state: state,
            child: CloudScope(
              services: setup.cloud,
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                home: Builder(
                  builder: (ctx) {
                    navCtx = ctx;
                    return const Scaffold(body: SizedBox());
                  },
                ),
              ),
            ),
          ),
        );
        await _settle(t);

        // Foreign family link is rejected cleanly.
        expect(
          await _awaitWidget(
            t,
            NotificationDeepLinkRouter.open(
              navCtx,
              state,
              setup.cloud,
              const NotificationDeepLink(
                type: 'task',
                space: 'family',
                familyId: 'other_fam',
                targetId: 't1',
              ),
            ),
          ),
          isFalse,
        );

        // Scholarship without clan returns false.
        expect(state.hasClan, isFalse);
        expect(
          await _awaitWidget(
            t,
            NotificationDeepLinkRouter.open(
              navCtx,
              state,
              setup.cloud,
              const NotificationDeepLink(
                type: 'scholarship',
                space: 'clan',
              ),
            ),
          ),
          isFalse,
        );

        // Clan broadcast message without clan falls back to familyChat.
        final msgOpened = await _awaitWidget(
          t,
          NotificationDeepLinkRouter.open(
            navCtx,
            state,
            setup.cloud,
            const NotificationDeepLink(
              type: 'message',
              space: 'clan',
              targetId: 'clanBroadcast',
            ),
          ),
        );
        expect(msgOpened, isTrue);
        await _settle(t);
        expect(find.byType(ConversationScreen), findsOneWidget);
        expect(
          t.widget<ConversationScreen>(find.byType(ConversationScreen)).conversationKey,
          MessageChannelType.familyChat.name,
        );
        Navigator.of(navCtx).pop();
        await _settle(t);

        // Vault link on Web shows phone-only Option A notice without unlock UI.
        PlatformCapabilities.debugOverrideIsWeb = true;
        state.toggleSeniorMode(true);
        expect(
          await _awaitWidget(
            t,
            NotificationDeepLinkRouter.open(
              navCtx,
              state,
              setup.cloud,
              const NotificationDeepLink(
                type: 'vault',
                space: 'personal',
                targetId: 'v1',
              ),
            ),
          ),
          isTrue,
        );
        await _settle(t);
        expect(find.text(PlatformCapabilities.vaultWebOnlyMessage), findsOneWidget);
        Navigator.of(navCtx).pop();
        await _settle(t);
        state.toggleSeniorMode(false);

        // On mobile, vault link respects space ('family') rather than hardcoding personal.
        PlatformCapabilities.debugOverrideIsWeb = false;
        expect(
          await _awaitWidget(
            t,
            NotificationDeepLinkRouter.open(
              navCtx,
              state,
              setup.cloud,
              const NotificationDeepLink(
                type: 'vault',
                space: 'family',
                targetId: 'v1',
              ),
            ),
          ),
          isTrue,
        );
        expect(state.activeSpace, AppSpace.family);
        await t.pumpWidget(const SizedBox.shrink());
        await _settle(t);
      },
    );
  });

  group('Wave 12B Group 2: AppRoot push, session lock, and dispose guards', () {
    testWidgets(
      'foreground push filters bound family/expired session and uses FIFO 64 dedup eviction',
      (t) async {
        final setup = await _setupAppDevice(t, bindFamily: true);
        final fid = setup.state.cloudFamilyId!;
        await t.pumpWidget(
          FamilyHubApp(initialState: setup.state, cloud: setup.cloud),
        );
        await _settle(t);

        // Foreign family push is ignored.
        setup.pushAdapter.emitForegroundMessage({
          'messageId': 'm_foreign',
          'title': 'Sai nhà',
          'body': 'Không được hiện',
          'type': 'task',
          'space': 'family',
          'familyId': 'wrong_fid',
        });
        await _settle(t);
        expect(setup.alarms.instantDispatches, isEmpty);

        // Expired session suppresses foreground push.
        setup.state.setCloudSessionExpired(true);
        setup.pushAdapter.emitForegroundMessage({
          'messageId': 'm_expired',
          'title': 'Hết phiên',
          'body': 'Không hiện',
          'type': 'task',
          'space': 'family',
          'familyId': fid,
        });
        await _settle(t);
        expect(setup.alarms.instantDispatches, isEmpty);

        // Restore session and verify FIFO eviction after 64 IDs.
        setup.state.setCloudSessionExpired(false);
        for (var i = 0; i < 65; i++) {
          setup.pushAdapter.emitForegroundMessage({
            'messageId': 'fg_$i',
            'title': 'Việc $i',
            'body': 'Nội dung $i',
            'type': 'task',
            'space': 'family',
            'familyId': fid,
          });
        }
        await _settle(t);
        expect(setup.alarms.instantDispatches.length, 65);

        // fg_64 is still inside the 64-entry FIFO cache -> deduped.
        setup.pushAdapter.emitForegroundMessage({
          'messageId': 'fg_64',
          'title': 'Việc 64',
          'body': 'Nội dung 64',
          'type': 'task',
          'space': 'family',
          'familyId': fid,
        });
        await _settle(t);
        expect(setup.alarms.instantDispatches.length, 65);

        // fg_0 was evicted when fg_64 arrived -> dispatches again.
        setup.pushAdapter.emitForegroundMessage({
          'messageId': 'fg_0',
          'title': 'Việc 0',
          'body': 'Nội dung 0',
          'type': 'task',
          'space': 'family',
          'familyId': fid,
        });
        await _settle(t);
        expect(setup.alarms.instantDispatches.length, 66);
        await t.pumpWidget(const SizedBox.shrink());
        await _settle(t);
      },
    );

    testWidgets(
      'push sync retries after failure without poisoning cached prefs',
      (t) async {
        final setup = await _setupAppDevice(t, bindFamily: true);
        final uid = setup.auth.currentUser!.uid;
        final devId = setup.cloud.sync.deviceId;
        final devicesPath = 'users/$uid/devices';

        await t.pumpWidget(
          FamilyHubApp(initialState: setup.state, cloud: setup.cloud),
        );
        await _settle(t);
        final initialDoc =
            await _awaitWidget(t, setup.spyRemote.getDoc(devicesPath, devId));
        expect(initialDoc?['notifyTasks'], isTrue);

        // Fail remote write while flipping notifyTasks -> remote remains true.
        setup.fault.failApply = true;
        setup.state.updateAppSettings(
          setup.state.appSettings.copyWith(notifyTasks: false),
        );
        await _settle(t);
        final stillOld =
            await _awaitWidget(t, setup.spyRemote.getDoc(devicesPath, devId));
        expect(stillOld?['notifyTasks'], isTrue);

        // Recover network and nudge non-push field (autoLockMinutes) -> retries notifyTasks: false!
        setup.fault.failApply = false;
        setup.state.updateAppSettings(
          setup.state.appSettings.copyWith(autoLockMinutes: 5),
        );
        await _settle(t);
        final updatedDoc =
            await _awaitWidget(t, setup.spyRemote.getDoc(devicesPath, devId));
        expect(updatedDoc?['notifyTasks'], isFalse);

        await t.pumpWidget(const SizedBox.shrink());
        await _settle(t);
      },
    );

    testWidgets(
      'solo locked-UID signOut and _verifyCloudSession failure lock security, and dispose detaches webSessions',
      (t) async {
        final setup = await _setupAppDevice(
          t,
          bindFamily: false,
          withWebSessions: true,
        );
        await t.pumpWidget(
          FamilyHubApp(initialState: setup.state, cloud: setup.cloud),
        );
        await _settle(t);

        setup.state.updateAppSettings(
          setup.state.appSettings.copyWith(autoLockMinutes: 5),
        );
        await _settle(t);
        setup.state.markSecurityUnlocked();
        expect(setup.state.isSecuritySessionUnlocked, isTrue);
        final epochBefore = setup.state.securityLockEpoch;

        await _awaitWidget(
          t,
          setup.cloud.webSessions!.attach(
            setup.auth.currentUser!,
            onKicked: (_) {},
          ),
        );
        expect(setup.cloud.webSessions!.currentSessionId, isNotNull);

        // Solo post-onboarding locked UID losing auth triggers expiry, lockSecurityNow, and webSession detach.
        await _awaitWidget(t, setup.auth.signOut());
        await _settle(t);

        expect(setup.state.cloudSessionExpired, isTrue);
        expect(setup.state.isSecuritySessionUnlocked, isFalse);
        expect(setup.state.securityLockEpoch, greaterThan(epochBefore));
        expect(setup.cloud.webSessions!.currentSessionId, isNull);

        // Re-sign in and attach a web session, then dispose FamilyHubApp -> dispose detaches webSessions.
        final userAgain = await _awaitWidget(t, setup.auth.signInWithGoogle());
        await _settle(t);
        await _awaitWidget(
          t,
          setup.cloud.webSessions!.attach(userAgain, onKicked: (_) {}),
        );
        expect(setup.cloud.webSessions!.currentSessionId, isNotNull);

        await t.pumpWidget(const SizedBox.shrink());
        await _settle(t);
        expect(setup.cloud.webSessions!.currentSessionId, isNull);
      },
    );
  });

  group('Wave 12B Group 3: NativeLocalAlarmService', () {
    test(
      'requestNotificationPermission returns false on unsupported platform and past one-shot reminders are rejected',
      () async {
        final alarm = NativeLocalAlarmService();
        expect(await alarm.requestNotificationPermission(), isFalse);

        await alarm.scheduleOneShotReminder(
          id: 701,
          title: 'Hạn sắp tới',
          body: 'Kiểm tra',
          time: DateTime.now().add(const Duration(hours: 2)),
        );
        var active = await alarm.getActiveAlarms();
        expect(active.map((a) => a.id), contains(701));

        // Re-scheduling the same ID with a past timestamp removes it.
        await alarm.scheduleOneShotReminder(
          id: 701,
          title: 'Hạn quá khứ',
          body: 'Bỏ qua',
          time: DateTime.now().subtract(const Duration(minutes: 10)),
        );
        active = await alarm.getActiveAlarms();
        expect(active.map((a) => a.id), isNot(contains(701)));

        await alarm.scheduleOneShotReminder(
          id: 702,
          title: 'Hạn huỷ',
          body: 'Huỷ ngay',
          time: DateTime.now().add(const Duration(hours: 3)),
        );
        await alarm.cancelReminder(702);
        active = await alarm.getActiveAlarms();
        expect(active.map((a) => a.id), isNot(contains(702)));
      },
    );
  });

  group('Wave 12B Group 4: PushTokenService', () {
    test(
      'syncIfPermitted returns false on apply failure and token refresh uses authoritative currentUid',
      () async {
        final backend = MemoryBackend();
        final spyRemote =
            _FailingApplyRemote(MemoryRemoteStore.client(backend, 'dev_p'));
        final adapter = MemoryPushMessagingAdapter(
          initialPermission: true,
          initialToken: 'tok_a',
        );
        String? liveUid = 'u_1';
        const settings = AppSettings();
        final push = PushTokenService(
          adapter: adapter,
          remote: spyRemote,
          deviceId: 'dev_p',
          currentUid: () => liveUid,
          currentSettings: () => settings,
          isExploreMode: () => false,
        );
        addTearDown(() async {
          await push.dispose();
          await adapter.dispose();
        });

        spyRemote.failApply = true;
        expect(
          await push.syncIfPermitted(uid: 'u_1', settings: settings),
          isFalse,
        );
        expect(await spyRemote.fetchAll('users/u_1/devices'), isEmpty);

        spyRemote.failApply = false;
        expect(
          await push.syncIfPermitted(uid: 'u_1', settings: settings),
          isTrue,
        );
        expect(await spyRemote.fetchAll('users/u_1/devices'), hasLength(1));

        // Signed out during token refresh -> skips write.
        liveUid = null;
        adapter.emitTokenRefresh('tok_b');
        await Future<void>.delayed(Duration.zero);
        final u1Doc = await spyRemote.getDoc('users/u_1/devices', 'dev_p');
        expect(u1Doc?['fcmToken'], 'tok_a');

        // Switched user before token refresh -> writes under authoritative UID u_2.
        liveUid = 'u_2';
        adapter.emitTokenRefresh('tok_c');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final u2Doc = await spyRemote.getDoc('users/u_2/devices', 'dev_p');
        expect(u2Doc?['fcmToken'], 'tok_c');
      },
    );
  });

  group('Wave 12B Group 5: WebSessionService', () {
    test(
      'watchSessions blocks stale fetchAll resurrection after delete, signOutAll keeps session on RPC fail, aborted attach cleans up, and idle kick fires',
      () async {
        final backend = MemoryBackend();
        final rawRemote = MemoryRemoteStore.client(backend, 'web_1');
        final spyRemote = _FailingApplyRemote(rawRemote);
        final store = MemoryKeyValueStore();
        final delayedFetch = Completer<Map<String, Map<String, dynamic>>>();
        spyRemote.pendingFetchAll = delayedFetch;

        var now = DateTime.utc(2026, 6, 1, 10, 0);
        String? authUid = 'u_web';
        final api = _ControllableWebSessionApi(
          MemoryWebSessionApi(remote: rawRemote, uid: () => authUid),
        );
        final svc = WebSessionService(
          remote: spyRemote,
          store: store,
          deviceId: 'web_1',
          api: api,
          isWeb: true,
          clock: () => now,
          touchEvery: const Duration(milliseconds: 20),
        );

        // 1. Tombstone deleted ID against delayed fetchAll.
        final snapshots = <List<String>>[];
        final sub = svc.watchSessions('u_web').listen(
              (list) => snapshots.add(list.map((e) => e.id).toList()),
            );
        addTearDown(sub.cancel);

        await rawRemote.apply([
          const UpsertOp('users/u_web/webSessions', 's_del', {
            'browser': 'Chrome',
            'os': 'Linux',
            'method': 'qr',
          }),
        ], deviceId: 'other');
        await rawRemote.apply([
          const DeleteOp('users/u_web/webSessions', 's_del'),
        ], deviceId: 'other');
        await Future<void>.delayed(Duration.zero);

        spyRemote.pendingFetchAll = null;
        delayedFetch.complete({
          's_del': const {'browser': 'Chrome', 'os': 'Linux', 'method': 'qr'},
          's_keep': const {'browser': 'Edge', 'os': 'Windows', 'method': 'qr'},
        });
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(snapshots.last, ['s_keep']);

        // 2. Aborted attach cleans up orphan doc.
        final regBlocker = Completer<String>();
        api.nextRegisterBlocker = regBlocker;
        const userA = AuthUser(uid: 'u_web');
        final attachFuture = svc.attach(userA, onKicked: (_) {});
        await svc.detach();
        regBlocker.complete('s_orphan');
        await attachFuture;
        expect(svc.currentSessionId, isNull);
        expect(
          await rawRemote.getDoc('users/u_web/webSessions', 's_orphan'),
          isNull,
        );

        // 3. Normal attach -> signOutAll failure preserves session.
        WebSessionKick? kicked;
        await svc.attach(userA, onKicked: (r) => kicked = r);
        final sid = svc.currentSessionId!;
        api.throwOnSignOutAll = true;
        await expectLater(
          svc.signOutAll(),
          throwsA(isA<WebSessionFailure>()),
        );
        expect(svc.currentSessionId, sid);
        expect(kicked, isNull);

        // 4. Advance clock past 30-day idle limit -> periodic touch kicks session.
        now = now.add(const Duration(days: 31));
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(kicked, WebSessionKick.idle);
        expect(svc.currentSessionId, isNull);
      },
    );
  });

  group('Wave 12B Group 6: WebDevicesScreen', () {
    testWidgets(
      'didUpdateWidget switches stream to new uid and signOutAll errors when custom token sign-in fails',
      (t) async {
        await t.binding.setSurfaceSize(const Size(600, 1200));
        addTearDown(() => t.binding.setSurfaceSize(null));

        final backend = MemoryBackend();
        final remote = MemoryRemoteStore.client(backend, 'm1');
        final auth = _ThrowingCustomTokenAuth();
        final setup = await _setupAppDevice(t, authOverride: auth);

        await _awaitWidget(
          t,
          remote.apply([
            UpsertOp('users/u_a/webSessions', 's_a', {
              'browser': 'Firefox',
              'os': 'macOS',
              'method': 'qr',
              'createdAtIso': DateTime.utc(2026, 6, 1).toIso8601String(),
              'lastSeenIso': DateTime.utc(2026, 6, 1).toIso8601String(),
            }),
            UpsertOp('users/u_b/webSessions', 's_b', {
              'browser': 'Safari',
              'os': 'macOS',
              'method': 'google',
              'createdAtIso': DateTime.utc(2026, 6, 1).toIso8601String(),
              'lastSeenIso': DateTime.utc(2026, 6, 1).toIso8601String(),
            }),
          ], deviceId: 'seed'),
        );

        final webSvc = WebSessionService(
          remote: remote,
          store: MemoryKeyValueStore(),
          deviceId: 's_a',
          api: MemoryWebSessionApi(remote: remote, uid: () => 'u_a'),
          isWeb: false,
        );
        final cloud = CloudServices(
          auth: auth,
          family: setup.cloud.family,
          sync: setup.cloud.sync,
          webSessions: webSvc,
        );

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: WebDevicesScreen(cloud: cloud, uid: 'u_a'),
          ),
        );
        await _settle(t);
        expect(find.textContaining('Firefox'), findsOneWidget);

        // Update uid via didUpdateWidget.
        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: WebDevicesScreen(cloud: cloud, uid: 'u_b'),
          ),
        );
        await _settle(t);
        expect(find.textContaining('Safari'), findsOneWidget);
        expect(find.textContaining('Firefox'), findsNothing);

        // signInWithCustomToken fails during _signOutAll -> shows error, not signedOutAll toast.
        auth.nextCustomTokenError = const AuthFailure('Vé hết hạn');
        final allBtn = find.text(appL10n.webSessionsSignOutAll);
        await t.ensureVisible(allBtn);
        await _settle(t);
        await t.tap(allBtn);
        await _settle(t);
        await t.tap(find.text(appL10n.webSessionsConfirmAllButton));
        await _settle(t);
        expect(find.text('Vé hết hạn'), findsOneWidget);
        expect(find.text(appL10n.webSessionsSignedOutAll), findsNothing);

        await t.pumpWidget(const SizedBox.shrink());
        await _settle(t);
      },
    );

    testWidgets(
      'onSignedOutHere sets busy guard to prevent duplicate sign-out triggers',
      (t) async {
        await t.binding.setSurfaceSize(const Size(600, 1200));
        addTearDown(() => t.binding.setSurfaceSize(null));

        final setup = await _setupAppDevice(t, bindFamily: false, withWebSessions: true);
        final webSvc = setup.cloud.webSessions!;
        await _awaitWidget(
          t,
          webSvc.attach(setup.auth.currentUser!, onKicked: (_) {}),
        );

        final gate = Completer<void>();
        var calls = 0;

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: WebDevicesScreen(
              cloud: setup.cloud,
              uid: setup.auth.currentUser!.uid,
              isWeb: true,
              onSignedOutHere: () async {
                calls++;
                await gate.future;
              },
            ),
          ),
        );
        await _settle(t);

        final signOutBtn = find.widgetWithText(TextButton, appL10n.accountSignOut).first;
        await t.ensureVisible(signOutBtn);
        await _settle(t);
        await t.tap(signOutBtn);
        await _settle(t);
        await t.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(appL10n.accountSignOut),
          ),
        );
        await t.pump();

        expect(calls, 1);
        final btnWhileBusy = t.widget<TextButton>(signOutBtn);
        expect(btnWhileBusy.onPressed, isNull);

        gate.complete();
        await _settle(t);
        expect(calls, 1);

        await t.pumpWidget(const SizedBox.shrink());
        await _settle(t);
      },
    );
  });

  group('Wave 12B Group 7: WebQrLoginPanel and approveWebLoginId', () {
    testWidgets(
      'non-AuthFailure on signInWithCustomToken stops spinner and approveWebLoginId catches unexpected error',
      (t) async {
        final auth = _ThrowingCustomTokenAuth()
          ..nextCustomTokenError = StateError('unexpected platform bug');
        final client = _CustomWebLoginClient();
        client.onStart = () async => WebLoginSession(
              id: 'qr_1',
              secret: 'sec_1',
              expiresAt: DateTime.now().add(const Duration(minutes: 2)),
            );
        client.onClaim = (_) async => const WebLoginClaim(
              WebLoginStatus.approved,
              token: 'tok_1',
            );

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: WebQrLoginPanel(
                client: client,
                auth: auth,
                onSignedIn: (_) {},
                pollEvery: const Duration(milliseconds: 20),
                showGuide: false,
              ),
            ),
          ),
        );
        await _settle(t);
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await _settle(t);

        expect(find.text(appL10n.webQrSigningIn), findsNothing);
        expect(find.text(appL10n.signInError), findsOneWidget);

        // approveWebLoginId handles non-WebLoginFailure exception safely.
        final failingApproveClient = _CustomWebLoginClient()
          ..onPeek = (_) async => throw StateError('peek crashed');
        late BuildContext hostCtx;
        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (ctx) {
                  hostCtx = ctx;
                  return const SizedBox();
                },
              ),
            ),
          ),
        );
        await _awaitWidget(t, approveWebLoginId(hostCtx, failingApproveClient, 'id_1'));
        await _settle(t);
        expect(find.text(appL10n.cloudErrNoNetwork), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      'stale start and claim completions after session generation change are ignored without leaking timers',
      (t) async {
        final startGate = Completer<WebLoginSession>();
        final auth = FakeAuthService();
        var signedInCalls = 0;
        var claimCalls = 0;
        final client = _CustomWebLoginClient();
        client.onStart = () => startGate.future;
        client.onClaim = (_) async {
          claimCalls++;
          return const WebLoginClaim(
            WebLoginStatus.approved,
            token: 'tok_stale',
          );
        };

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: WebQrLoginPanel(
                client: client,
                auth: auth,
                onSignedIn: (_) => signedInCalls++,
                pollEvery: const Duration(milliseconds: 20),
                showGuide: false,
              ),
            ),
          ),
        );
        await t.pump();
        await t.pump(const Duration(milliseconds: 20));

        // Dispose bumps _sessionGen; completing late startGate afterwards must be a no-op.
        await t.pumpWidget(const SizedBox.shrink());
        await _settle(t);
        startGate.complete(
          WebLoginSession(
            id: 'qr_stale',
            secret: 'sec_stale',
            expiresAt: DateTime.now().add(const Duration(minutes: 2)),
          ),
        );
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await _settle(t);

        expect(claimCalls, 0);
        expect(signedInCalls, 0);
        expect(t.takeException(), isNull);
      },
    );
  });

  group('Wave 12B Group 8: AppUpdateGate and UpdateRequiredScreen', () {
    testWidgets(
      'UpdateRequiredScreen disables back pop and didUpdateWidget cancels prior policy stream',
      (t) async {
        var canceledFirst = false;
        late StreamController<Map<String, dynamic>?> c1;
        c1 = StreamController<Map<String, dynamic>?>(
          onCancel: () {
            canceledFirst = true;
          },
        );
        final c2 = StreamController<Map<String, dynamic>?>.broadcast();
        addTearDown(() async {
          await c1.close();
          await c2.close();
        });

        final p1 = AppUpdatePolicy(
          platform: UpdatePlatform.android,
          currentBuild: 1,
          config: c1.stream,
          openUpdate: () async {},
        );
        final p2 = AppUpdatePolicy(
          platform: UpdatePlatform.android,
          currentBuild: 1,
          config: c2.stream,
          openUpdate: () async {},
        );

        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: AppUpdateGate(
              policy: p1,
              child: const Scaffold(body: Text('home')),
            ),
          ),
        );
        c1.add(const {
          'minBuild': {'android': 5},
        });
        await _settle(t);
        expect(find.byKey(const ValueKey('update_required_screen')), findsOneWidget);
        final popScope = t.widget<PopScope>(
          find.ancestor(
            of: find.byKey(const ValueKey('update_required_screen')),
            matching: find.byType(PopScope),
          ),
        );
        expect(popScope.canPop, isFalse);

        // Replace policy -> old stream is canceled and required resets cleanly.
        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: AppUpdateGate(
              policy: p2,
              child: const Scaffold(body: Text('home')),
            ),
          ),
        );
        await _settle(t);
        expect(canceledFirst, isTrue);
        expect(find.text('home'), findsOneWidget);
      },
    );
  });

  group('Wave 12B Group 9: UsageLimits', () {
    test(
      'handles non-finite config numbers cleanly and formats positive vaultLimitBytes MB',
      () async {
        final cfg = UsageLimits.fromConfig({
          'account': {'vaultStorageMb': double.nan, 'vaultDocs': double.infinity},
        });
        expect(cfg.of('account', 'vaultStorageMb'), greaterThan(0));
        expect(cfg.of('account', 'vaultDocs'), greaterThan(0));

        final backend = MemoryBackend();
        final remote = MemoryRemoteStore.client(backend, 'lim');
        await remote.apply([
          const UpsertOp('spacePlans', 'families_f1', {
            'plan': 'plus',
            'untilMs': double.nan,
          }),
          const UpsertOp('userUsage', 'u_1', {
            'vaultLimitBytes': 500 * 1024 * 1024,
            'vaultBytes': 500 * 1024 * 1024,
          }),
        ], deviceId: 'lim');

        final service = UsageLimitsService(remote: remote, uid: () => 'u_1');
        final hit = await service.checkVaultDoc(familyId: 'f1');
        expect(hit, isNotNull);
        expect(hit!.title, contains('500 MB'));

        // Tiny positive byte limit clamps display to at least 1 MB.
        await remote.apply([
          const UpsertOp('userUsage', 'u_1', {
            'vaultLimitBytes': 1024,
            'vaultBytes': 2048,
          }),
        ], deviceId: 'lim');
        final hitTiny = await service.checkVaultDoc(familyId: 'f1');
        expect(hitTiny, isNotNull);
        expect(hitTiny!.title, contains('1 MB'));
      },
    );
  });

  group('Wave 12B Group 10: QrScanScreen & QR parsers', () {
    test('inviteCodeFromQr and parseVaultRecoveryCode enforce giaky:// scheme & host', () {
      expect(inviteCodeFromQr('giaky://join?code=fm-1234'), 'FM-1234');
      expect(inviteCodeFromQr('FM-1234'), 'FM-1234');
      expect(inviteCodeFromQr('ABC123'), 'ABC123');
      expect(inviteCodeFromQr('https://evil.com/?code=FM-1234'), isNull);
      expect(inviteCodeFromQr('giaky://other?code=FM-1234'), isNull);

      final validRecovery = VaultCryptoV2().generateRecoveryCode();
      expect(
        parseVaultRecoveryCode(vaultRecoveryQrPayload(validRecovery)),
        validRecovery,
      );
      expect(parseVaultRecoveryCode(validRecovery), validRecovery);
      expect(
        parseVaultRecoveryCode('https://evil.com/?code=$validRecovery'),
        isNull,
      );
      expect(
        parseVaultRecoveryCode('giaky://join?code=$validRecovery'),
        isNull,
      );
    });

    testWidgets(
      'QrScanScreen scans all barcodes in frame before accepting valid match without flashing error',
      (t) async {
        final ctrl = _StreamMobileScannerController();
        addTearDown(ctrl.dispose);

        String? scanned;
        await t.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () async {
                      scanned = await Navigator.of(ctx).push<String>(
                        MaterialPageRoute<String>(
                          builder: (_) => QrScanScreen(controller: ctrl),
                        ),
                      );
                    },
                    child: const Text('scan'),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.text('scan'));
        await _settle(t);

        ctrl.emitCapture(
          const BarcodeCapture(
            barcodes: [
              Barcode(rawValue: 'https://evil.com/?code=BAD-1111'),
              Barcode(rawValue: 'giaky://join?code=FM-9999'),
            ],
          ),
        );
        await _settle(t);
        expect(scanned, 'FM-9999');
        expect(find.text(appL10n.qrScanInviteInvalid), findsNothing);
      },
    );
  });

  group('Wave 12B Group 11: FirebaseAuthService', () {
    test(
      'coalesces concurrent GoogleSignIn init, retries after failure, and wraps PlatformException in AuthFailure',
      () async {
        final savedPlatform = GoogleSignInPlatform.instance;
        final fakeGsi = _InitTrackingGoogleSignInPlatform();
        GoogleSignInPlatform.instance = fakeGsi;
        addTearDown(() {
          GoogleSignInPlatform.instance = savedPlatform;
        });

        final service = FirebaseAuthService(
          isWebOverride: false,
          signOutFirebase: () async {},
        );

        final gate = Completer<void>();
        fakeGsi.nextInitCompleter = gate;
        final futures = [service.signOut(), service.signOut()];
        await Future<void>.delayed(Duration.zero);
        expect(fakeGsi.initCalls, 1);
        gate.complete();
        await Future.wait(futures);
        expect(fakeGsi.initCalls, 1);

        // Failure resets _googleInitFuture so the next call retries init cleanly.
        final retryService = FirebaseAuthService(
          isWebOverride: false,
          signOutFirebase: () async {},
        );
        fakeGsi.nextInitCompleter = null;
        fakeGsi.failNextInit = true;
        await retryService.signOut();
        expect(fakeGsi.initCalls, 2);
        await retryService.signOut();
        expect(fakeGsi.initCalls, 3);

        // PlatformException in _guard is mapped to AuthFailure.
        final guardedService = FirebaseAuthService(
          isWebOverride: false,
          firebaseAuth: _PlatformExceptionFirebaseAuth(),
        );
        await expectLater(
          guardedService.sendPasswordReset('an@example.com'),
          throwsA(isA<AuthFailure>()),
        );
      },
    );
  });
}
