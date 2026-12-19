# CareID Doctor App — Biometric Login Security & Implementation Audit

**Date:** 2026-12-18  
**Mode:** STRICT READ-ONLY AUDIT (No source code, dependencies, database records, or APKs modified)  
**Target App:** `D:\careid\CAREID_doctor_app` (`com.careid.doctor`)  
**Backend:** `D:\careid\backend` (`https://careapi.vnvision.in/api/v1`)  
**Physical Device Audited:** `0025565BN000479` (Android 16 / SDK 36)

---

## A. Executive Summary

Biometric login in the CareID Doctor Android App is **UI-only / hardcoded** and currently contains a **P0 authentication bypass** on the login screen:

1. **Biometric Login Toggle (`Profile → Security & Privacy → Biometric Login`):**
   - Purely local in-memory widget state (`_biometricEnabled = widget.initialBiometric ?? true;` in `security_privacy_screen.dart:37, 378–383`).
   - Defaults to **ON (`true`)** visually even though biometrics are not configured, does **not** persist across screen exits or app restarts, does **not** check device hardware or biometric enrollment, and does **not** invoke Android `BiometricPrompt`.
2. **Login with Biometrics Bypass (`doctor_login_screen.dart` → `biometric_setup_screen.dart`):**
   - `doctor_login_screen.dart:548–553` renders `"Login with Biometrics"` unconditionally for unauthenticated users and navigates to `AppRoutes.biometricSetup`.
   - `biometric_setup_screen.dart:224–228` handles `"Enable Biometrics"` by calling `Navigator.pushReplacementNamed(context, AppRoutes.authSuccess)` (`VerificationSuccessScreen`) with **zero** biometric verification and **zero** backend token/session check.
3. **Token Storage:**
   - `SessionService` (`session_service.dart:10–23, 63–89`) stores `careid_doctor_access_token` and `careid_doctor_refresh_token` in **plaintext `SharedPreferences`**. Neither `local_auth` nor `flutter_secure_storage` / Android Keystore is present in `pubspec.yaml` or `MainActivity.kt`.

---

## B. Current Authentication Architecture

### 1. Mobile OTP & Email OTP Convergence
Both login flows share the same `OtpVerificationScreen` (`lib/features/auth/otp_verification_screen.dart`):
- **Email OTP:** `POST /api/v1/auth/doctor/email-otp/request`, `verify` (`_channel == 'email'`, lines `122–123`), and `resend` (`lines 221–224`), backed by Brevo transactional email.
- **Mobile OTP:** `verifyOtp(...)` (`line 124`).
- Both flows store the resulting `accessToken`, `refreshToken`, `userId`, `roles`, `permissions`, and `doctorProfile` into `SessionService` (`lib/core/services/session_service.dart`).

### 2. Token Lifecycle, Refresh & Logout
- **Access & Refresh Tokens (`ApiClient`, `lib/core/network/api_client.dart`):**
  - Attaches `Authorization: Bearer <token>` (`lines 110–112`).
  - On `HTTP 401`, `_executeWithRefresh` (`lines 132–150`) invokes `_refreshToken()` / `_attemptRefreshToken()` (`lines 251–298`), calling `POST /api/v1/auth/token/refresh` with `refreshToken`, rotating `accessToken` + `refreshToken` via `SessionService.saveAuthTokens()`, or clearing the session via `SessionService.clearSession()` if refresh fails.
- **App Launch (`SplashScreen`, `lib/features/auth/splash_screen.dart:47–52`):**
  - Checks `SessionService().isLoggedIn()` (whether `accessToken` is non-empty) and routes straight to `AppRoutes.dashboard` without a biometric lock gate.
- **Logout (`AuthService.logout`, `lib/data/services/careid_api_services.dart:226–240`):**
  - Calls `POST /api/v1/auth/logout` and clears all keys in `SessionService.clearSession()` (`session_service.dart:216–236`).
- **Backend Device Sessions (`D:\careid\backend\src\modules\auth\presentation\controllers\auth.controller.ts`):**
  - Supports `POST /auth/logout` (`line 166`), `POST /auth/logout-all` (`line 175`), `GET /auth/sessions` (`line 247`), `DELETE /auth/sessions/:sessionId` (`line 258`), and `DELETE /auth/sessions` (`line 270`).
  - `SecurityPrivacyScreen` (`lines 604–655+`) uses `/auth/sessions` for **Active Devices** and supports revoking sessions.

---

## C. Biometric Toggle & Login Screen Findings

