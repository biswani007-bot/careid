# CareID — Patient Profile Synchronization Fix Summary

**Date:** `2026-12-20`

## Changes Applied
- **Doctor App (`CAREID_doctor_app/lib/features/patients/patient_profile_screen.dart`):**
  - `_buildOtherRelevantInfoCard` displays `_latestVitals` with fallback to `_patientDetail?['weightKg']` / `_patientDetail?['heightCm']` (`kg` / `cm`, else `Not recorded`).
  - Removed `_buildInternalReviewCommentsCard(context)` from Overview tab; DB & backend untouched.
  - Built & installed in place as `com.careid.doctor` **`versionCode=2014`**.
- **Doctor Web (`doctor_web/src/services/patientService.ts`, `doctor_web/src/pages/patients/PatientProfilePage.tsx`):**
  - Added `heightCm` & `weightKg` to `PatientProfile` / `PatientProfileDetail` and mapper.
  - Added **Height (`cm`)** & **Weight (`kg`)** display beside **Blood Group** (`Not recorded` when absent).
  - Deployed to `https://careiddoc.vnvision.in` (`assets/index-BtnBElzx.js`).
- **Backend Test Fix (`backend/src/modules/patient/tests/patient.controller.spec.ts`):**
  - Added missing `NearbyHospitalsService` mock provider (`../application/services/nearby-hospitals.service`).
