# CareID — Production Profile Sync Deployment

**Date:** `2026-12-20`

| Component | Version / Bundle | Status | Backup |
|---|---|---|---|
| **Backend API** (`careapi.vnvision.in`) | Unchanged (already returns `heightCm`/`weightKg` & enforces QR consent) | **PRODUCTION VERIFIED** (`HTTP 200`) | Existing backups in `/www/wwwroot/careid/backups/` |
| **Doctor Web** (`careiddoc.vnvision.in`) | `assets/index-BtnBElzx.js` | **PRODUCTION VERIFIED** (`HTTP 200`) | `doctor_web_pre_smartqueue_20261220_015857.tar.gz` (`6.9M`, SHA-256 `40ec74db5247d4ba659f6cd873e49fb5fe846aa40bb86a604a3a5aae7d4fc389`) |
| **Doctor App** (`com.careid.doctor`) | `versionCode=2014` (`41.5 MB`) | **DEVICE VERIFIED** (`adb install -r`) | Signature `[47bf44d9]` matched, data preserved |
| **Patient App** (`com.example.care_id_doctor_app`) | `versionCode=12` (`51.7 MB`) | **DEVICE VERIFIED** (unchanged Dart) | Signature `[aeff44f]` matched, data preserved |
