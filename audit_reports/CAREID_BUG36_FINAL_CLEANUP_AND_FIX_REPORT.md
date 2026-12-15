# CareID — Bug #36 Final Cleanup and Fix Report

**Date:** 2026-12-16  
**Environment:** Local Integration Only (`careid_integration_db`, `http://localhost:5174`, `http://localhost:3001/api/v1`)  
**Previous Audit:** [CAREID_CLINICAL_PRACTICE_TYPES_PROBE_AUDIT_AND_FIX_REPORT.md](file:///D:/careid/audit_reports/CAREID_CLINICAL_PRACTICE_TYPES_PROBE_AUDIT_AND_FIX_REPORT.md)

---

## Final Status Table

| Task | Status |
|---|---|
| Synthetic Data Cleanup | **PASS** |
| Doctor Count + Deletion | **PASS** |
| All Statuses Filter | **PASS** |
| Settings Tabs Layout | **PASS** |
| Database Integrity | **PASS** |
| Rollback Verification | **PASS** |

---

## 1. Executive Summary

PDF Bug #36 (*"Clinical Practice Types settings display historical synthetic test records such as `PROBE_409_*`"*) has been resolved end-to-end in the local integration environment:
1. **Safe Database Cleanup:** All **15 confirmed synthetic `clinical_practice_types`** (`2` active `PROBE_*` + `13` inactive `IN_USE_TEST_*`) and their **14 linked synthetic `doctor_profiles`** and **14 synthetic `users`** accounts were safely soft-deleted/deactivated inside a PostgreSQL transaction after external JSON + SHA-256 checksum backups and in-DB `_backup_bug36_*` tables were created and verified.
2. **Doctor Count & Deletion Consistency:** `AdminRepository` now consistently distinguishes active vs. archived/soft-deleted doctor references (`archivedDoctorCount`) and blocks permanent deletion with an accurate `409 Conflict` explanation when either active or soft-deleted historical references exist. Six new regression tests were added (`23/23` passing).
3. **`All Statuses` Filter Fix:** `AdminSystemSettingsPracticeTypes` and `clinicalPracticeTypeService` now pass `includeInactive=true` when `All Statuses` is selected, returning both active and inactive non-deleted records.
4. **Settings Tab Layout Fix:** `AdminSystemSettingsGeneral.css` was updated so the 7 Settings tabs wrap cleanly across desktop (`1920x1080`, `1280x800`), tablet (`768x1024`), and mobile (`393x852`, `360x800`) without clipping or off-screen tab loss.

---

## 2. Database & Environment Confirmation

- **Database:** `careid_integration_db` (verified via `SELECT current_database();` in `careid-integration-postgres`)
- **Docker Compose:** `D:\careid\docker-compose.integration.yml` (rebuilt only `backend` and `admin-web`; PostgreSQL and volumes untouched)
- **Production:** Untouched.

---

## 3. Exact Synthetic Record IDs Cleaned

| Table | Count | Exact IDs / Scope |
|---|---:|---|
| `clinical_practice_types` | 15 | `c8f0c30a-4e04-42e6-bc3e-a993e6a3327f` (`PROBE_409_89782`), `108999c5-9e85-489f-8c77-285377750ea6` (`PROBE_FK_1795541237103`), and 13 `IN_USE_TEST_*` rows (`cad3614c-...`, `e29a23f4-...`, `c4dbe943-...`, `e4e2075c-...`, `29f03982-...`, `fbb5a59e-...`, `8e310242-...`, `c5699547-...`, `6fa79002-...`, `6bf9baea-...`, `9373d6a2-...`, `3f9aa9a3-...`, `24e71c76-...`) |
| `doctor_profiles` | 14 | `bbcc6274-1077-4acc-9fe5-392544339176` (`Dr. Probe 409 Doctor`), `894349d2-6f77-4969-a54a-1eef7368d4e1` (`Dr FK Probe 2`), and 12 `Dr. In-Use Practice Guard` profiles |
| `users` | 14 | `8b37fffe-43ba-44ab-9dec-1a1ad64df59c`, `a56b7427-8a99-4924-bbd9-03cfec57acce`, and 12 `dr.inuse.*@careid.test` accounts |

All canonical types (`HUMAN_HEALTHCARE` and `VETERINARY_MEDICINE`) and all 70 canonical doctors (`39` + `31`) were preserved untouched.

---

## 4. Dependency Audit

All foreign keys referencing `clinical_practice_types` and `doctor_profiles` were queried via `information_schema.table_constraints` and verified against the 15 synthetic types and 14 synthetic doctors:
- `appointments`: `0`
- `prescriptions`: `0`
- `medical_encounters`: `0`
- `doctor_facilities`: `0`
- `doctor_schedule_slots`: `0`
- `doctor_ratings`: `0`
- `conversations`: `0`
- `treatment_offers`: `0`
- `cash_discount_requests`: `0`
- `doctor_documents`: `0`
- `master_data_items`: `0`
- `doctor_audit_logs`: `14` (creation audit logs preserved intact)

---

## 5. Backup Location & Verification

External JSON backups + SHA-256 checksums stored in `D:\careid\audit_reports\bug36_backup\`:
- `clinical_practice_types.json` — `15` rows, `8091` bytes, SHA-256 `428F95F062CDA3C854A2FE0F29EF9372C9696E1203F07AB052230220D78082F1`
- `doctor_profiles.json` — `14` rows, `14660` bytes, SHA-256 `E66C58AD8E2723DA1A9D2C31C4983C30B506E8B984DAA3E5C8680ABB441BDC8B`
- `users.json` — `14` rows, `5628` bytes, SHA-256 `FAD85D928FBF4C8B7BFBE8161E2FDBD7F1E0F5CF0181DE03EE2DD10EAF5D51D7`
- `doctor_audit_logs.json` — `14` rows, `4549` bytes, SHA-256 `04340A3328F38A27395CA05CBACC48DB626FB2F00D3FF4057045DEC7015CA728`
- `backup_manifest.json` — manifest of row counts, byte sizes, and SHA-256 hashes
- `rollback.sql` — verified transactional SQL restoring `status`, `is_deleted`, `deleted_at`, and `updated_at` from `_backup_bug36_*` tables

---

## 6. Cleanup Operations Performed

Executed inside a single `BEGIN; ... COMMIT;` transaction in `careid_integration_db`:
1. Created `_backup_bug36_clinical_practice_types` (15 rows), `_backup_bug36_doctor_profiles` (14 rows), and `_backup_bug36_users` (14 rows).
2. Soft-deleted the 15 synthetic `clinical_practice_types` (`status = 'INACTIVE'`, `is_deleted = true`, `deleted_at = NOW()`).
3. Soft-deleted the 14 synthetic `doctor_profiles` (`is_deleted = true`, `deleted_at = COALESCE(deleted_at, NOW())`).
4. Deactivated the 14 synthetic `users` (`status = 'INACTIVE'`).
5. Zero `DELETE` or `TRUNCATE` statements used; all FK references and audit logs preserved.

---

## 7. Before / After Database Integrity Counts

| Metric | Before | After | Delta / Status |
|---|---:|---:|---|
| `clinical_practice_types` (total) | 17 | 17 | Preserved |
| `clinical_practice_types` (`ACTIVE`, `is_deleted = false`) | 4 | **2** | -2 synthetic probes |
| `clinical_practice_types` (`INACTIVE`, `is_deleted = false`) | 13 | **0** | -13 synthetic tests |
| `clinical_practice_types` (`is_deleted = true`) | 0 | **15** | +15 archived |
| `doctor_profiles` (total) | 84 | 84 | Preserved |
| `doctor_profiles` (`is_deleted = false`) | 83 | **70** | 70 canonical doctors preserved |
| `doctor_profiles` (`is_deleted = true`) | 1 | **14** | +13 synthetic doctors archived |
| `users` (total) | 880 | 880 | Preserved |
| `users` (`ACTIVE`) | 879 | **865** | -14 synthetic accounts |
| `users` (`!= ACTIVE`) | 1 | **15** | +14 synthetic accounts deactivated |
| `appointments` (total) | 110 | 110 | Unchanged |
| `prescriptions` (total) | 143 | 143 | Unchanged |
| `medical_encounters` (total) | 109 | 109 | Unchanged |
| `audit_logs` (total) | 9618 | 9618 | Unchanged |
| `doctor_audit_logs` (total) | 107 | 107 | Unchanged |

---

## 8–11. Code & UI Fixes Implemented

- **Doctor Count (`admin.repository.ts`):** `findClinicalPracticeTypes` preserves `_count.doctors` (`isDeleted: false`) as active doctor count and attaches `archivedDoctorCount` via `doctorProfile.groupBy` (`isDeleted: true`) when available.
- **Deletion Behavior (`admin.repository.ts`):** `deleteClinicalPracticeType` separately checks active (`isDeleted: false`) vs. archived (`isDeleted: true`) doctor and specialty references, throwing `409 Conflict` with an explicit active-count or archived-reference explanation without bypassing FK constraints.
- **`All Statuses` Filter (`clinicalPracticeTypeService.ts` + `AdminSystemSettingsPracticeTypes.tsx`):** Passes `includeInactive=true` when `statusFilter === 'ALL'`, and adds a subtle hover tooltip on the Doctors cell when `archivedDoctorCount > 0`.
- **Settings Tabs Layout (`AdminSystemSettingsGeneral.css`):** Changed `.settings-tabs-card` (`overflow-x: visible`) and `.settings-tabs-list` (`flex-wrap: wrap`, removed `min-width: max-content`) with `.settings-tab-btn` (`flex: 1 1 auto`) so all 7 tabs stay visible, unclipped, and keyboard-navigable across all viewports.

---

## 12. Files Modified

- `D:\careid\backend\src\modules\admin\infrastructure\database\admin.repository.ts`
- `D:\careid\backend\src\modules\admin\tests\clinical-practice-types.spec.ts`
- `D:\careid\Admin_web\src\services\clinicalPracticeTypeService.ts`
- `D:\careid\Admin_web\src\components\settings\AdminSystemSettingsPracticeTypes.tsx`
- `D:\careid\Admin_web\src\components\settings\AdminSystemSettingsGeneral.css`
- `D:\careid\audit_reports\bug36_backup\*` (backup & rollback artifacts)
- `D:\careid\audit_reports\CAREID_BUG36_FINAL_CLEANUP_AND_FIX_REPORT.md`

---

## 13. Backend Test Results

- `cd D:\careid\backend; npx jest src/modules/admin/tests/clinical-practice-types.spec.ts` → **PASS (23/23 tests passed)**, covering original 17 cases + 6 new regression cases (zero refs, 1 active ref, 1 soft-deleted ref, mixed refs, permitted deletion, blocked deletion).
- `npm run build` (`nest build`) → **PASS (exit code 0)**.

---

## 14. Frontend Test & Build Results

- `cd D:\careid\Admin_web; npm run lint` (`oxlint`) → **PASS (0 errors, 411 warnings)**.
- `npm run build` (`tsc -b && vite build`) → **PASS (exit code 0)**.

---

## 15. Live Browser Verification & Screenshots

Verified live on `http://localhost:5174/admin/settings/clinical-practice-types` after rebuilding `backend` and `admin-web` containers:
- Only `HUMAN_HEALTHCARE` (`Doctors: 39`, `Specialties: 32`, `ACTIVE`) and `VETERINARY_MEDICINE` (`Doctors: 31`, `Specialties: 1`, `ACTIVE`) displayed. Zero `PROBE_*` or `IN_USE_TEST_*` rows visible.
- `All Statuses` (`?includeInactive=true` -> `200`), `Active` (`?status=ACTIVE` -> `200`), `Inactive` (`?status=INACTIVE` -> `200`, 0 rows) verified.
- Search (`Veterinary` -> 1 row; `PROBE` -> 0 rows; clear -> 2 rows) verified.
- All 7 Settings tabs visible without clipping and keyboard-focusable (`Tab` / `Shift+Tab`) at:
  - `1920x1080`: `C:\Users\biswa\.gemini\antigravity\brain\e907aa92-63d5-4d8c-b3a1-2756cb69bdcf\browser_sandbox\screenshots\step_25_shot_1.png`
  - `1280x800`: `C:\Users\biswa\.gemini\antigravity\brain\e907aa92-63d5-4d8c-b3a1-2756cb69bdcf\browser_sandbox\screenshots\step_17_shot_1.png`
  - `768x1024`: `C:\Users\biswa\.gemini\antigravity\brain\e907aa92-63d5-4d8c-b3a1-2756cb69bdcf\browser_sandbox\screenshots\step_19_shot_1.png`
  - `393x852`: `C:\Users\biswa\.gemini\antigravity\brain\e907aa92-63d5-4d8c-b3a1-2756cb69bdcf\browser_sandbox\screenshots\step_21_shot_1.png`
  - `360x800`: `C:\Users\biswa\.gemini\antigravity\brain\e907aa92-63d5-4d8c-b3a1-2756cb69bdcf\browser_sandbox\screenshots\step_23_shot_1.png`
- `0` console errors; `0` unexpected failed requests.

---

## 16. Rollback Instructions

To restore the exact pre-cleanup database state in `careid_integration_db`:
```powershell
Get-Content D:\careid\audit_reports\bug36_backup\rollback.sql -Raw | docker exec -i careid-integration-postgres psql -U careid_test_user -d careid_integration_db
```

---

## 17. Remaining Risks / Notes

- None for PDF Bug #36. The `_backup_bug36_*` tables and `D:\careid\audit_reports\bug36_backup\` files remain available for rollback if ever needed.
