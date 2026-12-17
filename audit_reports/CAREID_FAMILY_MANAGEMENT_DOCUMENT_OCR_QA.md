# CareID — Family Management, Supporting Document Upload & OCR Verification QA Report

**Date:** 2026-12-17  
**Environment:** Local Integration (`http://127.0.0.1:3001/api/v1`, Admin Web `http://localhost:5174`, PostgreSQL `careid_integration_db`, Physical Android Device `0025565BN000479`)  
**Scope:** Patient App (`CAREID_patient_app`), Backend (`backend`), Admin Panel (`Admin_web`)

---

## 1. Executive Summary

| Task | Description | Status |
|---|---|---|
| **Task 1** | Hide Pending Consent Requests (`Review Requests`) purple card from Family Management | **PASS** |
| **Task 2** | Remove `Send Invitation` button from Add Family Member Review & Confirm (`Step 3 of 3`) | **PASS** |
| **Task 3** | Fix Supporting Document Upload (`403 Forbidden` / `"supporting document was not saved"`) | **PASS** |
| **Task 4** | Implement Automatic OCR Verification for matching family supporting documents & `REVIEW_REQUIRED` routing for mismatches/low confidence | **PASS** |
| **Task 5** | Automated Backend Jest tests, Flutter widget tests, Flutter static analysis, Admin Web build & APK build | **PASS** |
| **Task 6** | Physical Android Device (`0025565BN000479`) E2E + PostgreSQL + Admin Panel OCR Queue Verification | **PASS** |

---

## 2. Root Cause Analysis

### Task 1 — Pending Consent Requests Card
- `D:\careid\CAREID_patient_app\lib\features\family\presentation\pages\family_dashboard_page.dart` rendered Card 2 (`Pending Consent Requests` / `Review Requests` CTA) directly below `Family Ecosystem`, plus an unflexed `'Recent Updates'` `Text` that risked narrow-viewport overflow.

### Task 2 — Send Invitation Button
- `D:\careid\CAREID_patient_app\lib\features\family\presentation\pages\add_family_member_review_page.dart` rendered two bottom CTAs (`Add Family Member` and `Send Invitation`).

### Task 3 — Supporting Document Upload Failure
- `AddFamilyMemberReviewPage` previously called `HealthRecordsService.uploadRecordDirect` (`POST /records/upload`) **before** `grantConsent(category: 'MEDICAL_RECORDS')` ran, causing `403 Forbidden: Access denied: MEDICAL_RECORDS permission is not granted or has expired for this family member` and bypassing the OCR pipeline completely.

---

## 3. Implemented Changes

### Patient App (`D:\careid\CAREID_patient_app`)
1. `lib/features/family/presentation/pages/family_dashboard_page.dart`:
   - Removed the `Pending Consent Requests` (`Review Requests`) card and preceding `SizedBox(height: 16)`.
   - Preserved underlying `family_consent_requests_page.dart`, consent APIs, and `Family Ecosystem` / `Quick Management` / `Recent Updates` sections.
   - Wrapped `'Recent Updates'` `Text` in `Flexible` to prevent horizontal overflow at `360dp`.
2. `lib/features/family/presentation/pages/add_family_member_review_page.dart`:
   - Removed the `Send Invitation` button and preceding `SizedBox(height: 12)` while preserving `_isCreating` / `_isSending` duplicate-submission guards on `Add Family Member`.
   - Switched supporting document upload to `FamilyService.instance.uploadSupportingDocument(...)` after member creation, accepting `Uint8List` or `List<int>`, and surfacing `documentErrorMessage` if upload fails.
3. `lib/features/family/data/family_service.dart`:
   - Added `uploadSupportingDocument` calling `POST /ocr/family-members/:memberId/supporting-document` with multipart file upload (`documentType: 'IDENTITY'`).
4. `test/family_management_document_ocr_test.dart`:
   - Added widget tests verifying `FamilyDashboardPage` (hidden Pending Consent Requests card + `360dp`, `393dp`, `412dp` responsiveness) and `AddFamilyMemberReviewPage` (no `Send Invitation` button).

