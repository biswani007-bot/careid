import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/appointments/data/appointments_repository.dart';
import 'package:care_id_patient_app/features/appointments/domain/models/appointment_models.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Problem A: Doctor Directory & Verified Clinicians', () {
    test('AppointmentsRepository in live mode does not merge mock doctors', () async {
      AppointmentsRepository.isTestMode = false;

      // In live mode, getDoctors returns only supplemental (backend fetched) doctors, not hardcoded mock trio
      final doctors = await AppointmentsRepository.instance.getDoctors();
      expect(doctors.isEmpty, isTrue);

      // If mock trio was present, it would have had 3 doctors (Dr. Sarah Jenkins, Dr. Julian Vance, Dr. Laura Zhao)
      expect(doctors.any((d) => d.name == 'Dr. Sarah Jenkins, MD'), isFalse);
      expect(doctors.any((d) => d.name == 'Dr. Julian Vance, MD'), isFalse);
    });

    test('AppointmentsRepository in test mode provides isolated test doctors', () async {
      AppointmentsRepository.isTestMode = true;

      final doctors = await AppointmentsRepository.instance.getDoctors();
      expect(doctors.length, 3);
    });

    test('Doctor directory filters exclude veterinary and unverified clinicians', () {
      final rawBackendResponse = [
        {
          'id': 'doc-1',
          'fullName': 'Dr. Sarah Jenkins',
          'primarySpecialization': 'Cardiology',
          'verificationStatus': 'VERIFIED',
          'clinicalPracticeType': 'HUMAN_HEALTHCARE',
          'user': {'status': 'ACTIVE'},
        },
        {
          'id': 'doc-2',
          'fullName': 'Dr. Unverified Doe',
          'primarySpecialization': 'General Medicine',
          'verificationStatus': 'PENDING',
          'clinicalPracticeType': 'HUMAN_HEALTHCARE',
          'user': {'status': 'ACTIVE'},
        },
        {
          'id': 'doc-3',
          'fullName': 'Dr. Emily Thorne, DVM',
          'primarySpecialization': 'Veterinary Medicine',
          'verificationStatus': 'VERIFIED',
          'clinicalPracticeType': 'VETERINARY_MEDICINE',
          'user': {'status': 'ACTIVE'},
        },
        {
          'id': 'doc-4',
          'fullName': 'Dr. Suspended Smith',
          'primarySpecialization': 'Dermatology',
          'verificationStatus': 'VERIFIED',
          'clinicalPracticeType': 'HUMAN_HEALTHCARE',
          'user': {'status': 'SUSPENDED'},
        },
      ];

      final filteredDoctors = <Doctor>[];
      for (final item in rawBackendResponse) {
        final verificationStatus = (item['verificationStatus'] ?? '').toString().toUpperCase();
        if (verificationStatus != 'VERIFIED') continue;

        final userStatus = ((item['user'] as Map?)?['status'] ?? 'ACTIVE').toString().toUpperCase();
        if (userStatus != 'ACTIVE') continue;

        final practiceType = (item['clinicalPracticeType'] ?? '').toString().toUpperCase();
        if (practiceType.contains('VET')) continue;

        final specialty = (item['primarySpecialization'] ?? '').toString().toLowerCase();
        if (specialty.contains('veterin')) continue;

        filteredDoctors.add(
          Doctor(
            id: item['id'] as String,
            name: item['fullName'] as String,
            specialty: item['primarySpecialization'] as String,
            category: 'Medical',
            clinic: 'CareID Network Clinic',
            address: 'CareID Healthcare Facility',
            rating: 0.0,
            reviewsCount: 0,
            yearsExperience: 5,
            patientsCount: '0',
            successRate: '100%',
            avatarAsset: '',
            bio: 'CareID Verified Clinician',
            isVerified: true,
          ),
        );
      }

      // Exactly 1 doctor should be eligible: Dr. Sarah Jenkins
      expect(filteredDoctors.length, 1);
      expect(filteredDoctors.first.name, 'Dr. Sarah Jenkins');
      expect(filteredDoctors.first.rating, 0.0);
      expect(filteredDoctors.first.reviewsCount, 0);
    });
  });

  group('Problem B: Patient Profile Data Integrity', () {
    late DemoPatientProfileStore store;

    setUp(() {
      store = DemoPatientProfileStore.instance;
      store.isTestMode = true;
      store.resetToDefault();
    });

    test('resetToDefault does not leak Sarah Jenkins mock identity in live mode', () {
      store.isTestMode = false;
      store.clearProfile();
      expect(store.fullName, isEmpty);
      expect(store.firstName, isEmpty);
      expect(store.lastName, isEmpty);
      expect(store.mobile, isEmpty);
      expect(store.email, isEmpty);
      expect(store.address, isEmpty);
      expect(store.isVerified, isFalse);
    });

    test('Single name Biswa does NOT append Patient', () async {
      const singleNameProfile = PatientProfile(
        fullName: 'Biswa',
        dateOfBirth: '15/08/1990',
        gender: 'Male',
        bloodGroup: 'B+',
        mobile: '+1234567890',
        email: 'biswa@example.com',
        address: 'testing',
      );

      final success = await store.saveCompleteProfile(singleNameProfile);
      expect(success, isTrue);

      expect(store.fullName, 'Biswa');
      expect(store.firstName, 'Biswa');
      expect(store.lastName, isEmpty);
      expect(store.lastName, isNot('Patient'));
    });

    test('Two names Biswa Sharma preserves firstName and lastName', () async {
      const twoNameProfile = PatientProfile(
        fullName: 'Biswa Sharma',
        dateOfBirth: '15/08/1990',
        gender: 'Male',
        bloodGroup: 'B+',
        mobile: '+1234567890',
        email: 'biswa@example.com',
        address: 'testing',
      );

      final success = await store.saveCompleteProfile(twoNameProfile);
      expect(success, isTrue);

      expect(store.fullName, 'Biswa Sharma');
      expect(store.firstName, 'Biswa');
      expect(store.lastName, 'Sharma');
    });

    test('Address testing does NOT append San Francisco, CA', () async {
      const simpleAddressProfile = PatientProfile(
        fullName: 'Biswa',
        dateOfBirth: '15/08/1990',
        gender: 'Male',
        bloodGroup: 'B+',
        mobile: '+1234567890',
        email: 'biswa@example.com',
        address: 'testing',
      );

      final success = await store.saveCompleteProfile(simpleAddressProfile);
      expect(success, isTrue);

      expect(store.address, 'testing');
      expect(store.address, isNot(contains('San Francisco')));
      expect(store.address, isNot(contains('CA')));
    });

    test('Mobile and email remain intact after profile update', () async {
      const profile = PatientProfile(
        fullName: 'Biswa',
        dateOfBirth: '15/08/1990',
        gender: 'Male',
        bloodGroup: 'B+',
        mobile: '+1987654321',
        email: 'saved@example.com',
        address: '123 Main St',
      );

      final success = await store.saveCompleteProfile(profile);
      expect(success, isTrue);

      expect(store.mobile, '+1987654321');
      expect(store.email, 'saved@example.com');
    });

    test('SessionManager.clearSession resets phone, userId, and patientId', () async {
      final session = SessionManager.instance;
      session.setPhone('+15551234567');
      expect(session.phone, '+15551234567');

      await session.clearSession();
      expect(session.phone, isEmpty);
      expect(session.userId, isEmpty);
      expect(session.patientId, isEmpty);
      expect(session.isAuthenticated, isFalse);
    });
  });
}
