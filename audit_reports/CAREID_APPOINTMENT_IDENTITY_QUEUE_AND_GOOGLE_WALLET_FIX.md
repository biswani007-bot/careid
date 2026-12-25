# CareID — Appointment Queue Visibility, Family Member Identity & Google Wallet Fix

**Date:** 2026-12-20  
**Scope:** Backend deployed to production & Patient App `versionCode=22` installed on `0025565BN000479` (**user-approved deployment**)

---

## 1. Summary of Fixes

| Task | Priority | Status | Summary |
|---|---|---|---|
| **Task 2 — Family Member Identity** | P0 | Implemented & Tested Locally | Added `recipientType`, `familyMemberId`, `familyMemberName`, `familyMemberRelationship` to `PatientAppointment` with strict `displaySubjectName` / `displaySubjectIdentifier` resolution. Never substitutes the booking account holder's name or CareID for `FAMILY_MEMBER` appointments (uses `Family Member` fallback and `FM-...` ID if missing). Updated `FullKioskPassPage` and backend appointment Wallet pass payload to enforce the same isolation. |
| **Task 1 — Fixed-Time Queue Token `#null`** | P1 | Implemented & Tested Locally | Updated `PatientQueueStatusCard` to hide the entire card when `queueNumber == null || queueNumber <= 0`, safely parse `patientsAhead`, and hide ETA timestamps unless both `etaStartUtc` and `etaEndUtc` parse as valid timestamps (never displays `--:--`). |
| **Task 3 — Real Google Wallet Integration** | P1 | Implemented & Tested Locally | Replaced the stubbed snackbar-only **Add to Google Pay** button in `FullKioskPassPage` with **Add to Google Wallet** (`Key('kiosk_add_to_google_wallet_button')`), calling `GoogleWalletService.instance.createAppointmentPassSaveLink(appointmentId)` → new backend endpoint `POST /api/v1/wallet/google/appointment-pass/save-link`. Reuses existing `GoogleWalletModule` (RS256 JWT + OAuth verification + existing kiosk QR payload format + deterministic `objectId`). |

---

## 2. Modified & Added Files

### Backend (`D:\careid\backend`) — **LOCAL ONLY (NOT DEPLOYED)**
- `src/modules/wallet/google-wallet.dto.ts`
  - Added `CreateAppointmentWalletPassDto` (`@IsUUID() appointmentId!: string`).
  - Extended `GoogleWalletSaveLinkResponse['subjectType']` to `'SELF' | 'FAMILY_MEMBER' | 'PET'`.
- `src/modules/wallet/google-wallet.controller.ts`
  - Added `POST /api/v1/wallet/google/appointment-pass/save-link` guarded by `@Roles('PATIENT')`.
- `src/modules/wallet/google-wallet.service.ts`
  - Added `createAppointmentPassSaveLink(userId, dto)`:
    - Verifies authenticated patient profile and queries persisted appointment (`where: { id: appointmentId, isDeleted: false }`).
    - Enforces ownership (`403 ForbiddenException` on cross-account access).
    - Rejects `CANCELLED` / `NO_SHOW` (`400 BadRequestException`) and missing/deleted appointments (`404 NotFoundException`).
    - Resolves `FAMILY_MEMBER` strictly from `appointment.familyMember.fullName` (fallback `'Family Member'`, never the booking account holder).
    - Reuses existing `loadCredentials()`, `verifyIssuerAndEnsureClassAndObject()`, `signSaveJwt()`, and appointment kiosk QR payload format (`${baseUrl}/qr/public/appointment/${token}`).
    - Uses deterministic `classId = ${issuerId}.careid_appointment_pass_v1` and `objectId = ${issuerId}.careid_appt_${cleanApptId}`.
    - Minimal non-PHI check-in pass only (no diagnoses, prescriptions, lab data, or notes).
- `src/modules/wallet/tests/google-wallet.service.spec.ts`
  - Added 7 new unit tests covering `SELF`, `FAMILY_MEMBER` strict identity, `FAMILY_MEMBER` missing name fallback, cross-account `403`, `CANCELLED`/`NO_SHOW` `400`, missing/deleted `404` + missing credentials `503`, and controller `@Roles('PATIENT')`.

### Patient App (`D:\careid\CAREID_patient_app`) — **LOCAL ONLY (NOT BUILT/INSTALLED)**
- `lib/features/appointments/domain/models/appointment_models.dart`
  - Added `recipientType`, `familyMemberId`, `familyMemberName`, `familyMemberRelationship` + getters `isFamilyMember`, `displaySubjectName`, `displaySubjectIdentifier`.
- `lib/features/appointments/presentation/widgets/patient_queue_status_card.dart`
  - Hides entire card when `queueNumber == null || queueNumber <= 0`.
  - Hides ETA line unless both `etaStartUtc` and `etaEndUtc` are valid (no `--:--`).
- `lib/features/home/data/google_wallet_service.dart`
  - Added `createAppointmentPassSaveLink(appointmentId:)`.
