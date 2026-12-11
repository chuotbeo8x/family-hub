import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:family_hub/core/state/care_models.dart';
import 'package:family_hub/core/state/clan_fund_models.dart';
import 'package:family_hub/core/state/extra_module_models.dart';
import 'package:family_hub/core/state/identity_models.dart';
import 'package:family_hub/core/state/settings_models.dart';
import 'package:family_hub/l10n/app_localizations.dart';

void main() {
  final vi = lookupAppLocalizations(const Locale('vi'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('nhãn trong các mẫu dữ liệu giữ nghĩa cũ', () {
    expect(ClanDuty.treasurer.label, 'Thủ quỹ');
    expect(ClanDuty.rites.rights, 'Văn khấn, bài Nếp nhà, lịch giỗ chung của họ');
    expect(CalendarSourceType.anniversary.label, 'Giỗ chạp');
    expect(CalendarSourceType.vehicle.labelIn(en), 'Vehicles');
    expect(RelationPresets.groupFor('Khác'), 'Tuỳ chỉnh');
    expect(RelationPresets.groupFor('Bà nội'), 'Bố mẹ, Ông bà & Tiền nhân');
    expect(RelationPresets.groupFor('Con trai', en), 'Spouse, children & grandchildren');
    expect(TaskGroup.noDue.label, 'Không có hạn');
    expect(PersonLifecycleStatus.invited.description, 'Đã gửi mã, chờ người thân nhận');
    expect(AuthProviderType.google.label, 'Tài khoản Google');
    expect(PersonGender.other.label, 'Khác');
  });

  test('mã đã lưu giữ nguyên, chỉ chữ hiện ra theo ngôn ngữ', () {
    expect(fundModeLabels.keys, ['household', 'dinh', 'free']);
    expect(fundModeLabels['dinh'], vi.clanFundModeDinh);
    expect(prayerOccasionLabels.keys, ['Giỗ', 'Rằm', 'Tết', 'Giao Thừa', 'Ông Táo']);
    expect(prayerOccasionLabels['Tết'], 'Tết Nguyên Đán');
  });

  test('cảnh báo chỉ số và lịch lặp giữ nghĩa cũ', () {
    const r = VitalReading(id: 'x', personName: 'Bà', kind: 'sugar', value: 3.5, atIso: '2026-12-01');
    expect(vitalWarning(r), 'Đường huyết thấp');
    expect(vitalWarning(r, l10n: en), 'Low blood sugar');
    expect(vi.taskEveryHours(2, '08', '20'), 'Mỗi 2h (08h–20h)');
    expect(vi.taskLunarDays('Mùng 1, Rằm'), 'Mùng 1, Rằm âm lịch');
  });
}
