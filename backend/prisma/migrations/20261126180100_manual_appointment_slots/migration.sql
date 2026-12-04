-- Additive manual slot support on generated_slots
DO $$ BEGIN
  CREATE TYPE "SlotSource" AS ENUM ('GENERATED', 'MANUAL');
EXCEPTION
  WHEN duplicate_object THEN null;
END $$;

ALTER TABLE "generated_slots"
  ADD COLUMN IF NOT EXISTS "source" "SlotSource" NOT NULL DEFAULT 'GENERATED',
  ADD COLUMN IF NOT EXISTS "consultation_service_id" TEXT,
  ADD COLUMN IF NOT EXISTS "notes" TEXT,
  ADD COLUMN IF NOT EXISTS "created_by" TEXT,
  ADD COLUMN IF NOT EXISTS "cancelled_at" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "cancelled_by" TEXT,
  ADD COLUMN IF NOT EXISTS "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP;

DO $$ BEGIN
  ALTER TABLE "generated_slots"
    ADD CONSTRAINT "generated_slots_consultation_service_id_fkey"
    FOREIGN KEY ("consultation_service_id") REFERENCES "doctor_consultation_services"("id")
    ON DELETE SET NULL ON UPDATE CASCADE;
EXCEPTION
  WHEN duplicate_object THEN null;
END $$;

CREATE INDEX IF NOT EXISTS "generated_slots_schedule_id_slot_date_status_idx"
  ON "generated_slots"("schedule_id", "slot_date", "status");

CREATE INDEX IF NOT EXISTS "generated_slots_consultation_service_id_idx"
  ON "generated_slots"("consultation_service_id");

CREATE UNIQUE INDEX IF NOT EXISTS "uq_generated_slots_active_window"
  ON "generated_slots"("schedule_id", "slot_date", "start_time", "end_time")
  WHERE "status" <> 'CANCELLED';
