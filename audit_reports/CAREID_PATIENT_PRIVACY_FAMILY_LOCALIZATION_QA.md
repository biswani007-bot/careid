# CareID — Patient App Functional, Privacy, Family Permissions & Localization QA Report

**Date:** 2026-12-16  
**Project Root:** `D:\careid`  
**Local Integration API:** `http://127.0.0.1:3001/api/v1` (`careid-integration-backend` rebuilt & healthy, `HTTP 200`)  
**Physical Android Device:** `0025565BN000479` (`A001T` / `GalaxianIND`, Android 16 / API 36)  
**Evidence Directory:** `D:\careid\audit_reports\evidence\patient_app_privacy_family_localization\`

---

## A. Root Cause Analysis

| Task | Existing Behavior & Root Cause | Modified Files | Security / Functional Impact |
|---|---|---|---|
| **Task 1 — Spanish Localization** | `login_page.dart`, `otp_verification_page.dart`, `payment_options_page.dart`, and `member_permissions_sharing_page.dart` contained hardcoded English strings; `otp_verification_page.dart` `'Verificar y continuar'` overflowed by 31px on 360dp width. | `app_locale_manager.dart`, `login_page.dart`, `otp_verification_page.dart`, `payment_options_page.dart`, `member_permissions_sharing_page.dart` | Full EN/ESP translation via `AppLocaleManager` + `Flexible` overflow guards. |
| **Task 2 — Payment Options** | `PaymentOptionsPage` was a static `StatelessWidget` displaying hardcoded `'2 offers ready'`, `'0% APR eligible'`, `'Up to 20% off'`, and `InsuranceAssets.avatarUserHub`. | `payment_options_page.dart` | Converted to `StatefulWidget` querying `/patients/treatment-offers`, `/financing/options`, and `/cash-discounts/facilities`; displays real counts or neutral labels. |
| **Task 3 — Remove `PUBLIC` Visibility** | `security_privacy_controls_page.dart` listed `Public` in dropdown; `UpdatePreferencesDto` lacked `@IsIn(['PRIVATE', 'CARE_TEAM'])`. PostgreSQL audit confirmed all 695 `patient_profiles` rows were already `PRIVATE` (0 `PUBLIC`). | `security_privacy_controls_page.dart`, `update-preferences.dto.ts`, `patient.service.ts` | Rejects `PUBLIC` at DTO validation (HTTP 400), normalizes any legacy `PUBLIC` to `PRIVATE` in `mapToFullProfile`, and removes `Public` from UI. |
| **Task 4 — Functional Profile Visibility & QR Auth** | `QrService.verifyQrPayload` returned `isValid: true` and full `patient` / `familyMember` / `guardian` PII even when `clinicalAccess.granted === false` (`PATIENT_IDENTITY` and `DEPENDENT_IDENTITY`). | `qr.service.ts` | Evaluates `clinicalAccess` before building patient/dependent summaries; returns `isValid: false, status: 'CLINICAL_ACCESS_DENIED', errorCode: 'CLINICAL_ACCESS_DENIED', patient: undefined` when unauthorized. |
| **Task 5 — Insurance Status** | `demo_patient_profile_store.dart` only read `verificationStatus` (`PENDING`), ignoring policy `status` (`ACTIVE`) and `expiryDate`; `patient.repository.ts` also returned SELF's insurance when `familyMemberId` was set. | `demo_patient_profile_store.dart`, `profile_settings_hub_page.dart`, `patient.repository.ts` | Distinguishes `Active` (`VERIFIED`/`APPROVED`), `Pending Verification` (active policy with `PENDING` verification), `Expired`, `Inactive`, and `Pending` (no card); isolates family-member dashboards from SELF insurance. |
| **Task 6 — Add Family Member Permissions** | `AddFamilyMemberReviewPage._onSendInvitation` omitted `permissions` from `POST /family/invitations`; `FamilyService.acceptInvitation` blocked invitees (`403`) and did not create `ConsentRecord`s; `MedicalRecordService`, `DentalService`, and `VisionService` did not check `ConsentRecord` categories. | `schema.prisma` (`family_consents.permissions`, `temporary_duration_days`), `invitation.dto.ts`, `family.repository.ts`, `family.service.ts`, `clinical-subject-scope.service.ts`, `medical-record.service.ts`, `dental.service.ts`, `vision.service.ts`, `family_service.dart`, `add_family_member_review_page.dart` | Invitations store permissions & duration; invitee acceptance creates `FamilyMember` + `ConsentRecord`s with backend-computed `expiresAt`; record services enforce active, non-expired `MEDICAL_RECORDS`, `DENTAL_RECORDS`, and `VISION_RECORDS` consents. |
| **Task 7 — Manage Permissions** | `MemberPermissionsSharingPage` did not reset switches when `memberConsents` was empty, did not update existing consents when `Temporary Access` toggled, and ignored `ApiResponse.isSuccess` errors on save / `Share with Doctor`. | `member_permissions_sharing_page.dart` | Loads exact consent state from backend, checks `isSuccess` before showing confirmation, updates/revokes consents accurately, and enforces doctor-sharing response checks. |
| **Task 8 — Hardcoded Profile Photos** | 7 Insurance/Financing pages used `InsuranceAssets.avatarUserHub`; 5 Family pages used `patient_avatar.png`, `doctor_male_avatar.png`, or `user_avatar_sarah.png`. | `payment_options_page.dart`, `insurance_financing_hub_page.dart`, `treatment_offers_page.dart`, `offer_accepted_confirmation_page.dart`, `offer_rejected_confirmation_page.dart`, `offer_status_history_page.dart`, `uninsured_status_page.dart`, `member_permissions_sharing_page.dart`, `invitation_sent_page.dart`, `family_consent_requests_page.dart`, `shared_medical_records_page.dart`, `family_member_list_page.dart` | Replaced all hardcoded avatars with `CareIDAvatarImage` + `DemoPatientProfileStore.instance` (for authenticated patient) and `FamilyMemberAvatar` (for family members). |
| **Task 9 — Display Names & Header Overflow** | `Manage Permissions` truncated to `Manage Permi...`; synthetic UUIDs like `[SYNTHETIC RX09 <uuid>]` cluttered names; `Save Permissions` button overflowed by 5.6px at 360dp. | `member_permissions_sharing_page.dart` | Uses `Expanded` + `18px` header title, `_formatMemberDisplayName` strips bracketed UUID tags with `'Family Member'` fallback, wraps names safely (`maxLines: 2`), and uses `Flexible` on `Save Permissions`. |

---

## B. Localization Audit
- **Screens Updated & Audited:** `LoginPage`, `OtpVerificationPage`, `PaymentOptionsPage`, `ProfileSettingsHubPage`, `SecurityPrivacyControlsPage`, `MemberPermissionsSharingPage`, `HealthRecordsLandingPage`, `MedicalRecordsPage`, `DentalRecordsPage`, `VisionRecordsPage`.
- **Verification:**
  - `test/privacy_family_localization_test.dart`: Confirmed Spanish translations on `LoginPage`, `OtpVerificationPage`, and `PaymentOptionsPage` with zero untranslated English labels and zero layout overflow.
  - Physical device: Confirmed Spanish `Profile` (`04_spanish_profile.png`) and Spanish `Payment Options` (`06_spanish_payment_options.png`).
  - Note: Spanish `LoginPage` and `OtpVerificationPage` were verified via `flutter test` rather than logging out of the preserved device session.

---

## C. Profile Visibility & QR Authorization
- **Database:** `SELECT profile_visibility, COUNT(*) FROM patient_profiles GROUP BY profile_visibility;` → `PRIVATE | 695` (0 `PUBLIC` rows).
- **DTO & Service:** `UpdatePreferencesDto` enforces `@IsIn(['PRIVATE', 'CARE_TEAM'])`. `QrService.verifyQrPayload` denies unauthorized `DOCTOR` scans for both `PRIVATE` and `CARE_TEAM` patients (`isValid: false`, `errorCode: 'CLINICAL_ACCESS_DENIED'`, `patient: undefined`), while permitting authorized care-team doctors within active consent scope.
- **Doctor App & Doctor Web:** Doctor App `QrProcessingScreen` routes `CLINICAL_ACCESS_DENIED` to `AccessDeniedScreen`; Doctor Web `patientService.ts` uses `/doctors/patients` and `/doctors/patients/:id` guarded by `DoctorPatientAccessService`.

---

## D. Family Permissions
- **Storage & Acceptance:** `family_consents` stores `permissions` (JSONB) and `temporary_duration_days` (INTEGER). On `POST /family/invitations/:id/accept` (allowed for owner or matching-phone invitee), `FamilyService.acceptInvitation` creates the `FamilyMember` and `ConsentRecord` rows with `expiresAt` calculated from `acceptedAt`.
- **Enforcement:** `ClinicalSubjectScopeService.verifyFamilyMemberCategoryAccess` enforces active, non-expired `MEDICAL_RECORDS`, `DENTAL_RECORDS`, `VISION_RECORDS`, and `EMERGENCY_ACCESS` consents across `MedicalRecordService`, `DentalService`, and `VisionService`.
- **Live Device Verification:** `Manage Permissions` (`07_manage_permissions.png`, `08_permissions_saved.png`) loaded real backend consents, persisted toggle updates (`Permissions saved for Missing-data Family C`), and restored original state.

---

## E. Insurance Status
- **Source:** `GET /patients/me/dashboard` (`activeInsurance` from `insurance_policies`, isolated to `SELF`).
- **Mapping:** `VERIFIED`/`APPROVED` → `Active`; `ACTIVE` with `PENDING` verification → `Pending Verification`; `EXPIRED` or past `expiryDate` → `Expired`; `CANCELLED`/`SUSPENDED`/`INACTIVE`/`DRAFT`/`REJECTED` → `Inactive`; no policy → `Pending`.
- **Device Verification:** `01_profile_insurance_status.png` displays `Insurance: Pending Verification` for `PhaseThreeA Synthetic54928981` (who has active unverified policies `VHP-8924-54928`).

---

## F. Payment Options
- **Removed Hardcoded Values:** `'2 offers ready'`, `'0% APR eligible'`, `'Up to 20% off'`, and `InsuranceAssets.avatarUserHub`.
- **Live Backend Values (`06_spanish_payment_options.png`):**
  - Treatment Offers → `Sin ofertas pendientes` (0 pending offers from `/patients/treatment-offers`)
  - Financing Options → `6 planes disponibles` (6 plans from `/financing/options`)
  - Cash Discount Options → `4 centros verificados` (4 facilities from `/cash-discounts/facilities`)
  - Top-right avatar → Authenticated patient's actual profile photo.

---

## G. QA Results

| Check | Result |
|---|---|
| `flutter analyze` (11 modified/new files) | **PASS** — 0 errors (83 pre-existing info/warning lints) |
| `flutter test` (6 suites: `privacy_family_localization_test.dart`, `final_bug_batch_test.dart`, `bugs_11_to_15_and_doctor_chat_test.dart`, `bugs_6_to_10_regression_test.dart`, `patient_p1_fixes_test.dart`, `family_member_photo_test.dart`) | **PASS** — 38/38 tests passed |
| Backend Jest (`privacy-family-permissions.spec.ts`) | **PASS** — 7/7 tests passed |
| Backend Jest (`family.service.spec.ts`, `patient.service.spec.ts`, `dental.service.spec.ts`, `vision.service.spec.ts`) | **PASS** — 55/55 tests passed |
| Docker Backend (`careid-integration-backend`) | **PASS** — Rebuilt and running healthy (`HTTP 200`) |
| APK Build (`flutter build apk --debug --dart-define=USE_LOCAL_BACKEND=true`) | **PASS** — `build\app\outputs\flutter-apk\app-debug.apk` |
| Device Install (`adb -s 0025565BN000479 install -r`) | **PASS** — `Performing Streamed Install -> Success` |

### Captured Screenshots (`D:\careid\audit_reports\evidence\patient_app_privacy_family_localization\`)
1. `01_profile_insurance_status.png` — Profile Hub (`Insurance: Pending Verification`, real avatar)
2. `02_profile_visibility_dropdown.png` — Security & Privacy (`Private` and `Care Team` only; `Public` removed)
3. `04_spanish_profile.png` — Profile Hub in Spanish (`ESP`)
4. `05_treatment_financing.png` — Treatment Financing (authenticated patient avatar)
5. `06_spanish_payment_options.png` — Payment Options in Spanish (`Sin ofertas pendientes`, `6 planes disponibles`, `4 centros verificados`, real avatar)
6. `07_manage_permissions.png` — Manage Permissions (untruncated header, clean `'Missing-data Family C'` name, neutral fallback avatar)
7. `08_permissions_saved.png` — Manage Permissions live save confirmation (`Permissions saved for Missing-data Family C`)

---

## H. Final Status Summary

| Area | Status | Notes |
|---|---|---|
| Task 1 — Spanish Localization | **PASS** | `LoginPage`, `OtpVerificationPage`, `PaymentOptionsPage` verified in widget tests; `Profile` & `Payment Options` verified on device. |
| Task 2 — Payment Options | **PASS** | Verified in widget tests and on device (`06_spanish_payment_options.png`). |
| Task 3 — Remove `PUBLIC` Visibility | **PASS** | Verified in DTO tests, PostgreSQL (0 `PUBLIC` rows), and on device (`02_profile_visibility_dropdown.png`). |
| Task 4 — Functional Profile Visibility & QR Auth | **PASS** | Enforced in `QrService.verifyQrPayload` and verified via Jest (`privacy-family-permissions.spec.ts`). |
| Task 5 — Insurance Status | **PASS** | Verified on device (`01_profile_insurance_status.png`: `Pending Verification`). |
| Task 6 — Add Family Member Permissions | **PASS** | Enforced in backend (`FamilyService`, `ClinicalSubjectScopeService`, `MedicalRecordService`, `DentalService`, `VisionService`) and verified via Jest. |
| Task 7 — Manage Permissions | **PASS** | Verified on device (`07_manage_permissions.png`, `08_permissions_saved.png`). |
| Task 8 — Hardcoded Profile Photos | **PASS** | Replaced across all 12 Insurance & Family screens; verified on device. |
| Task 9 — Display Names & Header Overflow | **PASS** | Verified at 360dp in widget tests and on device (`07_manage_permissions.png`). |
