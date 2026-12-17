# CareID — Brevo Email OTP Authentication QA Report

**Date:** 2026-12-17  
**Priority:** P0  
**Environment:** Local Integration (`http://127.0.0.1:3001/api/v1`, PostgreSQL `careid_integration_db`, Physical Android Device `0025565BN000479`)

---

## 1. Existing Authentication Analysis & Root Cause

1. **Static `123456` OTP Usage:**
   - `docker-compose.integration.yml` previously configured `ENABLE_TEST_OTP=true` and `TEST_OTP_CODE=123456`.
   - `AuthService.getDevelopmentTestOtpCode` / `generateSecureOtp` returned `LOCAL_PATIENT_OTP_CODE` (`123456`) in local dev/docker mode because no transactional email provider was integrated for patient OTP delivery.
2. **No Email OTP Flow:**
   - Signup (`create_account_page.dart` → `mobile_number_page.dart`) and Login (`login_page.dart` → `otp_verification_page.dart`) only called phone `/auth/otp/request` and `/auth/otp/verify`.

---

## 2. Files Modified / Created

### Backend (`D:\careid\backend`)
1. `src/modules/auth/infrastructure/services/brevo-email.service.ts` *(new)*
   - Implemented `BrevoEmailService` calling `https://api.brevo.com/v3/smtp/email` with server-side `BREVO_API_KEY`, `BREVO_SENDER_EMAIL` (`no-reply@mycareid.com`), `BREVO_SENDER_NAME` (`CareID`), and a 10s request timeout (`AbortController`).
   - Implemented `buildCareIdOtpEmailContent` & `escapeHtml` with responsive CareID HTML + plain-text email templates, CareID logo (`https://careidadmin.vnvision.in/assets/CareIDlogo-C790OuH6.png`), subject `"Your CareID Verification Code"`, purpose-specific headings (`"Verify Your CareID Account"` / `"Your CareID Login Code"`), 5-minute expiry notice, and `"CareID — Your Health, Connected."` footer.
2. `src/modules/auth/presentation/dto/email-otp.dto.ts` *(new)*
   - Added `RequestEmailOtpDto`, `RequestEmailOtpResponseDto`, `VerifyEmailOtpDto` (6-digit numeric validation), and `ResendEmailOtpDto`.
3. `src/modules/auth/domain/repositories/auth.repository.interface.ts` & `src/modules/auth/infrastructure/database/auth.repository.ts`
   - Added `createUserWithEmail` and `invalidateActiveOtps`.
4. `src/modules/auth/application/use-cases/auth.service.ts`
   - Added `requestEmailOtp`, `resendEmailOtp`, and `verifyEmailOtp`.
   - Disabled `getDevelopmentTestOtpCode()` when `EMAIL_PROVIDER=brevo`.
   - Bound OTP bcrypt verifier to `${purpose}:${email}:${rawOtp}` (`SIGNUP` vs `LOGIN` isolation), 5-minute expiry, one-time use (`isVerified`), max 5 attempts lockout, 60-second resend cooldown, IP & email rate limiting, prior-OTP invalidation, and generic anti-enumeration responses.
5. `src/modules/auth/presentation/controllers/auth.controller.ts` & `src/modules/auth/auth.module.ts`
   - Exposed `POST /api/v1/auth/email-otp/request`, `POST /api/v1/auth/email-otp/verify`, and `POST /api/v1/auth/email-otp/resend`.
6. `src/modules/auth/tests/email-otp.spec.ts` *(new)*
   - Added unit tests covering all 12 security & functional requirements.
7. `docker-compose.integration.yml` & `.env` *(gitignored)*
   - Set `ENABLE_TEST_OTP=false`, removed `TEST_OTP_CODE=123456`, and wired `EMAIL_PROVIDER=brevo`, `BREVO_API_KEY`, `BREVO_SENDER_EMAIL`, `BREVO_SENDER_NAME`.

### Patient App (`D:\careid\CAREID_patient_app`)
1. `lib/features/auth/data/auth_service.dart`
   - Added `maskEmail`, `requestEmailOtp`, `resendEmailOtp`, and `verifyEmailOtp`.
2. `lib/features/auth/presentation/pages/create_account_page.dart`
   - Switched signup OTP request to `AuthService.instance.requestEmailOtp(email: email, purpose: 'SIGNUP', phone: fullPhone)`.
3. `lib/features/auth/presentation/pages/mobile_number_page.dart`
   - Updated to display masked email, 5-minute expiration notice, 60-second resend cooldown calling `resendEmailOtp`, and verification via `verifyEmailOtp`.
4. `lib/features/auth/presentation/pages/login_page.dart` & `lib/features/auth/presentation/pages/otp_verification_page.dart`
   - Updated Login to accept registered email address (`requestEmailOtp(purpose: 'LOGIN')`) and `OtpVerificationPage` to display masked email, 5-minute expiry, 60s resend cooldown, and verify via `verifyEmailOtp`.
5. `test/email_otp_auth_test.dart` *(new)*
   - Added unit & widget tests for `maskEmail`, `LoginPage`, and `OtpVerificationPage`.

---

## 3. Environment Variables Required

```env
EMAIL_PROVIDER=brevo
BREVO_API_KEY=<redacted>
BREVO_SENDER_EMAIL=no-reply@mycareid.com
BREVO_SENDER_NAME=CareID
```

---

## 4. Test & Verification Results

| Check | Result |
|---|---|
| Backend Jest (`src/modules/auth/tests/email-otp.spec.ts`) | **PASS** (1 suite, 4/4 passed — covers HTML/text template, escaping, CSPRNG OTP, static `123456` rejection, purpose binding, replay block, expiry, 5-attempt lockout, 60s cooldown, rate limiting, enumeration protection, Brevo 503 error propagation) |
| Patient App Static Analysis (`flutter analyze`) | **PASS** (0 errors) |
| Patient App Widget Tests (`test/email_otp_auth_test.dart`) | **PASS** (3/3 passed) |
| Backend Container Rebuild (`docker compose ... up -d --build --no-deps backend`) | **PASS** (Exit 0) |
| Patient App APK Build & Device Install (`0025565BN000479`) | **PASS** (`02_patient_login_email_otp.png` verified) |
| Live Brevo Sender & Delivery Check (`GET https://api.brevo.com/v3/senders` & `POST /auth/email-otp/request`) | **BLOCKED (401 Unauthorized from Brevo API)** |

---

## 5. Remaining Blocker (External Brevo API Key)

- Live Brevo API verification (`GET https://api.brevo.com/v3/senders`) returned **HTTP `401`** (`Unauthorized`), and `POST /api/v1/auth/email-otp/request` properly failed closed with **HTTP `503`** (`Unable to deliver verification email at this time`) without falling back to `123456` or exposing credentials.
- **Action Required:** Provide a valid, active Brevo API key in `D:\careid\.env` (`BREVO_API_KEY`) and confirm `no-reply@mycareid.com` is verified in Brevo to complete live inbox delivery & end-to-end OTP entry verification.

---

## 6. Evidence Artifacts

- `D:\careid\audit_reports\evidence\brevo_email_otp\email_template_preview.html`
- `D:\careid\audit_reports\evidence\brevo_email_otp\01_patient_welcome.png`
- `D:\careid\audit_reports\evidence\brevo_email_otp\02_patient_login_email_otp.png`
