# CareID — Clinical Practice Types Synthetic Records Audit & Remediation Report (PDF Bug #36)

**Status:** `NEEDS APPROVAL`  
**Date:** 2026-12-15  
**Environment:** Local Integration Only (`careid_integration_db`, `http://localhost:3001/api/v1`, `http://localhost:5174`)  
**Scope:** Read-only database & dependency audit, live UI/API verification, and reversible remediation plan (zero unauthorized database mutations executed)

---

## A. Executive Summary

Investigation of **Admin Web PDF Bug #36** (*"Clinical Practice Types settings display historical synthetic test records such as `PROBE_409_*`"*) confirms that **15 of the 17 rows** in `careid_integration_db.clinical_practice_types` are historical synthetic test artifacts created on **2026-11-24** by `admin@careid.test` (`55332dd3-139c-4122-a566-ae1b30a2bab6`), leaving only **2 canonical records** (`HUMAN_HEALTHCARE` and `VETERINARY_MEDICINE`).

Specifically, **2 synthetic probe rows remain `ACTIVE`** (`PROBE_409_89782` and `PROBE_FK_1795541237103`), causing them to appear on initial load in **Admin Web → Settings → Clinical Practice Types** as well as in the public active endpoint (`GET /api/v1/clinical-practice-types`). The remaining **13 synthetic rows** (`IN_USE_TEST_*`) are `INACTIVE` and appear when filtering by `Inactive`.

All **14 `doctor_profiles`** (and their corresponding `users` accounts) referencing these synthetic practice types were audited and confirmed to be **synthetic test profiles** (`PENDING` verification, `0` appointments, synthetic `@careid.test` / `@careid.com` emails, created milliseconds after their practice types on `2026-11-24`). No real or canonical doctor profiles, appointments, or clinical records reference any of these 15 synthetic practice types.

Because removing or archiving synthetic database rows and their linked `doctor_profiles` / `users` rows requires explicit authorization, **no database mutations were performed**. Section H provides an exact, transaction-safe, reversible remediation SQL plan for approval.

---

## B. Database Discovery (`clinical_practice_types`)

Read-only inspection of `careid_integration_db.clinical_practice_types` returned **17 rows** (all with `is_deleted = false`):

| Category | Code | Display Name | Status | `is_canonical` | Total Doctors | Active Doctors (`is_deleted = false`) | Active Specialties | Created At (`2026-11-24`) |
|---|---|---|---|---|---:|---:|---:|---|
| Canonical | `HUMAN_HEALTHCARE` | Human Healthcare | `ACTIVE` | `true` | 39 | 39 | 32 | Canonical seed |
| Canonical | `VETERINARY_MEDICINE` | Veterinary Medicine | `ACTIVE` | `true` | 31 | 31 | 1 | Canonical seed |
| Synthetic Probe | `PROBE_409_89782` | Probe 409 Custom Type | `ACTIVE` | `false` | 1 | 1 | 0 | `16:56:29.789` |
| Synthetic Probe | `PROBE_FK_1795541237103` | Probe FK Type | `ACTIVE` | `false` | 1 | 0 | 0 | `17:27:17.110` |
| Synthetic In-Use Test | `IN_USE_TEST_9558148` | In-Use Referential Test Practice | `INACTIVE` | `false` | 1 | 1 | 0 | `17:34:55` – `19:10:26` |
| Synthetic In-Use Test | `IN_USE_TEST_4482240` | In-Use Referential Test Practice | `INACTIVE` | `false` | 1 | 1 | 0 | `17:34:55` – `19:10:26` |
| Synthetic In-Use Test | `IN_USE_TEST_9419859` | In-Use Referential Test Practice | `INACTIVE` | `false` | 0 | 0 | 0 | `17:34:55` – `19:10:26` |
| Synthetic In-Use Test | `IN_USE_TEST_1395775` | In-Use Referential Test Practice | `INACTIVE` | `false` | 1 | 1 | 0 | `17:34:55` – `19:10:26` |
| Synthetic In-Use Test | `IN_USE_TEST_4022231` | In-Use Referential Test Practice | `INACTIVE` | `false` | 1 | 1 | 0 | `17:34:55` – `19:10:26` |
| Synthetic In-Use Test | `IN_USE_TEST_6598477` | In-Use Referential Test Practice | `INACTIVE` | `false` | 1 | 1 | 0 | `17:34:55` – `19:10:26` |
| Synthetic In-Use Test | `IN_USE_TEST_4745734` | In-Use Referential Test Practice | `INACTIVE` | `false` | 1 | 1 | 0 | `17:34:55` – `19:10:26` |
| Synthetic In-Use Test | `IN_USE_TEST_8909256` | In-Use Referential Test Practice | `INACTIVE` | `false` | 1 | 1 | 0 | `17:34:55` – `19:10:26` |
| Synthetic In-Use Test | `IN_USE_TEST_466257` | In-Use Referential Test Practice | `INACTIVE` | `false` | 1 | 1 | 0 | `17:34:55` – `19:10:26` |
| Synthetic In-Use Test | `IN_USE_TEST_2803815` | In-Use Referential Test Practice | `INACTIVE` | `false` | 1 | 1 | 0 | `17:34:55` – `19:10:26` |
| Synthetic In-Use Test | `IN_USE_TEST_1897877` | In-Use Referential Test Practice | `INACTIVE` | `false` | 1 | 1 | 0 | `17:34:55` – `19:10:26` |
| Synthetic In-Use Test | `IN_USE_TEST_1634759` | In-Use Referential Test Practice | `INACTIVE` | `false` | 1 | 1 | 0 | `17:34:55` – `19:10:26` |
| Synthetic In-Use Test | `IN_USE_TEST_2651257` | In-Use Referential Test Practice | `INACTIVE` | `false` | 1 | 1 | 0 | `17:34:55` – `19:10:26` |

