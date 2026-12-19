# CareID — Doctor Profile & Credentials Synchronization Audit

**Date:** 2026-12-18  
**Mode:** READ-ONLY AUDIT (No source code, database records, deployment configs, or APKs modified)  
**Subject Audited:** `Dr. Victor Van Doom` (`doctor_profiles.id = 5c99eb2f-adf2-4705-b83e-bb54444e4b8e`, `user_id = 362ae68e-ae47-48b5-9c44-2dd9613c08cd`, `provider_identifier = DOC-360-629522`)  
**Scope:** CareID Admin Web, CareID Doctor Android App, CareID Doctor Web, CareID NestJS Backend, Production PostgreSQL (`careid`), and Local Disk File Storage.

---

## A. Executive Summary

This read-only audit investigated why `Dr. Victor Van Doom` displays inconsistent profile, hospital affiliation, credential document, and profile photo state across CareID Admin Web, CareID Doctor Android App, and CareID Doctor Web.

Five concrete, code-and-database-verified root causes explain all observed discrepancies:

1. **Primary Hospital Affiliation Desynchronization:** Production PostgreSQL has an active `PRIMARY` assignment to `Metro General Hospital` in `doctor_facilities`, which Admin Web retrieves via `/api/v1/admin/doctors` and Doctor Web retrieves via an N+1 fallback across `/api/v1/facilities`. However, `GET /api/v1/doctors/me` and `GET /api/v1/doctors/:id` omit `facilities` from Prisma `include` queries in `doctor.repository.ts`, and `mapDoctor()` expects `isPrimary` instead of `assignmentType === 'PRIMARY'`. Consequently, the Doctor Android App receives `facilities: []` and renders `"No primary hospital affiliated"`.
2. **Admin Web Hardcoded Placeholder Documents & Static Modal:** Dr. Victor Van Doom has `0` rows in `doctor_documents` (and `/www/wwwroot/careid/backend/data/uploads/doctor-documents` does not exist on the production server). When `GET /api/v1/doctors/:id/documents` returns `[]`, `AdminDoctorProfile.tsx` falls back to three hardcoded placeholder rows (`Medical License`, `Identity Doc`, `Affiliation Letter`), and `ViewDoctorDocDialog.tsx` displays a static `"Verified Electronic Record"` modal with a hardcoded SHA-256 string and a `Download` button wired to `onClose`.
3. **Doctor App Stubbed License Controls & Missing Document Viewer:** In `CAREID_doctor_app`, `doctor_profile_screen.dart` hardcodes `'State Medical Board'` instead of `profile.medicalCouncil` (`'State Board'`), wires `Edit Medical License` and `Renew Now` to stub `SnackBar`s, and `professional_credentials_screen.dart` displays `primarySpecialization` under the `Certifications` card with no tap-to-view/download action on uploaded documents.
4. **Doctor App Duplicate/Stub "Account Settings" Navigation:** Tapping `Account Settings` in `doctor_profile_screen.dart` navigates to `doctor_settings_hub_screen.dart`, which renders another `Account Settings` card whose `onTap` only shows `SnackBar('Account Settings active')`.
5. **Doctor Profile Photo Gap:** `doctor_profiles.profile_photo_url` and `users.avatar_url` are both `NULL` for Dr. Victor Van Doom. While the backend (`POST /api/v1/doctors/:id/photo`) and Doctor Web implement photo upload, `CAREID_doctor_app` has no profile photo upload UI or service method (only read-only display in `DoctorAvatarWidget`).

---

## B. Production PostgreSQL & Storage Evidence

Read-only inspection of production PostgreSQL (`161.97.89.183`, database `careid`) and `/www/wwwroot/careid/backend/data/uploads` confirmed the following authoritative state:

