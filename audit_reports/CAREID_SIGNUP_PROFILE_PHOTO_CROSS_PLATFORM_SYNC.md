# CareID — Patient Profile Photo Upload & Cross-Platform Synchronization Report

**Date:** 2026-12-14  
**Environment:** Local Docker `careid-local-integration` (`http://127.0.0.1:3001/api/v1`), Android device `0025565BN000479`

---

## 1. Phase 1 Audit — Existing Single-Source-of-Truth Photo Architecture
- **Backend (`D:\careid\backend`):**
  - Existing upload endpoint: `POST /api/v1/patients/me/photo` (magic-byte validation for JPEG/PNG/WebP, max 5MB, safe server-generated filename `patient-<profileId>-<ts>-<rand>.<ext>`, private storage in `data/uploads/photos` or B2).
  - Existing serve endpoint: `GET /api/v1/patients/me/photo/file/:filename` with strict RBAC:
    - Owner patient: allowed only when filename starts with `patient-${profile.id}-`
    - Doctor / Practitioner / Veterinarian: verified via `doctorAccessService.verifyClinicalRelationship(...)`
    - Admin / Super Admin / Staff / Facility Admin: allowed
    - Unauthorized / other patient: `401` / `403`
    - Private cache headers: `Cache-Control: private, no-store, max-age=0, must-revalidate`, `X-Content-Type-Options: nosniff`.
  - No new database column or storage mechanism was created.
- **Patient App (`D:\careid\CAREID_patient_app`):**
  - Reused existing `ImagePicker`, `PatientProfileService.instance.uploadPhotoFile(...)`, `CareIDAvatarImage`, and `DemoPatientProfileStore`.
- **Doctor App (`D:\careid\CAREID_doctor_app`):**
  - Already reads `photoUrl` via `patient_avatar_helper.dart` across dashboard, appointments, and patient profile.
- **Doctor Web (`D:\careid\doctor_web`):**
  - Already renders `<PatientAvatar photoUrl={...} />` via authenticated blob loader `loadAuthenticatedPhotoUrl` across Patient Directory, Patient Profile, Medical Records, and Treatment Offers.
- **Admin Web (`D:\careid\Admin_web`):**
  - Already maps `profileData?.photoUrl` in `src/services/patientService.ts` and renders it in `AdminPatientProfile`.
  - **Bug fixed:** `Admin_web/src/services/patientService.ts` previously risked constructing a double `/api/v1/api/v1/patients/me/photo/file/...` URL when `rawPhoto` already started with `/api/v1/`.

---

## 2. Changes Implemented
- **Patient App — `lib/features/auth/presentation/pages/create_account_page.dart`:**
  - Added optional circular **Profile Photo Selector** (`signup_profile_photo_selector`) below the CareID header and above `Full Name`.
  - Supports Choose from Gallery, Take Photo (via existing `image_picker`), preview, change photo, remove photo, and 5 MB validation.
  - Profile photo remains optional; passes `photoBytes`, `photoFilename`, and `photoMimeType` to `mobile_number_page.dart` (never uploads before authentication).
- **Patient App — `lib/features/auth/presentation/pages/mobile_number_page.dart`:**
  - Uploads selected photo via existing `POST /patients/me/photo` **after** OTP verification & `/patients/register`.
  - Never blocks account creation if the optional upload fails; displays a clear message allowing retry in Profile.
  - Refreshes `DemoPatientProfileStore.instance.loadFromBackend()`.
- **Admin Web — `src/services/patientService.ts`:**
  - Prevented duplicate `/api/v1/api/v1/` prefix when resolving relative `/api/v1/patients/me/photo/file/...` photo URLs.
- **Patient App Tests — `test/signup_and_health_info_test.dart`:**
  - Added assertions verifying `signup_profile_photo_selector`, `Add Profile Photo`, and `Optional`.

---

## 3. Verification Matrix

| Check | Status | Evidence |
|---|---|---|
| Live photo endpoint — Unauthenticated `GET` | **PASS** | `401` |
| Live photo endpoint — Owner patient `GET` | **PASS** | `200`, `329,628` bytes, `image/png` |
| Live photo endpoint — Other patient `GET` | **PASS** | `403` (cross-patient isolation verified) |
| Patient App `flutter analyze` | **PASS** | `No issues found!` |
| Patient App `signup_and_health_info_test.dart` + `emergency_center_patient_profile_test.dart` | **PASS** | **7/7 PASS** |
| Admin Web `npm run build` (`tsc -b && vite build`) | **PASS** | Exited 0 |
| Doctor App & Doctor Web existing `photoUrl` wiring | **PASS (audited)** | Already uses `patient_avatar_helper.dart` & `<PatientAvatar>` with authenticated fetch |
| Physical Android APK build & install (`adb install -r`) | **PASS** | `Success` on `0025565BN000479` (app data preserved) |
| Physical Android live gallery pick + signup photo upload | **NOT VERIFIED** | Requires manual image selection on device; existing photos untouched |
| Live Doctor Web / Admin Web visual photo render for newly uploaded synthetic account | **NOT VERIFIED** | Not run to avoid creating extra synthetic accounts or overwriting existing photos |
