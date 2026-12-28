# CareID — Doctor Registration Document Requirements: Read-Only Audit

**Date:** 2026-12-26  
**Mode:** STRICT READ-ONLY (zero source files edited, zero DB changes, zero deployments)  
**Project Root:** `D:\careid`

---

## Executive Summary

**Root Cause:** **None** of the three verification document *uploads* (`Medical License`, `Government ID`, `Affiliation Letter`) are enforced as mandatory in code in the **Doctor App**, **Admin Web**, or **Backend**.

However, three closely related UX / naming / integration gaps make them appear required or confuse users/reviewers:
1. **Unlabeled optional UI copy:** Both Doctor App (`doctor_registration_screen.dart:674-676`) and Admin Web (`AdminAddDoctor.tsx:991, 1016, 1048, 1080`) omit `(Optional)` labels, and Admin Web says *"Upload necessary documentation for compliance."*
2. **Mandatory metadata vs. optional files:** The **text fields** `Medical License Number *`, `Issuing Body *`, `License Expiry Date *` (in UI) and `medicalCouncil`, `registrationNumber`, `licenseNumber` (in Backend DTOs & Prisma `NOT NULL @unique`) *are* mandatory — distinct from the uploaded files.
3. **Admin Web upload gap (separate finding):** `AdminAddDoctor.tsx` captures only filenames (`uploadedDocs`) and `useAddDoctorMutation` (`doctorService.ts:935-954`) never calls `POST /api/v1/doctors/:id/documents/upload`. Uploaded document files selected on Admin Web are currently not persisted.

---

## 1. Doctor App Findings (`D:\careid\CAREID_doctor_app`)

- **Primary File:** `lib/features/auth/doctor_registration_screen.dart`

| Check | Status | Evidence / Detail |
|---|---|---|
| Registration screen located | **PASS** | `DoctorRegistrationScreen` (`doctor_registration_screen.dart:11-867`) |
| Medical License upload required? | **PASS (Already Optional)** | `_selectedDocs['MEDICAL_LICENSE']` is never validated in `_submitRegistration()` (`lines 214-309`). |
| Government ID upload required? | **PASS (Already Optional)** | `_selectedDocs['GOVERNMENT_ID']` is never validated in `_submitRegistration()`. |
| Affiliation Letter upload required? | **PASS (Already Optional)** | `_selectedDocs['AFFILIATION_LETTER']` is never validated in `_submitRegistration()`. |
| Registration API payload | **PASS** | `POST /doctors/self-register` (`lines 226-255`) sends zero document fields. |
| Optional post-register upload loop | **PASS** | Lines `280-285` loop over `_selectedDocs.keys`; if empty, `allDocsOk` stays `true` and navigation proceeds to `DoctorRegistrationSuccessScreen`. |
| Partial upload / failure handling | **PASS** | If a selected file fails to upload, profile creation is preserved, inline error + `Retry` button shown (`lines 773-792`). |
| UI copy clearly states "(Optional)" | **FAIL (UX Gap)** | Lines `674-676` display `'Medical License (PDF, max 5MB)'`, `'Government ID (PDF/Image)'`, `'Affiliation Letter (PDF, max 5MB)'` without `(Optional)`. |
| Client size limit vs. label consistency | **FAIL (Minor Discrepancy)** | `_pickDocument` enforces `10 MB` (`line 169`), matching backend `10 MB` (`doctor.service.ts:871`), while UI labels say `max 5MB` (`lines 674, 676`). |
| Unused legacy state fields | **PASS (Harmless)** | `_licenseDocName`, `_govIdDocName`, `_affiliationDocName` (`lines 46-48`) are declared but unused. |
| Metadata text fields still required | **PASS (Expected)** | `Medical License Number *` (`line 502`), `Issuing Body *` (`line 512`), `License Expiry Date *` (`line 537`), `Experience in Years *` (`line 558`), `Department *` (`line 655`), `Office Number *` (`line 665`). |

---

## 2. Admin Web Findings (`D:\careid\Admin_web`)

- **Primary Files:**
  - `src/components/doctors/AdminAddDoctor.tsx`
  - `src/services/doctorService.ts`

| Check | Status | Evidence / Detail |
|---|---|---|
| Add Doctor page located | **PASS** | `AdminAddDoctor.tsx` (1,297 lines) |
| Zod schema requires document uploads? | **PASS (Already Optional)** | `addDoctorSchema` (`lines 89-107`) has **no** document upload fields at all. Only `license` (text string, `min(3)`), `issuingBody`, `licenseExpiry`, etc. are validated. |
| Submit handler requires document uploads? | **PASS (Already Optional)** | `onSubmit` (`lines 332-386`) never blocks when `uploadedDocs` is empty. |
| Admin Web document file persistence | **FAIL (Pre-existing Gap)** | `handleDocChange` (`lines 321-330`) stores only `file.name` strings. `useAddDoctorMutation` (`doctorService.ts:935-954`) omits `verificationDocuments` from `POST /api/v1/admin/users` and never calls `POST /api/v1/doctors/:id/documents/upload`. |
| UI copy clearly states "(Optional)" | **FAIL (UX Gap)** | Subtitle reads `'Upload necessary documentation for compliance.'` (`AdminAddDoctor.tsx:991`); card titles omit `(Optional)` (`lines 1016, 1048, 1080`). |
| Metadata text fields still required | **PASS (Expected)** | `license`, `issuingBody`, `licenseExpiry`, `experienceYears`, `clinicalPracticeType`, `specialty`, `hospital`, `department`, `officeNumber`, `email`, `phone` (`lines 90-105`). |

