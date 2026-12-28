# CareID — Doctor Verification Document Removal Audit

**Date:** 2026-12-26  
**Mode:** STRICT READ-ONLY (zero source files edited, zero documents deleted, zero DB or service changes)  
**Project Root:** `D:\careid`

---

## Executive Summary

**Doctor verification document deletion is completely unimplemented across all three layers:**
1. **Backend:** There is **no** `DELETE /api/v1/doctors/:id/documents/:docId` endpoint, service method, or repository delete method.
2. **Doctor App:** There is **no** remove/delete (✕) button in `DoctorRegistrationScreen` or `ProfessionalCredentialsScreen`, no backend deletion API helper, and `DoctorRegistrationScreen` does not store returned `doc.id` values.
3. **Admin Web:** `AdminAddDoctor.tsx` captures only filenames (never uploads real `File` objects to `/documents/upload`) and has no remove (✕) button. `AdminDoctorProfile.tsx` / `ViewDoctorDocDialog.tsx` support **view/download only**; `EditDoctorProfileDialog.tsx` has no document controls.

---

## 1. Doctor App Findings (`D:\careid\CAREID_doctor_app`)

- **Registration Screen:** `lib/features/auth/doctor_registration_screen.dart`
- **Credentials Screen:** `lib/features/profile_settings/professional_credentials_screen.dart`
- **API Client:** `lib/core/constants/api_constants.dart` & `lib/data/services/careid_api_services.dart`

| Check | Status | Evidence / Detail |
|---|---|---|
| Document selection & upload | **PASS** | `_pickDocument` (`lines 157-181`) + `_uploadSingleRegistrationDoc` (`lines 183-212`) → `POST /doctors/self-register/:id/documents/upload` (`careid_api_services.dart:476-485`). |
| Uploaded document preview / view / download | **PASS** | `professional_credentials_screen.dart` fetches/downloads via `GET /doctors/:id/documents/:docId/file` (`careid_api_services.dart:599-608`). |
| Remove/delete (✕) button in registration UI | **FAIL (Missing)** | `_docPickerRow` (`lines 732-796`) only renders `OutlinedButton.icon` to pick/replace and a `Retry` button on failure. No remove/clear (✕) action exists. |
| Remove/delete button in Professional Credentials UI | **FAIL (Missing)** | `professional_credentials_screen.dart` supports upload/view/download only. |
| Returned `docId` tracking during registration | **FAIL (Missing)** | `_uploadSingleRegistrationDoc` (`line 194`) discards the returned `DoctorDocumentResponseDto` (`id` is never saved in `_docUploadState` or a map). |
| Backend deletion API helper | **FAIL (Missing)** | `api_constants.dart:120-126` defines only upload and file-read URLs — no delete URL. |
| Can ✕ remove an already-uploaded document from backend? | **FAIL** | Neither the button nor the API endpoint exists. |
| Local selection cleanup | **FAIL (Missing)** | Once picked in `_selectedDocs[key]`, a user can only overwrite it, not remove it. |

---

## 2. Admin Web Findings (`D:\careid\Admin_web`)

- **Add Doctor:** `src/components/doctors/AdminAddDoctor.tsx`
- **Edit Doctor Dialog:** `src/components/doctors/EditDoctorProfileDialog.tsx`
- **Doctor Profile & Viewer:** `src/components/doctors/AdminDoctorProfile.tsx`, `src/components/doctors/ViewDoctorDocDialog.tsx`
- **Service:** `src/services/doctorService.ts`

| Check | Status | Evidence / Detail |
|---|---|---|
| Add Doctor selects files | **PASS (Partial)** | `handleDocChange` (`AdminAddDoctor.tsx:321-330`) stores only `file.name` strings in `uploadedDocs` — **not** `File` objects. |
| Add Doctor actually uploads selected files to backend? | **FAIL** | `useAddDoctorMutation` (`doctorService.ts:935-954`) calls `POST /api/v1/admin/users` without `verificationDocuments` and never calls `POST /api/v1/doctors/:id/documents/upload`. |
| Add Doctor remove/delete (✕) button | **FAIL (Missing)** | Cards (`lines 997-1091`) have no clear/remove button. |
| Edit Doctor Profile document management | **FAIL (Missing)** | `EditDoctorProfileDialog.tsx` manages only metadata (`licenseExpiry`, etc.), no documents. |
| Doctor Profile view/download existing documents | **PASS** | `AdminDoctorProfile.tsx` uses `useDoctorDocumentsQuery(doctorId)` (`line 90`) + `ViewDoctorDocDialog.tsx` (`line 67`: `GET /api/v1/doctors/:id/documents/:docId/file`). |
| Admin Web document delete action | **FAIL (Missing)** | Zero delete buttons, confirmation dialogs, or mutations exist in `AdminDoctorProfile.tsx` or `ViewDoctorDocDialog.tsx`. |

