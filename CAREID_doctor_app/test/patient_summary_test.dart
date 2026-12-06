import 'dart:convert';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/patients/patient_summary_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const testPatient = Patient(
    id: 'pat-sum-001',
    name: 'Ananya Rao',
    age: 36,
    gender: 'Female',
    bloodGroup: 'B+',
    careId: 'CARE-8829-4410',
    allergies: ['Sulfa'],
    chronicConditions: ['Asthma'],
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'careid_doctor_access_token': 'test-token',
      'careid_doctor_name': 'Dr. Priya Nair',
    });
    ApiClient.testHttpClient = MockClient((req) async {
      if (req.url.path.endsWith('/doctors/patients/pat-sum-001')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 200,
            'message': 'OK',
            'data': {
              'id': 'pat-sum-001',
              'fullName': 'Ananya Rao',
              'knownAllergies': ['Sulfa'],
              'emergencyContact': {
                'name': 'Vikram Rao',
                'relationship': 'Spouse',
                'phone': '+1-555-0102',
              },
            },
          }),
          200,
        );
      }
      if (req.url.path.endsWith('/vitals')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 200,
            'message': 'OK',
            'data': [
              {
                'systolicBp': 118,
                'diastolicBp': 76,
                'pulseBpm': 72,
                'oxygenSaturation': 98,
                'temperatureC': 37.0,
              },
            ],
          }),
          200,
        );
      }
      if (req.url.path.endsWith('/prescriptions')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 200,
            'message': 'OK',
            'data': [
              {
                'id': 'rx-1',
                'items': [
                  {
                    'drugName': 'Albuterol',
                    'dosage': '90mcg',
                    'frequency': 'PRN',
                  },
                ],
              },
            ],
          }),
          200,
        );
      }
      if (req.url.path.endsWith('/insurance-cards')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'statusCode': 200,
            'message': 'OK',
            'data': [
              {'providerName': 'CareShield Health'},
            ],
          }),
          200,
        );
      }
      return http.Response('{"success":true,"statusCode":200,"data":[]}', 200);
    });
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
  });

  Widget createTestWidget({Patient? patient}) {
    return MaterialApp(
      routes: {
        AppRoutes.patientSummary: (context) =>
            PatientSummaryScreen(patientArg: patient),
        AppRoutes.patientProfile: (context) => Scaffold(
              appBar: AppBar(title: const Text('Patient Profile')),
              body: const Text('Patient Profile Screen'),
            ),
        AppRoutes.patientDirectory: (context) =>
            const Scaffold(body: Text('Patient Directory Screen')),
        AppRoutes.notificationCenter: (context) =>
            const Scaffold(body: Text('Notification Center Screen')),
        AppRoutes.cameraPermission: (context) =>
            const Scaffold(body: Text('Camera Permission Screen')),
      },
      home: PatientSummaryScreen(patientArg: patient),
    );
  }

  testWidgets('PatientSummaryScreen renders live patient data without hardcoded fallbacks', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(createTestWidget(patient: testPatient));
    await tester.pumpAndSettle();

    expect(find.text('Patient Summary'), findsOneWidget);
    expect(find.text('Ananya Rao'), findsOneWidget);
    expect(find.text('CR-ID: CARE-8829-4410'), findsOneWidget);
    expect(find.text('Sulfa'), findsOneWidget);
    expect(find.text('CareShield Health'), findsOneWidget);
    expect(find.text('Vikram Rao (Spouse)'), findsOneWidget);
    expect(find.text('Albuterol 90mcg'), findsOneWidget);
    expect(find.text('118/76'), findsOneWidget);
    expect(find.text('72 bpm'), findsOneWidget);
    expect(find.text('98%'), findsOneWidget);
  });

  testWidgets('PatientSummaryScreen with null arg renders No Patient Selected', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(createTestWidget(patient: null));
    await tester.pumpAndSettle();

    expect(find.text('No Patient Selected'), findsOneWidget);
    expect(find.text('Eleanor Thompson'), findsNothing);
  });

  testWidgets('Tapping Open Full Profile and Scan Another QR navigate cleanly', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(createTestWidget(patient: testPatient));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Open Full Profile'));
    await tester.tap(find.text('Open Full Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Patient Profile Screen'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Scan Another QR'));
    await tester.tap(find.text('Scan Another QR'));
    await tester.pumpAndSettle();
    expect(find.text('Camera Permission Screen'), findsOneWidget);
  });
}
