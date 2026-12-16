# CareID Patient App — Bugs #11–15 & Doctor Chat Physical Device QA Report

**Date:** 2026-12-16  
**Target App:** `D:\careid\CAREID_patient_app` (`applicationId`: `com.example.care_id_doctor_app`)  
**Device Model / OS:** `A001T` (`GalaxianIND`), Android 16 (API 36), `android-arm64`  
**Device ID:** `0025565BN000479`  
**Local Backend:** `http://127.0.0.1:3001/api/v1` (`careid-integration-backend` Up/healthy, `HTTP 200` on `/api/v1/health`, forwarded via `adb -s 0025565BN000479 reverse tcp:3001 tcp:3001`)  

---

## Summary Matrix

| Item | Description | Status |
|---|---|---|
| **Bug #11** | Incomplete Spanish translation | **PARTIAL** |
| **Bug #12** | Emergency warning snackbar persists across screens | **PASS** |
| **Bug #13** | Patient height, weight & hardcoded timestamp in Medical Information | **PASS** |
| **Bug #14** | Incorrect application version (`v3.4.2 (Production)`) | **PASS** |
| **Bug #15** | Hardcoded record sync (`12m ago`) and unsupported badges (`Family Vault Active`, `HIPAA Compliant`) | **PASS** |
| **Doctor Chat** | Restore dedicated `Doctor Chat` (`Chat con el médico`) button in Doctor section | **PASS** |

---

## 1. Root Cause & Before/After Behavior

### Bug #11 — Incomplete Spanish Translation (**PARTIAL**)
- **Root Cause:** `AppLocaleManager` (`app_locale_manager.dart`) lacked keys for newly updated/added screens (Doctor Chat, Medical Information body measurements, Records sync/badges, Support Center, Terms & Privacy Policy), and many existing screens still had hardcoded English literals instead of `context.tr(...)`.
- **Fix & Device Verification (`after_bug11_spanish_profile.png`, `after_bug11_spanish_doctor.png`, `after_bug13_medical_info.png`):**
  - Added Spanish/English keys to `AppLocaleManager` and wired `context.tr(...)` across `DoctorsPage` (`Médicos / Proveedores`, `Chat con el médico`, `Encuentra y gestiona médicos conectados a CareID`), `MedicalInformationSummaryPage` (`Resumen de bóveda`, `Última actualización`, `MEDIDAS CORPORALES`, `Estatura`, `Peso`, `No registrado`), `HealthRecordsLandingPage` (`Última sinc.`, `No disponible`), `ProfileSettingsHubPage` (`Sesiones activas`, `42 sesiones activas`), `SupportCenterPage` (`Centro de soporte`, `Nuevo ticket`, `Aún no hay tickets de soporte`), and `TermsPrivacyPolicyPage` (`Términos y política de privacidad`).
  - Verified live EN ↔ ESP toggle updates UI immediately without logout, and `SharedPreferences` persists `'selected_language'`.
- **Remaining Untranslated Screens/Strings (why status is PARTIAL):** Secondary detail/sub-screens across `records`, `appointments` booking flow, `insurance`, `family` creation/permissions, `emergency`, and `ProfileSettingsHubPage` `Delete Account` subtitle still contain hardcoded English strings.

### Bug #12 — Emergency Warning Snackbar Persists
- **Root Cause:** `EmergencyCenterPage` displayed `SnackBar`s via the root `ScaffoldMessenger` without clearing them when leaving the route.
- **Fix & Verification:** Stored `ScaffoldMessenger.maybeOf(context)` in `didChangeDependencies()` and scheduled `messenger.clearSnackBars()` (guarded by `messenger.mounted`) in `deactivate()`. Verified in `bugs_11_to_15_and_doctor_chat_test.dart` (`Bug 12` test passed) and exercised SOS flow on device (`after_bug12_emergency_screen.png`, `after_bug12_emergency_snack.png`).

### Bug #13 — Patient Height, Weight and Timestamp
- **Root Cause:** `DemoPatientProfileStore` did not parse `heightCm`, `weightKg`, or `updatedAt` from `GET /patients/me/full`, and `MedicalInformationSummaryPage` hardcoded `'Last updated: Today, 10:45 AM'` without rendering a measurements card.
- **Fix & Verification (`after_bug13_medical_info.png`):**
  - `DemoPatientProfileStore` now parses `heightCm`, `weightKg`, and `updatedAt` (converted `.toLocal()`) from `/patients/me/full`.
  - `MedicalInformationSummaryPage` displays the real formatted `updatedAt` timestamp (`Dec 16, 2026 • 18:40`) and a **Body Measurements** card showing `Height` (`cm`) and `Weight` (`kg`), or `Not recorded` / `No registrado` when absent.