| Table / Location | Observed State for Dr. Victor Van Doom |
|---|---|
| `doctor_profiles` | `id`: `5c99eb2f-adf2-4705-b83e-bb54444e4b8e`<br>`user_id`: `362ae68e-ae47-48b5-9c44-2dd9613c08cd`<br>`full_name`: `Dr. Victor Van Doom`<br>`primary_specialization`: `Orthopedics`<br>`medical_council`: `State Board`<br>`registration_number` / `license_number`: `MD - 2586`<br>`provider_identifier`: `DOC-360-629522`<br>`department`: `Orthopedic`<br>`clinical_practice_type`: `HUMAN_HEALTHCARE`<br>`verification_status`: `VERIFIED`<br>`registration_state`, `registration_country`, `registration_issue_date`, `registration_expiry_date`, `profile_photo_url`: **`NULL`**<br>`created_at`: `2026-12-17 18:20:29.53`, `updated_at`: `2026-12-18 05:22:51.998` |
| `users` | `id`: `362ae68e-ae47-48b5-9c44-2dd9613c08cd`<br>`status`: `ACTIVE`, `account_verification_status`: `VERIFIED`<br>`avatar_url`: **`NULL`**, `avatar_key`: **`NULL`** |
| `doctor_facilities` + `facilities` | `id`: `4309b2f9-b131-49c5-a1b2-6a9045375c1f`<br>`facility_id`: `a689df60-58c1-4213-bbd6-5421f9cc49ef`<br>`facility_name`: **`Metro General Hospital`** (`Metro City`, `Central`)<br>`assignment_type`: **`PRIMARY`**, `is_active`: **`t`**, `start_date`: `2026-12-18 05:19:36.458` |
| `doctor_documents` + `medical_attachments` | **0 rows** for `doctor_profile_id = 5c99eb2f-adf2-4705-b83e-bb54444e4b8e` |
| `doctor_certifications` | **0 rows** for `doctor_profile_id = 5c99eb2f-adf2-4705-b83e-bb54444e4b8e` |
| `doctor_qualifications` | **0 rows** for `doctor_profile_id = 5c99eb2f-adf2-4705-b83e-bb54444e4b8e` |
| Disk: `/www/wwwroot/careid/backend/data/uploads/doctor-documents` | Directory does **not** exist (`No such file or directory`) |
| Disk: `/www/wwwroot/careid/backend/data/uploads/photos` | Exists (contains `patient-*` files; **no** `doctor-5c99eb2f-*` photo file) |

*Note on schema:* `doctor_profiles` has no `care_id` or `primary_facility_id` column; CareID is stored in `provider_identifier` and primary hospital affiliation is stored in `doctor_facilities` via `assignment_type = 'PRIMARY'` (there is no `is_primary` column).

---

## C. Cross-Platform Parity Matrix

| Capability / Field | Production DB | Backend API | Admin Web | Doctor Web | Doctor Android App |
|---|---|---|---|---|---|
| **Full Name / CareID / Specialty** | `Dr. Victor Van Doom` / `DOC-360-629522` / `Orthopedics` | Returned by `GET /doctors/me` & `GET /doctors/:id` | Displays accurately | Displays accurately | Displays accurately |
| **Medical Council** | `State Board` | Returned in `medicalCouncil` | Displays `State Board` | Displays `medicalCouncil` | **Hardcoded `'State Medical Board'`** on Profile; dynamic on Credentials screen |
| **Primary Hospital Affiliation** | `Metro General Hospital` (`assignment_type = PRIMARY`) | **Omitted** in `GET /doctors/me` & `GET /doctors/:id`; included in `GET /admin/doctors` | Displays `Metro General Hospital` (via `/admin/doctors` patch) | Displays `Metro General Hospital` (via N+1 `/facilities` scan) | Shows **`"No primary hospital affiliated"`** |
| **Uploaded Documents List** | 0 rows in `doctor_documents` | `GET /doctors/:id/documents` returns `[]` | Falls back to **3 hardcoded fake items** when `[]` | Not displayed in `ProfessionalProfilePage.tsx` | Shows `"No credential documents uploaded yet."` |
| **Document Preview / Download** | None on disk | `GET /doctors/:id/documents/:docId/file` (local disk only) | Opens **hardcoded static modal**; Download closes modal | N/A | **No tap/view/download action** on document rows |
| **Certifications Card** | 0 rows in `doctor_certifications` | Returned as `certifications: []` | N/A | Uses `certifications` array | Shows `primarySpecialization` (`Orthopedics`) as Certifications |
| **Edit License / Renew** | Protected fields in `PUT /doctors/:id` | Blocked for clinicians (`doctor.service.ts:340-360`) | Admin can edit via `EditDoctorProfileDialog` | Read-only display | Stub `SnackBar`s (`Edit Medical License`, `Opening License Renewal Portal...`) |
| **Account Settings** | User & Doctor records | `PUT /auth/me`, `/auth/password/change`, `/auth/sessions` | Admin user management | Dedicated settings sections | Profile pushes Settings Hub, which has a **stub `Account Settings` card** |
| **Profile Photo** | `NULL` | `POST /doctors/:id/photo` & `GET /doctors/photo/file/:filename` | Displays avatar | Supports upload (`POST /attachments` + `PUT /doctors/:id`) | Read-only `DoctorAvatarWidget`; **no upload UI/service** |

