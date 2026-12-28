import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/auth/doctor_registration_screen.dart';

void main() {
  testWidgets('DoctorRegistrationScreen displays all three verification documents as Optional with 10MB limit',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: DoctorRegistrationScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('5. Verification Documents (Optional)'), findsOneWidget);
    expect(find.textContaining('Medical License (Optional'), findsOneWidget);
    expect(find.textContaining('Government ID (Optional'), findsOneWidget);
    expect(find.textContaining('Affiliation Letter (Optional'), findsOneWidget);
    expect(find.textContaining('max 10MB'), findsNWidgets(3));
    expect(find.textContaining('max 5MB'), findsNothing);
    expect(find.text('Submit Registration'), findsOneWidget);
  });
}
