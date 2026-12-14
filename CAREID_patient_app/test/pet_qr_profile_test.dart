import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/pet/presentation/pages/pet_profile_page.dart';
import 'package:care_id_patient_app/features/qr/data/qr_service.dart';

void main() {
  testWidgets('PetProfilePage displays Pet QR button and renders CareID QR dialog', (tester) async {
    final mockPet = <String, dynamic>{
      'id': '04de6a65-63a3-4d52-b348-d23140db6ead',
      'name': 'Luna Vet E2E',
      'species': 'DOG',
      'breed': 'Labrador',
      'gender': 'FEMALE',
    };

    final mockQr = QrMeData.fromJson({
      'id': 'qr-pet-1',
      'status': 'ACTIVE',
      'environment': 'LOCAL',
      'qrType': 'PET_IDENTITY_QR',
      'qrPayload': 'CAREID-PET-QR-V1:MockPetTokenAbCdEfGhIjKlMnOpQrStUvWxYz',
      'tokenFormat': 'CAREID-PET-QR-V1',
      'qrSharingEnabled': true,
      'clinicalSubjectType': 'PET',
      'clinicalSubjectId': '04de6a65-63a3-4d52-b348-d23140db6ead',
      'bookingAccountId': 'prof-1',
      'patientName': 'Luna Vet E2E',
      'careIdNumber': 'PET-04DE6A65',
    });

    await tester.pumpWidget(
      MaterialApp(
        home: PetProfilePage(
          initialPet: mockPet,
          loadPetDetail: (_) async => mockPet,
          loadPetRecords: (_) async => const [],
          loadPetAppointments: (_) async => const [],
          loadPetQr: (_) async => mockQr,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final qrButton = find.byKey(const Key('pet_qr_button'));
    expect(qrButton, findsOneWidget);
    expect(find.text('Pet QR'), findsOneWidget);

    await tester.tap(qrButton);
    await tester.pumpAndSettle();

    expect(find.text('CareID Pet Identity'), findsOneWidget);
    expect(find.byKey(const Key('pet_dialog_qr_image')), findsOneWidget);
    expect(find.textContaining('Luna Vet E2E'), findsWidgets);
  });
}
