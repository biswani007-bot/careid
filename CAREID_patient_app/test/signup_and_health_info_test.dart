import 'package:care_id_patient_app/features/auth/presentation/pages/create_account_page.dart';
import 'package:care_id_patient_app/features/onboarding/presentation/pages/health_info_page.dart';
import 'package:care_id_patient_app/features/onboarding/presentation/pages/privacy_consents_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/features/profile/presentation/pages/medical_information_summary_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('CreateAccountPage displays DOB, Gender, and Address fields without overflow', (tester) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: CreateAccountPage()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('signup_profile_photo_selector')), findsOneWidget);
    expect(find.text('Add Profile Photo'), findsOneWidget);
    expect(find.text('Optional'), findsOneWidget);
    expect(find.byKey(const Key('signup_dob_field')), findsOneWidget);
    expect(find.byKey(const Key('signup_gender_field')), findsOneWidget);
    expect(find.byKey(const Key('signup_address_line1')), findsOneWidget);
    expect(find.byKey(const Key('signup_city')), findsOneWidget);
    expect(find.byKey(const Key('signup_state')), findsOneWidget);
    expect(find.byKey(const Key('signup_postal_code')), findsOneWidget);
    expect(find.byKey(const Key('signup_country')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('HealthInfoPage has no hardcoded fake clinical data and uses CareID wording', (tester) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: HealthInfoPage()));
    await tester.pumpAndSettle();

    expect(find.textContaining('Penicillin (Mild rash)'), findsNothing);
    expect(find.textContaining('Atorvastatin 20mg'), findsNothing);
    expect(find.textContaining('Metformin 500mg'), findsNothing);
    expect(find.textContaining('Appendectomy (2018)'), findsNothing);
    expect(find.textContaining('Health Vault'), findsNothing);
    expect(find.textContaining('Care ID Vault'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('HealthInfoPage defaults and clinical dialogs work cleanly', (tester) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: HealthInfoPage()));
    await tester.pumpAndSettle();

    expect(find.text('None of these'), findsOneWidget);
    expect(find.text('No known allergies'), findsOneWidget);
    expect(find.text('Add Medication'), findsOneWidget);
    expect(find.text('Add Procedure'), findsOneWidget);

    await tester.ensureVisible(find.text('Add Procedure'));
    await tester.tap(find.text('Add Procedure'));
    await tester.pumpAndSettle();
    expect(find.text('Procedure Name *'), findsOneWidget);
    expect(find.text('Year * (e.g. 2021)'), findsOneWidget);
    expect(find.text('Month'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('PrivacyConsentsPage requires explicit ToS and Privacy acceptance', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    DemoPatientProfileStore.instance.isTestMode = true;

    await tester.pumpWidget(const MaterialApp(home: PrivacyConsentsPage()));
    await tester.pumpAndSettle();

    expect(find.text('Accept & Continue'), findsOneWidget);
    await tester.ensureVisible(find.text('Accept & Continue'));
    await tester.tap(find.text('Accept & Continue'));
    await tester.pumpAndSettle();

    expect(
      find.text('Please accept the Terms of Service and Privacy Policy to continue.'),
      findsOneWidget,
    );
    DemoPatientProfileStore.instance.isTestMode = false;
    expect(tester.takeException(), isNull);
  });

  testWidgets('MedicalInformationSummaryPage renders clinical history sections', (tester) async {
    tester.view.physicalSize = const Size(600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    DemoPatientProfileStore.instance.isTestMode = true;

    await tester.pumpWidget(const MaterialApp(home: MedicalInformationSummaryPage()));
    await tester.pumpAndSettle();

    expect(find.text('CURRENT MEDICATIONS'), findsOneWidget);
    expect(find.text('SURGICAL HISTORY'), findsOneWidget);
    expect(find.text('FAMILY HEALTH HISTORY'), findsOneWidget);
    DemoPatientProfileStore.instance.isTestMode = false;
    expect(tester.takeException(), isNull);
  });
}
