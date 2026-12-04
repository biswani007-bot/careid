# 09 — PATIENT ID STABILITY & ROUTE PROPAGATION

**TASK ID:** CAREID-DOCTOR-PATIENT-LIVE-DATA-004  
**DATE:** 2026-11-30  
**PRD REQUIREMENT:** Every patient-related screen must use the exact same stable patient ID.

---

## 1. ID Propagation Lifecycle

1. **Patient Selection:**
   - **Dashboard (Today's Patients):** Returns appointment with `patient.id = 3896bc97-bd3b-40ae-80c1-0cc0455ca3a4`.
   - **Find Patient (Search Results):** Returns patient card with `id = 3896bc97-bd3b-40ae-80c1-0cc0455ca3a4`.
2. **Patient Summary Navigation:**
   - Navigates to `AppRoutes.patientSummary` with `arguments: patient`.
   - `_resolvePatient()` extracts `args.id` preserving `3896bc97-bd3b-40ae-80c1-0cc0455ca3a4`.
3. **Patient Profile Navigation:**
   - Primary action button `"Open Full Profile"` invokes `Navigator.pushNamed(context, AppRoutes.patientProfile, arguments: patient)`.
   - ID strictly preserved.
4. **Tab Navigation (Records, Labs, Prescriptions, Timeline):**
   - Each tab navigation now explicitly passes `arguments: patient`.
   - Downstream screens receive the stable UUID and fetch patient-specific records.
5. **Self-Audit Session Tracking:**
   - `SessionService().recordViewedPatient(patient.id)` persists the UUID to recent patients cache.
