-- RX-10 PREPARED ONLY. Do not apply without separate review and approval.
-- Additive tables and guards; no existing-row backfill, deletion or update.
BEGIN;

-- CreateEnum
CREATE TYPE "ProceduralConsentAuthority" AS ENUM ('SELF', 'GUARDIAN', 'AUTHORIZED_REPRESENTATIVE');

-- CreateEnum
CREATE TYPE "ProceduralConsentStatus" AS ENUM ('PENDING', 'VERIFIED', 'REJECTED', 'WITHDRAWN', 'EXPIRED', 'SUPERSEDED');

-- CreateTable
CREATE TABLE "appointment_procedure_links" (
    "id" TEXT NOT NULL,
    "appointment_id" TEXT NOT NULL,
    "treatment_offer_id" TEXT NOT NULL,
    "treatment_offer_procedure_id" TEXT NOT NULL,
    "treatment_offer_version" INTEGER NOT NULL,
    "patient_profile_id" TEXT NOT NULL,
    "family_member_id" TEXT,
    "linked_by_user_id" TEXT NOT NULL,
    "linked_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "appointment_procedure_links_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "procedural_consent_evidence" (
    "id" TEXT NOT NULL,
    "appointment_procedure_link_id" TEXT,
    "treatment_offer_id" TEXT NOT NULL,
    "treatment_offer_procedure_id" TEXT NOT NULL,
    "treatment_offer_version" INTEGER NOT NULL,
    "patient_profile_id" TEXT NOT NULL,
    "family_member_id" TEXT,
    "consent_scope" VARCHAR(100) NOT NULL,
    "document_version_id" TEXT NOT NULL,
    "document_sha256" CHAR(64) NOT NULL,
    "signer_user_id" TEXT NOT NULL,
    "signer_authority" "ProceduralConsentAuthority" NOT NULL,
    "authority_document_version_id" TEXT,
    "authority_document_sha256" CHAR(64),
    "signed_at" TIMESTAMP(3) NOT NULL,
    "captured_by_user_id" TEXT NOT NULL,
    "captured_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expires_at" TIMESTAMP(3) NOT NULL,
    "verification_status" "ProceduralConsentStatus" NOT NULL DEFAULT 'PENDING',
    "reviewed_by_user_id" TEXT,
    "reviewer_role" VARCHAR(50),
    "reviewed_at" TIMESTAMP(3),
    "review_reason" TEXT,
    "invalidated_by_user_id" TEXT,
    "invalidated_at" TIMESTAMP(3),
    "invalidation_reason" TEXT,

    CONSTRAINT "procedural_consent_evidence_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "procedural_consent_audit_events" (
    "id" BIGSERIAL NOT NULL,
    "consent_id" TEXT NOT NULL,
    "actor_user_id" TEXT NOT NULL,
    "previous_status" "ProceduralConsentStatus",
    "new_status" "ProceduralConsentStatus" NOT NULL,
    "event_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "reason" TEXT,

    CONSTRAINT "procedural_consent_audit_events_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "rx10_link_offer_version_idx" ON "appointment_procedure_links"("treatment_offer_id", "treatment_offer_version");

-- CreateIndex
CREATE INDEX "rx10_link_procedure_idx" ON "appointment_procedure_links"("treatment_offer_procedure_id");

-- CreateIndex
CREATE INDEX "rx10_link_subject_idx" ON "appointment_procedure_links"("patient_profile_id", "family_member_id");

-- CreateIndex
CREATE INDEX "rx10_link_family_idx" ON "appointment_procedure_links"("family_member_id");

-- CreateIndex
CREATE UNIQUE INDEX "rx10_appointment_procedure_version_key" ON "appointment_procedure_links"("appointment_id", "treatment_offer_procedure_id", "treatment_offer_version");

-- CreateIndex
CREATE INDEX "rx10_consent_link_scope_status_idx" ON "procedural_consent_evidence"("appointment_procedure_link_id", "consent_scope", "verification_status");

-- CreateIndex
CREATE INDEX "rx10_consent_offer_scope_status_idx" ON "procedural_consent_evidence"("treatment_offer_id", "treatment_offer_version", "consent_scope", "verification_status");

-- CreateIndex
CREATE INDEX "rx10_consent_procedure_idx" ON "procedural_consent_evidence"("treatment_offer_procedure_id");

-- CreateIndex
CREATE INDEX "rx10_consent_subject_idx" ON "procedural_consent_evidence"("patient_profile_id", "family_member_id");

-- CreateIndex
CREATE INDEX "rx10_consent_family_idx" ON "procedural_consent_evidence"("family_member_id");

-- CreateIndex
CREATE INDEX "rx10_consent_document_idx" ON "procedural_consent_evidence"("document_version_id");

-- CreateIndex
CREATE INDEX "rx10_consent_authority_doc_idx" ON "procedural_consent_evidence"("authority_document_version_id");

-- CreateIndex
CREATE INDEX "rx10_consent_signer_idx" ON "procedural_consent_evidence"("signer_user_id");

-- CreateIndex
CREATE INDEX "rx10_consent_audit_history_idx" ON "procedural_consent_audit_events"("consent_id", "event_at");

-- AddForeignKey
ALTER TABLE "appointment_procedure_links" ADD CONSTRAINT "appointment_procedure_links_appointment_id_fkey" FOREIGN KEY ("appointment_id") REFERENCES "appointments"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "appointment_procedure_links" ADD CONSTRAINT "appointment_procedure_links_treatment_offer_id_fkey" FOREIGN KEY ("treatment_offer_id") REFERENCES "treatment_offers"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "appointment_procedure_links" ADD CONSTRAINT "appointment_procedure_links_treatment_offer_procedure_id_fkey" FOREIGN KEY ("treatment_offer_procedure_id") REFERENCES "treatment_offer_procedures"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "appointment_procedure_links" ADD CONSTRAINT "appointment_procedure_links_patient_profile_id_fkey" FOREIGN KEY ("patient_profile_id") REFERENCES "patient_profiles"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "appointment_procedure_links" ADD CONSTRAINT "appointment_procedure_links_family_member_id_fkey" FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "appointment_procedure_links" ADD CONSTRAINT "appointment_procedure_links_linked_by_user_id_fkey" FOREIGN KEY ("linked_by_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "procedural_consent_evidence" ADD CONSTRAINT "procedural_consent_evidence_appointment_procedure_link_id_fkey" FOREIGN KEY ("appointment_procedure_link_id") REFERENCES "appointment_procedure_links"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "procedural_consent_evidence" ADD CONSTRAINT "procedural_consent_evidence_treatment_offer_id_fkey" FOREIGN KEY ("treatment_offer_id") REFERENCES "treatment_offers"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "procedural_consent_evidence" ADD CONSTRAINT "procedural_consent_evidence_treatment_offer_procedure_id_fkey" FOREIGN KEY ("treatment_offer_procedure_id") REFERENCES "treatment_offer_procedures"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "procedural_consent_evidence" ADD CONSTRAINT "procedural_consent_evidence_patient_profile_id_fkey" FOREIGN KEY ("patient_profile_id") REFERENCES "patient_profiles"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "procedural_consent_evidence" ADD CONSTRAINT "procedural_consent_evidence_family_member_id_fkey" FOREIGN KEY ("family_member_id") REFERENCES "family_members"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "procedural_consent_evidence" ADD CONSTRAINT "procedural_consent_evidence_document_version_id_fkey" FOREIGN KEY ("document_version_id") REFERENCES "attachment_versions"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "procedural_consent_evidence" ADD CONSTRAINT "procedural_consent_evidence_authority_document_version_id_fkey" FOREIGN KEY ("authority_document_version_id") REFERENCES "attachment_versions"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "procedural_consent_evidence" ADD CONSTRAINT "procedural_consent_evidence_signer_user_id_fkey" FOREIGN KEY ("signer_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "procedural_consent_evidence" ADD CONSTRAINT "procedural_consent_evidence_captured_by_user_id_fkey" FOREIGN KEY ("captured_by_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "procedural_consent_evidence" ADD CONSTRAINT "procedural_consent_evidence_reviewed_by_user_id_fkey" FOREIGN KEY ("reviewed_by_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "procedural_consent_evidence" ADD CONSTRAINT "procedural_consent_evidence_invalidated_by_user_id_fkey" FOREIGN KEY ("invalidated_by_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "procedural_consent_audit_events" ADD CONSTRAINT "procedural_consent_audit_events_consent_id_fkey" FOREIGN KEY ("consent_id") REFERENCES "procedural_consent_evidence"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "procedural_consent_audit_events" ADD CONSTRAINT "procedural_consent_audit_events_actor_user_id_fkey" FOREIGN KEY ("actor_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- Cross-table invariants and evidence lifecycle constraints not expressible in Prisma.
ALTER TABLE "appointment_procedure_links"
    ADD CONSTRAINT "rx10_link_positive_version" CHECK ("treatment_offer_version" > 0);

ALTER TABLE "procedural_consent_evidence"
    ADD CONSTRAINT "rx10_consent_positive_version" CHECK ("treatment_offer_version" > 0),
    ADD CONSTRAINT "rx10_consent_nonempty_scope" CHECK (length(btrim("consent_scope")) > 0),
    ADD CONSTRAINT "rx10_consent_document_digest" CHECK ("document_sha256"::text ~ '^[0-9a-f]{64}$'),
    ADD CONSTRAINT "rx10_consent_authority_evidence" CHECK (
        ("signer_authority" = 'SELF' AND "family_member_id" IS NULL
            AND "authority_document_version_id" IS NULL AND "authority_document_sha256" IS NULL)
        OR ("signer_authority" IN ('GUARDIAN', 'AUTHORIZED_REPRESENTATIVE')
            AND "authority_document_version_id" IS NOT NULL
            AND "authority_document_version_id" <> "document_version_id"
            AND "authority_document_sha256" IS NOT NULL
            AND "authority_document_sha256"::text ~ '^[0-9a-f]{64}$')
    ),
    ADD CONSTRAINT "rx10_consent_timestamp_order" CHECK (
        "signed_at" <= "captured_at" AND "expires_at" > "captured_at"
        AND ("reviewed_at" IS NULL OR "reviewed_at" >= "captured_at")
        AND ("invalidated_at" IS NULL OR "invalidated_at" >= COALESCE("reviewed_at", "captured_at"))
    ),
    ADD CONSTRAINT "rx10_consent_review_shape" CHECK (
        ("reviewed_by_user_id" IS NULL AND "reviewer_role" IS NULL AND "reviewed_at" IS NULL AND "review_reason" IS NULL)
        OR ("reviewed_by_user_id" IS NOT NULL AND "reviewed_by_user_id" <> "signer_user_id"
            AND "reviewer_role" IS NOT NULL AND length(btrim("reviewer_role")) > 0
            AND "reviewed_at" IS NOT NULL AND "review_reason" IS NOT NULL AND length(btrim("review_reason")) > 0)
    ),
    ADD CONSTRAINT "rx10_consent_invalidation_shape" CHECK (
        ("verification_status" NOT IN ('WITHDRAWN', 'EXPIRED', 'SUPERSEDED') AND "invalidated_by_user_id" IS NULL AND "invalidated_at" IS NULL AND "invalidation_reason" IS NULL)
        OR ("verification_status" IN ('WITHDRAWN', 'EXPIRED', 'SUPERSEDED') AND "invalidated_by_user_id" IS NOT NULL AND "invalidated_at" IS NOT NULL
            AND "invalidation_reason" IS NOT NULL AND length(btrim("invalidation_reason")) > 0)
    ),
    ADD CONSTRAINT "rx10_consent_status_review" CHECK (
        ("verification_status" = 'PENDING' AND "reviewed_by_user_id" IS NULL)
        OR ("verification_status" IN ('VERIFIED', 'REJECTED') AND "reviewed_by_user_id" IS NOT NULL)
        OR "verification_status" IN ('WITHDRAWN', 'EXPIRED', 'SUPERSEDED')
    ),
    ADD CONSTRAINT "rx10_consent_review_before_expiry" CHECK (
        "verification_status" <> 'VERIFIED' OR "reviewed_at" < "expires_at"
    ),
    ADD CONSTRAINT "rx10_consent_expiry_transition" CHECK (
        "verification_status" <> 'EXPIRED' OR "invalidated_at" >= "expires_at"
    );

-- A replacement may only be verified once the prior verification is explicitly
-- withdrawn, expired or superseded. Expiry is also evaluated at read time;
-- never infer validity from status alone.
CREATE UNIQUE INDEX "rx10_consent_one_verified_per_appointment_scope"
    ON "procedural_consent_evidence"("appointment_procedure_link_id", "consent_scope")
    WHERE "appointment_procedure_link_id" IS NOT NULL AND "verification_status" = 'VERIFIED';
CREATE UNIQUE INDEX "rx10_consent_one_verified_per_procedure_scope"
    ON "procedural_consent_evidence"("treatment_offer_id", "treatment_offer_procedure_id", "treatment_offer_version", "consent_scope")
    WHERE "appointment_procedure_link_id" IS NULL AND "verification_status" = 'VERIFIED';

-- Validate exact subject and procedure against persisted rows, NOT notes or a
-- client-supplied display name. Lock the source rows while checking them.
CREATE FUNCTION rx10_require_procedure_scope(
    offer_id text, procedure_id text, offer_version integer, patient_id text, family_id text
) RETURNS text LANGUAGE plpgsql AS $$
DECLARE
    offer_row record;
    procedure_row record;
    member_row record;
BEGIN
    SELECT id, patient_profile_id, family_member_id, facility_id, version
      INTO offer_row FROM treatment_offers WHERE id = offer_id FOR SHARE;
    IF NOT FOUND OR offer_row.patient_profile_id IS DISTINCT FROM patient_id
      OR offer_row.family_member_id IS DISTINCT FROM family_id OR offer_row.version <> offer_version THEN
        RAISE EXCEPTION 'RX10 treatment offer, version or clinical subject mismatch' USING ERRCODE = '23514';
    END IF;
    SELECT id, treatment_offer_id INTO procedure_row FROM treatment_offer_procedures WHERE id = procedure_id FOR SHARE;
    IF NOT FOUND OR procedure_row.treatment_offer_id IS DISTINCT FROM offer_id THEN
        RAISE EXCEPTION 'RX10 procedure does not belong to treatment offer' USING ERRCODE = '23514';
    END IF;
    PERFORM 1 FROM patient_profiles WHERE id = patient_id FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'RX10 booking patient not found' USING ERRCODE = '23514';
    END IF;
    IF family_id IS NOT NULL THEN
        SELECT patient_profile_id, status, archived_at INTO member_row FROM family_members WHERE id = family_id FOR SHARE;
        IF NOT FOUND OR member_row.patient_profile_id IS DISTINCT FROM patient_id
          OR member_row.status::text <> 'ACTIVE' OR member_row.archived_at IS NOT NULL THEN
            RAISE EXCEPTION 'RX10 family subject is not active or does not belong to booking patient' USING ERRCODE = '23514';
        END IF;
    END IF;
    RETURN offer_row.facility_id;
END;
$$;

CREATE FUNCTION rx10_guard_appointment_procedure_link() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    appointment_row record;
    offer_facility text;
BEGIN
    IF TG_OP <> 'INSERT' THEN
        RAISE EXCEPTION 'RX10 procedure linkage is immutable; historical links must be preserved' USING ERRCODE = '23514';
    END IF;
    SELECT id, patient_profile_id, family_member_id, facility_id, recipient_type, pet_id, is_deleted, status
      INTO appointment_row FROM appointments WHERE id = NEW.appointment_id FOR UPDATE;
    IF NOT FOUND OR appointment_row.is_deleted OR appointment_row.status::text IN ('CANCELLED', 'NO_SHOW')
      OR appointment_row.pet_id IS NOT NULL
      OR appointment_row.patient_profile_id IS DISTINCT FROM NEW.patient_profile_id
      OR appointment_row.family_member_id IS DISTINCT FROM NEW.family_member_id
      OR appointment_row.recipient_type IS DISTINCT FROM (CASE WHEN NEW.family_member_id IS NULL THEN 'SELF' ELSE 'FAMILY_MEMBER' END) THEN
        RAISE EXCEPTION 'RX10 appointment clinical subject mismatch or unavailable appointment' USING ERRCODE = '23514';
    END IF;
    offer_facility := rx10_require_procedure_scope(NEW.treatment_offer_id, NEW.treatment_offer_procedure_id,
        NEW.treatment_offer_version, NEW.patient_profile_id, NEW.family_member_id);
    IF appointment_row.facility_id IS NULL OR appointment_row.facility_id IS DISTINCT FROM offer_facility THEN
        RAISE EXCEPTION 'RX10 appointment and treatment offer facility mismatch' USING ERRCODE = '23514';
    END IF;
    IF EXISTS (SELECT 1 FROM appointment_procedure_links l WHERE l.appointment_id = NEW.appointment_id
        AND l.treatment_offer_id <> NEW.treatment_offer_id) THEN
        RAISE EXCEPTION 'RX10 appointment cannot be reassigned to another treatment offer' USING ERRCODE = '23514';
    END IF;
    PERFORM 1 FROM users WHERE id = NEW.linked_by_user_id AND status::text = 'ACTIVE' FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'RX10 linkage requires an active recorded actor' USING ERRCODE = '23514';
    END IF;
    NEW.linked_at := CURRENT_TIMESTAMP AT TIME ZONE 'UTC';
    RETURN NEW;
END;
$$;
CREATE TRIGGER rx10_appointment_procedure_link_guard
    BEFORE INSERT OR UPDATE OR DELETE ON "appointment_procedure_links"
    FOR EACH ROW EXECUTE FUNCTION rx10_guard_appointment_procedure_link();

-- A stored file version is not proof of consent by itself. This checks only
-- version provenance/subject and scan availability; services must verify the
-- signed content, hash, signatory authority and policy before requesting review.
CREATE FUNCTION rx10_require_subject_document(version_id text, patient_id text, family_id text, require_clean boolean)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE document_row record;
BEGIN
    SELECT v.version, v.file_size, v.storage_key, a.patient_profile_id, a.family_member_id,
        a.is_deleted, a.virus_scan_status
      INTO document_row FROM attachment_versions v JOIN medical_attachments a ON a.id = v.attachment_id
      WHERE v.id = version_id FOR SHARE OF v, a;
    IF NOT FOUND OR document_row.patient_profile_id IS DISTINCT FROM patient_id
      OR document_row.family_member_id IS DISTINCT FROM family_id OR document_row.is_deleted
      OR document_row.version < 1 OR document_row.file_size < 1 OR length(btrim(document_row.storage_key)) = 0
      OR (require_clean AND document_row.virus_scan_status IS DISTINCT FROM 'CLEAN') THEN
        RAISE EXCEPTION 'RX10 consent evidence document is missing, mismatched or unavailable' USING ERRCODE = '23514';
    END IF;
END;
$$;

CREATE FUNCTION rx10_require_consent_context(c procedural_consent_evidence, require_clean boolean)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    link_row record;
    appointment_row record;
    offer_facility text;
    owner_user_id text;
BEGIN
    IF c.appointment_procedure_link_id IS NOT NULL THEN
        SELECT * INTO link_row FROM appointment_procedure_links WHERE id = c.appointment_procedure_link_id;
        IF NOT FOUND OR link_row.treatment_offer_id IS DISTINCT FROM c.treatment_offer_id
          OR link_row.treatment_offer_procedure_id IS DISTINCT FROM c.treatment_offer_procedure_id
          OR link_row.treatment_offer_version IS DISTINCT FROM c.treatment_offer_version
          OR link_row.patient_profile_id IS DISTINCT FROM c.patient_profile_id
          OR link_row.family_member_id IS DISTINCT FROM c.family_member_id THEN
            RAISE EXCEPTION 'RX10 consent context does not match exact appointment procedure link' USING ERRCODE = '23514';
        END IF;
        SELECT patient_profile_id, family_member_id, facility_id, recipient_type, pet_id, is_deleted, status
          INTO appointment_row FROM appointments WHERE id = link_row.appointment_id FOR SHARE;
        IF NOT FOUND OR appointment_row.is_deleted OR appointment_row.status::text IN ('CANCELLED', 'NO_SHOW')
          OR appointment_row.pet_id IS NOT NULL OR appointment_row.patient_profile_id IS DISTINCT FROM c.patient_profile_id
          OR appointment_row.family_member_id IS DISTINCT FROM c.family_member_id
          OR appointment_row.recipient_type IS DISTINCT FROM (CASE WHEN c.family_member_id IS NULL THEN 'SELF' ELSE 'FAMILY_MEMBER' END)
          OR c.signed_at < link_row.linked_at THEN
            RAISE EXCEPTION 'RX10 appointment-specific consent subject or timing mismatch' USING ERRCODE = '23514';
        END IF;
    END IF;
    offer_facility := rx10_require_procedure_scope(c.treatment_offer_id, c.treatment_offer_procedure_id,
        c.treatment_offer_version, c.patient_profile_id, c.family_member_id);
    IF c.appointment_procedure_link_id IS NOT NULL THEN
        IF appointment_row.facility_id IS DISTINCT FROM offer_facility THEN
            RAISE EXCEPTION 'RX10 consent appointment facility mismatch' USING ERRCODE = '23514';
        END IF;
    END IF;
    PERFORM 1 FROM users WHERE id = c.signer_user_id AND status::text = 'ACTIVE' FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'RX10 consent signer is unavailable' USING ERRCODE = '23514';
    END IF;
    IF c.signer_authority = 'SELF' THEN
        SELECT user_id INTO owner_user_id FROM patient_profiles WHERE id = c.patient_profile_id FOR SHARE;
        IF c.family_member_id IS NOT NULL OR owner_user_id IS DISTINCT FROM c.signer_user_id THEN
            RAISE EXCEPTION 'RX10 SELF signer does not match clinical subject' USING ERRCODE = '23514';
        END IF;
    ELSE
        PERFORM rx10_require_subject_document(c.authority_document_version_id, c.patient_profile_id, c.family_member_id, require_clean);
    END IF;
    PERFORM rx10_require_subject_document(c.document_version_id, c.patient_profile_id, c.family_member_id, require_clean);
END;
$$;

-- Capture is always PENDING. Clinical verification/revocation is an explicit
-- later transition. Immutable evidence cannot be reassigned or replaced.
CREATE FUNCTION rx10_guard_procedural_consent() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE utc_now timestamp := CURRENT_TIMESTAMP AT TIME ZONE 'UTC';
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'RX10 procedural consent history cannot be deleted' USING ERRCODE = '23514';
    ELSIF TG_OP = 'INSERT' THEN
        IF NEW.verification_status <> 'PENDING' THEN
            RAISE EXCEPTION 'RX10 consent must be captured pending review' USING ERRCODE = '23514';
        END IF;
        NEW.captured_at := utc_now;
        PERFORM 1 FROM users WHERE id = NEW.captured_by_user_id AND status::text = 'ACTIVE' FOR SHARE;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'RX10 capture actor is unavailable' USING ERRCODE = '23514';
        END IF;
        PERFORM rx10_require_consent_context(NEW, false);
        RETURN NEW;
    END IF;
    IF (to_jsonb(NEW) - ARRAY['verification_status','reviewed_by_user_id','reviewer_role','reviewed_at','review_reason','invalidated_by_user_id','invalidated_at','invalidation_reason'])
        IS DISTINCT FROM (to_jsonb(OLD) - ARRAY['verification_status','reviewed_by_user_id','reviewer_role','reviewed_at','review_reason','invalidated_by_user_id','invalidated_at','invalidation_reason']) THEN
        RAISE EXCEPTION 'RX10 consent evidence and clinical subject are immutable' USING ERRCODE = '23514';
    END IF;
    IF OLD.verification_status = 'PENDING' AND NEW.verification_status IN ('VERIFIED', 'REJECTED') THEN
        IF NEW.reviewed_by_user_id IS NULL OR NEW.reviewed_by_user_id = NEW.signer_user_id OR NEW.reviewer_role IS NULL THEN
            RAISE EXCEPTION 'RX10 independent reviewer required' USING ERRCODE = '23514';
        END IF;
        -- Database checks the recorded role is assigned, not whether that role is
        -- authorized for this exact clinical policy/facility; the service must do that.
        PERFORM 1 FROM users u JOIN user_roles ur ON ur.user_id = u.id JOIN roles r ON r.id = ur.role_id
          WHERE u.id = NEW.reviewed_by_user_id AND u.status::text = 'ACTIVE' AND r.name::text = NEW.reviewer_role
          FOR SHARE OF u, ur, r;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'RX10 reviewer role is not assigned to active reviewer' USING ERRCODE = '23514';
        END IF;
        NEW.reviewed_at := utc_now;
        IF NEW.verification_status = 'VERIFIED' THEN
            IF NEW.expires_at <= utc_now THEN
                RAISE EXCEPTION 'RX10 expired consent cannot be verified' USING ERRCODE = '23514';
            END IF;
            PERFORM rx10_require_consent_context(NEW, true);
        END IF;
    ELSIF OLD.verification_status IN ('PENDING', 'VERIFIED') AND NEW.verification_status IN ('WITHDRAWN', 'EXPIRED', 'SUPERSEDED') THEN
        IF ROW(NEW.reviewed_by_user_id, NEW.reviewer_role, NEW.reviewed_at, NEW.review_reason)
          IS DISTINCT FROM ROW(OLD.reviewed_by_user_id, OLD.reviewer_role, OLD.reviewed_at, OLD.review_reason) THEN
            RAISE EXCEPTION 'RX10 invalidation cannot rewrite prior review' USING ERRCODE = '23514';
        END IF;
        PERFORM 1 FROM users WHERE id = NEW.invalidated_by_user_id AND status::text = 'ACTIVE' FOR SHARE;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'RX10 invalidation requires an active recorded actor' USING ERRCODE = '23514';
        END IF;
        NEW.invalidated_at := utc_now;
        -- Withdrawal must remain possible after expiry, offer change or document removal.
    ELSE
        RAISE EXCEPTION 'RX10 invalid consent status transition' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER rx10_procedural_consent_guard
    BEFORE INSERT OR UPDATE OR DELETE ON "procedural_consent_evidence"
    FOR EACH ROW EXECUTE FUNCTION rx10_guard_procedural_consent();

CREATE FUNCTION rx10_write_consent_audit() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO procedural_consent_audit_events (consent_id, actor_user_id, previous_status, new_status, event_at)
          VALUES (NEW.id, NEW.captured_by_user_id, NULL, NEW.verification_status, NEW.captured_at);
    ELSIF NEW.verification_status IN ('WITHDRAWN', 'EXPIRED', 'SUPERSEDED') THEN
        INSERT INTO procedural_consent_audit_events (consent_id, actor_user_id, previous_status, new_status, event_at, reason)
          VALUES (NEW.id, NEW.invalidated_by_user_id, OLD.verification_status, NEW.verification_status, NEW.invalidated_at, NEW.invalidation_reason);
    ELSE
        INSERT INTO procedural_consent_audit_events (consent_id, actor_user_id, previous_status, new_status, event_at, reason)
          VALUES (NEW.id, NEW.reviewed_by_user_id, OLD.verification_status, NEW.verification_status, NEW.reviewed_at, NEW.review_reason);
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER rx10_procedural_consent_audit
    AFTER INSERT OR UPDATE ON "procedural_consent_evidence"
    FOR EACH ROW EXECUTE FUNCTION rx10_write_consent_audit();

CREATE FUNCTION rx10_guard_consent_audit() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' AND pg_trigger_depth() >= 2 THEN RETURN NEW; END IF;
    RAISE EXCEPTION 'RX10 consent audit is append-only and generated by lifecycle trigger' USING ERRCODE = '23514';
END;
$$;
CREATE TRIGGER rx10_procedural_consent_audit_guard
    BEFORE INSERT OR UPDATE OR DELETE ON "procedural_consent_audit_events"
    FOR EACH ROW EXECUTE FUNCTION rx10_guard_consent_audit();

-- Preserve existing-row identities once they are referenced by new evidence.
-- Ordinary legacy rows without such references remain unchanged/unrestricted.
CREATE FUNCTION rx10_guard_linked_parent_identity() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_TABLE_NAME = 'appointments' THEN
        IF ROW(OLD.patient_profile_id, OLD.family_member_id, OLD.recipient_type, OLD.pet_id, OLD.facility_id)
          IS DISTINCT FROM ROW(NEW.patient_profile_id, NEW.family_member_id, NEW.recipient_type, NEW.pet_id, NEW.facility_id)
          AND EXISTS (SELECT 1 FROM appointment_procedure_links l WHERE l.appointment_id = OLD.id) THEN
            RAISE EXCEPTION 'RX10 linked appointment identity cannot be reassigned' USING ERRCODE = '23514';
        END IF;
    ELSIF TG_TABLE_NAME = 'treatment_offers' THEN
        IF ROW(OLD.patient_profile_id, OLD.family_member_id, OLD.facility_id)
          IS DISTINCT FROM ROW(NEW.patient_profile_id, NEW.family_member_id, NEW.facility_id)
          AND (EXISTS (SELECT 1 FROM appointment_procedure_links l WHERE l.treatment_offer_id = OLD.id)
            OR EXISTS (SELECT 1 FROM procedural_consent_evidence c WHERE c.treatment_offer_id = OLD.id)) THEN
            RAISE EXCEPTION 'RX10 referenced treatment offer identity cannot be reassigned' USING ERRCODE = '23514';
        END IF;
    ELSIF TG_TABLE_NAME = 'treatment_offer_procedures' THEN
        IF (to_jsonb(OLD) - 'updated_at') IS DISTINCT FROM (to_jsonb(NEW) - 'updated_at')
          AND (EXISTS (SELECT 1 FROM appointment_procedure_links l WHERE l.treatment_offer_procedure_id = OLD.id)
            OR EXISTS (SELECT 1 FROM procedural_consent_evidence c WHERE c.treatment_offer_procedure_id = OLD.id)) THEN
            RAISE EXCEPTION 'RX10 referenced procedure is immutable; create a new version instead' USING ERRCODE = '23514';
        END IF;
    ELSIF TG_TABLE_NAME = 'family_members' THEN
        IF OLD.patient_profile_id IS DISTINCT FROM NEW.patient_profile_id
          AND (EXISTS (SELECT 1 FROM appointment_procedure_links l WHERE l.family_member_id = OLD.id)
            OR EXISTS (SELECT 1 FROM procedural_consent_evidence c WHERE c.family_member_id = OLD.id)) THEN
            RAISE EXCEPTION 'RX10 referenced family member cannot change booking account' USING ERRCODE = '23514';
        END IF;
    ELSIF TG_TABLE_NAME = 'patient_profiles' THEN
        IF OLD.user_id IS DISTINCT FROM NEW.user_id
          AND (EXISTS (SELECT 1 FROM appointment_procedure_links l WHERE l.patient_profile_id = OLD.id)
            OR EXISTS (SELECT 1 FROM procedural_consent_evidence c WHERE c.patient_profile_id = OLD.id)) THEN
            RAISE EXCEPTION 'RX10 referenced patient profile cannot change account identity' USING ERRCODE = '23514';
        END IF;
    ELSIF TG_TABLE_NAME = 'attachment_versions' THEN
        IF to_jsonb(OLD) IS DISTINCT FROM to_jsonb(NEW)
          AND EXISTS (SELECT 1 FROM procedural_consent_evidence c WHERE c.document_version_id = OLD.id OR c.authority_document_version_id = OLD.id) THEN
            RAISE EXCEPTION 'RX10 referenced evidence file version is immutable' USING ERRCODE = '23514';
        END IF;
    ELSIF TG_TABLE_NAME = 'medical_attachments' THEN
        IF ROW(OLD.patient_profile_id, OLD.family_member_id) IS DISTINCT FROM ROW(NEW.patient_profile_id, NEW.family_member_id)
          AND EXISTS (SELECT 1 FROM attachment_versions v JOIN procedural_consent_evidence c
            ON c.document_version_id = v.id OR c.authority_document_version_id = v.id WHERE v.attachment_id = OLD.id) THEN
            RAISE EXCEPTION 'RX10 referenced attachment subject cannot be reassigned' USING ERRCODE = '23514';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER rx10_appointment_parent_guard BEFORE UPDATE OF patient_profile_id, family_member_id, recipient_type, pet_id, facility_id ON "appointments"
    FOR EACH ROW EXECUTE FUNCTION rx10_guard_linked_parent_identity();
CREATE TRIGGER rx10_offer_parent_guard BEFORE UPDATE OF patient_profile_id, family_member_id, facility_id ON "treatment_offers"
    FOR EACH ROW EXECUTE FUNCTION rx10_guard_linked_parent_identity();
CREATE TRIGGER rx10_procedure_parent_guard BEFORE UPDATE ON "treatment_offer_procedures"
    FOR EACH ROW EXECUTE FUNCTION rx10_guard_linked_parent_identity();
CREATE TRIGGER rx10_family_parent_guard BEFORE UPDATE OF patient_profile_id ON "family_members"
    FOR EACH ROW EXECUTE FUNCTION rx10_guard_linked_parent_identity();
CREATE TRIGGER rx10_patient_parent_guard BEFORE UPDATE OF user_id ON "patient_profiles"
    FOR EACH ROW EXECUTE FUNCTION rx10_guard_linked_parent_identity();
CREATE TRIGGER rx10_document_version_parent_guard BEFORE UPDATE ON "attachment_versions"
    FOR EACH ROW EXECUTE FUNCTION rx10_guard_linked_parent_identity();
CREATE TRIGGER rx10_attachment_parent_guard BEFORE UPDATE OF patient_profile_id, family_member_id ON "medical_attachments"
    FOR EACH ROW EXECUTE FUNCTION rx10_guard_linked_parent_identity();

COMMIT;
