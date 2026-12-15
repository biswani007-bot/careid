# CareID Admin Web — OCR Data Consistency & Analytics Fix Report

**Date:** 15 December 2026  
**Environment:** Local Docker Integration (`http://localhost:5174` / API `http://localhost:3001/api/v1` / PostgreSQL `careid_integration_db`)  
**Viewports Tested:** `1920 × 1080` and `1280 × 800`  
**Affected Pages:** `/admin/ocr/queue`, `/admin/ocr/analytics`, `/admin/reports/ocr-performance`  
**Status:** **ALL CONFIRMED INCONSISTENCIES FIXED & VERIFIED LIVE**

---

## 1. Exact PostgreSQL Baseline Truth

| Metric | PostgreSQL Value | Source |
|---|---:|---|
| `ocr_jobs_total` | **`98`** | Date range `2026-11-29` → `2026-12-14` (`Today`: `0`, `Last 7 Days`: `7`, `Last 30 Days`: `98`) |
| `COMPLETED` jobs | **`26`** | `26 / 98 = 26.5%` (auto-approval / completion rate) |
| `REVIEW_REQUIRED` jobs | **`72`** | Pending human review |
| `FAILED` jobs | **`0`** | Engine failure count |
| `ocr_verifications` — `APPROVED` | **`24`** | `24 / (24 + 2) = 92.3%` (human approval rate) |
| `ocr_verifications` — `REJECTED` | **`2`** | `2 / (24 + 2) = 7.7%` (human rejection rate) |
| `ocr_verifications` — `NEEDS_CORRECTION` | **`1`** | Human review correction requested |
| `LAB_REPORT` | **`29`** (`30%`) | `ocr_jobs.document_type` |
| `PRESCRIPTION` | **`21`** (`21%`) | `ocr_jobs.document_type` |
| `MEDICAL_REPORT` | **`19`** (`19%`) | `ocr_jobs.document_type` |
| `INSURANCE_DOCUMENT` | **`16`** (`16%`) | `ocr_jobs.document_type` |
| `UNKNOWN` | **`12`** (`12%`) | `ocr_jobs.document_type` |
| `HEALTH_CARD` | **`1`** (`1%`) | `ocr_jobs.document_type` |

---

## 2. Root Causes & Metric Reconciliation

| Bug | Root Cause | Fix / Classification |
|---|---|---|
| **BUG 1 — OCR Count Consistency** | Queue total (`98`) and Pending (`72`) match DB. High Confidence (`43`) is a **confidence bucket**, not mutually exclusive with workflow status (`REVIEW_REQUIRED` / `COMPLETED`). | **Reconciled & Consistent** across Queue, Analytics, and Performance Report |
| **BUG 2 — OCR Analytics (`Today` empty)** | `0` OCR jobs were created on `2026-12-15`. Switching Analytics to `Last 30 Days` displays `98` scans, `91%` avg confidence, `92%` approval (`+24 approved`), `8%` rejected (`2 flagged`), and populated charts. | **Expected empty state for `Today`; real data verified for `Last 30 Days`** |
| **BUG 3 — Performance Report `100%` single bucket & `0` rejected** | `ocrReportService.ts` called `/api/v1/admin/medical-records` (paginated object, not array), forcing a `100%` fallback; also counted `failedJobs` (`0`) instead of human-rejected reviews (`2`), and initially called `/api/v1/ocr/review-history` (`404`) + read `confidenceScore` instead of `overallConfidence`. | **FIXED** — aggregates directly from `GET /api/v1/ocr/jobs?page=1&limit=100` and `GET /api/v1/ocr/reviews/history?limit=100` using `overallConfidence ?? confidenceScore ?? confidence`, real `documentType` counts, real `rejectedDocuments = 2`, and real daily completion trend |
| **BUG 4 — Approval Rate vs Auto-Approval Rate** | **Different legitimate metrics:** Analytics `92%` = `APPROVED / (APPROVED + REJECTED)` (`24/26` human review approval rate); Performance Report `26.5%` = `COMPLETED / TOTAL` (`26/98` auto-completion rate). | **Documented & labeled clearly** (`26/98 completed jobs`) |
| **BUG 5 — Date Filter Consistency** | `fetchOcrPerformanceReportData(timeRange)` previously ignored `timeRange`. | **FIXED** — strictly filters `Today` (`0`), `Last 7 Days` (`7`), `Last 30 Days` (`98`), `Last 90 Days` |
| **BUG 6 — Export CSV Consistency** | Export previously lacked `Date Range` and `Count` columns and exported buggy `0` rejected / `100%` single bucket. | **FIXED** — verified downloaded CSV matches visible report 1-to-1 |

---

## 3. Files Modified

- `D:\careid\Admin_web\src\services\ocrReportService.ts`

*(Zero backend, schema, OTP `123456`, or UI layout changes.)*

---

## 4. Live Browser Verification (`1920 × 1080` & `1280 × 800`)

- **`/admin/ocr/queue`:** `Pending Reviews: 72`, `High Confidence: 43`, sidebar badge `98`; `0` failed requests, `0` page overflow.
- **`/admin/ocr/analytics`:** `Today`: `0` volume + proper empty states; `Last 30 Days`: `98` scans, `91%` avg confidence, `92%` approval (`+24 approved`), `8%` rejected (`2 flagged`), populated bar chart; `0` failed requests.
- **`/admin/reports/ocr-performance` (`Last 30 Days`):**
  - `Total OCR Requests`: **`98`**
  - `Auto-Approval Rate`: **`26.5%`** (`26/98 completed jobs`)
  - `Avg. Confidence Score`: **`90.8%`**
  - `Rejected Documents`: **`2`** (`2 rejected review · 0 failed`)
  - `Pending Human Review`: **`72`**
  - `Document Type Distribution`: `Lab Report 30% (29)`, `Prescription 21% (21)`, `Medical Report 19% (19)`, `Insurance Document 16% (16)`, `Unknown 12% (12)`, `Health Card 1% (1)`
  - `GET /api/v1/ocr/reviews/history?limit=100` → **`200 OK`**, `0` console errors, `0` failed requests.
  - Exported CSV (`careid_ocr_performance_report_last_30_days_1797335699881.csv`) matches visible UI 1-to-1.
  - Host-verified screenshot: `browser_evidence/917cad9b-5a4e-42d7-9395-6012901709a9/final_step_37.png`
