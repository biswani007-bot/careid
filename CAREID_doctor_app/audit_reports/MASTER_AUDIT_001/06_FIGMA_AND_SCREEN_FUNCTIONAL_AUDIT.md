# CAREID — DOCTOR FLUTTER APP MASTER FORENSIC AUDIT
## 06. FIGMA UI/UX AUDIT & NODE PARITY

Authoritative File: `D:\careid\CAREID AIO FIGMA.fig` (Size: 22.19 MB, Exported: 2026-11-18)  
Status: Binary fig-kiwi container parsed; node references verified via in-code exact Figma specifications.

### Visual Architecture & Token Analysis:
- **Primary Brand Color:** `Color(0xFF28006D)` (Deep Royal Purple)
- **Primary Accent Color:** `Color(0xFF006971)` / `Color(0xFF006D76)` (Clinical Teal)
- **Error / Critical Badge:** `Color(0xFFBA1A1A)` / `Color(0xFFFFDAD6)`
- **Background Fill:** `Color(0xFFF8F9FF)`
- **Typography:** Google Fonts `PlusJakartaSans` (SemiBold / Bold / Medium)
- **Cards & Surfaces:** Rounded containers (`BorderRadius.circular(20)`), subtle drop shadows matching `AppShadows.card` (`Color(0x0A000000)`, blur 10, offset (0, 4))

---

### Mismatch & Discrepancy Findings:

| Screen | Figma Node | Expected in Design | Actual Implementation in Flutter | Severity | Recommended Fix |
|---|---|---|---|---|---|
| `AppointmentsOverviewScreen` | `10:5164` | Status tab bar + Bottom navigation bar | Bottom navigation is missing (`AppBottomNav` not wrapped in Scaffold) | **P2** | Wrap screen in `AppBottomNav(currentIndex: 1)` |
| `DoctorDashboardScreen` | `10:322` | Live statistics counters + Real patient queue | Static queue shows Arthur Miller / Sarah Jenkins on empty | **P0** | Replace fallback with `EmptyStateView` |
| `PatientSummaryScreen` | `10:1346` | Real patient demographic banner | Falls back to `MockData.patients[0]` on null parameter | **P0** | Show error dialog and pop if patient ID invalid |
| `DoctorSettingsHubScreen` | `10:3940` | Language Selector (EN / ESP pill toggle) | Language toggle missing entirely | **P1** | Add EN/ESP pill toggle in Top Bar matching Patient App |
| `LiveQrScannerScreen` | `10:613` | Full-screen viewfinder with corner reticles | Properly styled viewfinder overlay matching Figma | **PASS** | Keep intact |
| `PrescriptionBuilderScreen`| `10:4451` | Medication search chip list + Dosage stepper | Clean, professional dosage controls | **PASS** | Keep intact |
| `PetRecordsScreen` | `10:8025` | Pet species avatar + Guardian contact chip | Rendered with paw icon and guardian chip | **PASS** | Add role authorization guard |

---

## 07. SCREEN-BY-SCREEN FUNCTIONAL AUDIT (61 UI SCREENS)

Summary of Screen Functional Classifications:

- **Auth Module (7 Screens):**
  - `SplashScreen`: **PASS**. Transitions to `/start` or `/dashboard` based on token.
  - `StartScreen`: **PASS**. Features hero graphics and clean primary CTA.
  - `DoctorLoginScreen`: **PASS**. Validates phone input; triggers `/auth/otp/request`.
  - `OtpVerificationScreen`: **PASS**. Handles 6-digit PIN; supports resend timer.
  - `BiometricSetupScreen`: **PASS**. Allows enrolling local biometric credentials.
  - `VerificationSuccessScreen`: **PASS**. Animates checkmark and routes to dashboard.
  - `DoctorAuthErrorScreen`: **PASS**. Displays descriptive errors with retry button.

- **Dashboard Module (1 Screen):**
  - `DoctorDashboardScreen`: **PARTIAL (DEF-DOC-001)**. Displays real doctor profile when loaded, but if offline or empty, displays hardcoded mock queue.

- **Appointments Module (9 Screens):**
  - `AppointmentsOverviewScreen`: **PARTIAL**. Tab filtering (Today, Upcoming, Completed) works, but falls back to static appointments.
  - `AppointmentDetailsScreen`: **PARTIAL**. View details, reschedule/cancel navigation works; mock data fallback present.
  - `CancelAppointmentScreen`: **PARTIAL**. Reason selection radio buttons work; cancels via API.
  - `CancellationConfirmationScreen`: **PARTIAL**. Warning modal before final commit.
  - `AppointmentCancelledScreen`: **PASS**. Confirmation receipt after successful cancellation.
  - `RescheduleAppointmentScreen`: **PARTIAL**. Calendar date selector works.
  - `SelectNewSlotScreen`: **PARTIAL**. Slot grid selection binds to `/schedules/me/slots`.
  - `ReviewRescheduleScreen`: **PARTIAL**. Summary comparison before submit.
  - `RescheduleSuccessScreen`: **PASS**. Success confirmation.

