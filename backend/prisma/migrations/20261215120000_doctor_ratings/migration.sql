-- CreateTable: doctor_ratings (additive migration)
CREATE TABLE IF NOT EXISTS "doctor_ratings" (
  "id" TEXT NOT NULL,
  "doctor_profile_id" TEXT NOT NULL,
  "patient_profile_id" TEXT NOT NULL,
  "rating" INTEGER NOT NULL,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "doctor_ratings_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "doctor_ratings_rating_check" CHECK ("rating" >= 1 AND "rating" <= 5),
  CONSTRAINT "doctor_ratings_doctor_profile_id_fkey" FOREIGN KEY ("doctor_profile_id") REFERENCES "doctor_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "doctor_ratings_patient_profile_id_fkey" FOREIGN KEY ("patient_profile_id") REFERENCES "patient_profiles"("id") ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE UNIQUE INDEX IF NOT EXISTS "doctor_ratings_doctor_profile_id_patient_profile_id_key"
  ON "doctor_ratings"("doctor_profile_id", "patient_profile_id");
