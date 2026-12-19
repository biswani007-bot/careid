# CareID — Production Deployment Report

**Date:** 2026-12-17  
**Git Commit Deployed:** `7066012` (`Merge remote-tracking branch 'visital/main'`)  
**Git Branches Updated:**
- `origin/main` (`https://github.com/biswani007-bot/careid.git`)
- `visital/production` (`https://github.com/Visital-Projects/careid.git`)

---

## 1. Server Environment Summary

- **Host:** `161.97.89.183` (Ubuntu, Linux `6.8.0-155-generic x86_64`)
- **Node.js / npm / PM2:** `v22.18.0` / `11.6.2` / `6.0.8`
- **Database:** PostgreSQL 18.0 (`/www/server/pgsql/bin/postgres`, `127.0.0.1:5432`, database `careid`)
- **Public Web Server:** aaPanel Apache `httpd` (`/www/server/apache`) on ports `80` and `443` (note: Nginx is not installed as the public web server on this VPS; Apache serves all vhosts including `careapi.vnvision.in`, `careiddoc.vnvision.in`, and `careidadmin.vnvision.in`; no Docker installed or used).
- **Disk / Memory:** 67G available on `/`, 3773 MB available RAM.

---

## 2. Pre-Deployment Backup & Rollback Location

Stored outside public web directories with `umask 077` (`chmod 700` / `600`) at:

`/root/careid_backups/20261217_pre_deploy`

Contents:
- `backend.tar.gz` (61M)
- `doctor_web.tar.gz` (6.9M)
- `admin_web.tar.gz` (18M)
- `careid_db.dump` (5.7M, PostgreSQL 18 custom-format dump via `/www/server/pgsql/bin/pg_dump`)
- `careid_secrets.tar.gz` (4.0K)
- `pm2_configs.tar.gz` (4.1K)
- `vhost_configs.tar.gz` (3.0K)

Fast application rollback directory on server: `/www/wwwroot/careid/backend_prev_20261217`.

### Rollback Procedure
1. `pm2 stop careid-backend`
2. Swap `/www/wwwroot/careid/backend` back to `/www/wwwroot/careid/backend_prev_20261217` (or restore `backend.tar.gz`, `doctor_web.tar.gz`, `admin_web.tar.gz` from `/root/careid_backups/20261217_pre_deploy`).
3. `pm2 start /www/wwwroot/careid/ecosystem.config.cjs && pm2 save` (or restore previous startup process).
4. Do not overwrite newer production database writes without a separately reviewed database recovery plan.

---

## 3. Build & Deployment Results

| Component | Target Path / Domain | Build / Deploy Result |
|---|---|---|
| **Backend (NestJS)** | `/www/wwwroot/careid/backend` (`https://careapi.vnvision.in`) | `npm ci`, `npx prisma generate` (v7.10.1), `npm run build` (`nest build`) succeeded; existing `.env`, `secrets/`, `data/`, `.htaccess`, `.well-known/` preserved. |
| **Doctor Web (Vite SPA)** | `/www/wwwroot/careiddoc.vnvision.in` (`https://careiddoc.vnvision.in`) | `tsc -b && vite build` (`VITE_API_BASE_URL=https://careapi.vnvision.in`) succeeded in 10.71s; deployed preserving `.htaccess`, `.user.ini`, `.well-known/`. |
| **Admin Web (Vite SPA)** | `/www/wwwroot/careidadmin.vnvision.in` (`https://careidadmin.vnvision.in/auth/login`) | `tsc -b && vite build` (`VITE_API_BASE_URL=https://careapi.vnvision.in`) succeeded in 2.59s; deployed preserving `.htaccess`, `.user.ini`, `.well-known/`, `api/`, `attachments/`. |

---

## 4. Database Migration Status

- Resolved pre-existing `P3009` / already-present tables (`20261204120000_rx10_procedure_link_and_consent_evidence`, `20261204181500_direct_report_uploads`) via `prisma migrate resolve --applied`.
- Applied 9 pending additive migrations via `npx prisma migrate deploy`:
  - `20261204232000_device_tokens`
  - `20261206103000_medical_record_pet_id`
  - `20261206133000_insurance_policy_member_name`
  - `20261207001000_financing_agreements`
  - `20261214150000_vet_consultation_immunization_links`
  - `20261214173000_multi_emergency_contacts`
  - `20261214200000_patient_onboarding_health_fields`
  - `20261214233000_user_account_verification`
  - `20261215120000_doctor_ratings`
- Added missing additive schema columns/enum values identified by `prisma migrate diff` (not present in historical migrations): `QrEntityType.PET_IDENTITY`, `family_consents.permissions`, `family_consents.temporary_duration_days`, `qr_codes.pet_id` (+ index/FK), `users.avatar_key`, `users.avatar_url`.
- Verified production clinical counts intact: `users: 874`, `patients: 692`, `doctors: 83`, `records: 236`.

---

## 5. PM2, Web Server & Live HTTPS Verification

- **PM2 Process (`careid-backend`):** `online` via `/www/wwwroot/careid/ecosystem.config.cjs`, bound to `127.0.0.1:7986`, `pm2 save` completed, `pm2-root` systemd service `enabled`. Unrelated PM2 apps (`dmpsweb`, `easyfr8-api`) untouched.
- **Web Server Validation:** `/www/server/apache/bin/apachectl -t` -> `Syntax OK`.
- **HTTPS Health & Routing Checks:**
  - `https://careapi.vnvision.in/api/v1/health` -> `HTTP 200` (`{"status":"ok","service":"HVAPI Backend"}`)
  - `https://careiddoc.vnvision.in/` -> `HTTP 200`
  - `https://careidadmin.vnvision.in/auth/login` -> `HTTP 200`
  - `https://careapi.vnvision.in/.env` -> `HTTP 404` (blocked)

---

## 6. Remaining Notes / Observations

1. **Apache vs Nginx on VPS:** Although `/www/server/panel/vhost/nginx/*care*` templates exist on the server, aaPanel is actively running Apache (`httpd`) on ports `80`/`443` for all ~50 hosted sites. Apache vhosts (`node_careid.conf`, `careiddoc.vnvision.in.conf`, `careidadmin.vnvision.in.conf`) and `.htaccess` SPA rewrites were preserved and validated.
2. **GitHub Account Linking:** `origin` (`https://github.com/biswani007-bot/careid.git`) and `visital` (`https://github.com/Visital-Projects/careid.git`) are both configured and pushed to `7066012`. Antigravity UI account sign-in (`biswani007-bot`) cannot be performed interactively by the agent without user credentials/OAuth in the IDE.