---

## 3. Backend Findings (`D:\careid\backend`)

- **Primary Files:**
  - `src/modules/doctor/presentation/controllers/doctor.controller.ts`
  - `src/modules/doctor/presentation/dto/register-doctor.dto.ts`
  - `src/modules/doctor/application/use-cases/doctor.service.ts`
  - `src/modules/admin/presentation/controllers/admin.controller.ts`
  - `src/modules/admin/presentation/dto/admin-doctor-registration.dto.ts`
  - `src/modules/admin/application/use-cases/admin.service.ts`
  - `prisma/schema.prisma`

### API Endpoint Mapping

| Caller | Endpoint | Controller / DTO | Requires Uploaded Documents? |
|---|---|---|---|
| Doctor App | `POST /api/v1/doctors/self-register` | `DoctorPublicMasterDataController.selfRegisterDoctor` / `RegisterDoctorDto` | **NO** |
| Doctor App (optional follow-up) | `POST /api/v1/doctors/self-register/:id/documents/upload` | `uploadSelfRegisterDocument` (`x-registration-token` header) | Only validates `file` buffer is non-empty **when called** (`doctor.service.ts:868-870`) |
| Admin Web (`AdminAddDoctor`) | `POST /api/v1/admin/users` | Admin user creation endpoint | **NO** (does not accept or upload document files) |
| Admin Web (`useRegisterDoctorForUserMutation`) | `POST /api/v1/admin/doctors` | `AdminController.registerDoctor` / `AdminRegisterDoctorDto` | **NO** |
| Admin Direct API | `POST /api/v1/doctors` | `DoctorController.registerDoctor` / `RegisterDoctorDto` | **NO** |
| Authenticated Upload (post-reg) | `POST /api/v1/doctors/:id/documents/upload` | `DoctorController.uploadDocument` | Only validates `file` buffer is non-empty **when called** |
| Document Retrieval | `GET /api/v1/doctors/:id/documents/:docId/file` | `DoctorController.getDocumentFile` | Preserves existing access control |

### DTO Validation Rules

- **`RegisterDoctorDto` (`register-doctor.dto.ts:13-190`):**
  - Required (`@IsNotEmpty()`): `fullName`, `primarySpecialization`, `medicalCouncil`, `registrationNumber`, `licenseNumber`.
  - Document fields: **None**.
- **`AdminRegisterDoctorDto` (`admin-doctor-registration.dto.ts:12-304`):**
  - Required (`@IsNotEmpty()`): `userId`, `fullName`, `primarySpecialization`, `medicalCouncil`, `registrationNumber`, `licenseNumber`.
  - Document fields: **None**.

### Database Nullability (`prisma/schema.prisma`)

- **`DoctorProfile` (`lines 1008-1065`):**
  - Required (`NOT NULL`): `userId`, `fullName`, `primarySpecialization`, `medicalCouncil`, `registrationNumber` (`@unique`), `licenseNumber` (`@unique`), `providerIdentifier` (`@unique`), `verificationStatus` (default `PENDING`).
  - Optional (nullable): `gender`, `dateOfBirth`, `profilePhotoUrl`, `digitalSignatureUrl`, `biography`, `professionalSummary`, `registrationState`, `registrationCountry`, `registrationIssueDate`, `registrationExpiryDate`, `verificationNotes`, `verifiedBy`, `verifiedAt`, `department`, `emergencyPhone`.
  - Relation: `documents DoctorDocument[]` (0-to-many; 0 rows allowed).
- **`DoctorDocument` (`lines 1623-1635`):**
  - `medicalAttachmentId` is nullable (`String?`).
  - Allowed `documentType` values in `uploadDocument` (`doctor.service.ts:875-881`): `MEDICAL_LICENSE`, `DEGREE_CERTIFICATE`, `GOVERNMENT_ID`, `BOARD_CERTIFICATE`, `AFFILIATION_LETTER`.
  - Allowed formats: PDF (`%PDF-`), JPG/JPEG, PNG; max size `10 MB` (`lines 871-901`).

### Doctor Approval Dependency (`doctor.service.ts:569-629`)

