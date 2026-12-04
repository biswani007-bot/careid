import 'package:careid_doctor/core/services/session_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'qr_doctor_e2e_fixtures.dart';
import 'qr_doctor_env_guard.dart';

/// Seeds and resets `SessionService` + platform channels + font runtime fetching
/// for isolated Doctor App QR Secure Scan widget E2E tests.
class QrDoctorSessionHelper {
  static Future<void> seedDoctorSession({
    String accessToken = 'e2e-doctor-jwt-token',
    String refreshToken = 'e2e-doctor-refresh-token',
    String userId = 'doc-user-e2e-001',
    String doctorId = 'doc-profile-e2e-001',
    String doctorName = 'Dr. Vikram Rao',
    String specialization = 'Internal Medicine',
    String facility = 'CareID E2E General Hospital',
    String licenseNumber = 'E2E-MED-4021',
    String phone = QrDoctorE2eFixtures.doctorPhone,
    String practiceType = 'HUMAN_HEALTHCARE',
    List<String> roles = const ['DOCTOR'],
    List<String> recentPatientIds = const [],
  }) async {
    QrDoctorEnvGuard.assertSyntheticPhone(phone);
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({
      'careid_doctor_access_token': accessToken,
      'careid_doctor_refresh_token': refreshToken,
      'careid_doctor_user_id': userId,
      'careid_doctor_profile_id': doctorId,
      'careid_doctor_name': doctorName,
      'careid_doctor_specialization': specialization,
      'careid_doctor_facility': facility,
      'careid_doctor_license': licenseNumber,
      'careid_doctor_phone': phone,
      'careid_doctor_roles': roles,
      'careid_doctor_practice_type': practiceType,
      'careid_recent_patient_ids': recentPatientIds,
    });
    await SessionService().init();
    await SessionService().saveAuthTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
    await SessionService().saveUserProfile(
      userId: userId,
      phone: phone,
      roles: roles,
    );
    await SessionService().saveDoctorProfile(
      doctorId: doctorId,
      fullName: doctorName,
      specialization: specialization,
      facility: facility,
      licenseNumber: licenseNumber,
      practiceType: practiceType,
    );
  }

  static Future<void> clearSession() async {
    SharedPreferences.setMockInitialValues({});
    await SessionService().clearSession();
  }
}

/// Mocks `mobile_scanner` and `url_launcher` platform channels so real
/// `LiveQrScannerScreen` and `AccessDeniedScreen` widgets pump cleanly in
/// headless `flutter test` without invoking native plugins or outbound links.
class QrPlatformChannelSpy {
  static const String mobileScannerMethods =
      'dev.steenbakker.mobile_scanner/scanner/method';
  static const String urlLauncherChannel = 'plugins.flutter.io/url_launcher';

  final List<MethodCall> recordedCalls = [];

  void install() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    messenger.setMockMethodCallHandler(
      const MethodChannel(mobileScannerMethods),
      (MethodCall call) async {
        recordedCalls.add(call);
        if (call.method == 'start') {
          return <String, dynamic>{
            'textureId': 1,
            'size': <String, dynamic>{'width': 1080.0, 'height': 1920.0},
            'torchable': true,
            'numberOfCameras': 1,
          };
        }
        return null;
      },
    );

    messenger.setMockMethodCallHandler(
      const MethodChannel(urlLauncherChannel),
      (MethodCall call) async {
        recordedCalls.add(call);
        return false; // Never launch scanned URLs externally
      },
    );
  }

  void dispose() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel(mobileScannerMethods),
      null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel(urlLauncherChannel),
      null,
    );
  }
}
