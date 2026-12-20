# CareID — Full Production Redeployment Report

**Date:** `2026-12-20` (`2026-12-19T23:58+05:30`)  
**Production VPS:** `161.97.89.183` (`vmi2673411`)  
**Overall Platform Status:** **PASS (Backend, Admin Web, Doctor Web Deployed & Verified; Isolated Prod-API Android Release APKs Built & Installed; Production Android Packages Untouched)**

## 1. Component Summary

| Component | Production URL / Package | Bundle / Build | Backup | Status |
|---|---|---|---|---|
| **NestJS Backend** | `https://careapi.vnvision.in/api/v1` | PM2 `careid-backend` (`pid 263298`, Node `22.18.0`) | `careid_backend_pre_smartqueue_gemini_20261219_232525.tar.gz` (`2.5M`) + DB dump (`6.0M`, `TOC_LINES=1188`) | **PASS** |
| **Admin Web** | `https://careidadmin.vnvision.in` | `assets/index-BUxH-F8D.js` | `admin_web_pre_20261219_235701.tar.gz` (`16M`) | **PASS** |
| **Doctor Web** | `https://careiddoc.vnvision.in` | `assets/index-MpVbMgS7.js` | `doctor_web_pre_20261219_235701.tar.gz` (`6.9M`) | **PASS** |
| **Doctor Flutter App (Isolated Prod-API)** | `com.careid.doctor.localtest` (`versionCode=1`) | `careid_doctor_prodapi_isolated_release.apk` (`41.5 MB`) | Prod pkg `com.careid.doctor` (`2011`) untouched | **PASS** |
| **Patient Flutter App (Isolated Prod-API)** | `com.careid.patient.localtest` (`versionCode=1`) | `careid_patient_prodapi_isolated_release.apk` (`51.7 MB`) | Prod pkg `com.example.care_id_doctor_app` (`11`) untouched | **PASS** |

## 2. Database & Safety
- Applied additive migrations: `20261219200000_add_smartqueue_autonomous_policy`, `20261219230000_add_gemini_prediction_lifecycle`.
- Row counts preserved identically: `appointments=117`, `generated_slots=445` (`445/445` `MANUAL`), `medical_records=258`, `device_tokens=2`, `queue_audit_events=6`.
- Gemini lifecycle active mode: `DETERMINISTIC_BASELINE` / `GEMINI_READY_AWAITING_VALIDATION_DATA` (`workerHealthy: true`, `apiKeyConfigured: true`, `modelConfigured: "gemini-3.5-flash-lite"`, zero secrets exposed).