---

## 3. Backend Findings (`D:\careid\backend`)

- **Controller:** `src/modules/doctor/presentation/controllers/doctor.controller.ts`
- **Service:** `src/modules/doctor/application/use-cases/doctor.service.ts`
- **Repository:** `src/modules/doctor/infrastructure/database/doctor.repository.ts`
- **Schema:** `prisma/schema.prisma`

### Endpoints

| Endpoint | Status | Detail |
|---|---|---|
| `POST /api/v1/doctors/self-register/:id/documents/upload` | **PASS** | Creates `DoctorDocument` row + writes file to local disk (`doctor.controller.ts:83-98`). |
| `POST /api/v1/doctors/:id/documents/upload` | **PASS** | Authenticated upload for `DOCTOR`, `VETERINARIAN`, `DOCTOR_VET`, `ADMIN`, `SUPER_ADMIN` (`doctor.controller.ts:724-743`). |
| `GET /api/v1/doctors/:id/documents/:docId/file` | **PASS** | Owner/admin check, streams file from disk or linked `MedicalAttachment.storageKey` (`doctor.controller.ts:745-765`). |
| `DELETE /api/v1/doctors/:id/documents/:docId` | **FAIL (Missing)** | Does **not** exist in controller, service, or repository. |
| `DELETE /api/v1/doctors/self-register/:id/documents/:docId` | **FAIL (Missing)** | Does **not** exist for pending self-registrations using `x-registration-token`. |

### Database Relationships (`prisma/schema.prisma`)

- **`DoctorDocument` (`lines 1623-1635`):**
  - `id` (UUID PK)
  - `doctorProfileId` (FK → `DoctorProfile.id`, `onDelete: Cascade`)
  - `documentType` (`String` — e.g. `MEDICAL_LICENSE`, `GOVERNMENT_ID`, `AFFILIATION_LETTER`)
  - `medicalAttachmentId` (`String?`, FK → `MedicalAttachment.id`, `onDelete: SetNull`)
  - `verificationStatus` (`String`, default `"PENDING"`)
  - `createdAt` (`DateTime`)
- **Incoming References:** Only `DoctorProfile.documents` (`line 1051`) and `MedicalAttachment.doctorDocuments` (`line 1366`).
- **OCR References:** **None** — `DoctorDocument` has zero foreign-key links to `OcrDocument`, `OcrExtraction`, or `OcrReview`.

### Physical Storage Findings

- Direct uploads (`uploadDocument`, `doctor.service.ts:910-915`) write to **local disk**:
  ```
  <process.cwd()>/data/uploads/doctor-documents/<doctorId>/<docId>_<safeOriginalName>
  ```
- Legacy `attachDocument` rows may instead reference a shared `MedicalAttachment.storageKey` (`doctor.service.ts:974-986`).
- **Safe deletion rule required:** Only unlink files located strictly under `data/uploads/doctor-documents/<doctorId>/` whose filename starts with `${docId}_`. **Never** delete a `MedicalAttachment` row or its underlying `storageKey` file, because it may be shared with clinical records.

---

## 4. Security Audit

| Check | Status | Detail |
|---|---|---|
| Doctor cannot delete another doctor's documents | **NOT TESTED (Endpoint Missing)** | Must enforce `isAdmin \|\| doctor.userId === callerUserId` (matching `uploadDocument` line `864` & `getDocumentFile` line `947`). |
| Admin permissions enforced | **NOT TESTED (Endpoint Missing)** | Must allow `ADMIN` / `SUPER_ADMIN` (and reject non-owner doctors/patients). |
| Self-registration deletion auth | **NOT TESTED (Endpoint Missing)** | Must verify `x-registration-token` via existing `verifyRegistrationUploadToken(id, token)` and only allow deletion while `verificationStatus === 'PENDING'`. |
| Verified document audit protection | **FAIL (Missing Policy/Check)** | Future endpoint should either block deleting `VERIFIED` documents by non-admins or log `DOCUMENT_DELETED` with `documentType`, `docId`, and `performedBy` in `DoctorAuditLog`. |
| Shared `MedicalAttachment` protection | **PASS (Design Clear)** | Delete only the `DoctorDocument` association row — never cascade-delete `MedicalAttachment`. |
| Existing clinical documents unaffected | **PASS** | `DoctorDocument` is completely isolated from clinical `MedicalRecord` / OCR tables. |

