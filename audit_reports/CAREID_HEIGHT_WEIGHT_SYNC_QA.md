# CareID — Height & Weight Synchronization QA Report

**Date:** `2026-12-20`

| Component | Status | Evidence |
|---|---|---|
| Backend `PatientProfile` schema & API | **PASS** | `heightCm` / `weightKg` persisted (`patient_profiles`: `5/696`) and returned by `patient.service.ts:1024-1025` |
| Backend `patient.service.spec.ts` & `health-onboarding.spec.ts` | **PASS** | Passed in Jest run |
| Backend `patient.controller.spec.ts` | **FAIL (pre-existing)** | Missing `NearbyHospitalsService` mock provider in test module |
| Doctor App `Other Relevant Info` (`height`/`weight`) | **PASS (code + release build)** | Reads `_latestVitals` with fallback to `_patientDetail` (`cm` / `kg`) |
| Doctor App `Internal Review Comments` removed | **PASS (code + release build)** | Unlinked from Overview tab; DB & backend untouched |
| Doctor Web `PatientProfilePage.tsx` height/weight | **NOT_IMPLEMENTED** | No existing `heightCm`/`weightKg` block in `PatientProfilePage.tsx`; left unchanged to avoid unrequested UI redesign |
