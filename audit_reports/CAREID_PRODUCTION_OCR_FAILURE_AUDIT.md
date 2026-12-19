# CareID Production OCR Failure Audit Report

**Date:** 2026-12-18  
**Mode:** Read-Only Audit (No code, database, `.env`, PM2, or APK modifications performed)  
**Production API:** `https://careapi.vnvision.in/api/v1` (`161.97.89.183`, PM2: `careid-backend`)  
**Device Checked:** `0025565BN000479`  

---

## 1. Executive Summary

Scanning a medical record in the CareID Patient App failed with:
- **UI Title:** `OCR Processing — FAILED`
- **UI Error:** `Processing Error: An unexpected internal server error occurred.`

### Confirmed Root Causes

1. **Primary Failure (Upstream Gemini API HTTP `503`):**
   - The Patient App calls `POST /api/v1/ocr/health-record/extract`, which invokes `OCRController.extractHealthRecord` -> `GeminiOcrClient.extractHealthRecord` -> `GeminiOcrClient.callGeminiVision` using `GEMINI_MODEL=gemini-3.5-flash-lite`.
   - At `2026-12-18T16:09:54`–`16:10:24` IST (requests `req.id = 361, 362, 363`, three consecutive scan/retry attempts of a `566,819`-byte multipart upload), Google's Gemini API (`generativelanguage.googleapis.com`) returned **HTTP `503` (Service Unavailable)** on all 3 retry attempts inside `callGeminiVision`.
   - `GeminiOcrClient.callGeminiVision` (`gemini-ocr.client.ts:196`) then threw NestJS `ServiceUnavailableException` (`statusCode: 503`) with message:
     `"Gemini OCR is temporarily unavailable. Please retry or enter details manually."`
   - Earlier logs show the same endpoint succeeded with `200 OK` on `2026-12-17T18:27:33` (`12,998 ms`), also hit upstream `503` on `2026-12-17T19:33:15` (`req.id: 222`), and a live read-only `generateContent` text probe from the VPS against `gemini-3.5-flash-lite` returned `200 OK` (`OK`), confirming the API key and model name are valid and the `503`s were transient upstream capacity/availability errors from Gemini.

2. **Secondary Cause (Misleading `"An unexpected internal server error occurred."` Message):**
   - In `D:\careid\backend\src\common\filters\global-exception.filter.ts` (lines `35–39`), when `NODE_ENV === 'production'`, **every** `HttpException` with `status >= 500` (including `503 ServiceUnavailableException`) has its message overwritten with:
     `"An unexpected internal server error occurred."`
     and `code` / `errorCode` (`OCR_PROVIDER_UNAVAILABLE`, `retryable: true`) are omitted because lines `31–34` only execute when `status < 500`.
   - Because of this, the Patient App never receives `"Gemini OCR is temporarily unavailable. Please retry or enter details manually."` and instead displays the generic internal-server-error string.

3. **Contributing Factors in Retry & Fallback Resilience:**
   - `GeminiOcrClient.callGeminiVision` (`gemini-ocr.client.ts:114, 176–223`) retries only `3` times with short backoff (`500 ms`, `1000 ms`; failing requests completed in ~`5–7.5 s`), with no fallback model or fallback to another OCR engine.
   - `ApiClient._sendMultipartBytes` (`CAREID_patient_app/lib/core/network/api_client.dart:529–538`) does not retry `502/503/504` responses (unlike `ApiClient._request` at line `740`).

4. **Ruled Out:**
   - **Not caused by recent records-management changes:** `git diff` confirms recent modifications in `backend/src/modules/ocr` only touched `ocr.service.ts`, `ocr.repository.interface.ts`, `ocr.repository.ts`, `ocr.controller.ts` (`DELETE /ocr/jobs/:id` and `familyMemberId` scoping), and `ocr.service.spec.ts` — `OCRController.extractHealthRecord` and `GeminiOcrClient` were untouched.
   - **Not an API key / invalid model configuration issue:** `GEMINI_API_KEY` (length `53`) and `GEMINI_MODEL=gemini-3.5-flash-lite` are present in production `.env`, and both `GET /v1beta/models/gemini-3.5-flash-lite` and a read-only `generateContent` text probe returned `200 OK`.

