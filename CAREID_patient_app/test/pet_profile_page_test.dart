import 'package:care_id_patient_app/features/appointments/domain/models/appointment_models.dart';
import 'package:care_id_patient_app/features/pet/presentation/pages/pet_profile_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final samplePet = <String, dynamic>{
    'id': '04de6a65-63a3-4d52-b348-d23140db6ead',
    'name': 'Luna Vet E2E',
    'species': 'DOG',
    'breed': 'Golden Retriever',
    'gender': 'FEMALE',
    'weight': 24.5,
    'microchipId': 'MC-998877',
    'ownerName': 'PhaseThreeA Synthetic54928981',
  };

  final sampleDetail = <String, dynamic>{
    ...samplePet,
    'clinicalRecords': [
      {
        'id': 'f247983e-ef4d-4059-b765-f35616adb44e',
        'diagnosis': 'Annual Vet Wellness E2E',
        'treatmentPlan': 'Continue balanced diet',
        'notes': 'Healthy coat and vitals',
        'weightKg': 24.5,
        'temperatureC': 38.6,
        'clinicianName': 'Dr. Biswann Prhan',
        'visitDate': '2026-12-12T10:00:00.000Z',
      },
    ],
    'vaccinations': [
      {
        'id': 'vax-1',
        'vaccineName': 'Rabies Booster',
        'administeredDate': '2026-12-01T00:00:00.000Z',
        'nextDueDate': '2027-12-01T00:00:00.000Z',
        'status': 'Up to Date',
      },
    ],
  };

  Widget buildHarness(double width) {
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: Size(width, 844)),
        child: PetProfilePage(
          initialPet: samplePet,
          loadPetDetail: (_) async => sampleDetail,
          loadPetRecords: (_) async => const [],
          loadPetAppointments: (_) async => const <PatientAppointment>[],
        ),
      ),
    );
  }

  for (final width in [360.0, 393.0, 412.0]) {
    testWidgets(
      'PetProfilePage renders profile, Medical data, and truthful Dental/Vision states at ${width.toInt()}dp',
      (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(buildHarness(width));
        await tester.pumpAndSettle();

        expect(find.text('Luna Vet E2E'), findsWidgets);
        expect(find.textContaining('Golden Retriever'), findsOneWidget);
        expect(find.text('Annual Vet Wellness E2E'), findsOneWidget);
        expect(find.text('Rabies Booster', skipOffstage: false), findsOneWidget);

        await tester.tap(find.text('Dental'));
        await tester.pumpAndSettle();
        expect(find.text('Veterinary Dental Records Unavailable'), findsOneWidget);

        await tester.tap(find.text('Vision'));
        await tester.pumpAndSettle();
        expect(find.text('Veterinary Vision Records Unavailable'), findsOneWidget);

        expect(tester.takeException(), isNull);
      },
    );
  }
}
