import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/widgets/care_id_notification_button.dart';
import 'package:care_id_patient_app/features/insurance/data/financing_api_service.dart';
import 'package:care_id_patient_app/features/insurance/data/treatment_offer_api_service.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/offer_details_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/offer_status_history_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/treatment_offers_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTreatmentOfferApiService implements TreatmentOfferApiService {
  int acceptCalls = 0;
  int rejectCalls = 0;
  int? lastExpectedVersion;
  String? lastDeclineReason;
  String? lastNotes;

  final PatientTreatmentOffer _baseOffer;

  _FakeTreatmentOfferApiService(this._baseOffer);

  @override
  Future<List<PatientTreatmentOffer>> getOffers() async => [_baseOffer];

  @override
  Future<PatientTreatmentOffer> getOfferDetails(String offerId) async =>
      _baseOffer.copyWith(status: 'PATIENT_REVIEWING');

  @override
  Future<PatientTreatmentOffer> acceptOffer({
    required String offerId,
    required int version,
    String? notes,
  }) async {
    acceptCalls++;
    lastExpectedVersion = version;
    lastNotes = notes;
    return _baseOffer.copyWith(
      status: 'RATIFIED_ACCEPTED',
      version: version + 1,
      patientResponseNotes: notes,
    );
  }

  @override
  Future<PatientTreatmentOffer> rejectOffer({
    required String offerId,
    required String reason,
    required int version,
  }) async {
    rejectCalls++;
    lastExpectedVersion = version;
    lastDeclineReason = reason;
    return _baseOffer.copyWith(
      status: 'DECLINED',
      version: version + 1,
      declineReason: reason,
    );
  }
}

PatientTreatmentOffer _sampleOffer({
  String status = 'DISPATCHED',
  String validUntil = '2099-12-31T23:59:59.000Z',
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
    financingEligible: true,
    recommendedTenureMonths: 12,
    validUntil: validUntil,
    clinicalIndication: 'Coronary artery evaluation',
    clinicalNotes: 'Fasting 8 hours prior to procedure.',
    status: status,
    version: 3,
  );
}

