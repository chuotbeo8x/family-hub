@Tags(<String>['ui-audit'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:family_hub/core/auth/auth_service.dart';
import 'package:family_hub/core/cloud/cloud_family_service.dart';
import 'package:family_hub/core/cloud/cloud_scope.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/sync/memory_remote_store.dart';
import 'package:family_hub/core/sync/sync_engine.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/features/care/presentation/health_screens.dart';
import 'package:family_hub/features/clan_fund/presentation/clan_fund_screen.dart';
import 'package:family_hub/features/education/presentation/education_screens.dart';
import 'package:family_hub/features/finances/presentation/finances_screen.dart';
import 'package:family_hub/features/genealogy/presentation/genealogy_dual_view.dart';
import 'package:family_hub/features/inbox/presentation/inbox_hub_screen.dart';
import 'package:family_hub/features/kitchen/presentation/kitchen_screens.dart';
import 'package:family_hub/features/members/presentation/member_profile_screen.dart';
import 'package:family_hub/features/notebook/presentation/heritage_module_view.dart';
import 'package:family_hub/features/notebook/presentation/tasks_plans_views.dart';
import 'package:family_hub/features/onboarding/presentation/onboarding_screen.dart';
import 'package:family_hub/features/scholarship/presentation/scholarship_screens.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/features/vault/presentation/vault_screen.dart';
import 'package:family_hub/features/vehicles/presentation/vehicle_screens.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const bool _captureScreenshots = bool.fromEnvironment('CAPTURE_SCREENSHOTS');
const bool _compare390 = bool.fromEnvironment('COMPARE_390');
const String _captureDirOverride = String.fromEnvironment('CAPTURE_DIR');
const String _allowDiff390Raw = String.fromEnvironment('ALLOW_DIFF_390');
final DateTime _fixedAuditNow = DateTime(2026, 12, 7, 7, 30);

const List<({String label, Size size})> _viewports = [
  // 360: nhiều máy Android phổ thông; luôn chạy để bắt tràn chữ ở máy hẹp.
  (label: '360x800', size: Size(360, 800)),
  (label: '390x844', size: Size(390, 844)),
  (label: '820x1180', size: Size(820, 1180)),
  (label: '1180x820', size: Size(1180, 820)),
  (label: '1440x900', size: Size(1440, 900)),
];

class _ScreenDescriptor {
  final String id;
  final String slug;
  final String title;
  final Future<void> Function(
    WidgetTester t,
    GlobalKey boundaryKey,
    ({String label, Size size}) viewport,
  ) render;

  const _ScreenDescriptor({
    required this.id,
    required this.slug,
    required this.title,
    required this.render,
  });
}

String _resolveAssetPath(String relativeFromMobile) {
  if (File(relativeFromMobile).existsSync()) return relativeFromMobile;
  final fromRepoRoot = 'mobile/$relativeFromMobile';
  if (File(fromRepoRoot).existsSync()) return fromRepoRoot;
  return relativeFromMobile;
}

String _resolveBaselineDirPath() {
  if (Directory('../docs').existsSync()) {
    return '../docs/ui-audit/2026-12-06-man-rong';
  }
  if (Directory('docs').existsSync()) {
    return 'docs/ui-audit/2026-12-06-man-rong';
  }
  return '../docs/ui-audit/2026-12-06-man-rong';
}

String _resolveOutputDirPath() {
  if (_captureDirOverride.isNotEmpty) {
    return _captureDirOverride;
  }
  return _resolveBaselineDirPath();
}

Set<String> _parseAllowDiff390() {
  if (_allowDiff390Raw.trim().isEmpty) return const {};
  return _allowDiff390Raw
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toSet();
}

Future<void> _loadFontFamily(String family, List<String> paths) async {
  final loader = FontLoader(family);
  var added = 0;
  for (final path in paths) {
    final file = File(path);
    if (await file.exists()) {
      final bytes = await file.readAsBytes();
      loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      added++;
    }
  }
  if (added > 0) {
    await loader.load();
  }
}

Future<void> _loadFontsForScreenshots() async {
  await _loadFontFamily(AppTheme.fontFamily, [
    _resolveAssetPath('assets/fonts/google_sans_flex/GoogleSansFlex-Regular.ttf'),
    _resolveAssetPath('assets/fonts/google_sans_flex/GoogleSansFlex-Medium.ttf'),
    _resolveAssetPath('assets/fonts/google_sans_flex/GoogleSansFlex-SemiBold.ttf'),
    _resolveAssetPath('assets/fonts/google_sans_flex/GoogleSansFlex-Bold.ttf'),
  ]);

  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  final materialFontsDir = '$flutterRoot/bin/cache/artifacts/material_fonts';
  await _loadFontFamily('MaterialIcons', [
    '$materialFontsDir/MaterialIcons-Regular.otf',
  ]);
  await _loadFontFamily('Roboto', [
    '$materialFontsDir/Roboto-Regular.ttf',
    '$materialFontsDir/Roboto-Medium.ttf',
    '$materialFontsDir/Roboto-Bold.ttf',
  ]);
}

class _AuditCloudHarness {
  _AuditCloudHarness({
    required this.state,
    required this.store,
    required this.deviceId,
  })  : auth = FakeAuthService(),
        remote = MemoryRemoteStore.client(MemoryBackend(), deviceId) {
    sync = SyncEngine(
      state: state,
      remote: remote,
      local: store,
      deviceId: deviceId,
    );
    family = CloudFamilyService(
      remote: remote,
      state: state,
      sync: sync,
    );
  }

  final FamilyHubState state;
  final MemoryKeyValueStore store;
  final String deviceId;
  final FakeAuthService auth;
  final MemoryRemoteStore remote;
  late final SyncEngine sync;
  late final CloudFamilyService family;

  CloudServices get services =>
      CloudServices(auth: auth, family: family, sync: sync);
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 30));
  }
  await t.pumpAndSettle();
}

