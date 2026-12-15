-- Rollback SQL for CareID Bug #36 Synthetic Data Cleanup
-- Restores exact pre-cleanup state from _backup_bug36_* tables in careid_integration_db.

BEGIN;

UPDATE clinical_practice_types t
SET status     = b.status,
    is_deleted = b.is_deleted,
    deleted_at = b.deleted_at,
    updated_at = b.updated_at
FROM _backup_bug36_clinical_practice_types b
WHERE t.id = b.id;

UPDATE doctor_profiles t
SET is_deleted = b.is_deleted,
    deleted_at = b.deleted_at,
    updated_at = b.updated_at
FROM _backup_bug36_doctor_profiles b
WHERE t.id = b.id;

UPDATE users t
SET status     = b.status,
    updated_at = b.updated_at
FROM _backup_bug36_users b
WHERE t.id = b.id;

COMMIT;
