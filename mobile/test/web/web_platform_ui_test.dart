import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/auth/firebase_auth_service.dart';
import 'package:family_hub/core/cloud/cloud_clan_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/cloud/cloud_vault_sync_service.dart';
import 'package:family_hub/core/cloud/firebase_bootstrap.dart';
import 'package:family_hub/core/media/memory_storage_backend.dart';
import 'package:family_hub/core/notifications/notification_deep_link.dart';
import 'package:family_hub/core/notifications/push_token_service.dart';
import 'package:family_hub/core/platform/platform_capabilities.dart';
import 'package:family_hub/core/services/sos_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/features/hub/presentation/space_hub_screen.dart';
import 'package:family_hub/features/inbox/presentation/inbox_hub_screen.dart';
import 'package:family_hub/features/notebook/presentation/health_study_forms.dart';
import 'package:family_hub/features/notebook/presentation/notebook_hub_screen.dart';
import 'package:family_hub/features/senior/presentation/emergency_card.dart';
import 'package:family_hub/features/senior/presentation/senior_dashboard_screen.dart';
import 'package:family_hub/features/senior/presentation/sos_screen.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/features/today/presentation/today_screen.dart';
import 'package:family_hub/features/vault/presentation/vault_screen.dart';
import 'package:family_hub/features/vault/presentation/vault_sync_sheets.dart';
import 'package:family_hub/firebase_options.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:firebase_core/firebase_core.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _emojiRegex = RegExp(
  r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
  unicode: true,
);

bool _containsEmoji(String text) => _emojiRegex.hasMatch(text);

class _FakeFbUserInfo extends Fake implements fb.UserInfo {
  _FakeFbUserInfo(this._providerId);
  final String _providerId;

  @override
  String get providerId => _providerId;
}

class _FakeFbUser extends Fake implements fb.User {
  _FakeFbUser({
    required this.uid,
    this.email,
    this.displayName,
  });

  @override
  final String uid;

  @override
  final String? email;

  @override
  final String? displayName;

  final List<String> providers = const ['google.com'];

  @override
  final bool emailVerified = true;

  @override
  List<fb.UserInfo> get providerData =>
      providers.map(_FakeFbUserInfo.new).toList();

  fb.UserCredential? nextLinkResult;
  Object? nextLinkError;
  int linkWithPopupCalls = 0;

  @override
  Future<fb.UserCredential> linkWithPopup(fb.AuthProvider provider) async {
    linkWithPopupCalls++;
    if (nextLinkError != null) throw nextLinkError!;
    return nextLinkResult!;
  }
}

class _FakeUserCredential extends Fake implements fb.UserCredential {
  _FakeUserCredential(this.user);

  @override
  final fb.User? user;
}

class _FakeFirebaseAuth extends Fake implements fb.FirebaseAuth {
  _FakeFbUser? _currentUser;
  int signInWithPopupCalls = 0;
  int signOutCalls = 0;
  fb.AuthProvider? lastPopupProvider;
  Object? nextPopupError;
  _FakeFbUser? nextPopupUser;

  @override
  fb.User? get currentUser => _currentUser;

  @override
  Stream<fb.User?> userChanges() => Stream<fb.User?>.value(_currentUser);

  @override
  Future<fb.UserCredential> signInWithPopup(fb.AuthProvider provider) async {
    signInWithPopupCalls++;
    lastPopupProvider = provider;
    if (nextPopupError != null) {
      final err = nextPopupError!;
      nextPopupError = null;
      throw err;
    }
    _currentUser = nextPopupUser;
    return _FakeUserCredential(nextPopupUser);
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _currentUser = null;
  }
}

class _ThrowingPushAdapter implements PushMessagingAdapter {
  _ThrowingPushAdapter({
    this.throwOnStreamAccess = false,
    this.throwOnPermission = false,
    this.throwOnGetToken = false,
  });

  final bool throwOnStreamAccess;
  final bool throwOnPermission;
  final bool throwOnGetToken;
  final bool permissionValue = true;
  final String? tokenValue = null;

  @override
  Stream<String> get onTokenRefresh {
    if (throwOnStreamAccess) {
      throw UnsupportedError('Web push stream unavailable');
    }
    return const Stream<String>.empty();
  }

