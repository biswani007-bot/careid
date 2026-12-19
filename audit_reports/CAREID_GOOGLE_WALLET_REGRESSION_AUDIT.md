# CareID — Google Wallet "Add to Wallet" Regression Audit

**Date:** 2026-12-18  
**Mode:** READ-ONLY AUDIT (No code, configuration, PM2, APK, or Wallet credentials modified)  
**Environment:** Production API (`https://careapi.vnvision.in/api/v1`) & Device `0025565BN000479` (`com.example.care_id_doctor_app`)

---

## 1. Executive Summary

The **"Something went wrong. Please try again."** error is **not** caused by the recent records-management backend deployment, nor is it a Flutter `url_launcher` or Android intent failure.

Live read-only diagnostics on the production VPS (`161.97.89.183`) proved that the configured Google Wallet service account (`careid-wallet-service@careid-516522.iam.gserviceaccount.com`) successfully obtains an OAuth2 access token (`200 OK`), **but Google Wallet API (`walletobjects.googleapis.com`) rejects it with HTTP `403 Permission denied` (`reason: "permissionDenied"`)** for Issuer ID `3388000000023253229` and class `3388000000023253229.careid_health_id_test_v1`.

Because `GoogleWalletService.verifyIssuerAndEnsureClassAndObject` swallows that `403` into `{ walletApiVerified: false, blocker: "Google Wallet genericClass lookup returned HTTP 403" }` and still returns HTTP `200` with a signed `https://pay.google.com/gp/v/save/<jwt>` URL, the Patient App still launches Google Wallet (`PayActivity`), which then rejects the unauthorized issuer/service-account JWT and displays **"Something went wrong. Please try again."**

---

## 2. Exact Failure Point

1. **Primary Failure (External Google Wallet Authorization):**
   - `walletobjects.googleapis.com/walletobjects/v1/genericClass/3388000000023253229.careid_health_id_test_v1` → **HTTP 403 (`permissionDenied`)**
   - `walletobjects.googleapis.com/walletobjects/v1/issuer/3388000000023253229` → **HTTP 403 (`permissionDenied`)**
2. **Secondary Failure (Silent Degradation / Unblocked Launch):**
   - `GoogleWalletService.verifyIssuerAndEnsureClassAndObject` (`google-wallet.service.ts:220-225`) returns `walletApiVerified: false` without failing the request.
   - `SmartDigitalHealthCardPage._onWalletAction` (`smart_digital_health_card_page.dart:180-199`) launches `result.saveUrl` even when `result.walletApiVerified == false`, handing an unauthorized pass JWT to `com.google.android.gms/.pay.main.PayActivity`.

---

## 3. Relevant Flutter Files (`D:\careid\CAREID_patient_app`)

- `lib/features/home/presentation/pages/home_page.dart` (`L803-849`): `"Add to Wallet"` navigates to `AppRoutes.smartHealthCard`.
- `lib/features/home/presentation/pages/smart_digital_health_card_page.dart` (`L162-219`, `L746-793`): `"Add to Google Wallet"` button calls `_onWalletAction('Google Wallet')`, invokes `GoogleWalletService.instance.createSaveLink(...)`, and launches `result.saveUrl` via `launchUrl(uri, mode: LaunchMode.externalApplication)`.
- `lib/features/family/presentation/pages/shared_health_card_dependent_page.dart` (`L288-343`, `L1375-1408`): Dependent card `_onSaveToGoogleWallet` uses the same `createSaveLink` + `launchUrl` flow.
- `lib/features/home/data/google_wallet_service.dart` (`L1-94`): Calls `POST /wallet/google/save-link`, parses `data`, validates `saveUrl.startsWith('https://pay.google.com/gp/v/save/')`.
- `android/app/src/main/AndroidManifest.xml` (`L2`, `L59-84`): `INTERNET` permission and `<queries>` for `https` `ACTION_VIEW` are present.
- `android/app/build.gradle.kts` (`L18-60`): `applicationId = "com.example.care_id_doctor_app"`, no R8/ProGuard minification stripping Wallet/URL handling.
- `pubspec.yaml` (`L27`): Uses `url_launcher: ^6.3.3` (no native `add_to_google_wallet` plugin).

---

## 4. Relevant Backend Files (`D:\careid\backend`)

