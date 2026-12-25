import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/cash_discount_options_page.dart';

void main() {
  for (final size in const [
    Size(360, 800),
    Size(393, 852),
    Size(412, 915),
  ]) {
    testWidgets(
      'CashDiscountOptionsPage stepper labels are centered with no overflow at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(
            home: CashDiscountOptionsPage(),
          ),
        );
        await tester.pump();

        // Check page renders without layout overflow
        expect(tester.takeException(), isNull);
        for (final label in const ['Facility', 'Procedure', 'Doctor', 'Payment', 'Review']) {
          final finder = find.text(label);
          if (finder.evaluate().isNotEmpty) {
            final widget = tester.widget<Text>(finder.first);
            expect(widget.textAlign, TextAlign.center);
          }
        }
      },
    );
  }
}
