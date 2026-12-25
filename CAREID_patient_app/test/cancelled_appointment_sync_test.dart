import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/appointments/data/appointments_repository.dart';
import 'package:care_id_patient_app/features/appointments/domain/models/appointment_models.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/appointment_details_page.dart';

void main() {
  const sampleDoctor = Doctor(
    id: 'doc-1',
    name: 'Dr. Victor Van Doom',
    specialty: 'Orthopedics',
    category: 'Medical',
    clinic: 'CareID Medical Center',
    address: '100 Main St',
    rating: 4.9,
    reviewsCount: 50,
    yearsExperience: 10,
    patientsCount: '1k+',
    successRate: '99%',
    isVerified: true,
    isPrimary: true,
    avatarAsset: 'assets/images/doctor_sarah_jenkins.png',
    bio: 'Orthopedic specialist',
  );

  const sampleType = ConsultationOption(
    id: 'in_person',
    title: 'In-Person Consultation',
    description: 'In-clinic consultation',
    duration: '30 min',
    price: r'$100',
    iconSvg: 'assets/icons/book_type_in_person.svg',
  );

  PatientAppointment makeAppointment({
    required String id,
    required AppointmentStatus status,
    required String rawStatus,
    required DateTime date,
  }) {
    return PatientAppointment(
      id: id,
      doctor: sampleDoctor,
      consultationType: sampleType,
      appointmentDate: date,
      timeSlot: '10:00 AM',
      startTimeStr: '10:00',
      duration: '30 min',
      status: status,
      rawStatus: rawStatus,
      reasonForVisit: 'Check-up',
      copay: r'$30',
      qrPassRef: 'REF-$id',
    );
  }

  setUp(() {
    AppointmentsRepository.isTestMode = true;
  });

  tearDown(() {
    AppointmentsRepository.instance.reset();
  });

  test('Upcoming excludes CANCELLED while Cancelled retains it', () {
    final futureDate = DateTime.now().add(const Duration(days: 2));
    final active = makeAppointment(
      id: 'active-1',
      status: AppointmentStatus.upcoming,
      rawStatus: 'SCHEDULED',
      date: futureDate,
    );
    final cancelled = makeAppointment(
      id: 'cancelled-1',
      status: AppointmentStatus.cancelled,
      rawStatus: 'CANCELLED',
      date: futureDate,
    );
    AppointmentsRepository.instance.addAppointment(active);
    AppointmentsRepository.instance.addAppointment(cancelled);

    final upcomingList = AppointmentsRepository.instance.getAppointments(
      status: AppointmentStatus.upcoming,
    );
    final cancelledList = AppointmentsRepository.instance.getAppointments(
      status: AppointmentStatus.cancelled,
    );

    expect(upcomingList.any((a) => a.id == 'active-1'), isTrue);
    expect(upcomingList.any((a) => a.id == 'cancelled-1'), isFalse);
    expect(cancelledList.any((a) => a.id == 'cancelled-1'), isTrue);
  });

  testWidgets('Cancelled AppointmentDetailsPage shows Cancelled and disables actions', (tester) async {
    final cancelled = makeAppointment(
      id: 'cancelled-ui-1',
      status: AppointmentStatus.cancelled,
      rawStatus: 'CANCELLED',
      date: DateTime.now().add(const Duration(days: 1)),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AppointmentDetailsPage(appointment: cancelled),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Scheduled'), findsNothing);

    final chatGesture = tester.widget<GestureDetector>(
      find.byKey(const Key('appointment_chat_facility_button')),
    );
    final manageGesture = tester.widget<GestureDetector>(
      find.byKey(const Key('appointment_manage_actions_button')),
    );
    expect(chatGesture.onTap, isNull);
    expect(manageGesture.onTap, isNull);
  });

  testWidgets('Active AppointmentDetailsPage keeps Chat and Manage Actions enabled', (tester) async {
    final active = makeAppointment(
      id: 'active-ui-1',
      status: AppointmentStatus.upcoming,
      rawStatus: 'SCHEDULED',
      date: DateTime.now().add(const Duration(days: 1)),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AppointmentDetailsPage(appointment: active),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Scheduled'), findsOneWidget);

    final chatGesture = tester.widget<GestureDetector>(
      find.byKey(const Key('appointment_chat_facility_button')),
    );
    final manageGesture = tester.widget<GestureDetector>(
      find.byKey(const Key('appointment_manage_actions_button')),
    );
    expect(chatGesture.onTap, isNotNull);
    expect(manageGesture.onTap, isNotNull);
  });
}
