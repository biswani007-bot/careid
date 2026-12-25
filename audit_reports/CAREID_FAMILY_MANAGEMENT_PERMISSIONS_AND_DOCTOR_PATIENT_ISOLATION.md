# CareID — Family Management UI/UX, Clinical Access Permissions & Doctor Patient Isolation

**Date:** 2026-12-20  
**Scope:** Backend deployed to production (`161.97.89.183`); Patient App `versionCode=23` and Doctor App `versionCode=2023` built and installed in-place on `0025565BN000479`

---

## 1. Root Cause of Each Issue

### Task 1 — Patient App Family Management UI/UX
- **Root cause:** In `family_member_list_page.dart` (`_buildTopAppBar`, lines 478–562) and `family_dashboard_page.dart` (`_buildTopAppBar`, lines 99–189), a single `Row` placed back button + `'Family Management'` (`fontSize: 20`) + `card_id_badge.png` + `Spacer()` + notification button + avatar. At `360dp`, `393dp`, and `412dp`, fixed chrome exceeded available space and truncated the heading to `'Family Mana...'`.
- Member card headers lacked spacing and `maxLines`/`overflow` on the member name; action buttons lacked `maxLines: 1, overflow: TextOverflow.ellipsis` and icon tooltips on Share/Delete.

### Task 2 — Family Member Access Levels Backend Enforcement
- **Root cause:** Permissions are stored in the existing `ConsentRecord` table (`MEDICAL_RECORDS`, `DENTAL_RECORDS`, `VISION_RECORDS`, `EMERGENCY_ACCESS`, `DOCTOR_ACCESS`, nullable `expiresAt` where `null` = permanent). While `ClinicalSubjectScopeService.verifyFamilyMemberCategoryAccess()` existed, it was **only** called on patient-side list/detail endpoints — doctor-facing endpoints (`getFamilyMemberClinicalProfile`, `getFamilyMemberMedicalRecords`, `getFamilyMemberVitals`, `getFamilyMemberPrescriptions`, `dental.service.ts` clinician paths, `vision.service.ts` clinician paths, `medical-record.service.ts` clinician `getRecordById` & attachment/download endpoints) skipped category checks entirely.
- Additionally:
  - `member_permissions_sharing_page.dart:191` sent `'EMERGENCY_CONTACT'` instead of `'EMERGENCY_ACCESS'` during doctor sharing.
  - `FamilyRepository.revokeMemberDoctorGrant` did not deactivate the `DOCTOR_ACCESS` `ConsentRecord` when all active doctor grants were revoked.
  - `GET /family/admin/patient/:id` lacked `RolesGuard` / `@Roles('ADMIN', 'SUPER_ADMIN')`.

### Task 3 — Hardcoded Header Avatar in Family Member Profile
- **Root cause:** `shared_health_card_dependent_page.dart` (`_buildTopAppBar`, lines 818–846) rendered a hardcoded `Image.asset('assets/images/patient_avatar.png', ...)` instead of the authenticated main patient's profile photo from `DemoPatientProfileStore.instance` via `CareIDAvatarImage`. All sibling family pages already used `DemoPatientProfileStore.instance` + `CareIDAvatarImage`.

### Task 4 — Doctor App Automatically Showing "Biswa Patient" on New Accounts
- **Root cause:** No hardcoded `"Biswa"` seed exists in the app or seed scripts. Instead:
  1. During doctor self-registration (`doctor_registration_screen.dart:243`), selecting a `primaryFacilityId` immediately inserts `doctor_facilities.isActive = true` even while `verificationStatus === 'PENDING'`.
  2. `DoctorService.getAuthorizedPatients` (`doctor.service.ts:1976-1981`) only blocked `SUSPENDED` and `REJECTED` doctors — **not `PENDING`**.
  3. `DoctorRepository.findAuthorizedPatients` pulls facility-wide consents (`authorizedDoctorId: null`) and referrals (`receivingDoctorId: null`), causing newly registered doctors at that facility to automatically inherit existing facility patients (including `"Biswa Patient"`).
  4. In `CAREID_doctor_app`, `SessionService.saveAuthTokens()` notified session reset on token change but did **not** clear `_keyRecentPatientIds` from `SharedPreferences` or clear the Flutter image cache when switching accounts without explicit logout.
  5. `DoctorService.markPrescriptionCollected` lacked a caller ownership / `verifyDoctorPatientAccess` check.

---

## 2. Exact Modified & Added Files

### Patient App (`D:\careid\CAREID_patient_app`) — **LOCAL ONLY**
- `lib/features/family/presentation/pages/family_member_list_page.dart`
- `lib/features/family/presentation/pages/family_dashboard_page.dart`
- `lib/features/family/presentation/pages/shared_health_card_dependent_page.dart`
- `lib/features/family/presentation/pages/member_permissions_sharing_page.dart`
- `test/family_ui_and_header_avatar_test.dart` (new)

