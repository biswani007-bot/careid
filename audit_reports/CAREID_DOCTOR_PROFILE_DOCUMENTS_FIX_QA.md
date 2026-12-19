# CareID — Doctor Profile, Credentials & Document Management Fix QA Report

**Date:** 2026-12-18  
**Reference Audit:** `D:\careid\audit_reports\CAREID_DOCTOR_PROFILE_CREDENTIALS_SYNC_AUDIT.md`  
**Base Git Commit:** `59abacd` (`fix(doctor-web): route Email OTP verification and resend in OtpLayout`, plus local changes in working tree)  
**Target Device:** `0025565BN000479` (`A001T`, `arm64-v8a`)

---

## 1. Confirmed Root Causes

1. **Primary Hospital Affiliation Desynchronization:** `doctor.repository.ts` (`findProfileByUserId`, `findDoctorById`, `updateDoctor`) omitted `facilities` from Prisma `include` blocks, and `doctor.service.ts` (`mapDoctor`) checked `f.isPrimary` instead of `f.assignmentType === 'PRIMARY'`. `GET /api/v1/doctors/me` returned `facilities: undefined`, causing Doctor App to display `"No primary hospital affiliated"` even though `doctor_facilities` in PostgreSQL had an active `PRIMARY` assignment to `Metro General Hospital`.
2. **Admin Web Fake Documents & Static Modal:** `AdminDoctorProfile.tsx` rendered three hardcoded placeholder rows (`Medical License`, `Identity Doc`, `Affiliation Letter`) whenever `GET /api/v1/doctors/:id/documents` returned `[]`, and `ViewDoctorDocDialog.tsx` displayed a static `"Verified Electronic Record"` modal with a hardcoded SHA-256 string and a `Download` button wired to `onClose`.
3. **Doctor App Credentials, Profile & Settings Defects:**
   - `doctor_profile_screen.dart` hardcoded `'State Medical Board'` instead of `profile.medicalCouncil` and wired `Edit Medical License` / `Renew Now` to stub `SnackBar`s.
   - `professional_credentials_screen.dart` mapped `primarySpecialization` to the `Certifications` card, lacked an `Upload Document` button inside `Submitted Documents`, lacked preview/download actions on uploaded documents, and lacked a regulated credential-update request flow.
   - `doctor_settings_hub_screen.dart` had a duplicate `Account Settings` card showing `SnackBar('Account Settings active')`.
4. **Signup Document Upload & Profile Photo Gaps:**
   - `doctor_registration_screen.dart` only stored picked filenames in `_uploadedDocs` without uploading bytes to the backend, and `doctor.service.ts` (`registerDoctor`) dropped `primaryFacilityId` and `licenseExpiryDate` and rejected `AFFILIATION_LETTER` in `uploadDocument`.
   - `CAREID_doctor_app` had no profile photo upload UI or `DoctorService.uploadDoctorPhoto` method.

---

## 2. Files Modified

### Backend (`D:\careid\backend`)
- `src/modules/doctor/infrastructure/database/doctor.repository.ts`: Added `facilities` (`where: { isActive: true }`, `include: { facility, department }`) to `findProfileByUserId`, `findDoctorById`, and `updateDoctor`; added `assignPrimaryFacility(doctorId, facilityId)`.
- `src/modules/doctor/application/use-cases/doctor.service.ts`:
  - Updated `mapDoctor()` to compute `isPrimary: f.assignmentType === 'PRIMARY' || Boolean(f.isPrimary)` and include `facilityName`, `name`, `assignmentType`, `facilityType`, `departmentId`, `departmentName`, `isActive`, and document metadata (`fileName`, `mimeType`, `fileSize`, `fileUrl`).
  - Updated `registerDoctor()` to persist `registrationExpiryDate` (`licenseExpiryDate`), assign `primaryFacilityId` via `assignPrimaryFacility()`, and return an HMAC-SHA256 `registrationUploadToken` bound to `{ doctorId, userId, purpose: 'DOCTOR_REGISTRATION_UPLOAD', exp }`.
  - Added `verifyRegistrationUploadToken()` and `requestCredentialUpdate()` (preserving verified credentials while logging `CREDENTIAL_UPDATE_REQUESTED` in `doctor_history` and `doctor_audit_logs`).
  - Added `'AFFILIATION_LETTER'` to `allowedDocTypes` in `uploadDocument()` and added `medicalAttachment.storageKey` fallback in `getDocumentFile()`.
