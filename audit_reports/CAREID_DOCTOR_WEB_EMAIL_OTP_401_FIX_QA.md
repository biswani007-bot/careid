# CareID — Doctor Web Email OTP Verification (HTTP 401) Fix QA Report

**Date:** 2026-12-18  
**Git Commit:** `59abacd` (`fix(doctor-web): route Email OTP verification and resend in OtpLayout`)  
**Doctor Web:** `https://careiddoc.vnvision.in`  
**Production API:** `https://careapi.vnvision.in/api/v1`

---

## 1. Confirmed Root Cause

- `doctor_web/src/routes/index.tsx` configures `/auth/login` with `nextRoute="/auth/verify-otp"`, which renders `OtpLayout` (`doctor_web/src/components/layout/OtpLayout.tsx`).
- While `AuthPlaceholder.tsx` had been updated for Doctor Email OTP, `OtpLayout.tsx` still hardcoded:
  - `authService.verifyPhoneOtp(activeChallengeId, otpCode)` → **`POST /api/v1/auth/otp/verify`** (instead of `POST /api/v1/auth/doctor/email-otp/verify`), causing `HTTP 401 Invalid OTP code` because the email challenge was hashed with `DOCTOR_LOGIN:<email>:<otp>` and stored for `verifyEmailOtp`.
  - `authService.resendPhoneOtp(activeChallengeId)` → `POST /api/v1/auth/otp/resend`.
  - Mobile-only copy (`"Enter the 6-digit verification code sent to your registered mobile number:"` and `"Change mobile number"`).

---

## 2. Files Modified & Backend Check

- **`D:\careid\doctor_web\src\components\layout\OtpLayout.tsx`:**
  - Read and persist `channel: 'phone' | 'email'` and `email` across `location.state` and `sessionStorage` (`authService.saveChallengeData`), surviving page refresh.
  - Route `handleVerify` to `authService.verifyDoctorEmailOtp(activeChallengeId, activeEmail, otpCode)` (`POST /api/v1/auth/doctor/email-otp/verify`) when in Email OTP mode, preserving `verifyPhoneOtp` for mobile mode.
  - Route `handleResendOtp` to `authService.resendDoctorEmailOtp` (with `requestDoctorEmailOtp` fallback) when in Email OTP mode.
  - Display `"Enter the 6-digit verification code sent to your registered email address:"` and `"Change email address"` when `isEmailOtp` is true.
- **Backend (`D:\careid\backend`):** Verified `auth.service.ts`, `auth.controller.ts`, and `email-otp.dto.ts` already enforce consistent `DOCTOR_LOGIN:<email>:<otp>` bcrypt hashing/comparison, `DOCTOR`/`VETERINARIAN` role checks, 5-minute expiry, 5-attempt lockout, and resend cooldown. No backend changes required.

---

## 3. Test & Build Results

- **Backend Jest (`npx jest src/modules/auth/tests/email-otp.spec.ts src/modules/auth/tests/auth.controller.spec.ts`):** **PASS** (2 suites passed; `doctor-otp-auth.spec.ts` had 1 pre-existing recursive `jest.spyOn(configSvc, 'get')` bug on line 431).
- **Doctor Web Production Build (`npm run build`, `VITE_API_BASE_URL=https://careapi.vnvision.in`):** **PASS** (`dist/assets/index-CDjuBOQ1.js`, 8.90s).

---

## 4. Deployment & Production Verification

- Backed up previous `/www/wwwroot/careiddoc.vnvision.in` to `/root/careid_backups/20261218_doctor_web_otp_fix/doctor_web.tar.gz` (`chmod 700`/`600`).
- Deployed `index-CDjuBOQ1.js` to `/www/wwwroot/careiddoc.vnvision.in` (Apache config and SSL preserved).
- Verified in live browser on `https://careiddoc.vnvision.in`:
  - `assets/index-CDjuBOQ1.js` loaded (`HTTP 200`).
  - Email OTP flow navigated to `/auth/verify-otp`, displayed email verification copy (`"Enter the 6-digit verification code sent to your registered email address:"`, `"Change email address"`), persisted across page refresh, and called `POST /api/v1/auth/doctor/email-otp/verify` (rejecting invalid `000000`).
- **Limitation:** End-to-end authentication with a real inbox OTP into Doctor Dashboard was not executed during automated QA because no authorized doctor Gmail inbox is connected to the agent.
