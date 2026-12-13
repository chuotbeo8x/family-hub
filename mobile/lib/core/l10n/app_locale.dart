import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../../l10n/app_localizations.dart';
import '../storage/local_database.dart';

export '../../l10n/app_localizations.dart' show AppLocalizations;

/// Ngôn ngữ của app (DEC-041).
///
/// Chữ hiển thị lấy từ tệp ngôn ngữ `lib/l10n/app_<ngôn ngữ>.arb` qua
/// [AppLocalizations] (`context.l10n.tenKhoa`), không viết thẳng trong code.
///
/// Mặc định tiếng Việt cho mọi máy, kể cả máy đặt tiếng Anh. Người dùng
/// chọn English hoặc Theo máy trong Cài đặt; mỗi máy chọn riêng.
const Locale kAppLocale = Locale('vi');
const Locale kAppLocaleEn = Locale('en');

const List<Locale> kAppSupportedLocales = [kAppLocale, kAppLocaleEn];

/// Lựa chọn ngôn ngữ trên máy.
enum AppLanguage { vi, en, system }

/// Lựa chọn đang dùng. Đổi giá trị là app đổi ngôn ngữ ngay.
final ValueNotifier<AppLanguage> appLanguage = ValueNotifier(AppLanguage.vi);

const String appLanguageStorageKey = 'app_language';

/// "Theo máy": máy đặt tiếng Anh (ngôn ngữ đầu tiên là `en`) thì English,
/// còn lại tiếng Việt.
Locale resolveAppLocale(AppLanguage choice, Iterable<Locale> deviceLocales) {
  switch (choice) {
    case AppLanguage.vi:
      return kAppLocale;
    case AppLanguage.en:
      return kAppLocaleEn;
    case AppLanguage.system:
      for (final l in deviceLocales) {
        if (l.languageCode == 'vi') return kAppLocale;
        if (l.languageCode == 'en') return kAppLocaleEn;
      }
      return kAppLocale;
  }
}

/// Ngôn ngữ app đang dùng trên máy này.
Locale currentAppLocale() => resolveAppLocale(
    appLanguage.value, ui.PlatformDispatcher.instance.locales);

/// Tên tháng ngắn ([month] từ 1 đến 12) theo ngôn ngữ app: "Th12", "Dec".
String monthShortLabel(AppLocalizations l10n, int month) {
  final names = l10n.calendarMonthShortNames.split(',');
  if (month < 1 || month > names.length) return '$month';
  return names[month - 1];
}

/// Dữ liệu gửi khi gọi hàm máy chủ, kèm ngôn ngữ app đang dùng (`lang`) để
/// máy chủ trả câu báo lỗi đúng ngôn ngữ (DEC-042).
Map<String, dynamic> withAppLang(Map<String, dynamic> payload) => {
      ...payload,
      'lang': currentAppLocale().languageCode,
    };

/// Đọc lựa chọn đã lưu trên máy. Chưa chọn hoặc lỗi đọc: tiếng Việt.
Future<void> loadAppLanguage(LocalKeyValueStore store) async {
  try {
    final saved = await store.readJson(appLanguageStorageKey);
    final name = saved?['value'];
    appLanguage.value = AppLanguage.values.firstWhere(
      (l) => l.name == name,
      orElse: () => AppLanguage.vi,
    );
  } catch (_) {
    appLanguage.value = AppLanguage.vi;
  }
}

/// Đổi ngôn ngữ ngay và lưu lại trên máy.
Future<void> setAppLanguage(LocalKeyValueStore store, AppLanguage choice) async {
  appLanguage.value = choice;
  try {
    await store.writeJson(appLanguageStorageKey, {'value': choice.name});
  } catch (_) {}
}

/// Mọi MaterialApp dùng chung danh sách này: chữ của app và chữ do Flutter
/// tự vẽ (menu Sao chép/Dán, bộ chọn ngày giờ, tooltip nút quay lại...).
const List<LocalizationsDelegate<dynamic>> kAppLocalizationsDelegates = [
  AppLocalizations.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

extension AppL10nContext on BuildContext {
  /// Chữ của app theo ngôn ngữ đang dùng. Màn hình dựng trong MaterialApp
  /// thiếu [kAppLocalizationsDelegates] (một số test) thì dùng ngôn ngữ mặc
  /// định thay vì báo lỗi.
  AppLocalizations get l10n =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ?? appL10n;
}

/// Tên ngắn của thứ trong tuần (T2…CN), [weekday] theo [DateTime] (1 = thứ Hai).
String weekdayShortName(int weekday, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (weekday) {
    DateTime.monday => t.commonWeekdayShortMon,
    DateTime.tuesday => t.commonWeekdayShortTue,
    DateTime.wednesday => t.commonWeekdayShortWed,
    DateTime.thursday => t.commonWeekdayShortThu,
    DateTime.friday => t.commonWeekdayShortFri,
    DateTime.saturday => t.commonWeekdayShortSat,
    DateTime.sunday => t.commonWeekdayShortSun,
    _ => '',
  };
}

/// Tên đầy đủ của thứ trong tuần (Thứ 2…Chủ nhật), [weekday] theo [DateTime].
String weekdayName(int weekday, [AppLocalizations? l10n]) {
  final t = l10n ?? appL10n;
  return switch (weekday) {
    DateTime.monday => t.commonWeekdayMon,
    DateTime.tuesday => t.commonWeekdayTue,
    DateTime.wednesday => t.commonWeekdayWed,
    DateTime.thursday => t.commonWeekdayThu,
    DateTime.friday => t.commonWeekdayFri,
    DateTime.saturday => t.commonWeekdaySat,
    DateTime.sunday => t.commonWeekdaySun,
    _ => '',
  };
}

/// Chữ của app ở nơi không có [BuildContext] (dịch vụ, trạng thái, thông báo
/// trên máy). Trong màn hình thì dùng `context.l10n`.
AppLocalizations get appL10n => lookupAppLocalizations(currentAppLocale());
