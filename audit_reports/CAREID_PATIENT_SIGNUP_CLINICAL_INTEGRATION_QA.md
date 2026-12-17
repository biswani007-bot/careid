# CareID Patient Signup & Clinical Profile Integration — QA Report

**Date:** 2026-12-17  
**Environment:** Local Integration (`http://127.0.0.1:3001/api/v1`, `http://localhost:5173`, `careid_integration_db`)  
**Physical Android Device:** `0025565BN000479` (`A001T`, Android 16 / API 36)  
**Evidence Directory:** [patient_signup_clinical_integration](file:///D:/careid/audit_reports/evidence/patient_signup_clinical_integration)

---

## 1. Summary of Implemented Changes

### Patient App (`D:\careid\CAREID_patient_app`)
- **`lib/features/onboarding/presentation/pages/health_info_page.dart`**:
  - Medical History defaults to UI-only `None of these` (not persisted unless touched/confirmed); `'Other'` opens custom condition dialog; mutual exclusivity preserved; deferred `TextEditingController.dispose()` (`350ms`) fixes `_dependents.isEmpty` debug assertion on dialog close.
  - Allergies default to UI-only `No known allergies`; `'Other'` opens custom allergy dialog; clearing recorded allergies prompts confirmation.
  - Current Medications starts unconfirmed (`_noMedications = false`); supports Add/Edit/Remove with confirmation before clearing.
  - Previous Surgeries (`Add Procedure`) validates non-future `Year *` and `Month` (`Unknown` or `January`–`December`), supporting Edit/Remove and confirmation before clearing.
  - Family Health History supports `'Other'` custom condition dialog and `'None known'` mutual exclusivity.
- **`lib/features/onboarding/presentation/pages/add_insurance_page.dart`**, **`lib/features/insurance/presentation/pages/insurance_camera_capture_page.dart`**, **`lib/features/records/presentation/pages/captured_document_preview_page.dart`**, **`lib/features/insurance/presentation/pages/insurance_ocr_processing_page.dart`**, **`lib/features/insurance/presentation/pages/insurance_manual_review_page.dart`**, **`lib/core/routing/app_routes.dart`**:
  - Replaced `_openCameraSimulator()` with real navigation to `InsuranceCameraCapturePage` (`fromOnboarding: true`), forwarding through preview, OCR processing, and manual review.
  - When `fromOnboarding` is true, `InsuranceManualReviewPage` saves with `'status': 'DRAFT'` (pending verification, not auto-marked `ACTIVE`) and returns to `AddInsurancePage`.
- **`lib/features/auth/presentation/pages/create_account_page.dart`** & **`lib/features/onboarding/presentation/pages/privacy_consents_page.dart`**:
  - Added tappable `Terms of Service` and `Privacy Policy` links on `CreateAccountPage` opening `TermsPrivacyPolicyPage` (`GET /cms/policies`).
  - `PrivacyConsentsPage` loads real published policies (`CareID Master Terms of Service v3.1`, `HIPAA & Patient Data Privacy Policy v2.4`) from `GET /cms/policies`, displays an honest Spanish notice when viewed in `ESP`, requires explicit non-preselected acceptance, and sends `termsAccepted`, `termsVersion`, `privacyAccepted`, `privacyVersion`, `consentTimestamp`, `allowHealthStorage`, and `allowSharing` to `POST /patients/onboarding/complete`.
- **`lib/features/profile/data/demo_patient_profile_store.dart`** & **`lib/features/profile/presentation/pages/medical_information_summary_page.dart`**:
  - Added and rendered `CURRENT MEDICATIONS`, `SURGICAL HISTORY` (preserving month & year), and `FAMILY HEALTH HISTORY`.

### Backend (`D:\careid\backend`)
- **`src/modules/patient/presentation/dto/update-medical-summary.dto.ts`**: Added optional `month?: string` to `PatientSurgeryItemDto`.
- **`src/modules/patient/application/use-cases/patient.service.ts`**: Preserved `month` in `updateMedicalSummary` (`previousSurgeries`), and updated `completeOnboarding(userId, body)` to persist `SecurityConsentRecord` rows (`TERMS_OF_SERVICE_ACCEPTANCE`, `PRIVACY_POLICY_ACCEPTANCE`, `ONBOARDING_HEALTH_DATA_STORAGE`, `ONBOARDING_PROVIDER_DATA_SHARING`).
- **`src/modules/doctor/presentation/dto/doctor-patient-management.dto.ts`** & **`src/modules/doctor/application/use-cases/doctor.service.ts`**: Exposed `currentMedications`, `previousSurgeries`, and `familyHealthHistory` in `getPatientProfile`.

### Doctor App & Doctor Web (`D:\careid\CAREID_doctor_app`, `D:\careid\doctor_web`)
- **`CAREID_doctor_app/lib/features/patients/patient_profile_screen.dart`**: Added `_buildPatientReportedClinicalHistoryCard()` displaying `Medical History`, `Current Medications (Patient-Reported)`, `Previous Surgeries`, and `Family Health History`.
- **`doctor_web/src/services/patientService.ts`**, **`PatientProfilePage.tsx`**, **`PatientMedicalHistoryPage.tsx`**: Added and rendered `currentMedications` (labeled `Patient-Reported`), `previousSurgeries` (with month/year), and `familyHealthHistory`.

---

## 2. Verification Results

| Check | Scope | Result | Notes |
|---|---|---|---|
| Backend Jest (`health-onboarding.spec.ts`) | `UpdateMedicalSummaryDto` (`month`/`year`, bounds) | **PASS** (2/2) | Verified `month: 'March'` & `year: '2020'` with `forbidNonWhitelisted: true` |
| Backend Jest (`patient.service.spec.ts`, `doctor-patient-management.spec.ts`) | Patient & Doctor services | **PASS** (44/44 combined across 3 suites) | Run prior to final 1-line `notes` removal in `patient.service.ts`; live API E2E re-verified after rebuild |
| Flutter Widget Tests (`test/signup_and_health_info_test.dart`) | `CreateAccountPage`, `HealthInfoPage`, `PrivacyConsentsPage`, `MedicalInformationSummaryPage` | **PASS** (5/5) | Verified fields, dialogs, ToS/Privacy validation, and clinical history cards |
| Flutter Analyze (`privacy_consents_page.dart`) | Patient App onboarding consents | **PASS** (0 issues) | — |
| Flutter Analyze (`CAREID_doctor_app/lib/features/patients/patient_profile_screen.dart`) | Doctor App patient profile | **PASS** (0 errors) | 3 pre-existing info/warnings unrelated to changes |
| Doctor Web Build (`tsc -b && vite build`) | TypeScript & Vite production bundle | **PASS** | Built inside `careid-integration-doctor-web` and locally |
| Live API + DB E2E Check | `otp/request` → `otp/verify` (`123456`) → `patients/register` → `medical-summary` → `onboarding/complete` → `patients/me/full` → `security_consent_records` | **PASS** | Verified `month: "March"` preserved and 4 `GRANTED` rows written to `security_consent_records` (`version:3.1`, `version:2.4`) |
| Doctor API Check (`GET /doctors/patients/:id`) | Authorized doctor (`+16505550003`) | **PASS** | `currentMedications`, `previousSurgeries`, `familyHealthHistory` present in response |
| Doctor Web Live Browser QA (`http://localhost:5173`) | Login as Dr. Sarah Jenkins → Patient Profile & Longitudinal Medical History | **PASS** | 0 console errors, 0 failed API requests after login; `Patient-Reported` clinical cards rendered ([final_step_28.png](file:///C:/Users/biswa/.gemini/antigravity/brain/5ca46284-2234-4c89-8f0e-ee56051cd926/browser_evidence/58c959f0-68aa-4e30-b779-c9e0911cbd4c/final_step_28.png)) |
| Physical Device QA (`0025565BN000479`) — Create Account & CMS Links | `CreateAccountPage` + `Terms & Privacy Policy` link | **PASS** | Loaded `CareID Master Terms of Service v3.1` & `HIPAA & Patient Data Privacy Policy v2.4` ([03_create_account_terms.png](file:///D:/careid/audit_reports/evidence/patient_signup_clinical_integration/03_create_account_terms.png)) |
| Physical Device QA (`0025565BN000479`) — `HealthInfoPage` | Custom condition, allergy, medication, surgery (`January 2021`), family history | **PASS** | Deferred controller dispose resolved dialog crash; persisted and displayed in `MedicalInformationSummaryPage` |
| Physical Device QA (`0025565BN000479`) — `AddInsurancePage` Camera Launch | `Open Camera` button | **PARTIAL** | Verified `Open Camera` launches real `Scan Card` (`InsuranceCameraCapturePage`, [09_add_insurance.png](file:///D:/careid/audit_reports/evidence/patient_signup_clinical_integration/09_add_insurance.png)); full physical card OCR capture & save not executed without physical card image |
| Physical Device QA (`0025565BN000479`) — `PrivacyConsentsPage` & `CareID is ready` | `View Terms`, `View Policy`, `Accept & Continue` | **PASS** | Displayed CMS `v3.1` & `v2.4` modals ([11_cms_terms_modal.png](file:///D:/careid/audit_reports/evidence/patient_signup_clinical_integration/11_cms_terms_modal.png), [12_cms_privacy_modal.png](file:///D:/careid/audit_reports/evidence/patient_signup_clinical_integration/12_cms_privacy_modal.png)), completed Step 6 ([13_medical_info_persisted.png](file:///D:/careid/audit_reports/evidence/patient_signup_clinical_integration/13_medical_info_persisted.png)) |
| Physical Device QA (`0025565BN000479`) — Doctor App UI | `CAREID_doctor_app` | **NOT VERIFIED** | Static analysis (`0 errors`) and backend `GET /doctors/patients/:id` verified; Doctor App APK was not installed/run on device in this session |
