import 'dart:async';
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/routes/app_routes.dart';
import 'core/services/fcm_service.dart';
import 'core/services/session_service.dart';
import 'core/widgets/vet_route_guard.dart';
import 'core/theme/app_theme.dart';
import 'data/models/clinical_models.dart';
import 'data/services/careid_api_services.dart';

// Auth & Onboarding
import 'features/auth/splash_screen.dart';
import 'features/auth/start_screen.dart';
import 'features/auth/doctor_login_screen.dart';
import 'features/auth/otp_verification_screen.dart';
import 'features/auth/biometric_setup_screen.dart';
import 'features/auth/verification_success_screen.dart';
import 'features/auth/doctor_auth_error_screen.dart';
import 'features/auth/doctor_registration_screen.dart';
import 'features/auth/pending_approval_screen.dart';

// Dashboard
import 'features/dashboard/doctor_dashboard_screen.dart';
import 'features/veterinary/veterinary_home_screen.dart';

// QR Scanning & Verification
import 'features/qr_scan/camera_permission_screen.dart';
import 'features/qr_scan/live_qr_scanner_screen.dart';
import 'features/qr_scan/qr_processing_screen.dart';
import 'features/qr_scan/qr_verification_success_screen.dart';
import 'features/qr_scan/qr_error_screen.dart';
import 'features/qr_scan/scan_history_screen.dart';
import 'features/qr_scan/access_denied_screen.dart';

// Patients
import 'features/patients/patient_directory_screen.dart';
import 'features/patients/patient_summary_screen.dart';
import 'features/patients/patient_search_screen.dart';
import 'features/patients/patient_profile_screen.dart';

// Medical Records & Vault
import 'features/medical_records/medical_records_timeline_screen.dart';
import 'features/medical_records/medical_record_details_screen.dart';
import 'features/medical_records/medical_document_viewer_screen.dart';
import 'features/medical_records/laboratory_results_screen.dart';
import 'features/medical_records/dental_records_screen.dart';
import 'features/medical_records/vision_records_screen.dart';
import 'features/medical_records/pet_records_screen.dart';
import 'features/medical_records/add_addendum_screen.dart';

// OCR & Upload Center
import 'features/ocr_upload/upload_center_screen.dart';
import 'features/ocr_upload/ocr_processing_screen.dart';
import 'features/ocr_upload/ocr_review_screen.dart';
import 'features/ocr_upload/report_upload_success_screen.dart';

// Referrals
import 'features/referrals/referral_dashboard_screen.dart';
import 'features/referrals/create_referral_screen.dart';
import 'features/referrals/referral_details_screen.dart';
import 'features/referrals/referral_success_screen.dart';
import 'features/referrals/incoming_referral_screen.dart';

// Prescriptions
import 'features/prescriptions/prescription_builder_screen.dart';
import 'features/prescriptions/drug_interaction_review_screen.dart';
import 'features/prescriptions/prescription_preview_screen.dart';
import 'features/prescriptions/prescription_history_screen.dart';

// Appointments & Scheduling
import 'features/appointments/appointments_overview_screen.dart';
import 'features/appointments/appointment_details_screen.dart';
import 'features/appointments/reschedule_appointment_screen.dart';
import 'features/appointments/select_new_slot_screen.dart';
import 'features/appointments/review_reschedule_screen.dart';
import 'features/appointments/reschedule_success_screen.dart';
import 'features/appointments/cancel_appointment_screen.dart';
import 'features/appointments/cancellation_confirmation_screen.dart';
import 'features/appointments/appointment_cancelled_screen.dart';

// Notifications & Messages
import 'features/notifications_messages/doctor_notification_center_screen.dart';
import 'features/notifications_messages/patient_messages_screen.dart';

// Treatment Offers
import 'features/treatment_offers/screens/doctor_treatment_offers_screen.dart';
import 'features/treatment_offers/screens/doctor_cash_discount_requests_screen.dart';
import 'features/treatment_offers/screens/doctor_accepted_offers_screen.dart';
import 'features/treatment_offers/screens/doctor_treatment_offer_create_screen.dart';
import 'features/treatment_offers/screens/doctor_treatment_offer_detail_screen.dart';
import 'features/treatment_offers/screens/doctor_clinical_handoff_screen.dart';
import 'features/treatment_offers/screens/doctor_offer_clearance_screen.dart';
import 'features/treatment_offers/screens/doctor_procedure_availability_screen.dart';
import 'features/treatment_offers/screens/doctor_procedure_booking_confirm_screen.dart';
import 'features/treatment_offers/screens/doctor_offer_status_history_screen.dart';

