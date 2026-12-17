-- REVIEW ONLY: additive proposal; do not execute without separate approval.
-- Prisma field: photoKey String? @map("photo_key")
ALTER TABLE "family_members" ADD COLUMN "photo_key" TEXT;
-- Existing rows remain NULL. No clinical data, supporting documents, or attachments changed.
