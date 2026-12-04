-- Additive, idempotent migration adding missing family_member_id foreign key constraints
-- for medical_records, prescriptions, and treatment_offers to align PostgreSQL with schema.prisma.
-- Preserves all existing NULL family_member_id rows (zero UPDATE/DELETE/DROP/TRUNCATE).

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'medical_records_family_member_id_fkey') THEN
    ALTER TABLE "medical_records"
      ADD CONSTRAINT "medical_records_family_member_id_fkey"
      FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'prescriptions_family_member_id_fkey') THEN
    ALTER TABLE "prescriptions"
      ADD CONSTRAINT "prescriptions_family_member_id_fkey"
      FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'treatment_offers_family_member_id_fkey') THEN
    ALTER TABLE "treatment_offers"
      ADD CONSTRAINT "treatment_offers_family_member_id_fkey"
      FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;
