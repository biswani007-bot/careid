import 'package:flutter/foundation.dart';

class ApiConstants {
  static const String localBackendUrl = 'http://127.0.0.1:3001/api/v1';
  static const String lanBackendUrl = String.fromEnvironment(
    'LAN_BACKEND_URL',
    defaultValue: '',
  );
  static const String emulatorBackendUrl = 'http://10.0.2.2:3001/api/v1';
  static const String hostedBackendUrl = 'https://careapi.vnvision.in/api/v1';

  static const bool _explicitLocal = bool.fromEnvironment('USE_LOCAL_BACKEND', defaultValue: false);
  static const bool _explicitHosted = bool.fromEnvironment('USE_HOSTED_BACKEND', defaultValue: false);

  static String _activeLocalUrl = localBackendUrl;

  static bool _isLocalHostUri(Uri? uri) {
    final host = uri?.host.toLowerCase() ?? '';
    return host == 'localhost' || host == '127.0.0.1' || host == '10.0.2.2';
  }

  static bool get isUsingLocalBackend {
    if (kReleaseMode && !_explicitLocal) return false;
    const String custom = String.fromEnvironment('API_BASE_URL');
    if (custom.isNotEmpty) {
      return _isLocalHostUri(Uri.tryParse(custom));
    }
    if (_explicitHosted) return false;
    return _explicitLocal || kDebugMode;
  }

  static String get baseUrl {
    const String custom = String.fromEnvironment('API_BASE_URL');
    if (custom.isNotEmpty) {
      final parsed = Uri.tryParse(custom);
      if (kReleaseMode && !_explicitLocal) {
        if (parsed == null || parsed.scheme.toLowerCase() != 'https' || _isLocalHostUri(parsed)) {
          return hostedBackendUrl;
        }
        return custom;
      }
      if (isUsingLocalBackend && _activeLocalUrl != localBackendUrl) {
        return _activeLocalUrl;
      }
      return custom;
    }
    if (kReleaseMode || _explicitHosted) return hostedBackendUrl;
    if (_explicitLocal || kDebugMode) return _activeLocalUrl;
    return hostedBackendUrl;
  }

  static bool switchToNextLocalFallback([String? failedBaseUrl]) {
    if (!isUsingLocalBackend) return false;
    const String custom = String.fromEnvironment('API_BASE_URL');
    if (custom.isNotEmpty) return false;
    if (failedBaseUrl != null && _activeLocalUrl != failedBaseUrl) {
      // Another parallel request already switched away from failedBaseUrl.
      return true;
    }
    final candidates = <String>[
      localBackendUrl,
      if (lanBackendUrl.isNotEmpty) lanBackendUrl,
      emulatorBackendUrl,
    ];
    if (candidates.length < 2) return false;
    final idx = candidates.indexOf(_activeLocalUrl);
    final nextIdx = (idx + 1) % candidates.length;
    _activeLocalUrl = candidates[nextIdx];
    debugPrint('[DoctorApiConstants] Switched local backend URL to $_activeLocalUrl');
    return true;
  }

  static void resetToPrimaryLocal() {
    if (_activeLocalUrl != localBackendUrl) {
      _activeLocalUrl = localBackendUrl;
      debugPrint('[DoctorApiConstants] Reset local backend URL to $_activeLocalUrl');
    }
  }

  // 01. Environment & Health
  static const String health = '/health';
  static const String ready = '/ready';
  static const String live = '/live';

  // 02. Authentication & OTP
  static const String otpRequest = '/auth/otp/request';
  static const String otpVerify = '/auth/otp/verify';
  static const String otpResend = '/auth/otp/resend';
  static const String doctorEmailOtpRequest = '/auth/doctor/email-otp/request';
  static const String doctorEmailOtpVerify = '/auth/doctor/email-otp/verify';
  static const String doctorEmailOtpResend = '/auth/doctor/email-otp/resend';
  static const String tokenRefresh = '/auth/token/refresh';
  static const String logout = '/auth/logout';
  static const String logoutAll = '/auth/logout-all';

  // 03. User Profile & Account
  static const String authMe = '/auth/me';
  static const String authSessions = '/auth/sessions';
  static const String authRoles = '/auth/roles';
  static const String authPermissions = '/auth/permissions';

