# CareID — PostgreSQL Schema Verification Report

**Artifact:** `D:\careid\deploy\CareID_PostgreSQL_aaPanel_Schema.sql`  
**SHA-256:** `7895abeb15c0ba30bcb837ebfaf04da0da3e4b3cc9ecd819b82a3d16d4542141`  
**File Size:** `331,521` bytes  
**PostgreSQL Version Verified:** PostgreSQL `16.16` (`postgres:16-alpine`)  
**Schema Dump Status:** **READY** (for manual `psql` / aaPanel import)  
**Prisma Migration Baseline Status:** **BLOCKED** (historical migration chain issue remains unresolved; documented below)

---

## 1. Source Database & Schema Selection

Local PostgreSQL databases inspected (read-only):

| Database / Container | Classification | PostgreSQL Version | Tables | Assessment |
|---|---|---|---|---|
| `careid_integration_db` (`careid-integration-postgres`) | Active Local Integration DB | `16.16` | `187` | **Selected as authoritative schema source.** Matches `prisma/schema.prisma` on all models, columns, enums, and FKs, plus includes all `11` PL/pgSQL functions and `24` triggers (`rx10_*`, `dr_*`). |
| `careid_schema_source` (`careid-schema-b94b438c`) | Prior Disposable Rehearsal Source | `16.16` | `186` | Incomplete prior Codex staging copy (`_prisma_migrations` excluded, missing `device_tokens`). |
| `careid_schema_import` (`careid-schema-b94b438c`) | Prior Empty Disposable Target | `16.16` | `0` | Empty target from unfinished Codex run. |
| `careid_demo_rehearsal` (`careid-schema-b94b438c`) | New Disposable Rehearsal DB | `16.16` | `187` | Created fresh for this verification; imported `CareID_PostgreSQL_aaPanel_Schema.sql` cleanly (`EXIT=0`). |
| `careid_demo_rehearsal_nonsu` (`careid-schema-b94b438c`) | New Non-Superuser Rehearsal DB | `16.16` | `187` | Created fresh owned by `NOSUPERUSER` role `careid_demo_rehearsal_user`; imported cleanly (`EXIT=0`). |

No existing integration databases, tables, clinical records, or Docker volumes were modified.

---

## 2. Schema Completeness & Source Comparison

Comparison between `careid_integration_db` (source) and `careid_demo_rehearsal` (imported from `CareID_PostgreSQL_aaPanel_Schema.sql`):

| Object Type | Source (`careid_integration_db`) | Imported (`careid_demo_rehearsal`) | Match? |
|---|---|---|---|
| Public Tables | `187` | `187` | **PASS** |
| PostgreSQL Enums | `69` | `69` | **PASS** |
| Foreign Keys | `227` | `227` | **PASS** |
| Indexes | `429` | `429` | **PASS** |
| Public Functions (`rx10_*`, `dr_*`) | `11` | `11` | **PASS** |
| Triggers (`rx10_*`, `dr_*`) | `24` | `24` | **PASS** |
| Extensions | `plpgsql` (`1.0`) | `plpgsql` (`1.0`) | **PASS** |

Verified domain coverage includes:
- **Human Clinical Models:** `users`, `patient_profiles`, `family_members`, `doctor_profiles`, `medical_records`, `medical_encounters`, `medical_attachments`, `attachment_versions`, `direct_report_uploads`, `ocr_jobs`
- **Veterinary Models:** `pets`, `pet_species`, `pet_vaccinations`, `pet_clinical_records`, `clinical_practice_types`
- **Prescriptions & Appointments:** `prescriptions`, `prescription_items`, `appointments`, `doctor_consultation_services`, `appointment_slots`
- **Consent, Financing & Security:** `consent_records`, `record_share_grants`, `procedural_consent_evidence`, `procedural_consent_audit_events`, `financing_applications`, `financing_agreements`, `qr_tokens`, `audit_logs`

---

## 3. Data & Credential Exclusion Check

1. Pattern scan of `CareID_PostgreSQL_aaPanel_Schema.sql` for `OWNER TO`, `GRANT `, `REVOKE `, `TABLESPACE `, `^COPY `, `^INSERT INTO`, `careid_test_user`, and `careid_integration` returned **0 matches**.
2. Row counts in `careid_demo_rehearsal` after import:
   - `users`: `0`
   - `patient_profiles`: `0`
   - `doctor_profiles`: `0`
   - `pets`: `0`
   - `medical_records`: `0`
   - `prescriptions`: `0`
   - `appointments`: `0`
   - `_prisma_migrations`: `0`

---

## 4. Prisma Compatibility & Known Discrepancies

Running `npx prisma migrate diff --from-config-datasource --to-schema prisma/schema.prisma --script` against `careid_demo_rehearsal` returned **zero missing tables, columns, enums, or foreign keys**, and only 3 non-blocking extra indexes present in the source database:

```sql
DROP INDEX "idx_procedure_catalogue_category";
DROP INDEX "idx_procedure_catalogue_code";
DROP INDEX "idx_procedure_catalogue_status";
```

### Documented Migration Discrepancies (Unchanged)
1. **`20261124140000_dynamic_clinical_practice_types`:** Fails on empty-database `prisma migrate deploy` (`P3018` / PostgreSQL `42703`) because it adds foreign keys on `doctor_profiles.clinical_practice_type` and `master_data_items.clinical_practice_type` before those columns exist in the migration chain.
2. **`20261204232000_device_tokens`:** Marked `-- Review-only SQL migration` in `prisma/migrations`; `DeviceToken` is not in `prisma/schema.prisma`, `device_tokens` is not queried by backend TypeScript code, and `device_tokens` does not exist in `careid_integration_db` or this SQL dump.
3. **`_prisma_migrations` Ledger:** Included as an **empty table** (`0` rows). `npx prisma migrate status` lists all 30 migrations as unapplied. Do **not** run `prisma migrate deploy` on `careid_demo` until a separate, reviewed migration baseline plan is executed.
