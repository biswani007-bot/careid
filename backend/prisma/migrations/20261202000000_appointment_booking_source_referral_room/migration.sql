-- Add RETURNED value to ReferralStatus enum
ALTER TYPE "ReferralStatus" ADD VALUE IF NOT EXISTS 'RETURNED';

-- Create AppointmentBookingSource enum safely
DO $$
BEGIN
  CREATE TYPE "AppointmentBookingSource" AS ENUM ('DIRECT', 'REFERRAL', 'LEGACY_UNKNOWN');
EXCEPTION
  WHEN duplicate_object THEN null;
END $$;

-- Add booking_source (backfill existing rows as LEGACY_UNKNOWN, then set default to DIRECT for new bookings)
ALTER TABLE "appointments"
  ADD COLUMN IF NOT EXISTS "booking_source" "AppointmentBookingSource" NOT NULL DEFAULT 'LEGACY_UNKNOWN',
  ADD COLUMN IF NOT EXISTS "referral_id" TEXT,
  ADD COLUMN IF NOT EXISTS "facility_room_id" TEXT;

ALTER TABLE "appointments"
  ALTER COLUMN "booking_source" SET DEFAULT 'DIRECT';

-- Add return-referral and appointment linkage columns on patient_referrals
ALTER TABLE "patient_referrals"
  ADD COLUMN IF NOT EXISTS "appointment_id" TEXT,
  ADD COLUMN IF NOT EXISTS "parent_referral_id" TEXT,
  ADD COLUMN IF NOT EXISTS "returned_at" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "return_reason" TEXT,
  ADD COLUMN IF NOT EXISTS "returned_by" TEXT;

-- Create indexes if not exists
CREATE INDEX IF NOT EXISTS "appointments_referral_id_idx" ON "appointments"("referral_id");
CREATE INDEX IF NOT EXISTS "appointments_facility_room_id_idx" ON "appointments"("facility_room_id");
CREATE INDEX IF NOT EXISTS "patient_referrals_appointment_id_idx" ON "patient_referrals"("appointment_id");
CREATE INDEX IF NOT EXISTS "patient_referrals_parent_referral_id_idx" ON "patient_referrals"("parent_referral_id");

-- Add foreign keys safely
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'appointments_referral_id_fkey'
  ) THEN
    ALTER TABLE "appointments"
      ADD CONSTRAINT "appointments_referral_id_fkey"
      FOREIGN KEY ("referral_id") REFERENCES "patient_referrals"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'appointments_facility_room_id_fkey'
  ) THEN
    ALTER TABLE "appointments"
      ADD CONSTRAINT "appointments_facility_room_id_fkey"
      FOREIGN KEY ("facility_room_id") REFERENCES "facility_rooms"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'patient_referrals_parent_referral_id_fkey'
  ) THEN
    ALTER TABLE "patient_referrals"
      ADD CONSTRAINT "patient_referrals_parent_referral_id_fkey"
      FOREIGN KEY ("parent_referral_id") REFERENCES "patient_referrals"("id")
      ON DELETE SET NULL ON UPDATE CASCADE;
  END IF;
END $$;
