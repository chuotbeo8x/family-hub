import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../../l10n/app_localizations.dart';

export '../../l10n/app_localizations.dart' show AppLocalizations;

/// Ngôn ngữ của app.
///
/// Chữ hiển thị mới lấy từ tệp ngôn ngữ `lib/l10n/app_<ngôn ngữ>.arb` qua
/// [AppLocalizations] (`context.l10n.tenKhoa`), không viết thẳng trong code.
/// Chữ cũ còn viết thẳng được chuyển dần theo từng khu vực.
///
/// App đang cố định tiếng Việt cho tới khi chuyển xong chữ cũ; bản tiếng Anh
/// (`app_en.arb`) đi kèm để mỗi khoá mới đều có đủ hai ngôn ngữ.
const Locale kAppLocale = Locale('vi');

const List<Locale> kAppSupportedLocales = [kAppLocale];

/// Mọi MaterialApp dùng chung danh sách này: chữ của app và chữ do Flutter
/// tự vẽ (menu Sao chép/Dán, bộ chọn ngày giờ, tooltip nút quay lại...).
const List<LocalizationsDelegate<dynamic>> kAppLocalizationsDelegates = [
  AppLocalizations.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

extension AppL10nContext on BuildContext {
  /// Chữ của app theo ngôn ngữ đang dùng.
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// Chữ của app ở nơi không có [BuildContext] (dịch vụ, trạng thái, thông báo
/// trên máy). Trong màn hình thì dùng `context.l10n`.
AppLocalizations get appL10n => lookupAppLocalizations(kAppLocale);