- `lib/features/appointments/presentation/pages/full_kiosk_pass_page.dart`
  - Uses `displaySubjectName` and conditional `displaySubjectIdentifier` chip with label `FAMILY MEMBER` when applicable.
  - Replaced stubbed **Add to Google Pay** button with **Add to Google Wallet** calling `createAppointmentPassSaveLink` and launching the signed `https://pay.google.com/gp/v/save/...` URL via `url_launcher` (`LaunchMode.externalApplication`), with loading spinner and graceful error snackbars.
- `test/appointment_identity_queue_wallet_test.dart`
  - Added unit & widget tests for `PatientAppointment.fromBackendJson`, `PatientQueueStatusCard`, and `FullKioskPassPage` at `360dp`, `393dp`, and `412dp`.

> Note: `appointment_details_page.dart` was audited end-to-end (lines 1–1294) and does not render `patientName` or `careIdNumber`; no change was needed there.

---

## 3. Existing Production Google Wallet Configuration (Read-Only Check)

Verified earlier in this session without reading or printing any secret values:
- `GOOGLE_WALLET_ISSUER_ID`: configured (`3388000000023253229`)
- `GOOGLE_WALLET_ENVIRONMENT`: configured (`Production`)
- `GOOGLE_WALLET_CREDENTIALS_PATH`: file exists at `/www/wwwroot/careid/backend/secrets/careid-516522-7078a7d86d90.json`

---

## 4. Verification Results

- **Backend Jest (`src/modules/wallet/tests/google-wallet.service.spec.ts`):**
  - **PASS** — `18 passed, 18 total` (11 existing + 7 new appointment pass tests).
- **Backend Build (`npm run build` / `nest build`):**
  - **PASS** — exit code `0`.
- **Patient App Analyzer (`flutter analyze` on 4 modified files):**
  - **0 errors** (4 pre-existing warnings/infos in `full_kiosk_pass_page.dart`: unused `_isLoadingQr`, unused `_buildHighContrastQrPattern`, 2 `unnecessary_underscores`).
- **Patient App Tests (`flutter test test/appointment_identity_queue_wallet_test.dart`):**
  - **PASS** — `7/7 All tests passed!` (`FAMILY_MEMBER` identity & missing-object fallback, `queueNumber: null` hidden, valid queue token with malformed ETA hidden, and `FullKioskPassPage` at `360dp`, `393dp`, and `412dp` with zero overflow).

### Not Yet Verified (Pending Approval & Deployment)
- Live production `POST /api/v1/wallet/google/appointment-pass/save-link` response and real Google Wallet API object creation.
- Real on-device save of an appointment kiosk pass into Google Wallet on Android device `0025565BN000479`.
- **Do NOT claim end-to-end Google Wallet save verification until a real pass is saved on device.**

---

## 5. Production Deployment & Rollback Plan (Awaiting Approval)

### Files to Deploy (Strict Scope — No Schema Migration Required)
1. `/www/wwwroot/careid/backend/src/modules/wallet/google-wallet.dto.ts`
2. `/www/wwwroot/careid/backend/src/modules/wallet/google-wallet.controller.ts`
3. `/www/wwwroot/careid/backend/src/modules/wallet/google-wallet.service.ts`

### Deployment Steps (After Explicit Approval)
1. Back up the 3 existing production wallet files into `/www/wwwroot/careid/backups/wallet_appt_pass_pre_<timestamp>/`.
2. Copy the 3 approved files to `/www/wwwroot/careid/backend/src/modules/wallet/`.
3. Run `npm run build` on the VPS and restart PM2 `careid-backend`.
4. Verify `GET /api/v1/health` returns `200` and unauthenticated `POST /api/v1/wallet/google/appointment-pass/save-link` returns `401`.
5. Build and install Patient App `versionCode=22` (preserving signing cert `[aeff44f]`, no uninstall/clear) on `0025565BN000479`.
6. Verify fixed-time appointment hides `#null` queue card, family member appointment displays family member identity on Kiosk Pass, and **Add to Google Wallet** launches the real signed Google Wallet save link.

## 6. Executed Deployment & Device Verification (2026-12-20)

- **Backend Backup:** `/www/wwwroot/careid/backups/wallet_appt_pass_pre_20261220_182415`
- **Deployed Files:** `google-wallet.dto.ts`, `google-wallet.controller.ts`, `google-wallet.service.ts` (zero DB migrations)
- **VPS Build & Restart:** `npm run build` (`rc=0`), PM2 `careid-backend` restarted (`online`, PID `374704`)
- **Live API Checks:**
  - `GET https://careapi.vnvision.in/api/v1/health` → `HTTP 200`
  - Unauthenticated `POST https://careapi.vnvision.in/api/v1/wallet/google/appointment-pass/save-link` → `HTTP 401`
- **Patient App Release APK:**
  - Built `app-release.apk` (`102.0MB`) targeting `https://careapi.vnvision.in/api/v1`
  - Installed in-place (`adb install -r`) on `0025565BN000479` (no uninstall/clear)
  - Verified: `versionCode=22`, `versionName=1.0.0`, signature `[aeff44f]` preserved
- **Remaining Manual Check:** Open an appointment Kiosk Pass on device `0025565BN000479`, verify fixed-time appointments hide `#null` queue card, family member appointments show the family member's name, and tap **Add to Google Wallet** to confirm saving the real pass into Google Wallet.