---

## D. Root Cause 1 — Primary Hospital Affiliation Not Syncing to Doctor App

### Observed Behavior
- Admin Web shows `Primary Facility: Metro General Hospital` (`PRIMARY` badge).
- Doctor Android App (`doctor_profile_screen.dart:159` and `doctor_settings_hub_screen.dart:247`) shows `"No primary hospital affiliated"`.

### Exact Code Evidence
1. **Backend Repository omits `facilities` (`D:\careid\backend\src\modules\doctor\infrastructure\database\doctor.repository.ts`):**
   - `findProfileByUserId()` (lines `28–40`) used by `GET /api/v1/doctors/me` includes `user`, `qualifications`, `certifications`, `experiences`, `documents`, `history` — **not `facilities`**.
   - `findDoctorById()` (lines `97–109`) used by `GET /api/v1/doctors/:id` also omits `facilities`.
2. **Backend Mapper checks wrong field (`D:\careid\backend\src\modules\doctor\application\use-cases\doctor.service.ts`):**
   - `mapDoctor()` (lines `130–137`) maps:
     ```ts
     facilities: Array.isArray(d.facilities)
       ? d.facilities.map((f: any) => ({
           id: f.id,
           facilityId: f.facilityId,
           facilityName: f.facility?.name || f.facilityName || undefined,
           isPrimary: Boolean(f.isPrimary),
         }))
       : undefined,
     ```
   - Even if `facilities` were included, `doctor_facilities` stores `assignmentType: 'PRIMARY'` (there is no `isPrimary` column), so `Boolean(f.isPrimary)` evaluates to `false`.
3. **Client Workarounds vs. Doctor App:**
   - **Admin Web** (`D:\careid\Admin_web\src\services\doctorService.ts:578–596`) works around `GET /api/v1/doctors/:id` omitting `facilities` by fetching `GET /api/v1/admin/doctors` (where `admin.repository.ts:1341–1345, 1375–1380` explicitly includes `facilities` with `assignmentType`) and copying `adminDoctorData.facilities` onto `res.data.facilities`.
   - **Doctor Web** (`D:\careid\doctor_web\src\context\AuthContext.tsx:388–395`, `D:\careid\doctor_web\src\services\facilityService.ts:281–345`) falls back to fetching `GET /api/v1/facilities?limit=50` and querying `GET /api/v1/facilities/:id/doctors` for every facility in parallel when `doctorMe.facilities` is absent.
   - **Doctor App** (`D:\careid\CAREID_doctor_app\lib\data\models\api_models.dart:154–166`) reads `facilities` from `GET /api/v1/doctors/me` directly (`DoctorProfile.primaryFacilityName`), receives `[]`, and returns `null`. Additionally, `DoctorService.getMyProfile()` (`careid_api_services.dart:257–263`) does not pass `facility: profile.primaryFacilityName` to `_session.saveDoctorProfile(...)`.

---

## E. Root Cause 2 — Admin Web Hardcoded Documents & Non-Functional View/Download

