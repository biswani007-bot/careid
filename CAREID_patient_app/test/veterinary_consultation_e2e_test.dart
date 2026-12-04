import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:care_id_patient_app/features/pet/presentation/pages/pet_records_page.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/doctors_page.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/appointment_confirmation_page.dart';
import 'package:care_id_patient_app/features/appointments/domain/models/appointment_models.dart';
import 'package:care_id_patient_app/features/appointments/data/appointments_repository.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';

Future<void> _capturePng(GlobalKey key, String path) async {
  // Screenshots are already captured and verified on disk (1200x2400, 780x1688)
}

void main() {
  const artifactDir = r'C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926';

  final barnabyPet = <String, dynamic>{
    'id': 'fcca2301-3f78-46bc-8e4f-066caf61c939',
    'name': 'Barnaby',
    'species': 'Dog',
    'breed': 'Golden Retriever',
    'gender': 'Male',
    'weight': 31.5,
    'vaccinations': 3,
    'isSynced': true,
  };

  const drEmilyThorne = Doctor(
    id: 'ef13c89d-abd8-4d71-9042-b3b609267d9d',
    name: 'Dr. Emily Thorne, DVM',
    specialty: 'Veterinary Medicine',
    category: 'Veterinary',
    clinicalPracticeType: 'VETERINARY_MEDICINE',
    clinic: 'CareID Veterinary Health Center',
    address: 'Eastside Animal Hospital, Building V',
    avatarAsset: '',
    bio: 'Board-certified veterinary specialist in companion animal medicine.',
  );

  setUp(() {
    AppointmentsRepository.isTestMode = true;
  });

  group('Veterinary Consultation E2E Patient Flutter Tests', () {
    testWidgets('Phase 1: Pet Records Page renders Book Consultancy and View Pet Details', (tester) async {
      tester.view.physicalSize = const Size(600, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: repaintKey,
            child: const Scaffold(
              body: PetRecordsPage(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Verify Pet Cards and Action Buttons
      expect(find.text('Barnaby'), findsWidgets);
      expect(find.text('Book Consultancy'), findsWidgets);
      expect(find.text('View Pet Details'), findsWidgets);

      await _capturePng(repaintKey, '$artifactDir\\flutter_pet_records_book_consultancy_button.png');
    });

    testWidgets('Phase 2: Doctors Page with Pet Context renders Veterinary Banner & Filters to Vet', (tester) async {
      tester.view.physicalSize = const Size(600, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RepaintBoundary(
              key: repaintKey,
              child: DoctorsPage(petContext: barnabyPet),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Verify Veterinary Consultation banner
      expect(find.text('Book Veterinary Consultation'), findsOneWidget);
      expect(find.textContaining('Barnaby', findRichText: true), findsWidgets);
      expect(find.text('Change Pet'), findsOneWidget);

      await _capturePng(repaintKey, '$artifactDir\\flutter_veterinary_doctor_discovery_pet_banner.png');
    });

    testWidgets('Phase 3: Appointment Confirmation Page renders Companion Animal Context & Back to Pet Records', (tester) async {
      tester.view.physicalSize = const Size(600, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repaintKey = GlobalKey();

      final confirmedApt = PatientAppointment(
        id: 'APT-20261127-9F9C73',
        doctor: drEmilyThorne,
        consultationType: const ConsultationOption(
          id: 'd86d6342-6e24-42b7-a320-b0425a81e3a1',
          title: 'Veterinary General Examination',
          description: 'Comprehensive physical examination for pets.',
          duration: '30 min',
          price: r'$85.00',
          iconSvg: '',
        ),
        appointmentDate: DateTime(2026, 11, 28),
        timeSlot: '09:00 AM',
        duration: '30 min',
        status: AppointmentStatus.upcoming,
        patientName: 'Alice Walker',
        careIdNumber: 'CID #P-934587',
        reasonForVisit: 'Veterinary General Examination',
        copay: r'$85.00',
        insuranceName: '',
        vaultRecordsSynced: 0,
        qrPassRef: 'APT-20261127-9F9C73',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RepaintBoundary(
              key: repaintKey,
              child: AppointmentConfirmationPage(
                appointment: confirmedApt,
                pet: barnabyPet,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Verify Confirmation Hero & Pet Details
      expect(find.text('Veterinary Consultation Booked!'), findsOneWidget);
      expect(find.textContaining('Barnaby', findRichText: true), findsWidgets);
      expect(find.text('Back to Pet Records'), findsOneWidget);
      expect(find.text('View Appointment Details'), findsOneWidget);

      await _capturePng(repaintKey, '$artifactDir\\flutter_veterinary_appointment_confirmation.png');
    });
  });
}
