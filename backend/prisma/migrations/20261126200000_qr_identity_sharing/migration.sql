-- Additive Migration: 20261126200000_qr_identity_sharing
-- Strictly additive (no DROP / TRUNCATE) with idempotent guards.
-- NOTE: No DML referencing 'PATIENT_IDENTITY' is included in this file so
-- PostgreSQL enum additions commit cleanly inside Prisma migrate deploy.

ALTER TYPE "QrEntityType" ADD VALUE IF NOT EXISTS 'PATIENT_IDENTITY';

DO $$ BEGIN
  CREATE TYPE "QrEnvironment" AS ENUM ('LOCAL', 'LIVE');
EXCEPTION
  WHEN duplicate_object THEN null;
END $$;

ALTER TABLE "patient_profiles"
  ADD COLUMN IF NOT EXISTS "qr_sharing_enabled" BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS "qr_shared_fields" JSONB,
  ADD COLUMN IF NOT EXISTS "qr_preferences_updated_at" TIMESTAMP(3);

ALTER TABLE "qr_codes"
  ADD COLUMN IF NOT EXISTS "token_hash" TEXT,
  ADD COLUMN IF NOT EXISTS "encrypted_token" TEXT,
  ADD COLUMN IF NOT EXISTS "token_preview" TEXT,
  ADD COLUMN IF NOT EXISTS "environment" "QrEnvironment" NOT NULL DEFAULT 'LOCAL';

CREATE UNIQUE INDEX IF NOT EXISTS "qr_codes_token_hash_key"
  ON "qr_codes"("token_hash");

CREATE INDEX IF NOT EXISTS "qr_codes_owner_id_entity_type_environment_status_idx"
  ON "qr_codes"("owner_id", "entity_type", "environment", "status");

ALTER TABLE "qr_scan_logs"
  ADD COLUMN IF NOT EXISTS "access_outcome" TEXT,
  ADD COLUMN IF NOT EXISTS "disclosed_fields" JSONB,
  ADD COLUMN IF NOT EXISTS "viewer_identity" TEXT;

CREATE INDEX IF NOT EXISTS "qr_scan_logs_entity_id_scanned_at_idx"
  ON "qr_scan_logs"("entity_id", "scanned_at");

CREATE INDEX IF NOT EXISTS "qr_scan_logs_qr_code_id_scanned_at_idx"
  ON "qr_scan_logs"("qr_code_id", "scanned_at");
