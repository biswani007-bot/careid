import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/pet/presentation/pages/pet_document_detail_page.dart';

void main() {
  testWidgets('PetDocumentDetailPage renders document metadata and extracted OCR info without raw JSON', (tester) async {
    final ocrJson = jsonEncode({
      'schemaVersion': 'careid.ocr.v1',
      'documentType': 'Clinical Consultation',
      'documentDate': '2026-11-18',
      'attendingDoctor': 'Dr. Christopher Mercer, DVM',
      'facilityName': 'Summit Veterinary Hospital',
      'clinicalNotes': 'Annual wellness examination completed.',
      'vitals': {'heartRate': '88 bpm'},
      'recommendations': ['Continue monthly preventative'],
    });

    final doc = <String, dynamic>{
      'id': 'doc-1',
      'title': 'Summit Veterinary Hospital Record',
      'category': 'MEDICAL',
      'clinicalNotes': ocrJson,
      'createdAt': '2026-12-13T18:26:47.400Z',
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
        home: PetDocumentDetailPage(
          petName: 'Luna Vet E2E',
          document: doc,
          fetchBytes: (_, _) async => Uint8List(0),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Summit Veterinary Hospital Record'), findsOneWidget);
    expect(find.text('Luna Vet E2E'), findsOneWidget);
    expect(find.text('MEDICAL'), findsOneWidget);
    expect(find.text('Dr. Christopher Mercer, DVM'), findsOneWidget);
    expect(find.text('Annual wellness examination completed.'), findsOneWidget);
    expect(find.textContaining('careid.ocr.v1'), findsNothing);
  });
}
