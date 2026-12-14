import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/localization/app_locale_manager.dart';
import 'core/network/api_client.dart';
import 'core/routing/app_routes.dart';
import 'core/services/fcm_service.dart';
import 'core/session/session_manager.dart';
import 'core/state/app_data_sync_manager.dart';
import 'core/theme/app_theme.dart';
import 'features/appointments/data/appointments_service.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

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

class CareIDPatientApp extends StatefulWidget {
  const CareIDPatientApp({super.key});

  static Future<void> handlePendingNotificationNavigation() async {
    final pending = FcmService.instance.consumePendingMessage();
    if (pending != null) {
      await _CareIDPatientAppState.navigateFromRemoteMessage(pending);
    }
  }

  @override
  State<CareIDPatientApp> createState() => _CareIDPatientAppState();
}

class _CareIDPatientAppState extends State<CareIDPatientApp> {
  StreamSubscription<RemoteMessage>? _openedAppSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  late bool _wasAuthenticated;

  @override
  void initState() {
    super.initState();
    _wasAuthenticated = SessionManager.instance.isAuthenticated;
    SessionManager.instance.addListener(_onSessionChanged);
    _initNotificationDeepLinking();
  }

  void _onSessionChanged() {
    final authenticated = SessionManager.instance.isAuthenticated;
    final signedOut = _wasAuthenticated && !authenticated;
    _wasAuthenticated = authenticated;
    if (!signedOut) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || SessionManager.instance.isAuthenticated) return;
      appNavigatorKey.currentState?.pushNamedAndRemoveUntil(
        AppRoutes.login,
        (route) => false,
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _initNotificationDeepLinking() async {
    _openedAppSub = FcmService.instance.onMessageOpenedApp.listen(
      navigateFromRemoteMessage,
    );

    _foregroundSub = FcmService.instance.onForegroundMessage.listen(
      (RemoteMessage message) {
        AppDataSyncManager.instance.notifyNotificationsUpdated();
        AppDataSyncManager.instance.notifyAppointmentsUpdated();
        final ctx = appNavigatorKey.currentContext;
        final hasTarget = _extractAppointmentId(message) != null ||
            _extractTreatmentOfferId(message) != null ||
            _extractCashDiscountRequestId(message) != null;
        if (ctx != null && hasTarget) {
          final title = message.notification?.title ?? 'CareID Update';
          ScaffoldMessenger.of(ctx).showSnackBar(
            SnackBar(
              content: Text(title),
              action: SnackBarAction(
                label: 'View',
                onPressed: () {
                  navigateFromRemoteMessage(message);
                },
              ),
            ),
          );
        }
      },
    );

    try {
      await FcmService.instance.initialize();
      final initialMessage =
          await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        FcmService.instance.setPendingMessage(initialMessage);
      }
    } catch (_) {
      // Firebase may not be initialized in headless widget tests.
    }
  }

  static String? _extractFromMessage(RemoteMessage message, List<String> keys) {
    final data = message.data;
    for (final key in keys) {
      final direct = data[key]?.toString().trim();
      if (direct != null && direct.isNotEmpty) return direct;
    }

    final rawMetadata = data['metadata'];
    if (rawMetadata is String && rawMetadata.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawMetadata);
        if (decoded is Map) {
          for (final key in keys) {
            final fromMeta = decoded[key]?.toString().trim();
            if (fromMeta != null && fromMeta.isNotEmpty) return fromMeta;
          }
        }
      } catch (_) {}
    } else if (rawMetadata is Map) {
      for (final key in keys) {
        final fromMeta = rawMetadata[key]?.toString().trim();
        if (fromMeta != null && fromMeta.isNotEmpty) return fromMeta;
      }
    }
    return null;
  }

  static String? _extractTreatmentOfferId(RemoteMessage message) =>
      _extractFromMessage(message, const ['treatmentOfferId', 'offerId']);

  static String? _extractAppointmentId(RemoteMessage message) =>
      _extractFromMessage(message, const ['appointmentId']);

  static String? _extractCashDiscountRequestId(RemoteMessage message) =>
      _extractFromMessage(
          message, const ['cashDiscountRequestId', 'requestId']);

  static Future<void> navigateFromRemoteMessage(RemoteMessage message) async {
    if (!SessionManager.instance.isAuthenticated) {
      FcmService.instance.setPendingMessage(message);
      appNavigatorKey.currentState?.pushNamed(AppRoutes.login);
      return;
    }

    if (SessionManager.instance.isAccessTokenExpired() &&
        !SessionManager.instance.isRefreshTokenExpired()) {
      await ApiClient.instance.refreshToken();
    }

    final appointmentId = _extractAppointmentId(message);
    if (appointmentId != null && appointmentId.isNotEmpty) {
      try {
        final apt = await AppointmentsService.instance
            .getAppointmentById(appointmentId);
        appNavigatorKey.currentState?.pushNamed(
          AppRoutes.appointmentDetails,
          arguments: apt,
        );
      } catch (_) {
        final ctx = appNavigatorKey.currentContext;
        if (ctx != null) {
          ScaffoldMessenger.of(ctx).showSnackBar(
            const SnackBar(
              content: Text('Appointment unavailable. Showing your appointments.'),
            ),
          );
        }
        appNavigatorKey.currentState?.pushNamed(AppRoutes.myAppointments);
      }
      return;
    }

    final cashDiscountId = _extractCashDiscountRequestId(message);
    if (cashDiscountId != null && cashDiscountId.isNotEmpty) {
      appNavigatorKey.currentState?.pushNamed(
        AppRoutes.cashDiscountOptions,
        arguments: {'requestId': cashDiscountId},
      );
      return;
    }

    final offerId = _extractTreatmentOfferId(message);
    if (offerId == null || offerId.isEmpty) return;

    appNavigatorKey.currentState?.pushNamed(
      AppRoutes.treatmentOfferDetails,
      arguments: {'offerId': offerId},
    );
  }

  @override
  void dispose() {
    SessionManager.instance.removeListener(_onSessionChanged);
    _openedAppSub?.cancel();
    _foregroundSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // AppLocaleScope is an InheritedNotifier wrapping AppLocaleManager.
    // language changes — no per-page ListenableBuilder needed.
    return AppLocaleScope(
      manager: AppLocaleManager.instance,
      child: MaterialApp(
        navigatorKey: appNavigatorKey,
        title: 'CareID Patient App',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        initialRoute: AppRoutes.splash,
        routes: AppRoutes.routes,
      ),
    );
  }
}