- `src/modules/doctor/presentation/controllers/doctor.controller.ts`:
  - Added `POST /api/v1/doctors/self-register/:id/documents/upload` and `POST /api/v1/doctors/self-register/:id/photo` guarded by `verifyRegistrationUploadToken`.
  - Added `POST /api/v1/doctors/:id/credential-update-request`.
  - Added `@Query('download')` support (`inline` vs `attachment` `Content-Disposition`) in `GET /api/v1/doctors/:id/documents/:docId/file`.
- `src/modules/doctor/tests/doctor-profile-sync.spec.ts` (new): Unit tests for facility mapping, credential update preservation, registration upload token verification, and document upload validation.

### Admin Web (`D:\careid\Admin_web`)
- `src/components/doctors/AdminDoctorProfile.tsx`: Removed hardcoded `Medical License` / `Identity Doc` / `Affiliation Letter` fallback items; displays `"No documents uploaded yet."` when `attachedDocs` is empty; passes real `doc` object to `ViewDoctorDocDialog`.
- `src/components/doctors/ViewDoctorDocDialog.tsx`: Fetches authenticated `GET /api/v1/doctors/:id/documents/:docId/file` blob, renders inline PDF (`<iframe>`) or image (`<img>`) preview, displays real error if missing, and triggers real file download.

### Doctor Android App (`D:\careid\CAREID_doctor_app`)
- `lib/core/constants/api_constants.dart`: Added `doctorPhoto`, `doctorDocumentFile`, `doctorCredentialUpdateRequest`, `selfRegisterDocumentUpload`, and `selfRegisterPhoto` routes.
- `lib/data/models/api_models.dart`: Added `registrationState`, `registrationCountry`, `registrationExpiryDate`, `verificationNotes`, `certifications`, `primaryFacility`, `primaryFacilityId`, `primaryFacilityAssignmentType`, `hasActiveFacilityAffiliation`, and updated `primaryFacilityName` to recognize `assignmentType == 'PRIMARY'`.
- `lib/data/services/careid_api_services.dart`: Updated `getMyProfile()` to pass `facility: profile.primaryFacilityName ?? ''` to `SessionService`; added `fetchDocumentFileBytes()`, `uploadDoctorPhoto()`, `requestCredentialUpdate()`, `uploadRegistrationDocument()`, and `uploadRegistrationPhoto()`.
- `lib/features/auth/doctor_registration_screen.dart`: Wired real multipart document & photo upload using `registrationUploadToken`, with per-document progress, error display, and `Retry` button.
- `lib/features/profile_settings/doctor_profile_screen.dart`: Bound `profile.medicalCouncil`, refreshed `_liveHospital`, and wired `Edit Medical License` & `Renew Now` to `AppRoutes.professionalCredentials`.
- `lib/features/profile_settings/doctor_settings_hub_screen.dart`: Removed duplicate stub `Account Settings` card.
- `lib/features/profile_settings/edit_doctor_profile_screen.dart`: Added Profile Photo selection, 2 MB validation, and authenticated upload via `POST /api/v1/doctors/:id/photo` with `DoctorAvatarWidget.invalidateCache()`.
- `lib/features/profile_settings/professional_credentials_screen.dart`: Mapped `Certifications` from `profile.certifications` (`None recorded` when empty), added `Upload Document` button inside `Submitted Documents`, added `AFFILIATION_LETTER`, added `Preview` (`Image.memory` / `Printing.layoutPdf`) and `Download` (`getApplicationDocumentsDirectory` + `Printing.sharePdf`) actions on document rows, added `Request License / Council Update` dialog, and fixed `Update Credentials` pill `Row` overflow at `360dp`/`393dp`.
- `test/doctor_profile_credentials_sync_test.dart` (new): Model and responsive widget tests across `360dp`, `393dp`, and `412dp`.

### Database Changes
- None required (existing `doctor_facilities`, `doctor_documents`, `doctor_history`, and `doctor_audit_logs` tables support all changes).

---

## 3. Document Storage Configuration

