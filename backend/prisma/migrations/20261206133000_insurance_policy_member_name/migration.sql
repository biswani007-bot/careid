-- Add optional member_name to insurance_policies for insured member name persistence
ALTER TABLE "insurance_policies" ADD COLUMN IF NOT EXISTS "member_name" TEXT;
