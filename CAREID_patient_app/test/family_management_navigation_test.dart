import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/widgets/care_id_bottom_nav_bar.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/add_family_member_form_page.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/family_member_list_page.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/shared_health_card_dependent_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/record_details_hub_page.dart';

void main() {
  group('Family Management Flow & Navigation Fix', () {
    testWidgets('1. RecordDetailsHubPage Family Management Continue opens FamilyMemberListPage with Records tab active', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: const RecordDetailsHubPage(),
          routes: {
            AppRoutes.familyMemberList: (_) => const FamilyMemberListPage(
                  testMembers: [
                    {
                      'id': 'fm-1',
                      'fullName': 'Maya Lin',
                      'relationship': 'Daughter',
                      'careIdNumber': 'CARE-FM-1001',
                      'status': 'ACTIVE',
                      'isDependent': true,
                    },
                  ],
                ),
          },
        ),
      );
      await tester.pump();

      final continueBtn = find.text('Continue').at(1);
      await tester.ensureVisible(continueBtn);
      await tester.tap(continueBtn);
      await tester.pumpAndSettle();

      expect(find.byType(FamilyMemberListPage), findsOneWidget);
      expect(find.text('Family Management'), findsOneWidget);
      expect(find.text('Total Family Members: 1'), findsOneWidget);
      expect(find.text('Maya Lin'), findsOneWidget);
      expect(find.text('CareID: CARE-FM-1001'), findsOneWidget);

      final nav = tester.widget<CareIDBottomNavBar>(
        find.descendant(
          of: find.byType(FamilyMemberListPage),
          matching: find.byType(CareIDBottomNavBar),
        ),
      );
      expect(nav.currentIndex, 1);
    });

    testWidgets('2 & 3. Accurate unique active count, excludes SELF/inactive/duplicates, and handles empty & error states', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FamilyMemberListPage(
            testMembers: [
              {
                'id': 'fm-1',
                'fullName': 'Maya Lin',
                'relationship': 'Daughter',
                'status': 'ACTIVE',
              },
              {
                'id': 'fm-1',
                'fullName': 'Maya Lin',
                'relationship': 'Daughter',
                'status': 'ACTIVE',
              },
              {
                'id': 'fm-self',
                'fullName': 'Primary Holder',
                'relationship': 'SELF',
                'isSelf': true,
                'status': 'ACTIVE',
              },
              {
                'id': 'fm-removed',
                'fullName': 'Removed Member',
                'relationship': 'Spouse',
                'status': 'REMOVED',
              },
              {
                'id': 'fm-2',
                'fullName': 'Arjun Lin',
                'relationship': 'Son',
                'status': 'ACTIVE',
              },
            ],
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Total Family Members: 2'), findsOneWidget);
      expect(find.text('Maya Lin'), findsOneWidget);
      expect(find.text('Arjun Lin'), findsOneWidget);
      expect(find.text('Primary Holder'), findsNothing);
      expect(find.text('Removed Member'), findsNothing);

      // Empty state
      await tester.pumpWidget(
        const MaterialApp(
          home: FamilyMemberListPage(key: ValueKey('empty'), testMembers: []),
        ),
      );
      await tester.pump();
      expect(find.text('Total Family Members: 0'), findsOneWidget);
      expect(find.text('No family members found'), findsOneWidget);

      // API error state: must NOT display fake 0 count
      await tester.pumpWidget(
        const MaterialApp(
          home: FamilyMemberListPage(key: ValueKey('error'), testLoadError: 'Network error'),
        ),
      );
      await tester.pump();
      expect(find.text('Total Family Members: 0'), findsNothing);
      expect(find.text('Network error'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('4. + Add Family Member opens existing registration flow with Records tab highlighted', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: const FamilyMemberListPage(testMembers: []),
          routes: {
            AppRoutes.addFamilyMemberForm: (_) => const AddFamilyMemberFormPage(),
          },
        ),
      );
      await tester.pump();

      final addBtn = find.byKey(const Key('add_family_member_button'));
      expect(addBtn, findsOneWidget);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(find.byType(AddFamilyMemberFormPage), findsOneWidget);
      final nav = tester.widget<CareIDBottomNavBar>(
        find.descendant(
          of: find.byType(AddFamilyMemberFormPage),
          matching: find.byType(CareIDBottomNavBar),
        ),
      );
      expect(nav.currentIndex, 1);
    });

    testWidgets('6, 7, 8, 9, 10. Selecting member opens correct profile, hides Dependent Profile Status card, keeps Records active, and back works', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: const FamilyMemberListPage(
            testMembers: [
              {
                'id': 'fm-42',
                'fullName': 'Elena Rostova',
                'relationship': 'Daughter',
                'careIdNumber': 'CARE-DEP-42',
                'status': 'ACTIVE',
                'isDependent': true,
              },
            ],
          ),
          routes: {
            AppRoutes.sharedHealthCardDependent: (_) =>
                const SharedHealthCardDependentPage(
                  familyMemberId: 'fm-42',
                  initialMember: {
                    'id': 'fm-42',
                    'familyMemberId': 'fm-42',
                    'fullName': 'Elena Rostova',
                    'relationship': 'Daughter',
                    'status': 'ACTIVE',
                    'verificationStatus': 'UNVERIFIED',
                    'originTabIndex': 1,
                  },
                ),
          },
        ),
      );
      await tester.pump();

      final viewDetails = find.text('View Details');
      await tester.ensureVisible(viewDetails);
      await tester.tap(viewDetails);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(SharedHealthCardDependentPage), findsOneWidget);
      expect(find.text('Elena Rostova'), findsWidgets);
      expect(find.text('Dependent Profile Status'), findsNothing);

      final nav = tester.widget<CareIDBottomNavBar>(
        find.descendant(
          of: find.byType(SharedHealthCardDependentPage),
          matching: find.byType(CareIDBottomNavBar),
        ),
      );
      expect(nav.currentIndex, 1);

      // Back navigation returns to FamilyMemberListPage
      await tester.tap(
        find.descendant(
          of: find.byType(SharedHealthCardDependentPage),
          matching: find.byIcon(Icons.arrow_back_ios_new),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FamilyMemberListPage), findsOneWidget);
    });

    for (final width in [360.0, 393.0, 412.0]) {
      testWidgets('Responsive check at ${width}dp has no overflow', (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(
            home: FamilyMemberListPage(
              testMembers: [
                {
                  'id': 'fm-1',
                  'fullName': 'Maya Alexandra Lin',
                  'relationship': 'Daughter',
                  'careIdNumber': 'CARE-FM-1001',
                  'status': 'ACTIVE',
                },
              ],
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text('Total Family Members: 1'), findsOneWidget);
        expect(find.byKey(const Key('add_family_member_button')), findsOneWidget);
      });
    }
  });
}