---

## 5. Test Coverage

| Test Case | Status | Detail |
|---|---|---|
| Backend `uploadDocument` rejects empty file | **PASS (Exists)** | `doctor-profile-sync.spec.ts:182` |
| Backend `registerDoctor` issues scoped `registrationUploadToken` | **PASS (Exists)** | `doctor-profile-sync.spec.ts:141` |
| Backend document deletion | **NOT TESTED (Missing)** | No endpoint exists. |
| Unauthorized cross-doctor deletion | **NOT TESTED (Missing)** | No endpoint exists. |
| Shared attachment protection | **NOT TESTED (Missing)** | No endpoint exists. |
| Storage cleanup on delete | **NOT TESTED (Missing)** | No endpoint exists. |
| UI refresh & error handling after delete | **NOT TESTED (Missing)** | No delete UI exists in Doctor App or Admin Web. |

---

## 6. Exact Files Requiring Changes (When Approved)

### Backend (`D:\careid\backend`)
1. `src/modules/doctor/domain/repositories/doctor.repository.interface.ts` — add `findDocumentById` / `deleteDocument`.
2. `src/modules/doctor/infrastructure/database/doctor.repository.ts` — implement `findDocumentById(docId)` & `deleteDocument(docId)` on `this.db.doctorDocument`.
3. `src/modules/doctor/application/use-cases/doctor.service.ts` — implement `deleteDocument(callerUserId, roles, doctorId, docId)` (owner/admin auth, `VERIFIED` guard for non-admins, delete DB row, safely unlink local disk file under `data/uploads/doctor-documents/<doctorId>/<docId>_*` only, never touch `MedicalAttachment`, log `DOCUMENT_DELETED` in `DoctorAuditLog`).
4. `src/modules/doctor/presentation/controllers/doctor.controller.ts` — add:
   - `DELETE /api/v1/doctors/:id/documents/:docId` (`@Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')`)
   - `DELETE /api/v1/doctors/self-register/:id/documents/:docId` (verified via `x-registration-token`)
5. Tests: `src/modules/doctor/tests/doctor-profile-sync.spec.ts` (authorized delete, cross-doctor `403`, missing `404`, verified-doc protection, disk unlink vs. shared `MedicalAttachment` untouched).

### Doctor App (`D:\careid\CAREID_doctor_app`)
1. `lib/core/constants/api_constants.dart` — add delete URLs for both authenticated and self-register routes.
2. `lib/data/services/careid_api_services.dart` — add `deleteDocument` & `deleteRegistrationDocument`.
3. `lib/features/auth/doctor_registration_screen.dart` — track uploaded `doc.id` in `_uploadedDocIds[key]`, add ✕ icon button on `_docPickerRow` with confirmation dialog (local-only clear if not uploaded; backend DELETE if uploaded), refresh UI, show error snackbar on failure.
4. `lib/features/profile_settings/professional_credentials_screen.dart` — add ✕ / delete button with confirmation dialog, backend DELETE, refresh document list.

### Admin Web (`D:\careid\Admin_web`)
1. `src/services/doctorService.ts` — add `useDeleteDoctorDocumentMutation` calling `DELETE /api/v1/doctors/:id/documents/:docId` (and optionally wire real `File` uploads in `useAddDoctorMutation` via `POST /api/v1/doctors/:id/documents/upload`).
2. `src/components/doctors/AdminAddDoctor.tsx` — store real `File` objects and add ✕ clear button for local selection before submission.
3. `src/components/doctors/AdminDoctorProfile.tsx` (and/or `ViewDoctorDocDialog.tsx`) — add delete button with confirmation dialog calling `useDeleteDoctorDocumentMutation`, invalidating the documents query on success.

---

**Audit complete. Zero files modified, zero documents deleted, zero DB or deployment changes made. Awaiting approval before implementation.**
