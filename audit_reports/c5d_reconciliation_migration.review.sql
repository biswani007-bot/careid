-- REVIEW ONLY. DO NOT EXECUTE without separate approval.
-- Target verified local integration schema; no data backfill.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = public, pg_catalog;

-- Independent candidate-key dependency: create only if absent. An existing
-- incompatible same-name object will make the subsequent FK fail and roll back.
CREATE UNIQUE INDEX IF NOT EXISTS dr_family_account_key ON family_members(id, patient_profile_id);

-- CreateEnum
CREATE TYPE "MedicationReconciliationState" AS ENUM ('OPEN', 'EVIDENCE_PENDING', 'UNDER_REVIEW', 'VERIFIED', 'REJECTED', 'WITHDRAWN', 'EXPIRED', 'SUPERSEDED');

-- CreateEnum
CREATE TYPE "MedicationReconciliationSubjectType" AS ENUM ('SELF', 'FAMILY_MEMBER');

-- CreateEnum
CREATE TYPE "MedicationReconciliationEvidenceType" AS ENUM ('ORIGINAL_PRESCRIPTION_DOCUMENT', 'FINALIZED_CLINICAL_RECORD', 'AUTHENTICATED_CLINICIAN_DOCUMENTATION', 'SUPPORTING_PATIENT_INFORMATION');

-- CreateEnum
CREATE TYPE "MedicationReconciliationReviewOutcome" AS ENUM ('VERIFIED', 'REJECTED', 'ADDITIONAL_EVIDENCE_REQUIRED');

CREATE TYPE "MedicationReconciliationEventType" AS ENUM ('OPEN', 'EVIDENCE_SUBMITTED', 'EVIDENCE_SUPERSEDED', 'EVIDENCE_WITHDRAWN', 'REVIEW_REQUESTED', 'REVIEW_DECIDED', 'CASE_WITHDRAWN', 'CASE_EXPIRED', 'CASE_SUPERSEDED');