### Doctor App (`D:\careid\CAREID_doctor_app`) — **LOCAL ONLY**
- `lib/core/services/session_service.dart`

### Backend (`D:\careid\backend`) — **LOCAL ONLY (NOT DEPLOYED)**
- `src/common/services/clinical-subject-scope.service.ts`
- `src/modules/doctor/application/use-cases/doctor.service.ts`
- `src/modules/dental/dental.service.ts`
- `src/modules/vision/vision.service.ts`
- `src/modules/medical-record/application/use-cases/medical-record.service.ts`
- `src/modules/family/infrastructure/database/family.repository.ts`
- `src/modules/family/presentation/controllers/family.controller.ts`
- `src/modules/doctor/tests/family-permissions-and-isolation.spec.ts` (new)

---

## 3. Existing Permission Model & Server-Side Enforcement

Reused the **existing** `ConsentRecord` model (no parallel permission system, no Prisma schema change, no migration required):

| Switch | `ConsentCategory` | Enforced Behavior When OFF / Expired |
|---|---|---|
| Medical Records | `MEDICAL_RECORDS` | Omitted from `getFamilyMemberClinicalProfile`; filtered out of `getFamilyMemberMedicalRecords`; `403` on vitals, prescriptions, medical record detail, attachments, download URLs |
| Dental Records | `DENTAL_RECORDS` | Omitted from `getFamilyMemberClinicalProfile`; filtered out of `getFamilyMemberMedicalRecords`; `403` on `dental.service.ts` list/detail and medical record attachments |
| Vision Records | `VISION_RECORDS` | Omitted from `getFamilyMemberClinicalProfile`; filtered out of `getFamilyMemberMedicalRecords`; `403` on `vision.service.ts` list/detail and medical record attachments |
| Emergency Contact | `EMERGENCY_ACCESS` | `phone` redacted to `null` in `getFamilyMemberClinicalProfile` |
| Temporary Access | `ConsentRecord.expiresAt` | Unchanged existing expiry semantics (`expiresAt <= now` treated as inactive/expired); `null` = non-expiring |

`FamilyRepository.revokeMemberDoctorGrant` now deactivates `DOCTOR_ACCESS` `ConsentRecord` when zero active doctor share grants remain for that family member. `GET /family/admin/patient/:id` now requires `RolesGuard` + `@Roles('ADMIN', 'SUPER_ADMIN')`.

---

## 4. Verification Results

- **Backend Build (`npm run build` / `nest build`):**
  - **PASS** — exit code `0`.
- **Backend Jest (`src/modules/doctor/tests/family-permissions-and-isolation.spec.ts`):**
  - **PASS** — `10/10 passed` covering:
    - `getActiveFamilyMemberCategories` excludes inactive & expired rows.
    - `mapRecordCategoryToConsentCategory` maps `DENTAL`/`VISION`/`GENERAL_MEDICAL`/`LAB_REPORT`/`null`.
    - `PENDING` doctor calling `getAuthorizedPatients` returns `data: []`, `totalItems: 0` without querying facility records.
    - `VERIFIED` doctor continues querying `findAuthorizedPatients`.
    - `getFamilyMemberClinicalProfile` exposes only permitted categories and redacts `phone` when `EMERGENCY_ACCESS` is OFF (and includes `phone` when ON).
    - `getFamilyMemberMedicalRecords` filters out disallowed record categories.
    - `getFamilyMemberVitals` & `getFamilyMemberPrescriptions` throw `ForbiddenException` when `MEDICAL_RECORDS` is OFF.
    - `GET /family/admin/patient/:id` requires `ADMIN` or `SUPER_ADMIN`.
    - `revokeMemberDoctorGrant` deactivates `DOCTOR_ACCESS` when no active grants remain.
- **Doctor App Analyzer (`flutter analyze lib/core/services/session_service.dart`):**
  - **PASS** — `No issues found!`
- **Patient App Analyzer (`flutter analyze` on all 4 modified files):**
  - **0 errors** (15 pre-existing warnings/infos).
- **Patient App Widget Tests (`flutter test test/family_ui_and_header_avatar_test.dart`):**
  - **PASS** — `4/4 passed`:
    - `FamilyMemberListPage` displays complete `'Family Management'` heading with zero overflow at `360dp`, `393dp`, and `412dp`.
    - `SharedHealthCardDependentPage` header avatar uses `CareIDAvatarImage` bound to `DemoPatientProfileStore.instance`.

---

## 5. Android Build & Deployment Status

