import 'dart:convert';
import 'dart:io';

import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/platform/platform_capabilities.dart';
import 'package:family_hub/core/security/vault_crypto_service.dart';
import 'package:family_hub/core/security/vault_file_store.dart';
import 'package:family_hub/core/security/vault_key_storage.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/finances/presentation/finances_screen.dart';
import 'package:family_hub/features/notebook/presentation/notebook_hub_screen.dart';
import 'package:family_hub/features/vault/presentation/vault_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader(AppTheme.fontFamily);
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final p = File('assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf').existsSync()
        ? 'assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf'
        : 'mobile/assets/fonts/google_sans_flex/GoogleSansFlex-$w.ttf';
    if (File(p).existsSync()) {
      loader.addFont(Future.value(ByteData.sublistView(await File(p).readAsBytes())));
    }
  }
  await loader.load();
}

void main() {
  setUpAll(_loadFonts);

  void setViewport(WidgetTester t, Size size) {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
  }

  FamilyHubState createState(WidgetTester t, {VaultCryptoService? crypto}) {
    hubNowOverride = () => DateTime(2026, 12, 7, 7, 30);
    addTearDown(() => hubNowOverride = null);
    final state = FamilyHubState.sample(
      storage: MemoryKeyValueStore(),
      alarmService: MockLocalAlarmService(),
      cryptoService: crypto,
    )..setSpace(AppSpace.family);
    addTearDown(state.dispose);
    return state;
  }

  Future<void> pumpHost(WidgetTester t, FamilyHubState state, Widget child) async {
    await t.pumpWidget(
      FamilyHubScope(state: state, child: MaterialApp(theme: AppTheme.lightTheme, home: Scaffold(body: child))),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets('FinancesScreen 1440x900: 2 khung, ghi nhanh <= 520px, chon giao dich cap nhat phai', (t) async {
    final state = createState(t);
    state.addExpense(const ExpenseRecord(
      id: 'exp_priv_wide',
      title: 'Mua sách cá nhân',
      amount: 120000,
      category: 'Học tập',
      isShared: false,
      date: 'Hôm nay',
      note: 'Chi tiết sách kỹ năng',
      spaceOwner: AppSpace.family,
    ));

    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, const FinancesScreen());

    expect(find.byType(HubListDetail), findsOneWidget);
    expect(find.byType(VerticalDivider), findsOneWidget);
    final divX = t.getRect(find.byType(VerticalDivider)).left;
    expect(divX, closeTo(420, 2));

    final quickField = find.ancestor(of: find.text('Ghi nhanh khoản chi'), matching: find.byType(SoftSurfaceCard));
    expect(quickField, findsOneWidget);
    expect(t.getRect(quickField).right, lessThan(divX));
    expect(t.getSize(quickField).width, lessThanOrEqualTo(520));
    expect(t.widget<Scaffold>(find.byType(Scaffold).last).bottomNavigationBar, isNull);

    // Giao dịch đầu tiên mặc định hiện ở khung phải + nút Đưa vào Quỹ chung
    expect(t.getRect(find.text('Ghi chú: Chi tiết sách kỹ năng')).left, greaterThan(divX));
    expect(t.getRect(find.text('Sửa')).left, greaterThan(divX));
    expect(t.getRect(find.text('Xoá')).left, greaterThan(divX));

    // Chọn giao dịch khác ở khung phải cập nhật chi tiết
    await t.ensureVisible(find.text('Đi chợ & Bỉm sữa Bé Bắp'));
    await t.tap(find.text('Đi chợ & Bỉm sữa Bé Bắp'));
    await t.pumpAndSettle();
    expect(t.getRect(find.text('Ghi chú: Siêu thị WinMart gần nhà')).left, greaterThan(divX));

    // Embedded trong NotebookHubScreen không kéo giãn thanh ghi nhanh
    await pumpHost(t, state, const NotebookHubScreen());
    expect(find.byType(FinancesScreen), findsOneWidget);
    final embQuick = find.ancestor(of: find.text('Ghi nhanh khoản chi'), matching: find.byType(SoftSurfaceCard));
    expect(t.getSize(embQuick).width, lessThanOrEqualTo(520));
    expect(t.widget<Scaffold>(find.byType(Scaffold).last).bottomNavigationBar, isNull);
  });

  testWidgets('FinancesScreen 390x844: giu 1 cot va bottomNavigationBar', (t) async {
    final state = createState(t);
    setViewport(t, const Size(390, 844));
    await pumpHost(t, state, const FinancesScreen());

    expect(find.byType(VerticalDivider), findsNothing);
    final financesScaffold = t.widget<Scaffold>(find.descendant(of: find.byType(FinancesScreen), matching: find.byType(Scaffold)));
    expect(financesScaffold.bottomNavigationBar, isNotNull);
    expect(find.text('Ghi nhanh khoản chi'), findsOneWidget);
  });

  testWidgets('VaultScreen native da mo khoa 1440x900: 2 khung, chon giay to & anh 360px, xoa/khoa an toan', (t) async {
    final crypto = VaultCryptoService(fileStore: MemoryVaultFileStore(), keyStorage: MemoryVaultKeyStorage());
    final dek = crypto.cryptoV2.generateDek();
    await crypto.setActiveDek(dek);
    final png1x1 = Uint8List.fromList(base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='));
    final stored = await crypto.encryptBytesAndStore(png1x1, 'doc_img_wide', docId: 'v_wide_img');

    final state = createState(t, crypto: crypto);
    state.markSecurityUnlocked();
    state.addVaultDocument(VaultDocument(
      id: 'v_wide_img',
      title: 'Giấy tờ có ảnh mẫu',
      type: 'CCCD',
      encryptedSize: '1 ảnh · đã khoá',
      updatedAt: '07/12/2026',
      spaceOwner: 'FAMILY',
      docNumber: '030088001234',
      encryptedFilePath: stored.encryptedFilePath,
      ivBase64: stored.ivBase64,
    ));

    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, const VaultScreen());

    expect(find.byType(HubListDetail), findsOneWidget);
    expect(find.byType(VerticalDivider), findsOneWidget);
    final divX = t.getRect(find.byType(VerticalDivider)).left;
    expect(divX, closeTo(380, 2));
    expect(t.getRect(find.text('Giấy Tờ (5)')).right, lessThan(divX));

    // Giấy tờ đầu tiên mặc định hiện ở khung phải + giải mã khung ảnh 360px
    expect(find.text('Giấy tờ có ảnh mẫu'), findsNWidgets(2));
    expect(t.getRect(find.text('Giấy tờ có ảnh mẫu').first).right, lessThan(divX));
    expect(t.getRect(find.text('Giấy tờ có ảnh mẫu').last).left, greaterThan(divX));
    expect(t.getRect(find.text('Chép số')).left, greaterThan(divX));
    expect(t.getRect(find.text('Gửi ảnh giấy tờ')).left, greaterThan(divX));
    final pv = find.byType(PageView);
    expect(pv, findsOneWidget);
    expect(t.getSize(pv).height, 360);
    expect(t.getRect(pv).left, greaterThan(divX));

    // Chuyển sang giấy tờ khác cập nhật khung phải
    await t.ensureVisible(find.text('Sổ Đỏ Nhà Đất Thổ Cư Căn hộ A12'));
    await t.tap(find.text('Sổ Đỏ Nhà Đất Thổ Cư Căn hộ A12'));
    await t.pumpAndSettle();
    expect(t.getRect(find.text('Bản gốc cất trong két sắt tại phòng ngủ chính')).left, greaterThan(divX));
    expect(find.byType(PageView), findsNothing);

    // Xoá giấy tờ có xác nhận -> fallback sạch
    await t.tap(find.text('Xoá'));
    await t.pumpAndSettle();
    await t.tap(find.text('Xóa vĩnh viễn'));
    await t.pumpAndSettle();
    expect(find.text('Sổ Đỏ Nhà Đất Thổ Cư Căn hộ A12'), findsNothing);
    expect(t.takeException(), isNull);

    // Khoá két không lỗi
    await t.tap(find.text('Khóa'));
    await t.pumpAndSettle();
    expect(state.isSecuritySessionUnlocked, isFalse);
    expect(find.text('Mở két'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('VaultScreen tren Web 1440x900: van chan Ket theo Lua chon A', (t) async {
    PlatformCapabilities.debugOverrideIsWeb = true;
    addTearDown(() => PlatformCapabilities.debugOverrideIsWeb = null);

    final state = createState(t)..markSecurityUnlocked();
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, const VaultScreen());

    expect(find.byType(VerticalDivider), findsNothing);
    expect(find.text(PlatformCapabilities.vaultWebOnlyMessage), findsOneWidget);
    expect(find.text(PlatformCapabilities.vaultWebOnlyDetail), findsOneWidget);
  });
}