-- CreateTable
CREATE TABLE "medication_reconciliation_cases" (
    "id" TEXT NOT NULL,
    "prescription_id" TEXT NOT NULL,
    "patient_profile_id" TEXT NOT NULL,
    "family_member_id" TEXT,
    "recipient_type" "MedicationReconciliationSubjectType" NOT NULL,
    "state" "MedicationReconciliationState" NOT NULL DEFAULT 'OPEN',
    "version" INTEGER NOT NULL DEFAULT 1,
    "evidence_revision" INTEGER NOT NULL DEFAULT 0,
    "original_record_hash" CHAR(64) NOT NULL,
    "opened_by_user_id" TEXT NOT NULL,
    "opened_by_doctor_id" TEXT NOT NULL,
    "facility_id" TEXT,
    "idempotency_key" TEXT NOT NULL,
    "request_hash" CHAR(64) NOT NULL,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "medication_reconciliation_cases_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "medication_reconciliation_evidence" (
    "id" TEXT NOT NULL,
    "case_id" TEXT NOT NULL,
    "revision" INTEGER NOT NULL,
    "evidence_type" "MedicationReconciliationEvidenceType" NOT NULL,
    "source_record_id" TEXT,
    "source_version_id" TEXT,
    "source_sha256" CHAR(64) NOT NULL,
    "submitted_by_user_id" TEXT NOT NULL,
    "submitted_by_doctor_id" TEXT NOT NULL,
    "submitted_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "expires_at" TIMESTAMP(3),
    "justification" TEXT NOT NULL,
    "supersedes_evidence_id" TEXT,
    "idempotency_key" TEXT NOT NULL,
    "request_hash" CHAR(64) NOT NULL,

    CONSTRAINT "medication_reconciliation_evidence_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "medication_reconciliation_decisions" (
    "id" TEXT NOT NULL,
    "case_id" TEXT NOT NULL,
    "evidence_revision" INTEGER NOT NULL,
    "evidence_manifest_hash" CHAR(64) NOT NULL,
    "outcome" "MedicationReconciliationReviewOutcome" NOT NULL,
    "reviewer_user_id" TEXT NOT NULL,
    "reviewer_doctor_id" TEXT NOT NULL,
    "reviewer_facility_id" TEXT,
    "justification" TEXT NOT NULL,
    "reviewed_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "valid_until" TIMESTAMP(3),
    "governance_version" TEXT NOT NULL,
    "idempotency_key" TEXT NOT NULL,
    "request_hash" CHAR(64) NOT NULL,

    CONSTRAINT "medication_reconciliation_decisions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "medication_reconciliation_audit_events" (
    "id" TEXT NOT NULL,
    "case_id" TEXT NOT NULL,
    "sequence" INTEGER NOT NULL,
    "event_type" "MedicationReconciliationEventType" NOT NULL,
    "evidence_revision" INTEGER NOT NULL,
    "review_manifest_hash" CHAR(64),
    "actor_user_id" TEXT,
    "actor_doctor_id" TEXT,
    "previous_state" "MedicationReconciliationState",
    "new_state" "MedicationReconciliationState" NOT NULL,
    "evidence_id" TEXT,
    "decision_id" TEXT,
    "reason" TEXT,
    "previous_event_hash" CHAR(64),
    "event_hash" CHAR(64) NOT NULL,
    "occurred_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "medication_reconciliation_audit_events_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "mrc_rx_state_idx" ON "medication_reconciliation_cases"("prescription_id", "state");

-- CreateIndex
CREATE INDEX "mrc_subject_state_idx" ON "medication_reconciliation_cases"("patient_profile_id", "family_member_id", "state");

-- CreateIndex
CREATE UNIQUE INDEX "mrc_actor_key" ON "medication_reconciliation_cases"("opened_by_user_id", "idempotency_key");

-- CreateIndex
CREATE INDEX "mre_record_idx" ON "medication_reconciliation_evidence"("source_record_id");

-- CreateIndex
CREATE INDEX "mre_version_idx" ON "medication_reconciliation_evidence"("source_version_id");

-- CreateIndex
CREATE UNIQUE INDEX "mre_case_id_key" ON "medication_reconciliation_evidence"("case_id", "id");

-- CreateIndex
CREATE UNIQUE INDEX "mre_case_revision_key" ON "medication_reconciliation_evidence"("case_id", "revision");

-- CreateIndex
CREATE UNIQUE INDEX "mre_actor_key" ON "medication_reconciliation_evidence"("submitted_by_user_id", "idempotency_key");

-- CreateIndex
CREATE UNIQUE INDEX "mrd_case_id_key" ON "medication_reconciliation_decisions"("case_id", "id");

-- CreateIndex
CREATE UNIQUE INDEX "mrd_case_revision_key" ON "medication_reconciliation_decisions"("case_id", "evidence_revision");

-- CreateIndex
CREATE UNIQUE INDEX "mrd_actor_key" ON "medication_reconciliation_decisions"("reviewer_user_id", "idempotency_key");

-- CreateIndex
CREATE INDEX "mra_case_date_idx" ON "medication_reconciliation_audit_events"("case_id", "occurred_at");

-- CreateIndex
CREATE UNIQUE INDEX "mra_sequence_key" ON "medication_reconciliation_audit_events"("case_id", "sequence");

-- AddForeignKey
ALTER TABLE "medication_reconciliation_cases" ADD CONSTRAINT "medication_reconciliation_cases_prescription_id_fkey" FOREIGN KEY ("prescription_id") REFERENCES "prescriptions"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_cases" ADD CONSTRAINT "medication_reconciliation_cases_patient_profile_id_fkey" FOREIGN KEY ("patient_profile_id") REFERENCES "patient_profiles"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_cases" ADD CONSTRAINT "medication_reconciliation_cases_family_member_id_patient_p_fkey" FOREIGN KEY ("family_member_id", "patient_profile_id") REFERENCES "family_members"("id", "patient_profile_id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_cases" ADD CONSTRAINT "medication_reconciliation_cases_opened_by_user_id_fkey" FOREIGN KEY ("opened_by_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_cases" ADD CONSTRAINT "medication_reconciliation_cases_opened_by_doctor_id_fkey" FOREIGN KEY ("opened_by_doctor_id") REFERENCES "doctor_profiles"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_cases" ADD CONSTRAINT "medication_reconciliation_cases_facility_id_fkey" FOREIGN KEY ("facility_id") REFERENCES "facilities"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_evidence" ADD CONSTRAINT "medication_reconciliation_evidence_case_id_fkey" FOREIGN KEY ("case_id") REFERENCES "medication_reconciliation_cases"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_evidence" ADD CONSTRAINT "medication_reconciliation_evidence_source_record_id_fkey" FOREIGN KEY ("source_record_id") REFERENCES "medical_records"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_evidence" ADD CONSTRAINT "medication_reconciliation_evidence_source_version_id_fkey" FOREIGN KEY ("source_version_id") REFERENCES "attachment_versions"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_evidence" ADD CONSTRAINT "medication_reconciliation_evidence_submitted_by_user_id_fkey" FOREIGN KEY ("submitted_by_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_evidence" ADD CONSTRAINT "medication_reconciliation_evidence_submitted_by_doctor_id_fkey" FOREIGN KEY ("submitted_by_doctor_id") REFERENCES "doctor_profiles"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_evidence" ADD CONSTRAINT "medication_reconciliation_evidence_case_id_supersedes_evid_fkey" FOREIGN KEY ("case_id", "supersedes_evidence_id") REFERENCES "medication_reconciliation_evidence"("case_id", "id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_decisions" ADD CONSTRAINT "medication_reconciliation_decisions_case_id_fkey" FOREIGN KEY ("case_id") REFERENCES "medication_reconciliation_cases"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_decisions" ADD CONSTRAINT "medication_reconciliation_decisions_reviewer_user_id_fkey" FOREIGN KEY ("reviewer_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_decisions" ADD CONSTRAINT "medication_reconciliation_decisions_reviewer_doctor_id_fkey" FOREIGN KEY ("reviewer_doctor_id") REFERENCES "doctor_profiles"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_decisions" ADD CONSTRAINT "medication_reconciliation_decisions_reviewer_facility_id_fkey" FOREIGN KEY ("reviewer_facility_id") REFERENCES "facilities"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_audit_events" ADD CONSTRAINT "medication_reconciliation_audit_events_case_id_fkey" FOREIGN KEY ("case_id") REFERENCES "medication_reconciliation_cases"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_audit_events" ADD CONSTRAINT "medication_reconciliation_audit_events_actor_user_id_fkey" FOREIGN KEY ("actor_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_audit_events" ADD CONSTRAINT "medication_reconciliation_audit_events_actor_doctor_id_fkey" FOREIGN KEY ("actor_doctor_id") REFERENCES "doctor_profiles"("id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_audit_events" ADD CONSTRAINT "medication_reconciliation_audit_events_case_id_evidence_id_fkey" FOREIGN KEY ("case_id", "evidence_id") REFERENCES "medication_reconciliation_evidence"("case_id", "id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- AddForeignKey
ALTER TABLE "medication_reconciliation_audit_events" ADD CONSTRAINT "medication_reconciliation_audit_events_case_id_decision_id_fkey" FOREIGN KEY ("case_id", "decision_id") REFERENCES "medication_reconciliation_decisions"("case_id", "id") ON DELETE RESTRICT ON UPDATE RESTRICT;

-- SQL-only integrity requirements; application authorization/clinical policy remain mandatory.
ALTER TABLE medication_reconciliation_cases
  ADD CONSTRAINT mrc_subject_ck CHECK ((recipient_type='SELF' AND family_member_id IS NULL) OR
      (recipient_type='FAMILY_MEMBER' AND family_member_id IS NOT NULL AND family_member_id <> patient_profile_id)),
  ADD CONSTRAINT mrc_version_ck CHECK (version > 0 AND evidence_revision >= 0),
  ADD CONSTRAINT mrc_hash_ck CHECK (original_record_hash ~ '^[0-9a-f]{64}$' AND request_hash ~ '^[0-9a-f]{64}$'),
  ADD CONSTRAINT mrc_key_ck CHECK (length(btrim(idempotency_key)) BETWEEN 1 AND 128);

-- A verified case remains current until explicitly expired/withdrawn/superseded.
CREATE UNIQUE INDEX mrc_one_current_rx ON medication_reconciliation_cases(prescription_id)
  WHERE state IN ('OPEN','EVIDENCE_PENDING','UNDER_REVIEW','VERIFIED');

ALTER TABLE medication_reconciliation_evidence
  ADD CONSTRAINT mre_source_ck CHECK (
    (evidence_type='FINALIZED_CLINICAL_RECORD' AND source_record_id IS NOT NULL AND source_version_id IS NULL) OR
    (evidence_type IN ('ORIGINAL_PRESCRIPTION_DOCUMENT','AUTHENTICATED_CLINICIAN_DOCUMENTATION','SUPPORTING_PATIENT_INFORMATION') AND source_record_id IS NULL AND source_version_id IS NOT NULL)),
  ADD CONSTRAINT mre_revision_ck CHECK (revision > 0 AND supersedes_evidence_id IS DISTINCT FROM id),
  ADD CONSTRAINT mre_expiry_ck CHECK (expires_at IS NULL OR expires_at > submitted_at),
  ADD CONSTRAINT mre_hash_ck CHECK (source_sha256 ~ '^[0-9a-f]{64}$' AND request_hash ~ '^[0-9a-f]{64}$'),
  ADD CONSTRAINT mre_text_ck CHECK (length(btrim(justification))>0 AND length(btrim(idempotency_key)) BETWEEN 1 AND 128);

ALTER TABLE medication_reconciliation_decisions
  ADD CONSTRAINT mrd_revision_ck CHECK (evidence_revision > 0),
  ADD CONSTRAINT mrd_validity_ck CHECK (valid_until IS NULL OR valid_until > reviewed_at),
  ADD CONSTRAINT mrd_verified_expiry_ck CHECK (outcome <> 'VERIFIED' OR valid_until IS NOT NULL),
  ADD CONSTRAINT mrd_hash_ck CHECK (evidence_manifest_hash ~ '^[0-9a-f]{64}$' AND request_hash ~ '^[0-9a-f]{64}$'),
  ADD CONSTRAINT mrd_text_ck CHECK (length(btrim(justification))>0 AND length(btrim(governance_version))>0 AND length(btrim(idempotency_key)) BETWEEN 1 AND 128);

ALTER TABLE medication_reconciliation_audit_events
  ADD CONSTRAINT mra_sequence_ck CHECK (sequence > 0 AND ((sequence=1 AND previous_event_hash IS NULL) OR (sequence>1 AND previous_event_hash IS NOT NULL))),
  ADD CONSTRAINT mra_hash_ck CHECK (event_hash ~ '^[0-9a-f]{64}$' AND (previous_event_hash IS NULL OR previous_event_hash ~ '^[0-9a-f]{64}$')),
  ADD CONSTRAINT mra_actor_ck CHECK ((event_type='CASE_EXPIRED' AND actor_user_id IS NULL AND actor_doctor_id IS NULL) OR (event_type<>'CASE_EXPIRED' AND actor_user_id IS NOT NULL AND actor_doctor_id IS NOT NULL)),
  ADD CONSTRAINT mra_revision_ck CHECK (evidence_revision>=0),
  ADD CONSTRAINT mra_manifest_ck CHECK ((event_type='REVIEW_REQUESTED' AND review_manifest_hash IS NOT NULL AND review_manifest_hash ~ '^[0-9a-f]{64}$') OR (event_type<>'REVIEW_REQUESTED' AND review_manifest_hash IS NULL));

-- New tables only. No trigger is attached to historical clinical tables.
CREATE FUNCTION c5d_reconciliation_immutable() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'Reconciliation history is append-only';
END;
$$;
CREATE TRIGGER mre_no_rewrite BEFORE UPDATE OR DELETE ON medication_reconciliation_evidence FOR EACH ROW EXECUTE FUNCTION c5d_reconciliation_immutable();
CREATE TRIGGER mrd_no_rewrite BEFORE UPDATE OR DELETE ON medication_reconciliation_decisions FOR EACH ROW EXECUTE FUNCTION c5d_reconciliation_immutable();
CREATE TRIGGER mra_no_rewrite BEFORE UPDATE OR DELETE ON medication_reconciliation_audit_events FOR EACH ROW EXECUTE FUNCTION c5d_reconciliation_immutable();
CREATE TRIGGER mrc_no_delete BEFORE DELETE ON medication_reconciliation_cases FOR EACH ROW EXECUTE FUNCTION c5d_reconciliation_immutable();
CREATE TRIGGER mre_no_truncate BEFORE TRUNCATE ON medication_reconciliation_evidence FOR EACH STATEMENT EXECUTE FUNCTION c5d_reconciliation_immutable();
CREATE TRIGGER mrd_no_truncate BEFORE TRUNCATE ON medication_reconciliation_decisions FOR EACH STATEMENT EXECUTE FUNCTION c5d_reconciliation_immutable();
CREATE TRIGGER mra_no_truncate BEFORE TRUNCATE ON medication_reconciliation_audit_events FOR EACH STATEMENT EXECUTE FUNCTION c5d_reconciliation_immutable();
CREATE TRIGGER mrc_no_truncate BEFORE TRUNCATE ON medication_reconciliation_cases FOR EACH STATEMENT EXECUTE FUNCTION c5d_reconciliation_immutable();

-- Bind the case to the unchanged original subject. A null historical family ID is
-- NOT proof of SELF; application review must still establish that independently.
CREATE FUNCTION c5d_reconciliation_case_guard() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM prescriptions p WHERE p.id=NEW.prescription_id
    AND p.patient_profile_id=NEW.patient_profile_id AND p.family_member_id IS NOT DISTINCT FROM NEW.family_member_id)
    OR NOT EXISTS (SELECT 1 FROM doctor_profiles d WHERE d.id=NEW.opened_by_doctor_id AND d.user_id=NEW.opened_by_user_id) THEN
    RAISE EXCEPTION 'Reconciliation context mismatch';
  END IF;
  IF TG_OP='INSERT' THEN
    IF NEW.state <> 'OPEN' OR NEW.version<>1 OR NEW.evidence_revision<>0 THEN
      RAISE EXCEPTION 'New case must be OPEN';
    END IF;
  ELSE
    IF (NEW.id,NEW.prescription_id,NEW.patient_profile_id,NEW.family_member_id,NEW.recipient_type,NEW.original_record_hash,NEW.opened_by_user_id,NEW.opened_by_doctor_id,NEW.facility_id,NEW.idempotency_key,NEW.request_hash,NEW.created_at)
      IS DISTINCT FROM
      (OLD.id,OLD.prescription_id,OLD.patient_profile_id,OLD.family_member_id,OLD.recipient_type,OLD.original_record_hash,OLD.opened_by_user_id,OLD.opened_by_doctor_id,OLD.facility_id,OLD.idempotency_key,OLD.request_hash,OLD.created_at)
      OR NEW.version<>OLD.version+1 OR NEW.evidence_revision NOT IN (OLD.evidence_revision, OLD.evidence_revision+1) THEN
      RAISE EXCEPTION 'Immutable case binding or stale version';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM medication_reconciliation_audit_events a WHERE a.case_id=OLD.id AND a.sequence=OLD.version AND a.new_state=OLD.state AND a.evidence_revision=OLD.evidence_revision) THEN
      RAISE EXCEPTION 'Previous case version lacks audit event';
    END IF;
    IF OLD.state IN ('REJECTED','WITHDRAWN','EXPIRED','SUPERSEDED') THEN
      RAISE EXCEPTION 'Terminal case cannot be reopened';
    END IF;
    IF NEW.state IS DISTINCT FROM OLD.state AND NOT (
      (OLD.state='OPEN' AND NEW.state IN ('EVIDENCE_PENDING','WITHDRAWN')) OR
      (OLD.state='EVIDENCE_PENDING' AND NEW.state IN ('UNDER_REVIEW','WITHDRAWN')) OR
      (OLD.state='UNDER_REVIEW' AND NEW.state IN ('EVIDENCE_PENDING','VERIFIED','REJECTED','WITHDRAWN')) OR
      (OLD.state='VERIFIED' AND NEW.state IN ('WITHDRAWN','EXPIRED','SUPERSEDED'))
    ) THEN RAISE EXCEPTION 'Invalid reconciliation transition'; END IF;
    IF NEW.state='VERIFIED' AND NOT EXISTS (
      SELECT 1 FROM medication_reconciliation_decisions d WHERE d.case_id=NEW.id AND d.evidence_revision=NEW.evidence_revision
        AND d.outcome='VERIFIED' AND d.valid_until>CURRENT_TIMESTAMP) THEN
      RAISE EXCEPTION 'Current review decision required';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER mrc_context_guard BEFORE INSERT OR UPDATE ON medication_reconciliation_cases FOR EACH ROW EXECUTE FUNCTION c5d_reconciliation_case_guard();

CREATE FUNCTION c5d_reconciliation_evidence_guard() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE c medication_reconciliation_cases%ROWTYPE;
BEGIN
  SELECT * INTO STRICT c FROM medication_reconciliation_cases WHERE id=NEW.case_id FOR UPDATE;
  IF c.state NOT IN ('OPEN','EVIDENCE_PENDING') OR NEW.revision<>c.evidence_revision+1 OR NOT EXISTS (
    SELECT 1 FROM doctor_profiles d WHERE d.id=NEW.submitted_by_doctor_id AND d.user_id=NEW.submitted_by_user_id
  ) THEN RAISE EXCEPTION 'Invalid evidence context'; END IF;
  IF NEW.source_record_id IS NOT NULL THEN
    IF NOT EXISTS (SELECT 1 FROM medical_records m WHERE m.id=NEW.source_record_id AND NOT m.is_deleted AND m.status='FINAL'
      AND m.patient_profile_id=c.patient_profile_id AND m.family_member_id IS NOT DISTINCT FROM c.family_member_id) THEN
      RAISE EXCEPTION 'Evidence subject or record state mismatch';
    END IF;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM attachment_versions v JOIN medical_attachments a ON a.id=v.attachment_id WHERE v.id=NEW.source_version_id
      AND NOT a.is_deleted AND a.virus_scan_status='CLEAN' AND a.patient_profile_id=c.patient_profile_id
      AND a.family_member_id IS NOT DISTINCT FROM c.family_member_id AND (a.medical_record_id IS NULL OR EXISTS (SELECT 1 FROM medical_records m WHERE m.id=a.medical_record_id AND NOT m.is_deleted AND m.patient_profile_id=c.patient_profile_id AND m.family_member_id IS NOT DISTINCT FROM c.family_member_id))) THEN
      RAISE EXCEPTION 'Evidence subject or attachment state mismatch';
    END IF;
  END IF;
  IF NEW.supersedes_evidence_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM medication_reconciliation_evidence e WHERE e.case_id=NEW.case_id AND e.id=NEW.supersedes_evidence_id AND e.revision<NEW.revision
      AND NOT EXISTS (SELECT 1 FROM medication_reconciliation_audit_events a WHERE a.case_id=e.case_id AND a.event_type='EVIDENCE_WITHDRAWN' AND a.evidence_id=e.id)
      AND NOT EXISTS (SELECT 1 FROM medication_reconciliation_evidence n WHERE n.case_id=e.case_id AND n.supersedes_evidence_id=e.id)
  ) THEN RAISE EXCEPTION 'Invalid evidence supersession'; END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER mre_context_guard BEFORE INSERT ON medication_reconciliation_evidence FOR EACH ROW EXECUTE FUNCTION c5d_reconciliation_evidence_guard();

-- Structural eligibility only, not clinical authenticity (MR-05).
CREATE FUNCTION c5e_reconciliation_evidence_current(target_case text) RETURNS boolean LANGUAGE sql STABLE AS $$
  WITH active AS (
    SELECT e.* FROM medication_reconciliation_evidence e WHERE e.case_id=target_case
      AND NOT EXISTS (SELECT 1 FROM medication_reconciliation_audit_events a WHERE a.case_id=e.case_id AND a.event_type='EVIDENCE_WITHDRAWN' AND a.evidence_id=e.id)
      AND NOT EXISTS (SELECT 1 FROM medication_reconciliation_evidence n WHERE n.case_id=e.case_id AND n.supersedes_evidence_id=e.id)
  ) SELECT EXISTS (SELECT 1 FROM active) AND NOT EXISTS (
    SELECT 1 FROM active e JOIN medication_reconciliation_cases c ON c.id=e.case_id
    WHERE (e.expires_at IS NOT NULL AND e.expires_at<=CURRENT_TIMESTAMP)
      OR (e.source_record_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM medical_records m WHERE m.id=e.source_record_id AND NOT m.is_deleted AND m.status='FINAL' AND m.patient_profile_id=c.patient_profile_id AND m.family_member_id IS NOT DISTINCT FROM c.family_member_id))
      OR (e.source_version_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM attachment_versions v JOIN medical_attachments a ON a.id=v.attachment_id WHERE v.id=e.source_version_id AND NOT a.is_deleted AND a.virus_scan_status='CLEAN' AND a.patient_profile_id=c.patient_profile_id AND a.family_member_id IS NOT DISTINCT FROM c.family_member_id AND (a.medical_record_id IS NULL OR EXISTS (SELECT 1 FROM medical_records m WHERE m.id=a.medical_record_id AND NOT m.is_deleted AND m.patient_profile_id=c.patient_profile_id AND m.family_member_id IS NOT DISTINCT FROM c.family_member_id))))
  );
$$;

CREATE FUNCTION c5d_reconciliation_decision_guard() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE c medication_reconciliation_cases%ROWTYPE;
BEGIN
  SELECT * INTO STRICT c FROM medication_reconciliation_cases WHERE id=NEW.case_id FOR UPDATE;
  IF c.state<>'UNDER_REVIEW' OR c.evidence_revision<>NEW.evidence_revision OR NOT c5e_reconciliation_evidence_current(c.id) OR NOT EXISTS (
    SELECT 1 FROM medication_reconciliation_audit_events a WHERE a.case_id=c.id AND a.sequence=c.version AND a.event_type='REVIEW_REQUESTED'
      AND a.evidence_revision=NEW.evidence_revision AND a.review_manifest_hash=NEW.evidence_manifest_hash
  ) OR NOT EXISTS (
    SELECT 1 FROM doctor_profiles d WHERE d.id=NEW.reviewer_doctor_id AND d.user_id=NEW.reviewer_user_id
  ) OR NEW.reviewer_user_id=c.opened_by_user_id OR NEW.reviewer_doctor_id=c.opened_by_doctor_id OR EXISTS (
    SELECT 1 FROM medication_reconciliation_evidence e WHERE e.case_id=c.id AND
      (e.submitted_by_user_id=NEW.reviewer_user_id OR e.submitted_by_doctor_id=NEW.reviewer_doctor_id)
  ) THEN RAISE EXCEPTION 'Review context or independence mismatch'; END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER mrd_context_guard BEFORE INSERT ON medication_reconciliation_decisions FOR EACH ROW EXECUTE FUNCTION c5d_reconciliation_decision_guard();

-- The service must append a canonical hashed event in the same transaction.
-- This checks sequence continuity, not authenticity of the hash itself.
CREATE FUNCTION c5d_reconciliation_audit_guard() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE c medication_reconciliation_cases%ROWTYPE; prev medication_reconciliation_audit_events%ROWTYPE;
  e medication_reconciliation_evidence%ROWTYPE; d medication_reconciliation_decisions%ROWTYPE; delta integer;
BEGIN
  SELECT * INTO STRICT c FROM medication_reconciliation_cases WHERE id=NEW.case_id FOR UPDATE;
  SELECT * INTO prev FROM medication_reconciliation_audit_events WHERE case_id=NEW.case_id ORDER BY sequence DESC LIMIT 1;
  IF NEW.sequence<>coalesce(prev.sequence,0)+1 OR NEW.previous_event_hash IS DISTINCT FROM prev.event_hash
    OR NEW.previous_state IS DISTINCT FROM prev.new_state OR NEW.sequence<>c.version OR NEW.new_state<>c.state OR NEW.evidence_revision<>c.evidence_revision THEN
    RAISE EXCEPTION 'Audit sequence mismatch';
  END IF;
  delta:=NEW.evidence_revision-coalesce(prev.evidence_revision,0);
  IF NEW.actor_doctor_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM doctor_profiles dp WHERE dp.id=NEW.actor_doctor_id AND dp.user_id=NEW.actor_user_id) THEN
    RAISE EXCEPTION 'Audit actor mismatch';
  END IF;
  IF NEW.evidence_id IS NOT NULL THEN SELECT * INTO e FROM medication_reconciliation_evidence WHERE case_id=NEW.case_id AND id=NEW.evidence_id; IF NOT FOUND THEN RAISE EXCEPTION 'Audit evidence mismatch'; END IF; END IF;
  IF NEW.decision_id IS NOT NULL THEN SELECT * INTO d FROM medication_reconciliation_decisions WHERE case_id=NEW.case_id AND id=NEW.decision_id; IF NOT FOUND THEN RAISE EXCEPTION 'Audit decision mismatch'; END IF; END IF;
  IF NEW.event_type='OPEN' THEN
    IF NEW.sequence<>1 OR NEW.new_state<>'OPEN' OR NEW.previous_state IS NOT NULL OR delta<>0 OR NEW.evidence_id IS NOT NULL OR NEW.decision_id IS NOT NULL OR NEW.actor_user_id IS DISTINCT FROM c.opened_by_user_id THEN RAISE EXCEPTION 'Invalid OPEN event'; END IF;
  ELSIF NEW.event_type IN ('EVIDENCE_SUBMITTED','EVIDENCE_SUPERSEDED') THEN
    IF prev.new_state NOT IN ('OPEN','EVIDENCE_PENDING') OR NEW.new_state<>'EVIDENCE_PENDING' OR delta<>1 OR NEW.evidence_id IS NULL OR NEW.decision_id IS NOT NULL OR e.revision<>NEW.evidence_revision OR e.submitted_by_user_id IS DISTINCT FROM NEW.actor_user_id OR ((NEW.event_type='EVIDENCE_SUPERSEDED') IS DISTINCT FROM (e.supersedes_evidence_id IS NOT NULL)) THEN RAISE EXCEPTION 'Invalid evidence lifecycle event'; END IF;
  ELSIF NEW.event_type='EVIDENCE_WITHDRAWN' THEN
    IF delta<>1 OR NEW.evidence_id IS NULL OR NEW.decision_id IS NOT NULL OR e.revision>prev.evidence_revision OR NEW.actor_user_id NOT IN (c.opened_by_user_id,e.submitted_by_user_id)
      OR NOT ((prev.new_state IN ('EVIDENCE_PENDING','UNDER_REVIEW') AND NEW.new_state='EVIDENCE_PENDING') OR (prev.new_state='VERIFIED' AND NEW.new_state='WITHDRAWN'))
      OR EXISTS (SELECT 1 FROM medication_reconciliation_audit_events a WHERE a.case_id=c.id AND a.event_type='EVIDENCE_WITHDRAWN' AND a.evidence_id=e.id)
      OR EXISTS (SELECT 1 FROM medication_reconciliation_evidence n WHERE n.case_id=c.id AND n.supersedes_evidence_id=e.id)
      OR coalesce(length(btrim(NEW.reason)),0)=0 THEN RAISE EXCEPTION 'Invalid evidence withdrawal'; END IF;
  ELSIF NEW.event_type='REVIEW_REQUESTED' THEN
    IF prev.new_state<>'EVIDENCE_PENDING' OR NEW.new_state<>'UNDER_REVIEW' OR delta<>0 OR NEW.evidence_revision=0 OR NEW.evidence_id IS NOT NULL OR NEW.decision_id IS NOT NULL OR NOT c5e_reconciliation_evidence_current(c.id) OR EXISTS (SELECT 1 FROM medication_reconciliation_decisions x WHERE x.case_id=c.id AND x.evidence_revision=c.evidence_revision) THEN RAISE EXCEPTION 'Invalid frozen review request'; END IF;
  ELSIF NEW.event_type='REVIEW_DECIDED' THEN
    IF prev.event_type<>'REVIEW_REQUESTED' OR prev.new_state<>'UNDER_REVIEW' OR delta<>0 OR NEW.evidence_id IS NOT NULL OR NEW.decision_id IS NULL OR d.evidence_revision<>NEW.evidence_revision OR d.evidence_manifest_hash IS DISTINCT FROM prev.review_manifest_hash OR d.reviewer_user_id IS DISTINCT FROM NEW.actor_user_id
      OR NOT ((d.outcome='VERIFIED' AND NEW.new_state='VERIFIED') OR (d.outcome='REJECTED' AND NEW.new_state='REJECTED') OR (d.outcome='ADDITIONAL_EVIDENCE_REQUIRED' AND NEW.new_state='EVIDENCE_PENDING')) THEN RAISE EXCEPTION 'Invalid review decision event'; END IF;
  ELSIF NEW.event_type IN ('CASE_WITHDRAWN','CASE_EXPIRED','CASE_SUPERSEDED') THEN
    IF delta<>0 OR NEW.evidence_id IS NOT NULL OR NEW.decision_id IS NOT NULL OR coalesce(length(btrim(NEW.reason)),0)=0
      OR NOT ((NEW.event_type='CASE_WITHDRAWN' AND NEW.new_state='WITHDRAWN' AND prev.new_state IN ('OPEN','EVIDENCE_PENDING','UNDER_REVIEW','VERIFIED') AND NEW.actor_user_id=c.opened_by_user_id)
        OR (NEW.event_type='CASE_SUPERSEDED' AND NEW.new_state='SUPERSEDED' AND prev.new_state='VERIFIED' AND NEW.actor_user_id=c.opened_by_user_id)
        OR (NEW.event_type='CASE_EXPIRED' AND NEW.new_state='EXPIRED' AND prev.new_state='VERIFIED' AND (NOT c5e_reconciliation_evidence_current(c.id) OR EXISTS (SELECT 1 FROM medication_reconciliation_decisions x WHERE x.case_id=c.id AND x.evidence_revision=c.evidence_revision AND x.valid_until<=CURRENT_TIMESTAMP)))) THEN RAISE EXCEPTION 'Invalid case closure event'; END IF;
  ELSE RAISE EXCEPTION 'Unsupported reconciliation event';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER mra_chain_guard BEFORE INSERT ON medication_reconciliation_audit_events FOR EACH ROW EXECUTE FUNCTION c5d_reconciliation_audit_guard();

