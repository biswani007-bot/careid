import 'package:care_id_patient_app/features/family/presentation/pages/add_family_member_review_page.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/family_dashboard_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Task 1 — FamilyDashboardPage hides Pending Consent Requests', () {
    for (final width in [360.0, 393.0, 412.0]) {
      testWidgets('hides Review Requests card cleanly at ${width}dp', (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(const MaterialApp(home: FamilyDashboardPage()));
        await tester.pump();

        expect(find.text('Pending Consent Requests'), findsNothing);
        expect(find.text('Review Requests'), findsNothing);
        expect(find.text('Action Required'), findsNothing);
        expect(find.text('Quick Management'), findsOneWidget);
      });
    }
  });

  group('Task 2 — AddFamilyMemberReviewPage removes Send Invitation', () {
    testWidgets('shows Add Family Member and hides Send Invitation', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: (_) => MaterialPageRoute(
            settings: const RouteSettings(
              arguments: {
                'fullName': 'Leo Tester',
                'relationship': 'Son',
                'phone': '+16505559999',
                'dob': '2018-05-12',
                'document': 'birth_cert.pdf',
              },
            ),
            builder: (_) => const AddFamilyMemberReviewPage(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Add Family Member'), findsWidgets);
      expect(find.text('Send Invitation'), findsNothing);
    });
  });
}
