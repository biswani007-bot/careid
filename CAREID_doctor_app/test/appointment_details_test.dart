import 'dart:convert';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/features/appointments/appointment_details_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'careid_doctor_access_token': 'doc-token',
      'careid_doctor_profile_id': 'doc-101',
      'careid_doctor_roles': ['DOCTOR'],
    });
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
  });

  Map<String, dynamic> buildDependentAppointmentJson({
    String status = 'CONFIRMED',
    String doctorProfileId = 'doc-101',
  }) {
    return {
      'id': 'appt-dep-001',
      'appointmentNumber': 'APT-2026-991',
      'patientProfileId': 'guard-001',
      'bookingAccountId': 'guard-001',
      'doctorProfileId': doctorProfileId,
      'clinicalSubjectType': 'FAMILY_MEMBER',
      'clinicalSubjectId': 'fm-child-001',
      'recipientType': 'FAMILY_MEMBER',
      'familyMemberId': 'fm-child-001',
      'appointmentDate': '2026-12-12',
      'startTime': '11:00',
      'endTime': '11:30',
      'durationMinutes': 30,
      'type': 'IN_PERSON',
      'consultationType': 'Pediatric Follow-up',
      'status': status,
      'reasonForVisit': 'Persistent seasonal cough',
      'timezone': 'Asia/Kolkata',
      'bookingSource': 'DIRECT',
      'doctor': {
        'id': doctorProfileId,
        'fullName': 'Dr. Kavita Rao',
        'primarySpecialization': 'Pediatrics',
      },
      'patient': {
        'id': 'guard-001',
        'fullName': 'Suresh Verma',
      },
      'familyMember': {
        'id': 'fm-child-001',
        'fullName': 'Aanya Verma',
        'relationship': 'Daughter',
        'gender': 'Female',
        'dateOfBirth': '2019-05-10',
        'careIdNumber': 'CARE-FM-77',
      },
      'clinicalAlerts': [
        {'category': 'ALLERGY', 'severity': 'HIGH', 'label': 'Peanuts'},
      ],
      'preAuthorizedVaultRecords': {
        'authorized': true,
        'sharedCount': 1,
        'records': [
          {
            'id': 'rec-fm-1',
            'title': 'Pediatric Spirometry Report',
            'recordType': 'LAB',
          },
        ],
      },
    };
  }

  Widget createTestWidget({
    required dynamic appointmentArg,
    void Function(Object?)? onPrescriptionBuilderOpened,
  }) {
    return MaterialApp(
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case AppRoutes.appointmentDetails:
            return MaterialPageRoute(
              builder: (_) => AppointmentDetailsScreen(appointmentArg: appointmentArg),
            );
          case AppRoutes.prescriptionBuilder:
            onPrescriptionBuilderOpened?.call(settings.arguments);
            return MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Prescription Builder Screen')),
            );
          case AppRoutes.rescheduleAppointment:
            return MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Reschedule Appointment Screen')),
            );
          case AppRoutes.cancelAppointment:
            return MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Cancel Appointment Screen')),
            );
          default:
            return MaterialPageRoute(
              builder: (_) => AppointmentDetailsScreen(appointmentArg: appointmentArg),
            );
        }
      },
      home: AppointmentDetailsScreen(appointmentArg: appointmentArg),
    );
  }

  testWidgets(
    'AppointmentDetailsScreen renders authoritative FAMILY_MEMBER details without guardian leakage',
    (WidgetTester tester) async {
      final calledPaths = <String>[];
      ApiClient.testHttpClient = MockClient((req) async {
        calledPaths.add(req.url.path);
        if (req.url.path.endsWith('/appointments/appt-dep-001')) {
          return http.Response(
            jsonEncode({'success': true, 'statusCode': 200, 'data': buildDependentAppointmentJson()}),
            200,
          );
        }
        if (req.url.path.endsWith('/doctors/clinical-subjects/family/fm-child-001/profile')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'data': {
                'id': 'fm-child-001',
                'fullName': 'Aanya Verma',
                'relationship': 'Daughter',
                'gender': 'Female',
                'careIdNumber': 'CARE-FM-77',
              },
            }),
            200,
          );
        }
        return http.Response('{"success":false,"statusCode":404,"message":"Not found"}', 404);
      });

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget(appointmentArg: 'appt-dep-001'));
      await tester.pumpAndSettle();

      expect(find.text('Appointment Details'), findsOneWidget);
      expect(find.text('APT-2026-991'), findsOneWidget);
      expect(find.text('CONFIRMED'), findsOneWidget);
      expect(find.text('Aanya Verma'), findsOneWidget);
      expect(find.text('FAMILY_MEMBER'), findsOneWidget);
      expect(find.text('Suresh Verma'), findsOneWidget); // Booked By (Guardian)
      expect(find.textContaining('Dr. Kavita Rao'), findsOneWidget);
      expect(find.text('Persistent seasonal cough'), findsOneWidget);
      expect(find.text('Peanuts'), findsOneWidget);
      expect(find.text('Pediatric Spirometry Report'), findsOneWidget);
      expect(find.text('Start Visit'), findsOneWidget);

      // Must NEVER fetch guardian profile/insurance/records for dependent appointment
      expect(calledPaths.any((p) => p.contains('/doctors/patients/guard-001')), isFalse);
      expect(calledPaths.any((p) => p.contains('/patients/guard-001/insurance-cards')), isFalse);
    },
  );

  testWidgets(
    'Start Visit button is enabled for assigned doctor and navigates to PrescriptionBuilderScreen with verified IDs',
    (WidgetTester tester) async {
      Object? forwardedArgs;
      int startVisitCalls = 0;

      ApiClient.testHttpClient = MockClient((req) async {
        if (req.url.path.endsWith('/appointments/appt-dep-001')) {
          return http.Response(
            jsonEncode({'success': true, 'statusCode': 200, 'data': buildDependentAppointmentJson()}),
            200,
          );
        }
        if (req.url.path.endsWith('/doctors/clinical-subjects/family/fm-child-001/profile')) {
          return http.Response(
            jsonEncode({'success': true, 'statusCode': 200, 'data': {'id': 'fm-child-001', 'fullName': 'Aanya Verma'}}),
            200,
          );
        }
        if (req.url.path.endsWith('/appointments/appt-dep-001/start-visit')) {
          startVisitCalls++;
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 201,
              'data': {
                'appointmentId': 'appt-dep-001',
                'encounterId': 'enc-777',
                'medicalRecordId': 'mr-888',
                'doctorId': 'doc-101',
                'bookingAccountId': 'guard-001',
                'clinicalSubjectType': 'FAMILY_MEMBER',
                'clinicalSubjectId': 'fm-child-001',
                'familyMemberId': 'fm-child-001',
                'status': 'IN_PROGRESS',
                'resumed': false,
              },
            }),
            201,
          );
        }
        return http.Response('{"success":false,"statusCode":404}', 404);
      });

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        createTestWidget(
          appointmentArg: AppointmentModel.fromJson(buildDependentAppointmentJson()),
          onPrescriptionBuilderOpened: (args) => forwardedArgs = args,
        ),
      );
      await tester.pumpAndSettle();

      final startBtn = find.byKey(const Key('start_visit_button'));
      await tester.ensureVisible(startBtn);
      await tester.tap(startBtn);
      await tester.pumpAndSettle();

      expect(startVisitCalls, 1);
      expect(find.text('Prescription Builder Screen'), findsOneWidget);
      expect(forwardedArgs, isA<Map>());
      final map = forwardedArgs as Map;
      expect(map['appointmentId'], 'appt-dep-001');
      expect(map['encounterId'], 'enc-777');
      expect(map['doctorId'], 'doc-101');
      expect(map['bookingAccountId'], 'guard-001');
      expect(map['clinicalSubjectType'], 'FAMILY_MEMBER');
      expect(map['clinicalSubjectId'], 'fm-child-001');
      expect(map['familyMemberId'], 'fm-child-001');
    },
  );

  testWidgets(
    'Start Visit button is disabled for unauthorized doctor or CANCELLED appointment',
    (WidgetTester tester) async {
      ApiClient.testHttpClient = MockClient((req) async {
        if (req.url.path.endsWith('/appointments/appt-dep-001')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'data': buildDependentAppointmentJson(
                status: 'CANCELLED',
                doctorProfileId: 'other-doc-999',
              ),
            }),
            200,
          );
        }
        return http.Response('{"success":true,"statusCode":200,"data":{}}', 200);
      });

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestWidget(appointmentArg: 'appt-dep-001'));
      await tester.pumpAndSettle();

      final btn = tester.widget<ElevatedButton>(
        find.byKey(const Key('start_visit_button')),
      );
      expect(btn.onPressed, isNull);
      expect(find.text('Only the assigned doctor can start this visit.'), findsOneWidget);
    },
  );
}
