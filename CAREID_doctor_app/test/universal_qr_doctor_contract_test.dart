import 'dart:convert';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/features/qr_scan/qr_error_screen.dart';
import 'package:careid_doctor/features/qr_scan/qr_processing_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'careid_doctor_access_token': 'test-doctor-token',
    });
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
  });

  Widget createTestWidget({required String qrData}) {
    return MaterialApp(
      routes: {
        AppRoutes.qrProcessing: (context) => QrProcessingScreen(
          autoNavigate: true,
          processingDuration: const Duration(milliseconds: 50),
          qrData: qrData,
        ),
        AppRoutes.qrVerificationSuccess: (context) =>
            const Scaffold(body: Text('Verification Success Screen')),
        AppRoutes.appointmentDetails: (context) => Builder(
          builder: (ctx) {
            final arg = ModalRoute.of(ctx)?.settings.arguments;
            final apptId = arg is AppointmentModel ? arg.id : '';
            return Scaffold(body: Text('Appointment Details: $apptId'));
          },
        ),
        AppRoutes.qrError: (context) => const QrErrorScreen(),
      },
      home: QrProcessingScreen(
        autoNavigate: true,
        processingDuration: const Duration(milliseconds: 50),
        qrData: qrData,
      ),
    );
  }

  group('Universal Health Card QR — Doctor App Contract Test (R4/R9)', () {
    testWidgets('Canonical PATIENT_IDENTITY_QR routes to /qr/verify -> Verification Success', (WidgetTester tester) async {
      final calledPaths = <String>[];
      ApiClient.testHttpClient = MockClient((request) async {
        calledPaths.add(request.url.path);
        if (request.url.path.endsWith('/qr/verify')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'message': 'OK',
              'data': {
                'valid': true,
                'qrType': 'PATIENT_IDENTITY_QR',
                'clinicalSubjectType': 'SELF',
                'clinicalSubjectId': 'pat-001',
                'bookingAccountId': 'pat-001',
                'patient': {'id': 'pat-001', 'fullName': 'Aarav Mehta', 'careIdNumber': 'CARE-A101'},
                'clinicalAccess': {'granted': true},
              },
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/doctors/patients/pat-001')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'message': 'OK',
              'data': {'id': 'pat-001', 'fullName': 'Aarav Mehta', 'careIdNumber': 'CARE-A101'},
            }),
            200,
          );
        }
        return http.Response('{"success":false,"statusCode":404,"message":"Not found"}', 404);
      });

      await tester.pumpWidget(createTestWidget(qrData: 'CAREID-QR-V1:AbCdEfGhIjKlMnOpQrStUvWx'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(calledPaths.any((p) => p.endsWith('/qr/verify')), isTrue);
      expect(find.text('Verification Success Screen'), findsOneWidget);
    });

    testWidgets('Canonical APPOINTMENT_QR routes to /appointments/qr/verify -> Appointment Details', (WidgetTester tester) async {
      final calledPaths = <String>[];
      ApiClient.testHttpClient = MockClient((request) async {
        calledPaths.add(request.url.path);
        if (request.url.path.endsWith('/appointments/qr/verify')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'message': 'OK',
              'data': {
                'id': 'appt-999',
                'appointmentDate': '2026-12-10',
                'startTime': '10:00',
                'endTime': '10:30',
                'type': 'IN_PERSON',
                'status': 'CONFIRMED',
              },
            }),
            200,
          );
        }
        return http.Response('{"success":false,"statusCode":404,"message":"Not found"}', 404);
      });

      await tester.pumpWidget(createTestWidget(qrData: 'CAREID-APPT-QR-V1:signed_appt_token_123456'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(calledPaths.any((p) => p.endsWith('/appointments/qr/verify')), isTrue);
      expect(calledPaths.any((p) => p.endsWith('/qr/verify') && !p.endsWith('/appointments/qr/verify')), isFalse);
      expect(find.text('Appointment Details: appt-999'), findsOneWidget);
    });

    testWidgets('Legacy HVQR- and HC- payloads are rejected locally with 0 HTTP calls', (WidgetTester tester) async {
      var httpCount = 0;
      ApiClient.testHttpClient = MockClient((request) async {
        httpCount++;
        return http.Response('{}', 200);
      });

      for (final legacy in ['HVQR-9596203EE8FF1D57', 'HC-CAREID-2026-0004']) {
        await tester.pumpWidget(createTestWidget(qrData: legacy));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();

        expect(httpCount, 0);
        expect(find.text('Invalid or Unsupported QR Code'), findsOneWidget);
        expect(find.text('Verification Success Screen'), findsNothing);
      }
    });

    testWidgets('Spoofed JSON without CareID typed token is rejected locally with 0 HTTP calls', (WidgetTester tester) async {
      var httpCount = 0;
      ApiClient.testHttpClient = MockClient((request) async {
        httpCount++;
        return http.Response('{}', 200);
      });

      final craftedPayload = jsonEncode({
        'v': '1.0',
        'type': 'CAREID_HEALTH_CARD',
        'token': 'HVQR-EXPIRED-TOKEN-000',
        'cardNumber': 'HC-CAREID-2026-0004',
        'patientId': 'spoofed-patient-id',
      });

      await tester.pumpWidget(createTestWidget(qrData: craftedPayload));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(httpCount, 0);
      expect(find.text('Invalid or Unsupported QR Code'), findsOneWidget);
      expect(find.text('Verification Success Screen'), findsNothing);
    });
  });
}
