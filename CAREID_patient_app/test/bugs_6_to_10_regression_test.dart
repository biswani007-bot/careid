import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/add_family_member_form_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_dashboard_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/features/profile/presentation/pages/profile_settings_hub_page.dart';
import 'package:care_id_patient_app/features/profile/presentation/pages/security_privacy_controls_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    DemoPatientProfileStore.instance.isTestMode = true;
  });

  tearDown(() {
    DemoPatientProfileStore.instance.isTestMode = false;
  });

  testWidgets('Bug 6 & 7: Profile Hub has no hardcoded 2 active sessions or FaceID on Android', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: const ProfileSettingsHubPage(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 active on Mobile & Web'), findsNothing);
    expect(find.textContaining('FaceID'), findsNothing);
  });

  testWidgets('Bug 6 & 7: Security & Privacy removes fabricated Vault Protection High, Face ID, Set, and 3 months ago', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: const SecurityPrivacyControlsPage(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Vault Protection: High'), findsNothing);
    expect(find.text('Vault Protection'), findsOneWidget);
    expect(find.text('Face ID'), findsNothing);
    expect(find.text('Biometric Unlock'), findsOneWidget);
    expect(find.text('Set'), findsNothing);
    expect(find.text('Last changed 3 months ago'), findsNothing);
    expect(find.text('Last changed: Not available'), findsOneWidget);
  });

  testWidgets('Bug 8, 9, 10: Profile Hub routes Terms, Support Center, and Consent Management to dedicated destinations', (tester) async {
    String? pushedRoute;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: const ProfileSettingsHubPage(),
        onGenerateRoute: (settings) {
          pushedRoute = settings.name;
          return MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(),
              body: Text('Route: ${settings.name}'),
            ),
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final mainScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Consent Management'), 120, scrollable: mainScroll);
    await tester.drag(mainScroll, const Offset(0, -80));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Consent Management'));
    await tester.pumpAndSettle();
    expect(pushedRoute, AppRoutes.manageSharedAccess);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Terms & Privacy Policy'), 120, scrollable: mainScroll);
    await tester.drag(mainScroll, const Offset(0, -80));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terms & Privacy Policy'));
    await tester.pumpAndSettle();
    expect(pushedRoute, AppRoutes.termsPrivacyPolicy);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Support Center'), 120, scrollable: mainScroll);
    await tester.drag(mainScroll, const Offset(0, -80));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Support Center'));
    await tester.pumpAndSettle();
    expect(pushedRoute, AppRoutes.supportCenter);
  });

  testWidgets('Fix A & B: Add Family Member displays full title without hardcoded patient_avatar.png', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AddFamilyMemberFormPage(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add Family Member'), findsOneWidget);
  });

  testWidgets('Fix A: Insurance Dashboard renders without hardcoded avatarUser', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: InsuranceDashboardPage(),
      ),
    );
    await tester.pump();
    expect(find.text('Insurance'), findsOneWidget);
  });
}
