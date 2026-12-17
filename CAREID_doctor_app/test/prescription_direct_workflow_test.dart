import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/data/models/clinical_models.dart' hide PrescriptionItem;
import 'package:careid_doctor/features/prescriptions/drug_interaction_review_screen.dart';
import 'package:careid_doctor/features/prescriptions/prescription_builder_screen.dart';

void main() {
  final samplePatient = Patient(
    id: 'patient-1',
    name: 'Leo Alpha',
    age: 8,
    gender: 'Male',
    bloodGroup: 'O+',
    careId: 'PT-1797494045554',
    clinicalSubjectType: 'SELF',
    clinicalSubjectId: 'patient-1',
    bookingAccountId: 'patient-1',
    allergies: const ['Penicillin'],
  );

  testWidgets('PrescriptionBuilderScreen renders clinical assessment, advice, follow-up & hides Save Draft at 360/393/412dp', (tester) async {
    for (final width in const [360.0, 393.0, 412.0]) {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          home: PrescriptionBuilderScreen(
            routeArgsOverride: {
              'patient': samplePatient,
              'bookingAccountId': 'patient-1',
              'clinicalSubjectType': 'SELF',
              'clinicalSubjectId': 'patient-1',
              'appointmentId': 'apt-12345678',
              'reasonForVisit': 'E2E Cardiology Consultation',
              'consultationDate': '2026-12-17',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Save Draft'), findsNothing);
      expect(find.text('Review Prescription'), findsOneWidget);
      expect(find.text('Chief Complaint *'), findsOneWidget);
      expect(find.text('Symptoms *'), findsOneWidget);
      expect(find.text('Primary Diagnosis *'), findsOneWidget);
      expect(find.text('General Medical Advice'), findsOneWidget);
      expect(find.text('Follow-up Instructions (Optional)'), findsOneWidget);
      // Consultation title must NOT be prefilled as Primary Diagnosis
      expect(find.text('E2E Cardiology Consultation'), findsNothing);
      expect(tester.takeException(), isNull);
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('DrugInteractionReviewScreen shows complete clinical assessment & Issue Prescription & Complete Consultation', (tester) async {
    tester.view.physicalSize = const Size(393.0, 852.0);
    tester.view.devicePixelRatio = 1.0;

    final interactionResult = DrugInteractionCheckResponse(
      hasConflict: false,
      severity: 'NONE',
      screeningStatus: 'COMPLETE',
      missingData: const [],
      patientProfileId: 'patient-1',
      recipientType: 'SELF',
      clinicalSubjectId: 'patient-1',
      interactions: const [],
      duplicateTherapyAlerts: const [],
      allergyAlerts: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DrugInteractionReviewScreen(
          interactionResult: interactionResult,
          routeArgsOverride: {
            'patient': samplePatient,
            'bookingAccountId': 'patient-1',
            'clinicalSubjectType': 'SELF',
            'clinicalSubjectId': 'patient-1',
            'appointmentId': 'apt-12345678',
            'chiefComplaint': 'Sore throat and fever',
            'symptoms': 'Fever 101F, odynophagia for 2 days',
            'diagnosis': 'Acute Pharyngitis',
            'clinicalFindings': 'Erythematous posterior pharynx',
            'medicalAdvice': 'Warm saline gargles and hydration',
            'followUpInstructions': 'Review in 5 days if fever persists',
            'consultationDate': '2026-12-17',
            'facilityName': 'CareID Central Medical Center',
            'items': const [
              PrescriptionItem(
                id: 'med-1',
                medicineName: 'Azithromycin',
                dosage: '250 mg',
                frequency: 'Once Daily (OD)',
                duration: '5 days',
                route: 'Oral (PO)',
                instructions: 'Take after meals',
              ),
            ],
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Save Draft & Return to Consultation'), findsNothing);
    expect(find.text('Interaction Review'), findsNothing);
    expect(find.text('Prescription Review'), findsAtLeastNWidgets(1));
    expect(find.text('Clinical History Status'), findsOneWidget);
    expect(find.text('Sore throat and fever'), findsOneWidget);
    expect(find.text('Fever 101F, odynophagia for 2 days'), findsOneWidget);
    expect(find.text('Acute Pharyngitis'), findsOneWidget);
    expect(find.text('Erythematous posterior pharynx'), findsOneWidget);
    expect(find.text('Warm saline gargles and hydration'), findsOneWidget);
    expect(find.text('Review in 5 days if fever persists'), findsOneWidget);
    expect(find.text('Penicillin'), findsOneWidget);
    expect(find.text('Azithromycin • 250 mg'), findsOneWidget);
    expect(find.text('Issue Prescription & Complete Consultation'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
