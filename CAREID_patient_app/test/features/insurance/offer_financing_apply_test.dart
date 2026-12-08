import 'dart:io';

import 'package:care_id_patient_app/features/insurance/data/financing_api_service.dart';
import 'package:care_id_patient_app/features/insurance/data/treatment_offer_api_service.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/offer_details_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/offer_financing_apply_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeFinancingApiService implements FinancingApiService {
  final List<FinancingApplicationItem> applications;
  final List<FinancingOptionItem> options;
  final bool throwConflictOnApply;
  int applyCalls = 0;
  String? lastTreatmentOfferId;
  String? lastOptionId;
  int? lastTenureMonths;

  _FakeFinancingApiService({
    this.applications = const [],
    this.options = const [],
    this.throwConflictOnApply = false,
  });

  @override
  Future<List<FinancingApplicationItem>> getMyFinancingApplications() async =>
      applications;

  @override
  Future<List<FinancingOptionItem>> getFinancingOptions() async => options;

  @override
  Future<FinancingApplicationItem> applyForFinancing({
    required String optionId,
    required double requestedAmount,
    required int tenureMonths,
    String? treatmentOfferId,
    String? facilityId,
    String? treatmentName,
    double? monthlyIncome,
    String? employmentType,
    String? panOrNationalId,
    String? notes,
  }) async {
    applyCalls++;
    lastTreatmentOfferId = treatmentOfferId;
    lastOptionId = optionId;
    lastTenureMonths = tenureMonths;
    if (throwConflictOnApply) {
      throw const FinancingApiException(
        statusCode: 409,
        message: 'Application already exists for this offer.',
      );
    }
    return FinancingApplicationItem(
      id: 'app-new-1',
      applicationNumber: 'FIN-2026-0042',
      treatmentOfferId: treatmentOfferId,
      offerNumber: 'OFF-2026-0099',
      optionId: optionId,
      partnerName: 'CareCredit Health',
      treatmentName: treatmentName,
      requestedAmount: requestedAmount,
      tenureMonths: tenureMonths,
      monthlyEstimatedEmi: requestedAmount / tenureMonths,
      status: 'PENDING',
    );
  }

  @override
  Future<FinancingAgreementSnapshot> acceptAgreement({
    required String procedureCode,
    required String facilityId,
    required String packageId,
    required int tenureMonths,
    String? offerId,
    required String idempotencyKey,
  }) =>
      throw UnimplementedError();

  @override
  Future<FinancingCalculationResult> calculatePlan({
    required String procedureCode,
    required String facilityId,
    required String packageId,
    required int tenureMonths,
    String? offerId,
  }) =>
      throw UnimplementedError();

  @override
  Future<File> downloadConfirmationPdf({
    required String agreementId,
    required String confirmationReference,
  }) =>
      throw UnimplementedError();

  @override
  Future<List<FinancingAgreementSnapshot>> getAgreements() =>
      throw UnimplementedError();

  @override
  Future<FinancingCatalogueData> getCatalogue() => throw UnimplementedError();

  @override
  Future<void> openPdf(File file) => throw UnimplementedError();

  @override
  Future<void> sharePdf(File file, String confirmationReference) =>
      throw UnimplementedError();
}

PatientTreatmentOffer _acceptedOffer({
  bool financingEligible = true,
  String status = 'RATIFIED_ACCEPTED',
}) {
  return PatientTreatmentOffer(
    id: 'offer-123',
    offerNumber: 'OFF-2026-0099',
    procedureName: 'Cardiac Catheterization',
    procedureCode: 'CPT-93458',
    facilityName: 'Metro Heart Institute',
    doctorName: 'Dr. Elena Rostova',
    currency: 'USD',
    grossEstimate: 2500.0,
    discountAmount: 500.0,
    discountPercent: 20.0,
    netPayable: 2000.0,
    financingEligible: financingEligible,
    recommendedTenureMonths: 12,
    validUntil: '2099-12-31T23:59:59.000Z',
    clinicalIndication: 'Coronary artery evaluation',
    clinicalNotes: 'Fasting 8 hours prior to procedure.',
    status: status,
    version: 4,
  );
}

