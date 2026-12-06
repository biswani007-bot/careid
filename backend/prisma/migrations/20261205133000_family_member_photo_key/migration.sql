-- Optional family-member profile photo; existing rows remain NULL.
ALTER TABLE "family_members" ADD COLUMN "photo_key" TEXT;
