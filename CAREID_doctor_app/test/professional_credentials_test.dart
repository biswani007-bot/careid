import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/features/profile_settings/professional_credentials_screen.dart';

void main() {
  group('Professional Credentials (USA) — Mandatory & Optional Structure', () {
    test('DoctorProfile.fromJson parses all credentials including groupNpi and keeps DEA separate from License', () {
      final profile = DoctorProfile.fromJson({
        'id': 'doc-1',
        'userId': 'user-1',
        'fullName': 'Dr. Test',
        'primarySpecialization': 'Cardiology',
        'verificationStatus': 'VERIFIED',
        'deaLicense': 'AB1234567',
        'licenseNumber': 'LIC-9988',
        'medicalCouncil': 'State Medical Board',
        'registrationExpiryDate': '2029-12-31',
        'personalNpi': '1234567890',
        'groupNpi': '0987654321',
        'einNumber': '12-3456789',
        'educationCredit': '50 CME',
      });

      expect(profile.deaLicense, 'AB1234567');
      expect(profile.licenseNumber, 'LIC-9988');
      expect(profile.deaLicense, isNot(equals(profile.licenseNumber)));
      expect(profile.medicalCouncil, 'State Medical Board');
      expect(profile.registrationExpiryDate, '2029-12-31');
      expect(profile.personalNpi, '1234567890');
      expect(profile.groupNpi, '0987654321');
      expect(profile.einNumber, '12-3456789');
      expect(profile.educationCredit, '50 CME');
    });

    test('DoctorDocumentItem.displayLabel maps all 6 legacy and new document types consistently', () {
      DoctorDocumentItem item(String type, {String? label}) => DoctorDocumentItem.fromJson({
            'id': 'd1',
            'documentType': type,
            'documentLabel': label,
            'verificationStatus': 'PENDING',
          });

      expect(item('CERTIFICATION_UPLOAD').displayLabel, 'Certification Upload');
      expect(item('NPDB_LETTERS_UPLOAD').displayLabel, 'NPDB Letters Upload');
      expect(item('LICENSE_UPLOAD').displayLabel, 'License Upload');
      expect(item('MEDICAL_LICENSE').displayLabel, 'Certification Upload');
      expect(item('GOVERNMENT_ID').displayLabel, 'NPDB Letters Upload');
      expect(item('AFFILIATION_LETTER').displayLabel, 'License Upload');
      expect(item('CUSTOM_TYPE', label: 'Backend Label').displayLabel, 'Backend Label');
    });

    testWidgets('displays separated Mandatory and Optional sections with updated labels, masks sensitive IDs, and reveals on tap', (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfessionalCredentialsScreen(
            deaLicense: 'AB1234567',
            educationCredits: '50 CME',
            npiNumber: '1234567890',
            einNumber: '12-3456789',
          ),
        ),
      );
      await tester.pump();

      // Single main heading only — no Mandatory/Optional subheadings
      expect(find.text('Professional Credentials'), findsOneWidget);
      expect(find.text('Mandatory Professional Credentials'), findsNothing);
      expect(find.text('Optional Professional Credentials'), findsNothing);
      expect(find.text('Optional Credentials'), findsNothing);

      // Exact 8 fields in order inside the single section
      expect(find.text('DEA'), findsOneWidget);
      expect(find.text('DEA License'), findsNothing);
      expect(find.text('License'), findsOneWidget);
      expect(find.text('Personal NPI'), findsOneWidget);
      expect(find.text('Issuing Body'), findsOneWidget);
      expect(find.text('License Expiry Date'), findsOneWidget);
      expect(find.text('Group NPI'), findsOneWidget);
      expect(find.text('EIN Number'), findsOneWidget);
      expect(find.text('Education Credit'), findsOneWidget);

      // Verify exact 4-row order:
      // Row 1: DEA | Personal NPI
      // Row 2: License | Issuing Body | License Expiry Date (2+1 on 393px narrow mobile)
      // Row 3: Group NPI | EIN Number
      // Row 4: Education Credit
      final deaPos = tester.getTopLeft(find.text('DEA'));
      final npiPos = tester.getTopLeft(find.text('Personal NPI'));
      final licPos = tester.getTopLeft(find.text('License'));
      final issPos = tester.getTopLeft(find.text('Issuing Body'));
      final expPos = tester.getTopLeft(find.text('License Expiry Date'));
      final grpPos = tester.getTopLeft(find.text('Group NPI'));
      final einPos = tester.getTopLeft(find.text('EIN Number'));
      final eduPos = tester.getTopLeft(find.text('Education Credit'));

      expect(deaPos.dx < npiPos.dx && (deaPos.dy - npiPos.dy).abs() < 20, isTrue);
      expect(licPos.dy > deaPos.dy && licPos.dx < issPos.dx && (licPos.dy - issPos.dy).abs() < 20, isTrue);
      expect(expPos.dy >= licPos.dy, isTrue);
      expect(grpPos.dy > expPos.dy && grpPos.dx < einPos.dx && (grpPos.dy - einPos.dy).abs() < 20, isTrue);
      expect(eduPos.dy > grpPos.dy, isTrue);

      // Sensitive identifiers masked initially
      expect(find.text('AB1234567'), findsNothing);
      expect(find.text('1234567890'), findsNothing);
      expect(find.text('12-3456789'), findsNothing);

      // Reveal DEA on tap
      await tester.tap(find.byKey(const Key('reveal_deaLicense')));
      await tester.pump();
      expect(find.text('AB1234567'), findsOneWidget);

      // Reveal Personal NPI on tap
      await tester.tap(find.byKey(const Key('reveal_personalNpi')));
      await tester.pump();
      expect(find.text('1234567890'), findsOneWidget);

      // Reveal EIN Number on tap
      await tester.tap(find.byKey(const Key('reveal_einNumber')));
      await tester.pump();
      expect(find.text('12-3456789'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });

    testWidgets('shows Not provided when values are empty and keeps removed cards hidden', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfessionalCredentialsScreen(),
        ),
      );
      await tester.pump();

      expect(find.text('Not provided'), findsNWidgets(8));
      expect(find.text('Identity Verification'), findsNothing);
      expect(find.text('License Verification'), findsNothing);
      expect(find.text('Identity & Council Check'), findsNothing);
      expect(find.text('Pending Review'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
