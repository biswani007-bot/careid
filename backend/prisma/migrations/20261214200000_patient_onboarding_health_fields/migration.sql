-- Additive migration: patient-reported onboarding health information fields
-- Keeps patient-reported history strictly isolated from clinician-authored records/prescriptions.

ALTER TABLE "patient_profiles"
  ADD COLUMN IF NOT EXISTS "height_cm" DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS "weight_kg" DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS "current_medications" JSONB NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS "previous_surgeries" JSONB NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS "family_health_history" TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[];