FinancingApplicationItem _sampleApplication(String status) {
  return FinancingApplicationItem(
    id: 'app-1',
    applicationNumber: 'FIN-2026-0001',
    treatmentOfferId: 'offer-123',
    offerNumber: 'OFF-2026-0099',
    optionId: 'opt-1',
    partnerName: 'CareCredit Health',
    treatmentName: 'Cardiac Catheterization',
    requestedAmount: 2000.0,
    tenureMonths: 12,
    monthlyEstimatedEmi: 166.67,
    status: status,
  );
}

void main() {
  test('FinancingApplicationItem maps displayStatusLabel accurately', () {
    expect(FinancingApplicationItem.statusLabelFor(null), 'Not Applied');
    expect(FinancingApplicationItem.statusLabelFor(''), 'Not Applied');
    expect(_sampleApplication('PENDING').displayStatusLabel, 'Submitted');
    expect(
      _sampleApplication('UNDER_REVIEW').displayStatusLabel,
      'Under Review',
    );
    expect(_sampleApplication('APPROVED').displayStatusLabel, 'Approved');
    expect(_sampleApplication('DISBURSED').displayStatusLabel, 'Approved');
    expect(_sampleApplication('REJECTED').displayStatusLabel, 'Rejected');
  });

  testWidgets(
    'OfferDetailsPage shows Select Package & Apply for Financing CTA when accepted, eligible, and Not Applied',
    (tester) async {
      final fakeFinancing = _FakeFinancingApiService(applications: []);

      await tester.pumpWidget(
        MaterialApp(
          home: OfferDetailsPage(
            initialOfferForTesting: _acceptedOffer(),
            financingApiServiceForTesting: fakeFinancing,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Financing Application Status'), findsOneWidget);
      expect(find.text('Not Applied'), findsOneWidget);
      expect(
        find.text('Select Package & Apply for Financing'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'OfferDetailsPage hides apply CTA when financing application is Submitted or Approved',
    (tester) async {
      final fakeSubmitted = _FakeFinancingApiService(
        applications: [_sampleApplication('PENDING')],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: OfferDetailsPage(
            key: const ValueKey('submitted-offer'),
            initialOfferForTesting: _acceptedOffer(),
            financingApiServiceForTesting: fakeSubmitted,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Submitted'), findsOneWidget);
      expect(find.text('Application #FIN-2026-0001'), findsOneWidget);
      expect(find.text('Select Package & Apply for Financing'), findsNothing);

      final fakeApproved = _FakeFinancingApiService(
        applications: [_sampleApplication('APPROVED')],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: OfferDetailsPage(
            key: const ValueKey('approved-offer'),
            initialOfferForTesting: _acceptedOffer(),
            financingApiServiceForTesting: fakeApproved,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('Select Package & Apply for Financing'), findsNothing);
    },
  );

  testWidgets(
    'OfferFinancingApplyPage submits application with treatmentOfferId and handles 409 conflict',
    (tester) async {
      final option = const FinancingOptionItem(
        id: 'opt-1',
        partnerName: 'CareCredit Health',
        name: 'Zero-Cost 12M',
        description: '0% APR for 12 months',
        minAmount: 500,
        maxAmount: 10000,
        tenureMonths: [6, 12, 24],
        interestRate: 0.0,
        processingFee: 1.5,
        features: ['Instant decision'],
      );

      final fakeConflictApi = _FakeFinancingApiService(
        applications: [_sampleApplication('PENDING')],
        options: [option],
        throwConflictOnApply: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: OfferFinancingApplyPage(
            offer: _acceptedOffer(),
            apiServiceForTesting: fakeConflictApi,
            initialOptionsForTesting: [option],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('OFF-2026-0099'), findsOneWidget);
      expect(find.text('Cardiac Catheterization'), findsOneWidget);
      expect(find.text('Zero-Cost 12M'), findsOneWidget);

      await tester.ensureVisible(find.text('Submit Financing Application'));
      await tester.tap(find.text('Submit Financing Application'));
      await tester.pumpAndSettle();

      expect(fakeConflictApi.applyCalls, 1);
      expect(fakeConflictApi.lastTreatmentOfferId, 'offer-123');
      expect(fakeConflictApi.lastOptionId, 'opt-1');
      expect(fakeConflictApi.lastTenureMonths, 12);
      expect(find.text('Existing Financing Application'), findsOneWidget);
    },
  );
}
