CREATE TABLE IF NOT EXISTS "financing_agreements" (
  "id" TEXT NOT NULL,
  "confirmation_reference" VARCHAR(64) NOT NULL,
  "idempotency_key" VARCHAR(128) NOT NULL,
  "user_id" TEXT NOT NULL,
  "patient_profile_id" TEXT,
  "patient_name" VARCHAR(255) NOT NULL,
  "procedure_id" TEXT NOT NULL,
  "procedure_code" VARCHAR(50) NOT NULL,
  "procedure_name" VARCHAR(255) NOT NULL,
  "procedure_category" VARCHAR(120) NOT NULL,
  "facility_id" TEXT NOT NULL,
  "facility_name" VARCHAR(255) NOT NULL,
  "package_id" TEXT NOT NULL,
  "package_code" VARCHAR(50) NOT NULL,
  "package_name" VARCHAR(255) NOT NULL,
  "financing_provider" VARCHAR(120) NOT NULL,
  "offer_id" TEXT,
  "offer_number" VARCHAR(100),
  "offer_discount_amount" DECIMAL(12,2) NOT NULL DEFAULT 0,
  "currency" VARCHAR(10) NOT NULL DEFAULT 'USD',
  "standard_charge" DECIMAL(12,2) NOT NULL,
  "facility_adjusted_charge" DECIMAL(12,2) NOT NULL,
  "discounted_treatment_cost" DECIMAL(12,2) NOT NULL,
  "apr" DECIMAL(5,2) NOT NULL,
  "processing_fee" DECIMAL(12,2) NOT NULL,
  "down_payment_percent" DECIMAL(5,2) NOT NULL,
  "down_payment_amount" DECIMAL(12,2) NOT NULL,
  "financed_principal" DECIMAL(12,2) NOT NULL,
  "tenure_months" INTEGER NOT NULL,
  "estimated_monthly_installment" DECIMAL(12,2) NOT NULL,
  "total_financing_interest" DECIMAL(12,2) NOT NULL,
  "total_repayment" DECIMAL(12,2) NOT NULL,
  "total_patient_payable" DECIMAL(12,2) NOT NULL,
  "status" VARCHAR(40) NOT NULL DEFAULT 'ACCEPTED_PENDING_REVIEW',
  "terms_summary" TEXT NOT NULL,
  "accepted_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "financing_agreements_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX IF NOT EXISTS "financing_agreements_confirmation_reference_key"
  ON "financing_agreements"("confirmation_reference");

CREATE UNIQUE INDEX IF NOT EXISTS "financing_agreements_idempotency_key_key"
  ON "financing_agreements"("idempotency_key");

CREATE INDEX IF NOT EXISTS "financing_agreements_user_id_accepted_at_idx"
  ON "financing_agreements"("user_id", "accepted_at");

CREATE INDEX IF NOT EXISTS "financing_agreements_patient_profile_id_accepted_at_idx"
  ON "financing_agreements"("patient_profile_id", "accepted_at");
