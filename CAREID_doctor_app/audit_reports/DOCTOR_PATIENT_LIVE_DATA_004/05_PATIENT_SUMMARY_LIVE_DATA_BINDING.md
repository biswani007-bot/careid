# 05 — PATIENT SUMMARY LIVE CLINICAL DATA BINDING

**TASK ID:** CAREID-DOCTOR-PATIENT-LIVE-DATA-004  
**DATE:** 2026-11-30  
**TARGET SCREEN:** `PatientSummaryScreen` (`lib/features/patients/patient_summary_screen.dart`)

---

## 1. Verified Live Bindings for Patient `Biswa Patient` (`3896bc97-bd3b-40ae-80c1-0cc0455ca3a4`)

| Field | Previous Hardcoded Fallback | Live Integration Data | Endpoint Source |
|---|---|---|---|
| **Patient Name** | Eleanor Thompson | Biswa Patient | `GET /doctors/patients/:id` |
| **CareID / Patient #** | 8829-4410-X | +16505550004 / PT-CAREID-2026-0004 | `GET /doctors/patients/:id` |
| **Blood Group** | B+ Positive | B_POSITIVE Positive | `GET /doctors/patients/:id` |
| **Known Allergies** | `Penicillin`, `Latex`, `Peanuts` | `Penicillin`, `Peanuts` | `GET /doctors/patients/:id` |
| **Chronic Conditions**| `Hypertension`, `Type 2 Diabetes` | `Hypertension (Mild)` | `GET /doctors/patients/:id` |
| **Insurance Status** | Premium Global Care | Aetna Health Network | `GET /patients/:id/insurance-cards` |
| **Primary Physician** | Dr. Sarah Jenkins | Dr. doctor test (Authenticated Doctor) | `SessionService` & API |
| **Emergency Contact** | Mark Thompson (Husband) • +1 (555) 092-4412 | Jane Doe (Spouse) • +16505550099 | `emergencyContact` payload |
| **Current Medications**| Lisinopril 10mg, Metformin 500mg | CR08-Pause-QA 10mg, CR08-QA-Drug 20mg BID | `GET /doctors/patients/:id/prescriptions` |
| **Recent Vitals: BP** | 120/80 | 122/78 | `GET /doctors/patients/:id/vitals` |
| **Recent Vitals: HR** | 72 bpm | 68 bpm | `GET /doctors/patients/:id/vitals` |
| **Recent Vitals: SpO2**| 98% | 98% | `GET /doctors/patients/:id/vitals` |
| **Recent Vitals: Temp**| 98.6°F | 97.9°F (36.6°C converted) | `GET /doctors/patients/:id/vitals` |
