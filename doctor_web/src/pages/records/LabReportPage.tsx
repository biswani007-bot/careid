import React, { useState, useEffect, useCallback } from 'react';
import { useNavigate, useParams, useSearchParams } from 'react-router-dom';
import {
  AlertCircle,
  ArrowLeft,
  Check,
  ChevronLeft,
  ChevronRight,
  Download,
  Edit2,
  FlaskConical,
  FolderOpen,
  Printer,
  RotateCw,
  User,
  ZoomIn,
  ZoomOut,
} from 'lucide-react';
import { ApiError } from '@/services/apiClient';
import { patientService, MedicalRecord, MedicalAttachment, PatientProfileDetail, calculateAge } from '@/services/patientService';
import { ClinicalRecordPatientSelector } from '@/components/ClinicalRecordPatientSelector';
import { DocumentPreviewModal } from '@/components/shared/DocumentPreviewModal';
import { reportService } from '@/services/reportService';
import { useClinicalSubject } from '@/context/ClinicalSubjectContext';
import {
  appendSubjectQueryParams,
  getSafeReturnTo,
  resolveProfileRoute,
  resolveSubjectFromSearchParams,
} from '@/utils/clinicalSubject';
import {
  detectClassificationMismatch,
  formatCategoryDisplayName,
  parseClinicalNotes,
} from '@/utils/clinicalNotesFormatter';

