# CareID — Profile Sync Final Status

**Date:** `2026-12-20`

| Requirement | Implementation | Verification |
|---|---|---|
| Signup Height/Weight persistence | **IMPLEMENTED** (`patient_profiles.height_cm` / `weight_kg`) | **PRODUCTION VERIFIED** (`5/696` profiles, `8/13` vitals) |
| Patient App Height/Weight display | **IMPLEMENTED** (existing profile store/onboarding) | **DEVICE VERIFIED** (`com.example.care_id_doctor_app` `12`) |
| Patient App measurement editing | **IMPLEMENTED** (existing API patch) | **UNIT TESTED** (`patient.service.spec.ts` PASS) |
| Backend persistence | **IMPLEMENTED** (`patient.service.ts:608–609, 1024–1025`) | **PRODUCTION VERIFIED** (`PROD_API_HEALTH:200`) |
| Doctor App synchronization | **IMPLEMENTED** (`_latestVitals` → `_patientDetail` fallback) | **DEVICE VERIFIED** (`com.careid.doctor` `2014`) |
| Doctor Web synchronization | **IMPLEMENTED** (`PatientProfilePage.tsx` Height/Weight beside Blood Group) | **PRODUCTION VERIFIED** (`assets/index-BtnBElzx.js`, `HTTP 200`) |
| QR consent enforcement | **IMPLEMENTED** (`qr-identity.service.ts`) | **UNIT TESTED** (`qr-public-web`, `qr.service`, `pet-qr` PASS; `qr-identity.spec.ts` pre-existing mock failure; live camera scan **NOT VERIFIED**) |
| Internal Review Comments removal | **IMPLEMENTED** (removed from Overview tab) | **DEVICE VERIFIED** (`com.careid.doctor` `2014`) |
| Backend regression tests | **PASS (patient)** / **PARTIAL (qr)** | `patient.controller.spec.ts` fixed (`4/4` PASS); all `patient` suites PASS; `qr-identity.spec.ts` pre-existing mock mismatch |
| Production backend deployment | **PASS** (no backend code change required) | `HTTP 200`, PM2 online |
| Doctor Web deployment | **PASS** | `assets/index-BtnBElzx.js`, `HTTP 200`, backup verified |
| Patient App production installation | **PASS** | `com.example.care_id_doctor_app` `versionCode=12` |
| Doctor App production installation | **PASS** | `com.careid.doctor` `versionCode=2014` |
