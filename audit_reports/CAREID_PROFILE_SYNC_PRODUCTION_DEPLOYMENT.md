# CareID — Profile Sync Production Deployment Report

**Date:** `2026-12-20`  
**Device:** `0025565BN000479`

| Component | Version / Status | Details |
|---|---|---|
| **Production Backend** | **UNCHANGED** | Already stores & returns `heightCm`/`weightKg` and enforces QR consent; `PROD_API_HEALTH:200` |
| **Doctor App (`com.careid.doctor`)** | **`2013 → 2014`** (**PASS**) | `CareID_Doctor_ARM64_Release.apk` (`43,550,220` bytes / `41.5 MB`), signature `[47bf44d9]` exact match, `adb install -r` Success, clean launch |
| **Patient App (`com.example.care_id_doctor_app`)** | **`12`** (**UNCHANGED**) | No Dart source changes required; already persists `heightCm`/`weightKg` & QR prefs to backend |
| **Production Data** | **PRESERVED** | Zero uninstalls, zero data cleared, zero DB mutations |
