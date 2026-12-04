import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/add_insurance_select_method_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_manual_review_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_card_details_page.dart';
import 'package:care_id_patient_app/features/insurance/domain/models/insurance_models.dart';
import 'package:care_id_patient_app/features/insurance/data/mock_insurance_repository.dart';

void main() {
  setUp(() {
    MockInsuranceRepository.instance.reset();
    MockInsuranceRepository.instance.isTestMode = true;
  });

  tearDown(() {
    MockInsuranceRepository.instance.reset();
  });

  testWidgets('AddInsuranceSelectMethodPage renders three registration options (360x760 viewport)', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: AddInsuranceSelectMethodPage(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Capture using Camera'), findsOneWidget);
    expect(find.text('Upload from Gallery'), findsOneWidget);
    expect(find.text('Enter Details Manually'), findsWidgets);
    expect(find.text('Start Scan'), findsOneWidget);
    expect(find.text('Browse Files'), findsOneWidget);
  });

  testWidgets('InsuranceManualReviewPage validates required fields and renders form', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: InsuranceManualReviewPage(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Insurance Provider Name *'), findsOneWidget);
    expect(find.text('Policy / Member Number *'), findsOneWidget);
    expect(find.text('Insurance Type *'), findsOneWidget);
    expect(find.text('Valid Up To (Expiry Date) *'), findsOneWidget);
    expect(find.text('Save Insurance'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    // Tap Save Insurance without entering fields
    await tester.tap(find.text('Save Insurance'));
    await tester.pumpAndSettle();

    expect(find.text('Please enter provider name'), findsOneWidget);
    expect(find.text('Please enter policy number'), findsOneWidget);
    expect(find.text('Please select expiry date'), findsOneWidget);
  });

  testWidgets('InsuranceCardDetailsPage renders policy details and native share action', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const testPolicy = InsurancePolicy(
      id: 'pol-synthetic-101',
      providerName: 'Kaiser Permanente',
      memberName: 'Alex Rivera',
      policyNumber: 'KP-99887766',
      groupNumber: 'GRP-772',
      payerId: 'PAYER-KP',
      rxBin: '003322',
      rxPcn: 'KP',
      rxGroup: 'GRP-772',
      planType: 'Comprehensive Health Coverage',
      insuranceType: 'Health',
      isPrimary: true,
      effectiveDate: '2026-01-01',
      expiryDate: '2027-12-31',
      status: 'ACTIVE',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: InsuranceCardDetailsPage(policyOverride: testPolicy),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Kaiser Permanente'), findsWidgets);
    expect(find.text('KP-99887766'), findsWidgets);
    expect(find.text('Share Policy'), findsOneWidget);
    expect(find.text('Cigna'), findsNothing);
  });
}
