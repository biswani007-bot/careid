import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/features/appointments/data/appointments_repository.dart';
import 'package:care_id_patient_app/features/appointments/data/appointments_service.dart';
import 'package:care_id_patient_app/features/appointments/domain/models/appointment_models.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/review_appointment_page.dart';

Map<String, dynamic> _enrichedVetAppointmentJson() => {
      'id': '11111111-1111-1111-1111-111111111111',
      'appointmentNumber': 'APT-20261128-VET01',
      'status': 'CONFIRMED',
      'type': 'IN_PERSON',
      'clinicalPracticeType': 'VETERINARY_MEDICINE',
      'appointmentDate': '2026-11-30',
      'startTime': '09:30',
      'endTime': '10:00',
      'durationMinutes': 30,
      'timezone': 'America/Chicago',
      'startAtUtc': '2026-11-30T15:30:00.000Z',
      'endAtUtc': '2026-11-30T16:00:00.000Z',
      'bookedPrice': 85.0,
      'bookedCurrency': 'USD',
      'bookedServiceName': 'Veterinary General Examination',
      'bookedServiceDescription': 'Full nose-to-tail physical exam.',
      'reason': 'Annual wellness exam for Barnaby',
      'notes': 'Bring vaccination booklet',
      'petId': 'pet-barnaby-1',
      'doctor': {
        'id': 'doc-vet-1',
        'fullName': 'Dr. Emily Thorne, DVM',
        'specialization': 'Veterinary Medicine',
        'clinicalPracticeType': 'VETERINARY_MEDICINE',
        'registrationNumber': 'VET-REG-1001',
        'phone': '+15125550101',
      },
      'facility': {
        'id': 'fac-vet-1',
        'name': 'Paws & Claws Veterinary Clinic',
        'facilityType': 'VETERINARY_CLINIC',
        'streetAddress': '410 Oakridge Blvd',
        'city': 'Austin',
        'state': 'TX',
        'country': 'USA',
        'pinCode': '78704',
        'formattedAddress': '410 Oakridge Blvd, Austin, TX 78704, USA',
        'phone': '+15125550100',
        'timezone': 'America/Chicago',
        'earlyCheckInMinutes': 15,
      },
      'patient': {
        'id': 'pat-1',
        'fullName': 'Alice Walker',
        'mrn': 'PAT-934587',
        'phone': '+15125550199',
        'email': 'alice@example.com',
      },
      'pet': {
        'id': 'pet-barnaby-1',
        'ownerUserId': 'user-1',
        'name': 'Barnaby',
        'species': 'DOG',
        'breed': 'Golden Retriever',
        'age': '4 yrs',
        'gender': 'Male',
        'weight': 31.5,
      },
      'eligibility': {
        'canCancel': true,
        'canReschedule': true,
        'minNoticeHoursCancel': 12,
        'minNoticeHoursReschedule': 6,
        'maxReschedulesAllowed': 2,
        'rescheduleCount': 0,
      },
      'attachedRecords': [
        {
          'id': 'rec-1',
          'title': 'Rabies Booster Certificate',
          'recordType': 'VACCINATION',
          'date': '2026-05-10',
          'summary': 'Valid through 2027.',
        },
      ],
      'qrPass': {
        'passId': 'pass-1',
        'token': 'opaque_tok_vet_9876543210',
        'tokenPreview': 'opaque_t...3210',
        'verificationUrl': 'http://127.0.0.1:3001/q/appointment/opaque_tok_vet_9876543210',
        'status': 'ACTIVE',
        'isExternalHttpsApproved': false,
      },
    };