// Profile & Settings
import 'features/profile_settings/doctor_profile_screen.dart';
import 'features/profile_settings/doctor_settings_hub_screen.dart';
import 'features/profile_settings/consultation_services_screen.dart';
import 'features/profile_settings/schedule_slots_screen.dart';
import 'features/profile_settings/notification_preferences_screen.dart';
import 'features/profile_settings/support_app_info_screen.dart';
import 'features/profile_settings/security_privacy_screen.dart';
import 'features/profile_settings/professional_credentials_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SessionService().init();
  unawaited(FcmService.instance.initialize());
  runApp(const CareIdDoctorApp());
}

class CareIdDoctorApp extends StatefulWidget {
  const CareIdDoctorApp({super.key});

  @override
  State<CareIdDoctorApp> createState() => _CareIdDoctorAppState();
}

class _CareIdDoctorAppState extends State<CareIdDoctorApp> {
  static const MethodChannel _navChannel =
      MethodChannel('com.careid.doctor/navigation');

  StreamSubscription<RemoteMessage>? _fcmOpenedSub;
  StreamSubscription<RemoteMessage>? _fcmForegroundSub;

  @override
  void initState() {
    super.initState();
    _initFcmDeepLinks();
    _navChannel.setMethodCallHandler((call) async {
      if (call.method == 'navigate') {
        final route = call.arguments?['route'] as String?;
        final rawArgs = call.arguments?['args'];
        dynamic parsedArgs = rawArgs;
        if (rawArgs is String && rawArgs.trim().startsWith('{')) {
          try {
            parsedArgs = jsonDecode(rawArgs);
          } catch (_) {}
        }
        if (route != null && route.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            AppRoutes.navigatorKey.currentState?.pushNamed(
              route,
              arguments: parsedArgs,
            );
          });
        }
      }
    });
  }

  void _initFcmDeepLinks() {
    _fcmOpenedSub = FcmService.instance.onMessageOpenedApp.listen((message) {
      _handleFcmNavigation(message);
    });

    _fcmForegroundSub = FcmService.instance.onForegroundMessage.listen((message) {
      NotificationService().getUnreadCount();
      final cashDiscountId = _extractCashDiscountRequestId(message.data);
      final offerId = _extractTreatmentOfferId(message.data);
      if (cashDiscountId != null || offerId != null) {
        final ctx = AppRoutes.navigatorKey.currentContext;
        if (ctx != null && ctx.mounted) {
          final title = message.notification?.title ?? 'CareID Update';
          final body = message.notification?.body ?? 'Tap to view request details.';
          ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
            SnackBar(
              content: Text('$title: $body'),
              action: SnackBarAction(
                label: 'View',
                onPressed: () => _handleFcmNavigation(message),
              ),
            ),
          );
        }
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final initialMessage = FcmService.instance.consumeInitialMessage();
      if (initialMessage != null) {
        _handleFcmNavigation(initialMessage);
      }
    });
  }

  String? _extractTreatmentOfferId(Map<String, dynamic> data) {
    final raw = data['treatmentOfferId'] ?? data['offerId'];
    if (raw == null) return null;
    final id = raw.toString().trim();
    return id.isEmpty ? null : id;
  }

  String? _extractCashDiscountRequestId(Map<String, dynamic> data) {
    final raw = data['cashDiscountRequestId'] ?? data['requestId'];
    if (raw == null) return null;
    final id = raw.toString().trim();
    return id.isEmpty ? null : id;
  }

  void _handleFcmNavigation(RemoteMessage message) {
    final cashDiscountId = _extractCashDiscountRequestId(message.data);
    if (cashDiscountId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        AppRoutes.navigatorKey.currentState?.pushNamed(
          AppRoutes.cashDiscountRequests,
          arguments: {'requestId': cashDiscountId},
        );
      });
      return;
    }

    final offerId = _extractTreatmentOfferId(message.data);
    if (offerId != null) {
      SessionService().isVeterinarianSession().then((isVet) {
        if (isVet) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          AppRoutes.navigatorKey.currentState?.pushNamed(
            AppRoutes.treatmentOfferDetail,
            arguments: {'offerId': offerId},
          );
        });
      });
    }
  }

  @override
  void dispose() {
    _fcmOpenedSub?.cancel();
    _fcmForegroundSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: AppRoutes.navigatorKey,
      title: 'CareID Doctor',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      initialRoute: (WidgetsBinding.instance.platformDispatcher.defaultRouteName.isNotEmpty &&
              WidgetsBinding.instance.platformDispatcher.defaultRouteName != '/')
          ? WidgetsBinding.instance.platformDispatcher.defaultRouteName
          : AppRoutes.splash,
      routes: {
        // Auth & Onboarding
        AppRoutes.splash: (context) => const SplashScreen(),
        AppRoutes.start: (context) => const StartScreen(),
        AppRoutes.login: (context) => const DoctorLoginScreen(),
        AppRoutes.otp: (context) => const OtpVerificationScreen(),
        AppRoutes.biometricSetup: (context) => const BiometricSetupScreen(),
        AppRoutes.authSuccess: (context) => const VerificationSuccessScreen(),
        AppRoutes.authError: (context) => const DoctorAuthErrorScreen(),
        AppRoutes.register: (context) => const DoctorRegistrationScreen(),
        AppRoutes.pendingApproval: (context) => const PendingApprovalScreen(),

        // Dashboard
        AppRoutes.dashboard: (context) => const DoctorDashboardScreen(),
        AppRoutes.veterinaryHome: (context) => const VeterinaryHomeScreen(),

        // QR Code Scanning & Access Verification
        AppRoutes.cameraPermission: (context) => const CameraPermissionScreen(),
        AppRoutes.liveQrScanner: (context) => const LiveQrScannerScreen(),
        AppRoutes.qrProcessing: (context) => const QrProcessingScreen(),
        AppRoutes.qrVerificationSuccess: (context) =>
            const QrVerificationSuccessScreen(),
        AppRoutes.qrError: (context) => const QrErrorScreen(),
        AppRoutes.scanHistory: (context) => const ScanHistoryScreen(),
        AppRoutes.accessDenied: (context) => const AccessDeniedScreen(),

        // Patient Management
        AppRoutes.patientDirectory: (context) => const PatientDirectoryScreen(),
        AppRoutes.patientSummary: (context) => const PatientSummaryScreen(),
        AppRoutes.patientSearch: (context) => const PatientSearchScreen(),
        AppRoutes.patientProfile: (context) => const PatientProfileScreen(),

        // Medical Records & Vault
        AppRoutes.medicalRecords: (context) =>
            const MedicalRecordsTimelineScreen(),
        AppRoutes.medicalRecordDetails: (context) =>
            const MedicalRecordDetailsScreen(),
        AppRoutes.documentViewer: (context) =>
            const MedicalDocumentViewerScreen(),
        AppRoutes.labSummary: (context) => const LaboratoryResultsScreen(),
        AppRoutes.dentalRecords: (context) => const DentalRecordsScreen(),
        AppRoutes.visionRecords: (context) => const VisionRecordsScreen(),
        AppRoutes.petRecords: (context) => const PetRecordsScreen(),
        AppRoutes.addAddendum: (context) => const AddAddendumScreen(),

        // OCR & Lab Report Upload
        AppRoutes.uploadCenter: (context) => const UploadCenterScreen(),
        AppRoutes.ocrProcessing: (context) => const OcrProcessingScreen(),
        AppRoutes.ocrReview: (context) => const OcrReviewScreen(),
        AppRoutes.uploadSuccess: (context) => const ReportUploadSuccessScreen(),

        // Clinical Referrals
        AppRoutes.referralDashboard: (context) {
          final args = ModalRoute.of(context)?.settings.arguments;
          int initialTabIndex = 0;
          if (args is Map && args['tabIndex'] != null) {
            initialTabIndex = int.tryParse(args['tabIndex'].toString()) ?? 0;
          } else if (args is int) {
            initialTabIndex = args;
          }
          return ReferralDashboardScreen(initialTabIndex: initialTabIndex);
        },
        AppRoutes.referralsIncoming: (context) =>
            const ReferralDashboardScreen(initialTabIndex: 1),
        AppRoutes.createReferral: (context) {
          final args = ModalRoute.of(context)?.settings.arguments;
          Patient? patientArg;
          if (args is Patient) {
            patientArg = args;
          }
          return CreateReferralScreen(patientArg: patientArg);
        },
        AppRoutes.referralDetails: (context) => const ReferralDetailsScreen(),
        AppRoutes.referralSuccess: (context) => const ReferralSuccessScreen(),
        AppRoutes.incomingReferral: (context) => const IncomingReferralScreen(),

        // Prescription Builder
        AppRoutes.prescriptionBuilder: (context) =>
            const PrescriptionBuilderScreen(),
        AppRoutes.drugInteractionReview: (context) =>
            const DrugInteractionReviewScreen(),
        AppRoutes.prescriptionPreview: (context) =>
            const PrescriptionPreviewScreen(),
        AppRoutes.prescriptionHistory: (context) =>
            const PrescriptionHistoryScreen(),

        // Appointments & Scheduling
        AppRoutes.appointmentsOverview: (context) =>
            const AppointmentsOverviewScreen(),
        AppRoutes.appointmentDetails: (context) =>
            const AppointmentDetailsScreen(),
        AppRoutes.rescheduleAppointment: (context) =>
            const RescheduleAppointmentScreen(),
        AppRoutes.selectNewSlot: (context) => const SelectNewSlotScreen(),
        AppRoutes.reviewReschedule: (context) => const ReviewRescheduleScreen(),
        AppRoutes.rescheduleSuccess: (context) =>
            const RescheduleSuccessScreen(),
        AppRoutes.cancelAppointment: (context) =>
            const CancelAppointmentScreen(),
        AppRoutes.cancellationConfirmation: (context) =>
            const CancellationConfirmationScreen(),
        AppRoutes.appointmentCancelled: (context) =>
            const AppointmentCancelledScreen(),

        // Notifications & Messages
        AppRoutes.notificationCenter: (context) =>
            const DoctorNotificationCenterScreen(),
        AppRoutes.patientMessages: (context) => const PatientMessagesScreen(),

        // Treatment Offers (Human doctors only; guarded for veterinary sessions)
        AppRoutes.treatmentOffers: (context) => const VetRestrictedRouteGuard(
              featureName: 'Treatment Offers',
              child: DoctorTreatmentOffersScreen(),
            ),
        AppRoutes.acceptedTreatmentOffers: (context) =>
            const VetRestrictedRouteGuard(
              featureName: 'Accepted Offer Queue',
              child: DoctorAcceptedOffersScreen(),
            ),
        AppRoutes.treatmentOfferCreate: (context) =>
            const VetRestrictedRouteGuard(
              featureName: 'Create Treatment Offer',
              child: DoctorTreatmentOfferCreateScreen(),
            ),
        AppRoutes.treatmentOfferDetail: (context) =>
            const VetRestrictedRouteGuard(
              featureName: 'Treatment Offer',
              child: DoctorTreatmentOfferDetailScreen(),
            ),
        AppRoutes.cashDiscountRequests: (context) =>
            const DoctorCashDiscountRequestsScreen(),
        AppRoutes.offerClinicalHandoff: (context) =>
            const VetRestrictedRouteGuard(
              featureName: 'Treatment Offer Handoff',
              child: DoctorClinicalHandoffScreen(),
            ),
        AppRoutes.offerClearance: (context) => const VetRestrictedRouteGuard(
              featureName: 'Treatment Offer Clearance',
              child: DoctorOfferClearanceScreen(),
            ),
        AppRoutes.offerProcedureAvailability: (context) =>
            const VetRestrictedRouteGuard(
              featureName: 'Procedure Availability',
              child: DoctorProcedureAvailabilityScreen(),
            ),
        AppRoutes.offerBookingConfirm: (context) =>
            const VetRestrictedRouteGuard(
              featureName: 'Procedure Booking',
              child: DoctorProcedureBookingConfirmScreen(),
            ),
        AppRoutes.offerStatusHistory: (context) =>
            const VetRestrictedRouteGuard(
              featureName: 'Treatment Offer History',
              child: DoctorOfferStatusHistoryScreen(),
            ),

        // Profile & Settings
        AppRoutes.doctorProfile: (context) => const DoctorProfileScreen(),
        AppRoutes.settingsHub: (context) => const DoctorSettingsHubScreen(),
        AppRoutes.consultationServices: (context) =>
            const ConsultationServicesScreen(),
        AppRoutes.scheduleSlots: (context) =>
            const ScheduleSlotsScreen(),
        AppRoutes.notificationPreferences: (context) =>
            const NotificationPreferencesScreen(),
        AppRoutes.supportInfo: (context) => const SupportAppInfoScreen(),
        AppRoutes.securityPrivacy: (context) => const SecurityPrivacyScreen(),
        AppRoutes.professionalCredentials: (context) =>
            const ProfessionalCredentialsScreen(),
      },
    );
  }
}
