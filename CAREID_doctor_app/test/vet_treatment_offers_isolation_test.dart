import 'package:careid_doctor/core/services/session_service.dart';
import 'package:careid_doctor/core/widgets/vet_route_guard.dart';
import 'package:careid_doctor/features/dashboard/doctor_dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SessionService().init();
  });

  group('SessionService.isVeterinarianSession', () {
    test('returns true for VETERINARY_MEDICINE even when JWT roles includes DOCTOR', () async {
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
      expect(await SessionService().isVeterinarianSession(), isTrue);
    });

    test('returns false for HUMAN_HEALTHCARE doctor', () async {
      await SessionService().saveUserProfile(
        userId: 'u2',
        phone: '+16505550101',
        roles: const ['DOCTOR'],
      );
      await SessionService().saveDoctorProfile(
        doctorId: 'd2',
        fullName: 'Dr. Sarah Jenkins, MD',
        specialization: 'Cardiology',
        practiceType: 'HUMAN_HEALTHCARE',
      );
      expect(await SessionService().isVeterinarianSession(), isFalse);
    });
  });

  group('VetRestrictedRouteGuard', () {
    testWidgets('blocks direct route access for veterinary doctors', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: VetRestrictedRouteGuard(
            featureName: 'Treatment Offers',
            isVeterinarianOverride: () async => true,
            child: const Scaffold(body: Text('HUMAN_OFFERS_SCREEN')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('HUMAN_OFFERS_SCREEN'), findsNothing);
      expect(find.text('Treatment Offers Unavailable'), findsOneWidget);
      expect(find.text('Return to Veterinary Dashboard'), findsOneWidget);
    });

    testWidgets('allows human doctors to open Treatment Offers routes unchanged', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: VetRestrictedRouteGuard(
            featureName: 'Treatment Offers',
            isVeterinarianOverride: () async => false,
            child: const Scaffold(body: Text('HUMAN_OFFERS_SCREEN')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('HUMAN_OFFERS_SCREEN'), findsOneWidget);
      expect(find.text('Treatment Offers Unavailable'), findsNothing);
    });
  });

  group('DoctorDashboardScreen Treatment Offer visibility', () {
    testWidgets('hides Treatment Offer workflows for veterinary doctors', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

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
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Create Treatment Offer', skipOffstage: false), findsNothing);
      expect(find.text('Treatment Offers', skipOffstage: false), findsNothing);
      expect(find.text('Accepted Treatment Offers Queue', skipOffstage: false), findsNothing);
      expect(find.text('Find Pet Patient', skipOffstage: false), findsOneWidget);
      expect(find.text('Scan QR', skipOffstage: false), findsOneWidget);
      expect(find.text('Pet Owner Messages', skipOffstage: false), findsOneWidget);
    });

    testWidgets('preserves Treatment Offer workflows for human doctors', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await SessionService().saveUserProfile(
        userId: 'u2',
        phone: '+16505550101',
        roles: const ['DOCTOR'],
      );
      await SessionService().saveDoctorProfile(
        doctorId: 'd2',
        fullName: 'Dr. Sarah Jenkins, MD',
        specialization: 'Cardiology',
        practiceType: 'HUMAN_HEALTHCARE',
      );

      await tester.pumpWidget(const MaterialApp(home: DoctorDashboardScreen()));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Create Treatment Offer', skipOffstage: false), findsOneWidget);
      expect(find.text('Treatment Offers', skipOffstage: false), findsOneWidget);
      expect(find.text('Accepted Treatment Offers Queue', skipOffstage: false), findsOneWidget);
    });
  });
}
