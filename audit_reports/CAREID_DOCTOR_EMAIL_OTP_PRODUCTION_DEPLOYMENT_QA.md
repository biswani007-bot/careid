# CareID — Doctor Email OTP Login Production Deployment & QA Report

**Date:** 2026-12-17  
**Git Commit Deployed:** `22e9849` (`feat(auth): implement Doctor Email OTP login via Brevo`)  
**Git Branches Updated:** `origin/main`, `visital/production`  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Production Doctor Web:** `https://careiddoc.vnvision.in`

---

## 1. Files Modified

### Backend (`D:\careid\backend`)
- `src/modules/auth/infrastructure/services/brevo-email.service.ts`: Added `'DOCTOR_LOGIN'` to `EmailOtpPurpose` (`Your CareID Doctor Login Code` heading).
- `src/modules/auth/presentation/dto/email-otp.dto.ts`: Extended `purpose` enum to `['SIGNUP', 'LOGIN', 'DOCTOR_LOGIN']`.
- `src/modules/auth/application/use-cases/auth.service.ts`:
  - `requestEmailOtp`: Enforced `DOCTOR` / `VETERINARIAN` role requirement for `DOCTOR_LOGIN` without account creation or registration enumeration (generic 200 response for unknown/non-doctor/inactive emails; blocks `ADMIN`/`SUPER_ADMIN`).
  - `resendEmailOtp`: Enforced `DOCTOR` / `VETERINARIAN` role check for `DOCTOR_LOGIN` and preserved 60s cooldown + max 3 resends.
  - `verifyEmailOtp`: Enforced `DOCTOR_LOGIN` purpose isolation in bcrypt hash (`DOCTOR_LOGIN:<email>:<otp>`), `DOCTOR` / `VETERINARIAN` role enforcement, 5-attempt lockout, 5-minute expiration, one-time consumption, and skipped Patient auto-verification for `DOCTOR_LOGIN`.
- `src/modules/auth/presentation/controllers/auth.controller.ts`: Added `POST /api/v1/auth/doctor/email-otp/request`, `POST /api/v1/auth/doctor/email-otp/verify`, and `POST /api/v1/auth/doctor/email-otp/resend`.

### Doctor Web (`D:\careid\doctor_web`)
- `src/services/authService.ts`: Added `requestDoctorEmailOtp`, `verifyDoctorEmailOtp`, `resendDoctorEmailOtp`, `maskEmailAddress`, and `channel?: 'phone' | 'email'` challenge tracking.
- `src/pages/auth/AuthPlaceholder.tsx`: Updated **Login with Email** to default to Email OTP (`Registered Email → Send OTP → /auth/otp → Verify → Dashboard`) with resend cooldown, error/expiration handling, duplicate-submit lock, and optional password login toggle.

### Doctor Android App (`D:\careid\CAREID_doctor_app`)
- `lib/core/constants/api_constants.dart`: Added `doctorEmailOtpRequest`, `doctorEmailOtpVerify`, `doctorEmailOtpResend`.
- `lib/data/services/careid_api_services.dart`: Added `requestDoctorEmailOtp`, `verifyDoctorEmailOtp`, and `resendDoctorEmailOtp` using existing `SessionService` token/profile persistence.
- `lib/features/auth/doctor_login_screen.dart`: Added **Login with Email** toggle (`Registered Clinical Email Address` + `Send OTP`) preserving CareID UI/UX.
- `lib/features/auth/otp_verification_screen.dart`: Added `channel == 'email'` routing for `_verifyOtp` and `_resendOtp` while preserving existing doctor verification status checks (`PENDING`, `SUSPENDED`, `REJECTED`).

---

## 2. Deployment & Build Results

| Target | Result | Details |
|---|---|---|
| **Backend (`/www/wwwroot/careid/backend`)** | **PASS** | Backed up to `/root/careid_backups/20261217_doctor_otp_deploy/backend_auth_and_dist.tar.gz` (`chmod 700`/`600`); `nest build` succeeded; `careid-backend` restarted via PM2 (`online`, PID `11703`); `.env`, Brevo config (`CareID Health Security <no-reply@mycareid.com>`), and `--dns-result-order=ipv4first` preserved. |
| **Doctor Web (`/www/wwwroot/careiddoc.vnvision.in`)** | **PASS** | Backed up to `/root/careid_backups/20261217_doctor_otp_deploy/doctor_web.tar.gz`; `tsc -b && vite build` (`VITE_API_BASE_URL=https://careapi.vnvision.in`) deployed `assets/index-D0NbBg5_.js`. |
| **Doctor Android APK (`CAREID_doctor_app`)** | **PASS** | `flutter analyze` (4 auth files): 0 errors; `flutter build apk --release --dart-define=USE_LOCAL_BACKEND=false` built `D:\careid\CAREID_doctor_app\build\app\outputs\flutter-apk\app-release.apk` (101.8 MB), package `com.careid.doctor`, signed with `CN=CareID Doctor, OU=Mobile, O=CareID, L=Bengaluru, ST=KA, C=IN` (SHA-256 `e70d81149dd8dd0a18febb381a3f0624135c7152f77d47773a89ce1d5d130dc2`). |

---

## 3. Production Verification

- `GET https://careapi.vnvision.in/api/v1/health` → **HTTP 200** (`{"status":"ok","service":"HVAPI Backend"}`).
- `POST https://careapi.vnvision.in/api/v1/auth/doctor/email-otp/request` (unknown email) → **HTTP 200** generic message (`"If eligible, a 6-digit verification code has been sent to the email address."`), no user enumeration.
- `POST https://careapi.vnvision.in/api/v1/auth/doctor/email-otp/verify` (`000000`) → **HTTP 400** (`Invalid OTP challenge session`).
- `https://careiddoc.vnvision.in/` → Serves `index-D0NbBg5_.js`, verified in live browser.

---

## 4. Remaining Notes

- Live Brevo OTP delivery from `no-reply@mycareid.com` via `careid-backend` was previously verified end-to-end; live doctor-role email login was not executed against a real doctor's inbox to avoid sending unsolicited OTPs or modifying clinical records.
- Doctor release APK (`app-release.apk`) was not installed onto `0025565BN000479` (no uninstall/data clear performed).
