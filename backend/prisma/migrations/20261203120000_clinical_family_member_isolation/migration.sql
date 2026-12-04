-- Non-destructive additive clinical subject isolation migration (F1)
-- Preserves all existing legacy rows with family_member_id = NULL (zero UPDATE/DELETE/DROP/TRUNCATE).

-- 1. Add nullable family_member_id + provenance/verification columns where missing
ALTER TABLE "medical_reports"
  ADD COLUMN IF NOT EXISTS "family_member_id" TEXT,
  ADD COLUMN IF NOT EXISTS "source_type" TEXT,
  ADD COLUMN IF NOT EXISTS "is_verified" BOOLEAN;

ALTER TABLE "ocr_documents"
  ADD COLUMN IF NOT EXISTS "family_member_id" TEXT;

ALTER TABLE "medical_records"
  ADD COLUMN IF NOT EXISTS "source_type" TEXT,
  ADD COLUMN IF NOT EXISTS "is_verified" BOOLEAN;

ALTER TABLE "medical_attachments"
  ADD COLUMN IF NOT EXISTS "family_member_id" TEXT;

ALTER TABLE "vaccination_records"
  ADD COLUMN IF NOT EXISTS "family_member_id" TEXT;

ALTER TABLE "patient_referrals"
  ADD COLUMN IF NOT EXISTS "family_member_id" TEXT;

ALTER TABLE "dental_records"
  ADD COLUMN IF NOT EXISTS "family_member_id" TEXT;

ALTER TABLE "vision_records"
  ADD COLUMN IF NOT EXISTS "family_member_id" TEXT;

ALTER TABLE "laboratory_reports"
  ADD COLUMN IF NOT EXISTS "family_member_id" TEXT,
  ADD COLUMN IF NOT EXISTS "source_type" TEXT,
  ADD COLUMN IF NOT EXISTS "is_verified" BOOLEAN;

ALTER TABLE "prescriptions"
  ADD COLUMN IF NOT EXISTS "appointment_id" TEXT,
  ADD COLUMN IF NOT EXISTS "title" TEXT,
  ADD COLUMN IF NOT EXISTS "diagnosis" TEXT,
  ADD COLUMN IF NOT EXISTS "facility_name" TEXT,
  ADD COLUMN IF NOT EXISTS "source_type" TEXT,
  ADD COLUMN IF NOT EXISTS "is_verified" BOOLEAN;

-- 2. Add composite and single-column indexes for strict SELF (NULL) and FAMILY_MEMBER (<id>) queries
CREATE INDEX IF NOT EXISTS "medical_reports_patient_profile_id_family_member_id_idx" ON "medical_reports"("patient_profile_id", "family_member_id");
CREATE INDEX IF NOT EXISTS "medical_reports_family_member_id_idx" ON "medical_reports"("family_member_id");

CREATE INDEX IF NOT EXISTS "ocr_documents_patient_profile_id_family_member_id_idx" ON "ocr_documents"("patient_profile_id", "family_member_id");
CREATE INDEX IF NOT EXISTS "ocr_documents_family_member_id_idx" ON "ocr_documents"("family_member_id");

CREATE INDEX IF NOT EXISTS "medical_records_patient_profile_id_family_member_id_idx" ON "medical_records"("patient_profile_id", "family_member_id");
CREATE INDEX IF NOT EXISTS "medical_records_family_member_id_idx" ON "medical_records"("family_member_id");

CREATE INDEX IF NOT EXISTS "medical_attachments_patient_profile_id_family_member_id_idx" ON "medical_attachments"("patient_profile_id", "family_member_id");
CREATE INDEX IF NOT EXISTS "medical_attachments_family_member_id_idx" ON "medical_attachments"("family_member_id");

CREATE INDEX IF NOT EXISTS "vaccination_records_patient_profile_id_family_member_id_idx" ON "vaccination_records"("patient_profile_id", "family_member_id");
CREATE INDEX IF NOT EXISTS "vaccination_records_family_member_id_idx" ON "vaccination_records"("family_member_id");

