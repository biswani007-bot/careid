--
-- PostgreSQL database dump
--

\restrict bchRbjHNvI4hSWAwocIry7UZD3o2ePfiRFUfuglTXFWOkiG8xdFkycFWTgniaV4

-- Dumped from database version 16.16
-- Dumped by pg_dump version 16.16

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: AppointmentBookingSource; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."AppointmentBookingSource" AS ENUM (
    'DIRECT',
    'REFERRAL',
    'LEGACY_UNKNOWN'
);


--
-- Name: AppointmentStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."AppointmentStatus" AS ENUM (
    'SCHEDULED',
    'CONFIRMED',
    'IN_PROGRESS',
    'COMPLETED',
    'CANCELLED',
    'RESCHEDULED',
    'NO_SHOW'
);


--
-- Name: AttachmentCategory; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."AttachmentCategory" AS ENUM (
    'IMAGE',
    'PDF',
    'DICOM',
    'SCANNED_DOC',
    'PRESCRIPTION',
    'REFERRAL_LETTER',
    'LAB_RESULT',
    'RADIOLOGY',
    'CLINICAL_NOTE',
    'OTHER',
    'GENERAL_MEDICAL_REPORT',
    'MEDICAL_CERTIFICATE',
    'DISCHARGE_SUMMARY',
    'OTHER_MEDICAL',
    'DENTAL_REPORT',
    'DENTAL_IMAGING',
    'DENTAL_XRAY',
    'DENTAL_TREATMENT_RECORD',
    'DENTAL_PRESCRIPTION',
    'VISION_EXAMINATION',
    'EYE_TEST_REPORT',
    'RETINAL_IMAGING',
    'OPTICAL_PRESCRIPTION',
    'CONTACT_LENS_RECORD',
    'PET_HEALTH_RECORD',
    'PET_VACCINATION_RECORD',
    'DOCTOR_CREDENTIAL',
    'INSURANCE_DOCUMENT',
    'REFERRAL_ATTACHMENT'
);


--
-- Name: CacheStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."CacheStatus" AS ENUM (
    'HIT',
    'MISS',
    'EVICTED',
    'EXPIRED'
);


--
-- Name: CashDiscountPaymentPreference; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."CashDiscountPaymentPreference" AS ENUM (
    'FULL_PAYMENT',
    'FINANCING'
);


--
-- Name: CashDiscountRequestStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."CashDiscountRequestStatus" AS ENUM (
    'DRAFT',
    'SUBMITTED',
    'PENDING_DOCTOR_REVIEW',
    'PENDING_SUPERVISOR_APPROVAL',
    'COUNTER_OFFERED',
    'APPROVED',
    'REJECTED',
    'CANCELLED',
    'EXPIRED'
);


--
-- Name: ClaimStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ClaimStatus" AS ENUM (
    'DRAFT',
    'SUBMITTED',
    'IN_REVIEW',
    'CANCELLED'
);


--
-- Name: ClinicalAuthorizationScope; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ClinicalAuthorizationScope" AS ENUM (
    'HUMAN_HEALTHCARE',
    'VETERINARY_MEDICINE',
    'UNMAPPED'
);


--
-- Name: ConfigurationType; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ConfigurationType" AS ENUM (
    'SYSTEM',
    'SECURITY',
    'EMAIL',
    'STORAGE',
    'API',
    'AUTH',
    'FEATURE',
    'UI',
    'GENERAL'
);


--
-- Name: ConsentCategory; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ConsentCategory" AS ENUM (
    'MEDICAL_RECORDS',
    'HEALTH_CARD',
    'INSURANCE',
    'EMERGENCY_ACCESS',
    'DOCTOR_ACCESS',
    'FACILITY_ACCESS',
    'DENTAL_RECORDS',
    'VISION_RECORDS'
);


--
-- Name: ConsentStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ConsentStatus" AS ENUM (
    'PENDING',
    'ACCEPTED',
    'REJECTED',
    'CANCELLED',
    'EXPIRED'
);


--
-- Name: ContentStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ContentStatus" AS ENUM (
    'DRAFT',
    'REVIEW',
    'PUBLISHED',
    'ARCHIVED'
);


--
-- Name: ContentType; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ContentType" AS ENUM (
    'PAGE',
    'FAQ',
    'ANNOUNCEMENT',
    'NOTICE',
    'POLICY',
    'BANNER',
    'MEDIA',
    'CONTENT_BLOCK'
);


--
-- Name: DoctorVerificationStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."DoctorVerificationStatus" AS ENUM (
    'PENDING',
    'UNDER_REVIEW',
    'VERIFIED',
    'REJECTED',
    'SUSPENDED',
    'REVOKED'
);


--
-- Name: EncryptionStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."EncryptionStatus" AS ENUM (
    'ACTIVE',
    'ROTATING',
    'EXPIRED',
    'REVOKED'
);


--
-- Name: ExportFormat; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ExportFormat" AS ENUM (
    'PDF',
    'CSV',
    'XLSX',
    'JSON'
);


--
-- Name: FacilityVerificationStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."FacilityVerificationStatus" AS ENUM (
    'PENDING',
    'UNDER_REVIEW',
    'VERIFIED',
    'REJECTED',
    'SUSPENDED',
    'REVOKED'
);


--
-- Name: FamilyMemberStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."FamilyMemberStatus" AS ENUM (
    'ACTIVE',
    'INACTIVE',
    'ARCHIVED'
);


--
-- Name: FamilyRelationshipType; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."FamilyRelationshipType" AS ENUM (
    'GUARDIAN',
    'DEPENDENT',
    'PARENT',
    'CHILD',
    'SPOUSE',
    'SIBLING',
    'CAREGIVER',
    'OTHER'
);


--
-- Name: FeatureFlagStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."FeatureFlagStatus" AS ENUM (
    'ENABLED',
    'DISABLED',
    'BETA',
    'DEPRECATED'
);


--
-- Name: FinancingApplicationStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."FinancingApplicationStatus" AS ENUM (
    'PENDING',
    'UNDER_REVIEW',
    'APPROVED',
    'REJECTED',
    'DISBURSED'
);


--
-- Name: GeneratedReportStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."GeneratedReportStatus" AS ENUM (
    'GENERATED',
    'EXPORTED',
    'ARCHIVED'
);


--
-- Name: GovernanceStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."GovernanceStatus" AS ENUM (
    'ACTIVE',
    'INACTIVE',
    'ARCHIVED'
);


--
-- Name: HealthCardStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."HealthCardStatus" AS ENUM (
    'ISSUED',
    'ACTIVE',
    'DEACTIVATED',
    'SUSPENDED',
    'BLOCKED',
    'EXPIRED',
    'ARCHIVED'
);


--
-- Name: InsurancePolicyStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."InsurancePolicyStatus" AS ENUM (
    'DRAFT',
    'ACTIVE',
    'SUSPENDED',
    'EXPIRED',
    'CANCELLED',
    'ARCHIVED'
);


--
-- Name: LogSeverity; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."LogSeverity" AS ENUM (
    'TRACE',
    'DEBUG',
    'INFO',
    'WARN',
    'ERROR',
    'FATAL'
);


--
-- Name: MaintenanceMode; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."MaintenanceMode" AS ENUM (
    'OFF',
    'READ_ONLY',
    'FULL'
);


--
-- Name: MediaType; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."MediaType" AS ENUM (
    'IMAGE',
    'VIDEO',
    'PDF',
    'DOCUMENT',
    'AUDIO',
    'OTHER'
);


--
-- Name: MedicalRecordStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."MedicalRecordStatus" AS ENUM (
    'DRAFT',
    'FINAL',
    'ARCHIVED'
);


--
-- Name: MetricCategory; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."MetricCategory" AS ENUM (
    'SYSTEM',
    'APPLICATION',
    'DATABASE',
    'CACHE',
    'QUEUE',
    'API',
    'SECURITY',
    'OCR',
    'NOTIFICATION'
);


--
-- Name: NotificationChannel; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."NotificationChannel" AS ENUM (
    'IN_APP',
    'EMAIL',
    'SMS',
    'PUSH',
    'WEBHOOK'
);


--
-- Name: NotificationPriority; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."NotificationPriority" AS ENUM (
    'LOW',
    'NORMAL',
    'HIGH',
    'CRITICAL'
);


--
-- Name: NotificationStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."NotificationStatus" AS ENUM (
    'PENDING',
    'QUEUED',
    'SENT',
    'DELIVERED',
    'FAILED',
    'READ'
);


--
-- Name: NotificationType; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."NotificationType" AS ENUM (
    'SYSTEM',
    'SECURITY',
    'PATIENT',
    'DOCTOR',
    'STAFF',
    'CMS',
    'REPORT',
    'GOVERNANCE',
    'GENERAL'
);


--
-- Name: OCRConfidenceLevel; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."OCRConfidenceLevel" AS ENUM (
    'HIGH',
    'MEDIUM',
    'LOW'
);


--
-- Name: OCRDocumentType; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."OCRDocumentType" AS ENUM (
    'UNKNOWN',
    'HEALTH_CARD',
    'PASSPORT',
    'DRIVERS_LICENSE',
    'INSURANCE_DOCUMENT',
    'LAB_REPORT',
    'DIAGNOSTIC_REPORT',
    'MEDICAL_REPORT',
    'PRESCRIPTION',
    'REFERRAL',
    'DISCHARGE_SUMMARY',
    'CONSENT_FORM',
    'REGISTRATION_FORM',
    'VACCINATION_RECORD',
    'MEDICAL_CERTIFICATE',
    'OTHER'
);


--
-- Name: OCRJobStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."OCRJobStatus" AS ENUM (
    'QUEUED',
    'PREPROCESSING',
    'OCR_RUNNING',
    'EXTRACTING',
    'REVIEW_REQUIRED',
    'COMPLETED',
    'FAILED'
);


--
-- Name: ProceduralConsentAuthority; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ProceduralConsentAuthority" AS ENUM (
    'SELF',
    'GUARDIAN',
    'AUTHORIZED_REPRESENTATIVE'
);


--
-- Name: ProceduralConsentStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ProceduralConsentStatus" AS ENUM (
    'PENDING',
    'VERIFIED',
    'REJECTED',
    'WITHDRAWN',
    'EXPIRED',
    'SUPERSEDED'
);


--
-- Name: ProcedureCategory; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ProcedureCategory" AS ENUM (
    'SURGICAL',
    'DIAGNOSTIC',
    'ANESTHESIA',
    'ROOM_SUITE',
    'MEDICATION',
    'DEVICE_IMPLANT',
    'OTHER'
);


--
-- Name: QrEntityType; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."QrEntityType" AS ENUM (
    'HEALTH_CARD',
    'MEDICAL_RECORD',
    'MEDICAL_REPORT',
    'INSURANCE',
    'IMMUNISATION',
    'DOCTOR_ID',
    'FACILITY_ID',
    'STAFF_ID',
    'EMERGENCY_CARD',
    'CUSTOM',
    'PATIENT_IDENTITY',
    'DEPENDENT_IDENTITY',
    'APPOINTMENT'
);


--
-- Name: QrEnvironment; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."QrEnvironment" AS ENUM (
    'LOCAL',
    'LIVE'
);


--
-- Name: QrStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."QrStatus" AS ENUM (
    'ACTIVE',
    'ROTATED',
    'REVOKED',
    'EXPIRED',
    'ARCHIVED'
);


--
-- Name: ReferralPriority; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ReferralPriority" AS ENUM (
    'ROUTINE',
    'URGENT',
    'EMERGENCY',
    'STAT'
);


--
-- Name: ReferralStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ReferralStatus" AS ENUM (
    'DRAFT',
    'SUBMITTED',
    'TRIAGED',
    'ACCEPTED',
    'REJECTED',
    'IN_PROGRESS',
    'COMPLETED',
    'CANCELLED',
    'EXPIRED',
    'RETURNED'
);


--
-- Name: ReferralTriageOutcome; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ReferralTriageOutcome" AS ENUM (
    'APPROVED',
    'MORE_INFO_REQUESTED',
    'DECLINED',
    'REDIRECTED'
);


--
-- Name: ReferralType; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ReferralType" AS ENUM (
    'SPECIALIST_CONSULTATION',
    'DIAGNOSTIC_IMAGING',
    'LABORATORY_TEST',
    'PHYSICAL_THERAPY',
    'INPATIENT_TRANSFER',
    'OUTPATIENT_CARE',
    'SECOND_OPINION'
);


--
-- Name: ReminderEventStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ReminderEventStatus" AS ENUM (
    'SCHEDULED',
    'QUEUED',
    'PROCESSED_INTERNALLY',
    'FAILED',
    'CANCELLED'
);


--
-- Name: ReminderScheduleStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ReminderScheduleStatus" AS ENUM (
    'ACTIVE',
    'PAUSED',
    'COMPLETED',
    'CANCELLED'
);


--
-- Name: ReportCategory; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ReportCategory" AS ENUM (
    'LAB',
    'RADIOLOGY',
    'PRESCRIPTION',
    'REFERRAL',
    'DISCHARGE',
    'VACCINATION',
    'CLINICAL_NOTES',
    'INSURANCE',
    'CUSTOM'
);


--
-- Name: ReportStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ReportStatus" AS ENUM (
    'DRAFT',
    'UPLOADED',
    'VERIFIED',
    'ARCHIVED'
);


--
-- Name: ReportType; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ReportType" AS ENUM (
    'SUMMARY',
    'DETAILED',
    'STATISTICAL',
    'COMPLIANCE',
    'AUDIT',
    'CUSTOM'
);


--
-- Name: RetentionAction; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."RetentionAction" AS ENUM (
    'ARCHIVE',
    'DELETE',
    'ANONYMIZE'
);


--
-- Name: RoleName; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."RoleName" AS ENUM (
    'PATIENT',
    'FAMILY_MEMBER',
    'DOCTOR',
    'FACILITY_ADMIN',
    'STAFF',
    'ADMIN',
    'SUPER_ADMIN',
    'VETERINARIAN',
    'DOCTOR_VET'
);


--
-- Name: ScheduleOwnerType; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ScheduleOwnerType" AS ENUM (
    'DOCTOR',
    'STAFF',
    'FACILITY',
    'DEPARTMENT'
);


--
-- Name: SecurityConsentStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."SecurityConsentStatus" AS ENUM (
    'PENDING',
    'GRANTED',
    'DENIED',
    'WITHDRAWN',
    'EXPIRED'
);


--
-- Name: SecurityConsentType; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."SecurityConsentType" AS ENUM (
    'TREATMENT',
    'DATA_COLLECTION',
    'DATA_SHARING',
    'RESEARCH',
    'MARKETING',
    'DOCUMENT_PROCESSING',
    'OTHER'
);


--
-- Name: SecurityIncidentSeverity; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."SecurityIncidentSeverity" AS ENUM (
    'LOW',
    'MEDIUM',
    'HIGH',
    'CRITICAL'
);


--
-- Name: SessionType; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."SessionType" AS ENUM (
    'MORNING',
    'AFTERNOON',
    'EVENING',
    'NIGHT',
    'CUSTOM'
);


--
-- Name: ShiftType; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."ShiftType" AS ENUM (
    'MORNING',
    'EVENING',
    'NIGHT',
    'SPLIT',
    'CUSTOM'
);


--
-- Name: SlotSource; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."SlotSource" AS ENUM (
    'GENERATED',
    'MANUAL'
);


--
-- Name: SlotStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."SlotStatus" AS ENUM (
    'AVAILABLE',
    'BLOCKED',
    'HOLIDAY',
    'LEAVE',
    'EXCEPTION',
    'BOOKED',
    'CANCELLED'
);


--
-- Name: StaffVerificationStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."StaffVerificationStatus" AS ENUM (
    'PENDING',
    'UNDER_REVIEW',
    'VERIFIED',
    'REJECTED',
    'SUSPENDED',
    'REVOKED',
    'EXPIRED'
);


--
-- Name: SystemHealthStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."SystemHealthStatus" AS ENUM (
    'HEALTHY',
    'DEGRADED',
    'UNHEALTHY',
    'OFFLINE'
);


--
-- Name: TraceStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."TraceStatus" AS ENUM (
    'STARTED',
    'RUNNING',
    'COMPLETED',
    'FAILED'
);


--
-- Name: TreatmentOfferStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."TreatmentOfferStatus" AS ENUM (
    'DRAFT',
    'DISPATCHED',
    'PATIENT_REVIEWING',
    'RATIFIED_ACCEPTED',
    'DECLINED',
    'EXPIRED',
    'CANCELLED'
);


--
-- Name: UserStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."UserStatus" AS ENUM (
    'ACTIVE',
    'INACTIVE',
    'BLOCKED'
);


--
-- Name: VaccinationStatus; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."VaccinationStatus" AS ENUM (
    'SCHEDULED',
    'DUE',
    'ADMINISTERED',
    'COMPLETED',
    'MISSED',
    'DEFERRED',
    'CANCELLED',
    'ARCHIVED'
);


--
-- Name: VaccineTargetGroup; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."VaccineTargetGroup" AS ENUM (
    'ALL',
    'INFANT',
    'CHILD',
    'ADOLESCENT',
    'ADULT',
    'ELDERLY',
    'PREGNANT',
    'HIGH_RISK'
);


