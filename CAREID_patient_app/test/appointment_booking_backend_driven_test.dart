import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:care_id_patient_app/features/appointments/data/appointments_repository.dart';
import 'package:care_id_patient_app/features/appointments/data/appointments_service.dart';
import 'package:care_id_patient_app/features/appointments/domain/models/appointment_models.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/doctor_profile_page.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/book_appointment_type_page.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/review_appointment_page.dart';

void main() {
  group('Backend-driven Appointment Booking & Directory Tests', () {
    setUp(() {
      AppointmentsRepository.isTestMode = false;
    });

    test('Live mode does not expose hardcoded consultation options', () {
      expect(AppointmentsRepository.instance.getConsultationOptions(), isEmpty);
    });

    test('Doctor.isVeterinary distinguishes veterinary from human providers', () {
      const human = Doctor(
        id: 'doc-h',
        name: 'Dr. Sarah Jenkins, MD',
        specialty: 'Cardiology',
        category: 'Medical',
        clinicalPracticeType: 'HUMAN_HEALTHCARE',
        clinic: 'CareID',
        address: 'NY',
        avatarAsset: '',
        bio: '',
      );
      const vet = Doctor(
        id: 'doc-v',
        name: 'Dr. Emily Thorne, DVM',
        specialty: 'Veterinary Medicine',
        category: 'Veterinary',
        clinicalPracticeType: 'VETERINARY_MEDICINE',
        clinic: 'CareID Vet',
        address: 'NY',
        avatarAsset: '',
        bio: '',
      );

      expect(human.isVeterinary, isFalse);
      expect(vet.isVeterinary, isTrue);
    });

    test('AppointmentsService.formatMoney formats USD and non-USD currencies', () {
      expect(AppointmentsService.formatMoney(120, 'USD'), r'$120.00');
      expect(AppointmentsService.formatMoney(2500.5, 'PKR'), 'PKR 2500.50');
    });

    testWidgets('DoctorProfilePage handles veterinary providers with explanation or companion context', (tester) async {
      const vet = Doctor(
        id: 'doc-v',
        name: 'Dr. Emily Thorne, DVM',
        specialty: 'Veterinary Medicine',
        category: 'Veterinary',
        clinicalPracticeType: 'VETERINARY_MEDICINE',
        clinic: 'CareID Vet',
        address: 'NY',
        avatarAsset: '',
        bio: 'Small animal veterinary care.',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: DoctorProfilePage(doctor: vet),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Book Pet Appointment'), findsOneWidget);
      expect(
        find.textContaining('Veterinary appointments require a registered pet profile'),
        findsOneWidget,
      );
    });

    testWidgets('BookAppointmentTypePage does not show fake Connected Vault status', (tester) async {
      AppointmentsRepository.isTestMode = true;
      const human = Doctor(
        id: 'doc-h',
        name: 'Dr. Sarah Jenkins, MD',
        specialty: 'Cardiology',
        category: 'Medical',
        clinicalPracticeType: 'HUMAN_HEALTHCARE',
        clinic: 'CareID',
        address: 'NY',
        avatarAsset: '',
        bio: '',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: BookAppointmentTypePage(doctor: human),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Connected Vault'), findsNothing);
      expect(find.text('Verified Provider'), findsOneWidget);
      expect(
        find.textContaining('only shared after booking and explicit patient consent'),
        findsOneWidget,
      );
      AppointmentsRepository.isTestMode = false;
    });

    testWidgets('ReviewAppointmentPage renders real date, timezone, price and no hardcoded insurance/vault claims', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ReviewAppointmentPage(
            doctor: const Doctor(
              id: 'doc-1',
              name: 'Dr. Sarah Jenkins, MD',
              specialty: 'Cardiology',
              category: 'Medical',
              clinicalPracticeType: 'HUMAN_HEALTHCARE',
              clinic: 'CareID Heart Center',
              address: '',
              avatarAsset: '',
              bio: '',
            ),
            consultationType: const ConsultationOption(
              id: 'svc-1',
              title: 'Cardiology Follow-up',
              description: 'ECG review and blood pressure check.',
              duration: '25 min',
              price: 'EUR 95.00',
              iconSvg: 'assets/icons/book_type_in_person.svg',
              durationMinutes: 25,
              priceAmount: 95.0,
              currency: 'EUR',
              consultationType: 'FOLLOW_UP',
            ),
            appointmentDate: DateTime(2026, 12, 15),
            timeSlot: '02:30 PM',
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Tuesday, December 15, 2026'), findsOneWidget);
      expect(find.textContaining('EUR 95.00'), findsOneWidget);
      expect(find.text('ECG review and blood pressure check.'), findsOneWidget);
      expect(find.text('Blue Cross Blue Shield'), findsNothing);
      expect(find.text(r'$35.00'), findsNothing);
      expect(find.textContaining('5 Vault Documents'), findsNothing);
      expect(find.textContaining('Thursday, November'), findsNothing);
    });
  });
}
