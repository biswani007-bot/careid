-- REVIEW ONLY. Do not execute until approved and dry-run against an isolated copy.
-- New associations only: no historical records, jobs or attachment statuses updated.
CREATE TABLE "patient_ocr_acceptances" (
  "id" TEXT PRIMARY KEY,
  "ocr_job_id" TEXT NOT NULL UNIQUE REFERENCES "ocr_jobs"("id") ON DELETE RESTRICT ON UPDATE RESTRICT,
  "medical_record_id" TEXT NOT NULL UNIQUE REFERENCES "medical_records"("id") ON DELETE RESTRICT ON UPDATE RESTRICT,
  "original_attachment_id" TEXT NOT NULL REFERENCES "medical_attachments"("id") ON DELETE RESTRICT ON UPDATE RESTRICT,
  "original_attachment_version" INTEGER NOT NULL CHECK ("original_attachment_version" > 0),
  "original_sha256" TEXT NOT NULL CHECK ("original_sha256" ~ '^[a-f0-9]{64}$'),
  "patient_profile_id" TEXT NOT NULL REFERENCES "patient_profiles"("id") ON DELETE RESTRICT ON UPDATE RESTRICT,
  "recipient_type" TEXT NOT NULL CHECK ("recipient_type" IN ('SELF','FAMILY_MEMBER')),
  "family_member_id" TEXT REFERENCES "family_members"("id") ON DELETE RESTRICT ON UPDATE RESTRICT,
  "confirmed_by_user_id" TEXT NOT NULL REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT,
  "idempotency_key" TEXT NOT NULL,
  "request_fingerprint" TEXT NOT NULL CHECK ("request_fingerprint" ~ '^[a-f0-9]{64}$'),
  "reviewed_extraction" JSONB NOT NULL CHECK (jsonb_typeof("reviewed_extraction") = 'object'),
  "accepted_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "patient_ocr_subject_shape" CHECK (("recipient_type"='SELF' AND "family_member_id" IS NULL) OR ("recipient_type"='FAMILY_MEMBER' AND "family_member_id" IS NOT NULL)),
  CONSTRAINT "patient_ocr_account_key" UNIQUE ("confirmed_by_user_id", "idempotency_key")
);
CREATE INDEX "patient_ocr_subject_idx" ON "patient_ocr_acceptances" ("patient_profile_id", "family_member_id", "accepted_at");

-- Server acceptance transaction must verify the submitted job, original attachment
-- ID/version/hash, subject and existing record in the same transaction. OCR_ACCEPTED
-- is derived from this association, not from an overwritten OCR job or clinical status.
-- Family OCR staging must not publish bytes as SELF. A staging/attachment ownership
-- design is required before enabling family acceptance. Historical ownership cannot
-- be inferred from extracted names or filenames. Review FK types against DB metadata.
