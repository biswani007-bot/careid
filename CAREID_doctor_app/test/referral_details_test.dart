import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/referrals/referral_details_screen.dart';

void main() {
  const testPatient = Patient(
    id: 'pat-test-1',
    name: 'Eleanor Thompson',
    careId: 'HV-8829-4410-X',
    age: 54,
    gender: 'Female',
    bloodGroup: 'O+',
  );

  final testReferral = ReferralItem(
    id: 'ref-test-1',
    patient: testPatient,
    targetDoctor: 'Dr. Marcus Vance',
    specialty: 'Cardiology',
    reason: 'Abnormal ECG and exertional chest discomfort',
    clinicalNotes: 'Patient reports exertional chest discomfort.',
    urgency: 'Urgent',
    date: 'Oct 14, 2026',
    status: 'Accepted',
  );

  group('ReferralDetailsScreen Widget Tests', () {
    testWidgets('shows loading state then error state when API is unavailable', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          routes: {
            AppRoutes.patientProfile: (context) =>
                const Scaffold(body: Text('Patient Profile Screen')),
            AppRoutes.doctorProfile: (context) =>
                const Scaffold(body: Text('Doctor Profile Screen')),
            AppRoutes.dashboard: (context) =>
                const Scaffold(body: Text('Dashboard Screen')),
          },
          home: ReferralDetailsScreen(referralArg: testReferral),
        ),
      );

      // Initial pump shows header and loading indicator while fetching enriched referral
      await tester.pump();
      expect(find.text('Referral Details'), findsOneWidget);
      expect(find.byKey(const Key('referral_details_back_button')), findsOneWidget);

      // After network request settles (HTTP 400 in test binding), error state is shown
      await tester.pumpAndSettle();
      expect(find.textContaining('Failed to load referral'), findsOneWidget);
    });

    testWidgets('back button pops screen', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => ReferralDetailsScreen(referralArg: testReferral),
                    ),
                  );
                },
                child: const Text('Open Referral'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Referral'));
      await tester.pumpAndSettle();
      expect(find.text('Referral Details'), findsOneWidget);

      await tester.tap(find.byKey(const Key('referral_details_back_button')));
      await tester.pumpAndSettle();
      expect(find.text('Open Referral'), findsOneWidget);
    });
  });
}
