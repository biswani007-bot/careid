# CAREID-DOCTOR-REFERRAL-CONSISTENCY-006: Database Count Verification

**Target File:** `D:\careid\CAREID_doctor_app\audit_reports\REFERRAL_CONSISTENCY_006\02_DATABASE_COUNT_VERIFICATION.md`  
**Execution Timestamp:** 2026-11-30T17:15:00+05:30  
**Environment:** Integration PostgreSQL (`careid_integration_db` running in container `careid-integration-postgres`)  

---

## 1. Executive Summary

This report establishes the single source of truth for all referral data in the CareID system. A full forensic audit of the PostgreSQL `patient_referrals` table was executed to inventory all active referrals, their referring and receiving entities, priority, status, and patient linkage.

---

## 2. Authenticated Doctor Profile Reference

- **Doctor Name:** `Dr. doctor test`
- **Doctor Table ID:** `034f0173-0787-47fd-862a-faec568ab2aa`
- **User Account ID:** `3d2eee40-0f15-4c90-9295-25b772a2bfcb`
- **Phone Number:** `+918114552288`
- **Facility / Hospital ID:** `5915d315-832f-4886-bb0c-f37b1981ad07` (`Metro General Hospital`)

---

## 3. Database Inventory: All Table Records

The PostgreSQL table `patient_referrals` contains a total of **9** records across the entire integration environment:

| ID (UUID) | Referral Code | Priority | Status | Referring Dr ID | Receiving Dr ID | Facility ID | Patient ID |
|---|---|---|---|---|---|---|---|
| `e861a5bb-...` | `REF-2026-00001` | `ROUTINE` | `SUBMITTED` | `7155fa24-...` | NULL | `e36780c1-...` | `9d55fd2d-...` |
| `6f600f68-...` | `REF-2026-00002` | `ROUTINE` | `SUBMITTED` | `7155fa24-...` | NULL | `e36780c1-...` | `9d55fd2d-...` |
| `fe2ae279-...` | `REF-2026-00003` | `ROUTINE` | `SUBMITTED` | `7155fa24-...` | NULL | `e36780c1-...` | `9d55fd2d-...` |
| `c622a559-...` | `REF-2026-00004` | `ROUTINE` | `SUBMITTED` | `7155fa24-...` | NULL | `e36780c1-...` | `9d55fd2d-...` |
| `4307bf35-...` | `REF-2026-00005` | `ROUTINE` | `SUBMITTED` | `7155fa24-...` | NULL | `e36780c1-...` | `9d55fd2d-...` |
| `37c47d7c-...` | `REF-2026-00006` | `ROUTINE` | `SUBMITTED` | `7155fa24-...` | NULL | `e36780c1-...` | `9d55fd2d-...` |
| `f80e79eb-...` | `REF-2026-00007` | `URGENT` | `SUBMITTED` | `034f0173-...` | `034f0173-...` | `5915d315-...` | `3896bc97-...` |
| `911af106-...` | `REF-2026-00008` | `ROUTINE` | `SUBMITTED` | `034f0173-...` | NULL | `d55e8869-...` | `3896bc97-...` |
| `c333d600-...` | `REF-2026-00009` | `ROUTINE` | `SUBMITTED` | `034f0173-...` | NULL | `d55e8869-...` | `3896bc97-...` |

---

## 4. Doctor-Specific Workload Breakdown (`Dr. doctor test`)

Filtering strictly by `referring_doctor_id = '034f0173-0787-47fd-862a-faec568ab2aa'` OR `receiving_doctor_id = '034f0173-0787-47fd-862a-faec568ab2aa'`:

1. **`REF-2026-00007`**:
   - Referring Doctor: `Dr. doctor test` (`034f0173...`)
   - Receiving Doctor: `Dr. doctor test` (`034f0173...`) [Internal Specialist Self-Referral]
   - Facility: `Metro General Hospital` (`5915d315...`)
   - Priority: `URGENT`
   - Status: `SUBMITTED`
   - Patient: `Biswa Patient` (`3896bc97-...`)

2. **`REF-2026-00008`**:
   - Referring Doctor: `Dr. doctor test` (`034f0173...`)
   - Receiving Doctor: `NULL` (Open facility referral)
   - Facility: `CareID Westminster Medical Gamma 2322` (`d55e8869...`)
   - Priority: `ROUTINE`
   - Status: `SUBMITTED`
   - Patient: `Biswa Patient` (`3896bc97-...`)

3. **`REF-2026-00009`**:
   - Referring Doctor: `Dr. doctor test` (`034f0173...`)
   - Receiving Doctor: `NULL` (Open facility referral)
   - Facility: `CareID Westminster Medical Gamma 2322` (`d55e8869...`)
   - Priority: `ROUTINE`
   - Status: `SUBMITTED`
   - Patient: `Biswa Patient` (`3896bc97-...`)

---

## 5. Verification Findings

1. **Total System Referrals:** 9.
2. **Total Authenticated Doctor Referrals:** Exactly 3 unique referrals.
3. **Outgoing Referrals:** 3 (`REF-00007`, `REF-00008`, `REF-00009`).
4. **Incoming Referrals:** 1 (`REF-00007`).
5. **Deduplicated Active Workload:** 3 unique referrals.
6. **Priorities in Doctor Workload:**
   - Urgent: 1 (`REF-00007`).
   - Routine: 2 (`REF-00008`, `REF-00009`).
7. **Statuses in Doctor Workload:**
   - Submitted / Pending: 3.
   - Accepted / In Review: 0.
   - Completed: 0.

This confirms that any display of `9` on Mobile Home or `4` on Mobile Outgoing was an aggregation error, and `3` is the strictly correct personal workload metric.
