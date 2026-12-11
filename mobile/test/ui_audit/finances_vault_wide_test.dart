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
import 'package:family_hub/core/utils/money_format.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/features/finances/presentation/finances_screen.dart';
import 'package:family_hub/features/notebook/presentation/notebook_hub_screen.dart';
import 'package:family_hub/features/vault/presentation/vault_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

  bool hasFocus(WidgetTester t, Finder field) => t
      .widget<EditableText>(find.descendant(of: field, matching: find.byType(EditableText)))
      .focusNode
      .hasFocus;

  test('Goi y danh muc khong nham tu mot am tiet; doc so tien go tay', () {
    String? s(String t, {AppSpace space = AppSpace.family, bool income = false}) =>
        suggestFinanceCategory(t, space, income: income);
    expect(s('quà cho vợ'), isNull);
    expect(s('mua cho con'), isNull);
    expect(s('ăn quán'), 'Sinh hoạt');
    expect(s('cà phê'), 'Sinh hoạt');
    expect(s('đi chợ'), 'Sinh hoạt');
    expect(s('vở viết cho con'), 'Học tập');
    expect(s('quần áo'), 'Mua sắm');
    expect(s('Tiền điện tháng 12'), 'Hóa đơn');
    expect(s('điện thoại mới'), isNull);
    expect(s('lương tháng 12', income: true), 'Lương');
    expect(s('đám cưới bạn', space: AppSpace.personal), isNull);
    expect(parseMoney('250k'), 250000);
    expect(parseMoney('250.000'), 250000);
    expect(parseMoney('1,5tr'), 1500000);
    expect(parseMoney('abc'), 0);
  });

  testWidgets('Thu chi 1440x900: thanh tren, nhap nhanh Tab/Enter, khung phai 360, Esc ve tong quan', (t) async {
    final state = createState(t);
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, const FinancesScreen());

    // Thanh tren cung, khong con o ghi nhanh kieu dien thoai
    expect(find.text('Ghi nhanh khoản chi'), findsNothing);
    expect(find.text('Tháng 12/2026'), findsOneWidget);
    expect(find.text('Còn lại'), findsOneWidget);
    expect(find.text('Báo cáo năm'), findsOneWidget);
    expect(find.text('Xuất Excel'), findsOneWidget);
    expect(find.byTooltip('Thu / chi chi tiết'), findsOneWidget);
    expect(find.byType(VerticalDivider), findsNothing);

    // Khung phai 360px mac dinh la tong quan; danh sach nam trong 300px dau
    final panel = find.byKey(const ValueKey('hub-ledger-panel'));
    expect(t.getSize(panel).width, closeTo(360, 1));
    expect(find.descendant(of: panel, matching: find.text('Chi theo danh mục')), findsOneWidget);
    final list = find.byKey(const ValueKey('fin-tx-list'));
    expect(t.getRect(list).top, lessThan(300));
    expect(t.getRect(list).right, lessThanOrEqualTo(t.getRect(panel).left + 1));

    // O Ai chi du rong cho ten that (khong cat "Nguyễn Hùng")
    final payer = find.byKey(const ValueKey('fin-qe-payer'));
    expect(t.getSize(find.ancestor(of: payer, matching: find.byType(InputDecorator)).first).width, greaterThan(180));
    final payerName = find.descendant(of: payer, matching: find.text('Nguyễn Hùng'));
    expect(payerName, findsWidgets);
    final payerPara = t.renderObject<RenderParagraph>(
      find.descendant(of: payerName.first, matching: find.byType(RichText)),
    );
    expect(payerPara.didExceedMaxLines, isFalse);

    // Nhap nhanh: Tab sang Noi dung, Enter ghi, giu danh muc + ngay, tro ve So tien
    final amount = find.byKey(const ValueKey('fin-qe-amount'));
    final title = find.byKey(const ValueKey('fin-qe-title'));
    final before = state.expenses.length;
    await t.enterText(amount, '250k');
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(hasFocus(t, title), isTrue);
    await t.enterText(title, 'Tiền điện tháng 12');
    await t.pump();
    expect(t.widget<DropdownButton<String>>(find.byKey(const ValueKey('fin-qe-category'))).value, 'Hóa đơn');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(state.expenses.length, before + 1);
    final first = state.expenses.firstWhere((e) => e.title == 'Tiền điện tháng 12');
    expect(first.amount, 250000);
    expect(first.category, 'Hóa đơn');
    expect(first.isShared, isTrue);
    expect(hasFocus(t, amount), isTrue);
    expect(find.descendant(of: amount, matching: find.text('250k')), findsNothing);

    await t.enterText(amount, '30000');
    await t.enterText(title, 'Mua kẹo');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    final second = state.expenses.firstWhere((e) => e.title == 'Mua kẹo');
    expect(second.category, 'Hóa đơn');
    expect(second.date, first.date);
    expect(second.paidBy, first.paidBy);
    expect(hasFocus(t, amount), isTrue);

    // Bam giao dich -> chi tiet ben phai co X, Sua, Xoa; Esc ve tong quan
    await t.tap(find.descendant(of: list, matching: find.text('Mua kẹo')));
    await t.pumpAndSettle();
    expect(find.descendant(of: panel, matching: find.byTooltip('Đóng')), findsOneWidget);
    expect(find.descendant(of: panel, matching: find.text('Sửa')), findsOneWidget);
    expect(find.descendant(of: panel, matching: find.text('Xoá')), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.descendant(of: panel, matching: find.text('Sửa')), findsNothing);
    expect(find.descendant(of: panel, matching: find.text('Chi theo danh mục')), findsOneWidget);

    // Nut chinh mo form chi tiet
    await t.tap(find.byTooltip('Thu / chi chi tiết'));
    await t.pumpAndSettle();
    expect(find.text('Thêm thu / chi'), findsOneWidget);
  });

  testWidgets('Thu chi ca nhan 1440: mac dinh vao Quy chung chi ap dung khoan chi, danh muc theo so dich', (t) async {
    final state = createState(t)..setSpace(AppSpace.personal);
    state.updateUserProfile(state.userProfile.copyWith(defaultExpenseShared: true));
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, const FinancesScreen());

    final hint = find.byKey(const ValueKey('fin-qe-route-hint'));
    expect(hint, findsOneWidget);
    expect(find.text('Ghi vào Quỹ chung'), findsOneWidget);

    // 'Cá nhân' khong co o so gia dinh -> lay muc dau tien cua so dich
    await t.tap(find.byKey(const ValueKey('fin-qe-category')));
    await t.pumpAndSettle();
    await t.tap(find.text('Cá nhân').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('fin-qe-amount')), '50000');
    await t.enterText(find.byKey(const ValueKey('fin-qe-title')), 'Mua kẹo');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    final spent = state.expenses.firstWhere((e) => e.title == 'Mua kẹo');
    expect(spent.spaceOwner, AppSpace.family);
    expect(spent.isShared, isTrue);
    expect(spent.category, 'Sinh hoạt');
    expect(t.widget<DropdownButton<String>>(find.byKey(const ValueKey('fin-qe-category'))).value, 'Cá nhân');

    // Khoan thu van o so ca nhan, khong hien goi y
    await t.tap(find.descendant(of: find.byType(SegmentedButton<bool>), matching: find.text('Thu')));
    await t.pumpAndSettle();
    expect(hint, findsNothing);
    await t.enterText(find.byKey(const ValueKey('fin-qe-amount')), '2tr');
    await t.enterText(find.byKey(const ValueKey('fin-qe-title')), 'Bán đồ cũ');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    final income = state.expenses.firstWhere((e) => e.title == 'Bán đồ cũ');
    expect(income.isIncome, isTrue);
    expect(income.spaceOwner, AppSpace.personal);
    expect(income.isShared, isFalse);
    expect(income.amount, 2000000);
  });

  testWidgets('Thu chi 1000 va 900: chi 2 cot, khung phai 360/320, khong tran', (t) async {
    final state = createState(t);
    for (final (w, panelW) in [(1000.0, 360.0), (900.0, 320.0)]) {
      setViewport(t, Size(w, 800));
      await pumpHost(t, state, const FinancesScreen());
      final panel = find.byKey(const ValueKey('hub-ledger-panel'));
      expect(t.getSize(panel).width, closeTo(panelW, 1));
      expect(t.getRect(find.byKey(const ValueKey('fin-tx-list'))).left, lessThan(HubSpacing.xl));
      expect(find.byKey(const ValueKey('fin-qe-amount')), findsOneWidget);
      expect(find.text('Ghi nhanh khoản chi'), findsNothing);
    }
  });

  testWidgets('So tay 1440x900: Thu chi nhung co nhap nhanh; Vay no cung khung, Esc dong chi tiet', (t) async {
    final state = createState(t);
    setViewport(t, const Size(1440, 900));
    await pumpHost(t, state, const NotebookHubScreen());
    expect(find.byType(FinancesScreen), findsOneWidget);
    expect(find.text('Ghi nhanh khoản chi'), findsNothing);
    expect(find.byKey(const ValueKey('fin-qe-amount')), findsOneWidget);
    expect(find.byType(VerticalDivider), findsOneWidget);

    await t.tap(find.text('Vay & trả góp'));
    await t.pumpAndSettle();
    expect(find.text('Thêm khoản vay'), findsOneWidget);
    final panel = find.byKey(const ValueKey('hub-ledger-panel'));
    expect(t.getSize(panel).width, closeTo(360, 1));
    expect(find.descendant(of: panel, matching: find.text('Tổng quan vay nợ')), findsOneWidget);

    final loan = state.loansForSpace().first;
    await t.tap(find.text(loan.title).first);
    await t.pumpAndSettle();
    // Chi tiết khoản vay mở thành hộp giữa màn (panel hẹp làm chữ bị ép),
    // panel bên phải vẫn giữ Tổng quan.
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.descendant(of: find.byType(Dialog), matching: find.text(loan.title)), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.descendant(of: panel, matching: find.text('Tổng quan vay nợ')), findsOneWidget);
    expect(find.byType(VerticalDivider), findsOneWidget);
  });

  testWidgets('So tay 1440 (vung noi dung 1200 sau thanh ben): Danh muc va Ai chi khong bi ep', (t) async {
    final state = createState(t);
    setViewport(t, const Size(1200, 900));
    await pumpHost(t, state, const NotebookHubScreen());
    expect(find.byKey(const ValueKey('hub-ledger-panel')), findsOneWidget);
    expect(t.getSize(find.byKey(const ValueKey('fin-qe-category'))).width, greaterThan(140));
    expect(t.getSize(find.byKey(const ValueKey('fin-qe-payer'))).width, greaterThan(140));
    expect(t.takeException(), isNull);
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
    await t.tap(find.text('Xoá vĩnh viễn'));
    await t.pumpAndSettle();
    expect(find.text('Sổ Đỏ Nhà Đất Thổ Cư Căn hộ A12'), findsNothing);
    expect(t.takeException(), isNull);

    // Khoá két không lỗi
    await t.tap(find.text('Khoá'));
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
