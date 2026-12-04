import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/appointments/data/appointments_repository.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/doctors_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';

void main() {
  group('Infinite Loading & Profile State Regression Tests', () {
    test('DemoPatientProfileStore.reset clears cached profile and error state', () {
      final store = DemoPatientProfileStore.instance;
      store.isTestMode = true;
      store.reset();

      expect(store.currentProfile.fullName, isEmpty);
      expect(store.currentProfile.dateOfBirth, isEmpty);
      expect(store.currentProfile.bloodGroup, isEmpty);
      expect(store.lastError, isNull);
      expect(store.isLoading, isFalse);
      store.isTestMode = false;
    });

    testWidgets('DoctorsPage in test mode finishes loading immediately and shows doctors', (tester) async {
      AppointmentsRepository.isTestMode = true;
      await tester.pumpWidget(
        const MaterialApp(
          home: DoctorsPage(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Loading verified providers...'), findsNothing);
      expect(find.textContaining('Dr.'), findsWidgets);
      AppointmentsRepository.isTestMode = false;
    });

    test('AppointmentsRepository.syncDoctorsOnly clears isSyncing on network error', () async {
      AppointmentsRepository.isTestMode = false;
      final repo = AppointmentsRepository.instance;
      await repo.syncDoctorsOnly();

      expect(repo.isSyncing, isFalse);
      // In test environment without backend, lastDoctorsError is populated instead of hanging
      expect(repo.lastDoctorsError, isNotNull);
    });
  });
}
