# CareID — Production Records Management Fixes Deployment & QA Report

**Deployment Timestamp:** 2026-12-18 14:22 IST (`2026-12-18T08:52:28Z`)  
**Production VPS:** `161.97.89.183` (`/www/wwwroot/careid/backend`, PM2 `careid-backend`)  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Target Android Device:** `0025565BN000479` (`com.example.care_id_doctor_app`)

---

## 1. Pre-Deployment Safety & Backup Verification

- **Disk Space:** `66G` available (`55%` used on `/`).
- **PostgreSQL Backup Verification:** Verified existing database backup artifacts under `/www/backup/careid-db/` (`CareID_PostgreSQL_aaPanel_Schema.sql`, `CareID_PostgreSQL_aaPanel_Schema.zip`, `CareID_PostgreSQL_Import_Guide.md`).
- **Schema Migration Check:** Confirmed **no** `prisma/schema.prisma` changes or destructive database migrations were required.
- **Production Backend Backup Created:** Timestamped backup of pre-deployment `src/` and `dist/` created on VPS at:
  - `/www/backup/careid_records_fix_20261218/src`
  - `/www/backup/careid_records_fix_20261218/dist`
- **Previous Production File SHA-256 Hashes (Recorded Prior to Transfer):**
  - `medical-record.repository.ts`: `ce60458e6ef64e196a154c9e21bea2a51667397a3a87d11c6c3392340cd7e2cf`
  - `ocr.repository.interface.ts`: `c6a0769f277959940ca2df1835a1c7cbab2c27552186adb051e51afab0ee38a1`
  - `ocr.repository.ts`: `8bed612fc61766d8527db6b07195e79956941e41352219666dc765c25cfbff11`
  - `ocr.service.ts`: `c01fd24acdb1c0b53804def81b8f777bd0ceb284a551d55cba650a7f5bb1a99c`
  - `ocr.controller.ts`: `5af762fb47ea63f0008114fa4c7adf6f3c2f685151452603df2745ea923c59d0`

---

## 2. Deployed Files (Approved Scope Only)

Transferred via `scp` to `/www/wwwroot/careid/backend/`:
1. `src/modules/medical-record/infrastructure/database/medical-record.repository.ts`
2. `src/modules/ocr/domain/repositories/ocr.repository.interface.ts`
3. `src/modules/ocr/infrastructure/database/ocr.repository.ts`
4. `src/modules/ocr/application/use-cases/ocr.service.ts`
5. `src/modules/ocr/presentation/controllers/ocr.controller.ts`

Unchanged: OTP authentication, email delivery, doctor registration, clinical consent, OCR extraction engine/prompts, and unrelated PM2 processes (`dmpsweb`, `easyfr8-api`).

---

## 3. Backend Build, PM2 Restart & Production API Verification

- **Production Build:** `npm run build` (`nest build`) exited with code `0`.
- **PM2 Restart:** `pm2 restart careid-backend` succeeded (`pid 87041`, `status: online`, `mem: 151.5mb`, restarts: `4`). `dmpsweb` and `easyfr8-api` remained untouched (`uptime: 14h` and `16h`).
- **PM2 Logs:** No startup or runtime errors in `careid-backend-err.log` or `careid-backend-out.log`.
- **Production Endpoint Checks (`https://careapi.vnvision.in/api/v1`):**
  - `GET /health` → `200 OK` (`{"status":"ok","service":"HVAPI Backend"}`)
  - `DELETE /ocr/jobs/00000000-0000-0000-0000-000000000000` (unauthenticated) → `401` (changed from pre-deployment `404 Cannot DELETE`, confirming the new route is registered and auth-protected)
  - `POST /auth/otp/request` (`{}`) → `400` (Mobile OTP route active)
  - `POST /auth/email-otp/request` (`{}`) → `400` (Email OTP route active)
  - `POST /auth/doctor/email-otp/request` (`{}`) → `400` (Doctor Email OTP route active)

---

## 4. Patient App Production Release APK & Device Installation

- **Build Command:** `flutter build apk --release --target-platform android-arm64 --dart-define=USE_LOCAL_BACKEND=false` (`168.3s`, `51.5MB`)
- **APK Path:** `D:\careid\release_builds\patient_app\CareID_Patient_ARM64_Release.apk`
- **APK Size:** `53,955,549` bytes
- **APK SHA-256:** `D5E8821EE6B123E4F03526572045643C2BFC645633446A6673379E4BC5678442`
- **ARM64 & API Verification:** `HAS_ARM64_LIBAPP=True`, `HAS_PROD_API=True` (`https://careapi.vnvision.in/api/v1`), `HAS_LOCAL_API=False`
- **Device Installation (`0025565BN000479`):** `adb -s 0025565BN000479 install -r` → `Performing Streamed Install` / `Success` (app data preserved; existing signing certificate matched).
- **App Launch:** Launched `com.example.care_id_doctor_app/.MainActivity` → `mCurrentFocus=Window{d34af18 u0 com.example.care_id_doctor_app/com.example.care_id_doctor_app.MainActivity}`; screenshot saved to `D:\careid\audit_reports\patient_prod_deploy_launch.png` (`5,588,382` bytes).

---

## 5. Remaining Verification Limitations & Rollback Procedure

- **Remaining Limitations:** Interactive authenticated Patient App UI walkthrough (OTP login, deleting a live record, verifying status badges hidden and counts updated on device) awaits manual Patient OTP sign-in on `0025565BN000479` (no real production clinical records were deleted during automated QA).
- **Rollback Procedure (if ever needed):**
  1. Restore `/www/backup/careid_records_fix_20261218/src` and `/www/backup/careid_records_fix_20261218/dist` into `/www/wwwroot/careid/backend/`.
  2. Run `pm2 restart careid-backend`.
  3. Verify `https://careapi.vnvision.in/api/v1/health` returns `200 OK`.