  // 05. Doctor Portal
  static const String doctors = '/doctors';
  static const String doctorsMe = '/doctors/me';
  static const String doctorsMeProfessionalCredentials = '/doctors/me/professional-credentials';
  static const String doctorsMeConsultationServices = '/doctors/me/consultation-services';
  static String doctorConsultationServiceById(String serviceId) => '/doctors/me/consultation-services/$serviceId';
  static String doctorConsultationServiceStatus(String serviceId) => '/doctors/me/consultation-services/$serviceId/status';
  static String scheduleSlots(String scheduleId) => '/schedules/$scheduleId/slots';
  static String scheduleDoctorAvailability(String doctorProfileId) =>
      '/schedules/doctor/$doctorProfileId/availability';
  static const String schedulesMeSlots = '/schedules/me/slots';
  static String scheduleMeSlotById(String slotId) => '/schedules/me/slots/$slotId';
  static const String doctorsSearch = '/doctors/search';
  static const String doctorsStatistics = '/doctors/statistics';

  static String doctorById(String id) => '/doctors/$id';
  static String doctorPhoto(String id) => '/doctors/$id/photo';
  static String doctorSlots(String id) => '/doctors/$id/slots';
  static String doctorDocuments(String id) => '/doctors/$id/documents';
  static String doctorDocumentUpload(String id) => '/doctors/$id/documents/upload';
  static String doctorDocumentById(String id, String docId) =>
      '/doctors/$id/documents/$docId';
  static String doctorDocumentFile(String id, String docId, {bool download = false}) =>
      '/doctors/$id/documents/$docId/file${download ? '?download=1' : ''}';
  static String doctorCredentialUpdateRequest(String id) =>
      '/doctors/$id/credential-update-request';
  static String selfRegisterDocumentUpload(String id) =>
      '/doctors/self-register/$id/documents/upload';
  static String selfRegisterDocumentById(String id, String docId) =>
      '/doctors/self-register/$id/documents/$docId';
  static String selfRegisterPhoto(String id) =>
      '/doctors/self-register/$id/photo';
  static String doctorHistory(String id) => '/doctors/$id/history';

  // Doctor - Patient Clinical Records & Encounters
  static String doctorPatientMedicalRecords(String patientProfileId) =>
      '/doctors/patients/$patientProfileId/medical-records';
  static String doctorPatientTimeline(String patientProfileId) =>
      '/doctors/patients/$patientProfileId/medical-records/timeline';
  static String doctorPatientEncounters(String patientProfileId) =>
      '/doctors/patients/$patientProfileId/encounters';
  static String doctorPatientRecordById(String patientProfileId, String recordId) =>
      '/doctors/patients/$patientProfileId/medical-records/$recordId';

  // 07. Health Cards
  static const String healthCards = '/health-cards';
  static const String healthCardsSearch = '/health-cards/search';
  static const String healthCardsVerifyQr = '/health-cards/verify-qr';
  static String healthCardById(String id) => '/health-cards/$id';

  // 08. Medical Records (General)
  static const String medicalRecords = '/medical-records';
  static const String medicalRecordsTimeline = '/medical-records/timeline';
  static const String medicalRecordsSearch = '/medical-records/search';
  static String medicalRecordById(String id) => '/medical-records/$id';
  static String medicalRecordArchive(String id) => '/medical-records/$id/archive';
  static String medicalRecordRestore(String id) => '/medical-records/$id/restore';
  static String medicalRecordAttachments(String id) => '/medical-records/$id/attachments';
  static String medicalRecordAddenda(String id) => '/medical-records/$id/addenda';

  // 09. Facilities & Branches
  static const String facilities = '/facilities';
  static const String facilitiesSearch = '/facilities/search';
  static const String facilitiesStatistics = '/facilities/statistics';
  static String facilityById(String id) => '/facilities/$id';
  static String facilityDepartments(String id) => '/facilities/$id/departments';
  static String facilityPricingRules(String id) => '/facilities/$id/pricing-rules';
  static String facilityProcedurePrice(String id, String code) => '/facilities/$id/procedures/$code/price';