-- Deferred commit-time consistency: one audit event per case version,
-- frozen evidence revision, and an auditable reference for every new row.
-- The application still must authorize actors and compute actual content hashes.
CREATE FUNCTION c5d_reconciliation_commit_guard() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE target_case text; c medication_reconciliation_cases%ROWTYPE; event_count bigint;
BEGIN
  IF TG_TABLE_NAME='medication_reconciliation_cases' THEN target_case:=NEW.id;
  ELSE target_case:=NEW.case_id; END IF;
  SELECT * INTO STRICT c FROM medication_reconciliation_cases WHERE id=target_case;
  SELECT count(*) INTO event_count FROM medication_reconciliation_audit_events WHERE case_id=target_case;
  IF event_count<>c.version OR NOT EXISTS (
    SELECT 1 FROM medication_reconciliation_audit_events a WHERE a.case_id=target_case AND a.sequence=c.version AND a.new_state=c.state
  ) OR c.evidence_revision <> (SELECT count(*) FROM medication_reconciliation_audit_events a WHERE a.case_id=target_case AND a.event_type IN ('EVIDENCE_SUBMITTED','EVIDENCE_SUPERSEDED','EVIDENCE_WITHDRAWN')) THEN
    RAISE EXCEPTION 'Reconciliation transaction lacks consistent audit or evidence revision';
  END IF;
  IF EXISTS (SELECT 1 FROM medication_reconciliation_evidence e WHERE e.case_id=target_case AND NOT EXISTS (
    SELECT 1 FROM medication_reconciliation_audit_events a WHERE a.case_id=e.case_id AND a.evidence_id=e.id AND a.evidence_revision=e.revision AND a.event_type IN ('EVIDENCE_SUBMITTED','EVIDENCE_SUPERSEDED')
  )) OR EXISTS (SELECT 1 FROM medication_reconciliation_decisions d WHERE d.case_id=target_case AND NOT EXISTS (
    SELECT 1 FROM medication_reconciliation_audit_events a WHERE a.case_id=d.case_id AND a.decision_id=d.id AND a.evidence_revision=d.evidence_revision AND a.event_type='REVIEW_DECIDED'
  )) THEN RAISE EXCEPTION 'Evidence or decision lacks audit reference'; END IF;
  RETURN NULL;
END;
$$;
CREATE CONSTRAINT TRIGGER mrc_commit_guard AFTER INSERT OR UPDATE ON medication_reconciliation_cases DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION c5d_reconciliation_commit_guard();
CREATE CONSTRAINT TRIGGER mre_commit_guard AFTER INSERT ON medication_reconciliation_evidence DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION c5d_reconciliation_commit_guard();
CREATE CONSTRAINT TRIGGER mrd_commit_guard AFTER INSERT ON medication_reconciliation_decisions DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION c5d_reconciliation_commit_guard();
CREATE CONSTRAINT TRIGGER mra_commit_guard AFTER INSERT ON medication_reconciliation_audit_events DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION c5d_reconciliation_commit_guard();

COMMIT;
