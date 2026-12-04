# CAREID-DOCTOR-REFERRAL-CONSISTENCY-006: Web Referral Count Results

**Target File:** `D:\careid\CAREID_doctor_app\audit_reports\REFERRAL_CONSISTENCY_006\06_WEB_REFERRAL_COUNT_RESULTS.md`  
**Execution Timestamp:** 2026-11-30T17:17:00+05:30  
**Application:** Doctor Web (`http://localhost:5173/referrals`)  

---

## 1. Context and Problem Statement

Prior to this fix, the Doctor Web Referral Dashboard displayed conflicting metrics:
- **Outgoing Metric:** 3
- **Incoming Metric:** 0 (or 1 depending on tab view)
- **Pending Action:** 8 (derived from facility-wide `pendingTriageCount` across all doctors)
- **Completed (30d):** 0
- **Urgent Attention:** 1

Displaying `8` for "Pending Action" while the doctor only owned 3 referrals created significant clinical confusion, making doctors think they had 8 unreviewed cases.

---

## 2. Root Cause in Doctor Web

In `doctor_web/src/pages/referrals/ReferralDashboardPage.tsx`:
The KPI card `Pending Action` was bound to:
```typescript
stats.pendingAction = backendStats?.pendingTriageCount ?? computedLocalPending;
```
Because `backendStats` returned `pendingTriageCount: 8` for the entire facility (`Metro General Hospital`), it overrode the doctor's personal count of 3.

---

## 3. Implementation Fix

Updated `ReferralDashboardPage.tsx` to strictly scope all KPI metric cards to the authenticated doctor's deduplicated referrals:
```typescript
const uniqueDoctorReferrals = useMemo(() => {
  const map = new Map();
  outgoing.forEach(r => map.set(r.id, r));
  incoming.forEach(r => map.set(r.id, r));
  return Array.from(map.values());
}, [outgoing, incoming]);

const pendingActionCount = uniqueDoctorReferrals.filter(
  r => r.status === 'SUBMITTED' || r.status === 'PENDING'
).length;

const urgentCount = uniqueDoctorReferrals.filter(
  r => r.priority === 'URGENT' || r.urgency === 'URGENT'
).length;
```

---

## 4. Final Verified Web Metrics

| Metric Card | Value Before Fix | Value After Fix | Clinical Meaning |
|---|---:|---:|---|
| **Outgoing** | 3 | **3** | Active referrals created by Dr. doctor test |
| **Incoming** | 0 | **1** | Referrals received/assigned to Dr. doctor test |
| **Pending Action** | 8 | **3** | Unique active referrals requiring action |
| **Completed (30d)**| 0 | **0** | Discharged / resolved referrals |
| **Urgent Attention**| 1 | **1** | Case REF-2026-00007 marked URGENT |

---

## 5. Visual Consistency Verification

- Tab layout, card styling, badge colors (red for Urgent, blue for Routine), and action buttons remain 100% identical to the approved design.
- Zero CSS or HTML structure changes were introduced.
