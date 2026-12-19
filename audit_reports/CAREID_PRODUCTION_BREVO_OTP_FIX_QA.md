# CareID — Production Brevo Email OTP Fix QA Report

**Date:** 2026-12-17  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**VPS:** `161.97.89.183` (`/www/wwwroot/careid/backend`, PM2 `careid-backend`)

---

## 1. Root Cause

Production backend logs (`/www/wwwlogs/careid-backend-out.log`) showed:
```json
{"level":40,"context":"BrevoEmailService","msg":"EMAIL_PROVIDER is 'unset'; skipping external Brevo email dispatch."}
```
`BrevoEmailService` (`src/modules/auth/infrastructure/services/brevo-email.service.ts`) requires `EMAIL_PROVIDER=brevo` before calling `https://api.brevo.com/v3/smtp/email`. While `/www/wwwroot/careid/backend/.env` already had a valid `BREVO_API_KEY`, `BREVO_SENDER_EMAIL=pabani.visital@gmail.com`, and `BREVO_SENDER_NAME="CareID Health Security"`, **`EMAIL_PROVIDER` was missing** from the production `.env`, causing all email OTP dispatches to be silently skipped.

---

## 2. Local vs Production Configuration (Non-Secret)

| Variable | Local (`D:\careid\.env`) | Production (`/www/wwwroot/careid/backend/.env` before fix) | Production (after fix) |
|---|---|---|---|
| `EMAIL_PROVIDER` | `brevo` | *(unset)* | `brevo` |
| `BREVO_API_KEY` | Configured (SHA-256 `81fd38f850bb2c24`) | Configured (SHA-256 `6d01a47055c89875`, len 89) | Unchanged (SHA-256 `6d01a47055c89875`) |
| `BREVO_SENDER_EMAIL` | `no-reply@mycareid.com` | `pabani.visital@gmail.com` (verified sender on prod Brevo account) | `pabani.visital@gmail.com` |
| `BREVO_SENDER_NAME` | `CareID` | `"CareID Health Security"` | `"CareID Health Security"` |
| `ENABLE_TEST_OTP` | *(varies locally)* | `false` | `false` |

---

## 3. Brevo Connectivity & Sender Verification

- `GET https://api.brevo.com/v3/account` from VPS → **HTTP 200** (account active, 300 send credits).
- `GET https://api.brevo.com/v3/senders` from VPS → **HTTP 200** (`pabani.visital@gmail.com` is an active verified sender on this Brevo account).

---

## 4. Changes Made & PM2 Restart

1. Backed up `/www/wwwroot/careid/backend/.env` to `/root/careid_backups/20261217_pre_deploy/.env.before_brevo_fix` (`chmod 600`).
2. Appended `EMAIL_PROVIDER=brevo` to `/www/wwwroot/careid/backend/.env` without modifying any secrets, database, or source code.
3. Restarted only `careid-backend`: `pm2 restart careid-backend --update-env` → `online` (PID `24495`).
4. Health check `GET https://careapi.vnvision.in/api/v1/health` → **HTTP 200** (`{"status":"ok","service":"HVAPI Backend"}`).

---

## 5. End-to-End OTP Verification Results

- **OTP Request (`POST /api/v1/auth/email-otp/request` for `pabani.visital@gmail.com`, `purpose: SIGNUP`):**
  - **HTTP 200**: `{"success":true,"data":{"challengeId":"...","message":"If eligible, a 6-digit verification code has been sent to the email address."}}`
- **Resend (`POST /api/v1/auth/email-otp/resend`):**
  - **HTTP 200**: `{"success":true,"data":{"challengeId":"30f43a97-5d6c-4110-9bb8-e0bce5925716","message":"Verification code resent to your email address."}}`
- **Brevo Delivery Confirmation (`GET https://api.brevo.com/v3/smtp/statistics/events`):**
  - **HTTP 200**: Confirmed `"event": "delivered"` for `"subject": "Your CareID Verification Code"` to `pabani.visital@gmail.com` (`messageId: <202612171246.85197683651@smtp-relay.mailin.fr>` and `<202612171246.55371562753@smtp-relay.mailin.fr>`).
- **Invalid OTP Rejection (`POST /api/v1/auth/email-otp/verify` with `otpCode: "000000"`):**
  - **HTTP 401**: `{"success":false,"statusCode":401,"error":"UnauthorizedException","message":"Invalid OTP code"}`.
- **Patient App Verification:**
  - Verified on `0025565BN000479` (`logcat`): `[ApiConstants] Effective baseUrl=https://careapi.vnvision.in/api/v1 (isUsingLocalBackend=false)`.

---

## 6. Remaining Notes

- Production `BREVO_SENDER_EMAIL` remains `pabani.visital@gmail.com` because that is the verified sender registered on the production Brevo API key (`no-reply@mycareid.com` is not listed as a verified sender on this Brevo account). If `no-reply@mycareid.com` is desired in production, verify the `mycareid.com` domain/sender in the production Brevo account before updating `BREVO_SENDER_EMAIL`.
