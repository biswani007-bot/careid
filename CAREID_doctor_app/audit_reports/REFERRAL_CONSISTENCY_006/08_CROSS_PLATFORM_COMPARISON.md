# CAREID-DOCTOR-REFERRAL-CONSISTENCY-006: Cross-Platform Comparison

**Target File:** `D:\careid\CAREID_doctor_app\audit_reports\REFERRAL_CONSISTENCY_006\08_CROSS_PLATFORM_COMPARISON.md`  
**Execution Timestamp:** 2026-11-30T17:18:00+05:30  
**Comparison Dimensions:** Database, REST API, Doctor Web, Doctor Flutter Mobile  

---

## 1. Metric Parity Matrix

The following table details the consistency across all 4 tiers of the CareID architecture for authenticated user `Dr. doctor test`:

| Metric Dimension | PostgreSQL DB | NestJS REST API | Doctor Web (`:5173`) | Doctor Mobile (Redmi 8A) | Consistency Status |
|---|:---:|:---:|:---:|:---:|:---:|
| **Doctor Outgoing Referrals** | 3 | 3 | 3 | 3 | **100% MATCH** |
| **Doctor Incoming Referrals** | 1 | 1 | 1 | 1 | **100% MATCH** |
| **Unique Doctor Referral Workload** | 3 | 3 | 3 | 3 | **100% MATCH** |
| **Pending / Submitted Status** | 3 | 3 | 3 | 3 | **100% MATCH** |
| **Accepted / In-Review Status** | 0 | 0 | 0 | 0 | **100% MATCH** |
| **Completed (30d) Status** | 0 | 0 | 0 | 0 | **100% MATCH** |
| **Urgent Attention Referrals** | 1 | 1 | 1 | 1 | **100% MATCH** |
| **Home Dashboard "Review Referrals"**| N/A | 3 | N/A | 3 | **100% MATCH** |

---

## 2. Patient Identity Parity Matrix

| Field | PostgreSQL DB | Backend Enriched DTO | Doctor Web | Doctor Mobile | Status |
|---|---|---|---|---|:---:|
| **Patient Full Name** | Biswa Patient | Biswa Patient | Biswa Patient | Biswa Patient | **MATCH** |
| **Patient Identifier** | PT-CAREID-2026-0004 | PT-CAREID-2026-0004 | PT-CAREID-2026-0004 | ID: PT-CAREID-2026-0004 | **MATCH** |
| **Patient UUID** | `3896bc97-...` | `3896bc97-...` | `3896bc97-...` | `3896bc97-...` | **MATCH** |
| **Patient DOB** | 1995-05-15 | 1995-05-15 | 1995-05-15 (31y) | 1995-05-15 (31y) | **MATCH** |
| **Patient Gender** | MALE | MALE | Male | Male | **MATCH** |

---

## 3. Clinical Attribution Parity Matrix

| Referral Record | Referring Doctor | Receiving Doctor | Receiving Facility | Urgency | Web Display | Mobile Display |
|---|---|---|---|---|---|---|
| **`REF-2026-00007`** | Dr. doctor test | Dr. doctor test | Metro General Hospital | URGENT | Match | Match |
| **`REF-2026-00008`** | Dr. doctor test | Specialist Intake | CareID Westminster Medical | ROUTINE | Match | Match |
| **`REF-2026-00009`** | Dr. doctor test | Specialist Intake | CareID Westminster Medical | ROUTINE | Match | Match |

---

## 4. Conclusion

There are zero discrepancies remaining between Doctor Web and Doctor Mobile. Both user interfaces faithfully present the authenticated clinical state from PostgreSQL.
