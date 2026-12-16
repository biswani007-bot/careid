# CareID Human Doctor Web — Critical Alerts & Lab Report Display Fix QA Report

**Date:** 2026-12-16  
**Environment:** Local Integration (`http://localhost:5173`, Backend `http://localhost:3001/api/v1`, DB `careid_integration_db`)  
**Authenticated Clinician:** Dr. Sarah Jenkins, MD (`Metro General Hospital`, `+16505550003`)  

---

## 1. Root Cause Analysis

### Task 1 — Dashboard Critical Alerts (2) vs Notification Center (0)
- **Source of Dashboard's original `2`:** `useDashboard.ts` line 345 computed `criticalAlertsCount` as `notifications.filter((n) => n.priority === 'CRITICAL' || n.priority === 'HIGH').length`. In `careid_integration_db`, Dr. Sarah Jenkins had 2 `DOCTOR` notifications with `priority = 'HIGH'` (`a3ac5974-b219-4b00-86ac-ddfa7ff7c76a` and `76a6766a-512e-4b45-a746-1a98773fb8a5`, both titled `"Treatment Offer Accepted"`, and both already `status = 'READ'`).
- **Source of Notification Center's `0`:** `NotificationCenterPage.tsx` maps `priority === 'CRITICAL'` to `category === 'critical'` (while `priority === 'HIGH'` maps to `URGENT` / `prescription`) and computes `criticalCount` as `notifications.filter((n) => n.category === 'critical' && !n.isRead).length`.
- **Fix:** Aligned `useDashboard.ts` `criticalAlertsCount` to count only unread `CRITICAL`-priority notifications (`String(n.priority || '').toUpperCase() === 'CRITICAL' && !n.readAt && String(n.status || '').toUpperCase() !== 'READ'`).

### Task 2 — Lab Report Clinical Summary & Physician Notes Raw Metadata
- **Source of raw `Document field: label: data...`:** Record `ed11542d-90f7-49e5-a065-02d53661c649` (`Prescription Report`, patient `biswaswagat`) stores serialized OCR debug lines (`Document field: label: data title; value: Add Family`, `Document field: label: data clinicalNotes; value: Mobile app interface screenshot...`) in `medical_records.clinical_notes`.
- `parseClinicalNotes()` in `clinicalNotesFormatter.ts` fell back to `kind: 'plain'` for these lines, causing `LabReportPage.tsx` to render all debug lines under `Clinical Summary & Findings` AND pre-populate the `Physician Clinical Notes` `<textarea>` with the raw OCR dump.
- **Fix:** Added a dedicated `Document field: label:` parser in `clinicalNotesFormatter.ts` that strips debug/technical metadata and non-clinical screenshot descriptions, marks `isOcrDerived: true`, extracts `documentTypeLabel` for classification context, and leaves clinical findings empty when none are valid. Updated `LabReportPage.tsx` so `Physician Clinical Notes` stays empty (`Addendum Mode`) for OCR-derived records and `Clinical Summary & Findings` displays `"No validated clinical findings available in this record. Inspect the original attached document for source details."`.

---

## 2. Modified Files