Future<void> _awaitFuture<T>(WidgetTester t, Future<T> future) async {
  var done = false;
  Object? error;
  future.then((_) {
    done = true;
  }, onError: (Object e) {
    error = e;
    done = true;
  });
  for (var i = 0; i < 40 && !done; i++) {
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle();
  if (!done) fail('Het thoi gian cho tac vu bat dong bo');
  if (error != null) throw error!;
}

Future<void> _tapFinder(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await _settle(t);
}

Future<void> _precacheWelcomeAssets(WidgetTester t) async {
  if (!_captureScreenshots && !_compare390) return;
  final onboarding = find.byType(OnboardingScreen);
  if (onboarding.evaluate().isEmpty) return;
  final ctx = t.element(onboarding.first);
  await t.runAsync(() async {
    await Future.wait([
      precacheImage(const AssetImage('assets/brand/giaky_mark_white.png'), ctx),
      precacheImage(
        const AssetImage('assets/brand/giaky_wordmark_white.png'),
        ctx,
      ),
    ]);
  });
  await t.pump();
}

Future<void> _capturePng(
  WidgetTester t,
  GlobalKey boundaryKey,
  String filename,
) async {
  if (!_captureScreenshots) return;
  await t.pump();
  await t.runAsync(() async {
    final boundary =
        boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final bytes = byteData!.buffer.asUint8List();
    final dir = Directory(_resolveOutputDirPath());
    await dir.create(recursive: true);
    await File('${dir.path}/$filename').writeAsBytes(bytes, flush: true);
  });
}

Future<void> _compareBaselinePng390(
  WidgetTester t,
  GlobalKey boundaryKey,
  _ScreenDescriptor screen,
  String filename,
  Set<String> allowDiffTokens,
) async {
  if (!_compare390) return;
  await t.pump();

  late int diffPixels;
  late int totalPixels;
  String? dimensionMismatch;

  await t.runAsync(() async {
    final baselineFile = File('${_resolveBaselineDirPath()}/$filename');
    if (!await baselineFile.exists()) {
      fail('Khong tim thay anh goc de doi chieu: ${baselineFile.path}');
    }
    final baselineBytes = await baselineFile.readAsBytes();
    final boundary =
        boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;

    ui.Image? actualImage;
    ui.Codec? codec;
    ui.Image? baselineImage;
    try {
      actualImage = await boundary.toImage(pixelRatio: 1.0);
      final actualData =
          await actualImage.toByteData(format: ui.ImageByteFormat.rawRgba);

      codec = await ui.instantiateImageCodec(baselineBytes);
      final frame = await codec.getNextFrame();
      baselineImage = frame.image;
      final baselineData =
          await baselineImage.toByteData(format: ui.ImageByteFormat.rawRgba);

      if (actualData == null || baselineData == null) {
        fail('Khong doc duoc du lieu RGBA cho $filename');
      }

      if (actualImage.width != baselineImage.width ||
          actualImage.height != baselineImage.height) {
        totalPixels = baselineImage.width * baselineImage.height;
        diffPixels = totalPixels;
        dimensionMismatch =
            '${actualImage.width}x${actualImage.height} != ${baselineImage.width}x${baselineImage.height}';
        return;
      }

      final actualRgba = actualData.buffer.asUint8List();
      final baselineRgba = baselineData.buffer.asUint8List();
      totalPixels = actualImage.width * actualImage.height;
      var diffs = 0;
      for (var i = 0; i < actualRgba.length; i += 4) {
        if (actualRgba[i] != baselineRgba[i] ||
            actualRgba[i + 1] != baselineRgba[i + 1] ||
            actualRgba[i + 2] != baselineRgba[i + 2] ||
            actualRgba[i + 3] != baselineRgba[i + 3]) {
          diffs++;
        }
      }
      diffPixels = diffs;
    } finally {
      actualImage?.dispose();
      baselineImage?.dispose();
      codec?.dispose();
    }
  });

  final isAllowedDiff = allowDiffTokens.contains(screen.id) ||
      allowDiffTokens.contains(screen.slug) ||
      allowDiffTokens.contains('${screen.id}-${screen.slug}');
  final pct = totalPixels > 0
      ? ((diffPixels * 100.0) / totalPixels).toStringAsFixed(4)
      : '0.0000';
  final allowSuffix = isAllowedDiff ? ' [ALLOW_DIFF_390]' : '';
  final dimSuffix =
      dimensionMismatch != null ? ' [DIM_MISMATCH: $dimensionMismatch]' : '';
  debugPrint(
    '[PIXEL-DIFF-390] ${screen.id}-${screen.slug}: $diffPixels/$totalPixels px ($pct%)$allowSuffix$dimSuffix',
  );

  expect(
    dimensionMismatch,
    isNull,
    reason: 'Kich thuoc anh $filename khac anh goc: $dimensionMismatch',
  );
  if (!isAllowedDiff) {
    expect(
      diffPixels,
      0,
      reason:
          '${screen.id}-${screen.slug} khac $diffPixels/$totalPixels px ($pct%) so voi anh goc $filename',
    );
  }
}

FamilyHubState _createSampleState(
  WidgetTester t, {
  AppSpace space = AppSpace.family,
  int tabIndex = 0,
  bool unlockVault = false,
  bool seniorMode = false,
}) {
  final store = MemoryKeyValueStore();
  final state = FamilyHubState.sample(storage: store);
  state.setSpace(space);
  state.setTabIndex(tabIndex);
  if (unlockVault) {
    state.markSecurityUnlocked();
  }
  if (seniorMode) {
    state.toggleSeniorMode(true);
  }
  addTearDown(state.dispose);
  return state;
}

_AuditCloudHarness _createCloudHarness(
  WidgetTester t, {
  required FamilyHubState state,
  required MemoryKeyValueStore store,
  required String deviceId,
}) {
  final harness = _AuditCloudHarness(
    state: state,
    store: store,
    deviceId: deviceId,
  );
  addTearDown(() async {
    await _awaitFuture(t, harness.sync.stop());
    harness.state.dispose();
  });
  return harness;
}

Future<void> _pumpScopedApp(
  WidgetTester t, {
  required GlobalKey boundaryKey,
  required FamilyHubState state,
  CloudServices? cloud,
  required Widget home,
}) async {
  await t.pumpWidget(
    RepaintBoundary(
      key: boundaryKey,
      child: CloudScope(
        services: cloud,
        child: FamilyHubScope(
          state: state,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            home: home,
          ),
        ),
      ),
    ),
  );
  await _settle(t);
}

