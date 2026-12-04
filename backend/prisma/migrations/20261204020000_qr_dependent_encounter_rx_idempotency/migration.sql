-- Strictly additive, idempotent migration for R4/R5/R6/R7/R9
-- Preserves all existing rows (zero DROP/TRUNCATE/UPDATE/DELETE).

ALTER TYPE "QrEntityType" ADD VALUE IF NOT EXISTS 'DEPENDENT_IDENTITY';
ALTER TYPE "QrEntityType" ADD VALUE IF NOT EXISTS 'APPOINTMENT';

ALTER TABLE "qr_codes"
  ADD COLUMN IF NOT EXISTS "family_member_id" TEXT;

CREATE INDEX IF NOT EXISTS "qr_codes_family_member_id_idx"
  ON "qr_codes"("family_member_id");

CREATE INDEX IF NOT EXISTS "qr_codes_owner_id_family_member_id_entity_type_environment_status_idx"
  ON "qr_codes"("owner_id", "family_member_id", "entity_type", "environment", "status");

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'qr_codes_family_member_id_fkey') THEN
    ALTER TABLE "qr_codes"
      ADD CONSTRAINT "qr_codes_family_member_id_fkey"
      FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

ALTER TABLE "medical_encounters"
  ADD COLUMN IF NOT EXISTS "appointment_id" TEXT,
  ADD COLUMN IF NOT EXISTS "doctor_profile_id" TEXT;

CREATE UNIQUE INDEX IF NOT EXISTS "medical_encounters_appointment_id_key"
  ON "medical_encounters"("appointment_id");

CREATE INDEX IF NOT EXISTS "medical_encounters_doctor_profile_id_idx"
  ON "medical_encounters"("doctor_profile_id");

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'medical_encounters_appointment_id_fkey') THEN
    ALTER TABLE "medical_encounters"
      ADD CONSTRAINT "medical_encounters_appointment_id_fkey"
      FOREIGN KEY ("appointment_id") REFERENCES "appointments"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'medical_encounters_doctor_profile_id_fkey') THEN
    ALTER TABLE "medical_encounters"
      ADD CONSTRAINT "medical_encounters_doctor_profile_id_fkey"
      FOREIGN KEY ("doctor_profile_id") REFERENCES "doctor_profiles"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

ALTER TABLE "prescriptions"
  ADD COLUMN IF NOT EXISTS "encounter_id" TEXT,
  ADD COLUMN IF NOT EXISTS "idempotency_key" TEXT;

CREATE INDEX IF NOT EXISTS "prescriptions_encounter_id_idx"
  ON "prescriptions"("encounter_id");

CREATE UNIQUE INDEX IF NOT EXISTS "prescriptions_doctor_id_idempotency_key_key"
  ON "prescriptions"("doctor_id", "idempotency_key");

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'prescriptions_encounter_id_fkey') THEN
    ALTER TABLE "prescriptions"
      ADD CONSTRAINT "prescriptions_encounter_id_fkey"
      FOREIGN KEY ("encounter_id") REFERENCES "medical_encounters"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;
