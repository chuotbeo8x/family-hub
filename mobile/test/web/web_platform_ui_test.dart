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
import 'package:family_hub/core/sync/remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/genealogy/presentation/genealogy_dual_view.dart';
import 'package:family_hub/features/hub/presentation/space_hub_screen.dart';
import 'package:family_hub/features/inbox/presentation/inbox_hub_screen.dart';
import 'package:family_hub/features/members/presentation/member_profile_screen.dart';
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
import 'package:family_hub/main.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:firebase_core/firebase_core.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/utils/date_format.dart';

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

  @override
  String? get photoURL => null;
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

  @override
  String? get photoURL => null;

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

class _TrackingRemoteStore extends MemoryRemoteStore {
  _TrackingRemoteStore(super.backend, super.deviceId) : super.client();

  final List<String> fetchedCollections = <String>[];
  final List<String> getDocPaths = <String>[];

  @override
  Future<Map<String, Map<String, dynamic>>> fetchAll(
    String collectionPath, {
    bool serverOnly = false,
    QueryFilter? filter,
  }) {
    fetchedCollections.add(collectionPath);
    return super.fetchAll(
      collectionPath,
      serverOnly: serverOnly,
      filter: filter,
    );
  }

  @override
  Future<Map<String, dynamic>?> getDoc(String collectionPath, String id) {
    getDocPaths.add('$collectionPath/$id');
    return super.getDoc(collectionPath, id);
  }
}

