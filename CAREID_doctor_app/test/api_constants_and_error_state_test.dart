import 'package:careid_doctor/core/constants/api_constants.dart';
import 'package:careid_doctor/core/services/session_service.dart';
import 'package:careid_doctor/features/dashboard/doctor_dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Doctor App ApiConstants', () {
    test('uses local backend URL in debug/test mode', () {
      expect(ApiConstants.isUsingLocalBackend, isTrue);
      expect(ApiConstants.baseUrl, 'http://127.0.0.1:3001/api/v1');
    });
  });

  group('DoctorDashboardScreen error & loading states', () {
    testWidgets('shows network error classification and -- instead of 0 on failed API call', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await SessionService().init();
      await SessionService().saveUserProfile(
        userId: 'u1',
        phone: '+918114794703',
        roles: const ['DOCTOR'],
      );
      await SessionService().saveDoctorProfile(
        doctorId: 'd1',
        fullName: 'Dr. Biswann Prhan',
        specialization: 'Veterinary Medicine',
        practiceType: 'VETERINARY_MEDICINE',
      );

      await tester.pumpWidget(const MaterialApp(home: DoctorDashboardScreen()));
      // Allow TestWidgetsFlutterBinding HttpClient (400) to settle
      await tester.pumpAndSettle(const Duration(milliseconds: 500));

      expect(find.text('--'), findsWidgets);
      expect(find.text('Retry'), findsOneWidget);
    });
  });
}
