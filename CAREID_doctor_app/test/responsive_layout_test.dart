import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:careid_doctor/core/services/session_service.dart';
import 'package:careid_doctor/core/widgets/app_bottom_nav.dart';
import 'package:careid_doctor/features/dashboard/doctor_dashboard_screen.dart';
import 'package:careid_doctor/features/appointments/appointments_overview_screen.dart';
import 'package:careid_doctor/features/profile_settings/doctor_profile_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const widths = [320.0, 360.0, 393.0, 412.0, 480.0];
  const scales = [1.0, 1.3, 1.6, 2.0];

  Future<void> pumpResponsiveWidget(
    WidgetTester tester, {
    required Size size,
    required double textScale,
    required Widget child,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          padding: const EdgeInsets.only(bottom: 16),
        ),
        child: MaterialApp(home: child),
      ),
    );
    await tester.pump(const Duration(milliseconds: 150));
  }

  group('CareID Doctor App Responsive & Accessibility Matrix', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await SessionService().clearSession();
    });

    for (final width in widths) {
      testWidgets(
          'AppBottomNav renders without overflow at ${width.toInt()}dp for Human & Vet',
          (tester) async {
        for (final isVet in [false, true]) {
          for (final scale in scales) {
            await pumpResponsiveWidget(
              tester,
              size: Size(width, 800),
              textScale: scale,
              child: Scaffold(
                bottomNavigationBar: AppBottomNav(
                  currentIndex: 0,
                  isVeterinarian: isVet,
                ),
              ),
            );
            expect(tester.takeException(), isNull);
            expect(find.text('Home'), findsOneWidget);
            expect(
              find.text(isVet ? 'Pet Patients' : 'Patients'),
              findsOneWidget,
            );
            expect(
              find.text(isVet ? 'Pet Visits' : 'Schedule'),
              findsOneWidget,
            );
            expect(find.text('Profile'), findsOneWidget);
          }
        }
      });
    }

    for (final width in [320.0, 393.0, 480.0]) {
      for (final scale in [1.0, 1.6, 2.0]) {
        testWidgets(
            'DoctorDashboardScreen (Vet) renders cleanly at ${width.toInt()}dp and ${scale}x text',
            (tester) async {
          final session = SessionService();
          await session.saveUserProfile(
            userId: 'vet-1',
            phone: '+14155550199',
            roles: ['VETERINARIAN'],
          );
          await session.saveDoctorProfile(
            doctorId: 'doc-vet-1',
            fullName: 'Dr. Elena Vet Test',
            specialization: 'Veterinary Surgery',
            facility: 'Testing Hospital',
            practiceType: 'VETERINARY_MEDICINE',
          );

          await pumpResponsiveWidget(
            tester,
            size: Size(width, 840),
            textScale: scale,
            child: const DoctorDashboardScreen(),
          );
          expect(tester.takeException(), isNull);
          expect(find.text('PET APPOINTMENTS'), findsOneWidget);
          expect(find.text('PET PATIENTS'), findsOneWidget);
        });
      }
    }

    testWidgets(
        'DoctorDashboardScreen (Human) renders cleanly in landscape 800x360 at 1.3x',
        (tester) async {
      final session = SessionService();
      await session.saveUserProfile(
        userId: 'doc-1',
        phone: '+16505550003',
        roles: ['DOCTOR'],
      );
      await session.saveDoctorProfile(
        doctorId: 'doc-h-1',
        fullName: 'Dr. Sarah Jenkins',
        specialization: 'Cardiology',
        facility: 'Metro General Hospital',
        practiceType: 'HUMAN_MEDICINE',
      );

      await pumpResponsiveWidget(
        tester,
        size: const Size(800, 360),
        textScale: 1.3,
        child: const DoctorDashboardScreen(),
      );
      expect(tester.takeException(), isNull);
      expect(find.text("TODAY'S PATIENTS"), findsOneWidget);
    });

    testWidgets('AppointmentsOverviewScreen renders cleanly at 320dp and 2.0x',
        (tester) async {
      final session = SessionService();
      await session.saveUserProfile(
        userId: 'vet-2',
        phone: '+14155550199',
        roles: ['VETERINARIAN'],
      );
      await session.saveDoctorProfile(
        doctorId: 'doc-vet-2',
        fullName: 'Dr. Elena Vet Test',
        practiceType: 'VETERINARY_MEDICINE',
      );

      await pumpResponsiveWidget(
        tester,
        size: const Size(320, 720),
        textScale: 2.0,
        child: const AppointmentsOverviewScreen(),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Pet Appointments'), findsOneWidget);
    });

    testWidgets('DoctorProfileScreen renders cleanly at 320dp and 1.6x',
        (tester) async {
      await pumpResponsiveWidget(
        tester,
        size: const Size(320, 720),
        textScale: 1.6,
        child: const DoctorProfileScreen(
          doctorName: 'Dr. Elena Vet Test',
          specialty: 'Veterinary Surgery',
          licenseNumber: 'VET-LIC-8731',
          hospitalName: 'Testing Hospital',
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Dr. Elena Vet Test'), findsOneWidget);
    });
  });
}
