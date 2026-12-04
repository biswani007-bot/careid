import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:care_id_patient_app/features/appointments/presentation/pages/appointment_confirmation_page.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/appointment_details_page.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/appointment_details_actions_page.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/full_kiosk_pass_page.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/my_appointments_page.dart';
import 'package:care_id_patient_app/features/appointments/domain/models/appointment_models.dart';
import 'package:care_id_patient_app/features/appointments/data/appointments_repository.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  const artifactDir = r'C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926';

  final bellaPet = PetSummary(
    id: 'fcca2301-3f78-46bc-8e4f-066caf61c939',
    name: 'Bella',
    species: 'Dog',
    breed: 'Golden Retriever',
    microchipId: 'CHIP-9821-VET',
  );

  final testFacility = FacilityInfo(
    id: 'fac-metro-vet',
    name: 'Metropolitan Veterinary Center',
    streetAddress: '452 Animal Hospital Way',
    formattedAddress: '452 Animal Hospital Way, New York, NY 10029',
    timezone: 'America/New_York',
  );

  final drEmilyThorne = Doctor(
    id: 'ef13c89d-abd8-4d71-9042-b3b609267d9d',
    name: 'Dr. Emily Thorne, DVM',
    specialty: 'Veterinary Medicine',
    category: 'Veterinary',
    clinicalPracticeType: 'VETERINARY_MEDICINE',
    clinic: 'Metropolitan Veterinary Center',
    address: '452 Animal Hospital Way, New York, NY 10029',
    avatarAsset: 'assets/images/doctor_sarah_jenkins.png',
    bio: 'Board-certified veterinary specialist in companion animal medicine.',
    facilityInfo: testFacility,
  );

  final vetAppointment = PatientAppointment(
    id: 'APT-VET-98214',
    appointmentNumber: 'CID-VET-2026-98214',
    doctor: drEmilyThorne,
    consultationType: const ConsultationOption(
      id: 'vet-standard',
      title: 'Veterinary Wellness Examination',
      description: 'Comprehensive pet wellness checkup',
      duration: '45 mins',
      price: r'$85.00',
      iconSvg: 'assets/icons/513884ae2258b985a1c95505f4a361bc054e051d.svg',
    ),
    appointmentDate: DateTime.now().add(const Duration(days: 3)),
    timeSlot: '10:30 AM',
    status: AppointmentStatus.upcoming,
    patientName: 'Test Patient',
    careIdNumber: 'CID #9942-8812',
    reasonForVisit: 'Annual canine checkup and vaccination booster',
    qrPassRef: 'KP-98214-METRO',
    pet: bellaPet,
    facility: testFacility,
  );

  setUp(() {
    AppointmentsRepository.isTestMode = true;
  });

  group('CareID Real Appointment QR & Calendar E2E Tests (Redmi 8A: 360x760 dp)', () {
    testWidgets('1. Appointment Confirmation renders real doctor, pet, and scannable QrImageView', (tester) async {
      tester.view.physicalSize = const Size(720, 1520); // 360x760 @ 2.0x DPR
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppointmentConfirmationPage(
              appointment: vetAppointment,
              pet: bellaPet.toLegacyPetMap(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Zero hardcoded strings
      expect(find.text('Mount Sinai Heart Center'), findsNothing);
      expect(find.text('Cardiology & Internal Medicine'), findsNothing);
      expect(find.text('Dr. Sarah Jenkins, MD'), findsNothing);

      // Real appointment data
      expect(find.text('Dr. Emily Thorne, DVM'), findsWidgets);
      expect(find.text('Metropolitan Veterinary Center'), findsWidgets);
      expect(find.textContaining('Bella', findRichText: true), findsWidgets);
      expect(find.textContaining('Golden Retriever', findRichText: true), findsWidgets);
      expect(find.text('Add to Calendar'), findsOneWidget);

      // Real scannable QR Image View
      expect(find.byType(QrImageView), findsOneWidget);
    });

    testWidgets('2. Appointment Details renders real facility address, pet profile, and real QrImageView', (tester) async {
      tester.view.physicalSize = const Size(720, 1520);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppointmentDetailsPage(appointment: vetAppointment),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mount Sinai Heart Center'), findsNothing);
      expect(find.text('1190 5th Ave, Suite 400, New York, NY 10029'), findsNothing);
      expect(find.text('Lipid Panel Lab Report'), findsNothing);

      expect(find.text('Dr. Emily Thorne, DVM'), findsWidgets);
      expect(find.text('Metropolitan Veterinary Center'), findsWidgets);
      expect(find.text('452 Animal Hospital Way, New York, NY 10029'), findsWidgets);
      expect(find.text('VETERINARY PATIENT PROFILE'), findsOneWidget);
      expect(find.textContaining('Bella', findRichText: true), findsWidgets);
      expect(find.text('Directions'), findsOneWidget);
      expect(find.text('Call Clinic'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
    });

    testWidgets('3. Appointment Details Actions Page renders real QR, Add to Calendar, and actions', (tester) async {
      tester.view.physicalSize = const Size(720, 1520);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppointmentDetailsActionsPage(appointment: vetAppointment),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1190 5th Ave, Suite 400, New York, NY 10029'), findsNothing);
      expect(find.text('Dr. Emily Thorne, DVM'), findsWidgets);
      expect(find.text('452 Animal Hospital Way, New York, NY 10029'), findsWidgets);
      expect(find.text('Add to Calendar'), findsOneWidget);
      expect(find.text('Reschedule'), findsOneWidget);
      expect(find.text('Cancel Visit'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
    });

    testWidgets('4. Full Kiosk Pass renders real high-contrast QrImageView and pet information', (tester) async {
      tester.view.physicalSize = const Size(720, 1520);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FullKioskPassPage(appointment: vetAppointment),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Thursday, Nov 16 • 09:30 AM'), findsNothing);
      expect(find.text('1190 5th Ave, Suite 400, New York, NY 10029'), findsNothing);
      expect(find.text('Dr. Emily Thorne, DVM'), findsWidgets);
      expect(find.textContaining('Bella (Dog)', findRichText: true), findsOneWidget);
      expect(find.text('PET PATIENT'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
    });
  });
}