- `src/modules/wallet/google-wallet.controller.ts` (`L1-30`): `POST /api/v1/wallet/google/save-link` (`AuthGuard('jwt')`, `@Roles('PATIENT')`).
- `src/modules/wallet/google-wallet.service.ts` (`L1-501`): Loads credentials JSON, builds `genericClass` & `genericObject`, calls `verifyIssuerAndEnsureClassAndObject` (`L145-291`), signs `savetowallet` JWT (`L97-121`), and returns `saveUrl` (`L487-499`).
- `src/modules/wallet/google-wallet.dto.ts` (`L1-26`): `CreateGoogleWalletSaveLinkDto` and `GoogleWalletSaveLinkResponse`.
- `src/modules/health-card/presentation/controllers/health-card.controller.ts` (`L108-116`) & `health-card.service.ts` (`L518-542`): `GET /api/v1/health-cards/:id/wallet/google` delegates to `GoogleWalletService.createSaveLink`.

---

## 5. Production Endpoint & Configuration Findings (`161.97.89.183`)

- **PM2 Logs (`/www/wwwlogs/careid-backend-out.log`):**
  - `POST /api/v1/wallet/google/save-link` completed with **HTTP 200** at `2026-12-18T14:27:57` (`578ms`) and `2026-12-18T14:31:17` (`866ms`).
- **Production `.env` (`/www/wwwroot/careid/backend/.env`):**
  - `GOOGLE_WALLET_CREDENTIALS_PATH=/www/wwwroot/careid/backend/secrets/careid-516522-7078a7d86d90.json`
  - `GOOGLE_WALLET_ISSUER_ID=3388000000023253229`
  - `GOOGLE_WALLET_ENVIRONMENT=Production`
- **Credentials JSON Metadata (`/www/wwwroot/careid/backend/secrets/careid-516522-7078a7d86d90.json`):**
  - Exists (`2,375` bytes, `Dec 3 09:37`).
  - `client_email`: `careid-wallet-service@careid-516522.iam.gserviceaccount.com`
  - `project_id`: `careid-516522`
  - `private_key`: valid PEM newlines (`pk_has_real_nl: true`, `pk_has_escaped_nl: false`).

---

## 6. Google Wallet JWT & API Validation Findings

Read-only verification executed directly on the production VPS (`161.97.89.183`) without modifying any passes or credentials:
1. **OAuth2 Token Exchange (`POST https://oauth2.googleapis.com/token`):**
   - **HTTP 200**, `HAS_TOKEN: true` — confirms `private_key`, `client_email`, and RS256 JWT signing are valid.
2. **Class Lookup (`GET https://walletobjects.googleapis.com/walletobjects/v1/genericClass/3388000000023253229.careid_health_id_test_v1`):**
   - **HTTP 403**: `{"error":{"code":403,"message":"Permission denied.","errors":[{"message":"Permission denied.","domain":"walletobjects","reason":"permissionDenied"}]}}`
3. **Issuer Lookup (`GET https://walletobjects.googleapis.com/walletobjects/v1/issuer/3388000000023253229`):**
   - **HTTP 403**: `{"error":{"code":403,"message":"Permission denied.","errors":[{"message":"Permission denied.","domain":"walletobjects","reason":"permissionDenied"}]}}`
4. **Save-to-Wallet JWT Structure (`signSaveJwt`, `google-wallet.service.ts:97-121`):**
   - `alg: 'RS256'`, `typ: 'JWT'`, `iss: creds.client_email`, `aud: 'google'`, `origins: []`, `typ: 'savetowallet'`, `payload: { genericClasses: [...], genericObjects: [...] }`.
   - Structure is standard, **but** `classId` is hardcoded to `${issuerId}.careid_health_id_test_v1` (`google-wallet.service.ts:382`) regardless of `GOOGLE_WALLET_ENVIRONMENT=Production`, and the signing service account currently lacks issuer permission for `3388000000023253229`.

---

## 7. Device Logcat Findings (`0025565BN000479`)

Captured around the `14:27:57` and `14:31:17` reproduction attempts:
- `14:31:17.268`: Patient App (`pid 19395`) launched `android.intent.action.VIEW dat=https://pay.google.com/...` → `com.google.android.gms/.pay.deeplink.AliasSaveValuablesDeepLinkActivity` (`result code=0`).
- `14:31:17.475`: `AliasSaveValuablesDeepLinkActivity` launched `com.google.android.gms.pay.pass.valuable.view.save.SAVE_PASSES` → `com.google.android.gms/.pay.main.PayActivity` (`result code=0`).
- `14:31:19.239`: Screenshot captured on `PayActivity` showing Google Wallet's generic error UI (`"Something went wrong. Please try again."`).
- Confirms Android intent resolution, `url_launcher`, and deep-link handoff to Google Play Services / Google Wallet worked; the failure occurred inside Google Wallet's server-side validation of the pass JWT.

