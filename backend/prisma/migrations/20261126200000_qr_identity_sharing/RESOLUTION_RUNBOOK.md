# Migration Resolution Runbook — `20261126200000_qr_identity_sharing`

> **CRITICAL**: Do NOT run `prisma migrate reset` or any destructive SQL. All commands below are intended for the isolated integration database (`careid_integration_db`, port `5433`) ONLY after obtaining explicit approval to execute migrations.

## Pre-Existing Unresolved Migration State (Port `5433`)

Before `npx prisma migrate deploy` can apply `20261126200000_qr_identity_sharing`, Prisma's `_prisma_migrations` history table on `careid_integration_db` (`5433`) has:
1. `20261125160000_structured_clinical_safety_holds` with `finished_at = NULL` and `rolled_back_at = NULL` (which blocks `prisma migrate deploy` with P3009).
2. Three newer migrations on disk (`20261126160000_doctor_consultation_services`, `20261126180000_slot_status_cancelled_enum`, `20261126180100_manual_appointment_slots`) that are reflected in `prisma/schema.prisma` but may not yet be recorded in `_prisma_migrations`.
   - Note: `20261126160000_doctor_consultation_services/migration.sql` contains unguarded `ALTER TABLE ... ADD CONSTRAINT` statements on lines 39–45 and 58–60. If those constraints already exist in the DB, running it again via `migrate deploy` will fail unless marked `--applied`.

---

## Step 1: Read-Only Database Inspection

Run against `careid-integration-postgres` (`5433`):

```sql
-- 1. Check _prisma_migrations status for 20261125* and 20261126*
SELECT migration_name, started_at, finished_at, rolled_back_at, logs
FROM "_prisma_migrations"
WHERE migration_name LIKE '20261125%' OR migration_name LIKE '20261126%'
ORDER BY started_at ASC;

-- 2. Verify whether 20261125160000_structured_clinical_safety_holds artifacts exist
SELECT to_regclass('public.safety_hold_records') AS safety_hold_records_table;
SELECT code FROM "master_data_categories" WHERE code = 'SAFETY_HOLD_CATEGORIES';
SELECT key FROM "system_configurations" WHERE key = 'CLINICAL_SUMMARY_CONFIG';

-- 3. Verify whether the 3 unrecorded 20261126* migrations already exist in schema
SELECT to_regclass('public.doctor_consultation_services') AS dcs_table;
SELECT conname FROM pg_constraint WHERE conname IN (
  'doctor_consultation_services_doctor_profile_id_fkey',
  'doctor_consultation_services_facility_id_fkey',
  'appointments_consultation_service_id_fkey'
);
SELECT enumlabel
FROM pg_enum e
JOIN pg_type t ON e.enumtypid = t.oid
WHERE t.typname = 'SlotStatus' AND e.enumlabel = 'CANCELLED';
SELECT column_name
FROM information_schema.columns
WHERE table_name = 'generated_slots' AND column_name = 'source';
```

---

## Step 2: Resolve `20261125160000_structured_clinical_safety_holds`

Set `DATABASE_URL` to the integration DB on port `5433` in `D:\careid\backend`:

- **Case A — All artifacts exist** (`safety_hold_records`, `SAFETY_HOLD_CATEGORIES`, `CLINICAL_SUMMARY_CONFIG` are all present):
  ```powershell
  npx prisma migrate resolve --applied 20261125160000_structured_clinical_safety_holds
  ```
- **Case B — Artifacts are missing or partially applied**:
  Because `20261125160000_structured_clinical_safety_holds/migration.sql` uses `CREATE TABLE IF NOT EXISTS`, `CREATE INDEX IF NOT EXISTS`, and `INSERT ... ON CONFLICT DO NOTHING / DO UPDATE`, mark it rolled back so `migrate deploy` re-executes it cleanly:
  ```powershell
  npx prisma migrate resolve --rolled-back 20261125160000_structured_clinical_safety_holds
  ```

---

## Step 3: Resolve the 3 Unrecorded `20261126*` Migrations (If Already Applied Out-of-Band)

Only if Step 1 confirmed their objects/constraints already exist in `careid_integration_db`:

- If `doctor_consultation_services` AND all 3 FK constraints exist:
  ```powershell
  npx prisma migrate resolve --applied 20261126160000_doctor_consultation_services
  ```
- If `'CANCELLED'` is already in `SlotStatus`:
  ```powershell
  npx prisma migrate resolve --applied 20261126180000_slot_status_cancelled_enum
  ```
- If `generated_slots.source` and `SlotSource` already exist:
  ```powershell
  npx prisma migrate resolve --applied 20261126180100_manual_appointment_slots
  ```

If any of those three were NOT applied yet, leave them unresolved so `prisma migrate deploy` applies them in order.

---

## Step 4: Apply `20261126200000_qr_identity_sharing`

```powershell
npx prisma migrate deploy
npx prisma migrate status
```

Verify `20261126200000_qr_identity_sharing` reports `Applied` and `prisma migrate status` reports database schema is up to date.
