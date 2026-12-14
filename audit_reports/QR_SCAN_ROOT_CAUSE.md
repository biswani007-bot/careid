# CareID Patient QR Scanning Failure — Phase 1 (R1) Root Cause Audit Report

**Audit Date (UTC):** 2026-12-03  
**Environment:** Local Integration (`http://localhost:3001/api/v1`, `D:\careid\docker-compose.integration.yml`, `QR_DEPLOYMENT_MODE=LOCAL`, Android device `efe59a450606`)  
**Audit Scope:** Read-only code inspection + sanitized live runtime verification using synthetic test accounts (`+16505550004` synthetic Patient A, `+16505550003` synthetic Doctor). No source code, clinical records, or database schemas were modified.

---

## 1. Executive Summary

Patient Digital Health ID QR scanning fails deterministically (`100%` failure rate) end-to-end because the NestJS backend has a **split-brain QR issuance vs. verification architecture**, compounded by **broken error/status mapping and unsafe fallbacks in both Flutter apps**:

1. **Backend Token Issuance vs. Verification Mismatch**: `QrIdentityService` (`GET /api/v1/qr/me`, `POST /api/v1/qr/me/ensure`, `POST /api/v1/qr/me/replace`) mints a 43-character base64url opaque token (`rawToken`), hashes it with `QR_TOKEN_PEPPER`, stores `token = "sha256:<64-hex>"` and `tokenHash = <64-hex>` in `qr_codes`, and returns a web URL `qrUrl = "<QR_PUBLIC_BASE_URL>/q/<rawToken>"`. However, `POST /api/v1/qr/verify` dispatches to `QrService.verifyQrPayload`, which queries `prisma.qrCode.findUnique({ where: { token: dto.token } })` verbatim—never parsing canonical envelopes or `/q/<token>` URLs, never hashing with `QR_TOKEN_PEPPER`, and never querying `tokenHash`. Consequently, every verification call returns `status: "INVALID"`, `entityType: "UNKNOWN"`, `entityId: "UNKNOWN"`, `ownerId: "UNKNOWN"`, `failureReason: "Invalid or non-existing QR token"`.
2. **Doctor App Error Misclassification**: `QrProcessingScreen` (`CAREID_doctor_app`) hardcodes `failureTitle ??= 'QR Code Expired'` both when `verifyResult.isValid == false` (regardless of whether `status` is `INVALID`, `REVOKED`, or `EXPIRED`) and inside its `catch (e)` handler (covering `401`, `403`, `404`, `408`, `500`, `SocketException`, and `QrService.verifyQrToken`'s unguarded `response.data!` null-dereference). Every failure therefore presents to the doctor as **"QR Code Expired"** on `QrErrorScreen`.
3. **Public URL Exposure & Local Mode Block**: The current Patient App QR payload is a public URL (`http://192.168.10.110:3001/q/<rawToken>` in `LOCAL` mode, `https://qr.vnvision.in/q/<rawToken>` in `LIVE`). In `LOCAL` mode, `GET /q/<token>` and `GET /api/v1/qr/public/<token>` return `LOCAL_BLOCKED`, while in `LIVE` mode they expose patient identity fields without doctor authentication.
4. **Compounding Clinical Safety, Cache, & Android Packaging Defects**:
   - `POST /api/v1/qr/verify` lacks `@Roles(...)` and doctor/facility/consent checks, and returns no verified patient identity object.
   - `QrVerificationSuccessScreen` fabricates hardcoded `"Marcus Doe"` / `"Eleanor Vance"` patient profiles when `Patient` hydration fails, and its `"View Patient Records"` dialog path passes a `Map` rather than guarding `403` consent denial.
   - `PatientProfileScreen` and `MedicalRecordsTimelineScreen` fail to clear previous patient state on `patient.id` change and swallow/generalize `403` errors.
   - `CAREID_patient_app` `QrService` drops `response.data` on errors (breaking `extractErrorCode` for `409 QR_SHARING_DISABLED`), retains PDF/PNG files on disk across logout/account switch, contains multiple static/placeholder QR views, and uses `applicationId = "com.example.care_id_doctor_app"` on Android.
   - `adb -s efe59a450606 reverse --list` is currently empty (no `tcp:3001` forward active).

---

## 2. Verified Code-Level Root Causes

### 2.1 Backend (`D:\careid\backend`)

| Component & Location | Verified Root Cause |
|---|---|
| **`QrIdentityService`** (`src/modules/qr/application/use-cases/qr-identity.service.ts:162-235, 260-483`) & **`qr-crypto.util.ts`** (`src/modules/qr/infrastructure/security/qr-crypto.util.ts:27-126`) | Generates 32-byte `base64url` `rawToken` (43 chars). Computes `tokenHash = sha256(rawToken + pepper)` and AES-256-GCM `encryptedToken`. Persists `qr_codes.token = "sha256:${tokenHash}"`, `qr_codes.tokenHash = tokenHash`, `signature = "sha256:${tokenHash}"`, `checksum = tokenHash`, `environment = cfg.mode`. Returns `qrUrl = "${cfg.publicBaseUrl}/q/${rawToken}"` (`http://192.168.10.110:3001/q/<token>` in `LOCAL` default) instead of an opaque app-specific payload (`CAREID-QR-V1:<token>`). |
| **`QrController.verifyQr`** (`src/modules/qr/presentation/controllers/qr.controller.ts:135-141`) | Uses class-level `AuthGuard('jwt')` + `RolesGuard`, **but has no `@Roles(...)` decorator** on `@Post('verify')`. Any authenticated JWT (including `PATIENT` or `VETERINARIAN`) can invoke `POST /api/v1/qr/verify`. Delegates to `QrService.verifyQrPayload`, not `QrIdentityService`. |
| **`QrService.verifyQrPayload`** (`src/modules/qr/application/use-cases/qr.service.ts:100-212`) & **`QrRepository.findQrByToken`** (`src/modules/qr/infrastructure/database/qr.repository.ts:156-160`) | Calls `prisma.qrCode.findUnique({ where: { token: dto.token } })`. Because `PATIENT_IDENTITY` rows store `"sha256:<64-hex>"` in `token` (while legacy `DOCTOR_ID`/`INSURANCE`/`CUSTOM` store `"HVQR-<16-hex>"` verbatim), passing either `rawToken` or `qrUrl` always yields `null` and returns `{ isValid: false, status: 'INVALID', entityType: 'UNKNOWN', entityId: 'UNKNOWN', ownerId: 'UNKNOWN', failureReason: 'Invalid or non-existing QR token' }`, logging `entityId: 'UNKNOWN', entityType: 'CUSTOM', validationResult: 'INVALID', failureReason: 'QR Token not found in repository'`. |
| **`QrService.verifyQrPayload` missing checks** (`qr.service.ts:125-211`) | Does not parse `CAREID-QR-V1:<token>` or allowlisted `/q/<token>` URLs; does not hash with `QR_TOKEN_PEPPER` or look up `tokenHash`; does not check `isDeleted`, `environment === cfg.mode`, `qr.status === 'EXPIRED'` (when `expiresAt` is future) or `'ARCHIVED'`, `patient.qrSharingEnabled`, `patient.user.status`, `DoctorProfile` (`VERIFIED`, human healthcare, not `VETERINARIAN`), active `DoctorFacility`, or clinical consent; and returns no patient identity summary. |
| **`QrPublicController` / `QrPublicWebController`** (`qr-public.controller.ts:11-150`, `qr-public-web.controller.ts:10-135`, `qr-identity.service.ts:679-825`) | Unauthenticated `/q/:token` and `/api/v1/qr/public/:token` return `LOCAL_BLOCKED` in `LOCAL` mode and disclose unauthenticated patient PII in `LIVE` mode. Also `QrPublicController` constructor injects `DatabaseService` at index `[2]`, breaking Nest DI in `qr-identity.spec.ts` and `qr-public-web.spec.ts`. |
| **`HealthCardService.verifyHealthCardQr`** (`src/modules/health-card/application/use-cases/health-card.service.ts:402-435`, `health-card.controller.ts:223-229`) | Secondary fallback endpoint `POST /api/v1/health-cards/verify-qr` also lacks `@Roles` guard and returns `status: 'EXPIRED'` even when no card exists. |

### 2.2 Patient App (`D:\careid\CAREID_patient_app`)

| Component & Location | Verified Root Cause |
|---|---|
| **`QrDashboardPage`** (`lib/features/qr/presentation/pages/qr_dashboard_page.dart:71-80, 159-162, 261-262, 995-1013`) | `_activeQrUrl` binds directly to `_qrData?.qrUrl?.trim() ?? ''`, and `QrImageView(key: Key('careid_active_qr_image'), data: qrUrl, ...)` encodes the public web URL rather than an opaque canonical payload. Has no active countdown timer to transition a mounted screen from `active` to `expired` when `expiresAt` elapses. |
| **`QrService` error-code drop** (`lib/features/qr/data/qr_service.dart:359-435`) | `extractErrorCode(ApiResponse)` inspects `response.data?['code']`, but `getMyQr`, `ensureMyQr`, `replaceMyQr`, `revokeMyQr`, `getPreferences`, `updatePreferences`, and `getAccessHistory` return `ApiResponse.error(response.statusCode, response.errorMessage ?? ...)` without forwarding `response.data`. Thus `extractErrorCode(res)` is always `null`, breaking `code == 'QR_SHARING_DISABLED'` handling in `QrDashboardPage:261-262`. |
| **Static / Placeholder QR Surfaces** | `HomePage` (`lib/features/home/presentation/pages/home_page.dart:681-692`) and `SmartDigitalHealthCardPage` (`smart_digital_health_card_page.dart:60-81, 159-185, 588-592`) render static `assets/icons/home_qr_code.svg` with fake 600ms refresh/snackbar placeholders; `QrPreviewPage` (`qr_preview_page.dart`) and `ShareOptionsPage` (`share_options_page.dart`) render static `assets/icons/qr_preview_matrix.svg`; `AccessVerificationPage` (`access_verification_page.dart`) defaults to placeholder doctor/session text. |
| **PDF/PNG Disk Cache Across Accounts** (`lib/features/qr/data/qr_pdf_and_share_service.dart`, `qr_service.dart:359-366`, `lib/core/session/session_cleanup.dart:19`) | `QrService.instance.reset()` clears in-memory `_lastDownloadedPdfPath` on logout/login, but generated PDF and PNG files written to `ApplicationDocumentsDirectory` / `TemporaryDirectory` persist on disk across account switches. |
| **Android `applicationId` Mismatch** (`android/app/build.gradle.kts:8, 19`, `MainActivity.kt:1`) | Patient App uses `namespace = "com.example.care_id_doctor_app"` and `applicationId = "com.example.care_id_doctor_app"` (misnamed package identifier from a doctor app template). |

### 2.3 Doctor App (`D:\careid\CAREID_doctor_app`)

| Component & Location | Verified Root Cause |
|---|---|
| **`LiveQrScannerScreen`** (`lib/features/qr_scan/live_qr_scanner_screen.dart:73-107`) | `_onDetect` (`73-84`) debounces via `_isHandlingScan` and pushes `AppRoutes.qrProcessing` with `{'qrToken': token, 'qrData': token}`. However, `_onTriggerScan()` (`102-107`) hardcodes `'HVQR-9596203EE8FF1D57'` when the center scan button is tapped. |
| **`QrProcessingScreen` payload parsing** (`lib/features/qr_scan/qr_processing_screen.dart:101-120, 161-195`) | Accepts **any** `http://` or `https://` URL (extracting `?token=` or `uri.pathSegments.last`) and **any** arbitrary non-empty string (`else { hasExplicitEnterpriseToken = true; }`) as a valid CareID enterprise token, instead of restricting to `CAREID-QR-V1:<token>` and allowlisted legacy CareID URLs. Also performs naive substring rejections (`contains('invalid'|'expired'|'error'|'fail'|'reject')`) before server verification. |
| **`QrProcessingScreen` + `QrService` error mapping** (`qr_processing_screen.dart:237-243, 287-292`, `lib/data/services/careid_api_services.dart:484-499`) | 1) `QrService.verifyQrToken` calls `return response.data!;` without checking `response.isSuccess`, throwing a `TypeError` on any `401`/`403`/`500`/timeout/network error. <br>2) `QrProcessingScreen:241` sets `failureTitle ??= 'QR Code Expired'` for **all** `!verifyResult.isValid` statuses (`INVALID`, `REVOKED`, `ROTATED`, `DISABLED`, `EXPIRED`). <br>3) `QrProcessingScreen:290` sets `failureTitle ??= 'QR Code Expired'` inside `catch (e)` for **all** network, timeout, auth (`401`), and authorization (`403`) exceptions. |
| **`QrVerificationSuccessScreen`** (`lib/features/qr_scan/qr_verification_success_screen.dart:45-82, 626-667`) | Fabricates mock patient `"Marcus Doe"` (when `arg is QrVerificationResult`) or `"Eleanor Vance"` (when `Map`/`null` fallback) if `DoctorService().getPatientById` fails or is bypassed. Tapping `'Open Patient Profile'` opens `AlertDialog('Patient QR Scanned Successfully')` with `'Cancel'`, `'View Patient Records'`, and `'View Patient Profile'` — breaking tests expecting direct navigation and omitting verified identity metadata / consent status. |
| **`PatientProfileScreen` & `MedicalRecordsTimelineScreen`** (`lib/features/patients/patient_profile_screen.dart:51-126, 2635-2640`, `lib/features/medical_records/medical_records_timeline_screen.dart:53-177`) | Neither screen clears prior patient state (`_patientDetail`, `_latestVitals`, `_medications`, `_insuranceCards`, `_recordsList`, `_timelineEvents`, `_liveRecords`) when `patient.id` changes in `didChangeDependencies()`. `PatientProfileScreen:124` swallows errors via `catch (_) {}`, and `MedicalRecordsTimelineScreen:173` shows a generic `'Failed to load health records: $e'` rather than a dedicated Access Denied / Request Access flow on `403`. |

