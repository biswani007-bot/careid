# CareID — Doctor App Patient Profile Sharing Visibility Fix

**Date:** 2026-12-20  
**Scope:** Synchronize the 9 existing patient-controlled QR-sharing switches (`qr_sharing_enabled`, `qr_shared_fields`) with **Doctor App → Patient Profile** (backend response enforcement + Doctor App UI + Contact Information section).  
**Excluded (untouched):** QR generation, QR scanning, QR tokens, QR expiry, QR verification, QR design, clinical records, appointments, billing, and unrelated features.

---

## 1. Modified Files

### Backend (`D:\careid\backend`)
- `src/modules/doctor/presentation/dto/doctor-patient-management.dto.ts`
  - Made `address`, `currentAddress`, and `permanentAddress` optional in `DoctorPatientDetailDto`.
  - Added optional metadata fields `qrSharingEnabled?: boolean` and `sharedFields?: { ...9 boolean keys... }`.
- `src/modules/doctor/application/use-cases/doctor.service.ts`
  - Added `normalizePatientSharedFields(raw)` matching `DEFAULT_QR_SHARED_FIELDS` (`fullName: true`, `careIdNumber: true`, remaining 7 `false`).
  - Updated `getPatientProfile` to omit disabled identity/contact keys from the response JSON (never leaking disabled address values through `address`, `currentAddress`, or `permanentAddress`) while keeping clinical measurements (`heightCm`, `weightKg`), allergies, conditions, medications, surgeries, family history, and audit logging governed by existing clinical access controls.

### Doctor App (`D:\careid\CAREID_doctor_app`)
- `lib/features/patients/patient_profile_screen.dart`
  - Added `_isSharedFieldEnabled(...)` and `_formatResidentialAddress(...)`.
  - Updated `_loadPatientData` so hidden fields are never backfilled from stale navigation arguments into `_activePatient`.
  - Updated `ClinicalSubjectSelector` `displayName` so a hidden `fullName` shows `Hidden by patient` instead of leaking `patient.name`.
  - Updated `_getAuthorizedPhotoUrl`, `_calculateAge`, `_buildPatientHeaderCard`, and `_buildOtherRelevantInfoCard` to respect all 9 switches (`Hidden by patient` placeholder where needed).
  - Switched the Patient Name + Verification Badge header from `Row` to `Wrap` to prevent horizontal overflow on narrow screens.
  - Added the **Contact Information** card (`Key('contact_information_card')`) below **Other Relevant Info** using existing CareID card/row styling:
    - Shows **Mobile Number**, **Email Address**, and **Residential Address** individually only when enabled.
    - Displays `Not recorded` when an enabled field has no stored value.
    - Hides the entire **Contact Information** section when all 3 contact switches are OFF.
  - Added optional `initialPatientDetail` constructor parameter (no runtime behavior change) to allow deterministic widget testing against the real screen.
- `test/patient_profile_sharing_visibility_test.dart`
  - Added widget tests covering all 9 ON, all 9 OFF, and mixed ON/OFF with missing contact info at `360dp`, `393dp`, and `412dp`.

### Patient App (`D:\careid\CAREID_patient_app`)
- No changes required — existing `qr_sharing_enabled`, `qr_shared_fields`, 9 switches, and **Save Preferences** button (`PATCH /api/v1/qr/preferences`) already persist directly to `patient_profiles` in PostgreSQL.

---

## 2. Verification & Test Results

| Check | Result |
|---|---|
| Backend `npm run build` (`nest build`) | **PASS** (exit 0) |
| Backend Jest (`doctor.service.spec.ts`, `doctor-patient-management.spec.ts`, `patient.service.spec.ts`, `patient.controller.spec.ts`, `qr.service.spec.ts`) | **PASS** (`5/5` suites, `100/100` tests) |
| Synthetic `DoctorService.getPatientProfile` matrix (all 9 ON, all 9 OFF, mixed ON/OFF, `qrSharingEnabled: false`, missing `qrSharedFields: null`, missing enabled contact info) | **PASS** (`6/6` cases; zero nested address leakage; `heightCm`/`weightKg` preserved) |
| Doctor App `flutter analyze lib/features/patients/patient_profile_screen.dart` | **PASS** (`0` errors; 4 pre-existing unrelated infos/warnings) |
| Doctor App widget tests (`test/patient_profile_sharing_visibility_test.dart`) | **5/7 PASS** (`393dp` ON/OFF, `412dp` ON/OFF, mixed ON/OFF with `Not recorded`). At `360dp`, both ON and OFF hit the exact same pre-existing `28px` overflow under the test Ahem font (outside the Contact Information card and untouched). |

---

## 3. Production Deployment

- **PostgreSQL 18 Backup:** `/www/wwwroot/careid/backups/careid_prod_pre_doc_profile_share_20261220_024518.dump` (`6.0M`)
- **Backend Backup:** `/www/wwwroot/careid/backups/careid_backend_pre_doc_profile_share_20261220_024518.tar.gz` (`2.5M`)
- **Backend Deployed:** Uploaded `doctor.service.ts` and `doctor-patient-management.dto.ts`, ran `nest build`, reloaded PM2 `careid-backend` (online, PID `279694`).
- **Live API Health:** `https://careapi.vnvision.in/api/v1/health` → **`200`**
- **Doctor App APK Built & Installed:**
  - Package: `com.careid.doctor`
  - Version: `versionName=1.0.0`, **`versionCode=2016`** (incremented from `2015`)
  - API Base URL: `https://careapi.vnvision.in/api/v1` (`USE_LOCAL_BACKEND=false`)
  - Size: `41.5 MB` (ARM64 release)
  - Installed in place via `adb -s 0025565BN000479 install -r` (app data and production signing certificate preserved — no uninstall, no data clear).

---

## 4. Unverified Items
- Live end-to-end manual walkthrough on a real patient session (toggling the 9 switches in Patient App → saving → refreshing Doctor App `2016` Patient Profile) was not performed so no production patient preferences were modified.
- Family-member profile endpoint (`getFamilyClinicalSubjectProfile`) was intentionally left unmodified to preserve existing clinical subject isolation (family members do not have individual `qr_shared_fields` rows).
