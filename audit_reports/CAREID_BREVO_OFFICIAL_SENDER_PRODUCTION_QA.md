# CareID — Official Brevo Email OTP Configuration QA Report

**Date:** 2026-12-17  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**VPS:** `161.97.89.183` (`/www/wwwroot/careid/backend`, PM2 `careid-backend`)

---

## 1. New Brevo Account & Sender Verification

- **Account Auth (`GET https://api.brevo.com/v3/account`):** **HTTP 200** (`companyName: "CareID"`, `email: "admin@mycareid.com"`, `plan: free`, `credits: 297`, `relay.enabled: true`).
- **Sender Verification (`GET https://api.brevo.com/v3/senders`):** **HTTP 200** — `no-reply@mycareid.com` (`id: 2`, `name: "CareID Support"`, `active: true`).
- **Domain Authentication (`GET https://api.brevo.com/v3/senders/domains`):** **HTTP 200** — `mycareid.com` (`authenticated: true`, `verified: true`).

---

## 2. Production Configuration & IPv4 DNS Resolution Fix

1. Backed up `/www/wwwroot/careid/backend/.env` to `/root/careid_backups/20261217_pre_deploy/.env.before_official_brevo` (`chmod 600`, readable verified).
2. Updated `/www/wwwroot/careid/backend/.env` (`chmod 600`, `chown www:www`):
   - `EMAIL_PROVIDER=brevo`
   - `BREVO_API_KEY` updated (SHA-256 prefix `81fd38f850bb2c24`; previous key `6d01a47055c89875` removed)
   - `BREVO_SENDER_EMAIL=no-reply@mycareid.com`
   - `BREVO_SENDER_NAME="CareID Health Security"`
   - `ENABLE_TEST_OTP=false`
3. **IPv6 Authorised-IP Finding & Fix:** Brevo's security IP whitelist authorises the VPS IPv4 (`161.97.89.183`, `HTTP 200`) while rejecting its IPv6 (`2a02:c207:2267:3411::1`, `HTTP 401`). Added `--dns-result-order=ipv4first` to `node_args` in `/www/wwwroot/careid/ecosystem.config.cjs`, restarted `careid-backend` (`pm2 restart /www/wwwroot/careid/ecosystem.config.cjs --update-env`), and ran `pm2 save`.
4. **PM2 & Health Status:** `careid-backend` is `online` (PID `25703`), `GET https://careapi.vnvision.in/api/v1/health` → **HTTP 200** (`{"status":"ok","service":"HVAPI Backend"}`).

---

## 3. End-to-End OTP Verification

- **OTP Request (`POST /api/v1/auth/email-otp/request` for `admin@mycareid.com`, `purpose: SIGNUP`):** **HTTP 200** (`"If eligible, a 6-digit verification code has been sent to the email address."`).
- **Invalid OTP Rejection (`POST /api/v1/auth/email-otp/verify` with `otpCode: "000000"`):** **HTTP 401** (`"Invalid OTP code"`).
- **Resend (`POST /api/v1/auth/email-otp/resend`):** **HTTP 200** (`"Verification code resent to your email address."`).
- **Brevo Delivery & Sender Confirmation (`GET https://api.brevo.com/v3/smtp/statistics/events`):** **HTTP 200** — confirmed `"event": "delivered"` (and `"event": "opened"`) for `"subject": "Your CareID Verification Code"` with `"from": "no-reply@mycareid.com"` to `admin@mycareid.com`.

---

## 4. Local Configuration & Patient App

- Updated `D:\careid\backend\.env` (`EMAIL_PROVIDER=brevo`, `BREVO_SENDER_EMAIL=no-reply@mycareid.com`, `BREVO_SENDER_NAME="CareID Health Security"`, matching `D:\careid\.env` SHA-256 `81fd38f850bb2c24`). Local `.env` remains gitignored.
- Patient App on `0025565BN000479` remains configured for `https://careapi.vnvision.in/api/v1` with no UI/UX changes.

---

## 5. Remaining Notes

- If IPv6 outbound calls to Brevo are ever needed without `--dns-result-order=ipv4first`, add `2a02:c207:2267:3411::1` alongside `161.97.89.183` in Brevo's Authorised IPs (`https://app.brevo.com/security/authorised_ips`).