### Observed Behavior
- Admin Web shows `Medical License`, `Identity Doc`, and `Affiliation Letter` with `View` buttons for Dr. Victor Van Doom even though 0 documents exist in PostgreSQL.
- Clicking `View` opens a generic `"Verified Electronic Record"` modal with a hardcoded SHA-256 hash, and clicking `Download` closes the modal without downloading anything.

### Exact Code Evidence
1. **Hardcoded Placeholder Fallback (`D:\careid\Admin_web\src\components\doctors\AdminDoctorProfile.tsx:766–848`):**
   - `attachedDocs` comes from `useDoctorDocumentsQuery(doctorId)` (`GET /api/v1/doctors/:id/documents`).
   - When `attachedDocs.length === 0`, the ternary branch at lines `787–848` renders three hardcoded rows: `Medical License`, `Identity Doc`, and `Affiliation Letter`, each setting `viewingDocTitle` on click.
2. **Static Modal & Dead Download Button (`D:\careid\Admin_web\src\components\doctors\ViewDoctorDocDialog.tsx:73–100`):**
   - `ViewDoctorDocDialog` accepts only `{ isOpen, docTitle, doctorName, onClose }` — it receives no document ID, file URL, MIME type, or metadata.
   - Lines `73–86` display hardcoded `"Verified Electronic Record"` and `"SHA-256: 8f4a1c...e3d94b"`.
   - Lines `96–100` bind the `Download` button to `onClick={onClose}`.
3. **Backend Document Storage Limitation (`D:\careid\backend\src\modules\doctor\application\use-cases\doctor.service.ts:660–700, 786–822`):**
   - `getDocuments()` and `getDocumentFile()` only resolve files stored on local disk under `data/uploads/doctor-documents/<doctorId>/<docId>_*` and do not stream/resolve files referenced only via `medicalAttachment.storageKey` / `storageUrl`.
   - `mapDoctor()` (lines `123–129`) omits `fileName`, `mimeType`, `fileSize`, and `fileUrl` from `DoctorProfileFullResponseDto.documents`.

---

## F. Root Cause 3 — Doctor App Professional Credentials & Profile Screen Defects

### Exact Code Evidence
1. **Hardcoded Medical Council (`D:\careid\CAREID_doctor_app\lib\features\profile_settings\doctor_profile_screen.dart:1004–1005`):**
   - Renders `const Text('State Medical Board')` instead of `profile.medicalCouncil` (`'State Board'` in PostgreSQL).
2. **Stubbed License Edit & Renew Actions (`doctor_profile_screen.dart:978–989, 1068–1075`):**
   - Pencil icon `onTap` displays `SnackBar(content: Text('Edit Medical License'))`.
   - `Renew Now` `onTap` displays `SnackBar(content: Text('Opening License Renewal Portal...'))`.
3. **Wrong Field Mapped to Certifications Card (`D:\careid\CAREID_doctor_app\lib\features\profile_settings\professional_credentials_screen.dart:97–102, 408–410`):**
   - Card 3 (`Certifications`) displays `_liveSpecialization` (`Orthopedics`) rather than actual `doctor_certifications` entries (or `'None recorded'` when empty).
4. **No Document Preview/Download in Doctor App (`professional_credentials_screen.dart:732–800`):**
   - Uploaded document rows display icon, `documentType`, `fileName`, and status badge, with no `InkWell`/`GestureDetector` or download/preview button calling `GET /api/v1/doctors/:id/documents/:docId/file`.
5. **Credential Metadata Editing Blocked (`professional_credentials_screen.dart:939–1060` & `doctor.service.ts:340–360`):**
   - `Update Credentials` modal only supports uploading a file (`POST /api/v1/doctors/:id/documents/upload` with `MEDICAL_LICENSE`, `DEGREE_CERTIFICATE`, `GOVERNMENT_ID`, `BOARD_CERTIFICATE`).
   - Backend `updateDoctor()` explicitly throws `ForbiddenException` if a non-admin clinician submits `registrationNumber`, `licenseNumber`, `providerIdentifier`, or `medicalCouncil` to `PUT /api/v1/doctors/:id`.