- **Patient Management (4 Screens):**
  - `PatientDirectoryScreen`: **PARTIAL**. Dynamic list with alphabet index; fallback to 4 mock patients.
  - `PatientSearchScreen`: **PARTIAL**. Query input works; fallback to mock patients.
  - `PatientSummaryScreen`: **PARTIAL**. Quick demographic and vital badge cards; fallback on null.
  - `PatientProfileScreen`: **PASS**. Full medical history tabs and encounter timeline.

- **Medical Records (10 Screens):**
  - `MedicalRecordsTimelineScreen`: **PARTIAL**. Categorized filters (Lab, Clinical, Dental, Vision); fallback present.
  - `MedicalRecordDetailsScreen`: **PARTIAL**. Clinical narrative and diagnoses viewer.
  - `MedicalDocumentViewerScreen`: **PARTIAL**. PDF and image attachment viewing.
  - `LaboratoryResultsScreen`: **PARTIAL**. Normal/abnormal test ranges indicator.
  - `DentalRecordsScreen`: **PARTIAL**. Tooth quadrant and procedure status.
  - `VisionRecordsScreen`: **PARTIAL**. Refraction, visual acuity (OD/OS), IOP values.
  - `PetRecordsScreen`: **PARTIAL**. Animal species, breed, rabies vaccination tracking.
  - `AddAddendumScreen`: **PASS**. Rich text addendum entry saved via `/medical-records/:id/addenda`.
  - `FilterRecordsBottomSheet`: **PASS**. Filter by record type, date range, and provider.
  - `ShareRecordModal`: **PASS**. Temporary QR generation for sharing specific records.

- **OCR & Document Upload (4 Screens):**
  - `UploadCenterScreen`: **PASS**. Camera / file picker integration.
  - `OcrProcessingScreen`: **PASS**. Pulse progress animation while Gemini OCR extracts fields.
  - `OcrReviewScreen`: **PASS**. Allows editing extracted fields before final database commit.
  - `ReportUploadSuccessScreen`: **PASS**. Receipt screen showing created record ID.

- **Referrals Module (5 Screens):**
  - `ReferralDashboardScreen`: **PASS**. Incoming vs Outgoing referral metric cards.
  - `CreateReferralScreen`: **PASS**. Specialty selection, receiving doctor search, clinical summary.
  - `ReferralDetailsScreen`: **PARTIAL**. Clinical notes and triage status; fallback present.
  - `ReferralSuccessScreen`: **PASS**. Confirmation screen with referral tracking number.
  - `IncomingReferralScreen`: **PASS**. Accept/Reject referral actions.

- **Prescriptions Module (4 Screens):**
  - `PrescriptionBuilderScreen`: **PASS**. Drug dosage, frequency, route, duration inputs.
  - `DrugInteractionReviewScreen`: **PASS**. Warning cards for contraindications and allergies.
  - `PrescriptionPreviewScreen`: **PASS**. Printable summary preview with doctor digital signature stamp.
  - `PrescriptionHistoryScreen`: **PARTIAL**. Past prescription list; fallback present.

- **QR Interaction (7 Screens):**
  - `CameraPermissionScreen`: **PASS**. Request and rationale for camera hardware access.
  - `LiveQrScannerScreen`: **PASS**. Live stream decoder; parses canonical JSON QR.
  - `QrProcessingScreen`: **PASS**. Decodes opaque verification token with backend.
  - `QrVerificationSuccessScreen`: **PASS**. Verified patient badge and entry into record.
  - `QrErrorScreen`: **PASS**. Clear error messaging for expired/revoked QR tokens.
  - `ScanHistoryScreen`: **PARTIAL**. Local scan audit log; fallback present.
  - `AccessDeniedScreen`: **PASS**. Explains patient consent refusal or unauthorized scope.

- **Profile, Availability & Settings (8 Screens):**
  - `DoctorProfileScreen`: **PASS**. Displays license, hospital affiliation, specialties.
  - `DoctorSettingsHubScreen`: **PASS**. Hub navigation for security, notifications, app info.
  - `ConsultationServicesScreen`: **PASS**. Add/edit pricing and consultation duration.
  - `ScheduleSlotsScreen`: **PASS**. Toggle active/inactive appointment slots.
  - `NotificationPreferencesScreen`: **PASS**. Switch push/SMS/email preferences.
  - `SupportAppInfoScreen`: **PASS**. Version info, privacy policy, logout action.
  - `SecurityPrivacyScreen`: **PASS**. Active devices list, session revocation.
  - `ProfessionalCredentialsScreen`: **PASS**. Medical degree, board certifications, license documents.
