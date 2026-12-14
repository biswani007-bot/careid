import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../../main.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/care_id_brand_logo.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/network/api_client.dart';
import '../../data/auth_service.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import '../../../../core/utils/document_capture_session_manager.dart';
import '../../../../core/utils/document_picker_helper.dart';

/// Page 1: Splash Screen
/// Figma Frame: `Splash_Screen` (node-id `20:25191`)
/// Dimensions: 390 x 884
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  bool _canNavigate = false;

  @override
  void initState() {
    super.initState();
    _startInitialization();
  }

  void _startInitialization() async {
    // 1. Immediately check for pending camera capture session or Android lost data
    // BEFORE starting any artificial splash delay, preventing visible flash of splash
    try {
      final pendingSession = await DocumentCaptureSessionManager.instance
          .checkAndRestoreSession()
          .timeout(const Duration(seconds: 2));
      if (mounted && pendingSession != null && pendingSession['imageBytes'] != null) {
        Navigator.of(context).pushReplacementNamed(
          AppRoutes.capturedDocumentPreview,
          arguments: pendingSession,
        );
        return;
      }

      final lostData = await DocumentPickerHelper.instance
          .retrieveLostData()
          .timeout(const Duration(seconds: 2));
      if (mounted && lostData != null && lostData.document != null) {
        final doc = lostData.document!;
        final recordedCategory = await DocumentCaptureSessionManager.instance.getPendingCategory() ?? 'GENERAL_MEDICAL';
        Navigator.of(context).pushReplacementNamed(
          AppRoutes.capturedDocumentPreview,
          arguments: {
            'imageBytes': doc.bytes,
            'filename': doc.name,
            'mimeType': doc.mimeType,
            'category': recordedCategory,
          },
        );
        return;
      }
    } catch (_) {
      // Continue to normal initialization if session check fails
    }

    try {
      await SessionManager.instance.init().timeout(const Duration(seconds: 3));

      if (SessionManager.instance.isAuthenticated) {
        // Check if access token is expired
        if (SessionManager.instance.isAccessTokenExpired()) {
          if (!SessionManager.instance.isRefreshTokenExpired()) {
            // Attempt auto-refresh with existing valid refresh token
            await ApiClient.instance.refreshToken().timeout(const Duration(seconds: 4));
          } else {
            // Both access and refresh tokens expired -> clear invalid session
            await SessionManager.instance.clearSession(revokeDeviceToken: false);
          }
        }

        if (SessionManager.instance.isAuthenticated) {
          // Preload authoritative patient profile in background/short timeout so splash never stalls
          try {
            await DemoPatientProfileStore.instance
                .loadFromBackend()
                .timeout(const Duration(seconds: 3));
          } catch (_) {
            // Network failure or slow response: preserve session for home entry
          }
        }
      }
    } catch (_) {
      // Offline fallback: keep session state
    }

    _canNavigate = true;
    _navigateToNext();
  }

  void _navigateToNext() async {
    if (!mounted || !_canNavigate || ModalRoute.of(context)?.isCurrent == false) return;

    if (SessionManager.instance.isAuthenticated) {
      const String customRoute = String.fromEnvironment('INITIAL_ROUTE');
      if (customRoute.isNotEmpty && AppRoutes.routes.containsKey(customRoute)) {
        Navigator.of(context).pushReplacementNamed(customRoute);
        return;
      }
      final defaultRoute = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
      if (defaultRoute.isNotEmpty &&
          defaultRoute != '/' &&
          defaultRoute != '/welcome' &&
          AppRoutes.routes.containsKey(defaultRoute)) {
        Navigator.of(context).pushReplacementNamed(defaultRoute);
        return;
      }
      Navigator.of(context).pushReplacementNamed(AppRoutes.home);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        CareIDPatientApp.handlePendingNotificationNavigation();
      });
    } else {
      Navigator.of(context).pushReplacementNamed(AppRoutes.welcome);
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final logoWidth = (screenSize.width * 0.62).clamp(180.0, 260.0);

    return Scaffold(
      backgroundColor: Colors.white,
      body: GestureDetector(
        onTap: _navigateToNext,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Healthcare team & family hero background
            Image.asset(
              CareIdBrandLogo.splashHeroAsset,
              fit: BoxFit.cover,
              alignment: const Alignment(0.0, -0.25),
            ),

            // Subtle bottom gradient only where needed for logo readability
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.50, 0.78, 1.0],
                  colors: [
                    Colors.transparent,
                    Colors.transparent,
                    Colors.white.withValues(alpha: 0.72),
                    Colors.white.withValues(alpha: 0.94),
                  ],
                ),
              ),
            ),

            // Bottom Safe-Area Transparent Branded Lockup + Loading Indicator
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    CareIdBrandLogo(
                      width: logoWidth,
                      height: logoWidth * 0.50,
                    ),
                    const SizedBox(height: 14),
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.6,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
