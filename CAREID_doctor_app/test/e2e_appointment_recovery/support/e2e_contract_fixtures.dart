import 'package:intl/intl.dart';

/// Canonical contract payloads matching `PROJECT.md § Interface Contracts`
/// plus local-timezone expectation helpers using `intl`.
class E2eContractFixtures {
  static String formatLocalDate(String utcIso) {
    final local = DateTime.parse(utcIso).toLocal();
    return DateFormat('EEE, MMM d, yyyy').format(local);
  }

  static String formatLocalTimeRange(String startUtcIso, String? endUtcIso) {
    final start = DateTime.parse(startUtcIso).toLocal();
    final startStr = DateFormat('hh:mm a').format(start);
    if (endUtcIso == null || endUtcIso.isEmpty) {
      return startStr;
    }
    final end = DateTime.parse(endUtcIso).toLocal();
    final endStr = DateFormat('hh:mm a').format(end);
    return '$startStr – $endStr';
  }

  static Map<String, dynamic> directAppointmentPayload({
    String id = 'appt-e2e-direct-001',
    String appointmentNumber = 'APT-E2E-301',
    String status = 'SCHEDULED',
    String startAtUtc = '2026-12-15T19:00:00.000Z',
    String? endAtUtc = '2026-12-15T19:30:00.000Z',
    int? durationMinutes = 30,
    String appointmentType = 'IN_PERSON',
    String? reasonForVisit = 'Intermittent palpitations for 4 days',
    String? notes = 'Patient prefers morning',
    String? facilityName = 'E2E Metro Clinic',
    String? streetAddress = '742 Evergreen St',
    String? city = 'Austin',
    String? state = 'TX',
    String? postalCode = '78701',
    String? roomNumber = 'Room E2E-204',
    String patientId = 'pat-e2e-001',
    String patientFullName = 'Elena Vance',
    String? photoUrl = '/api/v1/patients/photo/file/p1_e2e.png',
    String? emergencyPhone = '+12125550199',
    String? emergencyName = 'Liam Vance',
    String? emergencyRelation = 'Brother',
    String? insuranceProvider = 'Aetna E2E Gold',
    List<Map<String, dynamic>>? clinicalAlerts,
    List<Map<String, dynamic>>? vaultRecords,
  }) {
    final alerts = clinicalAlerts ??
        [
          {
            'category': 'ALLERGY',
            'severity': 'HIGH',
            'label': 'Latex',
            'source': 'Patient Profile',
          },
        ];
    final records = vaultRecords ??
        [
          {
            'id': 'rec-e2e-001',
            'title': 'E2E Echo Report',
            'recordType': 'CARDIOLOGY',
            'recordedAt': '2026-11-10T10:00:00.000Z',
            'summary': 'Normal ejection fraction',
            'attachmentCount': 1,
          },
          {
            'id': 'rec-e2e-002',
            'title': 'E2E Holter Monitor',
            'recordType': 'CARDIOLOGY',
            'recordedAt': '2026-11-12T10:00:00.000Z',
            'summary': 'Sinus rhythm',
            'attachmentCount': 1,
          },
        ];

    return {
      'id': id,
      'appointmentNumber': appointmentNumber,
      'status': status,
      'appointmentType': appointmentType,
      'appointmentDate': startAtUtc.substring(0, 10),
      'startTime': '14:00',
      'endTime': endAtUtc != null ? '14:30' : null,
      'startAtUtc': startAtUtc,
      'endAtUtc': endAtUtc,
      'timezone': 'America/New_York',
      'durationMinutes': durationMinutes,
      'reasonForVisit': reasonForVisit,
      'notes': notes,
      'bookedServiceName': 'E2E Cardiac Consult',
      'cancellationReason': null,
      'cancelledAt': null,
      'bookingSource': 'DIRECT',
      'referral': null,
      'facility': facilityName == null
          ? null
          : {
              'id': 'fac-e2e-001',
              'name': facilityName,
              'streetAddress': streetAddress,
              'city': city,
              'state': state,
              'postalCode': postalCode,
              'country': 'US',
              'phone': '+16505559990',
              'timezone': 'America/New_York',
            },
      'facilityRoom': roomNumber == null
          ? null
          : {
              'id': 'room-e2e-204',
              'roomNumber': roomNumber,
              'floor': '2',
              'wing': 'East',
              'roomType': 'CONSULTATION',
            },
      'isVirtual': appointmentType == 'VIDEO' || appointmentType == 'TELECONSULTATION',
      'patient': {
        'id': patientId,
        'userId': 'user-$patientId',
        'mrn': 'CARE-E2E-771',
        'firstName': patientFullName.split(' ').first,
        'lastName': patientFullName.split(' ').last,
        'fullName': patientFullName,
        'dateOfBirth': '1985-04-12',
        'age': 41,
        'gender': 'FEMALE',
        'bloodGroup': 'A_POSITIVE',
        'photoUrl': photoUrl,
        'emergencyContact': emergencyName == null
            ? null
            : {
                'name': emergencyName,
                'relationship': emergencyRelation,
                'phone': emergencyPhone,
              },
        'insuranceSummary': insuranceProvider == null
            ? null
            : {
                'hasActiveInsurance': true,
                'providerName': insuranceProvider,
                'policyNumberMasked': '••••8811',
                'verificationStatus': 'VERIFIED',
              },
      },
      'clinicalAlerts': alerts,
      'preAuthorizedVaultRecords': {
        'authorized': records.isNotEmpty,
        'sharedCount': records.length,
        'records': records,
      },
    };
  }

