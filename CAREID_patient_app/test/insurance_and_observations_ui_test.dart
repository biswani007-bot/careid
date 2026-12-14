import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/insurance/domain/models/insurance_models.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/insurance_card_details_page.dart';
import 'package:care_id_patient_app/features/records/presentation/widgets/structured_clinical_notes_view.dart';

void main() {
  testWidgets('InsuranceCardDetailsPage hides Insurance Verification: Pending and replaces Digital QR with Remove Insurance Record', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const policy = InsurancePolicy(
      id: 'pol-1',
      providerName: 'Metro Health Insurance',
      memberName: 'Test Patient',
      policyNumber: 'POL-123456',
      status: 'ACTIVE',
      verificationStatus: 'PENDING',
      ocrStatus: 'APPROVED',
      ocrReviewStatus: 'APPROVED',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: InsuranceCardDetailsPage(policyOverride: policy),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('Insurance Verification'), findsNothing);
    expect(find.text('Policy Status: ACTIVE'), findsOneWidget);
    expect(find.text('Document OCR: Approved'), findsOneWidget);
    expect(find.text('Digital QR'), findsNothing);
    expect(find.text('Remove Insurance Record'), findsOneWidget);

    // Tap Remove Insurance Record and verify confirmation dialog + cancel without deleting
    await tester.ensureVisible(find.text('Remove Insurance Record'));
    await tester.tap(find.text('Remove Insurance Record'));
    await tester.pumpAndSettle();

    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Metro Health Insurance'), findsWidgets);
  });

  testWidgets('StructuredClinicalNotesView formats Extracted Fields prescription text without raw JSON or technical keys', (tester) async {
    const rawExtracted = '''
Extracted Fields:
medication_1: {"name": "Amoxicillin", "strength": "500 mg", "dosage": "1 capsule", "frequency": "TID", "duration": "7 days", "instructions": "Take after meals"}
medicationsCount: 1
documentType: Prescription
providerOrFacility: METRO HEALTH MEDICAL CLINIC
prescribingDoctor: Dr. Meera Rao, MD
documentDate: 2026-12-08
''';

    expect(StructuredClinicalNotesView.isOcrDerivedContent(rawExtracted), isTrue);
    expect(StructuredClinicalNotesView.isOcrDerivedContent('Mild tenderness on palpation.'), isFalse);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StructuredClinicalNotesView(rawText: rawExtracted),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Document Summary'), findsOneWidget);
    expect(find.text('Medication Details'), findsOneWidget);
    expect(find.text('Amoxicillin (500 mg)'), findsOneWidget);
    expect(find.textContaining('Take after meals'), findsOneWidget);
    expect(find.text('METRO HEALTH MEDICAL CLINIC'), findsOneWidget);

    expect(find.textContaining('Extracted Fields:'), findsNothing);
    expect(find.textContaining('medicationsCount'), findsNothing);
    expect(find.textContaining('medication_1'), findsNothing);
    expect(find.textContaining('{'), findsNothing);
  });

  testWidgets('StructuredClinicalNotesView handles malformed JSON safely without crashing', (tester) async {
    const malformed = '{"schemaVersion":"careid.ocr.v1","title":"Broken';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StructuredClinicalNotesView(rawText: malformed),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('{'), findsNothing);
    expect(find.textContaining('schemaVersion'), findsNothing);
    expect(find.textContaining('original attached document'), findsOneWidget);
  });
}
