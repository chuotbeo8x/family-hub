import 'dart:convert';
import 'dart:io';

import 'package:family_hub/core/l10n/app_locale.dart';
import 'package:family_hub/core/notifications/device_time_zone.dart';
import 'package:family_hub/core/notifications/local_alarm_service.dart';
import 'package:family_hub/core/state/app_state.dart';
import 'package:family_hub/core/storage/local_database.dart';
import 'package:family_hub/core/utils/vn_time.dart';
import 'package:family_hub/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

// DEC-041: chọn ngôn ngữ trên máy, nhắc theo giờ nơi đang ở, ngày giỗ vẫn
// theo giờ Việt Nam.
void main() {
  tearDown(() => appLanguage.value = AppLanguage.vi);

  group('ngôn ngữ', () {
    test('mặc định tiếng Việt, kể cả máy đặt tiếng Anh', () {
      expect(appLanguage.value, AppLanguage.vi);
      expect(resolveAppLocale(AppLanguage.vi, const [Locale('en')]),
          const Locale('vi'));
    });

    test('Theo máy: máy tiếng Anh thì English, còn lại tiếng Việt', () {
      Locale r(List<Locale> l) => resolveAppLocale(AppLanguage.system, l);
      expect(r(const [Locale('en', 'US')]), const Locale('en'));
      expect(r(const [Locale('vi', 'VN')]), const Locale('vi'));
      expect(r(const [Locale('fr'), Locale('en')]), const Locale('en'));
      expect(r(const [Locale('fr')]), const Locale('vi'));
      expect(r(const []), const Locale('vi'));
    });

    test('chọn English: chữ ngoài màn hình (thông báo) cũng đổi', () async {
      final store = MemoryKeyValueStore();
      await setAppLanguage(store, AppLanguage.en);
      expect(appL10n.settingsLanguageSystem, 'Device language');
      expect(currentAppLocale(), const Locale('en'));

      appLanguage.value = AppLanguage.vi;
      await loadAppLanguage(store);
      expect(appLanguage.value, AppLanguage.en);

      await setAppLanguage(store, AppLanguage.vi);
      expect(appL10n.settingsLanguageSystem, 'Theo máy');
    });

    test('lựa chọn hỏng trên máy thì về tiếng Việt', () async {
      final store = MemoryKeyValueStore();
      await store.writeJson(appLanguageStorageKey, {'value': 'xx'});
      appLanguage.value = AppLanguage.en;
      await loadAppLanguage(store);
      expect(appLanguage.value, AppLanguage.vi);
    });
  });

  test('tệp tiếng Anh không còn câu tiếng Việt ngoài tên riêng được phép', () {
    final path = File('lib/l10n/app_en.arb').existsSync()
        ? 'lib/l10n/app_en.arb'
        : 'mobile/lib/l10n/app_en.arb';
    final en = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
    // Tên riêng, món ăn, lễ tết, từ tử vi và chữ người dùng nhập vào ô (cột
    // "Họ và tên", "Mã cha" khi nhập gia phả, thẻ "Dị ứng", "Kiêng") giữ
    // tiếng Việt.
    const allowed = [
      'Gia Ký', 'Hồ Ngọc Đức', 'Tết', 'Hùng', 'Nguyên Tiêu', 'Đoan Ngọ',
      'Hạ Nguyên', 'bánh trôi', 'bánh chay', 'bánh chưng', 'giò',
      'Kim lâu Thân', 'Kim lâu Thê', 'Kim lâu Tử', 'Kim lâu Lục súc',
      'Tam hợp', 'Lục hợp', 'Lục xung', 'Họ và tên', 'Mã cha', 'Mã', 'Dị ứng tôm',
      'Kiêng mỡ', 'Dị ứng', 'Kiêng', 'Nguyễn Văn Bình', 'Nguyễn Thị Hoa',
      'nữ', 'Tiếng Việt', ' đ',
    ];
    final vi = RegExp(
        '[àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ'
        'ÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴÈÉẸẺẼÊỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠÙÚỤỦŨƯỪỨỰỬỮỲÝỴỶỸĐ]');
    final left = <String>[];
    en.forEach((k, v) {
      if (k.startsWith('@') || v is! String) return;
      var text = v;
      for (final a in allowed) {
        text = text.replaceAll(a, '');
      }
      if (vi.hasMatch(text)) left.add('$k: $v');
    });
    expect(left, isEmpty);
  });

  group('giờ Việt Nam', () {
    final vi = lookupAppLocalizations(const Locale('vi'));
    final en = lookupAppLocalizations(const Locale('en'));

    test('máy ở giờ Việt Nam: không có dòng giờ Việt Nam', () {
      expect(vnTimeLine(DateTime(2026, 3, 14), vi,
              deviceOffset: const Duration(hours: 7)),
          isNull);
    });

    test('ở New York: sáng thứ Bảy Việt Nam là tối thứ Sáu', () {
      final day = DateTime(2026, 3, 14); // thứ Bảy
      expect(
        vnTimeLine(day, vi, deviceOffset: const Duration(hours: -4)),
        'Ở Việt Nam là sáng Thứ 7 14/03; chỗ bạn là tối Thứ 6 13/03',
      );
      expect(
        vnTimeLine(day, en, deviceOffset: const Duration(hours: -4)),
        'In Vietnam: Saturday 14/03, morning. Where you are: Friday 13/03, evening.',
      );
    });

    test('ở Úc: cùng ngày, sớm hơn Việt Nam', () {
      expect(
        vnTimeLine(DateTime(2026, 3, 14), vi,
            deviceOffset: const Duration(hours: 11)),
        'Ở Việt Nam là sáng Thứ 7 14/03; chỗ bạn là trưa Thứ 7 14/03',
      );
    });
  });

  group('múi giờ đặt nhắc', () {
    setUpAll(tz_data.initializeTimeZones);

    String pick(Duration jan, Duration jul, [String? abbr]) =>
        pickDeviceTimeZoneName(
          locations: tz.timeZoneDatabase.locations.values,
          year: 2026,
          januaryOffset: jan,
          julyOffset: jul,
          abbreviation: abbr,
        );

    int offsetHours(String name, int month) => tz
            .getLocation(name)
            .timeZone(DateTime.utc(2026, month, 15).millisecondsSinceEpoch)
            .offset ~/
        3600000;

    test('máy ở giờ Việt Nam giữ giờ Việt Nam', () {
      expect(pick(const Duration(hours: 7), const Duration(hours: 7)),
          vnTimeZoneName);
    });

    test('máy ở New York: chọn múi giờ có đổi giờ mùa hè giống vậy', () {
      final name =
          pick(const Duration(hours: -5), const Duration(hours: -4), 'EST');
      expect(offsetHours(name, 1), -5);
      expect(offsetHours(name, 7), -4);
      expect(name.startsWith('Etc/'), isFalse);
    });

    test('giờ lệch nửa tiếng (Ấn Độ) cũng chọn được', () {
      final name = pick(const Duration(hours: 5, minutes: 30),
          const Duration(hours: 5, minutes: 30));
      expect(
          tz
              .getLocation(name)
              .timeZone(DateTime.utc(2026, 1, 15).millisecondsSinceEpoch)
              .offset,
          const Duration(hours: 5, minutes: 30).inMilliseconds);
    });

    test('không có múi nào khớp: giữ giờ Việt Nam', () {
      expect(pick(const Duration(hours: 7, minutes: 7), Duration.zero),
          vnTimeZoneName);
    });

    test('đổi múi giờ thì ghi lại để đặt lại nhắc một lần', () async {
      final alarms = MockLocalAlarmService();
      final store = MemoryKeyValueStore();
      final s = FamilyHubState(storage: store, alarmService: alarms);
      addTearDown(s.dispose);
      await s.loadFromStorage();

      await s.syncAlarmTimeZone();
      expect(await store.readJson('alarm_time_zone'), isNull);

      alarms.timeZoneName = 'America/New_York';
      await s.syncAlarmTimeZone();
      expect(await store.readJson('alarm_time_zone'),
          {'name': 'America/New_York'});

      alarms.timeZoneName = vnTimeZoneName;
      await s.syncAlarmTimeZone();
      expect(await store.readJson('alarm_time_zone'), {'name': vnTimeZoneName});
    });
  });
}
