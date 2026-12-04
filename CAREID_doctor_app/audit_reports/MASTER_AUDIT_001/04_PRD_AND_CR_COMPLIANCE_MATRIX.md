# CAREID — DOCTOR FLUTTER APP MASTER FORENSIC AUDIT
## 04. PRD COMPLIANCE MATRIX (`HEALTH VAULT 360.pdf`)

Authoritative Source: `D:\careid\HEALTH VAULT 360.pdf` (Pages 5, 6, 17, 18)

| PRD Section | PRD Requirement Description | Mobile vs Web Requirement | Flutter Implementation | Backend Route | Verdict | Evidence & Defect Notes |
|---|---|---|---|---|---|---|
| **4.2 Auth** | Login using Mobile Number + OTP Verification | Mobile & Web mandatory | `doctor_login_screen.dart`, `otp_verification_screen.dart` | `POST /auth/otp/request`<br>`POST /auth/otp/verify` | **PASS** | Validated with real backend. Mobile number formatted and challenged. |
| **4.2 QR Scan** | Scan Patient QR Code | Mobile camera workflow | `live_qr_scanner_screen.dart`, `mobile_scanner` | `POST /health-cards/verify-qr` | **PASS** | Scans live camera streams and verifies canonical JSON payloads with backend. |
| **4.2 QR Wallet**| Read QR Code from Apple Wallet / Google Wallet | Mobile camera / image read | `live_qr_scanner_screen.dart` | `POST /health-cards/verify-qr` | **PASS** | Universal QR parser supports opaque verification tokens regardless of origin. |
| **4.2 View Patient**| View patient information retrieved from scanned QR | Mobile & Web | `patient_summary_screen.dart` | `GET /patients/:id` | **PARTIAL** | On network failure or invalid session, falls back to `MockData.patients[0]` instead of error screen. |
| **4.2 Insurance** | View shared insurance card info from QR sharing | Mobile & Web | `patient_summary_screen.dart` | `GET /insurance/policies/patient/:id` | **PASS** | Integrated into patient summary; displays policy status and group details. |
| **4.2 Dashboard** | Important metrics, date range filters, shortcuts | Mobile & Web | `doctor_dashboard_screen.dart` | `GET /doctors/statistics` | **PARTIAL** | Metric cards and queue tabs present; Excel/PDF download buttons omitted per mobile companion scope. |
| **4.2 Edit Patient**| Edit Symptoms, Allergies, Prescriptions | Mobile & Web | `prescription_builder_screen.dart`, `add_addendum_screen.dart` | `POST /prescriptions`<br>`POST /medical-records/:id/addenda` | **PASS** | Prescriptions and addenda can be created and saved to PostgreSQL. |
| **4.2 Facility** | Manage Facility / Assign Facility Admin | **Web-First Only** (PRD Page 6 explicitly notes limited mobile scope) | Admin Web / Doctor Web | `POST /facilities/:id/admin` | **N/A (Web)** | Correctly excluded from Flutter companion app; managed via Admin Web. |
| **4.2 Other** | Profile Management, App Version, Logout | Mobile & Web | `doctor_settings_hub_screen.dart`, `support_app_info_screen.dart` | `POST /auth/logout` | **PASS** | Version `v1.0.0+1` displayed; logout clears local SharedPreferences tokens. |

---

## 05. CR SHEET COMPLIANCE MATRIX (`Care ID_ CR Sheet.xlsx`)

Authoritative Source: `D:\careid\Care ID_ CR Sheet.xlsx` (Sheet1, Rows 4–15)

| CR Number | CR Title & Objective | Doctor/Facility App Scope | Flutter Implementation | Backend Route | Verdict | Evidence & Defect Notes |
|---|---|---|---|---|---|---|
| **CareID_CR-02** | Insurance & Treatment Financing: Enable non-insured patients to receive financing recommendations | Review/accept/reject financing offers; configure treatment discounts | `DoctorTreatmentOfferService` in `careid_api_services.dart` | `GET /treatment-offers/doctor/me`<br>`POST /treatment-offers/:id/accept` | **PARTIAL** | Backend routes exist in NestJS; Doctor App contains service definitions; complex financial creation stays on Web. |
| **CareID_CR-03** | AI-Enabled Slot Management: Identify vacant/cancelled appointment slots | Slot availability management; identify vacant/cancelled slots | `schedule_slots_screen.dart`, `select_new_slot_screen.dart` | `GET /schedules/me/slots`<br>`POST /schedules/me/slots` | **PASS** | Doctor can view generated slots, toggle availability, and select open slots for reschedule. |
| **CareID_CR-04** | Appointment Booking & Search: Enable patient discovery and appointment management | Create/manage slots; accept/manage bookings; appointment reminders | `appointments_overview_screen.dart`, `appointment_details_screen.dart` | `GET /appointments/doctor/my-appointments`<br>`POST /appointments/:id/reschedule` | **PARTIAL** | Doctor app allows accepting, rescheduling, and cancelling visits. Silently falls back to mock appointments on error. |
| **CareID_CR-05** | Referral Management: Enable doctors to refer patients to other specialists | Refer patients to another doctor; incoming referral triage | `create_referral_screen.dart`, `referral_dashboard_screen.dart`, `incoming_referral_screen.dart` | `POST /referrals`<br>`GET /referrals/my-incoming` | **PASS** | 5 dedicated screens; verified end-to-end against `PatientReferral` backend controller and database. |
