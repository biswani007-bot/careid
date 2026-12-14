import 'package:careid_doctor/data/models/api_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Veterinary API models', () {
    test('VeterinaryAppointmentItem parses backend payload', () {
      final item = VeterinaryAppointmentItem.fromJson({
        'id': 'f232c8f9-0c9b-4265-bc04-6af54a5bc01e',
        'petId': '04de6a65-63a3-4d52-b348-d23140db6ead',
        'petName': 'Luna Vet E2E',
        'species': 'DOG',
        'guardianName': 'PhaseThreeA Synthetic54928981',
        'appointmentDate': '2026-12-14',
        'startTime': '09:00',
        'endTime': '09:30',
        'reason': 'Annual wellness check',
        'status': 'SCHEDULED',
      });

      expect(item.petName, 'Luna Vet E2E');
      expect(item.species, 'DOG');
      expect(item.guardianName, 'PhaseThreeA Synthetic54928981');
      expect(item.startTime, '09:00');
      expect(item.status, 'SCHEDULED');
    });

    test('PetItem parses nested clinicalRecords and vaccinations', () {
      final pet = PetItem.fromJson({
        'id': '04de6a65-63a3-4d52-b348-d23140db6ead',
        'name': 'Luna Vet E2E',
        'species': 'DOG',
        'breed': 'Golden Retriever',
        'weight': 24.5,
        'microchipNumber': 'MC-998877',
        'clinicalRecords': [
          {
            'id': 'f247983e-ef4d-4059-b765-f35616adb44e',
            'petId': '04de6a65-63a3-4d52-b348-d23140db6ead',
            'doctorId': '4725e252-ff09-43ce-84dc-655cb05c872f',
            'doctorName': 'Dr. Biswann Prhan',
            'diagnosis': 'Annual Vet Wellness E2E',
            'weightKg': 24.5,
            'temperatureC': 38.6,
            'createdAt': '2026-12-12T10:00:00.000Z',
          },
        ],
        'vaccinations': [
          {
            'id': 'vax-1',
            'petId': '04de6a65-63a3-4d52-b348-d23140db6ead',
            'vaccineName': 'Rabies',
            'administeredDate': '2026-12-01T00:00:00.000Z',
            'dueDate': '2027-12-01T00:00:00.000Z',
          },
        ],
      });

      expect(pet.name, 'Luna Vet E2E');
      expect(pet.microchipNumber, 'MC-998877');
      expect(pet.clinicalRecords.length, 1);
      expect(pet.clinicalRecords.first.diagnosis, 'Annual Vet Wellness E2E');
      expect(pet.vaccinations.length, 1);
      expect(pet.vaccinations.first.vaccineName, 'Rabies');
    });
  });
}
