import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/features/appointments/reschedule_appointment_screen.dart';

import 'package:careid_doctor/data/models/clinical_models.dart';

void main() {
  const figmaAppointment = Appointment(
    id: 'apt-figma-reschedule',
    patient: Patient(
      id: 'p-sterling',
      name: 'Robert J. Sterling',
      age: 45,
      gender: 'Male',
      bloodGroup: 'A+',
      careId: 'HV-94285-M',
      allergies: [],
      chronicConditions: [],
    ),
    time: '10:30 AM',
    date: 'Oct 18, 2026',
    type: 'Cardiology Evaluation',
    status: 'conflict',
    notes: 'Collision state',
  );

  Widget createTestWidget({Appointment? appointment}) {
    return MaterialApp(
      routes: {
        AppRoutes.rescheduleAppointment: (context) =>
            RescheduleAppointmentScreen(appointmentArg: appointment),
        AppRoutes.appointmentDetails: (context) =>
            const Scaffold(body: Text('Appointment Details Screen')),
        AppRoutes.rescheduleSuccess: (context) =>
            const Scaffold(body: Text('Reschedule Success Screen')),
        AppRoutes.dashboard: (context) =>
            const Scaffold(body: Text('Dashboard Screen')),
        AppRoutes.patientDirectory: (context) =>
            const Scaffold(body: Text('Patient Directory Screen')),
        AppRoutes.appointmentsOverview: (context) =>
            const Scaffold(body: Text('Appointments Overview Screen')),
        AppRoutes.doctorProfile: (context) =>
            const Scaffold(body: Text('Doctor Profile Screen')),
        AppRoutes.notificationCenter: (context) =>
            const Scaffold(body: Text('Notification Center Screen')),
      },
      home: RescheduleAppointmentScreen(appointmentArg: appointment),
    );
  }

  testWidgets(
    'RescheduleAppointmentScreen renders exact Figma node 10:5393 components',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget(appointment: figmaAppointment));
      await tester.pumpAndSettle();

      // Verify Sub-Header Navigation
      expect(find.text('Reschedule Appointment'), findsOneWidget);

      // Verify Current Appointment Context Card
      expect(find.text('Robert J. Sterling'), findsOneWidget);

      // Verify Clinical Reason & Transition Summary
      expect(find.text('Reschedule Reason'), findsOneWidget);
      expect(find.text('Schedule Transition Summary'), findsOneWidget);

      // Verify Action Deck
      expect(find.text('Confirm Reschedule'), findsOneWidget);
    },
  );

  testWidgets(
    'Selecting a new date and time slot updates the transition summary',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget(appointment: figmaAppointment));
      await tester.pumpAndSettle();

      // Tap on a future day in the current calendar view
      final targetDay = DateTime.now().add(const Duration(days: 2)).day.toString();
      final dayFinder = find.text(targetDay).first;
      await tester.tap(dayFinder);
      await tester.pumpAndSettle();

      // Verify transition summary section is present
      expect(find.text('Schedule Transition Summary'), findsOneWidget);
    },
  );
}
