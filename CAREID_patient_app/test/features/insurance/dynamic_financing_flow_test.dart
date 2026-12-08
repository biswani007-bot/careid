import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/features/insurance/data/financing_api_service.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/financing_option_details_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/financing_review_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/financing_select_facility_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/financing_select_package_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/offer_accepted_confirmation_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/state/financing_flow_controller.dart';

const _sampleCatalogue = FinancingCatalogueData(
  procedures: [
    ProcedureCatalogueItem(
      id: 'proc-1',
      code: 'CPT-99213',
      name: 'Cardiac Consultation',
      category: 'Cardiology',
      description: 'Specialist evaluation',
      standardCharge: 500,
      currency: 'USD',
      status: 'ACTIVE',
    ),
    ProcedureCatalogueItem(
      id: 'proc-2',
      code: 'CPT-70553',
      name: 'Brain MRI Scan',
      category: 'Radiology',
      description: 'Diagnostic MRI imaging',
      standardCharge: 1200,
      currency: 'USD',
      status: 'ACTIVE',
    ),
  ],
  facilities: [
    FinancingFacilityItem(
      id: 'fac-1',
      name: 'Metro General Hospital',
      facilityCode: 'FAC-METRO-001',
      facilityType: 'HOSPITAL',
      city: 'Austin',
      state: 'TX',
      billingCurrency: 'USD',
    ),
  ],
  facilityPrices: [
    FacilityPriceOverride(
      id: 'fpp-1',
      procedureId: 'proc-1',
      facilityId: 'fac-1',
      price: 600,
      currency: 'USD',
      isActive: true,
    ),
  ],
  packages: [
    FinancingPackageItem(
      id: 'pkg-1',
      code: 'PKG-ZERO',
      name: 'Zero Cost 6M',
      provider: 'CareCredit',
      description: '0% APR',
      apr: 0,
      minDownPaymentPercent: 10,
      tenureMonths: [6, 12],
      processingFee: 25,
      isActive: true,
    ),
  ],
  applicableOffers: [],
);

const _sampleCalculation = FinancingCalculationResult(
  termsType: 'ESTIMATED',
  disclaimer: 'Estimated terms only.',
  procedureCode: 'CPT-99213',
  procedureName: 'Cardiac Consultation',
  procedureCategory: 'Cardiology',
  facilityId: 'fac-1',
  facilityName: 'Metro General Hospital',
  isOverrideApplied: true,
  packageId: 'pkg-1',
  packageCode: 'PKG-ZERO',
  packageName: 'Zero Cost 6M',
  financingProvider: 'CareCredit',
  breakdown: FinancingBreakdown(
    currency: 'USD',
    standardCharge: 500,
    facilityAdjustedCharge: 600,
    offerDiscountAmount: 100,
    discountedTreatmentCost: 500,
    downPaymentPercent: 10,
    downPaymentAmount: 50,
    financedPrincipal: 450,
    processingFee: 25,
    apr: 0,
    tenureMonths: 6,
    estimatedMonthlyInstallment: 75,
    totalFinancingInterest: 0,
    totalRepayment: 450,
    totalPatientPayable: 525,
  ),
);