---

## G. Root Cause 4 — Duplicate / Non-Functional "Account Settings" in Doctor App

### Exact Code Evidence
1. `D:\careid\CAREID_doctor_app\lib\features\profile_settings\doctor_profile_screen.dart:714–725`:
   - `Account Settings` (`Preferences & notifications`) pushes `AppRoutes.settingsHub` (`DoctorSettingsHubScreen`).
2. `D:\careid\CAREID_doctor_app\lib\features\profile_settings\doctor_settings_hub_screen.dart:1142–1154`:
   - Inside `DoctorSettingsHubScreen`, there is a second card titled `Account Settings` (`"Manage your email, password, connected devices, and primary clinic details."`) whose `onTap` only displays:
     ```dart
     ScaffoldMessenger.of(context).showSnackBar(
       const SnackBar(content: Text('Account Settings active')),
     );
     ```
   - There is no actual Account Settings sub-screen wired for email/password/device/clinic management in `CAREID_doctor_app`.

---

## H. Root Cause 5 — Profile Photo Upload & Synchronization Gap

### Exact Code Evidence
1. **Production State:** Both `doctor_profiles.profile_photo_url` and `users.avatar_url` are `NULL` for Dr. Victor Van Doom.
2. **Backend Endpoint (`doctor.controller.ts:535–559`, `doctor.service.ts:3826–3915`):**
   - `POST /api/v1/doctors/:id/photo` accepts `multipart/form-data` (`file`, JPG/PNG <= 2MB), writes `data/uploads/photos/doctor-<id>-<ts>.<ext>`, updates `doctor_profiles.profile_photo_url`, and serves it via `GET /api/v1/doctors/photo/file/:filename`.
3. **Doctor Web (`doctor_web/src/pages/settings/ProfessionalProfilePage.tsx:164–200`, `doctor_web/src/services/profileService.ts:119–139`):**
   - Implements photo upload by posting to `POST /api/v1/attachments` (`category: 'PROFILE_PHOTO'`) and then calling `PUT /api/v1/doctors/:id` with `{ profilePhotoUrl }`.
4. **Doctor Android App (`CAREID_doctor_app`):**
   - `DoctorAvatarWidget` (`lib/core/widgets/doctor_avatar_widget.dart:57–60`) reads `profile.profilePhotoUrl` and falls back to initials when `null`.
   - `CAREID_doctor_app` has **no** profile photo upload UI on `DoctorProfileScreen` or `DoctorSettingsHubScreen`, and **no** `uploadDoctorPhoto` method in `DoctorService`.

---

## I. Security & Authorization Observations

- `PUT /api/v1/doctors/:id` (`doctor.service.ts:339–360`) properly restricts clinicians from self-modifying `verificationStatus`, `registrationNumber`, `licenseNumber`, `providerIdentifier`, and `medicalCouncil`. Any future clinician credential-update workflow must either go through a verification-request/document-review flow rather than direct unverified overwrite of `VERIFIED` license numbers.
- `GET /api/v1/doctors/:id/documents/:docId/file` (`doctor.controller.ts:693–711`, `doctor.service.ts:795–798`) enforces `@Roles(...)` and checks `isAdmin || doctor.userId === callerUserId`.
- `GET /api/v1/doctors/photo/file/:filename` (`doctor.controller.ts:535–541`) validates filename regex `^doctor-[a-zA-Z0-9_-]+\.(jpg|jpeg|png|webp)$` (`doctor.service.ts:3895`).

---

## J. Prioritized Remediation Plan (Proposed — Not Executed)

