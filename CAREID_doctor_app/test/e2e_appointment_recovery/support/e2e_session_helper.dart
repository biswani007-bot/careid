import 'package:careid_doctor/core/services/session_service.dart';
import 'package:careid_doctor/core/widgets/doctor_avatar_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

class E2eSessionHelper {
  static Future<void> seedDoctorSession({
    String accessToken = 'e2e-doctor-jwt-token',
    String refreshToken = 'e2e-doctor-refresh-token',
    String userId = 'doc-user-e2e-001',
    String doctorId = 'doc-profile-e2e-001',
    String doctorName = 'Dr. E2E Attending',
    String specialization = 'Cardiology',
    String facility = 'E2E Metro Clinic',
    String licenseNumber = 'E2E-LIC-101',
    String phone = '+16505559201',
    String practiceType = 'HUMAN_HEALTHCARE',
    List<String> recentPatientIds = const [],
  }) async {
    DoctorAvatarWidget.invalidateCache();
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
      roles: ['DOCTOR'],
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
    DoctorAvatarWidget.invalidateCache();
    SharedPreferences.setMockInitialValues({});
    await SessionService().clearSession();
  }
}