void main() {
  testWidgets(
      'Step 1 (Select Procedure) shows procedures only, filters by search/category, and navigates to Step 2',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        routes: {
          AppRoutes.financingSelectFacility: (context) =>
              const FinancingSelectFacilityPage(),
        },
        home: const FinancingOptionDetailsPage(
          initialCatalogueForTesting: _sampleCatalogue,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Step 1 of 4'), findsOneWidget);
    expect(find.text('Select Procedure'), findsOneWidget);
    expect(find.text('CPT-99213'), findsOneWidget);
    expect(find.text('Cardiac Consultation'), findsOneWidget);
    expect(find.text('Brain MRI Scan'), findsOneWidget);
    // Facility & package UI must NOT appear on Step 1
    expect(find.text('Metro General Hospital'), findsNothing);
    expect(find.text('Zero Cost 6M'), findsNothing);

    // Continue button disabled until a procedure is selected
    final disabledBtn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Continue to Facility'),
    );
    expect(disabledBtn.onPressed, isNull);

    // Filter by category chip
    await tester.tap(find.text('Cardiology').first);
    await tester.pumpAndSettle();
    expect(find.text('Cardiac Consultation'), findsOneWidget);
    expect(find.text('Brain MRI Scan'), findsNothing);

    // Select procedure and verify CTA enables
    await tester.tap(find.text('Cardiac Consultation'));
    await tester.pumpAndSettle();

    final enabledBtn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Continue to Facility'),
    );
    expect(enabledBtn.onPressed, isNotNull);

    // Navigate to Step 2
    await tester.tap(find.text('Continue to Facility'));
    await tester.pumpAndSettle();

    expect(find.text('Step 2 of 4'), findsOneWidget);
    expect(find.text('Select Facility'), findsOneWidget);
    expect(find.text('Metro General Hospital'), findsOneWidget);
    expect(find.text('USD 600.00'), findsOneWidget);
    expect(find.text('Facility Rate'), findsOneWidget);
    // Package UI must NOT appear on Step 2
    expect(find.text('Zero Cost 6M'), findsNothing);

    // Back preserves selected procedure on Step 1
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 4'), findsOneWidget);
    final preservedBtn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Continue to Facility'),
    );
    expect(preservedBtn.onPressed, isNotNull);
  });

  testWidgets(
      'Step 3 (Select Financing Package) displays summary, packages, tenures, and seeded calculation preview',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller =
        FinancingFlowController(initialCatalogue: _sampleCatalogue);
    controller.selectProcedure(_sampleCatalogue.procedures.first);
    controller.selectFacility(_sampleCatalogue.facilities.first);
    controller.seedCalculationForTesting(_sampleCalculation);
    controller.selectPackage(_sampleCatalogue.packages.first);
    controller.selectTenure(6);

    await tester.pumpWidget(
      MaterialApp(
        routes: {
          AppRoutes.financingReview: (context) => const FinancingReviewPage(),
        },
        home: FinancingSelectPackagePage(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Step 3 of 4'), findsOneWidget);
    expect(find.text('Select Financing Package'), findsOneWidget);
    expect(find.textContaining('Cardiac Consultation'), findsOneWidget);
    expect(find.textContaining('Metro General Hospital'), findsOneWidget);
    expect(find.text('Zero Cost 6M'), findsOneWidget);
    expect(find.text('CareCredit • PKG-ZERO'), findsOneWidget);
    expect(find.text('6 mo'), findsOneWidget);
    expect(find.text('12 mo'), findsOneWidget);
    expect(find.text('ESTIMATED MONTHLY INSTALLMENT'), findsOneWidget);
    expect(find.text('USD 75.00 / mo'), findsOneWidget);

    await tester.tap(find.text('Review Calculation'));
    await tester.pumpAndSettle();

    expect(find.text('Step 4 of 4'), findsOneWidget);
    expect(find.text('Review Calculation'), findsOneWidget);
  });

  testWidgets(
      'FinancingReviewPage displays Step 4 of 4, itemized breakdown, and enables Accept Offer only after confirmation',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: FinancingReviewPage(calculation: _sampleCalculation),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Step 4 of 4'), findsOneWidget);
    expect(find.text('ESTIMATED FINANCING TERMS'), findsOneWidget);
    expect(find.text('USD 500.00'), findsWidgets);
    expect(find.text('USD 600.00'), findsOneWidget);
    expect(find.text('USD 75.00'), findsOneWidget);
    expect(find.text('USD 525.00'), findsOneWidget);

    final acceptBtn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Accept Offer'),
    );
    expect(acceptBtn.onPressed, isNull);

    await tester.scrollUntilVisible(
      find.byType(CheckboxListTile),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();

    final acceptBtnEnabled = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Accept Offer'),
    );
    expect(acceptBtnEnabled.onPressed, isNotNull);
    expect(find.text('Explore Alternative Financing Options'), findsOneWidget);
  });

  testWidgets(
      'OfferAcceptedConfirmationPage renders accepted snapshot and PDF download button',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const agr = FinancingAgreementSnapshot(
      id: 'agr-1',
      confirmationReference: 'FIN-20261207-AABBCC',
      patientName: 'Alex Rivera',
      procedureCode: 'CPT-99213',
      procedureName: 'Cardiac Consultation',
      procedureCategory: 'Cardiology',
      facilityId: 'fac-1',
      facilityName: 'Metro General Hospital',
      packageId: 'pkg-1',
      packageCode: 'PKG-ZERO',
      packageName: 'Zero Cost 6M',
      financingProvider: 'CareCredit',
      offerDiscountAmount: 100,
      currency: 'USD',
      standardCharge: 500,
      facilityAdjustedCharge: 600,
      discountedTreatmentCost: 500,
      apr: 0,
      processingFee: 25,
      downPaymentPercent: 10,
      downPaymentAmount: 50,
      financedPrincipal: 450,
      tenureMonths: 6,
      estimatedMonthlyInstallment: 75,
      totalFinancingInterest: 0,
      totalRepayment: 450,
      totalPatientPayable: 525,
      status: 'ACCEPTED_PENDING_REVIEW',
      termsSummary: 'Zero Cost 6M',
      acceptedAt: '2026-12-07T00:00:00.000Z',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: OfferAcceptedConfirmationPage(agreement: agr),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Financing Acceptance Recorded'), findsOneWidget);
    expect(find.text('Ref: FIN-20261207-AABBCC'), findsOneWidget);
    expect(find.text('Download Confirmation Pass (PDF)'), findsOneWidget);
    expect(find.text('Offer History'), findsOneWidget);
  });
}
