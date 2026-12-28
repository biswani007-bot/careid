# CareID — Optional Doctor Document Upload & Complete Document Deletion QA Report

**Date:** 2026-12-26  
**Scope:** Local implementation & verification across Backend, Doctor App, and Admin Web (**NOT deployed to production yet — awaiting explicit approval**)

---

## 1. Original Audit Findings & Root Cause

1. **Optional Upload:** None of the three document uploads (`Medical License`, `Government ID`, `Affiliation Letter`) were required in code in Doctor App, Admin Web, or Backend — only metadata text fields (`medicalCouncil`, `registrationNumber`, `licenseNumber`) were required. However, UI labels omitted `(Optional)`, showed `max 5MB` instead of backend `10MB`, and Admin Web said *"Upload necessary documentation for compliance."*
2. **Admin Web Persistence Bug:** `AdminAddDoctor.tsx` stored only filenames (not `File` objects), and `useAddDoctorMutation` never called `POST /api/v1/doctors/:id/documents/upload`.
3. **Missing Deletion:** There was **no** `DELETE /api/v1/doctors/:id/documents/:docId` or `DELETE /api/v1/doctors/self-register/:id/documents/:docId` endpoint, no repository/service deletion methods, no `docId` tracking in `DoctorRegistrationScreen`, and no remove/delete (✕) UI in either Doctor App or Admin Web.

---

## 2. Modified & Added Files

### Backend (`D:\careid\backend`)
- `src/modules/doctor/domain/repositories/doctor.repository.interface.ts` — Added `findDocumentById?` and `deleteDocument?`.
- `src/modules/doctor/infrastructure/database/doctor.repository.ts` — Implemented `findDocumentById` and `deleteDocument` on `DoctorDocument`.
- `src/modules/doctor/application/use-cases/doctor.service.ts` — Added `deleteDocument(callerUserId, roles, id, docId, reason?)`.
- `src/modules/doctor/presentation/controllers/doctor.controller.ts` — Added:
  - `DELETE /api/v1/doctors/self-register/:id/documents/:docId` (scoped by `x-registration-token`)
  - `DELETE /api/v1/doctors/:id/documents/:docId` (`@Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')`)
- `src/modules/doctor/tests/doctor-profile-sync.spec.ts` — Added 5 new test suites covering authorized deletion, cross-doctor `403`, mismatched `doctorId`/`docId` `404`, `VERIFIED` credential protection + admin reason + history logging + shared `MedicalAttachment` preservation, and oversized/invalid-format upload rejection.

### Doctor App (`D:\careid\CAREID_doctor_app`)
- `lib/core/constants/api_constants.dart` — Added `doctorDocumentById` and `selfRegisterDocumentById`.
- `lib/data/services/careid_api_services.dart` — Added `deleteRegistrationDocument` and `deleteDocument`.
- `lib/features/auth/doctor_registration_screen.dart` — Added explicit `(Optional)` labels & `max 10MB` copy, tracked returned `_uploadedDocIds`, added visible ✕ remove button (local-only clear before upload; confirmation dialog + backend `DELETE` after upload).
- `lib/features/profile_settings/professional_credentials_screen.dart` — Added visible delete icon button with confirmation dialog calling `DoctorService().deleteDocument(...)` and refreshing via `_loadLiveCredentials()`.
- `test/doctor_registration_optional_docs_test.dart` *(new)* — Verifies all 3 documents display `(Optional)` and `max 10MB`.

### Admin Web (`D:\careid\Admin_web`)
- `src/services/doctorService.ts` — Added `verificationDocumentFiles` real `File` upload loop (`POST /api/v1/doctors/:id/documents/upload`) inside `useAddDoctorMutation`, and added `useDeleteDoctorDocumentMutation` (`DELETE /api/v1/doctors/:id/documents/:docId`).
- `src/components/doctors/AdminAddDoctor.tsx` — Marked all 3 document cards `(Optional)` with `PDF or Image, max 10MB`, updated subtitle to *"Upload verification documents if available. Documents can also be added later."*, stored real `File` objects, enforced 10MB client check, and added visible ✕ remove button before submission.
- `src/components/doctors/AdminDoctorProfile.tsx` — Added visible **Delete** button next to **View** for persisted documents with confirmation modal (requiring an explicit deletion reason when `verificationStatus === 'VERIFIED'`).

---

## 3. Backend Safety & Security Summary

- **Authorization:** Only the owning doctor (`doctor.userId === callerUserId`), a valid `x-registration-token` matching `doctorId` during self-registration, or `ADMIN` / `SUPER_ADMIN` can delete a document.
- **Verified Credential Protection:** Non-admin doctors receive `403 ForbiddenException` when attempting to delete a `VERIFIED` document. Admins must provide a non-empty `reason` (`400 BadRequestException` if omitted), logged in both `DoctorAuditLog` (`VERIFIED_DOCUMENT_DELETED`) and `DoctorHistory` (`DOCUMENT_DELETED`).
- **Storage Safety:** Resolves strictly inside `data/uploads/doctor-documents/<doctorId>/` and unlinks only files starting with `${docId}_` (path-traversal protected).
- **Shared Attachment Preservation:** Deletes only the `DoctorDocument` association row — never deletes `MedicalAttachment` records or clinical files.
- **No Schema Migrations:** Reuses existing `DoctorDocument`, `DoctorAuditLog`, and `DoctorHistory` models.

---

## 4. Verification Results

| Check | Status | Result |
|---|---|---|
| Backend `npm run build` (`nest build`) | **PASS** | Exit code `0` |
| Backend Jest (`doctor-profile-sync.spec.ts`) | **PASS** | `14 passed, 14 total` |
| Admin Web `npm run build` (`tsc -b && vite build`) | **PASS** | Exit code `0` (`dist/assets/index-YI31pYpP.js`) |
| Doctor App `flutter analyze` (4 modified files) | **PASS** | `0 errors` (5 pre-existing infos/warnings) |
| Doctor App `flutter test test/doctor_registration_optional_docs_test.dart` | **PASS** | `1/1 All tests passed!` |
| Live production upload/delete smoke test | **NOT TESTED** | Awaiting deployment approval |
| Interactive screenshots | **NOT TESTED** | Pending deployment / device build approval |

---

## 5. Pending Deployment Steps (Awaiting Explicit Approval)

1. Back up and deploy the 4 modified backend files (`doctor.repository.interface.ts`, `doctor.repository.ts`, `doctor.service.ts`, `doctor.controller.ts`), rebuild, and reload PM2 `careid-backend` (zero DB migration required).
2. Back up and deploy `Admin_web/dist` to `/www/wwwroot/careidadmin.vnvision.in`.
3. Build and install updated Doctor App release APK (`versionCode=2024`, preserving signing cert `[47bf44d9]`) on `0025565BN000479`.
