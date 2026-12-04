# 08 — CLINICAL DATA INTEGRITY & HONEST EMPTY STATES

**TASK ID:** CAREID-DOCTOR-PATIENT-LIVE-DATA-004  
**DATE:** 2026-11-30  
**PRD REQUIREMENT:** Never fabricate clinical data; always preserve medical accuracy.

---

## 1. Compliance Matrix

| Data Field | Handling When Present | Handling When Absent (Empty State) | Hardcoded Fallback Present? |
|---|---|---|---|
| **Allergies** | Render warning chips with icon mapping | Hide warning section or display `"No known allergies recorded"` | **NO** |
| **Vitals (BP, HR, Temp, SpO2)** | Render measured values with standard units | Render `"Not recorded"` / `"--"` | **NO** |
| **Prescriptions / Medications** | Render active drug, dosage, frequency | Render `"No active prescriptions recorded"` | **NO** |
| **Insurance Policy** | Render provider name, policy #, active status | Render `"No active insurance policy on file"` | **NO** |
| **Emergency Contact** | Render contact name, relationship, phone number | Render `"None on file"` | **NO** |
| **Medical Records Timeline** | Render chronological SOAP encounters & labs | Render `"No medical history recorded for this patient"` | **NO** |

Zero fabricated clinical data is shown to the healthcare provider.
