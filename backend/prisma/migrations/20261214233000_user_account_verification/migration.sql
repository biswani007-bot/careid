-- AlterTable: Add dedicated account verification fields to users table
-- Existing rows default to 'PENDING' (no bulk verification).
ALTER TABLE "users"
  ADD COLUMN IF NOT EXISTS "account_verification_status" VARCHAR(20) NOT NULL DEFAULT 'PENDING',
  ADD COLUMN IF NOT EXISTS "account_verified_at" TIMESTAMP(3),
  ADD COLUMN IF NOT EXISTS "account_verification_method" VARCHAR(20),
  ADD COLUMN IF NOT EXISTS "account_verified_by_id" VARCHAR(255);