  // 10. Appointments & Schedules
  static const String appointments = '/appointments';
  static const String appointmentHolds = '/appointments/holds';
  static const String appointmentsQrVerify = '/appointments/qr/verify';
  static const String doctorMyAppointments = '/appointments/doctor/my-appointments';
  static const String doctorAppointmentsMe = '/appointments/doctor/me';
  static const String schedules = '/schedules';
  static const String schedulesStatistics = '/schedules/statistics';
  static String appointmentById(String id) => '/appointments/$id';
  static String appointmentStartVisit(String id) => '/appointments/$id/start-visit';
  static String rescheduleAppointment(String id) => '/appointments/$id/reschedule';
  static String cancelAppointment(String id) => '/appointments/$id/cancel';
  static String appointmentStatus(String id) => '/appointments/$id/status';

  // 11. Referrals & Care Coordination
  static const String referrals = '/referrals';
  static const String myIncomingReferrals = '/referrals/my-incoming';
  static const String myOutgoingReferrals = '/referrals/my-outgoing';
  static const String referralsDashboardStats = '/referrals/dashboard/stats';
  static String referralById(String id) => '/referrals/$id';
  static String referralTriage(String id) => '/referrals/$id/triage';
  static String referralStatus(String id) => '/referrals/$id/status';
  static String referralNotes(String id) => '/referrals/$id/notes';
  static String referralAttachments(String id) => '/referrals/$id/attachments';
  static String referralHistory(String id) => '/referrals/$id/history';

  // 14. Notifications & Alerts
  static const String notifications = '/notifications';
  static const String notificationPreferences = '/notifications/preferences';
  static const String notificationDashboardStats = '/notifications/dashboard/stats';
  static const String notificationsUnreadCount = '/notifications/unread-count';
  static const String notificationsReadAll = '/notifications/read-all';
  static String notificationMarkRead(String id) => '/notifications/$id/read';

  // 15. OCR & Document Verification
  static const String ocrDashboard = '/ocr/dashboard';
  static const String ocrStatistics = '/ocr/statistics';
  static const String ocrJobs = '/ocr/jobs';
  static String ocrJobById(String id) => '/ocr/jobs/$id';
  static String ocrJobFields(String id) => '/ocr/jobs/$id/fields';
  static String ocrJobText(String id) => '/ocr/jobs/$id/text';
  static String ocrJobJson(String id) => '/ocr/jobs/$id/json';
  static String ocrJobReview(String jobId) => '/ocr/review/$jobId';

  // 16. Attachments
  static const String attachments = '/attachments';
  static String attachmentById(String id) => '/attachments/$id';
  static String attachmentDownloadUrl(String id) => '/attachments/$id/download-url';
  static String attachmentRestore(String id) => '/attachments/$id/restore';
  static String attachmentVersions(String id) => '/attachments/$id/versions';

  // 17. Phase 3 Specialized Clinical Modules (Spec / Integration Contracts)
  static const String dentalRecords = '/dental-records';
  static String dentalRecordById(String id) => '/dental-records/$id';
  static String patientDentalRecords(String patientId) => '/patients/$patientId/dental-records';

  static const String visionRecords = '/vision-records';
  static String visionRecordById(String id) => '/vision-records/$id';
  static String patientVisionRecords(String patientId) => '/patients/$patientId/vision-records';

  static const String laboratoryReports = '/laboratory-reports';
  static String laboratoryReportById(String id) => '/laboratory-reports/$id';
  static String patientLaboratoryReports(String patientId) => '/patients/$patientId/laboratory-reports';

  static const String prescriptions = '/prescriptions';
  static const String prescriptionCheckInteractions = '/prescriptions/check-interactions';
  static String prescriptionById(String id) => '/prescriptions/$id';
  static String prescriptionExportPdf(String id) => '/prescriptions/$id/export?format=PDF';
  static String prescriptionSendToPatient(String id) => '/prescriptions/$id/send-to-patient';
  static String prescriptionSaveToRecords(String id) => '/prescriptions/$id/save-to-records';
  static String prescriptionFinalize(String id) => '/prescriptions/$id/finalize';

  static const String messagingConversations = '/conversations';
  static String messagingConversationMessages(String conversationId) => '/conversations/$conversationId/messages';
  static String messagingConversationRead(String conversationId) => '/conversations/$conversationId/read';
  static const String messagingUnreadCount = '/conversations/unread-count';
  static String messagingSendMessage(String conversationId) => '/conversations/$conversationId/messages';

  static const String recordShares = '/medical-records/shares';
  static String recordShareRevoke(String shareId) => '/medical-records/shares/$shareId/revoke';