- **PROBE_409_89782** ID: `c8f0c30a-4e04-42e6-bc3e-a993e6a3327f` (description: `"Custom type to test 409 conflict"`)
- **PROBE_FK_1795541237103** ID: `108999c5-9e85-489f-8c77-285377750ea6`

---

## C. Doctor Profile & Foreign-Key Dependency Audit

Per `backend/prisma/schema.prisma` (`model ClinicalPracticeType`, lines 2671–2691), `ClinicalPracticeType` has two foreign-key relations:
1. `doctors` (`DoctorProfile[]`)
2. `specialties` (`MasterDataItem[]`)

### Linked `doctor_profiles` (14 Synthetic Rows Total)

1. **`PROBE_409_89782` (1 linked doctor)**
   - `doctor_profiles.id`: `bbcc6274-1077-4acc-9fe5-392544339176`
   - `user_id`: `8b37fffe-43ba-44ab-9dec-1a1ad64df59c`
   - `email`: `probe.409.1795539389802@careid.test`
   - `full_name`: `Dr. Probe 409 Doctor`
   - `verification_status`: `PENDING`
   - `is_deleted`: `false`
   - `appointments`: `0`
   - `created_at`: `2026-11-24 16:56:29.831` (42 ms after `PROBE_409_89782`)
   - **Classification:** **Confirmed Synthetic Test Profile**

2. **`PROBE_FK_1795541237103` (1 linked doctor)**
   - `doctor_profiles.id`: `894349d2-6f77-4969-a54a-1eef7368d4e1`
   - `user_id`: `a56b7427-8a99-4924-bbd9-03cfec57acce`
   - `email`: `probe.fk2.1795541237125@careid.com`
   - `full_name`: `Dr FK Probe 2`
   - `verification_status`: `PENDING`
   - `is_deleted`: `true` (already soft-deleted)
   - `appointments`: `0`
   - `created_at`: `2026-11-24 17:27:17.198` (88 ms after `PROBE_FK_1795541237103`)
   - **Classification:** **Confirmed Synthetic Test Profile**

3. **`IN_USE_TEST_*` (12 linked doctors across 13 rows; `IN_USE_TEST_9419859` has 0)**
   - `email`: `dr.inuse.*@careid.test`
   - `full_name`: `Dr. In-Use Practice Guard`
   - `verification_status`: `PENDING`
   - `is_deleted`: `false`
   - `appointments`: `0`
   - **Classification:** **Confirmed Synthetic Test Profiles**

### Linked `master_data_items` (Specialties)
- All 15 synthetic practice types have **0** active specialties (`master_data_items`).

---

## D. Root Cause Analysis

1. **Historical API Probe & Referential-Guard Test Leakage (Primary Root Cause):**
   On `2026-11-24`, automated or manual API verification scripts authenticated as `admin@careid.test` (`55332dd3-139c-4122-a566-ae1b30a2bab6`) created `PROBE_409_89782`, `PROBE_FK_1795541237103`, and 13 `IN_USE_TEST_*` practice types along with 14 synthetic doctor profiles in `careid_integration_db` to test 409 conflict and FK deletion guards, and left them persisted in the database without post-test teardown.
   - Because `admin.repository.ts` (`findClinicalPracticeTypes` and `findActiveClinicalPracticeTypes`) returns all rows with `isDeleted: false` (and `status: 'ACTIVE'` for the public endpoint), the 2 active `PROBE_*` records appear in Admin Web and public clinical practice type lookups.
