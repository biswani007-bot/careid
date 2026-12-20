# CareID — Signup Height & Weight Persistence Root Cause

**Date:** `2026-12-20`

## Confirmed Architecture & Production Evidence
- Canonical fields: `patient_profiles.height_cm` (`Float?`) and `patient_profiles.weight_kg` (`Float?`).
- Backend `patient.service.ts` persists both on update (`lines 608–609`) and returns both in profile GET (`lines 1024–1025`).
- Production PostgreSQL counts (no PHI):
  - `patient_profiles`: `696` total (`5` with `height_cm`, `5` with `weight_kg`).
  - `clinical_vitals`: `13` total (`8` with `height_cm`, `8` with `weight_kg`).
- **Root Cause on Doctor Clients:** Doctor App `patient_profile_screen.dart` only checked `_latestVitals` without falling back to `_patientDetail`, and Doctor Web `PatientProfilePage.tsx` did not map or display `heightCm` / `weightKg` at all.
- **No historical values were fabricated or bulk-backfilled.**
