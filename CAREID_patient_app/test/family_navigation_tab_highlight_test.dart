import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/widgets/care_id_bottom_nav_bar.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/add_family_member_access_page.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/add_family_member_form_page.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/add_family_member_review_page.dart';

void main() {
  testWidgets('AddFamilyMemberFormPage preserves Home tab (index 0) when opened from Home at 360/393/412dp', (tester) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    for (final width in const [360.0, 393.0, 412.0]) {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: (settings) => MaterialPageRoute(
            settings: const RouteSettings(arguments: {'originTabIndex': 0}),
            builder: (_) => const AddFamilyMemberFormPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final nav = tester.widget<CareIDBottomNavBar>(find.byType(CareIDBottomNavBar));
      expect(nav.currentIndex, 0);
      expect(tester.takeException(), isNull);
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('AddFamilyMemberFormPage defaults to Doctor tab (index 2) when opened from Family Management', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AddFamilyMemberFormPage()));
    await tester.pumpAndSettle();

    final nav = tester.widget<CareIDBottomNavBar>(find.byType(CareIDBottomNavBar));
    expect(nav.currentIndex, 2);
  });

  testWidgets('AddFamilyMemberAccessPage and ReviewPage preserve originTabIndex 0', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (settings) => MaterialPageRoute(
          settings: const RouteSettings(arguments: <String, dynamic>{'name': 'Leo Alpha', 'originTabIndex': 0}),
          builder: (_) => const AddFamilyMemberAccessPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<CareIDBottomNavBar>(find.byType(CareIDBottomNavBar)).currentIndex, 0);

    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (settings) => MaterialPageRoute(
          settings: const RouteSettings(arguments: <String, dynamic>{'name': 'Leo Alpha', 'originTabIndex': 0}),
          builder: (_) => const AddFamilyMemberReviewPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<CareIDBottomNavBar>(find.byType(CareIDBottomNavBar)).currentIndex, 0);
  });
}