CloudServices _buildDummyCloudServices(
  FamilyHubState state, {
  MemoryRemoteStore? remoteOverride,
}) {
  final store = MemoryKeyValueStore();
  final backend = MemoryBackend();
  final remote = remoteOverride ?? MemoryRemoteStore.client(backend, 'dev_web_test');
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
          expect(find.text('Lưu Két lên tài khoản'), findsNothing);
          expect(find.text('Mở khoá Két trên tài khoản'), findsNothing);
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
        expect(find.text('Gom các nhắc thành một bản tin'), findsNothing);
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
          find.text('Liên hệ khẩn cấp & Uỷ quyền'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Người thân được uỷ quyền mở Két giấy tờ'),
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
          return SosCallResult.dialer;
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

        // 2. Mở trực tiếp SosScreen trên Web cũng không quay số
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              key: UniqueKey(),
              theme: AppTheme.lightTheme,
              home: const SosScreen(),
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
            expiryDate: formatDdMmYyyy(expired),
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
        expect(find.text('Lưu Két lên tài khoản'), findsNothing);
        expect(find.text('Lưu Két riêng theo tài khoản'), findsNothing);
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

    testWidgets(
      'Nút Gọi trên MemberProfileScreen và GenealogyDualView trên Web hiện SnackBar số điện thoại',
      (tester) async {
        PlatformCapabilities.debugOverrideIsWeb = true;
        final state = FamilyHubState.sample();
        addTearDown(state.dispose);

        // 1. MemberProfileScreen: nút _ProfileAction "Gọi" & HubListRow số điện thoại
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const MemberProfileScreen(personId: 'm6'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final expectedProfileNotice = PlatformCapabilities.directCallPhoneNotice(
          'Trần Thị Mai',
          '0988222333',
        );
        await tester.tap(find.text('Gọi'));
        await tester.pump();
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.text(expectedProfileNotice), findsOneWidget);

        await tester.tap(find.text('0988222333'));
        await tester.pump();
        expect(find.byType(SnackBar), findsOneWidget);
        expect(find.text(expectedProfileNotice), findsOneWidget);

        // 2. GenealogyDualView: bottom sheet chi tiết thành viên bấm nút "Gọi"
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              key: UniqueKey(),
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: GenealogyDualView(state: state.genealogy),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Nguyễn Khắc Cường').first);
        await tester.pumpAndSettle();
        expect(find.text('Gọi'), findsOneWidget);

        await tester.tap(find.text('Gọi'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            PlatformCapabilities.directCallPhoneNotice(
              'Nguyễn Khắc Cường',
              '0912345678',
            ),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'SeniorDashboardScreen trên Web ở khung 390x844 và textScale 1.6 không tràn StatusPill, giữ phụ đề SOS 1 dòng & SettingsScreen đổi phụ đề',
      (tester) async {
        PlatformCapabilities.debugOverrideIsWeb = true;
        final state = FamilyHubState.sample();
        addTearDown(state.dispose);

        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              theme: AppTheme.seniorTheme,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(390, 844),
                  textScaler: TextScaler.linear(1.6),
                ),
                child: Scaffold(body: SeniorDashboardScreen()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final sosSubtitle = tester.widget<Text>(
          find.text('Mở Thẻ khẩn cấp & số người thân'),
        );
        expect(sosSubtitle.softWrap, isFalse);
        expect(sosSubtitle.maxLines, 1);

        // Cuộn xuống lưới liên hệ Người cao tuổi và kiểm tra không có overflow hay tràn card
        await tester.scrollUntilVisible(
          find.byType(HubEqualHeightGrid),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final callPills = find.descendant(
          of: find.byType(HubEqualHeightGrid),
          matching: find.byType(StatusPill),
        );
        expect(callPills, findsNWidgets(state.seniorContacts.length));
        expect(find.text('Xem số'), findsNWidgets(state.seniorContacts.length));
        for (final element in callPills.evaluate()) {
          final pillBox = element.renderObject! as RenderBox;
          final cardElement = find
              .ancestor(
                of: find.byWidget(element.widget),
                matching: find.byType(SoftSurfaceCard),
              )
              .evaluate()
              .first;
          final cardBox = cardElement.renderObject! as RenderBox;
          expect(pillBox.size.width, lessThanOrEqualTo(cardBox.size.width));
        }

        // StatusPill nhãn dài không tràn khi bị ép chiều rộng 120px hoặc đặt trong Row ngang không giới hạn
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.lightTheme,
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: Scaffold(
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 120,
                      child: StatusPill(
                        label: 'Xem số điện thoại khẩn cấp rất dài',
                        icon: Icons.call_rounded,
                        backgroundColor: const Color(0xFFD1FAE5),
                        textColor: AppTheme.primaryEmeraldDark,
                        fontSize: HubFontSize.small,
                      ),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          StatusPill(
                            label: 'Nhãn không giới hạn chiều ngang',
                            icon: Icons.info_outline_rounded,
                            backgroundColor: const Color(0xFFD1FAE5),
                            textColor: AppTheme.primaryEmeraldDark,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // SettingsScreen Tab 0 trên Web cập nhật phụ đề Chế độ Người cao tuổi
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              key: UniqueKey(),
              theme: AppTheme.lightTheme,
              home: const SettingsScreen(initialTab: 0),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Chữ lớn, Thẻ khẩn cấp và liên hệ'),
          findsOneWidget,
        );
        expect(find.text('Chữ lớn, nút gọi nhanh và SOS'), findsNothing);

        // SettingsScreen Tab 0 trên Native giữ phụ đề mặc định
        PlatformCapabilities.debugOverrideIsWeb = null;
        await tester.pumpWidget(
          FamilyHubScope(
            state: state,
            child: MaterialApp(
              key: UniqueKey(),
              theme: AppTheme.lightTheme,
              home: const SettingsScreen(initialTab: 0),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Chữ lớn, nút gọi nhanh và SOS'),
          findsOneWidget,
        );
      },
    );

    test(
      'AppState trên Web chặn sự kiện u_docexp_* trên Lịch và thông báo live_break_glass / live_docexp_* trong Hộp thư',
      () {
        final state = FamilyHubState.sample();
        addTearDown(state.dispose);

        final today = DateTime.now();
        final todayDay = DateTime(today.year, today.month, today.day);
        final in20Days = todayDay.add(const Duration(days: 20));
        final expired5Days = todayDay.subtract(const Duration(days: 5));
        state.addVaultDocument(
          VaultDocument(
            id: 'web_leak_doc',
            title: 'Hộ chiếu thử rò rỉ Web',
            type: 'Hộ chiếu',
            encryptedSize: '2 KB',
            updatedAt: '01/12/2026',
            spaceOwner: 'FAMILY',
            expiryDate: formatDdMmYyyy(in20Days),
          ),
        );
        state.addVaultDocument(
          VaultDocument(
            id: 'web_expired_doc',
            title: 'Bằng lái thử hết hạn Web',
            type: 'Bằng lái',
            encryptedSize: '2 KB',
            updatedAt: '01/12/2026',
            spaceOwner: 'FAMILY',
            expiryDate: formatDdMmYyyy(expired5Days),
          ),
        );
        state.configureEmergencyBreakGlass(
          grantedToName: 'Trần Thị Mai',
          grantedToRelation: 'Vợ',
          active: true,
          duration: const Duration(hours: 24),
        );

        // Kiểm tra trên Native trước để đảm bảo dữ liệu thử thực sự tạo sự kiện, thông báo & urgentNow
        PlatformCapabilities.debugOverrideIsWeb = null;
        expect(
          state
              .unifiedEventsForDate(in20Days)
              .any((e) => e.id.startsWith('u_docexp_web_leak_doc')),
          isTrue,
        );
        final nativeInbox = state.computeInboxNotifications();
        expect(nativeInbox.any((n) => n.id == 'live_break_glass'), isTrue);
        expect(
          nativeInbox.any((n) => n.id.startsWith('live_docexp_web_leak_doc')),
          isTrue,
        );
        expect(
          state
              .urgentNow(now: todayDay)
              .any((u) => u.kind == 'doc' && u.id == 'web_expired_doc'),
          isTrue,
        );

        // Bật chế độ Web: Lịch, Hộp thư và urgentNow không được rò rỉ bất kỳ mục Két nào
        PlatformCapabilities.debugOverrideIsWeb = true;
        expect(
          state
              .unifiedEventsForDate(in20Days)
              .any((e) => e.id.startsWith('u_docexp_')),
          isFalse,
        );
        final webInbox = state.computeInboxNotifications();
        expect(webInbox.any((n) => n.id == 'live_break_glass'), isFalse);
        expect(
          webInbox.any((n) => n.id.startsWith('live_docexp_')),
          isFalse,
        );
        expect(
          state.urgentNow(now: todayDay).any((u) => u.kind == 'doc'),
          isFalse,
        );
        for (final space in AppSpace.values) {
          expect(
            state
                .urgentNow(space: space, now: todayDay)
                .any((u) => u.kind == 'doc'),
            isFalse,
          );
        }
      },
    );

    testWidgets(
      'FamilyHubApp trên Web không đọc users/{uid}/vaultMeta/keyBundle khi khởi chạy',
      (tester) async {
        // 1. Trên Native (mặc định), khi đã đăng nhập thì app đọc vaultMeta để kiểm tra Két đồng bộ
        PlatformCapabilities.debugOverrideIsWeb = null;
        final nativeState = FamilyHubState.sample();
        final nativeRemote = _TrackingRemoteStore(
          MemoryBackend(),
          'dev_native_launch',
        );
        final nativeCloud = _buildDummyCloudServices(
          nativeState,
          remoteOverride: nativeRemote,
        );
        await nativeCloud.auth.signInWithGoogle();
        addTearDown(() {
          nativeCloud.vaultSync?.detachFromState();
          nativeState.dispose();
        });

        await tester.pumpWidget(
          FamilyHubApp(initialState: nativeState, cloud: nativeCloud),
        );
        await tester.pumpAndSettle();
        expect(
          nativeRemote.fetchedCollections.any((p) => p.contains('vaultMeta')),
          isTrue,
        );

        // 2. Trên Web, _eligibleVaultSyncUid trả null ngay nên không đọc vaultMeta
        PlatformCapabilities.debugOverrideIsWeb = true;
        final webState = FamilyHubState.sample();
        final webRemote = _TrackingRemoteStore(
          MemoryBackend(),
          'dev_web_launch',
        );
        final webCloud = _buildDummyCloudServices(
          webState,
          remoteOverride: webRemote,
        );
        await webCloud.auth.signInWithGoogle();
        addTearDown(() {
          webCloud.vaultSync?.detachFromState();
          webState.dispose();
        });

        await tester.pumpWidget(
          FamilyHubApp(
            key: UniqueKey(),
            initialState: webState,
            cloud: webCloud,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          webRemote.fetchedCollections.any((p) => p.contains('vaultMeta')),
          isFalse,
        );
        expect(
          webRemote.getDocPaths.any((p) => p.contains('vaultMeta')),
          isFalse,
        );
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
      expect(
        DefaultFirebaseOptions.web.apiKey,
        'AIzaSyBi4OrV8s23sYUBDB9-8reJyUY-0lS8IaU',
      );
      expect(
        DefaultFirebaseOptions.web.appId,
        '1:1008634321046:web:d0acf96f6175eec42c8ab7',
      );
      expect(DefaultFirebaseOptions.web.measurementId, 'G-42V1N6ZTMV');

      // Mặc định đã mang cấu hình Web công khai thật của gia-ky.
      expect(DefaultFirebaseOptions.hasRealWebConfig, isTrue);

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
      expect(html, contains('Gia Ký - Sổ tay Gia đình & Phả hệ'));
      expect(html, contains('Gia Ký - Sổ tay Gia đình,'));
      expect(html, contains('content="Gia Ký"'));
      expect(html, isNot(contains('Gia K\u1EF3')));
      expect(html, contains('<script src="flutter_bootstrap.js" async></script>'));
      expect(_containsEmoji(html), isFalse);

      final manifestRaw = manifestFile.readAsStringSync();
      final manifest = jsonDecode(manifestRaw) as Map<String, dynamic>;
      expect(manifest['lang'], 'vi');
      expect(manifest['display'], 'standalone');
      expect(manifest['name'], 'Gia Ký - Sổ tay Gia đình & Phả hệ');
      expect(manifest['short_name'], 'Gia Ký');
      expect(manifestRaw, isNot(contains('Gia K\u1EF3')));
      expect(_containsEmoji(manifestRaw), isFalse);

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
      // Hai site: app web (gia-ky) và trang quản trị hệ thống (gia-ky-admin).
      final sites = (parsed['hosting'] as List).cast<Map<String, dynamic>>();
      expect(sites.map((s) => s['site']), ['gia-ky', 'gia-ky-admin']);
      expect(sites.last['public'], 'admin-build');
      final hosting = sites.first;
      expect(hosting['public'], 'web-build');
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

    test('có script deploy Web (ps1/sh) trỏ firebase/web-build và được gitignore',
        () {
      final ps1File = File('../firebase/deploy-web.ps1');
      final shFile = File('../firebase/deploy-web.sh');
      final gitignoreFile = File('../.gitignore');

      expect(ps1File.existsSync(), isTrue);
      expect(shFile.existsSync(), isTrue);
      expect(gitignoreFile.existsSync(), isTrue);

      final ps1 = ps1File.readAsStringSync();
      expect(ps1, contains('web-build'));
      expect(ps1, contains('gia-ky'));
      expect(ps1, contains('flutter build web --release'));
      expect(ps1, contains('firebase deploy --only hosting'));
      expect(_containsEmoji(ps1), isFalse);

      final sh = shFile.readAsStringSync();
      expect(sh, contains('web-build'));
      expect(sh, contains('gia-ky'));
      expect(sh, contains('flutter build web --release'));
      expect(sh, contains('firebase deploy --only hosting'));
      expect(_containsEmoji(sh), isFalse);

      final gitignore = gitignoreFile.readAsStringSync();
      expect(gitignore, contains('firebase/web-build/'));
    });
  });
}
