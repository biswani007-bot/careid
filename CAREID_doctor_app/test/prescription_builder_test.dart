import 'dart:convert';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/prescriptions/prescription_builder_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const dependentSubject = Patient(
    id: 'fm-pb-001',
    name: 'Riya Mehta',
    age: 8,
    gender: 'Female',
    bloodGroup: 'A Positive',
    careId: 'CARE-DEP-08',
    allergies: ['Amoxicillin'],
    chronicConditions: ['Seasonal Asthma'],
    clinicalSubjectType: 'FAMILY_MEMBER',
    clinicalSubjectId: 'fm-pb-001',
    familyMemberId: 'fm-pb-001',
    bookingAccountId: 'guard-pb-001',
    guardianName: 'Aarav Mehta',
    relationship: 'Daughter',
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'careid_doctor_access_token': 'test-token',
    });
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
  });

  Widget buildTestableWidget({
    dynamic routeArgs,
    void Function(Object?)? onReviewOpened,
  }) {
    return MaterialApp(
      initialRoute: AppRoutes.prescriptionBuilder,
      onGenerateRoute: (settings) {
        if (settings.name == AppRoutes.drugInteractionReview) {
          onReviewOpened?.call(settings.arguments);
          return MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('Drug Interaction Review Screen')),
          );
        }
        return MaterialPageRoute(
          builder: (_) => PrescriptionBuilderScreen(routeArgsOverride: routeArgs),
        );
      },
    );
  }

  group('PrescriptionBuilderScreen Widget Tests (F14)', () {
    testWidgets('shows clean empty state when opened with no patient/visit context', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildTestableWidget(routeArgs: null));
      await tester.pumpAndSettle();

      expect(find.text('No patient selected for prescription.'), findsOneWidget);
      expect(find.text('John Doe'), findsNothing);
      expect(find.text('HV-99214'), findsNothing);
      expect(find.text('Lisinopril 10mg'), findsNothing);
    });

    testWidgets('hydrates dependent subject profile & vitals and starts with empty medication list', (
      WidgetTester tester,
    ) async {
      final calledPaths = <String>[];
      ApiClient.testHttpClient = MockClient((req) async {
        calledPaths.add(req.url.path);
        if (req.url.path.endsWith('/doctors/clinical-subjects/family/fm-pb-001/profile')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'data': {
                'id': 'fm-pb-001',
                'fullName': 'Riya Mehta',
                'allergies': ['Amoxicillin'],
                'chronicConditions': ['Seasonal Asthma'],
              },
            }),
            200,
          );
        }
        if (req.url.path.endsWith('/doctors/clinical-subjects/family/fm-pb-001/vitals')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'data': [
                {'systolicBp': 102, 'diastolicBp': 66, 'pulseBpm': 88},
              ],
            }),
            200,
          );
        }
        return http.Response('{"success":true,"statusCode":200,"data":[]}', 200);
      });

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        buildTestableWidget(
          routeArgs: {
            'appointmentId': 'appt-1',
            'encounterId': 'enc-1',
            'doctorId': 'doc-1',
            'bookingAccountId': 'guard-pb-001',
            'clinicalSubjectType': 'FAMILY_MEMBER',
            'clinicalSubjectId': 'fm-pb-001',
            'familyMemberId': 'fm-pb-001',
            'patient': dependentSubject,
            'diagnosis': 'Acute Bronchitis',
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(calledPaths.any((p) => p.endsWith('/doctors/clinical-subjects/family/fm-pb-001/profile')), isTrue);
      expect(calledPaths.any((p) => p.endsWith('/doctors/clinical-subjects/family/fm-pb-001/vitals')), isTrue);
      expect(calledPaths.any((p) => p.contains('/doctors/patients/guard-pb-001')), isFalse);

      expect(find.text('Riya Mehta'), findsOneWidget);
      expect(find.text('FAMILY_MEMBER'), findsOneWidget);
      expect(find.text('Amoxicillin'), findsOneWidget);
      expect(find.text('John Doe'), findsNothing);
      expect(find.text('Penicillin'), findsNothing);
      expect(find.text('Latex (Mild)'), findsNothing);
      expect(find.text('Lisinopril 10mg'), findsNothing);
      expect(find.textContaining('102/66 mmHg'), findsOneWidget);
    });

    testWidgets('adds medication, saves draft via backend, and forwards full context on Review Interactions', (
      WidgetTester tester,
    ) async {
      final postedPayloads = <String, Map<String, dynamic>>{};
      Object? forwardedReviewArgs;

      ApiClient.testHttpClient = MockClient((req) async {
        if (req.url.path.endsWith('/doctors/clinical-subjects/family/fm-pb-001/profile')) {
          return http.Response(jsonEncode({'success': true, 'statusCode': 200, 'data': {'id': 'fm-pb-001', 'fullName': 'Riya Mehta'}}), 200);
        }
        if (req.url.path.endsWith('/doctors/clinical-subjects/family/fm-pb-001/vitals')) {
          return http.Response(jsonEncode({'success': true, 'statusCode': 200, 'data': []}), 200);
        }
        if (req.method == 'POST' && req.url.path.endsWith('/doctors/patients/guard-pb-001/prescriptions')) {
          postedPayloads['draft'] = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(jsonEncode({'success': true, 'statusCode': 201, 'data': {'id': 'rx-draft-1', 'status': 'DRAFT'}}), 201);
        }
        if (req.method == 'POST' && req.url.path.endsWith('/prescriptions/check-interactions')) {
          postedPayloads['check'] = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 200,
              'data': {
                'hasConflict': false,
                'severity': 'NONE',
                'screeningStatus': 'COMPLETE', 'missingData': [],
                'patientProfileId': 'guard-pb-001', 'recipientType': 'FAMILY_MEMBER',
                'familyMemberId': 'fm-pb-001', 'clinicalSubjectId': 'fm-pb-001',
                'interactions': [],
                'allergyAlerts': [],
                'duplicateTherapyAlerts': [],
              },
            }),
            200,
          );
        }
        return http.Response('{"success":true,"statusCode":200,"data":[]}', 200);
      });

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        buildTestableWidget(
          routeArgs: {
            'appointmentId': 'appt-1',
            'encounterId': 'enc-1',
            'doctorId': 'doc-1',
            'bookingAccountId': 'guard-pb-001',
            'clinicalSubjectType': 'FAMILY_MEMBER',
            'clinicalSubjectId': 'fm-pb-001',
            'familyMemberId': 'fm-pb-001',
            'patient': dependentSubject,
            'diagnosis': 'Acute Bronchitis',
          },
          onReviewOpened: (args) => forwardedReviewArgs = args,
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('prescription_builder_medicine_name')), 'Azithromycin');
      await tester.enterText(find.byKey(const Key('prescription_builder_dosage')), '250mg');
      await tester.enterText(find.byKey(const Key('prescription_builder_duration')), '5 Days');

      final addBtn = find.byKey(const Key('prescription_builder_add_to_order_button'));
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(find.text('Azithromycin'), findsOneWidget);
      expect(find.textContaining('250mg'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('prescription_builder_save_draft_button')));
      await tester.pumpAndSettle();

      expect(postedPayloads['draft'], isNotNull);
      expect(postedPayloads['draft']!['status'], 'DRAFT');
      expect(postedPayloads['draft']!['familyMemberId'], 'fm-pb-001');
      expect(postedPayloads['draft']!['appointmentId'], 'appt-1');
      expect(postedPayloads['draft']!['encounterId'], 'enc-1');
      expect(postedPayloads['draft']!['idempotencyKey'], isNotEmpty);
      final firstDraftKey = postedPayloads['draft']!['idempotencyKey'];
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('prescription_builder_save_draft_button')));
      await tester.pumpAndSettle();
      expect(postedPayloads['draft']!['idempotencyKey'], firstDraftKey);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('prescription_builder_review_interactions_button')));
      await tester.pumpAndSettle();

      expect(postedPayloads['check'], isNotNull);
      expect(postedPayloads['check']!['patientProfileId'], 'guard-pb-001');
      expect(postedPayloads['check']!['familyMemberId'], 'fm-pb-001');
      expect(find.text('Drug Interaction Review Screen'), findsOneWidget);

      final reviewMap = forwardedReviewArgs as Map;
      expect(reviewMap['appointmentId'], 'appt-1');
      expect(reviewMap['encounterId'], 'enc-1');
      expect(reviewMap['bookingAccountId'], 'guard-pb-001');
      expect(reviewMap['familyMemberId'], 'fm-pb-001');
      expect(postedPayloads['draft']!['idempotencyKey'], '${reviewMap['idempotencyKey']}_draft');
    });
  });
}