2. **Soft-Deleted Doctor Count vs. Hard-Delete FK Mismatch (Secondary Code Root Cause):**
   In `backend/src/modules/admin/infrastructure/database/admin.repository.ts`:
   - `findClinicalPracticeTypes` (lines 2619–2624) counts `doctors: { where: { isDeleted: false } }`, so `PROBE_FK_1795541237103` displays **`Doctors: 0`** in the Admin Web UI because `Dr FK Probe 2` has `is_deleted = true`.
   - However, `deleteClinicalPracticeType` (lines 2864–2871) checks `this.db.doctorProfile.count({ where: { clinicalPracticeType: existing.code } })` **without** filtering `isDeleted: false`, and then performs a hard `.delete()` (line 2883), which triggers a `409 Conflict` / PostgreSQL FK violation because the soft-deleted `doctor_profiles` row still holds `clinical_practice_type = 'PROBE_FK_1795541237103'`.

---

## E. Additional Related Bugs Found During Audit

Live verification and code inspection uncovered three additional issues on `/admin/settings/clinical-practice-types`:

1. **Status Filter `"All Statuses"` Returns Only Active Rows (`4` instead of `17`):**
   - Selecting `All Statuses` in `AdminSystemSettingsPracticeTypes.tsx` issues `GET /api/v1/admin/clinical-practice-types` with no `status` parameter and no `includeInactive=true`.
   - The backend returns only the `4` `ACTIVE` rows unless `status=INACTIVE` is explicitly passed, hiding the `13` `INACTIVE` rows under `"All Statuses"`.
2. **Settings Tab Bar Overflows and Clips at `1280x800`:**
   - In `AdminSystemSettingsGeneral.css` (lines 405–453), `.settings-tabs-card` uses `overflow-x: auto` with `scrollbar-width: none` and `.settings-tabs-list` uses `min-width: max-content` (`1300.5px` wide).
   - At `1280x800` with the 256px sidebar open, `Integrations & Backup` is clipped mid-word (`"Integra"`) and the active `Clinical Practice Types` tab is pushed off-screen to the right with no visible scroll cue or auto-scroll into view.
3. **Mobile (`393x852`) Header Padding & Horizontal Table Scroll:**
   - At `393x852`, the `"Clinical Practice Types Management"` heading/subtitle sits flush against the left edge (`x = 0`) without horizontal padding, and both the tab bar (`1300.5px`) and table (`1228.8px`) require horizontal container scrolling.

---

## F. Automated Checks & Live Browser Verification

### Backend Tests & Build (`D:\careid\backend`)
- `npx jest src/modules/admin/tests/clinical-practice-types.spec.ts` → **PASS (17/17 tests passed)**
- `npm run build` (`nest build`) → **PASS (exit code 0)**

### Admin Web Lint & Build (`D:\careid\Admin_web`)
- `npm run lint` (`oxlint`) → **PASS (0 errors, 411 warnings)**
- `npm run build` (`tsc -b && vite build`) → **PASS (exit code 0)**

### Live Browser Verification (`http://localhost:5174/admin/settings/clinical-practice-types`)
- **Initial Desktop (`1920x1080`) Load:** Rendered 4 `ACTIVE` rows (`PROBE_409_89782`, `PROBE_FK_1795541237103`, `HUMAN_HEALTHCARE`, `VETERINARY_MEDICINE`).
- **Search (`"PROBE"`):** Filtered to 2 matching rows (`PROBE_409_89782`, `PROBE_FK_1795541237103`); clearing restored 4 rows.
- **Status Filter:**
  - `ACTIVE`: 4 rows
  - `INACTIVE`: 13 rows (`IN_USE_TEST_*`)
  - `ALL`: 4 rows (only `ACTIVE` returned by API without `includeInactive=true`)
- **Console / Network Errors:** `0` console errors and `0` failed (`>= 400`) API requests on `/admin/settings/clinical-practice-types`.
- **Database Mutability Check:** `0` rows modified; pre- and post-verification DB counts are identical (`17` practice types, `14` synthetic doctor profiles, `70` canonical active doctors).

---

## G. Code Changes Made

**None.** Per strict instructions:
- No arbitrary `PROBE_*` name-based UI/API exclusions were added.
- No database rows, `doctor_profiles`, or `users` were modified or deleted without approval.

---

## H. Reversible SQL Remediation Plan (Requires Explicit Approval)

Once approved, execute the following transaction in `careid_integration_db` to:
1. Archive a JSON/table backup of all affected rows into `audit_logs` (or a temporary backup table) for full reversibility.
2. Delete the 14 confirmed synthetic `doctor_profiles` rows (all `PENDING`, `0` appointments, `probe.*` / `dr.inuse.*`).
3. Delete the 14 corresponding synthetic `users` rows (only if they have no other domain rows).
4. Delete the 15 confirmed synthetic `clinical_practice_types` rows (`PROBE_409_89782`, `PROBE_FK_1795541237103`, and the 13 `IN_USE_TEST_*` rows).