export const LabReportPage: React.FC = () => {
  const navigate = useNavigate();
  const { id } = useParams<{ id: string }>();
  const [searchParams, setSearchParams] = useSearchParams();
  const { selectedSubject } = useClinicalSubject();
  const explicitPatientId = searchParams.get('patientId')?.trim() || searchParams.get('id')?.trim() || undefined;
  const explicitFamilyMemberId = searchParams.get('familyMemberId')?.trim() || undefined;
  const needsPatientSelection = !id && !explicitPatientId && !explicitFamilyMemberId;
  const resolvedSubject = resolveSubjectFromSearchParams(
    searchParams,
    undefined,
    needsPatientSelection ? null : selectedSubject
  );
  const queryPatientId = explicitPatientId || resolvedSubject.bookingAccountId || resolvedSubject.patientProfileId || null;
  const queryFamilyMemberId = explicitFamilyMemberId || resolvedSubject.familyMemberId;
  const returnTo = getSafeReturnTo(searchParams);

  const [clinicalNotes, setClinicalNotes] = useState('');
  const [isSavingNote, setIsSavingNote] = useState(false);
  const [noteSaveStatus, setNoteSaveStatus] = useState<string | null>(null);
  const [noteSaveError, setNoteSaveError] = useState<string | null>(null);
  const [zoomLevel, setZoomLevel] = useState(100);
  const [record, setRecord] = useState<MedicalRecord | null>(null);
  const [previewAttachment, setPreviewAttachment] = useState<MedicalAttachment | null>(null);
  const [patient, setPatient] = useState<PatientProfileDetail | null>(null);
  const [isLoading, setIsLoading] = useState<boolean>(false);
  const [error, setError] = useState<string | null>(null);
  const [errorStatusCode, setErrorStatusCode] = useState<number | null>(null);

  const activePatientId = queryPatientId || undefined;
  const activeFamilyMemberId = queryFamilyMemberId || null;
  useEffect(() => { setPreviewAttachment(null); }, [activePatientId, activeFamilyMemberId, id]);
  const activeProfileLookupId = activeFamilyMemberId
    ? `family:${activeFamilyMemberId}`
    : activePatientId;

  const handleChangePatient = useCallback(() => {
    setRecord(null);
    setPatient(null);
    setError(null);
    setErrorStatusCode(null);
    setPreviewAttachment(null);
    setSearchParams({});
    navigate('/records/labs', { replace: true });
  }, [navigate, setSearchParams]);

  const fetchLabData = useCallback(async () => {
    if (needsPatientSelection) {
      setRecord(null);
      setPatient(null);
      setError(null);
      setErrorStatusCode(null);
      setIsLoading(false);
      return;
    }
    if (!activePatientId && !activeFamilyMemberId && !id) {
      setError('No active patient selected for laboratory report review.');
      setIsLoading(false);
      return;
    }

    setIsLoading(true);
    setError(null);
    setErrorStatusCode(null);
    const subjectOptions = activeFamilyMemberId
      ? { familyMemberId: activeFamilyMemberId, recipientType: 'FAMILY_MEMBER' as const }
      : { recipientType: 'SELF' as const };
    try {
      if (id) {
        const rec = await patientService.getMedicalRecordById(
          id,
          activePatientId || (activeFamilyMemberId ? `family:${activeFamilyMemberId}` : undefined),
          subjectOptions
        );
        setRecord(rec);
        const recFmId = activeFamilyMemberId || rec.familyMemberId || null;
        const pId = recFmId
          ? `family:${recFmId}`
          : rec.patientProfileId || activePatientId;
        if (!pId) {
          throw new Error('No patient identifier associated with this laboratory report.');
        }
        const p = await patientService.getPatientById(pId);
        if (!p || (!p.id && !p.patientNumber && !p.firstName && !p.fullName)) {
          throw new Error('Patient demographic profile could not be resolved.');
        }
        setPatient(p);
      } else {
        const [p, records] = await Promise.all([
          patientService.getPatientById(activeProfileLookupId || ''),
          patientService.getPatientMedicalRecords(
            activePatientId || activeProfileLookupId || '',
            subjectOptions
          ),
        ]);

        if (!p || (!p.id && !p.patientNumber && !p.firstName && !p.fullName)) {
          throw new Error('Patient demographic profile could not be resolved.');
        }
        setPatient(p);

        const labRec =
          records.find(
            (r) =>
              r.attachments?.some((a) => a.category?.toLowerCase().includes('lab')) ||
              r.title.toLowerCase().includes('lab') ||
              r.title.toLowerCase().includes('panel') ||
              r.title.toLowerCase().includes('blood') ||
              r.title.toLowerCase().includes('cbc') ||
              r.title.toLowerCase().includes('cmp')
          ) || records[0];

        setRecord(labRec || null);
      }
    } catch (err: unknown) {
      setErrorStatusCode(err instanceof ApiError ? err.statusCode : null);
      setError(err instanceof Error ? err.message : 'Failed to retrieve laboratory report.');
    } finally {
      setIsLoading(false);
    }
  }, [id, activePatientId, activeFamilyMemberId, activeProfileLookupId, needsPatientSelection]);

  useEffect(() => {
    fetchLabData();
  }, [fetchLabData]);

  useEffect(() => {
    const parsed = parseClinicalNotes(record?.clinicalNotes);
    if (parsed.kind === 'plain' && parsed.plainText && !parsed.isOcrDerived) {
      setClinicalNotes(parsed.plainText);
    } else {
      setClinicalNotes('');
    }
    setNoteSaveStatus(null);
    setNoteSaveError(null);
  }, [record?.id, record?.clinicalNotes]);

  const handleSavePhysicianNote = async () => {
    if (!record || isSavingNote) return;
    const trimmed = clinicalNotes.trim();
    if (!trimmed) {
      setNoteSaveError('Please enter a physician clinical note before saving.');
      return;
    }

    setIsSavingNote(true);
    setNoteSaveError(null);
    setNoteSaveStatus(null);
    try {
      const parsed = parseClinicalNotes(record.clinicalNotes);
      if (parsed.isOcrDerived || parsed.kind === 'structured') {
        await patientService.appendMedicalRecordAddendum(record.id, trimmed);
        setNoteSaveStatus('Physician addendum saved without modifying OCR document data.');
        setClinicalNotes('');
      } else {
        const targetPatientId = record.patientProfileId || activePatientId;
        if (!targetPatientId) {
          throw new Error('Patient identifier is required to save physician notes.');
        }
        const updated = await patientService.updateMedicalRecord(targetPatientId, record.id, {
          clinicalNotes: trimmed,
        });
        setRecord((prev) =>
          prev
            ? {
                ...prev,
                clinicalNotes: updated?.clinicalNotes ?? trimmed,
              }
            : prev
        );
        setNoteSaveStatus('Physician clinical note saved.');
      }
    } catch (err: unknown) {
      setNoteSaveError(err instanceof Error ? err.message : 'Failed to save physician note.');
    } finally {
      setIsSavingNote(false);
    }
  };

  const handleDownload = async () => {
    if (!record) return;
    try {
      const { downloadUrl } = await reportService.getDownloadUrl(
        record.id,
        record.patientProfileId || activePatientId || undefined
      );
      if (downloadUrl.startsWith('http')) {
        window.open(downloadUrl, '_blank');
      } else {
        window.print();
      }
    } catch {
      window.print();
    }
  };

  if (needsPatientSelection) {
    return (
      <ClinicalRecordPatientSelector
        title="Select Patient to View Lab Reports"
        description="CareID requires an explicit clinical patient context. Select a patient from your authorized clinical registry to view laboratory reports."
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
        <div className="h-14 bg-white border border-[#cbc4d4] rounded-xl" />
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
          <div className="lg:col-span-7 bg-[#f3f4f5] border border-[#cbc4d4] rounded-2xl min-h-[500px]" />
          <div className="lg:col-span-5 space-y-4">
            <div className="h-44 bg-white border border-[#cbc4d4] rounded-2xl" />
            <div className="h-56 bg-white border border-[#cbc4d4] rounded-2xl" />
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

  if (error) {
    return (
      <div className="w-full max-w-xl mx-auto py-16 text-center space-y-4">
        <div className="size-16 rounded-full bg-rose-50 text-[#ba1a1a] mx-auto flex items-center justify-center">
          <AlertCircle className="size-8" />
        </div>
        <h2 className="text-xl font-bold text-slate-900">
          {isAccessDenied
            ? 'Access Denied — Authorization Required'
            : 'Laboratory Report Unavailable'}
        </h2>
        <div className="p-3 bg-rose-50/70 border border-rose-200 rounded-xl text-xs text-rose-800 max-w-md mx-auto leading-relaxed">
          {error}
        </div>
        <div className="flex items-center justify-center gap-3 pt-2 flex-wrap">
          <button
            type="button"
            onClick={handleChangePatient}
            className="px-4 py-2.5 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors inline-flex items-center gap-1.5 cursor-pointer"
          >
            <User className="size-3.5" />
            <span>Change Patient</span>
          </button>
          <button
            type="button"
            onClick={fetchLabData}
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
                  (activePatientId || activeFamilyMemberId
                    ? appendSubjectQueryParams('/records', {
                        patientId: activePatientId,
                        familyMemberId: activeFamilyMemberId,
                        recipientType: activeFamilyMemberId ? 'FAMILY_MEMBER' : 'SELF',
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

  if (!patient) {
    return (
      <div className="w-full max-w-xl mx-auto py-16 text-center space-y-4">
        <div className="size-16 rounded-full bg-rose-50 text-[#ba1a1a] mx-auto flex items-center justify-center">
          <AlertCircle className="size-8" />
        </div>
        <h2 className="text-xl font-bold text-slate-900">Laboratory Report Unavailable</h2>
        <div className="p-3 bg-rose-50/70 border border-rose-200 rounded-xl text-xs text-rose-800 max-w-md mx-auto leading-relaxed">
          Patient demographic profile is unavailable.
        </div>
        <div className="flex items-center justify-center gap-3 pt-2 flex-wrap">
          <button
            type="button"
            onClick={handleChangePatient}
            className="px-4 py-2.5 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors inline-flex items-center gap-1.5 cursor-pointer"
          >
            <User className="size-3.5" />
            <span>Change Patient</span>
          </button>
          <button
            type="button"
            onClick={fetchLabData}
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
                  (activePatientId || activeFamilyMemberId
                    ? appendSubjectQueryParams('/records', {
                        patientId: activePatientId,
                        familyMemberId: activeFamilyMemberId,
                        recipientType: activeFamilyMemberId ? 'FAMILY_MEMBER' : 'SELF',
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

  if (!record) {
    return (
      <div className="w-full max-w-xl mx-auto py-16 text-center space-y-4">
        <div className="size-16 rounded-full bg-slate-100 text-slate-500 mx-auto flex items-center justify-center">
          <FlaskConical className="size-8" />
        </div>
        <h2 className="text-xl font-bold text-slate-900">No Laboratory Reports Found</h2>
        <p className="text-xs text-slate-500 max-w-md mx-auto">
          No verified laboratory diagnostic panels or blood chemistry reports found for this patient record.
        </p>
        <div className="flex items-center justify-center gap-3 pt-2 flex-wrap">
          <button
            type="button"
            onClick={handleChangePatient}
            className="px-5 py-2.5 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors inline-flex items-center gap-1.5 cursor-pointer"
          >
            <User className="size-3.5" />
            <span>Change Patient</span>
          </button>
          <button
            type="button"
            onClick={() => navigate(returnTo || '/records')}
            className="px-5 py-2.5 rounded-xl bg-white border border-[#cbc4d4] text-[#191c1d] text-xs font-semibold hover:bg-slate-50 transition-colors inline-flex items-center gap-1.5 cursor-pointer"
          >
            <ArrowLeft className="size-3.5" />
            <span>{returnTo ? 'Back to Clearance' : 'Return to Medical Records'}</span>
          </button>
        </div>
      </div>
    );
  }

  const recPatient = (record as unknown as {
    patient?: {
      firstName?: string;
      lastName?: string;
      fullName?: string;
      patientNumber?: string;
      mrn?: string;
      dateOfBirth?: string;
    };
  })?.patient;

  const patientName =
    patient.fullName?.trim() ||
    [patient.firstName, patient.lastName].filter(Boolean).join(' ').trim() ||
    recPatient?.fullName?.trim() ||
    [recPatient?.firstName, recPatient?.lastName].filter(Boolean).join(' ').trim() ||
    '';

  const patientNumber =
    patient.patientNumber ||
    recPatient?.patientNumber ||
    recPatient?.mrn ||
    record.patientProfileId ||
    '';
  const patientDob = patient.dateOfBirth || recPatient?.dateOfBirth || null;
  const patientAge = patientDob ? calculateAge(patientDob) : null;
  const formattedDob = patientDob ? String(patientDob).substring(0, 10) : 'Not recorded';
  const formattedAge = patientAge !== null ? `${patientAge} yrs` : 'Not recorded';
  const reportDate = record.createdAt ? new Date(record.createdAt).toLocaleDateString() : 'Recent';
  const parsedNotes = parseClinicalNotes(record.clinicalNotes);
  const displayDocType =
    parsedNotes.documentTypeLabel ||
    (record.reportType ? formatCategoryDisplayName(record.reportType) : 'Laboratory Report');
  const displayFacility =
    parsedNotes.facilityName ||
    record.facilityName ||
    record.providerName ||
    'Clinical Facility';
  const classificationWarning = detectClassificationMismatch(
    record.reportType || 'LAB_REPORT',
    parsedNotes.documentTypeLabel,
    parsedNotes.documentTitle || record.title
  );

  return (
    <div className="w-full space-y-4" data-node-id="1:2908">
      {/* 1. Header with Title & Action Controls (Figma node 1:2911) */}
      <div className="flex flex-col md:flex-row md:items-center justify-between gap-4 pb-2 border-b border-[#e1e3e4]">
        <div className="space-y-1">
          <h1 className="text-2xl sm:text-3xl font-bold text-[#191c1d]">
            {record.title}
          </h1>
          <p className="text-xs text-[#7a7583]">
            Patient: {patientName} | Health ID: {patientNumber} | DOB: {formattedDob} | Age: {formattedAge}
          </p>
        </div>

        <div className="flex items-center gap-2.5 shrink-0 flex-wrap">
          <button
            type="button"
            onClick={handleChangePatient}
            className="h-10 px-4 rounded-lg bg-slate-50 border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-100 transition-colors flex items-center gap-1.5 shadow-sm focus:outline-none cursor-pointer"
          >
            <User className="size-4 text-[#494552]" aria-hidden="true" />
            <span>Change Patient</span>
          </button>
          {returnTo && (
            <button
              type="button"
              onClick={() => navigate(returnTo)}
              className="h-10 px-4 rounded-lg bg-slate-50 border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-100 transition-colors flex items-center gap-1.5 shadow-sm focus:outline-none cursor-pointer"
            >
              <ArrowLeft className="size-4 text-[#494552]" aria-hidden="true" />
              <span>Back to Clearance</span>
            </button>
          )}
          <button
            type="button"
            onClick={() => window.print()}
            className="h-10 px-4 rounded-lg bg-white border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-50 transition-colors flex items-center gap-1.5 shadow-sm focus:outline-none cursor-pointer"
          >
            <Printer className="size-4 text-[#494552]" aria-hidden="true" />
            <span>Print</span>
          </button>

          <button
            type="button"
            onClick={handleDownload}
            className="h-10 px-4 rounded-lg bg-white border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-50 transition-colors flex items-center gap-1.5 shadow-sm focus:outline-none cursor-pointer"
          >
            <Download className="size-4 text-[#494552]" aria-hidden="true" />
            <span>Download PDF</span>
          </button>

          {/* Canonical Primary Action Button (Figma node 1:40) */}
          <button
            type="button"
            onClick={() =>
              navigate(
                patient?.id || activePatientId || activeFamilyMemberId
                  ? resolveProfileRoute(
                      patient?.bookingAccountId || patient?.patientProfileId || activePatientId,
                      activeFamilyMemberId || patient?.familyMemberId || null
                    )
                  : '/patients'
              )
            }
            className="h-10 px-5 rounded-lg bg-gradient-to-b from-[#a44cff] to-[#5b14b8] text-white text-xs font-semibold hover:opacity-95 transition-all shadow-sm flex items-center gap-2 focus:outline-none cursor-pointer"
          >
            <FolderOpen className="size-4" aria-hidden="true" />
            <span>Open Patient Record</span>
          </button>
        </div>
      </div>

      {/* 2. Main Split View: Left Document Panel (60%) / Right Clinical Bento (40%) */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
        {/* Left Column (60%, Span 7): PDF Viewer Shell (Figma node 1:2941) */}
        <div className="lg:col-span-7 bg-[#f3f4f5] border border-[#cbc4d4] rounded-2xl p-4 shadow-sm overflow-hidden flex flex-col items-center">
          {/* Viewer Toolbar (Figma node 1:2942) */}
          <div className="w-full bg-white border border-[#cbc4d4] rounded-xl px-4 py-2 flex items-center justify-between text-xs text-[#494552] mb-4 shadow-xs">
            <div className="flex items-center gap-1 bg-slate-50 border border-slate-200 rounded-lg px-2 py-0.5">
              <button
                type="button"
                onClick={() => setZoomLevel((prev) => Math.max(75, prev - 15))}
                className="p-1 hover:bg-slate-200/60 rounded cursor-pointer"
              >
                <ZoomOut className="size-3.5" />
              </button>
              <span className="px-1.5 font-mono font-medium text-[#191c1d]">{zoomLevel}%</span>
              <button
                type="button"
                onClick={() => setZoomLevel((prev) => Math.min(150, prev + 15))}
                className="p-1 hover:bg-slate-200/60 rounded cursor-pointer"
              >
                <ZoomIn className="size-3.5" />
              </button>
            </div>

            <div className="flex items-center gap-2 text-xs font-medium text-[#191c1d]">
              <button type="button" className="p-1 hover:bg-slate-100 rounded">
                <ChevronLeft className="size-3.5" />
              </button>
              <span>Page 1 of 1</span>
              <button type="button" className="p-1 hover:bg-slate-100 rounded">
                <ChevronRight className="size-3.5" />
              </button>
            </div>

            <button
              type="button"
              onClick={() => setZoomLevel(100)}
              className="p-1.5 hover:bg-slate-100 rounded text-[#494552] cursor-pointer"
            >
              <RotateCw className="size-3.5" />
            </button>
          </div>

          {/* White Paper Canvas */}
          <div
            className="w-full bg-white border border-slate-200 rounded-xl p-6 shadow-md space-y-4 text-xs text-[#191c1d] transition-transform"
            style={{ transform: `scale(${zoomLevel / 100})`, transformOrigin: 'top center' }}
          >
            {/* Header info bar */}
            <div className="flex items-center justify-between pb-3 border-b border-[#e1e3e4] text-xs">
              <div>
                <span className="font-bold text-[#191c1d] text-sm">CareID {displayDocType}</span>
                <div className="text-[11px] text-[#7a7583]">
                  {displayFacility}
                  {parsedNotes.attendingDoctor ? ` • ${parsedNotes.attendingDoctor}` : ''}
                </div>
              </div>
              <div className="text-right">
                <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[11px] font-semibold bg-[#e0f7fa] text-[#00838f]">
                  <Check className="size-3 stroke-[3]" />
                  <span>{record.status}</span>
                </span>
                <div className="text-[11px] text-[#7a7583]">Date: {parsedNotes.documentDate || reportDate}</div>
              </div>
            </div>

            {classificationWarning && (
              <div className="p-3 rounded-lg border border-amber-300 bg-amber-50 text-amber-900 flex items-start gap-2 text-xs">
                <AlertCircle className="size-4 text-amber-700 shrink-0 mt-0.5" />
                <div>
                  <div className="font-semibold">Document Classification Notice</div>
                  <p className="mt-0.5 leading-relaxed">{classificationWarning}</p>
                </div>
              </div>
            )}

            {/* Findings & Notes */}
            <div className="space-y-3 py-2">
              <div className="flex items-center justify-between gap-2 flex-wrap">
                <h3 className="text-sm font-bold text-[#5b14b8]">Clinical Summary &amp; Findings</h3>
                {parsedNotes.isOcrDerived && (
                  <span className="px-2 py-0.5 rounded-full bg-purple-50 border border-purple-200 text-[#5b14b8] text-[10px] font-semibold">
                    {parsedNotes.verifiedByClinician === false
                      ? 'OCR Extracted (Unverified)'
                      : 'OCR Extracted Document'}
                  </span>
                )}
              </div>

              {record.chiefComplaint && (
                <div className="bg-slate-50 p-3 rounded-lg border border-slate-100">
                  <span className="font-bold text-slate-700">Indication:</span>
                  <p className="mt-0.5 text-slate-800">{record.chiefComplaint}</p>
                </div>
              )}

              {parsedNotes.kind === 'plain' && parsedNotes.plainText && (
                <div className="bg-slate-50 p-3 rounded-lg border border-slate-100">
                  <span className="font-bold text-slate-700">Diagnostic Findings:</span>
                  <p className="mt-0.5 text-slate-800 whitespace-pre-line leading-relaxed">{parsedNotes.plainText}</p>
                </div>
              )}

              {parsedNotes.kind === 'structured' && (
                <div className="space-y-3">
                  {/* Structured Document Metadata */}
                  {(parsedNotes.documentTypeLabel || parsedNotes.facilityName || parsedNotes.attendingDoctor || parsedNotes.documentDate) && (
                    <div className="bg-slate-50 p-3 rounded-lg border border-slate-200 grid grid-cols-1 sm:grid-cols-2 gap-2">
                      {parsedNotes.documentTypeLabel && (
                        <div>
                          <span className="text-[11px] font-semibold text-slate-500">Document Type</span>
                          <p className="text-slate-900 font-semibold">{parsedNotes.documentTypeLabel}</p>
                        </div>
                      )}
                      {parsedNotes.facilityName && (
                        <div>
                          <span className="text-[11px] font-semibold text-slate-500">Facility</span>
                          <p className="text-slate-900 font-semibold">{parsedNotes.facilityName}</p>
                        </div>
                      )}
                      {parsedNotes.attendingDoctor && (
                        <div>
                          <span className="text-[11px] font-semibold text-slate-500">Clinician</span>
                          <p className="text-slate-900">{parsedNotes.attendingDoctor}</p>
                        </div>
                      )}
                      {parsedNotes.documentDate && (
                        <div>
                          <span className="text-[11px] font-semibold text-slate-500">Document Date</span>
                          <p className="text-slate-900">{parsedNotes.documentDate}</p>
                        </div>
                      )}
                    </div>
                  )}

                  {/* Structured Medications */}
                  {parsedNotes.medications.length > 0 && (
                    <div className="bg-slate-50 p-3 rounded-lg border border-slate-200 space-y-2">
                      <span className="font-bold text-slate-800 block">Medications</span>
                      <div className="space-y-2">
                        {parsedNotes.medications.map((med, idx) => (
                          <div key={idx} className="bg-white p-2.5 rounded-md border border-slate-200 space-y-1">
                            <div className="font-semibold text-[#191c1d]">
                              {med.name}
                              {med.strength ? <span className="ml-1.5 text-[#5b14b8]">({med.strength})</span> : null}
                            </div>
                            <div className="flex flex-wrap gap-x-4 gap-y-1 text-[11px] text-slate-600">
                              {med.dosage && <span><strong>Dosage:</strong> {med.dosage}</span>}
                              {med.frequency && <span><strong>Frequency:</strong> {med.frequency}</span>}
                              {med.duration && <span><strong>Duration:</strong> {med.duration}</span>}
                            </div>
                            {med.instructions && (
                              <p className="text-[11px] text-slate-700">
                                <strong>Instructions:</strong> {med.instructions}
                              </p>
                            )}
                          </div>
                        ))}
                      </div>
                    </div>
                  )}

                  {/* Structured Lab Results */}
                  {parsedNotes.labResults.length > 0 && (
                    <div className="bg-slate-50 p-3 rounded-lg border border-slate-200 space-y-2">
                      <span className="font-bold text-slate-800 block">Laboratory Test Results</span>
                      <div className="overflow-x-auto">
                        <table className="w-full text-left border-collapse text-[11px]">
                          <thead>
                            <tr className="border-b border-slate-200 text-slate-500">
                              <th className="py-1.5 pr-2 font-semibold">Test</th>
                              <th className="py-1.5 px-2 font-semibold">Result</th>
                              <th className="py-1.5 px-2 font-semibold">Reference Range</th>
                              <th className="py-1.5 pl-2 font-semibold">Flag</th>
                            </tr>
                          </thead>
                          <tbody className="divide-y divide-slate-100">
                            {parsedNotes.labResults.map((lab, idx) => (
                              <tr key={idx}>
                                <td className="py-1.5 pr-2 font-medium text-slate-900">{lab.test}</td>
                                <td className="py-1.5 px-2 font-semibold text-slate-900">
                                  {[lab.value, lab.unit].filter(Boolean).join(' ') || '—'}
                                </td>
                                <td className="py-1.5 px-2 text-slate-600">{lab.referenceRange || '—'}</td>
                                <td className="py-1.5 pl-2">
                                  {lab.abnormalFlag ? (
                                    <span className="px-1.5 py-0.5 rounded bg-rose-100 text-rose-800 font-semibold">
                                      {lab.abnormalFlag}
                                    </span>
                                  ) : (
                                    <span className="text-slate-400">Normal</span>
                                  )}
                                </td>
                              </tr>
                            ))}
                          </tbody>
                        </table>
                      </div>
                    </div>
                  )}

                  {/* Other Structured Sections (Findings, Vitals, Extracted Details) */}
                  {parsedNotes.sections
                    .filter((sec) => sec.title !== 'Document Summary' && sec.title !== 'Medications & Investigations')
                    .map((sec) => (
                      <div key={sec.title} className="bg-slate-50 p-3 rounded-lg border border-slate-100 space-y-1.5">
                        <span className="font-bold text-slate-700 block">{sec.title}</span>
                        {sec.items.map((item, idx) => (
                          <div key={idx} className="text-slate-800 leading-relaxed">
                            <span className="font-semibold text-slate-700">{item.label}: </span>
                            <span className="whitespace-pre-line">{item.value}</span>
                          </div>
                        ))}
                      </div>
                    ))}
                </div>
              )}

              {!record.chiefComplaint &&
                !(parsedNotes.kind === 'plain' && parsedNotes.plainText) &&
                parsedNotes.labResults.length === 0 &&
                parsedNotes.medications.length === 0 &&
                parsedNotes.sections.filter(
                  (sec) => sec.title !== 'Document Summary' && sec.title !== 'Medications & Investigations'
                ).length === 0 && (
                  <div className="bg-slate-50 p-4 rounded-lg border border-slate-200 text-slate-600 text-xs">
                    No validated clinical findings available in this record. Inspect the original attached document for source details.
                  </div>
                )}

              {record.treatmentPlan && (
                <div className="bg-purple-50/50 p-3 rounded-lg border border-purple-100">
                  <span className="font-bold text-[#5b14b8]">Recommended Plan:</span>
                  <p className="mt-0.5 text-slate-800">{record.treatmentPlan}</p>
                </div>
              )}

              {record.attachments && record.attachments.length > 0 && (
                <div className="space-y-1.5 pt-2">
                  <span className="font-bold text-slate-700">Original document:</span>
                  {record.attachments.map((att) => (
                    <div key={att.id} className="p-2.5 rounded-lg border border-slate-200 bg-slate-50 flex items-center justify-between">
                      <button type="button" className="font-medium text-[#5b14b8] underline text-left" onClick={() => setPreviewAttachment(att)}>{att.originalName || att.fileName} — Preview Original</button>
                      <span className={att.virusScanStatus === 'CLEAN' ? 'text-[10px] text-emerald-700 font-semibold' : 'text-[10px] text-amber-700 font-semibold'}>{att.virusScanStatus === 'SCAN_FAILED' ? 'Security scan failed — not OCR status' : att.virusScanStatus || 'Security scan unknown'}</span>
                    </div>
                  ))}
                </div>
              )}
            </div>

            {/* Verification Footer */}
            <div className="pt-6 border-t border-slate-200 flex items-center justify-between text-[11px] text-[#7a7583]">
              <div>Verified by Clinical Diagnostics System</div>
              <div className="font-mono">{record.id.substring(0, 18)}</div>
            </div>
          </div>
        </div>

        {/* Right Column (40%, Span 5): Clinical Bento Panel (Figma node 1:3095) */}
        <div className="lg:col-span-5 space-y-4">
          {/* Card 1: Sample & Collection Metadata (Figma node 1:3096) */}
          <div className="bg-white border border-[#cbc4d4] rounded-2xl p-5 shadow-sm space-y-3 text-xs">
            <div className="flex items-center gap-2 pb-1 border-b border-[#e1e3e4]">
              <FlaskConical className="size-4 text-[#5b14b8]" />
              <h2 className="text-sm font-bold text-[#191c1d]">Report Metadata</h2>
            </div>

            <div className="space-y-2">
              <div className="flex justify-between py-1 border-b border-slate-50">
                <span className="text-[#7a7583]">Patient</span>
                <span className="font-semibold text-[#191c1d]">{patientName}</span>
              </div>
              <div className="flex justify-between py-1 border-b border-slate-50">
                <span className="text-[#7a7583]">Health ID</span>
                <span className="font-mono text-[#191c1d]">{patientNumber}</span>
              </div>
              <div className="flex justify-between py-1 border-b border-slate-50">
                <span className="text-[#7a7583]">Date of Birth</span>
                <span className="text-[#191c1d]">{formattedDob}</span>
              </div>
              <div className="flex justify-between py-1 border-b border-slate-50">
                <span className="text-[#7a7583]">Age</span>
                <span className="text-[#191c1d]">{formattedAge}</span>
              </div>
              <div className="flex justify-between py-1 border-b border-slate-50">
                <span className="text-[#7a7583]">Report Date</span>
                <span className="text-[#191c1d]">{reportDate}</span>
              </div>
              <div className="flex justify-between py-1">
                <span className="text-[#7a7583]">Clinical Status</span>
                <span className="font-semibold text-emerald-700">{record.status}</span>
              </div>
            </div>
          </div>

          {/* Card 2: Physician Findings & Notes (Figma node 1:3144) */}
          <div className="bg-white border border-[#cbc4d4] rounded-2xl p-5 shadow-sm space-y-3">
            <div className="flex items-center justify-between pb-1 border-b border-[#e1e3e4]">
              <div className="flex items-center gap-2">
                <Edit2 className="size-4 text-[#5b14b8]" />
                <h2 className="text-sm font-bold text-[#191c1d]">Physician Clinical Notes</h2>
              </div>
              {parsedNotes.isOcrDerived && (
                <span className="text-[10px] font-semibold text-[#5b14b8] bg-purple-50 px-2 py-0.5 rounded-full">
                  Addendum Mode
                </span>
              )}
            </div>

            {parsedNotes.isOcrDerived && (
              <p className="text-[11px] text-[#494552] bg-slate-50 border border-slate-200 rounded-lg p-2.5 leading-relaxed">
                OCR-extracted document content is shown in the read-only report panel. Enter physician-authored observations below to save a separate clinical addendum.
              </p>
            )}

            <textarea
              rows={4}
              value={clinicalNotes}
              onChange={(e) => {
                setClinicalNotes(e.target.value);
                if (noteSaveError) setNoteSaveError(null);
                if (noteSaveStatus) setNoteSaveStatus(null);
              }}
              placeholder="Enter clinical observations or sign-off remarks..."
              className="w-full p-3 rounded-xl border border-[#cbc4d4] text-xs text-[#191c1d] placeholder:text-[#7a7583] focus:outline-none focus:ring-2 focus:ring-[#5b14b8] resize-none"
            />

            {noteSaveError && (
              <p className="text-[11px] text-rose-700 bg-rose-50 border border-rose-200 rounded-lg px-2.5 py-1.5">
                {noteSaveError}
              </p>
            )}
            {noteSaveStatus && (
              <p className="text-[11px] text-emerald-700 bg-emerald-50 border border-emerald-200 rounded-lg px-2.5 py-1.5">
                {noteSaveStatus}
              </p>
            )}

            <button
              type="button"
              onClick={handleSavePhysicianNote}
              disabled={isSavingNote}
              className="w-full py-2.5 rounded-xl bg-[#28006d] hover:bg-[#3f1d8b] disabled:opacity-60 text-white text-xs font-semibold transition-colors focus:outline-none cursor-pointer"
            >
              {isSavingNote ? 'Saving Note...' : 'Save Physician Note'}
            </button>
          </div>
        </div>
      </div>
      <DocumentPreviewModal
        isOpen={Boolean(previewAttachment && record.attachments?.some((item) => item.id === previewAttachment.id) && record.patientProfileId === activePatientId && (record.familyMemberId ?? null) === activeFamilyMemberId)}
        onClose={() => setPreviewAttachment(null)}
        record={record}
        attachment={previewAttachment}
        patientName={patientName}
        patientNumber={patientNumber}
      />
    </div>
  );
};

export default LabReportPage;