### Bug #14 — Incorrect Application Version and Environment
- **Root Cause:** `ProfileSettingsHubPage` hardcoded `'v3.4.2 (Production)'`.
- **Fix & Verification (`after_bug14_version.png`):**
  - Added `MethodChannel('com.careid.patient/app_info')` in `MainActivity.kt` reading Android `PackageManager.getPackageInfo(packageName, 0).versionName`.
  - Combined with `ApiConstants.isUsingLocalBackend ? 'Local Integration' : 'Production'`.
  - Verified on device: Profile Hub displays `v1.0.0 (Local Integration)`.

### Bug #15 — Record Synchronization & Status Badges
- **Root Cause:** Multiple Records screens hardcoded `'12m ago'`, `'Family Vault Active'`, `'HIPAA Compliant'`, and `'Last updated: Oct 05, 2023'`.
- **Fix & Verification (`after_bug15_record_details_hub.png`, `after_bug15_health_records.png`):**
  - Replaced `'12m ago'` with `'Unavailable'` (`context.tr('unavailable')`) across `HealthRecordsLandingPage`, `MedicalRecordsPage`, `DentalRecordsPage`, and `VisionRecordsPage`.
  - Replaced `'Family Vault Active'` and `'HIPAA Compliant'` with `'CareID Health Vault'` and `'Encrypted Access'` in `RecordDetailsHubPage`, removed `'• HIPAA Compliant'` in `HealthRecordsLandingPage` & `UploadMedicalRecordPage`, and replaced `'Last updated: Oct 05, 2023'` with `_argData?.serviceDate ?? 'Not available'` in `VisionRecordDetailPage`.

### Additional Requirement — Doctor Chat Button (**PASS**)
- **Implementation:** Added a `Doctor Chat` (`Chat con el médico` in Spanish) button in `DoctorsPage` header (`_buildHeader()`) that pushes `AppRoutes.liveChat` (`Messages` screen).
- **Device Verification (`after_doctor_chat_button.png`, `after_doctor_chat_screen.png`):**
  - `Doctor Chat` button is visible in the Doctor tab, opens the existing `Messages` screen with authorized conversation (`Dr. Sarah Jenkins, MD`), supports back navigation, and leaves `Support Center` separate.

---

## 2. Files Modified
- `D:\careid\CAREID_patient_app\android\app\src\main\kotlin\com\example\care_id_doctor_app\MainActivity.kt`
- `D:\careid\CAREID_patient_app\lib\core\localization\app_locale_manager.dart`
- `D:\careid\CAREID_patient_app\lib\features\appointments\presentation\pages\doctors_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\emergency\presentation\pages\emergency_center_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\profile\data\demo_patient_profile_store.dart`
- `D:\careid\CAREID_patient_app\lib\features\profile\presentation\pages\medical_information_summary_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\profile\presentation\pages\profile_settings_hub_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\profile\presentation\pages\support_center_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\profile\presentation\pages\terms_privacy_policy_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\health_records_landing_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\medical_records_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\dental_records_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\vision_records_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\record_details_hub_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\upload_medical_record_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\vision_record_detail_page.dart`
- `D:\careid\CAREID_patient_app\test\bugs_11_to_15_and_doctor_chat_test.dart` (new)

## 3. Backend Changes
- None required.

---

## 4. Validation, Build & Device Verification
- **`flutter test test/bugs_11_to_15_and_doctor_chat_test.dart test/bugs_6_to_10_regression_test.dart test/patient_p1_fixes_test.dart test/family_member_photo_test.dart`:** **22/22 PASSED** (`All tests passed!`).
- **`flutter build apk --debug --dart-define=USE_LOCAL_BACKEND=true`:** **SUCCEEDED**.
- **`adb -s 0025565BN000479 install -r`:** **Success** (`com.example.care_id_doctor_app` launched with existing session preserved).

## 5. Screenshots (`D:\careid\audit_reports\evidence\patient_app_bugs_11_to_15\`)
- Doctor Chat: `after_doctor_chat_button.png`, `after_doctor_chat_screen.png`
- Bug #11 (Spanish): `after_bug11_spanish_profile.png`, `after_bug11_spanish_doctor.png`
- Bug #12 (Emergency): `after_bug12_emergency_screen.png`, `after_bug12_emergency_snack.png`
- Bug #13 (Measurements & Timestamp): `after_bug13_medical_info.png`
- Bug #14 (Version): `after_bug14_version.png`
- Bug #15 (Records Sync & Badges): `after_bug15_record_details_hub.png`, `after_bug15_health_records.png`
