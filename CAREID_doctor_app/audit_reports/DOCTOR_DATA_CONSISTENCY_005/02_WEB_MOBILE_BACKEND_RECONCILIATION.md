# 02 — WEB, MOBILE & BACKEND RECONCILIATION REPORT
**Task ID:** CAREID-DOCTOR-DATA-CONSISTENCY-005  
**Audit Scope:** Multi-Platform Parity between PostgreSQL Database, Doctor Web Portal, and Doctor Flutter App  

---

## 1. Multi-Platform Identity Reconciliation

| Identity Attribute | PostgreSQL (`careid-integration-postgres`) | Doctor Web (`localhost:5173`) | Doctor Mobile (`com.careid.doctor`) | Status |
|---|---|---|---|---|
| **Doctor ID** | `034f0173-0787-47fd-862a-faec568ab2aa` | `034f0173-0787-47fd-862a-faec568ab2aa` | `034f0173-0787-47fd-862a-faec568ab2aa` | **100% Match** |
| **Doctor Name** | `Dr. doctor test` | `Dr. doctor test` | `Dr. doctor test` | **100% Match** |
| **Specialization** | `Oncology` | `Oncology` | `Oncology` | **100% Match** |
| **Practice Type** | `HUMAN_HEALTHCARE` | `HUMAN_HEALTHCARE` | `HUMAN_HEALTHCARE` | **100% Match** |
| **Phone** | `+918114552288` | `+918114552288` | `+918114552288` | **100% Match** |

---

## 2. Active Clinical Metrics Reconciliation

| Metric | Database Query (SQL) | Doctor Web View | Doctor Mobile View | Reconciliation Finding |
|---|---|---|---|---|
| **Today's Patients** | 1 (Appointment `437b58ad...` on `2026-11-30`) | `1` | `1` (Verified on Redmi 8A) | Exact Match |
| **Today's Appointments** | 1 (`biswaswagat` @ 09:30 AM) | `1` | `1` (`Biswa Patient` 31y / `fe398232...`) | Exact Match |
| **Doctor Outgoing Referrals** | 3 (`REF-2026-00007`, `00008`, `00009`) | `3` in Outgoing tab | `3` in Outgoing tab | Exact Match |
| **Doctor Incoming Referrals** | 0 | `0` in Incoming tab | `0` in Incoming tab | Exact Match |
| **Facility Total Referrals** | 9 | `9` in Admin/Facility view | `9` in Facility Dashboard Stats | Exact Match |

---

## 3. Selected Patient Profile Reconciliation (`biswaswagat`)

| Field | Database Record | Web View | Mobile View | Status |
|---|---|---|---|---|
| **Patient Profile ID** | `fe398232-7c19-49af-adc0-ec26d71d8aec` | `fe398232-7c19-49af-adc0-ec26d71d8aec` | `fe398232-7c19-49af-adc0-ec26d71d8aec` | **Consistent** |
| **Date of Birth** | `2001-03-16` | `2001-03-16 (25y)` | `25y` / `25 Years` | **Consistent** |
| **Blood Group** | `AB_POSITIVE` | `AB+` | `AB+` | **Consistent** |
| **Profile Photo** | Uploaded PNG key in storage | Rendered | Rendered via authenticated stream | **Consistent** |
| **Vitals Records** | `0` rows in `observations` | `No telemetry recorded` | `—` (clean missing indicators) | **Consistent** |
| **Insurance Provider** | `MEDICARE` (`#123-45-6789-A`) | `MEDICARE (Active)` | `MEDICARE #123-45-6789-A (Active)` | **Consistent** |
| **Active Prescriptions** | 2 items (`test 200ml`, `Amoxicillin`) | 2 items listed | 2 items listed | **Consistent** |

**Conclusion:** All three tiers—PostgreSQL Database, NestJS Backend API, and Flutter Mobile Frontend—are fully reconciled with zero fabricated mock fallbacks.
