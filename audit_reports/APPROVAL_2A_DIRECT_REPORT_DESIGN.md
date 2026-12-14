# CAREID — APPROVAL 2A: DIRECT REPORT PERSISTENCE DESIGN

**Status:** REVIEW ONLY — Active `schema.prisma` and integration database are unchanged.  
**Review Artifacts:**
- Design Document: `D:\careid\audit_reports\APPROVAL_2A_DIRECT_REPORT_DESIGN.md`
- Proposed Prisma Schema Diff: `D:\careid\audit_reports\approval_2a_prisma.review.diff`
- Proposed Additive SQL Migration: `D:\careid\audit_reports\approval_2a_migration.review.sql`

---

## 1. Proposed Prisma Schema Diff (Review-Only)
See `D:\careid\audit_reports\approval_2a_prisma.review.diff`:
- Adds `DirectReportUpload` (`direct_report_uploads`) with composite unique keys on `PatientProfile(id, userId)` and `FamilyMember(id, patientProfileId)`.
- Adds `onDelete: Restrict, onUpdate: Restrict` foreign keys to `PatientProfile`, `FamilyMember`, `MedicalRecord`, `MedicalAttachment`, and `AttachmentVersion`.

## 2. Proposed Additive SQL Migration (Review-Only)
See `D:\careid\audit_reports\approval_2a_migration.review.sql`:
- Additive-only DDL (`CREATE TABLE direct_report_uploads`, candidate unique indexes, `CHECK` constraints for `SELF`/`FAMILY_MEMBER` parity, and SQL triggers protecting linked parent rows).
- Zero historical DML, zero `DELETE`/`UPDATE` on existing clinical rows, zero `DROP`/`CASCADE`.

## 3. Independent Report Type & Record Destination
- `reportType`: `IMAGING | CLINICAL_REPORT | LAB_REPORT`
- `recordDestination`: `GENERAL_MEDICAL | DENTAL | VISION | PET` (PET upload gated on separate veterinary identity/ownership contract).
- Patient App `Reports` branch bypasses OCR; existing `Records` OCR workflow is preserved untouched.

## 4. Immutable `SELF` / `FAMILY_MEMBER` Clinical Ownership
- Booking profile resolved exclusively from authenticated user; never trust client-supplied `patientProfileId`.
- `SELF` requires `familyMemberId = null`; `FAMILY_MEMBER` requires an active `familyMemberId` owned by `patientProfileId`.
- Enforced by composite DB FKs (`dr_account_fk`, `dr_family_fk`) and SQL `CHECK` constraints.

## 5. Family-Member Deletion Protection
- `onDelete: Restrict, onUpdate: Restrict` on `direct_report_uploads` prevents physical deletion or reassignment of referenced `FamilyMember` or `PatientProfile` rows; archive/revoke sharing instead.

## 6. Durable Upload Idempotency & Recovery States
- Client generates one random `idempotencyKey` per upload intent; server computes canonical `requestFingerprint` (account, uploader, `recipientType`, `familyMemberId`, `reportType`, `recordDestination`, normalized title, filename, canonical MIME, `fileSize`, `sha256`).
- State machine: `PENDING -> UPLOADING -> STORED -> READY` (or `FAILED` with lease token/expiry fencing).
- Mismatched fingerprint on same `(patientProfileId, idempotencyKey)` returns `HTTP 409`.
- `READY` receipts atomically link `medicalRecordId`, `originalAttachmentId`, and `originalVersionId` (version `1`) in one DB transaction.

## 7. Original Attachment / Version Association
- `DirectReportUpload` pins `originalAttachmentId`, `originalVersionId`, and `originalVersion = 1` with `sha256`, `canonicalMimeType`, `fileSize`, and `storageKey`.
- Original bytes and SHA-256 checksum are preserved immutably; generic update/version routes cannot overwrite the pinned original.

## 8. Secure DICOM, PDF, JPEG, PNG & WebP Validation
- **Size limit:** Retain `15 MiB` (`15,728,640` bytes) per file.
- **No OCR:** Direct report uploads never invoke Gemini/OCR extraction.
- **Validation:** Bounded structural + magic-byte validation for `application/dicom` (`.dcm`), `application/pdf`, `image/jpeg`, `image/png`, and `image/webp`.
- **DICOM UI:** `"DICOM preview is not currently supported. Download the original DICOM file."`

## 9. Authenticated & Consent-Aware Report Access
- Original stream route resolves metadata by stable IDs and trusted `storageKey`, revalidating caller, clinical subject scope, and doctor authorization/consent (`private, no-store`, `X-Content-Type-Options: nosniff`, forced download for DICOM).

## 10. Backup, Dry-Run & Rollback Plans
- **Backup:** `pg_dump` custom format of `careid_integration_db` + coordinated storage volume snapshot before applying any migration.
- **Dry-Run:** Apply reviewed migration transaction on an isolated DB copy first; verify pre/post row counts, digests, and legacy API queries.
- **Rollback:** Transaction rollback on failure; if runtime rollback is needed post-commit, disable the new endpoint via feature gate while preserving schema & data.

## 11. Historical-Data Preservation Checks
- Legacy `medical_records` (143), `medical_attachments` (236), `attachment_versions` (215), and `medical_reports` (31) are untouched and not backfilled.
- Do **not** run `prisma migrate deploy` blindly (would apply unapproved RX-10 migration); use targeted migration execution.

## 12. Implemented Code vs Proposed Changes & Remaining Blockers
- **Already Implemented:** Backend `file-security.util.ts` (`application/dicom` magic-byte validation); Patient App 15 MiB limit (`document_picker_helper.dart`) & `Reports` filter (`medical_records_page.dart`); Doctor Web `reportService.ts` / `attachmentService.ts` & RX-09 screening.
- **Proposed (Not Yet Implemented):** `DirectReportUpload` Prisma model & SQL migration; backend `POST /records/direct-reports` intake & stream routes; Patient App `.dcm` picker & `Imaging` / `Clinical Report` / `Lab Report` upload UI.
- **Required Tests:** Idempotency conflict (`409`), `SELF` vs `FAMILY_MEMBER` isolation, DICOM magic-byte rejection, 15 MiB boundary, and authenticated original download hash-match.

---

**Decision:** **APPROVE DESIGN** (pending explicit user approval to apply `approval_2a_prisma.review.diff` and `approval_2a_migration.review.sql`).