| File & Line | Observed Behavior |
|---|---|
| `lib/features/profile_settings/security_privacy_screen.dart:37` | `_biometricEnabled = widget.initialBiometric ?? true;` — hardcoded `true` default. |
| `lib/features/profile_settings/security_privacy_screen.dart:378–383` | `onChanged: (val) => setState(() => _biometricEnabled = val);` — mutates local widget field only; no persistence, no `BiometricPrompt`, no hardware/enrollment check. |
| `lib/features/profile_settings/security_privacy_screen.dart:954–970` | Hardcoded login history rows (`Today, 08:30 AM / San Francisco, CA / Biometric`, `Yesterday, 06:15 PM / PIN`). |
| `lib/features/auth/doctor_login_screen.dart:548–553` | `"Login with Biometrics"` button is unconditionally rendered and navigates to `AppRoutes.biometricSetup`. |
| `lib/features/auth/biometric_setup_screen.dart:224–228` | `"Enable Biometrics"` button unconditionally navigates to `AppRoutes.authSuccess` (`VerificationSuccessScreen`) with no biometric check and no credential validation. |

---

## D. Android Biometric Compatibility & Device Audit (`0025565BN000479`)

### 1. Project Configuration
- **`pubspec.yaml`:** Contains `shared_preferences: ^2.5.6`; **missing** `local_auth` and `flutter_secure_storage`.
- **`android/app/src/main/AndroidManifest.xml` (lines `5–6`):** Already declares `android.permission.USE_BIOMETRIC` and `android.permission.USE_FINGERPRINT`.
- **`android/app/src/main/kotlin/com/careid/doctor/MainActivity.kt` (line `17`):** Extends `FlutterActivity` instead of `FlutterFragmentActivity`. **AndroidX `BiometricPrompt` / `local_auth` requires `FlutterFragmentActivity`.**
- **`android/app/build.gradle.kts`:** Uses `compileSdk = flutter.compileSdkVersion`, `minSdk = flutter.minSdkVersion`, `targetSdk = flutter.targetSdkVersion`, Java 17.

### 2. Physical Device Audit (`0025565BN000479`)
- **Android Version:** Android `16` (SDK `36`).
- **Hardware Features (`pm list features`):**
  - `android.hardware.fingerprint`
  - `android.hardware.biometrics.face`
  - `android.hardware.hardware_keystore=300`
  - `android.hardware.keystore.app_attest_key`
- **Biometric Service (`dumpsys biometric`):**
  - Sensor `ID(0)`: `modality 2` (Fingerprint), `oemStrength: 15` (Strong).
  - Sensor `ID(4)`: `modality 8` (Face), `oemStrength: 4095`.
- **Verdict:** Hardware and OS fully support `BiometricPrompt` + hardware-backed Android Keystore.

---

## E. Security Findings

| Severity | Finding | Evidence |
|---|---|---|
| **P0 — Critical** | **Unauthenticated Biometric Bypass:** Tapping `"Login with Biometrics"` → `"Enable Biometrics"` navigates directly to `VerificationSuccessScreen` (`AppRoutes.authSuccess`) without any biometric scan, token, or backend authorization. | `doctor_login_screen.dart:548–553`, `biometric_setup_screen.dart:224–228` |
| **P1 — High** | **Plaintext Token Storage:** `careid_doctor_access_token` and `careid_doctor_refresh_token` are stored unencrypted in `SharedPreferences` instead of `FlutterSecureStorage` / Android Keystore. | `session_service.dart:10–11, 73–76` |
| **P1 — High** | **Misleading Hardcoded Toggle Default:** `Biometric Login` defaults to `true` (ON) in `SecurityPrivacyScreen` without enrollment, hardware verification, or persistence, giving a false impression of biometric protection. | `security_privacy_screen.dart:37, 378–383` |
| **P2 — Medium** | **`MainActivity` Class Incompatible with `BiometricPrompt`:** `MainActivity` extends `FlutterActivity` rather than `FlutterFragmentActivity`. | `MainActivity.kt:17` |
| **P2 — Medium** | **No Account-Bound Biometric Credential Lifecycle:** Logout (`clearSession`), account switching, suspension, and device revocation do not currently invalidate any biometric-bound key/credential (none exists yet). | `session_service.dart:216–236` |
| **P3 — Low** | **Hardcoded Login History Table:** `SecurityPrivacyScreen` renders static San Francisco `Biometric`/`PIN` rows instead of live session/audit data. | `security_privacy_screen.dart:954–970` |

---

## F. Implementation Gap Matrix

