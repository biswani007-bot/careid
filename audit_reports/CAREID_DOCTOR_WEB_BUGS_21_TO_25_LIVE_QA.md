# CareID Human Doctor Web — Bugs #21–25 Live QA Report

**Date:** 2026-12-16  
**Environment:** Local Integration (`http://localhost:5173`, Backend `http://localhost:3001/api/v1`, DB `careid_integration_db`)  
**Authenticated Clinician:** Dr. Sarah Jenkins, MD (`Metro General Hospital`, `+16505550003`)  

---

## 1. Root Cause & Modified Files

| Bug | Status | Root Cause | Modified File(s) |
|---|---|---|---|
| **Bug #21 — Duplicate Facility Entries** | **PASS** | PostgreSQL `facilities` contains **8** duplicate rows for `CareID Central Medical Center` (`HOSPITAL`, `Lahore`, `Punjab`, `+924235551000`) and **2** duplicate rows for `Testing Hospital` (`HOSPITAL`, `Bhubaneswar`, `ODISHA`, `+918114794703`). `GET /api/v1/facilities` returned all 21 rows, and both `/facilities` and `/referrals/new` rendered them without canonical deduplication. Added `deduplicateCanonicalFacilities()` in `facilityService.ts` keyed by normalized `name\|city\|type\|phone` (preferring `ACTIVE`/more-complete entries) without deleting any database rows. | [facilityService.ts](file:///D:/careid/doctor_web/src/services/facilityService.ts) |
| **Bug #22 — Critical Reports Error (`/reports/critical`)** | **PASS** | `routes/index.tsx` mapped `/reports/critical` to `CriticalReportReviewPage`, which requires `:id` and rendered `Diagnostic Report Not Found` when `id` was `undefined`. Mapped `/reports/critical` to `<ReportsDashboardPage initialStatusFilter="Critical" />` (preserving patient selection when no patient is selected), while keeping `/reports/critical/:id` on `CriticalReportReviewPage` so invalid report IDs still return `Diagnostic Report Not Found`. | [ReportsDashboardPage.tsx](file:///D:/careid/doctor_web/src/pages/reports/ReportsDashboardPage.tsx), [routes/index.tsx](file:///D:/careid/doctor_web/src/routes/index.tsx) |
| **Bug #23 — CANCELLED Treatment Offer in Active/Accepted** | **PASS** | `TreatmentOffersDashboardPage.tsx` and `consultationService.calculateMetrics()` filtered `Accepted` by `offerStatus === 'ACCEPTED' \| 'RATIFIED_ACCEPTED' \| 'PROCEDURE_READY'` without excluding `c.status === 'CANCELLED'` (causing `TO-2026-00024` with `status: CANCELLED, offerStatus: ACCEPTED` to appear in `Accepted (5)`). Excluded `CANCELLED`, `DECLINED`, and `EXPIRED` from `active`, `accepted`, and `completed` in both UI filtering and metrics calculation. | [TreatmentOffersDashboardPage.tsx](file:///D:/careid/doctor_web/src/pages/treatment-offers/TreatmentOffersDashboardPage.tsx), [consultationService.ts](file:///D:/careid/doctor_web/src/services/consultationService.ts) |
| **Bug #24 — Patient Active Filter (`/patients`)** | **PASS** | Verified `PatientDirectoryPage.tsx` + `usePatientList()` (`status=Active`) against live backend dataset (`29` total -> `16` `Active` across pages 1–2, `1` matching `"Biswa"`, `Clear` restores `29`, reload consistent). | Verified working end-to-end (no code change needed) |
| **Bug #25 — Transient Notification API 401** | **PASS** | `useUnreadNotificationCount.ts` fired `GET /api/v1/notifications/unread-count` immediately on mount/focus without waiting for `AuthContext` initialization (`isInitializing === false` and `isAuthenticated === true` with an active token). Gated `useUnreadNotificationCount()` on `isAuthenticated && !isInitializing && Boolean(sessionStorage.getItem('careid_access_token'))` and reset to `0` when unauthenticated. | [useUnreadNotificationCount.ts](file:///D:/careid/doctor_web/src/hooks/useUnreadNotificationCount.ts) |

**Backend Changes:** None required; zero DB records deleted or altered.

---

## 2. Build & Container Results

- `npm run build` (`tsc -b && vite build`) in `D:\careid\doctor_web`: **PASS** (exit code `0`, 1722 modules transformed).
- `docker compose -f docker-compose.integration.yml up -d --build doctor-web`: **PASS** (`careid-integration-doctor-web` Running, `careid-integration-backend` Healthy, `careid-integration-postgres` Healthy).

