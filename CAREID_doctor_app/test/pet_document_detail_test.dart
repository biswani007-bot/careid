import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/medical_records/pet_document_detail_screen.dart';

void main() {
  testWidgets('PetDocumentDetailScreen renders document metadata and extracted OCR info without raw JSON', (tester) async {
    final doc = <String, dynamic>{
      'id': '929608d7-e764-4e24-85dc-146061ec598d',
      'title': 'Summit Veterinary Hospital Record',
      'category': 'MEDICAL',
      'documentType': 'Clinical Consultation',
      'createdAt': '2026-12-13T18:26:47.400Z',
      'extractedData': {
        'schemaVersion': 'careid.ocr.v1',
        'documentType': 'Clinical Consultation',
        'documentDate': '2026-11-18',
        'attendingDoctor': 'Dr. Christopher Mercer, DVM',
        'facilityName': 'Summit Veterinary Hospital',
        'clinicalNotes': 'Annual wellness examination completed.',
        'vitals': {'heartRate': '88 bpm'},
        'medications': [
          {'name': 'Simparica Trio', 'frequency': 'monthly'},
        ],
      },
      'attachments': [
        {
          'id': 'att-1',
          'fileName': 'att-test.jpg',
          'originalName': 'summit_record.jpg',
          'mimeType': 'image/jpeg',
          'virusScanStatus': 'CLEAN',
        },
      ],
    };

    await tester.pumpWidget(
      MaterialApp(
        home: PetDocumentDetailScreen(
          petId: '04de6a65-63a3-4d52-b348-d23140db6ead',
          petName: 'Luna Vet E2E',
          document: doc,
          fetchBytes: (_, _) async => Uint8List(0),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Summit Veterinary Hospital Record'), findsOneWidget);
    expect(find.text('Luna Vet E2E'), findsOneWidget);
    expect(find.text('MEDICAL'), findsOneWidget);
    expect(find.text('Dr. Christopher Mercer, DVM'), findsOneWidget);
    expect(find.text('Annual wellness examination completed.'), findsOneWidget);
    expect(find.textContaining('Simparica Trio'), findsOneWidget);
    expect(find.textContaining('careid.ocr.v1'), findsNothing);
  });
}
