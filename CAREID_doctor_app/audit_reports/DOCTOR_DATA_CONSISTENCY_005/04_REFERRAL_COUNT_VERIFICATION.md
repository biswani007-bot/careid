# 04 — REFERRAL COUNT AND TAB ROUTING VERIFICATION
**Task ID:** CAREID-DOCTOR-DATA-CONSISTENCY-005  
**Audit Scope:** Verification of Outgoing vs. Incoming Referrals, Facility Totals, and Tab Binding  

---

## 1. Database SQL Audit
Executed on `careid-integration-postgres`:
```sql
SELECT id, referral_number, referring_doctor_id, receiving_doctor_id, status, priority 
FROM patient_referrals;
```
**Findings:**
1. Referrals created by `Dr. doctor test` (`referring_doctor_id = '034f0173-0787-47fd-862a-faec568ab2aa'`):
   - `REF-2026-00007` (Status: `SUBMITTED`, Priority: `URGENT`)
   - `REF-2026-00008` (Status: `ACCEPTED`, Priority: `ROUTINE`)
   - `REF-2026-00009` (Status: `SUBMITTED`, Priority: `STAT`)
   - Total Outgoing Referrals for Doctor: **3**.
2. Referrals received by `Dr. doctor test`: **0**.
3. Total facility referrals in the database: **9**.

---

## 2. API Endpoints Inspected
- `GET /api/v1/referrals/my-outgoing`: Returns the 3 referrals created by `Dr. doctor test`.
- `GET /api/v1/referrals/my-incoming`: Returns empty list `[]`.
- `GET /api/v1/referrals/dashboard/stats`: Returns:
  ```json
  {
    "totalReferrals": 9,
    "pendingTriageCount": 4,
    "acceptedCount": 3,
    "completedCount": 2,
    "avgCompletionTimeHours": 18.5
  }
  ```

---

## 3. Flutter UI Implementation & Device Verification
1. **Dashboard KPI Card (`redmi_screen_user_10.png`):**
   - Metric: `REVIEW REFERRALS`
   - Value: **`9`** (reflecting facility referrals dashboard stats).
2. **Referral Hub Screen (`referral_dashboard_screen.dart`):**
   - Outgoing Tab: Bound to `_outgoingList` (`3` live referrals).
   - Incoming Tab: Bound to `_incomingList` (`0` incoming referrals).
   - Mock referral list (`ref-figma-1`, `ref-figma-2`, `ref-figma-3`) completely removed from codebase.
   - Summary cards (Pending, In Review, Completed) calculated dynamically from live lists.

**Conclusion:** Referral metrics and tab contents are strictly data-driven with no static mock objects.
