-- Proposed Migration: doctor_consultation_services & appointment price/service snapshot
-- Backward compatible: all new columns on appointments are nullable or have defaults.
-- Rollback strategy:
--   ALTER TABLE "appointments" DROP CONSTRAINT IF EXISTS "appointments_consultation_service_id_fkey";
--   ALTER TABLE "appointments" DROP COLUMN IF EXISTS "consultation_service_id",
--     DROP COLUMN IF EXISTS "booked_price",
--     DROP COLUMN IF EXISTS "booked_currency",
--     DROP COLUMN IF EXISTS "booked_service_name",
--     DROP COLUMN IF EXISTS "booked_service_description",
--     DROP COLUMN IF EXISTS "timezone";
--   DROP TABLE IF EXISTS "doctor_consultation_services";

CREATE TABLE IF NOT EXISTS "doctor_consultation_services" (
  "id" TEXT NOT NULL,
  "doctor_profile_id" TEXT NOT NULL,
  "facility_id" TEXT,
  "name" VARCHAR(150) NOT NULL,
  "consultation_type" VARCHAR(50) NOT NULL,
  "duration_minutes" INTEGER NOT NULL,
  "price" DECIMAL(12,2) NOT NULL,
  "currency" VARCHAR(10) NOT NULL DEFAULT 'USD',
  "practice_type" VARCHAR(50) NOT NULL DEFAULT 'HUMAN_HEALTHCARE',
  "description" TEXT,
  "preparation_instructions" TEXT,
  "is_active" BOOLEAN NOT NULL DEFAULT true,
  "is_deleted" BOOLEAN NOT NULL DEFAULT false,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "doctor_consultation_services_pkey" PRIMARY KEY ("id")
);

CREATE INDEX IF NOT EXISTS "doctor_consultation_services_doctor_profile_id_is_active_is_deleted_idx"
  ON "doctor_consultation_services"("doctor_profile_id", "is_active", "is_deleted");

CREATE INDEX IF NOT EXISTS "doctor_consultation_services_practice_type_idx"
  ON "doctor_consultation_services"("practice_type");

ALTER TABLE "doctor_consultation_services"
  ADD CONSTRAINT "doctor_consultation_services_doctor_profile_id_fkey"
  FOREIGN KEY ("doctor_profile_id") REFERENCES "doctor_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "doctor_consultation_services"
  ADD CONSTRAINT "doctor_consultation_services_facility_id_fkey"
  FOREIGN KEY ("facility_id") REFERENCES "facilities"("id") ON DELETE SET NULL ON UPDATE CASCADE;

ALTER TABLE "appointments"
  ADD COLUMN IF NOT EXISTS "consultation_service_id" TEXT,
  ADD COLUMN IF NOT EXISTS "booked_price" DECIMAL(12,2),
  ADD COLUMN IF NOT EXISTS "booked_currency" VARCHAR(10),
  ADD COLUMN IF NOT EXISTS "booked_service_name" VARCHAR(150),
  ADD COLUMN IF NOT EXISTS "booked_service_description" TEXT,
  ADD COLUMN IF NOT EXISTS "timezone" VARCHAR(64) DEFAULT 'UTC';

CREATE INDEX IF NOT EXISTS "appointments_consultation_service_id_idx"
  ON "appointments"("consultation_service_id");

ALTER TABLE "appointments"
  ADD CONSTRAINT "appointments_consultation_service_id_fkey"
  FOREIGN KEY ("consultation_service_id") REFERENCES "doctor_consultation_services"("id") ON DELETE SET NULL ON UPDATE CASCADE;