  // 22. Enterprise QR Subsystem
  static const String qr = '/qr';
  static const String qrVerify = '/qr/verify';
  static const String qrSearch = '/qr/search';
  static const String qrStatistics = '/qr/statistics';

  // 25. Support Tickets
  static const String supportTickets = '/support/tickets';
  static String supportTicketById(String id) => '/support/tickets/$id';

  // 26. Pet Health Records
  static const String pets = '/pets';
  static const String doctorPetsDirectory = '/doctors/pets/directory';
  static const String doctorPetAppointments = '/doctors/pets/appointments';
  static const String doctorPetOwners = '/doctors/pets/owners';
  static String petById(String id) => '/pets/$id';
  static String doctorPetById(String petId) => '/doctors/pets/$petId';
  static String doctorPetRecords(String petId) => '/doctors/pets/$petId/records';
  static String doctorPetVaccinations(String petId) => '/doctors/pets/$petId/vaccinations';
  static String doctorPetDocuments(String petId) => '/doctors/pets/$petId/documents';
  static String doctorPetTimeline(String petId) => '/doctors/pets/$petId/timeline';

  // 28. Treatment Offers (Doctor Subsystem)
  static const String doctorTreatmentOffers = '/doctors/treatment-offers';
  static String doctorTreatmentOfferById(String id) => '/doctors/treatment-offers/$id';
  static String doctorTreatmentOfferDispatch(String id) => '/doctors/treatment-offers/$id/dispatch';
  static String doctorTreatmentOfferStatus(String id) => '/doctors/treatment-offers/$id/status';
  static String doctorTreatmentOfferCancel(String id) => '/doctors/treatment-offers/$id/cancel';
  static String doctorTreatmentOfferFinancing(String id) => '/doctors/treatment-offers/$id/financing';
  static String doctorTreatmentOfferAttest(String id) => '/doctors/treatment-offers/$id/attest';
  static String doctorTreatmentOfferClinicalReview(String id) => '/doctors/treatment-offers/$id/clinical-review';
  static String doctorTreatmentOfferHandoff(String id) => '/doctors/treatment-offers/$id/handoff';
  static String doctorTreatmentOfferClearance(String id) => '/doctors/treatment-offers/$id/clearance';
  static String doctorTreatmentOfferAppointments(String id) => '/doctors/treatment-offers/$id/appointments';
  static String doctorTreatmentOfferPdf(String id) => '/doctors/treatment-offers/$id/pdf';

  // 28b. Financing
  static const String financingOptions = '/financing/options';
  static const String financingPackages = '/financing/packages';

  // Doctor Patients
  static const String doctorPatients = '/doctors/patients';
  static String doctorPatientById(String id) => '/doctors/patients/$id';
  static String doctorPatientVitals(String id) => '/doctors/patients/$id/vitals';
  static String doctorPatientPrescriptions(String id) => '/doctors/patients/$id/prescriptions';
  static String doctorPatientLabResults(String id) => '/doctors/patients/$id/lab-results';
  static String doctorPatientAdmissions(String id) => '/doctors/patients/$id/admissions';
  static String patientInsuranceCards(String patientId) => '/patients/$patientId/insurance-cards';

  // Doctor Family Clinical Subjects
  static String doctorFamilyClinicalSubjectProfile(String familyMemberId) =>
      '/doctors/clinical-subjects/family/$familyMemberId/profile';
  static String doctorFamilyClinicalSubjectMedicalRecords(String familyMemberId) =>
      '/doctors/clinical-subjects/family/$familyMemberId/medical-records';
  static String doctorFamilyClinicalSubjectVitals(String familyMemberId) =>
      '/doctors/clinical-subjects/family/$familyMemberId/vitals';
  static String doctorFamilyClinicalSubjectPrescriptions(String familyMemberId) =>
      '/doctors/clinical-subjects/family/$familyMemberId/prescriptions';

  // 28. CPT & Procedure Catalogue
  static const String cpt = '/cpt';
  static const String cptSearch = '/cpt/search';
  static String cptByCode(String code) => '/cpt/$code';

  // 29. Cath Lab & Interventional Cardiology
  static String appointmentReadiness(String id) => '/appointments/$id/readiness';
  static String appointmentCathLabChecklist(String id) => '/appointments/$id/cath-lab-checklist';
  static String cathLabTimeOut(String id) => '/appointments/$id/time-out';
  static String cathLabSafetyHold(String id) => '/appointments/$id/safety-hold';
}

