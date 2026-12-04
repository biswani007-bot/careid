-- Drop single-policy-per-patient unique index
DROP INDEX IF EXISTS "insurance_policies_patient_profile_id_key";

-- Add multi-policy & document linkage columns
ALTER TABLE "insurance_policies"
  ADD COLUMN IF NOT EXISTS "insurance_type" TEXT,
  ADD COLUMN IF NOT EXISTS "is_primary" BOOLEAN,
  ADD COLUMN IF NOT EXISTS "attachment_id" TEXT,
  ADD COLUMN IF NOT EXISTS "document_url" TEXT,
  ADD COLUMN IF NOT EXISTS "document_name" TEXT,
  ADD COLUMN IF NOT EXISTS "document_mime_type" TEXT,
  ADD COLUMN IF NOT EXISTS "back_attachment_id" TEXT,
  ADD COLUMN IF NOT EXISTS "back_document_url" TEXT,
  ADD COLUMN IF NOT EXISTS "back_document_name" TEXT,
  ADD COLUMN IF NOT EXISTS "back_document_mime_type" TEXT;

-- Add lookup index for active policies per patient
CREATE INDEX IF NOT EXISTS "insurance_policies_patient_profile_id_is_deleted_idx"
  ON "insurance_policies"("patient_profile_id", "is_deleted");
