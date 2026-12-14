import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/features/qr_scan/qr_verification_success_screen.dart';

void main() {
  testWidgets('Pet QR displays Species and Weight instead of Blood Group and Patient Age', (tester) async {
    final result = QrVerificationResult.fromJson({
      'isValid': true,
      'valid': true,
      'status': 'VALID',
      'tokenFormat': 'PET_V1',
      'qrType': 'PET_IDENTITY_QR',
      'clinicalSubjectType': 'PET',
      'clinicalSubjectId': '04de6a65-63a3-4d52-b348-d23140db6ead',
      'petId': '04de6a65-63a3-4d52-b348-d23140db6ead',
      'bookingAccountId': 'prof-1',
      'entityType': 'PET_IDENTITY',
      'entityId': '04de6a65-63a3-4d52-b348-d23140db6ead',
      'ownerId': 'prof-1',
      'pet': {
        'id': '04de6a65-63a3-4d52-b348-d23140db6ead',
        'name': 'Luna Vet E2E',
        'species': 'DOG',
        'breed': 'Golden Retriever',
        'gender': 'MALE',
        'weight': 24.5,
      },
      'guardian': {
        'id': 'prof-1',
        'fullName': 'PhaseThreeA Synthetic54928981',
      },
      'clinicalAccess': {
        'hasRecordAccess': true,
        'hasProfileAccess': true,
        'granted': true,
      },
    });

    expect(result.isPet, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        home: QrVerificationSuccessScreen(patientArg: result),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pet Identified'), findsOneWidget);
    expect(find.text('Luna Vet E2E'), findsOneWidget);
    expect(find.text('Species'), findsOneWidget);
    expect(find.text('Dog'), findsOneWidget);
    expect(find.text('Weight'), findsOneWidget);
    expect(find.text('24.5 kg'), findsOneWidget);
    expect(find.text('Blood Group'), findsNothing);
    expect(find.text('Patient Age'), findsNothing);
    expect(find.text('View Profile'), findsOneWidget);
  });

  testWidgets('Pet QR with missing weight displays Not recorded', (tester) async {
    final result = QrVerificationResult.fromJson({
      'isValid': true,
      'valid': true,
      'status': 'VALID',
      'tokenFormat': 'PET_V1',
      'qrType': 'PET_IDENTITY_QR',
      'clinicalSubjectType': 'PET',
      'clinicalSubjectId': 'pet-no-weight',
      'petId': 'pet-no-weight',
      'entityType': 'PET_IDENTITY',
      'entityId': 'pet-no-weight',
      'pet': {
        'id': 'pet-no-weight',
        'name': 'Milo',
        'species': 'CAT',
      },
    });

    await tester.pumpWidget(
      MaterialApp(
        home: QrVerificationSuccessScreen(patientArg: result),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Species'), findsOneWidget);
    expect(find.text('Cat'), findsOneWidget);
    expect(find.text('Weight'), findsOneWidget);
    expect(find.text('Not recorded'), findsOneWidget);
  });

  testWidgets('Human QR keeps Blood Group and Patient Age labels unchanged', (tester) async {
    final result = QrVerificationResult.fromJson({
      'isValid': true,
      'valid': true,
      'status': 'VALID',
      'tokenFormat': 'CANONICAL_V1',
      'qrType': 'PATIENT_IDENTITY_QR',
      'clinicalSubjectType': 'SELF',
      'clinicalSubjectId': 'human-1',
      'bookingAccountId': 'human-1',
      'entityType': 'PATIENT_IDENTITY',
      'entityId': 'human-1',
      'ownerId': 'human-1',
      'patient': {
        'id': 'human-1',
        'fullName': 'Alice Patient',
        'bloodGroup': 'O_POSITIVE',
        'age': 32,
        'gender': 'FEMALE',
        'patientNumber': 'PT-1001',
      },
    });

    await tester.pumpWidget(
      MaterialApp(
        home: QrVerificationSuccessScreen(patientArg: result),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Patient Verified'), findsOneWidget);
    expect(find.text('Blood Group'), findsOneWidget);
    expect(find.text('Patient Age'), findsOneWidget);
    expect(find.text('Open Patient Profile'), findsOneWidget);
    expect(find.text('Species'), findsNothing);
    expect(find.text('Weight'), findsNothing);
  });
}
