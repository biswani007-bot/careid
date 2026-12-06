import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/prescriptions/prescription_preview_screen.dart';

void main() {
  testWidgets('PrescriptionPreviewScreen renders real prescription data without hardcoded John Doe/Sarah Jenkins', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PrescriptionPreviewScreen(
          prescriptionData: {
            'id': '298a742c-7142-47c6-8e8c-8d86f6f3bf56',
            'patientProfileId': 'fe398232-7c19-49af-adc0-ec26d71d8aec',
            'patientName': 'biswaswagat',
            'patientAgeSex': '25 yrs / Male',
            'title': 'Prescription for test',
            'facilityName': 'CareID Health Center',
            'prescribedBy': 'Dr. doctor test',
            'providerName': 'Oncology',
            'reportDate': '2026-12-01T17:48:10.192Z',
            'status': 'UPLOADED',
            'medications': [
              {
                'name': 'test',
                'dosage': '20ml',
                'frequency': 'Once daily',
                'duration': '30 days',
              },
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('biswaswagat'), findsOneWidget);
    expect(find.text('Dr. doctor test'), findsOneWidget);
    expect(find.text('CareID Health Center'), findsOneWidget);
    expect(find.text('1. test 20ml'), findsOneWidget);
    expect(find.textContaining('Once daily'), findsOneWidget);
    expect(find.text('Share PDF'), findsOneWidget);
    expect(find.text('Print'), findsOneWidget);
    expect(find.text('Send to Patient'), findsOneWidget);
    expect(find.text('Save to Records'), findsOneWidget);
    expect(find.text('Unverified Record'), findsOneWidget);
    expect(find.text('Finalize & Sign'), findsNothing);

    expect(find.textContaining('John Doe'), findsNothing);
    expect(find.textContaining('Sarah Jenkins'), findsNothing);
    expect(find.textContaining('Metro General'), findsNothing);
    expect(find.textContaining('Lisinopril'), findsNothing);
    expect(find.textContaining('Metformin'), findsNothing);
    expect(find.textContaining('S. Jenkins'), findsNothing);
  });

  testWidgets('PrescriptionPreviewScreen shows error and Retry when no prescription ID is provided', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PrescriptionPreviewScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unable to load prescription'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.textContaining('John Doe'), findsNothing);
  });

  testWidgets('PrescriptionPreviewScreen renders DRAFT as Draft — Unissued without Finalize & Sign', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PrescriptionPreviewScreen(
          prescriptionData: {
            'id': '61028dcd-733d-4a03-9823-e1905cadb7a7',
            'patientProfileId': 'aa2ede22-e198-4283-aa73-dbdfc3e01429',
            'patientName': 'PhaseThreeA Synthetic',
            'title': 'Rx: Draft Test',
            'status': 'DRAFT',
            'isVerified': false,
            'medications': [
              {
                'name': 'Cetirizine',
                'dosage': '10mg',
                'frequency': 'Once daily',
                'duration': '5 days',
              },
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Draft — Unissued'), findsOneWidget);
    expect(find.text('Finalize & Sign'), findsNothing);
  });
}
