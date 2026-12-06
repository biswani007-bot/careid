import 'dart:convert';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/data/models/clinical_models.dart' hide PrescriptionItem;
import 'package:careid_doctor/features/prescriptions/drug_interaction_review_screen.dart';
import 'package:careid_doctor/features/prescriptions/prescription_builder_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('screening reasons distinguish missing history, ambiguous ownership and outages', () {
    expect(screeningMissingDataMessage('ALLERGY_HISTORY_NOT_DOCUMENTED'), contains('Allergy history'));
    expect(screeningMissingDataMessage('MEDICATION_HISTORY_NOT_DOCUMENTED'), contains('not documented'));
    expect(screeningMissingDataMessage('MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED'), contains('unverified clinical ownership'));
    expect(screeningMissingDataMessage('ALLERGY_DATA_UNAVAILABLE'), contains('unavailable'));
    expect(screeningMissingDataMessage('MEDICATION_DATA_UNAVAILABLE'), contains('unavailable'));
    expect(screeningMissingDataMessage('UNKNOWN_REASON'), contains('could not be verified'));
  });
  const dependentPatient = Patient(
    id: 'fm-dir-001',
    name: 'Riya Mehta',
    age: 8,
    gender: 'Female',
    bloodGroup: 'A Positive',
    careId: 'CARE-DEP-08',
    clinicalSubjectType: 'FAMILY_MEMBER',
    clinicalSubjectId: 'fm-dir-001',
    familyMemberId: 'fm-dir-001',
    bookingAccountId: 'guard-dir-001',
  );

  const testItem = PrescriptionItem(
    id: 'item-1',
    medicineName: 'Ibuprofen',
    dosage: '200mg',
    frequency: 'Twice Daily (BID)',
    duration: '5 Days',
    route: 'Oral (PO)',
    instructions: 'After meals',
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'careid_doctor_access_token': 'test-token',
    });
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
  });

  Widget createTestWidget({
    dynamic routeArgs,
    DrugInteractionCheckResponse? interactionResult,
    void Function(Object?)? onPreviewOpened,
  }) {
    return MaterialApp(
      initialRoute: AppRoutes.drugInteractionReview,
      onGenerateRoute: (settings) {
        if (settings.name == AppRoutes.prescriptionPreview) {
          onPreviewOpened?.call(settings.arguments);
          return MaterialPageRoute(
            builder: (_) => const Scaffold(body: Center(child: Text('Prescription Preview Screen'))),
          );
        }
        return MaterialPageRoute(
          builder: (_) => DrugInteractionReviewScreen(
            interactionResult: interactionResult,
            routeArgsOverride: routeArgs,
          ),
        );
      },
    );
  }

  group('DrugInteractionReviewScreen Widget Tests (F14)', () {
    testWidgets('renders real backend interactions, duplicate therapy, and allergy alerts', (
      WidgetTester tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final conflictResponse = DrugInteractionCheckResponse.fromJson({
        'hasConflict': true,
        'severity': 'HIGH',
        'screeningStatus': 'COMPLETE', 'missingData': [],
        'patientProfileId': 'guard-dir-001', 'recipientType': 'FAMILY_MEMBER',
        'familyMemberId': 'fm-dir-001', 'clinicalSubjectId': 'fm-dir-001',
        'interactions': [
          {
            'drugA': 'Ibuprofen',
            'drugB': 'Warfarin',
            'severity': 'HIGH',
            'clinicalDescription': 'Elevated GI bleed risk.',
            'recommendation': 'Consider acetaminophen alternative.',
          },
        ],
        'duplicateTherapyAlerts': [
          {
            'drugA': 'Ibuprofen',
            'drugB': 'Naproxen',
            'therapeuticClass': 'NSAID',
            'warning': 'Concurrent NSAID use detected.',
          },
        ],
        'allergyAlerts': [
          {
            'drugName': 'Amoxicillin',
            'allergyMatched': 'Beta-lactam',
            'severity': 'SEVERE',
            'reaction': 'Anaphylaxis risk',
          },
        ],
      });

      await tester.pumpWidget(
        createTestWidget(
          routeArgs: {
            'items': [testItem],
            'bookingAccountId': 'guard-dir-001',
            'patient': dependentPatient,
            'interactionResult': conflictResponse,
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Interaction Review'), findsOneWidget);
      expect(find.text('Potential Interaction\nDetected'), findsOneWidget);
      expect(find.text('Ibuprofen'), findsWidgets);
      expect(find.text('Warfarin'), findsOneWidget);
      expect(find.text('Consider acetaminophen alternative.'), findsOneWidget);
      expect(find.text('Concurrent NSAID use detected.'), findsOneWidget);
      expect(find.textContaining('Beta-lactam'), findsOneWidget);
      expect(find.text('Ignore &\nProceed'), findsOneWidget);
      expect(find.text('Edit\nPrescription'), findsOneWidget);
    });

    testWidgets('renders zero-conflict state and submits ACTIVE prescription with idempotencyKey -> Preview', (
      WidgetTester tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      Map<String, dynamic>? submittedPayload;
      Object? previewArgs;

      ApiClient.testHttpClient = MockClient((req) async {
        if (req.method == 'POST' && req.url.path.endsWith('/doctors/patients/guard-dir-001/prescriptions')) {
          submittedPayload = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'success': true,
              'statusCode': 201,
              'data': {
                'id': 'rx-created-999',
                'status': 'ACTIVE',
                'familyMemberId': 'fm-dir-001',
                'clinicalSubjectName': 'Riya Mehta',
              },
            }),
            201,
          );
        }
        return http.Response('{"success":false,"statusCode":404}', 404);
      });

      final noConflict = DrugInteractionCheckResponse(hasConflict: false, severity: 'NONE', screeningStatus:'COMPLETE', patientProfileId:'guard-dir-001', recipientType:'FAMILY_MEMBER', familyMemberId:'fm-dir-001', clinicalSubjectId:'fm-dir-001');

      await tester.pumpWidget(
        createTestWidget(
          routeArgs: {
            'items': [testItem],
            'appointmentId': 'appt-dir-1',
            'encounterId': 'enc-dir-1',
            'bookingAccountId': 'guard-dir-001',
            'clinicalSubjectType': 'FAMILY_MEMBER',
            'clinicalSubjectId': 'fm-dir-001',
            'familyMemberId': 'fm-dir-001',
            'patient': dependentPatient,
            'diagnosis': 'Fever',
            'idempotencyKey': 'idem-key-123',
            'interactionResult': noConflict,
          },
          onPreviewOpened: (args) => previewArgs = args,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Drug Interactions or Allergy Conflicts Detected'), findsOneWidget);
      expect(find.text('Confirm &\nSubmit'), findsOneWidget);

      await tester.tap(find.text('Confirm &\nSubmit'));
      await tester.pumpAndSettle();

      expect(submittedPayload, isNotNull);
      expect(submittedPayload!['appointmentId'], 'appt-dir-1');
      expect(submittedPayload!['encounterId'], 'enc-dir-1');
      expect(submittedPayload!['familyMemberId'], 'fm-dir-001');
      expect(submittedPayload!['recipientType'], 'FAMILY_MEMBER');
      expect(submittedPayload!['idempotencyKey'], 'idem-key-123');
      expect(submittedPayload!['status'], 'ACTIVE');

      expect(find.text('Prescription Preview Screen'), findsOneWidget);
      final pMap = previewArgs as Map;
      expect(pMap['prescriptionId'], 'rx-created-999');
      expect(pMap['familyMemberId'], 'fm-dir-001');
      expect(pMap['recipientType'], 'FAMILY_MEMBER');
    });

    testWidgets('tapping Edit Prescription pops back', (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final noConflict = DrugInteractionCheckResponse(hasConflict: false, severity: 'NONE', screeningStatus:'COMPLETE', patientProfileId:'b-1', recipientType:'SELF', clinicalSubjectId:'b-1');

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DrugInteractionReviewScreen(
                        interactionResult: noConflict,
                        routeArgsOverride: {'items': [testItem], 'bookingAccountId': 'b-1'},
                      ),
                    ),
                  );
                },
                child: const Text('Open Review'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Review'));
      await tester.pumpAndSettle();
      expect(find.text('Interaction Review'), findsOneWidget);

      await tester.tap(find.text('Edit\nPrescription'));
      await tester.pumpAndSettle();
      expect(find.text('Open Review'), findsOneWidget);
    });
  });
}
