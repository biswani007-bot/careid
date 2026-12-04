import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/prescriptions/prescription_history_screen.dart';

void main() {
  testWidgets('PrescriptionHistoryScreen never renders hardcoded Figma mock prescriptions when empty', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PrescriptionHistoryScreen(customRecords: []),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No prescriptions found.'), findsOneWidget);
    expect(find.textContaining('Lisinopril 10mg'), findsNothing);
    expect(find.textContaining('Sep 12, 2023'), findsNothing);
    expect(find.textContaining('Jul 05, 2023'), findsNothing);
    expect(find.textContaining('Dr. Mark Owen'), findsNothing);
  });

  testWidgets('PrescriptionHistoryScreen renders real persisted prescription records', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PrescriptionHistoryScreen(
          customRecords: [
            PrescriptionHistoryModel(
              id: '298a742c-7142-47c6-8e8c-8d86f6f3bf56',
              medicationName: 'test 20ml',
              date: '2026-12-01',
              status: 'Active',
              sig: 'Once daily • 30 days',
              prescriber: 'Dr. doctor test',
              hasRepeat: true,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('test 20ml'), findsOneWidget);
    expect(find.textContaining('Once daily'), findsOneWidget);
    expect(find.textContaining('Dr. doctor test'), findsOneWidget);
    expect(find.textContaining('Lisinopril 10mg'), findsNothing);
  });
}