---

## 2. Production Backend Log Evidence (`/www/wwwlogs/careid-backend-out.log`)

- **Recent Family Records & OCR Jobs Requests:**
  - `2026-12-18T15:50:24`, `16:06:47`, `16:06:58`: `GET /api/v1/ocr/jobs?limit=30&recipientType=FAMILY_MEMBER&familyMemberId=0dc42660-9573-48d1-81dc-ffa4f29c47c7` -> `200 OK`
- **Failing Scan Requests (`2026-12-18T16:09:54`–`16:10:24` IST):**
  - `req.id: 361` (`16:09:54`–`16:09:59`), `req.id: 362` (`16:10:09`–`16:10:14`), `req.id: 363` (`16:10:20`–`16:10:24`):
    - Request: `POST /api/v1/ocr/health-record/extract` (`content-length: 566819`, `multipart/form-data`, `User-Agent: Dart/3.13 (dart:io)`)
    - Warnings logged by `GeminiOcrClient`:
      - `"Gemini OCR upstream HTTP 503; attempt 1"`
      - `"Gemini OCR upstream HTTP 503; attempt 2"`
      - `"Gemini OCR upstream HTTP 503; attempt 3"`
    - Error logged by `GlobalExceptionFilter`:
      - `statusCode: 503`
      - `error: "ServiceUnavailableException"`
      - `message: "Gemini OCR is temporarily unavailable. Please retry or enter details manually."`
      - Stack trace:
        - `GeminiOcrClient.callGeminiVision (/www/wwwroot/careid/backend/src/modules/ocr/infrastructure/clients/gemini-ocr.client.ts:196:49)`
        - `GeminiOcrClient.extractHealthRecord (/www/wwwroot/careid/backend/src/modules/ocr/infrastructure/clients/gemini-ocr.client.ts:328:20)`
        - `OCRController.extractHealthRecord (/www/wwwroot/careid/backend/src/modules/ocr/presentation/controllers/ocr.controller.ts:368:20)`
    - HTTP response sent: `statusCode: 503`, `responseTime: 7428 ms` (`req.id: 363`).
- **Historical Comparison on Same Endpoint:**
  - `2026-12-17T18:27:33` (`req.id: 48`): `POST /api/v1/ocr/health-record/extract` -> `200 OK` (`12,998 ms`).
  - `2026-12-17T19:33:15` (`req.id: 222`): `POST /api/v1/ocr/health-record/extract` -> `503 ServiceUnavailableException` (`7,560 ms`).
- **PM2 Error Log (`/www/wwwlogs/careid-backend-err.log`):**
  - Only `pg` `DeprecationWarning` entries; no uncaught crashes or process restarts around `16:09–16:10`.

---

## 3. Patient App Flow Trace

1. **Trigger & Upload:** `ocr_processing_report_page.dart:221-229` calls `HealthRecordsService.instance.extractHealthRecordOcr(...)` (`health_records_service.dart:687-718`), which sends a multipart `POST /ocr/health-record/extract` via `ApiClient._sendMultipartBytes`.
2. **Client Error Handling:** `api_client.dart:529-538` checks `statusCode >= 200 && statusCode < 300`; on `503`, it does **not** retry and returns `ApiResponse.error(503, _extractErrorMessage(decodedData, 'Upload failed (HTTP 503)'), ...)`.
3. **UI Error Display:** `ocr_processing_report_page.dart:335-339` sets `_pollErrorMessage = res.errorMessage ?? 'Failed to process document with Gemini AI OCR.'`. Lines `575-587` render `'Processing Error'` + `_pollErrorMessage`, and line `979` renders `'FAILED'`.

