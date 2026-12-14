import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/patients/patient_profile_screen.dart';

void main() {
  for (final widthDp in [360.0, 393.0, 412.0]) {
    testWidgets('PatientProfileScreen equal-width 4 tabs fit cleanly at ${widthDp.toInt()}dp', (tester) async {
      tester.view.physicalSize = Size(widthDp * 2, 1800);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final patient = Patient(
        id: 'pat-1',
        name: 'Test Patient',
        age: 34,
        gender: 'Female',
        bloodGroup: 'O_POSITIVE',
        careId: 'CID-1001',
        queueStatus: 'waiting',
        scheduledTime: '10:00 AM',
        primaryComplaint: 'Routine Checkup',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: PatientProfileScreen(patientArg: patient),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Overview'), findsOneWidget);
      expect(find.text('Records'), findsOneWidget);
      expect(find.text('Consultation'), findsOneWidget);
      expect(find.text('Insurance'), findsWidgets);
      expect(find.text('Labs'), findsNothing);
      expect(find.text('Prescriptions'), findsNothing);
      expect(find.text('Timeline'), findsNothing);

      // Verify all four tabs are visible within the viewport width without clipping
      for (final label in ['Overview', 'Records', 'Consultation', 'Insurance']) {
        final rect = tester.getRect(find.text(label).first);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(widthDp));
      }

      // Tap Consultation tab and confirm existing prescription content renders
      await tester.tap(find.text('Consultation'));
      await tester.pump();
      expect(find.textContaining('prescriptions'), findsWidgets);

      // Switch to Records and Insurance tabs cleanly without hit-test miss
      await tester.tap(find.text('Records'));
      await tester.pump();
      await tester.tap(find.text('Insurance').first);
      await tester.pump();
    });
  }
}
