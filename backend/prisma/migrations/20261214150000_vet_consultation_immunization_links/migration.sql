-- Additive migration: link veterinary clinical encounters & vaccinations to appointments,
-- add vaccination dose, provenance source, doctor_id, and updated_at timestamps.
-- Zero destructive operations; all historical records preserved untouched.

ALTER TABLE "pet_clinical_records"
  ADD COLUMN IF NOT EXISTS "appointment_id" TEXT,
  ADD COLUMN IF NOT EXISTS "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP;

CREATE UNIQUE INDEX IF NOT EXISTS "pet_clinical_records_appointment_id_key"
  ON "pet_clinical_records"("appointment_id");

CREATE INDEX IF NOT EXISTS "pet_clinical_records_appointment_id_idx"
  ON "pet_clinical_records"("appointment_id");

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'pet_clinical_records_appointment_id_fkey'
  ) THEN
    ALTER TABLE "pet_clinical_records"
      ADD CONSTRAINT "pet_clinical_records_appointment_id_fkey"
      FOREIGN KEY ("appointment_id") REFERENCES "appointments"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

ALTER TABLE "pet_vaccinations"
  ADD COLUMN IF NOT EXISTS "dose" TEXT,
  ADD COLUMN IF NOT EXISTS "doctor_id" TEXT,
  ADD COLUMN IF NOT EXISTS "appointment_id" TEXT,
  ADD COLUMN IF NOT EXISTS "clinical_record_id" TEXT,
  ADD COLUMN IF NOT EXISTS "source" TEXT NOT NULL DEFAULT 'LEGACY_UNKNOWN',
  ADD COLUMN IF NOT EXISTS "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP;

CREATE INDEX IF NOT EXISTS "pet_vaccinations_doctor_id_idx"
  ON "pet_vaccinations"("doctor_id");

CREATE INDEX IF NOT EXISTS "pet_vaccinations_appointment_id_idx"
  ON "pet_vaccinations"("appointment_id");

CREATE INDEX IF NOT EXISTS "pet_vaccinations_clinical_record_id_idx"
  ON "pet_vaccinations"("clinical_record_id");

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'pet_vaccinations_appointment_id_fkey'
  ) THEN
    ALTER TABLE "pet_vaccinations"
      ADD CONSTRAINT "pet_vaccinations_appointment_id_fkey"
      FOREIGN KEY ("appointment_id") REFERENCES "appointments"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'pet_vaccinations_clinical_record_id_fkey'
  ) THEN
    ALTER TABLE "pet_vaccinations"
      ADD CONSTRAINT "pet_vaccinations_clinical_record_id_fkey"
      FOREIGN KEY ("clinical_record_id") REFERENCES "pet_clinical_records"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;
