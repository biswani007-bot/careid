# CAREID — DOCTOR FLUTTER APP MASTER FORENSIC AUDIT
## 02. PROJECT AND ARCHITECTURE INVENTORY

### 1. Application Metadata
- **Package Name:** `careid_doctor`
- **Application ID (Android):** `com.example.care_id_doctor_app`
- **SDK Target:** Dart `^3.12.1`, Flutter `3.47.2` (stable)
- **State Management:** `StatefulWidget` + `setState` + Service Layer Singletons (`ApiClient`, `SessionService`, `CareIdApiServices`)
- **Persistence:** `shared_preferences: ^2.5.6`
- **Hardware Integrations:** `mobile_scanner: ^7.5.0` (Camera/QR), `image_picker: ^1.2.4` (Gallery/Camera uploads)
- **Typography & Assets:** `google_fonts: ^8.2.1` (Plus Jakarta Sans), `cupertino_icons: ^1.0.8`

---

### 2. File and Directory Structure
```
CAREID_doctor_app/
├── lib/
│   ├── main.dart                               (App entry point, ThemeData, Routes registration)
│   ├── core/
│   │   ├── constants/api_constants.dart        (Base URL routing, 100+ API endpoint definitions)
│   │   ├── network/api_client.dart             (HTTP client, JWT interceptor, timeout & retry handling)
│   │   ├── routes/app_routes.dart              (59 registered static routes)
│   │   ├── services/session_service.dart       (SharedPreferences JWT tokens & doctor profile cache)
│   │   ├── theme/                              (app_colors, app_shadows, app_theme, app_typography)
│   │   └── widgets/                            (app_bottom_nav, app_button, app_card, app_header, empty_state, status_badge)
│   ├── data/
│   │   ├── mock_data.dart                      (STATIC IN-MEMORY FIXTURES: Dr. Vance, 4 patients, 4 appointments)
│   │   ├── models/api_models.dart              (DTOs for Auth, Doctor, Schedule, Patient, Record, QR, Referral)
│   │   ├── models/clinical_models.dart         (Patient, Appointment, ClinicalNote domain entities)
│   │   └── services/careid_api_services.dart   (23 Service classes handling REST API communication)
│   └── features/
│       ├── appointments/                       (9 screens: overview, details, reschedule, cancel flows)
│       ├── auth/                               (7 screens: splash, start, login, otp, biometric, error, success)
│       ├── dashboard/                          (1 screen: doctor_dashboard_screen.dart)
│       ├── medical_records/                    (10 screens/modals: timeline, details, viewer, lab, dental, vision, pet, addendum)
│       ├── notifications_messages/             (2 screens: doctor_notification_center, patient_messages)
│       ├── ocr_upload/                         (4 screens: upload_center, ocr_processing, ocr_review, report_upload_success)
│       ├── patients/                           (4 screens: directory, summary, search, profile)
│       ├── prescriptions/                      (4 screens: builder, interaction review, preview, history)
│       ├── profile_settings/                   (8 screens: profile, settings hub, credentials, consultation services, slots)
│       ├── qr_scan/                            (7 screens: permission, scanner, processing, success, error, history, access denied)
│       └── referrals/                          (5 screens: dashboard, create, details, success, incoming)
└── test/                                       (56 test files, 228 passing widget tests)
```

---

### 3. Inventory of Features and Screens (61 UI Components)

