# CareID Doctor Web — PDF Bugs #5–9 Fix & Live Manual QA Report

**Date:** 2026-12-16  
**Environment:** Local Integration (`http://localhost:5173`, `http://localhost:3001/api/v1`, `careid_integration_db`)  
**Test Account:** Dr. Sarah Jenkins, MD (`+16505550003` / `771bee09-3092-4599-9e76-fc31f97f7d05`)  
**Status:** ALL 5 BUGS FIXED, REBUILT, AND VERIFIED LIVE

---

## Executive Summary

| Bug | Title | Baseline | After Fix (Live QA) | Status |
|---|---|---|---|---|
| **#5** | Excessive 403 API Requests (`/dashboard`) | 150 API requests, 46 `403`s, 67 duplicates, 4010ms | **30 API requests, 0 `403`s, 0 `4xx/5xx`, 1 duplicate, 3016ms** | **PASS** |
| **#6** | Dashboard Review Button Authorization Error | `Review` / `Review Critical` fired `PUT .../medical-records/:id` (`403` when non-authored) | Non-authored records navigate to `/records/labs/:id` (`0` failed requests); authored records verify in-place | **PASS** |
| **#7** | Imaging Preview HTTP 403 (`/records/imaging`) | Raw `fetch()` omitted `credentials: 'include'` and 401 token refresh | Uses `apiClient.download` + `triggerBrowserDownload`; `GET /api/v1/attachments/file/...` returns `200` (`imgCount: 3`, no errors) | **PASS** |
| **#8** | Incorrect Treatment Offer Details (`/status`, `/accepted`) | Rendered `Patient Record ()`, empty `CID:`, and `-$0.00` for zero discount | Displays real patient name + CID, `None` for zero discount, `$1,000.00` baseline/net, safe `Number()` coercion & currency formatting | **PASS** |
| **#9** | Export CSV Downloads PDF (`/reports`) | `apiClient.download` defaulted filename to `careid-clinical-record.pdf` when `Content-Disposition` was not exposed via CORS | Backend exposes `Content-Disposition` + `text/csv; charset=utf-8` + formula-injection escaping; frontend infers extension from `Content-Type` and enforces `.csv`; downloaded `careid-diagnostic-reports.csv` (`isPdfHeader: false`) | **PASS** |

---

## Root Causes & Implemented Fixes

### Bug #5 — Excessive 403 API Requests
- **Root Cause:**
  1. `findAuthorizedPatients` in `backend/src/modules/doctor/infrastructure/database/doctor.repository.ts` did not exclude `FAMILY_MEMBER` / `PET` appointments (`familyMemberId: null, petId: null`), `FAMILY_MEMBER` referrals, or `FAMILY_MEMBER_SHARE:` consents, causing booking accounts to be queried as `SELF` patients.
  2. `ReportService.getAuthorizedDoctorPatients()` in `doctor_web/src/services/reportService.ts` queried `/medical-records` for patients whose `authSource` was `APPOINTMENT` or `FAMILY_MEMBER_APPOINTMENT` (and fell back to `/appointments/doctor/me`), even though `DoctorPatientAccessService.verifyAccess` strictly requires `CONSENT`, `REFERRAL`, or `SHARE_GRANT` for EHR Vault access.
  3. `ReportService.getReports()` lacked a short-TTL cache, causing duplicate request bursts on mount.
- **Files Modified:**
  - `D:\careid\backend\src\modules\doctor\infrastructure\database\doctor.repository.ts`
  - `D:\careid\doctor_web\src\services\reportService.ts`

### Bug #6 — Dashboard Review Button Authorization Error
- **Root Cause:** `DashboardPage.tsx` `Review Critical` and 4th-card `Review` buttons unconditionally called `verifyLabReport` (`PUT /api/v1/doctors/patients/:id/medical-records/:recordId`), which returns `403` when `record.createdById !== doctor.userId`.
- **Fix:** Propagated `createdById` through `MedicalRecord`, `ReportItemDTO`, and `DiagnosticLabReport`, and updated `DashboardPage.tsx` (`handleReviewOrOpenLab`) to route non-authored records to the authorized read-only record view (`/records/labs/:id?...`) while keeping `verifyLabReport` for doctor-authored records.
- **Files Modified:**
  - `D:\careid\doctor_web\src\services\patientService.ts`
  - `D:\careid\doctor_web\src\services\reportService.ts`
  - `D:\careid\doctor_web\src\services\dashboardService.ts`
  - `D:\careid\doctor_web\src\pages\DashboardPage.tsx`