  @override
  Stream<Map<String, dynamic>> get onForegroundMessage {
    if (throwOnStreamAccess) {
      throw UnsupportedError('Foreground push unavailable');
    }
    return const Stream<Map<String, dynamic>>.empty();
  }

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp {
    if (throwOnStreamAccess) {
      throw UnsupportedError('Opened app stream unavailable');
    }
    return const Stream<Map<String, dynamic>>.empty();
  }

  @override
  Future<Map<String, dynamic>?> getInitialMessage() async {
    if (throwOnStreamAccess) {
      throw UnimplementedError('getInitialMessage unsupported on web');
    }
    return null;
  }

  @override
  Future<String?> getToken() async {
    if (throwOnGetToken) {
      throw StateError('Missing VAPID key or service worker');
    }
    return tokenValue;
  }

  @override
  Future<bool> hasPermission() async {
    if (throwOnPermission) {
      throw UnsupportedError('Notification API not supported');
    }
    return permissionValue;
  }

  @override
  Future<bool> requestPermission() async {
    if (throwOnPermission) {
      throw UnsupportedError('Notification permission blocked');
    }
    return permissionValue;
  }
}

CloudServices _buildDummyCloudServices(FamilyHubState state) {
  final store = MemoryKeyValueStore();
  final backend = MemoryBackend();
  final remote = MemoryRemoteStore.client(backend, 'dev_web_test');
  final sync = SyncEngine(
    state: state,
    remote: remote,
    local: store,
    deviceId: 'dev_web_test',
  );
  final clanSync = SyncEngine(
    state: state,
    remote: remote,
    local: store,
    deviceId: 'dev_web_test',
  );
  final auth = FakeAuthService();
  final vaultSync = CloudVaultSyncService(
    remote: remote,
    storage: MemoryStorageBackend(),
    state: state,
    local: store,
    deviceId: 'dev_web_test',
    auth: auth,
    pbkdf2Iterations: 1000,
  );
  return CloudServices(
    auth: auth,
    family: CloudFamilyService(remote: remote, state: state, sync: sync),
    sync: sync,
    clan: CloudClanService(remote: remote, state: state, clanSync: clanSync),
    clanSync: clanSync,
    vaultSync: vaultSync,
  );
}

