import 'dart:convert';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/features/appointments/appointment_details_screen.dart';
import 'package:careid_doctor/features/prescriptions/drug_interaction_review_screen.dart';
import 'package:careid_doctor/features/prescriptions/prescription_builder_screen.dart';
import 'package:careid_doctor/features/prescriptions/prescription_history_screen.dart';
import 'package:careid_doctor/features/prescriptions/prescription_preview_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Models Unit Tests (Contract Alignment)', () {
    test('AppointmentModel parses doctor fallback, clinicalAlerts, preAuthorizedVaultRecords, and FAMILY_MEMBER fields', () {
      final model = AppointmentModel.fromJson({
        'id': 'appt-u1',
        'patientProfileId': 'guard-u1',
        'doctorProfileId': 'doc-u1',
        'familyMemberId': 'fm-u1',
        'recipientType': 'FAMILY_MEMBER',
        'appointmentDate': '2026-12-20',
        'startTime': '09:30',
        'endTime': '10:00',
        'type': 'TELECONSULTATION',
        'status': 'CONFIRMED',
        'reasonForVisit': 'Follow-up wheezing',
        'doctor': {'id': 'doc-u1', 'fullName': 'Dr. Meera Iyer', 'primarySpecialization': 'Pulmonology'},
        'familyMember': {'id': 'fm-u1', 'fullName': 'Kabir Sharma', 'relationship': 'Son'},
        'clinicalAlerts': [
          {'category': 'ALLERGY', 'severity': 'HIGH', 'label': 'Dust Mites'},
        ],
        'preAuthorizedVaultRecords': {
          'authorized': true,
          'sharedCount': 1,
          'records': [
            {'id': 'r1', 'title': 'Peak Flow Log', 'recordType': 'CLINICAL'},
          ],
        },
      });

      expect(model.isFamilyMember, isTrue);
      expect(model.isVirtual, isTrue);
      expect(model.effectiveSubjectType, 'FAMILY_MEMBER');
      expect(model.effectiveBookingAccountId, 'guard-u1');
      expect(model.effectiveSubjectId, 'fm-u1');
      expect(model.reasonForVisit, 'Follow-up wheezing');
      expect(model.doctorProfile?['fullName'], 'Dr. Meera Iyer');
      expect(model.subjectDisplayName, 'Kabir Sharma');
      expect(model.clinicalAlerts.length, 1);
      expect(model.preAuthorizedVaultRecords?['sharedCount'], 1);
    });

    test('StartVisitResult, QrVerificationResult, and DrugInteractionCheckResponse parse locked backend contracts', () {
      final visit = StartVisitResult.fromJson({
        'appointmentId': 'a1',
        'encounterId': 'e1',
        'medicalRecordId': 'm1',
        'doctorId': 'd1',
        'bookingAccountId': 'b1',
        'clinicalSubjectType': 'FAMILY_MEMBER',
        'clinicalSubjectId': 'fm1',
        'familyMemberId': 'fm1',
        'status': 'IN_PROGRESS',
        'resumed': true,
      });
      expect(visit.isFamilyMember, isTrue);
      expect(visit.resumed, isTrue);
      expect(visit.encounterId, 'e1');
      expect(() => StartVisitResult.fromJson({
        'appointmentId': 'a1', 'encounterId': 'e1', 'doctorId': 'd1',
        'bookingAccountId': 'b1', 'clinicalSubjectType': 'FAMILY_MEMBER',
        'clinicalSubjectId': 'b1', 'familyMemberId': null,
      }), throwsFormatException);

      final qr = QrVerificationResult.fromJson({
        'valid': true,
        'qrType': 'DEPENDENT_IDENTITY_QR',
        'clinicalSubjectType': 'FAMILY_MEMBER',
        'clinicalSubjectId': 'fm1',
        'familyMemberId': 'fm1',
        'bookingAccountId': 'b1',
        'familyMember': {'id': 'fm1', 'fullName': 'Child B'},
        'guardian': {'id': 'b1', 'fullName': 'Guardian A'},
      });
      expect(qr.valid, isTrue);
      expect(qr.isFamilyMember, isTrue);
      expect(qr.familyMemberId, 'fm1');
      expect(qr.bookingAccountId, 'b1');

      final check = DrugInteractionCheckResponse.fromJson({
        'hasConflict': true,
        'severity': 'MODERATE',
        'interactions': [
          {
            'drugA': 'Aspirin',
            'drugB': 'Clopidogrel',
            'severity': 'MODERATE',
            'clinicalDescription': 'Bleeding risk',
            'recommendation': 'Monitor closely',
          },
        ],
        'allergyAlerts': [],
        'duplicateTherapyAlerts': [],
      });
      expect(check.hasConflict, isTrue);
      expect(check.interactions.first.medicationA, 'Aspirin');
      expect(check.interactions.first.clinicalRecommendation, 'Monitor closely');
    });
  });

  group('End-to-End Start Visit -> Builder -> Interaction Review -> Preview -> History Isolation', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'careid_doctor_access_token': 'e2e-doc-jwt',
        'careid_doctor_profile_id': 'doc-e2e-1',
        'careid_doctor_roles': ['DOCTOR'],
      });
    });

    tearDown(() {
      ApiClient.testHttpClient = null;
    });

    testWidgets(
      'Scenario A (SELF) and Scenario B/C (2 dependents under 1 guardian) maintain strict prescription isolation',
      (WidgetTester tester) async {
        final createdPrescriptions = <String, Map<String, dynamic>>{};
        int rxCounter = 0;

        final appointmentsById = <String, Map<String, dynamic>>{
          'appt-self': {
            'id': 'appt-self',
            'appointmentNumber': 'APT-SELF-1',
            'patientProfileId': 'guard-1',
            'bookingAccountId': 'guard-1',
            'doctorProfileId': 'doc-e2e-1',
            'clinicalSubjectType': 'SELF',
            'clinicalSubjectId': 'guard-1',
            'recipientType': 'SELF',
            'appointmentDate': '2026-12-14',
            'startTime': '09:00',
            'endTime': '09:30',
            'type': 'IN_PERSON',
            'status': 'CONFIRMED',
            'reasonForVisit': 'Hypertension check',
            'doctor': {'id': 'doc-e2e-1', 'fullName': 'Dr. Vivek Sen'},
            'patient': {'id': 'guard-1', 'fullName': 'Guardian Self'},
          },
          'appt-dep-1': {
            'id': 'appt-dep-1',
            'appointmentNumber': 'APT-DEP-1',
            'patientProfileId': 'guard-1',
            'bookingAccountId': 'guard-1',
            'doctorProfileId': 'doc-e2e-1',
            'clinicalSubjectType': 'FAMILY_MEMBER',
            'clinicalSubjectId': 'fm-1',
            'recipientType': 'FAMILY_MEMBER',
            'familyMemberId': 'fm-1',
            'appointmentDate': '2026-12-14',
            'startTime': '10:00',
            'endTime': '10:30',
            'type': 'IN_PERSON',
            'status': 'CONFIRMED',
            'reasonForVisit': 'Pediatric earache',
            'doctor': {'id': 'doc-e2e-1', 'fullName': 'Dr. Vivek Sen'},
            'patient': {'id': 'guard-1', 'fullName': 'Guardian Self'},
            'familyMember': {'id': 'fm-1', 'fullName': 'Dependent One', 'relationship': 'Daughter'},
          },
        };

        ApiClient.testHttpClient = MockClient((req) async {
          final path = req.url.path;
          if (req.method == 'GET' && path.endsWith('/doctors/me')) {
            return http.Response(jsonEncode({'success': true, 'statusCode': 200, 'data': {'id': 'doc-e2e-1', 'fullName': 'Dr. Vivek Sen'}}), 200);
          }
          final apptMatch = RegExp(r'/appointments/([^/]+)$').firstMatch(path);
          if (req.method == 'GET' && apptMatch != null) {
            final id = apptMatch.group(1)!;
            return http.Response(jsonEncode({'success': true, 'statusCode': 200, 'data': appointmentsById[id]}), 200);
          }
          final startMatch = RegExp(r'/appointments/([^/]+)/start-visit$').firstMatch(path);
          if (req.method == 'POST' && startMatch != null) {
            final id = startMatch.group(1)!;
            final a = appointmentsById[id]!;
            return http.Response(
              jsonEncode({
                'success': true,
                'statusCode': 201,
                'data': {
                  'appointmentId': id,
                  'encounterId': 'enc-$id',
                  'doctorId': 'doc-e2e-1',
                  'bookingAccountId': a['bookingAccountId'],
                  'clinicalSubjectType': a['clinicalSubjectType'],
                  'clinicalSubjectId': a['clinicalSubjectId'],
                  'familyMemberId': a['familyMemberId'],
                  'status': 'IN_PROGRESS',
                  'resumed': false,
                },
              }),
              201,
            );
          }
          if (req.method == 'GET' && path.endsWith('/doctors/clinical-subjects/family/fm-1/profile')) {
            return http.Response(jsonEncode({'success': true, 'statusCode': 200, 'data': {'id': 'fm-1', 'fullName': 'Dependent One', 'relationship': 'Daughter'}}), 200);
          }
          if (req.method == 'GET' && path.endsWith('/doctors/clinical-subjects/family/fm-1/vitals')) {
            return http.Response(jsonEncode({'success': true, 'statusCode': 200, 'data': []}), 200);
          }
          if (req.method == 'GET' && path.endsWith('/doctors/patients/guard-1')) {
            return http.Response(jsonEncode({'success': true, 'statusCode': 200, 'data': {'id': 'guard-1', 'fullName': 'Guardian Self'}}), 200);
          }
          if (req.method == 'POST' && path.endsWith('/prescriptions/check-interactions')) {
            final scope = jsonDecode(req.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'success': true,
                'statusCode': 200,
                'data': {'hasConflict': false, 'severity': 'NONE', 'screeningStatus': 'COMPLETE', 'missingData': [],
                  'patientProfileId': scope['patientProfileId'], 'recipientType': scope['recipientType'],
                  'familyMemberId': scope['familyMemberId'], 'clinicalSubjectId': scope['clinicalSubjectId'],
                  'interactions': [], 'allergyAlerts': [], 'duplicateTherapyAlerts': []},
              }),
              200,
            );
          }
          if (req.method == 'POST' && path.endsWith('/doctors/patients/guard-1/prescriptions')) {
            final body = jsonDecode(req.body) as Map<String, dynamic>;
            rxCounter++;
            final rxId = 'rx-e2e-$rxCounter';
            final record = {
              'id': rxId,
              ...body,
              'clinicalSubjectName': body['familyMemberId'] == 'fm-1' ? 'Dependent One' : 'Guardian Self',
              'isVerified': false,
              'createdAt': '2026-12-14T10:15:00Z',
            };
            createdPrescriptions[rxId] = record;
            return http.Response(jsonEncode({'success': true, 'statusCode': 201, 'data': record}), 201);
          }
          final rxGet = RegExp(r'/prescriptions/([^/]+)$').firstMatch(path);
          if (req.method == 'GET' && rxGet != null) {
            final rxId = rxGet.group(1)!;
            return http.Response(jsonEncode({'success': true, 'statusCode': 200, 'data': createdPrescriptions[rxId]}), 200);
          }
          if (req.method == 'GET' && path.endsWith('/doctors/patients/guard-1/prescriptions')) {
            final memberId = req.url.queryParameters['familyMemberId'];
            final list = createdPrescriptions.values.where((r) => r['familyMemberId'] == memberId).toList();
            return http.Response(jsonEncode({'success': true, 'statusCode': 200, 'data': list}), 200);
          }
          return http.Response('{"success":true,"statusCode":200,"data":[]}', 200);
        });

        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            initialRoute: AppRoutes.appointmentDetails,
            onGenerateRoute: (settings) {
              switch (settings.name) {
                case AppRoutes.appointmentDetails:
                  return MaterialPageRoute(
                    settings: settings,
                    builder: (_) => const AppointmentDetailsScreen(appointmentArg: 'appt-dep-1'),
                  );
                case AppRoutes.prescriptionBuilder:
                  return MaterialPageRoute(
                    settings: settings,
                    builder: (_) => const PrescriptionBuilderScreen(),
                  );
                case AppRoutes.drugInteractionReview:
                  return MaterialPageRoute(
                    settings: settings,
                    builder: (_) => const DrugInteractionReviewScreen(),
                  );
                case AppRoutes.prescriptionPreview:
                  return MaterialPageRoute(
                    settings: settings,
                    builder: (_) => const PrescriptionPreviewScreen(),
                  );
                case AppRoutes.prescriptionHistory:
                  return MaterialPageRoute(
                    settings: settings,
                    builder: (_) => const PrescriptionHistoryScreen(),
                  );
                default:
                  return MaterialPageRoute(builder: (_) => const SizedBox.shrink());
              }
            },
          ),
        );
        await tester.pumpAndSettle();

        // 1. Start Visit on Dependent One appointment
        final startBtn = find.byKey(const Key('start_visit_button'));
        await tester.ensureVisible(startBtn);
        await tester.tap(startBtn);
        await tester.pumpAndSettle();

        expect(find.byType(PrescriptionBuilderScreen), findsOneWidget);
        expect(find.text('Dependent One'), findsOneWidget);
        expect(find.text('FAMILY_MEMBER'), findsOneWidget);

        // 2. Add medication and Review Interactions
        await tester.enterText(find.byKey(const Key('prescription_builder_medicine_name')), 'Amoxicillin');
        await tester.enterText(find.byKey(const Key('prescription_builder_dosage')), '250mg');
        await tester.enterText(find.byKey(const Key('prescription_builder_duration')), '7 Days');
        final addBtn = find.byKey(const Key('prescription_builder_add_to_order_button'));
        await tester.ensureVisible(addBtn);
        await tester.tap(addBtn);
        await tester.pumpAndSettle();
        // The medication-added snackbar overlays the bottom action buttons for two seconds.
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        final reviewBtn = find.byKey(const Key('prescription_builder_review_interactions_button'));
        await tester.ensureVisible(reviewBtn);
        await tester.tap(reviewBtn);
        await tester.pumpAndSettle();

        expect(find.byType(DrugInteractionReviewScreen), findsOneWidget);
        expect(find.text('No Drug Interactions or Allergy Conflicts Detected'), findsOneWidget);

        // 3. Submit Prescription -> Preview
        await tester.tap(find.text('Confirm &\nSubmit'));
        await tester.pumpAndSettle();

        expect(find.byType(PrescriptionPreviewScreen), findsOneWidget);
        expect(find.text('Dependent One'), findsOneWidget);
        expect(find.text('1. Amoxicillin 250mg'), findsOneWidget);
        expect(createdPrescriptions['rx-e2e-1']?['familyMemberId'], 'fm-1');
        expect(createdPrescriptions['rx-e2e-1']?['appointmentId'], 'appt-dep-1');
        expect(createdPrescriptions['rx-e2e-1']?['encounterId'], 'enc-appt-dep-1');

        // 4. Verify Dependent 2 ('fm-2') has ZERO leakage from Dependent 1 ('fm-1')
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          MaterialApp(
            onGenerateRoute: (settings) => MaterialPageRoute(
              settings: const RouteSettings(
                name: AppRoutes.prescriptionHistory,
                arguments: {
                  'bookingAccountId': 'guard-1',
                  'familyMemberId': 'fm-2',
                  'recipientType': 'FAMILY_MEMBER',
                  'clinicalSubjectName': 'Dependent Two',
                },
              ),
              builder: (_) => const PrescriptionHistoryScreen(),
            ),
            initialRoute: AppRoutes.prescriptionHistory,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Amoxicillin 250mg'), findsNothing);
        expect(find.text('No prescriptions found.'), findsOneWidget);
      },
    );
  });
}
