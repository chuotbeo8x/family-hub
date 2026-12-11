// Cửa vào của trang quản trị hệ thống (build riêng thành site khác):
// flutter build web -t lib/main_admin.dart -o build/web_admin
import 'package:flutter/material.dart';

import 'admin/admin_api.dart';
import 'admin/admin_app.dart';
import 'core/auth/firebase_auth_service.dart';
import 'core/cloud/firebase_bootstrap.dart';
import 'core/l10n/app_locale.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseBootstrap.init()
      .timeout(const Duration(seconds: 8), onTimeout: () => false)
      .catchError((_) => false);
  if (!FirebaseBootstrap.isReady) {
    runApp(MaterialApp(
      locale: kAppLocale,
      supportedLocales: kAppSupportedLocales,
      localizationsDelegates: kAppLocalizationsDelegates,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
              child: Text(context.l10n.adminFirebaseNotConnected)),
        ),
      ),
    ));
    return;
  }
  runApp(AdminApp(auth: FirebaseAuthService(), api: CloudFunctionsAdminApi()));
}
