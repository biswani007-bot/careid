-- Additive migration: support multiple emergency contacts per patient profile,
-- single primary contact (partial unique index), and duplicate phone prevention per profile.
-- All existing emergency_contacts rows are preserved and marked is_primary = true.

ALTER TABLE "emergency_contacts"
  ADD COLUMN IF NOT EXISTS "is_primary" BOOLEAN NOT NULL DEFAULT true;

ALTER TABLE "emergency_contacts"
  ALTER COLUMN "is_primary" SET DEFAULT false;

-- Drop old 1:1 unique constraint/index on patient_profile_id
ALTER TABLE "emergency_contacts"
  DROP CONSTRAINT IF EXISTS "emergency_contacts_patient_profile_id_key";
DROP INDEX IF EXISTS "emergency_contacts_patient_profile_id_key";

-- Non-unique index for lookups
CREATE INDEX IF NOT EXISTS "emergency_contacts_patient_profile_id_idx"
  ON "emergency_contacts"("patient_profile_id");

-- Enforce at most one primary emergency contact per patient profile
CREATE UNIQUE INDEX IF NOT EXISTS "emergency_contacts_primary_per_patient_key"
  ON "emergency_contacts"("patient_profile_id")
  WHERE "is_primary" = true;

-- Prevent duplicate phone numbers for the same patient profile
CREATE UNIQUE INDEX IF NOT EXISTS "emergency_contacts_patient_phone_key"
  ON "emergency_contacts"("patient_profile_id", "phone");
