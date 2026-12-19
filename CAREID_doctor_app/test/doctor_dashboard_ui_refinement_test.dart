import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/features/dashboard/doctor_dashboard_screen.dart';

void main() {
  test('resolveGreeting returns correct time-of-day greeting without Dr.', () {
    expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 19, 5, 0)), 'Good Morning');
    expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 19, 11, 59)), 'Good Morning');
    expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 19, 12, 0)), 'Good Afternoon');
    expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 19, 16, 59)), 'Good Afternoon');
    expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 19, 17, 0)), 'Good Evening');
    expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 19, 20, 59)), 'Good Evening');
    expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 19, 21, 0)), 'Good Night');
    expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 19, 4, 59)), 'Good Night');
  });

  test('formatDoctorDisplayName prefixes Dr. exactly once', () {
    expect(DoctorDashboardScreen.formatDoctorDisplayName('Victor Van Doom'), 'Dr. Victor Van Doom');
    expect(DoctorDashboardScreen.formatDoctorDisplayName('Dr. Victor Van Doom'), 'Dr. Victor Van Doom');
    expect(DoctorDashboardScreen.formatDoctorDisplayName('dr. Dr. Victor Van Doom'), 'Dr. Victor Van Doom');
    expect(DoctorDashboardScreen.formatDoctorDisplayName(''), 'Dr. Doctor');
  });

  for (final width in [360.0, 393.0, 412.0]) {
    testWidgets('DoctorDashboardScreen renders 2x2 action grid cleanly at ${width.toInt()}dp',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'careid_doctor_name': 'Dr. Victor Van Doom',
        'careid_doctor_specialization': 'Orthopedics',
      });

      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final navigatedRoutes = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: DoctorDashboardScreen(
            clock: () => DateTime(2026, 12, 19, 9, 30),
          ),
          onGenerateRoute: (settings) {
            navigatedRoutes.add(settings.name ?? '');
            return MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(),
                body: Text('Route: ${settings.name}'),
              ),
            );
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Good Morning'), findsOneWidget);
      expect(find.text('Dr. Victor Van Doom'), findsOneWidget);
      expect(find.byKey(const Key('doctor_dashboard_action_grid')), findsOneWidget);

      final msgFinder = find.byKey(const Key('dashboard_action_patient_messages'));
      final createFinder = find.byKey(const Key('dashboard_action_create_offer'));
      final offersFinder = find.byKey(const Key('dashboard_action_treatment_offers'));
      final acceptedFinder = find.byKey(const Key('dashboard_action_accepted_offers'));

      expect(msgFinder, findsOneWidget);
      expect(createFinder, findsOneWidget);
      expect(offersFinder, findsOneWidget);
      expect(acceptedFinder, findsOneWidget);

      // Verify 2x2 geometry and equal card dimensions
      final msgRect = tester.getRect(msgFinder);
      final createRect = tester.getRect(createFinder);
      final offersRect = tester.getRect(offersFinder);
      final acceptedRect = tester.getRect(acceptedFinder);

      expect(msgRect.top, closeTo(createRect.top, 0.5));
      expect(offersRect.top, closeTo(acceptedRect.top, 0.5));
      expect(offersRect.top, greaterThan(msgRect.bottom));
      expect(msgRect.left, closeTo(offersRect.left, 0.5));
      expect(createRect.left, closeTo(acceptedRect.left, 0.5));
      expect(createRect.left, greaterThan(msgRect.right));

      expect(msgRect.width, closeTo(createRect.width, 0.5));
      expect(offersRect.width, closeTo(acceptedRect.width, 0.5));
      expect(msgRect.width, closeTo(offersRect.width, 0.5));
      expect(msgRect.height, closeTo(createRect.height, 0.5));
      expect(offersRect.height, closeTo(acceptedRect.height, 0.5));
      expect(msgRect.height, closeTo(offersRect.height, 0.5));

      // Verify filled gradient backgrounds, white icons, and white titles
      for (final keyStr in [
        'dashboard_action_patient_messages',
        'dashboard_action_create_offer',
        'dashboard_action_treatment_offers',
        'dashboard_action_accepted_offers',
      ]) {
        final cardFinder = find.byKey(Key(keyStr));
        final container = tester.widget<Container>(cardFinder);
        final decoration = container.decoration as BoxDecoration;
        expect(decoration.gradient, isA<LinearGradient>());
        final icon = tester.widget<Icon>(
          find.descendant(of: cardFinder, matching: find.byType(Icon)),
        );
        expect(icon.color, Colors.white);
        final label = tester.widget<Text>(
          find.descendant(of: cardFinder, matching: find.byType(Text)),
        );
        expect(label.style?.color, Colors.white);
      }

      // Verify grid sits above Live Queue
      final gridRect = tester.getRect(find.byKey(const Key('doctor_dashboard_action_grid')));
      final liveQueueRect = tester.getRect(find.text('Live Queue'));
      expect(liveQueueRect.top, greaterThan(gridRect.bottom));

      // No overflow or exception
      expect(tester.takeException(), isNull);

      // Verify all 4 navigation callbacks
      for (final entry in {
        'dashboard_action_patient_messages': AppRoutes.patientMessages,
        'dashboard_action_create_offer': AppRoutes.treatmentOfferCreate,
        'dashboard_action_treatment_offers': AppRoutes.treatmentOffers,
        'dashboard_action_accepted_offers': AppRoutes.acceptedTreatmentOffers,
      }.entries) {
        final target = find.byKey(Key(entry.key));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(navigatedRoutes.last, entry.value);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    });
  }
}
