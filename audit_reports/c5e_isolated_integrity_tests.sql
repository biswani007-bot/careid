-- Synthetic test cases on the isolated instance only.
DO $$ BEGIN IF current_database() <> 'careid_c5e_isolated' THEN RAISE EXCEPTION 'Wrong database'; END IF; END $$;
DO $$ BEGIN
 IF (SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r' AND relname LIKE 'medication_reconciliation_%')<>4 THEN RAISE EXCEPTION 'Missing tables'; END IF;
 IF (SELECT count(*) FROM pg_type WHERE typnamespace='public'::regnamespace AND typtype='e' AND typname LIKE 'MedicationReconciliation%')<>5 THEN RAISE EXCEPTION 'Missing enums'; END IF;
 IF (SELECT count(*) FROM pg_constraint WHERE contype='f' AND conrelid IN (SELECT oid FROM pg_class WHERE relname LIKE 'medication_reconciliation_%') AND convalidated)<>21 THEN RAISE EXCEPTION 'FK count mismatch'; END IF;
 IF (SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal AND tgrelid IN (SELECT oid FROM pg_class WHERE relname LIKE 'medication_reconciliation_%'))<>16 THEN RAISE EXCEPTION 'Trigger count mismatch'; END IF;
 IF (SELECT count(*) FROM medication_reconciliation_cases)<>0 THEN RAISE EXCEPTION 'Unexpected backfill'; END IF;
 RAISE NOTICE 'PASS: 4 tables, 5 enums, 21 valid FKs, 16 triggers, no backfill';
END $$;

CREATE FUNCTION pg_temp.expect_rejected(label text, command text, expected text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
 BEGIN EXECUTE command; EXCEPTION WHEN OTHERS THEN
   IF position(expected IN SQLERRM)=0 THEN RAISE EXCEPTION 'Unexpected result for %: %', label, SQLERRM; END IF;
   RAISE NOTICE 'PASS: %',label; RETURN;
 END;
 RAISE EXCEPTION 'FAIL: % unexpectedly succeeded',label;
END $$;

-- Fixture helper opens a valid case plus its required audit event.
CREATE FUNCTION pg_temp.open_case(cid text, rx text, fm text, typ "MedicationReconciliationSubjectType") RETURNS void LANGUAGE plpgsql AS $$
BEGIN
 INSERT INTO medication_reconciliation_cases(id,prescription_id,patient_profile_id,family_member_id,recipient_type,original_record_hash,opened_by_user_id,opened_by_doctor_id,idempotency_key,request_hash,updated_at)
 VALUES(cid,rx,'account',fm,typ,repeat('a',64),'opener-user','opening-doctor',cid,repeat('b',64),now());
 INSERT INTO medication_reconciliation_audit_events(id,case_id,sequence,event_type,evidence_revision,actor_user_id,actor_doctor_id,new_state,event_hash)
 VALUES(cid||'-audit-1',cid,1,'OPEN',0,'opener-user','opening-doctor','OPEN',repeat('c',64));
END $$;
SELECT pg_temp.expect_rejected('SELF with family ID', $$SELECT pg_temp.open_case('bad-self','rx-a','family-a','SELF')$$, 'mrc_subject_ck');
SELECT pg_temp.expect_rejected('family missing ID', $$SELECT pg_temp.open_case('bad-family','rx-self',NULL,'FAMILY_MEMBER')$$, 'mrc_subject_ck');
SELECT pg_temp.expect_rejected('cross-account family', $$SELECT pg_temp.open_case('bad-cross','rx-a','foreign-family','FAMILY_MEMBER')$$, 'Reconciliation context mismatch');
SELECT pg_temp.open_case('case-self','rx-self',NULL,'SELF');
SELECT pg_temp.open_case('case-a','rx-a','family-a','FAMILY_MEMBER');
SELECT pg_temp.expect_rejected('duplicate current case', $$SELECT pg_temp.open_case('case-a-duplicate','rx-a','family-a','FAMILY_MEMBER')$$, 'mrc_one_current_rx');
SELECT pg_temp.expect_rejected('case identity immutable', $$UPDATE medication_reconciliation_cases SET family_member_id='family-b', version=2 WHERE id='case-a'$$, 'Reconciliation context mismatch');

CREATE FUNCTION pg_temp.submit_evidence(eid text, cid text, sourceid text, vid text, expiry timestamp DEFAULT NULL, kind "MedicationReconciliationEvidenceType" DEFAULT NULL, replaces text DEFAULT NULL) RETURNS void LANGUAGE plpgsql AS $$
DECLARE rev integer; cv integer; prior_hash char(64); cs "MedicationReconciliationState";
BEGIN
 SELECT evidence_revision+1,version+1,state INTO rev,cv,cs FROM medication_reconciliation_cases WHERE id=cid;
 SELECT event_hash INTO prior_hash FROM medication_reconciliation_audit_events WHERE case_id=cid ORDER BY sequence DESC LIMIT 1;
 INSERT INTO medication_reconciliation_evidence(id,case_id,revision,evidence_type,source_record_id,source_version_id,source_sha256,submitted_by_user_id,submitted_by_doctor_id,justification,idempotency_key,request_hash,expires_at,supersedes_evidence_id)
 VALUES(eid,cid,rev,coalesce(kind,CASE WHEN sourceid IS NOT NULL THEN 'FINALIZED_CLINICAL_RECORD'::"MedicationReconciliationEvidenceType" ELSE 'ORIGINAL_PRESCRIPTION_DOCUMENT'::"MedicationReconciliationEvidenceType" END),sourceid,vid,repeat('a',64),'opener-user','opening-doctor','Synthetic test only',eid,repeat('b',64),expiry,replaces);
 UPDATE medication_reconciliation_cases SET version=cv,evidence_revision=rev,state='EVIDENCE_PENDING',updated_at=now() WHERE id=cid;
 INSERT INTO medication_reconciliation_audit_events(id,case_id,sequence,event_type,evidence_revision,actor_user_id,actor_doctor_id,previous_state,new_state,evidence_id,previous_event_hash,event_hash)
 VALUES(eid||'-audit',cid,cv,CASE WHEN replaces IS NULL THEN 'EVIDENCE_SUBMITTED'::"MedicationReconciliationEventType" ELSE 'EVIDENCE_SUPERSEDED'::"MedicationReconciliationEventType" END,rev,'opener-user','opening-doctor',cs,'EVIDENCE_PENDING',eid,prior_hash,repeat('d',64));
END $$;
SELECT pg_temp.expect_rejected('cross-family record', $$SELECT pg_temp.submit_evidence('bad-e','case-a','record-b',NULL)$$, 'Evidence subject or record state mismatch');
SELECT pg_temp.expect_rejected('foreign account record', $$SELECT pg_temp.submit_evidence('bad-e','case-a','record-foreign',NULL)$$, 'Evidence subject or record state mismatch');
SELECT pg_temp.expect_rejected('cross-family attachment', $$SELECT pg_temp.submit_evidence('bad-e','case-a',NULL,'version-b')$$, 'Evidence subject or attachment state mismatch');
SELECT pg_temp.expect_rejected('expiry before submission', $$SELECT pg_temp.submit_evidence('bad-e','case-a','record-a',NULL,now()::timestamp - interval '1 day')$$, 'mre_expiry_ck');
SELECT pg_temp.expect_rejected('record classified as original document', $$SELECT pg_temp.submit_evidence('bad-type','case-a','record-a',NULL,NULL,'ORIGINAL_PRESCRIPTION_DOCUMENT')$$, 'mre_source_ck');
SELECT pg_temp.expect_rejected('attachment classified as finalized record', $$SELECT pg_temp.submit_evidence('bad-type','case-a',NULL,'version-a',NULL,'FINALIZED_CLINICAL_RECORD')$$, 'mre_source_ck');
SELECT pg_temp.submit_evidence('e-a','case-a','record-a',NULL);
CREATE FUNCTION pg_temp.bad_audit_reference() RETURNS void LANGUAGE plpgsql AS $$ BEGIN
 UPDATE medication_reconciliation_cases SET state='EVIDENCE_PENDING',version=2,evidence_revision=1 WHERE id='case-self';
 INSERT INTO medication_reconciliation_audit_events(id,case_id,sequence,event_type,evidence_revision,actor_user_id,actor_doctor_id,previous_state,new_state,evidence_id,previous_event_hash,event_hash) VALUES('bad-audit','case-self',2,'EVIDENCE_SUBMITTED',1,'opener-user','opening-doctor','OPEN','EVIDENCE_PENDING','e-a',repeat('c',64),repeat('d',64));
END $$;
SELECT pg_temp.expect_rejected('cross-case audit reference', $$SELECT pg_temp.bad_audit_reference()$$, 'Audit evidence mismatch');
SELECT pg_temp.expect_rejected('evidence mutation', $$UPDATE medication_reconciliation_evidence SET justification='changed' WHERE id='e-a'$$, 'append-only');
SELECT pg_temp.expect_rejected('evidence deletion', $$DELETE FROM medication_reconciliation_evidence WHERE id='e-a'$$, 'append-only');
SELECT pg_temp.expect_rejected('audit mutation', $$UPDATE medication_reconciliation_audit_events SET reason='changed' WHERE case_id='case-a'$$, 'append-only');
SELECT pg_temp.expect_rejected('audit deletion', $$DELETE FROM medication_reconciliation_audit_events WHERE case_id='case-a'$$, 'append-only');
SELECT pg_temp.expect_rejected('audit truncation', $$TRUNCATE medication_reconciliation_audit_events$$, 'append-only');
BEGIN;
UPDATE medication_reconciliation_cases SET state='UNDER_REVIEW',version=3,updated_at=now() WHERE id='case-a';
INSERT INTO medication_reconciliation_audit_events(id,case_id,sequence,event_type,evidence_revision,review_manifest_hash,actor_user_id,actor_doctor_id,previous_state,new_state,previous_event_hash,event_hash) VALUES('a-review','case-a',3,'REVIEW_REQUESTED',1,repeat('a',64),'opener-user','opening-doctor','EVIDENCE_PENDING','UNDER_REVIEW',repeat('d',64),repeat('e',64));
COMMIT;
SELECT pg_temp.expect_rejected('reviewer separation', $$INSERT INTO medication_reconciliation_decisions(id,case_id,evidence_revision,evidence_manifest_hash,outcome,reviewer_user_id,reviewer_doctor_id,justification,valid_until,governance_version,idempotency_key,request_hash) VALUES('bad-decision','case-a',1,repeat('a',64),'VERIFIED','opener-user','opening-doctor','synthetic',now()+interval '1 day','test-only','bad',repeat('b',64))$$, 'Review context or independence mismatch');
SELECT pg_temp.expect_rejected('verified case without review', $$UPDATE medication_reconciliation_cases SET state='VERIFIED',version=4,updated_at=now() WHERE id='case-a'$$, 'Current review decision required');
SELECT pg_temp.expect_rejected('review expiry missing', $$INSERT INTO medication_reconciliation_decisions(id,case_id,evidence_revision,evidence_manifest_hash,outcome,reviewer_user_id,reviewer_doctor_id,justification,governance_version,idempotency_key,request_hash) VALUES('bad-decision','case-a',1,repeat('a',64),'VERIFIED','reviewer-user','reviewing-doctor','synthetic','test-only','bad',repeat('b',64))$$, 'mrd_verified_expiry_ck');
SELECT pg_temp.expect_rejected('evidence submission while review frozen', $$SELECT pg_temp.submit_evidence('bad-frozen','case-a','record-a',NULL)$$, 'Invalid evidence context');
SELECT pg_temp.expect_rejected('stale manifest', $$INSERT INTO medication_reconciliation_decisions(id,case_id,evidence_revision,evidence_manifest_hash,outcome,reviewer_user_id,reviewer_doctor_id,justification,valid_until,governance_version,idempotency_key,request_hash) VALUES('bad-manifest','case-a',1,repeat('9',64),'REJECTED','reviewer-user','reviewing-doctor','synthetic',now()+interval '1 day','test-only','bad-manifest',repeat('b',64))$$, 'Review context or independence mismatch');
SELECT pg_temp.expect_rejected('revision jump', $$UPDATE medication_reconciliation_cases SET evidence_revision=3,version=4 WHERE id='case-a'$$, 'Immutable case binding or stale version');
-- Separate pending case: supersession preserves the old evidence, withdrawal
-- invalidates the frozen review and prevents reliance on its old revision.
SELECT pg_temp.submit_evidence('e-self','case-self','record-self',NULL);
SELECT pg_temp.submit_evidence('e-self-v2','case-self','record-self',NULL,NULL,NULL,'e-self');
SELECT pg_temp.expect_rejected('already superseded evidence', $$SELECT pg_temp.submit_evidence('e-self-v3','case-self','record-self',NULL,NULL,NULL,'e-self')$$, 'Invalid evidence supersession');
BEGIN;
UPDATE medication_reconciliation_cases SET state='UNDER_REVIEW',version=4 WHERE id='case-self';
INSERT INTO medication_reconciliation_audit_events(id,case_id,sequence,event_type,evidence_revision,review_manifest_hash,actor_user_id,actor_doctor_id,previous_state,new_state,previous_event_hash,event_hash) VALUES('self-review','case-self',4,'REVIEW_REQUESTED',2,repeat('a',64),'opener-user','opening-doctor','EVIDENCE_PENDING','UNDER_REVIEW',repeat('d',64),repeat('e',64));
COMMIT;
CREATE FUNCTION pg_temp.withdraw_self(actor text, doctor text, previous "MedicationReconciliationState") RETURNS void LANGUAGE plpgsql AS $$ BEGIN
 UPDATE medication_reconciliation_cases SET state='EVIDENCE_PENDING',version=5,evidence_revision=3 WHERE id='case-self';
 INSERT INTO medication_reconciliation_audit_events(id,case_id,sequence,event_type,evidence_revision,actor_user_id,actor_doctor_id,previous_state,new_state,evidence_id,reason,previous_event_hash,event_hash) VALUES('self-withdraw','case-self',5,'EVIDENCE_WITHDRAWN',3,actor,doctor,previous,'EVIDENCE_PENDING','e-self-v2','Synthetic withdrawal',repeat('e',64),repeat('f',64));
END $$;
SELECT pg_temp.expect_rejected('unauthorized evidence withdrawal', $$SELECT pg_temp.withdraw_self('reviewer-user','reviewing-doctor','UNDER_REVIEW')$$, 'Invalid evidence withdrawal');
SELECT pg_temp.expect_rejected('wrong previous state', $$SELECT pg_temp.withdraw_self('opener-user','opening-doctor','OPEN')$$, 'Audit sequence mismatch');
SELECT pg_temp.withdraw_self('opener-user','opening-doctor','UNDER_REVIEW');
DO $$ BEGIN
 IF c5e_reconciliation_evidence_current('case-self') THEN RAISE EXCEPTION 'Withdrawn evidence still eligible'; END IF;
 IF (SELECT count(*) FROM medication_reconciliation_evidence WHERE case_id='case-self')<>2 THEN RAISE EXCEPTION 'Evidence history lost'; END IF;
END $$;
SELECT pg_temp.expect_rejected('stale decision after withdrawal', $$INSERT INTO medication_reconciliation_decisions(id,case_id,evidence_revision,evidence_manifest_hash,outcome,reviewer_user_id,reviewer_doctor_id,justification,governance_version,idempotency_key,request_hash) VALUES('stale-decision','case-self',2,repeat('a',64),'REJECTED','reviewer-user','reviewing-doctor','synthetic','test-only','stale-decision',repeat('b',64))$$, 'Review context or independence mismatch');
-- Check deferred guard by forcing constraint evaluation inside a subtransaction.
DO $$ BEGIN
 BEGIN UPDATE medication_reconciliation_cases SET version=6,evidence_revision=4 WHERE id='case-self'; SET CONSTRAINTS ALL IMMEDIATE; RAISE EXCEPTION 'Unexpected unaudited revision';
 EXCEPTION WHEN OTHERS THEN IF position('lacks consistent audit or evidence revision' IN SQLERRM)=0 THEN RAISE; END IF; END;
END $$;
-- Leave case-a UNDER_REVIEW for the separate competing-transaction test.
SELECT 'PASS: positive case/evidence/review-request transactions committed';