---

## 3. Sanitized Runtime Evidence (Live Integration Environment)

All requests below were executed on `2026-12-03T18:38:37Z` against `http://localhost:3001/api/v1` using synthetic test accounts only (`+16505550004` Patient A, `+16505550003` Doctor). Complete JWTs, OTPs, raw tokens, secrets, and PII are omitted/redacted.

1. **Patient QR Generation Request (`GET /api/v1/qr/me` and `POST /api/v1/qr/me/ensure`, authenticated as synthetic Patient A `+16505550004`)**:
   - `GET /api/v1/qr/me` → **HTTP 200 OK**  
     - Top-level JSON keys: `success, statusCode, message, data, meta`  
     - `data` keys: `id, status, environment, qrUrl, qrSharingEnabled, issuedAt, expiresAt, revokedAt, tokenPreview, patientName, careIdNumber`  
     - Sanitized values: `status: "EXPIRED"`, `environment: "LOCAL"`, `qrSharingEnabled: true`, `qrUrl: null`, `tokenPreview: "tToBQz...K0zI"`, `expiresAt: "2026-11-27T17:13:55.737Z"`, `patientName: "<REDACTED>"`, `careIdNumber: "<REDACTED>"`.
   - `POST /api/v1/qr/me/ensure` → **HTTP 200 OK**  
     - `data` keys: `id, status, environment, qrUrl, qrSharingEnabled, issuedAt, expiresAt, revokedAt, tokenPreview, patientName, careIdNumber, regenerated`  
     - Sanitized values: `status: "ACTIVE"`, `regenerated: true`, `environment: "LOCAL"`, `qrSharingEnabled: true`, `qrUrl: "http://192.168.10.110:3001/q/<43-char-base64url-redacted>"`, `tokenPreview: "13h0nc...MR0k"`, `issuedAt: "2026-12-03T18:38:37.103Z"`, `expiresAt: "2026-12-04T18:38:37.101Z"`.
   - Database persistence verified in `careid-integration-postgres` (`qr_codes`):
     - `id: 0bc3fc92-6eb1-4e71-bb9b-2bbf27de249a`, `entity_type: PATIENT_IDENTITY`, `status: ACTIVE`, `environment: LOCAL`, `token: "sha256:<64-hex-redacted>"` (length 71), `token_hash` (length 64), `token_preview: "13h0nc...MR0k"`.

