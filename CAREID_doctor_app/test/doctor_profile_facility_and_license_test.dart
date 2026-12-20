import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/features/profile_settings/doctor_profile_screen.dart';

void main() {
  group('DoctorProfile primaryFacilityName resolution', () {
    test('returns single active PRIMARY facility', () {
      final profile = DoctorProfile.fromJson({
        'id': 'doc-1',
        'userId': 'u-1',
        'fullName': 'Dr. Test',
        'facilities': [
          {
            'id': 'df-1',
            'facilityId': 'f-1',
            'facilityName': 'City Care Hospital',
            'assignmentType': 'PRIMARY',
            'isActive': true,
            'isPrimary': true,
          }
        ],
      });
      expect(profile.primaryFacilityName, 'City Care Hospital');
    });

    test('prefers PRIMARY over VISITING when multiple affiliations exist', () {
      final profile = DoctorProfile.fromJson({
        'id': 'doc-2',
        'userId': 'u-2',
        'fullName': 'Dr. Multi',
        'facilities': [
          {
            'id': 'df-v',
            'facilityId': 'f-v',
            'facilityName': 'Visiting Clinic',
            'assignmentType': 'VISITING',
            'isActive': true,
            'isPrimary': false,
          },
          {
            'id': 'df-p',
            'facilityId': 'f-p',
            'facilityName': 'Metro General Hospital',
            'assignmentType': 'PRIMARY',
            'isActive': true,
            'isPrimary': true,
          },
        ],
      });
      expect(profile.primaryFacilityName, 'Metro General Hospital');
    });

    test('returns null when no facilities assigned', () {
      final profile = DoctorProfile.fromJson({
        'id': 'doc-3',
        'userId': 'u-3',
        'fullName': 'Dr. None',
        'facilities': [],
      });
      expect(profile.primaryFacilityName, isNull);
      expect(profile.hasActiveFacilityAffiliation, isFalse);
    });

    test('ignores inactive affiliations', () {
      final profile = DoctorProfile.fromJson({
        'id': 'doc-4',
        'userId': 'u-4',
        'fullName': 'Dr. Inactive',
        'facilities': [
          {
            'id': 'df-old',
            'facilityId': 'f-old',
            'facilityName': 'Old Hospital',
            'assignmentType': 'PRIMARY',
            'isActive': false,
            'isPrimary': true,
          }
        ],
      });
      expect(profile.primaryFacilityName, isNull);
    });

    test('reads nested facility.name when flattened name is absent', () {
      final profile = DoctorProfile.fromJson({
        'id': 'doc-5',
        'userId': 'u-5',
        'fullName': 'Dr. Nested',
        'facilities': [
          {
            'id': 'df-n',
            'facilityId': 'f-n',
            'assignmentType': 'PRIMARY',
            'isActive': true,
            'facility': {'id': 'f-n', 'name': 'Nested Heart Institute'},
          }
        ],
      });
      expect(profile.primaryFacilityName, 'Nested Heart Institute');
    });
  });

  group('DoctorProfileScreen UI', () {
    testWidgets('hides License Status card and shows assigned Primary Facility', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: DoctorProfileScreen(
            doctorName: 'Dr. Synthetic',
            specialty: 'Cardiology',
            licenseNumber: 'REG-12345',
            hospitalName: 'City Care Hospital',
          ),
        ),
      );
      await tester.pump();

      expect(find.text('License Status'), findsNothing);
      expect(find.text('Verified Active Medical License'), findsNothing);
      expect(find.text('Renew Now'), findsNothing);
      expect(find.text('Medical License'), findsOneWidget);
      expect(find.text('Hospital Affiliations'), findsOneWidget);
      expect(find.text('City Care Hospital'), findsOneWidget);
      expect(find.text('Cardiology • Primary'), findsOneWidget);
    });

    testWidgets('shows empty state when no Primary Facility is assigned', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: DoctorProfileScreen(
            doctorName: 'Dr. NoHosp',
            specialty: 'Orthopedics',
            licenseNumber: 'REG-99999',
          ),
        ),
      );
      await tester.pump();

      expect(find.text('License Status'), findsNothing);
      expect(find.text('Renew Now'), findsNothing);
      expect(find.text('No primary hospital affiliated'), findsOneWidget);
      expect(find.text('Orthopedics'), findsNWidgets(2));
      expect(find.text('Orthopedics • Primary'), findsNothing);
    });
  });
}