---

## 3. Live Browser Verification Results

### Bug #21 (`/facilities` & `/referrals/new`)
- **`/facilities`:** Reduced from `21` to **`13` unique facilities** (`CareID Central Medical Center` = `1`, `Testing Hospital` = `1`). Search (`Testing Hospital`, `Metro`) and card expansion (`Departments`, `Rooms`, `Doctors`) worked cleanly.
- **`/referrals/new?patientId=3896bc97-bd3b-40ae-80c1-0cc0455ca3a4`:** `Target Hospital / Clinic` dropdown reduced from `21` to **`13` unique options** (`CareID Central Medical Center (Lahore)` = `1`, `Testing Hospital (Bhubaneswar)` = `1`), retaining exact facility UUIDs on selection.

### Bug #22 (`/reports/critical`)
- Initial load and browser reload rendered `Select Patient to View Clinical Reports` (zero `Diagnostic Report Not Found` error).
- Selecting `PhaseThreeA Synthetic54928981` loaded `Critical Reports` (`Critical Results: 0`, `Today's Reports: 19`, `Pending Reviews: 16`, `Recently Verified: 3`).
- Navigating to `/reports/critical/nonexistent-id` still displayed `Diagnostic Report Not Found`.

### Bug #23 (`/treatment-offers`)
- Counts updated to `All (94)`, `Active (87)`, `Accepted (4)`, `Completed (0)` (matching summary cards).
- `TO-2026-00024` (`CANCELLED`) appeared under `All (94)` and was **excluded** from `Active (87)` and `Accepted (4)` before and after page reload.

### Bug #24 (`/patients`)
- Initial list: `Showing 1 to 10 of 29 patients`.
- `Status = Active`: Page 1 `1–10 of 16`, Page 2 `11–16 of 16` (all `Active`), Search `"Biswa"` -> `1–1 of 1`, `Clear` -> restored `29`, reload consistent.

### Bug #25 (`/notifications`)
- Navigated to `/notifications`, refreshed 3 times, navigated to `/dashboard` and back: `GET /api/v1/notifications/unread-count` returned **`200 OK`** with **0** `401` errors.
- `Mark as read` on `TO-2026-00023` returned `204` and updated the header badge from `5` to `4` (persisting across reload).

---

## 4. Cross-Module Regression Results

1. **`/reports`:** Renders `Select Patient to View Clinical Reports` when no patient selected (**PASS**).
2. **`/records`:** Tabs `All Records | Medical | Dental | Vision` and `Change Patient` beside Clinical Subject dropdown remain intact (**PASS**).
3. **`/records/prescriptions`:** `+ New Entry` opens `New Medication Order` without `RX-09` or `Run Safety Screening` (**PASS**).

---

## 5. Responsive QA (`360px`, `393px`, `412px`, `768px`, `1280px`, `1920px`)

- **`/facilities`:** `htmlWidth <= viewport` (`360`, `394`, `412`, `768`, `1280`, `1920`) — zero page horizontal overflow (**PASS**).
- **`/patients`:** `htmlWidth <= viewport` (`360`, `394`, `412`, `768`, `1280`, `1920`) with table scrolling inside its overflow container (**PASS**).

---

## 6. Screenshot Evidence (`D:\careid\audit_reports\evidence\bugs_21_to_25\`)

- **Before:** `01_before_bug21_facilities.png`, `02_before_bug21_referrals_dropdown.png`, `03_before_bug22_reports_critical.png`, `04_before_bug23_treatment_offers.png`, `05_before_bug24_patients_active.png`, `06_before_bug25_notifications.png`
- **After:** `07_after_bug21_facilities.png`, `08_after_bug21_referrals_dropdown.png`, `09_after_bug22_critical_selector.png`, `10_after_bug22_critical_patient.png`, `11_after_bug23_treatment_offers.png`, `12_after_bug24_patients_active.png`, `13_after_bug25_notifications.png`, `14_after_responsive_360px.png`, `15_after_responsive_1280px.png`

---

## 7. Remaining Issues

- **Duplicate DB Facility Records (Reconciliation Note):** PostgreSQL `facilities` still retains the 8 `CareID Central Medical Center` rows and 2 `Testing Hospital` rows (left untouched per policy; deduplicated canonically in the UI layer).
- **Live Desktop-to-Mobile Resize:** Resizing live from `1280px` down to `360px` leaves the sidebar open as an overlay until closed (fresh `360px` load collapses it into the hamburger menu cleanly).
