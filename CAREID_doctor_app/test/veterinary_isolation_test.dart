import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:careid_doctor/core/services/session_service.dart';
import 'package:careid_doctor/core/widgets/app_bottom_nav.dart';
import 'package:careid_doctor/features/dashboard/doctor_dashboard_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Veterinary Session & UI Parity', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await SessionService().clearSession();
    });

    test('isVeterinarianSession returns true for VETERINARIAN role', () async {
      final session = SessionService();
      await session.saveUserProfile(
        userId: 'vet-user-1',
        phone: '+14155550199',
        roles: ['VETERINARIAN'],
      );
      await session.saveDoctorProfile(
        doctorId: 'vet-doc-1',
        fullName: 'Dr. Elena Vet Test',
        practiceType: 'VETERINARY_MEDICINE',
      );

      expect(await session.isVeterinarianSession(), isTrue);
    });

    test('isVeterinarianSession returns false for Human DOCTOR role', () async {
      final session = SessionService();
      await session.saveUserProfile(
        userId: 'doc-user-1',
        phone: '+16505550003',
        roles: ['DOCTOR'],
      );
      await session.saveDoctorProfile(
        doctorId: 'doc-1',
        fullName: 'Dr. Sarah Jenkins',
        practiceType: 'HUMAN_MEDICINE',
      );

      expect(await session.isVeterinarianSession(), isFalse);
    });

    testWidgets('AppBottomNav switches labels between Human and Veterinary roles',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: AppBottomNav(
              currentIndex: 0,
              isVeterinarian: true,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Patients'), findsOneWidget);
      expect(find.text('Visits'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.text('Pet Patients'), findsNothing);
      expect(find.text('Pet Visits'), findsNothing);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: AppBottomNav(
              currentIndex: 0,
              isVeterinarian: false,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Patients'), findsOneWidget);
      expect(find.text('Schedule'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.text('Pet Patients'), findsNothing);
    });

    testWidgets(
        'DoctorDashboardScreen renders shared Human Doctor layout with veterinary terminology',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final session = SessionService();
      await session.saveUserProfile(
        userId: 'vet-user-2',
        phone: '+14155550199',
        roles: ['VETERINARIAN'],
      );
      await session.saveDoctorProfile(
        doctorId: 'vet-doc-2',
        fullName: 'Dr. Elena Vet Test',
        specialization: 'Veterinary Surgery',
        facility: 'Testing Hospital',
        licenseNumber: 'VET-LIC-8731',
        practiceType: 'VETERINARY_MEDICINE',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: DoctorDashboardScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('PET APPOINTMENTS'), findsOneWidget);
      expect(find.text('PET PATIENTS'), findsOneWidget);
      expect(find.text('Find Pet Patient'), findsOneWidget);
      expect(find.text('Pet Patients'), findsWidgets);
      expect(find.text('Patients'), findsOneWidget);
      expect(find.text('Visits'), findsOneWidget);
      expect(find.text('Pet Visits'), findsNothing);
      expect(find.text('Create Treatment Offer'), findsNothing);
    });
  });
}
