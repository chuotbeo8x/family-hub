import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/services/native_actions_service.dart';
import 'package:family_hub/core/state/clan_fund_models.dart';
import 'package:family_hub/features/genealogy/data/genealogy_state.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ba tệp PDF (sách gia phả, lịch giỗ, báo cáo quỹ) lấy chữ từ tệp ngôn ngữ
/// (gói A): dựng được ở cả tiếng Việt và tiếng Anh, kể cả chữ có tham số.
void main() {
  const members = [
    ClanMember(
      id: 'p1',
      name: 'Nguyễn Văn A',
      relation: 'Ông',
      branch: 'Chi 1',
      generation: 1,
      isAlive: false,
      deathLunarDay: 12,
      deathLunarMonth: 3,
    ),
    ClanMember(
      id: 'p2',
      name: 'Nguyễn Văn B',
      relation: 'Bố',
      branch: 'Chi 1',
      generation: 2,
      birthYear: 1960,
      isAlive: true,
    ),
  ];
  const campaign = FundCampaign(
    id: 'c1',
    title: 'Xây nhà thờ',
    goal: 5000000,
    deadline: '01/03/2027',
  );
  const entries = [
    FundEntry(
      id: 'e1',
      campaignId: 'c1',
      kind: 'in',
      personName: 'Bác Hai',
      amount: 2000000,
      atIso: '2026-12-01T00:00:00Z',
      confirmed: false,
    ),
    FundEntry(
      id: 'e2',
      campaignId: 'c1',
      kind: 'out',
      personName: 'Thủ quỹ',
      amount: 500000,
      note: 'Mua gạch',
      atIso: '2026-12-02T00:00:00Z',
    ),
    FundEntry(
      id: 'e3',
      campaignId: 'c1',
      kind: 'void',
      personName: 'Thủ quỹ',
      amount: 100000,
      note: 'Ghi nhầm',
      atIso: '2026-12-03T00:00:00Z',
    ),
  ];
  const totals = FundTotals(
    collected: 2000000,
    spent: 500000,
    pending: 0,
    contributors: 1,
  );

  for (final lang in [AppLanguage.vi, AppLanguage.en]) {
    test('dựng đủ ba tệp PDF bằng ${lang.name}', () async {
      appLanguage.value = lang;
      addTearDown(() => appLanguage.value = AppLanguage.vi);

      expect(
        await NativeActionsService.generateAndShareGenealogyPdf(
          clanName: 'Họ Nguyễn',
          members: members,
          clanHeadName: 'Nguyễn Văn A',
          hometown: 'Thanh Hoá',
          heritageAppendix: const [
            (title: 'Nếp nhà', author: 'Bác Cả', content: 'Kính trên nhường dưới'),
          ],
          shareImmediately: false,
        ),
        endsWith('.pdf'),
      );
      expect(
        await NativeActionsService.generateAndShareAnniversaryCalendarPdf(
          clanName: 'Họ Nguyễn',
          members: members,
          year: 2027,
          clanHeadName: 'Nguyễn Văn A',
          hometown: 'Thanh Hoá',
          shareImmediately: false,
        ),
        endsWith('.pdf'),
      );
      expect(
        await NativeActionsService.generateAndShareFundReportPdf(
          clanName: 'Họ Nguyễn',
          campaign: campaign,
          entries: entries,
          totals: totals,
          voidedIds: const {'e1'},
          shareImmediately: false,
        ),
        endsWith('.pdf'),
      );
    });
  }

  test('tên tháng ngắn theo ngôn ngữ app', () {
    appLanguage.value = AppLanguage.en;
    addTearDown(() => appLanguage.value = AppLanguage.vi);
    expect(monthShortLabel(appL10n, 12), 'Dec');
    appLanguage.value = AppLanguage.vi;
    expect(monthShortLabel(appL10n, 3), 'Th3');
    expect(monthShortLabel(appL10n, 13), '13');
  });
}
