import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/auth/doctor_registration_screen.dart';

void main() {
  testWidgets('DoctorRegistrationScreen renders all 4 dynamic dropdowns without overflow on 360dp Redmi 8A viewport', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: DoctorRegistrationScreen()),
    );
    await tester.pump();

    expect(find.text('Clinical Practice Type *'), findsOneWidget);
    expect(find.text('Primary Specialty *'), findsOneWidget);
    expect(find.text('Additional Specialty (Optional)'), findsOneWidget);
    expect(find.text('Primary Hospital *'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
