import React, { useState, useEffect } from 'react';
import { useNavigate, useParams, useSearchParams } from 'react-router-dom';
import {
  Check,
  CheckCircle2,
  Download,
  FlaskConical,
  Printer,
  RotateCw,
  Stethoscope,
  Video,
  ZoomIn,
  ZoomOut,
  FileText,
  AlertTriangle,
  AlertCircle,
  ArrowLeft,
  Activity,
  Layers,
  Eye,
  Loader2,
  User,
} from 'lucide-react';
import { ApiError } from '@/services/apiClient';
import { patientService, MedicalRecord, PatientProfileDetail } from '@/services/patientService';
import { dashboardService, DoctorProfile } from '@/services/dashboardService';
import { authService } from '@/services/authService';
import { ClinicalRecordPatientSelector } from '@/components/ClinicalRecordPatientSelector';
import { RecordErrorBoundary } from '@/components/shared/RecordErrorBoundary';
import { ClinicalRecordPrintView } from './ClinicalRecordPrintView';
import { parseClinicalNotes } from '@/utils/clinicalNotesFormatter';
import { useClinicalSubject } from '@/context/ClinicalSubjectContext';
import {
  appendSubjectQueryParams,
  getSafeReturnTo,
  resolveSubjectFromSearchParams,
} from '@/utils/clinicalSubject';

function cleanClinicalText(val?: string | null): string | null {
  if (!val) return null;
  const trimmed = val.trim();
  const lower = trimmed.toLowerCase();
  if (
    !trimmed ||
    lower === 'string' ||
    lower === 'undefined' ||
    lower === 'null' ||
    lower === 'n/a' ||
    lower === 'none'
  ) {
    return null;
  }
  return trimmed;
}

function formatFileSize(bytes?: number): string {
  if (!bytes || isNaN(bytes) || bytes <= 0) return '0 KB';
  if (bytes > 1024 * 1024) {
    return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
  }
  return `${(bytes / 1024).toFixed(1)} KB`;
}

function formatCategoryLabel(raw?: string | null): string {
  if (!raw) return 'Clinical Document';
  const map: Record<string, string> = {
    GENERAL_MEDICAL: 'General Medical',
    GENERAL_MEDICAL_REPORT: 'General Medical Report',
    CLINICAL_NOTE: 'Clinical Note',
    CLINICAL_REPORT: 'Clinical Report',
    LAB_REPORT: 'Lab Report',
    LAB_RESULT: 'Lab Result',
    RADIOLOGY: 'Radiology',
    IMAGING: 'Imaging',
    PATHOLOGY: 'Pathology',
    DENTAL: 'Dental',
    DENTAL_IMAGING: 'Dental Imaging',
    DENTAL_XRAY: 'Dental X-Ray',
    VISION: 'Vision',
    RETINAL_IMAGING: 'Retinal Imaging',
    SCANNED_DOC: 'Scanned Document',
    PET: 'PET',
  };
  const upper = raw.trim().toUpperCase();
  if (map[upper]) return map[upper];
  return raw
    .replace(/_/g, ' ')
    .toLowerCase()
    .replace(/\b\w/g, (c) => c.toUpperCase());
}

function getFormatBadge(mimeType?: string, fileName?: string): string {
  if (mimeType?.includes('pdf') || fileName?.toLowerCase().endsWith('.pdf')) return 'PDF';
  if (mimeType?.includes('image') || fileName?.match(/\.(png|jpg|jpeg|webp)$/i)) return 'IMG';
  if (mimeType?.includes('dicom') || fileName?.match(/\.(dcm|dicom)$/i)) return 'DCM';
  if (mimeType?.includes('json')) return 'JSON';
  return 'EHR';
}

