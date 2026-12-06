import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/referrals/create_referral_screen.dart';

void main() {
  const testPatient = Patient(
    id: 'pat-test-1',
    name: 'Eleanor Thompson',
    careId: 'HV-8829-4410-X',
    age: 54,
    gender: 'Female',
    bloodGroup: 'O+',
  );

  testWidgets('CreateReferralScreen renders core sections with patientArg',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: CreateReferralScreen(patientArg: testPatient),
      ),
    );
    await tester.pumpAndSettle();

    // 1. TopAppBar
    expect(find.text('Create Referral'), findsOneWidget);
    expect(find.byKey(const Key('create_referral_back_button')), findsOneWidget);
    expect(find.byType(Image), findsWidgets);

    // 2. Patient Summary Card
    expect(find.text('ET'), findsOneWidget);
    expect(find.text('Eleanor Thompson'), findsOneWidget);
    expect(find.text('HV-8829-4410-X'), findsOneWidget);
    expect(find.text('Active Patient'), findsOneWidget);

    // 3. Section - Doctor Selection / "Refer To"
    expect(find.text('Refer To'), findsOneWidget);
    expect(find.byKey(const Key('create_referral_search_doctor_input')), findsOneWidget);
    expect(find.byKey(const Key('create_referral_select_default_doctor_button')), findsOneWidget);

    // 4. Section - Referral Details
    expect(find.text('Referral Details'), findsOneWidget);
    expect(find.text('Reason for Referral'), findsOneWidget);
    expect(find.byKey(const Key('create_referral_reason_input')), findsOneWidget);
    expect(find.text('Clinical Summary'), findsOneWidget);
    expect(find.byKey(const Key('create_referral_clinical_summary_input')), findsOneWidget);

    // 5. Section - Urgency Toggles
    expect(find.text('Urgency'), findsOneWidget);
    expect(find.byKey(const Key('urgency_chip_routine')), findsOneWidget);
    expect(find.byKey(const Key('urgency_chip_urgent')), findsOneWidget);

    // 6. Section - Attachments
    await tester.ensureVisible(find.text('Attachments'));
    expect(find.text('Attachments'), findsOneWidget);
    expect(find.byKey(const Key('create_referral_add_file_button')), findsOneWidget);

    // 7. Action Buttons
    await tester.ensureVisible(find.byKey(const Key('create_referral_submit_button')));
    expect(find.text('Send Referral'), findsOneWidget);
    expect(find.byKey(const Key('create_referral_share_outside_button')), findsOneWidget);
    expect(find.text('Share Outside CareID'), findsOneWidget);

    // 8. Bottom Navigation Shell
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Patients'), findsOneWidget);
    expect(find.text('Schedule'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
  });

  testWidgets('Interactive behaviors: urgency toggle, doctor selection, and validation',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        routes: {
          AppRoutes.referralSuccess: (ctx) => const Scaffold(body: Text('Referral Success Screen')),
        },
        home: const CreateReferralScreen(patientArg: testPatient),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Submit without selecting a doctor shows validation SnackBar
    await tester.ensureVisible(find.byKey(const Key('create_referral_submit_button')));
    await tester.tap(find.byKey(const Key('create_referral_submit_button')));
    await tester.pump();
    expect(find.text('Please select a specialist before sending the referral.'), findsOneWidget);

    ScaffoldMessenger.of(tester.element(find.byType(CreateReferralScreen))).clearSnackBars();
    await tester.pumpAndSettle();

    // 2. Select default specialist
    await tester.ensureVisible(find.byKey(const Key('create_referral_select_default_doctor_button')));
    await tester.tap(find.byKey(const Key('create_referral_select_default_doctor_button')));
    await tester.pumpAndSettle();
    expect(find.text('Dr. Sarah Jenkins, MD'), findsOneWidget);
    expect(find.byKey(const Key('create_referral_remove_doctor_button')), findsOneWidget);

    // 3. Toggle Urgency to "Urgent"
    await tester.ensureVisible(find.byKey(const Key('urgency_chip_urgent')));
    await tester.tap(find.byKey(const Key('urgency_chip_urgent')));
    await tester.pumpAndSettle();

    // 4. Tap Add File when no patient documents exist
    await tester.ensureVisible(find.byKey(const Key('create_referral_add_file_button')));
    await tester.tap(find.byKey(const Key('create_referral_add_file_button')));
    await tester.pump();
    expect(find.text('No patient clinical documents found to attach.'), findsOneWidget);
  });
}
