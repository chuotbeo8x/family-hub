import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/utils/lunar_calendar.dart';
import 'package:family_hub/core/widgets/hub_components.dart';
import 'package:family_hub/core/widgets/hub_kit.dart';
import 'package:family_hub/core/widgets/hub_lunar_date_picker.dart';
import 'package:family_hub/core/widgets/usage_limit_sheet.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('số ngày còn lại giữ chữ cũ và có bản tiếng Anh', () {
    expect(daysLeftLabel(0, vi), 'Hôm nay');
    expect(daysLeftLabel(-2, vi), 'Hôm nay');
    expect(daysLeftLabel(1, vi), 'Ngày mai');
    expect(daysLeftLabel(5, vi), 'Còn 5 ngày');
    expect(daysLeftLabel(5), 'Còn 5 ngày');
    expect(daysLeftLabel(1, en), 'Tomorrow');
    expect(daysLeftLabel(5, en), '5 days left');
  });

  test('ngày âm dương hiện đúng chữ', () {
    const pick = HubDatePick(
      byLunar: true,
      solar: SolarDate(day: 18, month: 11, year: 2026),
      lunar: LunarDate(day: 10, month: 10, year: 2026, leap: false),
    );
    const leap = HubDatePick(
      byLunar: true,
      solar: SolarDate(day: 18, month: 11, year: 2026),
      lunar: LunarDate(day: 10, month: 10, year: 2026, leap: true),
    );
    expect(pick.lunarText(vi), 'Âm 10/10');
    expect(leap.lunarText(vi), 'Âm 10/10 nhuận');
    expect(pick.solarText(vi), 'Dương 18/11/2026');
    expect(pick.lunarText(en), 'Lunar 10/10');
    expect(leap.lunarText(), 'Âm 10/10 nhuận');
  });

  test('báo khoá gói Dòng họ giữ câu cũ', () {
    final hit = clanModuleLockedHit('Quỹ họ', vi);
    expect(hit.title, 'Quỹ họ có trong gói Dòng họ');
    expect(hit.message,
        'Họ chưa bật gói nên chỉ xem được dữ liệu đã có. Liên hệ người quản lý app để mở.');
    expect(clanModuleLockedHit('Clan fund', en).title,
        'Clan fund is part of the Clan plan');
  });

  test('câu mất mạng và giờ nhanh giữ nghĩa cũ', () {
    expect(vi.offlinePendingChanges(3), 'Mất mạng · còn 3 thay đổi chưa gửi');
    expect(en.offlinePendingChanges(1), 'Offline · 1 change not sent');
    expect(en.offlinePendingChanges(2), 'Offline · 2 changes not sent');
    expect(vi.pickerTimeMorning('07:30'), 'Sáng 07:30');
    expect(vi.commonLoadMoreRemaining(12), 'Xem thêm (còn 12)');
    expect(vi.provinceNowIs('Hà Tây', 'Hà Nội'), 'Hà Tây (nay là Hà Nội)');
    expect(vi.commonOptionalLabel('Ghi chú'), 'Ghi chú (tuỳ chọn)');
  });

  testWidgets('thanh mất mạng hiện chữ tiếng Việt khi chưa có ngôn ngữ',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: HubOfflineBar(pendingCount: 2)),
    ));
    expect(find.text('Mất mạng · còn 2 thay đổi chưa gửi'), findsOneWidget);
  });
}
