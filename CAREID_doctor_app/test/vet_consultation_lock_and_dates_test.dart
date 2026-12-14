import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/services/session_service.dart';
import 'package:careid_doctor/features/medical_records/pet_records_screen.dart';

void main() {
  Future<void> seedVetSession() async {
    SharedPreferences.setMockInitialValues({});
    final session = SessionService();
    await session.saveUserProfile(
      userId: 'vet-user-1',
      phone: '+918114794703',
      roles: ['VETERINARIAN'],
    );
    await session.saveDoctorProfile(
      doctorId: 'vet-doc-1',
      fullName: 'Dr. Biswann Prhan',
      specialization: 'Veterinary Medicine',
      facility: 'CareID Vet Clinic',
      licenseNumber: 'VET-123',
      practiceType: 'VETERINARY_MEDICINE',
    );
    await session.saveAuthTokens(accessToken: 'tok', refreshToken: 'ref');
  }

  void mockPetApis() {
    ApiClient.testHttpClient = MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/doctors/pets/directory')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': [
              {'id': 'pet-luna', 'name': 'Luna Vet E2E', 'species': 'DOG', 'breed': 'Golden Retriever'},
              {'id': 'pet-test', 'name': 'Test', 'species': 'BIRD'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (path.endsWith('/doctors/pets/pet-luna')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'id': 'pet-luna',
              'name': 'Luna Vet E2E',
              'species': 'DOG',
              'breed': 'Golden Retriever',
              'clinicalRecords': [],
              'vaccinations': [],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(jsonEncode({'success': true, 'data': []}), 200,
          headers: {'content-type': 'application/json'});
    });
  }

  testWidgets('General Pet Records is read-only and hides creation buttons', (tester) async {
    await seedVetSession();
    mockPetApis();

    await tester.pumpWidget(const MaterialApp(home: PetRecordsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Pet Records'), findsOneWidget);
    expect(find.byKey(const Key('add_vet_vaccination_button')), findsNothing);
    expect(find.byKey(const Key('add_vet_encounter_button')), findsNothing);
    expect(find.byKey(const Key('complete_vet_consultation_button')), findsNothing);
    // General directory allows switching pets
    expect(find.textContaining('Test (BIRD)'), findsOneWidget);
  });

  for (final width in [360.0, 393.0, 412.0]) {
    testWidgets(
        'Consultation mode locks to appointment pet, hides other pets, and enforces vaccination date pickers at ${width.toInt()}dp',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await seedVetSession();
      mockPetApis();

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    settings: const RouteSettings(
                      arguments: {
                        'petId': 'pet-luna',
                        'appointmentId': 'apt-123',
                        'appointmentNumber': 'APT-20261214-TEST',
                        'appointmentStatus': 'IN_PROGRESS',
                        'consultationMode': true,
                      },
                    ),
                    builder: (_) => const PetRecordsScreen(),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Consultation — Luna Vet E2E'), findsOneWidget);
      expect(find.textContaining('APT-20261214-TEST'), findsOneWidget);
      expect(find.textContaining('Status: IN_PROGRESS'), findsOneWidget);
      expect(find.textContaining('Test (BIRD)'), findsNothing);
      expect(find.byKey(const Key('add_vet_vaccination_button')), findsOneWidget);
      expect(find.byKey(const Key('add_vet_encounter_button')), findsOneWidget);
      expect(find.byKey(const Key('complete_vet_consultation_button')), findsOneWidget);

      // Open vaccination modal and verify read-only today date + calendar due date
      await tester.tap(find.byKey(const Key('add_vet_vaccination_button')));
      await tester.pumpAndSettle();

      final adminField = tester.widget<TextField>(
        find.byKey(const Key('vet_vaccine_administered_date_field')),
      );
      expect(adminField.readOnly, isTrue);
      expect(adminField.canRequestFocus, isFalse);

      final now = DateTime.now();
      final todayStr =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      expect(adminField.controller?.text, todayStr);

      final dueField = tester.widget<TextField>(
        find.byKey(const Key('vet_vaccine_due_date_field')),
      );
      expect(dueField.readOnly, isTrue);
      expect(dueField.canRequestFocus, isFalse);
      expect(find.byKey(const Key('vet_vaccine_due_date_picker_icon')), findsOneWidget);

      // Opening calendar picker shows DatePickerDialog
      await tester.tap(find.byKey(const Key('vet_vaccine_due_date_picker_icon')));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);

      // Cancel preserves empty value
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(dueField.controller?.text, isEmpty);
    });
  }

  testWidgets('Completed consultation hides creation actions', (tester) async {
    await seedVetSession();
    mockPetApis();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  settings: const RouteSettings(
                    arguments: {
                      'petId': 'pet-luna',
                      'appointmentId': 'apt-done',
                      'appointmentNumber': 'APT-DONE',
                      'appointmentStatus': 'COMPLETED',
                      'consultationMode': true,
                    },
                  ),
                  builder: (_) => const PetRecordsScreen(),
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Status: COMPLETED'), findsOneWidget);
    expect(find.byKey(const Key('add_vet_vaccination_button')), findsNothing);
    expect(find.byKey(const Key('add_vet_encounter_button')), findsNothing);
    expect(find.byKey(const Key('complete_vet_consultation_button')), findsNothing);
  });
}
