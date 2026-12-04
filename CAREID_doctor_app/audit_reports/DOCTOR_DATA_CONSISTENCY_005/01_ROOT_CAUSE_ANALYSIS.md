# 01 — ROOT CAUSE ANALYSIS REPORT
**Task ID:** CAREID-DOCTOR-DATA-CONSISTENCY-005  
**Audit Scope:** Clinical Data Inconsistency, Mock Fallback Eradication, Cross-Platform Divergence  
**Platform Verification:** Redmi 8A (`efe59a450606`) & Doctor Web (`localhost:5173`)  
**Timestamp:** 2026-11-30 13:50:00 IST  

---

## 1. Executive Summary
During initial audits between Doctor Web and Doctor Mobile, stark visual and data discrepancies were observed:
1. **Appointment Counts:** Web displayed 1 appointment for today, whereas Mobile dashboard and appointments screens displayed stale hardcoded counters (`12`) or static text (`Today • Oct 18, 2026`).
2. **Referral Counts:** Web referral registry displayed 3 outgoing referrals for `Dr. doctor test`, whereas Mobile hardcoded 3 mock referral cards with fake IDs (`ref-figma-1`, `ref-figma-2`, `ref-figma-3`) and general facility metrics.
3. **Patient Demographics & Photos:** Patient `biswaswagat` had a real uploaded profile picture in PostgreSQL (`uploads/photos/patient-fe398232-7c19-49af-adc0-ec26d71d8aec-1795774922005-60093ee9.png`), but mobile displayed stock avatars. Calculated age was defaulting to `0` or `35` instead of exact birthday math (`25 Years` for DOB `2001-03-16` on `2026-11-30`).
4. **Telemetry & Vitals:** Database contained zero observation records for `biswaswagat`, yet mobile screens fabricated fake normal vitals (`120/80 mmHg`, `72 bpm`, `98%`, `98.6°F`).
5. **Prescriptions & Health Records:** Static mock medications (`Lisinopril 10mg`, `Metformin 500mg`) were rendered instead of live patient prescriptions (`Amoxicillin Trihydrate 500mg`, `test 200ml`).
6. **Insurance & Attachments:** No interactive access existed for uploaded insurance card documents.

---

## 2. Root Cause Breakdown

### A. Hardcoded Static Strings in Flutter Screens
- In `appointments_overview_screen.dart`, line 160 hardcoded:
  ```dart
  Text('Today • Oct 18, 2026', ...)
  ```
  This failed to reflect the actual device date (`Today • Nov 30, 2026`).
- In `doctor_dashboard_screen.dart`, counters were initialized to Figma demo values (`12`, `3`, `1`) and only partially replaced on network fetch.

### B. Mock Data Fallbacks in Production Code
- `referral_dashboard_screen.dart` contained a private list `_mockReferrals` initialized with 3 hardcoded Figma cards and mapped them directly if network had any delay or empty list.
- `patient_profile_screen.dart` had default fallback vitals:
  ```dart
  String bp = _latestVitals['bloodPressure'] ?? '120/80';
  String hr = _latestVitals['heartRate'] ?? '72';
  ```
  This violated clinical integrity by fabricating vital signs when none were recorded.

### C. Missing API Query Parameters
- `careid_api_services.dart` methods `getMyAppointments()` and `getAppointments()` did not accept `fromDate`, `toDate`, or `status` parameters, forcing client screens to fetch all historical appointments instead of filtering by the active schedule day.

### D. Age Calculation Flaw
- Patient age was computed with simple year subtraction (`DateTime.now().year - dob.year`), which ignores whether the patient has reached their birthday in the current calendar year.

---

## 3. Resolution Matrix
| Root Cause | Defect Location | Corrective Action | Physical Device Verification |
|---|---|---|---|
| Hardcoded Date | `appointments_overview_screen.dart` | Bound to dynamic `_formatDisplayDate(_currentDate)` | Verified: `Today • Nov 30, 2026` |
| Mock Referrals | `referral_dashboard_screen.dart` | Removed mock list; bound to live `ReferralService()` | Verified: Live outgoing & incoming tabs |
| Fabricated Vitals | `patient_profile_screen.dart`, `patient_summary_screen.dart` | Display honest missing state `—` when no vitals exist | Verified: `—` rendered cleanly |
| Missing Photo | `patient_profile_screen.dart` | Integrated `_getAuthorizedPhotoUrl(patient)` | Verified: Live server photo loaded |
| Hardcoded Meds | `prescription_history_screen.dart` | Bound to `DoctorService().getPatientPrescriptions(id)` | Verified: `Amoxicillin` and `test 200ml` |

---
**Auditor Signature:** Principal Mobile Architect & Clinical Integrity Lead
