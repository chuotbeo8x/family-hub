import 'dart:typed_data';

import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/theme/app_theme.dart';
import 'package:family_hub/core/utils/hub_clock.dart';
import 'package:family_hub/features/clan_fund/domain/fund_summary.dart';
import 'package:family_hub/features/clan_fund/presentation/clan_fund_screen.dart';
import 'package:family_hub/features/clan_fund/presentation/fund_summary_image.dart';
import 'package:family_hub/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// DEC-040: ảnh tóm tắt một đợt quỹ họ.
void main() {
  FamilyHubState newState() {
    final s = FamilyHubState.sample(
      storage: MemoryKeyValueStore(),
      alarmService: MockLocalAlarmService(),
    )..setSpace(AppSpace.clan);
    return s;
  }

  FundSummary summaryOf(FamilyHubState s, FundCampaign c) {
    final entries = s.fundEntriesFor(c.id);
    return FundSummary.build(
      clanName: s.spaceTitleFor(AppSpace.clan),
      campaign: s.fundCampaignById(c.id)!,
      entries: entries,
      totals: s.fundTotals(c.id),
      voidedIds: {
        for (final e in entries)
          if (s.isFundEntryVoided(e.id)) e.id
      },
    );
  }

  group('số liệu', () {
    test('khớp tổng của bản PDF, bỏ khoản chờ xác nhận và khoản đã huỷ', () {
      final s = newState();
      expect(s.canManageFund, isTrue);
      final c = s.createFundCampaign(title: 'Giỗ Tổ 2027')!;
      s.recordFundContribution(
          campaignId: c.id, personName: 'An', amount: 5000000);
      s.recordFundContribution(
          campaignId: c.id, personName: 'Bình', amount: 2000000);
      final wrong = s.recordFundContribution(
          campaignId: c.id, personName: 'Cường', amount: 900000)!;
      s.recordFundContribution(
          campaignId: c.id,
          personName: 'Dũng',
          amount: 300000,
          byTransfer: true);
      s.voidFundEntry(wrong.id, reason: 'Ghi nhầm');
      s.recordFundExpense(campaignId: c.id, title: 'Cỗ', amount: 1500000);
      final cancelled =
          s.recordFundExpense(campaignId: c.id, title: 'Hương', amount: 4000000)!;
      s.voidFundEntry(cancelled.id, reason: 'Ghi nhầm');

      final sum = summaryOf(s, c);
      final totals = s.fundTotals(c.id);
      expect(sum.collected, 7000000);
      expect(sum.collected, totals.collected);
      expect(sum.spent, 1500000);
      expect(sum.balance, totals.balance);
      expect(sum.contributors, 2);
      expect(sum.topExpenses.map((e) => e.note), ['Cỗ']);
      // An, Bình đã xác nhận; Dũng chờ; Cường đã huỷ nên không đếm.
      expect(sum.confirmedIns, 2);
      expect(sum.totalIns, 3);
      expect(sum.empty, isFalse);
    });

    test('7 khoản chi: chỉ lấy 5 khoản lớn nhất, lớn trước', () {
      final s = newState();
      final c = s.createFundCampaign(title: 'Tu sửa từ đường')!;
      s.recordFundContribution(
          campaignId: c.id, personName: 'An', amount: 100000000);
      for (var i = 1; i <= 7; i++) {
        s.recordFundExpense(
            campaignId: c.id, title: 'Khoản $i', amount: i * 100000);
      }
      final sum = summaryOf(s, c);
      expect(sum.topExpenses.map((e) => e.note),
          ['Khoản 7', 'Khoản 6', 'Khoản 5', 'Khoản 4', 'Khoản 3']);
      expect(sum.spent, 2800000);
    });

    test('đợt chưa có khoản nào', () {
      final s = newState();
      final c = s.createFundCampaign(title: 'Tảo mộ')!;
      final sum = summaryOf(s, c);
      expect(sum.empty, isTrue);
      expect(sum.collected, 0);
      expect(sum.spent, 0);
      expect(sum.balance, 0);
      expect(sum.topExpenses, isEmpty);
    });
  });

  test('chữ đếm người đúng ở cả hai ngôn ngữ', () {
    final vi = lookupAppLocalizations(const Locale('vi'));
    final en = lookupAppLocalizations(const Locale('en'));
    expect(vi.fundSummaryContributors(3), '3 người đã đóng');
    expect(en.fundSummaryContributors(1), '1 person contributed');
    expect(en.fundSummaryContributors(3), '3 people contributed');
    expect(vi.fundSummaryConfirmed(2, 3), 'Thủ quỹ đã xác nhận 2/3 khoản thu');
  });

  group('màn hình', () {
    setUp(() => hubNowOverride = () => DateTime(2026, 12, 11, 9, 30));
    tearDown(() => hubNowOverride = null);

    Future<void> pump(WidgetTester t, FamilyHubState s, Widget home) async {
      t.view.physicalSize = const Size(800, 1600);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(FamilyHubScope(
        state: s,
        child: MaterialApp(theme: AppTheme.lightTheme, home: home),
      ));
      await t.pumpAndSettle();
    }

    testWidgets('thủ quỹ thấy mục trong menu và mở được ảnh', (t) async {
      final s = newState();
      addTearDown(s.dispose);
      final c = s.createFundCampaign(title: 'Giỗ Tổ 2027')!;
      s.recordFundContribution(
          campaignId: c.id, personName: 'An', amount: 5000000);
      s.recordFundExpense(campaignId: c.id, title: 'Cỗ', amount: 1500000);
      await pump(t, s, FundCampaignScreen(campaignId: c.id));

      await t.tap(find.byIcon(Icons.more_vert_rounded));
      await t.pumpAndSettle();
      await t.tap(find.text('Chia sẻ ảnh tóm tắt'));
      await t.pumpAndSettle();

      expect(find.byType(FundSummaryScreen), findsOneWidget);
      expect(find.text('Quỹ Giỗ Tổ 2027'), findsOneWidget);
      expect(find.text('5.000.000 đ'), findsOneWidget);
      expect(find.text('3.500.000 đ'), findsOneWidget);
      expect(find.text('Cỗ'), findsOneWidget);
      expect(find.text('Lập ngày 11/12/2026 từ Gia Ký'), findsOneWidget);
    });

    testWidgets('thành viên không quản lý quỹ không thấy mục này', (t) async {
      final s = newState();
      addTearDown(s.dispose);
      final c = s.createFundCampaign(title: 'Giỗ Tổ 2027')!;
      s.setClanDuty('cm2', ClanDuty.treasurer, false);
      s.setActingMember('cm2');
      expect(s.canManageFund, isFalse);
      await pump(t, s, FundCampaignScreen(campaignId: c.id));

      await t.tap(find.byIcon(Icons.more_vert_rounded));
      await t.pumpAndSettle();
      expect(find.text('Xuất báo cáo PDF'), findsOneWidget);
      expect(find.text('Chia sẻ ảnh tóm tắt'), findsNothing);
    });

    testWidgets('đợt trống, đóng sổ, mất mạng hiện đúng câu', (t) async {
      final s = newState();
      addTearDown(s.dispose);
      final c = s.createFundCampaign(title: 'Tảo mộ')!;
      s.updateFundCampaign(c.copyWith(closed: true));
      await pump(
        t,
        s,
        FundSummaryScreen(
          summary: summaryOf(s, c),
          madeAt: DateTime(2026, 12, 11),
          asOf: DateTime(2026, 12, 10, 21, 5),
          fileName: 'a.png',
          isWeb: false,
        ),
      );
      expect(find.text('Chưa có khoản thu chi nào.'), findsOneWidget);
      expect(find.text('Đã đóng sổ'), findsOneWidget);
      expect(find.text('Số liệu đến 21:05 10/12/2026'), findsOneWidget);
      expect(find.text('Chia sẻ'), findsOneWidget);
    });

    testWidgets('chưa có khoản chi', (t) async {
      final s = newState();
      addTearDown(s.dispose);
      final c = s.createFundCampaign(title: 'Tảo mộ')!;
      s.recordFundContribution(campaignId: c.id, personName: 'An', amount: 1000);
      await pump(
        t,
        s,
        FundSummaryScreen(
          summary: summaryOf(s, c),
          madeAt: DateTime(2026, 12, 11),
          fileName: 'a.png',
          isWeb: true,
        ),
      );
      expect(find.text('Chưa có khoản chi.'), findsOneWidget);
      expect(find.textContaining('Số liệu đến'), findsNothing);
      expect(find.text('Tải ảnh'), findsOneWidget);
    });

    testWidgets('bấm Chia sẻ gửi đi một ảnh PNG', (t) async {
      final s = newState();
      addTearDown(s.dispose);
      final c = s.createFundCampaign(title: 'Giỗ Tổ 2027')!;
      s.recordFundContribution(
          campaignId: c.id, personName: 'An', amount: 5000000);
      Uint8List? sent;
      String? name;
      String? text;
      await pump(
        t,
        s,
        FundSummaryScreen(
          summary: summaryOf(s, c),
          madeAt: DateTime(2026, 12, 11),
          fileName: 'tom_tat.png',
          isWeb: false,
          sharer: (png, fileName, shareText) async {
            sent = png;
            name = fileName;
            text = shareText;
          },
        ),
      );
      await t.runAsync(() async {
        await t.tap(find.text('Chia sẻ'));
        for (var i = 0; i < 50 && sent == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await t.pump();
        }
      });
      expect(sent, isNotNull);
      // Ảnh PNG bắt đầu bằng 0x89 'P' 'N' 'G'.
      expect(sent!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      expect(name, 'tom_tat.png');
      expect(text, 'Tóm tắt quỹ Giỗ Tổ 2027');
    });
  });
}
