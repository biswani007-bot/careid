import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/auth/doctor_registration_screen.dart';

void main() {
  for (final scale in [1.0, 1.2, 1.5]) {
    testWidgets(
      'DoctorRegistrationScreen has no Send OTP, has country picker, and 0 overflow at ${scale}x',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(360, 640),
                textScaler: TextScaler.linear(scale),
              ),
              child: const DoctorRegistrationScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Send OTP'), findsNothing);
        expect(find.byKey(const Key('country_code_selector')), findsOneWidget);
        expect(find.text('IN +91'), findsOneWidget);

        await tester.tap(find.byKey(const Key('country_code_selector')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('country_search_field')), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('country_search_field')),
          'United Kingdom',
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('United Kingdom').last);
        await tester.tap(find.text('United Kingdom').last, warnIfMissed: false);
        await tester.pumpAndSettle();

        expect(find.text('GB +44'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