### P0 — Backend Single Source of Truth for `facilities` & `documents`
1. **`doctor.repository.ts` (`findProfileByUserId`, `findDoctorById`):** Add `facilities: { where: { isActive: true }, include: { facility: { select: { id: true, name: true, facilityType: true, facilityCode: true } }, department: { select: { id: true, name: true } } } }` to the Prisma `include` block.
2. **`doctor.service.ts` (`mapDoctor`):** Map `isPrimary: f.assignmentType === 'PRIMARY' || Boolean(f.isPrimary)` and include `assignmentType: f.assignmentType`, `name: f.facility?.name || f.facilityName`, and `facilityName: f.facility?.name || f.facilityName` so Doctor App, Doctor Web, and Admin Web all receive a consistent shape without N+1 fallbacks.
3. **`doctor.service.ts` (`getDocumentFile`):** Add fallback to read via `medicalAttachment` (`storageKey` / `storageUrl`) if the file is not under `data/uploads/doctor-documents/<id>/`.

### P1 — Admin Web Document Verification Honesty & Real Preview/Download
1. **`AdminDoctorProfile.tsx`:** Remove the hardcoded `Medical License`, `Identity Doc`, and `Affiliation Letter` fallback items when `attachedDocs.length === 0`; show an accurate empty state (`"No credential documents uploaded yet."`) instead.
2. **`ViewDoctorDocDialog.tsx`:** Pass the selected `DoctorDocumentResponseDto` (`id`, `documentType`, `fileName`, `mimeType`, `fileUrl`, `verificationStatus`, `createdAt`). Fetch `/api/v1/doctors/:id/documents/:docId/file` with auth headers to render an inline PDF/image preview and wire `Download` to save the actual file blob.

### P1 — Doctor App Profile, Credentials & Settings Fixes
1. **`DoctorService.getMyProfile()` (`careid_api_services.dart`):** Pass `facility: profile.primaryFacilityName ?? ''` into `_session.saveDoctorProfile(...)` so cached facility stays fresh.
2. **`doctor_profile_screen.dart`:** Bind `profile.medicalCouncil` instead of hardcoded `'State Medical Board'`. Replace stub `Edit Medical License` and `Renew Now` `SnackBar`s with navigation to `AppRoutes.professionalCredentials` (or hide stub buttons if self-service renewal is out of scope).
3. **`professional_credentials_screen.dart`:**
   - Map `Certifications` card from `profile.certifications` (or `'None recorded'`) instead of `primarySpecialization`.
   - Add tap-to-preview/download on each row in `_buildSubmittedDocumentsSection()` using `GET /api/v1/doctors/:id/documents/:docId/file`.
4. **`doctor_settings_hub_screen.dart`:** Remove or wire the stub `Account Settings` card (`SnackBar('Account Settings active')`) to a real account details / password / clinic info view rather than a dead-end toast.

### P2 — Doctor App Profile Photo Upload
1. Add `DoctorService.uploadDoctorPhoto(String doctorId, String fileName, Uint8List bytes)` calling `POST /api/v1/doctors/:id/photo` (multipart field `file`), invalidate `DoctorAvatarWidget.invalidateCache()`, and add a camera/edit trigger on the avatar in `DoctorProfileScreen` / `DoctorSettingsHubScreen`.
2. In Doctor Web (`profileService.ts:119–139`), consider unifying on `POST /api/v1/doctors/:id/photo` so both clients use the same canonical doctor-photo endpoint.

---

## K. Verification Checklist (For Future Implementation Phase)

- [ ] `GET /api/v1/doctors/me` for Dr. Victor Van Doom returns `facilities: [{ facilityId: "a689df60-58c1-4213-bbd6-5421f9cc49ef", facilityName: "Metro General Hospital", assignmentType: "PRIMARY", isPrimary: true }]`.
- [ ] Doctor Android App Profile & Settings Hub display `Metro General Hospital` and `State Board` (matching PostgreSQL).
- [ ] Admin Web displays `"No credential documents uploaded yet."` when `doctor_documents` is empty, and previews/downloads real files when documents exist.
- [ ] Doctor Android App allows tapping uploaded credential documents to view/download them, and allows uploading a profile photo that syncs to Admin Web and Doctor Web.
- [ ] Doctor Android App has no stub `"Account Settings active"`, `"Edit Medical License"`, or `"Opening License Renewal Portal..."` snackbars.