- **Backend (`161.97.89.183`):** **DEPLOYED & VERIFIED** (2026-12-20)
- **Doctor Web:** **No frontend changes required** (enforced server-side in backend APIs).
- **Patient App APK:** **`versionCode=23`**, `versionName=1.0.0` (`com.example.care_id_doctor_app`, sig `[aeff44f]` preserved) — **BUILT & INSTALLED** on `0025565BN000479` (`102.0MB`, in-place `adb install -r`).
- **Doctor App APK:** **`versionCode=2023`**, `versionName=1.0.0` (`com.careid.doctor`, sig `[47bf44d9]` preserved) — **BUILT & INSTALLED** on `0025565BN000479` (`84.2MB`, in-place `adb install -r`).

---

## 6. Executed Backend Production Deployment (2026-12-20)

### Pre-Deployment Security Gate
- **Expanded Jest Suite (`src/modules/doctor/tests/family-permissions-and-isolation.spec.ts`):** **`14/14 passed`**, covering:
  - `APPROVED`/`VERIFIED` doctor blocked from unrelated patient without valid authorization (`ForbiddenException`).
  - `PENDING` doctor returns zero patients (`totalItems: 0`) without querying facility records.
  - Family member permission OFF blocks `getFamilyMemberClinicalProfile` (redacts disallowed arrays & emergency `phone`), `getFamilyMemberMedicalRecords`, `getFamilyMemberVitals`, `getFamilyMemberPrescriptions`, `DentalService` list/detail, `VisionService` list/detail, and `MedicalRecordService` clinician `getRecordById`, `getRecordAttachments`, `getAttachmentById`, `getPresignedAttachmentUrl`.
  - `GET /family/admin/patient/:id` enforces `RolesGuard` + `@Roles('ADMIN', 'SUPER_ADMIN')`.
  - `revokeMemberDoctorGrant` deactivates `DOCTOR_ACCESS` when zero active grants remain.

### Deployment Execution
- **Backup directory:** `/www/wwwroot/careid/backups/family_perms_isolation_pre_20261220_185843`
  - Contains timestamped backups of all 7 modified backend files + `pm2_jlist.json` + `pm2_describe.txt`.
- **Deployed files (strict scope — no `.env`, credentials, unrelated modules, QR changes, or DB migrations):**
  - `src/common/services/clinical-subject-scope.service.ts`
  - `src/modules/doctor/application/use-cases/doctor.service.ts`
  - `src/modules/dental/dental.service.ts`
  - `src/modules/vision/vision.service.ts`
  - `src/modules/medical-record/application/use-cases/medical-record.service.ts`
  - `src/modules/family/infrastructure/database/family.repository.ts`
  - `src/modules/family/presentation/controllers/family.controller.ts`
- **Build & Reload:** `npm run build` (`rc=0`), `pm2 reload careid-backend` (`online`, PID `378238`).
- **Live Verification:**
  - `GET https://careapi.vnvision.in/api/v1/health` → **`HTTP 200`**
  - Unauthenticated `GET https://careapi.vnvision.in/api/v1/family/admin/patient/00000000-0000-4000-8000-000000000001` → **`HTTP 401`**
  - Unauthenticated `GET https://careapi.vnvision.in/api/v1/doctors/patients` → **`HTTP 401`**
  - Unauthenticated `GET https://careapi.vnvision.in/api/v1/doctors/clinical-subjects/family/00000000-0000-4000-8000-000000000001/profile` → **`HTTP 401`**
- **PostgreSQL Data Integrity (`DB_COUNTS_MATCH=True`, zero rows modified/deleted):**
  - `appointments`: `120` → `120`
  - `consent_records`: `55` → `55`
  - `doctor_profiles`: `84` → `84`
  - `family_members`: `460` → `460`
  - `medical_records`: `260` → `260`
  - `patient_profiles`: `696` → `696`

### Android Release Installation (2026-12-20)
- **Patient App:** Built `app-release.apk` (`102.0MB`) targeting `https://careapi.vnvision.in/api/v1`, installed in-place (`adb install -r`, no uninstall/data clear). Verified: `versionCode=23`, `versionName=1.0.0`, signature `[aeff44f]`.
- **Doctor App:** Built `app-release.apk` (`84.2MB`) targeting `https://careapi.vnvision.in/api/v1`, installed in-place (`adb install -r`, no uninstall/data clear). Verified: `versionCode=2023`, `versionName=1.0.0`, signature `[47bf44d9]` (monotonic upgrade from `2022`).
- **Remaining Manual Smoke Checks:** Open Family Management & Family Member Profile on Patient App (`23`) to confirm full heading, header avatar photo, and permission switches; sign in with a newly registered/unverified Doctor account on Doctor App (`2023`) to confirm zero inherited patients.