2. **Patient App QR Payload Format (`QrImageView`)**:
   - `qr_dashboard_page.dart:159, 999` encodes `_activeQrUrl` directly into `QrImageView(data: qrUrl)`:  
     `http://192.168.10.110:3001/q/<43-char-base64url-redacted>` (in `LOCAL` mode).

3. **Doctor App Scanner Decoded Payload Format**:
   - `live_qr_scanner_screen.dart:73-84` forwards the raw barcode string to `QrProcessingScreen` as `{'qrToken': token, 'qrData': token}`.
   - `qr_processing_screen.dart:180-184` parses the `http://` URL via `Uri.tryParse`, takes `uri.pathSegments.last.trim()`, and extracts the 43-char base64url `<rawToken>` (`base64url_43=True, len=43`).
   - *(Note: Tapping the UI center scan button at `live_qr_scanner_screen.dart:102-107` instead emits hardcoded `'HVQR-9596203EE8FF1D57'`.)*

4. **Backend Verification Request (`POST /api/v1/qr/verify`, authenticated as synthetic Doctor `+16505550003`)**:
   - Case A (extracted `rawToken`, matching Doctor App behavior):  
     `POST http://localhost:3001/api/v1/qr/verify`  
     Sanitized body: `{"token": "<43-char-base64url-redacted>", "deviceInfo": "R1-audit-rawToken"}`
   - Case B (full `qrUrl`):  
     `POST http://localhost:3001/api/v1/qr/verify`  
     Sanitized body: `{"token": "http://192.168.10.110:3001/q/<43-char-base64url-redacted>", "deviceInfo": "R1-audit-fullUrl"}`