### Backend (`D:\careid\backend`)
1. `src/modules/ocr/application/use-cases/family-document-matcher.ts`:
   - Implemented `evaluateFamilySupportingDocumentOcrMatch`, `normalizeIdentityString`, `normalizeDateToIso`, and `extractDobFromMemberNotes`.
   - Requires: non-empty extraction, supported document type (`IDENTITY`, `BIRTH_CERTIFICATE`, `PASSPORT`, `DRIVERS_LICENSE`, `NATIONAL_ID`, `GOVERNMENT_ID`, `HEALTH_RECORD`, `MEDICAL_REPORT`, `CLINICAL_DOCUMENT`), normalized full name match, secondary identity factor (DOB match or document ID + guardian name; never name alone), confidence `>= 0.80`, and no `?` uncertain fields.
   - Routes auto-approved matches to `COMPLETED` and failures to `REVIEW_REQUIRED` with explicit `blockedReasons`.
2. `src/modules/ocr/application/use-cases/ocr.service.ts`:
   - Added `processFamilySupportingDocument` with ownership verification (`ForbiddenException` on cross-family access), SHA-256 checksum deduplication, `registerAiOcrJob`, `evaluateFamilySupportingDocumentOcrMatch`, `confirmPatientOcrRecordTransaction`, and `ocrAuditLog` entries.
   - Does **not** mutate `family_members.verification_status` or `users.account_verification_status`.
3. `src/modules/ocr/presentation/controllers/ocr.controller.ts`:
   - Added `@Post('family-members/:memberId/supporting-document')` (`uploadFamilySupportingDocument`).
4. `src/modules/ocr/infrastructure/database/ocr.repository.ts`:
   - Added `notes: true` to `findFamilyMemberById` select so `DOB` stored in `family_members.notes` is available to the matcher.
5. `src/modules/ocr/tests/family-document-matcher.spec.ts`:
   - Added unit tests covering auto-approval, name-only blocking, name/DOB mismatch, low confidence, and uncertain `?` fields.

---

## 4. Automated Test & Build Verification

| Check | Command | Result |
|---|---|---|
| Backend Jest Tests | `npx jest src/modules/ocr/tests/family-document-matcher.spec.ts src/modules/ocr/tests/ocr.service.spec.ts` | **PASS** (2 suites, 8/8 tests passed) |
| Flutter Widget & Responsive Tests | `flutter test test/family_management_document_ocr_test.dart` | **PASS** (4/4 tests passed; 360dp/393dp/412dp verified) |
| Flutter Static Analysis | `flutter analyze --no-fatal-infos --no-fatal-warnings lib test/family_management_document_ocr_test.dart` | **PASS** (Exit 0, 0 errors) |
| Admin Web Production Build | `cd D:\careid\Admin_web; npm run build` | **PASS** (`✓ built in 3.37s`, Exit 0) |
| Backend Integration Container | `docker compose -f docker-compose.integration.yml up -d --build --no-deps backend` | **PASS** (Built & started, Exit 0) |
| Patient App Local Integration APK | `flutter build apk --debug --dart-define=USE_LOCAL_BACKEND=true` | **PASS** (Built & installed on `0025565BN000479`) |

---

## 5. End-to-End Verification Results

### A. API & PostgreSQL Verification (`verify_family_e2e.mjs` + `psql`)
1. **Matching PDF (`Leo Alpha`, `Leo_Birth_Certificate.pdf`, matching DOB `2018-05-12`):**
   - `ocrJobId`: `e836aa88-a84f-43a7-99cf-00d21b50aa29`
   - `status`: `COMPLETED`, `autoApproved`: `true`, `overall_confidence`: `0.92`, `blocked_reason`: `NULL`
   - `ocr_verifications`: `1`, `ocr_audit_logs`: `3`
   - `family_members.verification_status`: remained `UNVERIFIED` (not falsely marked verified by OCR)
2. **Duplicate Upload Check:**
   - Returned `201` with `sameJob: true` (SHA-256 deduplicated to the existing job).