  static Map<String, dynamic> referredAppointmentPayload({
    String id = 'appt-e2e-ref-002',
    String appointmentNumber = 'APT-E2E-402',
    String referralId = 'ref-e2e-102',
    String referralNumber = 'REF-E2E-102',
    String? referringDoctorName = 'Dr. E2E Referrer',
    String? referringDoctorSpec = 'Neurology',
    int durationMinutes = 40,
    List<Map<String, dynamic>>? attachments,
  }) {
    final base = directAppointmentPayload(
      id: id,
      appointmentNumber: appointmentNumber,
      durationMinutes: durationMinutes,
      patientId: 'pat-e2e-002',
      patientFullName: 'Kiran Patel',
      photoUrl: null,
      emergencyName: null,
      emergencyPhone: null,
      emergencyRelation: null,
      insuranceProvider: null,
      clinicalAlerts: [],
      vaultRecords: [],
    );
    base['bookingSource'] = 'REFERRAL';
    base['referral'] = {
      'id': referralId,
      'referralNumber': referralNumber,
      'status': 'PENDING',
      'urgency': 'URGENT',
      'reasonForReferral': 'Syncope neurology evaluation',
      'specialtyRequired': 'Cardiology',
      'createdAt': '2026-12-01T10:00:00.000Z',
      'returnedAt': null,
      'returnReason': null,
      'referringDoctor': referringDoctorName == null
          ? null
          : {
              'id': 'doc-e2e-ref-002',
              'fullName': referringDoctorName,
              'primarySpecialization': referringDoctorSpec,
            },
      'attachments': attachments ??
          [
            {
              'id': 'att-e2e-001',
              'fileName': 'ecg_e2e.pdf',
              'fileType': 'REFERRAL_ATTACHMENT',
              'mimeType': 'application/pdf',
            },
          ],
    };
    return base;
  }

  static Map<String, dynamic> legacyUnknownAppointmentPayload({
    String id = 'appt-e2e-leg-003',
  }) {
    final base = directAppointmentPayload(
      id: id,
      appointmentNumber: 'APT-E2E-LEG',
      endAtUtc: null,
      durationMinutes: null,
      reasonForVisit: null,
      notes: null,
      facilityName: null,
      roomNumber: null,
      patientId: 'pat-e2e-003',
      patientFullName: 'Marcus Rivera',
      photoUrl: null,
      emergencyName: null,
      emergencyPhone: null,
      insuranceProvider: null,
      clinicalAlerts: [],
      vaultRecords: [],
    );
    base['bookingSource'] = 'LEGACY_UNKNOWN';
    return base;
  }

  static Map<String, dynamic> virtualAppointmentPayload({
    String id = 'appt-e2e-vid-004',
    int durationMinutes = 25,
  }) {
    return directAppointmentPayload(
      id: id,
      appointmentNumber: 'APT-E2E-VID',
      appointmentType: 'VIDEO',
      durationMinutes: durationMinutes,
      facilityName: null,
      roomNumber: null,
    );
  }
}
