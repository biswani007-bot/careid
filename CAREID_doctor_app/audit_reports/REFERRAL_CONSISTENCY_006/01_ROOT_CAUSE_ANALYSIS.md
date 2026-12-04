# 01 — ROOT CAUSE ANALYSIS REPORT
**Task ID:** CAREID-DOCTOR-REFERRAL-CONSISTENCY-006  
**Audit Scope:** Referral Counting Inconsistencies, Fake Patient Name Placeholders, and Cross-Platform Discrepancies  
**Target Environment:** Xiaomi Redmi 8A (`efe59a450606`) & Doctor Web (`localhost:5173`)  
**Timestamp:** 2026-11-30 17:15:00 IST  

---

## 1. Executive Summary
During multi-platform audits of the CareID referral subsystem between Doctor Web (`localhost:5173/referrals`) and the Doctor Flutter Mobile app (`com.careid.doctor`), severe data discrepancies and clinical presentation defects were identified:

1. **Patient Display Names Fabricated as UUID Placeholders on Mobile:**
   - On Flutter Mobile referral cards, patients were displayed as:
     `Patient #3896bc97`
     `ID: PT-3896bc97`
   - On Doctor Web, the same record correctly showed the patient's real authorized name:
     `Biswa Patient`
     `PT-CAREID-2026-0004`
2. **Review Referrals Card Count Inconsistency on Mobile Home Dashboard:**
   - Doctor Mobile previously displayed **`9`** on the Home Dashboard card `REVIEW REFERRALS`.
   - The PostgreSQL database contained a total of 9 referrals across the entire healthcare facility, but only **3** referrals belonged to the logged-in doctor (`Dr. doctor test`).
   - The Home Dashboard had bound its KPI card to `/referrals/dashboard/stats` (`totalReferrals`), leaking facility-wide referral totals instead of showing the doctor's personal clinical workload.
3. **Double Counting of Self-Referrals in Referral Hub Summary Bento:**
   - In `referral_dashboard_screen.dart`, summary metrics were computed by concatenating `[..._outgoingList, ..._incomingList]`.
   - When a referral was both created by and addressed to the same physician (e.g. `REF-2026-00007`), it was present in both lists, causing pending counts to display as `4` instead of `3`, and urgent counts to display as `2` instead of `1`.
4. **Doctor Web Summary Cards Displaying Global Backend Stats:**
   - In `ReferralDashboardPage.tsx`, the `Pending Action` metric fell back to `backendStats.pendingTriageCount` (`8`) rather than the active doctor's own pending referrals (`3`).

---

## 2. Root Cause Breakdown

### A. Patient Name Degradation in Flutter Client Mapping
In `referral_dashboard_screen.dart`:
```dart
// Previous buggy implementation:
final patientId = r.patientId;
final shortId = patientId.length > 8 ? patientId.substring(0, 8) : patientId;
final patientName = 'Patient #$shortId'; // HARDCODED UUID FALLBACK
```
`ReferralModel` in `api_models.dart` did not define or parse the enriched `patient`, `referringDoctor`, `receivingDoctor`, `referringFacility`, or `receivingFacility` objects returned by the backend API. As a consequence, Flutter disregarded the authorized backend patient object and generated a truncated UUID string.

### B. Misconfigured Doctor Workload Scope on Dashboard
In `doctor_dashboard_screen.dart`:
```dart
// Previous buggy implementation:
final stats = await ReferralService().getDashboardStats();
_referralsCount = stats.totalReferrals; // Facility-wide count = 9
```
The endpoint `GET /api/v1/referrals/dashboard/stats` returns aggregated facility-level metrics (`totalReferrals: 9`, `pendingTriageCount: 8`). Displaying this on a doctor's personal clinical dashboard confused personal clinical responsibility with facility-wide administrative intake.

### C. List Concatenation without ID Deduplication
In `referral_dashboard_screen.dart`:
```dart
// Previous buggy implementation:
final pendingCount = [..._outgoingList, ..._incomingList].where(...).length;
```
For `Dr. doctor test`:
- Outgoing referrals: `REF-2026-00007` (Urgent), `REF-2026-00008` (Routine), `REF-2026-00009` (Routine) = 3 items.
- Incoming referrals: `REF-2026-00007` (Urgent) = 1 item.
Concatenating the two lists resulted in 4 items (with `REF-2026-00007` counted twice), producing `Pending: 4` and `Urgent: 2`.

---

## 3. Corrective Implementations
1. **Enriched ReferralModel Parsing:**
   Added `patient`, `referringDoctor`, `receivingDoctor`, `referringFacility`, and `receivingFacility` to `ReferralModel` and mapped them in `ReferralModel.fromJson()`.
2. **Authoritative Patient Name Resolution:**
   Extracted `fullName`, `firstName`, `lastName`, and `patientNumber` from `r.patient`, correctly resolving `Biswa Patient` and `PT-CAREID-2026-0004`.
3. **Deduplicated Metric Calculation:**
   Merged incoming and outgoing referrals into a unique Map keyed by referral ID before calculating KPI tallies.
4. **Scoped Workload on Dashboard:**
   Home Dashboard now queries unique referral IDs across the doctor's outgoing and incoming streams, yielding an accurate count of **`3`**.

---
**Auditor Signature:** Principal Mobile Architect & Clinical Integrity Lead