| File | Summary of Changes |
|---|---|
| [useDashboard.ts](file:///D:/careid/doctor_web/src/hooks/useDashboard.ts) | Updated `criticalAlertsCount` (lines 341–350) to count unread `CRITICAL`-priority notifications only, matching Notification Center. |
| [clinicalNotesFormatter.ts](file:///D:/careid/doctor_web/src/utils/clinicalNotesFormatter.ts) | Added `Document field: label:` parser (lines 347–391) to exclude raw OCR debug fields and non-clinical screenshot descriptions while preserving valid clinical findings and `isOcrDerived: true`. |
| [LabReportPage.tsx](file:///D:/careid/doctor_web/src/pages/records/LabReportPage.tsx) | Prevented OCR-derived notes from pre-filling `Physician Clinical Notes` (line 165) and added a clean clinical empty state when no validated clinical findings exist (lines 629–639). |

---

## 3. Build & Container Verification

- `npm run build` (`tsc -b && vite build`) in `D:\careid\doctor_web`: **PASS** (exit code `0`, 1722 modules transformed).
- `docker compose -f docker-compose.integration.yml up -d --build doctor-web`: **PASS** (`careid-integration-doctor-web` Running, `careid-integration-backend` Healthy, `careid-integration-postgres` Healthy; zero DB records modified or deleted).

---

## 4. Live Browser QA Results

| Test | Status | Observed Result |
|---|---|---|
| **1. Dashboard Critical Alerts (`/dashboard`)** | **PASS** | Displays `Critical Alerts: 0` (`All Clear`), matching Notification Center; header badge shows `Notifications (4 unread)`. |
| **2. Notification Center Critical Alerts (`/notifications`)** | **PASS** | `Critical Alerts: 0`, `Critical` filter `Showing 0 notifications`, `Today's Alerts Digest`: `0 Critical Alerts`. `GET /notifications` & `GET /notifications/unread-count` returned `200`. |
| **3. Mark as Read & Badge Update** | **PASS** | Clicking `Mark as read` returned `PUT .../read -> 200`, updated `Unread Notifications` `4 -> 3`, header badge `4 -> 3`, and `Alert Read Rate` `60% -> 70%`. |
| **4. Lab Report with Non-clinical OCR Metadata (`ed11542d-...`)** | **PASS** | Zero `Document field: label: data...` lines rendered; displays `"No validated clinical findings available in this record. Inspect the original attached document for source details."`. |
| **5. Physician Clinical Notes & Addendum Save** | **PASS** | Textarea initializes empty (`Addendum Mode`); saving `"Reviewed attached document; non-clinical upload confirmed."` returned `POST .../addenda -> 201` and showed `"Physician addendum saved without modifying OCR document data."`. |
| **6. Original Document Preview** | **PASS** | Clicking `scaled_1000088163.jpg — Preview Original` opened preview modal and closed cleanly. |
| **7. Lab Report with Valid Findings (`aa2ede22-...`)** | **PASS** | Displays structured `Clinical Summary & Findings` (`Amoxicillin(500mg)`), `Extracted Document Details` (`Patient DOB: 10/14/1988`, `NPI`, `DEA`), `DOB: 1990-01-01 | Age: 36 yrs`, and `Classification mismatch` notice (`Prescription`). |

---

## 5. Responsive QA (`360px`–`1920px`)

- **`/records/labs/ed11542d-...`:** `360px` (**PASS**), `393px` (**PASS**), `412px` (**PASS**), `768px` (**33px button clip** on `"Open Patient Record"` in header), `1280px` (**PASS**), `1920px` (**PASS**).
- **`/dashboard`:** `360px` (**14px button clip** on `"Schedule Appointment"` in header), `393px` (**PASS**), `412px` (**PASS**), `768px` (**PASS**), `1280px` (**PASS**), `1920px` (**PASS**).

---

## 6. Screenshot Evidence (`D:\careid\audit_reports\evidence\critical_alerts_lab_summary\`)

- **Before:** `01_before_dashboard_critical_alerts.png`, `02_before_notifications_critical_alerts.png`, `03_before_lab_report_raw_metadata.png`
- **After:** `04_after_dashboard_critical_alerts.png`, `05_after_notifications_critical_alerts.png`, `06_after_notifications_mark_read.png`, `07_after_lab_nonclinical_clean.png`, `08_after_lab_valid_findings.png`, `09_after_responsive_360px.png`, `10_after_responsive_1280px.png`

---

## 7. Remaining Issues (Pre-existing, Outside Scope)

1. `detectClassificationMismatch` in `clinicalNotesFormatter.ts` did not flag `Medical Report` vs `Laboratory Report` on `ed11542d-...` (it currently flags `Prescription` vs `Laboratory Report`, as seen on `aa2ede22-...`).
2. Minor pre-existing header button overflow at `360px` on `/dashboard` (`"Schedule Appointment"`, `14px`) and `768px` on `/records/labs/:id` (`"Open Patient Record"`, `33px`).