| Requirement | Existing Status | Missing Work | Priority |
|---|---|---|---|
| Mobile OTP login | Functional (JWT + refresh token via `SessionService`) | None | — |
| Email OTP login | Functional (Brevo OTP → JWT + refresh token via `SessionService`) | None | — |
| Biometric toggle | Hardcoded UI-only (`_biometricEnabled = true`, not persisted) | Check hardware/enrollment, prompt native `BiometricPrompt`, persist per-account enrollment state | **P1** |
| Native biometric prompt | Not implemented (`USE_BIOMETRIC` permission exists; `MainActivity` is `FlutterActivity`) | Switch `MainActivity` to `FlutterFragmentActivity`; integrate `local_auth` or native AndroidX `BiometricPrompt` | **P1** |
| Secure credential storage | Plaintext `SharedPreferences` | Migrate tokens & biometric-unlock refresh credential to `flutter_secure_storage` / Android Keystore | **P1** |
| Biometric login button | Broken bypass (`doctor_login_screen.dart` → `biometric_setup_screen.dart` → `authSuccess`) | Show only when enrolled for a doctor on this device; authenticate with `BiometricPrompt`, unlock stored refresh token, validate via `POST /auth/token/refresh` + `GET /doctors/me` | **P0** |
| Session validation | `ApiClient` handles `/auth/token/refresh` on 401; `SplashScreen` skips lock | Enforce backend refresh + `/doctors/me` status/role check on biometric unlock (blocks suspended/revoked accounts) | **P1** |
| Device revocation | Backend `/auth/sessions` + `Active Devices` UI work | Clear/invalidate biometric credential if `/auth/token/refresh` fails (revoked session) | **P1** |
| Logout handling | Calls `POST /auth/logout` + `SessionService.clearSession()` | Decide whether normal logout retains biometric quick-unlock token or clears it (recommended: revoke biometric unlock credential on explicit logout or account switch; or store a dedicated biometric-enrolled refresh state cleared on `logout-all`/revocation/disable) | **P1** |

---

## G. Recommended Implementation Plan

### Phase 1 — Secure Biometric Foundation
1. Switch `MainActivity` (`MainActivity.kt`) from `FlutterActivity` to `FlutterFragmentActivity`.
2. Add `local_auth` and `flutter_secure_storage` (with Android `EncryptedSharedPreferences` / Keystore-backed cipher) — or implement a dedicated Android Keystore `BiometricPrompt.CryptoObject` MethodChannel in Kotlin.
3. Create a `BiometricAuthService` that:
   - Checks `canCheckBiometrics` / `isDeviceSupported()` and enrolled biometrics.
   - Prompts native Android `BiometricPrompt` (`biometricOnly: true` for enrollment and unlock).
   - Binds enrollment to `{ userId, doctorProfileId, identifierLabel }` in secure storage.

### Phase 2 — Biometric Login & Settings Integration
1. **Settings Toggle (`SecurityPrivacyScreen`):**
   - Load real persisted state (default `false` until enrolled).
   - Turning **ON**: verify hardware + enrollment → invoke `BiometricPrompt` → only on success store biometric enrollment + protected refresh credential in `FlutterSecureStorage`.
   - Turning **OFF**: delete biometric enrollment and protected biometric credential from `FlutterSecureStorage`.
2. **Login Screen (`DoctorLoginScreen` & remove bypass in `BiometricSetupScreen`):**
   - Remove the unauthenticated bypass in `BiometricSetupScreen` (`Navigator.pushReplacementNamed(..., AppRoutes.authSuccess)`).
   - Show `"Login with Biometrics"` on `DoctorLoginScreen` **only** when valid biometric enrollment exists on the device.
   - On tap: run `BiometricPrompt` → retrieve protected refresh token from `FlutterSecureStorage` → call `POST /api/v1/auth/token/refresh` → call `GET /api/v1/doctors/me` to verify `ACTIVE` user & `DOCTOR`/`VETERINARIAN` role (and not suspended) → save fresh tokens and enter Dashboard. Fall back to Mobile/Email OTP on failure, cancellation, or revoked/expired session.

### Phase 3 — Security & Testing
- Clear/invalidate biometric credential on: toggle OFF, `401`/revoked refresh token, account switch, password reset, and (if chosen) explicit Logout.
- Unit & widget tests for `BiometricAuthService`, toggle state, login button visibility, and fallback on failure/cancellation.
- Physical device testing on `0025565BN000479` (enrollment, cancel, wrong finger, lock/unlock, session revocation via `Active Devices`, app restart).

### Phase 4 — Release (Only After Approval)
- Build optimized ARM64 release APK and verify against `https://careapi.vnvision.in/api/v1`.
