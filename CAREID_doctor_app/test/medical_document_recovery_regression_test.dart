import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/medical_records/medical_record_details_screen.dart';
import 'package:careid_doctor/features/medical_records/medical_document_viewer_screen.dart';

void main() {
  testWidgets('MedicalRecordDetailsScreen shows real attachment metadata and no fake chart or MockData fallback', (tester) async {
    const record = MedicalRecordItem(
      id: '7726bd1a-aced-4d71-96f9-62d76a6042cc',
      patientId: 'fe398232-7c19-49af-adc0-ec26d71d8aec',
      patientName: 'biswaswagat',
      title: 'LAB_REPORT Report',
      category: 'LAB_REPORT',
      date: '2026-12-01',
      doctor: 'Attending Clinician',
      facility: 'Medical Center',
      summary: 'Extracted via CareID Gemini AI OCR',
      hasDocument: true,
      documentUrl: 'http://127.0.0.1:3001/api/v1/attachments/file/test.jpg',
      mimeType: 'image/jpeg',
      originalFileName: 'lab_scan.jpg',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: MedicalRecordDetailsScreen(recordArg: record),
      ),
    );
    await tester.pump();

    expect(find.text('LAB_REPORT Report'), findsWidgets);
    expect(find.textContaining('lab_scan.jpg'), findsOneWidget);
    expect(find.textContaining('image/jpeg'), findsOneWidget);
    expect(find.text('Open Full Document'), findsOneWidget);
  });

  testWidgets('MedicalRecordDetailsScreen with no record does not fall back to MockData', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MedicalRecordDetailsScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('Record not found or no record ID provided.'), findsOneWidget);
  });

  testWidgets('MedicalDocumentViewerScreen displays real patient name and never Doe, John', (tester) async {
    const record = MedicalRecordItem(
      id: '7726bd1a-aced-4d71-96f9-62d76a6042cc',
      patientId: 'fe398232-7c19-49af-adc0-ec26d71d8aec',
      patientName: 'biswaswagat',
      title: 'LAB_REPORT Report',
      category: 'LAB_REPORT',
      date: '2026-12-01',
      doctor: 'Attending Clinician',
      facility: 'Medical Center',
      summary: 'Extracted via CareID Gemini AI OCR',
      hasDocument: true,
      documentUrl: 'http://127.0.0.1:3001/api/v1/attachments/file/test.jpg',
      mimeType: 'image/jpeg',
      originalFileName: 'lab_scan.jpg',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: MedicalDocumentViewerScreen(recordArg: record),
      ),
    );
    await tester.pump();

    expect(find.textContaining('Patient: biswaswagat'), findsOneWidget);
    expect(find.textContaining('Doe, John'), findsNothing);
    expect(find.textContaining('Added Today'), findsNothing);
  });

  testWidgets('MedicalDocumentViewerScreen with no record does not fall back to MockData', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MedicalDocumentViewerScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('Original document unavailable: no record provided.'), findsOneWidget);
    expect(find.textContaining('Doe, John'), findsNothing);
  });
}
