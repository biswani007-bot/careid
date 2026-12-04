# 01 — REAL PATIENT DATA AUDIT & IDENTIFIED DEFECTS

**TASK ID:** CAREID-DOCTOR-PATIENT-LIVE-DATA-004  
**DATE:** 2026-11-30  
**AUDITOR:** Principal Mobile Systems Architect  
**TARGET APPLICATION:** CareID Doctor Flutter (`com.careid.doctor`)  
**ENVIRONMENT:** Local Integration (`http://localhost:3001/api/v1`) & PostgreSQL (`careid_integration_db`)

---

## 1. Executive Summary

A comprehensive forensic audit of the CareID Doctor Flutter application identified critical hardcoded clinical fallbacks and mock data bindings that persisted across clinical screens:
1. **Search Results & Patient Directory:** Initial queries were hardcoded to `"Elena"` and statically fell back to `MockData.patients`.
2. **Patient Summary Screen (`patient_summary_screen.dart`):** Static allergies (`Penicillin`, `Latex`, `Peanuts`), hardcoded medications (`Lisinopril 10mg`, `Metformin 500mg`), static vitals (`120/80 mmHg`, `72 bpm`, `98%`, `98.6°F`), static physician (`Dr. Sarah Jenkins`), and static insurance (`Premium Global Care`).
3. **Patient Profile Screen (`patient_profile_screen.dart`):** Static vitals bento grid, static medications card, static insurance card, and static care team card.
4. **Medical Records Timeline Screen (`medical_records_timeline_screen.dart`):** Fallback to `MockData.records` when records were not mapped correctly to backend schema fields.

---

## 2. Root Cause Classification

| Component | Root Cause | Severity |
|---|---|---|
| `patient_search_screen.dart` | Hardcoded initial string `"Elena"` and static merging of `MockData.patients`. | P0 |
| `patient_summary_screen.dart` | Direct hardcoded widgets in `_buildAllergiesCard`, `_buildInsuranceCard`, `_buildClinicalAssignmentCard`, `_buildMedicationsCard`, and `_buildVitalsCard`. | P0 |
| `patient_profile_screen.dart` | Static fallback strings embedded directly in card builders rather than binding to live backend profile. | P0 |
| `medical_records_timeline_screen.dart` | Missing argument propagation and fallback to `MockData.records`. | P0 |
| `api_constants.dart` | Missing `/patients/:patientId/insurance-cards` and duplicate timeline declarations. | P1 |

All defects have been remediated with zero changes to existing Figma visual layout, typography, or styling.
