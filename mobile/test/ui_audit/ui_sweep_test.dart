@Tags(<String>['ui-sweep'])
library;

import 'dart:async';
import 'dart:io';

import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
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
import 'package:family_hub/features/scholarship/presentation/scholarship_screens.dart';
import 'package:family_hub/features/settings/presentation/settings_screen.dart';
import 'package:family_hub/features/vault/presentation/vault_screen.dart';
import 'package:family_hub/features/vehicles/presentation/vehicle_screens.dart';
import 'package:family_hub/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Quét giao diện (kế hoạch kiểm thử nâng cao, mục 2).
///
/// Mở mọi tab của ba không gian, các màn con hay dùng và nút thêm (+) của
/// từng tab, ở 3 cỡ màn × 2 ngôn ngữ × 2 cỡ chữ × nhà trống/nhà có dữ liệu.
/// Đạt khi không có lỗi Flutter nào (tràn chữ, lỗi dựng màn) và không nút
/// bấm nào bị cắt chữ.
///
/// Chạy lâu nên không chạy cùng `flutter test`. Lệnh riêng:
///   flutter test test/ui_audit/ui_sweep_test.dart --dart-define=UI_SWEEP=true
const bool _run = bool.fromEnvironment('UI_SWEEP');

const _sizes = <(String, Size)>[
  ('360x640', Size(360, 640)),
  ('390x844', Size(390, 844)),
  ('1280x800', Size(1280, 800)),
];
const _languages = [AppLanguage.vi, AppLanguage.en];
const _textScales = [1.0, 1.6];

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> paths) async {
    final loader = FontLoader(family);
    var added = 0;
    for (final p in paths) {
      final path = File(p).existsSync() ? p : 'mobile/$p';
      if (!File(path).existsSync()) continue;
      final bytes = await File(path).readAsBytes();
      loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      added++;
    }
    if (added > 0) await loader.load();
  }

  await load(AppTheme.fontFamily, [
    for (final w in const ['Regular', 'Medium', 'SemiBold', 'Bold'])
      'assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf',
  ]);
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final dir = '$root/bin/cache/artifacts/material_fonts';
    await load('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
  }
}

/// Chờ màn dựng xong. Màn có hiệu ứng chạy mãi thì thôi chờ sau vài giây.
Future<void> _settle(WidgetTester t) async {
  try {
    await t.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
  } on FlutterError {
    await t.pump(const Duration(milliseconds: 300));
  }
}

FamilyHubState _state({required bool full}) {
  final store = MemoryKeyValueStore();
  final state = full
      ? FamilyHubState.sample(storage: store)
      : (FamilyHubState(storage: store)
        ..completeOnboardingCreateNew(
          fullName: 'Người Thử',
          familyName: 'Nhà Thử',
        ));
  state.markSecurityUnlocked();
  return state;
}

/// Màn con mở từ các tab: dựng thẳng, như khi bấm vào từ app.
List<(String, Widget Function(FamilyHubState))> _subScreens() => [
      ('Thu chi', (_) => const FinancesScreen()),
      ('Két', (_) => const VaultScreen()),
      ('Hộp thư', (_) => const InboxHubScreen(initialTab: 0)),
      ('Tin nhắn', (_) => const InboxHubScreen(initialTab: 1)),
      ('Cài đặt', (_) => const SettingsScreen(initialTab: 0)),
      ('Quỹ họ', (_) => const ClanFundScreen()),
      ('Việc', (s) => Scaffold(body: TasksModuleView(state: s))),
      ('Kế hoạch', (s) => Scaffold(body: PlansModuleView(state: s))),
      ('Chăm sóc', (_) => const Scaffold(body: HealthView())),
      ('Bếp', (_) => const Scaffold(body: MealPlanView())),
      ('Xe', (_) => const Scaffold(body: VehiclesView())),
      ('Học tập', (_) => const Scaffold(body: EducationView())),
      ('Di sản', (s) => Scaffold(body: HeritageModuleView(state: s))),
      ('Khuyến học', (_) => const Scaffold(body: ScholarshipView())),
      ('Gia phả', (s) => Scaffold(body: GenealogyDualView(state: s.genealogy))),
      (
        'Hồ sơ thành viên',
        (s) => MemberProfileScreen(personId: s.allPersons.first.id),
      ),
    ];