void main() {
  test('PatientTreatmentOffer.fromJson parses fields and guards correctly', () {
    final offer = PatientTreatmentOffer.fromJson({
      'id': 'off-1',
      'offerNumber': 'OFF-101',
      'procedureName': 'MRI Brain',
      'procedureCode': 'CPT-70553',
      'facilityName': 'CareID Central',
      'doctorName': 'Dr. House',
      'currency': 'USD',
      'grossEstimate': 1200,
      'discountAmount': 200,
      'discountPercent': 16.67,
      'netPayable': 1000,
      'financingEligible': true,
      'recommendedTenureMonths': 6,
      'validUntil': '2099-05-01T00:00:00.000Z',
      'clinicalIndication': 'Migraine workup',
      'clinicalNotes': 'No contrast required',
      'status': 'DISPATCHED',
      'version': 2,
    });

    expect(offer.offerNumber, 'OFF-101');
    expect(offer.procedureCode, 'CPT-70553');
    expect(offer.canRespond, isTrue);
    expect(offer.isExpired, isFalse);
    expect(offer.selectedPaymentOptionLabel, 'CareID Financing (6 months)');

    final expired = _sampleOffer(validUntil: '2020-01-01T00:00:00.000Z');
    expect(expired.isExpired, isTrue);
    expect(expired.canRespond, isFalse);

    final accepted = _sampleOffer(status: 'RATIFIED_ACCEPTED');
    expect(accepted.isAccepted, isTrue);
    expect(accepted.canRespond, isFalse);
  });

  testWidgets(
      'TreatmentOffersPage Review Offer navigates to treatmentOfferDetails with offerId and offer, never financingOptionDetails',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final offer = _sampleOffer();
    RouteSettings? pushedSettings;

    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (settings) {
          pushedSettings = settings;
          return MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('OfferDetailsStub')),
          );
        },
        home: TreatmentOffersPage(initialOffersForTesting: [offer]),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('OFF-2026-0099'), findsOneWidget);
    expect(find.text('Cardiac Catheterization (CPT-93458)'), findsOneWidget);
    expect(find.text('Review Offer'), findsOneWidget);

    await tester.tap(find.text('Review Offer'));
    await tester.pumpAndSettle();

    expect(pushedSettings?.name, AppRoutes.treatmentOfferDetails);
    expect(pushedSettings?.name, isNot(AppRoutes.financingOptionDetails));
    final args = pushedSettings?.arguments as Map<String, dynamic>;
    expect(args['offerId'], 'offer-123');
    expect(args['offer'], offer);
  });

  testWidgets(
      'OfferDetailsPage displays all required fields, disclosure, and accepts offer cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final offer = _sampleOffer();
    final fakeApi = _FakeTreatmentOfferApiService(offer);

    await tester.pumpWidget(
      MaterialApp(
        home: OfferDetailsPage(
          offerId: offer.id,
          initialOfferForTesting: offer,
          apiServiceForTesting: fakeApi,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Offer Reference: OFF-2026-0099'), findsOneWidget);
    expect(find.text('Cardiac Catheterization'), findsOneWidget);
    expect(find.text('CPT Code: CPT-93458'), findsOneWidget);
    expect(find.text('Metro Heart Institute'), findsOneWidget);
    expect(find.text('Doctor: Dr. Elena Rostova'), findsOneWidget);
    expect(find.text('USD 2500.00'), findsOneWidget);
    expect(find.text('-USD 500.00'), findsOneWidget);
    expect(find.text('USD 2000.00'), findsOneWidget);
    expect(find.text('CareID Financing (12 months)'), findsOneWidget);
    expect(find.text('Coronary artery evaluation'), findsOneWidget);
    expect(find.text('Fasting 8 hours prior to procedure.'), findsOneWidget);
    expect(find.text('DISPATCHED'), findsOneWidget);
    expect(
      find.textContaining('does NOT constitute lender credit approval'),
      findsOneWidget,
    );
    expect(find.text('#TRT-OFFER-8841'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Accept Treatment Offer'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Accept Treatment Offer'));
    await tester.pumpAndSettle();

    expect(fakeApi.acceptCalls, 1);
    expect(fakeApi.lastExpectedVersion, 3);
    expect(find.text('RATIFIED_ACCEPTED'), findsOneWidget);

    final disabledBtn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Accept Treatment Offer'),
    );
    expect(disabledBtn.onPressed, isNull);
  });

  testWidgets(
      'OfferStatusHistoryPage separates FinancingAgreementSnapshot and Doctor-Issued Treatment Offers in live mode',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final offer = _sampleOffer(status: 'RATIFIED_ACCEPTED');
    const agreement = FinancingAgreementSnapshot(
      id: 'agr-1',
      confirmationReference: 'FIN-REF-777',
      patientName: 'CareID Patient',
      status: 'ACCEPTED_ESTIMATED_PLAN',
      termsSummary: 'Estimated terms only.',
      procedureCode: 'CPT-70553',
      procedureName: 'Brain MRI Scan',
      procedureCategory: 'Radiology',
      facilityId: 'fac-1',
      facilityName: 'Metro General Hospital',
      packageId: 'pkg-1',
      packageCode: 'PKG-ZERO',
      packageName: 'Zero Cost 6M',
      financingProvider: 'CareCredit',
      currency: 'USD',
      standardCharge: 1200,
      facilityAdjustedCharge: 1200,
      offerDiscountAmount: 0,
      discountedTreatmentCost: 1200,
      downPaymentPercent: 10,
      downPaymentAmount: 120,
      financedPrincipal: 1080,
      processingFee: 0,
      apr: 0,
      tenureMonths: 6,
      estimatedMonthlyInstallment: 180,
      totalFinancingInterest: 0,
      totalRepayment: 1080,
      totalPatientPayable: 1200,
      acceptedAt: '2026-12-01T10:00:00.000Z',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: OfferStatusHistoryPage(
          initialOffersForTesting: [offer],
          initialAgreementsForTesting: const [agreement],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Accepted Treatment Financing (1)'), findsOneWidget);
    expect(find.text('FIN-REF-777'), findsOneWidget);
    expect(find.text('Doctor-Issued Treatment Offers (1)'), findsOneWidget);
    expect(find.text('OFF-2026-0099'), findsOneWidget);
    expect(find.text('#TRT-OFFER-8841'), findsNothing);
  });

  testWidgets('CareIDNotificationButton defaults to no unread badge when hasUnread is null',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CareIDNotificationButton(),
        ),
      ),
    );
    await tester.pump();

    // Red unread dot (0xFFBA1A1A) should not be shown initially
    final redDots = tester.widgetList<Container>(find.byType(Container)).where((c) {
      final dec = c.decoration;
      return dec is BoxDecoration && dec.color == const Color(0xFFBA1A1A);
    });
    expect(redDots, isEmpty);
  });
}
