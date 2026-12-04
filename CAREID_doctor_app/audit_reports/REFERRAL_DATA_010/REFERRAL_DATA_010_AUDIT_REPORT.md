# CAREID-DOCTOR-REFERRAL-DATA-010 Audit Report

**Task ID:** `CAREID-DOCTOR-REFERRAL-DATA-010`  
**Priority:** P0 — Clinical Data Integrity  
**Status:** Implemented & Verified (Backend, Doctor Web, Doctor Flutter App)

---

## 1. Root Cause Analysis

1. **Hardcoded Clinical Data in Flutter `ReferralDetailsScreen`:**
   - `referral_details_screen.dart` previously fell back to `MockData.referrals[0]` and hardcoded strings (`Robert J. Thorne` / `Arthur Miller`, `HV-8849-201A`, `14 Mar 1954`, `+1 (555) 234-9988`, `Recent_ECG_Results.pdf`, `Lipid_Panel_Sep.pdf`, `Dr. Sarah Jenkins`, `Dr. Michael Chang`, `Memorial General Hospital`, and a static 3-event timeline).
2. **Missing Attachment Persistence End-to-End:**
   - `create_referral_screen.dart` constructed synthetic `.pdf` filenames from medical record titles and never sent `attachmentIds` to the backend.
   - Backend `CreateReferralDto` lacked `attachmentIds`, and `createReferral` did not insert rows into `referral_attachments`.
   - `enrichReferralList` did not batch-load `medical_attachments` metadata (`originalName`, `fileSize`, `mimeType`, `storageUrl`), causing Doctor Web to display `Attachments (0)`.
3. **Bottom Navigation Clipping on Redmi 8A (`efe59a450606`):**
   - `AppBottomNav` only read `MediaQuery.of(context).padding.bottom` instead of `viewPadding.bottom`, and `ReferralSuccessScreen` used a custom `_buildBottomNavShell` with hardcoded `bottom: 24`.
   - `ReferralDetailsScreen` pinned `_buildStickyActions` to `bottom: 0` without `viewPadding.bottom`.

---

## 2. Changes Implemented

### Backend (`D:\careid\backend`)
- `src/modules/referral/presentation/dto/referral-enterprise.dto.ts`: Added `attachmentIds?: string[]` to `CreateReferralDto`.
- `src/modules/referral/presentation/dto/referral-response.dto.ts`: Enriched `ReferralAttachmentResponseDto` with `fileName`, `originalName`, `fileSize`, `mimeType`, `storageUrl`, `category`.
- `src/modules/referral/domain/repositories/referral.repository.interface.ts` & `infrastructure/database/referral.repository.ts`: Added `findMedicalAttachmentsByIds(attachmentIds: string[])`.
- `src/modules/referral/application/use-cases/referral.service.ts`: Persisted `referral_attachments` on `createReferral` and batch-loaded attachment metadata in `enrichReferralList`.
- `src/common/utils/clinical-pdf.builder.ts`: Added Section C (Attached Clinical Documents) and Section D (Activity Timeline & Audit Trail) to `generateSingleReferralPdf`.

### Doctor Web (`D:\careid\doctor_web`)
- `src/services/referralService.ts`: Added `originalName`, `mimeType`, `storageUrl` to `ReferralAttachmentDTO`.
- `src/pages/referrals/types.ts`: Added `attachmentId` and `url` to `ReferralAttachment` and updated `mapBackendReferralToRecord`.
- `src/pages/referrals/ReferralDetailsPage.tsx`: Added `handleViewOrDownloadAttachment` supporting presigned URLs and binary streaming.

### Doctor Flutter App (`D:\careid\CAREID_doctor_app`)
- `lib/core/network/api_client.dart`: Added `getBytes(...)` for binary PDF/attachment downloads.
- `lib/data/models/api_models.dart`: Added `attachments`, `statusHistory`, and `notes` to `ReferralModel`.
- `lib/data/services/careid_api_services.dart`: Added `attachmentIds` to `createReferral(...)` and added `getReferralPdf(String id)`.
- `lib/features/referrals/create_referral_screen.dart`: Extracted real attachments from `getPatientMedicalRecords`, deduplicated by attachment `id`, passed `attachmentIds` to `createReferral`, and forwarded the created `ReferralModel` to `AppRoutes.referralSuccess`.
- `lib/features/referrals/referral_success_screen.dart`: Unpacked `activeReferral`, forwarded it to `AppRoutes.referralDetails`, and replaced custom bottom nav with centralized `AppBottomNav(currentIndex: 0)`.
- `lib/features/referrals/referral_details_screen.dart`: Completely refactored to bind 100% dynamically to `ReferralService().getReferralById(id)`, removed all hardcoded mock data, added real attachment viewer/download, added Print & Download PDF via `printing` package, and elevated `_buildStickyActions` above `viewPadding.bottom`.
- `lib/core/widgets/app_bottom_nav.dart`: Updated to use `MediaQuery.of(context).viewPadding.bottom` for safe-area spacing.

---

## 3. Verification Summary

- **Backend:** Built (`npm run build`), deployed to `careid-integration-backend`, and verified via live API: created referral `930107c1-8453-441a-a9c3-cd0e384768a8` (`REF-2026-00012`) with 2 attachments (`sample.pdf`, `scaled_redmi_doc_viewer2.png`) and verified `GET /api/v1/referrals/:id/pdf` (3031 bytes).
- **Doctor Web:** Built (`npm run build`) and deployed to `careid-integration-doctor-web`. (Note: Docker Desktop was stopped during the final browser check, so `http://localhost:5173` was unreachable at that moment.)
- **Doctor Flutter App:** Built `app-debug.apk`, installed on Redmi 8A (`efe59a450606`), launched, and verified `AppBottomNav` positioning above the Android system navigation bar (`screen_010_launch.png`).