3. **Mismatched PDF (`Maya Alpha`):**
   - `ocrJobId`: `b5139f3e-a86b-49cb-afc8-25028ca5fe3b`
   - `status`: `REVIEW_REQUIRED`, `overall_confidence`: `0.89`
   - `blocked_reason`: `IDENTITY_NAME_MISMATCH, IDENTITY_DOB_MISMATCH`
4. **Low Confidence / Blank PNG (`Zoe Alpha`):**
   - `ocrJobId`: `91215c2a-c6b4-4968-8fb0-02756e62e054`
   - `status`: `REVIEW_REQUIRED`, `overall_confidence`: `0`
   - `blocked_reason`: `OCR_EXTRACTION_FAILED_OR_EMPTY, UNSUPPORTED_DOCUMENT_TYPE:OTHER, LOW_OCR_CONFIDENCE, MISSING_EXTRACTED_NAME, INSUFFICIENT_IDENTITY_PROOF_MISSING_DOB`
5. **Cross-Family Isolation (Patient B accessing Patient A's member/job/attachment):**
   - `upload=403`, `ocrJob=404`, `attachment=404`

### B. Physical Android Device QA (`0025565BN000479`)
1. **Family Management Dashboard (`01_family_dashboard_no_pending_card.png`):**
   - Purple `Pending Consent Requests` / `Review Requests` card is completely hidden with clean spacing between `Family Ecosystem` and `Quick Management`.
2. **Add Family Member + Supporting Document Attachment + Step 3 Review (`02_review_confirm_result.png`):**
   - Created `Leo Alpha` (`Child / Minor`, `+5550199`, `DOB: 05/14/2018`), attached `Leo_Birth_Certificate.pdf` (`0.8 KB`) via native Android file picker, and verified Step 3 (`Review & Confirm`) shows only `Add Family Member` (no `Send Invitation` button).
   - Submitted cleanly with **no** `"supporting document was not saved"` error.
   - Backend created `ocrJobId` `4d59a24f-4bd2-4eb2-a8c9-c976dc0a3cfc` (`0.92` confidence) and accurately detected `IDENTITY_DOB_MISMATCH` (`05/14/2018` vs `2018-05-12` in PDF), routing it to `REVIEW_REQUIRED`.
3. **Persistence After Force-Stop & Restart (`04_leo_persisted_after_restart.png`):**
   - Executed `am force-stop com.example.care_id_doctor_app` and relaunched.
   - `Family Ecosystem` total members updated to `09`, and `Leo Alpha` persisted in Family Management (`Child / Minor`, `Health Card Status: Active`, `Consent Status: Parental Proxy`).

### C. Admin Panel OCR Processing Queue (`http://localhost:5174/admin/ocr/queue`)
- Verified in live browser (`final_step_45.png`):
  - `#OCR-E836AA88` (`Leo Alpha`): `92%`, `Approved`, `Auto-Review Engine`
  - `#OCR-4D59A24F` (Mobile `Leo Alpha` DOB mismatch): `92%`, `Under Review`, `Admin Reviewer`
  - `#OCR-B5139F3E` (`Maya Alpha` mismatch): `89%`, `Under Review`, `Admin Reviewer`
  - `#OCR-91215C2A` (`Zoe Alpha` blank/low confidence): `Under Review`, `Admin Reviewer`

---

## 6. Evidence Artifacts

- `D:\careid\audit_reports\evidence\family_mgmt_ocr_fix\01_family_dashboard_no_pending_card.png`
- `D:\careid\audit_reports\evidence\family_mgmt_ocr_fix\02_review_confirm_result.png`
- `D:\careid\audit_reports\evidence\family_mgmt_ocr_fix\03_family_member_doc_persisted.png`
- `D:\careid\audit_reports\evidence\family_mgmt_ocr_fix\04_leo_persisted_after_restart.png`
- `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\browser_evidence\8186ad5d-696c-4269-8b15-e206cff33d88\final_step_45.png`