| Check | Status | Detail |
|---|---|---|
| Does `verifyDoctor` require uploaded `DoctorDocument` rows? | **PASS (No hard block)** | `verifyDoctor()` transitions `PENDING` → `VERIFIED` directly on admin action (`ADMIN`, `SUPER_ADMIN`, `FACILITY_ADMIN`), updates user verification status, assigns `DOCTOR`/`VETERINARIAN` role, and writes `DoctorHistory` + `DoctorAuditLog`. |
| Does `DoctorProfile` start as `PENDING`? | **PASS** | `verificationStatus` defaults to `PENDING` (`schema.prisma:1031`). |
| Are unverified (`PENDING`) doctors blocked from facility-wide patients? | **PASS** | Verified in prior deployment (`DoctorService.getAuthorizedPatients` returns `[]` for `PENDING` doctors). |

---

## 4. Security & Existing Data Assessment

| Check | Status | Detail |
|---|---|---|
| Existing uploaded documents remain accessible | **PASS** | Served by `GET /api/v1/doctors/:id/documents/:docId/file` with owner/admin role checks. |
| Missing documents cause registration failure? | **PASS** | Neither Doctor App, Admin Web, nor Backend fails when 0 documents are uploaded. |
| Dummy documents generated? | **PASS** | None generated anywhere. |
| Approval/verification safeguards intact? | **PASS** | `verifyDoctor` requires `ADMIN`/`SUPER_ADMIN`/`FACILITY_ADMIN` and logs full audit history. |
| OCR workflow affected? | **PASS** | Patient/clinical OCR is unrelated to `DoctorDocument` registration uploads. |
| Unrelated authentication changes needed? | **PASS** | None needed. |

---

## 5. Existing Tests & Missing Tests

### Existing Tests Found
- `backend/src/modules/doctor/tests/doctor.service.spec.ts`
  - `registerDoctor` duplicate registration number (`line 81`).
  - `registerDoctor` success with `documents: []` (`line 94`).
  - `verifyDoctor` success with `documents: []` (`line 140`).
- `backend/src/modules/doctor/tests/doctor-profile-sync.spec.ts`
  - `registerDoctor` issues scoped `registrationUploadToken` and validates mismatch (`line 141`).
  - `uploadDocument` rejects empty file with `BadRequestException` (`line 182`).
- `backend/src/modules/admin/tests/admin-doctor-creation.spec.ts` & `admin-doctor-registration.spec.ts`
  - Admin doctor registration flows with `documents: []`.
- `CAREID_doctor_app/test/doctor_registration_dropdowns_test.dart` & `doctor_registration_country_overflow_test.dart`
  - Dropdown loading and country picker overflow checks.

### Missing Tests (NOT TESTED)
- **NOT TESTED:** Doctor App widget test verifying `Submit Registration` succeeds with 0 documents selected.
- **NOT TESTED:** Doctor App widget test verifying partial upload (1 of 3 documents selected) and retry on upload failure.
- **NOT TESTED:** Admin Web test verifying `AdminAddDoctor` submits with 0 documents (and, if fixed separately, persists uploaded `File` objects via `/documents/upload`).
- **NOT TESTED:** Backend unit test verifying `uploadDocument` rejects invalid MIME/magic bytes (e.g. non-PDF/JPG/PNG) and files > 10 MB.

---

## 6. Files Requiring Modification (If UX Clarity / Admin Fix Approved)

Because backend and client validation already treat all 3 document uploads as **optional**, **no backend or DB changes are required** to make them optional.

Recommended **minimal** changes (pending approval):

1. **Doctor App — `lib/features/auth/doctor_registration_screen.dart` (UI copy only):**
   - Update section title/labels at lines `673-676` to clearly indicate optionality and accurate size limit:
     - `'5. Verification Documents (Optional)'`
     - `'Medical License (Optional — PDF/Image, max 10MB)'`
     - `'Government ID (Optional — PDF/Image, max 10MB)'`
     - `'Affiliation Letter (Optional — PDF/Image, max 10MB)'`
2. **Admin Web — `src/components/doctors/AdminAddDoctor.tsx` (UI copy only):**
   - Update subtitle at line `991` to `'Optionally upload compliance documentation. Documents can also be added later.'`
   - Update card labels at lines `1016, 1048, 1080` to include `(Optional)` (and align size text with backend `10MB`).
3. **Optional Separate Task (Admin Web real file upload bug):**
   - Store actual `File` objects in `AdminAddDoctor.tsx` and upload them after user creation via `POST /api/v1/doctors/:id/documents/upload` in `doctorService.ts`.
4. **Tests:**
   - Add widget/unit tests covering 0-document and 1-document registration flows in Doctor App and backend invalid-format rejection test.

---

## 7. Risks & Backward Compatibility

- **Low risk** for UI copy updates — zero API, DTO, schema, or auth changes.
- **Compliance note:** Because `verifyDoctor` does not require `DoctorDocument` rows either, admins should continue reviewing license numbers/issuing bodies externally before approving `PENDING` doctors, or decide separately if document upload should become mandatory *at approval time* (not registration time).

---

**Audit complete. No files were edited, no migrations were run, and no builds or deployments were performed. Awaiting approval before making any changes.**