5. **HTTP Response Status**:
   - Both Case A and Case B returned **HTTP 200 OK** (with `isValid: false` inside the `data` envelope).

6. **Backend Error Code / `failureReason` & Audit Log**:
   - Case A `data`: `{"isValid":false,"status":"INVALID","entityType":"UNKNOWN","entityId":"UNKNOWN","ownerId":"UNKNOWN","failureReason":"Invalid or non-existing QR token","scannedAt":"2026-12-03T18:38:37.502Z"}`
   - Case B `data`: `{"isValid":false,"status":"INVALID","entityType":"UNKNOWN","entityId":"UNKNOWN","ownerId":"UNKNOWN","failureReason":"Invalid or non-existing QR token","scannedAt":"2026-12-03T18:38:37.575Z"}`
   - `careid-integration-postgres` `qr_scan_logs` rows recorded:
     - `qr_code_id: NULL`, `entity_id: "UNKNOWN"`, `entity_type: "CUSTOM"`, `validation_result: "INVALID"`, `access_outcome: NULL`, `failure_reason: "QR Token not found in repository"`, `device_info: "R1-audit-rawToken"` / `"R1-audit-fullUrl"`.

7. **Patient Identity Resolution**:
   - Backend returned `entityType: "UNKNOWN"`, `entityId: "UNKNOWN"`, `ownerId: "UNKNOWN"` (zero patient identity resolution).
   - *(Additionally, if a `QrVerificationResult` reaches `QrVerificationSuccessScreen` without an already-hydrated `Patient` object, `qr_verification_success_screen.dart:45-56` falls back to synthetic placeholder `"Marcus Doe"`.)*