void main() {
  tearDown(() {
    PlatformCapabilities.debugOverrideIsWeb = null;
    FirebaseBootstrap.resetForTest();
    SosService.debugCallOverride = null;
  });

  group('PlatformCapabilities', () {
    test('mặc định (mobile/VM) bật đầy đủ tính năng và đổi sang chế độ Web khi override',
        () {
      expect(PlatformCapabilities.isWeb, isFalse);
      expect(PlatformCapabilities.canAccessVault, isTrue);
      expect(PlatformCapabilities.canCallPhoneDirect, isTrue);
      expect(PlatformCapabilities.canUseBiometrics, isTrue);
      expect(PlatformCapabilities.canScheduleLocalAlarms, isTrue);

      PlatformCapabilities.debugOverrideIsWeb = true;
      expect(PlatformCapabilities.isWeb, isTrue);
      expect(PlatformCapabilities.canAccessVault, isFalse);
      expect(PlatformCapabilities.canCallPhoneDirect, isFalse);
      expect(PlatformCapabilities.canUseBiometrics, isFalse);
      expect(PlatformCapabilities.canScheduleLocalAlarms, isFalse);

      PlatformCapabilities.debugOverrideIsWeb = null;
      expect(PlatformCapabilities.isWeb, isFalse);
      expect(PlatformCapabilities.canAccessVault, isTrue);
    });
  });

  group('Ẩn Két trên Web (Lựa chọn A) & giới hạn tính năng di động', () {
    testWidgets(
      'VaultScreen trên Web chặn toàn bộ thao tác Két và hiện đúng thông báo tiếng Việt không emoji',
      (tester) async {
        PlatformCapabilities.debugOverrideIsWeb = true;
        final state = FamilyHubState.sample();
        state.markSecurityUnlocked();
        final cloud = _buildDummyCloudServices(state);
        addTearDown(() {
          cloud.vaultSync?.detachFromState();
          state.dispose();
        });

        for (final space in AppSpace.values) {
          state.setSpace(space);
          await tester.pumpWidget(
            CloudScope(
              services: cloud,
              child: FamilyHubScope(
                state: state,
                child: MaterialApp(
                  theme: AppTheme.lightTheme,
                  home: const Scaffold(body: VaultScreen()),
                ),
              ),
            ),
          );
          await tester.pump();

          expect(
            find.text('Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn'),
            findsOneWidget,
            reason: 'Thiếu thông báo Két Web ở không gian ${space.name}',
          );
          expect(find.text('Mở két'), findsNothing);
          expect(find.text('Cần quyền Quản trị để mở'), findsNothing);
          expect(find.text('Bật đồng bộ Két'), findsNothing);
          expect(find.text('Mở khoá Két đồng bộ'), findsNothing);
          expect(find.text('Mở két khẩn cấp'), findsNothing);
          expect(find.byIcon(Icons.add_rounded), findsNothing);
          expect(find.byTooltip('Thêm giấy tờ & chụp ảnh'), findsNothing);
          expect(find.textContaining('Giấy Tờ ('), findsNothing);

          final allTexts = tester
              .widgetList<Text>(find.byType(Text))
              .map((w) => w.data ?? '')
              .join('\n');
          expect(_containsEmoji(allTexts), isFalse);
        }
      },
    );

    testWidgets(
      'NotebookHubScreen trên Web ẩn mục Két khỏi Tài sản & hiển thị thẻ thông báo đúng nguyên văn',
      (tester) async {
        PlatformCapabilities.debugOverrideIsWeb = true;
        final state = FamilyHubState.sample();
        addTearDown(state.dispose);

        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const Scaffold(body: NotebookHubScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn'),
          findsOneWidget,
        );
        expect(find.textContaining('giấy tờ két'), findsNothing);

        final allTexts = tester
            .widgetList<Text>(find.byType(Text))
            .map((w) => w.data ?? '')
            .join('\n');
        expect(_containsEmoji(allTexts), isFalse);
      },
    );

    testWidgets(
      'SettingsScreen và form thuốc trên Web ẩn chuông cục bộ & sinh trắc học, hiện giải thích rõ ràng',
      (tester) async {
        PlatformCapabilities.debugOverrideIsWeb = true;
        final state = FamilyHubState.sample();
        addTearDown(state.dispose);

        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const SettingsScreen(initialTab: 0),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Nhắc uống thuốc đúng giờ'), findsNothing);
        expect(find.text('Gom nhắc nhở thành một bản tin'), findsNothing);
        expect(find.text('Gửi thử thông báo'), findsNothing);
        await tester.scrollUntilVisible(
          find.text('Chuông nhắc giờ trên máy chỉ dùng trên điện thoại.'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Chuông nhắc giờ trên máy chỉ dùng trên điện thoại.'),
          findsOneWidget,
        );

        await tester.scrollUntilVisible(
          find.text('Bảo mật và riêng tư'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Nhắc giờ trên máy và mở khoá vân tay chỉ dùng trên điện thoại.',
          ),
          findsOneWidget,
        );
        expect(find.text('Mở khoá bằng vân tay, khuôn mặt'), findsNothing);

        final allTexts = tester
            .widgetList<Text>(find.byType(Text))
            .map((w) => w.data ?? '')
            .join('\n');
        expect(_containsEmoji(allTexts), isFalse);

        // Kiểm tra Settings Tab 1 ẩn ủy quyền mở Két giấy tờ trên Web
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              key: UniqueKey(),
              theme: AppTheme.lightTheme,
              home: const SettingsScreen(initialTab: 1),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Liên hệ khẩn cấp & Ủy quyền'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Người thân được ủy quyền mở Két giấy tờ'),
          findsNothing,
        );

        // Kiểm tra form thuốc cũng ẩn công tắc chuông nhắc cục bộ trên máy.
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              key: UniqueKey(),
              theme: AppTheme.lightTheme,
              home: Builder(
                builder: (ctx) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () => showMedicineEditor(ctx, state),
                      child: const Text('Mở form thuốc'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mở form thuốc'));
        await tester.pumpAndSettle();

        expect(find.text('Chuông nhắc trên máy'), findsNothing);
        expect(
          find.text('Chuông nhắc giờ trên máy chỉ dùng trên điện thoại.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'SOS trên Web không tự quay số mà mở Thẻ khẩn cấp kèm lời nhắc gọi trực tiếp bằng điện thoại',
      (tester) async {
        PlatformCapabilities.debugOverrideIsWeb = true;
        var sosCalls = 0;
        SosService.debugCallOverride = (_) async {
          sosCalls++;
          return SosCallResult.called;
        };

        final state = FamilyHubState.sample();
        addTearDown(state.dispose);

        // 1. Giữ nút SOS trên thanh tiêu đề
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const Scaffold(
                body: Center(child: SosHeaderButton()),
              ),
            ),
          ),
        );
        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(SosHeaderButton)),
        );
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump(const Duration(milliseconds: 1100));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(sosCalls, 0);
        expect(find.text('THẺ KHẨN CẤP'), findsOneWidget);
        expect(
          find.text('Gọi 115 hoặc số người thân trực tiếp bằng điện thoại.'),
          findsOneWidget,
        );

        // 2. Mở trực tiếp SosScreen trên Web cũng không đếm ngược quay số
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              key: UniqueKey(),
              theme: AppTheme.lightTheme,
              home: const SosScreen(countdownSeconds: 1),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 3));
        expect(sosCalls, 0);
        expect(find.text('THẺ KHẨN CẤP'), findsOneWidget);
        expect(
          find.text('Gọi 115 hoặc số người thân trực tiếp bằng điện thoại.'),
          findsOneWidget,
        );

        // 3. Bấm banner SOS trên SeniorDashboardScreen mở Thẻ khẩn cấp thay vì gọi điện
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              key: UniqueKey(),
              theme: AppTheme.lightTheme,
              home: const Scaffold(body: SeniorDashboardScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('BÁO ĐỘNG KHẨN CẤP (SOS)'));
        await tester.pumpAndSettle();

        expect(sosCalls, 0);
        expect(find.text('THẺ KHẨN CẤP'), findsOneWidget);
        expect(
          find.text('Gọi 115 hoặc số người thân trực tiếp bằng điện thoại.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'SpaceHub, Today, Inbox, VaultCloudSyncCard và deep-link vault trên Web không lộ hoặc mở khoá Két',
      (tester) async {
        PlatformCapabilities.debugOverrideIsWeb = true;
        final state = FamilyHubState.sample();
        final cloud = _buildDummyCloudServices(state);
        addTearDown(() {
          cloud.vaultSync?.detachFromState();
          state.dispose();
        });

        final expired = DateTime.now().subtract(const Duration(days: 5));
        state.addVaultDocument(
          VaultDocument(
            id: 'web_exp_doc',
            title: 'Bảo hiểm xe thử Web',
            type: 'Bảo hiểm',
            encryptedSize: '1 KB',
            updatedAt: '01/12/2026',
            spaceOwner: 'FAMILY',
            expiryDate: FamilyHubState.formatDdMmYyyy(expired),
          ),
        );
        state.configureEmergencyBreakGlass(
          grantedToName: 'Trần Thị Mai',
          grantedToRelation: 'Vợ',
          active: true,
          duration: const Duration(hours: 24),
        );

        // 1. SpaceHubScreen (Cá nhân): ẩn đếm giấy tờ cá nhân.
        state.setSpace(AppSpace.personal);
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              key: UniqueKey(),
              theme: AppTheme.lightTheme,
              home: const Scaffold(body: SpaceHubScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('giấy tờ cá nhân'), findsNothing);

        // 2. TodayScreen: không đưa cảnh báo hết hạn Két vào "Cần làm ngay".
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              key: UniqueKey(),
              theme: AppTheme.lightTheme,
              home: const Scaffold(body: TodayScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Bảo hiểm xe thử Web đã hết hạn'), findsNothing);

        // 3. InboxHubScreen tab Cần duyệt: ẩn thẻ uỷ quyền mở Két khẩn cấp.
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              key: UniqueKey(),
              theme: AppTheme.lightTheme,
              home: const InboxHubScreen(initialTab: 2),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Đang cho người thân mở Két'), findsNothing);
        expect(find.text('Thu hồi quyền mở két ngay'), findsNothing);

        // 4. VaultCloudSyncCard và showEnableVaultSyncSheet bị chặn hoàn toàn trên Web.
        await tester.pumpWidget(
          CloudScope(
            services: cloud,
            child: FamilyHubScope(
              state: state,
              child: MaterialApp(
                key: UniqueKey(),
                theme: AppTheme.lightTheme,
                home: Scaffold(
                  body: Builder(
                    builder: (ctx) => Column(
                      children: [
                        VaultCloudSyncCard(
                          state: state,
                          showEnablePrompt: true,
                        ),
                        TextButton(
                          onPressed: () async {
                            final ok = await showEnableVaultSyncSheet(
                              context: ctx,
                              vaultSync: cloud.vaultSync!,
                              uid: 'u_web',
                            );
                            expect(ok, isFalse);
                          },
                          child: const Text('Thử bật sync Két'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Bật đồng bộ Két'), findsNothing);
        expect(find.text('Đồng bộ Két riêng theo tài khoản'), findsNothing);
        await tester.tap(find.text('Thử bật sync Két'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Mật khẩu Két'), findsNothing);

        // 5. Deep link 'vault' trong chế độ senior trên Web mở màn thông báo Web Lựa chọn A.
        state.toggleSeniorMode(true);
        late BuildContext rootCtx;
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              key: UniqueKey(),
              theme: AppTheme.lightTheme,
              home: Builder(
                builder: (ctx) {
                  rootCtx = ctx;
                  return const Scaffold(body: SizedBox.shrink());
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final handled = await NotificationDeepLinkRouter.open(
          rootCtx,
          state,
          cloud,
          const NotificationDeepLink(type: 'vault'),
        );
        expect(handled, isTrue);
        await tester.pumpAndSettle();
        expect(
          find.text('Két giấy tờ chỉ mở trên điện thoại để bảo vệ an toàn'),
          findsOneWidget,
        );
        expect(find.text('Mở két'), findsNothing);
      },
    );
  });

  group('DefaultFirebaseOptions & FirebaseBootstrap Web fallback', () {
    test('DefaultFirebaseOptions đọc đúng thông số dự án gia-ky và nhận diện placeholder Web',
        () {
      expect(DefaultFirebaseOptions.android.projectId, 'gia-ky');
      expect(
        DefaultFirebaseOptions.android.storageBucket,
        'gia-ky.firebasestorage.app',
      );
      expect(DefaultFirebaseOptions.android.messagingSenderId, '1008634321046');

      expect(DefaultFirebaseOptions.web.projectId, 'gia-ky');
      expect(
        DefaultFirebaseOptions.web.storageBucket,
        'gia-ky.firebasestorage.app',
      );
      expect(DefaultFirebaseOptions.web.messagingSenderId, '1008634321046');
      expect(DefaultFirebaseOptions.web.authDomain, 'gia-ky.firebaseapp.com');

      // Mặc định không truyền --dart-define thì hasRealWebConfig là false.
      expect(DefaultFirebaseOptions.hasRealWebConfig, isFalse);

      expect(
        DefaultFirebaseOptions.isRealWebConfigValues(
          apiKey: 'YOUR_FIREBASE_WEB_API_KEY',
          appId: '1:1008634321046:web:abcdef123456',
          projectId: 'gia-ky',
          messagingSenderId: '1008634321046',
        ),
        isFalse,
      );
      expect(
        DefaultFirebaseOptions.isRealWebConfigValues(
          apiKey: 'AIzaSyRealExampleKey123456',
          appId: 'YOUR_FIREBASE_WEB_APP_ID',
          projectId: 'gia-ky',
          messagingSenderId: '1008634321046',
        ),
        isFalse,
      );
      expect(
        DefaultFirebaseOptions.isRealWebConfigValues(
          apiKey: 'AIzaSyRealExampleKey123456',
          appId: '1:1008634321046:web:abcdef123456',
          projectId: 'gia-ky',
          messagingSenderId: '1008634321046',
        ),
        isTrue,
      );

      PlatformCapabilities.debugOverrideIsWeb = true;
      expect(
        DefaultFirebaseOptions.currentPlatform.appId,
        DefaultFirebaseOptions.web.appId,
      );
    });

    test('FirebaseBootstrap fallback an toàn trên Web giả lập khi chưa có hoặc lỗi cấu hình Web',
        () async {
      var initCalls = 0;
      FirebaseOptions? capturedOptions;

      // 1. Chưa có Web config thật -> rơi về local an toàn, không gọi Firebase.initializeApp
      final readyWithoutConfig = await FirebaseBootstrap.init(
        isWebOverride: true,
        hasRealWebConfigOverride: false,
        bypassTestEnvironmentCheck: true,
        initializeAppOverride: (options) async {
          initCalls++;
          capturedOptions = options;
        },
      );
      expect(readyWithoutConfig, isFalse);
      expect(FirebaseBootstrap.isReady, isFalse);
      expect(initCalls, 0);

      // 2. Khi initializeApp ném lỗi -> không crash, isReady giữ false
      FirebaseBootstrap.resetForTest();
      final readyOnError = await FirebaseBootstrap.init(
        isWebOverride: true,
        hasRealWebConfigOverride: true,
        bypassTestEnvironmentCheck: true,
        initializeAppOverride: (_) async {
          throw StateError('Simulated web init error');
        },
      );
      expect(readyOnError, isFalse);
      expect(FirebaseBootstrap.isReady, isFalse);

      // 3. Có Web config thật -> truyền DefaultFirebaseOptions.web và đánh dấu ready
      FirebaseBootstrap.resetForTest();
      final readyWithConfig = await FirebaseBootstrap.init(
        isWebOverride: true,
        hasRealWebConfigOverride: true,
        bypassTestEnvironmentCheck: true,
        initializeAppOverride: (options) async {
          initCalls++;
          capturedOptions = options;
        },
      );
      expect(readyWithConfig, isTrue);
      expect(FirebaseBootstrap.isReady, isTrue);
      expect(initCalls, 1);
      expect(capturedOptions?.projectId, 'gia-ky');
      expect(capturedOptions?.appId, DefaultFirebaseOptions.web.appId);
    });
  });

  group('FirebaseAuthService & PushTokenService an toàn trên Web', () {
    test('FirebaseAuthService trên Web dùng signInWithPopup/linkWithPopup và không chạm GoogleSignIn',
        () async {
      final fakeFbAuth = _FakeFirebaseAuth();
      final fakeUser = _FakeFbUser(
        uid: 'web_u1',
        email: 'web@giaky.vn',
        displayName: 'Người Dùng Web',
      );
      fakeFbAuth.nextPopupUser = fakeUser;

      var nativeGoogleSignOutCalled = false;
      final authService = FirebaseAuthService(
        firebaseAuth: fakeFbAuth,
        isWebOverride: true,
        signOutGoogle: () async {
          nativeGoogleSignOutCalled = true;
        },
      );

      final user = await authService.signInWithGoogle();
      expect(user.uid, 'web_u1');
      expect(user.email, 'web@giaky.vn');
      expect(fakeFbAuth.signInWithPopupCalls, 1);
      expect(fakeFbAuth.lastPopupProvider, isA<fb.GoogleAuthProvider>());

      fakeUser.nextLinkResult = _FakeUserCredential(fakeUser);
      final linked = await authService.linkGoogle();
      expect(linked.uid, 'web_u1');
      expect(fakeUser.linkWithPopupCalls, 1);

      // Lỗi popup bị chặn chuyển thành thông báo tiếng Việt dễ hiểu.
      fakeFbAuth.nextPopupError = fb.FirebaseAuthException(code: 'popup-blocked');
      await expectLater(
        authService.signInWithGoogle(),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.messageVi,
            'messageVi',
            contains('chặn cửa sổ'),
          ),
        ),
      );

      // Đóng popup trả AuthCancelled.
      fakeFbAuth.nextPopupError =
          fb.FirebaseAuthException(code: 'popup-closed-by-user');
      await expectLater(
        authService.signInWithGoogle(),
        throwsA(isA<AuthCancelled>()),
      );

      await authService.signOut();
      expect(fakeFbAuth.signOutCalls, 1);
      expect(nativeGoogleSignOutCalled, isFalse);
    });

    test('PushTokenService & FirebasePushMessagingAdapter bọc an toàn khi trình duyệt không hỗ trợ / thiếu VAPID key',
        () async {
      final throwingAdapter = _ThrowingPushAdapter(
        throwOnStreamAccess: true,
        throwOnPermission: true,
        throwOnGetToken: true,
      );
      final remote = MemoryRemoteStore.client(MemoryBackend(), 'web_dev_1');
      final service = PushTokenService(
        adapter: throwingAdapter,
        remote: remote,
        deviceId: 'web_dev_1',
        platform: 'web',
      );
      addTearDown(service.dispose);

      expect(
        await service.requestPermissionAndRegister(
          uid: 'u1',
          settings: const AppSettings(),
        ),
        isFalse,
      );
      await service.syncIfPermitted(
        uid: 'u1',
        settings: const AppSettings(),
      );
      await service.unregisterCurrentDevice('u1');

      // Kiểm tra FirebasePushMessagingAdapter ở chế độ Web thiếu VAPID key & isSupported=false.
      final unsupportedWebAdapter = FirebasePushMessagingAdapter(
        isWebOverride: true,
        vapidKey: '',
        isSupportedOverride: () async => false,
      );
      expect(await unsupportedWebAdapter.hasPermission(), isFalse);
      expect(await unsupportedWebAdapter.requestPermission(), isFalse);
      expect(await unsupportedWebAdapter.getToken(), isNull);
      expect(await unsupportedWebAdapter.getInitialMessage(), isNull);
      expect(await unsupportedWebAdapter.onTokenRefresh.isEmpty, isTrue);

      // Kể cả isSupported throw lỗi JS/DOM trên trình duyệt bị khoá Notification API.
      final errorWebAdapter = FirebasePushMessagingAdapter(
        isWebOverride: true,
        vapidKey: 'fake_vapid',
        isSupportedOverride: () async =>
            throw UnsupportedError('Notification API missing'),
      );
      expect(await errorWebAdapter.hasPermission(), isFalse);
      expect(await errorWebAdapter.requestPermission(), isFalse);
      expect(await errorWebAdapter.getToken(), isNull);
      expect(await errorWebAdapter.getInitialMessage(), isNull);
    });
  });

  group('Khung Web (mobile/web/) và Firebase Hosting (firebase/firebase.json)',
      () {
    test('mobile/web/ đầy đủ index.html tiếng Việt, manifest.json và đủ 5 tệp icon',
        () {
      final indexFile = File('web/index.html');
      final manifestFile = File('web/manifest.json');
      expect(indexFile.existsSync(), isTrue);
      expect(manifestFile.existsSync(), isTrue);

      final html = indexFile.readAsStringSync();
      expect(html, contains('<html lang="vi">'));
      expect(html, contains('<base href="\$FLUTTER_BASE_HREF">'));
      expect(html, contains('Gia Kỳ - Sổ tay Gia đình & Phả hệ'));
      expect(html, contains('<script src="flutter_bootstrap.js" async></script>'));
      expect(_containsEmoji(html), isFalse);

      final manifest =
          jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
      expect(manifest['lang'], 'vi');
      expect(manifest['display'], 'standalone');
      expect(manifest['name'], 'Gia Kỳ - Sổ tay Gia đình & Phả hệ');
      expect(_containsEmoji(manifestFile.readAsStringSync()), isFalse);

      expect(File('web/favicon.png').existsSync(), isTrue);
      final icons = (manifest['icons'] as List).cast<Map<String, dynamic>>();
      final iconPaths = icons.map((e) => e['src'] as String).toSet();
      expect(
        iconPaths,
        containsAll(const [
          'icons/Icon-192.png',
          'icons/Icon-512.png',
          'icons/Icon-maskable-192.png',
          'icons/Icon-maskable-512.png',
        ]),
      );
      for (final rel in iconPaths) {
        final iconFile = File('web/$rel');
        expect(iconFile.existsSync(), isTrue, reason: 'Thiếu web/$rel');
        expect(iconFile.lengthSync(), greaterThan(100));
      }
    });

    test('firebase/firebase.json có cấu hình hosting chuẩn SPA và no-cache cho bootstrap',
        () {
      final fbJsonFile = File('../firebase/firebase.json');
      expect(fbJsonFile.existsSync(), isTrue);
      final parsed =
          jsonDecode(fbJsonFile.readAsStringSync()) as Map<String, dynamic>;
      final hosting = parsed['hosting'] as Map<String, dynamic>?;
      expect(hosting, isNotNull);
      expect(hosting!['public'], '../mobile/build/web');
      final rewrites = (hosting['rewrites'] as List).cast<Map<String, dynamic>>();
      expect(
        rewrites.any((r) => r['source'] == '**' && r['destination'] == '/index.html'),
        isTrue,
      );
      final headers = (hosting['headers'] as List).cast<Map<String, dynamic>>();
      final headerSources = headers.map((h) => h['source'] as String).toSet();
      expect(
        headerSources.any((s) => s.contains('index.html')),
        isTrue,
      );
      expect(
        headerSources.any((s) => s.contains('flutter_bootstrap.js')),
        isTrue,
      );
      expect(
        headerSources.any((s) => s.contains('flutter_service_worker.js')),
        isTrue,
      );
    });
  });
}