```sql
-- PRE-CHECK (READ-ONLY): Verify exact target counts before running
SELECT COUNT(*) AS target_practice_types
FROM clinical_practice_types
WHERE is_canonical = false
  AND (code LIKE 'PROBE_%' OR code LIKE 'IN_USE_TEST_%');
-- Expected: 15

SELECT COUNT(*) AS target_doctors
FROM doctor_profiles
WHERE clinical_practice_type IN (
  SELECT code FROM clinical_practice_types
  WHERE is_canonical = false AND (code LIKE 'PROBE_%' OR code LIKE 'IN_USE_TEST_%')
);
-- Expected: 14

-- EXECUTION (RUN ONLY AFTER EXPLICIT USER APPROVAL)
BEGIN;

-- 1. Create reversible backup tables
CREATE TABLE IF NOT EXISTS _backup_bug36_clinical_practice_types AS
SELECT * FROM clinical_practice_types
WHERE is_canonical = false AND (code LIKE 'PROBE_%' OR code LIKE 'IN_USE_TEST_%');

CREATE TABLE IF NOT EXISTS _backup_bug36_doctor_profiles AS
SELECT * FROM doctor_profiles
WHERE clinical_practice_type IN (SELECT code FROM _backup_bug36_clinical_practice_types);

CREATE TABLE IF NOT EXISTS _backup_bug36_users AS
SELECT * FROM users
WHERE id IN (SELECT user_id FROM _backup_bug36_doctor_profiles);

-- 2. Remove FK-dependent synthetic doctor_profiles
DELETE FROM doctor_profiles
WHERE id IN (SELECT id FROM _backup_bug36_doctor_profiles);

-- 3. Remove synthetic user accounts (only those backed up above)
DELETE FROM users
WHERE id IN (SELECT id FROM _backup_bug36_users);

-- 4. Remove synthetic clinical_practice_types
DELETE FROM clinical_practice_types
WHERE id IN (SELECT id FROM _backup_bug36_clinical_practice_types);

COMMIT;

-- POST-CHECK:
SELECT code, display_name, status, is_canonical FROM clinical_practice_types ORDER BY sort_order, code;
-- Expected: Only HUMAN_HEALTHCARE and VETERINARY_MEDICINE (2 rows)
```

### Rollback Plan (If Needed)
```sql
BEGIN;
INSERT INTO clinical_practice_types SELECT * FROM _backup_bug36_clinical_practice_types ON CONFLICT (id) DO NOTHING;
INSERT INTO users SELECT * FROM _backup_bug36_users ON CONFLICT (id) DO NOTHING;
INSERT INTO doctor_profiles SELECT * FROM _backup_bug36_doctor_profiles ON CONFLICT (id) DO NOTHING;
COMMIT;
```

---

## I. Files & Artifacts Referenced

- `D:\careid\backend\src\modules\admin\infrastructure\database\admin.repository.ts`
- `D:\careid\backend\src\modules\admin\application\use-cases\admin.service.ts`
- `D:\careid\backend\src\modules\admin\presentation\controllers\clinical-practice-type.controller.ts`
- `D:\careid\backend\src\modules\admin\presentation\controllers\admin.controller.ts`
- `D:\careid\backend\prisma\schema.prisma`
- `D:\careid\Admin_web\src\components\settings\AdminSystemSettingsPracticeTypes.tsx`
- `D:\careid\Admin_web\src\components\settings\AdminSystemSettingsGeneral.css`
- Live browser screenshots (read-only verification):
  - `1920x1080`: `C:\Users\biswa\.gemini\antigravity\brain\3f899bb1-31bb-4d84-b52e-aaffd0701348\browser_sandbox\screenshots\step_12_shot_1.png`
  - `1280x800`: `C:\Users\biswa\.gemini\antigravity\brain\3f899bb1-31bb-4d84-b52e-aaffd0701348\browser_sandbox\screenshots\step_14_shot_1.png`
  - `393x852`: `C:\Users\biswa\.gemini\antigravity\brain\3f899bb1-31bb-4d84-b52e-aaffd0701348\browser_sandbox\screenshots\step_16_shot_1.png`

---

## J. Final Verdict

**`NEEDS APPROVAL`**  
All 15 non-canonical `PROBE_*` / `IN_USE_TEST_*` practice types and their 14 linked `doctor_profiles` / `users` rows are confirmed synthetic test artifacts with zero real appointments or canonical clinical dependencies. Database cleanup awaits explicit approval to execute the reversible SQL remediation plan in Section H.
