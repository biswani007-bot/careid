import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/core/services/session_service.dart';
import 'package:careid_doctor/core/widgets/empty_state_view.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:careid_doctor/features/treatment_offers/models/treatment_offer_models.dart';
import 'package:careid_doctor/features/treatment_offers/screens/doctor_clinical_handoff_screen.dart';
import 'package:careid_doctor/features/treatment_offers/screens/doctor_offer_clearance_screen.dart';
import 'package:careid_doctor/features/treatment_offers/screens/doctor_procedure_availability_screen.dart';
import 'package:careid_doctor/features/treatment_offers/screens/doctor_treatment_offer_detail_screen.dart';

Map<String, dynamic> _offerJson({
  required String id,
  required String status,
}) {
  return {
    'id': id,
    'offerNumber': 'OFF-2026-001',
    'doctorProfileId': 'doc-1',
    'patientProfileId': 'pat-1',
    'patientName': 'Jane Doe',
    'facilityId': 'fac-1',
    'facilityName': 'CareID Heart Center',
    'procedureCode': '93458',
    'procedureName': 'Diagnostic Coronary Angiography',
    'procedureCategory': 'CARDIOLOGY',
    'clinicalIndication': 'Chest pain with positive stress test',
    'grossEstimate': 2500.0,
    'discountAmount': 250.0,
    'netPayable': 2250.0,
    'currency': 'USD',
    'financingEligible': true,
    'recommendedTenureMonths': 12,
    'status': status,
    'validUntil': '2027-01-31T00:00:00.000Z',
    'createdAt': '2026-12-01T10:00:00.000Z',
    'updatedAt': '2026-12-01T10:00:00.000Z',
    'procedures': [],
    'history': [],
  };
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'careid_doctor_access_token': 'test-token',
      'careid_doctor_refresh_token': 'test-refresh',
      'careid_doctor_user_id': 'doc-user-1',
      'careid_doctor_profile_id': 'doc-1',
    });
    await SessionService().init();
    await SessionService().saveAuthTokens(
      accessToken: 'test-token',
      refreshToken: 'test-refresh',
    );
  });

  tearDown(() {
    ApiClient.testHttpClient = null;
  });

  group('Post-Treatment-Offer Models', () {
    test('Financing pending / accepted_pending_review never reports approved', () {
      final pending = BoundFinancingModel.fromJson({
        'id': 'fin-1',
        'treatmentOfferId': 'off-1',
        'partnerName': 'MedFin Partners',
        'maxApprovedAmount': 3000,
        'minDownPayment': 300,
        'interestRate': 8.5,
        'processingFee': 50,
        'status': 'ACCEPTED_PENDING_REVIEW',
      });
      expect(pending.isApproved, isFalse);
      expect(pending.isPendingVerification, isTrue);
      expect(pending.displayVerificationStatus, equals('Pending Verification'));

      final pending2 = BoundFinancingModel.fromJson({
        'id': 'fin-2',
        'treatmentOfferId': 'off-1',
        'partnerName': 'MedFin Partners',
        'maxApprovedAmount': 3000,
        'minDownPayment': 300,
        'interestRate': 8.5,
        'processingFee': 50,
        'status': 'PENDING',
      });
      expect(pending2.isApproved, isFalse);
      expect(pending2.isPendingVerification, isTrue);
      expect(pending2.displayVerificationStatus, equals('Submitted'));
    });

    test('Clearance pending mandatory items never reports cleared', () {
      final clearance = OfferClearanceModel.fromJson({
        'treatmentOfferId': 'off-1',
        'overallStatus': 'CLEARED',
        'completedGatesCount': 1,
        'totalGatesCount': 2,
        'readinessPercentage': 50,
        'requirements': [
          {
            'id': 'r1',
            'code': 'REQ-LAB-CBC',
            'name': 'Complete Blood Count',
            'category': 'LAB',
            'isMandatory': true,
            'status': 'CLEARED',
          },
          {
            'id': 'r2',
            'code': 'REQ-ANES',
            'name': 'Anesthesia Evaluation',
            'category': 'SPECIALIST',
            'isMandatory': true,
            'status': 'PENDING',
          },
        ],
      });

      expect(clearance.isCleared, isFalse);
      expect(clearance.pendingMandatoryCount, equals(1));
      expect(clearance.effectiveOverallStatus, equals('PARTIALLY_CLEARED'));
    });
  });

  group('Patient Acceptance Gate in DoctorTreatmentOfferDetailScreen', () {
    for (final blockedStatus in ['DISPATCHED', 'DECLINED', 'EXPIRED']) {
      testWidgets(
        'Disables post-acceptance actions when status is $blockedStatus',
        (tester) async {
          ApiClient.testHttpClient = MockClient((request) async {
            if (request.url.path.endsWith('/doctors/treatment-offers/off-gate')) {
              return http.Response(
                jsonEncode({
                  'success': true,
                  'data': _offerJson(id: 'off-gate', status: blockedStatus),
                }),
                200,
              );
            }
            return http.Response(
              jsonEncode({'success': false, 'message': 'Not found'}),
              404,
            );
          });

          await tester.pumpWidget(
            MaterialApp(
              routes: {
                AppRoutes.offerClinicalHandoff: (_) =>
                    const Scaffold(body: Text('Handoff Route')),
              },
              home: const DoctorTreatmentOfferDetailScreen(offerId: 'off-gate'),
            ),
          );
          await tester.pumpAndSettle();

          await tester.scrollUntilVisible(
            find.text('Post-Acceptance Workflow'),
            200,
          );
          expect(find.text('Post-Acceptance Workflow'), findsOneWidget);
          expect(
            find.textContaining('Locked until patient accepts'),
            findsOneWidget,
          );

          // Tapping Clinical Handoff must NOT navigate when gated
          await tester.scrollUntilVisible(
            find.text('Clinical Handoff'),
            200,
          );
          await tester.ensureVisible(find.text('Clinical Handoff'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Clinical Handoff'));
          await tester.pumpAndSettle();
          expect(find.text('Handoff Route'), findsNothing);
        },
      );
    }

    testWidgets(
      'Enables post-acceptance actions when status is RATIFIED_ACCEPTED',
      (tester) async {
        ApiClient.testHttpClient = MockClient((request) async {
          if (request.url.path.endsWith('/doctors/treatment-offers/off-acc')) {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': _offerJson(id: 'off-acc', status: 'RATIFIED_ACCEPTED'),
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({'success': false, 'message': 'Not found'}),
            404,
          );
        });

        await tester.pumpWidget(
          MaterialApp(
            routes: {
              AppRoutes.offerClinicalHandoff: (_) =>
                  const Scaffold(body: Text('Handoff Route')),
            },
            home: const DoctorTreatmentOfferDetailScreen(offerId: 'off-acc'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Post-Acceptance Workflow'),
          200,
        );
        expect(find.text('Post-Acceptance Workflow'), findsOneWidget);
        expect(find.textContaining('Locked until patient accepts'), findsNothing);

        await tester.scrollUntilVisible(
          find.text('Clinical Handoff'),
          200,
        );
        await tester.tap(find.text('Clinical Handoff'));
        await tester.pumpAndSettle();
        expect(find.text('Handoff Route'), findsOneWidget);
      },
    );
  });

  group('Post-Offer Workflow Screens', () {
    testWidgets(
      'DoctorProcedureAvailabilityScreen renders EmptyStateView when no slots exist',
      (tester) async {
        ApiClient.testHttpClient = MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/doctors/treatment-offers/off-1')) {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': _offerJson(id: 'off-1', status: 'RATIFIED_ACCEPTED'),
              }),
              200,
            );
          }
          if (path.endsWith('/doctors/treatment-offers/off-1/clearance')) {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'treatmentOfferId': 'off-1',
                  'overallStatus': 'CLEARED',
                  'completedGatesCount': 1,
                  'totalGatesCount': 1,
                  'readinessPercentage': 100,
                  'requirements': [],
                },
              }),
              200,
            );
          }
          if (path.contains('/schedules/doctor/doc-1/availability')) {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'doctorProfileId': 'doc-1',
                  'timezone': 'UTC',
                  'availableDates': [],
                  'slots': [],
                },
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'success': false}), 404);
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: DoctorProcedureAvailabilityScreen(offerId: 'off-1'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(EmptyStateView), findsOneWidget);
        expect(find.text('No Available Slots'), findsOneWidget);
      },
    );

    testWidgets(
      'DoctorClinicalHandoffScreen shows Pending Verification for ACCEPTED_PENDING_REVIEW financing',
      (tester) async {
        ApiClient.testHttpClient = MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/doctors/treatment-offers/off-fin')) {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': _offerJson(id: 'off-fin', status: 'RATIFIED_ACCEPTED'),
              }),
              200,
            );
          }
          if (path.endsWith('/doctors/treatment-offers/off-fin/handoff')) {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'offerId': 'off-fin',
                  'isAccepted': true,
                  'handoffStatus': 'PENDING',
                  'handoffRecorded': false,
                  'procedurePriority': 'ELECTIVE',
                },
              }),
              200,
            );
          }
          if (path.endsWith('/doctors/treatment-offers/off-fin/financing')) {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'id': 'fin-1',
                  'treatmentOfferId': 'off-fin',
                  'partnerName': 'CareFin',
                  'maxApprovedAmount': 2500,
                  'minDownPayment': 250,
                  'interestRate': 5.0,
                  'processingFee': 25,
                  'status': 'ACCEPTED_PENDING_REVIEW',
                },
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'success': false}), 404);
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: DoctorClinicalHandoffScreen(offerId: 'off-fin'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('PENDING VERIFICATION'), findsOneWidget);
        expect(find.text('APPROVED'), findsNothing);
      },
    );

    testWidgets(
      'DoctorOfferClearanceScreen does not show CLEARED when mandatory items are pending',
      (tester) async {
        ApiClient.testHttpClient = MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/doctors/treatment-offers/off-clr')) {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': _offerJson(id: 'off-clr', status: 'RATIFIED_ACCEPTED'),
              }),
              200,
            );
          }
          if (path.endsWith('/doctors/treatment-offers/off-clr/clearance')) {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'treatmentOfferId': 'off-clr',
                  'overallStatus': 'PENDING',
                  'completedGatesCount': 0,
                  'totalGatesCount': 1,
                  'readinessPercentage': 0,
                  'requirements': [
                    {
                      'id': 'r1',
                      'code': 'REQ-CARDIO',
                      'name': 'Cardiology Pre-Op Clearance',
                      'category': 'SPECIALIST',
                      'isMandatory': true,
                      'status': 'PENDING',
                      'unmetReason': 'Awaiting cardiologist sign-off',
                    }
                  ],
                },
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'success': false}), 404);
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: DoctorOfferClearanceScreen(offerId: 'off-clr'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Cardiology Pre-Op Clearance'), findsOneWidget);
        expect(find.text('PENDING'), findsWidgets);
        expect(find.text('CLEARED'), findsNothing);
      },
    );
  });
}