final List<_ScreenDescriptor> _screens = [
  _ScreenDescriptor(
    id: '01',
    slug: 'man-chao',
    title: 'Màn chào (Bắt đầu)',
    render: (t, key, vp) async {
      final store = MemoryKeyValueStore();
      final state = FamilyHubState(storage: store);
      final harness = _createCloudHarness(
        t,
        state: state,
        store: store,
        deviceId: 'audit_01_${vp.label}',
      );
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: FamilyHubApp(
            initialState: harness.state,
            cloud: harness.services,
          ),
        ),
      );
      await _settle(t);
      await _precacheWelcomeAssets(t);
      expect(find.text('Bắt đầu'), findsOneWidget);
      expect(find.text('Máy của ông bà'), findsOneWidget);
      expect(find.text('Dùng thử với dữ liệu mẫu'), findsOneWidget);
    },
  ),
  _ScreenDescriptor(
    id: '02',
    slug: 'hom-nay',
    title: 'Hôm nay',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family, tabIndex: 0);
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: FamilyHubApp(initialState: state),
        ),
      );
      await _settle(t);
    },
  ),
  _ScreenDescriptor(
    id: '03',
    slug: 'lich',
    title: 'Lịch (chế độ Tháng)',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family, tabIndex: 1);
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: FamilyHubApp(initialState: state),
        ),
      );
      await _settle(t);
      await _tapFinder(t, find.text('Tháng').first);
    },
  ),
  _ScreenDescriptor(
    id: '04',
    slug: 'so-tay',
    title: 'Sổ tay',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family, tabIndex: 2);
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: FamilyHubApp(initialState: state),
        ),
      );
      await _settle(t);
    },
  ),
  _ScreenDescriptor(
    id: '05',
    slug: 'so-tay-viec-nha',
    title: 'Việc nhà',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family);
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: Scaffold(
          appBar: AppBar(title: const Text('Việc nhà')),
          body: TasksModuleView(state: state),
        ),
      );
    },
  ),
  _ScreenDescriptor(
    id: '06',
    slug: 'so-tay-ke-hoach',
    title: 'Kế hoạch',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family);
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: Scaffold(
          appBar: AppBar(title: const Text('Kế hoạch')),
          body: PlansModuleView(state: state),
        ),
      );
    },
  ),
  _ScreenDescriptor(
    id: '07',
    slug: 'so-tay-suc-khoe',
    title: 'Sức khoẻ',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family);
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: Scaffold(
          appBar: AppBar(title: const Text('Sức khoẻ & tủ thuốc')),
          body: const HealthView(),
        ),
      );
    },
  ),
  _ScreenDescriptor(
    id: '08',
    slug: 'so-tay-bep-di-cho',
    title: 'Bếp & Đi chợ',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family);
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: Scaffold(
          appBar: AppBar(title: const Text('Thực đơn tuần')),
          body: const MealPlanView(),
        ),
      );
    },
  ),
  _ScreenDescriptor(
    id: '09',
    slug: 'so-tay-xe-co',
    title: 'Xe cộ',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family);
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: Scaffold(
          appBar: AppBar(title: const Text('Xe cộ & bảo dưỡng')),
          body: const VehiclesView(),
        ),
      );
    },
  ),
  _ScreenDescriptor(
    id: '10',
    slug: 'so-tay-hoc-tap',
    title: 'Học tập',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family);
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: Scaffold(
          appBar: AppBar(title: const Text('Học tập')),
          body: const EducationView(),
        ),
      );
    },
  ),
  _ScreenDescriptor(
    id: '11',
    slug: 'so-tay-nep-nha',
    title: 'Nếp nhà',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family);
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: Scaffold(
          appBar: AppBar(title: const Text('Nếp nhà & gia bảo')),
          body: HeritageModuleView(state: state),
        ),
      );
    },
  ),
  _ScreenDescriptor(
    id: '12',
    slug: 'thu-chi',
    title: 'Thu chi',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family);
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: Scaffold(
          appBar: AppBar(title: const Text('Thu chi')),
          body: const FinancesScreen(),
        ),
      );
    },
  ),
  _ScreenDescriptor(
    id: '13',
    slug: 'ket',
    title: 'Két giấy tờ (đã mở khoá)',
    render: (t, key, _) async {
      final state = _createSampleState(
        t,
        space: AppSpace.family,
        unlockVault: true,
      );
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: Scaffold(
          appBar: AppBar(title: const Text('Két giấy tờ')),
          body: const VaultScreen(),
        ),
      );
    },
  ),
  _ScreenDescriptor(
    id: '14',
    slug: 'hop-thu',
    title: 'Hộp thư thông báo',
    render: (t, key, vp) async {
      final store = MemoryKeyValueStore();
      final state = FamilyHubState.sample(storage: store);
      final harness = _createCloudHarness(
        t,
        state: state,
        store: store,
        deviceId: 'audit_14_${vp.label}',
      );
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: harness.state,
        cloud: harness.services,
        home: const InboxHubScreen(initialTab: 0),
      );
    },
  ),
  _ScreenDescriptor(
    id: '15',
    slug: 'tin-nhan-danh-sach',
    title: 'Tin nhắn danh sách',
    render: (t, key, vp) async {
      final store = MemoryKeyValueStore();
      final state = FamilyHubState.sample(storage: store);
      final harness = _createCloudHarness(
        t,
        state: state,
        store: store,
        deviceId: 'audit_15_${vp.label}',
      );
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: harness.state,
        cloud: harness.services,
        home: const InboxHubScreen(initialTab: 1),
      );
    },
  ),
  _ScreenDescriptor(
    id: '16',
    slug: 'tin-nhan-cuoc-tro-chuyen',
    title: 'Cuộc trò chuyện',
    render: (t, key, vp) async {
      final store = MemoryKeyValueStore();
      final state = FamilyHubState.sample(storage: store);
      final harness = _createCloudHarness(
        t,
        state: state,
        store: store,
        deviceId: 'audit_16_${vp.label}',
      );
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: harness.state,
        cloud: harness.services,
        home: const InboxHubScreen(initialTab: 1),
      );
      await _tapFinder(t, find.text('Cả nhà').first);
      expect(find.text('Nhắn cả nhà'), findsOneWidget);
    },
  ),
  _ScreenDescriptor(
    id: '17',
    slug: 'gia-dinh',
    title: 'Gia đình',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family, tabIndex: 3);
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: FamilyHubApp(initialState: state),
        ),
      );
      await _settle(t);
    },
  ),
  _ScreenDescriptor(
    id: '18',
    slug: 'ho-so-thanh-vien',
    title: 'Hồ sơ thành viên',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family);
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: const MemberProfileScreen(personId: 'p_hoa'),
      );
    },
  ),
  _ScreenDescriptor(
    id: '19',
    slug: 'gia-pha-cay',
    title: 'Gia phả cây',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.clan);
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: Scaffold(
          appBar: AppBar(title: const Text('Cây gia phả')),
          body: GenealogyDualView(state: state.genealogy),
        ),
      );
    },
  ),
  _ScreenDescriptor(
    id: '20',
    slug: 'dong-ho-quy-ho',
    title: 'Dòng họ Quỹ họ',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.clan);
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: const ClanFundScreen(),
      );
    },
  ),
  _ScreenDescriptor(
    id: '21',
    slug: 'dong-ho-khuyen-hoc',
    title: 'Dòng họ Khuyến học',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.clan);
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: Scaffold(
          appBar: AppBar(title: const Text('Khuyến học')),
          body: const ScholarshipView(),
        ),
      );
    },
  ),
  _ScreenDescriptor(
    id: '22',
    slug: 'cai-dat',
    title: 'Cài đặt',
    render: (t, key, vp) async {
      final store = MemoryKeyValueStore();
      final state = FamilyHubState.sample(storage: store);
      final harness = _createCloudHarness(
        t,
        state: state,
        store: store,
        deviceId: 'audit_22_${vp.label}',
      );
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: harness.state,
        cloud: harness.services,
        home: const SettingsScreen(initialTab: 0),
      );
    },
  ),
  _ScreenDescriptor(
    id: '23',
    slug: 'form-them-sua',
    title: 'Form thêm/sửa thu chi',
    render: (t, key, _) async {
      final state = _createSampleState(t, space: AppSpace.family);
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: state,
        home: Scaffold(
          appBar: AppBar(title: const Text('Thu chi')),
          body: const FinancesScreen(),
        ),
      );
      await _tapFinder(t, find.byTooltip('Thu / chi chi tiết'));
      expect(find.text('Thêm thu / chi'), findsOneWidget);
    },
  ),
  _ScreenDescriptor(
    id: '24',
    slug: 'sheet-menu-ba-cham',
    title: 'Sheet menu ba chấm',
    render: (t, key, vp) async {
      final store = MemoryKeyValueStore();
      final state = FamilyHubState.sample(storage: store);
      final harness = _createCloudHarness(
        t,
        state: state,
        store: store,
        deviceId: 'audit_24_${vp.label}',
      );
      await _pumpScopedApp(
        t,
        boundaryKey: key,
        state: harness.state,
        cloud: harness.services,
        home: const InboxHubScreen(initialTab: 0),
      );
      await _tapFinder(t, find.byIcon(Icons.more_vert_rounded).first);
      if (vp.size.width >= HubBreakpoints.expanded) {
        expect(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text('Nhắc lại sau 30 phút'),
          ),
          findsOneWidget,
        );
      } else {
        expect(find.text('Nhắc lại sau 30 phút'), findsOneWidget);
      }
    },
  ),
  _ScreenDescriptor(
    id: '25',
    slug: 'nguoi-cao-tuoi',
    title: 'Chế độ người cao tuổi',
    render: (t, key, _) async {
      final state = _createSampleState(
        t,
        space: AppSpace.family,
        seniorMode: true,
      );
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: FamilyHubApp(initialState: state),
        ),
      );
      await _settle(t);
    },
  ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  if (!_captureScreenshots && !_compare390) {
    test('wide layout audit descriptors & viewports are valid', () {
      expect(_viewports.length, 5);
      expect(_screens.length, 25);
      final ids = _screens.map((s) => s.id).toSet();
      final slugs = _screens.map((s) => s.slug).toSet();
      expect(ids.length, 25);
      expect(slugs.length, 25);
      for (final vp in _viewports) {
        expect(vp.size.width, greaterThan(0));
        expect(vp.size.height, greaterThan(0));
      }
      for (var i = 0; i < _screens.length; i++) {
        final expectedId = (i + 1).toString().padLeft(2, '0');
        expect(_screens[i].id, expectedId);
        expect(_screens[i].slug, isNotEmpty);
      }
    });

    test('hubNow respects hubNowOverride and restores DateTime.now after null', () {
      addTearDown(() => hubNowOverride = null);
      hubNowOverride = () => _fixedAuditNow;
      expect(hubNow(), _fixedAuditNow);

      hubNowOverride = null;
      final before = DateTime.now();
      final actual = hubNow();
      final after = DateTime.now();
      expect(actual.isBefore(before), isFalse);
      expect(actual.isAfter(after), isFalse);
    });

    test(
        'hubNowOverride updates quiet hours, urgentNow, and computeInboxNotifications without stale cache',
        () {
      addTearDown(() => hubNowOverride = null);
      hubNowOverride = () => DateTime(2026, 12, 7, 13, 30);
      final state = FamilyHubState.sample(storage: MemoryKeyValueStore());
      addTearDown(state.dispose);

      expect(state.isCurrentlyInQuietHours, isFalse);
      final urgentAt1330 = state.urgentNow();
      final inboxAt1330 = state.computeInboxNotifications();
      expect(urgentAt1330.where((u) => u.kind == 'dose'), isNotEmpty);
      expect(
        inboxAt1330.any((n) => n.title.contains('chưa uống')),
        isTrue,
      );

      hubNowOverride = () => DateTime(2026, 12, 7, 7, 30);
      expect(state.isCurrentlyInQuietHours, isFalse);
      final urgentAt0730 = state.urgentNow();
      final inboxAt0730 = state.computeInboxNotifications();
      expect(urgentAt0730.where((u) => u.kind == 'dose'), isEmpty);
      expect(
        inboxAt0730.any((n) => n.title.contains('chưa uống')),
        isFalse,
      );
      expect(urgentAt0730, isNot(equals(urgentAt1330)));
      expect(
        inboxAt0730.map((n) => n.title).toSet(),
        isNot(equals(inboxAt1330.map((n) => n.title).toSet())),
      );

      hubNowOverride = () => DateTime(2026, 12, 7, 2, 0);
      expect(state.isCurrentlyInQuietHours, isTrue);
    });
  }

  final allowDiffTokens = _parseAllowDiff390();
  // Chạy thường (không cờ): chỉ dựng 25 màn ở 360 để bắt tràn chữ, không chụp.
  final activeViewports = _captureScreenshots
      ? _viewports
      : _viewports
          .where((vp) =>
              vp.label == '360x800' || (_compare390 && vp.label == '390x844'))
          .toList();
  // Chạy thường còn dựng thêm với chữ to nhất (chữ to của máy × chữ Lớn của app,
  // trần kMaxTextScale) để bắt tràn chữ khi người dùng phóng chữ.
  final activeTextScales = (_captureScreenshots || _compare390)
      ? const [1.0]
      : const [1.0, kMaxTextScale];

  setUpAll(() async {
    hubNowOverride = () => _fixedAuditNow;
    await _loadFontsForScreenshots();
  });

  final capturedExceptions = <String>[];

  tearDownAll(() {
    hubNowOverride = null;
    if (capturedExceptions.isNotEmpty) {
      debugPrint(
        '[UI-AUDIT-SUMMARY] Tong so man co exception goc: ${capturedExceptions.length}',
      );
      for (final item in capturedExceptions) {
        debugPrint('[UI-AUDIT-SUMMARY] $item');
      }
    }
  });

  for (final screen in _screens) {
    for (final viewport in activeViewports) {
      for (final textScale in activeTextScales) {
        final scaleSuffix = textScale == 1.0 ? '' : ' chu x$textScale';
        testWidgets(
          '${screen.id}-${screen.slug} [${viewport.label}]$scaleSuffix',
          (t) async {
            t.view.physicalSize = viewport.size;
            t.view.devicePixelRatio = 1.0;
            addTearDown(t.view.reset);
            if (textScale != 1.0) {
              t.platformDispatcher.textScaleFactorTestValue = textScale;
              addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
            }

            final boundaryKey = GlobalKey();
            await screen.render(t, boundaryKey, viewport);

            final exceptions = <Object>[];
            while (true) {
              final ex = t.takeException();
              if (ex == null) break;
              exceptions.add(ex);
            }

            final filename =
                '${screen.id}-${screen.slug}-${viewport.label}.png';
            await _capturePng(t, boundaryKey, filename);
            if (viewport.label == '390x844') {
              await _compareBaselinePng390(
                t,
                boundaryKey,
                screen,
                filename,
                allowDiffTokens,
              );
            }

            if (exceptions.isNotEmpty) {
              for (final ex in exceptions) {
                final line =
                    '${screen.id}-${screen.slug} (${viewport.label}$scaleSuffix): $ex';
                capturedExceptions.add(line);
                debugPrint('[UI-AUDIT-EXCEPTION] $line');
              }
            }
            expect(exceptions, isEmpty);
          },
        );
      }
    }
  }
}