- Credential documents uploaded via `POST /api/v1/doctors/:id/documents/upload` or `POST /api/v1/doctors/self-register/:id/documents/upload` are stored under `data/uploads/doctor-documents/<doctorId>/<docId>_<safeOriginalName>` (max 10 MB, PDF/JPG/PNG magic-byte validated) and served only through authenticated/authorized `GET /api/v1/doctors/:id/documents/:docId/file` (with `medicalAttachment.storageKey` fallback).
- Profile photos uploaded via `POST /api/v1/doctors/:id/photo` or `POST /api/v1/doctors/self-register/:id/photo` are stored under `data/uploads/photos/doctor-<doctorId>-<ts>.<ext>` (max 2 MB, JPG/PNG magic-byte validated) and served via `GET /api/v1/doctors/photo/file/:filename`.

---

## 4. Test & Build Results

- **Backend Existing Doctor Tests (`doctor.service.spec.ts`, `doctor.controller.spec.ts`):** `2 passed, 2 total` (`71 passed, 71 total`).
- **Backend Sync Tests (`doctor-profile-sync.spec.ts`):** `1 passed, 1 total` (`5 passed, 5 total`).
- **Backend Production Build (`npm run build` / `nest build`):** Passed (exit code `0`).
- **Admin Web Production Build (`tsc -b && vite build`):** Passed in `2.84s` (exit code `0`).
- **Doctor App Static Analysis (`flutter analyze`):** `0` errors (`39` pre-existing warnings/infos in unrelated files; `0` issues in modified files after fixing `use_build_context_synchronously`).
- **Doctor App Targeted Tests (`flutter test test/doctor_profile_credentials_sync_test.dart`):** `8/8 passed` across `360dp`, `393dp`, and `412dp` widths.

---

## 5. Production Deployment & Physical Device Verification

- **Production Backend (`/www/wwwroot/careid/backend`, PM2 `careid-backend`):**
  - Backed up previous `dist` to `/www/wwwroot/careid/backend/dist.bak.20261218...`; `.env` preserved; `pm2 restart careid-backend` succeeded (`online`, PID `72951`).
  - Live HTTP check: `GET https://careapi.vnvision.in/api/v1/doctors/specialties` returned `HTTP 200`; unauthenticated `GET https://careapi.vnvision.in/api/v1/doctors/5c99eb2f-adf2-4705-b83e-bb54444e4b8e` returned `HTTP 401` (auth enforced).
- **Production Admin Web (`/www/wwwroot/careidadmin.vnvision.in`):**
  - Backed up previous `index.html` and `assets`; deployed updated `dist`; Apache SSL preserved.
  - Live HTTP check: `GET https://careidadmin.vnvision.in/` returned `HTTP 200`.
- **Doctor Android App Optimized Release APK:**
  - Built with `flutter build apk --release --split-per-abi --tree-shake-icons --dart-define=USE_LOCAL_BACKEND=false --dart-define=USE_HOSTED_BACKEND=true`.
  - Previous APK backed up under `D:\careid\release_builds\doctor_app\CareID_Doctor_ARM64_Release.bak.*.apk`.
  - Output path: `D:\careid\release_builds\doctor_app\CareID_Doctor_ARM64_Release.apk`
  - **Size:** `33,931,733 bytes` (`32.36 MiB`)
  - **SHA-256:** `D2064B9547CB975533492F83834A3C8D641E943FD7CB2726E8604B41B51B95F0`
  - **Device Install (`0025565BN000479`):** Installed via `adb -s 0025565BN000479 install -r` (`Performing Streamed Install` / `Success`) without uninstalling or clearing data.
  - **Device Launch:** Launched `com.careid.doctor/com.careid.doctor.MainActivity` (`mCurrentFocus` confirmed) and captured screenshot at `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\doctor_app_launch_verify.png`.

---

## 6. Remaining Issues / Notes

- Interactive authenticated UI clicks on production (e.g., logging in with a test doctor account on device `0025565BN000479` or Admin Web to trigger live OTP/document upload/photo upload against production) were not executed during this run to avoid creating test artifacts on production without a designated disposable test account; all unit, widget, build, and deployment checks passed.
- Unrelated working-tree deletions/changes in `CAREID_doctor_app/assets/images/*` and `CAREID_patient_app/*` existed prior to this task and were left untouched.
