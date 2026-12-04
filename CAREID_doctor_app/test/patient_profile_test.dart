import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/patients/patient_profile_screen.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';

void main() {
  const fixturePatient = Patient(
    id: 'p-elena-fixture',
    name: 'Elena Rodriguez',
    age: 38,
    gender: 'Female',
    bloodGroup: 'O+',
    careId: 'CR-1122-3344-Y',
    allergies: ['Aspirin', 'Sulfa'],
    chronicConditions: ['Asthma'],
  );

  Widget createTestWidget({dynamic patientArg, NavigatorObserver? observer}) {
    return MaterialApp(
      navigatorObservers: observer != null ? [observer] : [],
      routes: {
        AppRoutes.patientProfile: (context) =>
            PatientProfileScreen(patientArg: patientArg),
        AppRoutes.medicalRecords: (context) => Scaffold(
          appBar: AppBar(title: const Text('Medical Records Page')),
          body: const Text('Medical Records Body'),
        ),
        AppRoutes.prescriptionBuilder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Prescription Builder Page')),
          body: const Text('Prescription Builder Body'),
        ),
        AppRoutes.prescriptionHistory: (context) => Scaffold(
          appBar: AppBar(title: const Text('Prescription History Page')),
          body: const Text('Prescription History Body'),
        ),
        AppRoutes.createReferral: (context) => Scaffold(
          appBar: AppBar(title: const Text('Create Referral Page')),
          body: const Text('Create Referral Body'),
        ),
        AppRoutes.addAddendum: (context) => Scaffold(
          appBar: AppBar(title: const Text('Add Addendum Page')),
          body: const Text('Add Addendum Body'),
        ),
        AppRoutes.notificationCenter: (context) => Scaffold(
          appBar: AppBar(title: const Text('Notification Center Page')),
          body: const Text('Notification Center Body'),
        ),
        AppRoutes.cameraPermission: (context) => Scaffold(
          appBar: AppBar(title: const Text('Camera Permission Page')),
          body: const Text('Camera Permission Body'),
        ),
        AppRoutes.appointmentsOverview: (context) => Scaffold(
          appBar: AppBar(title: const Text('Appointments Overview Page')),
          body: const Text('Appointments Overview Body'),
        ),
        AppRoutes.dashboard: (context) => Scaffold(
          appBar: AppBar(title: const Text('Dashboard Page')),
          body: const Text('Dashboard Body'),
        ),
        AppRoutes.patientDirectory: (context) => Scaffold(
          appBar: AppBar(title: const Text('Patient Directory Page')),
          body: const Text('Patient Directory Body'),
        ),
      },
      home: PatientProfileScreen(patientArg: patientArg),
    );
  }

  testWidgets(
    'PatientProfileScreen with null arg renders No Patient Selected without Eleanor Thompson',
    (WidgetTester tester) async {
      await tester.pumpWidget(createTestWidget(patientArg: null));
      await tester.pumpAndSettle();

      expect(find.text('No Patient Selected'), findsOneWidget);
      expect(find.text('Eleanor Thompson'), findsNothing);
    },
  );

  testWidgets(
    'PatientProfileScreen renders core UI & clinical subject selector for Patient fixture',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget(patientArg: fixturePatient));
      await tester.pumpAndSettle();

      expect(find.text('Patient Profile'), findsOneWidget);
      expect(find.text('CLINICAL SUBJECT'), findsOneWidget);
      expect(find.text('Elena Rodriguez'), findsWidgets);
      expect(find.text('CR-1122-3344-Y'), findsOneWidget);
      expect(find.text('38 Years'), findsOneWidget);
      expect(find.text('Female'), findsOneWidget);
      expect(find.text('O+ Positive'), findsWidgets);
      expect(find.text('Aspirin'), findsOneWidget);
      expect(find.text('Sulfa'), findsOneWidget);

      expect(find.text('Overview'), findsOneWidget);
      expect(find.text('Records'), findsOneWidget);
      expect(find.text('Labs'), findsOneWidget);
      expect(find.text('Prescriptions'), findsOneWidget);
      expect(find.text('Insurance'), findsWidgets);
      expect(find.text('Timeline'), findsOneWidget);

      await tester.ensureVisible(find.text('Refer a Doctor'));
      expect(find.text('Refer a Doctor'), findsOneWidget);
      expect(find.text('Write Prescription'), findsOneWidget);
      expect(find.text('View Health Records'), findsOneWidget);
    },
  );

  testWidgets('PatientProfileScreen navigation buttons trigger correctly', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(createTestWidget(patientArg: fixturePatient));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Refer a Doctor'));
    await tester.tap(find.text('Refer a Doctor'));
    await tester.pumpAndSettle();
    expect(find.text('Create Referral Page'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Write Prescription'));
    await tester.tap(find.text('Write Prescription'));
    await tester.pumpAndSettle();
    expect(find.text('Prescription Builder Page'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('View Health Records'));
    await tester.tap(find.text('View Health Records'));
    await tester.pumpAndSettle();
    expect(find.text('Medical Records Page'), findsOneWidget);
  });

  testWidgets('PatientProfileScreen tabs and bottom nav navigate correctly', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(createTestWidget(patientArg: fixturePatient));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Records'));
    await tester.pumpAndSettle();
    expect(find.byType(PatientProfileScreen), findsOneWidget);

    await tester.tap(find.byIcon(Icons.qr_code_scanner_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Camera Permission Page'), findsOneWidget);
  });
}