| Feature Module | Screen Name | Route Path | Figma Node Reference | Implementation File | Status |
|---|---|---|---|---|---|
| **Auth & Workspace** | `SplashScreen` | `/` | `10:66`, `10:67` | `features/auth/splash_screen.dart` | PASS |
| | `StartScreen` | `/start` | `10:75`, `10:85` | `features/auth/start_screen.dart` | PASS |
| | `DoctorLoginScreen` | `/login` | `10:103`, `10:112` | `features/auth/doctor_login_screen.dart` | PASS |
| | `OtpVerificationScreen` | `/otp` | `10:150`, `10:158` | `features/auth/otp_verification_screen.dart` | PASS |
| | `BiometricSetupScreen` | `/biometric-setup` | `10:203`, `10:214` | `features/auth/biometric_setup_screen.dart` | PASS |
| | `VerificationSuccessScreen` | `/auth-success` | `10:233`, `10:241` | `features/auth/verification_success_screen.dart` | PASS |
| | `DoctorAuthErrorScreen` | `/auth-error` | `10:256`, `10:257` | `features/auth/doctor_auth_error_screen.dart` | PASS |
| **Dashboard** | `DoctorDashboardScreen` | `/dashboard` | `10:322`, `10:430` | `features/dashboard/doctor_dashboard_screen.dart` | PARTIAL (Mock Fallback) |
| **QR Scanner** | `CameraPermissionScreen` | `/camera-permission` | `10:529`, `10:575` | `features/qr_scan/camera_permission_screen.dart` | PASS |
| | `LiveQrScannerScreen` | `/live-qr-scanner` | `10:613`, `10:617` | `features/qr_scan/live_qr_scanner_screen.dart` | PASS |
| | `QrProcessingScreen` | `/qr-processing` | `10:679`, `10:685` | `features/qr_scan/qr_processing_screen.dart` | PASS |
| | `QrVerificationSuccessScreen` | `/qr-verification-success` | `10:733`, `10:770` | `features/qr_scan/qr_verification_success_screen.dart` | PASS |
| | `QrErrorScreen` | `/qr-error` | `10:829`, `10:846` | `features/qr_scan/qr_error_screen.dart` | PASS |
| | `ScanHistoryScreen` | `/scan-history` | `10:1011` | `features/qr_scan/scan_history_screen.dart` | PARTIAL (Mock Fallback) |
| | `AccessDeniedScreen` | `/access-denied` | `10:1026`, `10:1061` | `features/qr_scan/access_denied_screen.dart` | PASS |
| **Patient Directory** | `PatientDirectoryScreen` | `/patients` | `10:1104`, `10:1146` | `features/patients/patient_directory_screen.dart` | PARTIAL (Mock Fallback) |
| | `PatientSummaryScreen` | `/patient-summary` | `10:1346`, `10:1373` | `features/patients/patient_summary_screen.dart` | PARTIAL (Mock Fallback) |
| | `PatientSearchScreen` | `/patient-search` | `10:1537`, `10:1550` | `features/patients/patient_search_screen.dart` | PARTIAL (Mock Fallback) |
| | `PatientProfileScreen` | `/patient-profile` | `10:1648`, `10:1881` | `features/patients/patient_profile_screen.dart` | PASS |
| **Medical Records** | `MedicalRecordsTimelineScreen` | `/medical-records` | `10:1923`, `10:1949` | `features/medical_records/medical_records_timeline_screen.dart` | PARTIAL (Mock Fallback) |
| | `MedicalRecordDetailsScreen` | `/medical-record-details` | `10:2097`, `10:2203` | `features/medical_records/medical_record_details_screen.dart` | PARTIAL (Mock Fallback) |
| | `MedicalDocumentViewerScreen` | `/document-viewer` | `10:2258`, `10:2286` | `features/medical_records/medical_document_viewer_screen.dart` | PARTIAL (Mock Fallback) |
| | `LaboratoryResultsScreen` | `/lab-summary` | `10:2325` | `features/medical_records/laboratory_results_screen.dart` | PARTIAL (Mock Fallback) |
| | `DentalRecordsScreen` | `/dental-records` | `10:7623`, `10:7650` | `features/medical_records/dental_records_screen.dart` | PARTIAL (Mock Fallback) |
| | `VisionRecordsScreen` | `/vision-records` | `10:7803`, `10:7832` | `features/medical_records/vision_records_screen.dart` | PARTIAL (Mock Fallback) |
| | `PetRecordsScreen` | `/pet-records` | `10:8025`, `10:8051` | `features/medical_records/pet_records_screen.dart` | PARTIAL (Mock Fallback) |
| | `AddAddendumScreen` | `/add-addendum` | `10:7439`, `10:7450` | `features/medical_records/add_addendum_screen.dart` | PARTIAL (Mock Fallback) |
| | `FilterRecordsBottomSheet` | (Modal) | `10:7366`, `10:7386` | `features/medical_records/filter_records_bottom_sheet.dart` | PASS |
| | `ShareRecordModal` | (Modal) | `10:7512`, `10:7524` | `features/medical_records/share_record_modal.dart` | PASS |
| **OCR & Upload** | `UploadCenterScreen` | `/upload-center` | `10:2621`, `10:2645` | `features/ocr_upload/upload_center_screen.dart` | PASS |
| | `OcrProcessingScreen` | `/ocr-processing` | `10:2560`, `10:2567` | `features/ocr_upload/ocr_processing_screen.dart` | PASS |
| | `OcrReviewScreen` | `/ocr-review` | `10:2741`, `10:2797` | `features/ocr_upload/ocr_review_screen.dart` | PASS |
| | `ReportUploadSuccessScreen` | `/upload-success` | `10:2813`, `10:2838` | `features/ocr_upload/report_upload_success_screen.dart` | PASS |
| **Referrals** | `ReferralDashboardScreen` | `/referrals` | `10:3279`, `10:3326` | `features/referrals/referral_dashboard_screen.dart` | PASS |
| | `CreateReferralScreen` | `/create-referral` | `10:3409`, `10:3410` | `features/referrals/create_referral_screen.dart` | PASS |
| | `ReferralDetailsScreen` | `/referral-details` | `10:3616`, `10:3639` | `features/referrals/referral_details_screen.dart` | PARTIAL (Mock Fallback) |
| | `ReferralSuccessScreen` | `/referral-success` | `10:3826`, `10:3846` | `features/referrals/referral_success_screen.dart` | PASS |
| | `IncomingReferralScreen` | `/incoming-referral` | `10:5750`, `10:5793` | `features/referrals/incoming_referral_screen.dart` | PASS |
| **Prescriptions** | `PrescriptionBuilderScreen` | `/prescription-builder` | `10:4451`, `10:4493` | `features/prescriptions/prescription_builder_screen.dart` | PASS |
| | `DrugInteractionReviewScreen`| `/drug-interaction-review`| `10:4606`, `10:4631` | `features/prescriptions/drug_interaction_review_screen.dart` | PASS |
| | `PrescriptionPreviewScreen` | `/prescription-preview` | `10:4726`, `10:4767` | `features/prescriptions/prescription_preview_screen.dart` | PASS |
| | `PrescriptionHistoryScreen` | `/prescription-history` | `10:4823`, `10:4886` | `features/prescriptions/prescription_history_screen.dart` | PARTIAL (Mock Fallback) |
| **Appointments** | `AppointmentsOverviewScreen`| `/appointments` | `10:5164`, `10:5167` | `features/appointments/appointments_overview_screen.dart` | PARTIAL (Mock Fallback) |
| | `AppointmentDetailsScreen` | `/appointment-details` | `10:4923`, `10:4956` | `features/appointments/appointment_details_screen.dart` | PARTIAL (Mock Fallback) |
| | `RescheduleAppointmentScreen`| `/reschedule-appointment`| `10:5581`, `10:5650` | `features/appointments/reschedule_appointment_screen.dart` | PARTIAL (Mock Fallback) |
| | `SelectNewSlotScreen` | `/select-new-slot` | `10:5938`, `10:6059` | `features/appointments/select_new_slot_screen.dart` | PARTIAL (Mock Fallback) |
| | `ReviewRescheduleScreen` | `/review-reschedule` | `10:6502`, `10:6570` | `features/appointments/review_reschedule_screen.dart` | PARTIAL (Mock Fallback) |
| | `RescheduleSuccessScreen` | `/reschedule-success` | `10:6655`, `10:6703` | `features/appointments/reschedule_success_screen.dart` | PARTIAL (Mock Fallback) |
| | `CancelAppointmentScreen` | `/cancel-appointment` | `10:6795`, `10:6834` | `features/appointments/cancel_appointment_screen.dart` | PARTIAL (Mock Fallback) |
| | `CancellationConfirmationScreen`| `/cancellation-confirmation`| `10:6851`, `10:6963` | `features/appointments/cancellation_confirmation_screen.dart`| PARTIAL (Mock Fallback) |
| | `AppointmentCancelledScreen`| `/appointment-cancelled`| `10:7008`, `10:7179` | `features/appointments/appointment_cancelled_screen.dart` | PARTIAL (Mock Fallback) |
| **Notifications & Chat**| `DoctorNotificationCenterScreen`| `/notifications` | `10:2907`, `10:2941` | `features/notifications_messages/doctor_notification_center_screen.dart` | PARTIAL (Mock Fallback) |
| | `PatientMessagesScreen` | `/patient-messages` | `10:7249`, `10:7317` | `features/notifications_messages/patient_messages_screen.dart` | PARTIAL (Mock Fallback) |
| **Profile & Settings** | `DoctorProfileScreen` | `/doctor-profile` | `10:3012`, `10:3189` | `features/profile_settings/doctor_profile_screen.dart` | PASS |
| | `DoctorSettingsHubScreen` | `/settings-hub` | `10:3940` | `features/profile_settings/doctor_settings_hub_screen.dart` | PASS |
| | `ConsultationServicesScreen`| `/consultation-services`| (Custom Companion) | `features/profile_settings/consultation_services_screen.dart` | PASS |
| | `ScheduleSlotsScreen` | `/schedule-slots` | (Custom Companion) | `features/profile_settings/schedule_slots_screen.dart` | PASS |
| | `NotificationPreferencesScreen`| `/notification-preferences`| `10:4065`, `10:4106` | `features/profile_settings/notification_preferences_screen.dart`| PASS |
| | `SupportAppInfoScreen` | `/support-info` | `10:4141`, `10:4182` | `features/profile_settings/support_app_info_screen.dart` | PASS |
| | `SecurityPrivacyScreen` | `/security-privacy` | `10:4392`, `10:4407` | `features/profile_settings/security_privacy_screen.dart` | PASS |
| | `ProfessionalCredentialsScreen`| `/professional-credentials`| `10:8210`, `10:8300` | `features/profile_settings/professional_credentials_screen.dart`| PASS |