CREATE INDEX IF NOT EXISTS "appointments_patient_profile_id_family_member_id_idx" ON "appointments"("patient_profile_id", "family_member_id");
CREATE INDEX IF NOT EXISTS "appointments_family_member_id_idx" ON "appointments"("family_member_id");

CREATE INDEX IF NOT EXISTS "patient_referrals_patient_id_family_member_id_idx" ON "patient_referrals"("patient_id", "family_member_id");
CREATE INDEX IF NOT EXISTS "patient_referrals_family_member_id_idx" ON "patient_referrals"("family_member_id");

CREATE INDEX IF NOT EXISTS "treatment_offers_patient_profile_id_family_member_id_idx" ON "treatment_offers"("patient_profile_id", "family_member_id");
CREATE INDEX IF NOT EXISTS "treatment_offers_family_member_id_idx" ON "treatment_offers"("family_member_id");

CREATE INDEX IF NOT EXISTS "dental_records_patient_profile_id_family_member_id_idx" ON "dental_records"("patient_profile_id", "family_member_id");
CREATE INDEX IF NOT EXISTS "dental_records_family_member_id_idx" ON "dental_records"("family_member_id");

CREATE INDEX IF NOT EXISTS "vision_records_patient_profile_id_family_member_id_idx" ON "vision_records"("patient_profile_id", "family_member_id");
CREATE INDEX IF NOT EXISTS "vision_records_family_member_id_idx" ON "vision_records"("family_member_id");

CREATE INDEX IF NOT EXISTS "laboratory_reports_patient_profile_id_family_member_id_idx" ON "laboratory_reports"("patient_profile_id", "family_member_id");
CREATE INDEX IF NOT EXISTS "laboratory_reports_family_member_id_idx" ON "laboratory_reports"("family_member_id");

CREATE INDEX IF NOT EXISTS "prescriptions_patient_profile_id_family_member_id_idx" ON "prescriptions"("patient_profile_id", "family_member_id");
CREATE INDEX IF NOT EXISTS "prescriptions_family_member_id_idx" ON "prescriptions"("family_member_id");
CREATE INDEX IF NOT EXISTS "prescriptions_appointment_id_idx" ON "prescriptions"("appointment_id");

-- 3. Add idempotent foreign key constraints referencing family_members(id) ON DELETE SET NULL
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'medical_reports_family_member_id_fkey') THEN
    ALTER TABLE "medical_reports"
      ADD CONSTRAINT "medical_reports_family_member_id_fkey"
      FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'ocr_documents_family_member_id_fkey') THEN
    ALTER TABLE "ocr_documents"
      ADD CONSTRAINT "ocr_documents_family_member_id_fkey"
      FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'medical_attachments_family_member_id_fkey') THEN
    ALTER TABLE "medical_attachments"
      ADD CONSTRAINT "medical_attachments_family_member_id_fkey"
      FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'vaccination_records_family_member_id_fkey') THEN
    ALTER TABLE "vaccination_records"
      ADD CONSTRAINT "vaccination_records_family_member_id_fkey"
      FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'patient_referrals_family_member_id_fkey') THEN
    ALTER TABLE "patient_referrals"
      ADD CONSTRAINT "patient_referrals_family_member_id_fkey"
      FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'dental_records_family_member_id_fkey') THEN
    ALTER TABLE "dental_records"
      ADD CONSTRAINT "dental_records_family_member_id_fkey"
      FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'vision_records_family_member_id_fkey') THEN
    ALTER TABLE "vision_records"
      ADD CONSTRAINT "vision_records_family_member_id_fkey"
      FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'laboratory_reports_family_member_id_fkey') THEN
    ALTER TABLE "laboratory_reports"
      ADD CONSTRAINT "laboratory_reports_family_member_id_fkey"
      FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;
