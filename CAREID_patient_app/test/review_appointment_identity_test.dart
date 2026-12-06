import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/appointments/data/appointments_repository.dart';
import 'package:care_id_patient_app/features/appointments/domain/models/appointment_models.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/review_appointment_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';

void main() {
  const testDoctor = Doctor(
    id: '771bee09-3092-4599-9e76-fc31f97f7d05',
    name: 'Dr. Sarah Jenkins, MD',
    specialty: 'Cardiology',
    category: 'Medical',
    clinic: 'Metro General Hospital',
    address: '100 Main St',
    avatarAsset: '',
    bio: 'Cardiology specialist',
  );

  const testConsultation = ConsultationOption(
    id: 'cf46f9dd-615a-438f-b1bd-ea2347d3f8f7',
    title: 'E2E Cardiology Consultation',
    description: 'Cardiology review',
    duration: '30 min',
    price: '\$100',
    iconSvg: '',
  );

  Widget buildReviewRoute(Map<String, dynamic> args) {
    return MaterialApp(
      onGenerateRoute: (settings) {
        return MaterialPageRoute(
          settings: RouteSettings(name: '/review-appointment', arguments: args),
          builder: (_) => const ReviewAppointmentPage(),
        );
      },
      initialRoute: '/review-appointment',
    );
  }

  setUp(() {
    AppointmentsRepository.instance.reset();
    AppointmentsRepository.isTestMode = true;
    DemoPatientProfileStore.instance.updateProfile(
      const PatientProfile(
        fullName: 'Guardian Synthetic',
        dateOfBirth: '1990-01-01',
        gender: 'Other',
        bloodGroup: 'O+',
        mobile: '+16505557863',
        email: 'guardian@synthetic.test',
        address: '100 Main St',
        patientId: 'CID-GUARD-1',
      ),
    );
  });

  testWidgets('FAMILY_MEMBER (Family A) displays Family A name and guardian subtitle',
      (tester) async {
    await tester.pumpWidget(
      buildReviewRoute({
        'doctor': testDoctor,
        'consultationType': testConsultation,
        'selectedDate': DateTime(2026, 12, 7),
        'selectedTime': '11:00 AM',
        'recipientType': 'FAMILY_MEMBER',
        'familyMemberId': 'e7b19087-81d4-4866-9be0-37afe8e3e014',
        'patientName': 'Phase3A Synthetic Family A 5492898',
        'relationship': 'Sibling',
      }),
    );
    await tester.pumpAndSettle();

    expect(find.text('Phase3A Synthetic Family A 5492898'), findsOneWidget);
    expect(find.text('FAMILY MEMBER • Sibling'), findsOneWidget);
    expect(find.text('Booked / Managed by: Guardian Synthetic'), findsOneWidget);
  });

  testWidgets('FAMILY_MEMBER (Family B) displays Family B name instead of Family A',
      (tester) async {
    AppointmentsRepository.instance.pendingRecipientType = 'FAMILY_MEMBER';
    AppointmentsRepository.instance.pendingFamilyMemberId =
        'e7b19087-81d4-4866-9be0-37afe8e3e014';
    AppointmentsRepository.instance.pendingPatientName =
        'Phase3A Synthetic Family A 5492898';

    await tester.pumpWidget(
      buildReviewRoute({
        'doctor': testDoctor,
        'consultationType': testConsultation,
        'selectedDate': DateTime(2026, 12, 7),
        'selectedTime': '11:30 AM',
        'recipientType': 'FAMILY_MEMBER',
        'familyMemberId': '9f04b6e4-d282-4cc0-b26f-9f491d14654f',
        'patientName': 'Phase3A Synthetic Family B 5492898',
        'relationship': 'Sibling',
      }),
    );
    await tester.pumpAndSettle();

    expect(find.text('Phase3A Synthetic Family B 5492898'), findsOneWidget);
    expect(find.text('Phase3A Synthetic Family A 5492898'), findsNothing);
    expect(find.text('Booked / Managed by: Guardian Synthetic'), findsOneWidget);
  });

  testWidgets('SELF booking displays SELF identity even if stale family pending values existed',
      (tester) async {
    AppointmentsRepository.instance.pendingRecipientType = 'FAMILY_MEMBER';
    AppointmentsRepository.instance.pendingFamilyMemberId =
        'e7b19087-81d4-4866-9be0-37afe8e3e014';
    AppointmentsRepository.instance.pendingPatientName =
        'Phase3A Synthetic Family A 5492898';
    AppointmentsRepository.instance.pendingRelationship = 'Sibling';

    await tester.pumpWidget(
      buildReviewRoute({
        'doctor': testDoctor,
        'consultationType': testConsultation,
        'selectedDate': DateTime(2026, 12, 7),
        'selectedTime': '10:00 AM',
        'recipientType': 'SELF',
      }),
    );
    await tester.pumpAndSettle();

    expect(find.text('Guardian Synthetic'), findsOneWidget);
    expect(find.text('Phase3A Synthetic Family A 5492898'), findsNothing);
    expect(find.text('Booked / Managed by: Guardian Synthetic'), findsNothing);
  });
}