/// Chữ trong nút bấm bị cắt (quá số dòng cho phép).
List<String> _clippedButtonLabels(WidgetTester t) {
  final out = <String>[];
  for (final e in find.byType(ButtonStyleButton).evaluate()) {
    void visit(Element el) {
      final ro = el.renderObject;
      if (el.widget is RichText && ro is RenderParagraph && ro.hasSize) {
        if (ro.didExceedMaxLines) out.add(ro.text.toPlainText());
      }
      el.visitChildren(visit);
    }

    e.visitChildren(visit);
  }
  return out;
}

void main() {
  setUpAll(_loadFonts);

  for (final full in [false, true]) {
    for (final (sizeLabel, size) in _sizes) {
      for (final lang in _languages) {
        for (final scale in _textScales) {
          final name = '${full ? 'nhà có dữ liệu' : 'nhà trống'}, $sizeLabel, '
              '${lang.name}, chữ ×$scale';
          testWidgets(name, skip: !_run, (t) async {
            await _sweep(t, full: full, size: size, lang: lang, scale: scale);
          });
        }
      }
    }
  }
}

Future<void> _sweep(
  WidgetTester t, {
  required bool full,
  required Size size,
  required AppLanguage lang,
  required double scale,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final oldLang = appLanguage.value;
  appLanguage.value = lang;
  addTearDown(() => appLanguage.value = oldLang);
  hubNowOverride = () => DateTime(2026, 12, 7, 7, 30);
  addTearDown(() => hubNowOverride = null);

  final state = _state(full: full);
  addTearDown(state.dispose);

  final problems = <String>{};
  var where = 'mở app';
  final oldOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    final first = details.exceptionAsString().trim().split('\n').first;
    problems.add('$where: $first');
    if (const bool.fromEnvironment('UI_SWEEP_VERBOSE')) {
      debugPrint('=== $where\n${details.toString()}');
    }
  };

  void checkButtons() {
    for (final label in _clippedButtonLabels(t)) {
      problems.add('$where: nút bị cắt chữ "$label"');
    }
  }

  NavigatorState nav() => t.state<NavigatorState>(find.byType(Navigator).first);

  Future<void> scrollDown() async {
    for (var i = 0; i < 3; i++) {
      final scrollables = find.byType(Scrollable).hitTestable();
      if (scrollables.evaluate().isEmpty) return;
      await t.drag(scrollables.first, Offset(0, -size.height * 0.8),
          warnIfMissed: false);
      await _settle(t);
      checkButtons();
    }
  }

  try {
    await t.pumpWidget(FamilyHubApp(initialState: state));
    await _settle(t);

    for (final space in AppSpace.values) {
      for (var tab = 0; tab < 4; tab++) {
        where = '${space.name} / tab $tab';
        state
          ..setSpace(space)
          ..setTabIndex(tab);
        await _settle(t);
        checkButtons();
        await scrollDown();

        // Nút thêm (+) của tab: mở rồi đóng.
        final fab = find.byType(FloatingActionButton).hitTestable();
        if (fab.evaluate().isNotEmpty) {
          where = '${space.name} / tab $tab / nút thêm';
          await t.tap(fab.first, warnIfMissed: false);
          await _settle(t);
          checkButtons();
          await nav().maybePop();
          await _settle(t);
        }
      }
    }

    state
      ..setSpace(AppSpace.family)
      ..setTabIndex(0);
    await _settle(t);
    for (final (label, build) in _subScreens()) {
      where = label;
      if (label == 'Hồ sơ thành viên' && state.allPersons.isEmpty) continue;
      unawaited(
          nav().push(MaterialPageRoute<void>(builder: (_) => build(state))));
      await _settle(t);
      checkButtons();
      await scrollDown();
      nav().pop();
      await _settle(t);
    }
  } finally {
    FlutterError.onError = oldOnError;
  }
  // Lỗi còn treo (nếu có) đã nằm trong danh sách.
  t.takeException();

  expect(problems, isEmpty, reason: problems.take(40).join('\n'));
}