--
-- Name: dr_no_delete(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.dr_no_delete() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN RAISE EXCEPTION 'Direct report receipt retention required'; END $$;


--
-- Name: dr_protect_original(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.dr_protect_original() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: dr_validate_upload(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.dr_validate_upload() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: rx10_guard_appointment_procedure_link(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.rx10_guard_appointment_procedure_link() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: rx10_guard_consent_audit(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.rx10_guard_consent_audit() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF TG_OP = 'INSERT' AND pg_trigger_depth() >= 2 THEN RETURN NEW; END IF;
    RAISE EXCEPTION 'RX10 consent audit is append-only and generated by lifecycle trigger' USING ERRCODE = '23514';
END;
$$;


--
-- Name: rx10_guard_linked_parent_identity(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.rx10_guard_linked_parent_identity() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: rx10_guard_procedural_consent(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.rx10_guard_procedural_consent() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


SET default_table_access_method = heap;

--
-- Name: procedural_consent_evidence; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.procedural_consent_evidence (
    id text NOT NULL,
    appointment_procedure_link_id text,
    treatment_offer_id text NOT NULL,
    treatment_offer_procedure_id text NOT NULL,
    treatment_offer_version integer NOT NULL,
    patient_profile_id text NOT NULL,
    family_member_id text,
    consent_scope character varying(100) NOT NULL,
    document_version_id text NOT NULL,
    document_sha256 character(64) NOT NULL,
    signer_user_id text NOT NULL,
    signer_authority public."ProceduralConsentAuthority" NOT NULL,
    authority_document_version_id text,
    authority_document_sha256 character(64),
    signed_at timestamp(3) without time zone NOT NULL,
    captured_by_user_id text NOT NULL,
    captured_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    expires_at timestamp(3) without time zone NOT NULL,
    verification_status public."ProceduralConsentStatus" DEFAULT 'PENDING'::public."ProceduralConsentStatus" NOT NULL,
    reviewed_by_user_id text,
    reviewer_role character varying(50),
    reviewed_at timestamp(3) without time zone,
    review_reason text,
    invalidated_by_user_id text,
    invalidated_at timestamp(3) without time zone,
    invalidation_reason text,
    CONSTRAINT rx10_consent_authority_evidence CHECK ((((signer_authority = 'SELF'::public."ProceduralConsentAuthority") AND (family_member_id IS NULL) AND (authority_document_version_id IS NULL) AND (authority_document_sha256 IS NULL)) OR ((signer_authority = ANY (ARRAY['GUARDIAN'::public."ProceduralConsentAuthority", 'AUTHORIZED_REPRESENTATIVE'::public."ProceduralConsentAuthority"])) AND (authority_document_version_id IS NOT NULL) AND (authority_document_version_id <> document_version_id) AND (authority_document_sha256 IS NOT NULL) AND ((authority_document_sha256)::text ~ '^[0-9a-f]{64}$'::text)))),
    CONSTRAINT rx10_consent_document_digest CHECK (((document_sha256)::text ~ '^[0-9a-f]{64}$'::text)),
    CONSTRAINT rx10_consent_expiry_transition CHECK (((verification_status <> 'EXPIRED'::public."ProceduralConsentStatus") OR (invalidated_at >= expires_at))),
    CONSTRAINT rx10_consent_invalidation_shape CHECK ((((verification_status <> ALL (ARRAY['WITHDRAWN'::public."ProceduralConsentStatus", 'EXPIRED'::public."ProceduralConsentStatus", 'SUPERSEDED'::public."ProceduralConsentStatus"])) AND (invalidated_by_user_id IS NULL) AND (invalidated_at IS NULL) AND (invalidation_reason IS NULL)) OR ((verification_status = ANY (ARRAY['WITHDRAWN'::public."ProceduralConsentStatus", 'EXPIRED'::public."ProceduralConsentStatus", 'SUPERSEDED'::public."ProceduralConsentStatus"])) AND (invalidated_by_user_id IS NOT NULL) AND (invalidated_at IS NOT NULL) AND (invalidation_reason IS NOT NULL) AND (length(btrim(invalidation_reason)) > 0)))),
    CONSTRAINT rx10_consent_nonempty_scope CHECK ((length(btrim((consent_scope)::text)) > 0)),
    CONSTRAINT rx10_consent_positive_version CHECK ((treatment_offer_version > 0)),
    CONSTRAINT rx10_consent_review_before_expiry CHECK (((verification_status <> 'VERIFIED'::public."ProceduralConsentStatus") OR (reviewed_at < expires_at))),
    CONSTRAINT rx10_consent_review_shape CHECK ((((reviewed_by_user_id IS NULL) AND (reviewer_role IS NULL) AND (reviewed_at IS NULL) AND (review_reason IS NULL)) OR ((reviewed_by_user_id IS NOT NULL) AND (reviewed_by_user_id <> signer_user_id) AND (reviewer_role IS NOT NULL) AND (length(btrim((reviewer_role)::text)) > 0) AND (reviewed_at IS NOT NULL) AND (review_reason IS NOT NULL) AND (length(btrim(review_reason)) > 0)))),
    CONSTRAINT rx10_consent_status_review CHECK ((((verification_status = 'PENDING'::public."ProceduralConsentStatus") AND (reviewed_by_user_id IS NULL)) OR ((verification_status = ANY (ARRAY['VERIFIED'::public."ProceduralConsentStatus", 'REJECTED'::public."ProceduralConsentStatus"])) AND (reviewed_by_user_id IS NOT NULL)) OR (verification_status = ANY (ARRAY['WITHDRAWN'::public."ProceduralConsentStatus", 'EXPIRED'::public."ProceduralConsentStatus", 'SUPERSEDED'::public."ProceduralConsentStatus"])))),
    CONSTRAINT rx10_consent_timestamp_order CHECK (((signed_at <= captured_at) AND (expires_at > captured_at) AND ((reviewed_at IS NULL) OR (reviewed_at >= captured_at)) AND ((invalidated_at IS NULL) OR (invalidated_at >= COALESCE(reviewed_at, captured_at)))))
);


--
-- Name: rx10_require_consent_context(public.procedural_consent_evidence, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.rx10_require_consent_context(c public.procedural_consent_evidence, require_clean boolean) RETURNS void
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: rx10_require_procedure_scope(text, text, integer, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.rx10_require_procedure_scope(offer_id text, procedure_id text, offer_version integer, patient_id text, family_id text) RETURNS text
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: rx10_require_subject_document(text, text, text, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.rx10_require_subject_document(version_id text, patient_id text, family_id text, require_clean boolean) RETURNS void
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: rx10_write_consent_audit(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.rx10_write_consent_audit() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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


--
-- Name: _prisma_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public._prisma_migrations (
    id character varying(36) NOT NULL,
    checksum character varying(64) NOT NULL,
    finished_at timestamp with time zone,
    migration_name character varying(255) NOT NULL,
    logs text,
    rolled_back_at timestamp with time zone,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    applied_steps_count integer DEFAULT 0 NOT NULL
);


--
-- Name: analytics_report_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.analytics_report_audit_logs (
    id text NOT NULL,
    report_id text,
    action text NOT NULL,
    performed_by text,
    details text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: analytics_snapshots; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.analytics_snapshots (
    id text NOT NULL,
    module text NOT NULL,
    metric text NOT NULL,
    metric_value double precision NOT NULL,
    snapshot_date timestamp(3) without time zone NOT NULL,
    metadata text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: application_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.application_logs (
    id text NOT NULL,
    severity public."LogSeverity" DEFAULT 'INFO'::public."LogSeverity" NOT NULL,
    service text DEFAULT 'hvapi-backend'::text NOT NULL,
    module text DEFAULT 'core'::text NOT NULL,
    request_id text,
    trace_id text,
    user_id text,
    message text NOT NULL,
    context text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: appointment_policies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.appointment_policies (
    id text NOT NULL,
    facility_id text,
    min_notice_hours_cancel integer DEFAULT 24 NOT NULL,
    min_notice_hours_reschedule integer DEFAULT 12 NOT NULL,
    max_reschedules_allowed integer DEFAULT 3 NOT NULL,
    slot_hold_minutes integer DEFAULT 45 NOT NULL,
    max_advance_booking_days integer DEFAULT 60 NOT NULL,
    slot_generation_days integer DEFAULT 14 NOT NULL,
    default_slot_duration integer DEFAULT 30 NOT NULL,
    default_buffer_minutes integer DEFAULT 5 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: appointment_procedure_links; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.appointment_procedure_links (
    id text NOT NULL,
    appointment_id text NOT NULL,
    treatment_offer_id text NOT NULL,
    treatment_offer_procedure_id text NOT NULL,
    treatment_offer_version integer NOT NULL,
    patient_profile_id text NOT NULL,
    family_member_id text,
    linked_by_user_id text NOT NULL,
    linked_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT rx10_link_positive_version CHECK ((treatment_offer_version > 0))
);


--
-- Name: appointments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.appointments (
    id text NOT NULL,
    appointment_number text NOT NULL,
    patient_profile_id text NOT NULL,
    doctor_profile_id text NOT NULL,
    facility_id text,
    schedule_id text,
    slot_id text,
    appointment_date timestamp(3) without time zone NOT NULL,
    start_time text NOT NULL,
    end_time text NOT NULL,
    duration_minutes integer DEFAULT 15 NOT NULL,
    type text DEFAULT 'IN_PERSON'::text NOT NULL,
    status public."AppointmentStatus" DEFAULT 'SCHEDULED'::public."AppointmentStatus" NOT NULL,
    reason text,
    notes text,
    booked_by text,
    cancelled_at timestamp(3) without time zone,
    cancellation_reason text,
    cancelled_by text,
    rescheduled_from_id text,
    is_deleted boolean DEFAULT false NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    consultation_service_id text,
    booked_price numeric(12,2),
    booked_currency character varying(10),
    booked_service_name character varying(150),
    booked_service_description text,
    timezone character varying(64) DEFAULT 'UTC'::character varying,
    pet_id text,
    booking_source public."AppointmentBookingSource" DEFAULT 'DIRECT'::public."AppointmentBookingSource" NOT NULL,
    referral_id text,
    facility_room_id text,
    recipient_type text DEFAULT 'SELF'::text NOT NULL,
    family_member_id text
);


--
-- Name: attachment_versions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.attachment_versions (
    id text NOT NULL,
    attachment_id text NOT NULL,
    version integer NOT NULL,
    storage_key text NOT NULL,
    storage_url text NOT NULL,
    file_size integer NOT NULL,
    created_by_id text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.audit_logs (
    id text NOT NULL,
    user_id text NOT NULL,
    action text NOT NULL,
    details text,
    ip_address text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: auth_otps; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_otps (
    id text NOT NULL,
    user_id text NOT NULL,
    otp_hash text NOT NULL,
    expires_at timestamp(3) without time zone NOT NULL,
    is_verified boolean DEFAULT false NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    resend_count integer DEFAULT 0 NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: background_jobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.background_jobs (
    id text NOT NULL,
    job_name text NOT NULL,
    job_type text NOT NULL,
    status text DEFAULT 'QUEUED'::text NOT NULL,
    started_at timestamp(3) without time zone,
    completed_at timestamp(3) without time zone,
    duration_ms integer,
    failure_reason text,
    metadata text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: cash_discount_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cash_discount_requests (
    id text NOT NULL,
    request_number character varying(64) NOT NULL,
    idempotency_key character varying(128),
    patient_profile_id text NOT NULL,
    requested_by_user_id text NOT NULL,
    facility_id text NOT NULL,
    procedure_id text NOT NULL,
    doctor_profile_id text NOT NULL,
    payment_preference public."CashDiscountPaymentPreference" NOT NULL,
    financing_package_id text,
    reference_price numeric(12,2) NOT NULL,
    currency character varying(10) DEFAULT 'USD'::character varying NOT NULL,
    requested_discount_percent numeric(5,2),
    approved_discount_percent numeric(5,2),
    approved_discount_amount numeric(12,2),
    final_payable_amount numeric(12,2),
    counter_offer_discount_percent numeric(5,2),
    counter_offer_discount_amount numeric(12,2),
    counter_offer_final_amount numeric(12,2),
    counter_offer_notes text,
    patient_notes text,
    doctor_notes text,
    rejection_reason text,
    supervisor_notes text,
    supervisor_approved_by text,
    status public."CashDiscountRequestStatus" DEFAULT 'PENDING_DOCTOR_REVIEW'::public."CashDiscountRequestStatus" NOT NULL,
    doctor_reviewed_at timestamp(3) without time zone,
    supervisor_reviewed_at timestamp(3) without time zone,
    patient_accepted_at timestamp(3) without time zone,
    cancelled_at timestamp(3) without time zone,
    expires_at timestamp(3) without time zone,
    audit_trail jsonb DEFAULT '[]'::jsonb NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: clearance_decision_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.clearance_decision_items (
    id text NOT NULL,
    clearance_record_id text NOT NULL,
    requirement_id text NOT NULL,
    requirement_code character varying(50) NOT NULL,
    specialty character varying(50),
    status character varying(30) DEFAULT 'PENDING'::character varying NOT NULL,
    reviewer_id text,
    reviewer_role character varying(50),
    evidence_type character varying(50),
    evidence_record_id text,
    evidence_metadata jsonb,
    clinical_remarks text,
    decision_timestamp timestamp(3) without time zone,
    expires_at timestamp(3) without time zone,
    audit_trail jsonb DEFAULT '[]'::jsonb NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: clearance_policies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.clearance_policies (
    id text NOT NULL,
    policy_number character varying(50) NOT NULL,
    name character varying(255) NOT NULL,
    facility_id text,
    procedure_id text,
    procedure_code character varying(50),
    clinical_practice_type character varying(50) DEFAULT 'HUMAN_HEALTHCARE'::character varying NOT NULL,
    version integer DEFAULT 1 NOT NULL,
    status character varying(20) DEFAULT 'PUBLISHED'::character varying NOT NULL,
    effective_from timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    effective_to timestamp(3) without time zone,
    scheduling_prerequisites text[] DEFAULT ARRAY[]::text[] NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: clearance_policy_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.clearance_policy_items (
    id text NOT NULL,
    policy_id text NOT NULL,
    requirement_id text NOT NULL,
    is_mandatory boolean DEFAULT true NOT NULL,
    sort_order integer DEFAULT 0 NOT NULL,
    required_specialties text[] DEFAULT ARRAY[]::text[] NOT NULL,
    validity_days integer DEFAULT 30 NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: clearance_requirements; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.clearance_requirements (
    id text NOT NULL,
    code character varying(50) NOT NULL,
    name character varying(255) NOT NULL,
    description text,
    category character varying(50) DEFAULT 'LABORATORY'::character varying NOT NULL,
    clinical_practice_type character varying(50) DEFAULT 'ALL'::character varying NOT NULL,
    procedure_group character varying(100),
    facility_id text,
    required_evidence_type character varying(50) DEFAULT 'NONE'::character varying NOT NULL,
    reviewer_role character varying(50) DEFAULT 'DOCTOR'::character varying NOT NULL,
    required_approvals_count integer DEFAULT 1 NOT NULL,
    required_specialties text[] DEFAULT ARRAY[]::text[] NOT NULL,
    is_mandatory boolean DEFAULT true NOT NULL,
    dependencies text[] DEFAULT ARRAY[]::text[] NOT NULL,
    sort_order integer DEFAULT 0 NOT NULL,
    status character varying(20) DEFAULT 'ACTIVE'::character varying NOT NULL,
    version integer DEFAULT 1 NOT NULL,
    effective_from timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    effective_to timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: clinical_diagnoses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.clinical_diagnoses (
    id text NOT NULL,
    medical_record_id text NOT NULL,
    code text,
    description text NOT NULL,
    type text DEFAULT 'PRIMARY'::text NOT NULL,
    status text DEFAULT 'ACTIVE'::text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: clinical_practice_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.clinical_practice_types (
    id text NOT NULL,
    code text NOT NULL,
    display_name text NOT NULL,
    description text,
    status public."GovernanceStatus" DEFAULT 'ACTIVE'::public."GovernanceStatus" NOT NULL,
    clinical_authorization_mapping public."ClinicalAuthorizationScope" DEFAULT 'UNMAPPED'::public."ClinicalAuthorizationScope" NOT NULL,
    is_canonical boolean DEFAULT false NOT NULL,
    sort_order integer DEFAULT 0 NOT NULL,
    created_by text,
    updated_by text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: cms_announcements; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cms_announcements (
    id text NOT NULL,
    title text NOT NULL,
    description text NOT NULL,
    start_date timestamp(3) without time zone,
    end_date timestamp(3) without time zone,
    priority text DEFAULT 'NORMAL'::text NOT NULL,
    status public."ContentStatus" DEFAULT 'DRAFT'::public."ContentStatus" NOT NULL,
    published_at timestamp(3) without time zone,
    created_by text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: cms_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cms_audit_logs (
    id text NOT NULL,
    content_type text NOT NULL,
    content_id text NOT NULL,
    action text NOT NULL,
    performed_by text,
    details text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: cms_banners; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cms_banners (
    id text NOT NULL,
    title text NOT NULL,
    image_url text NOT NULL,
    mobile_image_url text,
    redirect_url text,
    display_order integer DEFAULT 0 NOT NULL,
    start_date timestamp(3) without time zone,
    end_date timestamp(3) without time zone,
    status public."ContentStatus" DEFAULT 'DRAFT'::public."ContentStatus" NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: cms_faqs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cms_faqs (
    id text NOT NULL,
    question text NOT NULL,
    answer text NOT NULL,
    category text DEFAULT 'GENERAL'::text NOT NULL,
    display_order integer DEFAULT 0 NOT NULL,
    status public."ContentStatus" DEFAULT 'PUBLISHED'::public."ContentStatus" NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: cms_pages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cms_pages (
    id text NOT NULL,
    title text NOT NULL,
    slug text NOT NULL,
    content text NOT NULL,
    summary text,
    seo_title text,
    seo_description text,
    seo_keywords text,
    status public."ContentStatus" DEFAULT 'DRAFT'::public."ContentStatus" NOT NULL,
    published_at timestamp(3) without time zone,
    created_by text,
    updated_by text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: cms_policies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cms_policies (
    id text NOT NULL,
    title text NOT NULL,
    policy_type text NOT NULL,
    version text DEFAULT '1.0'::text NOT NULL,
    content text NOT NULL,
    effective_date timestamp(3) without time zone,
    status public."ContentStatus" DEFAULT 'DRAFT'::public."ContentStatus" NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: compliance_reports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.compliance_reports (
    id text NOT NULL,
    report_name text NOT NULL,
    report_type text NOT NULL,
    generated_by text,
    generated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    summary text,
    metadata text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: configuration_versions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.configuration_versions (
    id text NOT NULL,
    configuration_id text NOT NULL,
    version integer NOT NULL,
    previous_value text,
    new_value text NOT NULL,
    changed_by text,
    change_reason text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: consent_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.consent_history (
    id text NOT NULL,
    consent_record_id text NOT NULL,
    action text NOT NULL,
    performed_by text,
    reason text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: consent_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.consent_records (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    family_member_id text NOT NULL,
    category public."ConsentCategory" NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    granted_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    revoked_at timestamp(3) without time zone,
    expires_at timestamp(3) without time zone,
    notes text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: content_blocks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.content_blocks (
    id text NOT NULL,
    name text NOT NULL,
    code text NOT NULL,
    content text NOT NULL,
    status public."ContentStatus" DEFAULT 'PUBLISHED'::public."ContentStatus" NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: conversations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.conversations (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    doctor_id text NOT NULL,
    facility_id text,
    subject text,
    last_message_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: dashboard_widgets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dashboard_widgets (
    id text NOT NULL,
    title text NOT NULL,
    widget_code text NOT NULL,
    widget_type text NOT NULL,
    module text NOT NULL,
    configuration text,
    display_order integer DEFAULT 0 NOT NULL,
    is_enabled boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: dental_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dental_records (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    doctor_id text NOT NULL,
    tooth_number text,
    tooth_surface text,
    procedure_name text NOT NULL,
    procedure_code text,
    clinical_findings text,
    treatment_date timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    follow_up_date timestamp(3) without time zone,
    status text DEFAULT 'COMPLETED'::text NOT NULL,
    is_archived boolean DEFAULT false NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    family_member_id text
);


--
-- Name: direct_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.direct_messages (
    id text NOT NULL,
    conversation_id text NOT NULL,
    sender_user_id text NOT NULL,
    sender_role text NOT NULL,
    content text NOT NULL,
    attachment_id text,
    is_read boolean DEFAULT false NOT NULL,
    read_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: direct_report_uploads; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.direct_report_uploads (
    id text NOT NULL,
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
    source_type text DEFAULT 'Uploaded by Patient'::text NOT NULL,
    upload_state text DEFAULT 'PENDING'::text NOT NULL,
    scan_state text DEFAULT 'PENDING'::text NOT NULL,
    lease_token text,
    lease_expires_at timestamp(3) without time zone,
    attempt_count integer DEFAULT 0 NOT NULL,
    last_error_code text,
    stored_at timestamp(3) without time zone,
    scan_completed_at timestamp(3) without time zone,
    scan_evidence_ref text,
    published_at timestamp(3) without time zone,
    medical_record_id text,
    original_attachment_id text,
    original_version_id text,
    original_version integer,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT dr_classification_ck CHECK (((report_type = ANY (ARRAY['IMAGING'::text, 'CLINICAL_REPORT'::text, 'LAB_REPORT'::text])) AND (record_destination = ANY (ARRAY['GENERAL_MEDICAL'::text, 'DENTAL'::text, 'VISION'::text, 'PET'::text])))),
    CONSTRAINT dr_metadata_ck CHECK ((((length(idempotency_key) >= 1) AND (length(idempotency_key) <= 128)) AND (request_fingerprint ~ '^[a-f0-9]{64}$'::text) AND (sha256 ~ '^[a-f0-9]{64}$'::text) AND (length(report_title) > 0) AND (length(original_filename) > 0) AND (length(storage_key) > 0) AND ((file_size >= 1) AND (file_size <= 15728640)) AND (canonical_mime_type = ANY (ARRAY['application/dicom'::text, 'application/pdf'::text, 'image/jpeg'::text, 'image/png'::text, 'image/webp'::text])) AND (source_type = 'Uploaded by Patient'::text) AND (attempt_count >= 0))),
    CONSTRAINT dr_state_ck CHECK (((upload_state = ANY (ARRAY['PENDING'::text, 'UPLOADING'::text, 'STORED'::text, 'READY'::text, 'FAILED'::text])) AND (scan_state = ANY (ARRAY['PENDING'::text, 'CLEAN'::text, 'REJECTED'::text, 'ERROR'::text])) AND (((lease_token IS NULL) AND (lease_expires_at IS NULL)) OR ((upload_state = 'UPLOADING'::text) AND (lease_token IS NOT NULL) AND (lease_expires_at IS NOT NULL))) AND ((upload_state <> 'UPLOADING'::text) OR (lease_token IS NOT NULL)) AND ((upload_state <> ALL (ARRAY['STORED'::text, 'READY'::text])) OR (stored_at IS NOT NULL)) AND ((upload_state <> 'READY'::text) OR ((scan_state = 'CLEAN'::text) AND (scan_completed_at IS NOT NULL) AND (scan_evidence_ref IS NOT NULL) AND (length(scan_evidence_ref) > 0))) AND (((upload_state = 'READY'::text) AND (medical_record_id IS NOT NULL) AND (original_attachment_id IS NOT NULL) AND (original_version_id IS NOT NULL) AND (original_version = 1) AND (original_version IS NOT NULL) AND (published_at IS NOT NULL)) OR ((upload_state <> 'READY'::text) AND (medical_record_id IS NULL) AND (original_attachment_id IS NULL) AND (original_version_id IS NULL) AND (original_version IS NULL) AND (published_at IS NULL))))),
    CONSTRAINT dr_subject_ck CHECK ((((recipient_type = 'SELF'::text) AND (family_member_id IS NULL)) OR ((recipient_type = 'FAMILY_MEMBER'::text) AND (family_member_id IS NOT NULL) AND (family_member_id <> patient_profile_id))))
);


--
-- Name: doctor_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.doctor_audit_logs (
    id text NOT NULL,
    doctor_profile_id text NOT NULL,
    action text NOT NULL,
    performed_by text,
    details text,
    ip_address text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: doctor_certifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.doctor_certifications (
    id text NOT NULL,
    doctor_profile_id text NOT NULL,
    title text NOT NULL,
    issuing_authority text NOT NULL,
    issue_date timestamp(3) without time zone,
    expiry_date timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: doctor_consultation_services; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.doctor_consultation_services (
    id text NOT NULL,
    doctor_profile_id text NOT NULL,
    facility_id text,
    name character varying(150) NOT NULL,
    consultation_type character varying(50) NOT NULL,
    duration_minutes integer NOT NULL,
    price numeric(12,2) NOT NULL,
    currency character varying(10) DEFAULT 'USD'::character varying NOT NULL,
    practice_type character varying(50) DEFAULT 'HUMAN_HEALTHCARE'::character varying NOT NULL,
    description text,
    preparation_instructions text,
    is_active boolean DEFAULT true NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: doctor_documents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.doctor_documents (
    id text NOT NULL,
    doctor_profile_id text NOT NULL,
    document_type text NOT NULL,
    medical_attachment_id text,
    verification_status text DEFAULT 'PENDING'::text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: doctor_experiences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.doctor_experiences (
    id text NOT NULL,
    doctor_profile_id text NOT NULL,
    designation text NOT NULL,
    hospital_name text NOT NULL,
    start_date timestamp(3) without time zone NOT NULL,
    end_date timestamp(3) without time zone,
    is_current boolean DEFAULT false NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: doctor_facilities; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.doctor_facilities (
    id text NOT NULL,
    doctor_id text NOT NULL,
    facility_id text NOT NULL,
    department_id text,
    assignment_type text DEFAULT 'PRIMARY'::text NOT NULL,
    privileges text[],
    start_date timestamp(3) without time zone,
    end_date timestamp(3) without time zone,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: doctor_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.doctor_history (
    id text NOT NULL,
    doctor_profile_id text NOT NULL,
    action text NOT NULL,
    previous_status text,
    new_status text NOT NULL,
    reason text,
    performed_by text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: doctor_profiles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.doctor_profiles (
    id text NOT NULL,
    user_id text NOT NULL,
    full_name text NOT NULL,
    gender text,
    date_of_birth timestamp(3) without time zone,
    profile_photo_url text,
    digital_signature_url text,
    biography text,
    professional_summary text,
    years_of_experience integer DEFAULT 0 NOT NULL,
    primary_specialization text NOT NULL,
    secondary_specializations text[],
    medical_council text NOT NULL,
    registration_number text NOT NULL,
    license_number text NOT NULL,
    provider_identifier text NOT NULL,
    registration_state text,
    registration_country text,
    registration_issue_date timestamp(3) without time zone,
    registration_expiry_date timestamp(3) without time zone,
    verification_status public."DoctorVerificationStatus" DEFAULT 'PENDING'::public."DoctorVerificationStatus" NOT NULL,
    verification_notes text,
    verified_by text,
    verified_at timestamp(3) without time zone,
    department text,
    sub_specializations text[],
    clinical_interests text[],
    services_offered text[],
    languages_spoken text[],
    emergency_phone text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    clinical_practice_type text DEFAULT 'HUMAN_HEALTHCARE'::text
);


--
-- Name: doctor_qualifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.doctor_qualifications (
    id text NOT NULL,
    doctor_profile_id text NOT NULL,
    degree_name text NOT NULL,
    institute_name text NOT NULL,
    passing_year integer NOT NULL,
    specialization text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: doctor_schedule_slots; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.doctor_schedule_slots (
    id text NOT NULL,
    doctor_profile_id text NOT NULL,
    start_time timestamp(3) without time zone NOT NULL,
    end_time timestamp(3) without time zone NOT NULL,
    is_booked boolean DEFAULT false NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: emergency_contacts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.emergency_contacts (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    name text NOT NULL,
    relationship text NOT NULL,
    phone text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: encryption_keys; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.encryption_keys (
    id text NOT NULL,
    key_identifier text NOT NULL,
    algorithm text DEFAULT 'AES-256-GCM'::text NOT NULL,
    version integer DEFAULT 1 NOT NULL,
    status public."EncryptionStatus" DEFAULT 'ACTIVE'::public."EncryptionStatus" NOT NULL,
    activated_at timestamp(3) without time zone,
    expires_at timestamp(3) without time zone,
    rotation_date timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: extracted_fields; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.extracted_fields (
    id text NOT NULL,
    ocr_job_id text NOT NULL,
    field_name text NOT NULL,
    field_value text NOT NULL,
    confidence double precision DEFAULT 0.0 NOT NULL,
    bounding_box text,
    validation_status text DEFAULT 'PENDING'::text NOT NULL,
    requires_review boolean DEFAULT false NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: facilities; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facilities (
    id text NOT NULL,
    name text NOT NULL,
    legal_name text,
    facility_code text NOT NULL,
    registration_number text NOT NULL,
    facility_type text DEFAULT 'HOSPITAL'::text NOT NULL,
    ownership_type text DEFAULT 'PRIVATE'::text NOT NULL,
    building_name text,
    street_address text NOT NULL,
    city text NOT NULL,
    district text,
    state text NOT NULL,
    country text DEFAULT 'Pakistan'::text NOT NULL,
    pin_code text,
    latitude double precision,
    longitude double precision,
    timezone text DEFAULT 'Asia/Karachi'::text NOT NULL,
    phone text NOT NULL,
    emergency_phone text,
    email text,
    website text,
    profile_photo_url text,
    verification_status public."FacilityVerificationStatus" DEFAULT 'PENDING'::public."FacilityVerificationStatus" NOT NULL,
    verification_notes text,
    verified_by text,
    verified_at timestamp(3) without time zone,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    billing_currency character varying(10) DEFAULT 'USD'::character varying NOT NULL,
    unconfigured_pricing_policy character varying(50) DEFAULT 'REQUIRE_EXPLICIT_PRICE'::character varying NOT NULL
);


--
-- Name: facility_accreditations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facility_accreditations (
    id text NOT NULL,
    facility_id text NOT NULL,
    accreditation_body text NOT NULL,
    certificate_number text NOT NULL,
    valid_from timestamp(3) without time zone,
    valid_to timestamp(3) without time zone,
    status text DEFAULT 'ACTIVE'::text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: facility_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facility_audit_logs (
    id text NOT NULL,
    facility_id text NOT NULL,
    action text NOT NULL,
    performed_by text,
    details text,
    ip_address text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: facility_branches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facility_branches (
    id text NOT NULL,
    facility_id text NOT NULL,
    branch_name text NOT NULL,
    branch_code text,
    address text NOT NULL,
    city text NOT NULL,
    state text NOT NULL,
    phone text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: facility_departments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facility_departments (
    id text NOT NULL,
    facility_id text NOT NULL,
    name text NOT NULL,
    code text,
    description text,
    department_head text,
    operating_hours text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: facility_documents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facility_documents (
    id text NOT NULL,
    facility_id text NOT NULL,
    document_type text NOT NULL,
    medical_attachment_id text,
    verification_status text DEFAULT 'PENDING'::text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: facility_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facility_history (
    id text NOT NULL,
    facility_id text NOT NULL,
    action text NOT NULL,
    previous_status text,
    new_status text NOT NULL,
    reason text,
    performed_by text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: facility_licenses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facility_licenses (
    id text NOT NULL,
    facility_id text NOT NULL,
    license_type text NOT NULL,
    license_number text NOT NULL,
    issuing_authority text NOT NULL,
    issue_date timestamp(3) without time zone,
    expiry_date timestamp(3) without time zone,
    renewal_date timestamp(3) without time zone,
    verification_status text DEFAULT 'VERIFIED'::text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: facility_procedure_prices; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facility_procedure_prices (
    id text NOT NULL,
    procedure_id text NOT NULL,
    facility_id text NOT NULL,
    price double precision NOT NULL,
    currency character varying(10) DEFAULT 'USD'::character varying NOT NULL,
    effective_from timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    effective_to timestamp(3) without time zone,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: facility_rooms; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facility_rooms (
    id text NOT NULL,
    facility_id text NOT NULL,
    department_id text,
    room_number text NOT NULL,
    room_name text,
    building text,
    block text,
    floor text,
    wing text,
    room_category text DEFAULT 'CONSULTATION_ROOM'::text NOT NULL,
    capacity integer DEFAULT 1 NOT NULL,
    is_operational boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: family_consents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.family_consents (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    invitee_phone text NOT NULL,
    invitee_name text,
    relationship text NOT NULL,
    relationship_type public."FamilyRelationshipType" DEFAULT 'OTHER'::public."FamilyRelationshipType" NOT NULL,
    status public."ConsentStatus" DEFAULT 'PENDING'::public."ConsentStatus" NOT NULL,
    invitation_token text NOT NULL,
    resend_count integer DEFAULT 0 NOT NULL,
    expires_at timestamp(3) without time zone,
    accepted_at timestamp(3) without time zone,
    rejected_at timestamp(3) without time zone,
    cancelled_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: family_members; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.family_members (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    full_name text NOT NULL,
    relationship text NOT NULL,
    relationship_type public."FamilyRelationshipType" DEFAULT 'OTHER'::public."FamilyRelationshipType" NOT NULL,
    phone text NOT NULL,
    status public."FamilyMemberStatus" DEFAULT 'ACTIVE'::public."FamilyMemberStatus" NOT NULL,
    is_primary boolean DEFAULT false NOT NULL,
    is_guardian boolean DEFAULT false NOT NULL,
    is_dependent boolean DEFAULT false NOT NULL,
    is_caregiver boolean DEFAULT false NOT NULL,
    verification_status text DEFAULT 'UNVERIFIED'::text NOT NULL,
    notes text,
    archived_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    photo_key text
);


--
-- Name: faqs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.faqs (
    id text NOT NULL,
    question text NOT NULL,
    answer text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: feature_flags; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.feature_flags (
    id text NOT NULL,
    code text NOT NULL,
    name text NOT NULL,
    description text,
    status public."FeatureFlagStatus" DEFAULT 'DISABLED'::public."FeatureFlagStatus" NOT NULL,
    enabled_for_roles text[],
    enabled_for_modules text[],
    rollout_percentage integer DEFAULT 100 NOT NULL,
    version integer DEFAULT 1 NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: financing_agreements; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.financing_agreements (
    id text NOT NULL,
    confirmation_reference character varying(64) NOT NULL,
    idempotency_key character varying(128) NOT NULL,
    user_id text NOT NULL,
    patient_profile_id text,
    patient_name character varying(255) NOT NULL,
    procedure_id text NOT NULL,
    procedure_code character varying(50) NOT NULL,
    procedure_name character varying(255) NOT NULL,
    procedure_category character varying(120) NOT NULL,
    facility_id text NOT NULL,
    facility_name character varying(255) NOT NULL,
    package_id text NOT NULL,
    package_code character varying(50) NOT NULL,
    package_name character varying(255) NOT NULL,
    financing_provider character varying(120) NOT NULL,
    offer_id text,
    offer_number character varying(100),
    offer_discount_amount numeric(12,2) DEFAULT 0 NOT NULL,
    currency character varying(10) DEFAULT 'USD'::character varying NOT NULL,
    standard_charge numeric(12,2) NOT NULL,
    facility_adjusted_charge numeric(12,2) NOT NULL,
    discounted_treatment_cost numeric(12,2) NOT NULL,
    apr numeric(5,2) NOT NULL,
    processing_fee numeric(12,2) NOT NULL,
    down_payment_percent numeric(5,2) NOT NULL,
    down_payment_amount numeric(12,2) NOT NULL,
    financed_principal numeric(12,2) NOT NULL,
    tenure_months integer NOT NULL,
    estimated_monthly_installment numeric(12,2) NOT NULL,
    total_financing_interest numeric(12,2) NOT NULL,
    total_repayment numeric(12,2) NOT NULL,
    total_patient_payable numeric(12,2) NOT NULL,
    status character varying(40) DEFAULT 'ACCEPTED_PENDING_REVIEW'::character varying NOT NULL,
    terms_summary text NOT NULL,
    accepted_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: financing_application_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.financing_application_history (
    id text NOT NULL,
    application_id text NOT NULL,
    previous_status public."FinancingApplicationStatus",
    new_status public."FinancingApplicationStatus" NOT NULL,
    action text NOT NULL,
    performed_by text NOT NULL,
    performer_role text,
    notes text,
    metadata jsonb,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: financing_application_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.financing_application_seq
    START WITH 12
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: financing_applications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.financing_applications (
    id text NOT NULL,
    application_number text NOT NULL,
    user_id text NOT NULL,
    patient_profile_id text,
    facility_id text,
    treatment_offer_id text,
    financing_offer_id text,
    option_id text NOT NULL,
    partner_name text NOT NULL,
    treatment_name text,
    requested_amount numeric(12,2) NOT NULL,
    tenure_months integer NOT NULL,
    monthly_estimated_emi numeric(12,2) NOT NULL,
    monthly_income_encrypted text,
    employment_type text,
    pan_or_national_id text,
    notes text,
    status public."FinancingApplicationStatus" DEFAULT 'PENDING'::public."FinancingApplicationStatus" NOT NULL,
    admin_notes text,
    rejection_reason text,
    version integer DEFAULT 1 NOT NULL,
    submitted_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    reviewed_at timestamp(3) without time zone,
    disbursed_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: financing_offer_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.financing_offer_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: financing_offers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.financing_offers (
    id text NOT NULL,
    offer_number text NOT NULL,
    treatment_offer_id text NOT NULL,
    patient_profile_id text NOT NULL,
    partner_name text NOT NULL,
    credit_tier text,
    max_approved_amount numeric(12,2) NOT NULL,
    min_down_payment numeric(12,2) DEFAULT 0 NOT NULL,
    tenure_months integer[],
    interest_rate numeric(5,2) NOT NULL,
    processing_fee numeric(12,2) DEFAULT 0 NOT NULL,
    status text DEFAULT 'AVAILABLE'::text NOT NULL,
    expires_at timestamp(3) without time zone NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: financing_packages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.financing_packages (
    id text NOT NULL,
    code character varying(50) NOT NULL,
    name character varying(255) NOT NULL,
    provider character varying(100) NOT NULL,
    description text,
    apr double precision DEFAULT 0.00 NOT NULL,
    min_down_payment_percent double precision DEFAULT 10.00 NOT NULL,
    max_loan_multiplier double precision DEFAULT 1.50 NOT NULL,
    min_credit_score integer DEFAULT 600 NOT NULL,
    tenure_months integer[] DEFAULT ARRAY[6, 12, 24] NOT NULL,
    processing_fee double precision DEFAULT 0.00 NOT NULL,
    facility_id text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: generated_reports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.generated_reports (
    id text NOT NULL,
    report_definition_id text,
    generated_by text,
    report_name text NOT NULL,
    filters text,
    export_format public."ExportFormat" DEFAULT 'JSON'::public."ExportFormat" NOT NULL,
    file_path text,
    status public."GeneratedReportStatus" DEFAULT 'GENERATED'::public."GeneratedReportStatus" NOT NULL,
    generated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    expires_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: generated_slots; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.generated_slots (
    id text NOT NULL,
    schedule_id text NOT NULL,
    slot_date timestamp(3) without time zone NOT NULL,
    start_time text NOT NULL,
    end_time text NOT NULL,
    duration_minutes integer NOT NULL,
    status public."SlotStatus" DEFAULT 'AVAILABLE'::public."SlotStatus" NOT NULL,
    status_reason text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    source public."SlotSource" DEFAULT 'GENERATED'::public."SlotSource" NOT NULL,
    consultation_service_id text,
    notes text,
    created_by text,
    cancelled_at timestamp(3) without time zone,
    cancelled_by text,
    updated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: governance_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.governance_audit_logs (
    id text NOT NULL,
    entity_type text NOT NULL,
    entity_id text NOT NULL,
    action text NOT NULL,
    performed_by text,
    old_value text,
    new_value text,
    metadata text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: health_articles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.health_articles (
    id text NOT NULL,
    title text NOT NULL,
    summary text NOT NULL,
    body text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: health_card_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.health_card_audit_logs (
    id text NOT NULL,
    health_card_id text NOT NULL,
    action text NOT NULL,
    performed_by text,
    details text,
    ip_address text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: health_card_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.health_card_history (
    id text NOT NULL,
    health_card_id text NOT NULL,
    action text NOT NULL,
    previous_status text,
    new_status text NOT NULL,
    reason text,
    performed_by text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: health_card_qrs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.health_card_qrs (
    id text NOT NULL,
    health_card_id text NOT NULL,
    encrypted_payload text NOT NULL,
    expires_at timestamp(3) without time zone NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: health_cards; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.health_cards (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    card_number text NOT NULL,
    status public."HealthCardStatus" DEFAULT 'ACTIVE'::public."HealthCardStatus" NOT NULL,
    version integer DEFAULT 1 NOT NULL,
    emergency_flag boolean DEFAULT false NOT NULL,
    metadata text,
    issued_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    expires_at timestamp(3) without time zone NOT NULL,
    suspended_at timestamp(3) without time zone,
    blocked_at timestamp(3) without time zone,
    archived_at timestamp(3) without time zone,
    replaced_at timestamp(3) without time zone,
    previous_card_number text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: holiday_calendars; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.holiday_calendars (
    id text NOT NULL,
    facility_id text,
    name text NOT NULL,
    holiday_date timestamp(3) without time zone NOT NULL,
    is_recurring boolean DEFAULT false NOT NULL,
    description text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: insurance_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.insurance_audit_logs (
    id text NOT NULL,
    policy_id text NOT NULL,
    action text NOT NULL,
    performed_by text,
    details text,
    ip_address text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: insurance_beneficiaries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.insurance_beneficiaries (
    id text NOT NULL,
    policy_id text NOT NULL,
    full_name text NOT NULL,
    relationship text NOT NULL,
    date_of_birth timestamp(3) without time zone,
    is_primary boolean DEFAULT false NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: insurance_claim_drafts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.insurance_claim_drafts (
    id text NOT NULL,
    policy_id text NOT NULL,
    patient_profile_id text NOT NULL,
    claim_number text NOT NULL,
    status public."ClaimStatus" DEFAULT 'DRAFT'::public."ClaimStatus" NOT NULL,
    total_amount double precision NOT NULL,
    diagnosis_codes text[],
    treatment_date timestamp(3) without time zone,
    notes text,
    attached_record_ids text[],
    attached_report_ids text[],
    created_by_id text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: insurance_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.insurance_history (
    id text NOT NULL,
    policy_id text NOT NULL,
    action text NOT NULL,
    previous_status text,
    new_status text NOT NULL,
    reason text,
    performed_by text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: insurance_ocr_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.insurance_ocr_records (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    image_url text NOT NULL,
    extracted_data text NOT NULL,
    is_confirmed boolean DEFAULT false NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: insurance_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.insurance_plans (
    id text NOT NULL,
    provider_id text NOT NULL,
    name text NOT NULL,
    plan_code text NOT NULL,
    plan_type text DEFAULT 'COMPREHENSIVE'::text NOT NULL,
    deductible_amount double precision DEFAULT 0 NOT NULL,
    copay_amount double precision DEFAULT 0 NOT NULL,
    max_coverage_limit double precision DEFAULT 100000 NOT NULL,
    pre_auth_required boolean DEFAULT false NOT NULL,
    waiting_period_days integer DEFAULT 0 NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: insurance_policies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.insurance_policies (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    provider_id text,
    plan_id text,
    provider_name text NOT NULL,
    policy_number text NOT NULL,
    group_number text,
    status public."InsurancePolicyStatus" DEFAULT 'ACTIVE'::public."InsurancePolicyStatus" NOT NULL,
    coverage_details text,
    start_date timestamp(3) without time zone,
    expiry_date timestamp(3) without time zone,
    verification_status text DEFAULT 'PENDING'::text NOT NULL,
    verified_by text,
    verified_at timestamp(3) without time zone,
    copay_amount double precision,
    deductible_amount double precision,
    max_limit double precision,
    pre_auth_required boolean DEFAULT false NOT NULL,
    secondary_provider text,
    secondary_policy_number text,
    secondary_coverage text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    insurance_type text,
    is_primary boolean,
    attachment_id text,
    document_url text,
    document_name text,
    document_mime_type text,
    back_attachment_id text,
    back_document_url text,
    back_document_name text,
    back_document_mime_type text,
    member_name text
);


--
-- Name: insurance_providers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.insurance_providers (
    id text NOT NULL,
    name text NOT NULL,
    code text NOT NULL,
    contact_email text,
    contact_phone text,
    address text,
    network_type text DEFAULT 'PPO'::text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: laboratory_reports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.laboratory_reports (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    doctor_id text,
    laboratory_name text NOT NULL,
    specimen_type text,
    collected_date timestamp(3) without time zone NOT NULL,
    reported_date timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    status text DEFAULT 'FINAL'::text NOT NULL,
    overall_notes text,
    attachment_id text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    family_member_id text,
    source_type text,
    is_verified boolean
);


--
-- Name: laboratory_test_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.laboratory_test_items (
    id text NOT NULL,
    report_id text NOT NULL,
    test_name text NOT NULL,
    test_category text,
    numeric_value double precision,
    text_value text,
    unit text,
    reference_range text NOT NULL,
    reference_low double precision,
    reference_high double precision,
    flag text DEFAULT 'NORMAL'::text NOT NULL,
    status text DEFAULT 'COMPLETED'::text NOT NULL
);


--
-- Name: leave_blocks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.leave_blocks (
    id text NOT NULL,
    schedule_id text NOT NULL,
    leave_type text DEFAULT 'CASUAL'::text NOT NULL,
    start_date timestamp(3) without time zone NOT NULL,
    end_date timestamp(3) without time zone NOT NULL,
    reason text,
    approved_by text,
    status text DEFAULT 'APPROVED'::text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: maintenance_configurations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.maintenance_configurations (
    id text NOT NULL,
    mode public."MaintenanceMode" DEFAULT 'OFF'::public."MaintenanceMode" NOT NULL,
    message text,
    starts_at timestamp(3) without time zone,
    ends_at timestamp(3) without time zone,
    allow_admin_access boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: master_data_categories; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.master_data_categories (
    id text NOT NULL,
    code text NOT NULL,
    name text NOT NULL,
    description text,
    status public."GovernanceStatus" DEFAULT 'ACTIVE'::public."GovernanceStatus" NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: master_data_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.master_data_items (
    id text NOT NULL,
    category_id text NOT NULL,
    code text NOT NULL,
    name text NOT NULL,
    description text,
    sort_order integer DEFAULT 0 NOT NULL,
    is_default boolean DEFAULT false NOT NULL,
    status public."GovernanceStatus" DEFAULT 'ACTIVE'::public."GovernanceStatus" NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    clinical_practice_type text DEFAULT 'HUMAN_HEALTHCARE'::text
);


--
-- Name: media_library; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.media_library (
    id text NOT NULL,
    file_name text NOT NULL,
    original_name text NOT NULL,
    file_path text NOT NULL,
    mime_type text NOT NULL,
    file_size integer NOT NULL,
    media_type public."MediaType" DEFAULT 'OTHER'::public."MediaType" NOT NULL,
    uploaded_by text,
    metadata text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: medical_attachments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.medical_attachments (
    id text NOT NULL,
    medical_record_id text,
    patient_profile_id text NOT NULL,
    file_name text NOT NULL,
    original_name text NOT NULL,
    file_size integer NOT NULL,
    mime_type text NOT NULL,
    category public."AttachmentCategory" DEFAULT 'OTHER'::public."AttachmentCategory" NOT NULL,
    storage_key text NOT NULL,
    storage_url text NOT NULL,
    checksum text,
    version integer DEFAULT 1 NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    virus_scan_status text DEFAULT 'PENDING'::text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    dental_record_id text,
    vision_record_id text,
    family_member_id text
);


--
-- Name: medical_encounters; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.medical_encounters (
    id text NOT NULL,
    medical_record_id text NOT NULL,
    encounter_date timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    provider_name text,
    facility_name text,
    encounter_type text DEFAULT 'CONSULTATION'::text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    appointment_id text,
    doctor_profile_id text
);


--
-- Name: medical_procedures; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.medical_procedures (
    id text NOT NULL,
    medical_record_id text NOT NULL,
    name text NOT NULL,
    code text,
    performed_at timestamp(3) without time zone,
    notes text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: medical_record_addenda; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.medical_record_addenda (
    id text NOT NULL,
    medical_record_id text NOT NULL,
    author_doctor_id text NOT NULL,
    author_name text NOT NULL,
    addendum_notes text NOT NULL,
    reason text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: medical_record_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.medical_record_audit_logs (
    id text NOT NULL,
    medical_record_id text,
    attachment_id text,
    action text NOT NULL,
    performed_by text,
    details text,
    ip_address text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: medical_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.medical_records (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    title text NOT NULL,
    chief_complaint text,
    clinical_notes text,
    treatment_plan text,
    follow_up_instructions text,
    status public."MedicalRecordStatus" DEFAULT 'FINAL'::public."MedicalRecordStatus" NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_by_id text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    family_member_id text,
    source_type text,
    is_verified boolean,
    pet_id text
);


--
-- Name: medical_reports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.medical_reports (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    title text NOT NULL,
    description text,
    category public."ReportCategory" DEFAULT 'LAB'::public."ReportCategory" NOT NULL,
    status public."ReportStatus" DEFAULT 'UPLOADED'::public."ReportStatus" NOT NULL,
    report_date timestamp(3) without time zone,
    prescribed_by text,
    provider_name text,
    facility_name text,
    doctor_name text,
    page_count integer DEFAULT 1 NOT NULL,
    language text DEFAULT 'en'::text NOT NULL,
    tags text[],
    notes text,
    verification_status text DEFAULT 'UNVERIFIED'::text NOT NULL,
    verified_by text,
    verified_at timestamp(3) without time zone,
    current_version integer DEFAULT 1 NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    family_member_id text,
    source_type text,
    is_verified boolean
);


--
-- Name: notification_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notification_audit_logs (
    id text NOT NULL,
    notification_id text,
    action text NOT NULL,
    performed_by text,
    details text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: notification_preferences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notification_preferences (
    id text NOT NULL,
    user_id text NOT NULL,
    email_enabled boolean DEFAULT true NOT NULL,
    sms_enabled boolean DEFAULT true NOT NULL,
    push_enabled boolean DEFAULT true NOT NULL,
    in_app_enabled boolean DEFAULT true NOT NULL,
    webhook_enabled boolean DEFAULT false NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: notification_queues; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notification_queues (
    id text NOT NULL,
    notification_id text NOT NULL,
    attempt integer DEFAULT 1 NOT NULL,
    status public."NotificationStatus" DEFAULT 'QUEUED'::public."NotificationStatus" NOT NULL,
    next_retry_at timestamp(3) without time zone,
    last_error text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: notification_templates; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notification_templates (
    id text NOT NULL,
    code text NOT NULL,
    name text NOT NULL,
    subject text NOT NULL,
    body text NOT NULL,
    channel public."NotificationChannel" DEFAULT 'IN_APP'::public."NotificationChannel" NOT NULL,
    variables text,
    is_active boolean DEFAULT true NOT NULL,
    version integer DEFAULT 1 NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: notifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notifications (
    id text NOT NULL,
    recipient_user_id text,
    recipient_email text,
    recipient_phone text,
    title text NOT NULL,
    message text NOT NULL,
    notification_type public."NotificationType" DEFAULT 'GENERAL'::public."NotificationType" NOT NULL,
    priority public."NotificationPriority" DEFAULT 'NORMAL'::public."NotificationPriority" NOT NULL,
    channel public."NotificationChannel" DEFAULT 'IN_APP'::public."NotificationChannel" NOT NULL,
    status public."NotificationStatus" DEFAULT 'PENDING'::public."NotificationStatus" NOT NULL,
    metadata text,
    scheduled_at timestamp(3) without time zone,
    sent_at timestamp(3) without time zone,
    read_at timestamp(3) without time zone,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: ocr_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ocr_audit_logs (
    id text NOT NULL,
    ocr_job_id text,
    action text NOT NULL,
    performed_by text,
    details text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: ocr_documents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ocr_documents (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    image_url text NOT NULL,
    status text DEFAULT 'PENDING'::text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    family_member_id text
);


--
-- Name: ocr_extractions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ocr_extractions (
    id text NOT NULL,
    document_id text NOT NULL,
    extracted_data text NOT NULL,
    confidence double precision NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: ocr_jobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ocr_jobs (
    id text NOT NULL,
    medical_attachment_id text NOT NULL,
    document_type public."OCRDocumentType" DEFAULT 'UNKNOWN'::public."OCRDocumentType" NOT NULL,
    status public."OCRJobStatus" DEFAULT 'QUEUED'::public."OCRJobStatus" NOT NULL,
    submitted_by text,
    started_at timestamp(3) without time zone,
    completed_at timestamp(3) without time zone,
    processing_time_ms integer,
    overall_confidence double precision,
    confidence_level public."OCRConfidenceLevel" DEFAULT 'MEDIUM'::public."OCRConfidenceLevel" NOT NULL,
    failure_reason text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: ocr_pages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ocr_pages (
    id text NOT NULL,
    ocr_job_id text NOT NULL,
    page_number integer NOT NULL,
    image_path text,
    raw_text text,
    confidence double precision DEFAULT 0.0 NOT NULL,
    rotation_angle double precision DEFAULT 0.0 NOT NULL,
    processing_metadata text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: ocr_reviews; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ocr_reviews (
    id text NOT NULL,
    document_id text NOT NULL,
    corrected_data text NOT NULL,
    reviewed_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: ocr_templates; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ocr_templates (
    id text NOT NULL,
    code text NOT NULL,
    name text NOT NULL,
    document_type public."OCRDocumentType" NOT NULL,
    field_definitions text,
    validation_rules text,
    version integer DEFAULT 1 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: ocr_verifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ocr_verifications (
    id text NOT NULL,
    ocr_job_id text NOT NULL,
    reviewed_by text NOT NULL,
    review_status text DEFAULT 'APPROVED'::text NOT NULL,
    review_notes text,
    completed_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: organizations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.organizations (
    id text NOT NULL,
    name text NOT NULL,
    code text NOT NULL,
    logo_url text,
    primary_color text,
    secondary_color text,
    phone text,
    email text,
    website text,
    street_address text,
    city text,
    district text,
    state text,
    country text DEFAULT 'Pakistan'::text NOT NULL,
    timezone text DEFAULT 'Asia/Karachi'::text NOT NULL,
    language text DEFAULT 'en'::text NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: patient_profiles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.patient_profiles (
    id text NOT NULL,
    user_id text NOT NULL,
    patient_number text,
    first_name text,
    last_name text,
    date_of_birth timestamp(3) without time zone,
    gender text,
    blood_group text,
    nationality text,
    occupation text,
    marital_status text,
    languages text[],
    address text,
    current_address_line1 text,
    current_address_line2 text,
    current_city text,
    current_state text,
    current_district text,
    current_postal_code text,
    current_country text,
    permanent_address_line1 text,
    permanent_address_line2 text,
    permanent_city text,
    permanent_state text,
    permanent_postal_code text,
    permanent_country text,
    photo_url text,
    photo_key text,
    known_allergies text[],
    chronic_conditions text[],
    disabilities text[],
    pref_contact_method text,
    email_notifications boolean DEFAULT true NOT NULL,
    sms_notifications boolean DEFAULT true NOT NULL,
    push_notifications boolean DEFAULT true NOT NULL,
    profile_visibility text DEFAULT 'PRIVATE'::text NOT NULL,
    onboarding_step integer DEFAULT 1 NOT NULL,
    status text DEFAULT 'DRAFT'::text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    qr_sharing_enabled boolean DEFAULT false NOT NULL,
    qr_shared_fields jsonb,
    qr_preferences_updated_at timestamp(3) without time zone
);


--
-- Name: patient_referrals; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.patient_referrals (
    id text NOT NULL,
    referral_number text NOT NULL,
    patient_id text NOT NULL,
    referring_doctor_id text NOT NULL,
    referring_facility_id text NOT NULL,
    receiving_doctor_id text,
    receiving_facility_id text NOT NULL,
    medical_record_id text,
    referral_type public."ReferralType" DEFAULT 'SPECIALIST_CONSULTATION'::public."ReferralType" NOT NULL,
    priority public."ReferralPriority" DEFAULT 'ROUTINE'::public."ReferralPriority" NOT NULL,
    status public."ReferralStatus" DEFAULT 'SUBMITTED'::public."ReferralStatus" NOT NULL,
    reason_for_referral text NOT NULL,
    clinical_summary text,
    specialty_required text,
    expires_at timestamp(3) without time zone,
    accepted_at timestamp(3) without time zone,
    completed_at timestamp(3) without time zone,
    rejected_at timestamp(3) without time zone,
    rejection_reason text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    access_scope text DEFAULT 'REFERRAL_ONLY'::text NOT NULL,
    appointment_id text,
    parent_referral_id text,
    returned_at timestamp(3) without time zone,
    return_reason text,
    returned_by text,
    family_member_id text
);


--
-- Name: performance_snapshots; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.performance_snapshots (
    id text NOT NULL,
    cpu_usage double precision DEFAULT 0.0 NOT NULL,
    memory_usage double precision DEFAULT 0.0 NOT NULL,
    database_latency double precision DEFAULT 0.0 NOT NULL,
    cache_hit_rate double precision DEFAULT 1.0 NOT NULL,
    queue_depth integer DEFAULT 0 NOT NULL,
    active_users integer DEFAULT 0 NOT NULL,
    request_rate double precision DEFAULT 0.0 NOT NULL,
    error_rate double precision DEFAULT 0.0 NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: permission_groups; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.permission_groups (
    id text NOT NULL,
    name text NOT NULL,
    description text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.permissions (
    id text NOT NULL,
    group_id text,
    code text NOT NULL,
    name text NOT NULL,
    description text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: pet_clinical_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pet_clinical_records (
    id text NOT NULL,
    pet_id text NOT NULL,
    doctor_id text NOT NULL,
    doctor_name text,
    diagnosis text NOT NULL,
    treatment_plan text,
    notes text,
    weight_kg double precision,
    temperature_c double precision,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: pet_species; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pet_species (
    id text NOT NULL,
    name text NOT NULL,
    label text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: pet_vaccinations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pet_vaccinations (
    id text NOT NULL,
    pet_id text NOT NULL,
    vaccine_name text NOT NULL,
    administered_date text NOT NULL,
    due_date text,
    batch_number text,
    veterinarian text,
    clinic_name text,
    notes text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: pets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pets (
    id text NOT NULL,
    owner_user_id text NOT NULL,
    name text NOT NULL,
    species text NOT NULL,
    breed text,
    age integer,
    dob text,
    gender text,
    weight double precision,
    microchip_id text,
    notes text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: platform_governance_policies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_governance_policies (
    id text NOT NULL,
    code text NOT NULL,
    title text NOT NULL,
    description text,
    content text NOT NULL,
    version text DEFAULT '1.0'::text NOT NULL,
    effective_date timestamp(3) without time zone,
    status public."GovernanceStatus" DEFAULT 'ACTIVE'::public."GovernanceStatus" NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: platform_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_settings (
    id text NOT NULL,
    category text NOT NULL,
    key text NOT NULL,
    value text NOT NULL,
    value_type text DEFAULT 'STRING'::text NOT NULL,
    description text,
    is_public boolean DEFAULT false NOT NULL,
    updated_by text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: prescription_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.prescription_items (
    id text NOT NULL,
    prescription_id text NOT NULL,
    drug_name text NOT NULL,
    dosage text NOT NULL,
    form text NOT NULL,
    route text DEFAULT 'ORAL'::text NOT NULL,
    frequency text NOT NULL,
    duration_days integer NOT NULL,
    instructions text
);


--
-- Name: prescription_refills; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.prescription_refills (
    id text NOT NULL,
    prescription_id text NOT NULL,
    refill_date timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    refill_number integer NOT NULL,
    notes text
);


--
-- Name: prescription_reminder_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.prescription_reminder_events (
    id text NOT NULL,
    schedule_id text NOT NULL,
    prescription_id text NOT NULL,
    patient_profile_id text NOT NULL,
    scheduled_due_at timestamp(3) without time zone NOT NULL,
    processed_at timestamp(3) without time zone,
    notification_id text,
    status public."ReminderEventStatus" DEFAULT 'SCHEDULED'::public."ReminderEventStatus" NOT NULL,
    retry_count integer DEFAULT 0 NOT NULL,
    failure_reason text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: prescription_reminder_schedules; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.prescription_reminder_schedules (
    id text NOT NULL,
    prescription_id text NOT NULL,
    patient_profile_id text NOT NULL,
    doctor_id text,
    facility_id text,
    enabled boolean DEFAULT true NOT NULL,
    interval_hours integer DEFAULT 4 NOT NULL,
    reminder_start_time timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    next_due_at timestamp(3) without time zone,
    last_processed_at timestamp(3) without time zone,
    collected_at timestamp(3) without time zone,
    status public."ReminderScheduleStatus" DEFAULT 'ACTIVE'::public."ReminderScheduleStatus" NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: prescriptions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.prescriptions (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    doctor_id text NOT NULL,
    diagnosis_code text,
    status text DEFAULT 'ACTIVE'::text NOT NULL,
    discontinue_reason text,
    notes text,
    prescribed_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    family_member_id text,
    appointment_id text,
    title text,
    diagnosis text,
    facility_name text,
    source_type text,
    is_verified boolean,
    encounter_id text,
    idempotency_key text
);


--
-- Name: procedural_consent_audit_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.procedural_consent_audit_events (
    id bigint NOT NULL,
    consent_id text NOT NULL,
    actor_user_id text NOT NULL,
    previous_status public."ProceduralConsentStatus",
    new_status public."ProceduralConsentStatus" NOT NULL,
    event_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    reason text
);


--
-- Name: procedural_consent_audit_events_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.procedural_consent_audit_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: procedural_consent_audit_events_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.procedural_consent_audit_events_id_seq OWNED BY public.procedural_consent_audit_events.id;


--
-- Name: procedure_catalogue; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.procedure_catalogue (
    id text NOT NULL,
    code text NOT NULL,
    name text NOT NULL,
    category text NOT NULL,
    description text,
    standard_charge double precision DEFAULT 0 NOT NULL,
    rvu double precision,
    status text DEFAULT 'ACTIVE'::text NOT NULL,
    is_official_cpt boolean DEFAULT true NOT NULL,
    sort_order integer DEFAULT 0 NOT NULL,
    created_at timestamp(3) without time zone DEFAULT now() NOT NULL,
    updated_at timestamp(3) without time zone DEFAULT now() NOT NULL,
    currency character varying(10) DEFAULT 'USD'::character varying NOT NULL
);


--
-- Name: profile_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.profile_audit_logs (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    action text NOT NULL,
    field_changed text,
    previous_value text,
    new_value text,
    performed_by_user_id text,
    ip_address text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: qr_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.qr_audit_logs (
    id text NOT NULL,
    qr_code_id text,
    action text NOT NULL,
    performed_by text,
    details text,
    ip_address text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: qr_codes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.qr_codes (
    id text NOT NULL,
    entity_id text NOT NULL,
    entity_type public."QrEntityType" NOT NULL,
    owner_id text NOT NULL,
    token text NOT NULL,
    signature text NOT NULL,
    status public."QrStatus" DEFAULT 'ACTIVE'::public."QrStatus" NOT NULL,
    version integer DEFAULT 1 NOT NULL,
    nonce text NOT NULL,
    checksum text,
    issued_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    expires_at timestamp(3) without time zone NOT NULL,
    rotated_at timestamp(3) without time zone,
    revoked_at timestamp(3) without time zone,
    revocation_reason text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    token_hash text,
    encrypted_token text,
    token_preview text,
    environment public."QrEnvironment" DEFAULT 'LOCAL'::public."QrEnvironment" NOT NULL,
    family_member_id text
);


--
-- Name: qr_configurations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.qr_configurations (
    id text NOT NULL,
    entity_type public."QrEntityType" NOT NULL,
    default_validity_days integer DEFAULT 365 NOT NULL,
    allow_rotation boolean DEFAULT true NOT NULL,
    require_one_time_scan boolean DEFAULT false NOT NULL,
    secret_key_hash text,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: qr_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.qr_history (
    id text NOT NULL,
    qr_code_id text NOT NULL,
    action text NOT NULL,
    previous_token text,
    new_token text,
    previous_status text,
    new_status text NOT NULL,
    reason text,
    performed_by text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: qr_scan_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.qr_scan_logs (
    id text NOT NULL,
    qr_code_id text,
    entity_id text NOT NULL,
    entity_type public."QrEntityType" NOT NULL,
    verifier_user_id text,
    validation_result text NOT NULL,
    failure_reason text,
    device_info text,
    ip_address text,
    location text,
    platform text,
    scanned_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    access_outcome text,
    disclosed_fields jsonb,
    viewer_identity text
);


--
-- Name: qr_verification_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.qr_verification_logs (
    id text NOT NULL,
    qr_id text NOT NULL,
    verifier_user_id text NOT NULL,
    status text NOT NULL,
    scanned_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: record_share_grants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.record_share_grants (
    id text NOT NULL,
    medical_record_id text NOT NULL,
    granted_by_doctor_id text NOT NULL,
    recipient_type text NOT NULL,
    recipient_target text NOT NULL,
    purpose text NOT NULL,
    share_token text NOT NULL,
    expires_at timestamp(3) without time zone NOT NULL,
    is_revoked boolean DEFAULT false NOT NULL,
    revoked_at timestamp(3) without time zone,
    access_count integer DEFAULT 0 NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: recurring_schedules; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.recurring_schedules (
    id text NOT NULL,
    schedule_id text NOT NULL,
    recurrence_type text DEFAULT 'WEEKLY'::text NOT NULL,
    recurrence_days integer[],
    skip_holidays boolean DEFAULT true NOT NULL,
    skip_leave boolean DEFAULT true NOT NULL,
    start_date timestamp(3) without time zone NOT NULL,
    end_date timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: referral_attachments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.referral_attachments (
    id text NOT NULL,
    referral_id text NOT NULL,
    attachment_id text NOT NULL,
    attached_by text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: referral_notes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.referral_notes (
    id text NOT NULL,
    referral_id text NOT NULL,
    author_id text NOT NULL,
    author_role text NOT NULL,
    note_text text NOT NULL,
    is_private boolean DEFAULT false NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: referral_status_histories; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.referral_status_histories (
    id text NOT NULL,
    referral_id text NOT NULL,
    from_status public."ReferralStatus",
    to_status public."ReferralStatus" NOT NULL,
    changed_by text NOT NULL,
    reason text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: refresh_tokens; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.refresh_tokens (
    id text NOT NULL,
    user_id text NOT NULL,
    token_hash text NOT NULL,
    is_revoked boolean DEFAULT false NOT NULL,
    expires_at timestamp(3) without time zone NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: report_attachments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.report_attachments (
    id text NOT NULL,
    medical_report_id text NOT NULL,
    file_name text NOT NULL,
    original_name text,
    file_size integer NOT NULL,
    mime_type text NOT NULL,
    storage_key text,
    storage_url text NOT NULL,
    checksum text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: report_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.report_audit_logs (
    id text NOT NULL,
    medical_report_id text NOT NULL,
    action text NOT NULL,
    performed_by text,
    details text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: report_definitions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.report_definitions (
    id text NOT NULL,
    name text NOT NULL,
    code text NOT NULL,
    description text,
    report_type public."ReportType" DEFAULT 'SUMMARY'::public."ReportType" NOT NULL,
    module text NOT NULL,
    configuration text,
    is_system boolean DEFAULT false NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_by text,
    updated_by text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: report_versions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.report_versions (
    id text NOT NULL,
    medical_report_id text NOT NULL,
    version integer NOT NULL,
    file_name text NOT NULL,
    storage_key text,
    storage_url text NOT NULL,
    file_size integer NOT NULL,
    mime_type text NOT NULL,
    created_by_id text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: retention_policies; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.retention_policies (
    id text NOT NULL,
    name text NOT NULL,
    resource_type text NOT NULL,
    retention_period_days integer DEFAULT 2555 NOT NULL,
    action public."RetentionAction" DEFAULT 'ARCHIVE'::public."RetentionAction" NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: role_permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.role_permissions (
    id text NOT NULL,
    role_id text NOT NULL,
    permission_id text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roles (
    id text NOT NULL,
    name public."RoleName" NOT NULL,
    description text
);


--
-- Name: safety_hold_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.safety_hold_records (
    id text NOT NULL,
    hold_id text NOT NULL,
    appointment_id text,
    treatment_offer_id text,
    patient_profile_id text NOT NULL,
    facility_id text NOT NULL,
    encounter_id text,
    status character varying(30) DEFAULT 'ACTIVE'::character varying NOT NULL,
    hold_category character varying(100) NOT NULL,
    reason text NOT NULL,
    clinical_notes text,
    declared_by text NOT NULL,
    declared_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    resolved_by text,
    resolved_at timestamp(3) without time zone,
    resolution_notes text,
    duration_seconds integer,
    evidence_metadata jsonb,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: schedule_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schedule_audit_logs (
    id text NOT NULL,
    schedule_id text NOT NULL,
    action text NOT NULL,
    performed_by text,
    details text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: schedule_exceptions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schedule_exceptions (
    id text NOT NULL,
    schedule_id text NOT NULL,
    exception_type text NOT NULL,
    start_datetime timestamp(3) without time zone NOT NULL,
    end_datetime timestamp(3) without time zone NOT NULL,
    reason text,
    added_by text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: schedules; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schedules (
    id text NOT NULL,
    owner_type public."ScheduleOwnerType" NOT NULL,
    doctor_profile_id text,
    staff_id text,
    facility_id text,
    department_id text,
    title text NOT NULL,
    timezone text DEFAULT 'Asia/Karachi'::text NOT NULL,
    slot_duration_minutes integer DEFAULT 15 NOT NULL,
    buffer_minutes integer DEFAULT 5 NOT NULL,
    max_patients_per_slot integer DEFAULT 1 NOT NULL,
    effective_from timestamp(3) without time zone NOT NULL,
    effective_to timestamp(3) without time zone,
    is_active boolean DEFAULT true NOT NULL,
    notes text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: security_consent_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.security_consent_records (
    id text NOT NULL,
    patient_id text NOT NULL,
    consent_type public."SecurityConsentType" DEFAULT 'TREATMENT'::public."SecurityConsentType" NOT NULL,
    status public."SecurityConsentStatus" DEFAULT 'GRANTED'::public."SecurityConsentStatus" NOT NULL,
    purpose text NOT NULL,
    granted_at timestamp(3) without time zone,
    expires_at timestamp(3) without time zone,
    withdrawn_at timestamp(3) without time zone,
    captured_by text,
    evidence_reference text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    authorized_doctor_id text,
    authorized_facility_id text,
    access_scope text DEFAULT 'ALL'::text NOT NULL
);


--
-- Name: security_incidents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.security_incidents (
    id text NOT NULL,
    title text NOT NULL,
    description text NOT NULL,
    severity public."SecurityIncidentSeverity" DEFAULT 'MEDIUM'::public."SecurityIncidentSeverity" NOT NULL,
    status text DEFAULT 'OPEN'::text NOT NULL,
    reported_by text,
    resolved_by text,
    resolved_at timestamp(3) without time zone,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: security_platform_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.security_platform_audit_logs (
    id text NOT NULL,
    user_id text,
    action text NOT NULL,
    resource text NOT NULL,
    resource_id text,
    ip_address text,
    user_agent text,
    result text DEFAULT 'SUCCESS'::text NOT NULL,
    details text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: shift_assignments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.shift_assignments (
    id text NOT NULL,
    shift_id text NOT NULL,
    staff_id text NOT NULL,
    assigned_date timestamp(3) without time zone NOT NULL,
    status text DEFAULT 'ASSIGNED'::text NOT NULL,
    notes text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: shifts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.shifts (
    id text NOT NULL,
    facility_id text NOT NULL,
    department_id text,
    name text NOT NULL,
    shift_type public."ShiftType" DEFAULT 'MORNING'::public."ShiftType" NOT NULL,
    start_time text NOT NULL,
    end_time text NOT NULL,
    break_duration_minutes integer DEFAULT 30 NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: staff_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.staff_audit_logs (
    id text NOT NULL,
    staff_id text NOT NULL,
    action text NOT NULL,
    performed_by text,
    details text,
    ip_address text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: staff_certifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.staff_certifications (
    id text NOT NULL,
    staff_id text NOT NULL,
    title text NOT NULL,
    issuing_authority text NOT NULL,
    issue_date timestamp(3) without time zone,
    expiry_date timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: staff_documents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.staff_documents (
    id text NOT NULL,
    staff_id text NOT NULL,
    document_type text NOT NULL,
    medical_attachment_id text,
    verification_status text DEFAULT 'PENDING'::text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: staff_experiences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.staff_experiences (
    id text NOT NULL,
    staff_id text NOT NULL,
    designation text NOT NULL,
    organization text NOT NULL,
    start_date timestamp(3) without time zone NOT NULL,
    end_date timestamp(3) without time zone,
    is_current boolean DEFAULT false NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: staff_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.staff_history (
    id text NOT NULL,
    staff_id text NOT NULL,
    action text NOT NULL,
    previous_status text,
    new_status text NOT NULL,
    reason text,
    performed_by text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: staff_members; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.staff_members (
    id text NOT NULL,
    user_id text,
    employee_code text NOT NULL,
    full_name text NOT NULL,
    gender text,
    date_of_birth timestamp(3) without time zone,
    phone text NOT NULL,
    email text,
    emergency_contact text,
    profile_photo_url text,
    staff_type text NOT NULL,
    designation text NOT NULL,
    primary_facility_id text NOT NULL,
    secondary_facility_id text,
    primary_department_id text,
    secondary_department_id text,
    reporting_manager_id text,
    employment_type text DEFAULT 'PERMANENT'::text NOT NULL,
    employment_status text DEFAULT 'ACTIVE'::text NOT NULL,
    joining_date timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    termination_date timestamp(3) without time zone,
    notice_period_days integer DEFAULT 30 NOT NULL,
    biography text,
    languages_spoken text[],
    verification_status public."StaffVerificationStatus" DEFAULT 'PENDING'::public."StaffVerificationStatus" NOT NULL,
    verification_notes text,
    verified_by text,
    verified_at timestamp(3) without time zone,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: staff_qualifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.staff_qualifications (
    id text NOT NULL,
    staff_id text NOT NULL,
    degree_name text NOT NULL,
    institute_name text NOT NULL,
    passing_year integer NOT NULL,
    field_of_study text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: system_configurations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.system_configurations (
    id text NOT NULL,
    category public."ConfigurationType" DEFAULT 'GENERAL'::public."ConfigurationType" NOT NULL,
    key text NOT NULL,
    value text NOT NULL,
    value_type text DEFAULT 'STRING'::text NOT NULL,
    description text,
    is_encrypted boolean DEFAULT false NOT NULL,
    is_editable boolean DEFAULT true NOT NULL,
    version integer DEFAULT 1 NOT NULL,
    created_by text,
    updated_by text,
    status public."GovernanceStatus" DEFAULT 'ACTIVE'::public."GovernanceStatus" NOT NULL,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: system_health_checks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.system_health_checks (
    id text NOT NULL,
    component text NOT NULL,
    status public."SystemHealthStatus" DEFAULT 'HEALTHY'::public."SystemHealthStatus" NOT NULL,
    checked_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    response_time_ms integer DEFAULT 0 NOT NULL,
    details text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: system_metrics; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.system_metrics (
    id text NOT NULL,
    metric_category public."MetricCategory" DEFAULT 'APPLICATION'::public."MetricCategory" NOT NULL,
    metric_name text NOT NULL,
    metric_value double precision NOT NULL,
    unit text DEFAULT 'count'::text NOT NULL,
    recorded_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    metadata text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: trace_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.trace_executions (
    id text NOT NULL,
    trace_id text NOT NULL,
    service text DEFAULT 'hvapi-backend'::text NOT NULL,
    operation text NOT NULL,
    status public."TraceStatus" DEFAULT 'STARTED'::public."TraceStatus" NOT NULL,
    started_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    completed_at timestamp(3) without time zone,
    duration_ms integer,
    metadata text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: treatment_offer_clearance_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.treatment_offer_clearance_records (
    id text NOT NULL,
    treatment_offer_id text NOT NULL,
    patient_profile_id text NOT NULL,
    facility_id text NOT NULL,
    procedure_id text,
    policy_id text,
    policy_version integer DEFAULT 1 NOT NULL,
    overall_status character varying(30) DEFAULT 'PENDING'::character varying NOT NULL,
    completed_gates_count integer DEFAULT 0 NOT NULL,
    total_gates_count integer DEFAULT 0 NOT NULL,
    readiness_percentage integer DEFAULT 0 NOT NULL,
    notes text,
    cleared_at timestamp(3) without time zone,
    cleared_by text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: treatment_offer_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.treatment_offer_history (
    id text NOT NULL,
    treatment_offer_id text NOT NULL,
    previous_status public."TreatmentOfferStatus",
    new_status public."TreatmentOfferStatus" NOT NULL,
    action text NOT NULL,
    performed_by text NOT NULL,
    performer_role text,
    notes text,
    metadata jsonb,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: treatment_offer_procedures; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.treatment_offer_procedures (
    id text NOT NULL,
    treatment_offer_id text NOT NULL,
    procedure_code text NOT NULL,
    procedure_name text NOT NULL,
    category public."ProcedureCategory" DEFAULT 'SURGICAL'::public."ProcedureCategory" NOT NULL,
    quantity integer DEFAULT 1 NOT NULL,
    unit_cost numeric(12,2) NOT NULL,
    total_cost numeric(12,2) NOT NULL,
    is_optional boolean DEFAULT false NOT NULL,
    sequence_order integer DEFAULT 0 NOT NULL,
    clinical_justification text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: treatment_offer_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.treatment_offer_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: treatment_offers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.treatment_offers (
    id text NOT NULL,
    offer_number text NOT NULL,
    doctor_profile_id text NOT NULL,
    patient_profile_id text NOT NULL,
    facility_id text NOT NULL,
    encounter_id text,
    clinical_indication text NOT NULL,
    gross_estimate numeric(12,2) NOT NULL,
    discount_amount numeric(12,2) DEFAULT 0 NOT NULL,
    net_payable numeric(12,2) NOT NULL,
    currency character varying(10) DEFAULT 'PKR'::character varying NOT NULL,
    financing_eligible boolean DEFAULT false NOT NULL,
    recommended_tenure_months integer,
    status public."TreatmentOfferStatus" DEFAULT 'DRAFT'::public."TreatmentOfferStatus" NOT NULL,
    valid_until timestamp(3) without time zone NOT NULL,
    dispatched_at timestamp(3) without time zone,
    patient_viewed_at timestamp(3) without time zone,
    patient_responded_at timestamp(3) without time zone,
    patient_response_notes text,
    cancellation_reason text,
    clinical_notes text,
    terms_and_conditions text,
    version integer DEFAULT 1 NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    family_member_id text
);


--
-- Name: user_roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_roles (
    id text NOT NULL,
    user_id text NOT NULL,
    role_id text NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: user_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_sessions (
    id text NOT NULL,
    user_id text NOT NULL,
    ip_address text,
    user_agent text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id text NOT NULL,
    phone text NOT NULL,
    email text,
    password_hash text,
    status public."UserStatus" DEFAULT 'ACTIVE'::public."UserStatus" NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: vaccination_audit_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vaccination_audit_logs (
    id text NOT NULL,
    record_id text NOT NULL,
    action text NOT NULL,
    performed_by text,
    details text,
    ip_address text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: vaccination_certificates; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vaccination_certificates (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    record_id text NOT NULL,
    certificate_number text NOT NULL,
    issue_date timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    verification_status text DEFAULT 'VERIFIED'::text NOT NULL,
    qr_token text,
    report_attachment_id text,
    version integer DEFAULT 1 NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: vaccination_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vaccination_history (
    id text NOT NULL,
    record_id text NOT NULL,
    action text NOT NULL,
    previous_status text,
    new_status text NOT NULL,
    reason text,
    performed_by text,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: vaccination_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vaccination_records (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    vaccine_id text NOT NULL,
    schedule_id text,
    dose_number integer DEFAULT 1 NOT NULL,
    status public."VaccinationStatus" DEFAULT 'SCHEDULED'::public."VaccinationStatus" NOT NULL,
    due_date timestamp(3) without time zone,
    administered_date timestamp(3) without time zone,
    administered_by text,
    facility_name text,
    batch_number text,
    lot_number text,
    expiration_date timestamp(3) without time zone,
    site_of_injection text,
    route_of_admin text,
    notes text,
    is_deleted boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    family_member_id text
);


--
-- Name: vaccination_reminder_configs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vaccination_reminder_configs (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    vaccine_id text NOT NULL,
    reminder_days_before integer DEFAULT 7 NOT NULL,
    enable_email boolean DEFAULT true NOT NULL,
    enable_sms boolean DEFAULT false NOT NULL,
    enable_push boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: vaccination_schedules; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vaccination_schedules (
    id text NOT NULL,
    vaccine_id text NOT NULL,
    name text NOT NULL,
    dose_number integer NOT NULL,
    recommended_age_months integer NOT NULL,
    is_booster boolean DEFAULT false NOT NULL,
    booster_interval_days integer,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: vaccines; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vaccines (
    id text NOT NULL,
    name text NOT NULL,
    code text NOT NULL,
    manufacturer text,
    target_group public."VaccineTargetGroup" DEFAULT 'ALL'::public."VaccineTargetGroup" NOT NULL,
    min_age_months integer DEFAULT 0 NOT NULL,
    max_age_months integer,
    total_doses_required integer DEFAULT 1 NOT NULL,
    min_interval_days integer DEFAULT 0 NOT NULL,
    description text,
    contraindications text[] DEFAULT ARRAY[]::text[],
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL
);


--
-- Name: vision_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vision_records (
    id text NOT NULL,
    patient_profile_id text NOT NULL,
    doctor_id text NOT NULL,
    examination_date timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    od_sphere double precision,
    od_cylinder double precision,
    od_axis integer,
    od_addition double precision,
    od_visual_acuity text,
    od_iop_mm_hg double precision,
    os_sphere double precision,
    os_cylinder double precision,
    os_axis integer,
    os_addition double precision,
    os_visual_acuity text,
    os_iop_mm_hg double precision,
    contact_lens_base_curve double precision,
    contact_lens_diameter double precision,
    clinical_notes text,
    recommendations text,
    status text DEFAULT 'FINAL'::text NOT NULL,
    is_archived boolean DEFAULT false NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp(3) without time zone NOT NULL,
    family_member_id text
);


--
-- Name: vital_signs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vital_signs (
    id text NOT NULL,
    medical_record_id text NOT NULL,
    height_cm double precision,
    weight_kg double precision,
    bmi double precision,
    systolic_bp integer,
    diastolic_bp integer,
    pulse_bpm integer,
    respiration_rate integer,
    temperature_c double precision,
    blood_sugar_mg_dl double precision,
    oxygen_saturation double precision,
    recorded_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: working_hours; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.working_hours (
    id text NOT NULL,
    schedule_id text NOT NULL,
    day_of_week integer NOT NULL,
    session_type public."SessionType" DEFAULT 'MORNING'::public."SessionType" NOT NULL,
    start_time text NOT NULL,
    end_time text NOT NULL,
    break_start text,
    break_end text,
    is_enabled boolean DEFAULT true NOT NULL,
    created_at timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: procedural_consent_audit_events id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_audit_events ALTER COLUMN id SET DEFAULT nextval('public.procedural_consent_audit_events_id_seq'::regclass);


--
-- Name: _prisma_migrations _prisma_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public._prisma_migrations
    ADD CONSTRAINT _prisma_migrations_pkey PRIMARY KEY (id);


--
-- Name: analytics_report_audit_logs analytics_report_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analytics_report_audit_logs
    ADD CONSTRAINT analytics_report_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: analytics_snapshots analytics_snapshots_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.analytics_snapshots
    ADD CONSTRAINT analytics_snapshots_pkey PRIMARY KEY (id);


--
-- Name: application_logs application_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.application_logs
    ADD CONSTRAINT application_logs_pkey PRIMARY KEY (id);


--
-- Name: appointment_policies appointment_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointment_policies
    ADD CONSTRAINT appointment_policies_pkey PRIMARY KEY (id);


--
-- Name: appointment_procedure_links appointment_procedure_links_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointment_procedure_links
    ADD CONSTRAINT appointment_procedure_links_pkey PRIMARY KEY (id);


--
-- Name: appointments appointments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointments
    ADD CONSTRAINT appointments_pkey PRIMARY KEY (id);


--
-- Name: attachment_versions attachment_versions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.attachment_versions
    ADD CONSTRAINT attachment_versions_pkey PRIMARY KEY (id);


--
-- Name: audit_logs audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_pkey PRIMARY KEY (id);


--
-- Name: auth_otps auth_otps_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_otps
    ADD CONSTRAINT auth_otps_pkey PRIMARY KEY (id);


--
-- Name: background_jobs background_jobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.background_jobs
    ADD CONSTRAINT background_jobs_pkey PRIMARY KEY (id);


--
-- Name: cash_discount_requests cash_discount_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_discount_requests
    ADD CONSTRAINT cash_discount_requests_pkey PRIMARY KEY (id);


--
-- Name: clearance_decision_items clearance_decision_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clearance_decision_items
    ADD CONSTRAINT clearance_decision_items_pkey PRIMARY KEY (id);


--
-- Name: clearance_policies clearance_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clearance_policies
    ADD CONSTRAINT clearance_policies_pkey PRIMARY KEY (id);


--
-- Name: clearance_policy_items clearance_policy_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clearance_policy_items
    ADD CONSTRAINT clearance_policy_items_pkey PRIMARY KEY (id);


--
-- Name: clearance_requirements clearance_requirements_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clearance_requirements
    ADD CONSTRAINT clearance_requirements_pkey PRIMARY KEY (id);


--
-- Name: clinical_diagnoses clinical_diagnoses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clinical_diagnoses
    ADD CONSTRAINT clinical_diagnoses_pkey PRIMARY KEY (id);


--
-- Name: clinical_practice_types clinical_practice_types_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clinical_practice_types
    ADD CONSTRAINT clinical_practice_types_pkey PRIMARY KEY (id);


--
-- Name: cms_announcements cms_announcements_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cms_announcements
    ADD CONSTRAINT cms_announcements_pkey PRIMARY KEY (id);


--
-- Name: cms_audit_logs cms_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cms_audit_logs
    ADD CONSTRAINT cms_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: cms_banners cms_banners_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cms_banners
    ADD CONSTRAINT cms_banners_pkey PRIMARY KEY (id);


--
-- Name: cms_faqs cms_faqs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cms_faqs
    ADD CONSTRAINT cms_faqs_pkey PRIMARY KEY (id);


--
-- Name: cms_pages cms_pages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cms_pages
    ADD CONSTRAINT cms_pages_pkey PRIMARY KEY (id);


--
-- Name: cms_policies cms_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cms_policies
    ADD CONSTRAINT cms_policies_pkey PRIMARY KEY (id);


--
-- Name: compliance_reports compliance_reports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.compliance_reports
    ADD CONSTRAINT compliance_reports_pkey PRIMARY KEY (id);


--
-- Name: configuration_versions configuration_versions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.configuration_versions
    ADD CONSTRAINT configuration_versions_pkey PRIMARY KEY (id);


--
-- Name: consent_history consent_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.consent_history
    ADD CONSTRAINT consent_history_pkey PRIMARY KEY (id);


--
-- Name: consent_records consent_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.consent_records
    ADD CONSTRAINT consent_records_pkey PRIMARY KEY (id);


--
-- Name: content_blocks content_blocks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.content_blocks
    ADD CONSTRAINT content_blocks_pkey PRIMARY KEY (id);


--
-- Name: conversations conversations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conversations
    ADD CONSTRAINT conversations_pkey PRIMARY KEY (id);


--
-- Name: dashboard_widgets dashboard_widgets_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dashboard_widgets
    ADD CONSTRAINT dashboard_widgets_pkey PRIMARY KEY (id);


--
-- Name: dental_records dental_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dental_records
    ADD CONSTRAINT dental_records_pkey PRIMARY KEY (id);


--
-- Name: direct_messages direct_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_messages
    ADD CONSTRAINT direct_messages_pkey PRIMARY KEY (id);


--
-- Name: direct_report_uploads direct_report_uploads_medical_record_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_report_uploads
    ADD CONSTRAINT direct_report_uploads_medical_record_id_key UNIQUE (medical_record_id);


--
-- Name: direct_report_uploads direct_report_uploads_original_attachment_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_report_uploads
    ADD CONSTRAINT direct_report_uploads_original_attachment_id_key UNIQUE (original_attachment_id);


--
-- Name: direct_report_uploads direct_report_uploads_original_version_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_report_uploads
    ADD CONSTRAINT direct_report_uploads_original_version_id_key UNIQUE (original_version_id);


--
-- Name: direct_report_uploads direct_report_uploads_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_report_uploads
    ADD CONSTRAINT direct_report_uploads_pkey PRIMARY KEY (id);


--
-- Name: doctor_audit_logs doctor_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_audit_logs
    ADD CONSTRAINT doctor_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: doctor_certifications doctor_certifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_certifications
    ADD CONSTRAINT doctor_certifications_pkey PRIMARY KEY (id);


--
-- Name: doctor_consultation_services doctor_consultation_services_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_consultation_services
    ADD CONSTRAINT doctor_consultation_services_pkey PRIMARY KEY (id);


--
-- Name: doctor_documents doctor_documents_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_documents
    ADD CONSTRAINT doctor_documents_pkey PRIMARY KEY (id);


--
-- Name: doctor_experiences doctor_experiences_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_experiences
    ADD CONSTRAINT doctor_experiences_pkey PRIMARY KEY (id);


--
-- Name: doctor_facilities doctor_facilities_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_facilities
    ADD CONSTRAINT doctor_facilities_pkey PRIMARY KEY (id);


--
-- Name: doctor_history doctor_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_history
    ADD CONSTRAINT doctor_history_pkey PRIMARY KEY (id);


--
-- Name: doctor_profiles doctor_profiles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_profiles
    ADD CONSTRAINT doctor_profiles_pkey PRIMARY KEY (id);


--
-- Name: doctor_qualifications doctor_qualifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_qualifications
    ADD CONSTRAINT doctor_qualifications_pkey PRIMARY KEY (id);


--
-- Name: doctor_schedule_slots doctor_schedule_slots_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_schedule_slots
    ADD CONSTRAINT doctor_schedule_slots_pkey PRIMARY KEY (id);


--
-- Name: direct_report_uploads dr_account_idempotency_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_report_uploads
    ADD CONSTRAINT dr_account_idempotency_key UNIQUE (patient_profile_id, idempotency_key);


--
-- Name: direct_report_uploads dr_storage_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_report_uploads
    ADD CONSTRAINT dr_storage_key UNIQUE (storage_key);


--
-- Name: emergency_contacts emergency_contacts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.emergency_contacts
    ADD CONSTRAINT emergency_contacts_pkey PRIMARY KEY (id);


--
-- Name: encryption_keys encryption_keys_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.encryption_keys
    ADD CONSTRAINT encryption_keys_pkey PRIMARY KEY (id);


--
-- Name: extracted_fields extracted_fields_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.extracted_fields
    ADD CONSTRAINT extracted_fields_pkey PRIMARY KEY (id);


--
-- Name: facilities facilities_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facilities
    ADD CONSTRAINT facilities_pkey PRIMARY KEY (id);


--
-- Name: facility_accreditations facility_accreditations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_accreditations
    ADD CONSTRAINT facility_accreditations_pkey PRIMARY KEY (id);


--
-- Name: facility_audit_logs facility_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_audit_logs
    ADD CONSTRAINT facility_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: facility_branches facility_branches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_branches
    ADD CONSTRAINT facility_branches_pkey PRIMARY KEY (id);


--
-- Name: facility_departments facility_departments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_departments
    ADD CONSTRAINT facility_departments_pkey PRIMARY KEY (id);


--
-- Name: facility_documents facility_documents_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_documents
    ADD CONSTRAINT facility_documents_pkey PRIMARY KEY (id);


--
-- Name: facility_history facility_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_history
    ADD CONSTRAINT facility_history_pkey PRIMARY KEY (id);


--
-- Name: facility_licenses facility_licenses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_licenses
    ADD CONSTRAINT facility_licenses_pkey PRIMARY KEY (id);


--
-- Name: facility_procedure_prices facility_procedure_prices_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_procedure_prices
    ADD CONSTRAINT facility_procedure_prices_pkey PRIMARY KEY (id);


--
-- Name: facility_rooms facility_rooms_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_rooms
    ADD CONSTRAINT facility_rooms_pkey PRIMARY KEY (id);


--
-- Name: family_consents family_consents_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.family_consents
    ADD CONSTRAINT family_consents_pkey PRIMARY KEY (id);


--
-- Name: family_members family_members_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.family_members
    ADD CONSTRAINT family_members_pkey PRIMARY KEY (id);


--
-- Name: faqs faqs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.faqs
    ADD CONSTRAINT faqs_pkey PRIMARY KEY (id);


--
-- Name: feature_flags feature_flags_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.feature_flags
    ADD CONSTRAINT feature_flags_pkey PRIMARY KEY (id);


--
-- Name: financing_agreements financing_agreements_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_agreements
    ADD CONSTRAINT financing_agreements_pkey PRIMARY KEY (id);


--
-- Name: financing_application_history financing_application_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_application_history
    ADD CONSTRAINT financing_application_history_pkey PRIMARY KEY (id);


--
-- Name: financing_applications financing_applications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_applications
    ADD CONSTRAINT financing_applications_pkey PRIMARY KEY (id);


--
-- Name: financing_offers financing_offers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_offers
    ADD CONSTRAINT financing_offers_pkey PRIMARY KEY (id);


--
-- Name: financing_packages financing_packages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_packages
    ADD CONSTRAINT financing_packages_pkey PRIMARY KEY (id);


--
-- Name: generated_reports generated_reports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.generated_reports
    ADD CONSTRAINT generated_reports_pkey PRIMARY KEY (id);


--
-- Name: generated_slots generated_slots_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.generated_slots
    ADD CONSTRAINT generated_slots_pkey PRIMARY KEY (id);


--
-- Name: governance_audit_logs governance_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.governance_audit_logs
    ADD CONSTRAINT governance_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: health_articles health_articles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.health_articles
    ADD CONSTRAINT health_articles_pkey PRIMARY KEY (id);


--
-- Name: health_card_audit_logs health_card_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.health_card_audit_logs
    ADD CONSTRAINT health_card_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: health_card_history health_card_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.health_card_history
    ADD CONSTRAINT health_card_history_pkey PRIMARY KEY (id);


--
-- Name: health_card_qrs health_card_qrs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.health_card_qrs
    ADD CONSTRAINT health_card_qrs_pkey PRIMARY KEY (id);


--
-- Name: health_cards health_cards_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.health_cards
    ADD CONSTRAINT health_cards_pkey PRIMARY KEY (id);


--
-- Name: holiday_calendars holiday_calendars_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.holiday_calendars
    ADD CONSTRAINT holiday_calendars_pkey PRIMARY KEY (id);


--
-- Name: insurance_audit_logs insurance_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_audit_logs
    ADD CONSTRAINT insurance_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: insurance_beneficiaries insurance_beneficiaries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_beneficiaries
    ADD CONSTRAINT insurance_beneficiaries_pkey PRIMARY KEY (id);


--
-- Name: insurance_claim_drafts insurance_claim_drafts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_claim_drafts
    ADD CONSTRAINT insurance_claim_drafts_pkey PRIMARY KEY (id);


--
-- Name: insurance_history insurance_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_history
    ADD CONSTRAINT insurance_history_pkey PRIMARY KEY (id);


--
-- Name: insurance_ocr_records insurance_ocr_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_ocr_records
    ADD CONSTRAINT insurance_ocr_records_pkey PRIMARY KEY (id);


--
-- Name: insurance_plans insurance_plans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_plans
    ADD CONSTRAINT insurance_plans_pkey PRIMARY KEY (id);


--
-- Name: insurance_policies insurance_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_policies
    ADD CONSTRAINT insurance_policies_pkey PRIMARY KEY (id);


--
-- Name: insurance_providers insurance_providers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_providers
    ADD CONSTRAINT insurance_providers_pkey PRIMARY KEY (id);


--
-- Name: laboratory_reports laboratory_reports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.laboratory_reports
    ADD CONSTRAINT laboratory_reports_pkey PRIMARY KEY (id);


--
-- Name: laboratory_test_items laboratory_test_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.laboratory_test_items
    ADD CONSTRAINT laboratory_test_items_pkey PRIMARY KEY (id);


--
-- Name: leave_blocks leave_blocks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.leave_blocks
    ADD CONSTRAINT leave_blocks_pkey PRIMARY KEY (id);


--
-- Name: maintenance_configurations maintenance_configurations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.maintenance_configurations
    ADD CONSTRAINT maintenance_configurations_pkey PRIMARY KEY (id);


--
-- Name: master_data_categories master_data_categories_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.master_data_categories
    ADD CONSTRAINT master_data_categories_pkey PRIMARY KEY (id);


--
-- Name: master_data_items master_data_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.master_data_items
    ADD CONSTRAINT master_data_items_pkey PRIMARY KEY (id);


--
-- Name: media_library media_library_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.media_library
    ADD CONSTRAINT media_library_pkey PRIMARY KEY (id);


--
-- Name: medical_attachments medical_attachments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_attachments
    ADD CONSTRAINT medical_attachments_pkey PRIMARY KEY (id);


--
-- Name: medical_encounters medical_encounters_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_encounters
    ADD CONSTRAINT medical_encounters_pkey PRIMARY KEY (id);


--
-- Name: medical_procedures medical_procedures_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_procedures
    ADD CONSTRAINT medical_procedures_pkey PRIMARY KEY (id);


--
-- Name: medical_record_addenda medical_record_addenda_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_record_addenda
    ADD CONSTRAINT medical_record_addenda_pkey PRIMARY KEY (id);


--
-- Name: medical_record_audit_logs medical_record_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_record_audit_logs
    ADD CONSTRAINT medical_record_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: medical_records medical_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_records
    ADD CONSTRAINT medical_records_pkey PRIMARY KEY (id);


--
-- Name: medical_reports medical_reports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_reports
    ADD CONSTRAINT medical_reports_pkey PRIMARY KEY (id);


--
-- Name: notification_audit_logs notification_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notification_audit_logs
    ADD CONSTRAINT notification_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: notification_preferences notification_preferences_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notification_preferences
    ADD CONSTRAINT notification_preferences_pkey PRIMARY KEY (id);


--
-- Name: notification_queues notification_queues_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notification_queues
    ADD CONSTRAINT notification_queues_pkey PRIMARY KEY (id);


--
-- Name: notification_templates notification_templates_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notification_templates
    ADD CONSTRAINT notification_templates_pkey PRIMARY KEY (id);


--
-- Name: notifications notifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_pkey PRIMARY KEY (id);


--
-- Name: ocr_audit_logs ocr_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_audit_logs
    ADD CONSTRAINT ocr_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: ocr_documents ocr_documents_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_documents
    ADD CONSTRAINT ocr_documents_pkey PRIMARY KEY (id);


--
-- Name: ocr_extractions ocr_extractions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_extractions
    ADD CONSTRAINT ocr_extractions_pkey PRIMARY KEY (id);


--
-- Name: ocr_jobs ocr_jobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_jobs
    ADD CONSTRAINT ocr_jobs_pkey PRIMARY KEY (id);


--
-- Name: ocr_pages ocr_pages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_pages
    ADD CONSTRAINT ocr_pages_pkey PRIMARY KEY (id);


--
-- Name: ocr_reviews ocr_reviews_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_reviews
    ADD CONSTRAINT ocr_reviews_pkey PRIMARY KEY (id);


--
-- Name: ocr_templates ocr_templates_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_templates
    ADD CONSTRAINT ocr_templates_pkey PRIMARY KEY (id);


--
-- Name: ocr_verifications ocr_verifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_verifications
    ADD CONSTRAINT ocr_verifications_pkey PRIMARY KEY (id);


--
-- Name: organizations organizations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.organizations
    ADD CONSTRAINT organizations_pkey PRIMARY KEY (id);


--
-- Name: patient_profiles patient_profiles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.patient_profiles
    ADD CONSTRAINT patient_profiles_pkey PRIMARY KEY (id);


--
-- Name: patient_referrals patient_referrals_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.patient_referrals
    ADD CONSTRAINT patient_referrals_pkey PRIMARY KEY (id);


--
-- Name: performance_snapshots performance_snapshots_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.performance_snapshots
    ADD CONSTRAINT performance_snapshots_pkey PRIMARY KEY (id);


--
-- Name: permission_groups permission_groups_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permission_groups
    ADD CONSTRAINT permission_groups_pkey PRIMARY KEY (id);


--
-- Name: permissions permissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permissions
    ADD CONSTRAINT permissions_pkey PRIMARY KEY (id);


--
-- Name: pet_clinical_records pet_clinical_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pet_clinical_records
    ADD CONSTRAINT pet_clinical_records_pkey PRIMARY KEY (id);


--
-- Name: pet_species pet_species_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pet_species
    ADD CONSTRAINT pet_species_pkey PRIMARY KEY (id);


--
-- Name: pet_vaccinations pet_vaccinations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pet_vaccinations
    ADD CONSTRAINT pet_vaccinations_pkey PRIMARY KEY (id);


--
-- Name: pets pets_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pets
    ADD CONSTRAINT pets_pkey PRIMARY KEY (id);


--
-- Name: platform_governance_policies platform_governance_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_governance_policies
    ADD CONSTRAINT platform_governance_policies_pkey PRIMARY KEY (id);


--
-- Name: platform_settings platform_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_settings
    ADD CONSTRAINT platform_settings_pkey PRIMARY KEY (id);


--
-- Name: prescription_items prescription_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescription_items
    ADD CONSTRAINT prescription_items_pkey PRIMARY KEY (id);


--
-- Name: prescription_refills prescription_refills_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescription_refills
    ADD CONSTRAINT prescription_refills_pkey PRIMARY KEY (id);


--
-- Name: prescription_reminder_events prescription_reminder_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescription_reminder_events
    ADD CONSTRAINT prescription_reminder_events_pkey PRIMARY KEY (id);


--
-- Name: prescription_reminder_schedules prescription_reminder_schedules_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescription_reminder_schedules
    ADD CONSTRAINT prescription_reminder_schedules_pkey PRIMARY KEY (id);


--
-- Name: prescriptions prescriptions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescriptions
    ADD CONSTRAINT prescriptions_pkey PRIMARY KEY (id);


--
-- Name: procedural_consent_audit_events procedural_consent_audit_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_audit_events
    ADD CONSTRAINT procedural_consent_audit_events_pkey PRIMARY KEY (id);


--
-- Name: procedural_consent_evidence procedural_consent_evidence_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_evidence
    ADD CONSTRAINT procedural_consent_evidence_pkey PRIMARY KEY (id);


--
-- Name: procedure_catalogue procedure_catalogue_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedure_catalogue
    ADD CONSTRAINT procedure_catalogue_code_key UNIQUE (code);


--
-- Name: procedure_catalogue procedure_catalogue_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedure_catalogue
    ADD CONSTRAINT procedure_catalogue_pkey PRIMARY KEY (id);


--
-- Name: profile_audit_logs profile_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profile_audit_logs
    ADD CONSTRAINT profile_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: qr_audit_logs qr_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.qr_audit_logs
    ADD CONSTRAINT qr_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: qr_codes qr_codes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.qr_codes
    ADD CONSTRAINT qr_codes_pkey PRIMARY KEY (id);


--
-- Name: qr_configurations qr_configurations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.qr_configurations
    ADD CONSTRAINT qr_configurations_pkey PRIMARY KEY (id);


--
-- Name: qr_history qr_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.qr_history
    ADD CONSTRAINT qr_history_pkey PRIMARY KEY (id);


--
-- Name: qr_scan_logs qr_scan_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.qr_scan_logs
    ADD CONSTRAINT qr_scan_logs_pkey PRIMARY KEY (id);


--
-- Name: qr_verification_logs qr_verification_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.qr_verification_logs
    ADD CONSTRAINT qr_verification_logs_pkey PRIMARY KEY (id);


--
-- Name: record_share_grants record_share_grants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.record_share_grants
    ADD CONSTRAINT record_share_grants_pkey PRIMARY KEY (id);


--
-- Name: recurring_schedules recurring_schedules_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.recurring_schedules
    ADD CONSTRAINT recurring_schedules_pkey PRIMARY KEY (id);


--
-- Name: referral_attachments referral_attachments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referral_attachments
    ADD CONSTRAINT referral_attachments_pkey PRIMARY KEY (id);


--
-- Name: referral_notes referral_notes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referral_notes
    ADD CONSTRAINT referral_notes_pkey PRIMARY KEY (id);


--
-- Name: referral_status_histories referral_status_histories_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referral_status_histories
    ADD CONSTRAINT referral_status_histories_pkey PRIMARY KEY (id);


--
-- Name: refresh_tokens refresh_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.refresh_tokens
    ADD CONSTRAINT refresh_tokens_pkey PRIMARY KEY (id);


--
-- Name: report_attachments report_attachments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_attachments
    ADD CONSTRAINT report_attachments_pkey PRIMARY KEY (id);


--
-- Name: report_audit_logs report_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_audit_logs
    ADD CONSTRAINT report_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: report_definitions report_definitions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_definitions
    ADD CONSTRAINT report_definitions_pkey PRIMARY KEY (id);


--
-- Name: report_versions report_versions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_versions
    ADD CONSTRAINT report_versions_pkey PRIMARY KEY (id);


--
-- Name: retention_policies retention_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.retention_policies
    ADD CONSTRAINT retention_policies_pkey PRIMARY KEY (id);


--
-- Name: role_permissions role_permissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT role_permissions_pkey PRIMARY KEY (id);


--
-- Name: roles roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT roles_pkey PRIMARY KEY (id);


--
-- Name: safety_hold_records safety_hold_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.safety_hold_records
    ADD CONSTRAINT safety_hold_records_pkey PRIMARY KEY (id);


--
-- Name: schedule_audit_logs schedule_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedule_audit_logs
    ADD CONSTRAINT schedule_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: schedule_exceptions schedule_exceptions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedule_exceptions
    ADD CONSTRAINT schedule_exceptions_pkey PRIMARY KEY (id);


--
-- Name: schedules schedules_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedules
    ADD CONSTRAINT schedules_pkey PRIMARY KEY (id);


--
-- Name: security_consent_records security_consent_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.security_consent_records
    ADD CONSTRAINT security_consent_records_pkey PRIMARY KEY (id);


--
-- Name: security_incidents security_incidents_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.security_incidents
    ADD CONSTRAINT security_incidents_pkey PRIMARY KEY (id);


--
-- Name: security_platform_audit_logs security_platform_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.security_platform_audit_logs
    ADD CONSTRAINT security_platform_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: shift_assignments shift_assignments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shift_assignments
    ADD CONSTRAINT shift_assignments_pkey PRIMARY KEY (id);


--
-- Name: shifts shifts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shifts
    ADD CONSTRAINT shifts_pkey PRIMARY KEY (id);


--
-- Name: staff_audit_logs staff_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_audit_logs
    ADD CONSTRAINT staff_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: staff_certifications staff_certifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_certifications
    ADD CONSTRAINT staff_certifications_pkey PRIMARY KEY (id);


--
-- Name: staff_documents staff_documents_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_documents
    ADD CONSTRAINT staff_documents_pkey PRIMARY KEY (id);


--
-- Name: staff_experiences staff_experiences_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_experiences
    ADD CONSTRAINT staff_experiences_pkey PRIMARY KEY (id);


--
-- Name: staff_history staff_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_history
    ADD CONSTRAINT staff_history_pkey PRIMARY KEY (id);


--
-- Name: staff_members staff_members_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_members
    ADD CONSTRAINT staff_members_pkey PRIMARY KEY (id);


--
-- Name: staff_qualifications staff_qualifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_qualifications
    ADD CONSTRAINT staff_qualifications_pkey PRIMARY KEY (id);


--
-- Name: system_configurations system_configurations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.system_configurations
    ADD CONSTRAINT system_configurations_pkey PRIMARY KEY (id);


--
-- Name: system_health_checks system_health_checks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.system_health_checks
    ADD CONSTRAINT system_health_checks_pkey PRIMARY KEY (id);


--
-- Name: system_metrics system_metrics_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.system_metrics
    ADD CONSTRAINT system_metrics_pkey PRIMARY KEY (id);


--
-- Name: trace_executions trace_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.trace_executions
    ADD CONSTRAINT trace_executions_pkey PRIMARY KEY (id);


--
-- Name: treatment_offer_clearance_records treatment_offer_clearance_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offer_clearance_records
    ADD CONSTRAINT treatment_offer_clearance_records_pkey PRIMARY KEY (id);


--
-- Name: treatment_offer_history treatment_offer_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offer_history
    ADD CONSTRAINT treatment_offer_history_pkey PRIMARY KEY (id);


--
-- Name: treatment_offer_procedures treatment_offer_procedures_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offer_procedures
    ADD CONSTRAINT treatment_offer_procedures_pkey PRIMARY KEY (id);


--
-- Name: treatment_offers treatment_offers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offers
    ADD CONSTRAINT treatment_offers_pkey PRIMARY KEY (id);


--
-- Name: user_roles user_roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_pkey PRIMARY KEY (id);


--
-- Name: user_sessions user_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_sessions
    ADD CONSTRAINT user_sessions_pkey PRIMARY KEY (id);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: vaccination_audit_logs vaccination_audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_audit_logs
    ADD CONSTRAINT vaccination_audit_logs_pkey PRIMARY KEY (id);


--
-- Name: vaccination_certificates vaccination_certificates_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_certificates
    ADD CONSTRAINT vaccination_certificates_pkey PRIMARY KEY (id);


--
-- Name: vaccination_history vaccination_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_history
    ADD CONSTRAINT vaccination_history_pkey PRIMARY KEY (id);


--
-- Name: vaccination_records vaccination_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_records
    ADD CONSTRAINT vaccination_records_pkey PRIMARY KEY (id);


--
-- Name: vaccination_reminder_configs vaccination_reminder_configs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_reminder_configs
    ADD CONSTRAINT vaccination_reminder_configs_pkey PRIMARY KEY (id);


--
-- Name: vaccination_schedules vaccination_schedules_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_schedules
    ADD CONSTRAINT vaccination_schedules_pkey PRIMARY KEY (id);


--
-- Name: vaccines vaccines_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccines
    ADD CONSTRAINT vaccines_pkey PRIMARY KEY (id);


--
-- Name: vision_records vision_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vision_records
    ADD CONSTRAINT vision_records_pkey PRIMARY KEY (id);


--
-- Name: vital_signs vital_signs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vital_signs
    ADD CONSTRAINT vital_signs_pkey PRIMARY KEY (id);


--
-- Name: working_hours working_hours_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.working_hours
    ADD CONSTRAINT working_hours_pkey PRIMARY KEY (id);


--
-- Name: analytics_snapshots_module_metric_snapshot_date_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX analytics_snapshots_module_metric_snapshot_date_idx ON public.analytics_snapshots USING btree (module, metric, snapshot_date);


--
-- Name: application_logs_request_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX application_logs_request_id_idx ON public.application_logs USING btree (request_id);


--
-- Name: application_logs_severity_service_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX application_logs_severity_service_idx ON public.application_logs USING btree (severity, service);


--
-- Name: application_logs_trace_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX application_logs_trace_id_idx ON public.application_logs USING btree (trace_id);


--
-- Name: appointment_policies_facility_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX appointment_policies_facility_id_key ON public.appointment_policies USING btree (facility_id);


--
-- Name: appointments_appointment_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX appointments_appointment_number_key ON public.appointments USING btree (appointment_number);


--
-- Name: appointments_doctor_profile_id_appointment_date_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX appointments_doctor_profile_id_appointment_date_idx ON public.appointments USING btree (doctor_profile_id, appointment_date);


--
-- Name: appointments_facility_id_appointment_date_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX appointments_facility_id_appointment_date_idx ON public.appointments USING btree (facility_id, appointment_date);


--
-- Name: appointments_facility_room_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX appointments_facility_room_id_idx ON public.appointments USING btree (facility_room_id);


--
-- Name: appointments_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX appointments_family_member_id_idx ON public.appointments USING btree (family_member_id);


--
-- Name: appointments_patient_profile_id_appointment_date_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX appointments_patient_profile_id_appointment_date_idx ON public.appointments USING btree (patient_profile_id, appointment_date);


--
-- Name: appointments_patient_profile_id_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX appointments_patient_profile_id_family_member_id_idx ON public.appointments USING btree (patient_profile_id, family_member_id);


--
-- Name: appointments_pet_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX appointments_pet_id_idx ON public.appointments USING btree (pet_id);


--
-- Name: appointments_referral_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX appointments_referral_id_idx ON public.appointments USING btree (referral_id);


--
-- Name: appointments_slot_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX appointments_slot_id_idx ON public.appointments USING btree (slot_id);


--
-- Name: appointments_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX appointments_status_idx ON public.appointments USING btree (status);


--
-- Name: cash_discount_requests_doctor_profile_id_status_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX cash_discount_requests_doctor_profile_id_status_created_at_idx ON public.cash_discount_requests USING btree (doctor_profile_id, status, created_at);


--
-- Name: cash_discount_requests_facility_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX cash_discount_requests_facility_id_status_idx ON public.cash_discount_requests USING btree (facility_id, status);


--
-- Name: cash_discount_requests_idempotency_key_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX cash_discount_requests_idempotency_key_key ON public.cash_discount_requests USING btree (idempotency_key);


--
-- Name: cash_discount_requests_patient_profile_id_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX cash_discount_requests_patient_profile_id_created_at_idx ON public.cash_discount_requests USING btree (patient_profile_id, created_at);


--
-- Name: cash_discount_requests_request_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX cash_discount_requests_request_number_key ON public.cash_discount_requests USING btree (request_number);


--
-- Name: cash_discount_requests_status_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX cash_discount_requests_status_created_at_idx ON public.cash_discount_requests USING btree (status, created_at);


--
-- Name: cdr_dup_lookup_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX cdr_dup_lookup_idx ON public.cash_discount_requests USING btree (patient_profile_id, facility_id, procedure_id, doctor_profile_id, status);


--
-- Name: clearance_decision_items_clearance_record_id_requirement_id_spe; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX clearance_decision_items_clearance_record_id_requirement_id_spe ON public.clearance_decision_items USING btree (clearance_record_id, requirement_id, COALESCE(specialty, ''::character varying));


--
-- Name: clearance_decision_items_requirement_code_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX clearance_decision_items_requirement_code_status_idx ON public.clearance_decision_items USING btree (requirement_code, status);


--
-- Name: clearance_policies_clinical_practice_type_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX clearance_policies_clinical_practice_type_status_idx ON public.clearance_policies USING btree (clinical_practice_type, status);


--
-- Name: clearance_policies_facility_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX clearance_policies_facility_id_status_idx ON public.clearance_policies USING btree (facility_id, status);


--
-- Name: clearance_policies_policy_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX clearance_policies_policy_number_key ON public.clearance_policies USING btree (policy_number);


--
-- Name: clearance_policies_procedure_code_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX clearance_policies_procedure_code_status_idx ON public.clearance_policies USING btree (procedure_code, status);


--
-- Name: clearance_policy_items_policy_id_requirement_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX clearance_policy_items_policy_id_requirement_id_key ON public.clearance_policy_items USING btree (policy_id, requirement_id);


--
-- Name: clearance_requirements_category_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX clearance_requirements_category_status_idx ON public.clearance_requirements USING btree (category, status);


--
-- Name: clearance_requirements_clinical_practice_type_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX clearance_requirements_clinical_practice_type_status_idx ON public.clearance_requirements USING btree (clinical_practice_type, status);


--
-- Name: clearance_requirements_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX clearance_requirements_code_key ON public.clearance_requirements USING btree (code);


--
-- Name: clinical_practice_types_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX clinical_practice_types_code_key ON public.clinical_practice_types USING btree (code);


--
-- Name: cms_pages_slug_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX cms_pages_slug_key ON public.cms_pages USING btree (slug);


--
-- Name: content_blocks_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX content_blocks_code_key ON public.content_blocks USING btree (code);


--
-- Name: conversations_doctor_id_last_message_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX conversations_doctor_id_last_message_at_idx ON public.conversations USING btree (doctor_id, last_message_at);


--
-- Name: conversations_patient_profile_id_last_message_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX conversations_patient_profile_id_last_message_at_idx ON public.conversations USING btree (patient_profile_id, last_message_at);


--
-- Name: dashboard_widgets_widget_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX dashboard_widgets_widget_code_key ON public.dashboard_widgets USING btree (widget_code);


--
-- Name: dental_records_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX dental_records_family_member_id_idx ON public.dental_records USING btree (family_member_id);


--
-- Name: dental_records_patient_profile_id_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX dental_records_patient_profile_id_family_member_id_idx ON public.dental_records USING btree (patient_profile_id, family_member_id);


--
-- Name: dental_records_patient_profile_id_treatment_date_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX dental_records_patient_profile_id_treatment_date_idx ON public.dental_records USING btree (patient_profile_id, treatment_date);


--
-- Name: direct_messages_conversation_id_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX direct_messages_conversation_id_created_at_idx ON public.direct_messages USING btree (conversation_id, created_at);


--
-- Name: doctor_consultation_services_doctor_profile_id_is_active_is_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX doctor_consultation_services_doctor_profile_id_is_active_is_idx ON public.doctor_consultation_services USING btree (doctor_profile_id, is_active, is_deleted);


--
-- Name: doctor_consultation_services_practice_type_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX doctor_consultation_services_practice_type_idx ON public.doctor_consultation_services USING btree (practice_type);


--
-- Name: doctor_facilities_doctor_id_facility_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX doctor_facilities_doctor_id_facility_id_key ON public.doctor_facilities USING btree (doctor_id, facility_id);


--
-- Name: doctor_profiles_license_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX doctor_profiles_license_number_key ON public.doctor_profiles USING btree (license_number);


--
-- Name: doctor_profiles_provider_identifier_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX doctor_profiles_provider_identifier_key ON public.doctor_profiles USING btree (provider_identifier);


--
-- Name: doctor_profiles_registration_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX doctor_profiles_registration_number_key ON public.doctor_profiles USING btree (registration_number);


--
-- Name: doctor_profiles_user_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX doctor_profiles_user_id_key ON public.doctor_profiles USING btree (user_id);


--
-- Name: dr_family_account_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX dr_family_account_key ON public.family_members USING btree (id, patient_profile_id);


--
-- Name: dr_family_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX dr_family_idx ON public.direct_report_uploads USING btree (family_member_id);


--
-- Name: dr_patient_account_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX dr_patient_account_key ON public.patient_profiles USING btree (id, user_id);


--
-- Name: dr_recovery_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX dr_recovery_idx ON public.direct_report_uploads USING btree (upload_state, lease_expires_at, updated_at);


--
-- Name: dr_subject_type_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX dr_subject_type_idx ON public.direct_report_uploads USING btree (patient_profile_id, family_member_id, report_type, upload_state);


--
-- Name: emergency_contacts_patient_profile_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX emergency_contacts_patient_profile_id_key ON public.emergency_contacts USING btree (patient_profile_id);


--
-- Name: encryption_keys_key_identifier_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX encryption_keys_key_identifier_key ON public.encryption_keys USING btree (key_identifier);


--
-- Name: facilities_facility_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX facilities_facility_code_key ON public.facilities USING btree (facility_code);


--
-- Name: facilities_registration_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX facilities_registration_number_key ON public.facilities USING btree (registration_number);


--
-- Name: facility_procedure_prices_facility_id_procedure_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX facility_procedure_prices_facility_id_procedure_id_idx ON public.facility_procedure_prices USING btree (facility_id, procedure_id);


--
-- Name: facility_procedure_prices_procedure_id_facility_id_effectiv_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX facility_procedure_prices_procedure_id_facility_id_effectiv_key ON public.facility_procedure_prices USING btree (procedure_id, facility_id, effective_from);


--
-- Name: family_consents_invitation_token_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX family_consents_invitation_token_key ON public.family_consents USING btree (invitation_token);


--
-- Name: feature_flags_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX feature_flags_code_key ON public.feature_flags USING btree (code);


--
-- Name: financing_agreements_confirmation_reference_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX financing_agreements_confirmation_reference_key ON public.financing_agreements USING btree (confirmation_reference);


--
-- Name: financing_agreements_idempotency_key_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX financing_agreements_idempotency_key_key ON public.financing_agreements USING btree (idempotency_key);


--
-- Name: financing_agreements_patient_profile_id_accepted_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX financing_agreements_patient_profile_id_accepted_at_idx ON public.financing_agreements USING btree (patient_profile_id, accepted_at);


--
-- Name: financing_agreements_user_id_accepted_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX financing_agreements_user_id_accepted_at_idx ON public.financing_agreements USING btree (user_id, accepted_at);


--
-- Name: financing_application_history_application_id_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX financing_application_history_application_id_created_at_idx ON public.financing_application_history USING btree (application_id, created_at);


--
-- Name: financing_applications_application_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX financing_applications_application_number_key ON public.financing_applications USING btree (application_number);


--
-- Name: financing_applications_facility_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX financing_applications_facility_id_status_idx ON public.financing_applications USING btree (facility_id, status);


--
-- Name: financing_applications_financing_offer_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX financing_applications_financing_offer_id_idx ON public.financing_applications USING btree (financing_offer_id);


--
-- Name: financing_applications_partner_name_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX financing_applications_partner_name_status_idx ON public.financing_applications USING btree (partner_name, status);


--
-- Name: financing_applications_patient_profile_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX financing_applications_patient_profile_id_status_idx ON public.financing_applications USING btree (patient_profile_id, status);


--
-- Name: financing_applications_status_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX financing_applications_status_created_at_idx ON public.financing_applications USING btree (status, created_at);


--
-- Name: financing_applications_treatment_offer_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX financing_applications_treatment_offer_id_idx ON public.financing_applications USING btree (treatment_offer_id);


--
-- Name: financing_applications_user_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX financing_applications_user_id_status_idx ON public.financing_applications USING btree (user_id, status);


--
-- Name: financing_offers_offer_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX financing_offers_offer_number_key ON public.financing_offers USING btree (offer_number);


--
-- Name: financing_offers_patient_profile_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX financing_offers_patient_profile_id_status_idx ON public.financing_offers USING btree (patient_profile_id, status);


--
-- Name: financing_offers_treatment_offer_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX financing_offers_treatment_offer_id_idx ON public.financing_offers USING btree (treatment_offer_id);


--
-- Name: financing_packages_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX financing_packages_code_key ON public.financing_packages USING btree (code);


--
-- Name: financing_packages_facility_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX financing_packages_facility_id_idx ON public.financing_packages USING btree (facility_id);


--
-- Name: generated_slots_consultation_service_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX generated_slots_consultation_service_id_idx ON public.generated_slots USING btree (consultation_service_id);


--
-- Name: generated_slots_schedule_id_slot_date_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX generated_slots_schedule_id_slot_date_idx ON public.generated_slots USING btree (schedule_id, slot_date);


--
-- Name: generated_slots_schedule_id_slot_date_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX generated_slots_schedule_id_slot_date_status_idx ON public.generated_slots USING btree (schedule_id, slot_date, status);


--
-- Name: health_card_qrs_health_card_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX health_card_qrs_health_card_id_key ON public.health_card_qrs USING btree (health_card_id);


--
-- Name: health_cards_card_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX health_cards_card_number_key ON public.health_cards USING btree (card_number);


--
-- Name: health_cards_patient_profile_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX health_cards_patient_profile_id_key ON public.health_cards USING btree (patient_profile_id);


--
-- Name: holiday_calendars_facility_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX holiday_calendars_facility_id_idx ON public.holiday_calendars USING btree (facility_id);


--
-- Name: holiday_calendars_holiday_date_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX holiday_calendars_holiday_date_idx ON public.holiday_calendars USING btree (holiday_date);


--
-- Name: idx_procedure_catalogue_category; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_procedure_catalogue_category ON public.procedure_catalogue USING btree (category);


--
-- Name: idx_procedure_catalogue_code; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_procedure_catalogue_code ON public.procedure_catalogue USING btree (code);


--
-- Name: idx_procedure_catalogue_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_procedure_catalogue_status ON public.procedure_catalogue USING btree (status);


--
-- Name: insurance_claim_drafts_claim_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX insurance_claim_drafts_claim_number_key ON public.insurance_claim_drafts USING btree (claim_number);


--
-- Name: insurance_policies_patient_profile_id_is_deleted_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX insurance_policies_patient_profile_id_is_deleted_idx ON public.insurance_policies USING btree (patient_profile_id, is_deleted);


--
-- Name: insurance_providers_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX insurance_providers_code_key ON public.insurance_providers USING btree (code);


--
-- Name: laboratory_reports_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX laboratory_reports_family_member_id_idx ON public.laboratory_reports USING btree (family_member_id);


--
-- Name: laboratory_reports_patient_profile_id_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX laboratory_reports_patient_profile_id_family_member_id_idx ON public.laboratory_reports USING btree (patient_profile_id, family_member_id);


--
-- Name: laboratory_reports_patient_profile_id_reported_date_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX laboratory_reports_patient_profile_id_reported_date_idx ON public.laboratory_reports USING btree (patient_profile_id, reported_date);


--
-- Name: laboratory_test_items_report_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX laboratory_test_items_report_id_idx ON public.laboratory_test_items USING btree (report_id);


--
-- Name: master_data_categories_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX master_data_categories_code_key ON public.master_data_categories USING btree (code);


--
-- Name: master_data_items_category_id_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX master_data_items_category_id_code_key ON public.master_data_items USING btree (category_id, code);


--
-- Name: medical_attachments_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX medical_attachments_family_member_id_idx ON public.medical_attachments USING btree (family_member_id);


--
-- Name: medical_attachments_patient_profile_id_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX medical_attachments_patient_profile_id_family_member_id_idx ON public.medical_attachments USING btree (patient_profile_id, family_member_id);


--
-- Name: medical_encounters_appointment_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX medical_encounters_appointment_id_key ON public.medical_encounters USING btree (appointment_id);


--
-- Name: medical_encounters_doctor_profile_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX medical_encounters_doctor_profile_id_idx ON public.medical_encounters USING btree (doctor_profile_id);


--
-- Name: medical_record_addenda_medical_record_id_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX medical_record_addenda_medical_record_id_created_at_idx ON public.medical_record_addenda USING btree (medical_record_id, created_at);


--
-- Name: medical_records_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX medical_records_family_member_id_idx ON public.medical_records USING btree (family_member_id);


--
-- Name: medical_records_patient_profile_id_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX medical_records_patient_profile_id_family_member_id_idx ON public.medical_records USING btree (patient_profile_id, family_member_id);


--
-- Name: medical_records_pet_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX medical_records_pet_id_idx ON public.medical_records USING btree (pet_id);


--
-- Name: medical_reports_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX medical_reports_family_member_id_idx ON public.medical_reports USING btree (family_member_id);


--
-- Name: medical_reports_patient_profile_id_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX medical_reports_patient_profile_id_family_member_id_idx ON public.medical_reports USING btree (patient_profile_id, family_member_id);


--
-- Name: notification_preferences_user_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX notification_preferences_user_id_key ON public.notification_preferences USING btree (user_id);


--
-- Name: notification_queues_notification_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notification_queues_notification_id_idx ON public.notification_queues USING btree (notification_id);


--
-- Name: notification_queues_status_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notification_queues_status_created_at_idx ON public.notification_queues USING btree (status, created_at);


--
-- Name: notification_templates_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX notification_templates_code_key ON public.notification_templates USING btree (code);


--
-- Name: notifications_recipient_user_id_is_deleted_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notifications_recipient_user_id_is_deleted_created_at_idx ON public.notifications USING btree (recipient_user_id, is_deleted, created_at);


--
-- Name: notifications_recipient_user_id_is_deleted_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notifications_recipient_user_id_is_deleted_status_idx ON public.notifications USING btree (recipient_user_id, is_deleted, status);


--
-- Name: notifications_recipient_user_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notifications_recipient_user_id_status_idx ON public.notifications USING btree (recipient_user_id, status);


--
-- Name: ocr_documents_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ocr_documents_family_member_id_idx ON public.ocr_documents USING btree (family_member_id);


--
-- Name: ocr_documents_patient_profile_id_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ocr_documents_patient_profile_id_family_member_id_idx ON public.ocr_documents USING btree (patient_profile_id, family_member_id);


--
-- Name: ocr_templates_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ocr_templates_code_key ON public.ocr_templates USING btree (code);


--
-- Name: organizations_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX organizations_code_key ON public.organizations USING btree (code);


--
-- Name: patient_profiles_patient_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX patient_profiles_patient_number_key ON public.patient_profiles USING btree (patient_number);


--
-- Name: patient_profiles_user_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX patient_profiles_user_id_key ON public.patient_profiles USING btree (user_id);


--
-- Name: patient_referrals_appointment_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX patient_referrals_appointment_id_idx ON public.patient_referrals USING btree (appointment_id);


--
-- Name: patient_referrals_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX patient_referrals_family_member_id_idx ON public.patient_referrals USING btree (family_member_id);


--
-- Name: patient_referrals_parent_referral_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX patient_referrals_parent_referral_id_idx ON public.patient_referrals USING btree (parent_referral_id);


--
-- Name: patient_referrals_patient_id_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX patient_referrals_patient_id_family_member_id_idx ON public.patient_referrals USING btree (patient_id, family_member_id);


--
-- Name: patient_referrals_patient_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX patient_referrals_patient_id_idx ON public.patient_referrals USING btree (patient_id);


--
-- Name: patient_referrals_receiving_facility_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX patient_referrals_receiving_facility_id_idx ON public.patient_referrals USING btree (receiving_facility_id);


--
-- Name: patient_referrals_referral_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX patient_referrals_referral_number_key ON public.patient_referrals USING btree (referral_number);


--
-- Name: patient_referrals_referring_doctor_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX patient_referrals_referring_doctor_id_idx ON public.patient_referrals USING btree (referring_doctor_id);


--
-- Name: patient_referrals_status_priority_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX patient_referrals_status_priority_idx ON public.patient_referrals USING btree (status, priority);


--
-- Name: permission_groups_name_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX permission_groups_name_key ON public.permission_groups USING btree (name);


--
-- Name: permissions_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX permissions_code_key ON public.permissions USING btree (code);


--
-- Name: pet_clinical_records_doctor_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX pet_clinical_records_doctor_id_idx ON public.pet_clinical_records USING btree (doctor_id);


--
-- Name: pet_clinical_records_pet_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX pet_clinical_records_pet_id_idx ON public.pet_clinical_records USING btree (pet_id);


--
-- Name: pet_species_name_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX pet_species_name_key ON public.pet_species USING btree (name);


--
-- Name: pet_vaccinations_pet_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX pet_vaccinations_pet_id_idx ON public.pet_vaccinations USING btree (pet_id);


--
-- Name: pets_microchip_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX pets_microchip_id_idx ON public.pets USING btree (microchip_id);


--
-- Name: pets_owner_user_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX pets_owner_user_id_idx ON public.pets USING btree (owner_user_id);


--
-- Name: pets_species_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX pets_species_idx ON public.pets USING btree (species);


--
-- Name: platform_governance_policies_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX platform_governance_policies_code_key ON public.platform_governance_policies USING btree (code);


--
-- Name: platform_settings_key_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX platform_settings_key_key ON public.platform_settings USING btree (key);


--
-- Name: prescription_items_prescription_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prescription_items_prescription_id_idx ON public.prescription_items USING btree (prescription_id);


--
-- Name: prescription_refills_prescription_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prescription_refills_prescription_id_idx ON public.prescription_refills USING btree (prescription_id);


--
-- Name: prescription_reminder_events_patient_profile_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prescription_reminder_events_patient_profile_id_idx ON public.prescription_reminder_events USING btree (patient_profile_id);


--
-- Name: prescription_reminder_events_prescription_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prescription_reminder_events_prescription_id_idx ON public.prescription_reminder_events USING btree (prescription_id);


--
-- Name: prescription_reminder_events_schedule_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prescription_reminder_events_schedule_id_status_idx ON public.prescription_reminder_events USING btree (schedule_id, status);


--
-- Name: prescription_reminder_schedules_patient_profile_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prescription_reminder_schedules_patient_profile_id_idx ON public.prescription_reminder_schedules USING btree (patient_profile_id);


--
-- Name: prescription_reminder_schedules_prescription_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX prescription_reminder_schedules_prescription_id_key ON public.prescription_reminder_schedules USING btree (prescription_id);


--
-- Name: prescription_reminder_schedules_status_next_due_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prescription_reminder_schedules_status_next_due_at_idx ON public.prescription_reminder_schedules USING btree (status, next_due_at);


--
-- Name: prescriptions_appointment_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prescriptions_appointment_id_idx ON public.prescriptions USING btree (appointment_id);


--
-- Name: prescriptions_doctor_id_idempotency_key_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX prescriptions_doctor_id_idempotency_key_key ON public.prescriptions USING btree (doctor_id, idempotency_key);


--
-- Name: prescriptions_doctor_id_prescribed_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prescriptions_doctor_id_prescribed_at_idx ON public.prescriptions USING btree (doctor_id, prescribed_at);


--
-- Name: prescriptions_encounter_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prescriptions_encounter_id_idx ON public.prescriptions USING btree (encounter_id);


--
-- Name: prescriptions_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prescriptions_family_member_id_idx ON public.prescriptions USING btree (family_member_id);


--
-- Name: prescriptions_patient_profile_id_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prescriptions_patient_profile_id_family_member_id_idx ON public.prescriptions USING btree (patient_profile_id, family_member_id);


--
-- Name: prescriptions_patient_profile_id_prescribed_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX prescriptions_patient_profile_id_prescribed_at_idx ON public.prescriptions USING btree (patient_profile_id, prescribed_at);


--
-- Name: qr_codes_entity_id_entity_type_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX qr_codes_entity_id_entity_type_idx ON public.qr_codes USING btree (entity_id, entity_type);


--
-- Name: qr_codes_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX qr_codes_family_member_id_idx ON public.qr_codes USING btree (family_member_id);


--
-- Name: qr_codes_owner_id_entity_type_environment_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX qr_codes_owner_id_entity_type_environment_status_idx ON public.qr_codes USING btree (owner_id, entity_type, environment, status);


--
-- Name: qr_codes_owner_id_family_member_id_entity_type_environment__idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX qr_codes_owner_id_family_member_id_entity_type_environment__idx ON public.qr_codes USING btree (owner_id, family_member_id, entity_type, environment, status);


--
-- Name: qr_codes_owner_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX qr_codes_owner_id_idx ON public.qr_codes USING btree (owner_id);


--
-- Name: qr_codes_token_hash_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX qr_codes_token_hash_key ON public.qr_codes USING btree (token_hash);


--
-- Name: qr_codes_token_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX qr_codes_token_key ON public.qr_codes USING btree (token);


--
-- Name: qr_configurations_entity_type_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX qr_configurations_entity_type_key ON public.qr_configurations USING btree (entity_type);


--
-- Name: qr_scan_logs_entity_id_scanned_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX qr_scan_logs_entity_id_scanned_at_idx ON public.qr_scan_logs USING btree (entity_id, scanned_at);


--
-- Name: qr_scan_logs_qr_code_id_scanned_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX qr_scan_logs_qr_code_id_scanned_at_idx ON public.qr_scan_logs USING btree (qr_code_id, scanned_at);


--
-- Name: record_share_grants_medical_record_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX record_share_grants_medical_record_id_idx ON public.record_share_grants USING btree (medical_record_id);


--
-- Name: record_share_grants_share_token_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX record_share_grants_share_token_idx ON public.record_share_grants USING btree (share_token);


--
-- Name: record_share_grants_share_token_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX record_share_grants_share_token_key ON public.record_share_grants USING btree (share_token);


--
-- Name: referral_attachments_referral_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX referral_attachments_referral_id_idx ON public.referral_attachments USING btree (referral_id);


--
-- Name: referral_notes_referral_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX referral_notes_referral_id_idx ON public.referral_notes USING btree (referral_id);


--
-- Name: referral_status_histories_referral_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX referral_status_histories_referral_id_idx ON public.referral_status_histories USING btree (referral_id);


--
-- Name: report_definitions_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX report_definitions_code_key ON public.report_definitions USING btree (code);


--
-- Name: retention_policies_resource_type_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX retention_policies_resource_type_key ON public.retention_policies USING btree (resource_type);


--
-- Name: role_permissions_role_id_permission_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX role_permissions_role_id_permission_id_key ON public.role_permissions USING btree (role_id, permission_id);


--
-- Name: roles_name_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX roles_name_key ON public.roles USING btree (name);


--
-- Name: rx10_appointment_procedure_version_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX rx10_appointment_procedure_version_key ON public.appointment_procedure_links USING btree (appointment_id, treatment_offer_procedure_id, treatment_offer_version);


--
-- Name: rx10_consent_audit_history_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rx10_consent_audit_history_idx ON public.procedural_consent_audit_events USING btree (consent_id, event_at);


--
-- Name: rx10_consent_authority_doc_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rx10_consent_authority_doc_idx ON public.procedural_consent_evidence USING btree (authority_document_version_id);


--
-- Name: rx10_consent_document_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rx10_consent_document_idx ON public.procedural_consent_evidence USING btree (document_version_id);


--
-- Name: rx10_consent_family_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rx10_consent_family_idx ON public.procedural_consent_evidence USING btree (family_member_id);


--
-- Name: rx10_consent_link_scope_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rx10_consent_link_scope_status_idx ON public.procedural_consent_evidence USING btree (appointment_procedure_link_id, consent_scope, verification_status);


--
-- Name: rx10_consent_offer_scope_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rx10_consent_offer_scope_status_idx ON public.procedural_consent_evidence USING btree (treatment_offer_id, treatment_offer_version, consent_scope, verification_status);


--
-- Name: rx10_consent_one_verified_per_appointment_scope; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX rx10_consent_one_verified_per_appointment_scope ON public.procedural_consent_evidence USING btree (appointment_procedure_link_id, consent_scope) WHERE ((appointment_procedure_link_id IS NOT NULL) AND (verification_status = 'VERIFIED'::public."ProceduralConsentStatus"));


--
-- Name: rx10_consent_one_verified_per_procedure_scope; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX rx10_consent_one_verified_per_procedure_scope ON public.procedural_consent_evidence USING btree (treatment_offer_id, treatment_offer_procedure_id, treatment_offer_version, consent_scope) WHERE ((appointment_procedure_link_id IS NULL) AND (verification_status = 'VERIFIED'::public."ProceduralConsentStatus"));


--
-- Name: rx10_consent_procedure_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rx10_consent_procedure_idx ON public.procedural_consent_evidence USING btree (treatment_offer_procedure_id);


--
-- Name: rx10_consent_signer_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rx10_consent_signer_idx ON public.procedural_consent_evidence USING btree (signer_user_id);


--
-- Name: rx10_consent_subject_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rx10_consent_subject_idx ON public.procedural_consent_evidence USING btree (patient_profile_id, family_member_id);


--
-- Name: rx10_link_family_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rx10_link_family_idx ON public.appointment_procedure_links USING btree (family_member_id);


--
-- Name: rx10_link_offer_version_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rx10_link_offer_version_idx ON public.appointment_procedure_links USING btree (treatment_offer_id, treatment_offer_version);


--
-- Name: rx10_link_procedure_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rx10_link_procedure_idx ON public.appointment_procedure_links USING btree (treatment_offer_procedure_id);


--
-- Name: rx10_link_subject_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rx10_link_subject_idx ON public.appointment_procedure_links USING btree (patient_profile_id, family_member_id);


--
-- Name: safety_hold_records_appointment_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX safety_hold_records_appointment_id_status_idx ON public.safety_hold_records USING btree (appointment_id, status);


--
-- Name: safety_hold_records_facility_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX safety_hold_records_facility_id_status_idx ON public.safety_hold_records USING btree (facility_id, status);


--
-- Name: safety_hold_records_hold_category_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX safety_hold_records_hold_category_status_idx ON public.safety_hold_records USING btree (hold_category, status);


--
-- Name: safety_hold_records_hold_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX safety_hold_records_hold_id_key ON public.safety_hold_records USING btree (hold_id);


--
-- Name: safety_hold_records_patient_profile_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX safety_hold_records_patient_profile_id_status_idx ON public.safety_hold_records USING btree (patient_profile_id, status);


--
-- Name: safety_hold_records_treatment_offer_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX safety_hold_records_treatment_offer_id_status_idx ON public.safety_hold_records USING btree (treatment_offer_id, status);


--
-- Name: security_consent_records_patient_id_status_authorized_docto_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX security_consent_records_patient_id_status_authorized_docto_idx ON public.security_consent_records USING btree (patient_id, status, authorized_doctor_id);


--
-- Name: security_consent_records_patient_id_status_authorized_facil_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX security_consent_records_patient_id_status_authorized_facil_idx ON public.security_consent_records USING btree (patient_id, status, authorized_facility_id);


--
-- Name: security_consent_records_patient_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX security_consent_records_patient_id_status_idx ON public.security_consent_records USING btree (patient_id, status);


--
-- Name: security_platform_audit_logs_user_id_action_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX security_platform_audit_logs_user_id_action_idx ON public.security_platform_audit_logs USING btree (user_id, action);


--
-- Name: shift_assignments_shift_id_staff_id_assigned_date_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX shift_assignments_shift_id_staff_id_assigned_date_key ON public.shift_assignments USING btree (shift_id, staff_id, assigned_date);


--
-- Name: staff_members_employee_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX staff_members_employee_code_key ON public.staff_members USING btree (employee_code);


--
-- Name: staff_members_user_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX staff_members_user_id_key ON public.staff_members USING btree (user_id);


--
-- Name: system_configurations_key_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX system_configurations_key_key ON public.system_configurations USING btree (key);


--
-- Name: system_metrics_metric_category_metric_name_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX system_metrics_metric_category_metric_name_idx ON public.system_metrics USING btree (metric_category, metric_name);


--
-- Name: trace_executions_trace_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX trace_executions_trace_id_idx ON public.trace_executions USING btree (trace_id);


--
-- Name: treatment_offer_clearance_records_facility_id_overall_statu_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX treatment_offer_clearance_records_facility_id_overall_statu_idx ON public.treatment_offer_clearance_records USING btree (facility_id, overall_status);


--
-- Name: treatment_offer_clearance_records_patient_profile_id_overal_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX treatment_offer_clearance_records_patient_profile_id_overal_idx ON public.treatment_offer_clearance_records USING btree (patient_profile_id, overall_status);


--
-- Name: treatment_offer_clearance_records_treatment_offer_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX treatment_offer_clearance_records_treatment_offer_id_key ON public.treatment_offer_clearance_records USING btree (treatment_offer_id);


--
-- Name: treatment_offer_history_treatment_offer_id_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX treatment_offer_history_treatment_offer_id_created_at_idx ON public.treatment_offer_history USING btree (treatment_offer_id, created_at);


--
-- Name: treatment_offer_procedures_treatment_offer_id_sequence_orde_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX treatment_offer_procedures_treatment_offer_id_sequence_orde_idx ON public.treatment_offer_procedures USING btree (treatment_offer_id, sequence_order);


--
-- Name: treatment_offers_doctor_profile_id_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX treatment_offers_doctor_profile_id_created_at_idx ON public.treatment_offers USING btree (doctor_profile_id, created_at);


--
-- Name: treatment_offers_doctor_profile_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX treatment_offers_doctor_profile_id_status_idx ON public.treatment_offers USING btree (doctor_profile_id, status);


--
-- Name: treatment_offers_facility_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX treatment_offers_facility_id_status_idx ON public.treatment_offers USING btree (facility_id, status);


--
-- Name: treatment_offers_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX treatment_offers_family_member_id_idx ON public.treatment_offers USING btree (family_member_id);


--
-- Name: treatment_offers_offer_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX treatment_offers_offer_number_key ON public.treatment_offers USING btree (offer_number);


--
-- Name: treatment_offers_patient_profile_id_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX treatment_offers_patient_profile_id_created_at_idx ON public.treatment_offers USING btree (patient_profile_id, created_at);


--
-- Name: treatment_offers_patient_profile_id_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX treatment_offers_patient_profile_id_family_member_id_idx ON public.treatment_offers USING btree (patient_profile_id, family_member_id);


--
-- Name: treatment_offers_patient_profile_id_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX treatment_offers_patient_profile_id_status_idx ON public.treatment_offers USING btree (patient_profile_id, status);


--
-- Name: treatment_offers_valid_until_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX treatment_offers_valid_until_status_idx ON public.treatment_offers USING btree (valid_until, status);


--
-- Name: uq_generated_slots_active_window; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_generated_slots_active_window ON public.generated_slots USING btree (schedule_id, slot_date, start_time, end_time) WHERE (status <> 'CANCELLED'::public."SlotStatus");


--
-- Name: user_roles_user_id_role_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX user_roles_user_id_role_id_key ON public.user_roles USING btree (user_id, role_id);


--
-- Name: users_email_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX users_email_key ON public.users USING btree (email);


--
-- Name: users_phone_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX users_phone_key ON public.users USING btree (phone);


--
-- Name: vaccination_certificates_certificate_number_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX vaccination_certificates_certificate_number_key ON public.vaccination_certificates USING btree (certificate_number);


--
-- Name: vaccination_records_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX vaccination_records_family_member_id_idx ON public.vaccination_records USING btree (family_member_id);


--
-- Name: vaccination_records_patient_profile_id_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX vaccination_records_patient_profile_id_family_member_id_idx ON public.vaccination_records USING btree (patient_profile_id, family_member_id);


--
-- Name: vaccines_code_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX vaccines_code_key ON public.vaccines USING btree (code);


--
-- Name: vision_records_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX vision_records_family_member_id_idx ON public.vision_records USING btree (family_member_id);


--
-- Name: vision_records_patient_profile_id_examination_date_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX vision_records_patient_profile_id_examination_date_idx ON public.vision_records USING btree (patient_profile_id, examination_date);


--
-- Name: vision_records_patient_profile_id_family_member_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX vision_records_patient_profile_id_family_member_id_idx ON public.vision_records USING btree (patient_profile_id, family_member_id);


--
-- Name: direct_report_uploads dr_no_delete_trg; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dr_no_delete_trg BEFORE DELETE ON public.direct_report_uploads FOR EACH ROW EXECUTE FUNCTION public.dr_no_delete();


--
-- Name: medical_attachments dr_protect_attachment_trg; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dr_protect_attachment_trg BEFORE UPDATE ON public.medical_attachments FOR EACH ROW EXECUTE FUNCTION public.dr_protect_original();


--
-- Name: medical_records dr_protect_record_trg; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dr_protect_record_trg BEFORE UPDATE ON public.medical_records FOR EACH ROW EXECUTE FUNCTION public.dr_protect_original();


--
-- Name: attachment_versions dr_protect_version_trg; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dr_protect_version_trg BEFORE UPDATE ON public.attachment_versions FOR EACH ROW EXECUTE FUNCTION public.dr_protect_original();


--
-- Name: direct_report_uploads dr_validate_upload_trg; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dr_validate_upload_trg BEFORE INSERT OR UPDATE ON public.direct_report_uploads FOR EACH ROW EXECUTE FUNCTION public.dr_validate_upload();


--
-- Name: appointments rx10_appointment_parent_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER rx10_appointment_parent_guard BEFORE UPDATE OF patient_profile_id, family_member_id, recipient_type, pet_id, facility_id ON public.appointments FOR EACH ROW EXECUTE FUNCTION public.rx10_guard_linked_parent_identity();


--
-- Name: appointment_procedure_links rx10_appointment_procedure_link_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER rx10_appointment_procedure_link_guard BEFORE INSERT OR DELETE OR UPDATE ON public.appointment_procedure_links FOR EACH ROW EXECUTE FUNCTION public.rx10_guard_appointment_procedure_link();


--
-- Name: medical_attachments rx10_attachment_parent_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER rx10_attachment_parent_guard BEFORE UPDATE OF patient_profile_id, family_member_id ON public.medical_attachments FOR EACH ROW EXECUTE FUNCTION public.rx10_guard_linked_parent_identity();


--
-- Name: attachment_versions rx10_document_version_parent_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER rx10_document_version_parent_guard BEFORE UPDATE ON public.attachment_versions FOR EACH ROW EXECUTE FUNCTION public.rx10_guard_linked_parent_identity();


--
-- Name: family_members rx10_family_parent_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER rx10_family_parent_guard BEFORE UPDATE OF patient_profile_id ON public.family_members FOR EACH ROW EXECUTE FUNCTION public.rx10_guard_linked_parent_identity();


--
-- Name: treatment_offers rx10_offer_parent_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER rx10_offer_parent_guard BEFORE UPDATE OF patient_profile_id, family_member_id, facility_id ON public.treatment_offers FOR EACH ROW EXECUTE FUNCTION public.rx10_guard_linked_parent_identity();


--
-- Name: patient_profiles rx10_patient_parent_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER rx10_patient_parent_guard BEFORE UPDATE OF user_id ON public.patient_profiles FOR EACH ROW EXECUTE FUNCTION public.rx10_guard_linked_parent_identity();


--
-- Name: procedural_consent_evidence rx10_procedural_consent_audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER rx10_procedural_consent_audit AFTER INSERT OR UPDATE ON public.procedural_consent_evidence FOR EACH ROW EXECUTE FUNCTION public.rx10_write_consent_audit();


--
-- Name: procedural_consent_audit_events rx10_procedural_consent_audit_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER rx10_procedural_consent_audit_guard BEFORE INSERT OR DELETE OR UPDATE ON public.procedural_consent_audit_events FOR EACH ROW EXECUTE FUNCTION public.rx10_guard_consent_audit();


--
-- Name: procedural_consent_evidence rx10_procedural_consent_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER rx10_procedural_consent_guard BEFORE INSERT OR DELETE OR UPDATE ON public.procedural_consent_evidence FOR EACH ROW EXECUTE FUNCTION public.rx10_guard_procedural_consent();


--
-- Name: treatment_offer_procedures rx10_procedure_parent_guard; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER rx10_procedure_parent_guard BEFORE UPDATE ON public.treatment_offer_procedures FOR EACH ROW EXECUTE FUNCTION public.rx10_guard_linked_parent_identity();


--
-- Name: appointment_policies appointment_policies_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointment_policies
    ADD CONSTRAINT appointment_policies_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: appointment_procedure_links appointment_procedure_links_appointment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointment_procedure_links
    ADD CONSTRAINT appointment_procedure_links_appointment_id_fkey FOREIGN KEY (appointment_id) REFERENCES public.appointments(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: appointment_procedure_links appointment_procedure_links_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointment_procedure_links
    ADD CONSTRAINT appointment_procedure_links_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: appointment_procedure_links appointment_procedure_links_linked_by_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointment_procedure_links
    ADD CONSTRAINT appointment_procedure_links_linked_by_user_id_fkey FOREIGN KEY (linked_by_user_id) REFERENCES public.users(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: appointment_procedure_links appointment_procedure_links_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointment_procedure_links
    ADD CONSTRAINT appointment_procedure_links_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: appointment_procedure_links appointment_procedure_links_treatment_offer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointment_procedure_links
    ADD CONSTRAINT appointment_procedure_links_treatment_offer_id_fkey FOREIGN KEY (treatment_offer_id) REFERENCES public.treatment_offers(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: appointment_procedure_links appointment_procedure_links_treatment_offer_procedure_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointment_procedure_links
    ADD CONSTRAINT appointment_procedure_links_treatment_offer_procedure_id_fkey FOREIGN KEY (treatment_offer_procedure_id) REFERENCES public.treatment_offer_procedures(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: appointments appointments_consultation_service_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointments
    ADD CONSTRAINT appointments_consultation_service_id_fkey FOREIGN KEY (consultation_service_id) REFERENCES public.doctor_consultation_services(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: appointments appointments_doctor_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointments
    ADD CONSTRAINT appointments_doctor_profile_id_fkey FOREIGN KEY (doctor_profile_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: appointments appointments_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointments
    ADD CONSTRAINT appointments_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: appointments appointments_facility_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointments
    ADD CONSTRAINT appointments_facility_room_id_fkey FOREIGN KEY (facility_room_id) REFERENCES public.facility_rooms(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: appointments appointments_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointments
    ADD CONSTRAINT appointments_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: appointments appointments_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointments
    ADD CONSTRAINT appointments_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: appointments appointments_pet_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointments
    ADD CONSTRAINT appointments_pet_id_fkey FOREIGN KEY (pet_id) REFERENCES public.pets(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: appointments appointments_referral_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointments
    ADD CONSTRAINT appointments_referral_id_fkey FOREIGN KEY (referral_id) REFERENCES public.patient_referrals(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: appointments appointments_rescheduled_from_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointments
    ADD CONSTRAINT appointments_rescheduled_from_id_fkey FOREIGN KEY (rescheduled_from_id) REFERENCES public.appointments(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: appointments appointments_schedule_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointments
    ADD CONSTRAINT appointments_schedule_id_fkey FOREIGN KEY (schedule_id) REFERENCES public.schedules(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: appointments appointments_slot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.appointments
    ADD CONSTRAINT appointments_slot_id_fkey FOREIGN KEY (slot_id) REFERENCES public.generated_slots(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: attachment_versions attachment_versions_attachment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.attachment_versions
    ADD CONSTRAINT attachment_versions_attachment_id_fkey FOREIGN KEY (attachment_id) REFERENCES public.medical_attachments(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: audit_logs audit_logs_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: auth_otps auth_otps_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_otps
    ADD CONSTRAINT auth_otps_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: cash_discount_requests cash_discount_requests_doctor_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_discount_requests
    ADD CONSTRAINT cash_discount_requests_doctor_profile_id_fkey FOREIGN KEY (doctor_profile_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: cash_discount_requests cash_discount_requests_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_discount_requests
    ADD CONSTRAINT cash_discount_requests_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: cash_discount_requests cash_discount_requests_financing_package_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_discount_requests
    ADD CONSTRAINT cash_discount_requests_financing_package_id_fkey FOREIGN KEY (financing_package_id) REFERENCES public.financing_packages(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: cash_discount_requests cash_discount_requests_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_discount_requests
    ADD CONSTRAINT cash_discount_requests_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: cash_discount_requests cash_discount_requests_procedure_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cash_discount_requests
    ADD CONSTRAINT cash_discount_requests_procedure_id_fkey FOREIGN KEY (procedure_id) REFERENCES public.procedure_catalogue(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: clearance_decision_items clearance_decision_items_clearance_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clearance_decision_items
    ADD CONSTRAINT clearance_decision_items_clearance_record_id_fkey FOREIGN KEY (clearance_record_id) REFERENCES public.treatment_offer_clearance_records(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: clearance_decision_items clearance_decision_items_requirement_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clearance_decision_items
    ADD CONSTRAINT clearance_decision_items_requirement_id_fkey FOREIGN KEY (requirement_id) REFERENCES public.clearance_requirements(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: clearance_decision_items clearance_decision_items_reviewer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clearance_decision_items
    ADD CONSTRAINT clearance_decision_items_reviewer_id_fkey FOREIGN KEY (reviewer_id) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: clearance_policies clearance_policies_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clearance_policies
    ADD CONSTRAINT clearance_policies_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: clearance_policies clearance_policies_procedure_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clearance_policies
    ADD CONSTRAINT clearance_policies_procedure_id_fkey FOREIGN KEY (procedure_id) REFERENCES public.procedure_catalogue(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: clearance_policy_items clearance_policy_items_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clearance_policy_items
    ADD CONSTRAINT clearance_policy_items_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.clearance_policies(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: clearance_policy_items clearance_policy_items_requirement_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clearance_policy_items
    ADD CONSTRAINT clearance_policy_items_requirement_id_fkey FOREIGN KEY (requirement_id) REFERENCES public.clearance_requirements(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: clearance_requirements clearance_requirements_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clearance_requirements
    ADD CONSTRAINT clearance_requirements_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: clinical_diagnoses clinical_diagnoses_medical_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.clinical_diagnoses
    ADD CONSTRAINT clinical_diagnoses_medical_record_id_fkey FOREIGN KEY (medical_record_id) REFERENCES public.medical_records(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: configuration_versions configuration_versions_configuration_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.configuration_versions
    ADD CONSTRAINT configuration_versions_configuration_id_fkey FOREIGN KEY (configuration_id) REFERENCES public.system_configurations(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: consent_history consent_history_consent_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.consent_history
    ADD CONSTRAINT consent_history_consent_record_id_fkey FOREIGN KEY (consent_record_id) REFERENCES public.consent_records(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: consent_records consent_records_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.consent_records
    ADD CONSTRAINT consent_records_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: consent_records consent_records_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.consent_records
    ADD CONSTRAINT consent_records_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: conversations conversations_doctor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conversations
    ADD CONSTRAINT conversations_doctor_id_fkey FOREIGN KEY (doctor_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: conversations conversations_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conversations
    ADD CONSTRAINT conversations_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: dental_records dental_records_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dental_records
    ADD CONSTRAINT dental_records_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: dental_records dental_records_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dental_records
    ADD CONSTRAINT dental_records_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: direct_messages direct_messages_conversation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_messages
    ADD CONSTRAINT direct_messages_conversation_id_fkey FOREIGN KEY (conversation_id) REFERENCES public.conversations(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: doctor_audit_logs doctor_audit_logs_doctor_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_audit_logs
    ADD CONSTRAINT doctor_audit_logs_doctor_profile_id_fkey FOREIGN KEY (doctor_profile_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: doctor_certifications doctor_certifications_doctor_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_certifications
    ADD CONSTRAINT doctor_certifications_doctor_profile_id_fkey FOREIGN KEY (doctor_profile_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: doctor_consultation_services doctor_consultation_services_doctor_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_consultation_services
    ADD CONSTRAINT doctor_consultation_services_doctor_profile_id_fkey FOREIGN KEY (doctor_profile_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: doctor_consultation_services doctor_consultation_services_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_consultation_services
    ADD CONSTRAINT doctor_consultation_services_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: doctor_documents doctor_documents_doctor_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_documents
    ADD CONSTRAINT doctor_documents_doctor_profile_id_fkey FOREIGN KEY (doctor_profile_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: doctor_documents doctor_documents_medical_attachment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_documents
    ADD CONSTRAINT doctor_documents_medical_attachment_id_fkey FOREIGN KEY (medical_attachment_id) REFERENCES public.medical_attachments(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: doctor_experiences doctor_experiences_doctor_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_experiences
    ADD CONSTRAINT doctor_experiences_doctor_profile_id_fkey FOREIGN KEY (doctor_profile_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: doctor_facilities doctor_facilities_department_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_facilities
    ADD CONSTRAINT doctor_facilities_department_id_fkey FOREIGN KEY (department_id) REFERENCES public.facility_departments(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: doctor_facilities doctor_facilities_doctor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_facilities
    ADD CONSTRAINT doctor_facilities_doctor_id_fkey FOREIGN KEY (doctor_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: doctor_facilities doctor_facilities_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_facilities
    ADD CONSTRAINT doctor_facilities_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: doctor_history doctor_history_doctor_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_history
    ADD CONSTRAINT doctor_history_doctor_profile_id_fkey FOREIGN KEY (doctor_profile_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: doctor_profiles doctor_profiles_clinical_practice_type_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_profiles
    ADD CONSTRAINT doctor_profiles_clinical_practice_type_fkey FOREIGN KEY (clinical_practice_type) REFERENCES public.clinical_practice_types(code) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: doctor_profiles doctor_profiles_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_profiles
    ADD CONSTRAINT doctor_profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: doctor_qualifications doctor_qualifications_doctor_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_qualifications
    ADD CONSTRAINT doctor_qualifications_doctor_profile_id_fkey FOREIGN KEY (doctor_profile_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: doctor_schedule_slots doctor_schedule_slots_doctor_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.doctor_schedule_slots
    ADD CONSTRAINT doctor_schedule_slots_doctor_profile_id_fkey FOREIGN KEY (doctor_profile_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: direct_report_uploads dr_account_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_report_uploads
    ADD CONSTRAINT dr_account_fk FOREIGN KEY (patient_profile_id, uploader_user_id) REFERENCES public.patient_profiles(id, user_id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: direct_report_uploads dr_attachment_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_report_uploads
    ADD CONSTRAINT dr_attachment_fk FOREIGN KEY (original_attachment_id) REFERENCES public.medical_attachments(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: direct_report_uploads dr_family_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_report_uploads
    ADD CONSTRAINT dr_family_fk FOREIGN KEY (family_member_id, patient_profile_id) REFERENCES public.family_members(id, patient_profile_id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: direct_report_uploads dr_record_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_report_uploads
    ADD CONSTRAINT dr_record_fk FOREIGN KEY (medical_record_id) REFERENCES public.medical_records(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: direct_report_uploads dr_version_fk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.direct_report_uploads
    ADD CONSTRAINT dr_version_fk FOREIGN KEY (original_version_id) REFERENCES public.attachment_versions(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: emergency_contacts emergency_contacts_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.emergency_contacts
    ADD CONSTRAINT emergency_contacts_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: extracted_fields extracted_fields_ocr_job_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.extracted_fields
    ADD CONSTRAINT extracted_fields_ocr_job_id_fkey FOREIGN KEY (ocr_job_id) REFERENCES public.ocr_jobs(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: facility_accreditations facility_accreditations_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_accreditations
    ADD CONSTRAINT facility_accreditations_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: facility_audit_logs facility_audit_logs_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_audit_logs
    ADD CONSTRAINT facility_audit_logs_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: facility_branches facility_branches_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_branches
    ADD CONSTRAINT facility_branches_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: facility_departments facility_departments_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_departments
    ADD CONSTRAINT facility_departments_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: facility_documents facility_documents_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_documents
    ADD CONSTRAINT facility_documents_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: facility_documents facility_documents_medical_attachment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_documents
    ADD CONSTRAINT facility_documents_medical_attachment_id_fkey FOREIGN KEY (medical_attachment_id) REFERENCES public.medical_attachments(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: facility_history facility_history_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_history
    ADD CONSTRAINT facility_history_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: facility_licenses facility_licenses_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_licenses
    ADD CONSTRAINT facility_licenses_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: facility_procedure_prices facility_procedure_prices_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_procedure_prices
    ADD CONSTRAINT facility_procedure_prices_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: facility_procedure_prices facility_procedure_prices_procedure_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_procedure_prices
    ADD CONSTRAINT facility_procedure_prices_procedure_id_fkey FOREIGN KEY (procedure_id) REFERENCES public.procedure_catalogue(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: facility_rooms facility_rooms_department_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_rooms
    ADD CONSTRAINT facility_rooms_department_id_fkey FOREIGN KEY (department_id) REFERENCES public.facility_departments(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: facility_rooms facility_rooms_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facility_rooms
    ADD CONSTRAINT facility_rooms_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: family_consents family_consents_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.family_consents
    ADD CONSTRAINT family_consents_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: family_members family_members_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.family_members
    ADD CONSTRAINT family_members_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: financing_application_history financing_application_history_application_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_application_history
    ADD CONSTRAINT financing_application_history_application_id_fkey FOREIGN KEY (application_id) REFERENCES public.financing_applications(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: financing_applications financing_applications_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_applications
    ADD CONSTRAINT financing_applications_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: financing_applications financing_applications_financing_offer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_applications
    ADD CONSTRAINT financing_applications_financing_offer_id_fkey FOREIGN KEY (financing_offer_id) REFERENCES public.financing_offers(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: financing_applications financing_applications_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_applications
    ADD CONSTRAINT financing_applications_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: financing_applications financing_applications_treatment_offer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_applications
    ADD CONSTRAINT financing_applications_treatment_offer_id_fkey FOREIGN KEY (treatment_offer_id) REFERENCES public.treatment_offers(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: financing_applications financing_applications_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_applications
    ADD CONSTRAINT financing_applications_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: financing_offers financing_offers_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_offers
    ADD CONSTRAINT financing_offers_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: financing_offers financing_offers_treatment_offer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_offers
    ADD CONSTRAINT financing_offers_treatment_offer_id_fkey FOREIGN KEY (treatment_offer_id) REFERENCES public.treatment_offers(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: financing_packages financing_packages_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financing_packages
    ADD CONSTRAINT financing_packages_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: generated_reports generated_reports_report_definition_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.generated_reports
    ADD CONSTRAINT generated_reports_report_definition_id_fkey FOREIGN KEY (report_definition_id) REFERENCES public.report_definitions(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: generated_slots generated_slots_consultation_service_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.generated_slots
    ADD CONSTRAINT generated_slots_consultation_service_id_fkey FOREIGN KEY (consultation_service_id) REFERENCES public.doctor_consultation_services(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: generated_slots generated_slots_schedule_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.generated_slots
    ADD CONSTRAINT generated_slots_schedule_id_fkey FOREIGN KEY (schedule_id) REFERENCES public.schedules(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: health_card_audit_logs health_card_audit_logs_health_card_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.health_card_audit_logs
    ADD CONSTRAINT health_card_audit_logs_health_card_id_fkey FOREIGN KEY (health_card_id) REFERENCES public.health_cards(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: health_card_history health_card_history_health_card_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.health_card_history
    ADD CONSTRAINT health_card_history_health_card_id_fkey FOREIGN KEY (health_card_id) REFERENCES public.health_cards(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: health_card_qrs health_card_qrs_health_card_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.health_card_qrs
    ADD CONSTRAINT health_card_qrs_health_card_id_fkey FOREIGN KEY (health_card_id) REFERENCES public.health_cards(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: health_cards health_cards_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.health_cards
    ADD CONSTRAINT health_cards_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: insurance_audit_logs insurance_audit_logs_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_audit_logs
    ADD CONSTRAINT insurance_audit_logs_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.insurance_policies(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: insurance_beneficiaries insurance_beneficiaries_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_beneficiaries
    ADD CONSTRAINT insurance_beneficiaries_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.insurance_policies(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: insurance_claim_drafts insurance_claim_drafts_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_claim_drafts
    ADD CONSTRAINT insurance_claim_drafts_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.insurance_policies(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: insurance_history insurance_history_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_history
    ADD CONSTRAINT insurance_history_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.insurance_policies(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: insurance_plans insurance_plans_provider_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_plans
    ADD CONSTRAINT insurance_plans_provider_id_fkey FOREIGN KEY (provider_id) REFERENCES public.insurance_providers(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: insurance_policies insurance_policies_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_policies
    ADD CONSTRAINT insurance_policies_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: insurance_policies insurance_policies_plan_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_policies
    ADD CONSTRAINT insurance_policies_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.insurance_plans(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: insurance_policies insurance_policies_provider_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.insurance_policies
    ADD CONSTRAINT insurance_policies_provider_id_fkey FOREIGN KEY (provider_id) REFERENCES public.insurance_providers(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: laboratory_reports laboratory_reports_attachment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.laboratory_reports
    ADD CONSTRAINT laboratory_reports_attachment_id_fkey FOREIGN KEY (attachment_id) REFERENCES public.medical_attachments(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: laboratory_reports laboratory_reports_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.laboratory_reports
    ADD CONSTRAINT laboratory_reports_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: laboratory_reports laboratory_reports_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.laboratory_reports
    ADD CONSTRAINT laboratory_reports_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: laboratory_test_items laboratory_test_items_report_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.laboratory_test_items
    ADD CONSTRAINT laboratory_test_items_report_id_fkey FOREIGN KEY (report_id) REFERENCES public.laboratory_reports(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: leave_blocks leave_blocks_schedule_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.leave_blocks
    ADD CONSTRAINT leave_blocks_schedule_id_fkey FOREIGN KEY (schedule_id) REFERENCES public.schedules(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: master_data_items master_data_items_category_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.master_data_items
    ADD CONSTRAINT master_data_items_category_id_fkey FOREIGN KEY (category_id) REFERENCES public.master_data_categories(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: master_data_items master_data_items_clinical_practice_type_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.master_data_items
    ADD CONSTRAINT master_data_items_clinical_practice_type_fkey FOREIGN KEY (clinical_practice_type) REFERENCES public.clinical_practice_types(code) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: medical_attachments medical_attachments_dental_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_attachments
    ADD CONSTRAINT medical_attachments_dental_record_id_fkey FOREIGN KEY (dental_record_id) REFERENCES public.dental_records(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: medical_attachments medical_attachments_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_attachments
    ADD CONSTRAINT medical_attachments_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: medical_attachments medical_attachments_medical_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_attachments
    ADD CONSTRAINT medical_attachments_medical_record_id_fkey FOREIGN KEY (medical_record_id) REFERENCES public.medical_records(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: medical_attachments medical_attachments_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_attachments
    ADD CONSTRAINT medical_attachments_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: medical_attachments medical_attachments_vision_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_attachments
    ADD CONSTRAINT medical_attachments_vision_record_id_fkey FOREIGN KEY (vision_record_id) REFERENCES public.vision_records(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: medical_encounters medical_encounters_appointment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_encounters
    ADD CONSTRAINT medical_encounters_appointment_id_fkey FOREIGN KEY (appointment_id) REFERENCES public.appointments(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: medical_encounters medical_encounters_doctor_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_encounters
    ADD CONSTRAINT medical_encounters_doctor_profile_id_fkey FOREIGN KEY (doctor_profile_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: medical_encounters medical_encounters_medical_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_encounters
    ADD CONSTRAINT medical_encounters_medical_record_id_fkey FOREIGN KEY (medical_record_id) REFERENCES public.medical_records(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: medical_procedures medical_procedures_medical_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_procedures
    ADD CONSTRAINT medical_procedures_medical_record_id_fkey FOREIGN KEY (medical_record_id) REFERENCES public.medical_records(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: medical_record_addenda medical_record_addenda_medical_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_record_addenda
    ADD CONSTRAINT medical_record_addenda_medical_record_id_fkey FOREIGN KEY (medical_record_id) REFERENCES public.medical_records(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: medical_record_audit_logs medical_record_audit_logs_medical_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_record_audit_logs
    ADD CONSTRAINT medical_record_audit_logs_medical_record_id_fkey FOREIGN KEY (medical_record_id) REFERENCES public.medical_records(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: medical_records medical_records_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_records
    ADD CONSTRAINT medical_records_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: medical_records medical_records_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_records
    ADD CONSTRAINT medical_records_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: medical_records medical_records_pet_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_records
    ADD CONSTRAINT medical_records_pet_id_fkey FOREIGN KEY (pet_id) REFERENCES public.pets(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: medical_reports medical_reports_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_reports
    ADD CONSTRAINT medical_reports_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: medical_reports medical_reports_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.medical_reports
    ADD CONSTRAINT medical_reports_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: notification_queues notification_queues_notification_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notification_queues
    ADD CONSTRAINT notification_queues_notification_id_fkey FOREIGN KEY (notification_id) REFERENCES public.notifications(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: ocr_documents ocr_documents_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_documents
    ADD CONSTRAINT ocr_documents_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: ocr_documents ocr_documents_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_documents
    ADD CONSTRAINT ocr_documents_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: ocr_extractions ocr_extractions_document_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_extractions
    ADD CONSTRAINT ocr_extractions_document_id_fkey FOREIGN KEY (document_id) REFERENCES public.ocr_documents(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: ocr_pages ocr_pages_ocr_job_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_pages
    ADD CONSTRAINT ocr_pages_ocr_job_id_fkey FOREIGN KEY (ocr_job_id) REFERENCES public.ocr_jobs(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: ocr_reviews ocr_reviews_document_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_reviews
    ADD CONSTRAINT ocr_reviews_document_id_fkey FOREIGN KEY (document_id) REFERENCES public.ocr_documents(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: ocr_verifications ocr_verifications_ocr_job_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ocr_verifications
    ADD CONSTRAINT ocr_verifications_ocr_job_id_fkey FOREIGN KEY (ocr_job_id) REFERENCES public.ocr_jobs(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: patient_profiles patient_profiles_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.patient_profiles
    ADD CONSTRAINT patient_profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: patient_referrals patient_referrals_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.patient_referrals
    ADD CONSTRAINT patient_referrals_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: patient_referrals patient_referrals_parent_referral_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.patient_referrals
    ADD CONSTRAINT patient_referrals_parent_referral_id_fkey FOREIGN KEY (parent_referral_id) REFERENCES public.patient_referrals(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: permissions permissions_group_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permissions
    ADD CONSTRAINT permissions_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.permission_groups(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: pet_clinical_records pet_clinical_records_pet_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pet_clinical_records
    ADD CONSTRAINT pet_clinical_records_pet_id_fkey FOREIGN KEY (pet_id) REFERENCES public.pets(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: pet_vaccinations pet_vaccinations_pet_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pet_vaccinations
    ADD CONSTRAINT pet_vaccinations_pet_id_fkey FOREIGN KEY (pet_id) REFERENCES public.pets(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: pets pets_owner_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pets
    ADD CONSTRAINT pets_owner_user_id_fkey FOREIGN KEY (owner_user_id) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: prescription_items prescription_items_prescription_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescription_items
    ADD CONSTRAINT prescription_items_prescription_id_fkey FOREIGN KEY (prescription_id) REFERENCES public.prescriptions(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: prescription_refills prescription_refills_prescription_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescription_refills
    ADD CONSTRAINT prescription_refills_prescription_id_fkey FOREIGN KEY (prescription_id) REFERENCES public.prescriptions(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: prescription_reminder_events prescription_reminder_events_notification_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescription_reminder_events
    ADD CONSTRAINT prescription_reminder_events_notification_id_fkey FOREIGN KEY (notification_id) REFERENCES public.notifications(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: prescription_reminder_events prescription_reminder_events_schedule_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescription_reminder_events
    ADD CONSTRAINT prescription_reminder_events_schedule_id_fkey FOREIGN KEY (schedule_id) REFERENCES public.prescription_reminder_schedules(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: prescription_reminder_schedules prescription_reminder_schedules_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescription_reminder_schedules
    ADD CONSTRAINT prescription_reminder_schedules_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: prescription_reminder_schedules prescription_reminder_schedules_prescription_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescription_reminder_schedules
    ADD CONSTRAINT prescription_reminder_schedules_prescription_id_fkey FOREIGN KEY (prescription_id) REFERENCES public.prescriptions(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: prescriptions prescriptions_doctor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescriptions
    ADD CONSTRAINT prescriptions_doctor_id_fkey FOREIGN KEY (doctor_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: prescriptions prescriptions_encounter_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescriptions
    ADD CONSTRAINT prescriptions_encounter_id_fkey FOREIGN KEY (encounter_id) REFERENCES public.medical_encounters(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: prescriptions prescriptions_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescriptions
    ADD CONSTRAINT prescriptions_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: prescriptions prescriptions_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prescriptions
    ADD CONSTRAINT prescriptions_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: procedural_consent_audit_events procedural_consent_audit_events_actor_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_audit_events
    ADD CONSTRAINT procedural_consent_audit_events_actor_user_id_fkey FOREIGN KEY (actor_user_id) REFERENCES public.users(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: procedural_consent_audit_events procedural_consent_audit_events_consent_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_audit_events
    ADD CONSTRAINT procedural_consent_audit_events_consent_id_fkey FOREIGN KEY (consent_id) REFERENCES public.procedural_consent_evidence(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: procedural_consent_evidence procedural_consent_evidence_appointment_procedure_link_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_evidence
    ADD CONSTRAINT procedural_consent_evidence_appointment_procedure_link_id_fkey FOREIGN KEY (appointment_procedure_link_id) REFERENCES public.appointment_procedure_links(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: procedural_consent_evidence procedural_consent_evidence_authority_document_version_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_evidence
    ADD CONSTRAINT procedural_consent_evidence_authority_document_version_id_fkey FOREIGN KEY (authority_document_version_id) REFERENCES public.attachment_versions(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: procedural_consent_evidence procedural_consent_evidence_captured_by_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_evidence
    ADD CONSTRAINT procedural_consent_evidence_captured_by_user_id_fkey FOREIGN KEY (captured_by_user_id) REFERENCES public.users(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: procedural_consent_evidence procedural_consent_evidence_document_version_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_evidence
    ADD CONSTRAINT procedural_consent_evidence_document_version_id_fkey FOREIGN KEY (document_version_id) REFERENCES public.attachment_versions(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: procedural_consent_evidence procedural_consent_evidence_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_evidence
    ADD CONSTRAINT procedural_consent_evidence_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: procedural_consent_evidence procedural_consent_evidence_invalidated_by_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_evidence
    ADD CONSTRAINT procedural_consent_evidence_invalidated_by_user_id_fkey FOREIGN KEY (invalidated_by_user_id) REFERENCES public.users(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: procedural_consent_evidence procedural_consent_evidence_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_evidence
    ADD CONSTRAINT procedural_consent_evidence_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: procedural_consent_evidence procedural_consent_evidence_reviewed_by_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_evidence
    ADD CONSTRAINT procedural_consent_evidence_reviewed_by_user_id_fkey FOREIGN KEY (reviewed_by_user_id) REFERENCES public.users(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: procedural_consent_evidence procedural_consent_evidence_signer_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_evidence
    ADD CONSTRAINT procedural_consent_evidence_signer_user_id_fkey FOREIGN KEY (signer_user_id) REFERENCES public.users(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: procedural_consent_evidence procedural_consent_evidence_treatment_offer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_evidence
    ADD CONSTRAINT procedural_consent_evidence_treatment_offer_id_fkey FOREIGN KEY (treatment_offer_id) REFERENCES public.treatment_offers(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: procedural_consent_evidence procedural_consent_evidence_treatment_offer_procedure_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.procedural_consent_evidence
    ADD CONSTRAINT procedural_consent_evidence_treatment_offer_procedure_id_fkey FOREIGN KEY (treatment_offer_procedure_id) REFERENCES public.treatment_offer_procedures(id) ON UPDATE RESTRICT ON DELETE RESTRICT;


--
-- Name: profile_audit_logs profile_audit_logs_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profile_audit_logs
    ADD CONSTRAINT profile_audit_logs_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: qr_audit_logs qr_audit_logs_qr_code_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.qr_audit_logs
    ADD CONSTRAINT qr_audit_logs_qr_code_id_fkey FOREIGN KEY (qr_code_id) REFERENCES public.qr_codes(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: qr_codes qr_codes_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.qr_codes
    ADD CONSTRAINT qr_codes_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: qr_history qr_history_qr_code_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.qr_history
    ADD CONSTRAINT qr_history_qr_code_id_fkey FOREIGN KEY (qr_code_id) REFERENCES public.qr_codes(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: qr_scan_logs qr_scan_logs_qr_code_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.qr_scan_logs
    ADD CONSTRAINT qr_scan_logs_qr_code_id_fkey FOREIGN KEY (qr_code_id) REFERENCES public.qr_codes(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: record_share_grants record_share_grants_medical_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.record_share_grants
    ADD CONSTRAINT record_share_grants_medical_record_id_fkey FOREIGN KEY (medical_record_id) REFERENCES public.medical_records(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: recurring_schedules recurring_schedules_schedule_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.recurring_schedules
    ADD CONSTRAINT recurring_schedules_schedule_id_fkey FOREIGN KEY (schedule_id) REFERENCES public.schedules(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: referral_attachments referral_attachments_referral_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referral_attachments
    ADD CONSTRAINT referral_attachments_referral_id_fkey FOREIGN KEY (referral_id) REFERENCES public.patient_referrals(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: referral_notes referral_notes_referral_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referral_notes
    ADD CONSTRAINT referral_notes_referral_id_fkey FOREIGN KEY (referral_id) REFERENCES public.patient_referrals(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: referral_status_histories referral_status_histories_referral_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.referral_status_histories
    ADD CONSTRAINT referral_status_histories_referral_id_fkey FOREIGN KEY (referral_id) REFERENCES public.patient_referrals(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: refresh_tokens refresh_tokens_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.refresh_tokens
    ADD CONSTRAINT refresh_tokens_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: report_attachments report_attachments_medical_report_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_attachments
    ADD CONSTRAINT report_attachments_medical_report_id_fkey FOREIGN KEY (medical_report_id) REFERENCES public.medical_reports(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: report_audit_logs report_audit_logs_medical_report_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_audit_logs
    ADD CONSTRAINT report_audit_logs_medical_report_id_fkey FOREIGN KEY (medical_report_id) REFERENCES public.medical_reports(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: report_versions report_versions_medical_report_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.report_versions
    ADD CONSTRAINT report_versions_medical_report_id_fkey FOREIGN KEY (medical_report_id) REFERENCES public.medical_reports(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: role_permissions role_permissions_permission_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT role_permissions_permission_id_fkey FOREIGN KEY (permission_id) REFERENCES public.permissions(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: role_permissions role_permissions_role_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT role_permissions_role_id_fkey FOREIGN KEY (role_id) REFERENCES public.roles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: safety_hold_records safety_hold_records_appointment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.safety_hold_records
    ADD CONSTRAINT safety_hold_records_appointment_id_fkey FOREIGN KEY (appointment_id) REFERENCES public.appointments(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: safety_hold_records safety_hold_records_declared_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.safety_hold_records
    ADD CONSTRAINT safety_hold_records_declared_by_fkey FOREIGN KEY (declared_by) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: safety_hold_records safety_hold_records_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.safety_hold_records
    ADD CONSTRAINT safety_hold_records_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: safety_hold_records safety_hold_records_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.safety_hold_records
    ADD CONSTRAINT safety_hold_records_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: safety_hold_records safety_hold_records_resolved_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.safety_hold_records
    ADD CONSTRAINT safety_hold_records_resolved_by_fkey FOREIGN KEY (resolved_by) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: safety_hold_records safety_hold_records_treatment_offer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.safety_hold_records
    ADD CONSTRAINT safety_hold_records_treatment_offer_id_fkey FOREIGN KEY (treatment_offer_id) REFERENCES public.treatment_offers(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: schedule_audit_logs schedule_audit_logs_schedule_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedule_audit_logs
    ADD CONSTRAINT schedule_audit_logs_schedule_id_fkey FOREIGN KEY (schedule_id) REFERENCES public.schedules(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: schedule_exceptions schedule_exceptions_schedule_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schedule_exceptions
    ADD CONSTRAINT schedule_exceptions_schedule_id_fkey FOREIGN KEY (schedule_id) REFERENCES public.schedules(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: shift_assignments shift_assignments_shift_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shift_assignments
    ADD CONSTRAINT shift_assignments_shift_id_fkey FOREIGN KEY (shift_id) REFERENCES public.shifts(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: staff_audit_logs staff_audit_logs_staff_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_audit_logs
    ADD CONSTRAINT staff_audit_logs_staff_id_fkey FOREIGN KEY (staff_id) REFERENCES public.staff_members(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: staff_certifications staff_certifications_staff_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_certifications
    ADD CONSTRAINT staff_certifications_staff_id_fkey FOREIGN KEY (staff_id) REFERENCES public.staff_members(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: staff_documents staff_documents_medical_attachment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_documents
    ADD CONSTRAINT staff_documents_medical_attachment_id_fkey FOREIGN KEY (medical_attachment_id) REFERENCES public.medical_attachments(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: staff_documents staff_documents_staff_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_documents
    ADD CONSTRAINT staff_documents_staff_id_fkey FOREIGN KEY (staff_id) REFERENCES public.staff_members(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: staff_experiences staff_experiences_staff_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_experiences
    ADD CONSTRAINT staff_experiences_staff_id_fkey FOREIGN KEY (staff_id) REFERENCES public.staff_members(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: staff_history staff_history_staff_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_history
    ADD CONSTRAINT staff_history_staff_id_fkey FOREIGN KEY (staff_id) REFERENCES public.staff_members(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: staff_members staff_members_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_members
    ADD CONSTRAINT staff_members_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: staff_qualifications staff_qualifications_staff_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.staff_qualifications
    ADD CONSTRAINT staff_qualifications_staff_id_fkey FOREIGN KEY (staff_id) REFERENCES public.staff_members(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: treatment_offer_clearance_records treatment_offer_clearance_records_cleared_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offer_clearance_records
    ADD CONSTRAINT treatment_offer_clearance_records_cleared_by_fkey FOREIGN KEY (cleared_by) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: treatment_offer_clearance_records treatment_offer_clearance_records_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offer_clearance_records
    ADD CONSTRAINT treatment_offer_clearance_records_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: treatment_offer_clearance_records treatment_offer_clearance_records_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offer_clearance_records
    ADD CONSTRAINT treatment_offer_clearance_records_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: treatment_offer_clearance_records treatment_offer_clearance_records_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offer_clearance_records
    ADD CONSTRAINT treatment_offer_clearance_records_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.clearance_policies(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: treatment_offer_clearance_records treatment_offer_clearance_records_treatment_offer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offer_clearance_records
    ADD CONSTRAINT treatment_offer_clearance_records_treatment_offer_id_fkey FOREIGN KEY (treatment_offer_id) REFERENCES public.treatment_offers(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: treatment_offer_history treatment_offer_history_treatment_offer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offer_history
    ADD CONSTRAINT treatment_offer_history_treatment_offer_id_fkey FOREIGN KEY (treatment_offer_id) REFERENCES public.treatment_offers(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: treatment_offer_procedures treatment_offer_procedures_treatment_offer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offer_procedures
    ADD CONSTRAINT treatment_offer_procedures_treatment_offer_id_fkey FOREIGN KEY (treatment_offer_id) REFERENCES public.treatment_offers(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: treatment_offers treatment_offers_doctor_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offers
    ADD CONSTRAINT treatment_offers_doctor_profile_id_fkey FOREIGN KEY (doctor_profile_id) REFERENCES public.doctor_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: treatment_offers treatment_offers_encounter_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offers
    ADD CONSTRAINT treatment_offers_encounter_id_fkey FOREIGN KEY (encounter_id) REFERENCES public.medical_encounters(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: treatment_offers treatment_offers_facility_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offers
    ADD CONSTRAINT treatment_offers_facility_id_fkey FOREIGN KEY (facility_id) REFERENCES public.facilities(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: treatment_offers treatment_offers_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offers
    ADD CONSTRAINT treatment_offers_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: treatment_offers treatment_offers_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.treatment_offers
    ADD CONSTRAINT treatment_offers_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: user_roles user_roles_role_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_role_id_fkey FOREIGN KEY (role_id) REFERENCES public.roles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: user_roles user_roles_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: user_sessions user_sessions_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_sessions
    ADD CONSTRAINT user_sessions_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: vaccination_audit_logs vaccination_audit_logs_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_audit_logs
    ADD CONSTRAINT vaccination_audit_logs_record_id_fkey FOREIGN KEY (record_id) REFERENCES public.vaccination_records(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: vaccination_certificates vaccination_certificates_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_certificates
    ADD CONSTRAINT vaccination_certificates_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: vaccination_certificates vaccination_certificates_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_certificates
    ADD CONSTRAINT vaccination_certificates_record_id_fkey FOREIGN KEY (record_id) REFERENCES public.vaccination_records(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: vaccination_history vaccination_history_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_history
    ADD CONSTRAINT vaccination_history_record_id_fkey FOREIGN KEY (record_id) REFERENCES public.vaccination_records(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: vaccination_records vaccination_records_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_records
    ADD CONSTRAINT vaccination_records_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: vaccination_records vaccination_records_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_records
    ADD CONSTRAINT vaccination_records_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: vaccination_records vaccination_records_schedule_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_records
    ADD CONSTRAINT vaccination_records_schedule_id_fkey FOREIGN KEY (schedule_id) REFERENCES public.vaccination_schedules(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: vaccination_records vaccination_records_vaccine_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_records
    ADD CONSTRAINT vaccination_records_vaccine_id_fkey FOREIGN KEY (vaccine_id) REFERENCES public.vaccines(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: vaccination_reminder_configs vaccination_reminder_configs_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_reminder_configs
    ADD CONSTRAINT vaccination_reminder_configs_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: vaccination_reminder_configs vaccination_reminder_configs_vaccine_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_reminder_configs
    ADD CONSTRAINT vaccination_reminder_configs_vaccine_id_fkey FOREIGN KEY (vaccine_id) REFERENCES public.vaccines(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: vaccination_schedules vaccination_schedules_vaccine_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vaccination_schedules
    ADD CONSTRAINT vaccination_schedules_vaccine_id_fkey FOREIGN KEY (vaccine_id) REFERENCES public.vaccines(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: vision_records vision_records_family_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vision_records
    ADD CONSTRAINT vision_records_family_member_id_fkey FOREIGN KEY (family_member_id) REFERENCES public.family_members(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: vision_records vision_records_patient_profile_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vision_records
    ADD CONSTRAINT vision_records_patient_profile_id_fkey FOREIGN KEY (patient_profile_id) REFERENCES public.patient_profiles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: vital_signs vital_signs_medical_record_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vital_signs
    ADD CONSTRAINT vital_signs_medical_record_id_fkey FOREIGN KEY (medical_record_id) REFERENCES public.medical_records(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: working_hours working_hours_schedule_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.working_hours
    ADD CONSTRAINT working_hours_schedule_id_fkey FOREIGN KEY (schedule_id) REFERENCES public.schedules(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- PostgreSQL database dump complete
--

\unrestrict bchRbjHNvI4hSWAwocIry7UZD3o2ePfiRFUfuglTXFWOkiG8xdFkycFWTgniaV4

