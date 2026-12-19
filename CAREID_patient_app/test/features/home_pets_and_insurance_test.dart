import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/home/presentation/pages/home_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_dashboard_page.dart';
import 'package:care_id_patient_app/features/insurance/data/mock_insurance_repository.dart';
import 'package:care_id_patient_app/features/insurance/domain/models/insurance_models.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';

void main() {
  setUp(() {
    MockInsuranceRepository.instance.reset();
    MockInsuranceRepository.instance.isTestMode = true;
  });

  tearDown(() {
    MockInsuranceRepository.instance.reset();
  });

  testWidgets('Pets card in HomePage navigates to AppRoutes.petRecords', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    String? pushedRoute;

    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (settings) {
          pushedRoute = settings.name;
          return MaterialPageRoute(
            builder: (_) => Scaffold(body: Text('Destination: ${settings.name}')),
          );
        },
        home: const HomePage(),
      ),
    );

    await tester.pumpAndSettle();

    final petsFinder = find.text('Pets');
    expect(petsFinder, findsOneWidget);

    await tester.tap(petsFinder);
    await tester.pumpAndSettle();

    expect(pushedRoute, equals(AppRoutes.petRecords));
  });

  testWidgets('InsuranceDashboardPage displays empty state when no policy exists (360x760 viewport)', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: InsuranceDashboardPage(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('No Insurance Added Yet'), findsOneWidget);
    expect(find.text('Add Insurance Card'), findsOneWidget);
    expect(find.text('Cigna'), findsNothing);
    expect(find.text('CIG-112233'), findsNothing);
  });

  testWidgets('InsuranceDashboardPage displays real policy details when policy is present', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    MockInsuranceRepository.instance.updatePrimaryPolicy(
      const InsurancePolicy(
        id: 'pol-real-99',
        providerName: 'UnitedHealthcare Global',
        memberName: 'Alex Rivera',
        policyNumber: 'UHC-99887766',
        groupNumber: 'GRP-100',
        payerId: 'PAYER-UHC',
        rxBin: '001122',
        rxPcn: 'UHC',
        rxGroup: 'GRP-100',
        planType: 'Comprehensive Health Coverage',
        effectiveDate: 'Jan 01, 2025',
        expiryDate: '12 / 2028',
        deductibleAnnual: '\$250.00 / Year',
        totalBenefitsUsed: 350.0,
        totalBenefitsMax: 5000.0,
        inpatientCoveragePercent: 90,
        prescriptionCoveragePercent: 85,
        isVerified: true,
        status: 'Active',
        emergencyPhone: '1-800-UHC-HELP',
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: InsuranceDashboardPage(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('UnitedHealthcare Global'), findsOneWidget);
    expect(find.text('UHC-99887766'), findsOneWidget);
    expect(find.text('12 / 2028'), findsOneWidget);
    expect(find.text('No Insurance Added Yet'), findsNothing);
  });

  testWidgets('InsuranceDashboardPage hides PENDING VERIFICATION badge while preserving Health, OCR, and delete icon', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    MockInsuranceRepository.instance.updatePrimaryPolicy(
      const InsurancePolicy(
        id: 'pol-pending-1',
        providerName: 'Apollo Munich Health',
        memberName: 'Priya Nair',
        policyNumber: 'POL-556677',
        groupNumber: 'GRP-1',
        payerId: 'PAYER-1',
        rxBin: '',
        rxPcn: '',
        rxGroup: '',
        planType: 'Health',
        insuranceType: 'Health',
        effectiveDate: 'Jan 01, 2026',
        expiryDate: '12 / 2027',
        deductibleAnnual: '\$0',
        totalBenefitsUsed: 0,
        totalBenefitsMax: 5000,
        inpatientCoveragePercent: 80,
        prescriptionCoveragePercent: 80,
        isVerified: false,
        verificationStatus: 'PENDING',
        ocrStatus: 'APPROVED',
        status: 'Pending',
        emergencyPhone: '',
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: InsuranceDashboardPage(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('PENDING VERIFICATION'), findsNothing);
    expect(find.text('Health'), findsOneWidget);
    expect(find.text('Apollo Munich Health'), findsOneWidget);
    expect(find.text('Priya Nair'), findsOneWidget);
    expect(find.text('POL-556677'), findsOneWidget);
    expect(find.text('12 / 2027'), findsOneWidget);
    expect(find.text('Document OCR: Approved'), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    expect(find.text('Coverage Summary'), findsNothing);
    expect(find.text('Explore Network Providers'), findsNothing);
    expect(find.text('Quick Actions'), findsOneWidget);
  });
}