8. **Final Navigation Result in Doctor App**:
   - In `qr_processing_screen.dart:237-243`, `!verifyResult.isValid` sets `shouldFail = true` and `failureTitle ??= 'QR Code Expired'`, navigating to `QrErrorScreen` displaying **"QR Code Expired"** with `verifyResult.failureReason` (`"Invalid or non-existing QR token"`).
   - Unauthenticated public endpoints in `LOCAL` mode:
     - `GET /api/v1/qr/public/<rawToken>` → **HTTP 200 OK**, `data: {"state":"LOCAL_BLOCKED","message":"QR Scanning Blocked — Patient details are available only in the live environment."}`
     - `GET /q/<rawToken>` → **HTTP 200 OK** (`text/html; charset=utf-8`), renders the `LOCAL_BLOCKED` landing page.
     - Both log `qr_code_id: 0bc3fc92-6eb1-4e71-bb9b-2bbf27de249a`, `entity_type: PATIENT_IDENTITY`, `validation_result: BLOCKED_LOCAL_ENV`, `access_outcome: BLOCKED_LOCAL_ENV`, `failure_reason: "QR scanning is blocked in LOCAL environment"`.

---

## 4. Legacy QR URL & Payload Patterns Inventory

| Pattern / Format | Location(s) | Current Role / Compatibility Notes |
|---|---|---|
| `${QR_PUBLIC_BASE_URL}/q/${rawToken}` (`http://192.168.10.110:3001/q/<token>` or `https://qr.vnvision.in/q/<token>`) | `backend/src/modules/qr/application/use-cases/qr-identity.service.ts:163`, `qr-public-web.controller.ts:11`, `qr-crypto.util.ts:123` | Current `PATIENT_IDENTITY` `qrUrl` encoded in Patient App `QrDashboardPage`. **Allowlist target for temporary Doctor App legacy migration** (extract `rawToken` from `/q/<token>` path on known CareID hosts without fetching/navigating to the URL). |
| `/api/v1/qr/public/${token}` | `backend/src/modules/qr/presentation/controllers/qr-public.controller.ts:12`, `qr-identity.service.ts:644` | Public JSON resolution endpoint; also hardcoded as `http://localhost:3001/api/v1/qr/public/$token` in `CAREID_patient_app/lib/features/insurance/presentation/pages/insurance_card_details_page.dart:809`. |
| `${ApiConstants.baseUrl}/q/family-${sanitizedName}` | `CAREID_patient_app/lib/features/family/presentation/pages/shared_health_card_dependent_page.dart:190, 749` | Legacy/synthetic dependent QR URL; not backed by `qr_codes` `PATIENT_IDENTITY` records. |
| `${baseUrl}/qr/public/appointment/${token}` vs `/qr/appointment/public/${token}` | `backend/src/modules/appointment/application/use-cases/appointment.service.ts:1666-1667`, `qr-public.controller.ts:20`, `CAREID_patient_app/lib/features/appointments/data/appointments_service.dart:288`, `appointment_confirmation_page.dart:764` (`http://10.0.2.2:3001/...`) | Appointment public QR URL (note path-order mismatch in Patient App `appointments_service.dart` and hardcoded `10.0.2.2:3001` in `appointment_confirmation_page.dart`). |
| `careid://health-id/${patientId}` & `CAREID:${id}` | `CAREID_patient_app/test/e2e/helpers/e2e_app_harness.dart:673`, `full_kiosk_pass_page.dart:302` | Legacy E2E harness scheme and kiosk pass fallback prefix. |
| `HVQR-<16-hex>`, JSON `{v, type, token, cardNumber, patientId}`, `HC-`/`HV360-`/`CID-` | `backend/src/modules/qr/application/use-cases/qr.service.ts:30`, `health-card.service.ts:402-435`, `CAREID_doctor_app/lib/features/qr_scan/live_qr_scanner_screen.dart:106`, `qr_processing_screen.dart:162-195, 246` | Legacy enterprise entity QR (`DOCTOR_ID`, `INSURANCE`, `CUSTOM`) and legacy health card number verification path. |