---

## 4. Production Backend Flow & Masking Trace

1. `OCRController.extractHealthRecord` (`ocr.controller.ts:354-368`) normalizes the uploaded file MIME type and calls `this.geminiOcrClient.extractHealthRecord(file.buffer, actualMime)`.
2. `GeminiOcrClient.callGeminiVision` (`gemini-ocr.client.ts:150-196`) sends `POST https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent`.
3. On upstream `503` across all `3` attempts (`gemini-ocr.client.ts:196`), it throws `ServiceUnavailableException({ message: 'Gemini OCR is temporarily unavailable. Please retry or enter details manually.', code: 'OCR_PROVIDER_UNAVAILABLE', upstreamStatus: 503, retryable: true })`.
4. `GlobalExceptionFilter.catch` (`global-exception.filter.ts:25-39`) sees `status === 503` (`!(status < 500)`) and `NODE_ENV === 'production'`, so it replaces `message` with `'An unexpected internal server error occurred.'` and drops `code`/`errorCode` from the JSON response.

---

## 5. Gemini API Configuration & Read-Only Probe (Production VPS)

- `.env` non-secret inspection:
  - `GEMINI_MODEL`: `gemini-3.5-flash-lite`
  - `OCR_PROVIDER`: `(unset)`
  - `GEMINI_API_KEY`: present (length `53`)
  - `CAREID_OCR_WORKER_URL`: `http://127.0.0.1:5050`
  - `CAREID_OCR_TIMEOUT_MS`: `180000`
- Live read-only API checks from VPS:
  - `GET /v1beta/models/gemini-3.5-flash-lite` -> **HTTP `200`** (`version: "3.5-flash-lite-07-2026"`)
  - `POST /v1beta/models/gemini-3.5-flash-lite:generateContent` (minimal text probe `"Reply with OK"`) -> **HTTP `200`** (`OK`)
  - `POST /v1beta/models/gemini-2.5-flash:generateContent` -> **HTTP `404`** (`models/gemini-2.5-flash is no longer available to new users. Please update your code to use models/gemini-3.5-flash-lite...`)

---

## 6. Device Logcat Check (`0025565BN000479`)

- Inspected `adb -s 0025565BN000479 logcat -d` for `16:09–16:13`; no Android platform, keystore, or Google Play Services errors related to OCR were present.

---

## 7. Recommended Remediation Plan (Awaiting User Approval)

1. **Preserve Safe `503` Service-Unavailable Messages in `GlobalExceptionFilter`:**
   - In `backend/src/common/filters/global-exception.filter.ts`, for `HttpException` with `status === HttpStatus.SERVICE_UNAVAILABLE` (or explicitly marked safe/operational 503s), preserve the safe `message` (e.g., `"Gemini OCR is temporarily unavailable. Please retry or enter details manually."`) and `code`/`errorCode` in production responses rather than masking it as `"An unexpected internal server error occurred."`.
2. **Improve Transient `503` Resilience in `GeminiOcrClient` (`gemini-ocr.client.ts`):**
   - Increase backoff / retry budget slightly for `503`/`429` within `totalTimeoutMs`, and optionally configure a fallback Gemini model list (e.g., `GEMINI_FALLBACK_MODELS` such as `gemini-2.5-flash-lite` / `gemini-2.5-pro` if enabled on the key) when the primary model returns `503` or `429`.
3. **Add `502/503/504` Retry or Friendly Messaging in `ApiClient._sendMultipartBytes` (`api_client.dart`):**
   - Match `_request`'s transient `502/503/504` retry behavior (at least 1–2 delayed retries) or surface a clear temporary-unavailability message with manual-entry option.
4. **Optional Verification:** After user approval and implementation, verify with unit tests (`global-exception.filter.spec.ts`, `gemini-ocr.client` tests) and live scan test on device `0025565BN000479`.