### Bug #7 — Imaging Preview HTTP 403
- **Root Cause:** `RadiologyViewerPage.tsx` streamed and downloaded attachments via raw `fetch()` without `credentials: 'include'` or `apiClient` 401 refresh handling, and fell back to a hardcoded production URL.
- **Fix:** Replaced both raw `fetch()` calls with `apiClient.download()` and `triggerBrowserDownload()` while preserving all backend virus-scan (`CLEAN`), checksum, and `DoctorPatientAccessService` authorization checks.
- **Files Modified:**
  - `D:\careid\doctor_web\src\pages\records\RadiologyViewerPage.tsx`

### Bug #8 — Incorrect Treatment Offer Details
- **Root Cause:** `TreatmentOfferStatusPage.tsx` and `TreatmentOfferAcceptedPage.tsx` rendered `({offer.patientCid})` even when `patientCid` was empty (`Patient Record ()`), rendered `-$0.00` for zero discount, and `dtoToOfferState` in `types.ts` did not safely coerce numeric fields or sum procedure costs when `grossEstimate` was `0`.
- **Files Modified:**
  - `D:\careid\doctor_web\src\pages\treatment-offers\types.ts`
  - `D:\careid\doctor_web\src\pages\treatment-offers\TreatmentOfferStatusPage.tsx`
  - `D:\careid\doctor_web\src\pages\treatment-offers\TreatmentOfferAcceptedPage.tsx`

### Bug #9 — Export CSV Downloads PDF
- **Root Cause:** `ReportController.exportReports` did not set `Access-Control-Expose-Headers: Content-Disposition`, so `apiClient.download()` received `null` for `content-disposition` and fell back to `'careid-clinical-record.pdf'`, which `reportService.downloadReportsCsv()` used as the download filename for CSV bytes. Additionally, `ReportService.exportReports` did not neutralize CSV formula injection (`=`, `+`, `-`, `@`, `\t`, `\r`).
- **Files Modified:**
  - `D:\careid\backend\src\modules\report\presentation\controllers\report.controller.ts`
  - `D:\careid\backend\src\modules\report\application\use-cases\report.service.ts`
  - `D:\careid\doctor_web\src\services\apiClient.ts`
  - `D:\careid\doctor_web\src\services\reportService.ts`

---

## Automated Verification & Builds

- **Backend build (`npm run build`):** PASS (`nest build` exit code 0)
- **Backend Report Jest suite (`npx jest src/modules/report/`):** PASS — 2 test suites, 63 tests passed
- **Doctor Web build (`npm run build`):** PASS (`tsc -b && vite build` exit code 0)
- **Docker Integration Rebuild:** `careid-integration-backend` and `careid-integration-doctor-web` rebuilt and healthy via `docker compose -f D:\careid\docker-compose.integration.yml up -d --build` (volumes preserved).

---

## Live Browser QA & Regression Verification

- **Bugs #1–4 Regression Check:** Zero veterinary records (`Northside Veterinary`, `Summit Veterinary`) leaked on `/dashboard`, `/referrals`, `/reports`, or `/records/prescriptions?patientId=aa2ede22-e198-4283-aa73-dbdfc3e01429`.
- **Responsive Viewport Check (`scrollWidth <= innerWidth + 2` on `/dashboard`):**
  - `1920x1080`: `0px` overflow (PASS)
  - `1440x900`: `0px` overflow (PASS)
  - `1280x800`: `0px` overflow (PASS)
  - `768x1024`: `0px` overflow (PASS)
  - `393x852`: `0px` overflow (PASS)
  - `360x800`: `0px` overflow (PASS)
- **Browser Console Errors:** Reduced from `181` to `1` across the full QA run.