---

## 5. Android Package ID & ADB Reverse Status Findings

| Check | Observed Value | Finding |
|---|---|---|
| **Patient App (`D:\careid\CAREID_patient_app`)** | `build.gradle.kts:8, 19`: `namespace = "com.example.care_id_doctor_app"`, `applicationId = "com.example.care_id_doctor_app"`; `MainActivity.kt` in `kotlin\com\example\care_id_doctor_app\MainActivity.kt`; `AndroidManifest.xml`: `android:label="CareID Patient App"`, `FileProvider` `${applicationId}.fileprovider`. | **Misnamed `applicationId`**, though `FileProvider` uses `${applicationId}` dynamically. Currently installed on device `efe59a450606` as `package:com.example.care_id_doctor_app` (preserve or coordinate carefully if changing `applicationId` to avoid side-by-side duplicate installs). |
| **Doctor App (`D:\careid\CAREID_doctor_app`)** | `build.gradle.kts:8, 19`: `namespace = "com.careid.doctor"`, `applicationId = "com.careid.doctor"`; `MainActivity.kt` in `kotlin\com\careid\doctor\MainActivity.kt`; `AndroidManifest.xml`: `android:label="careid_doctor"`. | Valid CareID package ID (`com.careid.doctor`), installed on `efe59a450606` as `package:com.careid.doctor`. |
| **Device `efe59a450606` `pm list packages`** | `package:com.careid.doctor`, `package:com.example.care_id_doctor_app` | Both APKs are installed under those exact package IDs. |
| **ADB Reverse (`adb -s efe59a450606 reverse --list`)** | *(empty output)* | **No `tcp:3001` reverse rule is currently active.** Since both apps default `localBackendUrl` to `http://127.0.0.1:3001/api/v1`, physical device requests fail with connection refused until `adb -s efe59a450606 reverse tcp:3001 tcp:3001` is configured. |

