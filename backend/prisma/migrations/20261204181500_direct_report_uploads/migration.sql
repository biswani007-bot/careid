-- REVIEW ONLY. Never apply to an active database without separate approval.
-- Store staging metadata independently; ordinary clinical tables acquire rows
-- only in the eventual publication transaction, not during staging.
BEGIN;
SET LOCAL lock_timeout = '5s';

-- Composite candidate keys are inherently unique because id is already the PK.
CREATE UNIQUE INDEX dr_patient_account_key ON patient_profiles(id, user_id);
CREATE UNIQUE INDEX dr_family_account_key ON family_members(id, patient_profile_id);

CREATE TABLE direct_report_uploads (
  id text PRIMARY KEY,
  patient_profile_id text NOT NULL,
  uploader_user_id text NOT NULL,
  recipient_type text NOT NULL,
  family_member_id text,
  report_type text NOT NULL,
  record_destination text NOT NULL,
  idempotency_key text NOT NULL,
  request_fingerprint text NOT NULL,
  report_title text NOT NULL,
  original_filename text NOT NULL,
  canonical_mime_type text NOT NULL,
  file_size integer NOT NULL,
  sha256 text NOT NULL,
  storage_key text NOT NULL,
  source_type text NOT NULL DEFAULT 'Uploaded by Patient',
  upload_state text NOT NULL DEFAULT 'PENDING',
  scan_state text NOT NULL DEFAULT 'PENDING',
  lease_token text,
  lease_expires_at timestamp(3),
  attempt_count integer NOT NULL DEFAULT 0,
  last_error_code text,
  stored_at timestamp(3),
  scan_completed_at timestamp(3),
  scan_evidence_ref text,
  published_at timestamp(3),
  medical_record_id text UNIQUE,
  original_attachment_id text UNIQUE,
  original_version_id text UNIQUE,
  original_version integer,
  created_at timestamp(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at timestamp(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT dr_account_fk FOREIGN KEY(patient_profile_id, uploader_user_id)
    REFERENCES patient_profiles(id, user_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT dr_family_fk FOREIGN KEY(family_member_id, patient_profile_id)
    REFERENCES family_members(id, patient_profile_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT dr_record_fk FOREIGN KEY(medical_record_id) REFERENCES medical_records(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT dr_attachment_fk FOREIGN KEY(original_attachment_id) REFERENCES medical_attachments(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT dr_version_fk FOREIGN KEY(original_version_id) REFERENCES attachment_versions(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT dr_subject_ck CHECK ((recipient_type='SELF' AND family_member_id IS NULL) OR
    (recipient_type='FAMILY_MEMBER' AND family_member_id IS NOT NULL AND family_member_id<>patient_profile_id)),
  CONSTRAINT dr_classification_ck CHECK (report_type IN ('IMAGING','CLINICAL_REPORT','LAB_REPORT') AND
    record_destination IN ('GENERAL_MEDICAL','DENTAL','VISION','PET')),
  CONSTRAINT dr_metadata_ck CHECK (length(idempotency_key) BETWEEN 1 AND 128 AND
    request_fingerprint ~ '^[a-f0-9]{64}$' AND sha256 ~ '^[a-f0-9]{64}$' AND
    length(report_title)>0 AND length(original_filename)>0 AND length(storage_key)>0 AND file_size BETWEEN 1 AND 15728640 AND
    canonical_mime_type IN ('application/dicom','application/pdf','image/jpeg','image/png','image/webp') AND
    source_type='Uploaded by Patient' AND attempt_count>=0),
  CONSTRAINT dr_state_ck CHECK (upload_state IN ('PENDING','UPLOADING','STORED','READY','FAILED') AND
    scan_state IN ('PENDING','CLEAN','REJECTED','ERROR') AND
    ((lease_token IS NULL AND lease_expires_at IS NULL) OR
     (upload_state='UPLOADING' AND lease_token IS NOT NULL AND lease_expires_at IS NOT NULL)) AND
    (upload_state<>'UPLOADING' OR lease_token IS NOT NULL) AND
    (upload_state NOT IN ('STORED','READY') OR stored_at IS NOT NULL) AND
    (upload_state<>'READY' OR (scan_state='CLEAN' AND scan_completed_at IS NOT NULL AND scan_evidence_ref IS NOT NULL AND length(scan_evidence_ref)>0)) AND
    ((upload_state='READY' AND medical_record_id IS NOT NULL AND original_attachment_id IS NOT NULL AND
      original_version_id IS NOT NULL AND original_version=1 AND original_version IS NOT NULL AND published_at IS NOT NULL) OR
     (upload_state<>'READY' AND medical_record_id IS NULL AND original_attachment_id IS NULL AND
      original_version_id IS NULL AND original_version IS NULL AND published_at IS NULL))),
  CONSTRAINT dr_account_idempotency_key UNIQUE(patient_profile_id,idempotency_key),
  CONSTRAINT dr_storage_key UNIQUE(storage_key)
);

CREATE INDEX dr_subject_type_idx ON direct_report_uploads(patient_profile_id, family_member_id, report_type, upload_state);
CREATE INDEX dr_recovery_idx ON direct_report_uploads(upload_state, lease_expires_at, updated_at);
CREATE INDEX dr_family_idx ON direct_report_uploads(family_member_id);

-- Database cannot prove object storage bytes or a scan result. Application must
-- provide trusted storage/scan evidence before this transaction; this trigger
-- proves the relational publication contract and protects immutable metadata.
CREATE FUNCTION dr_validate_upload() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE r medical_records%ROWTYPE; a medical_attachments%ROWTYPE; v attachment_versions%ROWTYPE;
BEGIN
  IF TG_OP='INSERT' THEN
    IF NEW.upload_state<>'PENDING' OR NEW.scan_state<>'PENDING' OR NEW.attempt_count<>0 OR NEW.stored_at IS NOT NULL THEN
      RAISE EXCEPTION 'Direct report must begin pending';
    END IF;
  ELSE
    IF ROW(NEW.id, NEW.patient_profile_id, NEW.uploader_user_id, NEW.recipient_type, NEW.family_member_id,
      NEW.report_type, NEW.record_destination, NEW.idempotency_key, NEW.request_fingerprint, NEW.report_title, NEW.original_filename,
      NEW.canonical_mime_type, NEW.file_size, NEW.sha256, NEW.storage_key, NEW.source_type, NEW.created_at)
      IS DISTINCT FROM ROW(OLD.id, OLD.patient_profile_id, OLD.uploader_user_id, OLD.recipient_type, OLD.family_member_id,
      OLD.report_type, OLD.record_destination, OLD.idempotency_key, OLD.request_fingerprint, OLD.report_title, OLD.original_filename,
      OLD.canonical_mime_type, OLD.file_size, OLD.sha256, OLD.storage_key, OLD.source_type, OLD.created_at) THEN
      RAISE EXCEPTION 'Direct report identity and original payload are immutable';
    END IF;
    IF OLD.upload_state='READY' THEN RAISE EXCEPTION 'Published direct report is immutable'; END IF;
    IF NOT ((OLD.upload_state='PENDING' AND NEW.upload_state IN ('UPLOADING','FAILED')) OR
        (OLD.upload_state='UPLOADING' AND NEW.upload_state IN ('UPLOADING','STORED','FAILED')) OR
        (OLD.upload_state='STORED' AND NEW.upload_state IN ('STORED','READY','FAILED')) OR
        (OLD.upload_state='FAILED' AND NEW.upload_state='UPLOADING' AND OLD.scan_state<>'REJECTED')) THEN
      RAISE EXCEPTION 'Invalid direct report lifecycle transition';
    END IF;
    IF NEW.attempt_count<OLD.attempt_count THEN RAISE EXCEPTION 'Upload attempt count cannot decrease'; END IF;
    IF OLD.scan_state='REJECTED' AND (NEW.scan_state<>'REJECTED' OR NEW.upload_state<>'FAILED') THEN
      RAISE EXCEPTION 'Rejected original cannot be published or retried';
    END IF;
    IF OLD.upload_state='UPLOADING' AND NEW.upload_state='UPLOADING' AND
      NEW.lease_token IS DISTINCT FROM OLD.lease_token AND OLD.lease_expires_at>CURRENT_TIMESTAMP THEN
      RAISE EXCEPTION 'Upload lease already held';
    END IF;
  END IF;
  IF NEW.upload_state='READY' THEN
    -- Lock linked rows to serialize publication against edits to those rows.
    SELECT * INTO STRICT r FROM medical_records WHERE id=NEW.medical_record_id FOR UPDATE;
    SELECT * INTO STRICT a FROM medical_attachments WHERE id=NEW.original_attachment_id FOR UPDATE;
    SELECT * INTO STRICT v FROM attachment_versions WHERE id=NEW.original_version_id FOR UPDATE;
    IF r.patient_profile_id<>NEW.patient_profile_id OR r.family_member_id IS DISTINCT FROM NEW.family_member_id OR
      r.created_by_id IS DISTINCT FROM NEW.uploader_user_id OR r.is_deleted OR r.is_verified IS DISTINCT FROM false OR
      r.status::text<>'DRAFT' OR r.source_type IS DISTINCT FROM NEW.source_type OR r.title<>NEW.report_title OR
      a.medical_record_id IS DISTINCT FROM r.id OR a.patient_profile_id<>r.patient_profile_id OR
      a.family_member_id IS DISTINCT FROM r.family_member_id OR a.is_deleted OR a.version<>1 OR
      a.original_name<>NEW.original_filename OR a.mime_type<>NEW.canonical_mime_type OR a.file_size<>NEW.file_size OR
      a.checksum IS DISTINCT FROM NEW.sha256 OR a.storage_key<>NEW.storage_key OR
      v.attachment_id<>a.id OR v.version<>1 OR v.storage_key<>a.storage_key OR v.storage_url<>a.storage_url OR
      v.file_size<>a.file_size OR v.created_by_id IS DISTINCT FROM NEW.uploader_user_id THEN
      RAISE EXCEPTION 'Direct report original attachment or clinical scope mismatch';
    END IF;
    IF (SELECT count(*) FROM attachment_versions WHERE attachment_id=a.id AND version=1)<>1 THEN
      RAISE EXCEPTION 'Direct report original version is ambiguous';
    END IF;
  END IF;
  NEW.updated_at=CURRENT_TIMESTAMP;
  RETURN NEW;
END $$;
CREATE TRIGGER dr_validate_upload_trg BEFORE INSERT OR UPDATE ON direct_report_uploads
  FOR EACH ROW EXECUTE FUNCTION dr_validate_upload();

-- Protect only rows referenced by NEW direct reports; legacy rows are unchanged.
-- RESTRICT foreign keys prevent physical deletion of referenced parents.
CREATE FUNCTION dr_protect_original() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_TABLE_NAME='medical_records' THEN
    IF EXISTS (SELECT 1 FROM direct_report_uploads WHERE medical_record_id=OLD.id) AND
      ROW(NEW.patient_profile_id,NEW.family_member_id,NEW.created_by_id,NEW.source_type,NEW.is_deleted)
      IS DISTINCT FROM ROW(OLD.patient_profile_id,OLD.family_member_id,OLD.created_by_id,OLD.source_type,OLD.is_deleted) THEN
      RAISE EXCEPTION 'Direct report ownership/provenance cannot change';
    END IF;
  ELSIF TG_TABLE_NAME='medical_attachments' THEN
    IF EXISTS (SELECT 1 FROM direct_report_uploads WHERE original_attachment_id=OLD.id) AND
      ROW(NEW.medical_record_id,NEW.patient_profile_id,NEW.family_member_id,NEW.file_name,NEW.original_name,NEW.file_size,
        NEW.mime_type,NEW.storage_key,NEW.storage_url,NEW.checksum,NEW.version,NEW.category,NEW.is_deleted)
      IS DISTINCT FROM ROW(OLD.medical_record_id,OLD.patient_profile_id,OLD.family_member_id,OLD.file_name,OLD.original_name,OLD.file_size,
        OLD.mime_type,OLD.storage_key,OLD.storage_url,OLD.checksum,OLD.version,OLD.category,OLD.is_deleted) THEN
      RAISE EXCEPTION 'Direct report original attachment cannot change';
    END IF;
  ELSIF TG_TABLE_NAME='attachment_versions' THEN
    IF EXISTS (SELECT 1 FROM direct_report_uploads WHERE original_version_id=OLD.id) AND NEW IS DISTINCT FROM OLD THEN
      RAISE EXCEPTION 'Direct report original version cannot change';
    END IF;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER dr_protect_record_trg BEFORE UPDATE ON medical_records FOR EACH ROW EXECUTE FUNCTION dr_protect_original();
CREATE TRIGGER dr_protect_attachment_trg BEFORE UPDATE ON medical_attachments FOR EACH ROW EXECUTE FUNCTION dr_protect_original();
CREATE TRIGGER dr_protect_version_trg BEFORE UPDATE ON attachment_versions FOR EACH ROW EXECUTE FUNCTION dr_protect_original();

-- Keep the durable upload receipt and retry key. Retention/deletion is a separate policy.
CREATE FUNCTION dr_no_delete() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN RAISE EXCEPTION 'Direct report receipt retention required'; END $$;
CREATE TRIGGER dr_no_delete_trg BEFORE DELETE ON direct_report_uploads FOR EACH ROW EXECUTE FUNCTION dr_no_delete();
COMMIT;
