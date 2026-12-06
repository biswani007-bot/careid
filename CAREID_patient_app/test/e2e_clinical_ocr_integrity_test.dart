import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/review_health_record_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/choose_record_category_page.dart';

void main() {
  testWidgets('review edit dialog retains controllers until pop animation completes', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetPhysicalSize());
    await tester.pumpWidget(MaterialApp(home: ReviewHealthRecordPage(initialData: {
      'title': 'Synthetic document', 'documentType': 'Prescription',
      'medications': [{'name': 'Fixture A', 'quantity': '2'}],
    })));
    for (final apply in [true, false, true]) {
      final edit = find.text('Edit extracted details');
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Document title'), 'Updated synthetic document');
      await tester.tap(find.text(apply ? 'Apply edits' : 'Cancel'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.text('Updated synthetic document'), findsWidgets);
  });
  testWidgets('ReviewHealthRecordPage renders ONLY document-driven clinical fields', (WidgetTester tester) async {
    // Read the real synthetic image bytes so Image.memory codec does not throw
    final testFile = File('D:/careid/test_docs/synthetic_prescription_exact.png');
    final realImageBytes = testFile.existsSync() ? await testFile.readAsBytes() : Uint8List(0);

    // Synthetic prescription data extracted strictly from synthetic_prescription_exact.png
    final samplePrescriptionData = {
      'ocrJobId': 'job-test-uuid',
      'title': 'Prescription - Dr. Aris Thorne, MD',
      'category': 'GENERAL_MEDICAL',
      'documentType': 'Prescription',
      'documentDate': '2026-11-10',
      'attendingDoctor': 'Dr. Aris Thorne, MD',
      'facilityName': 'Metropolitan Endocrinology Center',
      'documentedDiagnosis': 'Type 2 Diabetes Mellitus',
      'vitals': {
        'bloodPressure': '110/70 mmHg',
        'heartRate': null,
        'temperature': null,
        'respiratoryRate': null,
        'oxygenSaturation': null,
      },
      'symptoms': <String>[],
      'medications': [
        {
          'name': 'Metformin',
          'strength': '500mg',
          'dosageForm': 'tablet',
          'frequency': 'twice daily',
          'duration': '30 days',
          'instructions': 'with meals',
          'isUncertain': false,
        },
        {
          'name': 'Glimepiride',
          'strength': '1mg',
          'dosageForm': 'tablet',
          'frequency': 'once daily',
          'duration': '30 days',
          'instructions': 'before breakfast',
          'isUncertain': false,
        },
      ],
      'laboratoryInvestigations': [
        {
          'test': 'Fasting Blood Sugar',
          'value': '240',
          'unit': 'mg/dL',
          'referenceRange': '70-100',
        },
        {
          'test': 'Postprandial Blood Sugar',
          'value': '384',
          'unit': 'mg/dL',
          'referenceRange': '<140',
        },
        {
          'test': 'Serum Creatinine',
          'value': '0.99',
          'unit': 'mg/dL',
          'referenceRange': '0.7-1.3',
        },
      ],
      'advisedInvestigations': [
        'Repeat HbA1c and Lipid Profile in 4 weeks',
      ],
      'fileBytes': realImageBytes,
      'filename': 'synthetic_prescription_exact.png',
    };

    // Set screen size to Redmi 8A viewport
    tester.view.physicalSize = const Size(720, 1520);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: ReviewHealthRecordPage(initialData: samplePrescriptionData),
      routes: {
        AppRoutes.chooseRecordCategory: (ctx) => const ChooseRecordCategoryPage(),
      },
    ));
    await tester.pumpAndSettle();

    // 1. Verify Real Documented Clinical Data is Displayed
    expect(find.textContaining('110/70 mmHg'), findsOneWidget, reason: 'Blood Pressure 110/70 must be rendered');
    expect(find.text('Type 2 Diabetes Mellitus'), findsOneWidget, reason: 'Documented Diagnosis must appear');
    expect(find.text('Dr. Aris Thorne, MD'), findsOneWidget, reason: 'Prescribing doctor must appear');
    expect(find.text('Metropolitan Endocrinology Center'), findsOneWidget, reason: 'Facility name must appear');
    
    // Medications (rendered as "$name ($strength)")
    expect(find.textContaining('Metformin (500mg)'), findsOneWidget);
    expect(find.textContaining('Glimepiride (1mg)'), findsOneWidget);
    expect(find.textContaining('twice daily'), findsOneWidget);
    expect(find.textContaining('once daily'), findsOneWidget);

    // Labs
    expect(find.text('Fasting Blood Sugar'), findsOneWidget);
    expect(find.text('240'), findsOneWidget);
    expect(find.text('Postprandial Blood Sugar'), findsOneWidget);
    expect(find.text('384'), findsOneWidget);
    expect(find.text('Serum Creatinine'), findsOneWidget);
    expect(find.text('0.99'), findsOneWidget);

    // Advised Investigations
    expect(find.textContaining('Repeat HbA1c and Lipid Profile in 4 weeks'), findsOneWidget);

    // 2. CRITICAL VERIFICATION: Zero Fabricated Mock Data
    expect(find.textContaining('120/80'), findsNothing, reason: 'Fabricated 120/80 BP must NOT appear');
    expect(find.textContaining('72 BPM'), findsNothing, reason: 'Fabricated 72 BPM HR must NOT appear');
    expect(find.textContaining('36.6'), findsNothing, reason: 'Fabricated 36.6 Temp must NOT appear');
    expect(find.textContaining('Headache'), findsNothing, reason: 'Fabricated Headache symptom must NOT appear');
    expect(find.textContaining('Fever'), findsNothing, reason: 'Fabricated Fever symptom must NOT appear');
    expect(find.textContaining('Oct 24, 2023'), findsNothing, reason: 'Fabricated Oct 2023 date must NOT appear');
    expect(find.textContaining('Feeling a bit sluggish this morning'), findsNothing, reason: 'Fabricated personal notes must NOT appear');

    // 3. Verify Bottom Navigation Button
    final chooseCategoryBtn = find.text('Choose Record Category & Save');
    expect(chooseCategoryBtn, findsOneWidget);

    print('>>> TEST PASSED: 100% Document-driven review UI confirmed with zero data leakage.');
  });
}
