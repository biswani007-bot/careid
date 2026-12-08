import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/features/insurance/data/mock_insurance_repository.dart';
import 'package:care_id_patient_app/features/insurance/domain/models/insurance_models.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_dashboard_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_financing_hub_page.dart';

void main() {
  setUp(() {
    MockInsuranceRepository.instance.reset();
    MockInsuranceRepository.instance.isTestMode = true;
    MockInsuranceRepository.instance.updatePrimaryPolicy(
      const InsurancePolicy(
        id: 'pol-test-1',
        providerName: 'CareShield Health',
        memberName: 'Alex Rivera',
        policyNumber: 'CS-112233',
        groupNumber: 'GRP-1',
        payerId: 'PAY-1',
        rxBin: '001122',
        rxPcn: 'CS',
        rxGroup: 'GRP-1',
        planType: 'Comprehensive Health Coverage',
        effectiveDate: 'Jan 01, 2026',
        expiryDate: '12 / 2028',
        deductibleAnnual: r'$250.00 / Year',
        totalBenefitsUsed: 350.0,
        totalBenefitsMax: 5000.0,
        inpatientCoveragePercent: 90,
        prescriptionCoveragePercent: 85,
        isVerified: true,
        status: 'Active',
        emergencyPhone: '1-800-555-0100',
      ),
    );
  });

  tearDown(() {
    MockInsuranceRepository.instance.reset();
  });

  testWidgets('InsuranceDashboardPage Quick Actions shows 4 cleaned cards and routes cleanly', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final pushedRoutes = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (settings) {
          pushedRoutes.add(settings.name);
          return MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('Mock')),
              body: Text('Route: ${settings.name}'),
            ),
          );
        },
        home: const InsuranceDashboardPage(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Payment Options'), findsNothing);
    expect(find.text('View Details'), findsNothing);
    expect(find.text('Financing Hub'), findsNothing);
    expect(find.text('Offer History'), findsNothing);

    expect(find.text('Add Insurance'), findsOneWidget);
    expect(find.text('Share Digital ID'), findsOneWidget);
    expect(find.text('Treatment Financing'), findsOneWidget);
    expect(find.text('Offer and Treatment History'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Offer and Treatment History'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Treatment Financing'));
    await tester.pumpAndSettle();
    expect(pushedRoutes.last, AppRoutes.insuranceFinancingHub);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Offer and Treatment History'));
    await tester.pumpAndSettle();
    expect(pushedRoutes.last, AppRoutes.offerStatusHistory);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Share Digital ID'));
    await tester.pumpAndSettle();
    expect(pushedRoutes.last, AppRoutes.qrDashboard);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add Insurance'));
    await tester.pumpAndSettle();
    expect(pushedRoutes.last, AppRoutes.addInsuranceMethod);
  });

  testWidgets('InsuranceFinancingHubPage is renamed to Treatment Financing and removes balance & health insurance cards', (tester) async {
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: InsuranceFinancingHubPage(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Comprehensive Care Balance'), findsNothing);
    expect(find.text('Health Insurance'), findsNothing);
    expect(find.text('Insurance & Financing'), findsNothing);
    expect(find.text('PLAN FINDER MATCH'), findsNothing);
    expect(find.text('Need coverage? Compare partner plans'), findsNothing);

    expect(find.text('Treatment Financing'), findsWidgets);
    expect(find.text('Treatment Offers'), findsOneWidget);
    expect(find.text('Cash Discount Options'), findsOneWidget);
  });
}
