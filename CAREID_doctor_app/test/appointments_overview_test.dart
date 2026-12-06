import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/appointments/appointments_overview_screen.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';

void main() {
  Widget createTestWidget() {
    return MaterialApp(
      routes: {
        AppRoutes.appointmentsOverview: (context) =>
            const AppointmentsOverviewScreen(),
        AppRoutes.dashboard: (context) =>
            const Scaffold(body: Text('Dashboard Screen')),
        AppRoutes.patientDirectory: (context) =>
            const Scaffold(body: Text('Patient Directory')),
        AppRoutes.doctorProfile: (context) =>
            const Scaffold(body: Text('Doctor Profile')),
        AppRoutes.notificationCenter: (context) =>
            const Scaffold(body: Text('Notification Center')),
        AppRoutes.appointmentDetails: (context) =>
            const Scaffold(body: Text('Appointment Details')),
        AppRoutes.rescheduleAppointment: (context) =>
            const Scaffold(body: Text('Reschedule Appointment')),
      },
      home: const AppointmentsOverviewScreen(),
    );
  }

  testWidgets(
      'AppointmentsOverviewScreen renders Figma node 10:5164 elements correctly',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    // Verify Header Bar
    expect(find.text('Clinical Appointments'), findsOneWidget);
    expect(find.text('Triage & Schedule Flow'), findsOneWidget);

    // Verify Status Filter Chips
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);

    // Verify Date Navigator & Search
    expect(find.byIcon(Icons.calendar_today_rounded), findsWidgets);
    expect(
      find.text('Search appointments by patient, ID, or procedure...'),
      findsOneWidget,
    );

    // Verify Bottom Caseload Banner
    expect(find.text("Today's Caseload"), findsOneWidget);
    expect(find.text('Sync with Hospital EHR'), findsOneWidget);
  });

  testWidgets('Search input accepts text and updates query',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    // Enter search text
    await tester.enterText(find.byType(TextField), 'Eleanor');
    await tester.pumpAndSettle();
    expect(find.text('Eleanor'), findsOneWidget);

    // Clear search
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.text('Eleanor'), findsNothing);
  });

  testWidgets('Status tab switching updates selection',
      (WidgetTester tester) async {
    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    // Tap Completed tab
    await tester.tap(find.text('Completed'));
    await tester.pumpAndSettle();

    expect(find.text('Completed'), findsOneWidget);
  });
}