---

## 6. Baseline Automated Test Status

| Target | Command Executed | Observed Result |
|---|---|---|
| **Backend QR Unit Tests** (`D:\careid\backend`) | `npx --no-install jest src/modules/qr --no-coverage` | **1 suite passed, 2 suites failed (8 tests passed, 20 failed, 28 total)**:<br>- `PASS src/modules/qr/tests/qr.service.spec.ts`<br>- `FAIL src/modules/qr/tests/qr-public-web.spec.ts` (Nest DI: `DatabaseService` at index `[2]` missing for `QrPublicController`)<br>- `FAIL src/modules/qr/tests/qr-identity.spec.ts` (same `DatabaseService` DI error) |
| **Patient App Flutter Tests** (`D:\careid\CAREID_patient_app`) | 1) `flutter test test/session_persistence_test.dart`<br>2) `flutter test test/e2e/tier1_features_7_to_11_test.dart --plain-name "F8.T1.5"`<br>3) `flutter test test/widget_test.dart --plain-name "QrDashboardPage"` | 1) **2 passed** (exit 0)<br>2) **1 passed** (exit 0)<br>3) **1 failed** (exit 1) at `test/widget_test.dart:906` (stale assertion for `"Active & Encrypted"`) |
| **Doctor App Flutter Tests** (`D:\careid\CAREID_doctor_app`) | `flutter test test/qr_processing_test.dart test/qr_error_test.dart test/qr_verification_success_test.dart test/universal_qr_doctor_contract_test.dart test/camera_permission_test.dart test/access_denied_test.dart test/scan_history_test.dart` | **31 passed, 3 failed (34 total, exit 1)**:<br>1) `test/qr_processing_test.dart:239` (expects `"Verifying Secure QR"` after Try Again -> CameraPermission flow)<br>2) `test/qr_verification_success_test.dart:110` (expects `AppRoutes.patientProfile`, receives `AlertDialog`)<br>3) `test/camera_permission_test.dart:83` (expects `"QR Processing Screen"`, navigates to `AppRoutes.liveQrScanner`) |

---

## 7. Security & Isolation Gaps Identified

1. **Missing Role & Doctor Authorization Enforcement on `POST /api/v1/qr/verify` & `POST /api/v1/health-cards/verify-qr`**: Any authenticated JWT (including `PATIENT` or `VETERINARIAN`) can invoke verification endpoints without checking `DOCTOR` role, `DoctorProfile.verificationStatus === 'VERIFIED'`, non-veterinarian discipline, or active `DoctorFacility` affiliation.
2. **Public Web Endpoint PII Disclosure Risk (`LIVE` mode)**: `GET /q/:token` and `GET /api/v1/qr/public/:token` expose patient identity fields without authentication whenever `QR_DEPLOYMENT_MODE=LIVE`, and the Patient App currently encodes that public URL inside the QR image.
3. **Permissive Client Payload Acceptance**: `QrProcessingScreen` accepts arbitrary `http(s)://` URLs and arbitrary strings instead of validating the canonical `CAREID-QR-V1:<token>` envelope or allowlisted legacy CareID URLs.
4. **Cross-Patient Stale State & Mock Identity Fallbacks**: `PatientProfileScreen` and `MedicalRecordsTimelineScreen` do not reset state when switching `patient.id`, and `QrVerificationSuccessScreen` displays hardcoded `"Marcus Doe"` / `"Eleanor Vance"` patient objects on lookup fallback.
5. **Silent `403` / Consent Handling in Doctor UI**: `PatientProfileScreen` silently catches `403` errors and `MedicalRecordsTimelineScreen` shows a generic error string instead of distinguishing missing/revoked consent from invalid QR or network failure.
6. **Residual Disk Artifacts on Account Switch**: `QrPdfAndShareService` leaves generated PDF/PNG files in app storage after `SessionCleanup.clearAllUserCaches()` / `QrService.reset()`.
7. **Unverified `qr.status` & Account Status Checks in `QrService`**: `verifyQrPayload` does not verify `qr.isDeleted`, `qr.environment`, `patient.qrSharingEnabled`, `User.status`, or `qr.status === 'EXPIRED'` when `expiresAt` is in the future.
