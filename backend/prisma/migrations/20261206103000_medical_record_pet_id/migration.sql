-- Add optional pet_id ownership column to medical_records for PET destination isolation
ALTER TABLE "medical_records" ADD COLUMN IF NOT EXISTS "pet_id" TEXT;
CREATE INDEX IF NOT EXISTS "medical_records_pet_id_idx" ON "medical_records"("pet_id");
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'medical_records_pet_id_fkey'
  ) THEN
    ALTER TABLE "medical_records" ADD CONSTRAINT "medical_records_pet_id_fkey"
    FOREIGN KEY ("pet_id") REFERENCES "pets"("id") ON DELETE CASCADE ON UPDATE CASCADE;
  END IF;
END $$;