void main() {
  setUp(() {
    AppointmentsRepository.instance.reset();
    AppointmentsRepository.isTestMode = false;
    AppointmentsService.instance.setRequestExecutorForTesting(null);
  });

  tearDown(() {
    AppointmentsService.instance.setRequestExecutorForTesting(null);
    AppointmentsRepository.instance.reset();
  });

  group('QR URL Security & Appointment Models', () {
    test('hasSafeExternalHttpsUrl strictly rejects localhost, private IPs, .local, and http://', () {
      expect(hasSafeExternalHttpsUrl(null), isFalse);
      expect(hasSafeExternalHttpsUrl(''), isFalse);
      expect(hasSafeExternalHttpsUrl('http://verify.careid.health/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('http://localhost:3001/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://localhost:3001/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('http://127.0.0.1:3001/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://127.0.0.1/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://[::1]/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://0.0.0.0/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://10.0.0.8/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://192.168.1.25/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://172.16.0.1/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://172.31.255.254/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://careid.local/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://careid.local./q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://localhost./q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://sub.localhost/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://sub.localhost./q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://127.0.0.1./q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://[::ffff:127.0.0.1]/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://[::ffff:192.168.1.1]/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://[::ffff:7f00:1]/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://100.64.0.1/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://100.127.255.254/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://127.1/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://127.0.1/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://0177.0.0.1/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://0x7f.0.0.1/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://0x7f000001/q/abc'), isFalse);
      expect(hasSafeExternalHttpsUrl('https://2130706433/q/abc'), isFalse);

      // Safe non-private HTTPS URLs
      expect(hasSafeExternalHttpsUrl('https://verify.careid.health/q/abc'), isTrue);
      expect(hasSafeExternalHttpsUrl('https://172.32.0.1/q/abc'), isTrue);
      expect(hasSafeExternalHttpsUrl('https://100.63.255.254/q/abc'), isTrue);
      expect(hasSafeExternalHttpsUrl('https://100.128.0.1/q/abc'), isTrue);
    });

    test('AppointmentQrPass.scannableData rejects unsafe/unapproved URLs and falls back to opaque token', () {
      const unsafePass = AppointmentQrPass(
        token: 'opaque_tok_123',
        verificationUrl: 'http://127.0.0.1:3001/q/appointment/opaque_tok_123',
        isExternalHttpsApproved: true,
      );
      expect(unsafePass.isSafeExternalHttpsUrl, isFalse);
      expect(unsafePass.scannableData, equals('opaque_tok_123'));

      const unapprovedPass = AppointmentQrPass(
        token: 'opaque_tok_123',
        verificationUrl: 'https://verify.careid.health/q/appointment/opaque_tok_123',
        isExternalHttpsApproved: false,
      );
      expect(unapprovedPass.isSafeExternalHttpsUrl, isTrue);
      expect(unapprovedPass.scannableData, equals('opaque_tok_123'));

      const approvedSafePass = AppointmentQrPass(
        token: 'opaque_tok_123',
        verificationUrl: 'https://verify.careid.health/q/appointment/opaque_tok_123',
        isExternalHttpsApproved: true,
      );
      expect(
        approvedSafePass.scannableData,
        equals('https://verify.careid.health/q/appointment/opaque_tok_123'),
      );
    });

    test('PatientAppointment.fromBackendJson hydrates enriched veterinary payload without fake strings', () {
      final apt = PatientAppointment.fromBackendJson(_enrichedVetAppointmentJson());

      expect(apt.id, equals('11111111-1111-1111-1111-111111111111'));
      expect(apt.appointmentNumber, equals('APT-20261128-VET01'));
      expect(apt.displayReference, equals('APT-20261128-VET01'));
      expect(apt.rawStatus, equals('CONFIRMED'));
      expect(apt.effectiveStatusLabel, equals('Confirmed'));
      expect(apt.status, equals(AppointmentStatus.upcoming));
      expect(apt.isVeterinary, isTrue);
      expect(apt.doctor.name, equals('Dr. Emily Thorne, DVM'));
      expect(apt.doctor.clinic, equals('Paws & Claws Veterinary Clinic'));
      expect(apt.facility?.displayAddress, equals('410 Oakridge Blvd, Austin, TX 78704, USA'));
      expect(apt.facility?.earlyCheckInMinutes, equals(15));
      expect(apt.pet?.name, equals('Barnaby'));
      expect(apt.pet?.species, equals('DOG'));
      expect(apt.patientName, equals('Alice Walker'));
      expect(apt.patientId, equals('pat-1'));
      expect(apt.patientCareId, equals('PAT-934587'));
      expect(apt.attachedRecords.length, equals(1));
      expect(apt.attachedRecords.first.title, equals('Rabies Booster Certificate'));
      expect(apt.eligibility?.canCancel, isTrue);
      expect(apt.eligibility?.minNoticeHoursCancel, equals(12));
      expect(apt.qrPass?.scannableData, equals('opaque_tok_vet_9876543210'));
      expect(apt.isHydratedFromBackend, isTrue);
    });

    test('PatientAppointment.fromBackendJson handles minimal current backend payload without inventing defaults', () {
      final minimalJson = {
        'id': '22222222-2222-2222-2222-222222222222',
        'status': 'SCHEDULED',
        'type': 'IN_PERSON',
        'doctor': {
          'id': 'doc-1',
          'firstName': 'John',
          'lastName': 'Smith',
          'specialization': 'General Practice',
        },
      };

      final apt = PatientAppointment.fromBackendJson(minimalJson);

      expect(apt.doctor.name, equals('John Smith'));
      expect(apt.doctor.clinic, isEmpty);
      expect(apt.doctor.address, isEmpty);
      expect(apt.careIdNumber, isEmpty);
      expect(apt.qrPassRef, isEmpty);
      expect(apt.attachedRecords, isEmpty);
      expect(apt.qrPass, isNull);
      expect(apt.appointmentDateStr, isNull);
      // Never invents Mount Sinai, CID #8472-9901, KP-, or DateTime.now() + 3d
      expect(apt.doctor.clinic, isNot(contains('Mount Sinai')));
      expect(apt.careIdNumber, isNot(contains('8472-9901')));
      expect(apt.qrPassRef, isNot(startsWith('KP-')));
      expect(
        apt.appointmentDate,
        equals(DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
      );
    });

    test('PatientAppointment.mapBackendStatus maps all 7 backend enum values accurately', () {
      expect(PatientAppointment.mapBackendStatus('SCHEDULED'), equals(AppointmentStatus.upcoming));
      expect(PatientAppointment.mapBackendStatus('CONFIRMED'), equals(AppointmentStatus.upcoming));
      expect(PatientAppointment.mapBackendStatus('IN_PROGRESS'), equals(AppointmentStatus.upcoming));
      expect(PatientAppointment.mapBackendStatus('RESCHEDULED'), equals(AppointmentStatus.upcoming));
      expect(PatientAppointment.mapBackendStatus('COMPLETED'), equals(AppointmentStatus.completed));
      expect(PatientAppointment.mapBackendStatus('CANCELLED'), equals(AppointmentStatus.cancelled));
      expect(PatientAppointment.mapBackendStatus('NO_SHOW'), equals(AppointmentStatus.cancelled));
    });

    test('PatientAppointment.fromJson derives veterinary practice for petId-only payloads and parses patient.id/gender', () {
      final apt = PatientAppointment.fromJson({
        'id': 'apt-pet-id-only',
        'petId': 'pet-1',
        'clinicalPracticeType': '',
        'doctor': {
          'id': 'doc-vet-1',
          'firstName': 'Emily',
          'lastName': 'Thorne',
        },
        'patient': {
          'id': 'pat-99',
          'fullName': 'Alice Walker',
          'gender': 'Female',
        },
      });

      expect(apt.isVeterinary, isTrue);
      expect(apt.clinicalPracticeType, equals('VETERINARY_MEDICINE'));
      expect(apt.doctor.clinicalPracticeType, equals('VETERINARY_MEDICINE'));
      expect(apt.doctor.category, equals('Veterinary'));
      expect(apt.doctor.isVeterinary, isTrue);
      expect(apt.patientId, equals('pat-99'));
      expect(apt.patientGender, equals('Female'));
    });
  });

  group('AppointmentsService & AppointmentsRepository Hydration', () {
    test('getAppointmentById throws ApiException on backend failure and never returns mock data', () async {
      AppointmentsService.instance.setRequestExecutorForTesting(
        (method, path, {body, queryParams, retryOn401 = true}) async {
          return ApiResponse.error(503, 'Backend service unavailable');
        },
      );

      await expectLater(
        () => AppointmentsService.instance.getAppointmentById('missing-id'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 503)
              .having((e) => e.message, 'message', 'Backend service unavailable'),
        ),
      );

      final repoRes = await AppointmentsRepository.instance.fetchAppointmentById('missing-id');
      expect(repoRes.isSuccess, isFalse);
      expect(repoRes.data, isNull);
      expect(AppointmentsRepository.instance.lastAppointmentsError, equals('Backend service unavailable'));
    });

    test('AppointmentsRepository.getAppointmentById and getDoctorById return null when not found', () {
      AppointmentsRepository.isTestMode = true;
      expect(AppointmentsRepository.instance.getAppointmentById('nonexistent-id'), isNull);
      expect(AppointmentsRepository.instance.getDoctorById('unknown-doctor-id'), isNull);
      AppointmentsRepository.isTestMode = false;
      expect(AppointmentsRepository.instance.getDoctorById('unknown-doctor-id'), isNull);
    });

    test('AppointmentsService.tryFormatTo24Hour rejects empty/unparseable time without 09:00 fallback', () async {
      expect(AppointmentsService.tryFormatTo24Hour(''), isNull);
      expect(AppointmentsService.tryFormatTo24Hour('   '), isNull);
      expect(AppointmentsService.tryFormatTo24Hour('tbd'), isNull);
      expect(AppointmentsService.tryFormatTo24Hour('25:99'), isNull);
      expect(AppointmentsService.tryFormatTo24Hour('09:30 AM'), equals('09:30'));
      expect(AppointmentsService.tryFormatTo24Hour('02:45 PM'), equals('14:45'));
      expect(AppointmentsService.tryFormatTo24Hour('14:15'), equals('14:15'));

      var networkCalled = false;
      AppointmentsService.instance.setRequestExecutorForTesting(
        (method, path, {body, queryParams, retryOn401 = true}) async {
          networkCalled = true;
          return ApiResponse.success(201, {'id': 'should-not-happen'});
        },
      );

      final res = await AppointmentsService.instance.bookAppointment(
        doctorProfileId: 'doc-1',
        appointmentDate: '2026-11-30',
        startTime: '',
      );
      expect(res.isSuccess, isFalse);
      expect(res.statusCode, equals(400));
      expect(networkCalled, isFalse);
    });

    test('bookAppointmentAndFetch calls POST /appointments then GET /appointments/:id', () async {
      final calls = <String>[];
      AppointmentsService.instance.setRequestExecutorForTesting(
        (method, path, {body, queryParams, retryOn401 = true}) async {
          calls.add('$method $path');
          if (method == 'POST' && path == '/appointments') {
            return ApiResponse.success(201, {
              'success': true,
              'statusCode': 201,
              'data': {'id': '11111111-1111-1111-1111-111111111111'},
            });
          }
          if (method == 'GET' && path == '/appointments/11111111-1111-1111-1111-111111111111') {
            return ApiResponse.success(200, {
              'success': true,
              'statusCode': 200,
              'data': _enrichedVetAppointmentJson(),
            });
          }
          return ApiResponse.error(404, 'Unexpected path: $path');
        },
      );

      final res = await AppointmentsRepository.instance.bookAppointmentAndFetch(
        doctorProfileId: 'doc-vet-1',
        appointmentDate: '2026-11-30',
        startTime: '09:30',
        durationMinutes: 30,
        type: 'IN_PERSON',
        petId: 'pet-barnaby-1',
      );

      expect(res.isSuccess, isTrue);
      expect(res.data, isNotNull);
      expect(res.data!.appointmentNumber, equals('APT-20261128-VET01'));
      expect(res.data!.pet?.name, equals('Barnaby'));
      expect(calls, equals([
        'POST /appointments',
        'GET /appointments/11111111-1111-1111-1111-111111111111',
      ]));
    });

    test('cancelAppointment in live mode does NOT mutate cache when API fails', () async {
      AppointmentsService.instance.setRequestExecutorForTesting(
        (method, path, {body, queryParams, retryOn401 = true}) async {
          if (method == 'GET' && path == '/appointments/11111111-1111-1111-1111-111111111111') {
            return ApiResponse.success(200, {'data': _enrichedVetAppointmentJson()});
          }
          if (method == 'PUT' && path.endsWith('/cancel')) {
            return ApiResponse.error(400, 'Cancellation notice period elapsed');
          }
          return ApiResponse.error(404, 'Not found');
        },
      );

      await AppointmentsRepository.instance.fetchAppointmentById('11111111-1111-1111-1111-111111111111');
      final cancelled = await AppointmentsRepository.instance.cancelAppointment(
        '11111111-1111-1111-1111-111111111111',
      );

      expect(cancelled, isFalse);
      expect(
        AppointmentsRepository.instance.lastMutationError,
        equals('Cancellation notice period elapsed'),
      );
      final cached = AppointmentsRepository.instance
          .getAppointmentById('11111111-1111-1111-1111-111111111111');
      expect(cached?.status, equals(AppointmentStatus.upcoming));
    });
  });

  group('ReviewAppointmentPage Widget & Layout Verification', () {
    const longVetDoctor = Doctor(
      id: 'doc-vet-1',
      name: 'Dr. Emily Alexandra Thorne-Whitaker, DVM, DACVIM',
      specialty: 'Veterinary Internal Medicine & Companion Care',
      category: 'Veterinary',
      clinicalPracticeType: 'VETERINARY_MEDICINE',
      clinic: 'Paws & Claws Regional Veterinary Specialty Center',
      address: '410 Oakridge Blvd, Austin, TX 78704',
      avatarAsset: '',
      bio: 'Board certified specialist.',
    );

    const longService = ConsultationOption(
      id: 'svc-vet-1',
      title: 'Veterinary Comprehensive Wellness & Diagnostic Consultation',
      description: 'Complete physical exam and diagnostic screening.',
      duration: '45 min',
      price: r'$85.00',
      iconSvg: 'assets/icons/book_type_in_person.svg',
      durationMinutes: 45,
      priceAmount: 85.0,
      currency: 'USD',
      consultationType: 'IN_PERSON',
      facilityId: 'fac-vet-1',
      facilityName: 'Paws & Claws Regional Veterinary Specialty Center',
    );

    testWidgets('360x780 Redmi 8A layout has zero RenderFlex overflow and zero hardcoded strings', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final overflowErrors = <FlutterErrorDetails>[];
      final originalOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exceptionAsString().contains('RenderFlex overflowed')) {
          overflowErrors.add(details);
        } else {
          originalOnError?.call(details);
        }
      };

      try {
        await tester.pumpWidget(
          MaterialApp(
            home: ReviewAppointmentPage(
              doctor: longVetDoctor,
              consultationType: longService,
              appointmentDate: DateTime(2026, 11, 28),
              timeSlot: '09:30 AM',
              pet: const {
                'id': 'pet-1',
                'name': 'Sir Barnaby Goldenrod Fluffington III',
                'species': 'CANINE_COMPANION',
                'breed': 'Golden Retriever',
                'gender': 'Male',
                'weight': 31.5,
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
      } finally {
        FlutterError.onError = originalOnError;
      }

      expect(overflowErrors, isEmpty);
      expect(find.textContaining('Heart Center'), findsNothing);
      expect(find.textContaining('Suite 400'), findsNothing);
      expect(find.textContaining('8472-9901'), findsNothing);
      expect(find.textContaining('up to 24 hours'), findsNothing);
      expect(find.text('Saturday, November 28, 2026'), findsOneWidget);
      expect(find.text('410 Oakridge Blvd, Austin, TX 78704'), findsOneWidget);
    });

    testWidgets('Live-mode booking failure shows AlertDialog and does NOT navigate to confirmation', (tester) async {
      AppointmentsRepository.isTestMode = false;
      AppointmentsService.instance.setRequestExecutorForTesting(
        (method, path, {body, queryParams, retryOn401 = true}) async {
          return ApiResponse.error(503, 'Database unavailable');
        },
      );

      var navigatedToConfirmation = false;
      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: (settings) {
            if (settings.name == AppRoutes.appointmentConfirmation) {
              navigatedToConfirmation = true;
              return MaterialPageRoute(
                builder: (_) => const Scaffold(body: Text('Confirmation Screen')),
              );
            }
            return null;
          },
          home: ReviewAppointmentPage(
            doctor: longVetDoctor,
            consultationType: longService,
            appointmentDate: DateTime(2026, 11, 30),
            timeSlot: '09:30 AM',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm & Book Appointment'));
      await tester.pumpAndSettle();

      expect(navigatedToConfirmation, isFalse);
      expect(find.text('Booking Failed'), findsOneWidget);
      expect(find.text('Database unavailable'), findsOneWidget);
    });

    testWidgets('Live-mode booking hydrates via GET /appointments/:id before navigating to confirmation', (tester) async {
      AppointmentsRepository.isTestMode = false;
      Object? confirmedRouteArgs;
      AppointmentsService.instance.setRequestExecutorForTesting(
        (method, path, {body, queryParams, retryOn401 = true}) async {
          if (method == 'POST' && path == '/appointments') {
            return ApiResponse.success(201, {
              'data': {'id': '11111111-1111-1111-1111-111111111111'},
            });
          }
          if (method == 'GET' && path == '/appointments/11111111-1111-1111-1111-111111111111') {
            return ApiResponse.success(200, {'data': _enrichedVetAppointmentJson()});
          }
          return ApiResponse.error(404, 'Not found');
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: (settings) {
            if (settings.name == AppRoutes.appointmentConfirmation) {
              confirmedRouteArgs = settings.arguments;
              return MaterialPageRoute(
                builder: (_) => const Scaffold(body: Text('Confirmation Screen')),
              );
            }
            return null;
          },
          home: ReviewAppointmentPage(
            doctor: longVetDoctor,
            consultationType: longService,
            appointmentDate: DateTime(2026, 11, 30),
            timeSlot: '09:30 AM',
            pet: const {
              'id': 'pet-barnaby-1',
              'name': 'Barnaby',
              'species': 'DOG',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm & Book Appointment'));
      await tester.pumpAndSettle();

      expect(find.text('Confirmation Screen'), findsOneWidget);
      expect(confirmedRouteArgs, isA<Map>());
      final argsMap = confirmedRouteArgs as Map;
      final hydratedApt = argsMap['appointment'] as PatientAppointment;
      expect(hydratedApt.appointmentNumber, equals('APT-20261128-VET01'));
      expect(hydratedApt.facility?.name, equals('Paws & Claws Veterinary Clinic'));
      expect(hydratedApt.pet?.name, equals('Barnaby'));
    });

    testWidgets('360x760 Redmi 8A layout at TextScaler.linear(1.3) has zero RenderFlex overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final overflowErrors = <FlutterErrorDetails>[];
      final originalOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exceptionAsString().contains('RenderFlex overflowed')) {
          overflowErrors.add(details);
        } else {
          originalOnError?.call(details);
        }
      };

      try {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 760),
                textScaler: TextScaler.linear(1.3),
              ),
              child: ReviewAppointmentPage(
                doctor: longVetDoctor,
                consultationType: longService,
                appointmentDate: DateTime(2026, 11, 28),
                timeSlot: '09:30 AM',
                pet: const {
                  'id': 'pet-1',
                  'name': 'Barnaby',
                  'species': 'DOG',
                  'breed': 'Golden Retriever',
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      } finally {
        FlutterError.onError = originalOnError;
      }

      expect(overflowErrors, isEmpty);
    });

    testWidgets('Live-mode thrown exception recovers _isBooking and shows Booking Failed dialog', (tester) async {
      AppointmentsRepository.isTestMode = false;
      AppointmentsService.instance.setRequestExecutorForTesting(
        (method, path, {body, queryParams, retryOn401 = true}) async {
          throw Exception('Socket connection reset');
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ReviewAppointmentPage(
            doctor: longVetDoctor,
            consultationType: longService,
            appointmentDate: DateTime(2026, 11, 30),
            timeSlot: '09:30 AM',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm & Book Appointment'));
      await tester.pumpAndSettle();

      expect(find.text('Booking Failed'), findsOneWidget);
      expect(find.textContaining('Socket connection reset'), findsOneWidget);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Confirm button is restored (not stuck on CircularProgressIndicator)
      expect(find.text('Confirm & Book Appointment'), findsOneWidget);
    });

    testWidgets('Empty timeSlot shows validation dialog without calling backend', (tester) async {
      AppointmentsRepository.isTestMode = false;
      var backendCalled = false;
      AppointmentsService.instance.setRequestExecutorForTesting(
        (method, path, {body, queryParams, retryOn401 = true}) async {
          backendCalled = true;
          return ApiResponse.success(201, {'id': 'x'});
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ReviewAppointmentPage(
            doctor: longVetDoctor,
            consultationType: longService,
            appointmentDate: DateTime(2026, 11, 30),
            timeSlot: '',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm & Book Appointment'));
      await tester.pumpAndSettle();

      expect(backendCalled, isFalse);
      expect(find.text('Booking Failed'), findsOneWidget);
      expect(find.textContaining('valid appointment time slot'), findsOneWidget);
    });

    testWidgets('Direct constructor uses doctor facilityInfo timezone and accepts Map<dynamic, dynamic> route args', (tester) async {
      const chicagoDoctor = Doctor(
        id: 'doc-chi',
        name: 'Dr. Chicago',
        specialty: 'Veterinary Medicine',
        category: 'Veterinary',
        clinic: 'Lakefront Clinic',
        address: 'Chicago, IL',
        avatarAsset: '',
        bio: '',
        facilityInfo: FacilityInfo(
          id: 'fac-chi',
          name: 'Lakefront Clinic',
          timezone: 'America/Chicago',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ReviewAppointmentPage(
            doctor: chicagoDoctor,
            consultationType: longService,
            appointmentDate: DateTime(2026, 11, 30),
            timeSlot: '09:30 AM',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('America/Chicago (CST)'), findsOneWidget);

      // Also verify Map<dynamic, dynamic> route arguments are accepted via Navigator.pushNamed
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          onGenerateRoute: (settings) {
            if (settings.name == '/review') {
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => const ReviewAppointmentPage(),
              );
            }
            return null;
          },
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(ctx).pushNamed(
                  '/review',
                  arguments: <dynamic, dynamic>{
                    'doctor': chicagoDoctor,
                    'consultationType': longService,
                    'appointmentDate': DateTime(2026, 11, 30),
                    'timeSlot': '09:30 AM',
                    'timezone': 'Asia/Kolkata',
                  },
                ),
                child: const Text('Go Review'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Go Review'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Asia/Kolkata (IST)'), findsOneWidget);
    });
  });
}
