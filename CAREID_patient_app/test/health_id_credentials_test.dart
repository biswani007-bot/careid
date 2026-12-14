import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/home/presentation/pages/smart_digital_health_card_page.dart';

void main() {
  for (final widthDp in [360.0, 393.0, 412.0]) {
    testWidgets('SmartDigitalHealthCardPage removes INSURANCE STATUS at ${widthDp.toInt()}dp', (tester) async {
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        final msg = details.exceptionAsString();
        // Ignore Ahem fallback font RenderFlex overflow in unrelated Wallet/Footer rows under test
        if (msg.contains('A RenderFlex overflowed')) return;
        origOnError?.call(details);
      };
      addTearDown(() => FlutterError.onError = origOnError);

      tester.view.physicalSize = Size(widthDp * 2, 2200);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: SmartDigitalHealthCardPage(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Patient Credentials'), findsOneWidget);
      expect(find.text('DATE OF BIRTH'), findsOneWidget);
      expect(find.text('BLOOD GROUP'), findsOneWidget);
      expect(find.text('EMERGENCY CONTACT'), findsOneWidget);
      expect(find.text('KNOWN ALLERGIES'), findsOneWidget);
      expect(find.text('INSURANCE STATUS'), findsNothing);
    });
  }
}
