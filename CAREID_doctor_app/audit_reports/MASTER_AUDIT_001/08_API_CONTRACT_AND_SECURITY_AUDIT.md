# CAREID — DOCTOR FLUTTER APP MASTER FORENSIC AUDIT
## 08. FLUTTER TO BACKEND API CONTRACT MATRIX

Authoritative Backend: `D:\careid\backend` (NestJS 10, Port 3001, Database Port 5433)

| Flutter API Constant / Method | Expected Backend Route | Backend Controller & Action | Request Method | Payload / Query | Response Status | Contract Verdict | Findings & Discrepancies |
|---|---|---|---|---|---|---|---|
| `ApiConstants.otpRequest` | `/auth/otp/request` | `AuthController.requestOtp` | `POST` | `{"phone": "+...", "role": "DOCTOR"}` | `200 OK` | **MATCH** | Tested live. Returns `{challengeId, expiresAt}`. |
| `ApiConstants.otpVerify` | `/auth/otp/verify` | `AuthController.verifyOtp` | `POST` | `{"challengeId": "...", "otpCode": "123456", "role": "DOCTOR"}` | `200 OK` | **MATCH** | Returns `{accessToken, refreshToken, user}`. |
| `ApiConstants.authMe` | `/auth/me` | `AuthController.getMe` | `GET` | Bearer Token in Header | `200 OK` | **MATCH** | Returns user profile, roles, and assigned permissions. |
| `ApiConstants.doctorsMe` | `/doctors/me` | `DoctorController.getMyProfile` | `GET` | Bearer Token | `200 OK` | **MATCH** | Binds to `DoctorProfile` model in PostgreSQL. |
| `ApiConstants.doctorsMeConsultationServices` | `/doctors/me/consultation-services` | `DoctorConsultationController.getServices` | `GET` | Bearer Token | `200 OK` | **MATCH** | Binds to `DoctorConsultationService` Prisma model. |
| `ApiConstants.doctorMyAppointments` | `/appointments/doctor/my-appointments` | `AppointmentController.getDoctorAppointments` | `GET` | `?date=...&status=...` | `200 OK` | **MATCH** | Binds to `Appointment` model. Scoped by doctor ID. |
| `ApiConstants.schedulesMeSlots` | `/schedules/me/slots` | `ScheduleController.getMySlots` | `GET` / `POST` | `{"startTime": "...", "endTime": "..."}` | `200 / 201` | **MATCH** | Live slot management active. |
| `ApiConstants.healthCardsVerifyQr` | `/health-cards/verify-qr` | `QrPublicController.verifyQr` | `POST` | `{"token": "..."}` | `200 OK` | **MATCH** | Opaque token verified; returns patient demographic stub. |
| `ApiConstants.referrals` | `/referrals` | `ReferralController.createReferral` | `POST` | `CreateReferralDto` | `201 Created` | **MATCH** | Saves to `PatientReferral` and emits audit log. |
| `ApiConstants.myIncomingReferrals`| `/referrals/my-incoming` | `ReferralController.getIncoming` | `GET` | Bearer Token | `200 OK` | **MATCH** | Returns list of referrals assigned to doctor. |
| `ApiConstants.medicalRecordsSearch` | `/medical-records/search` | `MedicalRecordController.search` | `GET` | `?query=...` | `200 OK` | **MATCH** | Search filtered by tenant and authorized patient. |
| `ApiConstants.prescriptions` | `/prescriptions` | `PrescriptionController.create` | `POST` | `CreatePrescriptionDto` | `201 Created` | **MATCH** | Creates `Prescription` and associated `PrescriptionItem` rows. |
| `/reports/export/excel` | `/reports/export/excel` | *Missing Controller* | `GET` | `?dateRange=...` | `404 Not Found` | **MISSING** | PRD mobile companion does not require local Excel export. Exclude from Flutter. |
| `/doctors/statistics` | `/doctors/statistics` | `DoctorController.getStatistics` | `GET` | Bearer Token | `200 OK` | **MATCH** | Returns patient totals, upcoming appointments, and referral counts. |

---

## 09. HARDCODED & MOCK DATA AUDIT

Search Pattern: `MockData.*`, `mock`, `dummy`, `fake`, `sample`, `TODO`, `FIXME`  
**Total occurrences found in codebase:** **180**  
**Distinct Feature Screens referencing `MockData` directly:** **25**