---

## 8. Comparison with Previous Working Version

`git log -n 10 --oneline` across `backend/src/modules/wallet/`, `google_wallet_service.dart`, and `smart_digital_health_card_page.dart` shows:
- `4111528` (`fix(p0): clinical subject isolation, QR scan/generation, start-visit, prescription sync, scan history & wallet`)
- `3a36d8a` (`feat: complete CareID monorepo...`)
- **No code changes** were made to the Google Wallet module or Flutter Wallet integration in `dbf85e4` or in the recent records-management deployment (`medical-record.repository.ts`, `ocr.*`).
- Therefore, the regression is an **external Google Pay & Wallet Console / Issuer permission change** (service account `careid-wallet-service@careid-516522.iam.gserviceaccount.com` no longer authorized on Issuer `3388000000023253229`), masked by the backend returning `200 OK` even on `403`.

---

## 9. Confirmed Root Cause

1. **Confirmed:** `careid-wallet-service@careid-516522.iam.gserviceaccount.com` receives **HTTP 403 `permissionDenied`** from `walletobjects.googleapis.com` for Issuer `3388000000023253229` (the service account is not an authorized user/admin for this Issuer in Google Pay & Wallet Console, or the Issuer ID / service account configuration in Google Pay & Wallet Console was revoked or changed).
2. **Confirmed Secondary Issue:** `GoogleWalletService.createSaveLink` returns `200 OK` with a `saveUrl` even when `walletApiVerified === false` (`403`), and the Flutter client launches that broken `saveUrl` into Google Wallet instead of surfacing `result.blocker`.

---

## 10. Minimal Recommended Fix

1. **Google Pay & Wallet Console (Required External Fix):**
   - Open Google Pay & Wallet Console for Issuer ID `3388000000023253229` → **Users** → grant **Developer** (or **Admin**) access to `careid-wallet-service@careid-516522.iam.gserviceaccount.com` (or update `GOOGLE_WALLET_ISSUER_ID` / credentials JSON in `/www/wwwroot/careid/backend/.env` to the authorized Issuer & service account).
   - Ensure the Issuer has **Google Wallet API** enabled and, if `GOOGLE_WALLET_ENVIRONMENT=Production`, that the Issuer/Class is approved for production (or use an authorized demo/production class ID).
2. **Backend Guard (Small Safe Code Fix):**
   - In `GoogleWalletService.createSaveLink` (`google-wallet.service.ts`), when `verifyIssuerAndEnsureClassAndObject` returns `walletApiVerified: false` with a `401`/`403` authorization failure (or when not in test mode), return a clear `ServiceUnavailableException` / `success: false` with the actionable `blocker` message instead of returning a broken `saveUrl` that triggers Google Wallet's opaque `"Something went wrong"` screen.
3. **Patient App Guard (Small Safe Code Fix):**
   - In `SmartDigitalHealthCardPage._onWalletAction` and `SharedHealthCardDependentPage._onSaveToGoogleWallet`, do **not** launch `saveUrl` when `result.walletApiVerified == false` and `result.blocker` is present; display the `blocker` message directly in the error SnackBar.

---

## 11. Whether Production Deployment Is Required

- **Console / Config:** **Yes** — restoring the service account permission in Google Pay & Wallet Console (or updating `GOOGLE_WALLET_ISSUER_ID` / credentials on the VPS + restarting `careid-backend`) is mandatory to restore **Add to Google Wallet**.
- **Code Deployment (Optional but Recommended):** Deploying the backend `walletApiVerified` guard and Patient App `blocker` check prevents opaque Google Wallet failures if Google Wallet API ever returns `403` in the future.

---

## 12. Regression Test Plan

1. Re-run the read-only OAuth + `GET genericClass` + `GET issuer` check on `161.97.89.183` and verify **HTTP 200** (no `403 permissionDenied`).
2. Call `POST /api/v1/wallet/google/save-link` as an authenticated test patient and verify `walletApiVerified: true` and `blocker: null`.
3. Tap **Add to Google Wallet** on device `0025565BN000479` (for both `SELF` and `FAMILY_MEMBER` health cards) and confirm Google Wallet displays the CareID pass preview and **Save** prompt without `"Something went wrong. Please try again."`.
4. Unit-test `GoogleWalletService` and `SmartDigitalHealthCardPage` for `403` / `walletApiVerified: false` error handling.
