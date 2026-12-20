# CareID SmartQueue AI — Persistence & Rollback QA

**Date:** 2026-12-19  
**Migration:** `20261219230000_add_gemini_prediction_lifecycle` (strictly additive, local only)

## 1. Persistence Checks
| Check | Status | Evidence |
|---|---|---|
| Additive tables created cleanly | **PASS** | `smartqueue_prediction_states` & `smartqueue_prediction_audits` created in `careid_integration_db` |
| Zero PHI / zero API key stored | **PASS** | `scope_key` is SHA-256 hash prefix + category; no patient fields or keys in either table |
| Prisma Client generated | **PASS** | `v7.10.1` generated in `1.81s`; Docker `nest build` passed cleanly |
| Lease release after sweep | **PASS** | All 3 persisted rows show `lease_released = t`, `evaluation_version = 1` |
| Immutable audit rows | **PASS** | `3` `EVALUATION_RETAINED_BASELINE` rows persisted automatically |

## 2. Multi-Instance & Rollback Tests (`gemini-evaluation-worker.service.spec.ts`)
- **Duplicate worker prevention:** **PASS** (`LEASE_HELD_BY_OTHER_WORKER`)
- **Stale worker fencing:** **PASS** (`STALE_WORKER_FENCED`, audit write skipped)
- **Rollback cooldown:** **PASS** (`ROLLBACK_COOLDOWN_ACTIVE`, immediate reactivation blocked)
- **Atomic rollback & audit:** **PASS** (`GEMINI_AUTO_ROLLBACK` persisted, reverted to `EMPIRICAL_STATISTICS`)
- **Completion debounce:** **PASS** (3 rapid completions coalesced into 1 evaluation)
- **Restart recovery:** **PASS** (`getPersistedActiveMode` reads directly from PostgreSQL)