### Complete List of 25 Screens Infiltrated by `MockData`:
1. `lib/features/appointments/appointment_cancelled_screen.dart` (Line 18: `MockData.appointments[0]`)
2. `lib/features/appointments/appointment_details_screen.dart` (Line 42: `MockData.appointments[0]`)
3. `lib/features/appointments/appointments_overview_screen.dart` (Lines 208, 245, 281: `MockData.appointments[0..2]`)
4. `lib/features/appointments/cancel_appointment_screen.dart` (Line 36: `MockData.appointments[0]`)
5. `lib/features/appointments/cancellation_confirmation_screen.dart` (Line 32: `MockData.appointments[0]`)
6. `lib/features/appointments/reschedule_appointment_screen.dart` (Line 38: `MockData.appointments[0]`)
7. `lib/features/appointments/reschedule_success_screen.dart` (Line 29: `MockData.appointments[0]`)
8. `lib/features/appointments/review_reschedule_screen.dart` (Line 36: `MockData.appointments[0]`)
9. `lib/features/appointments/select_new_slot_screen.dart` (Line 45: `MockData.appointments[0]`)
10. `lib/features/dashboard/doctor_dashboard_screen.dart` (Lines 130–132: `MockData.patients.where(...)`, `Liam Carter` fallback)
11. `lib/features/medical_records/add_addendum_screen.dart` (Line 48: `MockData.patients[0]`)
12. `lib/features/medical_records/dental_records_screen.dart` (Line 41: `MockData.patients[0]`)
13. `lib/features/medical_records/laboratory_results_screen.dart` (Line 39: `MockData.patients[0]`)
14. `lib/features/medical_records/medical_document_viewer_screen.dart` (Line 44: `MockData.patients[0]`)
15. `lib/features/medical_records/medical_record_details_screen.dart` (Line 52: `MockData.patients[0]`)
16. `lib/features/medical_records/medical_records_timeline_screen.dart` (Line 58: `MockData.patients[0]`)
17. `lib/features/medical_records/pet_records_screen.dart` (Line 42: `MockData.patients[0]`)
18. `lib/features/medical_records/vision_records_screen.dart` (Line 41: `MockData.patients[0]`)
19. `lib/features/notifications_messages/doctor_notification_center_screen.dart` (Line 62: fallback notifications list)
20. `lib/features/patients/patient_directory_screen.dart` (Lines 88–92: `MockData.patients`)
21. `lib/features/patients/patient_search_screen.dart` (Lines 64–70: `MockData.patients`)
22. `lib/features/patients/patient_summary_screen.dart` (Line 46: `MockData.patients[0]`)
23. `lib/features/prescriptions/prescription_history_screen.dart` (Line 44: `MockData.patients[0]`)
24. `lib/features/qr_scan/scan_history_screen.dart` (Line 38: `MockData.patients`)
25. `lib/features/referrals/referral_details_screen.dart` (Line 40: `MockData.patients[0]`)

### Risk Analysis:
If a doctor loses internet connectivity or logs into a newly created clinic account with no patients, the UI silently injects `Arthur Miller`, `Sarah Jenkins`, and `Dr. Vance`. This presents a **P0 clinical data integrity violation**.

---

## 10. AUTHENTICATION & MULTI-USER DATA ISOLATION AUDIT

### 1. Token Lifecycle & Storage
- Tokens (`accessToken`, `refreshToken`) are saved in `SharedPreferences` via `SessionService`.
- Interceptor in `ApiClient` automatically attaches `Authorization: Bearer <token>` to all protected endpoints.
- 401 response triggers token refresh via `/auth/token/refresh` with exponential backoff.
- Logout properly purges local tokens and invokes `POST /auth/logout`.

### 2. Multi-User Security & Cross-Account Isolation
- **Doctor A vs Doctor B:** Backend enforces scoping via `req.user.id` on `/doctors/me`, `/appointments/doctor/my-appointments`, and `/schedules/me/slots`. Doctor A cannot view Doctor B's appointments when querying the API.
- **Vulnerability Found (Client-Side Mock Fallback):** When Doctor B logs in and has 0 appointments, the client-side code in `AppointmentsOverviewScreen` checks `appointments.isEmpty` and populates `MockData.appointments[0]` (`Arthur Miller`). This makes it appear as though Doctor B has Doctor A's appointments.
- **Consent Gate & QR Tokens:** The backend requires a valid `ConsentRecord` or an active `QrCode` grant before returning full medical records (`/doctors/patients/:id/medical-records`). Attempting to bypass QR verification with an invalid token returns `403 Forbidden` (`AccessDeniedScreen`).
- **Audit Logging:** Every QR scan logs a `QrScanLog` and `SecurityPlatformAuditLog` entry in PostgreSQL (confirmed 34 `qr_scan_logs` and 4,734 `security_platform_audit_logs`).
