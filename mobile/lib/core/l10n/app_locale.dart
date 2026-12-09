import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// Ngôn ngữ của app. Chữ của app đang viết thẳng tiếng Việt; phần này để
/// chữ do Flutter tự vẽ (menu Sao chép/Dán, bộ chọn ngày giờ, tooltip nút
/// quay lại...) cũng hiện tiếng Việt. Mọi MaterialApp dùng chung ba hằng này.
const Locale kAppLocale = Locale('vi');

const List<Locale> kAppSupportedLocales = [kAppLocale];

const List<LocalizationsDelegate<dynamic>> kAppLocalizationsDelegates = [
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];