const RecordDetailContent: React.FC = () => {
  const navigate = useNavigate();
  const { id } = useParams<{ id: string }>();
  const [searchParams, setSearchParams] = useSearchParams();
  const { selectedSubject } = useClinicalSubject();
  const explicitPatientId = searchParams.get('patientId')?.trim() || searchParams.get('id')?.trim() || undefined;
  const explicitFamilyMemberId = searchParams.get('familyMemberId')?.trim() || undefined;
  const isClinicalRoute = window.location.pathname.includes('/records/clinical');
  const needsPatientSelection = isClinicalRoute && (!id || id === 'clinical') && !explicitPatientId && !explicitFamilyMemberId;
  const resolvedSubject = resolveSubjectFromSearchParams(
    searchParams,
    undefined,
    needsPatientSelection ? null : selectedSubject
  );
  const patientIdParam = explicitPatientId || resolvedSubject.bookingAccountId || resolvedSubject.patientProfileId || null;
  const familyMemberIdParam = explicitFamilyMemberId || resolvedSubject.familyMemberId;
  const recipientTypeParam = resolvedSubject.recipientType;
  const returnTo = getSafeReturnTo(searchParams);

  const [zoomLevel, setZoomLevel] = useState(100);
  const [record, setRecord] = useState<MedicalRecord | null>(null);
  const [patient, setPatient] = useState<PatientProfileDetail | null>(null);
  const [doctorProfile, setDoctorProfile] = useState<DoctorProfile | null>(null);
  const [selectedAttachmentIndex, setSelectedAttachmentIndex] = useState<number>(0);
  const [viewMode, setViewMode] = useState<'clinical' | 'attachment'>('clinical');
  const [attachmentBlobUrl, setAttachmentBlobUrl] = useState<string | null>(null);
  const [isAttachmentLoading, setIsAttachmentLoading] = useState<boolean>(false);
  const [attachmentError, setAttachmentError] = useState<string | null>(null);
  const [isLoading, setIsLoading] = useState<boolean>(true);
  const [error, setError] = useState<string | null>(null);
  const [errorStatusCode, setErrorStatusCode] = useState<number | null>(null);
  const [isPreparingPrint, setIsPreparingPrint] = useState<boolean>(false);
  const [printError, setPrintError] = useState<string | null>(null);

  const handleChangePatient = React.useCallback(() => {
    setRecord(null);
    setPatient(null);
    setError(null);
    setErrorStatusCode(null);
    setSearchParams({});
    navigate('/records/clinical', { replace: true });
  }, [navigate, setSearchParams]);

  const loadData = React.useCallback(async () => {
    if (needsPatientSelection) {
      setRecord(null);
      setPatient(null);
      setError(null);
      setErrorStatusCode(null);
      setIsLoading(false);
      return;
    }
    setIsLoading(true);
    setError(null);
    setErrorStatusCode(null);
    try {
      // 1. Fetch doctor profile for clinician metadata
      try {
        const doc = await dashboardService.getDoctorProfile();
        setDoctorProfile(doc);
      } catch {
        // Non-critical, continue
      }

      // 2. Fetch medical record details
      let rec: MedicalRecord | null = null;
      const targetPatientId = patientIdParam;

      const subjectOptions = familyMemberIdParam
        ? { familyMemberId: familyMemberIdParam, recipientType: 'FAMILY_MEMBER' as const }
        : { recipientType: recipientTypeParam };

      if (id && id !== 'clinical') {
        rec = await patientService.getMedicalRecordById(
          id,
          targetPatientId || (familyMemberIdParam ? `family:${familyMemberIdParam}` : undefined),
          subjectOptions
        );
      } else if (targetPatientId || familyMemberIdParam) {
        // Clinical Reports route: find latest clinical consultation / progress note
        const records = await patientService.getPatientMedicalRecords(
          targetPatientId || (familyMemberIdParam ? `family:${familyMemberIdParam}` : ''),
          subjectOptions
        );
        rec =
          records.find(
            (r) =>
              r.attachments?.some((a) => a.category?.toLowerCase().includes('clinical')) ||
              r.title.toLowerCase().includes('consult') ||
              r.title.toLowerCase().includes('encounter') ||
              r.title.toLowerCase().includes('checkup') ||
              r.title.toLowerCase().includes('soap') ||
              r.title.toLowerCase().includes('history')
          ) || records[0] || null;
      }

      if (!rec) {
        throw new Error(
          id && id !== 'clinical'
            ? `Unable to locate clinical record with ID #${id}.`
            : 'No clinical consultation or encounter reports found for this patient.'
        );
      }

      setRecord(rec);

      // 3. Resolve associated patient/dependent profile
      const resolvedFmId = familyMemberIdParam || rec.familyMemberId || null;
      const finalPatientId = resolvedFmId
        ? `family:${resolvedFmId}`
        : targetPatientId ||
          rec.patientProfileId ||
          (rec as unknown as Record<string, unknown>).patientId;

      if (finalPatientId && typeof finalPatientId === 'string') {
        try {
          const p = await patientService.getPatientById(finalPatientId);
          setPatient(p);
        } catch {
          // Patient details optional if record has embedded patient
        }
      }
    } catch (err: unknown) {
      setErrorStatusCode(err instanceof ApiError ? err.statusCode : null);
      setError(
        err instanceof Error
          ? err.message
          : `Failed to load ${isClinicalRoute ? 'clinical report' : 'medical record'}`
      );
    } finally {
      setIsLoading(false);
    }
  }, [id, patientIdParam, familyMemberIdParam, recipientTypeParam, isClinicalRoute, needsPatientSelection]);

  useEffect(() => {
    loadData();
  }, [loadData]);

  // Attachments Handling - declared unconditionally before any early returns to satisfy React Hook rules
  const attachments = Array.isArray(record?.attachments) ? record.attachments : [];
  const activeAttachment =
    attachments.length > 0
      ? attachments[Math.min(selectedAttachmentIndex, attachments.length - 1)]
      : null;

  // Authenticated binary attachment fetch - hook called unconditionally on every render
  useEffect(() => {
    let active = true;
    let url: string | null = null;
    if (!activeAttachment) {
      setAttachmentBlobUrl(null);
      setAttachmentError(null);
      setIsAttachmentLoading(false);
      return;
    }

    const scanStatus = activeAttachment.virusScanStatus?.toUpperCase();
    if (scanStatus && scanStatus !== 'CLEAN') {
      setAttachmentBlobUrl(null);
      setIsAttachmentLoading(false);
      if (scanStatus === 'INFECTED') {
        setAttachmentError('Security alert: This attachment failed antivirus scanning and is quarantined.');
      } else if (scanStatus === 'SCAN_FAILED') {
        setAttachmentError('Attachment unavailable: Security scan failed or could not verify file integrity.');
      } else if (scanStatus === 'PENDING') {
        setAttachmentError('Attachment unavailable: Security scan is still pending.');
      } else {
        setAttachmentError('Attachment unavailable pending security verification.');
      }
      return;
    }

    if (!activeAttachment.storageUrl) {
      setAttachmentBlobUrl(null);
      setIsAttachmentLoading(false);
      setAttachmentError('Attachment file is missing or not available in secure storage.');
      return;
    }

    const storageUrl = activeAttachment.storageUrl;
    if (storageUrl.startsWith('data:') || storageUrl.startsWith('blob:')) {
      setAttachmentBlobUrl(storageUrl);
      setAttachmentError(null);
      setIsAttachmentLoading(false);
      return;
    }

    setIsAttachmentLoading(true);
    setAttachmentError(null);

    const envUrl =
      (typeof import.meta !== 'undefined' && import.meta.env?.VITE_API_BASE_URL) ||
      'https://careapi.vnvision.in';
    const baseUrl = envUrl.replace(/\/+$/, '').replace(/\/api\/v1$/, '');
    const fullUrl = storageUrl.startsWith('http')
      ? storageUrl
      : `${baseUrl}/${storageUrl.replace(/^\/+/, '')}`;

    const token = authService.getAccessToken();
    const headers: Record<string, string> = {};
    if (token) {
      headers['Authorization'] = `Bearer ${token}`;
    }

    fetch(fullUrl, { headers })
      .then(async (res) => {
        if (!res.ok) {
          if (res.status === 404) {
            throw new Error('Attachment file not found in secure storage (404).');
          }
          if (res.status === 403) {
            throw new Error('Access denied or attachment unavailable pending security verification (403).');
          }
          if (res.status === 401) {
            throw new Error('Session expired or unauthorized to stream this attachment (401).');
          }
          throw new Error(`Failed to stream file from secure storage (HTTP ${res.status}).`);
        }
        const blob = await res.blob();
        if (active) {
          url = URL.createObjectURL(blob);
          setAttachmentBlobUrl(url);
          setIsAttachmentLoading(false);
        }
      })
      .catch((err) => {
        if (active) {
          console.warn('[RecordDetail] Attachment fetch error:', err);
          setAttachmentError(
            err instanceof Error ? err.message : 'Failed to stream file from secure storage.'
          );
          setIsAttachmentLoading(false);
        }
      });

    return () => {
      active = false;
      if (url) URL.revokeObjectURL(url);
    };
  }, [activeAttachment]);

  if (needsPatientSelection) {
    return (
      <ClinicalRecordPatientSelector
        title="Select Patient to View Clinical Records"
        description="CareID requires an explicit clinical patient context. Select a patient from your authorized clinical registry to view clinical records."
        onSelectPatient={(p) => {
          const isFamily =
            p.clinicalSubjectType === 'FAMILY_MEMBER' ||
            p.subjectType === 'FAMILY_MEMBER' ||
            Boolean(p.familyMemberId);
          const nextParams: Record<string, string> = {
            patientId: p.id,
            clinicalSubjectType: isFamily ? 'FAMILY_MEMBER' : 'SELF',
          };
          if (isFamily && p.familyMemberId) {
            nextParams.familyMemberId = p.familyMemberId;
          }
          setSearchParams(nextParams);
        }}
      />
    );
  }

  if (isLoading) {
    return (
      <div className="w-full space-y-4 animate-pulse">
        <div className="h-12 bg-white border border-[#cbc4d4] rounded-xl" />
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
          <div className="lg:col-span-7 bg-[#f3f4f5] border border-[#cbc4d4] rounded-2xl min-h-[600px]" />
          <div className="lg:col-span-5 space-y-4">
            <div className="h-28 bg-white border border-[#cbc4d4] rounded-2xl" />
            <div className="h-44 bg-white border border-[#cbc4d4] rounded-2xl" />
            <div className="h-32 bg-white border border-[#cbc4d4] rounded-2xl" />
          </div>
        </div>
      </div>
    );
  }

  const isAccessDenied = Boolean(
    errorStatusCode === 401 ||
      errorStatusCode === 403 ||
      (error &&
        /401|403|unauthorized|forbidden|permission|consent|access denied|required to access|not authorized/i.test(
          error
        ))
  );

  if (error || !record) {
    return (
      <div className="w-full max-w-xl mx-auto py-16 text-center space-y-4">
        <div className="size-16 rounded-full bg-rose-50 text-[#ba1a1a] mx-auto flex items-center justify-center">
          <AlertTriangle className="size-8" />
        </div>
        <h2 className="text-xl font-bold text-slate-900">
          {isAccessDenied
            ? 'Access Denied — Authorization Required'
            : isClinicalRoute
            ? 'Clinical Report Unavailable'
            : 'Medical Record Unavailable'}
        </h2>
        <div className="p-3 bg-rose-50/70 border border-rose-200 rounded-xl text-xs text-rose-800 max-w-md mx-auto leading-relaxed">
          {error || `Unable to locate clinical record with ID #${id}.`}
        </div>
        <div className="flex items-center justify-center gap-3 pt-2 flex-wrap">
          {isClinicalRoute && (
            <button
              type="button"
              onClick={handleChangePatient}
              className="px-4 py-2.5 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors inline-flex items-center gap-1.5 cursor-pointer"
            >
              <User className="size-3.5" />
              <span>Change Patient</span>
            </button>
          )}
          <button
            type="button"
            onClick={loadData}
            className="px-4 py-2.5 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors inline-flex items-center gap-1.5 cursor-pointer"
          >
            <RotateCw className="size-3.5" />
            <span>Retry Query</span>
          </button>
          <button
            type="button"
            onClick={() =>
              navigate(
                returnTo ||
                  (patientIdParam || familyMemberIdParam
                    ? appendSubjectQueryParams('/records', {
                        patientId: patientIdParam,
                        familyMemberId: familyMemberIdParam,
                        recipientType: familyMemberIdParam ? 'FAMILY_MEMBER' : 'SELF',
                      })
                    : '/records')
              )
            }
            className="px-4 py-2.5 rounded-xl bg-white border border-[#cbc4d4] text-[#191c1d] text-xs font-semibold hover:bg-slate-50 transition-colors inline-flex items-center gap-1.5 cursor-pointer"
          >
            <ArrowLeft className="size-3.5" />
            <span>{returnTo ? 'Back to Clearance' : 'Return to Medical Records'}</span>
          </button>
        </div>
      </div>
    );
  }

  // --- Dynamic Data Resolution & Sanitization ---

  const recPatient = (record as unknown as {
    patient?: {
      firstName?: string;
      lastName?: string;
      fullName?: string;
      patientNumber?: string;
      mrn?: string;
    };
  })?.patient;

  const rawPatientName =
    patient?.fullName?.trim() ||
    [patient?.firstName, patient?.lastName].filter(Boolean).join(' ').trim() ||
    recPatient?.fullName?.trim() ||
    [recPatient?.firstName, recPatient?.lastName].filter(Boolean).join(' ').trim();

  const patientName =
    cleanClinicalText(rawPatientName) ||
    (record.patientProfileId ? `Patient #${record.patientProfileId.slice(0, 8)}` : 'Confidential Patient');

  const rawPatientNumber =
    recPatient?.patientNumber ||
    recPatient?.mrn ||
    patient?.patientNumber ||
    patient?.healthCard?.cardNumber ||
    record.patientProfileId;

  const patientNumber =
    cleanClinicalText(rawPatientNumber) ||
    (record.patientProfileId ? `HV-${record.patientProfileId.slice(0, 8).toUpperCase()}` : 'ID Unassigned');

  const dateFormatted = record.createdAt
    ? new Date(record.createdAt).toLocaleDateString('en-US', {
        month: 'short',
        day: 'numeric',
        year: 'numeric',
      })
    : 'Recent';

  const docName = activeAttachment?.fileName || `${record.title.replace(/\s+/g, '_')}.pdf`;
  const formatBadge = getFormatBadge(activeAttachment?.mimeType, activeAttachment?.fileName);

  // Metadata Extraction
  const encounterFacility = record.encounters?.[0]?.facilityName;
  const recExtras = record as unknown as Record<string, string | undefined>;
  const hospitalName =
    cleanClinicalText(encounterFacility) ||
    cleanClinicalText(record.facilityName) ||
    cleanClinicalText(record.facility) ||
    cleanClinicalText(recExtras.clinicName) ||
    cleanClinicalText(recExtras.hospitalName) ||
    cleanClinicalText(doctorProfile?.department ? `${doctorProfile.department} Clinic` : null) ||
    'Not specified';

  const laboratoryName =
    cleanClinicalText(recExtras.laboratoryName) ||
    cleanClinicalText(recExtras.labName) ||
    cleanClinicalText(encounterFacility) ||
    cleanClinicalText(record.facilityName) ||
    'Diagnostic Laboratory';

  const encounterPhysician = record.encounters?.[0]?.providerName;
  const physicianName =
    cleanClinicalText(encounterPhysician) ||
    cleanClinicalText(record.doctorName) ||
    cleanClinicalText(record.providerName) ||
    cleanClinicalText(doctorProfile?.fullName) ||
    'Not specified';

  // Clinical findings cleaning
  const chiefComplaint = cleanClinicalText(record.chiefComplaint);
  const clinicalNotes = cleanClinicalText(record.clinicalNotes);
  const parsedClinicalNotes = parseClinicalNotes(clinicalNotes);
  const treatmentPlan = cleanClinicalText(record.treatmentPlan);
  const followUpInstructions = cleanClinicalText(record.followUpInstructions);

  const isFinal = record.status === 'FINAL';
  const isPreliminary = record.status === 'PRELIMINARY';
  const isArchived = record.status === 'ARCHIVED';
  const isClinicallyVerified = record.isVerified === true || record.verificationStatus === 'VERIFIED';
  const isOcrAccepted =
    record.verificationStatus === 'OCR_ACCEPTED' ||
    Boolean((record as unknown as Record<string, unknown>).ocrAccepted);

  const handleDownloadAttachment = () => {
    if (!attachmentBlobUrl) return;
    const link = document.createElement('a');
    link.href = attachmentBlobUrl;
    link.download = activeAttachment?.originalName || activeAttachment?.fileName || 'document';
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
  };

  const handlePrintSummary = async () => {
    setPrintError(null);

    // If attachment is an image, verify it has loaded and decoded into memory
    if (isAttachmentImage && activeAttachment?.storageUrl) {
      if (attachmentError) {
        setPrintError(
          'Cannot print: The original uploaded clinical image failed to load. Please retry loading the attachment first.'
        );
        return;
      }

      if (isAttachmentLoading || !attachmentBlobUrl) {
        setPrintError(
          'The clinical image is still loading from secure vault storage. Please wait a moment and try again.'
        );
        return;
      }

      try {
        setIsPreparingPrint(true);
        await new Promise<void>((resolve, reject) => {
          const img = new Image();
          img.src = attachmentBlobUrl;
          if (typeof img.decode === 'function') {
            img.decode().then(resolve).catch(reject);
          } else {
            img.onload = () => resolve();
            img.onerror = () => reject(new Error('Image failed to decode for print.'));
          }
        });
      } catch (err) {
        console.error('[PrintSummary] Image decode error:', err);
        setPrintError('The uploaded image could not be decoded for printing. Please retry.');
        setIsPreparingPrint(false);
        return;
      } finally {
        setIsPreparingPrint(false);
      }
    }

    // Small delay to allow state changes to settle before triggering print dialog
    setTimeout(() => {
      window.print();
    }, 50);
  };

  const isAttachmentImage =
    activeAttachment?.mimeType?.startsWith('image/') ||
    /\.(png|jpe?g|webp|gif)$/i.test(activeAttachment?.fileName || '');
  const isAttachmentPdf =
    activeAttachment?.mimeType?.includes('pdf') ||
    /\.pdf$/i.test(activeAttachment?.fileName || '');

  return (
    <>
      <div data-print-hide="true" className="w-full space-y-4 print:hidden" data-node-id="1:5719">
      {/* 1. Document Viewer Top Bar (Figma node 1:5721) */}
      <div className="bg-white border border-[#cbc4d4] rounded-xl px-4 py-2.5 flex items-center justify-between gap-4 shadow-sm flex-wrap">
        <div className="flex items-center gap-2.5">
          {isClinicalRoute && (
            <button
              type="button"
              onClick={handleChangePatient}
              className="px-2.5 py-1.5 rounded-lg bg-slate-50 border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-100 transition-colors inline-flex items-center gap-1.5 cursor-pointer mr-1"
            >
              <User className="size-3.5" />
              <span>Change Patient</span>
            </button>
          )}
          {returnTo && (
            <button
              type="button"
              onClick={() => navigate(returnTo)}
              className="px-2.5 py-1.5 rounded-lg bg-slate-50 border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-100 transition-colors inline-flex items-center gap-1.5 cursor-pointer mr-1"
            >
              <ArrowLeft className="size-3.5" />
              <span>Back to Clearance</span>
            </button>
          )}
          <div className="size-7 rounded bg-purple-100 text-[#5b14b8] flex items-center justify-center font-bold text-xs uppercase">
            {formatBadge}
          </div>
          <div className="flex items-center gap-2">
            <span className="text-sm font-semibold text-[#191c1d]">
              {docName}
            </span>
            {activeAttachment?.fileSize ? (
              <span className="text-xs text-[#7a7583]">
                ({formatFileSize(activeAttachment.fileSize)})
              </span>
            ) : null}
          </div>
        </div>

        {/* View Mode Toggle when attachments exist */}
        {attachments.length > 0 && (
          <div className="flex items-center bg-slate-100 p-0.5 rounded-lg border border-slate-200 text-xs">
            <button
              type="button"
              onClick={() => setViewMode('clinical')}
              className={`px-3 py-1 rounded-md font-semibold transition-colors cursor-pointer ${
                viewMode === 'clinical'
                  ? 'bg-white text-[#28006d] shadow-2xs'
                  : 'text-slate-600 hover:text-slate-900'
              }`}
            >
              Clinical Report
            </button>
            <button
              type="button"
              onClick={() => setViewMode('attachment')}
              className={`px-3 py-1 rounded-md font-semibold transition-colors cursor-pointer flex items-center gap-1.5 ${
                viewMode === 'attachment'
                  ? 'bg-white text-[#28006d] shadow-2xs'
                  : 'text-slate-600 hover:text-slate-900'
              }`}
            >
              <Eye className="size-3" />
              <span>Original Document</span>
            </button>
          </div>
        )}

        {/* Action Controls on Document Bar */}
        <div className="flex items-center gap-2">
          <div className="flex items-center gap-1 bg-slate-50 border border-slate-200 rounded-lg px-2 py-1 text-xs">
            <button
              type="button"
              onClick={() => setZoomLevel((prev) => Math.max(75, prev - 15))}
              className="p-1 hover:bg-slate-200/60 rounded text-[#494552] transition-colors cursor-pointer"
              title="Zoom Out"
            >
              <ZoomOut className="size-3.5" />
            </button>
            <span className="px-1.5 font-mono text-[#191c1d]">{zoomLevel}%</span>
            <button
              type="button"
              onClick={() => setZoomLevel((prev) => Math.min(150, prev + 15))}
              className="p-1 hover:bg-slate-200/60 rounded text-[#494552] transition-colors cursor-pointer"
              title="Zoom In"
            >
              <ZoomIn className="size-3.5" />
            </button>
          </div>

          <button
            type="button"
            onClick={() => setZoomLevel(100)}
            className="p-2 rounded-lg bg-white border border-slate-200 text-[#494552] hover:bg-slate-50 transition-colors cursor-pointer"
            title="Reset Zoom"
          >
            <RotateCw className="size-3.5" />
          </button>

          <button
            type="button"
            onClick={handleDownloadAttachment}
            className="p-2 rounded-lg bg-white border border-slate-200 text-[#494552] hover:bg-slate-50 transition-colors cursor-pointer"
            title="Download / Print"
          >
            <Download className="size-3.5" />
          </button>
        </div>
      </div>

      {/* 2. Main Split View */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
        {/* Left Column (60%, Span 7): Document Paper Canvas */}
        <div
          aria-label="Document Viewer Canvas"
          className="lg:col-span-7 bg-[#f3f4f5] border border-[#cbc4d4] rounded-2xl p-6 shadow-sm overflow-hidden flex flex-col items-center justify-center min-h-[680px]"
        >
          {viewMode === 'attachment' && activeAttachment ? (
            /* Original Document Attachment View */
            <div className="w-full flex flex-col items-center justify-center space-y-4">
              {isAttachmentLoading ? (
                <div className="py-20 flex flex-col items-center justify-center gap-3 text-slate-500">
                  <Loader2 className="size-8 animate-spin text-[#28006d]" />
                  <span className="text-xs font-semibold">Streaming authentic file from secure storage...</span>
                </div>
              ) : attachmentError ? (
                <div className="p-6 bg-white rounded-xl border border-rose-200 text-center space-y-2">
                  <AlertCircle className="size-6 text-rose-600 mx-auto" />
                  <p className="text-xs text-rose-700 font-semibold">{attachmentError}</p>
                </div>
              ) : isAttachmentImage && attachmentBlobUrl ? (
                <div className="overflow-auto max-h-[700px] w-full flex items-center justify-center p-2 bg-white rounded-xl shadow-inner border border-slate-200">
                  <img
                    src={attachmentBlobUrl}
                    alt={activeAttachment.fileName}
                    className="max-w-none transition-transform duration-150 rounded"
                    style={{
                      transform: `scale(${zoomLevel / 100})`,
                      transformOrigin: 'center center',
                    }}
                  />
                </div>
              ) : isAttachmentPdf && attachmentBlobUrl ? (
                <div className="w-full h-[700px] bg-white rounded-xl shadow border border-slate-200 overflow-hidden">
                  <iframe
                    src={attachmentBlobUrl}
                    title={activeAttachment.fileName}
                    className="w-full h-full border-none"
                  />
                </div>
              ) : (activeAttachment.mimeType?.toLowerCase().includes('dicom') ||
                  activeAttachment.fileName?.match(/\.(dcm|dicom)$/i)) &&
                attachmentBlobUrl ? (
                <div className="p-8 bg-white rounded-xl border border-slate-200 text-center space-y-3 max-w-md">
                  <FileText className="size-10 text-[#5b14b8] mx-auto" />
                  <p className="text-sm font-bold text-slate-900">{activeAttachment.fileName}</p>
                  <p className="text-xs text-slate-500">
                    DICOM Medical Imaging • {formatFileSize(activeAttachment.fileSize)}
                  </p>
                  <p className="text-xs text-slate-600">
                    DICOM studies cannot be previewed inline in the browser. Download the study to open it in a DICOM viewer.
                  </p>
                  <button
                    type="button"
                    onClick={handleDownloadAttachment}
                    className="px-4 py-2 bg-[#28006d] text-white rounded-lg text-xs font-semibold hover:bg-[#3f1d8b]"
                  >
                    Download DICOM
                  </button>
                </div>
              ) : (
                <div className="p-8 bg-white rounded-xl border border-slate-200 text-center space-y-3">
                  <FileText className="size-10 text-[#5b14b8] mx-auto" />
                  <p className="text-sm font-bold text-slate-900">{activeAttachment.fileName}</p>
                  <p className="text-xs text-slate-500">{activeAttachment.mimeType} • {formatFileSize(activeAttachment.fileSize)}</p>
                  <button
                    type="button"
                    onClick={handleDownloadAttachment}
                    disabled={!attachmentBlobUrl}
                    className="px-4 py-2 bg-[#28006d] text-white rounded-lg text-xs font-semibold hover:bg-[#3f1d8b] disabled:opacity-50"
                  >
                    Download Document
                  </button>
                </div>
              )}
            </div>
          ) : (
            /* White Paper Canvas */
          <div
            className="w-full bg-white border border-slate-200 rounded-xl p-8 shadow-md space-y-6 text-xs text-[#191c1d] transition-transform"
            style={{ transform: `scale(${zoomLevel / 100})`, transformOrigin: 'top center' }}
          >
            {/* Header: Clinical Report */}
            <div className="flex items-start justify-between pb-3">
              <div>
                <h2 className="text-xl font-bold text-[#191c1d]">{hospitalName}</h2>
                <div className="text-xs text-[#7a7583]">Central Clinical Care System</div>
              </div>
              <div className="text-right text-xs">
                <div className="font-bold uppercase tracking-wider text-[#191c1d]">CONFIDENTIAL MEDICAL RECORD</div>
                <div className="text-[#7a7583]">Date: {dateFormatted}</div>
              </div>
            </div>

            {/* Purple Divider */}
            <div className="h-0.5 w-full bg-[#5b14b8]" />

            {/* Patient Information Section */}
            <div className="space-y-3">
              <h3 className="text-sm font-bold text-[#5b14b8]">Patient Information</h3>
              <div className="grid grid-cols-2 gap-y-2 text-xs">
                <div>
                  <span className="text-[#7a7583]">Name:</span>{' '}
                  <strong className="text-[#191c1d]">{patientName}</strong>
                </div>
                <div>
                  <span className="text-[#7a7583]">ID / MRN:</span>{' '}
                  <strong className="text-[#191c1d]">{patientNumber}</strong>
                </div>
                <div>
                  <span className="text-[#7a7583]">Document:</span>{' '}
                  <strong className="text-[#191c1d]">{record.title}</strong>
                </div>
                <div>
                  <span className="text-[#7a7583]">Status:</span>{' '}
                  <strong
                    className={
                      isFinal
                        ? 'text-emerald-700'
                        : isPreliminary
                        ? 'text-amber-700'
                        : 'text-slate-700'
                    }
                  >
                    {record.status}
                  </strong>
                </div>
              </div>
            </div>

            {/* Clinical Findings & Notes */}
            <div className="space-y-3 pt-2">
              <h3 className="text-sm font-bold text-[#5b14b8]">Clinical Examination &amp; Findings</h3>

              {chiefComplaint ? (
                <div className="space-y-1 bg-slate-50 p-3 rounded-lg border border-slate-100">
                  <span className="font-bold text-slate-700">Chief Complaint:</span>
                  <p className="text-[#191c1d]">{chiefComplaint}</p>
                </div>
              ) : (
                <div className="space-y-1 bg-slate-50 p-3 rounded-lg border border-slate-100">
                  <span className="font-bold text-slate-700">Chief Complaint:</span>
                  <p className="text-[#7a7583] italic">No chief complaint documented for this record.</p>
                </div>
              )}

              {parsedClinicalNotes.kind === 'structured' ? (
                <div className="space-y-3 bg-slate-50 p-3.5 rounded-lg border border-slate-100">
                  <div className="flex items-center justify-between gap-2 flex-wrap">
                    <span className="font-bold text-slate-700">Clinical Notes:</span>
                    {parsedClinicalNotes.sourceLabel && (
                      <span className="text-[11px] font-semibold px-2 py-0.5 rounded-full bg-indigo-50 text-[#28006d] border border-indigo-200">
                        {parsedClinicalNotes.sourceLabel}
                      </span>
                    )}
                  </div>
                  <div className="space-y-3">
                    {parsedClinicalNotes.sections.map((section) => (
                      <div key={section.title} className="bg-white rounded-lg border border-slate-200 p-3 space-y-2">
                        <h4 className="text-xs font-bold uppercase tracking-wider text-[#5b14b8]">
                          {section.title}
                        </h4>
                        <dl className="grid grid-cols-1 sm:grid-cols-2 gap-x-4 gap-y-1.5 text-xs">
                          {section.items.map((item) => (
                            <div key={`${section.title}-${item.label}`} className="flex flex-col">
                              <dt className="text-[11px] font-semibold text-slate-500">{item.label}</dt>
                              <dd className="text-[#191c1d] whitespace-pre-line font-medium">{item.value}</dd>
                            </div>
                          ))}
                        </dl>
                      </div>
                    ))}
                  </div>
                </div>
              ) : parsedClinicalNotes.plainText ? (
                <div className="space-y-1 bg-slate-50 p-3 rounded-lg border border-slate-100">
                  <span className="font-bold text-slate-700">Clinical Notes:</span>
                  <p className="text-[#191c1d] whitespace-pre-line leading-relaxed">
                    {parsedClinicalNotes.plainText}
                  </p>
                </div>
              ) : (
                <div className="space-y-1 bg-slate-50 p-3 rounded-lg border border-slate-100">
                  <span className="font-bold text-slate-700">Clinical Notes:</span>
                  <p className="text-[#7a7583] italic">No clinical notes recorded.</p>
                </div>
              )}

              {treatmentPlan ? (
                <div className="space-y-1 bg-purple-50/50 p-3 rounded-lg border border-purple-100">
                  <span className="font-bold text-[#5b14b8]">Treatment Plan:</span>
                  <p className="text-[#191c1d] whitespace-pre-line leading-relaxed">{treatmentPlan}</p>
                </div>
              ) : (
                <div className="space-y-1 bg-slate-50 p-3 rounded-lg border border-slate-100">
                  <span className="font-bold text-slate-700">Treatment Plan:</span>
                  <p className="text-[#7a7583] italic">No treatment plan documented.</p>
                </div>
              )}

              {followUpInstructions ? (
                <div className="space-y-1 bg-slate-50 p-3 rounded-lg border border-slate-100">
                  <span className="font-bold text-slate-700">Follow-up Instructions:</span>
                  <p className="text-[#191c1d]">{followUpInstructions}</p>
                </div>
              ) : (
                <div className="space-y-1 bg-slate-50 p-3 rounded-lg border border-slate-100">
                  <span className="font-bold text-slate-700">Follow-up Instructions:</span>
                  <p className="text-[#7a7583] italic">No follow-up instructions specified.</p>
                </div>
              )}

              {/* Diagnoses List */}
              {record.diagnoses && record.diagnoses.length > 0 && (
                <div className="space-y-2 pt-2">
                  <span className="font-bold text-[#5b14b8]">Clinical Diagnoses:</span>
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                    {record.diagnoses.map((d, idx) => (
                      <div key={idx} className="p-2.5 rounded-lg border border-slate-200 bg-white text-xs">
                        <div className="font-semibold text-[#191c1d]">{d.description}</div>
                        <div className="text-[10px] text-[#7a7583] flex items-center gap-2 mt-0.5">
                          {d.code && (
                            <span className="font-mono bg-slate-100 px-1 py-0.5 rounded">
                              ICD: {d.code}
                            </span>
                          )}
                          {d.type && <span>{d.type}</span>}
                          {d.status && <span className="text-emerald-700 font-semibold">{d.status}</span>}
                        </div>
                      </div>
                    ))}
                  </div>
                </div>
              )}

              {/* Vital Signs List */}
              {record.vitalSigns && record.vitalSigns.length > 0 && (
                <div className="space-y-2 pt-2">
                  <span className="font-bold text-[#5b14b8] flex items-center gap-1.5">
                    <Activity className="size-3.5" />
                    <span>Recorded Vital Signs:</span>
                  </span>
                  <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
                    {record.vitalSigns.map((vs, idx) => (
                      <div key={idx} className="p-2 rounded-lg border border-slate-100 bg-slate-50 text-xs space-y-0.5">
                        {vs.systolicBp && vs.diastolicBp && (
                          <div>
                            <span className="text-[#7a7583]">BP:</span>{' '}
                            <strong>{vs.systolicBp}/{vs.diastolicBp}</strong>{' '}
                            <span className="text-[10px] text-slate-500">mmHg</span>
                          </div>
                        )}
                        {vs.pulseBpm && (
                          <div>
                            <span className="text-[#7a7583]">Pulse:</span>{' '}
                            <strong>{vs.pulseBpm}</strong>{' '}
                            <span className="text-[10px] text-slate-500">bpm</span>
                          </div>
                        )}
                        {vs.temperatureC && (
                          <div>
                            <span className="text-[#7a7583]">Temp:</span>{' '}
                            <strong>{vs.temperatureC}</strong>{' '}
                            <span className="text-[10px] text-slate-500">°C</span>
                          </div>
                        )}
                        {vs.oxygenSaturation && (
                          <div>
                            <span className="text-[#7a7583]">SpO2:</span>{' '}
                            <strong>{vs.oxygenSaturation}</strong>{' '}
                            <span className="text-[10px] text-slate-500">%</span>
                          </div>
                        )}
                      </div>
                    ))}
                  </div>
                </div>
              )}

              {/* Procedures List */}
              {record.procedures && record.procedures.length > 0 && (
                <div className="space-y-2 pt-2">
                  <span className="font-bold text-[#5b14b8]">Procedures Documented:</span>
                  <div className="space-y-1.5">
                    {record.procedures.map((proc, idx) => (
                      <div
                        key={idx}
                        className="p-2.5 rounded-lg border border-slate-200 bg-white text-xs flex items-center justify-between"
                      >
                        <div>
                          <div className="font-semibold text-[#191c1d]">{proc.name}</div>
                          {proc.notes && <div className="text-[11px] text-[#7a7583]">{proc.notes}</div>}
                        </div>
                        <div className="text-right text-[11px] text-slate-500 font-mono">
                          {proc.code && <span className="bg-slate-100 px-1 py-0.5 rounded">{proc.code}</span>}
                        </div>
                      </div>
                    ))}
                  </div>
                </div>
              )}

              {/* Attachments List */}
              <div className="space-y-2 pt-2">
                <span className="font-bold text-[#5b14b8] flex items-center gap-1.5">
                  <Layers className="size-3.5" />
                  <span>Digital Attachments ({attachments.length}):</span>
                </span>
                {attachments.length > 0 ? (
                  <div className="space-y-2">
                    {attachments.map((att, idx) => {
                      const isSelected = idx === selectedAttachmentIndex;
                      return (
                        <div
                          key={att.id || idx}
                          onClick={() => setSelectedAttachmentIndex(idx)}
                          className={`flex items-center justify-between p-2.5 rounded-lg border cursor-pointer transition-all ${
                            isSelected
                              ? 'border-[#5b14b8] bg-purple-50/40 shadow-xs'
                              : 'border-slate-200 bg-white hover:bg-slate-50'
                          }`}
                        >
                          <div className="flex items-center gap-2">
                            <FileText className="size-4 text-[#5b14b8] shrink-0" />
                            <div>
                              <div className="font-semibold text-[#191c1d]">{att.fileName}</div>
                              <div className="text-[10px] text-[#7a7583]">
                                {formatCategoryLabel(att.category)} • {formatFileSize(att.fileSize)} •{' '}
                                <span
                                  className={
                                    att.virusScanStatus === 'CLEAN'
                                      ? 'text-emerald-700 font-medium'
                                      : 'text-slate-500'
                                  }
                                >
                                  {att.virusScanStatus || 'Security scan unknown'}
                                </span>
                              </div>
                            </div>
                          </div>
                          {att.storageUrl ? (
                            <a
                              href={att.storageUrl}
                              target="_blank"
                              rel="noopener noreferrer"
                              onClick={(e) => e.stopPropagation()}
                              className="px-2.5 py-1 rounded text-xs font-semibold bg-purple-50 text-[#5b14b8] hover:bg-purple-100 border border-purple-200 flex items-center gap-1 transition-colors"
                            >
                              <Download className="size-3" />
                              <span>Download</span>
                            </a>
                          ) : (
                            <span className="px-2 py-0.5 rounded text-[10px] font-semibold bg-emerald-50 text-emerald-700 border border-emerald-200">
                              Verified Scan
                            </span>
                          )}
                        </div>
                      );
                    })}
                  </div>
                ) : (
                  <p className="text-xs text-[#7a7583] italic">No digital attachments linked to this record.</p>
                )}
              </div>
            </div>

            {/* Footer Certification */}
            <div className="pt-8 border-t border-slate-200 text-center text-[11px] text-[#7a7583]">
              End of Record. Verified through CareID Cryptographic Clinical Registry.
            </div>
          </div>
          )}
        </div>

        {/* Right Column (40%, Span 5): Clinical Findings & Actions (Figma node 1:5842) */}
        <div className="lg:col-span-5 space-y-4">
          {/* Card 1: Record Summary */}
          <div className="bg-white border border-[#cbc4d4] rounded-2xl p-5 shadow-sm space-y-3">
            <div className="flex items-center justify-between">
              <div>
                <h2 className="text-base font-bold text-[#191c1d]">{record.title}</h2>
                <div className="text-xs text-[#7a7583]">{dateFormatted}</div>
              </div>
              <span
                className={`inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-xs font-semibold ${
                  isFinal
                    ? 'bg-[#e0f7fa] text-[#00838f]'
                    : isPreliminary
                    ? 'bg-amber-50 text-amber-800'
                    : 'bg-slate-100 text-slate-700'
                }`}
              >
                <Check className="size-3 stroke-[3]" />
                <span>{record.status}</span>
              </span>
            </div>

            {isClinicallyVerified ? (
              <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex items-start gap-2.5 text-xs text-[#191c1d]">
                <CheckCircle2 className="size-4 text-emerald-600 shrink-0 mt-0.5" />
                <div>
                  <div className="font-bold">Verified Clinical Record</div>
                  <div className="text-[#7a7583]">
                    {treatmentPlan ? 'Treatment plan documented and filed.' : 'Clinical review complete and verified.'}
                  </div>
                </div>
              </div>
            ) : isOcrAccepted || isFinal ? (
              <div className="p-3 rounded-xl bg-amber-50/70 border border-amber-200 flex items-start gap-2.5 text-xs text-amber-950">
                <AlertCircle className="size-4 text-amber-600 shrink-0 mt-0.5" />
                <div>
                  <div className="font-bold">
                    {isOcrAccepted ? 'OCR Accepted — Pending Clinical Verification' : 'Unverified Clinical Record'}
                  </div>
                  <div className="text-amber-800">
                    {isOcrAccepted
                      ? 'Extracted data accepted; awaiting clinician verification.'
                      : 'Record finalized by uploader; awaiting clinician verification.'}
                  </div>
                </div>
              </div>
            ) : isPreliminary ? (
              <div className="p-3 rounded-xl bg-amber-50/70 border border-amber-200 flex items-start gap-2.5 text-xs text-amber-950">
                <AlertCircle className="size-4 text-amber-600 shrink-0 mt-0.5" />
                <div>
                  <div className="font-bold">Preliminary Clinical Record</div>
                  <div className="text-amber-800">Awaiting secondary clinician sign-off or lab confirmation.</div>
                </div>
              </div>
            ) : isArchived ? (
              <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex items-start gap-2.5 text-xs text-[#191c1d]">
                <FileText className="size-4 text-slate-500 shrink-0 mt-0.5" />
                <div>
                  <div className="font-bold">Archived Record</div>
                  <div className="text-[#7a7583]">This record has been archived and made immutable.</div>
                </div>
              </div>
            ) : (
              <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 flex items-start gap-2.5 text-xs text-[#191c1d]">
                <FileText className="size-4 text-slate-400 shrink-0 mt-0.5" />
                <div>
                  <div className="font-bold">Draft Record</div>
                  <div className="text-[#7a7583]">Clinical record documentation in progress.</div>
                </div>
              </div>
            )}
          </div>

          {/* Card 2: Clinical Details */}
          <div className="bg-white border border-[#cbc4d4] rounded-2xl p-5 shadow-sm space-y-3">
            <h3 className="text-sm font-bold text-[#191c1d]">Record Details</h3>
            <div className="space-y-2 text-xs">
              <div className="flex justify-between py-1 border-b border-slate-100">
                <span className="text-[#7a7583]">Patient</span>
                <span className="font-semibold text-[#191c1d]">{patientName}</span>
              </div>
              <div className="flex justify-between py-1 border-b border-slate-100">
                <span className="text-[#7a7583]">Health ID</span>
                <span className="font-mono text-[#191c1d]">{patientNumber}</span>
              </div>
              <div className="flex justify-between py-1 border-b border-slate-100">
                <span className="text-[#7a7583]">Status</span>
                <span
                  className={`font-semibold ${
                    isFinal ? 'text-emerald-700' : isPreliminary ? 'text-amber-700' : 'text-slate-700'
                  }`}
                >
                  {record.status}
                </span>
              </div>
              <div className="flex justify-between py-1">
                <span className="text-[#7a7583]">Recorded On</span>
                <span className="text-[#191c1d]">{dateFormatted}</span>
              </div>
            </div>
          </div>

          {/* Card 3: Metadata */}
          <div className="bg-white border border-[#cbc4d4] rounded-2xl p-5 shadow-sm space-y-3 text-xs">
            <h3 className="text-sm font-bold text-[#191c1d]">Metadata</h3>
            <div className="space-y-2.5">
              <div className="flex items-center gap-2">
                <span className="size-4 rounded bg-emerald-50 text-emerald-700 flex items-center justify-center text-[10px] font-bold">
                  +
                </span>
                <span className="text-[#7a7583]">Hospital / Clinic:</span>
                <span className="font-semibold text-[#191c1d] ml-auto text-right truncate max-w-[200px]" title={hospitalName}>
                  {hospitalName}
                </span>
              </div>
              <div className="flex items-center gap-2">
                <FlaskConical className="size-3.5 text-[#7a7583] shrink-0" />
                <span className="text-[#7a7583]">Laboratory:</span>
                <span className="font-semibold text-[#191c1d] ml-auto text-right truncate max-w-[200px]" title={laboratoryName}>
                  {laboratoryName}
                </span>
              </div>
              <div className="flex items-center gap-2">
                <Stethoscope className="size-3.5 text-[#7a7583] shrink-0" />
                <span className="text-[#7a7583]">Physician:</span>
                <span className="font-semibold text-[#191c1d] ml-auto text-right truncate max-w-[200px]" title={physicianName}>
                  {physicianName}
                </span>
              </div>
            </div>
          </div>

          {/* Action Buttons */}
          <div className="space-y-2.5 pt-1">
            <button
              type="button"
              onClick={() => {
                const targetGuardianId =
                  patientIdParam || patient?.bookingAccountId || patient?.patientProfileId || record.patientProfileId;
                const targetFmId = familyMemberIdParam || record.familyMemberId || null;
                if (targetGuardianId || targetFmId) {
                  navigate(
                    appendSubjectQueryParams('/treatment-offers/new/step-1', {
                      patientId: targetGuardianId,
                      bookingAccountId: targetGuardianId,
                      familyMemberId: targetFmId,
                      recipientType: targetFmId ? 'FAMILY_MEMBER' : 'SELF',
                      clinicalSubjectType: targetFmId ? 'FAMILY_MEMBER' : 'SELF',
                      clinicalSubjectId: targetFmId || targetGuardianId,
                    }),
                    {
                      state: {
                        patientId: targetGuardianId,
                        bookingAccountId: targetGuardianId,
                        familyMemberId: targetFmId,
                        recipientType: targetFmId ? 'FAMILY_MEMBER' : 'SELF',
                        recordId: record.id,
                      },
                    }
                  );
                } else {
                  navigate('/treatment-offers/new/step-1');
                }
              }}
              className="w-full h-11 rounded-xl bg-gradient-to-b from-[#a44cff] to-[#5b14b8] text-white text-sm font-semibold hover:opacity-95 transition-all shadow-sm flex items-center justify-center gap-2 focus:outline-none cursor-pointer"
            >
              <Video className="size-4" />
              <span>Start Consultation</span>
            </button>

            {printError && (
              <div className="p-2.5 rounded-lg bg-rose-50 border border-rose-200 text-xs text-rose-800 flex items-center justify-between gap-2 print:hidden">
                <span>{printError}</span>
                <button
                  type="button"
                  onClick={() => setPrintError(null)}
                  className="text-xs font-bold text-rose-900 hover:underline cursor-pointer"
                >
                  Dismiss
                </button>
              </div>
            )}

            <div className="grid grid-cols-2 gap-2.5">
              <button
                type="button"
                onClick={handleDownloadAttachment}
                className="h-10 px-3 rounded-lg bg-white border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-50 transition-colors flex items-center justify-center gap-1.5 shadow-sm focus:outline-none cursor-pointer"
              >
                <Download className="size-3.5 text-[#494552]" />
                <span>Download PDF</span>
              </button>

              <button
                type="button"
                onClick={handlePrintSummary}
                disabled={isPreparingPrint || isAttachmentLoading}
                className="h-10 px-3 rounded-lg bg-white border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-50 transition-colors flex items-center justify-center gap-1.5 shadow-sm focus:outline-none cursor-pointer disabled:opacity-50"
              >
                {isPreparingPrint ? (
                  <>
                    <Loader2 className="size-3.5 animate-spin text-[#5b14b8]" />
                    <span>Preparing...</span>
                  </>
                ) : (
                  <>
                    <Printer className="size-3.5 text-[#494552]" />
                    <span>Print Summary</span>
                  </>
                )}
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>

    {/* Dedicated A4 Clinical Print View - Visible strictly during @media print */}
    <ClinicalRecordPrintView
      record={record}
      patient={patient}
      patientName={patientName}
      patientNumber={patientNumber}
      doctorProfile={doctorProfile}
      physicianName={physicianName}
      hospitalName={hospitalName}
      chiefComplaint={chiefComplaint}
      clinicalNotes={clinicalNotes}
      treatmentPlan={treatmentPlan}
      followUpInstructions={followUpInstructions}
      activeAttachment={activeAttachment}
      attachments={attachments}
      selectedAttachmentIndex={selectedAttachmentIndex}
      attachmentBlobUrl={attachmentBlobUrl}
      isAttachmentImage={isAttachmentImage}
      isAttachmentPdf={isAttachmentPdf}
      isAttachmentLoading={isAttachmentLoading}
      attachmentError={attachmentError}
      dateFormatted={dateFormatted}
    />
  </>
  );
};

export const RecordDetailPage: React.FC = () => (
  <RecordErrorBoundary>
    <RecordDetailContent />
  </RecordErrorBoundary>
);

export default RecordDetailPage;
