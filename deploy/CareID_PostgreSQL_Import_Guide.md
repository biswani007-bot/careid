# CareID — PostgreSQL Import Guide for aaPanel (`careid_demo`)

This guide explains how to import the verified **schema-only** PostgreSQL dump (`CareID_PostgreSQL_aaPanel_Schema.sql`) into a fresh native PostgreSQL database on aaPanel for `careapi.vnvision.in` (port `7986`).

---

## 1. Prerequisites & Compatibility

- **PostgreSQL Version:** PostgreSQL `16.x` (verified on PostgreSQL `16.16`). PostgreSQL `15+` is compatible with the plain SQL syntax, but PostgreSQL `16.x` is recommended to match the verified rehearsal target.
- **Target Database Name:** `careid_demo`
- **Character Encoding:** `UTF8`
- **Required Extensions:** `plpgsql` (enabled by default in standard PostgreSQL installations; no third-party extensions such as `pgvector` or `postgis` are required).
- **Database User Permissions:** A standard database owner role (`NOSUPERUSER`, `NOCREATEDB`, `NOCREATEROLE`) that owns `careid_demo` and has `CREATE` and `USAGE` privileges on schema `public`. The dump contains **no** `OWNER TO`, `GRANT`, `REVOKE`, or `TABLESPACE` statements.

---

## 2. Create a Fresh Database in aaPanel

1. Log in to **aaPanel** → **Databases** → **PgSQL** (PostgreSQL Manager).
2. Click **Add Database**:
   - **Database Name:** `careid_demo`
   - **Username:** `careid_demo_user` (or your chosen dedicated non-superuser role)
   - **Password:** Generate and store a strong password securely in aaPanel / `/etc/careid-demo/backend.env` (never commit credentials to Git or logs).
   - **Encoding:** `UTF8`
3. Confirm the new database is completely empty before importing.

---

## 3. Upload & Verify the SQL File

Upload `CareID_PostgreSQL_aaPanel_Schema.sql` and `CareID_PostgreSQL_aaPanel_Schema.sql.sha256` to a private server directory **outside** the public web root (for example `/www/wwwroot/careapi.vnvision.in/db/`):

```bash
cd /www/wwwroot/careapi.vnvision.in/db
sha256sum -c CareID_PostgreSQL_aaPanel_Schema.sql.sha256
```

Expected output:
```text
CareID_PostgreSQL_aaPanel_Schema.sql: OK
```

Do not upload or leave `.sql` files inside any Nginx-served static web directory.

---

## 4. Import the Schema

### Option A — Import via `psql` CLI (Recommended)

Run with `ON_ERROR_STOP=1` so any unexpected error halts immediately:

```bash
psql -h 127.0.0.1 -p 5432 -U <DB_USER> -d careid_demo -v ON_ERROR_STOP=1 -f /www/wwwroot/careapi.vnvision.in/db/CareID_PostgreSQL_aaPanel_Schema.sql
```

### Option B — Import via aaPanel PostgreSQL UI

1. In aaPanel **Databases → PgSQL**, locate `careid_demo`.
2. Click **Import** → upload `CareID_PostgreSQL_aaPanel_Schema.sql` → execute import.
3. Run the verification queries below via `psql` to confirm all objects imported cleanly.

---

## 5. Verify Imported Objects

Connect to `careid_demo` and run:

```sql
SELECT
  (SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public') AS tables,
  (SELECT count(*) FROM pg_type t JOIN pg_namespace n ON n.oid = t.typnamespace WHERE n.nspname = 'public' AND t.typtype = 'e') AS enums,
  (SELECT count(*) FROM pg_constraint c JOIN pg_namespace n ON n.oid = c.connamespace WHERE n.nspname = 'public' AND c.contype = 'f') AS foreign_keys,
  (SELECT count(*) FROM pg_indexes WHERE schemaname = 'public') AS indexes,
  (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public') AS functions,
  (SELECT count(*) FROM information_schema.triggers WHERE trigger_schema = 'public') AS triggers;
```

Expected verified counts:
- `tables`: `187`
- `enums`: `69`
- `foreign_keys`: `227`
- `indexes`: `429`
- `functions`: `11`
- `triggers`: `24`

Confirm zero application data was imported:

```sql
SELECT
  (SELECT count(*) FROM users) AS users,
  (SELECT count(*) FROM patient_profiles) AS patient_profiles,
  (SELECT count(*) FROM doctor_profiles) AS doctor_profiles,
  (SELECT count(*) FROM pets) AS pets,
  (SELECT count(*) FROM medical_records) AS medical_records,
  (SELECT count(*) FROM prescriptions) AS prescriptions,
  (SELECT count(*) FROM appointments) AS appointments,
  (SELECT count(*) FROM _prisma_migrations) AS prisma_migrations;
```

All counts must be `0`.

---

## 6. Check Prisma Schema Compatibility

From the extracted backend directory (`/www/wwwroot/careapi.vnvision.in/backend`), with `DATABASE_URL` pointing to `careid_demo`:

```bash
npx prisma validate
npx prisma migrate diff --from-config-datasource --to-schema prisma/schema.prisma --script
```

Expected `migrate diff` output shows **no missing tables, columns, enums, or foreign keys** (only the 3 extra `idx_procedure_catalogue_*` indexes present in the database; see `CareID_PostgreSQL_Schema_Verification.md`).

---

## 7. Configure Backend Database Connection (Later Step)

In `/etc/careid-demo/backend.env` (file permissions `0600`), configure:

```env
DATABASE_URL="postgresql://<DB_USER>:<DB_PASSWORD>@127.0.0.1:5432/careid_demo?schema=public"
STRICT_PET_PERSISTENCE=true
```

Replace `<DB_USER>` and `<DB_PASSWORD>` with your aaPanel PostgreSQL credentials.

---

## 8. Future Prisma Migrations Guidance

- **Do NOT run `npx prisma migrate deploy` directly** against `careid_demo` after importing this dump:
  1. `_prisma_migrations` is intentionally created empty (no fabricated ledger rows).
  2. The existing historical migration `20261124140000_dynamic_clinical_practice_types` fails on empty chains because it adds a foreign key on `doctor_profiles.clinical_practice_type` before that column exists in earlier migrations.
  3. `20261204232000_device_tokens` is a review-only SQL file whose model is not in `prisma/schema.prisma`.
- **Safe path for future schema changes:**
  1. Establish a reviewed Prisma baseline or repair the historical migration chain in a clean disposable database first.
  2. Never mark migrations applied unless their exact DDL is verified in `careid_demo`.
  3. For additive schema updates prior to baselining, review SQL diffs with `npx prisma migrate diff` and apply reviewed SQL explicitly.

---

## 9. Safe Rollback Instructions (`careid_demo` Only)

If you need to discard and recreate the **new demo** database:

1. Stop the demo Node process (`careid-demo` on port `7986`).
2. Drop and recreate **only** `careid_demo`:
   ```sql
   DROP DATABASE IF EXISTS careid_demo;
   CREATE DATABASE careid_demo OWNER <DB_USER> ENCODING 'UTF8';
   ```
3. Re-import `CareID_PostgreSQL_aaPanel_Schema.sql` if needed.

Never run `DROP DATABASE` against any existing development, integration, or production database.
