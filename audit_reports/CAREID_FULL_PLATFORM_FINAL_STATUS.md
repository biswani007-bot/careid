# CareID — Full Platform Final Status

**Date:** `2026-12-20`

| Component | Deployment | Health / Launch | Remaining Boundary |
|---|---|---|---|
| **Backend API** (`careapi.vnvision.in`) | **PASS** | **PASS** (`HTTP 200`, PM2 online `pid 263298`, Gemini worker healthy) | Real DB has `0` valid `consultation_start_at`/`consultation_end_at` samples → stays in `DETERMINISTIC_BASELINE` |
| **Admin Web** (`careidadmin.vnvision.in`) | **PASS** | **PASS** (`HTTP 200`, `index-BUxH-F8D.js`, 0 console errors) | Authenticated dashboard session `NOT_TESTED` |
| **Doctor Web** (`careiddoc.vnvision.in`) | **PASS** | **PASS** (`HTTP 200`, `index-MpVbMgS7.js`, 0 console errors) | Authenticated schedule/queue session `NOT_TESTED` |
| **Doctor App** (`com.careid.doctor.localtest`) | **PASS** | **PASS** (`41.5 MB` release, prod API, launched cleanly) | Old prod `com.careid.doctor` (`2011`) kept untouched; FCM disabled on isolated package |
| **Patient App** (`com.careid.patient.localtest`) | **PASS** | **PASS** (`51.7 MB` release, prod API, launched cleanly) | Old prod `com.example.care_id_doctor_app` (`11`) kept untouched; FCM disabled on isolated package |
| **Database & Clinical Records** | **PASS** | **PASS** (`appointments=117`, `generated_slots=445`, `medical_records=258`, `device_tokens=2`, `queue_audit_events=6`) | Zero data deleted or altered |

### Rollback Locations (`/www/wwwroot/careid/backups/`)
- DB: `careid_prod_pre_smartqueue_gemini_20261219_232525.dump` (`6.0M`)
- Backend: `careid_backend_pre_smartqueue_gemini_20261219_232525.tar.gz` (`2.5M`)
- Admin Web: `admin_web_pre_20261219_235701.tar.gz` (`16M`)
- Doctor Web: `doctor_web_pre_20261219_235701.tar.gz` (`6.9M`)
