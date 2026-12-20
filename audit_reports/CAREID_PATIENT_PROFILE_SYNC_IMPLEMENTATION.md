# CareID — Patient Profile Synchronization Implementation Report

**Date:** `2026-12-20`  
**Device:** `0025565BN000479`  
**Production Backend Changed:** **NO** (backend already stores & returns `heightCm`/`weightKg` and enforces QR consent server-side)

## Confirmed Findings & Fixes
1. **Production PostgreSQL audit (no PHI):**
   - `patient_profiles`: `696` rows (`5` with `height_cm`, `5` with `weight_kg`).
   - `clinical_vitals`: `13` rows (`8` with `height_cm`, `8` with `weight_kg`).
   - QR columns present: `qr_sharing_enabled`, `qr_shared_fields`, `qr_preferences_updated_at`.
2. **Doctor App ([patient_profile_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/patients/patient_profile_screen.dart)):**
   - **Height/Weight fallback fix (`_buildOtherRelevantInfoCard`):** Previously read only `_latestVitals['weightKg']` / `_latestVitals['heightCm']`; now falls back to persisted `_patientDetail?['weightKg']` / `_patientDetail?['heightCm']` returned by `patient.service.ts:1024-1025`.
   - **Internal Review Comments card removal:** Removed `_buildInternalReviewCommentsCard(context)` from the Overview tab (`line 1296`). Existing DB comments and backend endpoints remain completely untouched.
