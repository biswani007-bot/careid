import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/localization/app_locale_manager.dart';
import 'core/routing/app_routes.dart';
import 'core/services/fcm_service.dart';
import 'core/session/session_manager.dart';
import 'core/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppLocaleManager.instance.init();
  await SessionManager.instance.init();
  unawaited(FcmService.instance.initialize());
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  runApp(const CareIDPatientApp());
}

class CareIDPatientApp extends StatelessWidget {
  const CareIDPatientApp({super.key});

  @override
  Widget build(BuildContext context) {
    // AppLocaleScope is an InheritedNotifier wrapping AppLocaleManager.
    // language changes — no per-page ListenableBuilder needed.
    return AppLocaleScope(
      manager: AppLocaleManager.instance,
      child: MaterialApp(
        title: 'CareID Patient App',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        initialRoute: AppRoutes.splash,
        routes: AppRoutes.routes,
      ),
    );
  }
}
